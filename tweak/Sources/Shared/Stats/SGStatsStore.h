// The listening history itself, one SQLite file at Documents/spoti.pw/Stats/history.sqlite: the
// plays table (one row per counted play), its play_artists table, and every read the pages and the
// recap builder do over them. All access is serialized on the object; the file is opened on first
// use and migrated by user_version.
#import "Shared/Stats/Stats.h"

@class SGStatsPlay;
@class SGStatsItem;
@class SGStatsSummary;
@class SGStatsChart;
@class SGStatsTally;
@class SGStatsDocument;

@interface SGStatsStore : NSObject

+ (instancetype)shared;

- (BOOL)open;    // opens and migrates; YES when the file is ready
- (void)close;

// The file itself.
- (int64_t)count;
- (int64_t)firstPlay;    // epoch seconds, 0 when nothing is kept
- (BOOL)isEmpty;
- (void)clear;

// Writing a played track: once it counts it is inserted, and later samples update its ms.
- (int64_t)writePlay:(SGStatsPlay *)play;
- (void)updatePlay:(SGStatsPlay *)play;
// The row of a play of this track started within window seconds of started, 0 when none: a track
// played again soon after keeps one row.
- (int64_t)rowForTrack:(NSString *)track started:(int64_t)started within:(int64_t)window;
// What a row already holds, for a play that continues it.
- (int64_t)msOfRow:(int64_t)row;

// Reading a period.
- (SGStatsSummary *)summaryFrom:(int64_t)from to:(int64_t)to range:(SGStatsRange)range;
- (SGStatsChart *)chartForGroup:(SGStatsGroup)group span:(SGStatsSpan)span;
- (NSArray<SGStatsItem *> *)top:(SGStatsGroup)group from:(int64_t)from to:(int64_t)to limit:(NSInteger)limit;
- (NSArray<NSNumber *> *)hoursFrom:(int64_t)from to:(int64_t)to;      // 24 buckets of ms
- (NSDictionary<NSNumber *, NSNumber *> *)daysFrom:(int64_t)from to:(int64_t)to;
- (NSDictionary<NSNumber *, NSNumber *> *)months;                    // month index -> ms
- (NSArray<NSNumber *> *)distinctDays;                               // sorted day indexes
- (int64_t)musicMsFrom:(int64_t)from to:(int64_t)to;
// Every play in a period, for the recap builder.
- (NSArray<SGStatsPlay *> *)playsFrom:(int64_t)from to:(int64_t)to;

// Import of Spotify's Extended streaming history (a zip or its JSON folder) and of the mod's own
// export, and the export itself.
- (SGStatsTally *)importDocuments:(NSArray<SGStatsDocument *> *)documents;
- (NSURL *)exportToFolder:(NSURL *)folder error:(NSError **)error;

@end
