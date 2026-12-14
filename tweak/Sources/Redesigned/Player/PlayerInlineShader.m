#import "PlayerInlineShader.h"
#import <dlfcn.h>

// Where the inline MSL is: the tweak's bundle as Theos installs it, beside the dylib, then the
// source tree for a run from the repo. SGShaderCatalog resolves the named shaders the same way.
NSString *SGRInlineShaderSource(NSString *name) {
    if (!name.length) return nil;
    NSMutableArray<NSString *> *directories = [NSMutableArray array];
    for (NSString *root in @[@"/Library/Application Support/spotifyglass/spotifyglass.bundle",
                            @"/var/jb/Library/Application Support/spotifyglass/spotifyglass.bundle"]) {
        [directories addObject:[root stringByAppendingPathComponent:@"Chroma/Shaders/Inline"]];
    }
    Dl_info info = {0};
    if (dladdr((const void *)&SGRInlineShaderSource, &info) && info.dli_fname) {
        NSString *dir = [NSString stringWithUTF8String:info.dli_fname].stringByDeletingLastPathComponent;
        [directories addObject:[dir stringByAppendingPathComponent:@"spotifyglass.bundle/Chroma/Shaders/Inline"]];
        [directories addObject:[dir stringByAppendingPathComponent:@"Chroma/Shaders/Inline"]];
    }
    [directories addObject:@"tweak/Resources/Chroma/Shaders/Inline"];
    [directories addObject:@"Resources/Chroma/Shaders/Inline"];
    for (NSString *directory in directories) {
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
