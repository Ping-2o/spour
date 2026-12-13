// Listening stats: the hero of the period, its facts, the clock of hours, the streaks, the shelves
// of top songs, artists and albums, the period controls, and the way into the history and a recap.
#import "Settings/SGPage.h"
#import "Shared/Stats/Stats.h"

@interface SGStatsPageController : SGPage

- (instancetype)initWithRange:(SGStatsRange)range anchor:(NSDate *)anchor;
- (instancetype)init;

@end

UIViewController *SGStatsPage(void);
