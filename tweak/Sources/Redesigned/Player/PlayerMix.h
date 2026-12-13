// The mix stage: the cover crossfading from one song to the next over the player, with a wash of the
// two artworks' colours behind it.
//
//     SGRPlayerMixCard   one song's face: picture, optional video, dim
//     SGRPlayerMixStage  the two cards, the wash, and the clock that moves between them
//     SGRPlayerMixTicker the display link target
//     SGRPlayerMixWatcher the player's reports, for a stage that wants to start on a change
//
// SGRMixPlay puts one over a view and takes it away when it is done; the mini player calls it when its
// artwork changes (PlayerMini.m).
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

// The mix stage's switch, on until turned off.
#define SGRKeyMixStage @"spotifyglass.redesign.player.mixStage"
BOOL SGRMixStageEnabled(void);

// Crossfades `fromImage` to `toImage` in a stage over `host`, sized to it.
void SGRMixPlay(UIView *host, UIImage *fromImage, UIImage *toImage);
