// The lock screen's clock: the time in a large gradient-filled face over the date, sized to whatever
// the preview stage gives it.
#import <UIKit/UIKit.h>

@interface SGLockClockView : UIView
@property (nonatomic) BOOL dateHidden;
- (void)refresh;
// How much of the design size the view is drawn at (1 at 390 pt wide).
@property (nonatomic, readonly) double scale;
// The bottom of the clock face, so the platter can sit under it.
@property (nonatomic, readonly) double clockBottom;
@end
