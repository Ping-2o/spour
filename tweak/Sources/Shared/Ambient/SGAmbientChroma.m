#import "Shared/Ambient/SGAmbientChroma.h"
#import "Core/SGCore.h"
#import <dlfcn.h>
#import <math.h>
#import <simd/simd.h>

// Chroma's SGAFrame, byte for byte (Inline/Ambient/SGAmbientShared.h). The static asserts below pin
// the offsets the program reads: the fields are packed in source order, so a mistake would silently
// shift every value after it.
typedef struct {
    simd_float4 view;
    simd_float4 trainLights[4];
    simd_float4 lampTint;
    simd_float2 resolution;
    simd_float2 waterSize;
    simd_float2 sway;
    float aspect, time, grainSeed, amp, brightness, plateBlend, scrollA, scrollB, zoom;
    float rain, thunder, fire, wind, noise, ocean, forest, cafe, train;
    float blur, fog, flash, flashX, fireLeft, fireRight, slant, wipeFade, fogFade, bead, hearth, grade;
} SGAFrame;

_Static_assert(__builtin_offsetof(SGAFrame, aspect) == 120, "SGAFrame.aspect");
_Static_assert(__builtin_offsetof(SGAFrame, rain) == 156, "SGAFrame.rain");
_Static_assert(__builtin_offsetof(SGAFrame, blur) == 192, "SGAFrame.blur");
_Static_assert(__builtin_offsetof(SGAFrame, grade) == 236, "SGAFrame.grade");
_Static_assert(sizeof(SGAFrame) == 240, "SGAFrame size");

// One procedural plate's drawing (SGAPlate).
typedef struct { simd_float2 size; float aspect; float place; } SGAPlate;

// Where the inline MSL is: the tweak's bundle as Theos installs it, beside the dylib, then the source
// tree for a run from the repo. SGShaderCatalog resolves the named shaders the same way; these files
// are not registry entries, so Ambient keeps its own small lookup.
static NSString *SGAmbientInlineSource(NSString *name) {
    NSMutableArray<NSString *> *directories = [NSMutableArray array];
    for (NSString *root in @[@"/Library/Application Support/spotifyglass/spotifyglass.bundle",
                            @"/var/jb/Library/Application Support/spotifyglass/spotifyglass.bundle"]) {
        [directories addObject:[root stringByAppendingPathComponent:@"Chroma/Shaders/Inline"]];
    }
    Dl_info info = {0};
    if (dladdr((const void *)&SGAmbientInlineSource, &info) && info.dli_fname) {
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

// The Ambient parts are one program tree: Common includes SGAmbientShared.h, and Plates, Glass and
// Frame include Common. The runtime Metal compiler has no include path, so they are concatenated and
// the local #include lines dropped: every file they name is already here.
static NSString *SGAmbientChromaProgram(void) {
    NSArray<NSString *> *parts = @[@"Ambient/SGAmbientShared.h", @"Ambient/Common.metal",
                                  @"Ambient/Plates.metal", @"Ambient/Glass.metal", @"Ambient/Frame.metal"];
    // The header uses float2/float4 through __METAL_VERSION__, so the standard library comes first.
    NSMutableString *program = [NSMutableString stringWithString:@"#include <metal_stdlib>\nusing namespace metal;\n"];
    for (NSString *part in parts) {
        NSString *source = SGAmbientInlineSource(part);
        if (!source.length) return nil;
        for (NSString *line in [source componentsSeparatedByString:@"\n"]) {
            if ([line hasPrefix:@"#include \""]) continue;
            [program appendString:line];
            [program appendString:@"\n"];
        }
    }
    return program;
}

static id<MTLRenderPipelineState> SGAmbientPipeline(id<MTLDevice> device, id<MTLLibrary> library,
                                                    NSString *fragment, MTLPixelFormat format,
                                                    NSString **why) {
    id<MTLFunction> vertex = [library newFunctionWithName:@"sgaFullscreen"];
    id<MTLFunction> function = [library newFunctionWithName:fragment];
    if (!vertex || !function) {
        if (why) *why = [NSString stringWithFormat:@"%@ is not in the program", fragment];
        return nil;
    }
    MTLRenderPipelineDescriptor *descriptor = [MTLRenderPipelineDescriptor new];
    descriptor.vertexFunction = vertex;
    descriptor.fragmentFunction = function;
    descriptor.colorAttachments[0].pixelFormat = format;
    NSError *error = nil;
    id<MTLRenderPipelineState> pipeline = [device newRenderPipelineStateWithDescriptor:descriptor error:&error];
    if (!pipeline && why) *why = error.localizedDescription ?: [NSString stringWithFormat:@"%@ did not build", fragment];
    return pipeline;
}

@implementation SGAmbientChroma {
    id<MTLDevice> _device;
    id<MTLRenderPipelineState> _noisePipeline, _platePipeline, _backgroundPipeline, _compositePipeline;
    id<MTLTexture> _noise, _plateA, _plateB, _water, _cleared;
    NSMutableDictionary<NSString *, id<MTLTexture>> *_backgrounds;
    BOOL _ready, _noiseDrawn, _platesDrawn;
    NSString *_skipped;
    int _platePlace;
    NSUInteger _frameIndex;
}

- (instancetype)initWithDevice:(id<MTLDevice>)device {
    if (!(self = [super init])) return nil;
    _device = device;
    _backgrounds = [NSMutableDictionary dictionary];
    _platePlace = -1;
    return self;
}

- (BOOL)ready { return _ready; }
- (NSString *)skipped { return _skipped; }

- (BOOL)prepare {
    if (_ready) return YES;
    if (!_device) { _skipped = @"this phone has no Metal device"; return NO; }
    NSString *program = SGAmbientChromaProgram();
    if (!program.length) {
        _skipped = @"the Ambient MSL is not in the bundle";
        return NO;
    }
    NSError *error = nil;
    id<MTLLibrary> library = [_device newLibraryWithSource:program options:nil error:&error];
    if (!library) {
        _skipped = error.localizedDescription ?: @"the Ambient program did not compile";
        return NO;
    }
    NSString *why = nil;
    _noisePipeline = SGAmbientPipeline(_device, library, @"sgaNoiseTexture", MTLPixelFormatRGBA8Unorm, &why);
    if (!_noisePipeline) { _skipped = why; return NO; }
    _platePipeline = SGAmbientPipeline(_device, library, @"sgaPlate", MTLPixelFormatRGBA16Float, &why);
    if (!_platePipeline) { _skipped = why; return NO; }
    _backgroundPipeline = SGAmbientPipeline(_device, library, @"sgaBackground", MTLPixelFormatRGBA8Unorm, &why);
    if (!_backgroundPipeline) { _skipped = why; return NO; }
    _compositePipeline = SGAmbientPipeline(_device, library, @"sgaComposite", MTLPixelFormatBGRA8Unorm, &why);
    if (!_compositePipeline) { _skipped = why; return NO; }
    _ready = YES;
    _skipped = nil;
    SGLog(@"Ambient scene: Chroma's own programs (noise, plate, background, composite)");
    return YES;
}

- (id<MTLTexture>)texture:(MTLPixelFormat)format width:(NSUInteger)width height:(NSUInteger)height
                    mips:(BOOL)mips usage:(MTLTextureUsage)usage storage:(MTLStorageMode)storage {
    if (!_device || !width || !height) return nil;
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format
        width:width height:height mipmapped:mips];
    descriptor.usage = usage;
    descriptor.storageMode = storage;
    return [_device newTextureWithDescriptor:descriptor];
}

- (id<MTLTexture>)zeroed:(MTLPixelFormat)format width:(NSUInteger)width height:(NSUInteger)height {
    if (!_device || !width || !height) return nil;
    NSUInteger bytesPerPixel = 4;
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format
        width:width height:height mipmapped:NO];
    descriptor.usage = MTLTextureUsageShaderRead;
    descriptor.storageMode = MTLStorageModeShared;
    id<MTLTexture> texture = [_device newTextureWithDescriptor:descriptor];
    if (!texture) return nil;
    void *zero = calloc(width * height, bytesPerPixel);
    if (zero) {
        [texture replaceRegion:MTLRegionMake2D(0, 0, width, height) mipmapLevel:0
                    withBytes:zero bytesPerRow:width * bytesPerPixel];
        free(zero);
    }
    return texture;
}

- (void)encodePass:(id<MTLCommandBuffer>)buffer pipeline:(id<MTLRenderPipelineState>)pipeline
            target:(id<MTLTexture>)target colour:(MTLClearColor)colour
             setup:(void (^)(id<MTLRenderCommandEncoder> encoder))setup {
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = target;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = colour;
    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    if (!encoder) return;
    [encoder setRenderPipelineState:pipeline];
    if (setup) setup(encoder);
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];
}

- (void)generateMips:(id<MTLTexture>)texture buffer:(id<MTLCommandBuffer>)buffer {
    if (!texture || texture.mipmapLevelCount < 2) return;
    id<MTLBlitCommandEncoder> blit = [buffer blitCommandEncoder];
    [blit generateMipmapsForTexture:texture];
    [blit endEncoding];
}

- (int)placeFor:(SGAmbientSim *)sim {
    if (!sim) return 0;
    int best = 0;
    for (int i = 1; i < 9; i++) if (sim->mix[i] > sim->mix[best]) best = i;
    return best;
}

- (SGAFrame)frameFor:(SGAmbientSim *)sim pixels:(CGSize)pixels grade:(float)grade {
    SGAFrame f = {0};
    float aspect = (float)(pixels.height / MAX(1.0, pixels.width));
    f.view = (simd_float4){0, 0, 1, 1};
    f.resolution = (simd_float2){(float)pixels.width, (float)pixels.height};
    f.waterSize = (simd_float2){256, 256};
    f.aspect = aspect;
    f.time = sim ? sim->time : 0;
    f.grainSeed = (float)(_frameIndex % 97);
    f.amp = 1;
    f.brightness = 0.55 + 0.45 * MAX(0, MIN(1, grade));
    f.plateBlend = 0;
    f.zoom = 1.08;
    f.lampTint = (simd_float4){sim ? sim->accent[0] : 0.3f, sim ? sim->accent[1] : 0.5f,
                              sim ? sim->accent[2] : 0.8f, 1};
    // The mixer's nine slots in the order SGAFrame names them; the catalog's sounds are these places.
    float m[9] = {0};
    for (int i = 0; i < 9 && sim; i++) m[i] = MAX(0, MIN(1, sim->mix[i]));
    f.rain = m[0]; f.thunder = m[1]; f.fire = m[2]; f.wind = m[3]; f.noise = m[4];
    f.ocean = m[5]; f.forest = m[6]; f.cafe = m[7]; f.train = m[8];
    f.blur = 0.5;
    f.fog = f.rain * 0.5;
    f.bead = f.rain * 0.4;
    f.hearth = f.fire;
    f.fireLeft = f.fireRight = f.fire;
    f.flash = f.thunder > 0.5 ? 0.25 : 0;
    f.flashX = 0.7;
    f.grade = 0;
    return f;
}

- (BOOL)encode:(SGAmbientSim *)sim grade:(float)grade into:(id<MTLCommandBuffer>)buffer
        buffer:(id<MTLTexture>)texture {
    if (!_ready || !buffer || !texture) return NO;
    NSUInteger width = texture.width, height = texture.height;
    if (!width || !height) return NO;

    if (!_noise) {
        _noise = [self texture:MTLPixelFormatRGBA8Unorm width:256 height:256 mips:NO
                          usage:MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget
                        storage:MTLStorageModePrivate];
    }
    if (_noise && !_noiseDrawn) {
        [self encodePass:buffer pipeline:_noisePipeline target:_noise colour:MTLClearColorMake(0, 0, 0, 1) setup:nil];
        _noiseDrawn = YES;
    }

    if (!_plateA) {
        _plateA = [self texture:MTLPixelFormatRGBA16Float width:512 height:512 mips:YES
                          usage:MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget
                        storage:MTLStorageModePrivate];
        _plateB = [self texture:MTLPixelFormatRGBA16Float width:512 height:512 mips:YES
                          usage:MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget
                        storage:MTLStorageModePrivate];
    }
    int place = [self placeFor:sim];
    if (_plateA && _plateB && (place != _platePlace || !_platesDrawn)) {
        for (int i = 0; i < 2; i++) {
            id<MTLTexture> target = i ? _plateB : _plateA;
            int which = i ? MIN(8, place + 1) : place;
            [self encodePass:buffer pipeline:_platePipeline target:target colour:MTLClearColorMake(0, 0, 0, 1)
                       setup:^(id<MTLRenderCommandEncoder> encoder) {
                SGAPlate plate = {(simd_float2){(float)target.width, (float)target.height}, 1, (float)which};
                [encoder setFragmentBytes:&plate length:sizeof plate atIndex:0];
            }];
            [self generateMips:target buffer:buffer];
        }
        _platePlace = place;
        _platesDrawn = YES;
    }

    if (!_water) _water = [self zeroed:MTLPixelFormatRGBA8Unorm width:256 height:256];
    if (!_cleared) _cleared = [self zeroed:MTLPixelFormatRGBA8Unorm width:256 height:256];

    NSString *key = [NSString stringWithFormat:@"%lux%lu", (unsigned long)width, (unsigned long)height];
    id<MTLTexture> background = _backgrounds[key];
    if (!background) {
        background = [self texture:MTLPixelFormatRGBA8Unorm width:width height:height mips:NO
                             usage:MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget
                           storage:MTLStorageModePrivate];
        if (background) _backgrounds[key] = background;
    }
    if (!background || !_plateA || !_noise || !_water || !_cleared) return NO;

    SGAFrame frame = [self frameFor:sim pixels:CGSizeMake(width, height) grade:grade];

    [self encodePass:buffer pipeline:_backgroundPipeline target:background colour:MTLClearColorMake(0, 0, 0, 1)
               setup:^(id<MTLRenderCommandEncoder> encoder) {
        [encoder setFragmentBytes:&frame length:sizeof frame atIndex:0];
        [encoder setFragmentTexture:self->_plateA atIndex:0];
        [encoder setFragmentTexture:self->_plateB atIndex:1];
        [encoder setFragmentTexture:self->_cleared atIndex:3];
        [encoder setFragmentTexture:self->_noise atIndex:4];
    }];

    [self encodePass:buffer pipeline:_compositePipeline target:texture colour:MTLClearColorMake(0, 0, 0, 1)
               setup:^(id<MTLRenderCommandEncoder> encoder) {
        [encoder setFragmentBytes:&frame length:sizeof frame atIndex:0];
        [encoder setFragmentTexture:self->_plateA atIndex:0];
        [encoder setFragmentTexture:self->_plateB atIndex:1];
        [encoder setFragmentTexture:self->_water atIndex:2];
        [encoder setFragmentTexture:background atIndex:3];
        [encoder setFragmentTexture:self->_noise atIndex:4];
    }];
    _frameIndex++;
    return YES;
}

@end
