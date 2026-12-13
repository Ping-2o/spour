#import "SGStatsWatcher.h"
#import "SGStatsPlay.h"
#import "SGStatsStore.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/ArtistBlock/ArtistBlock.h"
#import "Core/SGLog.h"
#import <QuartzCore/QuartzCore.h>

// A track played again this soon after keeps its row.
static const int64_t kMergeWindow = 600;
// What one sample may add: a longer gap was a pause, a call, or the app in the background.
static const NSTimeInterval kLongestCredit = 15.0;
// How often a growing row is written back, rather than on every tick.
static const NSTimeInterval kUpdateEvery = 15.0;

@interface SGStatsWatcher () <SGPlayerStateObserver>
@property (nonatomic, strong) SGStatsPlay *play;
@property (nonatomic, strong) SPTPlayerState *state;
@property (nonatomic, strong) NSTimer *ticker;
@property (nonatomic) NSTimeInterval sampledAt;
@property (nonatomic) NSTimeInterval updatedAt;
@end

@implementation SGStatsWatcher

+ (instancetype)shared {
    static SGStatsWatcher *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [SGStatsWatcher new]; });
    return shared;
}

- (void)start {
    SGAddPlayerStateObserver(self);
}

// What the current state adds to the play: the wall time since the last sample while it played.
- (void)sample {
    NSTimeInterval now = CACurrentMediaTime();
    NSTimeInterval elapsed = self.sampledAt > 0 ? now - self.sampledAt : 0;
    self.sampledAt = now;
    if (elapsed <= 0) return;
    SPTPlayerState *state = self.state;
    SGStatsPlay *play = self.play;
    if (!play || !state.isPlaying || state.isPaused) return;
    elapsed = MIN(elapsed, kLongestCredit);
    play.listenedMs += (int64_t)(elapsed * 1000);
    if (play.durationMs > 0) play.listenedMs = MIN(play.listenedMs, play.storedMs + play.durationMs);

    SGStatsStore *store = SGStatsStore.shared;
    if (play.written) {
        if (now - self.updatedAt < kUpdateEvery) return;
        self.updatedAt = now;
        [store updatePlay:play];
    } else if ([play qualifies]) {
        [store writePlay:play];
        self.updatedAt = now;
    }
}

- (void)finish {
    [self sample];
    SGStatsPlay *play = self.play;
    if (play) {
        SGStatsStore *store = SGStatsStore.shared;
        if (play.written) [store updatePlay:play];
        else if ([play qualifies]) [store writePlay:play];
    }
    self.play = nil;
}

- (void)beginWith:(SPTPlayerState *)state {
    SPTPlayerTrack *track = state.track;
    NSString *uri = SGURIString(track.URI);
    if (!uri.length) return;

    SGStatsPlay *play = [SGStatsPlay new];
    play.track = uri;
    play.title = track.trackTitle;
    play.artists = SGArtistsOfTrack(track);
    play.context = SGURIString(state.contextURI);
    play.kind = SGStatsKindOfURI(uri);
    play.local = [uri hasPrefix:@"spotify:local:"];
    play.durationMs = state.duration > 0 ? (int64_t)(state.duration * 1000) : 0;

    int64_t now = (int64_t)NSDate.date.timeIntervalSince1970;
    int64_t position = state.position > 0 ? (int64_t)(state.position * 1000) : 0;
    play.started = now - position / 1000;
    play.zone = [NSTimeZone.localTimeZone secondsFromGMTForDate:[NSDate dateWithTimeIntervalSince1970:play.started]];

    int64_t row = [SGStatsStore.shared rowForTrack:uri started:play.started within:kMergeWindow];
    if (row > 0) {
        play.row = row;
        play.written = YES;
        play.counted = YES;
        play.storedMs = [SGStatsStore.shared msOfRow:row];
        play.listenedMs = play.storedMs;
    }
    self.play = play;
    self.sampledAt = CACurrentMediaTime();
    self.updatedAt = 0;
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (!SGStatsKeeping()) {
        [self finish];
        [self.ticker invalidate];
        self.ticker = nil;
        self.state = state;
        return;
    }
    [self sample];
    NSString *before = SGURIString(self.state.track.URI);
    NSString *after = SGURIString(state.track.URI);
    self.state = state;

    if (![before isEqualToString:after]) {
        [self finish];
        if (after.length) [self beginWith:state];
    }

    if (state.isPlaying && !state.isPaused && self.play) {
        if (!self.ticker) {
            __weak SGStatsWatcher *weak = self;
            self.ticker = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer) {
                [weak sample];
            }];
            [NSRunLoop.mainRunLoop addTimer:self.ticker forMode:NSRunLoopCommonModes];
        }
    } else {
        [self.ticker invalidate];
        self.ticker = nil;
    }
}

@end

void SGStatsStart(void) {
    [SGStatsWatcher.shared start];
}

__attribute__((constructor)) static void SGStatsStartAtLaunch(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        SGStatsStart();
    });
}
