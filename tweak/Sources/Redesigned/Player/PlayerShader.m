#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#import <simd/simd.h>
#import <stddef.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Shader/SGShaderCatalog.h"
#import "Shared/Visualizer/Visualizer.h"
#import "Player.h"
#import "PlayerCover.h"
#import "PlayerShader.h"

// Totality is the player's scene shader: the only one in the scene group whose source declares the
// chromaStateFragment pass (it keeps the eclipse's eased state between frames in texture 6). This is
// the name the host draws when nothing else is stored.
static NSString *const kDefaultShader = @"Totality";

// ChromaFrame's fixed prefix, field for field: buffer 0 of every Chroma shader, whose source
// declares the struct itself, so this side has to match its layout exactly. It is the same prefix
// the Visualizer's SGChromaFrame carries; each layer keeps its own copy of the contract.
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
} SGRChromaPrefix;

_Static_assert(sizeof(SGRChromaPrefix) == 304, "SGRChromaPrefix must match Chroma's ChromaFrame");

// The rest of ChromaFrame as Totality declares it. Chroma binds one fixed block and a shader reads
// the prefix it declares, so the host binds the whole of this (all zeroed) rather than 304 bytes:
// Totality reads levelSmooth, bassSmooth and headroom, which sit past the prefix. Fields the player
// has no value for stay zero.
typedef struct {
    SGRChromaPrefix chroma;
    float lyricsReady, lyricsTiming, lyricIndex, lyricCount;
    simd_float4 lyricLines[4];
    simd_float4 lyricWords[96];
    simd_float4 safeArea;
    float isTablet, aspectRatio, pixelsPerPoint, landscape;
    simd_float4 paramSlotsMore[4];
    simd_float4 touches[4];
    simd_float4 touchTimes[4];
    simd_float4 tap;
    float touchCount, touchDown, sinceTouch, pinch;
    simd_float4 elementRects[32];
    simd_float4 elementStates[32];
    simd_float2 tiltSmooth;
    float levelSmooth, bassSmooth;
    simd_float4 labelRects[8];
    simd_float4 labelSizes[8];
    float tapCount, downCount, upCount;
    int tapElement;
    float newTaps, newDowns, newUps;
    int downElement;
    simd_int4 touchElements;
    simd_float4 labelChars[2];
    float discReady, discReal, logoReady, logoAspect, logoReal, photoReady, beatPhase, beatConfidence;
    simd_float4 imageReady;
    float imagesReady, headroom, imagesSpareB, imagesSpareC;
} SGRPlayerChromaFrame;

_Static_assert(offsetof(SGRPlayerChromaFrame, levelSmooth) == 3208,
               "levelSmooth must sit where Totality's ChromaFrame declares it");
_Static_assert(offsetof(SGRPlayerChromaFrame, headroom) == 3604,
               "headroom must sit where Totality's ChromaFrame declares it");
_Static_assert(sizeof(SGRPlayerChromaFrame) == 3616, "SGRPlayerChromaFrame must cover Totality's ChromaFrame");

#pragma mark - textures

// The cover as a Chroma texture: BGRA8, drawn into a bitmap context the same way a layer would.
static id<MTLTexture> SGPlayerCoverTexture(id<MTLDevice> device, UIImage *image) {
    CGImageRef source = image.CGImage;
    if (!device || !source) return nil;
    size_t width = CGImageGetWidth(source), height = CGImageGetHeight(source);
    if (!width || !height) return nil;
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
        width:width height:height mipmapped:NO];
    descriptor.usage = MTLTextureUsageShaderRead;
    id<MTLTexture> texture = [device newTextureWithDescriptor:descriptor];
    void *pixels = calloc(width * height, 4);
    if (!texture || !pixels) { free(pixels); return nil; }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, width, height, 8, width * 4, space,
        (CGBitmapInfo)kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(space);
    if (context) {
        CGContextDrawImage(context, CGRectMake(0, 0, width, height), source);
        [texture replaceRegion:MTLRegionMake2D(0, 0, width, height) mipmapLevel:0
                     withBytes:pixels bytesPerRow:width * 4];
        CGContextRelease(context);
    }
    free(pixels);
    return context ? texture : nil;
}

#pragma mark - the host

@implementation SGRPlayerShaderHost {
    id<MTLDevice> _device;
    id<MTLCommandQueue> _queue;
    id<MTLBuffer> _uniforms;
    id<MTLTexture> _cover, _empty, _state[2];
    SGShaderEntry *_entry;
    id<MTLRenderPipelineState> _pipeline, _statePipeline;
    SGRPlayerCoverShader *_coverShader;
    CADisplayLink *_link;
    SGRPlayerShaderTicker *_ticker;
    UIImage *_artwork;
    NSUInteger _stateIndex;
    uint32_t _frameIndex;
    double _start, _last;
    CGSize _textureSize;
    BOOL _failed, _drawing, _coverMode;
}

+ (Class)layerClass { return CAMetalLayer.class; }

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.userInteractionEnabled = NO;
    self.opaque = NO;
    self.backgroundColor = UIColor.clearColor;
    self.hidden = YES;   // until a shader draws
    _device = MTLCreateSystemDefaultDevice();
    _queue = [_device newCommandQueue];
    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    layer.device = _device;
    layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    layer.framebufferOnly = YES;
    _uniforms = [_device newBufferWithLength:sizeof(SGRPlayerChromaFrame) options:MTLResourceStorageModeShared];
    _coverShader = [[SGRPlayerCoverShader alloc] initWithDevice:_device pixelFormat:layer.pixelFormat];
    _start = CACurrentMediaTime();
    [self makeEmptyTexture];
    [self loadShader];
    return self;
}

- (BOOL)drawing { return _drawing; }

- (void)makeEmptyTexture {
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
        width:1 height:1 mipmapped:NO];
    descriptor.usage = MTLTextureUsageShaderRead;
    _empty = [_device newTextureWithDescriptor:descriptor];
    uint8_t zero[4] = {0};
    [_empty replaceRegion:MTLRegionMake2D(0, 0, 1, 1) mipmapLevel:0 withBytes:zero bytesPerRow:4];
}

// A stored shader wins; Cover is the player's backdrop, and Totality the fallback when Cover
// cannot build. A shader that is missing, does not compile or does not build leaves the host
// hidden over the artwork field, with the reason logged.
- (void)loadShader {
    if (!_device) { [self fail:@"no Metal device"]; return; }
    NSString *identifier = [NSUserDefaults.standardUserDefaults stringForKey:SGRKeyPlayerShader];
    if (identifier.length) {
        SGShaderCatalog *catalog = SGShaderCatalog.sharedCatalog;
        _entry = [catalog entryWithIdentifier:identifier] ?: [catalog entryNamed:kDefaultShader];
        if (_entry) [self buildEntry];
        if (_pipeline && _statePipeline) { self.hidden = NO; return; }
        SGLog(@"player shader: %@ did not build (%@); trying Cover", identifier, catalog.lastError ?: @"?");
    }
    if (_coverShader.ready) {
        _coverMode = YES;
        self.hidden = NO;
        SGLog(@"player shader: Chroma's Cover backdrop");
        return;
    }
    SGLog(@"player shader: Chroma's Cover is not available (%@); trying Totality", _coverShader.skipped ?: @"?");
    SGShaderCatalog *catalog = SGShaderCatalog.sharedCatalog;
    if (!_entry) _entry = [catalog entryNamed:kDefaultShader];
    if (!_entry) { [self fail:catalog.lastError ?: @"no Totality shader"]; return; }
    [self buildEntry];
    if (!_pipeline || !_statePipeline) { [self fail:catalog.lastError ?: @"the shader did not build"]; return; }
    self.hidden = NO;
}

- (void)buildEntry {
    SGShaderCatalog *catalog = SGShaderCatalog.sharedCatalog;
    _pipeline = [catalog pipelineForEntry:_entry vertex:@"chromaVertex" fragment:@"chromaFragment"
                             pixelFormat:MTLPixelFormatBGRA8Unorm blending:NO];
    _statePipeline = [catalog pipelineForEntry:_entry vertex:@"chromaVertex" fragment:@"chromaStateFragment"
                                  pixelFormat:SGShaderHDRPixelFormat() blending:NO];
}

- (void)fail:(NSString *)reason {
    _failed = YES;
    _drawing = NO;
    self.hidden = YES;
    SGLog(@"player shader: %@; the artwork field stays", reason ?: @"?");
}

- (void)setArtwork:(UIImage *)artwork {
    if (artwork == _artwork) return;
    _artwork = artwork;
    _cover = nil;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_link invalidate];
    _link = nil;
    if (!self.window) return;
    if (!_ticker) _ticker = [SGRPlayerShaderTicker new];
    _ticker.host = self;
    _link = [CADisplayLink displayLinkWithTarget:_ticker selector:@selector(tick:)];
    _link.preferredFrameRateRange = CAFrameRateRangeMake(20, 60, 30);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat scale = self.window.screen.nativeScale ?: UIScreen.mainScreen.nativeScale;
    if (scale <= 0) scale = 2;
    CGSize size = CGSizeMake(MAX(1, self.bounds.size.width * scale), MAX(1, self.bounds.size.height * scale));
    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    layer.contentsScale = scale;
    if (!CGSizeEqualToSize(layer.drawableSize, size)) layer.drawableSize = size;
}

// The state pass is one row: chromaStateFragment reads position.x as the slot and writes that
// pixel, so the previous frame's state is a texture as wide as the drawable and one pixel tall.
- (void)ensureStateTexturesWidth:(NSUInteger)width {
    if (!_device) return;
    if (_state[0] && _textureSize.width == width) return;
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:SGShaderHDRPixelFormat()
        width:MAX(1, width) height:1 mipmapped:NO];
    descriptor.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
    descriptor.storageMode = MTLStorageModePrivate;
    _state[0] = [_device newTextureWithDescriptor:descriptor];
    _state[1] = [_device newTextureWithDescriptor:descriptor];
    if (!_state[0] || !_state[1]) { _state[0] = _state[1] = nil; return; }
    _stateIndex = 0;
    _textureSize = CGSizeMake(width, 1);
    // Both start zeroed: the first frame reads one before the state pass has written it.
    id<MTLCommandBuffer> buffer = [_queue commandBuffer];
    for (id<MTLTexture> texture in @[_state[0], _state[1]]) {
        MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
        pass.colorAttachments[0].texture = texture;
        pass.colorAttachments[0].loadAction = MTLLoadActionClear;
        pass.colorAttachments[0].storeAction = MTLStoreActionStore;
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
        id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
        [encoder endEncoding];
    }
    [buffer commit];
}

#pragma mark - the frame

- (void)step:(CADisplayLink *)link {
    if (_failed || !self.window) return;
    double now = link ? link.timestamp : CACurrentMediaTime();
    double dt = _last > 0 ? MIN(now - _last, 1.0 / 15.0) : 0;
    _last = now;
    [self drawAt:now delta:dt];
}

- (SGRPlayerChromaFrame)frameAt:(double)now delta:(double)dt {
    SGRPlayerChromaFrame frame = {0};
    SPTPlayerState *state = SGPlayerState();
    double position = state.position, duration = state.duration;
    // No analyzer is attached here: the level breathes gently from the clock, as the Visualizer's
    // does without one, so the eclipse still moves with the song's progress and the time.
    float level = 0.35f + 0.2f * (float)(sin(now * 1.3) * 0.5 + 0.5);
    float bass = 0.4f + 0.2f * (float)sin(now * 1.7);
    float mid = 0.4f + 0.2f * (float)sin(now * 2.3 + 1);
    float treble = 0.4f + 0.2f * (float)sin(now * 3.1 + 2);
    frame.chroma.resolution = (simd_float2){(float)self.bounds.size.width, (float)self.bounds.size.height};
    frame.chroma.focus = (simd_float2){0.5f, 0.5f};
    frame.chroma.focusRadius = 0.35f;
    frame.chroma.time = (float)(now - _start);
    frame.chroma.deltaTime = (float)dt;
    frame.chroma.frameIndex = _frameIndex;
    frame.chroma.motion = 1;
    frame.chroma.level = level;
    frame.chroma.bass = bass;
    frame.chroma.mid = mid;
    frame.chroma.treble = treble;
    frame.chroma.beat = MAX(0, 1 - (float)fmod(now, 1.0) * 2);
    frame.chroma.bpm = 120;
    frame.chroma.energy = level;
    frame.chroma.brightness = 1;
    frame.chroma.position = (float)position;
    frame.chroma.duration = (float)duration;
    frame.chroma.progress = duration > 0 ? (float)(position / duration) : 0;
    frame.chroma.playing = state.isPaused ? 0 : 1;
    // The track's seed, so the eclipse's shape changes with the song: FNV-1a of its URI, to 0...1.
    NSString *track = SGURIString(state.track.URI) ?: @"";
    uint32_t hash = 2166136261u;
    for (const char *byte = track.UTF8String; byte && *byte; byte++) hash = (hash ^ (uint8_t)*byte) * 16777619u;
    frame.chroma.trackSeed = (hash % 1000) / 1000.0f;
    UIColor *fieldColour = SGRPlayerField().fieldColor;
    CGFloat red = 1, green = 0.95, blue = 0.88, alpha = 1;
    if (fieldColour) [fieldColour getRed:&red green:&green blue:&blue alpha:&alpha];
    frame.chroma.color0 = (simd_float4){(float)red, (float)green, (float)blue, 1};
    frame.chroma.color1 = (simd_float4){1, 1, 1, 1};
    frame.chroma.color2 = (simd_float4){0.4f, 0.4f, 0.5f, 1};
    frame.chroma.accent = (simd_float4){1, 1, 1, 1};
    // The fields past the prefix Totality reads: the eased levels and the HDR headroom.
    frame.levelSmooth = level;
    frame.bassSmooth = bass;
    frame.headroom = 1;
    // The parameter model: a shader's SGShaderParam names a slot in paramSlots, whose value is the
    // one stored for it (the Visualizer's params, shared by every shader surface).
    NSDictionary *values = SGVisualizerParams();
    float *slots = (float *)&frame.chroma.paramSlots;
    for (SGShaderParam *param in _entry.params) {
        if (param.slot >= 16) continue;
        id value = [param valueForStored:values[param.identifier]];
        float number = 0;
        switch (param.type) {
            case SGShaderParamTypeToggle: number = [value boolValue] ? 1 : 0; break;
            case SGShaderParamTypeNumber: number = [value doubleValue]; break;
            case SGShaderParamTypeChoice: number = value ? (float)[param.options indexOfObject:value] : 0; break;
            default: continue;
        }
        slots[param.slot] = number;
    }
    return frame;
}

#pragma mark - drawing

- (void)drawAt:(double)now delta:(double)dt {
    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    if (!layer || self.bounds.size.width < 1 || self.bounds.size.height < 1) return;
    if (_coverMode) {
        id<CAMetalDrawable> drawable = layer.nextDrawable;
        if (!drawable) return;
        if (!_cover) _cover = SGPlayerCoverTexture(_device, _artwork);
        if (!_cover) return;
        id<MTLCommandBuffer> buffer = [_queue commandBuffer];
        if (![_coverShader encodeCover:_cover time:now - _start drawable:drawable.texture buffer:buffer]) return;
        [buffer presentDrawable:drawable];
        [buffer commit];
        _drawing = YES;
        return;
    }
    if (!_pipeline || !_statePipeline) return;
    id<CAMetalDrawable> drawable = layer.nextDrawable;
    if (!drawable) return;
    [self ensureStateTexturesWidth:drawable.texture.width];
    if (!_state[0]) return;
    if (!_cover) _cover = SGPlayerCoverTexture(_device, _artwork);

    SGRPlayerChromaFrame frame = [self frameAt:now delta:dt];
    frame.chroma.resolution = (simd_float2){(float)drawable.texture.width, (float)drawable.texture.height};
    memcpy(_uniforms.contents, &frame, sizeof(frame));

    NSUInteger read = _stateIndex, write = 1 - _stateIndex;
    id<MTLCommandBuffer> buffer = [_queue commandBuffer];

    // The scene: cover at 0, the previous state at 6.
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = drawable.texture;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:_pipeline];
    [encoder setFragmentBuffer:_uniforms offset:0 atIndex:SGShaderBufferFrame];
    for (NSUInteger index = 0; index <= 10; index++) {
        id<MTLTexture> texture = index == SGShaderTextureCover ? (_cover ?: _empty)
            : index == SGShaderTextureState ? _state[read] : _empty;
        [encoder setFragmentTexture:texture atIndex:index];
    }
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];

    // The state pass: reads the same previous state and writes the next one for the frame after.
    MTLRenderPassDescriptor *statePass = [MTLRenderPassDescriptor renderPassDescriptor];
    statePass.colorAttachments[0].texture = _state[write];
    statePass.colorAttachments[0].loadAction = MTLLoadActionClear;
    statePass.colorAttachments[0].storeAction = MTLStoreActionStore;
    statePass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
    id<MTLRenderCommandEncoder> stateEncoder = [buffer renderCommandEncoderWithDescriptor:statePass];
    [stateEncoder setRenderPipelineState:_statePipeline];
    [stateEncoder setFragmentBuffer:_uniforms offset:0 atIndex:SGShaderBufferFrame];
    [stateEncoder setFragmentTexture:_state[read] atIndex:SGShaderTextureState];
    [stateEncoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [stateEncoder endEncoding];

    [buffer presentDrawable:drawable];
    __weak typeof(self) weak = self;
    [buffer addCompletedHandler:^(id<MTLCommandBuffer> finished) {
        if (finished.status != MTLCommandBufferStatusError) return;
        dispatch_async(dispatch_get_main_queue(), ^{ [weak fail:finished.error.localizedDescription]; });
    }];
    [buffer commit];
    _stateIndex = write;
    _frameIndex++;
    _drawing = YES;
}

@end

#pragma mark - the ticker

@implementation SGRPlayerShaderTicker
- (void)tick:(CADisplayLink *)link {
    [self.host step:link];
}
@end
