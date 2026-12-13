// Watches Spotify's player and keeps the history: it credits the time a track is really playing
// (a gap never counts for more than 15 seconds, so a pause or a backgrounded app adds nothing),
// writes the play once it counts, and keeps its row growing while it goes on. A track played
// again within ten minutes continues the row it already has.
#import <Foundation/Foundation.h>

@interface SGStatsWatcher : NSObject

+ (instancetype)shared;
- (void)start;

@end
