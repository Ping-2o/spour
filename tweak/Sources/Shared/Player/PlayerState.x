// PlayerState.h names the hooks and why they are the ones.
#import <os/lock.h>
#import "Core/SGCore.h"
#import "PlayerState.h"

NSString *SGURIString(id uri) {
    if ([uri isKindOfClass:NSString.class]) return uri;
    if ([uri isKindOfClass:NSURL.class]) return ((NSURL *)uri).absoluteString;
    return nil;
}

static NSHashTable<id<SGPlayerStateObserver>> *sg_stateObservers;
// Guards sg_stateObservers: observers are added from several threads while the main thread reads
// them, and NSHashTable is not thread-safe.
static os_unfair_lock sg_stateObserversLock = OS_UNFAIR_LOCK_INIT;
static SPTPlayerState *sg_playerState;
static NSString *sg_stateKey;
// Set once the now playing platform has reported; the mod's own observer on the player stands down.
static BOOL sg_platformReported = NO;
// The first player the app adds an observer to, held weakly: the commands the mod sends go through it.
static __weak id sg_player;

// Made once, so two threads racing the first add cannot each make a table and lose one set.
static NSHashTable<id<SGPlayerStateObserver>> *stateObservers(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ sg_stateObservers = [NSHashTable weakObjectsHashTable]; });
    return sg_stateObservers;
}

void SGAddPlayerStateObserver(id<SGPlayerStateObserver> observer) {
    if (!observer) return;
    os_unfair_lock_lock(&sg_stateObserversLock);
    [stateObservers() addObject:observer];
    os_unfair_lock_unlock(&sg_stateObserversLock);
}

SPTPlayerState *SGPlayerState(void) {
    return sg_playerState;
}

id<SPTPlayer> SGPlayer(void) {
    return sg_player;
}

// What an observer is told about; the state object itself is new with every position report.
static NSString *keyOf(SPTPlayerState *state) {
    SPTPlayerOptions *options = [state respondsToSelector:@selector(options)] ? state.options : nil;
    BOOL shuffling = [options respondsToSelector:@selector(shufflingContext)] && options.shufflingContext;
    return [NSString stringWithFormat:@"%@|%@|%d%d%d%d", SGURIString(state.track.URI), SGURIString(state.contextURI),
            state.isPaused, state.isPlaying, [state respondsToSelector:@selector(isLoading)] && state.isLoading, shuffling];
}

static void publish(SPTPlayerState *state) {
    sg_playerState = state;
    NSString *key = keyOf(state);
    if ([key isEqualToString:sg_stateKey]) return;
    sg_stateKey = key;
    // A snapshot, taken under the lock, then handed out on the main thread: an observer added
    // meanwhile is either in it or told the next time, never lost mid-enumeration.
    os_unfair_lock_lock(&sg_stateObserversLock);
    NSArray *observers = stateObservers().allObjects;
    os_unfair_lock_unlock(&sg_stateObserversLock);
    for (id<SGPlayerStateObserver> observer in observers) [observer playerStateDidChange:state];
}

static void report(id state, BOOL platform) {
    if (![state isKindOfClass:objc_getClass("SPTPlayerState")]) return;
    dispatch_block_t apply = ^{
        if (platform) sg_platformReported = YES;
        else if (sg_platformReported) return;
        publish(state);
    };
    if (NSThread.isMainThread) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

@interface SGPlayerObserver : NSObject
@end

@implementation SGPlayerObserver
- (void)player:(id)player stateDidChange:(id)state {
    report(state, NO);
}
@end

static SGPlayerObserver *sg_ownObserver;

%hook _TtC23NowPlaying_PlatformImpl28StatefulPlayerImplementation
- (void)player:(id)player stateDidChange:(id)state {
    %orig;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SGLog(@"player state: from %@, a %@, on the main thread %d", [player class], [state class], NSThread.isMainThread);
    });
    report(state, YES);
}
%end

// Observers are added from several threads as the app starts; the first player seen is the one
// watched, the way KaraokeSource.x takes the first player the app asks.
%hook SPTEsperantoPlayer
- (void)addPlayerObserver:(id)observer {
    %orig;
    id player = self;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            sg_player = player;
            sg_ownObserver = [SGPlayerObserver new];
            [(id<SPTPlayer>)player addPlayerObserver:sg_ownObserver];
            id state = [player respondsToSelector:@selector(state)] ? [(id<SPTPlayer>)player state] : nil;
            if (state) report(state, NO);
        });
    });
}
%end

%ctor {
    %init;
    SGRequireClasses(@[@"_TtC23NowPlaying_PlatformImpl28StatefulPlayerImplementation", @"SPTEsperantoPlayer", @"SPTPlayerState"]);
}
