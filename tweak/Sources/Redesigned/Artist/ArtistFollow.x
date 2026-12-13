// Whether the user follows the page's artist, read from Spotify's collection state (following saves the
// artist to the collection) rather than the Follow button, whose only state is its localized title.
// The provider is the one Spotify's own code uses, kept weakly.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Artist.h"

@protocol SGRCollectionState <NSObject>
+ (id)saved;
- (BOOL)contains:(id)state;
- (NSInteger)rawValue;
@end

@protocol SGRCollectionStateProvider <NSObject>
- (id)subscribeCollectionStateForURL:(NSURL *)url completion:(void (^)(id state, NSError *error))completion;
@end

static __weak id sg_provider;

// Called from wherever Spotify reaches for its provider, any thread.
static void keepProvider(id provider) {
    if (!provider || ![provider respondsToSelector:@selector(subscribeCollectionStateForURL:completion:)]) return;
    static NSMutableSet<NSString *> *logged;
    @synchronized (NSObject.class) {
        if (provider == sg_provider) return;
        sg_provider = provider;
        if (!logged) logged = [NSMutableSet set];
        NSString *name = NSStringFromClass([provider class]);
        if ([logged containsObject:name]) return;
        [logged addObject:name];
    }
    SGLog(@"redesign artist: collection state from %@", NSStringFromClass([provider class]));
}

static __weak id sg_platform;

static id currentProvider(void) {
    id provider;
    @synchronized (NSObject.class) {
        provider = sg_provider;
    }
    if (!provider && [sg_platform respondsToSelector:@selector(stateProvider)]) {
        provider = [sg_platform performSelector:@selector(stateProvider)];
        keepProvider(provider);
    }
    return provider;
}

%hook _TtC23Collection_PlatformImpl22CollectionPlatformImpl
- (id)stateProvider {
    id provider = %orig;
    sg_platform = self;
    keepProvider(provider);
    return provider;
}
%end

%hook _TtC26AlignedCuration_CommonImpl21ACUCollectionPlatform
- (id)stateProvider {
    id provider = %orig;
    keepProvider(provider);
    return provider;
}
%end

%hook _TtC23Collection_PlatformImpl35CollectionPlatformStateProviderImpl
- (id)subscribeCollectionStateForURL:(id)url completion:(id)completion {
    keepProvider(self);
    return %orig;
}
- (id)subscribeCollectionStateForURLs:(id)urls completion:(id)completion {
    keepProvider(self);
    return %orig;
}
- (id)subscribeCollectionStateForURL:(id)url inContextURL:(id)context completion:(id)completion {
    keepProvider(self);
    return %orig;
}
- (id)subscribeCollectionStateForURLs:(id)urls inContextURL:(id)context completion:(id)completion {
    keepProvider(self);
    return %orig;
}
%end

%hook _TtC26AlignedCuration_CommonImpl25ACUEsperantoStateProvider
- (id)subscribeCollectionStateForURL:(id)url completion:(id)completion {
    keepProvider(self);
    return %orig;
}
- (id)subscribeCollectionStateForURLs:(id)urls completion:(id)completion {
    keepProvider(self);
    return %orig;
}
- (id)subscribeCollectionStateForURL:(id)url inContextURL:(id)context completion:(id)completion {
    keepProvider(self);
    return %orig;
}
- (id)subscribeCollectionStateForURLs:(id)urls inContextURL:(id)context completion:(id)completion {
    keepProvider(self);
    return %orig;
}
%end

#pragma mark - one subscription per page

// Held by the page, so the subscription ends with it.
@interface SGRFollowWatch : NSObject
@property (nonatomic, copy) NSURL *uri;
@property (nonatomic, strong) id token;
@property (nonatomic) BOOL subscribed;
@property (nonatomic) NSInteger following;   // -1 until the first state arrives
@property (nonatomic, copy) void (^changed)(void);
@end

@implementation SGRFollowWatch
- (void)dealloc {
    if ([_token respondsToSelector:@selector(cancel)]) [_token cancel];
}
@end

static char kWatchKey;

// The artist the page is for, from Spotify's side of it: the page controller's URI when it has one, else
// the header's ⋯, Components.UI.ContextMenuButton-<artist id>. The artist's name is read where the header
// draws it. `told` keeps what was last logged, so a page opening once says it once.
@interface SGRArtistSpotifySide : NSObject
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, strong) NSURL *uri;
@property (nonatomic, copy) NSString *told;
@property (nonatomic) BOOL answered;   // YES once the URI is known
- (NSURL *)readPage:(UIView *)page more:(NSString *)moreIdentifier;
@end

@implementation SGRArtistSpotifySide

static char kTitleKey;

- (NSString *)nameOnPage:(UIView *)page {
    UIView *title = SGRFindByIdentifier(page, @"Encore.AdaptiveTitle", &kTitleKey);
    __block NSString *name = nil;
    if (title) {
        SGForEachView(title, ^(UIView *v) {
            if (!name && [v isKindOfClass:UILabel.class]) name = ((UILabel *)v).text;
        });
    }
    return name.length ? name : nil;
}

- (NSURL *)readPage:(UIView *)page more:(NSString *)moreIdentifier {
    if (!_artist) _artist = [self nameOnPage:page];
    if (!_uri) {
        for (UIResponder *responder = page; responder; responder = responder.nextResponder) {
            if (![responder isKindOfClass:UIViewController.class] || ![responder respondsToSelector:@selector(spt_pageURI)]) continue;
            id uri = [(id)responder performSelector:@selector(spt_pageURI)];
            if ([uri isKindOfClass:NSURL.class] && [[uri absoluteString] hasPrefix:@"spotify:artist:"]) {
                _uri = uri;
                break;
            }
        }
    }
    if (!_uri) {
        NSString *prefix = @"Components.UI.ContextMenuButton-";
        NSString *identifier = [moreIdentifier hasPrefix:prefix] ? [moreIdentifier substringFromIndex:prefix.length] : nil;
        NSCharacterSet *base62 = [NSCharacterSet alphanumericCharacterSet].invertedSet;
        if (identifier.length == 22 && [identifier rangeOfCharacterFromSet:base62].location == NSNotFound) {
            _uri = [NSURL URLWithString:[@"spotify:artist:" stringByAppendingString:identifier]];
        }
    }
    _answered = _uri != nil;
    if (_uri && ![_told isEqualToString:_uri.absoluteString]) {
        _told = _uri.absoluteString;
        SGLog(@"redesign artist: Spotify side %@ (%@)", _told, _artist ?: @"no name");
    }
    return _uri;
}

@end

static NSURL *artistURI(UIView *page, NSString *moreIdentifier) {
    static char kSideKey;
    SGRArtistSpotifySide *side = objc_getAssociatedObject(page, &kSideKey);
    if (!side) {
        side = [SGRArtistSpotifySide new];
        objc_setAssociatedObject(page, &kSideKey, side, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return [side readPage:page more:moreIdentifier];
}

static void subscribe(SGRFollowWatch *watch, id provider) {
    Class stateClass = NSClassFromString(@"SPTCollectionPlatformState");
    if (![stateClass respondsToSelector:@selector(saved)]) return;
    id saved = [(Class<SGRCollectionState>)stateClass saved];
    __weak SGRFollowWatch *weakWatch = watch;
    NSURL *uri = watch.uri;
    watch.subscribed = YES;
    SGLog(@"redesign artist: follow subscribes for %@ on %@", uri.absoluteString, NSStringFromClass([provider class]));
    watch.token = [(id<SGRCollectionStateProvider>)provider subscribeCollectionStateForURL:uri completion:^(id state, NSError *error) {
        if (error || ![state respondsToSelector:@selector(contains:)]) {
            SGLog(@"redesign artist: follow state for %@ unreadable: %@ %@", uri.absoluteString, [state class], error);
            return;
        }
        NSInteger raw = [state respondsToSelector:@selector(rawValue)] ? [(id<SGRCollectionState>)state rawValue] : -1;
        BOOL following = [(id<SGRCollectionState>)state contains:saved];
        dispatch_async(dispatch_get_main_queue(), ^{
            SGRFollowWatch *current = weakWatch;
            if (!current || current.following == following) return;
            SGLog(@"redesign kit: follow state %ld for %@", (long)raw, uri.absoluteString);
            current.following = following;
            if (current.changed) current.changed();
        });
    }];
}

BOOL SGRArtistFollowing(UIView *page, NSString *moreIdentifier, BOOL *following, void (^changed)(void)) {
    if (!page) return NO;
    SGRFollowWatch *watch = objc_getAssociatedObject(page, &kWatchKey);
    if (!watch) {
        NSURL *uri = artistURI(page, moreIdentifier);
        if (!uri) {
            static __weak UIView *loggedPage;
            if (loggedPage != page) {
                loggedPage = page;
                SGLog(@"redesign artist: follow has no artist URI, more is %@", moreIdentifier);
            }
            return NO;
        }
        watch = [SGRFollowWatch new];
        watch.uri = uri;
        watch.following = -1;
        objc_setAssociatedObject(page, &kWatchKey, watch, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    watch.changed = changed;
    id provider = watch.subscribed ? nil : currentProvider();
    if (provider) subscribe(watch, provider);
    if (watch.following < 0) return NO;
    if (following) *following = watch.following == 1;
    return YES;
}

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"SPTCollectionPlatformState",
                        @"_TtC23Collection_PlatformImpl22CollectionPlatformImpl",
                        @"_TtC23Collection_PlatformImpl35CollectionPlatformStateProviderImpl"]);
}
