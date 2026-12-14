// The redesign's lyrics shader view (LyricsShader.h): a Metal layer drawing a few document lines with
// the default lyrics shader, coloured by the accent and the look.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRAccent.h"
#import "Shared/Lyrics/LyricsDocument.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/Lyrics/LyricsProgram.h"
#import "Shared/Lyrics/LyricsRenderer.h"
#import "Shared/Lyrics/LyricsShaderLook.h"
#import "Shared/Lyrics/LyricsTextures.h"
#import "Shared/Shader/SGShaderCatalog.h"
#import "LyricsLook.h"
#import "LyricsShader.h"
#import "LyricsShaderStore.h"

SGRLyricsMode SGRLyricsModeNow(void) {
    NSInteger mode = SGInt(SGRKeyLyricsMode, SGRLyricsModeKaraoke);
    return mode == SGRLyricsModeFlow ? SGRLyricsModeFlow : SGRLyricsModeKaraoke;
}

NSString *SGRLyricsShaderNow(void) {
    NSString *identifier = [NSUserDefaults.standardUserDefaults stringForKey:SGRKeyLyricsShader];
    return identifier.length ? identifier : @"default";
}

static vector_float4 colorOf(UIColor *color) {
    CGFloat red = 1, green = 1, blue = 1, alpha = 1;
    if (![color getRed:&red green:&green blue:&blue alpha:&alpha]) {
        CGFloat white = 0;
        if ([color getWhite:&white alpha:&alpha]) red = green = blue = white;
    }
    return (vector_float4){(float)red, (float)green, (float)blue, (float)alpha};
}

@implementation SGRLyricsShaderView {
    id<MTLDevice> _device;
    id<MTLCommandQueue> _queue;
    SGLyrProgram *_program;
    SGLyrRenderer *_renderer;
    NSString *_shader;
    NSString *_problem;
    BOOL _flow;
}

+ (Class)layerClass { return CAMetalLayer.class; }

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.opaque = NO;
    self.userInteractionEnabled = NO;
    self.em = 24;
    // The catalog compiles on its own device; draw with that same one so its libraries are usable.
    _device = SGShaderCatalog.sharedCatalog.device ?: MTLCreateSystemDefaultDevice();
    _queue = [_device newCommandQueue];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh)
                                               name:SGRLyricsLookDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(shaderChanged)
                                               name:SGRLyricsShaderDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh)
                                               name:SGRLyricsShaderParamsDidChangeNotification object:nil];
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)setLines:(NSArray<SGLyrText *> *)lines {
    _lines = [lines copy];
    [self refresh];
}

- (void)setTime:(double)time {
    _time = time;
    [self refresh];
}

- (void)setEm:(double)em {
    _em = em > 0 ? em : 24;
    [self refresh];
}

- (void)setFlow:(BOOL)flow {
    _flow = flow;
    [self refresh];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self render];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self render];
}

- (void)refresh {
    [self render];
}

- (void)shaderChanged {
    _program = nil;
    _shader = nil;
    [self render];
}

// The catalog shader a lyrics identifier names: the default is Chroma's lyrics contract, `linemap`
// (kind "contract": ChromaLine and ChromaLyricsFrame, with the line and background passes as a
// pair), and any identifier the Chroma catalog knows is used as it is. The scene shaders whose
// descriptions mention lyrics (Cut, Poster) are full-screen treatments, not the word atlas
// contract, so they are not picked for the default.
static NSString *SGRLyricsCatalogName(NSString *identifier) {
    SGShaderCatalog *catalog = SGShaderCatalog.sharedCatalog;
    if (!identifier.length || [identifier isEqualToString:@"default"]) {
        return [catalog entryNamed:@"linemap"] ? @"linemap" : nil;
    }
    return [catalog entryNamed:identifier] ? identifier : nil;
}

// Builds the shader and the pipelines once, on the first draw that has a window. The source is the
// catalog's for a shader it carries, the installed one otherwise; a change drops the pipelines.
- (BOOL)prepare {
    NSString *identifier = SGRLyricsShaderNow();
    if (!(_shader == identifier || [_shader isEqualToString:identifier])) {
        _shader = [identifier copy];
        _program = nil;
    }
    if (_program) return YES;
    if (!_device || !_queue || !self.window) return NO;
    NSError *error = nil;
    NSString *catalogName = SGRLyricsCatalogName(_shader);
    id<MTLLibrary> library = catalogName ? [SGShaderCatalog.sharedCatalog libraryNamed:catalogName] : nil;
    if (library) {
        _program = [SGLyrProgram programWithDevice:_device library:library
                                            format:MTLPixelFormatBGRA8Unorm error:&error];
        if (!_program) SGLog(@"lyrics shader: %@ did not build (%@)", catalogName, SGShaderCatalog.sharedCatalog.lastError);
    } else if (catalogName) {
        SGLog(@"lyrics shader: %@ unavailable (%@)", catalogName, SGShaderCatalog.sharedCatalog.lastError);
    }
    if (!_program) {
        // The fallback: no catalog entry, or it did not compile, draws the mod's documented stand-in.
        NSString *source = catalogName ? SGLyrDefaultShaderSource() : [SGRLyricsShaderLibrary.shared sourceFor:_shader];
        library = [_device newLibraryWithSource:source options:nil error:&error];
        if (library) _program = [SGLyrProgram programWithDevice:_device library:library
                                                         format:MTLPixelFormatBGRA8Unorm error:&error];
    }
    if (!_program) {
        _problem = error.localizedDescription ?: @"the lyrics shader did not compile";
        SGLog(@"lyrics shader: %@", _problem);
        return NO;
    }
    _renderer = [[SGLyrRenderer alloc] initWithDevice:_device];
    return _renderer != nil;
}

- (void)render {
    if (![self prepare]) return;
    CGSize size = self.bounds.size;
    if (size.width < 1 || size.height < 1) return;
    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    CGFloat scale = self.window.screen.scale ?: UIScreen.mainScreen.scale;
    layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    layer.drawableSize = CGSizeMake(size.width * scale, size.height * scale);
    id<CAMetalDrawable> drawable = [layer nextDrawable];
    if (!drawable) return;

    // The look, read once into the shader's own object, is what the typesetter and the frame use.
    SGRLyricsLookValues look = SGRLyricsLookNow();
    NSString *shader = SGRLyricsShaderNow();
    UIColor *accent = SGRAccentColor() ?: UIColor.whiteColor;
    SGLyricsShaderLook *shaderLook = [SGLyricsShaderLook new];
    shaderLook.textSize = self.em;
    shaderLook.spacing = look.spacing;
    shaderLook.otherScale = look.otherScale;
    shaderLook.backing = look.backingScale;
    shaderLook.blur = look.blur;
    shaderLook.dim = look.dim;
    shaderLook.glow = look.glow;
    shaderLook.sung = accent;
    shaderLook.unsung = [UIColor.whiteColor colorWithAlphaComponent:0.45];
    shaderLook.accent = SGRLyricsShaderColor(shader, @"glowColor", accent);
    shaderLook.order = @[@(SGLyrPartLyrics), @(SGLyrPartPronunciation), @(SGLyrPartTranslation)];
    shaderLook.sweepsEstimates = SGFlag(SGKeyLyricsSimulateWords, NO);

    SGLyrManifest *manifest = [SGRLyricsShaderLibrary.shared shaderFor:shader].manifest ?: SGLyrDefaultManifest();
    SGLyrTypesetter *typesetter = [[SGLyrTypesetter alloc] initWithManifest:manifest em:shaderLook.textSize
        width:size.width - 32 order:shaderLook.order backing:shaderLook.backing];
    NSMutableArray<SGLyrBox *> *boxes = [NSMutableArray array];
    double total = 0;
    for (SGLyrText *text in self.lines) {
        SGLyrBox *box = [typesetter boxFor:text];
        if (!box.wordCount) continue;
        [boxes addObject:box];
        total += box.height;
    }
    // The lines stack down the middle of the view, one box after another.
    double top = MAX(4, (size.height - total) / 2);
    for (SGLyrBox *box in boxes) {
        SGLyrWordEntry *words = box.mutableWords;
        for (NSUInteger index = 0; index < box.wordCount; index++) words[index].y += top;
        top += box.height;
    }

    NSMutableArray<SGLyrTextures *> *atlas = [NSMutableArray array];
    for (SGLyrBox *box in boxes) {
        SGLyrTextures *textures = [SGLyrTextures texturesForBox:box typesetter:typesetter
                                                        device:_device texelsPerPoint:scale];
        if (textures) [atlas addObject:textures];
    }
    if (atlas.count != boxes.count) return;

    SGLyrFrame frame = {0};
    frame.size = (vector_float2){(float)size.width, (float)size.height};
    frame.time = (self.flow || SGRLyricsModeNow() == SGRLyricsModeFlow) ? 1e6 : (float)self.time;
    frame.sung = colorOf(shaderLook.sung);
    frame.unsung = colorOf(shaderLook.unsung);
    frame.glow = colorOf(shaderLook.accent);
    frame.glowAmount = (float)shaderLook.glow;
    frame.wave = (float)[SGRLyricsShaderParam(shader, @"waveAmount", @(look.wave)) doubleValue];
    frame.blur = (float)shaderLook.blur;
    frame.smoothness = (float)look.smoothness;
    frame.fade = (float)look.fade;
    frame.cascade = (float)look.cascade;
    frame.dim = (float)shaderLook.dim;
    frame.lift = (float)look.lift;
    frame.backingAlpha = (float)look.backingAlpha;
    frame.backingScale = (float)shaderLook.backing;

    id<MTLCommandBuffer> command = [_queue commandBuffer];
    [_renderer encode:command target:drawable.texture program:_program frame:&frame
                lines:boxes textures:atlas sound:NULL artwork:nil];
    [command presentDrawable:drawable];
    [command commit];
}

// Two short lines with word times, the first part sung, so the sweep and the backing vocal both show.
+ (NSArray<SGLyrText *> *)demoLines {
    SGLyrText *first = [SGLyrText new];
    first.start = 0;
    first.end = 2.4;
    first.words = @[
        [SGLyrWord wordWithText:@"We were" start:0 end:0.7],
        [SGLyrWord wordWithText:@"dancing" start:0.7 end:1.5],
        [SGLyrWord wordWithText:@"in the dark" start:1.5 end:2.4],
    ];
    SGLyrText *second = [SGLyrText new];
    second.start = 2.4;
    second.end = 4.6;
    second.words = @[
        [SGLyrWord wordWithText:@"and the" start:2.4 end:3.1],
        [SGLyrWord wordWithText:@"music" start:3.1 end:3.8],
        [SGLyrWord wordWithText:@"held us" start:3.8 end:4.6],
    ];
    second.translation = @"and the music held us";
    return @[first, second];
}

@end
