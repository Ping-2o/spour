// Spotify's crossfade setting, held at AutoMix's length while AutoMix is on and put back afterwards.
// The setting lives on Spotify's preferences implementation (the same object Shared/AdBlock's
// Crossfade.x hooks): its audioCrossfade / audioCrossfadeTime values are saved the first time
// AutoMix takes them over, and restored when it lets go.
#import <Foundation/Foundation.h>
#import "SGAMXAutoMix.h"

// Sets Spotify's crossfade to `milliseconds` (on), saving what the person had first.
void SGAutoMixCrossfadeApply(NSInteger milliseconds);
// Puts the saved value back and forgets it. Safe when nothing was saved.
void SGAutoMixCrossfadeRestore(void);
// Restores as soon as the preferences instance is seen; used at launch when AutoMix is off, so a
// value saved by an earlier run is not left in place.
void SGAutoMixCrossfadeRestoreWhenSeen(void);
// Called by the hook below with the preferences instance HomePod uses; also lets Apply run before
// Spotify has read the setting.
void SGAutoMixCrossfadeNoteInstance(id instance);

// Chroma's object: the crossfade as AutoMix wants it, judged against what Spotify actually applied,
// retried a few times, and the song it belongs to. One shared instance.
@interface SGAutoMixCrossfade : NSObject <SGPlayerStateObserver>
@property (nonatomic) NSInteger applied;
@property (nonatomic) BOOL busy;
@property (nonatomic) NSInteger retries;
@property (nonatomic, copy) NSString *song;
+ (instancetype)shared;
// Asks for `milliseconds` of crossfade for `song`, and why.
- (void)want:(NSInteger)milliseconds why:(NSString *)why;
// Compares what Spotify has with what was asked; re-applies up to three times.
- (void)judge:(id)value;
@end
