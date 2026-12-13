#import "SGOrbLight.h"

@implementation SGOrbLight

+ (Class)layerClass {
    return CAGradientLayer.class;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.userInteractionEnabled = NO;
    CAGradientLayer *gradient = (CAGradientLayer *)self.layer;
    gradient.type = kCAGradientLayerRadial;
    gradient.startPoint = CGPointMake(0.5, 0.5);
    gradient.endPoint = CGPointMake(1, 1);
    gradient.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.9].CGColor,
                        (id)[UIColor colorWithWhite:1 alpha:0].CGColor];
    gradient.locations = @[@0, @1];
    return self;
}

@end
