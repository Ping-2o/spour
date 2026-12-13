// Spotify's remote configuration, overridden while AutoMix holds the crossfade and put back after.
//
// Spotify keeps its remote-config values in files under Library/Application Support/remote-config.
// AutoMix wants audio.crossfade_v2 and audio.crossfade.time_v2 at its own length, so each file that
// carries them is copied to <file>.original, the overridden copy is written to <file>.written, and the
// file is replaced. Restore puts every .original back and removes the .written copies; the list of
// files touched survives in the mod's defaults so a crash does not leave them overridden.
#import <Foundation/Foundation.h>

// Overrides the two crossfade keys in every remote-config file that has them.
void SGAutoMixRemoteConfigApply(BOOL enabled, NSInteger milliseconds);
// Puts the saved originals back. Safe when nothing was saved.
void SGAutoMixRemoteConfigRestore(void);
