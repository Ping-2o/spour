// Builds a recap from the plays of one or more periods: add the plays as they come, then ask for
// the period you want. Counts stay per period, so the same builder can answer a week and the month
// around it.
#import <Foundation/Foundation.h>

@class SGRecap;
@class SGRecapPeriod;
@class SGStatsPlay;

@interface SGRecapBuilder : NSObject

- (instancetype)initWithPeriods:(NSArray<SGRecapPeriod *> *)periods firstWeekday:(NSInteger)firstWeekday;
- (void)addPlay:(SGStatsPlay *)play;
- (SGRecap *)recapOf:(SGRecapPeriod *)period;
- (void)finish;

@end
