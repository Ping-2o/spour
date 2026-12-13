// Where the lyrics are in the song, kept as a clock that can be nudged: a waveform step, a Shazam
// offset or a tap each says the song is somewhere, and the clock eases to it instead of jumping. The
// controller's lyrics follow this position. Chroma's judgements (how sure a step must be before it is
// taken, how long a match stays good) are timing heuristics in the methods, and only their state is
// visible in the metadata, so the rules here are documented and simple.
#import <Foundation/Foundation.h>
#import "SGWaveSync.h"

@interface SGSongSync : NSObject
@property (nonatomic, readonly) double rate;
@property (nonatomic, readonly) BOOL following;
@property (nonatomic) BOOL automatic;   // keep syncing after a match
@property (nonatomic) BOOL waveform;
@property (nonatomic, readonly) BOOL syncing;
@property (nonatomic, copy) void (^matching)(double position);
@property (nonatomic, copy) void (^synced)(double position);
@property (nonatomic, copy) BOOL (^ask)(double position, double seconds);
@property (nonatomic) double askSeconds;
@property (nonatomic, copy) void (^seed)(NSArray<NSNumber *> *positions, NSArray<NSNumber *> *weights);
@property (nonatomic, copy) void (^log)(NSString *line);

- (instancetype)initWithPosition:(double)position at:(double)time rate:(double)rate;
- (double)positionAt:(double)time;
- (void)say:(NSString *)line;
- (void)rebase:(double)position to:(double)time cruise:(double)cruise slew:(double)slew until:(double)until;
- (void)jumpTo:(double)position at:(double)time why:(NSString *)why;
// Asks Shazam for a sample at the clock, unless one went out too recently; YES when it asked.
- (BOOL)ask:(NSInteger)kind at:(double)time seconds:(double)seconds;
- (BOOL)ask:(NSInteger)kind at:(double)time;
// The waveform stepped back by `back` at `time`; YES when that was taken.
- (BOOL)backed:(double)back at:(double)time;
- (void)addWave:(SGWaveFrame)wave at:(double)time;
- (void)addMatch:(double)position at:(double)time;
- (void)matchFailed;
- (void)addTap:(double)position at:(double)time;
- (void)followShazam:(double)position at:(double)time;
- (void)tick:(double)time;
- (void)syncAt:(double)time;
- (void)syncWave:(SGWaveFrame)wave at:(double)time;
- (void)syncMatch:(double)position at:(double)time;
- (void)syncCheck:(double)time;
- (void)syncTo:(double)position at:(double)time why:(NSString *)why;
- (void)syncEnd:(NSInteger)reason at:(double)time why:(NSString *)why;
@end
