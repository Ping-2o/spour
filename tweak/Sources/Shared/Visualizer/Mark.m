#import "Mark.h"
#import "VisualizerView.h"
#import "ShaderImages.h"
#import "Core/SGCore.h"
#import <dlfcn.h>

// The default mark shader: a soft ring with a highlight that follows the tilt, and for the glass
// mark a base and a shape image shifted by the tilt.
static NSString *const kSGMarkShader =
    @"#include <metal_stdlib>\n"
     "using namespace metal;\n"
     "struct MarkUniforms {\n"
     "    float2 size; float time; float strength; float4 tilt; float lamp; float seeThrough;\n"
     "    float pad0; float pad1;\n"
     "};\n"
     "struct Varyings { float4 position [[position]]; float2 uv; };\n"
     "vertex Varyings markVertex(uint vid [[vertex_id]]) {\n"
     "    float2 corners[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };\n"
     "    Varyings out;\n"
     "    out.position = float4(corners[vid], 0.0, 1.0);\n"
     "    out.uv = corners[vid] * 0.5 + 0.5;\n"
     "    return out;\n"
     "}\n"
     "fragment float4 markFragment(Varyings in [[stage_in]], constant MarkUniforms &u [[buffer(0)]]) {\n"
     "    float aspect = u.size.x / max(u.size.y, 1.0);\n"
     "    float2 p = (in.uv - 0.5) * float2(aspect, 1.0);\n"
     "    float r = length(p);\n"
     "    float pulse = 0.5 + 0.5 * sin(u.time * 2.0);\n"
     "    float ring = smoothstep(0.34, 0.31, r) * (1.0 - smoothstep(0.22, 0.19, r));\n"
     "    float shine = exp(-length(p - u.tilt.xy * 0.25) * 7.0) * (0.4 + 0.6 * u.strength);\n"
     "    float3 col = mix(float3(0.12, 0.13, 0.16), float3(1.0), ring * (0.7 + 0.3 * pulse));\n"
     "    col += shine * (0.25 + 0.35 * u.lamp);\n"
     "    float alpha = u.seeThrough > 0.5 ? ring * 0.6 : 1.0;\n"
     "    return float4(col, alpha);\n"
     "}\n"
     "fragment float4 glassMarkFragment(Varyings in [[stage_in]], constant MarkUniforms &u [[buffer(0)]],\n"
     "                                  texture2d<float> base [[texture(0)]], texture2d<float> shape [[texture(1)]]) {\n"
     "    constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
     "    float2 shift = u.tilt.xy * 0.06;\n"
     "    float4 b = base.sample(s, in.uv + shift);\n"
     "    float4 sh = shape.sample(s, in.uv + shift * 1.6);\n"
     "    float highlight = saturate(1.0 + dot(u.tilt.xyz, float3(0.0, 0.0, 1.0)) * 0.5);\n"
     "    float3 col = b.rgb * mix(1.0, 1.35, highlight) + sh.rgb * u.strength;\n"
     "    float sparkle = pow(saturate(1.0 - length(in.uv - (0.5 + u.tilt.xy * 0.3))), 12.0) * u.lamp;\n"
     "    col += sparkle;\n"
     "    float alpha = u.seeThrough > 0.5 ? sh.a * 0.65 : 1.0;\n"
     "    return float4(col, alpha);\n"
     "}\n";

static id<MTLLibrary> SGMarkLibrary(id<MTLDevice> device) {
    NSError *error = nil;
    id<MTLLibrary> library = [device newLibraryWithSource:kSGMarkShader options:nil error:&error];
    if (!library) SGLog(@"mark: the shader did not compile (%@)", error.localizedDescription);
    return library;
}

// Chroma's own inline MSL travels in the tweak's bundle under Chroma/Shaders/Inline (its record is
// Inline/manifest.json). SGShaderCatalog resolves the same bundle for the named shaders; this is the
// small lookup for the inline ones, which are not registry entries.
static NSString *SGMarkInlineSource(NSString *name) {
    NSMutableArray<NSString *> *directories = [NSMutableArray array];
    for (NSString *root in @[@"/Library/Application Support/spotifyglass/spotifyglass.bundle",
                            @"/var/jb/Library/Application Support/spotifyglass/spotifyglass.bundle"]) {
        [directories addObject:[root stringByAppendingPathComponent:@"Chroma/Shaders/Inline"]];
    }
    Dl_info info = {0};
    if (dladdr((const void *)&SGMarkInlineSource, &info) && info.dli_fname) {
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

// Chroma's GlassUniforms, byte for byte (Inline/Mark/GlassMark.metal): a scratch metal build with
// __builtin_offsetof static_asserts pins time 8, strength 16, spot 32, tapTime 40, tap 48, lamp 56,
// frame 64 and the size 80, and SGGlassShaderUniforms below repeats them.
typedef struct {
    simd_float2 tilt;      // 0
    float time;            // 8
    float aspect;          // 12
    float strength;        // 16
    float leanGain;        // 20
    float shiftGain;       // 24
    float limit;           // 28
    float spot;            // 32
    float sparkle;         // 36
    float tapTime;         // 40
    float seeThrough;      // 44
    simd_float2 tap;       // 48
    float lamp;            // 56
    float pad2;            // 60
    simd_float4 frame;     // 64
} SGGlassShaderUniforms;

static id<MTLRenderPipelineState> SGMarkPipeline(id<MTLDevice> device, id<MTLLibrary> library,
                                                 NSString *vertexName, NSString *fragmentName,
                                                 BOOL blend, BOOL premultiplied) {
    id<MTLFunction> vertex = [library newFunctionWithName:vertexName];
    id<MTLFunction> function = [library newFunctionWithName:fragmentName];
    if (!vertex || !function) return nil;
    MTLRenderPipelineDescriptor *descriptor = [MTLRenderPipelineDescriptor new];
    descriptor.vertexFunction = vertex;
    descriptor.fragmentFunction = function;
    descriptor.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
    if (blend) {
        descriptor.colorAttachments[0].blendingEnabled = YES;
        descriptor.colorAttachments[0].sourceRGBBlendFactor = premultiplied ? MTLBlendFactorOne : MTLBlendFactorSourceAlpha;
        descriptor.colorAttachments[0].destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
        descriptor.colorAttachments[0].sourceAlphaBlendFactor = MTLBlendFactorOne;
        descriptor.colorAttachments[0].destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    }
    NSError *error = nil;
    id<MTLRenderPipelineState> pipeline = [device newRenderPipelineStateWithDescriptor:descriptor error:&error];
    if (!pipeline) SGLog(@"mark: the pipeline did not build (%@)", error.localizedDescription);
    return pipeline;
}

@implementation SGMarkRenderer {
    id<MTLRenderPipelineState> _pipeline;
}
- (instancetype)initWithDevice:(id<MTLDevice>)device done:(void (^)(BOOL))done {
    if (!(self = [super init])) return nil;
    id<MTLLibrary> library = device ? SGMarkLibrary(device) : nil;
    _pipeline = library ? SGMarkPipeline(device, library, @"markVertex", @"markFragment", NO, NO) : nil;
    if (done) done(_pipeline != nil);
    return self;
}
- (BOOL)ready { return _pipeline != nil; }
- (void)encodeAtTime:(float)time tilt:(simd_float4)tilt center:(CGPoint)center width:(float)width
              target:(id<MTLTexture>)target buffer:(id<MTLCommandBuffer>)buffer {
    if (!_pipeline || !target || !buffer) return;
    SGMarkUniforms uniforms = {0};
    uniforms.size = (simd_float2){(float)target.width, (float)target.height};
    uniforms.time = time;
    uniforms.strength = MIN(1, MAX(0, width / MAX(1, target.width)));
    uniforms.tilt = tilt;
    uniforms.lamp = 0.5;
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = target;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:_pipeline];
    [encoder setFragmentBytes:&uniforms length:sizeof(uniforms) atIndex:0];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];
}
@end

@implementation SGMarkTicker
- (void)tick:(CADisplayLink *)link { if ([self.view respondsToSelector:@selector(tick)]) [self.view tick]; }
@end

@implementation SGMarkView {
    SGMarkRenderer *_renderer;
    CADisplayLink *_link;
    float _level;
    UIImpactFeedbackGenerator *_thud;
    BOOL _still, _told, _pinned;
    double _settleStart, _last;
    simd_float4 _tilt;
    NSTimeInterval _drawn;
    id<MTLCommandQueue> _queue;
}

+ (Class)layerClass { return CAMetalLayer.class; }

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    layer.device = MTLCreateSystemDefaultDevice();
    layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    layer.opaque = NO;
    layer.contentsScale = UIScreen.mainScreen.scale;
    _renderer = [[SGMarkRenderer alloc] initWithDevice:layer.device done:nil];
    _queue = [layer.device newCommandQueue];
    _thud = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    _tilt = (simd_float4){0, 0, 0, 1};
    return self;
}

- (void)dealloc { [_link invalidate]; _link = nil; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    CGFloat scale = self.window.screen.nativeScale ?: UIScreen.mainScreen.nativeScale;
    layer.drawableSize = CGSizeMake(MAX(1, self.bounds.size.width * scale), MAX(1, self.bounds.size.height * scale));
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) { [_link invalidate]; _link = nil; }
}

- (void)play {
    _level = 0;
    _still = NO;
    _told = NO;
    _settleStart = CACurrentMediaTime();
    if (!_link) {
        SGMarkTicker *ticker = [SGMarkTicker new];
        ticker.view = self;
        _link = [CADisplayLink displayLinkWithTarget:ticker selector:@selector(tick:)];
        [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
}

- (void)skip { _level = 1; _still = YES; [self tellLanded]; }
- (void)settleInto:(id)sender { _settleStart = CACurrentMediaTime(); _pinned = YES; }
- (void)arriveIn:(id)sender { [self play]; }
- (void)tellLanded {
    if (_told) return;
    _told = YES;
    [_thud impactOccurred];
    if (self.landed) self.landed();
}

- (simd_float4)tiltAt:(float)time {
    return (simd_float4){sinf(time * 0.7f) * 0.3f, cosf(time * 0.5f) * 0.3f, 0, 1};
}

- (void)tick {
    double now = CACurrentMediaTime();
    float dt = _last > 0 ? (float)MIN(now - _last, 1.0 / 20.0) : 0;
    _last = now;
    if (!_still) {
        _level = MIN(1, _level + dt * 1.6f);
        if (_level >= 1) { if (_pinned) [self tellLanded]; }
    }
    _tilt = [self tiltAt:(float)(now - _settleStart)];
    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    id<CAMetalDrawable> drawable = layer.nextDrawable;
    if (!drawable || !_queue) return;
    id<MTLCommandBuffer> buffer = [_queue commandBuffer];
    [_renderer encodeAtTime:(float)(now - _settleStart) tilt:_tilt center:CGPointMake(self.bounds.size.width / 2, self.bounds.size.height / 2)
                      width:self.bounds.size.width * _level target:drawable.texture buffer:buffer];
    [buffer presentDrawable:drawable];
    [buffer commit];
    _drawn = now;
}
@end

@implementation SGGlassMarkRenderer {
    id<MTLRenderPipelineState> _pipeline;
    id<MTLTexture> _baseTexture, _shapeTexture;
    BOOL _chroma;   // the pipeline is Chroma's own glass program, not the stand-in
}

// The lamp path and the glints sample mip levels of the base, so give it the whole pyramid.
static void SGGlassGenerateMips(id<MTLDevice> device, id<MTLCommandQueue> queue, id<MTLTexture> texture) {
    if (!device || !queue || !texture || texture.mipmapLevelCount < 2) return;
    id<MTLCommandBuffer> buffer = [queue commandBuffer];
    id<MTLBlitCommandEncoder> blit = [buffer blitCommandEncoder];
    [blit generateMipmapsForTexture:texture];
    [blit endEncoding];
    [buffer commit];
    [buffer waitUntilCompleted];   // one-time, at init: the first draw must see the pyramid
}

- (instancetype)initWithDevice:(id<MTLDevice>)device base:(CGImageRef)base shape:(CGImageRef)shape {
    if (!(self = [super init])) return nil;
    _strength = 1; _leanGain = 1; _shiftGain = 1; _limit = 1; _lamp = 0.5;
    _tap = (simd_float2){0, 0};
    // Chroma's glass mark first (Inline/Mark/GlassMark.metal); the small stand-in below it only draws
    // where the resource is missing or the phone's Metal refuses the program.
    NSString *source = device ? SGMarkInlineSource(@"Mark/GlassMark.metal") : nil;
    NSError *error = nil;
    id<MTLLibrary> library = source.length ? [device newLibraryWithSource:source options:nil error:&error] : nil;
    if (library) {
        _pipeline = SGMarkPipeline(device, library, @"glass_vertex", @"glass_fragment", YES, YES);
        _chroma = _pipeline != nil;
    }
    if (!library) {
        SGLog(@"mark: Chroma's glass shader is not available (%@), drawing the stand-in",
              source.length ? error.localizedDescription : @"the file is not in the bundle");
    }
    if (!_pipeline) {
        library = SGMarkLibrary(device);
        _pipeline = library ? SGMarkPipeline(device, library, @"markVertex", @"glassMarkFragment", YES, NO) : nil;
    }
    _baseTexture = base ? SGShaderTextureFromImage(device, [UIImage imageWithCGImage:base], _chroma) : nil;
    _shapeTexture = shape ? SGShaderTextureFromImage(device, [UIImage imageWithCGImage:shape], _chroma) : nil;
    if (_chroma) {
        id<MTLCommandQueue> queue = [device newCommandQueue];
        SGGlassGenerateMips(device, queue, _baseTexture);
        SGGlassGenerateMips(device, queue, _shapeTexture);
    }
    return self;
}

- (void)encodeAtTime:(float)time tilt:(simd_float4)tilt clear:(BOOL)clear
              target:(id<MTLTexture>)target buffer:(id<MTLCommandBuffer>)buffer {
    if (!_pipeline || !target || !buffer) return;
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = target;
    pass.colorAttachments[0].loadAction = clear ? MTLLoadActionClear : MTLLoadActionLoad;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:_pipeline];
    if (_chroma) {
        SGGlassShaderUniforms uniforms = {0};
        uniforms.tilt = (simd_float2){tilt.x, tilt.y};
        uniforms.time = time;
        uniforms.aspect = (float)target.width / MAX(1, (float)target.height);
        uniforms.strength = _strength;
        uniforms.leanGain = _leanGain;
        uniforms.shiftGain = _shiftGain;
        uniforms.limit = _limit > 0 ? _limit : 1;
        uniforms.spot = _spot ? 1 : 0;
        uniforms.sparkle = _sparkle ? 1 : 0;
        uniforms.tapTime = _tapTime;
        uniforms.seeThrough = _seeThrough ? 1 : 0;
        uniforms.tap = _tap;
        uniforms.lamp = _lamp;
        uniforms.frame = (simd_float4){0, 0, 1, 1};
        [encoder setFragmentBytes:&uniforms length:sizeof(uniforms) atIndex:0];
    } else {
        SGMarkUniforms uniforms = {0};
        uniforms.size = (simd_float2){(float)target.width, (float)target.height};
        uniforms.time = time;
        uniforms.strength = _strength;
        uniforms.tilt = tilt;
        uniforms.lamp = _lamp;
        uniforms.seeThrough = _seeThrough ? 1 : 0;
        [encoder setFragmentBytes:&uniforms length:sizeof(uniforms) atIndex:0];
    }
    [encoder setFragmentTexture:_baseTexture atIndex:0];
    [encoder setFragmentTexture:_shapeTexture atIndex:1];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];
}
@end

@implementation SGGlassMarkCanvas
+ (Class)layerClass { return CAMetalLayer.class; }
@end

@implementation SGGlassMarkTicker
- (void)tick:(CADisplayLink *)link { if ([self.view respondsToSelector:@selector(timed:)]) [self.view timed:link.timestamp]; }
@end

@implementation SGGlassMarkView {
    SGGlassMarkCanvas *_canvas;
    CADisplayLink *_link;
    SGVisualizerTilt *_motion;
    double _level;
    simd_float4 _tiltValue;
    UITapGestureRecognizer *_tap;
    float _fps;
    SGGlassMarkRenderer *_renderer;
    UIImage *_image;
    double _last;
    id<MTLCommandQueue> _queue;
    BOOL _rippleOnTap;
}

- (instancetype)initWithFrame:(CGRect)frame {
    return [self initWithFrame:frame base:NULL shape:NULL strength:1 fps:60];
}

- (instancetype)initWithFrame:(CGRect)frame base:(CGImageRef)base shape:(CGImageRef)shape strength:(float)strength fps:(float)fps {
    if (!(self = [super initWithFrame:frame])) return nil;
    _fps = fps > 0 ? fps : 60;
    _canvas = [[SGGlassMarkCanvas alloc] initWithFrame:self.bounds];
    _canvas.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _canvas.userInteractionEnabled = NO;
    [self addSubview:_canvas];
    CAMetalLayer *layer = (CAMetalLayer *)_canvas.layer;
    layer.device = MTLCreateSystemDefaultDevice();
    layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    layer.opaque = NO;
    _renderer = [[SGGlassMarkRenderer alloc] initWithDevice:layer.device base:base shape:shape];
    _renderer.strength = strength;
    _queue = [layer.device newCommandQueue];
    _motion = [SGVisualizerTilt new];
    _tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)];
    [self addGestureRecognizer:_tap];
    return self;
}

- (void)dealloc { [_link invalidate]; [_motion stop]; }

- (UIImage *)image { return _image; }
- (void)setImage:(UIImage *)image { _image = image; }

- (void)setRippleOnTap:(BOOL)on { _rippleOnTap = on; _tap.enabled = on; }
- (BOOL)rippleOnTap { return _rippleOnTap; }

- (void)tapped:(id)sender {
    _renderer.tapTime = 0;
    if ([sender isKindOfClass:UITapGestureRecognizer.class]) {
        CGPoint point = [(UITapGestureRecognizer *)sender locationInView:self];
        CGSize size = self.bounds.size;
        _renderer.tap = (simd_float2){(float)((point.x - size.width / 2) / MAX(1, size.height)),
                                      (float)((point.y - size.height / 2) / MAX(1, size.height))};
    }
    if (_rippleOnTap) { _level = 1; [self timed:CACurrentMediaTime()]; }
}

- (void)takeRenderer:(SGGlassMarkRenderer *)renderer { if (renderer) _renderer = renderer; }

- (void)layoutSubviews {
    [super layoutSubviews];
    _canvas.frame = self.bounds;
    CAMetalLayer *layer = (CAMetalLayer *)_canvas.layer;
    CGFloat scale = self.window.screen.nativeScale ?: UIScreen.mainScreen.nativeScale;
    layer.drawableSize = CGSizeMake(MAX(1, self.bounds.size.width * scale), MAX(1, self.bounds.size.height * scale));
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) {
        [_motion start];
        if (!_link) {
            SGGlassMarkTicker *ticker = [SGGlassMarkTicker new];
            ticker.view = self;
            _link = [CADisplayLink displayLinkWithTarget:ticker selector:@selector(tick:)];
            _link.preferredFramesPerSecond = (NSInteger)MIN(_fps, 120);
            [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
        }
    } else {
        [_link invalidate];
        _link = nil;
        [_motion stop];
    }
}

- (void)lean:(double)dt {
    SGVisualizerTiltValue value = [_motion stepBy:dt orientation:0];
    float x = (float)(value.tilt.x * _tiltGain);
    float y = (float)(value.tilt.y * _tiltGain);
    float limit = _tiltLimit > 0 ? _tiltLimit : 1;
    _tiltValue = (simd_float4){MAX(-limit, MIN(limit, x)), MAX(-limit, MIN(limit, y)), 0, 1};
}

- (void)tick { [self timed:CACurrentMediaTime()]; }

- (void)timed:(double)time {
    double dt = _last > 0 ? MIN(time - _last, 0.1) : 0;
    _last = time;
    [self lean:dt];
    CAMetalLayer *layer = (CAMetalLayer *)_canvas.layer;
    id<CAMetalDrawable> drawable = layer.nextDrawable;
    if (!drawable || !_queue) return;
    id<MTLCommandBuffer> buffer = [_queue commandBuffer];
    _renderer.frame = self.bounds;
    _renderer.tapTime += (float)dt;
    [_renderer encodeAtTime:(float)time tilt:_tiltValue clear:YES target:drawable.texture buffer:buffer];
    [buffer presentDrawable:drawable];
    [buffer commit];
    _level = MAX(0, _level - dt * 1.5);
}
@end
