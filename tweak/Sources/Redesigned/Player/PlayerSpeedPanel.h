// The redesign's Speed and pitch panel: the shared sliders (Shared/Player/SpeedPitch.h: the same
// SGSpeedPitchView the player's ⋯ menu opens onto) in a popover of their own, for a place with no menu
// to put them in -- the up next page's speed capsule (PlayerUpNext.m).
//
// Nothing is drawn twice: the panel hosts SGSpeedPitchPanelMake() and is sized by
// SGSpeedPitchPanelHeight(), so a slider added there turns up here too.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

@interface SGRSpeedPitchPanel : UIViewController <UIPopoverPresentationControllerDelegate>
// Shows the panel in a popover pointing at `bar`, over whatever is on top of the app's screens.
+ (void)presentFromBar:(UIView *)bar;
@end
