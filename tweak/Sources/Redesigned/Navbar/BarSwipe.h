// The swipe that drives the bar's capsule and pages: the gesture's delegate, the direction it went
// and the blocks to run for it. Ported from Chroma's SGRBarSwipe (01-core-dylib-members.md).
#import <UIKit/UIKit.h>

@interface SGRBarSwipe : NSObject <UIGestureRecognizerDelegate>
// A swipe up on the capsule opens the player.
@property (nonatomic, copy) void (^capsuleAction)(void);
// A sideways swipe, by direction (UISwipeGestureRecognizerDirection).
@property (nonatomic, copy) void (^other)(NSInteger direction);
// Told while the finger runs, so the bar can follow it.
@property (nonatomic, copy) void (^dragging)(BOOL dragging);

// Whether the gesture may begin now; a second hand is refused while one drives.
- (BOOL)hand:(UIGestureRecognizer *)hand began:(BOOL)began;
- (void)otherSwiped:(UIGestureRecognizer *)other state:(NSInteger)state;
- (void)swiped:(UISwipeGestureRecognizer *)swipe;
@end
