#import "Warp.h"
#import "Shared/Visualizer/ShaderImages.h"
#import "Core/SGCore.h"

// The default fluid shader. Chroma's shaders (now in Shared/Shader/SGShaderCatalog) are complete
// scenes with their own ChromaFrame, not the warp, blur, spin and blend stages this layer chains,
// so none of them maps onto these entry points and the mod's documented stand-in stays: it warps
// the picture with the look's warp, blurs it (Kawase), spins and spreads it, tints it, blends a new
// picture over the old, and lays it behind the player.
static NSString *const kSGRWarpShader =
    @"#include <metal_stdlib>\n"
     "using namespace metal;\n"
     "struct Uniforms {\n"
     "    float2 size; float time; float fade; float warp; float blur; float saturation;\n"
     "    float brightness; float grain; float spin; float spread; float blend; float4 tint;\n"
     "};\n"
     "struct Varyings { float4 position [[position]]; float2 uv; };\n"
     "vertex Varyings warpVertex(uint vid [[vertex_id]]) {\n"
     "    float2 corners[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };\n"
     "    Varyings out;\n"
     "    out.position = float4(corners[vid], 0.0, 1.0);\n"
     "    out.uv = corners[vid] * 0.5 + 0.5;\n"
     "    return out;\n"
     "}\n"
     "static float sgHash(float2 p) {\n"
     "    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);\n"
     "}\n"
     "static float4 sgWarp(Varyings in, constant Uniforms &u, texture2d<float> art) {\n"
     "    constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
     "    float2 c = in.uv - 0.5;\n"
     "    float t = u.time;\n"
     "    float2 uv = in.uv + float2(sin(in.uv.y * 6.0 + t * 2.0), cos(in.uv.x * 5.0 - t * 1.7)) * 0.02 * u.warp;\n"
     "    float angle = u.spin + t * 0.05 * u.warp;\n"
     "    float2 spun = float2(cos(angle) * c.x - sin(angle) * c.y, sin(angle) * c.x + cos(angle) * c.y) + 0.5;\n"
     "    uv = mix(uv, spun, saturate(u.spread));\n"
     "    float4 color = art.sample(s, uv);\n"
     "    float3 grey = float3(dot(color.rgb, float3(0.299, 0.587, 0.114)));\n"
     "    color.rgb = mix(grey, color.rgb, u.saturation) * u.brightness;\n"
     "    color.rgb += (sgHash(in.position.xy + t) - 0.5) * u.grain * 0.2;\n"
     "    return color;\n"
     "}\n"
     "fragment float4 warpFragment(Varyings in [[stage_in]], constant Uniforms &u [[buffer(0)]],\n"
     "                            texture2d<float> art [[texture(0)]]) { return sgWarp(in, u, art); }\n"
     "fragment float4 tintFragment(Varyings in [[stage_in]], constant Uniforms &u [[buffer(0)]],\n"
     "                            texture2d<float> art [[texture(0)]]) {\n"
     "    constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
     "    return art.sample(s, in.uv) * u.tint;\n"
     "}\n"
     "fragment float4 kawaseFragment(Varyings in [[stage_in]], constant Uniforms &u [[buffer(0)]],\n"
     "                              texture2d<float> art [[texture(0)]]) {\n"
     "    constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
     "    float2 o = float2(u.blur * 2.0 + 1.0) / max(u.size, float2(1.0));\n"
     "    float4 c = art.sample(s, in.uv) * 4.0;\n"
     "    c += art.sample(s, in.uv + float2(o.x, 0));\n"
     "    c += art.sample(s, in.uv - float2(o.x, 0));\n"
     "    c += art.sample(s, in.uv + float2(0, o.y));\n"
     "    c += art.sample(s, in.uv - float2(0, o.y));\n"
     "    return c / 8.0;\n"
     "}\n"
     "fragment float4 blendFragment(Varyings in [[stage_in]], constant Uniforms &u [[buffer(0)]],\n"
     "                             texture2d<float> from [[texture(0)]], texture2d<float> to [[texture(1)]]) {\n"
     "    constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
     "    return mix(from.sample(s, in.uv), to.sample(s, in.uv), saturate(u.blend));\n"
     "}\n"
     "fragment float4 spinFragment(Varyings in [[stage_in]], constant Uniforms &u [[buffer(0)]],\n"
     "                            texture2d<float> art [[texture(0)]]) {\n"
     "    constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
     "    float2 c = in.uv - 0.5;\n"
     "    float a = u.spin;\n"
     "    float2 uv = float2(cos(a) * c.x - sin(a) * c.y, sin(a) * c.x + cos(a) * c.y) + 0.5;\n"
     "    return art.sample(s, uv);\n"
     "}\n"
     "fragment float4 spreadFragment(Varyings in [[stage_in]], constant Uniforms &u [[buffer(0)]],\n"
     "                              texture2d<float> art [[texture(0)]]) {\n"
     "    constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
     "    float2 c = in.uv - 0.5;\n"
     "    float4 sum = float4(0.0);\n"
     "    for (int i = 0; i < 4; i++) {\n"
     "        float k = 1.0 - u.spread * (float(i) / 4.0);\n"
     "        sum += art.sample(s, c * k + 0.5);\n"
     "    }\n"
     "    return sum / 4.0;\n"
     "}\n"
     "fragment float4 backdropFragment(Varyings in [[stage_in]], constant Uniforms &u [[buffer(0)]],\n"
     "                                texture2d<float> art [[texture(0)]]) {\n"
     "    constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
     "    float4 color = art.sample(s, in.uv);\n"
     "    color.rgb *= mix(1.0, 0.35, saturate(u.blend));\n"
     "    return color;\n"
     "}\n";

NSString *SGRWarpDefaultShaderSource(void) {
    return kSGRWarpShader;
}

@implementation SGRWarpGPU
- (void)dealloc {
    _scratchA = nil;
    _scratchB = nil;
}

- (BOOL)prepareWithDevice:(id<MTLDevice>)device pixelFormat:(MTLPixelFormat)format {
    self.device = device;
    self.queue = [device newCommandQueue];
    NSError *error = nil;
    id<MTLLibrary> library = [device newLibraryWithSource:SGRWarpDefaultShaderSource() options:nil error:&error];
    if (!library) { SGLog(@"warp: the shader did not compile (%@)", error.localizedDescription); return NO; }
    id<MTLFunction> vertex = [library newFunctionWithName:@"warpVertex"];
    NSDictionary<NSString *, NSString *> *names = @{
        @"tint": @"tintFragment", @"kawase": @"kawaseFragment", @"blend": @"blendFragment",
        @"warp": @"warpFragment", @"spin": @"spinFragment", @"spread": @"spreadFragment",
        @"backdrop": @"backdropFragment",
    };
    for (NSString *key in names) {
        id<MTLFunction> fragment = [library newFunctionWithName:names[key]];
        if (!fragment) continue;
        MTLRenderPipelineDescriptor *descriptor = [MTLRenderPipelineDescriptor new];
        descriptor.vertexFunction = vertex;
        descriptor.fragmentFunction = fragment;
        descriptor.colorAttachments[0].pixelFormat = format;
        id<MTLRenderPipelineState> pipeline = [device newRenderPipelineStateWithDescriptor:descriptor error:&error];
        if (!pipeline) { SGLog(@"warp: %@ did not build (%@)", key, error.localizedDescription); continue; }
        [self setValue:pipeline forKey:key];
    }
    return self.warp != nil;
}

- (void)prepareScratch:(CGSize)size {
    if (!self.device || size.width < 1 || size.height < 1) return;
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
        width:(NSUInteger)size.width height:(NSUInteger)size.height mipmapped:NO];
    descriptor.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
    descriptor.storageMode = MTLStorageModePrivate;
    if (!self.scratchA || self.scratchA.width != (NSUInteger)size.width || self.scratchA.height != (NSUInteger)size.height) {
        self.scratchA = [self.device newTextureWithDescriptor:descriptor];
        self.scratchB = [self.device newTextureWithDescriptor:descriptor];
    }
}
@end

@implementation SGRWarpTicker
- (void)tick:(CADisplayLink *)link { [self.layer tick:link]; }
@end

@implementation SGRWarpLayer {
    CADisplayLink *_link;
    MTLRenderPassDescriptor *_pass;
    id<MTLTexture> _source, _from, _to, _spare, _spun, _spread;
    NSInteger _blurredWith;
    NSData *_pending, *_shown;
    double _pendingAt, _fadeStart, _time, _lastTick;
    BOOL _pendingAnimated, _pendingCopy, _dirty, _drawQueued;
    NSUInteger _generation;
    NSInteger _pace;
    SGRWarpLook _look;
    CGRect _pictureFrame;
    SGRWarpGPU *_gpu;
    SGRWarpTicker *_ticker;
    id _lookObserver;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _gpu = [SGRWarpGPU new];
    _ticker = [SGRWarpTicker new];
    _ticker.layer = self;
    self.device = MTLCreateSystemDefaultDevice();
    self.pixelFormat = MTLPixelFormatBGRA8Unorm;
    self.framebufferOnly = YES;
    self.opaque = YES;
    self.contentsScale = UIScreen.mainScreen.scale;
    _look = SGRWarpLookNow();
    _pace = 60;
    _pass = [MTLRenderPassDescriptor renderPassDescriptor];
    [_gpu prepareWithDevice:self.device pixelFormat:self.pixelFormat];
    __weak typeof(self) weak = self;
    _lookObserver = [NSNotificationCenter.defaultCenter addObserverForName:SGRFluidLookDidChangeNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        SGRWarpLayer *strong = weak;
        strong.look = SGRWarpLookNow();
    }];
    return self;
}

- (void)dealloc {
    if (_lookObserver) [NSNotificationCenter.defaultCenter removeObserver:_lookObserver];
    [_link invalidate];
    _ticker.layer = nil;
    _source = _from = _to = _spare = _spun = _spread = nil;
    _gpu = nil;
    _pass = nil;
}

- (void)setBounds:(CGRect)bounds {
    [super setBounds:bounds];
    CGFloat scale = self.contentsScale > 0 ? self.contentsScale : 2;
    self.drawableSize = CGSizeMake(MAX(1, bounds.size.width * scale), MAX(1, bounds.size.height * scale));
    if (_gpu) [_gpu prepareScratch:self.drawableSize];
    _dirty = YES;
}

- (SGRWarpLook)look { return _look; }
- (void)setLook:(SGRWarpLook)look {
    BOOL styleChanged = look.style != _look.style;
    _look = look;
    if (styleChanged) [_gpu prepareWithDevice:self.device pixelFormat:self.pixelFormat];
    _dirty = YES;
    [self drawSoon];
}

- (NSInteger)pace { return _pace; }
- (void)setPace:(NSInteger)pace {
    _pace = pace;
    if (_link) _link.preferredFramesPerSecond = pace > 0 ? pace : 60;
}

- (CGRect)pictureFrame { return _pictureFrame; }
- (void)setPictureFrame:(CGRect)pictureFrame { _pictureFrame = pictureFrame; _dirty = YES; }

- (BOOL)canDraw { return self.device != nil && _source != nil && self.drawableSize.width > 1 && self.drawableSize.height > 1; }
- (BOOL)ready { return _gpu.warp != nil; }

- (void)setArtwork:(UIImage *)artwork animated:(BOOL)animated {
    if (!artwork) return;
    [self land:artwork asked:CACurrentMediaTime() animated:animated];
}

- (void)land:(UIImage *)artwork asked:(double)asked animated:(BOOL)animated {
    if (!artwork) return;
    _pending = UIImagePNGRepresentation(artwork);
    _pendingAt = asked;
    _pendingAnimated = animated;
    _pendingCopy = NO;
    if (!animated) [self takePending];
    else { _dirty = YES; [self drawSoon]; }
}

- (void)replaceArtwork:(UIImage *)artwork {
    id<MTLTexture> texture = SGShaderTextureFromImage(self.device, artwork, NO);
    if (!texture) return;
    _from = _source;
    _source = texture;
    _to = nil;
    _fadeStart = CACurrentMediaTime() - 1;
    _generation++;
    _dirty = YES;
    [self drawSoon];
}

- (void)landCopy:(SGRWarpLayer *)other {
    if (!other || other == self) return;
    _from = _source;
    _source = other->_source;
    _to = nil;
    _fadeStart = CACurrentMediaTime() - 1;
    _generation++;
    _dirty = YES;
    [self drawSoon];
}

- (void)catchUp {
    if (_pending) [self takePending];
    _fadeStart = CACurrentMediaTime() - 1;
    _dirty = YES;
}

- (void)fadeAt:(double)time { _fadeStart = time; _dirty = YES; [self drawSoon]; }

- (void)takePending {
    if (!_pending) return;
    UIImage *image = [UIImage imageWithData:_pending];
    id<MTLTexture> texture = image ? SGShaderTextureFromImage(self.device, image, NO) : nil;
    _shown = _pending;
    _pending = nil;
    if (!texture) return;
    _from = _source;
    _to = texture;
    _source = texture;
    _fadeStart = CACurrentMediaTime();
    _generation++;
    _dirty = YES;
    [self drawSoon];
}

- (NSInteger)preparedFor {
    NSInteger count = 0;
    for (id pipeline in @[_gpu.tint ?: (id)NSNull.null, _gpu.kawase ?: (id)NSNull.null, _gpu.blend ?: (id)NSNull.null,
                          _gpu.warp ?: (id)NSNull.null, _gpu.spin ?: (id)NSNull.null, _gpu.spread ?: (id)NSNull.null,
                          _gpu.backdrop ?: (id)NSNull.null]) if (pipeline != NSNull.null) count++;
    return count;
}

- (SGRWarpUniforms)uniformsAt:(double)time {
    SGRWarpUniforms uniforms = {0};
    uniforms.size = (simd_float2){(float)self.drawableSize.width, (float)self.drawableSize.height};
    uniforms.time = (float)time;
    uniforms.fade = _fadeStart > 0 ? (float)MIN(1, (time - _fadeStart) / 0.6) : 1;
    uniforms.warp = _look.warp;
    uniforms.blur = _look.blur;
    uniforms.saturation = _look.saturation;
    uniforms.brightness = _look.brightness;
    uniforms.grain = _look.grain;
    uniforms.spin = (float)(time * 0.1 * _look.speed);
    uniforms.spread = _look.style ? 0.35f : 0.15f;
    uniforms.blend = uniforms.fade;
    uniforms.tint = (simd_float4){1, 1, 1, 1};
    return uniforms;
}

- (void)encodeBlurInto:(id<MTLTexture>)target buffer:(id<MTLCommandBuffer>)buffer {
    if (!target || !buffer || !_source || !_gpu.kawase) return;
    SGRWarpUniforms uniforms = [self uniformsAt:CACurrentMediaTime()];
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = target;
    pass.colorAttachments[0].loadAction = MTLLoadActionDontCare;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:_gpu.kawase];
    [encoder setFragmentBytes:&uniforms length:sizeof(uniforms) atIndex:0];
    [encoder setFragmentTexture:_source atIndex:0];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];
    _blurredWith = (NSInteger)target.width;
}

- (void)changed { _dirty = YES; [self drawSoon]; }

- (void)drawSoon {
    if (self.wantsLink) [self updateLink];
    else [self drawAt:CACurrentMediaTime()];
}

- (BOOL)wantsLink {
    if (!self.canDraw) return NO;
    if (_pending) return YES;
    if (_fadeStart > 0 && CACurrentMediaTime() - _fadeStart < 0.6) return YES;
    return _look.warp > 0.001 || _look.speed > 0.001;
}

- (void)updateLink {
    if (self.wantsLink && !_link) {
        _link = [CADisplayLink displayLinkWithTarget:_ticker selector:@selector(tick:)];
        _link.preferredFramesPerSecond = _pace > 0 ? _pace : 60;
        [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
        _lastTick = CACurrentMediaTime();
    } else if (!self.wantsLink && _link) {
        [_link invalidate];
        _link = nil;
    }
}

- (void)tick:(CADisplayLink *)link {
    [self drawAt:link.timestamp];
    if (!self.wantsLink) [self updateLink];
}

- (void)drawAt:(double)time {
    if (!self.canDraw) return;
    id<CAMetalDrawable> drawable = self.nextDrawable;
    if (!drawable) return;
    id<MTLCommandBuffer> buffer = [_gpu.queue commandBuffer];
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = drawable.texture;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    SGRWarpUniforms uniforms = [self uniformsAt:time];
    BOOL blending = _from && _to && uniforms.fade < 1 && _gpu.blend;
    [encoder setRenderPipelineState:blending ? _gpu.blend : (_gpu.warp ?: _gpu.tint)];
    [encoder setFragmentBytes:&uniforms length:sizeof(uniforms) atIndex:0];
    [encoder setFragmentTexture:blending ? _from : _source atIndex:0];
    if (blending) [encoder setFragmentTexture:_to atIndex:1];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];
    [buffer presentDrawable:drawable];
    [buffer commit];
    _dirty = NO;
    _time = time;
    if (uniforms.fade >= 1) _from = nil;
    if (_pending && time - _pendingAt > 0.12) [self takePending];
}

- (void)encodeBackdropInto:(id<MTLTexture>)target buffer:(id<MTLCommandBuffer>)buffer
                   picture:(CGRect)picture blend:(float)blend {
    if (!target || !buffer || !_gpu.backdrop || !_source) return;
    SGRWarpUniforms uniforms = [self uniformsAt:CACurrentMediaTime()];
    uniforms.blend = blend;
    _pictureFrame = picture;
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = target;
    pass.colorAttachments[0].loadAction = MTLLoadActionDontCare;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:_gpu.backdrop];
    [encoder setFragmentBytes:&uniforms length:sizeof(uniforms) atIndex:0];
    [encoder setFragmentTexture:_source atIndex:0];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];
}
@end

@implementation SGRWarpView
+ (Class)layerClass { return SGRWarpLayer.class; }
- (SGRWarpLayer *)warpLayer { return (SGRWarpLayer *)self.layer; }
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self.warpLayer updateLink];
    [self updatePace];
}
- (void)updatePace { self.warpLayer.pace = self.window.screen.maximumFramesPerSecond ?: 60; }
@end
