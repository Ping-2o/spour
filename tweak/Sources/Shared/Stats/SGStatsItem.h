// One row of a ranking: a track, artist or album with how many times it played and for how long,
// where it stood in the period before, and how many periods in a row it has run.
#import "Shared/Stats/Stats.h"

@interface SGStatsItem : NSObject

@property (nonatomic, copy) NSString *uri;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *artwork;
@property (nonatomic, copy) NSString *key;
@property (nonatomic) int64_t plays;
@property (nonatomic) int64_t ms;
@property (nonatomic) BOOL local;
@property (nonatomic, copy) NSString *coverTrack;
@property (nonatomic) int64_t previousPlace;
@property (nonatomic) int64_t run;

@end
