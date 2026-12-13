// The Friday shelves: on Fridays Home carries a few shelves named after the day ("Made for you this
// Friday", "Friday picks"). Spotify gives them no identifier of their own, only the heading, so the
// state keeps the heading it found and how often it has looked, and HomeSections.x drops the cell
// while SGRHomeHideFriday is on.
#import <UIKit/UIKit.h>

@interface SGRHomeFridayState : NSObject
@property (nonatomic, weak) UIView *heading;   // the label naming Friday, once found
@property (nonatomic) NSInteger searches;      // headings looked at
@property (nonatomic) NSInteger rechecks;      // passes since the heading was found
@property (nonatomic) BOOL pending;            // a cell whose heading is not in yet
@property (nonatomic) BOOL collapsed;          // a Friday cell this state dropped

// Whether this cell is a Friday shelf. Only looks while SGRHomeHideFriday is on.
- (BOOL)isFriday:(UIView *)cell;
@end
