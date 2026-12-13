// The Friday shelves, native look: Home carries a few shelves named after the day on Fridays, with no
// identifier of their own. The heading is what says they are Friday's, so HomeDeclutter.x asks this
// state about a section cell and collapses it while spotifyglass.home.hideFriday is on.
#import <UIKit/UIKit.h>

@interface SGHomeFridayState : NSObject
@property (nonatomic, weak) UIView *heading;   // the label naming Friday, once found
@property (nonatomic) NSInteger searches;
@property (nonatomic) NSInteger rechecks;
@property (nonatomic) BOOL pending;
@property (nonatomic) BOOL collapsed;

// Whether this cell is a Friday shelf. Only looks while the switch is on.
- (BOOL)isFriday:(UIView *)cell;
@end
