// Plays a find's recording back, for the history list's little player. One at a time; a new find
// stops the one before it.
#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>

@class SGSongFind;

@interface SGSongPlayback : NSObject
@property (nonatomic, readonly, strong) SGSongFind *find;
@property (nonatomic, readonly) BOOL playing;
@property (nonatomic, readonly) double time;
@property (nonatomic, copy) void (^onChange)(void);
// Starts the find (or stops it when it is the one already playing); returns whether it plays now.
- (BOOL)toggle:(SGSongFind *)find;
- (void)stop;
@end
