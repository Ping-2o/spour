// The queue, watched: when the player reports and the queue it hands out is not the one watched
// last time, it posts `readKey` (a notification name) and remembers the new one under `stateKey`.
// A reader of the queue, such as the mini player's peek card, listens for that instead of comparing
// the queue itself on every report.
//
// The player's public state carries the queue (SPTPlayerState.future / .reverse), so the signature is
// built from it; a player that grows a real queue-change callback can call -player:queueDidChange:.
//
// Threading: main thread only.
#import <Foundation/Foundation.h>
#import "PlayerState.h"

@interface SGQueueWatch : NSObject <SGPlayerStateObserver>
// The notification posted when the queue changed.
@property (nonatomic, copy) NSString *readKey;
// Where the last signature is kept in NSUserDefaults.
@property (nonatomic, copy) NSString *stateKey;
@property (nonatomic) BOOL observingQueue;
- (void)observeQueue;
- (void)player:(id)player queueDidChange:(id)change;
@end
