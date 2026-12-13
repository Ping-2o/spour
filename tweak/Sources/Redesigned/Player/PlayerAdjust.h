// The player's Adjust page: a live mini player at the top of the page and a row of chips under it for
// the buttons it shows, so a change is seen before the page is left.
//
//     SGRPlayerButtonChips  the chips: one row of names per row, lit while their setting is on
//     SGRPlayerAdjustPage   the page: its showcase (the mini player and the chips) over its rows
//
// The chips store SGRMiniControl bitmask under SGRKeyMiniControls, which SGRMiniPlayer reads at launch
// (PlayerMini.h). The page is opened from Now playing (NowPlayingBarSettings.m).
//
// Threading: main thread only.
#import <UIKit/UIKit.h>
#import "Settings/SGModPage.h"

@interface SGRPlayerButtonChips : UIView
// `rows` holds an array of chip titles per row; `names` is one accessibility name per chip, in order.
- (instancetype)initWithRows:(NSArray<NSArray<NSString *> *> *)rows names:(NSArray<NSString *> *)names;
- (void)show;
- (void)setOn:(BOOL)on forChip:(NSString *)title;
// Called with the chip's title when one is tapped.
@property (nonatomic, copy) void (^flipped)(NSString *title);
@end

@interface SGRPlayerAdjustPage : SGModPage
+ (instancetype)page;
// The view over the rows: the mini player and its chips.
@property (nonatomic, strong) UIView *showcase;
@end
