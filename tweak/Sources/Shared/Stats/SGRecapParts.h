// The pieces a recap story is assembled from: a line of its script, a repeated moment, the context a
// story is told with, the tally a period adds up to, and one track the recap knows.
#import <Foundation/Foundation.h>
#import "Shared/Stats/Stats.h"

@class SGRecap;
@class SGRecapPeriod;
@class SGStatsItem;

@interface SGRecapLine : NSObject
@property (nonatomic) NSInteger priority;
@property (nonatomic) NSTimeInterval when;
@property (nonatomic, copy) NSString *text;
@end

@interface SGRecapMoment : NSObject
@property (nonatomic, strong) SGStatsItem *item;
@property (nonatomic) int64_t day;
@property (nonatomic) NSInteger count;
@end

@interface SGRecapStoryContext : NSObject
@property (nonatomic, strong) SGRecap *recap;
@property (nonatomic) NSInteger seed;
@property (nonatomic) BOOL again;
@property (nonatomic) BOOL share;
// The words of one card: "title", "time", "plays", "topTrack", "topArtist", "topAlbum".
- (NSString *)say:(NSString *)key;
@end

@interface SGRecapTally : NSObject
@property (nonatomic, strong) SGRecapPeriod *period;
@property (nonatomic, strong) SGRecapPeriod *previous;
@property (nonatomic) int64_t ms;
@property (nonatomic) int64_t previousMs;
@property (nonatomic) int64_t musicMs;
@property (nonatomic) int64_t podcastMs;
@property (nonatomic) int64_t plays;
@property (nonatomic) int64_t repeats;
@property (nonatomic) int64_t night;
@property (nonatomic) int64_t morning;
@property (nonatomic) int64_t lastBefore;
@property (nonatomic) int64_t allTime;
@property (nonatomic, copy) NSDictionary *tracks;
@property (nonatomic, copy) NSDictionary *artists;
@property (nonatomic, copy) NSDictionary *albums;
@property (nonatomic, copy) NSDictionary *previousArtists;
@property (nonatomic, copy) NSDictionary *previousTracks;
@property (nonatomic, copy) NSDictionary *days;
@property (nonatomic, copy) NSDictionary *months;
@end

@interface SGRecapTrack : NSObject
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *artwork;
@property (nonatomic, copy) NSString *album;
@property (nonatomic, copy) NSString *albumURI;
@property (nonatomic) BOOL local;
@end
