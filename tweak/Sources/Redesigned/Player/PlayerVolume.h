// The redesign's volume row: a slider of the mod's own over Spotify's system volume, with the
// speaker glyphs at its ends, sat above the player's footer row (PlayerFooter.x).
//
//     SGRVolumeSlider   the track, its fill and the two glyphs, dragged and adjusted by VoiceOver
//     SGRVolumeRow      the slider and the hidden MPVolumeView that actually sets the volume
//     SGRVolumeWatcher  the system volume and the output route, watched, so a change elsewhere shows
//
// The volume is the device's, not the app's: only MPVolumeView's own slider may set it, so one is kept
// offscreen and driven. The row reads it back through AVAudioSession's outputVolume.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

// Off until asked for: the player's footer keeps its three glyphs alone.
#define SGRKeyVolumeSlider @"spotifyglass.redesign.player.volumeSlider"
BOOL SGRVolumeSliderEnabled(void);

@interface SGRVolumeSlider : UIControl
@property (nonatomic) float value;   // 0...1
// Called while it is dragged, final when the finger lifts.
@property (nonatomic, copy) void (^moved)(float value, BOOL final);
- (void)setValue:(float)value animated:(BOOL)animated;
@end

@interface SGRVolumeRow : UIView
@property (nonatomic, readonly) SGRVolumeSlider *slider;
// Lays the slider out at the row's width; asks the watcher for the current volume.
- (void)fit;
@end

// Puts the row above `row` inside `host`, once, and keeps it there; takes it away when the setting is
// off. Called on every layout pass of the player's footer.
void SGRVolumeAttachToPlayer(UIView *host, UIView *row);
