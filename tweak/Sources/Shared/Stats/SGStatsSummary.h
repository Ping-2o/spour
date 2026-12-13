// Everything a period adds up to, read once by SGStatsStore and shown by the page: the time and
// plays, the top tracks, artists and albums, the hours of the day and the days with music, the
// streaks, and the period before it for the comparison line.
#import "Shared/Stats/Stats.h"

@class SGStatsItem;

@interface SGStatsSummary : NSObject

@property (nonatomic) NSInteger range;
@property (nonatomic) int64_t ms;
@property (nonatomic) int64_t plays;
@property (nonatomic, copy) NSArray<SGStatsItem *> *tracks;
@property (nonatomic, copy) NSArray<SGStatsItem *> *artists;
@property (nonatomic, copy) NSArray<SGStatsItem *> *albums;
@property (nonatomic, copy) NSArray<NSNumber *> *hours;   // 24 buckets of ms
@property (nonatomic) int64_t currentStreak;              // days, up to today
@property (nonatomic) int64_t bestStreak;                 // days, the longest run ever
@property (nonatomic, copy) NSDate *firstPlay;
@property (nonatomic, copy) NSDate *rangeStart;
@property (nonatomic) SGStatsSpan span;
@property (nonatomic) int64_t previousMs;
@property (nonatomic, copy) NSDictionary<NSNumber *, NSNumber *> *days; // day index -> ms

@end
