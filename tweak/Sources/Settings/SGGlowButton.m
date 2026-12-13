#import "SGGlowButton.h"
#import "SGPageStyle.h"
#import "Core/SGGlass.h"

static NSString *const kTurnKey = @"turn";
static NSString *const kBreatheKey = @"breathe";
static const CFTimeInterval kTurn = 6, kBreathe = 1.8;
static const CGFloat kSide = 22, kGlowBleed = 22;

// CAFilter is private; the glow's blur is asked for by name and skipped where it is not there.
@interface CAFilter : NSObject
+ (instancetype)filterWithType:(NSString *)type;
@end

@implementation SGGlowButton {
    BOOL _prominent;
    UIVisualEffectView *_glass;
    CAGradientLayer *_fill, *_rimColors, *_glowColors;
    CALayer *_rim, *_glow, *_glowShape;
    CAShapeLayer *_rimMask, *_glowMask;
    UIImpactFeedbackGenerator *_haptic;
}

- (instancetype)initWithTitle:(NSString *)title symbol:(NSString *)symbol color:(UIColor *)color prominent:(BOOL)prominent {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _prominent = prominent;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.accessibilityLabel = title;

    _glass = [[UIVisualEffectView alloc] initWithEffect:SGGlassEffect()];
    _glass.userInteractionEnabled = NO;
    _glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [self addSubview:_glass];

    // The fill and the rim sit in the glass; the glow is a wider, blurred copy of the rim behind it.
    _fill = [CAGradientLayer layer];
    _fill.startPoint = CGPointMake(0, 0);
    _fill.endPoint = CGPointMake(1, 1);
    _fill.colors = @[(id)[color colorWithAlphaComponent:0.28].CGColor, (id)[UIColor.blackColor colorWithAlphaComponent:0.10].CGColor];
    [self.layer addSublayer:_fill];

    _rim = [CALayer layer];
    _rimMask = [CAShapeLayer layer];
    _rim.mask = _rimMask;
    _rimColors = [CAGradientLayer layer];
    _rimColors.startPoint = CGPointMake(0, 0);
    _rimColors.endPoint = CGPointMake(1, 1);
    _rimColors.colors = @[(id)[UIColor.whiteColor colorWithAlphaComponent:0.55].CGColor, (id)[color colorWithAlphaComponent:0.25].CGColor];
    [_rim addSublayer:_rimColors];
    [self.layer addSublayer:_rim];

    _glow = [CALayer layer];
    _glowShape = [CALayer layer];
    _glowMask = [CAShapeLayer layer];
    _glowShape.mask = _glowMask;
    _glowColors = [CAGradientLayer layer];
    _glowColors.startPoint = CGPointMake(0, 0);
    _glowColors.endPoint = CGPointMake(1, 1);
    _glowColors.colors = @[(id)[UIColor.whiteColor colorWithAlphaComponent:0.5].CGColor, (id)[color colorWithAlphaComponent:0.5].CGColor];
    [_glowShape addSublayer:_glowColors];
    [_glow addSublayer:_glowShape];
    _glow.mask = _glowMask;
    _glow.opacity = prominent ? 0.8 : 0.35;
    if ([CAFilter respondsToSelector:@selector(filterWithType:)]) {
        CAFilter *blur = [CAFilter filterWithType:@"gaussianBlur"];
        if (blur) {
            [blur setValue:@9 forKey:@"inputRadius"];
            _glow.filters = @[blur];
        }
    }
    [self.layer addSublayer:_glow];

    UIImageView *icon = SGSymbolView(symbol, 17, UIImageSymbolWeightSemibold, 24);
    icon.tintColor = prominent ? UIColor.whiteColor : color;
    UILabel *label = [UILabel new];
    label.text = title;
    label.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    label.textColor = UIColor.whiteColor;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.8;
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[icon, label]];
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 8;
    stack.userInteractionEnabled = NO;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.leadingAnchor constant:kSide],
        [stack.topAnchor constraintEqualToAnchor:self.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
    ]];
    NSLayoutConstraint *hug = [stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:kSide];
    hug.priority = 750;
    hug.active = YES;

    _haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)tapped {
    [_haptic impactOccurred];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat radius = bounds.size.height / 2;
    _glass.frame = bounds;
    SGShapeGlass(_glass, radius, YES);
    CGRect rimRect = CGRectInset(bounds, 0.75, 0.75);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:rimRect cornerRadius:radius];
    CGPoint mid = CGPointMake(CGRectGetMidX(rimRect), CGRectGetMidY(rimRect));
    CGFloat reach = ceil(hypot(rimRect.size.width, rimRect.size.height)) + 2;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fill.frame = bounds;
    _fill.cornerRadius = radius;
    _rim.frame = bounds;
    _rimMask.frame = bounds;
    _rimMask.path = path.CGPath;
    _rimColors.frame = bounds;
    _glow.frame = CGRectInset(bounds, -kGlowBleed, -kGlowBleed);
    _glowShape.frame = _glow.bounds;
    _glowMask.frame = _glow.bounds;
    UIBezierPath *glowPath = [path copy];
    [glowPath applyTransform:CGAffineTransformMakeTranslation(kGlowBleed, kGlowBleed)];
    _glowMask.path = glowPath.CGPath;
    _glowColors.frame = CGRectMake(mid.x - reach / 2, mid.y - reach / 2, reach, reach);
    [CATransaction commit];
}

- (void)setHighlighted:(BOOL)highlighted {
    BOOL was = self.isHighlighted;
    [super setHighlighted:highlighted];
    if (highlighted == was) return;
    [UIView animateWithDuration:highlighted ? 0.18 : 0.45 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        self.transform = highlighted ? CGAffineTransformMakeScale(0.95, 0.95) : CGAffineTransformIdentity;
    } completion:nil];
}

// Turning and breathing stop with Reduce Motion (or with no window), and the glow goes entirely with
// Reduce Transparency.
- (void)updateMotion {
    _glow.hidden = UIAccessibilityIsReduceTransparencyEnabled();
    BOOL motion = self.window && !UIAccessibilityIsReduceMotionEnabled();
    for (CALayer *layer in @[_rimColors, _glowColors]) {
        if (!motion) {
            [layer removeAllAnimations];
            continue;
        }
        if ([layer animationForKey:kTurnKey]) continue;
        CABasicAnimation *turn = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
        turn.fromValue = @0;
        turn.toValue = @(M_PI * 2);
        turn.duration = kTurn;
        turn.repeatCount = HUGE_VALF;
        [layer addAnimation:turn forKey:kTurnKey];
    }
    if (!motion) {
        [_glow removeAllAnimations];
        _glow.opacity = _prominent ? 0.8 : 0.35;
        return;
    }
    if ([_glow animationForKey:kBreatheKey]) return;
    CABasicAnimation *breathe = [CABasicAnimation animationWithKeyPath:@"opacity"];
    breathe.fromValue = @(_prominent ? 0.55 : 0.35);
    breathe.toValue = @(_prominent ? 0.9 : 0.7);
    breathe.duration = kBreathe;
    breathe.autoreverses = YES;
    breathe.repeatCount = HUGE_VALF;
    breathe.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [_glow addAnimation:breathe forKey:kBreatheKey];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [NSNotificationCenter.defaultCenter removeObserver:self name:UIApplicationWillEnterForegroundNotification object:nil];
    if (self.window) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(updateMotion)
                                                  name:UIApplicationWillEnterForegroundNotification object:nil];
    }
    [self updateMotion];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

@end
