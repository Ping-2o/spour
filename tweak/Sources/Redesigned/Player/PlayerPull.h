// Drag open: pulling up on the now playing bar (or the mini player on it) opens the player, and
// pulling down on the player closes it, following the finger far enough to show which way it will go.
//
//     SGRPlayerPull   the gesture's delegate and the move, one shared object for both directions
//
// Spotify presents the player itself, so the pull does not animate the presentation: it moves the bar
// (or the capsule on it) with the finger, and lets the pull go to Spotify's own tap on the way up, or
// dismisses the presented player on the way down. On by default (SGRKeyDragOpen, PlayerMini.h).
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

BOOL SGRPlayerPullEnabled(void);
// Opens the player from the bar, the way a tap on it does: the bar's own control is sent a touch up
// inside. NO when the bar had nothing to send it to.
BOOL SGRPlayerPullOpen(void);
// Closes the presented player, if one is presented. NO when there was none.
BOOL SGRPlayerPullClose(void);

@interface SGRPlayerPull : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)pulled:(UIPanGestureRecognizer *)pan;
@end
