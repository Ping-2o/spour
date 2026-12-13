// Web player: the QR code of the link, as the settings page and its sheet show it. The code is the
// link itself, so a browser that scans it opens the same page; `side` is the square's side and the
// code sits centred in the view, `codeFrame` being where.
//
// Recovered from Chroma's SGWebPlayerCodeView: _code (UIImageView), _shown (NSString), _side
// (double), initWithSide:radius:, showLink and codeFrame.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

@interface SGWebPlayerCodeView : UIView
- (instancetype)initWithSide:(CGFloat)side radius:(CGFloat)radius;
// Draws the current link (SGWebPlayerLink) and remembers it.
- (void)showLink;
// The square the code is drawn in, centred in the view.
@property (nonatomic, readonly) CGRect codeFrame;
@end
