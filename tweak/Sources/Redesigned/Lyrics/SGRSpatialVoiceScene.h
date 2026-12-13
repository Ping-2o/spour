// Spatial voice's scene (SGRSpatialVoice.h): what the preview draws.
//
// Ported from Chroma, where SGRSpatialVoiceScene is an MTKView and SGRSpatialVoiceStage,
// SGRSpatialVoiceRenderer and SGRSpatialVoiceTicker are Swift classes around it. This port keeps the
// split and what each part does -- the stage turns the head's yaw and the voice's level into sprites,
// the renderer draws them on the GPU, the ticker drives both from a display link and reads its inputs
// through blocks -- and, like the rest of spour's Metal ports, backs the view with a CAMetalLayer
// instead of MTKView so no new framework is linked.
//
//     SGRSpatialVoiceLook     the settings the scene reads (the five fields of Chroma's struct)
//     SGRSpatialVoiceSprite   one thing to draw: a dot, the voice, an instrument or the head
//     SGRSpatialVoiceStage    the simulation: head yaw, camera yaw, sprites over time
//     SGRSpatialVoiceRenderer the GPU: device, queue, pipeline, buffers
//     SGRSpatialVoiceTicker   a display link stepping the stage and drawing it, paused off screen
//     SGRSpatialVoiceScene    the view: a stage, a renderer, a ticker, and the look
//
// The shader is spour's own default (in SGRSpatialVoiceScene.m), not Chroma's: Chroma's pipeline is not
// recoverable, so this draws soft sprites and a ring with one documented pair of functions.
//
// Device-only: real head tracking needs AirPods that report motion (CMHeadphoneMotionManager) and is
// not ported; `pose` is where such a source would feed the head's yaw. Without it the head turns only
// when poked, and the preview is a still scene in front of the listener.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>
#import <simd/simd.h>

// Chroma's `SGRSpatialVoiceLook`: the settings the preview and the player's placement read.
typedef struct {
    BOOL on;           // spatial voice is switched on
    CGFloat distance;  // metres from the listener
    CGFloat room;      // 0 dry ... 1 wet
    CGFloat width;     // how far the instruments spread
    BOOL recenter;     // a momentary ask to put the voice back in front, not a stored setting
} SGRSpatialVoiceLook;

SGRSpatialVoiceLook SGRSpatialVoiceLookMake(BOOL on, CGFloat distance, CGFloat room, CGFloat width, BOOL recenter);
// Reads SGRSpatialVoice.h's settings; `recenter` is always NO here, it is an action, not a default.
SGRSpatialVoiceLook SGRSpatialVoiceLookNow(void);

typedef NS_ENUM(NSInteger, SGRSpatialVoiceKind) {
    SGRSpatialVoiceKindDot = 0,       // a soft round dot
    SGRSpatialVoiceKindVoice = 1,     // the voice: a ring when loud
    SGRSpatialVoiceKindInstrument = 2,// one side of the instruments
    SGRSpatialVoiceKindHead = 3,      // the listener, at the bottom of the card
};

// One thing to draw. Boxed in an NSValue for the renderer, so it holds only plain numbers.
typedef struct {
    CGPoint center;
    CGFloat radius;
    SGRSpatialVoiceKind kind;
    // Straight (not premultiplied) colour, kept as numbers so the struct can be boxed in an NSValue.
    CGFloat red, green, blue, alpha;
} SGRSpatialVoiceSprite;

NSValue *SGRSpatialVoiceSpriteValue(SGRSpatialVoiceSprite sprite);
SGRSpatialVoiceSprite SGRSpatialVoiceSpriteFromValue(NSValue *value);

#pragma mark - the simulation

@interface SGRSpatialVoiceStage : NSObject
@property (nonatomic) SGRSpatialVoiceLook look;
@property (nonatomic) CGSize size;
@property (nonatomic) BOOL reduceMotion;
// The sprites alive now, NSValue-boxed SGRSpatialVoiceSprite.
@property (nonatomic, readonly) NSArray<NSValue *> *sprites;
@property (nonatomic, readonly) CGFloat headYaw;    // radians, the listener's turn
@property (nonatomic, readonly) CGFloat cameraYaw;  // radians, the world seen from the head
// How loud the voice and the instruments are, 0...1, smoothed as they change.
@property (nonatomic) float voice;
@property (nonatomic) float instruments;
// Turns the head, as a drag on the preview does; the voice keeps its place in the world.
- (void)turnBy:(CGFloat)radians;
// Puts the voice back in front of the head.
- (void)recenter;
// Steps the simulation by `dt` seconds and rebuilds the sprites.
- (void)step:(CFTimeInterval)dt;
@end

#pragma mark - the GPU

@interface SGRSpatialVoiceRenderer : NSObject
- (instancetype)initWithLayer:(CAMetalLayer *)layer;
// Draws the sprites into the layer's next drawable, accent for the voice and the head.
- (void)draw:(NSArray<NSValue *> *)sprites size:(CGSize)size pixel:(CGFloat)pixel accent:(UIColor *)accent;
@end

#pragma mark - the scene

@class SGRSpatialVoiceScene;

// The display link's target: it owns the stage and the renderer and steps them, reading the scene's
// inputs through its blocks.
@interface SGRSpatialVoiceTicker : NSObject
@property (nonatomic, weak) SGRSpatialVoiceScene *scene;
@property (nonatomic) UIColor *accent;
@property (nonatomic, copy) SGRSpatialVoiceLook (^look)(void);
@property (nonatomic, copy) simd_float2 (^pose)(void);     // head yaw, voice level
@property (nonatomic, copy) simd_float2 (^levels)(void);   // voice, instruments
@property (nonatomic) BOOL paused;
@property (nonatomic) CGRect visibleRect;
@property (nonatomic, strong) SGRSpatialVoiceRenderer *renderer;
@property (nonatomic, readonly) SGRSpatialVoiceStage *stage;
- (void)tick:(CADisplayLink *)link;
@end

// The preview itself: a Metal-backed view drawing the scene. Reads its look from the block, so the
// settings page's sliders move it as they change.
@interface SGRSpatialVoiceScene : UIView
@property (nonatomic) UIColor *accent;
@property (nonatomic) BOOL paused;
@property (nonatomic) CGRect visibleRect;
@property (nonatomic, copy) SGRSpatialVoiceLook (^look)(void);
@property (nonatomic, copy) simd_float2 (^pose)(void);
@property (nonatomic, copy) simd_float2 (^levels)(void);
- (instancetype)initWithFrame:(CGRect)frame;
- (void)refresh;
- (void)recenter;
@end
