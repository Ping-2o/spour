// The runtime half of AutoMix: finds the SonicKit framework and the satellite dylib built for it,
// and calls the planner. Nothing here links SonicKit at build time; the satellite is the only code
// that names its symbols, and it does so weakly.
#import <Foundation/Foundation.h>

// YES once a satellite is loaded and SGAutoMixPlannerMissing() found nothing lacking. When NO,
// reason (optional) says why, in the words the log uses.
BOOL SGAutoMixReady(NSString **reason);

// The planner's answer for two per-song analysis JSONs, as the JSON string SonicKit encoded, or nil.
// On nil, error (optional) receives the planner's message.
NSString *SGAutoMixPlanString(NSString *fromJSON, NSString *toJSON, NSString **error);

// The same answer decoded, for the stage that writes it into Spotify's context.
NSDictionary<NSString *, id> *SGAutoMixPlanJSON(NSString *fromJSON, NSString *toJSON, NSString **error);
