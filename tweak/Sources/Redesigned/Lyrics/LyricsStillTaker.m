// The still taker (LyricsStillTaker.h).
#import "Core/SGCore.h"
#import "Shared/Lyrics/LyricsDocument.h"
#import "Shared/Lyrics/LyricsProgram.h"
#import "Shared/Lyrics/LyricsRenderer.h"
#import "Shared/Lyrics/LyricsTextures.h"
#import "LyricsShader.h"
#import "LyricsShaderStore.h"
#import "LyricsStillTaker.h"

@implementation SGRLyricsShaderStillTaker {
    __weak UIView *_host;   // the taker is owned by the host's page, so it must not own the host back
    void (^_got)(SGLyricsShaderInfo *, UIImage *);
    NSMutableArray<SGLyricsShaderInfo *> *_queue;
    NSMutableSet<NSString *> *_asked;
    NSUInteger _turn;
    BOOL _paused, _running;
}

- (instancetype)initWithHost:(UIView *)host got:(void (^)(SGLyricsShaderInfo *, UIImage *))got {
    if (!(self = [super init])) return nil;
    _host = host;
    _got = [got copy];
    _queue = [NSMutableArray array];
    _asked = [NSMutableSet set];
    return self;
}

- (void)want:(SGLyricsShaderInfo *)info {
    if (!info.identifier.length || [_asked containsObject:info.identifier]) return;
    [_asked addObject:info.identifier];
    [_queue addObject:info];
    [self schedule];
}

- (void)pause { _paused = YES; }

- (void)resume {
    _paused = NO;
    [self schedule];
}

- (void)park {
    [_queue removeAllObjects];
    _host = nil;
}

// One render at a time, on the next run of the main loop: a host that asks while laying a cell out
// is not asked again in the middle of it.
- (void)schedule {
    if (_running || _paused || !_queue.count || !_host.window) return;
    _running = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        self->_running = NO;
        [self drawNext];
    });
}

- (void)drawNext {
    if (_paused || !_host.window || !_queue.count) return;
    SGLyricsShaderInfo *info = _queue.firstObject;
    [_queue removeObjectAtIndex:0];
    NSUInteger turn = ++_turn;
    UIImage *image = [self imageFor:info size:_host.bounds.size];
    [self took:info turn:turn];
    if (_got) _got(info, image);
    [self schedule];
}

- (void)took:(SGLyricsShaderInfo *)info turn:(NSUInteger)turn {
    SGLog(@"lyrics still: %@ (turn %lu)", info.identifier, (unsigned long)turn);
}

// Draws the demo lines of a shader into a texture and reads it back as an image.
- (UIImage *)imageFor:(SGLyricsShaderInfo *)info size:(CGSize)size {
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    if (!device || size.width < 8 || size.height < 8) return nil;
    NSError *error = nil;
    NSString *source = [SGRLyricsShaderLibrary.shared sourceFor:info.identifier];
    id<MTLLibrary> library = [device newLibraryWithSource:source options:nil error:&error];
    SGLyrProgram *program = library ? [SGLyrProgram programWithDevice:device library:library
                                                              format:MTLPixelFormatBGRA8Unorm error:&error] : nil;
    if (!program) {
        SGLog(@"lyrics still: %@: %@", info.identifier, error.localizedDescription);
        return nil;
    }
    SGLyrManifest *manifest = info.manifest ?: SGLyrDefaultManifest();
    SGLyrTypesetter *typesetter = [[SGLyrTypesetter alloc] initWithManifest:manifest em:16
        width:size.width - 12 order:@[@(SGLyrPartLyrics), @(SGLyrPartPronunciation), @(SGLyrPartTranslation)]
        backing:0.7];
    NSMutableArray<SGLyrBox *> *boxes = [NSMutableArray array];
    for (SGLyrText *text in [SGRLyricsShaderView demoLines]) {
        SGLyrBox *box = [typesetter boxFor:text];
        if (box.wordCount) [boxes addObject:box];
    }
    double total = 0;
    for (SGLyrBox *box in boxes) total += box.height;
    double top = MAX(4, (size.height - total) / 2);
    for (SGLyrBox *box in boxes) {
        SGLyrWordEntry *words = box.mutableWords;
        for (NSUInteger index = 0; index < box.wordCount; index++) words[index].y += top;
        top += box.height;
    }
    NSMutableArray<SGLyrTextures *> *textures = [NSMutableArray array];
    for (SGLyrBox *box in boxes) {
        SGLyrTextures *line = [SGLyrTextures texturesForBox:box typesetter:typesetter device:device texelsPerPoint:2];
        if (line) [textures addObject:line];
    }
    if (textures.count != boxes.count) return nil;

    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
        width:(NSUInteger)size.width height:(NSUInteger)size.height mipmapped:NO];
    descriptor.usage = MTLTextureUsageRenderTarget;
    descriptor.storageMode = MTLStorageModeShared;
    id<MTLTexture> target = [device newTextureWithDescriptor:descriptor];
    if (!target) return nil;

    SGLyrRenderer *renderer = [[SGLyrRenderer alloc] initWithDevice:device];
    SGLyrFrame frame = {0};
    frame.size = (vector_float2){(float)size.width, (float)size.height};
    frame.time = 1.2f;
    frame.sung = (vector_float4){1, 1, 1, 1};
    frame.unsung = (vector_float4){0.45f, 0.45f, 0.45f, 1};
    frame.glow = (vector_float4){0.3f, 0.9f, 0.4f, 1};
    frame.glowAmount = 0.35f;
    frame.backingAlpha = 0.6f;
    frame.backingScale = 0.7f;
    id<MTLCommandQueue> queue = [device newCommandQueue];
    id<MTLCommandBuffer> command = [queue commandBuffer];
    [renderer encode:command target:target program:program frame:&frame lines:boxes textures:textures sound:NULL artwork:nil];
    [command commit];
    [command waitUntilCompleted];

    NSUInteger bytesPerRow = target.width * 4;
    void *pixels = malloc(bytesPerRow * target.height);
    if (!pixels) return nil;
    [target getBytes:pixels bytesPerRow:bytesPerRow fromRegion:MTLRegionMake2D(0, 0, target.width, target.height) mipmapLevel:0];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, target.width, target.height, 8, bytesPerRow, space,
        kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
    CGImageRef cgImage = context ? CGBitmapContextCreateImage(context) : NULL;
    UIImage *image = cgImage ? [UIImage imageWithCGImage:cgImage scale:UIScreen.mainScreen.scale orientation:UIImageOrientationUp] : nil;
    if (cgImage) CGImageRelease(cgImage);
    if (context) CGContextRelease(context);
    CGColorSpaceRelease(space);
    free(pixels);
    return image;
}

@end
