#import <AVFoundation/AVFoundation.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "PlayerFill.h"
#import "PlayerLandscape.h"

@implementation SGRLandscapeClipView
+ (Class)layerClass {
    return AVPlayerLayer.class;
}
- (AVPlayerLayer *)playerLayer {
    return (AVPlayerLayer *)self.layer;
}
@end

#pragma mark - the scrubber

@implementation SGRLandscapeScrubber {
    UIView *_trackView;
    SGRFillShape *_fill;
    BOOL _scrubbing;
    double _duration, _position, _track;
    void (^_onMove)(double), (^_onSeek)(double);
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _trackView = [UIView new];
    _trackView.userInteractionEnabled = NO;
    _trackView.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.22];
    _trackView.layer.cornerRadius = 2;
    [self addSubview:_trackView];
    _fill = [[SGRFillShape alloc] initWithKind:0];
    _fill.userInteractionEnabled = NO;
    [_trackView addSubview:_fill];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
    [self addGestureRecognizer:pan];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitAdjustable;
    self.accessibilityLabel = @"Playback position";
    return self;
}

- (BOOL)scrubbing {
    return _scrubbing;
}

- (double)track {
    return _track;
}

- (void)setTrack:(double)track {
    _track = MAX(0, track);
    _duration = _track;
    _position = MAX(0, MIN(_position, _duration));
    [self setNeedsLayout];
    [self describe];
}

- (void)setDuration:(double)duration {
    _duration = MAX(0, duration);
    [self describe];
}

- (void)setPosition:(double)position {
    _position = MAX(0, MIN(position, _duration));
    [self setNeedsLayout];
    [self describe];
}

- (void)setOnMove:(void (^)(double))onMove {
    _onMove = [onMove copy];
}

- (void)setOnSeek:(void (^)(double))onSeek {
    _onSeek = [onSeek copy];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat height = 4;
    _trackView.frame = CGRectMake(0, (CGRectGetHeight(self.bounds) - height) / 2, CGRectGetWidth(self.bounds), height);
    CGFloat share = _duration > 0 ? (CGFloat)(_position / _duration) : 0;
    _fill.frame = CGRectMake(0, 0, CGRectGetWidth(_trackView.bounds) * MAX(0, MIN(1, share)), height);
}

- (void)panned:(UIPanGestureRecognizer *)pan {
    CGFloat x = [pan locationInView:self].x;
    CGFloat width = MAX(1, CGRectGetWidth(self.bounds));
    double value = _duration * MAX(0, MIN(1, x / width));
    switch (pan.state) {
        case UIGestureRecognizerStateBegan:
            _scrubbing = YES;
            break;
        case UIGestureRecognizerStateChanged:
            self.position = value;
            if (_onMove) _onMove(_position);
            break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
            _scrubbing = NO;
            if (_onSeek) _onSeek(value);
            break;
        default:
            break;
    }
}

- (void)accessibilityIncrement {
    [self step:5];
}

- (void)accessibilityDecrement {
    [self step:-5];
}

- (void)step:(double)seconds {
    self.position = _position + seconds;
    if (_onSeek) _onSeek(_position);
}

- (void)describe {
    NSInteger at = (NSInteger)llround(_position), length = (NSInteger)llround(_duration);
    self.accessibilityValue = [NSString stringWithFormat:@"%ld:%02ld of %ld:%02ld", (long)(at / 60), (long)(at % 60), (long)(length / 60), (long)(length % 60)];
}

@end

#pragma mark - the touch watcher

@implementation SGRLandscapeTouchWatcher

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (self.touched) self.touched();
    self.state = UIGestureRecognizerStateEnded;
}

- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer *)other {
    return NO;
}

- (BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer *)other {
    return NO;
}

@end
