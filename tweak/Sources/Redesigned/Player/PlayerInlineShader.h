// The inline MSL under Chroma/Shaders/Inline for the player's own shaders (Disc, Cover), which are
// not registry entries: SGShaderCatalog resolves the named ones, and this is the same small lookup
// and pipeline builder the Mark and Ambient wirings keep for theirs.
//
//     SGRInlineShaderSource    the MSL text from the bundle (or the source tree)
//     SGRInlineShaderLibrary   it compiled on the device
//     SGRInlineShaderPipeline  a pipeline from two of its functions
//
// Threading: main thread only.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

typedef NS_ENUM(NSInteger, SGRInlineBlend) {
    SGRInlineBlendNone = 0,   // the shader writes its own colour and alpha
    SGRInlineBlendAlpha,     // over, source alpha
    SGRInlineBlendAdd,       // the copies of a spun cover add up
};

// The MSL at Chroma/Shaders/Inline/<name> (Mark.m's lookup, kept here for the player), or nil.
NSString *SGRInlineShaderSource(NSString *name);
// The source compiled, or nil with `why` saying which of the two failed.
id<MTLLibrary> SGRInlineShaderLibrary(id<MTLDevice> device, NSString *name, NSString **why);
// The pipeline, or nil with `why` set (a missing function or the Metal error).
id<MTLRenderPipelineState> SGRInlineShaderPipeline(id<MTLDevice> device, id<MTLLibrary> library,
                                                  NSString *vertex, NSString *fragment,
                                                  MTLPixelFormat format, SGRInlineBlend blend,
                                                  NSString **why);
