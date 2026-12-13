// The strip under the mixer that keeps the music in reach: the cover, the song and the artist, Play
// or Pause and Next, on a glass capsule. It follows Spotify's player like the now playing bar does,
// and hides itself when nothing plays.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>
#import "Shared/Player/PlayerState.h"

@interface SGRAmbientMusicStrip : UIView <SGPlayerStateObserver>
@property (nonatomic, copy) void (^onOpen)(void);   // a tap on the cover opens the player
@end
