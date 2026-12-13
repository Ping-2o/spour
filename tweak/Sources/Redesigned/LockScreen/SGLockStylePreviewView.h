// The lock screen preview on a style's settings page: a phone stage with the clock, the style's card
// and the media platter, redrawn when the style or the song changes.
#import <UIKit/UIKit.h>

@interface SGLockStylePreviewView : UIView
// Redraws at the next run loop turn, however many changes ask in one turn.
- (void)showSoon;
- (void)show;
@end
