// The lyrics program's pipelines (LyricsProgram.h).
#import "LyricsProgram.h"

// One blending pipeline, or nil when the library has no such pair of functions.
static id<MTLRenderPipelineState> pipelineOf(id<MTLDevice> device, id<MTLLibrary> library,
                                            NSString *vertex, NSString *fragment,
                                            MTLPixelFormat format, NSError **error) {
    id<MTLFunction> vertexFunction = [library newFunctionWithName:vertex];
    id<MTLFunction> fragmentFunction = [library newFunctionWithName:fragment];
    if (!vertexFunction || !fragmentFunction) return nil;
    MTLRenderPipelineDescriptor *descriptor = [MTLRenderPipelineDescriptor new];
    descriptor.vertexFunction = vertexFunction;
    descriptor.fragmentFunction = fragmentFunction;
    descriptor.label = vertex;
    MTLRenderPipelineColorAttachmentDescriptor *attachment = descriptor.colorAttachments[0];
    attachment.pixelFormat = format;
    attachment.blendingEnabled = YES;
    attachment.sourceRGBBlendFactor = MTLBlendFactorSourceAlpha;
    attachment.destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    attachment.sourceAlphaBlendFactor = MTLBlendFactorOne;
    attachment.destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    return [device newRenderPipelineStateWithDescriptor:descriptor error:error];
}

@implementation SGLyrProgram

+ (instancetype)programWithDevice:(id<MTLDevice>)device library:(id<MTLLibrary>)library
                          format:(MTLPixelFormat)format error:(NSError **)error {
    if (!device || !library) return nil;
    SGLyrProgram *program = [SGLyrProgram new];
    program.line = pipelineOf(device, library, @"lyricsVertex", @"lyricsFragment", format, error);
    if (!program.line) return nil;
    program.backdrop = pipelineOf(device, library, @"lyricsBackdropVertex", @"lyricsBackdropFragment", format, error);
    program.lineMap = pipelineOf(device, library, @"lyricsLineMapVertex", @"lyricsLineMapFragment", format, error);
    program.overPipeline = pipelineOf(device, library, @"lyricsOverVertex", @"lyricsOverFragment", format, error);
    program.keep = pipelineOf(device, library, @"lyricsKeepVertex", @"lyricsKeepFragment", format, error);
    program.background = program.backdrop != nil;
    program.lyricLineMap = program.lineMap != nil;
    return program;
}

@end
