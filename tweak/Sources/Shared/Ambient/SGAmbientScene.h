// The scene drawn behind the ambient mixer: a Metal view where the GPU draws, a gradient where it
// cannot, and one scene object that owns the display link, the renderer and every view showing it.
//
//     SGAmbientMetalView   a UIView whose layer is a CAMetalLayer
//     SGAmbientRenderer    the pipelines and textures, one device's
//     SGAmbientSceneView   one view of the scene, in a role (stage, thumbnail, bar)
//     SGAmbientScene       the singleton: the mix, the views, the tick
//     SGAmbientTicker      the display link's target
//
// The picture is the mix: each sound's volume moves its colour and its motion, so turning the rain up
// makes the scene rain more. Where Metal or its shader is missing the view keeps a gradient in the
// scene's colours, so the mixer still reads.
//
// Threading: main thread; drawing happens on the display link's callback, the GPU work on its queue.
#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#import "Shared/Ambient/SGAmbient.h"

@class SGAmbientScene;

typedef struct {
    float time;
    float aspect;
    float mix[9];
    float accent[3];
    float level;
} SGAmbientSim;

@interface SGAmbientMetalView : UIView
@end

@interface SGAmbientRenderer : NSObject
@property (nonatomic, readonly) id<MTLDevice> device;
@property (nonatomic, readonly) BOOL ready;
@property (nonatomic, copy) void (^platesChanged)(void);
@property (nonatomic, copy) NSString *skipped;   // why nothing draws, when nothing does
- (instancetype)initWithDevice:(id<MTLDevice>)device;
- (void)prepare:(void (^)(BOOL ready))completion;
- (BOOL)prepareNow;
- (id<MTLTexture>)texture:(unsigned long long)kind width:(unsigned long long)width height:(unsigned long long)height mips:(BOOL)mips;
- (void)encodeNoise:(id<MTLCommandBuffer>)buffer;
- (id<MTLTexture>)encodePlate:(int)place aspect:(float)aspect buffer:(id<MTLCommandBuffer>)buffer;
- (id<MTLTexture>)plate:(int)place aspect:(float)aspect buffer:(id<MTLCommandBuffer>)buffer;
- (void)loadPlate:(id)plate forPlace:(int)place now:(BOOL)now;
- (void)encodeGlass:(SGAmbientSim *)sim waterSize:(CGSize)size into:(id<MTLCommandBuffer>)buffer;
- (BOOL)encodeScene:(SGAmbientSim *)sim view:(UIView *)view grade:(float)grade into:(id<MTLCommandBuffer>)buffer buffer:(id<MTLTexture>)texture;
- (BOOL)encodeCopy:(SGAmbientSim *)sim view:(UIView *)view grade:(float)grade into:(id<MTLCommandBuffer>)buffer buffer:(id<MTLTexture>)texture;
@end

@interface SGAmbientSceneView : UIView
@property (nonatomic) NSInteger role;
@property (nonatomic) CGPoint thumbnailFocus;
- (instancetype)initWithRole:(NSInteger)role;
- (CAMetalLayer *)metalLayer;
- (void)setFallbackTop:(UIColor *)top bottom:(UIColor *)bottom;
- (void)frameLanded;
- (void)showFallback;
- (BOOL)showing;
@end

@interface SGAmbientTicker : NSObject
@property (nonatomic, strong) SGAmbientScene *scene;
- (void)tick:(CADisplayLink *)link;
@end

@interface SGAmbientScene : NSObject
@property (nonatomic, readonly) SGAmbientMix mix;
@property (nonatomic, readonly) BOOL playing;
+ (instancetype)shared;
- (void)setMix:(SGAmbientMix)mix;
- (void)fallbackColors:(UIColor **)top bottom:(UIColor **)bottom;
- (void)refreshFallbacks;
- (void)setPlaying:(BOOL)playing;
- (void)changed;
- (void)reloadPlates;
- (void)appActive;
- (void)appInactive;
- (void)conditionsChanged;
- (BOOL)resting;
- (NSArray<SGAmbientSceneView *> *)shownViews;
- (void)addView:(SGAmbientSceneView *)view;
- (void)logState:(NSString *)state;
- (void)viewLaidOut:(SGAmbientSceneView *)view;
- (void)update;
- (void)warm;
- (void)drawStill;
- (float)sceneAspect;
- (CGRect)cropFor:(CGRect)bounds;
- (BOOL)render;
- (id<MTLTexture>)proxySized:(CGSize)size;
- (void)drew:(double)seconds size:(CGSize)size error:(NSError *)error;
- (UIImage *)snapshotOfSize:(CGSize)size;
@end
