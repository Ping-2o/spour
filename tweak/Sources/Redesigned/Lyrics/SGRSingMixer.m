// The Sing mixer's parts (SGRSingMixer.h). Everything here is a plain view with no audio behind it: the
// fader speaks through its `changed` block, and the mixer that would own it is not hosted yet.
#import "SGRSingMixer.h"
#import "Redesigned/Kit/SGRTokens.h"

static const NSInteger kLEDCount = 24;
static const CGFloat kCapWidth = 30, kCapHeight = 12;

@implementation SGRSingMixerText
@end

@implementation SGRSingMixerPan
// Spotify's player also pans to dismiss; a drag that starts inside a fader belongs to the fader.
- (BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer *)other { return NO; }
@end

@implementation SGRSingMixerKey {
    UIImageView *_image;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _reach = UIEdgeInsetsZero;
    _image = [[UIImageView alloc] initWithFrame:self.bounds];
    _image.contentMode = UIViewContentModeCenter;
    _image.userInteractionEnabled = NO;
    _image.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_image];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self redraw];
    return self;
}

- (void)setLit:(BOOL)lit {
    if (_lit == lit) return;
    _lit = lit;
    [self redraw];
}

- (void)setImageFor:(UIImage *(^)(BOOL))imageFor {
    _imageFor = [imageFor copy];
    [self redraw];
}

- (void)setReach:(UIEdgeInsets)reach {
    _reach = reach;
    [self setNeedsLayout];
}

- (void)redraw {
    BOOL lit = _lit;
    _image.image = _imageFor ? _imageFor(lit) : nil;
    _image.tintColor = lit ? SGRAccent() : SGRSecondary();
    _image.alpha = self.enabled ? (lit ? 1 : 0.8) : 0.35;
    self.accessibilityValue = lit ? @"On" : @"Off";
    self.accessibilityTraits = UIAccessibilityTraitButton | (lit ? UIAccessibilityTraitSelected : 0);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    _image.alpha = highlighted ? 0.5 : 1;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint(UIEdgeInsetsInsetRect(self.bounds, UIEdgeInsetsMake(-_reach.top, -_reach.left,
                                                                                -_reach.bottom, -_reach.right)), point);
}

@end

@implementation SGRSingMixerFader {
    CALayer *_cap;
    NSMutableArray<CALayer *> *_leds;
    NSMutableArray<NSNumber *> *_ledState;
    NSArray<NSNumber *> *_thresholds;
    NSInteger _ledCount;
    CGFloat _centreX, _travelTop, _travelBottom, _slotBottom;
    UIColor *_accent;
    float _raw;
    float _value;
    CGFloat _lastY;
    NSInteger _hold;
    CFTimeInterval _holdAt;
    BOOL _bloom, _dragging;
    NSString *_name;
    UIPanGestureRecognizer *_pan;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.clearColor;
    _value = 1; _raw = 1; _audible = YES; _ledCount = kLEDCount;
    _leds = [NSMutableArray array];
    _ledState = [NSMutableArray array];
    NSMutableArray<NSNumber *> *thresholds = [NSMutableArray array];
    _accent = SGRAccent();
    for (NSInteger i = 0; i < _ledCount; i++) {
        CALayer *led = [CALayer layer];
        led.cornerRadius = 1;
        [self.layer addSublayer:led];
        [_leds addObject:led];
        [_ledState addObject:@0];
        // The bottom LED lights first; each threshold is the level that lights this one.
        [thresholds addObject:@((i + 1.0) / _ledCount)];
    }
    _thresholds = thresholds;
    _cap = [CALayer layer];
    _cap.cornerRadius = 2;
    [self.layer addSublayer:_cap];
    _pan = [[SGRSingMixerPan alloc] initWithTarget:self action:@selector(panned:)];
    [self addGestureRecognizer:_pan];
    UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(doubleTapped)];
    doubleTap.numberOfTapsRequired = 2;
    [self addGestureRecognizer:doubleTap];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitAdjustable;
    return self;
}

#pragma mark - geometry

- (CGFloat)yForValue:(float)value {
    return _travelBottom - (_travelBottom - _travelTop) * MAX(0, MIN(1, value));
}

- (CGFloat)valueAtY:(CGFloat)y {
    CGFloat span = _travelBottom - _travelTop;
    return span <= 0 ? 1 : (float)MAX(0, MIN(1, (_travelBottom - y) / span));
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    _slotBottom = CGRectGetMaxY(bounds) - 18;
    _travelTop = 8;
    _travelBottom = MAX(_travelTop, _slotBottom - 8);
    _centreX = CGRectGetMidX(bounds);
    CGFloat ledX = MAX(2, _centreX - (_compact ? 12 : 16));
    CGFloat ledWidth = _compact ? 3 : 4;
    CGFloat gap = 2;
    CGFloat spacing = _ledCount > 1 ? (_travelBottom - _travelTop - (_ledCount - 1) * gap) / _ledCount : 0;
    for (NSInteger i = 0; i < _ledCount; i++) {
        CALayer *led = _leds[i];
        CGFloat y = _travelBottom - (i + 1) * spacing - i * gap;
        led.frame = CGRectMake(ledX, y, ledWidth, MAX(1, spacing));
    }
    [self placeCap];
    [self layoutLeds:NO];
}

- (void)placeCap {
    CGFloat y = [self yForValue:_value];
    _cap.frame = CGRectMake(_centreX - kCapWidth / 2, y - kCapHeight / 2, kCapWidth, kCapHeight);
    _cap.backgroundColor = _accent.CGColor;
    _cap.opacity = _audible ? 1 : 0.35;
}

- (void)setAccent:(UIColor *)accent {
    _accent = accent ?: SGRAccent();
    [self setNeedsLayout];
}

#pragma mark - value

- (void)setValue:(float)value animated:(BOOL)animated {
    _value = MAX(0, MIN(1, value));
    _raw = _value;
    if (animated) {
        [CATransaction begin];
        [CATransaction setAnimationDuration:0.18];
        [self placeCap];
        [CATransaction commit];
    } else {
        [self placeCap];
    }
    [self layoutLeds:NO];
    self.accessibilityValue = [NSString stringWithFormat:@"%ld percent", (long)lroundf(_value * 100)];
}

- (void)setAudible:(BOOL)audible {
    _audible = audible;
    [self setNeedsLayout];
}

- (void)setMuted:(BOOL)muted {
    _muted = muted;
    [self setNeedsLayout];
}

- (void)setName:(NSString *)name {
    _name = [name copy];
    self.accessibilityLabel = name;
}

- (void)setCompact:(BOOL)compact {
    _compact = compact;
    [self setNeedsLayout];
}

- (void)stepBy:(float)step {
    [self moveTo:_value + step];
}

- (void)moveTo:(float)value {
    [self setValue:value animated:NO];
    if (_changed) _changed(_value);
}

- (void)panned:(UIPanGestureRecognizer *)gesture {
    CGPoint point = [gesture locationInView:self];
    switch (gesture.state) {
        case UIGestureRecognizerStateBegan:
            _dragging = YES;
            _lastY = point.y;
            if (_grabbed) _grabbed(YES);
            [self moveTo:[self valueAtY:point.y]];
            break;
        case UIGestureRecognizerStateChanged:
            _lastY = point.y;
            [self moveTo:[self valueAtY:point.y]];
            break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
            _dragging = NO;
            if (_grabbed) _grabbed(NO);
            break;
        default: break;
    }
}

- (void)doubleTapped { [self moveTo:1]; }

- (void)accessibilityIncrement { [self stepBy:0.05f]; }
- (void)accessibilityDecrement { [self stepBy:-0.05f]; }

#pragma mark - meter

- (void)layoutLeds:(BOOL)force {
    for (NSInteger i = 0; i < _ledCount; i++) {
        NSInteger state = [_ledState[i] integerValue];
        CALayer *led = _leds[i];
        if (state == 0) led.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12].CGColor;
        else if (state == 1) led.backgroundColor = _accent.CGColor;
        else led.backgroundColor = [UIColor colorWithHue:0.02 saturation:0.9 brightness:1 alpha:1].CGColor;
        led.opacity = _audible ? 1 : 0.3;
    }
}

// `peak` is the level to show, 0...1; the LED for each threshold at or under it lights, and the top
// few turn warm when they stay lit, the way a clip indicator would.
- (void)meterPeak:(float)peak live:(BOOL)live dt:(double)dt now:(double)now {
    _bloom = live;
    for (NSInteger i = 0; i < _ledCount; i++) {
        BOOL on = peak >= _thresholds[i].floatValue;
        NSInteger state = on ? (i >= _ledCount - 3 ? 2 : 1) : 0;
        [_ledState replaceObjectAtIndex:i withObject:@(state)];
    }
    [self layoutLeds:NO];
}

- (void)meterOff {
    for (NSInteger i = 0; i < _ledCount; i++) [_ledState replaceObjectAtIndex:i withObject:@0];
    [self layoutLeds:NO];
}

@end
