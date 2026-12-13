// Follows where the song is while it plays, from the microphone's own waveform: the controller hands
// it what it hears, seeds it with where the lyrics think they are, and it answers an estimate. The
// matcher is a correlation over band levels; the exact scoring Chroma uses is in C structs the
// metadata does not open, so this keeps the interface and a documented, simple score.
#import <Foundation/Foundation.h>

// One measured frame: where in the song it was taken, its band levels, and the recording's time.
// The dylib's own struct is the anonymous {?=ddddddi} the methods take.
typedef struct {
    double position;
    double level;
    double low;
    double mid;
    double high;
    double time;
    int count;
} SGWaveFrame;

// A belief that the song is at positions[i] with weights[i], how sure (sd), how much of it to mix and
// how far it may wander (leash). The dylib's is {?=[8d][8d]ddddi}.
typedef struct {
    double positions[8];
    double weights[8];
    double time;
    double sd;
    double mix;
    double leash;
    int count;
} SGWaveSeed;

@interface SGWaveSync : NSObject
@property (nonatomic) BOOL continuous;
@property (nonatomic, copy) void (^onEstimate)(double position, double confidence);

- (void)addSamples:(const float *)samples count:(NSUInteger)count rate:(double)rate at:(double)time;
- (double)frameTime:(NSInteger)frame;
- (void)take:(NSData *)audio rate:(double)rate at:(double)time;
- (const float *)frame:(NSInteger)frame;   // three band levels: low, mid, high
- (void)setContinuous:(BOOL)continuous;
- (void)setMatching:(BOOL)matching;
// The track's own waveform, as the dylib carries it (NSData of band levels). Where Chroma gets it
// from is not visible in the metadata; a caller with none simply never calls this.
- (void)followTrack:(NSData *)wave ready:(void (^)(BOOL ready))ready;
- (void)start;
- (void)apply:(SGWaveSeed)seed;
- (void)seed:(NSArray<NSNumber *> *)positions weights:(NSArray<NSNumber *> *)weights at:(double)time
          sd:(double)sd mix:(double)mix leash:(double)leash;
- (void)stop;
@end
