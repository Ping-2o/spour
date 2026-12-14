// Spoof Premium, part three: keeping the session. A spoofed account is one the server believes is
// free, so the server's own reactions -- a pushed forced logout, a product-state re-fetch, an OAuth
// token it calls expired -- arrive as the app believing it must log the account out. That is the
// "it works for a while and then logs me out" half of Spoof Premium, and it is answered here.
//
// SessionProtection.x.swift in EeveeSpotifyReincarnated is the shape: the logout methods the app
// calls on itself answer without acting, the connectivity service's automatic logout and its
// session-teardown do the same, the OAuth expiry is held a year out so no timer marks the token
// dead, and the Ably socket's revocation messages are dropped. A logout the person asks for still
// goes through, since that is not the server talking.
//
// Every class and selector here is checked before its hook is taken: a renamed one on some later
// Spotify then costs nothing but the protection it would have given.
#import "Core/SGCore.h"
#import "AdBlock.h"
#import <objc/runtime.h>

// The person's own logout is allowed for a few seconds after they ask for it, so the session really
// does end; everything else is the server and is refused.
static BOOL sg_allowLogout;
static NSTimeInterval sg_started;

static void allowForAWhile(void) {
    sg_allowLogout = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        sg_allowLogout = NO;
    });
}

static void blocked(NSString *what) {
    SGLog(@"session: %@ blocked at %.0fs", what, [NSDate.date timeIntervalSince1970] - sg_started);
}

#pragma mark - the session the app holds

%group SessionAuth

%hook SPTAuthSessionImplementation
- (void)logout {
    if (sg_allowLogout) {
        %orig;
        return;
    }
    blocked(@"logout");
}

- (void)logoutWithReason:(id)reason {
    if (sg_allowLogout) {
        %orig;
        return;
    }
    blocked(@"logoutWithReason");
}

- (void)callSessionDidLogoutOnDelegateWithReason:(id)reason {
    if (sg_allowLogout) {
        %orig;
        return;
    }
    blocked(@"sessionDidLogout");
}

- (void)logWillLogoutEventWithLogoutReason:(id)reason {
    if (sg_allowLogout) {
        %orig;
        return;
    }
    blocked(@"logWillLogout");
}

- (void)destroy {
    if (sg_allowLogout) {
        %orig;
        return;
    }
    blocked(@"session destroy");
}
%end

// The legacy login controller, which tears the session down the same way on some builds.
%hook SPTAuthLegacyLoginControllerImplementation
- (void)sessionDidLogout:(id)session withReason:(id)reason {
    if (sg_allowLogout) {
        %orig;
        return;
    }
    blocked(@"legacy sessionDidLogout");
}

- (void)destroySession {
    if (sg_allowLogout) {
        %orig;
        return;
    }
    blocked(@"legacy destroySession");
}

- (void)forgetStoredCredentials {
    if (sg_allowLogout) {
        %orig;
        return;
    }
    blocked(@"forgetStoredCredentials");
}

- (void)invalidate {
    if (sg_allowLogout) {
        %orig;
        return;
    }
    blocked(@"legacy invalidate");
}
%end

%end

#pragma mark - the session service

%group SessionConnectivity

%hook _TtC24Connectivity_SessionImpl18SessionServiceImpl
// The service deciding for itself that the account must be logged out and back in.
- (void)automatedLogoutThenLogin { blocked(@"automatedLogoutThenLogin"); }

// A logout from the person goes through; one from anywhere else does not.
- (void)userInitiatedLogout {
    if (!NSThread.isMainThread) {
        blocked(@"automated userInitiatedLogout");
        return;
    }
    allowForAWhile();
    %orig;
}

- (void)sessionDidLogout:(id)session withReason:(id)reason {
    if (sg_allowLogout) {
        %orig;
        return;
    }
    blocked(@"service sessionDidLogout");
}
%end

%end

// The token bridge moved from Connectivity_SessionImpl to Authentication_AuthAPI in 9.2.8; its own
// group so a build without it keeps the session-service hooks above.
%group SessionOAuth

// The OAuth token's expiry: held a year out, so no timer on the app's side calls the token expired.
// The property is readonly and written from C++, so the ivar is set as well as the setter.
%hook _TtC22Authentication_AuthAPIP33_51216C0E0622094D354255A3124BC44D22OauthAccessTokenBridge
- (NSDate *)expiresAt {
    return [NSDate dateWithTimeIntervalSinceNow:365 * 24 * 60 * 60];
}

- (void)setExpiresAt:(NSDate *)date {
    NSDate *farFuture = [NSDate dateWithTimeIntervalSinceNow:365 * 24 * 60 * 60];
    %orig(farFuture);
}

- (instancetype)init {
    id result = %orig;
    // The ivar, for the C++ that writes it without going through the setter.
    Ivar ivar = class_getInstanceVariable(object_getClass(self), "_expiresAt");
    const char *type = ivar ? ivar_getTypeEncoding(ivar) : NULL;
    // Only an object ivar takes an NSDate: a Swift struct or scalar would be corrupted (and its old
    // bits released as an object) by object_setIvar. An empty encoding is never an object.
    if (ivar && type && type[0] == '@') object_setIvar(self, ivar, [NSDate dateWithTimeIntervalSinceNow:365 * 24 * 60 * 60]);
    return result;
}
%end

%end

#pragma mark - the revocation socket

// Ably actions that end or invalidate the session: disconnect, closed, error, detach and auth. A
// product-state update is dropped too, since it is what has the app re-fetch the real state.
static BOOL blockedAction(NSInteger action) {
    return action == 5 || action == 6 || action == 7 || action == 8 || action == 9 || action == 12 || action == 13 || action == 17;
}

%group SessionAbly

%hook ARTWebSocketTransport
- (void)webSocket:(id)socket didReceiveMessage:(id)message {
    if ([message isKindOfClass:NSString.class]) {
        NSString *text = message;
        NSRange at = [text rangeOfString:@"\"action\":"];
        if (at.location != NSNotFound) {
            NSInteger action = [[text substringFromIndex:NSMaxRange(at)] integerValue];
            if (blockedAction(action)) {
                SGLog(@"session: Ably action %ld blocked", (long)action);
                return;
            }
            if (action == 15 && ([text containsString:@"product-state-update"] || [text containsString:@"product_state_update"])) {
                SGLog(@"session: Ably product-state update blocked");
                return;
            }
        }
    }
    %orig;
}

- (void)webSocket:(id)socket didFailWithError:(id)error { blocked(@"Ably socket failure"); }
%end

%end

#pragma mark - starting it

// A class with every selector asked of it, so a build that renamed one is left alone rather than
// hooked partway.
static BOOL hasMethods(NSString *className, NSArray<NSString *> *selectors) {
    Class cls = NSClassFromString(className);
    if (!cls) return NO;
    for (NSString *name in selectors) {
        if (!class_getInstanceMethod(cls, NSSelectorFromString(name))) return NO;
    }
    return YES;
}

void SGStartSessionProtection(void) {
    if (!SGFlag(SGKeyFakePremium, YES)) return;
    sg_started = NSDate.date.timeIntervalSince1970;
    // The Ably and session-service groups are what EeveeSpotifyReincarnated leaves off on 9.1.x
    // ("full protection crashes some 9.1.x builds"): it keeps only the network hook there, and our
    // Premium.m already blocks the logout and re-fetch paths those would cover. So on a 9.1 build
    // only the auth-session group is taken, which is where the app's own logout calls land.
    NSString *spotify = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"";
    BOOL v91 = [spotify hasPrefix:@"9.1"];
    if (v91) {
        SGLog(@"session: Spotify %@, keeping the session with the auth hooks alone", spotify);
    }
    if (hasMethods(@"SPTAuthSessionImplementation", @[@"logout", @"logoutWithReason:", @"callSessionDidLogoutOnDelegateWithReason:",
                                                      @"logWillLogoutEventWithLogoutReason:", @"destroy"])) {
        %init(SessionAuth);
        SGLog(@"session: auth hooks on");
    } else {
        SGLog(@"session: no auth session class to answer for");
    }
    if (v91) return;
    if (hasMethods(@"_TtC24Connectivity_SessionImpl18SessionServiceImpl",
                   @[@"automatedLogoutThenLogin", @"userInitiatedLogout", @"sessionDidLogout:withReason:"])) {
        %init(SessionConnectivity);
    }
    if (hasMethods(@"_TtC22Authentication_AuthAPIP33_51216C0E0622094D354255A3124BC44D22OauthAccessTokenBridge",
                   @[@"expiresAt", @"setExpiresAt:", @"init"])) {
        %init(SessionOAuth);
    }
    if (hasMethods(@"ARTWebSocketTransport", @[@"webSocket:didReceiveMessage:", @"webSocket:didFailWithError:"])) {
        %init(SessionAbly);
    }
}
