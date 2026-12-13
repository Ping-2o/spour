// AutoMix's models and its player-state watcher, under either look: what Spotify already knows about
// a track, and the pair (playing, up next) the planner is asked about.
//
// AutoMix itself is Apple's SonicKit planner reached through the satellite dylibs; this side owns
// the plumbing only. See docs/tweaks.md and the AutoMix spec for the flow: the player state gives a
// from/to pair, SGAMXTrack turns each into a track, and SGAMXTransitionWatcher asks the planner
// for a plan and logs it. Writing the plan back into Spotify's queue/context is the next stage.
#import <Foundation/Foundation.h>
#import "Shared/Player/PlayerState.h"

@class SPTPlayerTrack;

// AutoMix's settings keys (docs/tweaks.md). The master switch is read at launch.
#define SGKeyAutoMixEnabled @"spotifyglass.automix"
#define SGKeyAutoMixMode @"spotifyglass.automix.mode"
#define SGKeyAutoMixStyle @"spotifyglass.automix.style"
#define SGKeyAutoMixLength @"spotifyglass.automix.length"
#define SGKeyAutoMixEffects @"spotifyglass.automix.effects"
#define SGKeyAutoMixNativeStyles @"spotifyglass.automix.native-styles"
#define SGKeyAutoMixCrossfadeSetting @"spotifyglass.automix.crossfade-setting"
#define SGKeyAutoMixCrossfadeSaved @"spotifyglass.automix.crossfade.saved"
#define SGKeyAutoMixQueueDropsKeys @"spotifyglass.automix.queue-drops-keys"
#define SGKeyAutoMixArtwork @"spotifyglass.automix.artwork"
#define SGKeyAutoMixShowProgress @"spotifyglass.automix.show-progress"
#define SGKeyAutoMixShowQueue @"spotifyglass.automix.show-queue"
#define SGKeyAutoMixInfo @"spotifyglass.automix.info"
// The last translated plan, kept as JSON for the settings page and the log while the ESP write is
// still a hook.
#define SGKeyAutoMixLastPlan @"spotifyglass.automix.last-plan"

BOOL SGAMXEnabled(void);

// Spotify's lifetime protocol. The satellite side has no SPTEsperantoLifetime header, so it is
// declared here by the name the runtime knows; SGAMXDeferredLifetime conforms to it.
@protocol SPTEsperantoLifetime <NSObject>
- (void)cancel;
@end

// One track as AutoMix needs it: identity, the beats Spotify already has, and its length.
@interface SGAMXTrack : NSObject
@property (nonatomic, copy) NSString *uri;
@property (nonatomic, copy) NSString *rowID;
@property (nonatomic, copy) NSString *playableURI;
@property (nonatomic, copy) NSString *beatsHash;
@property (nonatomic) double bpm;
@property (nonatomic) double itemSpeed;
@property (nonatomic, readonly) double duration;   // seconds
+ (instancetype)trackWithPlayerTrack:(SPTPlayerTrack *)track duration:(double)duration;
@end

// A stand-in track for the queue: just the tags the player and the UI read.
@interface SGAMXSyntheticTrack : NSObject
@property (nonatomic, strong) id URI;
@property (nonatomic, copy) NSString *UID;
@property (nonatomic, copy) NSString *artistName;
@property (nonatomic, copy) NSString *trackTitle;
@property (nonatomic, copy) NSDictionary *metadata;
+ (instancetype)trackWithURI:(id)URI title:(NSString *)title artist:(NSString *)artist;
@end

// Keeps an Esperanto lifetime alive for deferred work and cancels it cleanly.
@interface SGAMXDeferredLifetime : NSObject <SPTEsperantoLifetime>
@property (nonatomic, strong) id<SPTEsperantoLifetime> inner;
@property (nonatomic) BOOL cancelled;
- (void)cancel;
@end

// Observes one context/track pair.
@interface SGAutoMixWatch : NSObject <SGPlayerStateObserver>
@property (nonatomic, copy) NSString *context;
@property (nonatomic, copy) NSString *track;
// spour addition: what to run when the pair is playing; nil just logs.
@property (nonatomic, copy) void (^changed)(void);
- (void)start;
@end

// Asks the planner about one from/to pair and logs the answer. Repeats of the same pair are ignored.
@interface SGAMXTransitionWatcher : NSObject <SGPlayerStateObserver>
- (void)watchFrom:(SGAMXTrack *)from to:(SGAMXTrack *)to;
- (void)reset;
@end

// Wakes on player-state changes and hands the playing/up-next pair to the watcher.
@interface SGAMXObserver : NSObject <SGPlayerStateObserver>
+ (instancetype)shared;
@end
