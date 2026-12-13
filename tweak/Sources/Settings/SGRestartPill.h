// The restart bar: a glass pill with a Restart button, a line of what changed and a smaller detail,
// shown when a setting cannot apply until Spotify starts again. Ported from Chroma's settings shell.
#import <UIKit/UIKit.h>

// A button that will not send its action for a while after it was armed, so a tap that lands as the
// pill appears does not restart Spotify by accident.
@interface SGRestartButton : UIButton
@property (nonatomic) CFTimeInterval armedAt;
@end

@interface SGRestartPill : UIView
@property (nonatomic, readonly) UILabel *label;
- (void)arm;   // holds the Restart button off for a moment
- (void)showText:(NSString *)text detail:(NSString *)detail;
@end

// Puts a pill at the bottom of whatever is on screen and takes it away once Spotify restarts (or
// after it has been up a while). The text is what changed; detail is the smaller second line.
void SGRestartOffer(NSString *text, NSString *detail);
