#import <Metal/Metal.h>
#import <simd/simd.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Visualizer/ShaderImages.h"
#import "PlayerInlineShader.h"
#import "PlayerDisc.h"

static const CFTimeInterval kTurnSeconds = 8;   // one turn of the record

#pragma mark - the metal layer

// Chroma's Disc.metal (Inline/Disc/Disc.metal), Uniforms field for field. A scratch metal build
// with __builtin_offsetof static_asserts pins rot 8, px 12, hasPrint 16, hasMap 20, seed 24,
// detail 28, backRect 32, backMix 48 and the size 64; the struct below repeats them.
typedef struct {
    simd_float2 light;     // 0
    float rot;             // 8
    float px;              // 12
    float hasPrint;        // 16
    float hasMap;          // 20
    float seed;            // 24
    float detail;          // 28
    simd_float4 backRect;  // 32
    float backMix;         // 48
    float pad0;            // 52
    float pad1;            // 56
    float pad2;            // 60
} SGRDiscUniforms;

_Static_assert(__builtin_offsetof(SGRDiscUniforms, rot) == 8, "SGRDiscUniforms.rot");
_Static_assert(__builtin_offsetof(SGRDiscUniforms, px) == 12, "SGRDiscUniforms.px");
_Static_assert(__builtin_offsetof(SGRDiscUniforms, hasPrint) == 16, "SGRDiscUniforms.hasPrint");
_Static_assert(__builtin_offsetof(SGRDiscUniforms, hasMap) == 20, "SGRDiscUniforms.hasMap");
_Static_assert(__builtin_offsetof(SGRDiscUniforms, seed) == 24, "SGRDiscUniforms.seed");
_Static_assert(__builtin_offsetof(SGRDiscUniforms, detail) == 28, "SGRDiscUniforms.detail");
_Static_assert(__builtin_offsetof(SGRDiscUniforms, backRect) == 32, "SGRDiscUniforms.backRect");
_Static_assert(__builtin_offsetof(SGRDiscUniforms, backMix) == 48, "SGRDiscUniforms.backMix");
_Static_assert(sizeof(SGRDiscUniforms) == 64, "SGRDiscUniforms size");

// The disc's metal look: Chroma's Disc program, fed the album artwork as its print. The artwork
// record underneath stays if the shader is missing or fails, so the viewer never goes blank.
@interface SGRDiscMetal : UIView
@property (nonatomic) simd_float2 tilt;
@property (nonatomic) float seed;
@property (nonatomic, readonly) BOOL drawing;
- (void)setArtwork:(UIImage *)artwork;
- (void)drawAtTurn:(float)turn;
@end

@implementation SGRDiscMetal {
    id<MTLDevice> _device;
    id<MTLCommandQueue> _queue;
    id<MTLRenderPipelineState> _pipeline;
    id<MTLTexture> _print, _empty;
    UIImage *_artwork;
    BOOL _drawn;
}

+ (Class)layerClass {
    return CAMetalLayer.class;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.userInteractionEnabled = NO;
    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    _device = MTLCreateSystemDefaultDevice();
    layer.device = _device;
    layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    layer.opaque = NO;
    layer.framebufferOnly = YES;
    _queue = [_device newCommandQueue];
    NSString *why = nil;
    id<MTLLibrary> library = SGRInlineShaderLibrary(_device, @"Disc/Disc.metal", &why);
    if (library) {
        _pipeline = SGRInlineShaderPipeline(_device, library, @"disc_vertex", @"disc_fragment",
                                           MTLPixelFormatBGRA8Unorm, SGRInlineBlendNone, &why);
    }
    if (!_pipeline) {
        SGLog(@"disc: Chroma's Disc shader is not available (%@); the artwork record stays", why ?: @"?");
    }
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
        width:1 height:1 mipmapped:NO];
    descriptor.usage = MTLTextureUsageShaderRead;
    _empty = [_device newTextureWithDescriptor:descriptor];
    uint8_t zero[4] = {0};
    [_empty replaceRegion:MTLRegionMake2D(0, 0, 1, 1) mipmapLevel:0 withBytes:zero bytesPerRow:4];
    return self;
}

- (BOOL)drawing { return _pipeline != nil && _drawn; }

- (void)setArtwork:(UIImage *)artwork {
    if (artwork == _artwork) return;
    _artwork = artwork;
    _print = nil;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat scale = self.window.screen.nativeScale ?: UIScreen.mainScreen.nativeScale;
    if (scale <= 0) scale = 2;
    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    layer.contentsScale = scale;
    CGSize size = CGSizeMake(MAX(1, self.bounds.size.width * scale), MAX(1, self.bounds.size.height * scale));
    if (!CGSizeEqualToSize(layer.drawableSize, size)) layer.drawableSize = size;
}

- (void)drawAtTurn:(float)turn {
    if (!_pipeline || self.hidden || self.bounds.size.width < 1) return;
    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    if (layer.drawableSize.width < 1 || layer.drawableSize.height < 1) {
        CGFloat scale = self.window.screen.nativeScale ?: UIScreen.mainScreen.nativeScale;
        if (scale <= 0) scale = 2;
        layer.drawableSize = CGSizeMake(MAX(1, self.bounds.size.width * scale), MAX(1, self.bounds.size.height * scale));
    }
    id<CAMetalDrawable> drawable = layer.nextDrawable;
    if (!drawable) return;
    if (!_print && _artwork) _print = SGShaderTextureFromImage(_device, _artwork, NO);
    SGRDiscUniforms u = {0};
    u.light = (simd_float2){0.55f + self.tilt.x * 0.3f, 0.6f + self.tilt.y * 0.3f};
    u.rot = turn;
    u.px = 2.0f / MAX(1.0f, (float)self.bounds.size.width);
    u.hasPrint = _print ? 1 : 0;
    u.hasMap = 0;
    u.seed = _seed;
    u.detail = 1;
    u.backRect = (simd_float4){0, 0, 1, 1};
    u.backMix = 0;
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = drawable.texture;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
    id<MTLCommandBuffer> buffer = [_queue commandBuffer];
    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:_pipeline];
    [encoder setFragmentBytes:&u length:sizeof u atIndex:0];
    [encoder setFragmentTexture:_print atIndex:0];
    [encoder setFragmentTexture:_empty atIndex:1];
    [encoder setFragmentTexture:_empty atIndex:2];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];
    [buffer presentDrawable:drawable];
    [buffer commit];
    _drawn = YES;
}

@end

#pragma mark - the record

@interface SGRDiscView : UIView
@property (nonatomic, strong) UIImage *print;
@property (nonatomic) float seed;
@property (nonatomic) CGPoint lean;
@property (nonatomic) BOOL followsTilt;
@property (nonatomic, readonly) BOOL sliding;
@property (nonatomic, readonly) BOOL tucked;
@property (nonatomic, readonly) CGRect shownRect;
@property (nonatomic, readonly) float turn;
- (void)setTuck:(CGPoint)tuck shown:(double)shown;
- (void)slideFrom:(double)from delay:(double)delay;
- (void)placeAt:(double)at;
@end

@interface SGRDiscTicker : NSObject
@property (nonatomic, weak) SGRDiscView *view;
- (void)tick:(CADisplayLink *)link;
@end

@implementation SGRDiscTicker
- (void)tick:(CADisplayLink *)link {
    [self.view setNeedsDisplay];
}
@end

@implementation SGRDiscView {
    UIView *_body;
    UIImageView *_picture;
    CALayer *_shadow;
    SGRDiscMetal *_metal;
    CADisplayLink *_link;
    SGRDiscTicker *_ticker;
    BOOL _motionOn, _followsTilt, _tucked;
    float _seed, _spin, _turn;
    double _shown, _slideFrom, _slideAt, _offset;
    CGPoint _tuck, _lean;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.userInteractionEnabled = NO;
    self.clipsToBounds = NO;
    _shadow = [CALayer layer];
    _shadow.shadowColor = UIColor.blackColor.CGColor;
    _shadow.shadowOpacity = 0.5;
    _shadow.shadowRadius = 18;
    _shadow.shadowOffset = CGSizeMake(0, 8);
    [self.layer addSublayer:_shadow];
    _body = [UIView new];
    _body.clipsToBounds = YES;
    [self addSubview:_body];
    _picture = [UIImageView new];
    _picture.contentMode = UIViewContentModeScaleAspectFill;
    [_body addSubview:_picture];
    _metal = [SGRDiscMetal new];
    _metal.userInteractionEnabled = NO;
    [self addSubview:_metal];
    _followsTilt = YES;
    _shown = 1;
    return self;
}

- (void)dealloc {
    [_link invalidate];
}

- (void)setPrint:(UIImage *)print {
    _print = print;
    _picture.image = print;
    [_metal setArtwork:print];
    [self setNeedsLayout];
}

- (void)setSeed:(float)seed {
    _seed = seed;
    _spin = seed;
    _metal.seed = seed;
    [self setNeedsLayout];
}

- (void)setLean:(CGPoint)lean {
    _lean = lean;
    // The shader's light is in disc space, y up; the pan's y is down.
    _metal.tilt = (simd_float2){(float)lean.x, (float)-lean.y};
}

- (void)setFollowsTilt:(BOOL)followsTilt {
    _followsTilt = followsTilt;
}

- (BOOL)sliding {
    return _slideAt > 0;
}

- (BOOL)tucked {
    return _tucked;
}

- (float)turn {
    return _turn;
}

- (CGRect)shownRect {
    return [self convertRect:self.bounds toView:self.window];
}

- (void)slideFrom:(double)from delay:(double)delay {
    _slideFrom = from;
    _slideAt = CACurrentMediaTime() + MAX(0, delay);
    _offset = from;
}

- (void)placeAt:(double)at {
    _offset = at;
    _slideAt = 0;
    [self setNeedsLayout];
}

- (void)setTuck:(CGPoint)tuck shown:(double)shown {
    _tuck = tuck;
    _shown = MAX(0, MIN(1, shown));
    _tucked = _shown < 0.999;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = MIN(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds));
    if (_slideAt > 0) {
        double t = MAX(0, MIN(1, (CACurrentMediaTime() - _slideAt) / 0.6));
        _offset = _slideFrom * (1 - t);
        if (t >= 1) _slideAt = 0;
    }
    CGRect body = CGRectMake((CGRectGetWidth(self.bounds) - side) / 2 + _tuck.x + _offset,
                             (CGRectGetHeight(self.bounds) - side) / 2 + _tuck.y, side, side);
    _body.frame = body;
    _body.layer.cornerRadius = side / 2;
    _picture.frame = _body.bounds;
    _metal.frame = body;
    _shadow.shadowPath = [UIBezierPath bezierPathWithOvalInRect:body].CGPath;
    CGFloat scale = 1 - 0.25 * (1 - _shown);
    _body.transform = CGAffineTransformConcat(CGAffineTransformMakeRotation(_turn), CGAffineTransformMakeScale(scale, scale));
    // The disc shader turns the print itself (u.rot), so the metal layer only takes the scale: its
    // light stays where the finger and the screen put it.
    _metal.transform = CGAffineTransformMakeScale(scale, scale);
    _picture.hidden = _metal.drawing;
    [_metal drawAtTurn:_turn];
}

- (void)drawNow {
    [self setNeedsLayout];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_link invalidate];
    _link = nil;
    if (!self.window) return;
    if (!_ticker) _ticker = [SGRDiscTicker new];
    _ticker.view = self;
    _link = [CADisplayLink displayLinkWithTarget:_ticker selector:@selector(tick:)];
    _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 120, 60);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    _motionOn = YES;
}

- (void)drawRect:(CGRect)rect {
    CFTimeInterval now = CACurrentMediaTime();
    if (_motionOn && now > 0) {
        _turn = (float)(fmod(now / kTurnSeconds, 1) * 2 * M_PI) + _spin;
        [self setNeedsLayout];
    }
}

- (BOOL)wantsTilt {
    return _followsTilt;
}

@end

#pragma mark - the viewer

@interface SGRDiscViewer : UIView
- (instancetype)initWithSource:(SGRDiscView *)source window:(UIWindow *)window;
- (void)open;
- (void)close;
@end

@interface SGRDiscViewerTicker : NSObject
@property (nonatomic, weak) SGRDiscViewer *viewer;
- (void)tick:(CADisplayLink *)link;
@end

@implementation SGRDiscViewerTicker
- (void)tick:(CADisplayLink *)link {
    (void)link;
}
@end

@implementation SGRDiscViewer {
    SGRDiscView *_source;
    UIView *_stage, *_holder;
    SGRDiscView *_disc;
    CADisplayLink *_link;
    SGRDiscViewerTicker *_ticker;
    UIPanGestureRecognizer *_pan;
    UIPinchGestureRecognizer *_pinch;
    UITapGestureRecognizer *_tap;
    CGFloat _zoom, _zoomStart;
    CGPoint _lean, _leanTarget;
}

- (instancetype)initWithSource:(SGRDiscView *)source window:(UIWindow *)window {
    self = [super initWithFrame:window.bounds];
    if (!self) return nil;
    _source = source;
    self.backgroundColor = [UIColor colorWithWhite:0 alpha:0.94];
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    _stage = [UIView new];
    _stage.frame = self.bounds;
    _stage.userInteractionEnabled = NO;
    [self addSubview:_stage];

    _holder = [UIView new];
    _holder.frame = self.bounds;
    [self addSubview:_holder];

    _disc = [[SGRDiscView alloc] initWithFrame:CGRectZero];
    _disc.print = source.print;
    _disc.seed = source.seed;
    [_holder addSubview:_disc];

    _tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped)];
    [self addGestureRecognizer:_tap];
    _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
    [self addGestureRecognizer:_pan];
    _pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(pinched:)];
    [self addGestureRecognizer:_pinch];
    _zoom = 1;
    self.accessibilityViewIsModal = YES;
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = @"Cover";
    self.accessibilityHint = @"Double tap to close";
    return self;
}

- (CGFloat)side {
    return MIN(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds)) * 0.82 * _zoom;
}

- (CGPoint)middle {
    return CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = [self side];
    _disc.frame = CGRectMake((CGRectGetWidth(self.bounds) - side) / 2, (CGRectGetHeight(self.bounds) - side) / 2, side, side);
    _disc.transform = CGAffineTransformMakeRotation(_lean.x * 0.2);
    _disc.lean = _lean;
}

- (void)open {
    _disc.transform = CGAffineTransformMakeScale(0.2, 0.2);
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0 options:0 animations:^{
        self->_disc.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)close {
    [UIView animateWithDuration:0.25 animations:^{
        self.alpha = 0;
        self->_disc.transform = CGAffineTransformMakeScale(0.3, 0.3);
    } completion:^(BOOL done) {
        [self removeFromSuperview];
    }];
}

- (void)tapped {
    [self close];
}

- (BOOL)accessibilityPerformEscape {
    [self close];
    return YES;
}

- (BOOL)accessibilityActivate {
    [self close];
    return YES;
}

- (void)panned:(UIPanGestureRecognizer *)pan {
    CGPoint move = [pan translationInView:self];
    if (pan.state == UIGestureRecognizerStateChanged) {
        _leanTarget = CGPointMake(MAX(-1, MIN(1, move.x / 200)), MAX(-1, MIN(1, move.y / 200)));
        _lean = _leanTarget;
        [self setNeedsLayout];
    } else if (pan.state == UIGestureRecognizerStateEnded && move.y > 120) {
        [self close];
    }
}

- (void)pinched:(UIPinchGestureRecognizer *)pinch {
    if (pinch.state == UIGestureRecognizerStateBegan) _zoomStart = _zoom;
    _zoom = MAX(0.6, MIN(2.2, _zoomStart * pinch.scale));
    [self setNeedsLayout];
}

@end

#pragma mark - opening

@interface SGRDiscOpener : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UIView *source;
@end

@implementation SGRDiscOpener
- (void)tapped:(UITapGestureRecognizer *)tap {
    SGRDiscOpenFrom(self.source);
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}
@end

static __weak SGRDiscViewer *sg_discViewer;

void SGRDiscAttachTo(UIView *source) {
    static char kOpenerKey;
    if (!source || objc_getAssociatedObject(source, &kOpenerKey)) return;
    SGRDiscOpener *opener = [SGRDiscOpener new];
    opener.source = source;
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:opener action:@selector(tapped:)];
    tap.numberOfTapsRequired = 2;
    tap.delegate = opener;
    [source addGestureRecognizer:tap];
    objc_setAssociatedObject(source, &kOpenerKey, opener, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

void SGRDiscOpenFrom(UIView *source) {
    if (!source || sg_discViewer) return;
    UIWindow *window = source.window;
    if (!window) return;
    SGRDiscView *disc = [SGRDiscView new];
    disc.print = SGRNowPlayingArtwork(NULL, NULL);
    SGRDiscViewer *viewer = [[SGRDiscViewer alloc] initWithSource:disc window:window];
    sg_discViewer = viewer;
    [window addSubview:viewer];
    [viewer open];
    SGLog(@"disc viewer: opened over %@", NSStringFromClass(window.class));
}
