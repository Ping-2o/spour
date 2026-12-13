// Compatibility: what makes this install awkward (EeveeSpotify, LiveContainer, a Spotify this build
// was not made for), as rows on the Updates page and as a warning once per cause at launch. The
// model and the spotifyglass.*.warned keys live in Shared/Updater/SGUpdater.
#import <UIKit/UIKit.h>
#import "Shared/Updater/SGUpdater.h"

// One row per cause, tapping it shows the alert and stamps the cause's key.
NSArray<SGUpdateRow *> *SGCompatibilityUpdateRows(void);

// Shows a warning for each cause whose key has no stamp yet, one alert after another.
void SGPresentCompatibilityWarningsIfNeeded(void);
