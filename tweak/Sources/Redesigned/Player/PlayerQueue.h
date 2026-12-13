// The redesign's queue watch: one observer of the player's state that tells the up next page when the
// queue changed, and the small row the queue list keeps for a heading that folds away.
//
//     SGRQueueBarWatcher     the state observer behind the up next capsule bar (PlayerUpNext.m)
//     SGRQueueTransitionRow  a label that folds to nothing, for a section that comes and goes
//
// Threading: main thread only.
#import <UIKit/UIKit.h>
#import "Shared/Player/PlayerState.h"

@interface SGRQueueBarWatcher : NSObject <SGPlayerStateObserver>
// Called on the main thread after each report, with the state that changed. The watcher holds the
// block, not itself: whatever made it keeps it alive.
@property (nonatomic, copy) void (^onChange)(SPTPlayerState *state);
@end

@interface SGRQueueTransitionRow : UIView
@property (nonatomic, readonly) UILabel *label;
// Show or fold the row: hidden and zero height when not shown.
- (void)setShown:(BOOL)shown;
@end
