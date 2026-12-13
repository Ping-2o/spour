// Picking the period of the stats page: a preset (week, month, year, all time) or a start and end
// day, handed back as epoch seconds. Presented in a navigation controller, over the page's own
// tint so the sheet takes the colour of what it is for.
#import <UIKit/UIKit.h>

@interface SGStatsRangeController : UIViewController

@property (nonatomic, copy) void (^picked)(int64_t from, int64_t to);

- (instancetype)initFrom:(int64_t)from to:(int64_t)to field:(UIColor *)field;

@end
