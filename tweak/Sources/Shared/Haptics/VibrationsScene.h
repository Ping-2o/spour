// The Vibrations preview (Mod Settings > Player > Vibrations): a small live scene of what the Taptic
// Engine is playing, drawn from the same events Music Haptics sends it and from taps on the card.
//
// Ported from Chroma, where the scene is a Metal view (SGVibrationsScene an MTKView, SGVibrationsStage
// and SGVibrationsRenderer Swift classes holding a device, queue, pipeline and buffers). This port
// keeps the split and what each part does -- the stage turns hits and the live level into sprites over
// time, the renderer draws them, the ticker drives both from a display link and reads its inputs
// through blocks -- and draws the sprites with Core Animation layers instead of a GPU pipeline, so it
// can run anywhere the settings page can and needs no shader to compile at runtime.
//
//     SGVibrationsStage      the simulation: hits become rings, the level a rumble and a beat
//     SGVibrationsRenderer   draws the stage's sprites as layers
//     SGVibrationsTicker     a display link stepping the stage and drawing it, paused off screen
//     SGVibrationsScene      the view: a stage, a renderer, a ticker, and the tap
//     SGVibrationsCardView   the card the scene sits in, on a pinned settings page
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

// What made a ring: a tap of the drums or the snare, or the rumble under the bass.
typedef NS_ENUM(NSInteger, SGVibrationsHitKind) {
    SGVibrationsHitKindTap,
    SGVibrationsHitKindRumble,
};

// How the scene moves: Chroma's `look`, the settings a Vibrations card gives its preview.
typedef struct {
    CGFloat glow;        // how bright the rings start, 0...1
    CGFloat spread;      // how far a ring grows a second, in points a second
    CGFloat speed;       // how quickly a ring fades, 1 is about a second
    CGFloat ringWidth;   // a ring's line, in points
    CGFloat dots;        // how many idle dots drift around the middle
    BOOL tinted;         // accent tinted rings, or white
} SGVibrationsLook;

SGVibrationsLook SGVibrationsLookMake(CGFloat glow, CGFloat spread, CGFloat speed, CGFloat ringWidth, CGFloat dots, BOOL tinted);

// One ring on its way out, boxed in an NSValue for the renderer.
typedef struct {
    CGPoint center;
    CGFloat radius;
    CGFloat width;
    CGFloat life;      // 1 at birth, 0 at death
    CGFloat turn;      // a dot's angle around the middle, in radians
    CGFloat alpha;
    SGVibrationsHitKind kind;
} SGVibrationsSprite;

// The level and the hits the analyzer just heard, for the preview to follow Music Haptics when it is
// playing; zeros when nothing is. `hits` counts up for the life of the process, so a reader takes the
// difference.
void SGVibrationsLive(float *level, BOOL *rumble, NSUInteger *hits);

#pragma mark - the simulation

@interface SGVibrationsStage : NSObject
// The rings alive now, NSValue-boxed SGVibrationsSprite, newest last.
@property (nonatomic, readonly) NSArray<NSValue *> *sprites;
@property (nonatomic, readonly) CGFloat flash;     // a ring's flash on a beat, 1 at its brightest
@property (nonatomic, readonly) float rumble;      // the smoothed level under the bass
@property (nonatomic, readonly) BOOL beat;         // the level crossed into a beat this step
@property (nonatomic, readonly) CGSize size;

- (void)resize:(CGSize)size;
// One frame: `step` seconds since the last, the analyzer's `level`, how many `hits` it has heard in
// all, the look and the accent. Reduce Motion keeps the rings from flashing.
- (void)step:(CFTimeInterval)step level:(float)level hits:(NSUInteger)hits look:(SGVibrationsLook)look accent:(UIColor *)accent reduceMotion:(BOOL)reduceMotion;
// A tap on the card itself: one ring, at once.
- (void)tap;
@end

#pragma mark - drawing

@interface SGVibrationsRenderer : NSObject
// Draws `stage` into `layer`, reusing a pool of layers frame by frame.
- (void)render:(SGVibrationsStage *)stage accent:(UIColor *)accent inLayer:(CALayer *)layer;
- (void)reset;
@end

#pragma mark - the view

@class SGVibrationsTicker;

@interface SGVibrationsScene : UIView
// The accent the rings take; white when nil.
@property (nonatomic, strong) UIColor *accent;
@property (nonatomic, readonly) SGVibrationsStage *stage;
@property (nonatomic, readonly) SGVibrationsTicker *ticker;
// Pauses the display link (a sheet over the card, a card scrolled away).
@property (nonatomic, getter=isPaused) BOOL paused;
// The part of the scene on screen; the ticker stops when it is empty.
@property (nonatomic) CGRect visibleRect;
- (void)tap;
@end

@interface SGVibrationsTicker : NSObject
@property (nonatomic, strong) UIColor *accent;
// Read once a frame: the look, how many hits have been heard, the level, and what a tap on the card
// does. Any of them may be nil.
@property (nonatomic, copy) SGVibrationsLook (^look)(void);
@property (nonatomic, copy) NSUInteger (^hits)(void);
@property (nonatomic, copy) float (^level)(void);
@property (nonatomic, copy) void (^tapped)(void);
@property (nonatomic) BOOL paused;
@property (nonatomic) CGRect visibleRect;

- (instancetype)initWithScene:(SGVibrationsScene *)scene;
- (void)start;
- (void)stop;
@end

// The card: the scene on a rounded, soft-lit background, sized to a pinned page's row.
@interface SGVibrationsCardView : UIView
- (instancetype)initWithScene:(SGVibrationsScene *)scene;
// The page's pinned row changed height: the card takes the height it is given, up to `full`.
- (void)pinnedHeightChanged:(CGFloat)height full:(CGFloat)full;
- (void)setPinnedPaused:(BOOL)paused;
@end
