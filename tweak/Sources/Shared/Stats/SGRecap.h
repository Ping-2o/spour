// Everything one period's recap tells: the time and plays, the top tracks, artists and albums,
// the hours and weekdays, the day it peaked, streaks and sessions, and the smaller facts the
// story cards draw from. SGRecapBuilder fills it from the history.
#import <Foundation/Foundation.h>
#import "Shared/Stats/Stats.h"

@class SGRecapPeriod;
@class SGStatsItem;

@interface SGRecap : NSObject

@property (nonatomic, strong) SGRecapPeriod *period;
@property (nonatomic) int64_t ms;
@property (nonatomic) int64_t previousMs;
@property (nonatomic) int64_t musicMs;
@property (nonatomic) int64_t podcastMs;
@property (nonatomic) int64_t plays;
@property (nonatomic) int64_t trackCount;
@property (nonatomic) int64_t artistCount;
@property (nonatomic) int64_t albumCount;
@property (nonatomic, copy) NSArray<SGStatsItem *> *tracks;
@property (nonatomic, copy) NSArray<SGStatsItem *> *artists;
@property (nonatomic, copy) NSArray<SGStatsItem *> *albums;
@property (nonatomic, copy) NSArray<NSNumber *> *hours;      // 24 buckets of ms
@property (nonatomic, copy) NSArray<NSNumber *> *weekdays;   // 7 buckets of ms, Sunday first
@property (nonatomic) int64_t topDay;
@property (nonatomic) int64_t topDayMs;
@property (nonatomic) int64_t activeDays;
@property (nonatomic) int64_t bestStreak;
@property (nonatomic) int64_t sessionMs;
@property (nonatomic) int64_t sessionStart;
@property (nonatomic) int64_t sessionEnd;
@property (nonatomic, strong) SGStatsItem *onRepeat;
@property (nonatomic, strong) SGStatsItem *nightSong;
@property (nonatomic, strong) SGStatsItem *morningSong;
@property (nonatomic, strong) SGStatsItem *comeback;
@property (nonatomic) int64_t comebackDays;
@property (nonatomic) int64_t artistRun;
@property (nonatomic) int64_t artistPreviousRank;
@property (nonatomic, strong) SGStatsItem *previousTopArtist;
@property (nonatomic) double artistShare;
@property (nonatomic) double loyalty;
@property (nonatomic) double discoveryShare;
@property (nonatomic) double weekendShare;
@property (nonatomic) int64_t artistFirstYear;
@property (nonatomic) BOOL artistNew;
@property (nonatomic) BOOL trackNew;
@property (nonatomic) BOOL trackRepeat;
@property (nonatomic) int64_t trackFirstDay;
@property (nonatomic) int64_t trackAllTimeRank;
@property (nonatomic) int64_t trackAllTimePlays;
@property (nonatomic) int64_t biggestSince;
@property (nonatomic) NSInteger periodsBefore;
@property (nonatomic, strong) SGRecapPeriod *biggerPeriod;
@property (nonatomic, copy) NSArray<NSNumber *> *monthly;    // 12 buckets of ms
@property (nonatomic, copy) NSArray<NSNumber *> *years;      // a few years of ms

- (NSString *)title;

@end
