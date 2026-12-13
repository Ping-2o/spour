// The fluid artwork the player and the tab bar draw behind themselves: a Metal layer that warps,
// blurs, spins and tints a picture, the GPU's pipeline states and scratch textures, the display
// link's target, and the view that hosts the layer. The look is the player fluid keys
// (VisualizerKeys.h), read once and again whenever one changes.
#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#import <simd/simd.h>
#import "VisualizerKeys.h"

// The numbers a warp draw is given. The layer's `look` is the six the settings store; the rest are
// the frame's.
typedef struct {
    simd_float2 size;
    float time, fade, warp, blur, saturation, brightness, grain, spin, spread, blend;
    simd_float4 tint;
} SGRWarpUniforms;

// The GPU's pipeline states and the two scratch textures the blur passes ping-pong between. Chroma
// builds them from its shader files; `prepareWithDevice:` builds the mod's documented default ones.
@interface SGRWarpGPU : NSObject
@property (nonatomic, strong) id<MTLDevice> device;
@property (nonatomic, strong) id<MTLCommandQueue> queue;
@property (nonatomic, strong) id<MTLRenderPipelineState> tint;
@property (nonatomic, strong) id<MTLRenderPipelineState> kawase;
@property (nonatomic, strong) id<MTLRenderPipelineState> blend;
@property (nonatomic, strong) id<MTLRenderPipelineState> warp;
@property (nonatomic, strong) id<MTLRenderPipelineState> spin;
@property (nonatomic, strong) id<MTLRenderPipelineState> spread;
@property (nonatomic, strong) id<MTLRenderPipelineState> backdrop;
@property (nonatomic, strong) id<MTLTexture> scratchA;
@property (nonatomic, strong) id<MTLTexture> scratchB;
// The mod's own: builds every pipeline and the scratch textures for a size.
- (BOOL)prepareWithDevice:(id<MTLDevice>)device pixelFormat:(MTLPixelFormat)format;
- (void)prepareScratch:(CGSize)size;
@end

@interface SGRWarpLayer : CAMetalLayer
@property (nonatomic) SGRWarpLook look;
@property (nonatomic) NSInteger pace;
@property (nonatomic) CGRect pictureFrame;
// The mod's own: the artwork now, and the layer's readiness.
@property (nonatomic, readonly) BOOL canDraw;
@property (nonatomic, readonly) BOOL ready;
- (void)setArtwork:(UIImage *)artwork animated:(BOOL)animated;
- (void)land:(UIImage *)artwork asked:(double)asked animated:(BOOL)animated;
- (void)replaceArtwork:(UIImage *)artwork;
- (void)landCopy:(SGRWarpLayer *)other;
- (void)catchUp;
- (void)fadeAt:(double)time;
- (void)takePending;
- (NSInteger)preparedFor;
- (void)encodeBlurInto:(id<MTLTexture>)target buffer:(id<MTLCommandBuffer>)buffer;
- (void)changed;
- (void)drawSoon;
- (BOOL)wantsLink;
- (void)updateLink;
- (void)tick:(CADisplayLink *)link;
- (void)drawAt:(double)time;
- (void)encodeBackdropInto:(id<MTLTexture>)target buffer:(id<MTLCommandBuffer>)buffer
                   picture:(CGRect)picture blend:(float)blend;
@end

@interface SGRWarpTicker : NSObject
@property (nonatomic, strong) SGRWarpLayer *layer;
- (void)tick:(CADisplayLink *)link;
@end

@interface SGRWarpView : UIView
@property (nonatomic, readonly) SGRWarpLayer *warpLayer;
- (void)updatePace;
@end
