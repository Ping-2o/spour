// The queue as data, under either look: what is playing, what came before and what comes next, read
// from the state SPTPlayerState hands out (Headers/SPTPlayer.h: `future` and `reverse`, nearest first).
// Nothing here draws: the redesign's up next page (Redesigned/Player/PlayerUpNext) is one reader.
//
// Spotify keeps the queue itself and the mod only reads it: reordering, removing and inserting are
// queue edits the player's public commands do not offer, so a reader acts by skipping to a track.
//
// Threading: main thread only (the state is published there by PlayerState.x).
#import <Foundation/Foundation.h>
#import "Headers/SPTPlayer.h"

@interface SGQueueItem : NSObject
// One entry of SPTPlayerState.future or .reverse, or its track, in the words Spotify gives.
+ (instancetype)itemWithTrack:(SPTPlayerTrack *)track;
@property (nonatomic, readonly) NSString *title;
@property (nonatomic, readonly) NSString *artist;
@property (nonatomic, readonly) NSString *album;
@property (nonatomic, readonly) NSString *uri;
// The track's length in milliseconds, 0 when Spotify did not say (metadata's "duration").
@property (nonatomic, readonly) double durationMs;
// The SPTPlayerTrack it came from, so a tap can hand it back to -skipToNextTrackWithOptions:track:.
@property (nonatomic, readonly) SPTPlayerTrack *track;
@end

@interface SGQueueSnapshot : NSObject
// A state's queue in three lists: the track playing, the ones played (newest first) and the ones to
// come (nearest first). Shuffle and repeat are the state's own.
+ (instancetype)snapshotWithState:(SPTPlayerState *)state;
@property (nonatomic, readonly) SGQueueItem *current;
@property (nonatomic, readonly) NSArray<SGQueueItem *> *history;
@property (nonatomic, readonly) NSArray<SGQueueItem *> *next;
@property (nonatomic, readonly) BOOL shuffle;
// 0 off, 1 the context, 2 the track, as SPTPlayerOptions has it.
@property (nonatomic, readonly) NSInteger repeatMode;
- (BOOL)isEqualToList:(SGQueueSnapshot *)other;
@end
