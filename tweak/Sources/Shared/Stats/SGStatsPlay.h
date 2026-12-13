// One play of one track: what was played, when, for how long, and how far it got towards
// counting. The live watcher fills it as the player reports; an import fills it from a history
// file. `row` is its plays.id once written, `source` 0 for something heard on this iPhone and 1
// for an import, `importKey` the key that keeps an import from being added twice.
#import "Shared/Stats/Stats.h"

@interface SGStatsPlay : NSObject

@property (nonatomic, copy) NSString *track;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *album;
@property (nonatomic, copy) NSString *albumURI;
@property (nonatomic, copy) NSString *artwork;
@property (nonatomic, copy) NSString *context;
@property (nonatomic, copy) NSString *playback;
@property (nonatomic, copy) NSString *importKey;
@property (nonatomic, copy) NSArray<NSDictionary *> *artists;

@property (nonatomic) int64_t started;     // epoch seconds, the play's own start
@property (nonatomic) int64_t zone;        // seconds from GMT at started
@property (nonatomic) int64_t durationMs;
@property (nonatomic) int64_t listenedMs;
@property (nonatomic) int64_t storedMs;    // what the row already holds
@property (nonatomic) int64_t kind;
@property (nonatomic) int64_t row;
@property (nonatomic) int64_t source;

@property (nonatomic) BOOL local;
@property (nonatomic) BOOL counted;
@property (nonatomic) BOOL written;
@property (nonatomic) BOOL discarded;

// 30 seconds, or half of a song shorter than a minute.
@property (nonatomic, readonly) int64_t thresholdMs;
// Counted once what was listened reaches the threshold.
- (BOOL)qualifies;

// The first artist's name, for the plays.artist column.
@property (nonatomic, readonly) NSString *artistName;
// The artists as the JSON string the plays.artists column holds.
@property (nonatomic, readonly) NSString *artistsJSON;

// Export and import: every field that survives a round trip.
- (NSDictionary *)dictionary;
+ (instancetype)playWithDictionary:(NSDictionary *)dictionary;

@end
