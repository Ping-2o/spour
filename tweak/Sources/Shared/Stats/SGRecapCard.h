// One card of a recap story: the view it shows, the tints it takes from the cover, how long it stays
// and the motion it enters with.
#import <UIKit/UIKit.h>

@class SGRecapMotion;

@interface SGRecapCard : NSObject

@property (nonatomic, strong) UIView *view;
@property (nonatomic, copy) NSArray<UIColor *> *tints;
@property (nonatomic, strong) UIColor *backdrop;
@property (nonatomic) NSTimeInterval duration;
@property (nonatomic, strong) SGRecapMotion *motion;

- (instancetype)initWithView:(UIView *)view tints:(NSArray<UIColor *> *)tints;
// A tint by index, wrapping around, white when there are none.
- (UIColor *)tint:(NSInteger)index;

@end
