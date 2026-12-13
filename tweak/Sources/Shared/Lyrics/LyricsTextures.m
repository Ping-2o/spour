// A line's textures (LyricsTextures.h): the word atlas drawn with Core Text, packed, and uploaded,
// plus the word records and the line's values.
#import "LyricsTextures.h"
#import "LyricsDocument.h"
#import <CoreText/CoreText.h>

// One distinct word bitmap: the text and part it stands for, the Core Text line that draws it, its
// size in points, and where it was packed in the atlas.
@interface SGLyrGlyphEntry : NSObject
@property (nonatomic, copy) NSString *key;
@property (nonatomic, strong) id line;   // CTLineRef
@property (nonatomic) CGSize size;
@property (nonatomic) double ascent, descent;
@property (nonatomic) CGRect rect;
@end

@implementation SGLyrGlyphEntry
@end

// The drawn atlases, by identity: the same words at the same sizes are drawn once.
static NSCache<NSString *, NSData *> *atlasCache(void) {
    static NSCache<NSString *, NSData *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [NSCache new];
        cache.countLimit = 24;
    });
    return cache;
}

@implementation SGLyrTextures {
    id<MTLTexture> _glyphs, _words, _data;
    CGRect _texRect;
    double _texelsPerPoint;
    unsigned long long _bytes;
    NSData *_glyphBytes, *_wordData;
}

- (id<MTLTexture>)glyphs { return _glyphs; }
- (id<MTLTexture>)words { return _words; }
- (id<MTLTexture>)data { return _data; }
- (CGRect)texRect { return _texRect; }
- (double)texelsPerPoint { return _texelsPerPoint; }
- (unsigned long long)bytes { return _bytes; }
- (NSData *)glyphBytes { return _glyphBytes; }
- (NSData *)wordData { return _wordData; }

- (instancetype)initWithGlyphs:(id<MTLTexture>)glyphs words:(id<MTLTexture>)words data:(id<MTLTexture>)data
                      texRect:(CGRect)texRect scale:(double)scale bytes:(unsigned long long)bytes
                         kept:(NSData *)kept {
    if (!(self = [super init])) return nil;
    _glyphs = glyphs;
    _words = words;
    _data = data;
    _texRect = texRect;
    _texelsPerPoint = scale;
    _bytes = bytes;
    _glyphBytes = kept;
    return self;
}

+ (NSString *)identityForBox:(SGLyrBox *)box typesetter:(SGLyrTypesetter *)typesetter scale:(double)scale {
    NSMutableString *identity = [NSMutableString stringWithFormat:@"%.2f|%.2f|", scale, typesetter.em];
    for (NSUInteger index = 0; index < box.wordCount; index++) {
        SGLyrWordEntry word = box.words[index];
        [identity appendFormat:@"%ld:%@;", (long)word.part, box.texts[index]];
    }
    return identity;
}

+ (instancetype)texturesForBox:(SGLyrBox *)box typesetter:(SGLyrTypesetter *)typesetter
                       device:(id<MTLDevice>)device texelsPerPoint:(double)scale {
    if (!box || !typesetter || !device || !box.wordCount) return nil;
    scale = scale > 0 ? scale : 2;

    // Every distinct word, drawn once, keyed by its part and the font that part is set in.
    NSMutableArray<SGLyrGlyphEntry *> *entries = [NSMutableArray array];
    NSMutableDictionary<NSString *, SGLyrGlyphEntry *> *byKey = [NSMutableDictionary dictionary];
    NSMutableArray<NSString *> *keys = [NSMutableArray arrayWithCapacity:box.wordCount];
    double tracking = typesetter.manifest.tracking;
    for (NSUInteger index = 0; index < box.wordCount; index++) {
        SGLyrWordEntry word = box.words[index];
        NSString *text = box.texts[index];
        SGLyrPart part = (SGLyrPart)MAX(0, word.part);
        UIFont *font = [typesetter fontOfSize:typesetter.em * [typesetter shareOf:part] secondary:part != SGLyrPartLyrics];
        NSString *key = [NSString stringWithFormat:@"%ld|%@|%.1f", (long)part, text, font.pointSize];
        SGLyrGlyphEntry *entry = byKey[key];
        if (!entry) {
            entry = [SGLyrGlyphEntry new];
            entry.key = key;
            NSAttributedString *string = [[NSAttributedString alloc] initWithString:text
                attributes:@{NSFontAttributeName: font, NSKernAttributeName: @(tracking)}];
            CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)string);
            CGFloat ascent = 0, descent = 0, leading = 0;
            double advance = CTLineGetTypographicBounds(line, &ascent, &descent, &leading);
            entry.line = (__bridge id)line;
            CFRelease(line);
            entry.size = CGSizeMake(ceil(advance), ceil(ascent + descent));
            entry.ascent = ascent;
            entry.descent = descent;
            byKey[key] = entry;
            [entries addObject:entry];
        }
        [keys addObject:key];
    }

    // Shelf packing, tallest first, one texel of padding around each word.
    NSArray<SGLyrGlyphEntry *> *sorted = [entries sortedArrayUsingComparator:^NSComparisonResult(SGLyrGlyphEntry *a, SGLyrGlyphEntry *b) {
        return a.size.height > b.size.height ? NSOrderedAscending : (a.size.height < b.size.height ? NSOrderedDescending : NSOrderedSame);
    }];
    double sheetWidth = 1024, widest = 0;
    for (SGLyrGlyphEntry *entry in sorted) widest = MAX(widest, ceil(entry.size.width * scale) + 2);
    sheetWidth = MAX(sheetWidth, widest);
    double x = 0, y = 0, shelf = 0;
    for (SGLyrGlyphEntry *entry in sorted) {
        CGFloat w = ceil(entry.size.width * scale) + 2, h = ceil(entry.size.height * scale) + 2;
        if (x + w > sheetWidth) { x = 0; y += shelf; shelf = 0; }
        entry.rect = CGRectMake(x, y, w, h);
        x += w;
        shelf = MAX(shelf, h);
    }
    NSUInteger width = (NSUInteger)MAX(1, sheetWidth), height = (NSUInteger)MAX(1, ceil(y + shelf));

    // The coverage, drawn once per identity and then taken from the cache.
    NSString *identity = [self identityForBox:box typesetter:typesetter scale:scale];
    NSData *kept = [atlasCache() objectForKey:identity];
    NSMutableData *buffer = [NSMutableData dataWithLength:width * height];
    if (kept) {
        [buffer setData:kept];
    } else {
        CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray();
        CGContextRef context = CGBitmapContextCreate(buffer.mutableBytes, width, height, 8, width, gray, (CGBitmapInfo)kCGImageAlphaNone);
        if (context) {
            CGContextSetGrayFillColor(context, 1, 1);
            CGContextSetAllowsAntialiasing(context, true);
            for (SGLyrGlyphEntry *entry in sorted) {
                CGContextSaveGState(context);
                CGContextTranslateCTM(context, CGRectGetMinX(entry.rect) + 1,
                                      CGRectGetMinY(entry.rect) + 1 + entry.ascent * scale);
                CGContextScaleCTM(context, scale, -scale);
                CGContextSetTextMatrix(context, CGAffineTransformIdentity);
                CGContextSetTextPosition(context, 0, 0);
                CTLineDraw((__bridge CTLineRef)entry.line, context);
                CGContextRestoreGState(context);
            }
            CGContextRelease(context);
        }
        CGColorSpaceRelease(gray);
        kept = [buffer copy];
        [atlasCache() setObject:kept forKey:identity];
    }

    MTLTextureDescriptor *atlasDescriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR8Unorm
        width:width height:height mipmapped:NO];
    atlasDescriptor.usage = MTLTextureUsageShaderRead;
    atlasDescriptor.storageMode = MTLStorageModeShared;
    id<MTLTexture> glyphs = [device newTextureWithDescriptor:atlasDescriptor];
    if (!glyphs) return nil;
    [glyphs replaceRegion:MTLRegionMake2D(0, 0, width, height) mipmapLevel:0 withBytes:buffer.bytes bytesPerRow:width];

    // The word records: atlas rect, frame and timing, three texels each.
    NSUInteger count = box.wordCount;
    NSUInteger texelsPerRow = MIN(3 * count, (NSUInteger)4096);
    NSUInteger rows = (3 * count + texelsPerRow - 1) / texelsPerRow;
    NSMutableData *wordFloats = [NSMutableData dataWithLength:texelsPerRow * rows * 4 * sizeof(float)];
    float *wordTexels = wordFloats.mutableBytes;
    NSMutableData *gpuData = [NSMutableData dataWithLength:count * sizeof(SGLyrWordGPU)];
    SGLyrWordGPU *gpu = gpuData.mutableBytes;
    for (NSUInteger index = 0; index < count; index++) {
        SGLyrWordEntry word = box.words[index];
        SGLyrGlyphEntry *entry = byKey[keys[index]];
        CGRect rect = entry.rect;
        vector_float4 uv = (vector_float4){0, 0, 0, 0};
        if (rect.size.width > 2 && rect.size.height > 2) {
            uv = (vector_float4){(float)((CGRectGetMinX(rect) + 1) / width), (float)((CGRectGetMinY(rect) + 1) / height),
                                 (float)(CGRectGetMaxX(rect) - 1) / width, (float)(CGRectGetMaxY(rect) - 1) / height};
        }
        NSUInteger base = index * 3;
        for (NSUInteger texel = 0; texel < 3; texel++) {
            NSUInteger slot = (base + texel) % texelsPerRow, row = (base + texel) / texelsPerRow;
            float *out = wordTexels + (row * texelsPerRow + slot) * 4;
            if (texel == 0) memcpy(out, &uv, 4 * sizeof(float));
            else if (texel == 1) { out[0] = (float)word.x; out[1] = (float)word.y; out[2] = (float)word.width; out[3] = (float)word.height; }
            else { out[0] = (float)word.start; out[1] = (float)word.end; out[2] = (float)word.part; out[3] = (float)word.index; }
        }
        gpu[index].frame = (vector_float4){(float)word.x, (float)word.y, (float)word.width, (float)word.height};
        gpu[index].uv = uv;
        gpu[index].timing = (vector_float4){(float)word.start, (float)word.end, (float)word.part, (float)word.index};
    }

    MTLTextureDescriptor *wordsDescriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float
        width:texelsPerRow height:rows mipmapped:NO];
    wordsDescriptor.usage = MTLTextureUsageShaderRead;
    wordsDescriptor.storageMode = MTLStorageModeShared;
    id<MTLTexture> words = [device newTextureWithDescriptor:wordsDescriptor];
    if (words) [words replaceRegion:MTLRegionMake2D(0, 0, texelsPerRow, rows) mipmapLevel:0 withBytes:wordTexels bytesPerRow:texelsPerRow * 4 * sizeof(float)];

    float lineValues[16] = {
        (float)box.align, (float)box.height, (float)box.inkX0, (float)box.inkX1,
        0, 0, (float)box.parts, box.isBreak ? 1 : 0,
        (float)typesetter.em, (float)typesetter.width, (float)typesetter.backing, (float)box.rowCount,
        (float)count, 0, 0, 0,
    };
    MTLTextureDescriptor *dataDescriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float
        width:4 height:1 mipmapped:NO];
    dataDescriptor.usage = MTLTextureUsageShaderRead;
    dataDescriptor.storageMode = MTLStorageModeShared;
    id<MTLTexture> data = [device newTextureWithDescriptor:dataDescriptor];
    if (data) [data replaceRegion:MTLRegionMake2D(0, 0, 4, 1) mipmapLevel:0 withBytes:lineValues bytesPerRow:4 * 4 * sizeof(float)];

    SGLyrTextures *textures = [[SGLyrTextures alloc] initWithGlyphs:glyphs words:words data:data
        texRect:CGRectMake(0, 0, x, height) scale:scale bytes:width * height kept:kept];
    textures->_wordData = [gpuData copy];
    return textures;
}

@end
