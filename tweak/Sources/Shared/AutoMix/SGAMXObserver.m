// Wakes on every player-state change and hands the playing/up-next pair to the transition watcher.
// It reads the state the mod already publishes (Shared/Player/PlayerState.x), so AutoMix adds no
// second hook on Spotify's player.
#import "SGAMXAutoMix.h"
#import "Core/SGCore.h"
#import "Headers/SPTPlayer.h"

BOOL SGAMXEnabled(void) {
    return SGFlag(SGKeyAutoMixEnabled, NO);
}

@implementation SGAMXObserver {
    SGAMXTransitionWatcher *_watcher;
    SGAutoMixWatch *_watch;
}

+ (instancetype)shared {
    static SGAMXObserver *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [self new]; });
    return shared;
}

- (instancetype)init {
    if ((self = [super init])) {
        _watcher = [SGAMXTransitionWatcher new];
        _watch = [SGAutoMixWatch new];
    }
    return self;
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (!SGAMXEnabled()) return;
    // The watch follows the playing pair; it is what the debug log and a future UI read.
    _watch.context = SGURIString(state.contextURI);
    _watch.track = SGURIString(state.track.URI);
    [_watch playerStateDidChange:state];
    [_watcher playerStateDidChange:state];
}

@end

// Settings are read at launch (docs/tweaks.md), like every other switch of the mod.
__attribute__((constructor)) static void SGAMXStart(void) {
    if (!SGAMXEnabled()) return;
    SGAddPlayerStateObserver(SGAMXObserver.shared);
    SGLog(@"AutoMix: watching the player");
}
