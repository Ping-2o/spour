// The transition info panel: what AutoMix is doing right now, refreshed on a timer while it is in a
// window. The player dot is a small host for the playing/next pair; the text is the status.
#import <UIKit/UIKit.h>

@interface SGAutoMixInfoView : UIView
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, strong) UIView *player;
- (void)refresh;
@end
