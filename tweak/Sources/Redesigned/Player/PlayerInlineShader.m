#import "PlayerInlineShader.h"
#import "Shared/Shader/SGShaderCatalog.h"

// Where the inline MSL is: the same Chroma/Shaders roots SGShaderCatalog resolves the named
// shaders from (the app bundle's spotifyglass.bundle first, then beside the dylib, the jailbroken
// install paths and the source tree).
NSString *SGRInlineShaderSource(NSString *name) {
    if (!name.length) return nil;
    for (NSString *root in SGShaderSearchDirectories()) {
        NSString *directory = [root stringByAppendingPathComponent:@"Inline"];
        NSString *source = [NSString stringWithContentsOfFile:[directory stringByAppendingPathComponent:name]
                                                     encoding:NSUTF8StringEncoding error:nil];
        if (source.length) return source;
    }
    return nil;
}

id<MTLLibrary> SGRInlineShaderLibrary(id<MTLDevice> device, NSString *name, NSString **why) {
    if (!device) { if (why) *why = @"this phone has no Metal device"; return nil; }
    NSString *source = SGRInlineShaderSource(name);
    if (!source.length) {
        if (why) *why = [NSString stringWithFormat:@"%@ is not in the bundle", name];
        return nil;
    }
    NSError *error = nil;
    id<MTLLibrary> library = [device newLibraryWithSource:source options:nil error:&error];
    if (!library && why) *why = error.localizedDescription ?: @"it did not compile";
    return library;
}

id<MTLRenderPipelineState> SGRInlineShaderPipeline(id<MTLDevice> device, id<MTLLibrary> library,
                                                  NSString *vertex, NSString *fragment,
                                                  MTLPixelFormat format, SGRInlineBlend blend,
                                                  NSString **why) {
    if (!device || !library) { if (why) *why = @"no library"; return nil; }
    id<MTLFunction> vertexFunction = [library newFunctionWithName:vertex];
    id<MTLFunction> fragmentFunction = [library newFunctionWithName:fragment];
    if (!vertexFunction || !fragmentFunction) {
        if (why) *why = [NSString stringWithFormat:@"%@/%@ is not in the program", vertex, fragment];
        return nil;
    }
    MTLRenderPipelineDescriptor *descriptor = [MTLRenderPipelineDescriptor new];
    descriptor.vertexFunction = vertexFunction;
    descriptor.fragmentFunction = fragmentFunction;
    MTLRenderPipelineColorAttachmentDescriptor *attachment = descriptor.colorAttachments[0];
    attachment.pixelFormat = format;
    if (blend != SGRInlineBlendNone) {
        attachment.blendingEnabled = YES;
        attachment.sourceRGBBlendFactor = blend == SGRInlineBlendAdd ? MTLBlendFactorOne : MTLBlendFactorSourceAlpha;
        attachment.destinationRGBBlendFactor = blend == SGRInlineBlendAdd ? MTLBlendFactorOne : MTLBlendFactorOneMinusSourceAlpha;
        attachment.sourceAlphaBlendFactor = MTLBlendFactorOne;
        attachment.destinationAlphaBlendFactor = blend == SGRInlineBlendAdd ? MTLBlendFactorOne : MTLBlendFactorOneMinusSourceAlpha;
    }
    NSError *error = nil;
    id<MTLRenderPipelineState> pipeline = [device newRenderPipelineStateWithDescriptor:descriptor error:&error];
    if (!pipeline && why) *why = error.localizedDescription ?: @"the pipeline did not build";
    return pipeline;
}
