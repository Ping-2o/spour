#import "VisualizerView.h"
#import "Visualizer.h"
#import "ShaderImages.h"
#import "ShaderTouches.h"
#import "Shared/Shader/SGShaderCatalog.h"
#import "Core/SGCore.h"
#import "Shared/Player/PlayerState.h"

// The tilt talks to CoreMotion by name (NSClassFromString), so nothing here is a link-time
// dependency: spour's Makefile does not link CoreMotion. The header only teaches the compiler the
// selectors. UIKit already imports CoreMotion on newer SDKs, so the real header is used where it is
// there and the few declarations are kept for an SDK without it.
#if __has_include(<CoreMotion/CoreMotion.h>)
#import <CoreMotion/CoreMotion.h>
#else
@interface CMAttitude : NSObject
@property (nonatomic, readonly) double roll, pitch, yaw;
@end
@interface CMDeviceMotion : NSObject
@property (nonatomic, readonly) CMAttitude *attitude;
@property (nonatomic, readonly) CMRotationRate rotationRate;
@end
@interface CMMotionManager : NSObject
@property (nonatomic, readonly, getter=isDeviceMotionAvailable) BOOL deviceMotionAvailable;
@property (nonatomic, readonly) CMDeviceMotion *deviceMotion;
- (void)startDeviceMotionUpdates;
- (void)stopDeviceMotionUpdates;
@end
#endif

// The default shader. Chroma ships its shader sources as files, so this is the mod's documented
// stand-in with the same shape: one full-screen triangle, the Frame struct above, and the cover art
// sampled in a rounded panel over a flowing accent field.
static NSString *const kSGVisualizerShader =
    @"#include <metal_stdlib>\n"
     "using namespace metal;\n"
     "struct Frame {\n"
     "    float2 size; float time; float deltaTime; uint frameIndex;\n"
     "    float level; float bass; float mid; float treble; float beat; float energy;\n"
     "    float position; float duration; float progress;\n"
     "    float4 accent; float4 color0; float4 color1; float4 color2;\n"
     "    float coverReady; float coverAspect;\n"
     "    float lyricsReady; float lyricIndex; float lyricCount;\n"
     "    float touchCount; float touchDown; float sinceTouch; float pinch;\n"
     "    float discReady; float logoReady; float photoReady; float imageReady;\n"
     "    float2 tilt; float headroom;\n"
     "};\n"
     "struct Varyings { float4 position [[position]]; float2 uv; };\n"
     "vertex Varyings visualizerVertex(uint vid [[vertex_id]]) {\n"
     "    float2 corners[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };\n"
     "    Varyings out;\n"
     "    out.position = float4(corners[vid], 0.0, 1.0);\n"
     "    out.uv = corners[vid] * 0.5 + 0.5;\n"
     "    return out;\n"
     "}\n"
     "static float band(float2 q, float t) {\n"
     "    float n = sin(q.x * 3.0 + t * 0.7 + sin(q.y * 4.0 - t * 0.5)) * 0.5;\n"
     "    n += sin(q.y * 5.0 - t * 0.9 + sin(q.x * 6.0 + t * 0.4)) * 0.3;\n"
     "    n += sin(length(q) * 8.0 - t * 1.4) * 0.2;\n"
     "    return n;\n"
     "}\n"
     "fragment float4 visualizerFragment(Varyings in [[stage_in]],\n"
     "                                  constant Frame &u [[buffer(0)]],\n"
     "                                  texture2d<float> cover [[texture(0)]]) {\n"
     "    constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
     "    float aspect = u.size.x / max(u.size.y, 1.0);\n"
     "    float2 q = float2((in.uv.x - 0.5) * aspect, in.uv.y - 0.5);\n"
     "    q += u.tilt * 0.12;\n"
     "    float t = u.time;\n"
     "    float n = band(q, t) * (0.55 + u.level * 0.6) + band(q * 1.7 + 3.0, t * 1.3) * 0.25;\n"
     "    float glow = exp(-length(q) * 2.2) * (0.5 + u.level);\n"
     "    float3 base = mix(u.color0.rgb, u.accent.rgb, 0.5);\n"
     "    float3 col = base * (0.35 + 0.3 * n) + u.accent.rgb * glow * 0.8;\n"
     "    float ring = smoothstep(0.02, 0.0, abs(length(q) - (0.18 + u.beat * 0.12)));\n"
     "    col += u.color1.rgb * ring * (0.2 + u.beat * 0.6);\n"
     "    if (u.coverReady > 0.5 && u.coverAspect > 0.0) {\n"
     "        float side = 0.42;\n"
     "        float2 panel = float2(side, side / max(u.coverAspect, 0.001));\n"
     "        if (panel.y > side) panel = float2(side * u.coverAspect, side);\n"
     "        float2 d = abs(in.uv - 0.5) - panel;\n"
     "        float dist = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);\n"
     "        float mask = 1.0 - smoothstep(-0.004, 0.004, dist);\n"
     "        if (mask > 0.0) {\n"
     "            float2 uv = (in.uv - 0.5 + panel) / (2.0 * panel);\n"
     "            float4 art = cover.sample(s, uv);\n"
     "            float shade = 0.85 + 0.15 * u.level;\n"
     "            col = mix(col, art.rgb * shade, mask);\n"
     "        }\n"
     "    }\n"
     "    float vignette = 1.0 - smoothstep(0.55, 1.15, length(q));\n"
     "    col *= mix(0.55, 1.0, vignette);\n"
     "    return float4(col, 1.0);\n"
     "}\n";

NSString *SGVisualizerDefaultShaderSource(void) {
    return kSGVisualizerShader;
}

// Chroma's ChromaFrame, field for field: it is buffer 0 of every Chroma shader, whose source
// declares the struct itself, so this side has to match its layout exactly, padding included. The
// nested key (three float4) and paramSlots (four float4) carry the bar's pieces and a shader's
// parameters; the two looks have no values for them yet and leave them zero.
typedef struct {
    simd_float2 resolution;
    simd_float2 focus;
    float focusRadius;
    float time;
    float deltaTime;
    uint32_t frameIndex;
    float motion;
    float level, bass, mid, treble, beat, beatCount, bpm, energy, brightness;
    float position, duration, progress, playing, sinceTrackChange, trackSeed;
    simd_float2 tilt;
    float clipReady, textReady;
    simd_float4 textAspect;
    simd_float4 color0, color1, color2, accent;
    simd_float4 key[3];
    simd_float4 paramSlots[4];
} SGChromaFrame;

_Static_assert(sizeof(SGChromaFrame) == 304, "SGChromaFrame must match Chroma's ChromaFrame");

@implementation SGVisualizerSurfaceView
+ (Class)layerClass { return CAMetalLayer.class; }
@end

@implementation SGVisualizerTicker
- (void)tick:(CADisplayLink *)link {
    id view = self.view;
    if ([view respondsToSelector:@selector(step:)]) [view step:link];
}
@end

@implementation SGVisualizerTilt {
    id _motion;
    CGPoint _rest, _tilt, _gyro;
    BOOL _rested;
}

- (void)start {
    if (_motion) return;
    Class manager = NSClassFromString(@"CMMotionManager");
    _motion = manager ? [[manager alloc] init] : nil;
    if (!_motion || ![((CMMotionManager *)_motion) isDeviceMotionAvailable]) { _motion = nil; return; }
    [(CMMotionManager *)_motion startDeviceMotionUpdates];
}

- (void)stop {
    if (!_motion) return;
    [(CMMotionManager *)_motion stopDeviceMotionUpdates];
    _motion = nil;
    _rested = NO;
}

- (SGVisualizerTiltValue)stepBy:(double)dt orientation:(NSInteger)orientation {
    SGVisualizerTiltValue value = { _tilt, _gyro };
    CMDeviceMotion *motion = [(CMMotionManager *)_motion deviceMotion];
    CMAttitude *attitude = motion.attitude;
    if (!attitude) return value;
    CGPoint raw = CGPointMake(attitude.roll, attitude.pitch);
    switch (orientation) {
        case UIInterfaceOrientationLandscapeLeft: raw = CGPointMake(-raw.y, raw.x); break;
        case UIInterfaceOrientationLandscapeRight: raw = CGPointMake(raw.y, -raw.x); break;
        case UIInterfaceOrientationPortraitUpsideDown: raw = CGPointMake(-raw.x, -raw.y); break;
        default: break;
    }
    if (!_rested) {
        // The first second is the phone's rest pose, so it leans from where it is held.
        _rest = CGPointMake(_rest.x + (raw.x - _rest.x) * 0.1, _rest.y + (raw.y - _rest.y) * 0.1);
        if (dt > 0) _rested = YES;
    }
    CGPoint target = CGPointMake(raw.x - _rest.x, raw.y - _rest.y);
    CGFloat ease = 1 - exp(-dt * 8);
    _tilt = CGPointMake(_tilt.x + (target.x - _tilt.x) * ease, _tilt.y + (target.y - _tilt.y) * ease);
    CMRotationRate rate = motion.rotationRate;
    _gyro = CGPointMake(rate.x, rate.y);
    value.tilt = _tilt;
    value.gyro = _gyro;
    return value;
}

- (SGVisualizerTiltValue)gyroBy:(double)dt orientation:(NSInteger)orientation {
    SGVisualizerTiltValue value = [self stepBy:dt orientation:orientation];
    value.tilt = _gyro;
    return value;
}
@end

@interface SGVisualizerContextWatcher () <SGPlayerStateObserver>
@end

@implementation SGVisualizerContextWatcher
- (instancetype)init {
    if (!(self = [super init])) return nil;
    SGAddPlayerStateObserver(self);
    SPTPlayerState *state = SGPlayerState();
    if (state) _context = SGURIString(state.contextURI);
    return self;
}
- (void)playerStateDidChange:(SPTPlayerState *)state { _context = SGURIString(state.contextURI); }
@end

@implementation SGVisualizerView {
    SGVisualizerSurfaceView *_surface;
    id<MTLDevice> _device;
    id<MTLCommandQueue> _queue;
    id<MTLRenderPipelineState> _pipeline;
    id<MTLBuffer> _uniforms;
    id<MTLTexture> _coverTexture, _emptyTexture;
    id<MTLTexture> _soundTexture;
    SGVisualizerTicker *_ticker;
    SGVisualizerTilt *_tilt;
    SGShaderTouches *_touches;
    CADisplayLink *_link;
    SGVisualizerFrame _frame;
    SGVisualizerSound _sound;
    double _start, _lastTick, _demoClock, _demoDuration;
    NSUInteger _frameIndex;
    BOOL _onScreen, _appActive, _readyTold, _dirty, _hasSound;
    BOOL _chroma;
    NSString *_shader;
    UIColor *_accent;
    UIImage *_cover;
    NSString *_context, *_demoTitle, *_demoArtist, *_demoAlbum;
    NSArray *_barSurfaces;
    void (^_barFill)(void);
    void (^_layout)(void);
    void (^_touched)(void);
    void (^_becameReady)(void);
    double _frameRateCap;
    BOOL _demo;
    BOOL _running, _holding;
    CGPoint _focus;
    double _focusRadius;
    NSURL *_clip;
    BOOL _lyricsCovered;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _device = MTLCreateSystemDefaultDevice();
    _queue = [_device newCommandQueue];
    _surface = [[SGVisualizerSurfaceView alloc] initWithFrame:self.bounds];
    _surface.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _surface.userInteractionEnabled = NO;
    [self addSubview:_surface];
    _ticker = [SGVisualizerTicker new];
    _ticker.view = self;
    _tilt = [SGVisualizerTilt new];
    _touches = [[SGShaderTouches alloc] initWithView:self];
    _accent = UIColor.whiteColor;
    _sound.accent = (simd_float4){1, 1, 1, 1};
    _sound.level = 0.4f;
    _start = CACurrentMediaTime();
    _lastTick = _start;
    _uniforms = [_device newBufferWithLength:MAX(SGShaderFullFrameBlockLength,
        MAX(SGShaderLyricsFrameBlockLength, MAX(sizeof(SGVisualizerFrame), sizeof(SGChromaFrame))))
        options:MTLResourceStorageModeShared];
    // The bar and lyrics scene shaders read past the 304-byte background frame; the tail stays zero.
    memset(_uniforms.contents, 0, SGShaderFullFrameBlockLength);
    _frame.size = (simd_float2){frame.size.width, frame.size.height};
    _frame.accent = (simd_float4){1, 1, 1, 1};
    _frame.color0 = (simd_float4){0.08f, 0.09f, 0.12f, 1};
    _frame.color1 = (simd_float4){1, 1, 1, 1};
    _frame.color2 = (simd_float4){0.4f, 0.4f, 0.5f, 1};
    _frame.headroom = 1;
    [self makeEmptyTexture];
    [self loadShader];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(paramsChanged:)
                                                 name:SGVisualizerParamsDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(shaderChanged:)
                                                 name:SGVisualizerShaderDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appActive)
                                                 name:UIApplicationDidBecomeActiveNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appInactive)
                                                 name:UIApplicationDidEnterBackgroundNotification object:nil];
    _appActive = UIApplication.sharedApplication.applicationState != UIApplicationStateBackground;
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_link invalidate];
    [_tilt stop];
}

- (void)makeEmptyTexture {
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
        width:1 height:1 mipmapped:NO];
    descriptor.usage = MTLTextureUsageShaderRead;
    _emptyTexture = [_device newTextureWithDescriptor:descriptor];
    uint8_t pixel[4] = {0, 0, 0, 255};
    [_emptyTexture replaceRegion:MTLRegionMake2D(0, 0, 1, 1) mipmapLevel:0 withBytes:pixel bytesPerRow:4];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _surface.frame = self.bounds;
    CAMetalLayer *layer = (CAMetalLayer *)_surface.layer;
    layer.device = _device;
    layer.opaque = YES;
    CGSize size = self.bounds.size;
    CGFloat scale = self.window.screen.nativeScale ?: UIScreen.mainScreen.nativeScale;
    layer.drawableSize = CGSizeMake(MAX(1, size.width * scale), MAX(1, size.height * scale));
    layer.framebufferOnly = YES;
    [self fillLayout:0];
    if (_layout) _layout();
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    _onScreen = self.window != nil;
    if (_onScreen) [_tilt start];
    else { [_tilt stop]; [_link invalidate]; _link = nil; }
    [self updateLink];
}

- (void)updateLink {
    BOOL should = _onScreen && _appActive && self.running && !self.holding && !self.wantsClip && (_demo || SGVisualizerOn());
    if (should && !_link) {
        _link = [CADisplayLink displayLinkWithTarget:_ticker selector:@selector(tick:)];
        [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
        [self applyFrameRateCap];
        _lastTick = CACurrentMediaTime();
    } else if (!should && _link) {
        [_link invalidate];
        _link = nil;
    }
}

- (void)applyFrameRateCap {
    if (_frameRateCap <= 0) return;
    if ([_link respondsToSelector:@selector(setPreferredFrameRateRange:)]) {
        _link.preferredFrameRateRange = CAFrameRateRangeMake(10, (float)_frameRateCap, (float)_frameRateCap);
    } else {
        _link.preferredFramesPerSecond = (NSInteger)_frameRateCap;
    }
}

- (void)appActive { _appActive = YES; [self updateLink]; }
- (void)appInactive { _appActive = NO; [self updateLink]; }

- (BOOL)running { return _running; }
- (void)setRunning:(BOOL)running { _running = running; [self updateLink]; }
- (BOOL)holding { return _holding; }
- (void)setHolding:(BOOL)holding { _holding = holding; [self updateLink]; }
- (BOOL)holds { return _holding; }
- (BOOL)ready { return _pipeline != nil; }

- (void)setFrameRateCap:(double)cap { _frameRateCap = cap; [self applyFrameRateCap]; }
- (double)frameRateCap { return _frameRateCap; }

- (void (^)(void))becameReady { return _becameReady; }
- (void)setBecameReady:(void (^)(void))block { _becameReady = [block copy]; }

- (void)setCover:(UIImage *)cover {
    _cover = cover;
    _coverTexture = cover ? SGShaderTextureFromImage(_device, cover, NO) : nil;
    _frame.coverReady = _coverTexture ? 1 : 0;
    _frame.coverAspect = cover && cover.size.height > 0 ? (float)(cover.size.width / cover.size.height) : 0;
}

- (UIImage *)cover { return _cover; }

- (void)setAccent:(UIColor *)accent {
    _accent = accent ?: UIColor.whiteColor;
    CGFloat red = 1, green = 1, blue = 1, alpha = 1;
    [_accent getRed:&red green:&green blue:&blue alpha:&alpha];
    _frame.accent = (simd_float4){(float)red, (float)green, (float)blue, (float)alpha};
    _sound.accent = _frame.accent;
}

- (UIColor *)accent { return _accent; }

- (void)setClip:(NSURL *)clip { _clip = [clip copy]; [self updateLink]; }
- (NSURL *)clip { return _clip; }
- (BOOL)wantsClip { return _clip != nil; }

- (void)setContext:(NSString *)context { _context = [context copy]; }
- (NSString *)context { return _context; }

- (void)setLayout:(void (^)(void))layout { _layout = [layout copy]; }
- (void (^)(void))layout { return _layout; }

- (void)setTouched:(void (^)(void))touched { _touched = [touched copy]; }
- (void (^)(void))touched { return _touched; }

- (void)setBarSurfaces:(NSArray *)surfaces { _barSurfaces = surfaces; }
- (NSArray *)barSurfaces { return _barSurfaces; }
- (void)setBarFill:(void (^)(void))fill { _barFill = fill; }
- (void (^)(void))barFill { return _barFill; }

- (void)setFocus:(CGPoint)focus { _focus = focus; }
- (CGPoint)focus { return _focus; }
- (void)setFocusRadius:(double)radius { _focusRadius = radius; }
- (double)focusRadius { return _focusRadius; }

- (void)setLyricsCovered:(BOOL)covered { _lyricsCovered = covered; }
- (BOOL)lyricsCovered { return _lyricsCovered; }

- (void)setDemo:(BOOL)demo { _demo = demo; }
- (BOOL)demo { return _demo; }

- (void)setDemoTitle:(NSString *)title artist:(NSString *)artist album:(NSString *)album duration:(double)duration {
    _demoTitle = [title copy];
    _demoArtist = [artist copy];
    _demoAlbum = [album copy];
    _demoDuration = duration;
    _demo = YES;
}

- (NSString *)shaderToShow {
    NSString *identifier = SGVisualizerShaderID();
    return identifier.length ? identifier : @"default";
}

- (void)setShader:(NSString *)shader {
    _shader = [shader copy];
    [self loadShader];
}

- (NSString *)shader { return _shader ?: [self shaderToShow]; }

- (void)loadShader {
    if (!_device) return;
    // A shader can arrive three ways: a source the store keeps in the settings, a name from the
    // Chroma catalog the tweak carries, or the mod's own default. The catalog's shaders keep
    // Chroma's entry points and ChromaFrame; the others take the mod's visualizerFrame.
    NSString *identifier = _shader ?: SGVisualizerShaderID();
    NSString *stored = SGVisualizerShaderSource();
    BOOL isSource = identifier.length && ([identifier rangeOfString:@"\n"].location != NSNotFound ||
        [identifier rangeOfString:@"#include"].location != NSNotFound);
    BOOL named = identifier.length && ![identifier isEqualToString:@"default"] && !isSource;
    // Nothing picked and no source kept in the settings: draw Chroma's spectrum scene. A stored
    // source still wins, and the mod's own source is the last fallback when the catalog is absent.
    if (!isSource && !named && !stored.length) { identifier = @"Bars"; named = YES; }
    SGShaderCatalog *catalog = SGShaderCatalog.sharedCatalog;
    NSString *source = isSource ? identifier : nil;
    if (named) {
        // A name that is gone (or no longer a shader) falls back to Bars, logging why.
        SGShaderEntry *entry = [catalog entryNamed:identifier kind:nil fallback:@"Bars"];
        identifier = entry.name;
        source = entry.source;
    }
    id<MTLLibrary> library = nil;
    BOOL fromCatalog = NO;
    if (named && source) {
        library = [catalog libraryNamed:identifier];
        fromCatalog = library != nil;
    }
    if (!library) {
        if (!source.length) source = stored;
        if (!source.length) source = SGVisualizerDefaultShaderSource();
        NSError *error = nil;
        library = [_device newLibraryWithSource:source options:nil error:&error];
        if (!library) SGLog(@"visualizer: the shader did not compile (%@)", error.localizedDescription);
    }
    NSError *error = nil;
    id<MTLFunction> vertex = [library newFunctionWithName:@"visualizerVertex"];
    id<MTLFunction> fragment = [library newFunctionWithName:@"visualizerFragment"];
    _chroma = NO;
    if (!vertex || !fragment) {
        vertex = [library newFunctionWithName:@"chromaVertex"];
        fragment = [library newFunctionWithName:@"chromaFragment"];
        _chroma = vertex != nil && fragment != nil;
    }
    if (!vertex || !fragment) {
        SGLog(@"visualizer: the shader has no visualizerVertex/visualizerFragment or chromaVertex/chromaFragment");
        _pipeline = nil;
        return;
    }
    if (fromCatalog && _chroma) {
        _pipeline = [catalog pipelineNamed:identifier vertex:@"chromaVertex" fragment:@"chromaFragment"
                               pixelFormat:MTLPixelFormatBGRA8Unorm];
        if (!_pipeline) SGLog(@"visualizer: %@ did not build (%@)", identifier, catalog.lastError);
    } else {
        MTLRenderPipelineDescriptor *descriptor = [MTLRenderPipelineDescriptor new];
        descriptor.vertexFunction = vertex;
        descriptor.fragmentFunction = fragment;
        descriptor.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
        _pipeline = [_device newRenderPipelineStateWithDescriptor:descriptor error:&error];
        if (!_pipeline) SGLog(@"visualizer: the shader did not build (%@)", error.localizedDescription);
    }
    if (_chroma && !_soundTexture) [self makeSoundTexture];
    _dirty = YES;
}

// The sound texture a Chroma shader reads: 256 columns, row 0 the spectrum and row 1 the waveform.
// The player's analyzer gives four bands, so the spectrum is those bands shaped across the row and
// the waveform one moving sine at the level; it moves with the music, not a recording of it.
- (void)makeSoundTexture {
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Float
        width:256 height:2 mipmapped:NO];
    descriptor.usage = MTLTextureUsageShaderRead;
    descriptor.storageMode = MTLStorageModeShared;
    _soundTexture = [_device newTextureWithDescriptor:descriptor];
}

- (void)updateSoundTexture {
    if (!_soundTexture) return;
    float rows[2][256];
    for (int index = 0; index < 256; index++) {
        float x = index / 255.0f;
        float band = x < 0.33f ? _sound.low : (x < 0.66f ? _sound.mid : _sound.high);
        float shape = expf(-x * 2.2f);
        rows[0][index] = MIN(1.0f, MAX(0.0f, band * (0.35f + shape)));
        rows[1][index] = 0.5f + 0.5f * sinf(x * 18.85f + _frame.time * 4.0f) * _sound.level;
    }
    [_soundTexture replaceRegion:MTLRegionMake2D(0, 0, 256, 2) mipmapLevel:0
                       withBytes:rows bytesPerRow:256 * sizeof(float)];
}

// The mod's frame as Chroma's: the fields both have are carried over, and the ones only Chroma
// fills (its bar parameters, text and clip state, BPM) take a quiet default.
- (SGChromaFrame)chromaFrame {
    SGChromaFrame frame = {0};
    frame.resolution = _frame.size;
    CGPoint focus = (_focus.x != 0 || _focus.y != 0) ? _focus : CGPointMake(0.5, 0.5);
    frame.focus = (simd_float2){(float)focus.x, (float)focus.y};
    frame.focusRadius = _focusRadius > 0 ? (float)_focusRadius : 0.35f;
    frame.time = _frame.time;
    frame.deltaTime = _frame.deltaTime;
    frame.frameIndex = _frame.frameIndex;
    frame.level = _frame.level;
    frame.bass = _frame.bass;
    frame.mid = _frame.mid;
    frame.treble = _frame.treble;
    frame.beat = _frame.beat;
    frame.bpm = 120;
    frame.energy = _frame.energy;
    frame.brightness = 1;
    frame.position = _frame.position;
    frame.duration = _frame.duration;
    frame.progress = _frame.progress;
    frame.playing = 1;
    frame.tilt = _frame.tilt;
    frame.color0 = _frame.color0;
    frame.color1 = _frame.color1;
    frame.color2 = _frame.color2;
    frame.accent = _frame.accent;
    return frame;
}

// Chroma's texture slots: 0 the cover, 3 the sound, 6 the previous frame's state. The rest (clip,
// text, previous) are not there yet, so an empty texture is bound rather than nothing.
- (void)bindChromaTextures:(id<MTLRenderCommandEncoder>)encoder {
    for (NSUInteger index = 0; index <= 6; index++) {
        id<MTLTexture> texture = index == 0 ? (_coverTexture ?: _emptyTexture)
            : index == 3 ? (_soundTexture ?: _emptyTexture) : _emptyTexture;
        [encoder setFragmentTexture:texture atIndex:index];
    }
}

- (void)debugReload { [self loadShader]; }

- (void)paramsChanged:(NSNotification *)notification {
    id value = notification.object;
    if (value && [value isKindOfClass:NSDictionary.class]) {
        // A parameter changed: the shader may want different values, so it is rebuilt from the source
        // the store keeps. The default shader reads none yet; the hook is here for the store's.
    }
    _dirty = YES;
}

// The selected shader itself changed: its source or entry points may be different, so the library
// and pipeline are built again, not just the uniforms refreshed.
- (void)shaderChanged:(NSNotification *)notification {
    [self loadShader];
    _dirty = YES;
}

- (void)setSound:(const SGVisualizerSound *)sound {
    if (!sound) return;
    _sound = *sound;
    _hasSound = YES;
}

- (void)fillLayout:(double)dt {
    _frame.size = (simd_float2){(float)self.bounds.size.width, (float)self.bounds.size.height};
    _frame.deltaTime = (float)dt;
    _frame.frameIndex = (unsigned int)_frameIndex;
}

- (void)updateInputs {
    SPTPlayerState *state = SGPlayerState();
    double position = 0, duration = 0;
    if (_demo) {
        _demoClock += _frame.deltaTime;
        if (_demoDuration > 0 && _demoClock > _demoDuration) _demoClock = 0;
        position = _demoClock;
        duration = _demoDuration;
    } else if (state) {
        position = state.position;
        duration = state.duration;
    }
    _frame.position = (float)position;
    _frame.duration = (float)duration;
    _frame.progress = duration > 0 ? (float)(position / duration) : 0;

    double now = CACurrentMediaTime() - _start;
    _frame.time = (float)now;
    // Without the audio analyzer attached the level breathes gently, so the shader still moves; the
    // player feeds the real one through setSound: when it is available.
    if (!_hasSound) {
        _sound.level = 0.35f + 0.2f * (float)(sin(now * 1.3) * 0.5 + 0.5);
        _sound.low = 0.4f + 0.2f * (float)sin(now * 1.7);
        _sound.mid = 0.4f + 0.2f * (float)sin(now * 2.3 + 1);
        _sound.high = 0.4f + 0.2f * (float)sin(now * 3.1 + 2);
    }
    _frame.level = _sound.level;
    _frame.bass = _sound.low;
    _frame.mid = _sound.mid;
    _frame.treble = _sound.high;
    _frame.energy = _sound.level;
    _frame.beat = MAX(0, 1 - (float)fmod(now, 1.0) * 2);
    SGVisualizerTiltValue tilt = [_tilt stepBy:_frame.deltaTime orientation:(NSInteger)self.window.windowScene.interfaceOrientation];
    _frame.tilt = (simd_float2){(float)tilt.tilt.x, (float)tilt.tilt.y};
    _frame.touchCount = 0;
    _frame.touchDown = 0;
    _frame.sinceTouch = 0;
    _frame.pinch = 1;
    if (_chroma) [self updateSoundTexture];
}

- (void)step:(CADisplayLink *)link {
    double now = link ? link.timestamp : CACurrentMediaTime();
    double dt = _lastTick > 0 ? MIN(now - _lastTick, 1.0 / 15.0) : 0;
    _lastTick = now;
    [self fillLayout:dt];
    [self updateInputs];
    [self render];
    _frameIndex++;
}

- (BOOL)render {
    CAMetalLayer *layer = (CAMetalLayer *)_surface.layer;
    if (!_pipeline || !_uniforms || !layer) return NO;
    id<CAMetalDrawable> drawable = layer.nextDrawable;
    if (!drawable) return NO;
    if (_chroma) {
        SGChromaFrame frame = [self chromaFrame];
        memcpy(_uniforms.contents, &frame, sizeof(frame));
    } else {
        memcpy(_uniforms.contents, &_frame, sizeof(_frame));
    }
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = drawable.texture;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
    id<MTLCommandBuffer> buffer = [_queue commandBuffer];
    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:_pipeline];
    [encoder setFragmentBuffer:_uniforms offset:0 atIndex:0];
    if (_chroma) [self bindChromaTextures:encoder];
    else [encoder setFragmentTexture:_coverTexture ?: _emptyTexture atIndex:0];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];
    [buffer presentDrawable:drawable];
    __weak typeof(self) weak = self;
    [buffer addCompletedHandler:^(id<MTLCommandBuffer> finished) {
        SGVisualizerView *strong = weak;
        if (!strong || !strong->_pipeline) return;
        if (finished.status == MTLCommandBufferStatusError) SGLog(@"visualizer: %@", finished.error.localizedDescription);
        if (!strong->_readyTold) {
            strong->_readyTold = YES;
            if (strong->_becameReady) strong->_becameReady();
        }
    }];
    [buffer commit];
    _dirty = NO;
    return YES;
}

- (NSArray<UIView *> *)drawnLayers { return _surface ? @[_surface] : @[]; }

- (UIImage *)snapshot {
    if (!_pipeline || !_device || !_queue) return nil;
    CGFloat scale = self.window.screen.nativeScale ?: UIScreen.mainScreen.nativeScale;
    NSUInteger width = (NSUInteger)MAX(1, self.bounds.size.width * scale);
    NSUInteger height = (NSUInteger)MAX(1, self.bounds.size.height * scale);
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
        width:width height:height mipmapped:NO];
    descriptor.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
    descriptor.storageMode = MTLStorageModeShared;
    id<MTLTexture> target = [_device newTextureWithDescriptor:descriptor];
    if (!target) return nil;
    SGVisualizerFrame frame = _frame;
    frame.size = (simd_float2){(float)width, (float)height};
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = target;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
    id<MTLCommandBuffer> buffer = [_queue commandBuffer];
    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:_pipeline];
    if (_chroma) {
        SGChromaFrame chroma = [self chromaFrame];
        chroma.resolution = (simd_float2){(float)width, (float)height};
        uint8_t block[SGShaderFullFrameBlockLength];
        memset(block, 0, sizeof(block));
        memcpy(block, &chroma, sizeof(chroma));
        [encoder setFragmentBytes:block length:sizeof(block) atIndex:0];
        [self bindChromaTextures:encoder];
    } else {
        [encoder setFragmentBytes:&frame length:sizeof(frame) atIndex:0];
        [encoder setFragmentTexture:_coverTexture ?: _emptyTexture atIndex:0];
    }
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];
    [buffer commit];
    [buffer waitUntilCompleted];

    NSUInteger bytesPerRow = width * 4;
    NSMutableData *pixels = [NSMutableData dataWithLength:bytesPerRow * height];
    [target getBytes:pixels.mutableBytes bytesPerRow:bytesPerRow
         fromRegion:MTLRegionMake2D(0, 0, width, height) mipmapLevel:0];
    // The target is BGRA, an image is RGBA: swap the red and blue of every pixel.
    uint8_t *bytes = pixels.mutableBytes;
    for (NSUInteger index = 0; index < bytesPerRow * height; index += 4) {
        uint8_t blue = bytes[index];
        bytes[index] = bytes[index + 2];
        bytes[index + 2] = blue;
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)pixels);
    CGImageRef image = CGImageCreate(width, height, 8, 32, bytesPerRow, space,
        kCGBitmapByteOrderDefault | kCGImageAlphaPremultipliedLast, provider, NULL, false, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(space);
    if (!image) return nil;
    UIImage *result = [UIImage imageWithCGImage:image scale:scale orientation:UIImageOrientationUp];
    CGImageRelease(image);
    return result;
}

- (NSString *)debugReport {
    return [NSString stringWithFormat:@"shader %@ · %@ · %@ · %.0f fps · cover %@ · sounds %@",
            self.shader, _chroma ? @"chroma" : @"spour", _pipeline ? @"drawing" : @"no pipeline",
            _link ? (double)_link.preferredFramesPerSecond : 0,
            _coverTexture ? @"yes" : @"no", _hasSound ? @"fed" : @"default"];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    for (UITouch *touch in touches) [_touches injectID:(uint64_t)(uintptr_t)touch point:[touch locationInView:self] phase:0];
    if (_touched) _touched();
}
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    for (UITouch *touch in touches) [_touches injectID:(uint64_t)(uintptr_t)touch point:[touch locationInView:self] phase:1];
    if (_touched) _touched();
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    for (UITouch *touch in touches) [_touches injectID:(uint64_t)(uintptr_t)touch point:[touch locationInView:self] phase:2];
    if (_touched) _touched();
}
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    for (UITouch *touch in touches) [_touches injectID:(uint64_t)(uintptr_t)touch point:[touch locationInView:self] phase:3];
    if (_touched) _touched();
}
@end
