// The recap as a story: one card at a time, auto-advancing with a bar at the top, tap to go on,
// hold to pause, pull down to close, and a share of the poster at the end.
#import <UIKit/UIKit.h>

@class SGRecap;

@interface SGRecapStoryController : UIViewController

- (instancetype)initWithRecap:(SGRecap *)recap seed:(NSInteger)seed;

@end
