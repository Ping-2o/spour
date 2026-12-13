// The ambient card in the now playing bar and the two watchers that keep the redesign's ambient
// pieces in step with Spotify's player. The card is the scene's small picture, Play or Pause and
// Next scene; the watchers only tell when the player changed, and each view refreshes itself.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>
#import "Shared/Player/PlayerState.h"

extern NSNotificationName const SGRAmbientPlayerDidChangeNotification;

@interface SGRAmbientBarOverlay : UIView
- (void)refresh;
- (void)placeArtwork:(CGRect)artwork radius:(CGFloat)radius;
- (void)togglePlay;
- (void)nextScene;
- (void)open;
@end

@interface SGRAmbientBarWatcher : NSObject <SGPlayerStateObserver>
@end

@interface SGRAmbientPlayerWatcher : NSObject <SGPlayerStateObserver>
@end

// Adds the watchers to the player's observers, once.
void SGRAmbientStartWatching(void);
