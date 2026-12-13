// Web player: the player watcher (SGWebPlayerWatch.h).
#import "SGWebPlayerWatch.h"
#import "SGWebPlayerState.h"
#import "SGWebPlayerEngine.h"
#import "WebPlayer.h"
#import "Core/SGCore.h"

static SGWebPlayerWatch *sgWatch;

@implementation SGWebPlayerWatch

+ (instancetype)init {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sgWatch = [SGWebPlayerWatch new];
        SGAddPlayerStateObserver(sgWatch);
    });
    return sgWatch;
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (!state) return;
    SGWebPlayerSnapshot *snapshot = [SGWebPlayerState() copy];
    SPTPlayerTrack *track = state.track;
    if (track.trackTitle.length) snapshot.title = track.trackTitle;
    if (track.artistName.length) snapshot.artist = track.artistName;
    snapshot.position = state.position;
    snapshot.duration = state.duration;
    snapshot.paused = state.isPaused;
    snapshot.mark = SGWebPlayerHost();
    NSMutableArray<NSString *> *next = [NSMutableArray array];
    // SPTPlayerTrack is Spotify's, resolved at runtime: a class literal would be a hard link reference.
    Class trackClass = NSClassFromString(@"SPTPlayerTrack");
    for (id item in state.future) {
        if (!trackClass || ![item isKindOfClass:trackClass]) continue;
        NSString *title = [(SPTPlayerTrack *)item trackTitle];
        if (title.length) [next addObject:title];
        if (next.count >= 8) break;
    }
    snapshot.nextLines = next;
    snapshot.upNext = snapshot.upNext && next.count > 0;
    SGWebPlayerSetState(snapshot);
    SGWebPlayerPostChange();
    [NSNotificationCenter.defaultCenter postNotificationName:SGWebPlayerBeatNotification object:nil];
    if (SGWebPlayerRunning()) SGWebPlayerSendState();
}

- (void)playerDidReport:(NSDictionary *)report {
    NSString *command = report[@"command"];
    if (![command isKindOfClass:NSString.class]) return;
    id<SPTPlayer> player = SGPlayer();
    if (!player) return;
    id value = report[@"value"];
    if ([command isEqualToString:@"play"]) {
        [player resume:nil];
    } else if ([command isEqualToString:@"pause"]) {
        [player pause:nil];
    } else if ([command isEqualToString:@"next"]) {
        [player skipToNextTrackWithOptions:nil];
    } else if ([command isEqualToString:@"previous"]) {
        [player skipToPreviousTrackWithOptions:nil];
    } else if ([command isEqualToString:@"seek"] && [value isKindOfClass:NSNumber.class]) {
        [player seekTo:[value doubleValue]];
    } else if ([command isEqualToString:@"shuffle"]) {
        BOOL on = [value isKindOfClass:NSNumber.class] ? [value boolValue] : !player.state.options.shufflingContext;
        [player setShufflingContext:on];
        SGSetEnabled(SGKeyWebPlayerShuffle, on);
    } else if ([command isEqualToString:@"repeat"]) {
        NSInteger mode = [value isKindOfClass:NSNumber.class] ? [value integerValue] : 0;
        [player setRepeatingContext:mode == 1];
        [player setRepeatingTrack:mode == 2];
    }
}

@end
