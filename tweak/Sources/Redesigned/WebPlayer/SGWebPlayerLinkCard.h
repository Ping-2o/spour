// Web player: the card that puts the link, its code and sharing in one place. It sits under a page's
// title while the code is small, and `grow` opens it out: the code grows, the scan line appears and
// the copy and share buttons come in.
//
// Recovered from Chroma's SGWebPlayerLinkCard: _code (SGWebPlayerCodeView), _grow (UIView), _dot,
// _status, _link, _scan (labels), _copy and _share (buttons).
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

@interface SGWebPlayerLinkCard : UIView
// Redraws the status, the link and the code.
- (void)refresh;
// Opens the card out to its full height; calls `completion` when the animation ends.
- (void)grow;
@end
