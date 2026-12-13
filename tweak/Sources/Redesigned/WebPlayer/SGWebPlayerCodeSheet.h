// Web player: the link's code full screen, with the link under it and copy, share and close. The
// screen is brightened while it is up, since a QR code is scanned off it, and put back when it goes.
//
// Recovered from Chroma's SGWebPlayerCodeSheet: _code (SGWebPlayerCodeView), _title, _link, _close,
// _copy, _share (labels and buttons), _brightness (double) and _brightened (BOOL).
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

@interface SGWebPlayerCodeSheet : UIViewController
- (instancetype)initWithTitle:(NSString *)title;
// Redraws the code and the link: after a new link, or on appearing.
- (void)refresh;
@end
