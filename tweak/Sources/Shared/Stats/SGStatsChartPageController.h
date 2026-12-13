// One group's chart over a period: the title and the bars at the top, then the top songs, artists or
// albums in order, each with its plays, time and where it stood in the period before.
#import "Settings/SGPage.h"
#import "Shared/Stats/Stats.h"

@interface SGStatsChartPageController : SGPage

- (instancetype)initWithGroup:(SGStatsGroup)group span:(SGStatsSpan)span;

@end
