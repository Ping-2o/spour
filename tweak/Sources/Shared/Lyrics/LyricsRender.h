// The state of a shader's still and clip render, shared by whoever asks for one: whether it has been
// tried or is running, what came back, and the waiters queued for it. The rendering itself is the
// still taker's (Redesigned/Lyrics/LyricsStillTaker.h).
#import <Foundation/Foundation.h>

@interface SGLyricsRender : NSObject
@property (nonatomic, copy) NSData *still;      // the still image's data
@property (nonatomic, copy) NSURL *file;        // where the clip was written
@property (nonatomic) BOOL stillTried, stillRunning, clipTried, clipRunning, clipAsked;
@property (nonatomic, strong) NSMutableArray *stillWaiters, *clipWaiters;
@end
