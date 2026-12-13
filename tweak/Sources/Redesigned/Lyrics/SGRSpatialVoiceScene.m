// The Spatial Voice scene (SGRSpatialVoiceScene.h): the stage, the GPU renderer, the ticker and the
// view. The shader here is spour's own default, documented below; Chroma's pipeline is not recoverable
// from its binary, and this one draws the same shapes (soft dots, a voice ring, the head).
#import "SGRSpatialVoiceScene.h"
#import "SGRSpatialVoice.h"
#import "Redesigned/Kit/SGRTokens.h"
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>

SGRSpatialVoiceLook SGRSpatialVoiceLookMake(BOOL on, CGFloat distance, CGFloat room, CGFloat width, BOOL recenter) {
    return (SGRSpatialVoiceLook){ .on = on, .distance = distance, .room = room, .width = width, .recenter = recenter };
}

SGRSpatialVoiceLook SGRSpatialVoiceLookNow(void) {
    return SGRSpatialVoiceLookMake(SGRSpatialVoiceOn(), SGRSpatialVoiceDistance(), SGRSpatialVoiceRoom(),
                                  SGRSpatialVoiceWidth(), NO);
}

NSValue *SGRSpatialVoiceSpriteValue(SGRSpatialVoiceSprite sprite) {
    return [NSValue valueWithBytes:&sprite objCType:@encode(SGRSpatialVoiceSprite)];
}

SGRSpatialVoiceSprite SGRSpatialVoiceSpriteFromValue(NSValue *value) {
    SGRSpatialVoiceSprite sprite = {0};
    [value getValue:&sprite];
    return sprite;
}

static simd_float4 colour(UIColor *color, CGFloat alpha) {
    CGFloat r = 1, g = 1, b = 1, a = 1;
    [color getRed:&r green:&g blue:&b alpha:&a];
    return simd_make_float4((float)r, (float)g, (float)b, (float)(a * alpha));
}

#pragma mark - the simulation

@implementation SGRSpatialVoiceStage {
    CGFloat _headYaw, _turnTarget, _headSpeed, _cameraYaw, _time;
    float _shownVoice, _shownInstruments, _livePeak, _live;
    simd_float2 _levels;
    NSMutableArray<NSValue *> *_sprites;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _look = SGRSpatialVoiceLookMake(YES, 1.5, 0.2, 1, NO);
    _size = CGSizeMake(300, 120);
    _sprites = [NSMutableArray array];
    return self;
}

- (void)setVoice:(float)voice { _voice = MAX(0, MIN(1, voice)); }
- (void)setInstruments:(float)instruments { _instruments = MAX(0, MIN(1, instruments)); }

- (CGFloat)headYaw { return _headYaw; }
- (CGFloat)cameraYaw { return _cameraYaw; }
- (NSArray<NSValue *> *)sprites { return _sprites; }

- (void)turnBy:(CGFloat)radians { _turnTarget += radians; }

- (void)recenter {
    _turnTarget = 0;
    if (_reduceMotion) { _headYaw = 0; _headSpeed = 0; }
}

- (void)step:(CFTimeInterval)dt {
    dt = MAX(0, MIN(dt, 0.25));
    _time += dt;
    CGFloat follow = _reduceMotion ? 1 : MIN(1, dt * 12);
    CGFloat delta = _turnTarget - _headYaw;
    _headYaw += delta * follow;
    _headSpeed = delta;
    _cameraYaw = -_headYaw;

    float smooth = _reduceMotion ? 1 : MIN(1, (float)dt * 8);
    _shownVoice += (_voice - _shownVoice) * smooth;
    _shownInstruments += (_instruments - _shownInstruments) * smooth;
    _live += (_shownVoice - _live) * smooth;
    _livePeak = MAX(_live, _livePeak * (1 - 0.6f * (float)dt));
    _levels = simd_make_float2(_shownVoice, _shownInstruments);

    [self buildSprites];
}

- (void)buildSprites {
    [_sprites removeAllObjects];
    CGSize size = _size;
    if (size.width < 1 || size.height < 1) return;
    CGPoint middle = CGPointMake(size.width / 2, size.height * 0.62);
    // The voice stays in the world; the head turns, so it slides across the card and leaves the
    // middle as it would in the room.
    CGFloat relative = _headYaw;
    CGFloat reach = MIN(size.width, size.height) * 0.34;
    CGFloat near = MAX(0.35, MIN(1, 1.4 - _look.distance / 6));
    CGPoint voice = CGPointMake(middle.x - sin(relative) * reach, middle.y - cos(relative) * reach * 0.55 * near);
    CGFloat loud = MAX(_shownVoice, _livePeak);

    UIColor *accent = SGRAccent();
    // The glow under the voice, wider with the room setting.
    [self addAt:voice radius:16 + 26 * _look.room + 18 * loud kind:SGRSpatialVoiceKindDot
          color:colour(accent, 0.10 + 0.18 * loud)];
    [self addAt:voice radius:7 + 9 * loud kind:SGRSpatialVoiceKindVoice
          color:colour(accent, 0.55 + 0.45 * loud)];
    // The instruments spread to either side by the width setting, a step behind the voice.
    CGFloat spread = 12 + _look.width * MIN(size.width * 0.18, 40);
    for (NSInteger side = -1; side <= 1; side += 2) {
        CGPoint instrument = CGPointMake(voice.x + side * spread, voice.y + 9);
        [self addAt:instrument radius:4 + 3 * _shownInstruments kind:SGRSpatialVoiceKindInstrument
              color:colour(SGRTertiary(), 0.5 + 0.4 * _shownInstruments)];
    }
    // The listener, at the bottom of the card.
    CGPoint head = CGPointMake(size.width / 2, size.height * 0.8);
    [self addAt:head radius:10 kind:SGRSpatialVoiceKindHead color:colour(SGRSecondary(), 0.9)];
    // A small tick on the head's nose, so a turn reads.
    CGPoint nose = CGPointMake(head.x - sin(relative) * 12, head.y - cos(relative) * 5);
    [self addAt:nose radius:2 kind:SGRSpatialVoiceKindDot color:colour(SGRPrimary(), 0.8)];
}

- (void)addAt:(CGPoint)center radius:(CGFloat)radius kind:(SGRSpatialVoiceKind)kind color:(simd_float4)color {
    SGRSpatialVoiceSprite sprite = { .center = center, .radius = MAX(1, radius), .kind = kind,
        .red = color.x, .green = color.y, .blue = color.z, .alpha = color.w };
    [_sprites addObject:SGRSpatialVoiceSpriteValue(sprite)];
}

@end

#pragma mark - the GPU

// spour's default Spatial Voice shader. One instanced quad per sprite, drawn as a triangle strip;
// `kind` picks a soft dot, a voice ring or the head. Chroma's shader is not ported.
static NSString *const kSGRSpatialVoiceShader =
    @"#include <metal_stdlib>\n"
     "using namespace metal;\n"
     "struct Sprite { float2 center; float radius; float kind; float4 color; };\n"
     "struct Frame { float2 size; float pixel; };\n"
     "struct Fragment {\n"
     "    float4 position [[position]];\n"
     "    float2 local;\n"
     "    float radius [[flat]];\n"
     "    float kind [[flat]];\n"
     "    float4 color [[flat]];\n"
     "};\n"
     "vertex Fragment spriteVertex(uint v [[vertex_id]], uint i [[instance_id]],\n"
     "                             const device Sprite *sprites [[buffer(0)]],\n"
     "                             constant Frame &frame [[buffer(1)]]) {\n"
     "    Sprite s = sprites[i];\n"
     "    float2 corner = float2((v & 1) ? 1.0 : -1.0, (v & 2) ? 1.0 : -1.0) * (s.radius + frame.pixel);\n"
     "    float2 p = s.center + corner;\n"
     "    Fragment out;\n"
     "    out.position = float4(p.x / frame.size.x * 2 - 1, 1 - p.y / frame.size.y * 2, 0, 1);\n"
     "    out.local = corner;\n"
     "    out.radius = s.radius;\n"
     "    out.kind = s.kind;\n"
     "    out.color = s.color;\n"
     "    return out;\n"
     "}\n"
     "fragment half4 spriteFragment(Fragment in [[stage_in]]) {\n"
     "    float d = length(in.local);\n"
     "    float edge = saturate(in.radius - d + 0.5);\n"
     "    float t = d / max(in.radius, 0.001);\n"
     "    if (in.kind < 0.5) return half4(half4(in.color) * edge);\n"
     "    if (in.kind < 1.5) {\n"
     "        float ring = smoothstep(0.55, 0.75, t) * (1 - smoothstep(0.9, 1.0, t));\n"
     "        float core = 1 - smoothstep(0.0, 0.5, t);\n"
     "        return half4(half4(in.color) * (ring * 0.9 + core * 0.5) * edge);\n"
     "    }\n"
     "    if (in.kind < 2.5) return half4(half4(in.color) * edge * 0.8);\n"
     "    return half4(half4(in.color) * (1 - smoothstep(0.65, 1.0, t)) * edge);\n"
     "}\n";

typedef struct { simd_float2 center; float radius; float kind; simd_float4 color; } SGRSpatialVoiceGPUSprite;
typedef struct { simd_float2 size; float pixel; float pad; } SGRSpatialVoiceFrame;

@implementation SGRSpatialVoiceRenderer {
    id<MTLDevice> _device;
    id<MTLCommandQueue> _queue;
    id<MTLRenderPipelineState> _pipeline;
    id<MTLBuffer> _buffers[3];
    NSInteger _next;
    dispatch_semaphore_t _inFlight;
    CAMetalLayer *_layer;
}

- (instancetype)initWithLayer:(CAMetalLayer *)layer {
    if (!(self = [super init])) return nil;
    _layer = layer;
    _device = MTLCreateSystemDefaultDevice();
    if (!_device) return nil;
    _queue = [_device newCommandQueue];
    _inFlight = dispatch_semaphore_create(3);
    layer.device = _device;
    layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    layer.framebufferOnly = YES;

    NSError *error = nil;
    id<MTLLibrary> library = [_device newLibraryWithSource:kSGRSpatialVoiceShader options:nil error:&error];
    if (!library) {
        NSLog(@"[spotifyglass] spatial voice shader: %@", error.localizedDescription);
        return nil;
    }
    MTLRenderPipelineDescriptor *descriptor = [MTLRenderPipelineDescriptor new];
    descriptor.vertexFunction = [library newFunctionWithName:@"spriteVertex"];
    descriptor.fragmentFunction = [library newFunctionWithName:@"spriteFragment"];
    MTLRenderPipelineColorAttachmentDescriptor *attachment = descriptor.colorAttachments[0];
    attachment.pixelFormat = MTLPixelFormatBGRA8Unorm;
    attachment.blendingEnabled = YES;
    attachment.sourceRGBBlendFactor = MTLBlendFactorSourceAlpha;
    attachment.destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    attachment.sourceAlphaBlendFactor = MTLBlendFactorOne;
    attachment.destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    _pipeline = [_device newRenderPipelineStateWithDescriptor:descriptor error:&error];
    if (!_pipeline) {
        NSLog(@"[spotifyglass] spatial voice pipeline: %@", error.localizedDescription);
        return nil;
    }
    return self;
}

- (void)draw:(NSArray<NSValue *> *)sprites size:(CGSize)size pixel:(CGFloat)pixel accent:(UIColor *)accent {
    if (!_pipeline || !_layer || size.width < 1 || size.height < 1) return;
    if (dispatch_semaphore_wait(_inFlight, DISPATCH_TIME_NOW) != 0) return; // a frame is still in flight
    id<CAMetalDrawable> drawable = _layer.nextDrawable;
    if (!drawable) { dispatch_semaphore_signal(_inFlight); return; }

    NSUInteger count = sprites.count;
    NSUInteger length = MAX(1, count) * sizeof(SGRSpatialVoiceGPUSprite);
    id<MTLBuffer> buffer = _buffers[_next];
    if (!buffer || buffer.length < length) {
        buffer = [_device newBufferWithLength:length options:MTLResourceStorageModeShared];
        _buffers[_next] = buffer;
    }
    SGRSpatialVoiceGPUSprite *instances = buffer.contents;
    for (NSUInteger i = 0; i < count; i++) {
        SGRSpatialVoiceSprite sprite = SGRSpatialVoiceSpriteFromValue(sprites[i]);
        instances[i] = (SGRSpatialVoiceGPUSprite){ .center = simd_make_float2(sprite.center.x, sprite.center.y),
            .radius = (float)sprite.radius, .kind = (float)sprite.kind,
            .color = simd_make_float4((float)sprite.red, (float)sprite.green, (float)sprite.blue, (float)sprite.alpha) };
    }
    _next = (_next + 1) % 3;

    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = drawable.texture;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;

    id<MTLCommandBuffer> command = [_queue commandBuffer];
    [command addCompletedHandler:^(id<MTLCommandBuffer> done) { dispatch_semaphore_signal(self->_inFlight); }];
    id<MTLRenderCommandEncoder> encoder = [command renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:_pipeline];
    if (count) {
        SGRSpatialVoiceFrame frame = { .size = simd_make_float2(size.width, size.height), .pixel = (float)MAX(pixel, 1) };
        [encoder setVertexBuffer:buffer offset:0 atIndex:0];
        [encoder setVertexBytes:&frame length:sizeof(frame) atIndex:1];
        [encoder setFragmentBytes:&frame length:sizeof(frame) atIndex:0];
        [encoder drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:count];
    }
    [encoder endEncoding];
    [command presentDrawable:drawable];
    [command commit];
}

@end

#pragma mark - the scene

@implementation SGRSpatialVoiceTicker {
    CFTimeInterval _lastTime;
    CGFloat _lastPose;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _stage = [SGRSpatialVoiceStage new];
    _accent = SGRAccent();
    _visibleRect = CGRectNull;
    return self;
}

- (void)setPaused:(BOOL)paused {
    _paused = paused;
    if (!paused) _lastTime = 0;
}

- (void)tick:(CADisplayLink *)link {
    SGRSpatialVoiceScene *scene = self.scene;
    if (_paused || !scene || !scene.window) return;
    if (!CGRectIsNull(_visibleRect) && !CGRectIntersectsRect(_visibleRect, scene.bounds)) return;

    CFTimeInterval dt = _lastTime > 0 ? link.timestamp - _lastTime : link.duration;
    _lastTime = link.timestamp;
    dt = MAX(0, MIN(dt, 1.0 / 15));

    SGRSpatialVoiceLook look = _look ? _look() : SGRSpatialVoiceLookNow();
    _stage.look = look;
    _stage.reduceMotion = UIAccessibilityIsReduceMotionEnabled();
    if (look.recenter) [_stage recenter];
    if (_pose) {
        simd_float2 pose = _pose();
        CGFloat delta = pose.x - _lastPose;
        if (fabs(delta) > 0.0001) [_stage turnBy:delta];
        _lastPose = pose.x;
        _stage.voice = pose.y;
    }
    if (_levels) {
        simd_float2 levels = _levels();
        _stage.voice = levels.x;
        _stage.instruments = levels.y;
    }
    _stage.size = scene.bounds.size;
    [_stage step:dt];

    CGFloat scale = scene.window.screen.scale ?: UIScreen.mainScreen.scale;
    [_renderer draw:_stage.sprites size:scene.bounds.size pixel:scale accent:_accent];
}

@end

@implementation SGRSpatialVoiceScene {
    SGRSpatialVoiceTicker *_ticker;
    CADisplayLink *_link;
}

+ (Class)layerClass { return CAMetalLayer.class; }

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.userInteractionEnabled = YES;
    _ticker = [SGRSpatialVoiceTicker new];
    _ticker.scene = self;
    _accent = SGRAccent();
    _visibleRect = frame;
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
    [self addGestureRecognizer:pan];
    UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(recenter)];
    doubleTap.numberOfTapsRequired = 2;
    [self addGestureRecognizer:doubleTap];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(backgrounded:)
                                               name:UIApplicationDidEnterBackgroundNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(activated:)
                                               name:UIApplicationWillEnterForegroundNotification object:nil];
    return self;
}

- (void)dealloc { [_link invalidate]; [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)setAccent:(UIColor *)accent {
    _accent = accent ?: SGRAccent();
    _ticker.accent = _accent;
}

- (void)setPaused:(BOOL)paused {
    _paused = paused;
    _ticker.paused = paused;
}

- (void)setVisibleRect:(CGRect)visibleRect {
    _visibleRect = visibleRect;
    _ticker.visibleRect = visibleRect;
}

- (void)setLook:(SGRSpatialVoiceLook (^)(void))look { _look = [look copy]; _ticker.look = _look; }
- (void)setPose:(simd_float2 (^)(void))pose { _pose = [pose copy]; _ticker.pose = _pose; }
- (void)setLevels:(simd_float2 (^)(void))levels { _levels = [levels copy]; _ticker.levels = _levels; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    CGFloat scale = self.window.screen.scale ?: UIScreen.mainScreen.scale;
    layer.contentsScale = scale;
    layer.drawableSize = CGSizeMake(MAX(1, self.bounds.size.width * scale), MAX(1, self.bounds.size.height * scale));
    _ticker.visibleRect = self.visibleRect;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) {
        if (!_ticker.renderer) _ticker.renderer = [[SGRSpatialVoiceRenderer alloc] initWithLayer:(CAMetalLayer *)self.layer];
        if (!_link) {
            _link = [CADisplayLink displayLinkWithTarget:_ticker selector:@selector(tick:)];
            _link.preferredFramesPerSecond = 30;
            [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
        }
        _link.paused = self.paused;
    } else {
        [_link invalidate];
        _link = nil;
    }
}

- (void)backgrounded:(NSNotification *)note { _link.paused = YES; }
- (void)activated:(NSNotification *)note { _link.paused = self.paused; }

- (void)dragged:(UIPanGestureRecognizer *)gesture {
    CGFloat dx = [gesture translationInView:self].x;
    [gesture setTranslation:CGPointZero inView:self];
    [_ticker.stage turnBy:dx * 0.01];
}

- (void)refresh {
    _ticker.visibleRect = self.visibleRect;
    [_ticker.stage step:0];
}

- (void)recenter { [_ticker.stage recenter]; }

@end
