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

// Chroma's contract returns premultiplied colour (its own compositor accumulates top + under *
// (1 - top.a)), so the source is added as it is over what is left.
static id<MTLRenderPipelineState> chromaPipelineOf(id<MTLDevice> device, id<MTLLibrary> library,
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
    attachment.sourceRGBBlendFactor = MTLBlendFactorOne;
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
    NSError *modError = nil;
    program.line = pipelineOf(device, library, @"lyricsVertex", @"lyricsFragment", format, &modError);
    if (program.line) {
        program.backdrop = pipelineOf(device, library, @"lyricsBackdropVertex", @"lyricsBackdropFragment", format, NULL);
        program.lineMap = pipelineOf(device, library, @"lyricsLineMapVertex", @"lyricsLineMapFragment", format, NULL);
        program.overPipeline = pipelineOf(device, library, @"lyricsOverVertex", @"lyricsOverFragment", format, NULL);
        program.keep = pipelineOf(device, library, @"lyricsKeepVertex", @"lyricsKeepFragment", format, NULL);
        program.background = program.backdrop != nil;
        program.lyricLineMap = program.lineMap != nil;
        return program;
    }
    // Not the mod's contract: try Chroma's lyrics contract, the line pass and its background pair.
    NSError *chromaError = nil;
    program.chromaLine = chromaPipelineOf(device, library, @"chromaLineVertex", @"chromaLineFragment", format, &chromaError);
    if (program.chromaLine) {
        program.chroma = YES;
        program.chromaBackgroundPipeline = chromaPipelineOf(device, library, @"chromaBackgroundVertex", @"chromaBackgroundFragment", format, NULL);
        program.chromaBackground = program.chromaBackgroundPipeline != nil;
        return program;
    }
    if (error) *error = chromaError ?: modError;
    return nil;
}

@end
