// Spoof Premium, part two: the product state itself. The UCS response Premium.m rewrites is only one
// of the ways the account's flags reach the app -- it also has a bundled configuration, its cached
// copy on disk, and the product state it holds in memory, and that last one is what playback and the
// screens actually consult. Rewriting the response alone left the app free wherever its product state
// came from anywhere else, which is what "Spoof Premium does nothing" looks like.
//
// So the product state is answered here at its own getters, the way EeveeSpotifyReincarnated does it
// (EeveePremiumForce.x.swift): SPTCoreProductState answers a Premium account's values whatever put
// them there, and SPTAdsProductState says ads are off. The getters are the one place every path goes
// through -- response, bundled config, disk cache or push all end in this object -- so agreeing with
// the app here does not depend on knowing which one it was.
//
// The switch is the same one Premium.m reads (SGKeyFakePremium); the two files are the halves of it.
//
// EeveeSpotify ships this with the per-key getters on and the whole-dictionary rewrite off (its
// enableDirectGetters / enableDictRewrite): a dictionary reader keeps the app's own values, and only
// the keys the app asks for by name are answered. That is the pair kept here.
#import "Core/SGCore.h"
#import "AdBlock.h"
#import <objc/runtime.h>

#pragma mark - what a Premium account answers

static NSString *oneYearFromNow(void) {
    static NSString *value;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSISO8601DateFormatter *formatter = [NSISO8601DateFormatter new];
        formatter.timeZone = [NSTimeZone timeZoneWithAbbreviation:@"UTC"];
        NSDate *date = [NSCalendar.currentCalendar dateByAddingUnit:NSCalendarUnitYear value:1 toDate:NSDate.date options:0];
        value = [formatter stringFromDate:date];
    });
    return value;
}

// The keys the app reads by name, and what a Premium account answers for each. The product state is a
// dictionary of strings, so its booleans are "0" and "1".
static NSString *forcedString(NSString *key) {
    // Premium, and what it is called.
    if ([key isEqualToString:@"type"] || [key isEqualToString:@"catalogue"] || [key isEqualToString:@"product"]
        || [key isEqualToString:@"player-license"] || [key isEqualToString:@"player-license-v2"]) return @"premium";
    if ([key isEqualToString:@"name"]) return @"Spotify Premium";
    if ([key isEqualToString:@"financial-product"]) return @"pr:premium,tc:0";

    // No ads.
    if ([key isEqualToString:@"ads"] || [key isEqualToString:@"ab-ad-player-targeting"]
        || [key isEqualToString:@"allow-advertising-id-transmission"]
        || [key isEqualToString:@"audio-ad-frequency"] || [key isEqualToString:@"video-ad-frequency"]) return @"0";
    if ([key isEqualToString:@"restrict-advertising-id-transmission"]) return @"1";
    if ([key isEqualToString:@"ad-formats"]) return @"";

    // What a Premium account may do.
    if ([key isEqualToString:@"on-demand"] || [key isEqualToString:@"unrestricted"] || [key isEqualToString:@"shuffle-eligible"]
        || [key isEqualToString:@"high-bitrate"] || [key isEqualToString:@"can_use_superbird"]
        || [key isEqualToString:@"is-eligible-premium-unboxing"] || [key isEqualToString:@"nft-disabled"]) return @"1";

    // Off, where Premium has it off.
    if ([key isEqualToString:@"shuffle"] || [key isEqualToString:@"shuffle-mode"]
        || [key isEqualToString:@"pick-and-shuffle"]) return @"0";

    // Nothing restricts the stream.
    if ([key isEqualToString:@"streaming-rules"] || [key isEqualToString:@"previous-streaming-rules"]) return @"";

    // Dates ahead of now, so nothing reads as expired.
    if ([key isEqualToString:@"subscription-enddate"] || [key isEqualToString:@"product-expiry"]) return oneYearFromNow();
    if ([key isEqualToString:@"trial-ends-at"] || [key isEqualToString:@"current-period-end"]) return @"9999999999";

    // Keys the server pushes to make the app log itself out, answered as a good session.
    if ([key isEqualToString:@"forced_logout"] || [key isEqualToString:@"forced_logout_abroad_since"]
        || [key isEqualToString:@"force_logout"]) return @"";
    if ([key isEqualToString:@"logout_required"] || [key isEqualToString:@"session_invalidated"]) return @"0";

    return nil;
}

#pragma mark - the hooks

%group PremiumForceCoreState

%hook SPTCoreProductState
// The keys asked for one at a time, which is how the player and the screens read them.
- (NSString *)stringForKey:(NSString *)key {
    NSString *forced = forcedString(key);
    // The first few reads are logged, so one launch says whether the app consults this object at all
    // and whether the keys that matter are being answered -- the thing that decides Spoof Premium.
    if (forced) {
        static NSMutableSet<NSString *> *seen;
        static dispatch_once_t once;
        dispatch_once(&once, ^{ seen = [NSMutableSet set]; });
        @synchronized (seen) {
            if (seen.count < 12 && ![seen containsObject:key]) {
                [seen addObject:key];
                SGLog(@"premium: %@ read as %@ (was %@)", key, forced, %orig(key));
            }
        }
    }
    return forced ?: %orig(key);
}

- (id)objectForKeyedSubscript:(NSString *)key {
    return forcedString(key) ?: %orig(key);
}
%end

%end

%group PremiumForceAdsState

// Whether the app may show ads at all.
%hook SPTAdsProductState
- (BOOL)adsEnabled { return NO; }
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

void SGStartPremiumForce(void) {
    if (!SGFlag(SGKeyFakePremium, YES)) return;
    // Each class answers for itself: a selector that is not there on one of them must not take the
    // other's hook with it. That was the shape of an earlier version, and one wrong name would have
    // left Spoof Premium doing nothing at all while the log said the switch was on.
    BOOL core = hasMethods(@"SPTCoreProductState", @[@"stringForKey:", @"objectForKeyedSubscript:"]);
    BOOL adsState = hasMethods(@"SPTAdsProductState", @[@"adsEnabled"]);
    if (core) {
        %init(PremiumForceCoreState);
        SGLog(@"premium: answering the product state as a Premium account's");
    } else {
        SGLog(@"premium: SPTCoreProductState has no readable keys here; Spoof Premium is response-only");
    }
    if (adsState) {
        %init(PremiumForceAdsState);
    }
}
