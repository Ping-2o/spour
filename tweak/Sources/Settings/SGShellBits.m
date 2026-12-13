#import "SGShellBits.h"
#import "SGPageStyle.h"

static NSInteger sg_liveTokens;

@implementation SGPaletteToken

- (instancetype)init {
    if (!(self = [super init])) return nil;
    sg_liveTokens++;
    return self;
}

- (void)dealloc {
    sg_liveTokens--;
}

@end

@implementation SGLinkFooter

- (instancetype)initWithURL:(NSString *)url text:(NSString *)text {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _url = [url copy];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = SGSubtitleFont();
    label.textColor = SGGrey();
    label.numberOfLines = 0;
    label.tag = 0x53474C;
    label.userInteractionEnabled = NO;
    [self addSubview:label];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped)]];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitLink;
    self.accessibilityLabel = text;
    return self;
}

- (void)tapped {
    if (_url.length) SGOpenURL(_url);
}

- (UILabel *)label { return (UILabel *)[self viewWithTag:0x53474C]; }

- (CGSize)sizeThatFits:(CGSize)size {
    CGFloat width = size.width > 0 ? size.width : UIScreen.mainScreen.bounds.size.width;
    CGSize text = [self.label sizeThatFits:CGSizeMake(width - 32, CGFLOAT_MAX)];
    return CGSizeMake(width, ceil(text.height) + 8);
}

- (CGSize)intrinsicContentSize {
    return [self sizeThatFits:CGSizeMake(self.bounds.size.width, CGFLOAT_MAX)];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.label.frame = CGRectMake(16, 4, MAX(0, self.bounds.size.width - 32), MAX(0, self.bounds.size.height - 8));
}

@end

@implementation SGNeutralSlider {
    UIView *_notch;
    UISelectionFeedbackGenerator *_feedback;
    BOOL _inSnap;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _feedback = [UISelectionFeedbackGenerator new];
    _snapShare = 0.06;
    _spokenStep = 1;
    _neutral = 0;
    [self addTarget:self action:@selector(showNeutral) forControlEvents:UIControlEventValueChanged];
    return self;
}

- (void)setNeutral:(double)neutral {
    _neutral = neutral;
    [self showNeutral];
}

- (void)setMinimumValue:(float)minimumValue {
    [super setMinimumValue:minimumValue];
    [self showNeutral];
}

- (void)setMaximumValue:(float)maximumValue {
    [super setMaximumValue:maximumValue];
    [self showNeutral];
}

- (BOOL)hasNeutral {
    return _neutral > self.minimumValue && _neutral < self.maximumValue;
}

// A thin track gets a dot, a thick one a short bar: the mark should not look like a second thumb.
- (BOOL)dotUnderTrack {
    return [self trackRectForBounds:self.bounds].size.height <= 4;
}

- (void)showNeutral {
    if ([self hasNeutral] && !_notch) {
        BOOL dot = [self dotUnderTrack];
        CGFloat width = dot ? 3 : 2, height = dot ? 3 : 8;
        _notch = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, height)];
        _notch.backgroundColor = [UIColor colorWithWhite:0.75 alpha:1];
        _notch.layer.cornerRadius = MIN(width, height) / 2;
        _notch.userInteractionEnabled = NO;
        [self insertSubview:_notch atIndex:0];
    }
    _notch.hidden = ![self hasNeutral];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!_notch || _notch.hidden) return;
    CGRect track = [self trackRectForBounds:self.bounds];
    double span = self.maximumValue - self.minimumValue;
    double share = span > 0 ? (_neutral - self.minimumValue) / span : 0;
    _notch.center = CGPointMake(track.origin.x + share * track.size.width,
                               track.origin.y + track.size.height / 2);
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    BOOL tracking = [super beginTrackingWithTouch:touch withEvent:event];
    _inSnap = [self hasNeutral] && [self nearNeutral:self.value];
    if (_inSnap) {
        [self setValue:(float)_neutral animated:NO];
        [_feedback selectionChanged];
    }
    return tracking;
}

// Near enough is within snapShare of the whole range of the neutral value.
- (BOOL)nearNeutral:(float)value {
    if (![self hasNeutral]) return NO;
    return fabs((double)value - _neutral) <= _snapShare * (self.maximumValue - self.minimumValue);
}

- (void)sendAction:(SEL)action to:(id)target forEvent:(UIEvent *)event {
    if ([self hasNeutral]) {
        BOOL near = [self nearNeutral:self.value];
        if (near) {
            [self setValue:(float)_neutral animated:NO];
            if (!_inSnap) [_feedback selectionChanged];
            _inSnap = YES;
        } else {
            _inSnap = NO;
        }
    }
    [super sendAction:action to:target forEvent:event];
}

- (void)accessibilityIncrement {
    [self setValue:MIN(self.maximumValue, self.value + _spokenStep) animated:NO];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (void)accessibilityDecrement {
    [self setValue:MAX(self.minimumValue, self.value - _spokenStep) animated:NO];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

@end
