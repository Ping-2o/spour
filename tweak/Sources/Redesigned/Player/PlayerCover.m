#import "PlayerCover.h"
#import "PlayerInlineShader.h"

// Chroma's Cover.metal (Inline/Cover/Cover.metal), its uniform structs field for field. A scratch
// metal build with __builtin_offsetof static_asserts pins them: Tint 16, Spin 24 (shade 16), Frame
// 52 (time 16, dither 48), Spread 16 and Backdrop 36 (zoom 16, dither 32); the structs below repeat
// those numbers.
typedef struct { float r, g, b, amount; } SGRCoverTint;
typedef struct { float sx, sy, time, blend, shade, saturation; } SGRCoverSpin;
typedef struct {
    float scaleX, scaleY, offsetX, offsetY;
    float time, blend, warp, saturation, brightness, ceiling, shadeFrom, shade, dither;
} SGRCoverWarp;
typedef struct {
    float scaleX, scaleY, offsetX, offsetY, zoom, lift, shadeFrom, shade, dither;
} SGRCoverBackdrop;

_Static_assert(sizeof(SGRCoverTint) == 16, "SGRCoverTint size");
_Static_assert(sizeof(SGRCoverSpin) == 24, "SGRCoverSpin size");
_Static_assert(__builtin_offsetof(SGRCoverSpin, shade) == 16, "SGRCoverSpin.shade");
_Static_assert(sizeof(SGRCoverWarp) == 52, "SGRCoverWarp size");
_Static_assert(__builtin_offsetof(SGRCoverWarp, time) == 16, "SGRCoverWarp.time");
_Static_assert(__builtin_offsetof(SGRCoverWarp, dither) == 48, "SGRCoverWarp.dither");
_Static_assert(sizeof(SGRCoverBackdrop) == 36, "SGRCoverBackdrop size");
_Static_assert(__builtin_offsetof(SGRCoverBackdrop, zoom) == 16, "SGRCoverBackdrop.zoom");
_Static_assert(__builtin_offsetof(SGRCoverBackdrop, dither) == 32, "SGRCoverBackdrop.dither");

// How long the last cover fades into a new one (the warp pass), and the blur's strength per pass.
static const double kSGRCoverWarpSeconds = 1.0;
static const int kSGRCoverBlurPasses = 4;

@implementation SGRPlayerCoverShader {
    id<MTLDevice> _device;
    id<MTLRenderPipelineState> _tintPipeline, _kawasePipeline, _warpPipeline, _spinPipeline, _backdropPipeline;
    id<MTLTexture> _a, _b, _c, _spun, _previous;
    CGSize _size;
    id<MTLTexture> _shownCover, _oldCover;
    double _warpStart;
    BOOL _previousReady, _ready;
    NSString *_skipped;
}

- (instancetype)initWithDevice:(id<MTLDevice>)device pixelFormat:(MTLPixelFormat)format {
    self = [super init];
    if (!self) return nil;
    _device = device;
    NSString *why = nil;
    id<MTLLibrary> library = SGRInlineShaderLibrary(device, @"Cover/Cover.metal", &why);
    if (!library) { _skipped = why; return self; }
    MTLPixelFormat work = MTLPixelFormatRGBA16Float;
    _tintPipeline = SGRInlineShaderPipeline(device, library, @"cover", @"tint", work, SGRInlineBlendNone, &why);
    _kawasePipeline = SGRInlineShaderPipeline(device, library, @"cover", @"kawase", work, SGRInlineBlendNone, &why);
    _warpPipeline = SGRInlineShaderPipeline(device, library, @"cover", @"warp", work, SGRInlineBlendNone, &why);
    _spinPipeline = SGRInlineShaderPipeline(device, library, @"spin", @"spun", work, SGRInlineBlendAdd, &why);
    _backdropPipeline = SGRInlineShaderPipeline(device, library, @"cover", @"backdrop", format, SGRInlineBlendNone, &why);
    if (!_tintPipeline || !_kawasePipeline || !_warpPipeline || !_spinPipeline || !_backdropPipeline) {
        _skipped = why ?: @"the Cover program did not build";
        return self;
    }
    _ready = YES;
    return self;
}

- (BOOL)ready { return _ready; }
- (NSString *)skipped { return _skipped; }

// The working textures, at half the drawable: the backdrop is blurred anyway, and a full-size
// RGBA16Float chain would be tens of megabytes per frame.
- (BOOL)ensureTexturesForSize:(CGSize)size {
    if (_a && CGSizeEqualToSize(_size, size)) return YES;
    _size = size;
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA16Float
        width:(NSUInteger)size.width height:(NSUInteger)size.height mipmapped:NO];
    descriptor.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
    descriptor.storageMode = MTLStorageModePrivate;
    _a = [_device newTextureWithDescriptor:descriptor];
    _b = [_device newTextureWithDescriptor:descriptor];
    _c = [_device newTextureWithDescriptor:descriptor];
    _spun = [_device newTextureWithDescriptor:descriptor];
    _previous = [_device newTextureWithDescriptor:descriptor];
    _shownCover = nil;
    _oldCover = nil;
    _previousReady = NO;
    return _a && _b && _c && _spun && _previous;
}

- (void)encodePass:(id<MTLCommandBuffer>)buffer pipeline:(id<MTLRenderPipelineState>)pipeline
            target:(id<MTLTexture>)target
             setup:(void (^)(id<MTLRenderCommandEncoder> encoder))setup
              draw:(void (^)(id<MTLRenderCommandEncoder> encoder))draw {
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = target;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    if (!encoder) return;
    [encoder setRenderPipelineState:pipeline];
    if (setup) setup(encoder);
    if (draw) draw(encoder);
    else [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];
}

- (BOOL)encodeCover:(id<MTLTexture>)cover time:(double)time
           drawable:(id<MTLTexture>)drawable buffer:(id<MTLCommandBuffer>)buffer {
    if (!_ready || !cover || !drawable || !buffer) return NO;
    CGSize work = CGSizeMake(MAX(1, drawable.width / 2), MAX(1, drawable.height / 2));
    if (![self ensureTexturesForSize:work]) return NO;
    float width = (float)work.width, height = (float)work.height;

    // A new cover: remember the last one so the warp can cross from it, over a second.
    if (cover != _shownCover) {
        _oldCover = _shownCover;
        _shownCover = cover;
        _warpStart = time;
        _previousReady = NO;
    }

    SGRCoverTint tint = {0.16f, 0.17f, 0.2f, 0.35f};
    [self encodePass:buffer pipeline:_tintPipeline target:_a setup:^(id<MTLRenderCommandEncoder> encoder) {
        [encoder setFragmentBytes:&tint length:sizeof tint atIndex:0];
        [encoder setFragmentTexture:cover atIndex:0];
    } draw:nil];

    BOOL warping = _oldCover && time - _warpStart < kSGRCoverWarpSeconds;
    if (warping && !_previousReady) {
        [self encodePass:buffer pipeline:_tintPipeline target:_previous setup:^(id<MTLRenderCommandEncoder> encoder) {
            [encoder setFragmentBytes:&tint length:sizeof tint atIndex:0];
            [encoder setFragmentTexture:_oldCover atIndex:0];
        } draw:nil];
        _previousReady = YES;
    }

    id<MTLTexture> source = _a;
    if (warping && _previousReady) {
        SGRCoverWarp frame = {0};
        frame.scaleX = 1 / width;
        frame.scaleY = 1 / height;
        frame.time = (float)(time - _warpStart);
        frame.blend = (float)MIN(1, MAX(0, (time - _warpStart) / kSGRCoverWarpSeconds));
        frame.warp = 0.06f;
        frame.saturation = 1.1f;
        frame.brightness = 1;
        frame.ceiling = 1;
        frame.shadeFrom = 0.55f;
        frame.shade = 0.1f;
        frame.dither = 1.0f / 255;
        [self encodePass:buffer pipeline:_warpPipeline target:_b setup:^(id<MTLRenderCommandEncoder> encoder) {
            [encoder setFragmentBytes:&frame length:sizeof frame atIndex:0];
            [encoder setFragmentTexture:_previous atIndex:0];
            [encoder setFragmentTexture:_a atIndex:1];
        } draw:nil];
        source = _b;
    }

    // Kawase blur, four passes, ping-ponged between two textures.
    id<MTLTexture> in = source, out = source == _b ? _c : _b;
    for (int i = 0; i < kSGRCoverBlurPasses; i++) {
        float offset = (float)(8 >> i);
        [self encodePass:buffer pipeline:_kawasePipeline target:out setup:^(id<MTLRenderCommandEncoder> encoder) {
            [encoder setFragmentBytes:&offset length:sizeof offset atIndex:0];
            [encoder setFragmentTexture:in atIndex:0];
        } draw:nil];
        id<MTLTexture> drawn = out;
        out = in == _b ? _b : _c;
        in = drawn;
    }

    // Three copies of the blurred cover, spun at their own speeds and added together.
    SGRCoverSpin spin = {0};
    float aspect = width / height;
    spin.sx = aspect < 1 ? 1 / aspect : 1;
    spin.sy = aspect < 1 ? 1 : aspect;
    spin.time = (float)time;
    spin.shade = 0.12f;
    spin.saturation = 1.1f;
    [self encodePass:buffer pipeline:_spinPipeline target:_spun setup:^(id<MTLRenderCommandEncoder> encoder) {
        [encoder setFragmentBytes:&spin length:sizeof spin atIndex:0];
        [encoder setFragmentTexture:in atIndex:0];
        [encoder setFragmentTexture:in atIndex:1];
    } draw:^(id<MTLRenderCommandEncoder> encoder) {
        [encoder drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:3];
    }];

    // The final grade and zoom onto the host's drawable.
    SGRCoverBackdrop backdrop = {0};
    backdrop.scaleX = 1 / (float)drawable.width;
    backdrop.scaleY = 1 / (float)drawable.height;
    backdrop.zoom = 1.06f;
    backdrop.shadeFrom = 0.5f;
    backdrop.shade = 0.35f;
    backdrop.dither = 1.0f / 255;
    [self encodePass:buffer pipeline:_backdropPipeline target:drawable setup:^(id<MTLRenderCommandEncoder> encoder) {
        [encoder setFragmentBytes:&backdrop length:sizeof backdrop atIndex:0];
        [encoder setFragmentTexture:_spun atIndex:0];
    } draw:nil];
    return YES;
}

@end
