// Spatial voice in the redesign's lyrics: the settings the preview and the player's placement read,
// their page, and the preview card. The voice is placed in front of the listener, and with head
// tracking (AirPods that follow the head) it stays where it was put as the head turns. The card hosts
// SGRSpatialVoiceScene (SGRSpatialVoiceScene.h) when Metal is available and draws a still preview
// otherwise.
#import <UIKit/UIKit.h>

#define SGRKeySpatialVoice @"spotifyglass.redesign.spatialVoice"                 // off until switched on
#define SGRKeySpatialVoiceDistance @"spotifyglass.redesign.spatialVoice.distance" // metres from the listener
#define SGRKeySpatialVoiceRoom @"spotifyglass.redesign.spatialVoice.room"         // 0 is dry
#define SGRKeySpatialVoiceWidth @"spotifyglass.redesign.spatialVoice.width"       // how far the instruments spread
#define SGRKeySpatialVoiceBack @"spotifyglass.redesign.spatialVoice.back"         // comes back to the front after a while
#define SGRKeySpatialVoiceBackTenths @"spotifyglass.redesign.spatialVoice.backTenths" // and after how many tenths of a second

BOOL SGRSpatialVoiceOn(void);
double SGRSpatialVoiceDistance(void);
double SGRSpatialVoiceRoom(void);
double SGRSpatialVoiceWidth(void);
BOOL SGRSpatialVoiceBack(void);
double SGRSpatialVoiceBackTenths(void);

// The page behind the lyrics' Spatial voice button: the switch, the preview, and the sound settings.
UIViewController *SGRSpatialVoiceSettingsPage(void);

// The preview: a head in the middle, the voice and the instruments placed in front of it at the
// distance and width the settings give. It is a still drawing, not the Metal scene.

@interface SGRSpatialVoiceCardView : UIView
- (void)refresh;
@end
