#import "SGPreviewTint.h"
#import "Core/SGGlass.h"

@implementation SGRPreviewPlate

+ (Class)layerClass {
    return CAGradientLayer.class;
}

@end

@implementation SGRPreviewTint {
    SGRPreviewPlate *_plate;
    UIVisualEffectView *_glass;
    CGFloat _far;
}

- (instancetype)initWithFrame:(CGRect)frame radius:(CGFloat)radius far:(CGFloat)far {
    if (!(self = [super initWithFrame:frame])) return nil;
    _far = far;
    self.userInteractionEnabled = NO;
    self.layer.cornerRadius = radius;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;

    _plate = [[SGRPreviewPlate alloc] initWithFrame:self.bounds];
    _plate.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    CAGradientLayer *gradient = (CAGradientLayer *)_plate.layer;
    gradient.startPoint = CGPointZero;
    gradient.endPoint = CGPointMake(1, 1);
    [self addSubview:_plate];

    // The glass is the system's, only where it exists and only while transparency is wanted.
    if (!UIAccessibilityIsReduceTransparencyEnabled() &&
        [NSClassFromString(@"UIGlassEffect") respondsToSelector:@selector(effectWithStyle:)]) {
        _glass = [[UIVisualEffectView alloc] initWithEffect:SGGlassEffect()];
        _glass.frame = self.bounds;
        _glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        _glass.userInteractionEnabled = NO;
        SGShapeGlass(_glass, radius, NO);
        [self addSubview:_glass];
    }
    return self;
}

- (void)setColor:(UIColor *)color {
    _color = color;
    CGFloat hue = 0, saturation = 0, brightness = 0, alpha = 1;
    UIColor *farColor = color;
    if ([color getHue:&hue saturation:&saturation brightness:&brightness alpha:&alpha]) {
        farColor = [UIColor colorWithHue:hue saturation:saturation brightness:brightness * _far alpha:alpha];
    }
    CAGradientLayer *gradient = (CAGradientLayer *)_plate.layer;
    gradient.colors = @[(id)color.CGColor, (id)farColor.CGColor];

    // Tinting the glass is iOS 26's; the effect is made fresh here so the tint is this colour's.
    UIVisualEffect *effect = _glass.effect;
    if ([effect respondsToSelector:@selector(setTintColor:)]) {
        [(id)effect setTintColor:[color colorWithAlphaComponent:0.35]];
        _glass.effect = effect;
    }
}

@end
