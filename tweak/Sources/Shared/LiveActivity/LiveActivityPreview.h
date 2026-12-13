// The two ObjC pieces of Chroma's Live Activity that spour's port draws in Swift: the page's live
// lyrics row and the lock screen mock above it. Both are thin: the row reads the line the card would
// show, the preview draws the card and follows the player on a beat timer.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>
#import "Settings/SGModPage.h"

// A row whose subtitle is the line being sung, or what the card says instead.
@interface SGLiveActivityLyricsRow : SGModRow
@end

// The card as it would sit on the lock screen, drawn in Mod Settings.
@interface SGLiveActivityPreview : UIView
// Stops and starts the beat timer without leaving the window, as the page scrolls it away.
- (void)setPinnedPaused:(BOOL)paused;
@end
