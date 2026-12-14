// The ambient mixer: an AVAudioEngine graph of a mixer, a limiter and a spatial environment, with a
// layer per sound and a pool of voices for one-shot events.
//
// A layer plays one sound: two player nodes (a and b) cross-fade so a loop can restart without a gap,
// a stream fed from the sound's file, and a gain the mixer ramps instead of stepping. A voice plays
// one event (a thunder crack, a bird) and goes back to the pool when it ends. Music ducking lowers
// the whole mix while Spotify plays, and the environment places it around the listener when Spatial
// is on.
//
// Threading: the public methods are main thread; the graph and the streams live on the engine's
// serial queue, and the tick on a dispatch timer.
#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import "Shared/Ambient/SGAmbientFiles.h"

typedef struct {
    float from, to, cur;
    double start, length;
} SGAmbientRamp;

@interface SGAmbientVoice : NSObject
@property (nonatomic, strong) AVAudioPlayerNode *player;
@property (nonatomic) BOOL busy;
@property (nonatomic, copy) NSString *clipName;   // the event clip it plays, kept from eviction
@end

@interface SGAmbientLayer : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic) SGAmbientRamp ramp;
@property (nonatomic) float gain;      // what the mix asks for
@property (nonatomic) float applied;   // what the graph has
@property (nonatomic) BOOL generated;
@property (nonatomic, strong) SGAmbientStream *stream;
@property (nonatomic, copy) NSString *bedName;
@property (nonatomic) BOOL loading;
@property (nonatomic) BOOL missing;
@property (nonatomic) BOOL feeding;
@property (nonatomic) unsigned long long generation;
@property (nonatomic) unsigned long long releaseToken;
@property (nonatomic) unsigned long long eventToken;
@property (nonatomic) unsigned long long attachToken;
@property (nonatomic) NSInteger queued;
@property (nonatomic, strong) AVAudioNode<AVAudioMixing> *a;
@property (nonatomic, strong) AVAudioNode<AVAudioMixing> *b;
@property (nonatomic) NSInteger lastEvent;
@property (nonatomic) double busyUntil;
@end

@interface SGAmbientEngine : NSObject
@property (nonatomic, readonly) BOOL running;
@property (nonatomic, readonly) BOOL spatial;
@property (nonatomic, readonly) BOOL ducking;
+ (instancetype)shared;

- (void)setSpatial:(BOOL)spatial;
- (void)setDucking:(BOOL)ducking;
- (void)setVolume:(float)volume forSound:(NSString *)soundID ramp:(double)seconds;
- (void)setVolume:(float)volume forSoundID:(NSString *)soundID ramp:(double)seconds;
- (void)silenceAllExcept:(NSSet<NSString *> *)soundIDs ramp:(double)seconds;
- (SGAmbientLayer *)layerFor:(NSString *)soundID;
- (void)setLevel:(float)level ofLayer:(SGAmbientLayer *)layer ramp:(double)seconds;
- (void)setMaster:(float)volume ramp:(double)seconds;

- (void)play;
- (void)startWithRetries:(NSUInteger)retries why:(NSString *)why;
- (void)watch;
- (void)unwatch;
- (void)pauseWithFade:(double)seconds;
- (void)shutdown;
- (void)reloadSounds;
- (void)setListenerYaw:(float)yaw pitch:(float)pitch roll:(float)roll;
- (void)once:(NSString *)key message:(NSString *)message;
- (void)notifyState;

// The graph, one step at a time; exposed as the binary has them.
- (void)activateSession;
- (BOOL)buildGraph;
- (void)teardownGraph;
- (BOOL)startEngine;
- (void)pauseEngine;
- (void)restart:(NSString *)why;
- (void)interruption:(NSUInteger)type options:(NSUInteger)options;
- (void)routeChanged:(NSUInteger)reason leftHeadphones:(BOOL)left;
- (void)applySpatial;
- (void)dropIdle;
- (void)reconfigure:(NSDictionary *)info;
- (void)closeStreamOf:(SGAmbientLayer *)layer;
- (void)releaseLayer:(SGAmbientLayer *)layer;
- (AVAudioNode *)noiseNode:(NSString *)kind;
- (void)attachLayer:(SGAmbientLayer *)layer;
- (void)feed:(SGAmbientLayer *)layer;
- (void)schedule:(AVAudioPCMBuffer *)buffer on:(AVAudioPlayerNode *)player token:(unsigned long long)token;
- (void)startPlayersOf:(SGAmbientLayer *)layer;
- (void)detachLayer:(SGAmbientLayer *)layer;
- (void)applyGain:(SGAmbientLayer *)layer;
- (void)applyGains;
- (void)prefetchEventsOf:(SGAmbientLayer *)layer;
- (void)loadClip:(SGAmbientFile *)file;
- (void)planEvents:(SGAmbientLayer *)layer;
- (SGAmbientVoice *)freeVoice;
- (void)fireEvent:(SGAmbientLayer *)layer;
- (void)updateListening;
- (void)listen:(BOOL)listen;
- (void)pollDuck:(double)time;
- (void)tick;
- (BOOL)moving;
- (void)cancelTimer;
- (void)retime;
@end
