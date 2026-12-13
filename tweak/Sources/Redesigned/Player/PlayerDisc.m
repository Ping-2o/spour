#import <Metal/Metal.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "PlayerDisc.h"

static const CFTimeInterval kTurnSeconds = 8;   // one turn of the record

#pragma mark - the metal layer

@interface SGRDiscMetal : UIView
@end

@implementation SGRDiscMetal
+ (Class)layerClass {
    return CAMetalLayer.class;
}
@end

#pragma mark - the record

@interface SGRDiscView : UIView
@property (nonatomic, strong) UIImage *print;
@property (nonatomic) float seed;
@property (nonatomic) BOOL followsTilt;
@property (nonatomic, readonly) BOOL sliding;
@property (nonatomic, readonly) BOOL tucked;
@property (nonatomic, readonly) CGRect shownRect;
@property (nonatomic, readonly) float turn;
- (void)setTuck:(CGPoint)tuck shown:(double)shown;
- (void)slideFrom:(double)from delay:(double)delay;
- (void)placeAt:(double)at;
@end

@interface SGRDiscTicker : NSObject
@property (nonatomic, weak) SGRDiscView *view;
- (void)tick:(CADisplayLink *)link;
@end

@implementation SGRDiscTicker
- (void)tick:(CADisplayLink *)link {
    [self.view setNeedsDisplay];
}
@end

@implementation SGRDiscView {
    UIView *_body;
    UIImageView *_picture;
    CALayer *_shadow;
    SGRDiscMetal *_metal;
    CADisplayLink *_link;
    SGRDiscTicker *_ticker;
    BOOL _motionOn, _followsTilt, _tucked;
    float _seed, _spin, _turn;
    double _shown, _slideFrom, _slideAt, _offset;
    CGPoint _tuck;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.userInteractionEnabled = NO;
    self.clipsToBounds = NO;
    _shadow = [CALayer layer];
    _shadow.shadowColor = UIColor.blackColor.CGColor;
    _shadow.shadowOpacity = 0.5;
    _shadow.shadowRadius = 18;
    _shadow.shadowOffset = CGSizeMake(0, 8);
    [self.layer addSublayer:_shadow];
    _body = [UIView new];
    _body.clipsToBounds = YES;
    [self addSubview:_body];
    _picture = [UIImageView new];
    _picture.contentMode = UIViewContentModeScaleAspectFill;
    [_body addSubview:_picture];
    _metal = [SGRDiscMetal new];
    _metal.userInteractionEnabled = NO;
    [self addSubview:_metal];
    _followsTilt = YES;
    _shown = 1;
    return self;
}

- (void)dealloc {
    [_link invalidate];
}

- (void)setPrint:(UIImage *)print {
    _print = print;
    _picture.image = print;
    [self setNeedsLayout];
}

- (void)setSeed:(float)seed {
    _seed = seed;
    _spin = seed;
    [self setNeedsLayout];
}

- (void)setFollowsTilt:(BOOL)followsTilt {
    _followsTilt = followsTilt;
}

- (BOOL)sliding {
    return _slideAt > 0;
}

- (BOOL)tucked {
    return _tucked;
}

- (float)turn {
    return _turn;
}

- (CGRect)shownRect {
    return [self convertRect:self.bounds toView:self.window];
}

- (void)slideFrom:(double)from delay:(double)delay {
    _slideFrom = from;
    _slideAt = CACurrentMediaTime() + MAX(0, delay);
    _offset = from;
}

- (void)placeAt:(double)at {
    _offset = at;
    _slideAt = 0;
    [self setNeedsLayout];
}

- (void)setTuck:(CGPoint)tuck shown:(double)shown {
    _tuck = tuck;
    _shown = MAX(0, MIN(1, shown));
    _tucked = _shown < 0.999;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = MIN(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds));
    if (_slideAt > 0) {
        double t = MAX(0, MIN(1, (CACurrentMediaTime() - _slideAt) / 0.6));
        _offset = _slideFrom * (1 - t);
        if (t >= 1) _slideAt = 0;
    }
    CGRect body = CGRectMake((CGRectGetWidth(self.bounds) - side) / 2 + _tuck.x + _offset,
                             (CGRectGetHeight(self.bounds) - side) / 2 + _tuck.y, side, side);
    _body.frame = body;
    _body.layer.cornerRadius = side / 2;
    _picture.frame = _body.bounds;
    _metal.frame = body;
    _shadow.shadowPath = [UIBezierPath bezierPathWithOvalInRect:body].CGPath;
    CGFloat scale = 1 - 0.25 * (1 - _shown);
    _body.transform = CGAffineTransformConcat(CGAffineTransformMakeRotation(_turn), CGAffineTransformMakeScale(scale, scale));
    _metal.transform = _body.transform;
}

- (void)drawNow {
    [self setNeedsLayout];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_link invalidate];
    _link = nil;
    if (!self.window) return;
    if (!_ticker) _ticker = [SGRDiscTicker new];
    _ticker.view = self;
    _link = [CADisplayLink displayLinkWithTarget:_ticker selector:@selector(tick:)];
    _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 120, 60);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    _motionOn = YES;
}

- (void)drawRect:(CGRect)rect {
    CFTimeInterval now = CACurrentMediaTime();
    if (_motionOn && now > 0) {
        _turn = (float)(fmod(now / kTurnSeconds, 1) * 2 * M_PI) + _spin;
        [self setNeedsLayout];
    }
}

- (BOOL)wantsTilt {
    return _followsTilt;
}

@end

#pragma mark - the viewer

@interface SGRDiscViewer : UIView
- (instancetype)initWithSource:(SGRDiscView *)source window:(UIWindow *)window;
- (void)open;
- (void)close;
@end

@interface SGRDiscViewerTicker : NSObject
@property (nonatomic, weak) SGRDiscViewer *viewer;
- (void)tick:(CADisplayLink *)link;
@end

@implementation SGRDiscViewerTicker
- (void)tick:(CADisplayLink *)link {
    (void)link;
}
@end

@implementation SGRDiscViewer {
    SGRDiscView *_source;
    UIView *_stage, *_holder;
    SGRDiscView *_disc;
    CADisplayLink *_link;
    SGRDiscViewerTicker *_ticker;
    UIPanGestureRecognizer *_pan;
    UIPinchGestureRecognizer *_pinch;
    UITapGestureRecognizer *_tap;
    CGFloat _zoom, _zoomStart;
    CGPoint _lean, _leanTarget;
}

- (instancetype)initWithSource:(SGRDiscView *)source window:(UIWindow *)window {
    self = [super initWithFrame:window.bounds];
    if (!self) return nil;
    _source = source;
    self.backgroundColor = [UIColor colorWithWhite:0 alpha:0.94];
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    _stage = [UIView new];
    _stage.frame = self.bounds;
    _stage.userInteractionEnabled = NO;
    [self addSubview:_stage];

    _holder = [UIView new];
    _holder.frame = self.bounds;
    [self addSubview:_holder];

    _disc = [[SGRDiscView alloc] initWithFrame:CGRectZero];
    _disc.print = source.print;
    _disc.seed = source.seed;
    [_holder addSubview:_disc];

    _tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped)];
    [self addGestureRecognizer:_tap];
    _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
    [self addGestureRecognizer:_pan];
    _pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(pinched:)];
    [self addGestureRecognizer:_pinch];
    _zoom = 1;
    self.accessibilityViewIsModal = YES;
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = @"Cover";
    self.accessibilityHint = @"Double tap to close";
    return self;
}

- (CGFloat)side {
    return MIN(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds)) * 0.82 * _zoom;
}

- (CGPoint)middle {
    return CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = [self side];
    _disc.frame = CGRectMake((CGRectGetWidth(self.bounds) - side) / 2, (CGRectGetHeight(self.bounds) - side) / 2, side, side);
    _disc.transform = CGAffineTransformMakeRotation(_lean.x * 0.2);
}

- (void)open {
    _disc.transform = CGAffineTransformMakeScale(0.2, 0.2);
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0 options:0 animations:^{
        self->_disc.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)close {
    [UIView animateWithDuration:0.25 animations:^{
        self.alpha = 0;
        self->_disc.transform = CGAffineTransformMakeScale(0.3, 0.3);
    } completion:^(BOOL done) {
        [self removeFromSuperview];
    }];
}

- (void)tapped {
    [self close];
}

- (BOOL)accessibilityPerformEscape {
    [self close];
    return YES;
}

- (BOOL)accessibilityActivate {
    [self close];
    return YES;
}

- (void)panned:(UIPanGestureRecognizer *)pan {
    CGPoint move = [pan translationInView:self];
    if (pan.state == UIGestureRecognizerStateChanged) {
        _leanTarget = CGPointMake(MAX(-1, MIN(1, move.x / 200)), MAX(-1, MIN(1, move.y / 200)));
        _lean = _leanTarget;
        [self setNeedsLayout];
    } else if (pan.state == UIGestureRecognizerStateEnded && move.y > 120) {
        [self close];
    }
}

- (void)pinched:(UIPinchGestureRecognizer *)pinch {
    if (pinch.state == UIGestureRecognizerStateBegan) _zoomStart = _zoom;
    _zoom = MAX(0.6, MIN(2.2, _zoomStart * pinch.scale));
    [self setNeedsLayout];
}

@end

#pragma mark - opening

@interface SGRDiscOpener : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UIView *source;
@end

@implementation SGRDiscOpener
- (void)tapped:(UITapGestureRecognizer *)tap {
    SGRDiscOpenFrom(self.source);
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}
@end

static __weak SGRDiscViewer *sg_discViewer;

void SGRDiscAttachTo(UIView *source) {
    static char kOpenerKey;
    if (!source || objc_getAssociatedObject(source, &kOpenerKey)) return;
    SGRDiscOpener *opener = [SGRDiscOpener new];
    opener.source = source;
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:opener action:@selector(tapped:)];
    tap.numberOfTapsRequired = 2;
    tap.delegate = opener;
    [source addGestureRecognizer:tap];
    objc_setAssociatedObject(source, &kOpenerKey, opener, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

void SGRDiscOpenFrom(UIView *source) {
    if (!source || sg_discViewer) return;
    UIWindow *window = source.window;
    if (!window) return;
    SGRDiscView *disc = [SGRDiscView new];
    disc.print = SGRNowPlayingArtwork(NULL, NULL);
    SGRDiscViewer *viewer = [[SGRDiscViewer alloc] initWithSource:disc window:window];
    sg_discViewer = viewer;
    [window addSubview:viewer];
    [viewer open];
    SGLog(@"disc viewer: opened over %@", NSStringFromClass(window.class));
}
