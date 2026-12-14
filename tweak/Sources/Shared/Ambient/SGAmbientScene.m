#import "Shared/Ambient/SGAmbientScene.h"
#import "Shared/Ambient/SGAmbientFiles.h"
#import "Shared/Ambient/SGAmbientLibrary.h"
#import "Shared/Ambient/SGAmbientChroma.h"
#import "Core/SGCore.h"
#import <math.h>

// The shader is small on purpose: a full-screen triangle coloured by the mix, a slow swell and a
// grain, so the stage moves with the sounds without costing the phone its battery. It is compiled
// when the first view needs it, and a phone that cannot compile it keeps the gradient.
static NSString *const SGAmbientShader =
    @"#include <metal_stdlib>\n"
     "using namespace metal;\n"
     "struct Uniforms { float time; float aspect; float level; float a0; float a1; float a2; };\n"
     "struct Varyings { float4 position [[position]]; float2 uv; };\n"
     "vertex Varyings ambientVertex(uint vid [[vertex_id]]) {\n"
     "    float2 p[3] = { float2(-1, -1), float2(3, -1), float2(-1, 3) };\n"
     "    Varyings v; v.position = float4(p[vid], 0, 1); v.uv = p[vid] * 0.5 + 0.5; return v;\n"
     "}\n"
     "fragment float4 ambientFragment(Varyings in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {\n"
     "    float2 uv = in.uv;\n"
     "    float t = u.time;\n"
     "    float swell = sin(uv.x * 5.0 + t * 0.6) * 0.5 + 0.5;\n"
     "    float wave = sin(uv.y * 9.0 - t * 0.9 + swell * 2.0) * 0.5 + 0.5;\n"
     "    float grain = fract(sin(dot(uv * 1024.0 + t, float2(12.9898, 78.233))) * 43758.5453);\n"
     "    float3 low = float3(0.02, 0.025, 0.04);\n"
     "    float3 high = float3(u.a0, u.a1, u.a2) * (0.35 + 0.65 * u.level);\n"
     "    float3 colour = mix(low, high, wave * 0.55 + swell * 0.25 + grain * 0.02);\n"
     "    colour *= 0.9 + 0.1 * sin(uv.y * 3.0 - t * 0.4);\n"
     "    return float4(colour, 1.0);\n"
     "}\n";

typedef struct { float time, aspect, level, a0, a1, a2; } AmbientUniforms;

@implementation SGAmbientMetalView

+ (Class)layerClass { return CAMetalLayer.class; }

@end

@implementation SGAmbientRenderer {
    id<MTLDevice> _device;
    id<MTLRenderPipelineState> _pipeline;
    SGAmbientChroma *_chroma;
    BOOL _ready;
    NSString *_skipped;
    void (^_platesChanged)(void);
    NSMutableDictionary<NSNumber *, id<MTLTexture>> *_plates;
    NSMutableDictionary<NSNumber *, id<MTLTexture>> *_photos;
    id<MTLTexture> _noise;
    id<MTLTexture> _water;
    id<MTLTexture> _cleared;
    id<MTLTexture> _background;
}

- (instancetype)initWithDevice:(id<MTLDevice>)device {
    if (!(self = [super init])) return nil;
    _device = device;
    _plates = [NSMutableDictionary dictionary];
    _photos = [NSMutableDictionary dictionary];
    return self;
}

- (id<MTLDevice>)device { return _device; }
- (BOOL)ready { return _ready; }
- (NSString *)skipped { return _skipped; }
- (void)setSkipped:(NSString *)skipped { _skipped = [skipped copy]; }
- (void (^)(void))platesChanged { return _platesChanged; }
- (void)setPlatesChanged:(void (^)(void))platesChanged { _platesChanged = [platesChanged copy]; }

- (void)prepare:(void (^)(BOOL))completion {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        BOOL ready = [self prepareNow];
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(ready); });
    });
}

- (BOOL)prepareNow {
    if (_ready) return YES;
    if (!_device) {
        _skipped = @"this phone has no Metal device";
        return NO;
    }
    // Chroma's own Ambient programs first (Inline/Ambient); the small stand-in shader below draws
    // only where they cannot be built.
    if (!_chroma) _chroma = [[SGAmbientChroma alloc] initWithDevice:_device];
    if ([_chroma prepare]) {
        _ready = YES;
        _skipped = nil;
        return YES;
    }
    NSString *chromaSkipped = _chroma.skipped;
    NSError *error = nil;
    id<MTLLibrary> library = [_device newLibraryWithSource:SGAmbientShader options:nil error:&error];
    if (!library) {
        _skipped = error.localizedDescription ?: @"the ambient shader did not compile";
        SGLog(@"Ambient scene: Chroma's programs are not available (%@) and the stand-in did not compile (%@)",
              chromaSkipped ?: @"unknown", _skipped);
        return NO;
    }
    id<MTLFunction> vertex = [library newFunctionWithName:@"ambientVertex"];
    id<MTLFunction> fragment = [library newFunctionWithName:@"ambientFragment"];
    MTLRenderPipelineDescriptor *descriptor = [MTLRenderPipelineDescriptor new];
    descriptor.vertexFunction = vertex;
    descriptor.fragmentFunction = fragment;
    descriptor.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
    _pipeline = [_device newRenderPipelineStateWithDescriptor:descriptor error:&error];
    if (!_pipeline) {
        _skipped = error.localizedDescription ?: @"the ambient pipeline did not build";
        SGLog(@"Ambient scene: Chroma's programs are not available (%@) and the stand-in did not build (%@)",
              chromaSkipped ?: @"unknown", _skipped);
        return NO;
    }
    SGLog(@"Ambient scene: Chroma's programs are not available (%@), drawing the stand-in", chromaSkipped ?: @"unknown");
    _ready = YES;
    _skipped = nil;
    return YES;
}

- (id<MTLTexture>)texture:(unsigned long long)kind width:(unsigned long long)width height:(unsigned long long)height mips:(BOOL)mips {
    if (!_device || !width || !height) return nil;
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
        width:(NSUInteger)width height:(NSUInteger)height mipmapped:mips];
    descriptor.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
    descriptor.storageMode = MTLStorageModePrivate;
    return [_device newTextureWithDescriptor:descriptor];
}

- (void)encodeNoise:(id<MTLCommandBuffer>)buffer {
    if (!_device) return;
    if (!_noise) {
        MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:256 height:256 mipmapped:NO];
        descriptor.usage = MTLTextureUsageShaderRead;
        descriptor.storageMode = MTLStorageModeShared;
        _noise = [_device newTextureWithDescriptor:descriptor];
    }
    uint8_t bytes[256 * 256 * 4];
    for (size_t i = 0; i < sizeof bytes; i++) bytes[i] = (uint8_t)arc4random_uniform(256);
    [_noise replaceRegion:MTLRegionMake2D(0, 0, 256, 256) mipmapLevel:0 withBytes:bytes bytesPerRow:256 * 4];
}

// Reads a whole ciphered file out, for a picture the scene shows.
static NSData *ReadWhole(SGAmbientFile *file) {
    if (!file.devPath.length) return nil;
    SGAmbientCipherFile *cipher = [SGAmbientCipherFile openPath:file.devPath key:SGAmbientKeyForFile(file.name) iv:SGAmbientIVForFile(file.name)];
    if (!cipher) return nil;
    NSMutableData *data = [NSMutableData dataWithLength:(NSUInteger)cipher.size];
    unsigned long long got = [cipher readAt:0 length:cipher.size into:data.mutableBytes];
    if (got != cipher.size) return nil;
    return data;
}

- (void)loadPlate:(id)plate forPlace:(int)place now:(BOOL)now {
    if (_plates[@(place)]) return;
    SGAmbientFile *file = [plate isKindOfClass:SGAmbientFile.class] ? plate : nil;
    if (!file) { _plates[@(place)] = (id)[self texture:0 width:64 height:64 mips:NO]; return; }
    void (^load)(void) = ^{
        NSData *data = ReadWhole(file);
        UIImage *image = data ? [UIImage imageWithData:data] : nil;
        if (!image) return;
        CGImageRef cg = image.CGImage;
        size_t width = CGImageGetWidth(cg), height = CGImageGetHeight(cg);
        if (!width || !height) return;
        MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:width height:height mipmapped:NO];
        descriptor.usage = MTLTextureUsageShaderRead;
        descriptor.storageMode = MTLStorageModeShared;
        id<MTLTexture> texture = [self->_device newTextureWithDescriptor:descriptor];
        void *pixels = calloc(width * height, 4);
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGContextRef context = CGBitmapContextCreate(pixels, width, height, 8, width * 4, space,
            kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
        CGContextDrawImage(context, CGRectMake(0, 0, width, height), cg);
        CGContextRelease(context);
        CGColorSpaceRelease(space);
        [texture replaceRegion:MTLRegionMake2D(0, 0, width, height) mipmapLevel:0 withBytes:pixels bytesPerRow:width * 4];
        free(pixels);
        self->_plates[@(place)] = texture;
        if (self->_platesChanged) self->_platesChanged();
    };
    if (now) load();
    else dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), load);
}

- (id<MTLTexture>)plate:(int)place aspect:(float)aspect buffer:(id<MTLCommandBuffer>)buffer {
    return _plates[@(place)];
}

- (id<MTLTexture>)encodePlate:(int)place aspect:(float)aspect buffer:(id<MTLCommandBuffer>)buffer {
    return [self plate:place aspect:aspect buffer:buffer];
}

- (void)encodeGlass:(SGAmbientSim *)sim waterSize:(CGSize)size into:(id<MTLCommandBuffer>)buffer {
    if (!_water || !CGSizeEqualToSize(CGSizeMake(_water.width, _water.height), size)) {
        _water = [self texture:1 width:(unsigned long long)size.width height:(unsigned long long)size.height mips:NO];
    }
}

- (BOOL)draw:(SGAmbientSim *)sim grade:(float)grade into:(id<MTLCommandBuffer>)buffer buffer:(id<MTLTexture>)texture {
    if (!_ready && ![self prepareNow]) return NO;
    if (!buffer || !texture) return NO;
    if (_chroma.ready) return [_chroma encode:sim grade:grade into:buffer buffer:texture];
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = texture;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0.02, 0.02, 0.035, 1);
    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    if (!encoder) return NO;
    [encoder setRenderPipelineState:_pipeline];
    AmbientUniforms uniforms = {
        sim ? sim->time : 0,
        sim && sim->aspect > 0 ? sim->aspect : 1,
        grade,
        sim ? sim->accent[0] : 0.3f,
        sim ? sim->accent[1] : 0.5f,
        sim ? sim->accent[2] : 0.8f,
    };
    [encoder setFragmentBytes:&uniforms length:sizeof uniforms atIndex:0];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];
    return YES;
}

- (BOOL)encodeScene:(SGAmbientSim *)sim view:(UIView *)view grade:(float)grade into:(id<MTLCommandBuffer>)buffer buffer:(id<MTLTexture>)texture {
    return [self draw:sim grade:grade into:buffer buffer:texture];
}

- (BOOL)encodeCopy:(SGAmbientSim *)sim view:(UIView *)view grade:(float)grade into:(id<MTLCommandBuffer>)buffer buffer:(id<MTLTexture>)texture {
    return [self draw:sim grade:grade into:buffer buffer:texture];
}

@end

@implementation SGAmbientSceneView {
    SGAmbientMetalView *_metal;
    CAGradientLayer *_fallback;
    BOOL _landed;
    NSInteger _role;
    CGPoint _thumbnailFocus;
}

- (instancetype)initWithRole:(NSInteger)role {
    if (!(self = [self initWithFrame:CGRectZero])) return nil;
    _role = role;
    return self;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.clipsToBounds = YES;
    self.userInteractionEnabled = NO;
    self.backgroundColor = UIColor.blackColor;
    _fallback = [CAGradientLayer layer];
    _fallback.colors = @[(id)[UIColor colorWithRed:0.10 green:0.12 blue:0.18 alpha:1].CGColor, (id)UIColor.blackColor.CGColor];
    _fallback.startPoint = CGPointMake(0.5, 0);
    _fallback.endPoint = CGPointMake(0.5, 1);
    [self.layer addSublayer:_fallback];
    _metal = [[SGAmbientMetalView alloc] initWithFrame:self.bounds];
    _metal.userInteractionEnabled = NO;
    [self addSubview:_metal];
    return self;
}

- (CAMetalLayer *)metalLayer { return (CAMetalLayer *)_metal.layer; }
- (NSInteger)role { return _role; }
- (BOOL)showing { return !_metal.hidden; }
- (CGPoint)thumbnailFocus { return _thumbnailFocus; }

- (void)setFallbackTop:(UIColor *)top bottom:(UIColor *)bottom {
    _fallback.colors = @[(id)(top ?: UIColor.blackColor).CGColor, (id)(bottom ?: UIColor.blackColor).CGColor];
}

- (void)showFallback {
    _metal.hidden = YES;
    _fallback.hidden = NO;
}

- (void)frameLanded {
    _landed = YES;
    [SGAmbientScene.shared viewLaidOut:self];
}

- (void)setThumbnailFocus:(CGPoint)focus {
    _thumbnailFocus = focus;
    [self setNeedsLayout];
}

- (void)setRole:(NSInteger)role { _role = role; }

- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fallback.frame = self.bounds;
    _metal.frame = self.bounds;
    [CATransaction commit];
    if (!_landed && !CGRectIsEmpty(self.bounds)) [self frameLanded];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [SGAmbientScene.shared addView:self];
}

- (void)setHidden:(BOOL)hidden {
    [super setHidden:hidden];
    [SGAmbientScene.shared changed];
}

- (void)setAlpha:(CGFloat)alpha {
    [super setAlpha:alpha];
    [SGAmbientScene.shared changed];
}

@end

@implementation SGAmbientTicker
- (void)tick:(CADisplayLink *)link { [self.scene update]; }
@end

@implementation SGAmbientScene {
    id<MTLDevice> _device;
    id<MTLCommandQueue> _queue;
    SGAmbientRenderer *_renderer;
    SGAmbientSim *_sim;
    NSHashTable<SGAmbientSceneView *> *_views;
    SGAmbientTicker *_ticker;
    CADisplayLink *_link;
    dispatch_semaphore_t _slots;
    double _lastTick;
    BOOL _appActive;
    BOOL _failed;
    BOOL _warmed;
    BOOL _platesRead;
    BOOL _stillQueued;
    BOOL _drawnStill;
    double _gpuTime;
    unsigned long long _gpuFrames;
    unsigned long long _loggedFrames;
    double _gpuLogged;
    double _loggedAt;
    id<MTLTexture> _proxy;
    NSString *_stateLogged;
    NSString *_skipLogged;
    BOOL _playing;
}

+ (instancetype)shared {
    static SGAmbientScene *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [self new]; });
    return shared;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _device = MTLCreateSystemDefaultDevice();
    _queue = [_device newCommandQueue];
    _renderer = [[SGAmbientRenderer alloc] initWithDevice:_device];
    _sim = calloc(1, sizeof(SGAmbientSim));
    _sim->aspect = 1;
    _sim->level = 1;
    _sim->accent[0] = 0.28f; _sim->accent[1] = 0.52f; _sim->accent[2] = 0.78f;
    for (int i = 0; i < 9; i++) _sim->mix[i] = i ? 0 : 0.6f;
    _views = [NSHashTable weakObjectsHashTable];
    _ticker = [SGAmbientTicker new];
    _ticker.scene = self;
    _slots = dispatch_semaphore_create(3);
    _appActive = YES;
    __weak typeof(self) weak = self;
    _renderer.platesChanged = ^{ dispatch_async(dispatch_get_main_queue(), ^{ [weak reloadPlates]; }); };
    return self;
}

- (SGAmbientMix)mix {
    SGAmbientMix mix;
    for (int i = 0; i < 9; i++) mix.v[i] = _sim ? _sim->mix[i] : 0;
    return mix;
}

- (BOOL)playing { return _playing; }

- (void)setMix:(SGAmbientMix)mix {
    if (!_sim) return;
    for (int i = 0; i < 9; i++) _sim->mix[i] = MAX(0, MIN(1, mix.v[i]));
    [self refreshFallbacks];
    [self changed];
}

// The stage's colours: the mix settles into one hue, weighted by each sound's volume, over near
// black. It is what shows before the first frame and wherever Metal cannot draw.
- (void)fallbackColors:(UIColor **)top bottom:(UIColor **)bottom {
    float weight = 0, hueSum = 0;
    for (int i = 0; i < 9; i++) {
        float value = _sim->mix[i];
        if (value <= 0.001) continue;
        weight += value;
        hueSum += value * (0.04f + 0.09f * i);
    }
    CGFloat hue = weight > 0 ? fmod(hueSum / weight, 1) : 0.6;
    if (top) *top = [UIColor colorWithHue:hue saturation:0.55 brightness:0.32 alpha:1];
    if (bottom) *bottom = [UIColor colorWithHue:hue saturation:0.65 brightness:0.05 alpha:1];
}

- (void)refreshFallbacks {
    UIColor *top = nil, *bottom = nil;
    [self fallbackColors:&top bottom:&bottom];
    for (SGAmbientSceneView *view in [self shownViews]) [view setFallbackTop:top bottom:bottom];
}

- (void)setPlaying:(BOOL)playing {
    _playing = playing;
    if (playing) {
        [self warm];
        [self start];
    } else {
        [_link invalidate];
        _link = nil;
    }
}

- (void)changed {
    if (_playing && _appActive && [self shownViews].count) [self start];
    else if ([self shownViews].count) [self drawStill];
}

- (void)start {
    if (_link || !_playing || !_appActive || ![self shownViews].count) return;
    _link = [CADisplayLink displayLinkWithTarget:_ticker selector:@selector(tick:)];
    if (@available(iOS 15.0, *)) _link.preferredFrameRateRange = CAFrameRateRangeMake(20, 30, 30);
    else _link.preferredFramesPerSecond = 30;
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    _lastTick = CACurrentMediaTime();
}

- (void)reloadPlates {
    _platesRead = NO;
    _skipLogged = nil;
    [self changed];
}

- (void)appActive { _appActive = YES; [self start]; }
- (void)appInactive { _appActive = NO; [_link invalidate]; _link = nil; }
- (void)conditionsChanged { [self reloadPlates]; }

- (BOOL)resting { return !_playing || ![self shownViews].count; }

- (NSArray<SGAmbientSceneView *> *)shownViews {
    NSMutableArray *views = [NSMutableArray array];
    for (SGAmbientSceneView *view in _views.allObjects) {
        if (view.window && !view.hidden && view.alpha > 0.01) [views addObject:view];
    }
    return views;
}

- (void)addView:(SGAmbientSceneView *)view {
    if (!view) return;
    [_views addObject:view];
    UIColor *top = nil, *bottom = nil;
    [self fallbackColors:&top bottom:&bottom];
    [view setFallbackTop:top bottom:bottom];
    [view frameLanded];
}

- (void)logState:(NSString *)state {
    if (!state.length || [state isEqualToString:_stateLogged]) return;
    _stateLogged = [state copy];
    SGLog(@"Ambient scene: %@", state);
}

- (void)viewLaidOut:(SGAmbientSceneView *)view {
    if (_playing) [self start];
    else [self drawStill];
}

- (void)update {
    if (!_sim) return;
    double now = CACurrentMediaTime();
    double delta = MIN(0.1, MAX(0, now - _lastTick));
    _lastTick = now;
    _sim->time += (float)delta;
    [self render];
}

- (void)tick:(CADisplayLink *)link { [self update]; }

- (void)warm {
    if (_warmed) return;
    _warmed = YES;
    [_renderer prepareNow];
}

- (void)drawStill {
    if (_drawnStill || _stillQueued) return;
    _stillQueued = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        self->_stillQueued = NO;
        self->_sim->time = 0;
        [self render];
        self->_drawnStill = YES;
    });
}

- (float)sceneAspect {
    SGAmbientSceneView *view = [self shownViews].firstObject;
    if (!view || view.bounds.size.height <= 0) return 1;
    return (float)(view.bounds.size.width / view.bounds.size.height);
}

- (CGRect)cropFor:(CGRect)bounds {
    CGFloat aspect = bounds.size.width / MAX(1, bounds.size.height);
    CGFloat want = 16.0 / 9.0;
    if (aspect < want) {
        CGFloat height = bounds.size.width / want;
        return CGRectMake(0, (bounds.size.height - height) / 2, bounds.size.width, height);
    }
    CGFloat width = bounds.size.height * want;
    return CGRectMake((bounds.size.width - width) / 2, 0, width, bounds.size.height);
}

- (BOOL)render {
    NSArray<SGAmbientSceneView *> *views = [self shownViews];
    if (!views.count) return NO;
    if (![_renderer prepareNow]) {
        for (SGAmbientSceneView *view in views) [view showFallback];
        [self logState:_renderer.skipped ?: @"nothing draws"];
        return NO;
    }
    double began = CACurrentMediaTime();
    CGSize drawnSize = CGSizeZero;
    for (SGAmbientSceneView *view in views) {
        CAMetalLayer *layer = [view metalLayer];
        CGSize size = view.bounds.size;
        if (size.width < 1 || size.height < 1) continue;
        CGFloat scale = view.window.screen.scale ?: UIScreen.mainScreen.scale;
        layer.drawableSize = CGSizeMake(size.width * scale, size.height * scale);
        id<CAMetalDrawable> drawable = [layer nextDrawable];
        if (!drawable) continue;
        if (dispatch_semaphore_wait(_slots, DISPATCH_TIME_NOW)) break;
        id<MTLCommandBuffer> command = [_queue commandBuffer];
        _sim->aspect = (float)(size.width / size.height);
        BOOL drawn = [_renderer encodeScene:_sim view:view grade:1 into:command buffer:drawable.texture];
        [command addCompletedHandler:^(id<MTLCommandBuffer> buffer) {
            dispatch_semaphore_signal(self->_slots);
        }];
        [command presentDrawable:drawable];
        [command commit];
        if (drawn) drawnSize = size;
    }
    [self drew:CACurrentMediaTime() - began size:drawnSize error:nil];
    return YES;
}

- (id<MTLTexture>)proxySized:(CGSize)size {
    if (_proxy && CGSizeEqualToSize(CGSizeMake(_proxy.width, _proxy.height), size)) return _proxy;
    _proxy = [_renderer texture:0 width:(unsigned long long)size.width height:(unsigned long long)size.height mips:NO];
    return _proxy;
}

- (void)drew:(double)seconds size:(CGSize)size error:(NSError *)error {
    _gpuTime += seconds;
    _gpuFrames++;
    if (error) {
        _failed = YES;
        [self logState:error.localizedDescription];
        return;
    }
    if (_gpuFrames - _loggedFrames >= 300) {
        SGLog(@"Ambient scene: %.1f ms a frame over %llu frames", 1000 * _gpuTime / MAX(1, (_gpuFrames - _loggedFrames)), _gpuFrames - _loggedFrames);
        _loggedFrames = _gpuFrames;
        _gpuTime = 0;
    }
}

- (UIImage *)snapshotOfSize:(CGSize)size {
    if (size.width < 1 || size.height < 1) return nil;
    UIColor *top = nil, *bottom = nil;
    [self fallbackColors:&top bottom:&bottom];
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGContextRef cg = context.CGContext;
        CGFloat locations[] = {0, 1};
        CFArrayRef colors = (__bridge CFArrayRef)@[(id)top.CGColor, (id)bottom.CGColor];
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGGradientRef gradient = CGGradientCreateWithColors(space, colors, locations);
        CGContextDrawLinearGradient(cg, gradient, CGPointZero, CGPointMake(0, size.height), 0);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);
    }];
}

- (void)dealloc {
    [_link invalidate];
    if (_sim) free(_sim);
}

@end
