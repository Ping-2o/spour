// Translates SonicKit's Transition into Spotify's AutoMix context keys and hands them on.
#import <Foundation/Foundation.h>
#import "SGAMXAutoMix.h"

// The key set for one plan, as Spotify names it (automix.transition_uri, audio.fade_in_duration,
// the curve arrays...). Exposed so a test or the settings preview can read it without writing.
NSDictionary<NSString *, id> *SGAutoMixKeysForPlan(NSDictionary *plan, SGAMXTrack *from, SGAMXTrack *to);

// Records the keys, applies the crossfade/remote-config settings, and writes them through the
// context writer when one is installed.
void SGAutoMixWritePlan(NSDictionary *plan, SGAMXTrack *from, SGAMXTrack *to);

// The queue/context stage installs this once it can reach ESPContextPlayerClientImpl. It returns
// YES when Spotify kept the keys.
typedef BOOL (^SGAutoMixContextWriter)(NSDictionary<NSString *, id> *keys, NSString *transitionURI, NSString **error);
void SGAutoMixSetContextWriter(SGAutoMixContextWriter writer);
