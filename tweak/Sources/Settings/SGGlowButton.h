// The mod's own call-to-action button: glass, a coloured fill and rim, a glow behind it that turns
// and breathes while the window is up, and a label with a symbol. Ported from Chroma's settings shell.
#import <UIKit/UIKit.h>

@interface SGGlowButton : UIControl
// `prominent` fills the glass with the colour; otherwise the colour is the symbol's and the rim's.
- (instancetype)initWithTitle:(NSString *)title symbol:(NSString *)symbol color:(UIColor *)color prominent:(BOOL)prominent;
@end
