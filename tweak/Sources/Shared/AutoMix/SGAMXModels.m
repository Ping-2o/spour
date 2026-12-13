// The AutoMix models that are not the playing track: a synthetic queue entry, a deferred Esperanto
// lifetime, and a watch on one context/track pair.
#import "SGAMXAutoMix.h"
#import "Core/SGCore.h"
#import "Headers/SPTPlayer.h"

@implementation SGAMXSyntheticTrack

+ (instancetype)trackWithURI:(id)URI title:(NSString *)title artist:(NSString *)artist {
    SGAMXSyntheticTrack *track = [self new];
    track.URI = URI;
    track.trackTitle = title;
    track.artistName = artist;
    track.UID = [URI isKindOfClass:NSString.class] ? URI : [URI description];
    return track;
}

@end

@implementation SGAMXDeferredLifetime

- (void)cancel {
    if (self.cancelled) return;
    self.cancelled = YES;
    [self.inner cancel];
    self.inner = nil;
}

@end

@implementation SGAutoMixWatch {
    BOOL _matched;
}

- (void)start {
    SGAddPlayerStateObserver(self);
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    NSString *context = SGURIString(state.contextURI);
    NSString *track = SGURIString(state.track.URI);
    BOOL match = (!self.context.length || [context isEqualToString:self.context]) &&
                 (!self.track.length || [track isEqualToString:self.track]);
    if (match == _matched) return;
    _matched = match;
    if (!match) return;
    SGLog(@"AutoMix: watching %@ in %@", track, context);
    if (self.changed) self.changed();
}

@end
