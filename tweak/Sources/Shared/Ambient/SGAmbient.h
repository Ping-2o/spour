// Ambient sounds: rain, fire, the sea and the rest mixed into what you hear, beside your music or
// instead of it, under either look. This is the feature's front door and the one it keeps its state
// in; the engine plays the mix (SGAmbientEngine), the library holds the sounds (SGAmbientLibrary) and
// the redesign draws the mixer (Redesigned/Ambient/SGRAmbientView).
//
//     SGAmbient.m          the state, what a scene is, the sleep timer, the now playing card
//     SGAmbientCatalog.m   a scene and a sound as the library's catalog describes them
//     SGAmbientFiles.m     a sound's file on disk: ciphered reads, the audio stream, a decoded clip
//     SGAmbientLibrary.m   the catalog, its files, downloading and verifying them
//     SGAmbientEngine.m    the AVAudioEngine graph, a layer per sound, voices for one-shot events
//     SGAmbientScene.m     the animated scene: Metal where it draws, a gradient where it cannot
//
// The switches are read at launch, so a change needs a restart; everything else applies at once.
// Threading: main thread, except the engine's own queues and the stream's reader.
#import <UIKit/UIKit.h>
#import "Shared/Player/PlayerState.h"

// The feature's main switch. Off, nothing of it runs: no engine, no downloads, no card.
#define SGKeyAmbient @"spotifyglass.ambient"
// The mix kept between launches: scene, per-sound volumes, levels, music and ambient volume, spatial.
#define SGKeyAmbientState @"spotifyglass.ambient.state"
// Lower the ambient mix while loud music plays.
#define SGKeyAmbientDuck @"spotifyglass.ambient.duck"
// Pause the ambient mix while a podcast plays.
#define SGKeyAmbientPodcastPause @"spotifyglass.ambient.podcastPause"
// How long the sleep timer takes to fade out, in seconds; the choice row stores it.
#define SGKeyAmbientTimerFade @"spotifyglass.ambient.timerFade"
// The Ambient button in the player's ⋯ menu.
#define SGKeyAmbientPlayerSwitch @"spotifyglass.ambient.playerSwitch"
// The Ambient card on Home.
#define SGKeyAmbientHomeCard @"spotifyglass.ambient.homeCard"

// Posted when what the mixer shows changes: the scene, a volume, playing, the timer.
extern NSNotificationName const SGAmbientDidChangeNotification;
// Posted when the catalog or a download changed.
extern NSNotificationName const SGAmbientLibraryDidChangeNotification;
// Posted when the running engine was rebuilt (an interruption, a route change, a reload).
extern NSNotificationName const SGAmbientEngineDidChangeNotification;
// Posted to ask the redesign to open the mixer; object is the Host it opens in, as an NSNumber.
extern NSNotificationName const SGAmbientOpenNotification;

typedef NS_ENUM(NSInteger, SGAmbientHost) {
    SGAmbientHostSheet,     // the mixer on its own, from Mod Settings
    SGAmbientHostPlayer,    // from the player's ⋯ menu
    SGAmbientHostBar,       // from the now playing bar's small card
    SGAmbientHostHome,      // from Home's card
};

typedef NS_ENUM(NSInteger, SGAmbientLevel) {
    SGAmbientLevelLight,
    SGAmbientLevelMedium,
    SGAmbientLevelHeavy,
};

// Nine slots, one per sound the mix can carry at once, the order the catalog is read in.
typedef struct { float v[9]; } SGAmbientMix;

@interface SGAmbient : NSObject <SGPlayerStateObserver>
+ (instancetype)shared;

@property (nonatomic, readonly) NSInteger scene;      // index into the catalog's scenes
@property (nonatomic, readonly) NSInteger level;      // SGAmbientLevel
@property (nonatomic, readonly) SGAmbientMix mix;
@property (nonatomic, readonly) BOOL playing;
@property (nonatomic, readonly) BOOL started;
@property (nonatomic, readonly) NSInteger front;      // the scene the stage shows
@property (nonatomic, readonly) float musicVolume;    // 0...1, what the music is scaled to
@property (nonatomic, readonly) float ambientVolume;  // 0...1, the mix's master
@property (nonatomic, readonly) BOOL spatial;
@property (nonatomic, readonly) NSDate *timerEnd;
@property (nonatomic, readonly) NSDictionary<NSString *, NSNumber *> *volumes;   // sound id -> 0...1

// The scene's name, and a line of the sounds that are up.
- (NSString *)title;
- (NSString *)line;
// The ids of the sounds at or above `mask` (a byte of on/off, one per slot).
- (NSArray<NSString *> *)activeNames:(NSUInteger)mask;
- (float)volumeOfSound:(NSString *)soundID;

// Restore and store the mix in the defaults; called at launch and whenever it changes.
- (void)restore;
- (void)store;

- (void)selectScene:(NSInteger)index;
- (void)stepScene:(NSInteger)step;
- (void)setLevel:(SGAmbientLevel)level;
- (void)setVolume:(float)volume ofSound:(NSString *)soundID;
- (void)toggleSound:(NSString *)soundID;
- (void)setAmbientVolume:(float)volume;
- (void)setMusicVolume:(float)volume;
- (void)setSpatial:(BOOL)spatial;
- (void)bringForward:(NSInteger)index;

- (void)startIfNeeded;
- (void)play;
- (void)pause;
- (void)togglePlaying;

// The sleep timer: cycleTimer steps it (off, then 15, 30, 45, 60, 90, 120 minutes), setTimerMinutes:
// sets one, timerFades: is how long the fade out takes, and timerEnded pauses the mix.
- (void)cycleTimer;
- (void)setTimerMinutes:(NSInteger)minutes;
- (void)timerFades:(NSTimeInterval)seconds;
- (void)timerEnded;

// A remote command from the lock screen, while the ambient mix is what plays: returns whether it is
// one this handles. 0 play, 1 pause, 2 toggle, 3 next scene.
- (BOOL)remote:(NSInteger)command;
- (void)updateNowPlaying;

// Notifications this keeps in step: the library, the engine and the defaults.
- (void)libraryChanged;
- (void)engineChanged;
- (void)defaultsChanged;
@end
