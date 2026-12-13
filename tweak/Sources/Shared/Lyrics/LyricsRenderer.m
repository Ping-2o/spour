// The lyrics renderer (LyricsRenderer.h) and the mod's own default lyrics shader.
#import "LyricsRenderer.h"
#import "LyricsProgram.h"
#import "LyricsTextures.h"

// Chroma's shader sources ship as files (the binary only names shader.metal), so this stands in for
// them: each word is a textured quad, its atlas coverage tinted from the unsung colour to the sung
// one as the song reaches it, with the backing vocal drawn dimmer. The Frame struct is SGLyrFrame's
// layout, field for field.
static NSString *const kSGLyrShader =
    @"#include <metal_stdlib>\n"
     "using namespace metal;\n"
     "struct Word { float4 frame; float4 uv; float4 timing; };\n"
     "struct Frame {\n"
     "    float2 size; float time; float pad;\n"
     "    float4 sung; float4 unsung; float4 glow; float4 translation;\n"
     "    float glowAmount; float wave; float blur; float smoothness; float fade;\n"
     "    float cascade; float dim; float lift; float backingAlpha; float backingScale;\n"
     "};\n"
     "struct Varyings { float4 position [[position]]; float2 uv; float lit; float alpha; };\n"
     "vertex Varyings lyricsVertex(uint vid [[vertex_id]],\n"
     "                             device const Word *words [[buffer(0)]],\n"
     "                             constant Frame &u [[buffer(1)]]) {\n"
     "    float2 corners[6] = { float2(0,0), float2(1,0), float2(0,1), float2(1,0), float2(1,1), float2(0,1) };\n"
     "    uint index = vid / 6;\n"
     "    float2 unit = corners[vid % 6];\n"
     "    Word word = words[index];\n"
     "    float2 point = word.frame.xy + unit * word.frame.zw;\n"
     "    float2 clip = float2(point.x / max(u.size.x, 1.0) * 2.0 - 1.0, 1.0 - point.y / max(u.size.y, 1.0) * 2.0);\n"
     "    float span = max(word.timing.y - word.timing.x, 1.0);\n"
     "    Varyings out;\n"
     "    out.position = float4(clip, 0.0, 1.0);\n"
     "    out.uv = mix(word.uv.xy, word.uv.zw, unit);\n"
     "    out.lit = saturate((u.time * 1000.0 - word.timing.x) / span);\n"
     "    out.alpha = word.timing.z > 0.5 ? u.backingAlpha : 1.0;\n"
     "    return out;\n"
     "}\n"
     "fragment float4 lyricsFragment(Varyings in [[stage_in]],\n"
     "                               constant Frame &u [[buffer(1)]],\n"
     "                               texture2d<float> atlas [[texture(0)]]) {\n"
     "    constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
     "    float coverage = atlas.sample(s, in.uv).r;\n"
     "    if (coverage <= 0.002) discard_fragment();\n"
     "    float4 color = mix(u.unsung, u.sung, in.lit);\n"
     "    color.rgb += u.glow.rgb * u.glowAmount * (1.0 - in.lit) * 0.35;\n"
     "    color.a = coverage * in.alpha;\n"
     "    return color;\n"
     "}\n"
     "vertex float4 lyricsBackdropVertex(uint vid [[vertex_id]]) {\n"
     "    float2 corners[3] = { float2(-1,-1), float2(3,-1), float2(-1,3) };\n"
     "    return float4(corners[vid], 0.0, 1.0);\n"
     "}\n"
     "fragment float4 lyricsBackdropFragment(constant Frame &u [[buffer(1)]]) {\n"
     "    return float4(u.unsung.rgb * 0.12, 1.0);\n"
     "}\n";

NSString *SGLyrDefaultShaderSource(void) {
    return kSGLyrShader;
}

@implementation SGLyrRenderer {
    id<MTLDevice> _device;
    id<MTLTexture> _clear, _grey, _noWords, _noData, _silence;
    id<MTLTexture> _backdrop, _lineMap, _previous;
    id<MTLTexture> _images[4];
    id<MTLTexture> _artwork;
    BOOL _previousFresh, _bindsImages;
    SGLyrFrame _frame;
    SGLyrSound _sound;
    NSMapTable<SGLyrBox *, id<MTLBuffer>> *_bound;
}

- (id<MTLDevice>)device { return _device; }

- (instancetype)initWithDevice:(id<MTLDevice>)device {
    if (!(self = [super init])) return nil;
    _device = device;
    _bound = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsWeakMemory
                                  valueOptions:NSPointerFunctionsStrongMemory];
    _frame = (SGLyrFrame){0};
    _frame.size = (vector_float2){1, 1};
    _frame.sung = (vector_float4){1, 1, 1, 1};
    _frame.unsung = (vector_float4){0.45f, 0.45f, 0.45f, 1};
    _frame.glow = (vector_float4){1, 1, 1, 1};
    _frame.glowAmount = 0.35f;
    _frame.backingAlpha = 0.6f;
    _frame.backingScale = 0.7f;
    if (_device) {
        _clear = [self placeholder:MTLPixelFormatBGRA8Unorm value:0];
        _grey = [self placeholder:MTLPixelFormatBGRA8Unorm value:0x80];
        _silence = [self placeholder:MTLPixelFormatBGRA8Unorm value:0];
        _noWords = [self placeholder:MTLPixelFormatRGBA32Float value:0];
        _noData = [self placeholder:MTLPixelFormatRGBA32Float value:0];
    }
    return self;
}

// A one-pixel texture, for the bindings a pass has nothing for.
- (id<MTLTexture>)placeholder:(MTLPixelFormat)format value:(uint8_t)value {
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format
        width:1 height:1 mipmapped:NO];
    descriptor.usage = MTLTextureUsageShaderRead;
    descriptor.storageMode = MTLStorageModeShared;
    id<MTLTexture> texture = [_device newTextureWithDescriptor:descriptor];
    NSUInteger bytesPerPixel = format == MTLPixelFormatRGBA32Float ? 16 : 4;
    NSMutableData *pixels = [NSMutableData dataWithLength:bytesPerPixel];
    memset(pixels.mutableBytes, value, bytesPerPixel);
    [texture replaceRegion:MTLRegionMake2D(0, 0, 1, 1) mipmapLevel:0 withBytes:pixels.bytes bytesPerRow:bytesPerPixel];
    return texture;
}

- (void)dropTargets {
    _backdrop = nil;
    _lineMap = nil;
    _previous = nil;
    _previousFresh = NO;
    [_bound removeAllObjects];
}

- (void)setImage:(id<MTLTexture>)image slot:(NSUInteger)slot {
    if (slot > 3) return;
    _images[slot] = image;
    _bindsImages = YES;
}

- (id<MTLTexture>)target:(id<MTLTexture>)target format:(MTLPixelFormat)format width:(NSUInteger)width height:(NSUInteger)height {
    if (!_device || !width || !height) return nil;
    if (target && target.width == width && target.height == height && target.pixelFormat == format) return target;
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format
        width:width height:height mipmapped:NO];
    descriptor.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
    descriptor.storageMode = MTLStorageModePrivate;
    id<MTLTexture> created = [_device newTextureWithDescriptor:descriptor];
    _previous = created;
    _previousFresh = YES;
    return created;
}

- (void)bind:(id<MTLBuffer>)buffer frame:(const SGLyrFrame *)frame sound:(const SGLyrSound *)sound
    artwork:(id<MTLTexture>)artwork map:(const void *)map {
    if (frame) _frame = *frame;
    if (sound) _sound = *sound;
    _artwork = artwork;
}

- (void)bind:(id<MTLBuffer>)buffer line:(SGLyrBox *)line textures:(SGLyrTextures *)textures {
    if (!_device || !line || !textures.wordData.length) return;
    id<MTLBuffer> ready = buffer;
    if (!ready || ready.length < textures.wordData.length) {
        ready = [_device newBufferWithLength:textures.wordData.length options:MTLResourceStorageModeShared];
    }
    if (!ready) return;
    memcpy(ready.contents, textures.wordData.bytes, textures.wordData.length);
    [_bound setObject:ready forKey:line];
}

- (void)encode:(id<MTLCommandBuffer>)command target:(id<MTLTexture>)target program:(SGLyrProgram *)program
        frame:(const SGLyrFrame *)frame lines:(NSArray<SGLyrBox *> *)lines
     textures:(NSArray<SGLyrTextures *> *)textures sound:(const SGLyrSound *)sound artwork:(id<MTLTexture>)artwork {
    if (!command || !target || !program.line) return;
    if (frame) _frame = *frame;
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    MTLRenderPassColorAttachmentDescriptor *attachment = pass.colorAttachments[0];
    attachment.texture = target;
    attachment.loadAction = MTLLoadActionClear;
    attachment.clearColor = MTLClearColorMake(0, 0, 0, 0);
    attachment.storeAction = MTLStoreActionStore;
    id<MTLRenderCommandEncoder> encoder = [command renderCommandEncoderWithDescriptor:pass];
    if (!encoder) return;
    [encoder setRenderPipelineState:program.line];
    SGLyrFrame uniforms = _frame;
    [encoder setVertexBytes:&uniforms length:sizeof(uniforms) atIndex:1];
    [encoder setFragmentBytes:&uniforms length:sizeof(uniforms) atIndex:1];
    [encoder setFragmentTexture:_grey ?: [self placeholder:MTLPixelFormatBGRA8Unorm value:0x80] atIndex:3];
    NSUInteger count = MIN(lines.count, textures.count);
    for (NSUInteger index = 0; index < count; index++) {
        SGLyrBox *box = lines[index];
        SGLyrTextures *line = textures[index];
        if (!line.glyphs || !line.wordData.length || !box.wordCount) continue;
        id<MTLBuffer> buffer = [_bound objectForKey:box];
        if (!buffer) {
            [self bind:nil line:box textures:line];
            buffer = [_bound objectForKey:box];
        }
        if (!buffer) continue;
        [encoder setVertexBuffer:buffer offset:0 atIndex:0];
        [encoder setFragmentTexture:line.glyphs atIndex:0];
        [encoder setFragmentTexture:line.words ?: _noWords atIndex:1];
        [encoder setFragmentTexture:line.data ?: _noData atIndex:2];
        [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:box.wordCount * 6];
    }
    [encoder endEncoding];
}

@end
