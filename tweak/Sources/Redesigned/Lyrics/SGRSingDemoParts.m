// The standalone parts of Sing's demo (SGRSingDemoParts.h). No audio lives here: the capsule reports a
// level and the ticker forwards a display link, and the demo that would use them is not hosted.
#import "SGRSingDemoParts.h"
#import "Redesigned/Kit/SGRTokens.h"

static const CGFloat kCapsuleInset = 3;

@implementation SGRSingDemoCapsule {
    UIView *_fill;
    UIImageView *_glyph;
    UIImpactFeedbackGenerator *_detent;
    BOOL _onMicrophone;
    float _level;
    NSInteger _lastStep;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    self.layer.cornerRadius = 18;
    self.clipsToBounds = YES;
    _fill = [UIView new];
    _fill.backgroundColor = SGRAccent();
    _fill.userInteractionEnabled = NO;
    [self addSubview:_fill];
    _glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"mic.fill"]];
    _glyph.tintColor = SGRPrimary();
    _glyph.contentMode = UIViewContentModeCenter;
    _glyph.userInteractionEnabled = NO;
    [self addSubview:_glyph];
    _onMicrophone = YES;
    _detent = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(touched:)]];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitAdjustable;
    self.accessibilityLabel = @"Sing demo level";
    [self setLevel:0.6f];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat width = CGRectGetWidth(bounds) - kCapsuleInset * 2;
    CGFloat height = (CGRectGetHeight(bounds) - kCapsuleInset * 2) * _level;
    _fill.frame = CGRectMake(kCapsuleInset, CGRectGetHeight(bounds) - kCapsuleInset - height, width, height);
    _fill.layer.cornerRadius = MIN(width, height) / 2;
    _glyph.frame = bounds;
}

- (float)level { return _level; }

- (void)setLevel:(float)level {
    _level = MAX(0, MIN(1, level));
    _lastStep = lroundf(_level * 4);
    [self setNeedsLayout];
    if (_changed) _changed(_level);
}

- (void)slideTo:(float)level {
    CGFloat height = MAX(1, CGRectGetHeight(self.bounds) - kCapsuleInset * 2);
    [self setLevel:1 - ([self.pan locationInView:self].y - kCapsuleInset) / height];
}

- (UIPanGestureRecognizer *)pan {
    for (UIGestureRecognizer *gesture in self.gestureRecognizers)
        if ([gesture isKindOfClass:UIPanGestureRecognizer.class]) return (UIPanGestureRecognizer *)gesture;
    return nil;
}

- (void)touched:(UIPanGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) [_detent prepare];
    if (gesture.state != UIGestureRecognizerStateBegan && gesture.state != UIGestureRecognizerStateChanged) return;
    CGFloat height = MAX(1, CGRectGetHeight(self.bounds) - kCapsuleInset * 2);
    float level = 1 - ([gesture locationInView:self].y - kCapsuleInset) / height;
    level = MAX(0, MIN(1, level));
    NSInteger step = lroundf(level * 4);
    if (step != _lastStep) {
        _lastStep = step;
        [_detent impactOccurred];
    }
    [self setLevel:level];
}

- (NSString *)accessibilityValue {
    return [NSString stringWithFormat:@"%ld percent", (long)lroundf(_level * 100)];
}

- (void)accessibilityIncrement { [self setLevel:_level + 0.1f]; }
- (void)accessibilityDecrement { [self setLevel:_level - 0.1f]; }

@end

@implementation SGRSingDemoTicker

- (void)tick:(CADisplayLink *)link {
    [self.target tick:link];
}

@end
