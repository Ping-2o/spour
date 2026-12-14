// Small pieces of the tab bar: see BarBits.h. Ported from Chroma's SGRTabBarBlur and
// SGRTabBarFadeCopy; the dumps give their layer classes and SGRTabBarBlur's rampHeight, not their
// drawing, so the gradients here are the mod's own.
#import "BarBits.h"
#import "Redesigned/Kit/SGRTokens.h"

@implementation SGRTabBarBlur

+ (Class)layerClass {
    return CAGradientLayer.class;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    _rampHeight = 40;
    [self updateRamp];
    return self;
}

- (void)setRampHeight:(CGFloat)rampHeight {
    _rampHeight = rampHeight;
    [self updateRamp];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self updateRamp];
}

// White where the blur shows, clear where it fades out; a mask reads only the alpha, so the chrome
// tone has no colour to change here (the bar's glass film carries it).
- (void)updateRamp {
    CAGradientLayer *gradient = (CAGradientLayer *)self.layer;
    gradient.startPoint = CGPointMake(0.5, 0);
    gradient.endPoint = CGPointMake(0.5, 1);
    CGFloat height = MAX(1, CGRectGetHeight(self.bounds));
    CGFloat stop = MAX(0, MIN(1, _rampHeight / height));
    gradient.locations = @[@0, @(stop), @1];
    gradient.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.whiteColor.CGColor, (id)UIColor.whiteColor.CGColor];
}

@end

@implementation SGRTabBarFadeCopy

+ (Class)layerClass {
    return CAGradientLayer.class;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    CAGradientLayer *gradient = (CAGradientLayer *)self.layer;
    gradient.startPoint = CGPointMake(0.5, 0);
    gradient.endPoint = CGPointMake(0.5, 1);
    NSMutableArray *colors = [NSMutableArray array], *locations = [NSMutableArray array];
    NSUInteger stops = 7;
    // The chrome tone deepens (positive) or lifts (negative) the fade; 0 keeps the mod's own.
    CGFloat tone = MAX(0, MIN(2, 1 + SGRChromeTone()));
    for (NSUInteger i = 0; i < stops; i++) {
        CGFloat t = (CGFloat)i / (stops - 1);
        [colors addObject:(id)[UIColor colorWithWhite:0 alpha:MIN(1, 0.5 * t * t * (3 - 2 * t) * tone)].CGColor];
        [locations addObject:@(t)];
    }
    gradient.colors = colors;
    gradient.locations = locations;
    return self;
}

@end
