// Web player: Spotify's player, watched for the page. The page shows what is playing and, when it is
// allowed to control it, sends commands back; this keeps the snapshot it draws in step with the
// player even before the page has said anything of its own.
//
// Recovered from Chroma's SGWebPlayerWatch, an SGPlayerStateObserver singleton made with +init.
//
// Threading: SGPlayerStateObserver calls arrive on the main thread; +init is safe anywhere.
#import <Foundation/Foundation.h>
#import "Shared/Player/PlayerState.h"

@interface SGWebPlayerWatch : NSObject <SGPlayerStateObserver>
+ (instancetype)init;   // the one watcher, added to the player's observers the first time
- (void)playerStateDidChange:(SPTPlayerState *)state;
// A report the page sent back about the player, as an NSDictionary: "command" and its value.
- (void)playerDidReport:(NSDictionary *)report;
@end
