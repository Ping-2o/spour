// Draws a set of laid-out lyrics lines into a Metal texture: the atlas of each line's words
// (LyricsTextures.h), the line records and the look of the moment, with the mod's own default
// shader. Chroma's shader sources are files it ships, not code in the binary, so this is a
// documented stand-in with the same shape: a textured quad per word, the sung part mixed over the
// unsung one by the word's time.
#import <Metal/Metal.h>
#import <simd/simd.h>
#import "LyricsDocument.h"

@class SGLyrProgram, SGLyrTextures;

// What the shader is told about the frame. Chroma's is opaque in the dump; this one is the mod's own,
// and the default shader in LyricsRenderer.m matches it field for field.
typedef struct {
    vector_float2 size;     // the target in points, not its pixels: the shader works in points
    float time;             // seconds into the song
    float pad;
    vector_float4 sung;     // the colour of the words being sung
    vector_float4 unsung;   // and of the ones not yet
    vector_float4 glow;
    vector_float4 translation;
    float glowAmount, wave, blur, smoothness, fade, cascade, dim, lift, backingAlpha, backingScale;
} SGLyrFrame;

// The sound of the moment, for shaders that move with it.
typedef struct {
    vector_float4 accent;
    float low, mid, high, level;
} SGLyrSound;

// The default shader's Metal source: lyricsVertex/lyricsFragment draw the words, and
// lyricsBackdropVertex/lyricsBackdropFragment the colour behind them.
NSString *SGLyrDefaultShaderSource(void);

@interface SGLyrRenderer : NSObject
@property (nonatomic, readonly) id<MTLDevice> device;
- (instancetype)initWithDevice:(id<MTLDevice>)device;

// The targets of the passes: let go of them all, e.g. when the view goes away.
- (void)dropTargets;
// One of the four images a shader may sample, in its slot.
- (void)setImage:(id<MTLTexture>)image slot:(NSUInteger)slot;
// The target to draw into: `target` when it still fits, a new texture of that format and size when
// it does not (or when it is nil).
- (id<MTLTexture>)target:(id<MTLTexture>)target format:(MTLPixelFormat)format width:(NSUInteger)width height:(NSUInteger)height;

// What the next encode draws with.
- (void)bind:(id<MTLBuffer>)buffer frame:(const SGLyrFrame *)frame sound:(const SGLyrSound *)sound
    artwork:(id<MTLTexture>)artwork map:(const void *)map;
// Prepares one line's word records as a vertex buffer, kept until the line goes.
- (void)bind:(id<MTLBuffer>)buffer line:(SGLyrBox *)line textures:(SGLyrTextures *)textures;

// One render pass over `target`: each line drawn from its textures, paired by index with `lines`.
- (void)encode:(id<MTLCommandBuffer>)command target:(id<MTLTexture>)target program:(SGLyrProgram *)program
        frame:(const SGLyrFrame *)frame lines:(NSArray<SGLyrBox *> *)lines
     textures:(NSArray<SGLyrTextures *> *)textures sound:(const SGLyrSound *)sound artwork:(id<MTLTexture>)artwork;
@end
