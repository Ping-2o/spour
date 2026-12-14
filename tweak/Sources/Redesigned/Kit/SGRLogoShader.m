#import "SGRLogoShader.h"
#import "Core/SGCore.h"
#import "Shared/Shader/SGShaderCatalog.h"
#import "Shared/Visualizer/ShaderParts.h"
#import <QuartzCore/QuartzCore.h>
#import <simd/simd.h>
#import <stddef.h>

#pragma mark - the frame

// Chroma's ChromaFrame, as the logo shaders declare it. The first 304 bytes are the shared head
// VisualizerView also mirrors (see Shared/Visualizer/VisualizerView.m); a logo shader appends the
// lyrics, touch, element and label state and ends with the logo flags. Only the fields a logo shader
// reads are named; the rest is kept as bytes so the offsets stay exact.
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
} SGRLogoFrameHead;

_Static_assert(sizeof(SGRLogoFrameHead) == 304, "SGRLogoFrameHead must match Chroma's shared head");

typedef struct {
    SGRLogoFrameHead head;              // 0..304
    uint8_t lyrics[1920 - 304];          // 304..1920: lyrics counters, lines and words
    simd_float4 safeArea;               // 1920
    float isTablet;                     // 1936
    float aspectRatio;                  // 1940
    float pixelsPerPoint;               // 1944
    float landscape;                    // 1948
    uint8_t rest[3564 - 1952];           // 1952..3564: touch, element and label state
    float logoAspect;                   // 3564
    float logoReal;                     // 3568
    float photoReady;                   // 3572
    float beatPhase;                    // 3576
    float beatConfidence;               // 3580
} SGRLogoFrame;

_Static_assert(offsetof(SGRLogoFrame, pixelsPerPoint) == 1944, "pixelsPerPoint must sit at 1944");
_Static_assert(offsetof(SGRLogoFrame, logoAspect) == 3564, "logoAspect must sit at 3564");
_Static_assert(sizeof(SGRLogoFrame) == 3584, "SGRLogoFrame must match the logo shaders' ChromaFrame");

#pragma mark - inputs

@implementation SGLogoShaderPreset (SGRCatalog)

+ (NSArray<SGLogoShaderPreset *> *)catalogPresets {
    NSMutableArray *presets = [NSMutableArray array];
    for (SGShaderEntry *entry in SGShaderCatalog.sharedCatalog.entries) {
        if (![entry.kind isEqualToString:@"logo"]) continue;
        SGLogoShaderPreset *preset = [SGLogoShaderPreset new];
        preset.identifier = entry.name;
        preset.title = entry.displayName;
        preset.keywords = [@[entry.summary ?: @"", entry.name] componentsJoinedByString:@" "];
        preset.tags = @[@"logo"];
        preset.manifest = @{@"name": entry.name,
                            @"title": entry.displayName ?: entry.name,
                            @"description": entry.summary ?: @"",
                            @"fps": @(entry.frameRate),
                            @"scale": @(entry.scale),
                            @"catalog": @YES};
        [presets addObject:preset];
    }
    return presets;
}

- (NSArray<SGShaderParam *> *)paramInputs {
    NSMutableArray *params = [NSMutableArray array];
    NSArray *declared = [self.manifest[@"params"] isKindOfClass:NSArray.class] ? self.manifest[@"params"] : self.params;
    for (id line in declared) {
        SGShaderParam *param = [SGShaderParam paramWithDictionary:line];
        if (param) [params addObject:param];
    }
    return params;
}

- (NSArray<SGShaderText *> *)textInputs {
    id declared = self.manifest[@"text"] ?: self.manifest[@"texts"];
    NSArray *lines = [declared isKindOfClass:NSArray.class] ? declared : ([declared isKindOfClass:NSDictionary.class] ? @[declared] : @[]);
    NSMutableArray *texts = [NSMutableArray array];
    for (id line in lines) {
        SGShaderText *text = [SGShaderText textWithDictionary:line];
        if (text) [texts addObject:text];
    }
    return texts;
}

- (NSArray<SGShaderImage *> *)imageInputs {
    id declared = self.manifest[@"images"];
    NSArray *lines = [declared isKindOfClass:NSArray.class] ? declared : ([declared isKindOfClass:NSDictionary.class] ? @[declared] : @[]);
    NSMutableArray *images = [NSMutableArray array];
    for (id line in lines) {
        SGShaderImage *image = [SGShaderImage imageWithDictionary:line];
        if (image) [images addObject:image];
    }
    return images;
}

@end

#pragma mark - the logo texture

// One texture per logo image, shared by every shader drawing it: a picker opens 34 views over the
// same picture. The key is weak, so the texture goes when the image does.
static NSMapTable *SGRLogoTextureCache(void) {
    static NSMapTable *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPointerPersonality
                                     valueOptions:NSPointerFunctionsStrongMemory];
    });
    return cache;
}

#pragma mark - renderer

@implementation SGRLogoShaderRenderer {
    id<MTLDevice> _device;
    id<MTLCommandQueue> _queue;
    id<MTLRenderPipelineState> _pipeline;
    id<MTLBuffer> _uniforms;
    id<MTLTexture> _logoTexture;
    NSDictionary *_manifest;
    NSArray<SGShaderParam *> *_params;
    NSArray<SGShaderText *> *_texts;
    NSArray<SGShaderImage *> *_images;
    uint32_t _frameIndex;
    double _started;
    BOOL _ready;
}

- (instancetype)initWithShader:(NSString *)shader logo:(UIImage *)logo {
    if ((self = [super init])) {
        _shader = [shader copy];
        [self setUpDevice];
        SGShaderCatalog *catalog = SGShaderCatalog.sharedCatalog;
        NSString *source = shader.length ? [catalog sourceNamed:shader] : nil;
        if (!source.length) {
            _lastError = catalog.lastError ?: [NSString stringWithFormat:@"%@ is not in the catalog", shader ?: @"?"];
        } else {
            id<MTLLibrary> library = [catalog libraryNamed:shader];
            if (!library) {
                _lastError = catalog.lastError ?: [NSString stringWithFormat:@"%@ did not compile", shader];
            } else {
                _pipeline = [catalog pipelineNamed:shader vertex:@"chromaVertex" fragment:@"chromaFragment"
                                       pixelFormat:MTLPixelFormatBGRA8Unorm];
                if (!_pipeline) _lastError = catalog.lastError ?: [NSString stringWithFormat:@"%@ did not build", shader];
            }
        }
        [self finishWithLogo:logo];
    }
    return self;
}

- (instancetype)initWithSource:(NSString *)source manifest:(NSDictionary *)manifest logo:(UIImage *)logo {
    if ((self = [super init])) {
        _shader = @"own";
        _manifest = [manifest copy];
        [self setUpDevice];
        if (!source.length) {
            _lastError = @"the source is empty";
        } else if (!_device) {
            _lastError = @"no Metal device";
        } else {
            NSError *error = nil;
            id<MTLLibrary> library = [_device newLibraryWithSource:source options:nil error:&error];
            id<MTLFunction> vertex = [library newFunctionWithName:@"chromaVertex"];
            id<MTLFunction> fragment = [library newFunctionWithName:@"chromaFragment"];
            if (!library || !vertex || !fragment) {
                _lastError = error.localizedDescription ?: @"the source has no chromaVertex/chromaFragment";
            } else {
                MTLRenderPipelineDescriptor *descriptor = [MTLRenderPipelineDescriptor new];
                descriptor.vertexFunction = vertex;
                descriptor.fragmentFunction = fragment;
                descriptor.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
                _pipeline = [_device newRenderPipelineStateWithDescriptor:descriptor error:&error];
                if (!_pipeline) _lastError = error.localizedDescription ?: @"the pipeline did not build";
            }
        }
        [self finishWithLogo:logo];
    }
    return self;
}

- (void)setUpDevice {
    _device = SGShaderCatalog.sharedCatalog.device;
    if (_device) _queue = [_device newCommandQueue];
    _started = CACurrentMediaTime();
    _accent = UIColor.whiteColor;
}

- (void)finishWithLogo:(UIImage *)logo {
    if (_manifest) {
        SGLogoShaderPreset *preset = [SGLogoShaderPreset new];
        preset.manifest = _manifest;
        _params = [preset paramInputs];
        _texts = [preset textInputs];
        _images = [preset imageInputs];
    }
    if (_pipeline && _device) {
        _uniforms = [_device newBufferWithLength:sizeof(SGRLogoFrame) options:MTLResourceStorageModeShared];
        _ready = _uniforms != nil;
        if (!_ready) _lastError = @"no uniform buffer";
    }
    if (_ready) [self setLogo:logo];
}

- (BOOL)ready { return _ready; }

- (void)setValues:(NSDictionary *)values { _values = [values copy]; }

- (void)setLogo:(UIImage *)logo {
    if (!_ready || !logo) return;
    NSMapTable *cache = SGRLogoTextureCache();
    id<MTLTexture> texture = [cache objectForKey:logo];
    if (!texture) {
        texture = [self textureForImage:logo];
        if (texture) [cache setObject:texture forKey:logo];
    }
    _logoTexture = texture;
}

- (id<MTLTexture>)textureForImage:(UIImage *)image {
    CGImageRef cg = image.CGImage;
    if (!cg || !_device) return nil;
    size_t width = CGImageGetWidth(cg), height = CGImageGetHeight(cg);
    if (!width || !height) return nil;
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
        width:width height:height mipmapped:NO];
    descriptor.usage = MTLTextureUsageShaderRead;
    id<MTLTexture> texture = [_device newTextureWithDescriptor:descriptor];
    if (!texture) return nil;
    size_t row = width * 4;
    void *bytes = calloc(row * height, 1);
    if (!bytes) return nil;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(bytes, width, height, 8, row, space,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (context) {
        CGContextDrawImage(context, CGRectMake(0, 0, width, height), cg);
        CGContextRelease(context);
        [texture replaceRegion:MTLRegionMake2D(0, 0, width, height) mipmapLevel:0 withBytes:bytes bytesPerRow:row];
    }
    free(bytes);
    return texture;
}

// The parameter values in the frame's slots: a number (or toggle) one float, a colour three
// (red, green, blue at slot, slot+1, slot+2), a choice its index. Text stays out: it is a texture
// input, not a slot.
- (void)fillSlots:(SGRLogoFrame *)frame {
    float slots[16] = {0}, keys[12] = {0};
    for (SGShaderParam *param in self.params) {
        id value = _values[param.identifier] ?: param.defaultValue;
        NSUInteger slot = param.slot;
        switch (param.type) {
            case SGShaderParamTypeColor: {
                UIColor *color = [value isKindOfClass:UIColor.class] ? value :
                    ([value isKindOfClass:NSString.class] ? SGShaderColorFromString(value) : nil);
                CGFloat red = 1, green = 1, blue = 1, alpha = 1;
                if (![color getRed:&red green:&green blue:&blue alpha:&alpha]) break;
                if (slot + 0 < 16) slots[slot + 0] = (float)red;
                if (slot + 1 < 16) slots[slot + 1] = (float)green;
                if (slot + 2 < 16) slots[slot + 2] = (float)blue;
                break;
            }
            case SGShaderParamTypeChoice: {
                NSInteger index = [param.options indexOfObject:value];
                if (index == NSNotFound) index = [value integerValue];
                if (slot < 16) slots[slot] = (float)index;
                break;
            }
            case SGShaderParamTypeToggle:
                if (slot < 16) slots[slot] = [value boolValue] ? 1 : 0;
                break;
            case SGShaderParamTypeText:
                break;
            default:
                if (slot < 16) slots[slot] = [value doubleValue];
                break;
        }
    }
    memcpy(frame->head.paramSlots, slots, sizeof(slots));
    memcpy(frame->head.key, keys, sizeof(keys));
}

- (void)drawAtTime:(double)time inLayer:(CAMetalLayer *)layer {
    if (!_ready || !layer || !_logoTexture) return;
    CGSize size = layer.bounds.size;
    CGFloat scale = layer.contentsScale > 0 ? layer.contentsScale : UIScreen.mainScreen.nativeScale;
    layer.device = _device;
    layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    layer.framebufferOnly = YES;
    layer.drawableSize = CGSizeMake(MAX(1, size.width * scale), MAX(1, size.height * scale));
    layer.opaque = NO;
    id<CAMetalDrawable> drawable = layer.nextDrawable;
    if (!drawable) return;

    SGRLogoFrame frame = {0};
    frame.head.resolution = (simd_float2){(float)drawable.texture.width, (float)drawable.texture.height};
    frame.head.focus = (simd_float2){0.5f, 0.5f};
    frame.head.focusRadius = 0.35f;
    frame.head.time = (float)(time > 0 ? time : CACurrentMediaTime() - _started);
    frame.head.deltaTime = 1.0f / 60.0f;
    frame.head.frameIndex = _frameIndex++;
    frame.head.level = 0.5f + 0.25f * sinf(frame.head.time * 1.3f);
    frame.head.bass = 0.5f + 0.25f * sinf(frame.head.time * 1.7f);
    frame.head.mid = 0.5f + 0.25f * sinf(frame.head.time * 2.3f + 1);
    frame.head.treble = 0.5f + 0.25f * sinf(frame.head.time * 3.1f + 2);
    frame.head.energy = frame.head.level;
    frame.head.beat = fmaxf(0, 1 - fmodf(frame.head.time, 1.0f) * 2);
    frame.head.bpm = 120;
    frame.head.playing = 1;
    frame.head.tilt = (simd_float2){0, 0};
    frame.head.clipReady = 0;
    frame.head.textReady = 0;
    frame.head.textAspect = (simd_float4){1, 1, 0, 0};

    CGFloat red = 1, green = 1, blue = 1, alpha = 1;
    if ([_accent getRed:&red green:&green blue:&blue alpha:&alpha]) {
        frame.head.accent = (simd_float4){(float)red, (float)green, (float)blue, 1};
        frame.head.color0 = frame.head.accent;
    }
    frame.head.color1 = (simd_float4){1, 1, 1, 1};
    frame.head.color2 = (simd_float4){0.4f, 0.4f, 0.5f, 1};

    frame.aspectRatio = size.height > 0 ? (float)(size.width / size.height) : 1;
    frame.pixelsPerPoint = (float)scale;
    frame.landscape = size.width > size.height ? 1 : 0;
    frame.logoAspect = _logoTexture.height > 0 ? (float)_logoTexture.width / (float)_logoTexture.height : 1;
    frame.logoReal = 1;
    frame.photoReady = 0;
    [self fillSlots:&frame];

    memcpy(_uniforms.contents, &frame, sizeof(frame));

    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = drawable.texture;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
    id<MTLCommandBuffer> buffer = [_queue commandBuffer];
    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:_pipeline];
    [encoder setFragmentBuffer:_uniforms offset:0 atIndex:0];
    [encoder setFragmentTexture:_logoTexture atIndex:10];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];
    [buffer presentDrawable:drawable];
    __weak typeof(self) weak = self;
    [buffer addCompletedHandler:^(id<MTLCommandBuffer> finished) {
        if (finished.status != MTLCommandBufferStatusError) return;
        SGRLogoShaderRenderer *strong = weak;
        SGLog(@"logo shader %@: %@", strong.shader ?: @"?", finished.error.localizedDescription);
    }];
    [buffer commit];
}

@end
