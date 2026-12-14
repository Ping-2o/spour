// The Visualizer: the Metal view that draws a shader behind the player, the ticker that steps it,
// the tilt it leans with and the watcher that keeps its context. A shader is a fragment program over
// one full-screen triangle, fed the frame below. Chroma's own shaders are carried in the tweak
// (Shared/Shader/SGShaderCatalog) and take ChromaFrame; the mod's default one
// (SGVisualizerDefaultShaderSource) takes SGVisualizerFrame.
#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#import <simd/simd.h>

@class SGShaderTouches, SGShaderImageSet, SGVisualizerLabels, SGVisualizerLyrics, SGVisualizerPictures, SGVisualizerTilt;

// What the shader is told about the frame. Chroma's is opaque in the dump; this one is the mod's own
// and the default shader matches it field for field. Only the fields the player fills are here.
typedef struct {
    simd_float2 size;        // the target in points
    float time;              // seconds since the shader started
    float deltaTime;
    unsigned int frameIndex;
    float level;             // the sound now: 0...1, and its bands
    float bass, mid, treble;
    float beat;              // 1 on a beat, falling after it
    float energy;
    float position, duration, progress;
    simd_float4 accent;      // the mod's accent, and the palette a shader may use
    simd_float4 color0, color1, color2;
    float coverReady;        // 1 when the cover texture may be sampled
    float coverAspect;
    float lyricsReady;
    float lyricIndex, lyricCount;
    float touchCount;
    float touchDown;
    float sinceTouch;
    float pinch;
    float discReady, logoReady, photoReady, imageReady;
    simd_float2 tilt;
    float headroom;          // how much brighter than white HDR allows
} SGVisualizerFrame;

// The sound of the moment, for a shader that moves with it.
typedef struct {
    simd_float4 accent;
    float low, mid, high, level;
} SGVisualizerSound;

// The tilt of the phone, in radians, for the Mac and the simulator alike.
typedef struct { CGPoint tilt; CGPoint gyro; } SGVisualizerTiltValue;

// The view whose layer is the Metal layer the shader draws into.
@interface SGVisualizerSurfaceView : UIView
@end

// The display link's target: one weak view, ticked.
@interface SGVisualizerTicker : NSObject
@property (nonatomic, weak) id view;
- (void)tick:(CADisplayLink *)link;
@end

// Just enough of CoreMotion for the tilt, declared here rather than imported: spour's Makefile does
// not link CoreMotion. The class is looked up at runtime, so nothing here becomes a link-time
// dependency; these declarations only teach the compiler the selectors.
@interface SGVisualizerTilt : NSObject
- (void)start;
- (void)stop;
// The tilt now, smoothed against rest; the gyro is the raw rotation rate.
- (SGVisualizerTiltValue)stepBy:(double)dt orientation:(NSInteger)orientation;
- (SGVisualizerTiltValue)gyroBy:(double)dt orientation:(NSInteger)orientation;
@end

// Keeps the shader's context (the playlist or album it draws for) from the player's state.
@interface SGVisualizerContextWatcher : NSObject
@property (nonatomic, copy) NSString *context;
@end

@interface SGVisualizerView : UIView
@property (nonatomic) BOOL running;
@property (nonatomic) BOOL holding;
@property (nonatomic, readonly) BOOL ready;
@property (nonatomic, copy) void (^becameReady)(void);
@property (nonatomic, strong) UIImage *cover;
@property (nonatomic) CGPoint focus;
@property (nonatomic) double focusRadius;
@property (nonatomic, strong) UIColor *accent;
@property (nonatomic, copy) NSURL *clip;
@property (nonatomic, readonly) BOOL wantsClip;
@property (nonatomic) BOOL lyricsCovered;
@property (nonatomic, copy) NSString *shader;
@property (nonatomic, copy) void (^layout)(void);
@property (nonatomic, weak) UIView *touchArea;
@property (nonatomic, copy) void (^touched)(void);
@property (nonatomic, copy) NSString *context;
@property (nonatomic) BOOL demo;
@property (nonatomic, copy) NSArray *barSurfaces;
@property (nonatomic, copy) void (^barFill)(void);
@property (nonatomic) double frameRateCap;

// The shader to show: the picked one, or the default when none is picked.
- (NSString *)shaderToShow;
- (void)loadShader;
- (void)paramsChanged:(NSNotification *)notification;
- (void)debugReload;
- (NSString *)debugReport;
// The player's own inputs, fed each time its state changes.
- (void)setSound:(const SGVisualizerSound *)sound;
- (void)setDemoTitle:(NSString *)title artist:(NSString *)artist album:(NSString *)album duration:(double)duration;
- (void)updateInputs;
- (void)step:(CADisplayLink *)link;
- (void)fillLayout:(double)dt;
- (BOOL)render;
// The last look drawn, read back as an image: the shader store's previews use it.
- (UIImage *)snapshot;
- (NSArray<UIView *> *)drawnLayers;
@end

// The default shader's Metal source: a flowing accent field with the cover art in the middle.
NSString *SGVisualizerDefaultShaderSource(void);
