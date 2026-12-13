// The soft light behind the orb: a view whose layer is a gradient, so a light is one layer with its
// colours changed rather than a drawn bitmap. The controller keeps a pool of them and moves them
// around the orb.
#import <UIKit/UIKit.h>

@interface SGOrbLight : UIView
@end
