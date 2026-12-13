#import "SGRecapCard.h"
#import "SGRecapMotion.h"

@implementation SGRecapCard

- (instancetype)initWithView:(UIView *)view tints:(NSArray<UIColor *> *)tints {
    if ((self = [super init])) {
        _view = view;
        _tints = tints ?: @[];
        _motion = [SGRecapMotion new];
        _duration = 5;
    }
    return self;
}

- (UIColor *)tint:(NSInteger)index {
    if (!self.tints.count) return UIColor.whiteColor;
    NSInteger wrapped = ((index % (NSInteger)self.tints.count) + (NSInteger)self.tints.count) % (NSInteger)self.tints.count;
    return self.tints[(NSUInteger)wrapped];
}

@end
