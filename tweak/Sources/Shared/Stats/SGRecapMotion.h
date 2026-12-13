// The entrance of a recap card's parts: rise, pop and fade, in a given order and with a spring.
#import <UIKit/UIKit.h>

@interface SGRecapMotion : NSObject

- (void)from:(UIView *)view delay:(NSTimeInterval)delay duration:(NSTimeInterval)duration damping:(CGFloat)damping hidden:(BOOL)hidden;
- (void)rise:(UIView *)view delay:(NSTimeInterval)delay;
- (void)pop:(UIView *)view delay:(NSTimeInterval)delay;
- (void)fade:(UIView *)view delay:(NSTimeInterval)delay;
- (void)after:(NSTimeInterval)delay run:(void (^)(void))run;
- (void)run;

@end
