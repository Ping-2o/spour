#import "SGAutoMixInfoView.h"
#import "SGAMXAutoMix.h"
#import "SGAutoMixCrossfade.h"
#import "SGAutoMixLoader.h"
#import "Core/SGCore.h"
#import "Headers/SPTPlayer.h"

@implementation SGAutoMixInfoView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.05];
        self.layer.cornerRadius = 12;
        self.layer.cornerCurve = kCACornerCurveContinuous;

        _label = [UILabel new];
        _label.numberOfLines = 0;
        _label.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightRegular];
        _label.textColor = [UIColor colorWithWhite:1 alpha:0.75];
        [self addSubview:_label];

        _player = [UIView new];
        _player.backgroundColor = [UIColor colorWithRed:0.98 green:0.45 blue:0.55 alpha:1];
        _player.layer.cornerRadius = 4;
        [self addSubview:_player];

        [self refresh];
    }
    return self;
}

- (void)dealloc {
    [_timer invalidate];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_timer invalidate];
    _timer = nil;
    if (!self.window) return;
    __weak SGAutoMixInfoView *weakSelf = self;
    _timer = [NSTimer timerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer) {
        [weakSelf refresh];
    }];
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
}

- (void)refresh {
    NSString *reason = nil;
    BOOL ready = SGAutoMixReady(&reason);
    SPTPlayerState *state = SGPlayerState();
    NSString *playing = state.track.trackTitle ?: @"-";
    id next = state.future.firstObject;
    SPTPlayerTrack *nextTrack = [next isKindOfClass:NSClassFromString(@"SPTPlayerTrack")] ? next : nil;
    SGAMXSyntheticTrack *synthetic = nextTrack ? [SGAMXSyntheticTrack trackWithURI:nextTrack.URI
                                                                           title:nextTrack.trackTitle
                                                                          artist:nextTrack.artistName] : nil;
    NSString *upNext = synthetic ? [NSString stringWithFormat:@"%@ – %@", synthetic.trackTitle, synthetic.artistName] : @"-";
    NSString *crossfade = [SGAutoMixCrossfade shared].applied > 0
        ? [NSString stringWithFormat:@"%ld ms", (long)[SGAutoMixCrossfade shared].applied] : @"Spotify's";
    NSString *plan = [NSUserDefaults.standardUserDefaults stringForKey:SGKeyAutoMixLastPlan];
    _label.text = [NSString stringWithFormat:
        @"AutoMix %@ · planner %@\n%@ → %@\ncrossfade %@ · plan %@",
        SGAMXEnabled() ? @"on" : @"off",
        ready ? @"ready" : (reason ?: @"unavailable"),
        playing, upNext, crossfade, plan.length ? @"kept" : @"none"];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat inset = 12;
    _player.frame = CGRectMake(self.bounds.size.width - inset - 8, inset, 8, 8);
    _label.frame = CGRectMake(inset, inset, self.bounds.size.width - inset * 2 - 16, self.bounds.size.height - inset * 2);
}

@end
