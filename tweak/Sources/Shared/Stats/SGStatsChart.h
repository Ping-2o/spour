// A ranking over one period: the top items of one group, how many there were now and before, how
// many of the shown ones found a cover, the music time behind it, and whether the arrows compare
// with an earlier chart.
#import "Shared/Stats/Stats.h"

@class SGStatsItem;

@interface SGStatsChart : NSObject

@property (nonatomic) NSInteger group;
@property (nonatomic, copy) NSArray<SGStatsItem *> *items;
@property (nonatomic) int64_t count;
@property (nonatomic) int64_t previousCount;
@property (nonatomic) int64_t foundCount;
@property (nonatomic) int64_t musicMs;
@property (nonatomic) BOOL compared;
@property (nonatomic) BOOL ranRuns;

@end
