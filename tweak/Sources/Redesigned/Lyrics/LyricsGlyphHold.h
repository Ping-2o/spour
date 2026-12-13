// A hold on a glyph: the gesture delegate that keeps a long press from stealing the touches of what
// it sits on, and what the hold does. In the Adjust lyrics page the "glyph" is the shader preview, and
// holding it lights the whole song instead of sweeping it.
#import <UIKit/UIKit.h>

@interface SGRLyricsGlyphHold : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIView *glyph;
- (void)held:(UILongPressGestureRecognizer *)press;
@end
