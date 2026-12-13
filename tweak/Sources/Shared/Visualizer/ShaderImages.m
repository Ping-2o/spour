#import "ShaderImages.h"

id<MTLTexture> SGShaderTextureFromImage(id<MTLDevice> device, UIImage *image, BOOL mips) {
    CGImageRef cgImage = image.CGImage;
    if (!device || !cgImage) return nil;
    size_t width = CGImageGetWidth(cgImage), height = CGImageGetHeight(cgImage);
    if (!width || !height) return nil;
    // Draw through a known format rather than trusting the source's: a texture wants its bytes in
    // one layout, and the image may be any colour space or bit depth at all.
    size_t bytesPerRow = width * 4;
    void *pixels = calloc(bytesPerRow, height);
    if (!pixels) return nil;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, width, height, 8, bytesPerRow, space,
                                                kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (!context) { free(pixels); return nil; }
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), cgImage);
    CGContextRelease(context);
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
        width:width height:height mipmapped:mips];
    descriptor.usage = MTLTextureUsageShaderRead;
    descriptor.storageMode = MTLStorageModeShared;
    id<MTLTexture> texture = [device newTextureWithDescriptor:descriptor];
    if (texture) [texture replaceRegion:MTLRegionMake2D(0, 0, width, height) mipmapLevel:0 withBytes:pixels bytesPerRow:bytesPerRow];
    free(pixels);
    return texture;
}

NSString *SGShaderImageCacheDirectory(void) {
    NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    return [caches stringByAppendingPathComponent:@"spotifyglass/shader-images"];
}

NSString *SGShaderImageCachePath(SGShaderImage *image) {
    NSString *name = image.sha256.length ? image.sha256 : image.identifier;
    return name.length ? [SGShaderImageCacheDirectory() stringByAppendingPathComponent:
                          [name stringByAppendingPathExtension:@"png"]] : nil;
}

@implementation SGShaderImageSet {
    id<MTLDevice> _device;
    NSMutableArray<SGShaderImageSlot *> *_slots;
    BOOL _drawing, _still, _stepped;
    NSUInteger _listed, _rest;
}

- (instancetype)initWithDevice:(id<MTLDevice>)device {
    if (!(self = [super init])) return nil;
    _device = device;
    _slots = [NSMutableArray array];
    return self;
}

- (void)dealloc { [self letGo]; }

- (id<MTLDevice>)device { return _device; }
- (NSArray<SGShaderImage *> *)images {
    NSMutableArray *images = [NSMutableArray array];
    for (SGShaderImageSlot *slot in _slots) if (slot.image) [images addObject:slot.image];
    return images;
}
- (BOOL)drawing { return _drawing; }
- (BOOL)still { return _still; }
- (void)setStill:(BOOL)still { _still = still; }

- (SGShaderImageSlot *)slotFor:(NSUInteger)index {
    while (_slots.count <= index) [_slots addObject:[SGShaderImageSlot new]];
    return _slots[index];
}

- (void)setImages:(NSArray<SGShaderImage *> *)images {
    _listed = images.count;
    _rest = 0;
    for (NSUInteger index = 0; index < _slots.count; index++) {
        SGShaderImageSlot *slot = _slots[index];
        SGShaderImage *wanted = index < images.count ? images[index] : nil;
        if (slot.image && wanted && [slot.image.identifier isEqualToString:wanted.identifier]) continue;
        if (!wanted) {
            slot.image = nil;
            slot.texture = nil;
            slot.ready = 0;
            slot.loading = slot.failed = NO;
            continue;
        }
        slot.image = wanted;
        slot.texture = nil;
        slot.ready = 0;
        slot.failed = wanted.problem.length > 0;
        slot.loading = NO;
    }
    [self load:images];
    [self restSoon];
}

- (void)load:(NSArray<SGShaderImage *> *)images {
    if (!_device) return;
    for (NSUInteger index = 0; index < images.count; index++) {
        SGShaderImage *image = images[index];
        SGShaderImageSlot *slot = [self slotFor:index];
        if (slot.loading || slot.texture || slot.failed) continue;
        if (!slot.image || ![slot.image.identifier isEqualToString:image.identifier]) {
            slot.image = image;
            slot.ready = 0;
        }
        if (image.problem.length) { slot.failed = YES; continue; }
        NSString *path = SGShaderImageCachePath(image);
        UIImage *loaded = path.length ? [UIImage imageWithContentsOfFile:path] : nil;
        if (!loaded) {
            slot.failed = YES;
            slot.image.problem = path.length ? @"the image has not been downloaded" : @"the image has no name";
            continue;
        }
        slot.loading = YES;
        slot.asks++;
        NSUInteger asks = slot.asks;
        BOOL mips = image.mips;
        __weak typeof(self) weak = self;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            id<MTLTexture> texture = SGShaderTextureFromImage(weak.device, loaded, mips);
            dispatch_async(dispatch_get_main_queue(), ^{
                SGShaderImageSet *strong = weak;
                if (!strong) return;
                SGShaderImageSlot *current = index < strong->_slots.count ? strong->_slots[index] : nil;
                current.loading = NO;
                // A newer ask for the same slot won: this texture is stale.
                if (!current || current.asks != asks) return;
                if (!texture) { current.failed = YES; return; }
                current.texture = texture;
                strong->_rest = 0;
                if (strong.changed) strong.changed();
            });
        });
    }
}

- (void)took:(id<MTLTexture>)texture forImage:(SGShaderImage *)image {
    if (!image || !texture) return;
    SGShaderImageSlot *slot = [self slotFor:image.slot];
    slot.image = image;
    slot.texture = texture;
    slot.failed = NO;
    slot.loading = NO;
    _rest = 0;
    if (self.changed) self.changed();
}

- (void)arrived:(SGShaderImage *)image {
    if (image) [self load:@[image]];
}

- (void)setDrawing:(BOOL)drawing {
    _drawing = drawing;
    if (!drawing) [self restSoon];
}

- (void)restSoon {
    if (_drawing || _still) return;
    _rest = 0;
}

- (void)memoryWarning { [self letGo]; }

- (void)letGo {
    for (SGShaderImageSlot *slot in _slots) {
        slot.texture = nil;
        slot.ready = 0;
        slot.loading = NO;
    }
}

- (id<MTLTexture>)textureForSlot:(NSUInteger)slot {
    return slot < _slots.count ? _slots[slot].texture : nil;
}

- (void)step:(float *)ready lowest:(float *)lowest dt:(double)dt {
    float low = 1;
    BOOL any = NO;
    for (SGShaderImageSlot *slot in _slots) {
        if (!slot.image) continue;
        float target = slot.texture ? 1 : 0;
        if (slot.ready < target) slot.ready = MIN(1, slot.ready + (float)(dt * 4));
        else if (slot.ready > target) slot.ready = MAX(0, slot.ready - (float)(dt * 2));
        if (slot.texture) { low = MIN(low, slot.ready); any = YES; }
    }
    if (ready) *ready = any ? low : 0;
    if (lowest) *lowest = low;
}

- (BOOL)settled {
    for (SGShaderImageSlot *slot in _slots) {
        if (!slot.image) continue;
        float target = slot.texture ? 1 : 0;
        if (fabsf(slot.ready - target) > 0.001f || slot.loading) return NO;
    }
    return YES;
}

- (BOOL)shown {
    for (SGShaderImageSlot *slot in _slots) if (slot.texture && slot.ready > 0.01f) return YES;
    return NO;
}
@end
