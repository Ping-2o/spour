// The view, the ticker and the card of the Vibrations preview.
#import "VibrationsScene.h"
#import "Haptics.h"

@interface SGVibrationsScene ()
@property (nonatomic, strong) SGVibrationsRenderer *renderer;
- (void)sg_draw;
@end

@interface SGVibrationsTicker ()
@property (nonatomic, readonly) SGVibrationsStage *stage;
@end

@implementation SGVibrationsTicker {
    __weak SGVibrationsScene *_scene;
    SGVibrationsStage *_stage;
    CADisplayLink *_link;
    CFTimeInterval _lastTime;
}

- (instancetype)initWithScene:(SGVibrationsScene *)scene {
    if (!(self = [super init])) return nil;
    _scene = scene;
    _stage = [SGVibrationsStage new];
    return self;
}

- (SGVibrationsStage *)stage { return _stage; }

- (void)dealloc { [_link invalidate]; }

- (void)start {
    if (_link) return;
    _lastTime = 0;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
    // A preview does not need every frame of a 120 Hz screen, and asking for 60 leaves the
    // system free to give other animations their rate.
    _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 120, 60);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)stop {
    [_link invalidate];
    _link = nil;
    _lastTime = 0;
}

- (void)tick:(CADisplayLink *)link {
    CFTimeInterval now = link.timestamp;
    CFTimeInterval step = _lastTime ? now - _lastTime : 0;
    _lastTime = now;
    if (self.paused || CGRectIsEmpty(self.visibleRect) || !_scene) return;
    SGVibrationsLook look = self.look ? self.look() : SGVibrationsLookMake(0.9f, 120, 1.1f, 2, 3, YES);
    NSUInteger hits = self.hits ? self.hits() : 0;
    float level = self.level ? self.level() : 0;
    [_stage step:step level:level hits:hits look:look accent:self.accent reduceMotion:UIAccessibilityIsReduceMotionEnabled()];
    [_scene sg_draw];
}

@end

@implementation SGVibrationsScene {
    SGVibrationsTicker *_ticker;
    UIColor *_accent;
    BOOL _paused;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.userInteractionEnabled = YES;
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = @"Vibrations preview";
    self.accessibilityHint = @"Tap it to feel button taps";
    _renderer = [SGVibrationsRenderer new];
    _ticker = [[SGVibrationsTicker alloc] initWithScene:self];
    _ticker.accent = UIColor.whiteColor;
    _ticker.look = ^SGVibrationsLook { return SGVibrationsLookMake(0.9f, 120, 1.1f, 2, 3, YES); };
    _ticker.hits = ^NSUInteger {
        NSUInteger hits = 0;
        SGVibrationsLive(NULL, NULL, &hits);
        return hits;
    };
    _ticker.level = ^float {
        float level = 0;
        SGVibrationsLive(&level, NULL, NULL);
        return level;
    };
    _ticker.tapped = ^{
        SGPlayFeedback(SGFeedbackAdd);
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"Following the song");
    };
    [_ticker start];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
    return self;
}

- (SGVibrationsStage *)stage { return _ticker.stage; }
- (SGVibrationsTicker *)ticker { return _ticker; }

- (UIColor *)accent { return _accent; }

- (void)setAccent:(UIColor *)accent {
    _accent = accent;
    _ticker.accent = accent ?: UIColor.whiteColor;
}

- (BOOL)isPaused { return _paused; }

- (void)setPaused:(BOOL)paused {
    _paused = paused;
    _ticker.paused = paused;
}

- (void)setVisibleRect:(CGRect)visibleRect {
    _ticker.visibleRect = visibleRect;
}

- (CGRect)visibleRect { return _ticker.visibleRect; }

- (void)layoutSubviews {
    [super layoutSubviews];
    [self.stage resize:self.bounds.size];
    if (!self.window) {
        _ticker.visibleRect = CGRectZero;
    } else {
        CGRect inWindow = [self convertRect:self.bounds toView:self.window];
        _ticker.visibleRect = CGRectIntersection(inWindow, self.window.bounds);
    }
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [_ticker start];
    else [_ticker stop];
    [self setNeedsLayout];
}

- (void)dealloc {
    [_ticker stop];
}

- (void)sg_draw {
    [self.renderer render:self.stage accent:self.accent inLayer:self.layer];
}

- (void)tapped:(UITapGestureRecognizer *)tap {
    [self tap];
}

- (void)tap {
    [self.stage tap];
    if (_ticker.tapped) _ticker.tapped();
    [self sg_draw];
}

@end

@implementation SGVibrationsCardView {
    SGVibrationsScene *_scene;
    CGFloat _height;
}

- (instancetype)initWithScene:(SGVibrationsScene *)scene {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _scene = scene;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
    self.layer.cornerRadius = 16;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    [self addSubview:scene];
    return self;
}

- (CGSize)intrinsicContentSize {
    return CGSizeMake(UIViewNoIntrinsicMetric, _height > 0 ? _height : 150);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self placeScene];
}

- (void)placeScene {
    _scene.frame = CGRectInset(self.bounds, 8, 8);
    _scene.visibleRect = self.bounds;
}

- (void)pinnedHeightChanged:(CGFloat)height full:(CGFloat)full {
    CGFloat next = full > 0 ? MIN(height, full) : height;
    if (fabs(next - _height) < 0.5) return;
    _height = next;
    [self invalidateIntrinsicContentSize];
    [self setNeedsLayout];
}

- (void)setPinnedPaused:(BOOL)paused {
    _scene.paused = paused;
}

@end
