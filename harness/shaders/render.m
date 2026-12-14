// Chroma shader render harness (macOS, Metal).
//
// Compiles every .metal source in tweak/Resources/Chroma/Shaders for macOS at
// runtime (newLibraryWithSource:options:error:, like Chroma does on device),
// renders one fullscreen-triangle frame at 512x512 with synthetic inputs, reads
// it back and writes a PNG per shader into harness/shaders/out/.
//
// This is harness-only code: it reads the tweak's shader sources, never writes
// to them. See README.md.

#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>

static const int kSize = 512;
static NSString *gRoot = nil;      // repo root
static NSString *gOutDir = nil;     // harness/shaders/out

// ---------------------------------------------------------------------------
// Mark 1: a tiny MSL struct-layout reader
// ---------------------------------------------------------------------------

@interface Field : NSObject
@property (nonatomic, copy) NSString *type;
@property (nonatomic, copy) NSString *name;
@property (nonatomic) NSUInteger count;   // 0 = not an array
@end
@implementation Field
@end

@interface StructDef : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) NSArray<Field *> *fields;
@end
@implementation StructDef
@end

typedef struct { NSUInteger size; NSUInteger align; } SALayout;

static NSString *NormalizedType(NSString *type) {
    NSString *t = [type stringByReplacingOccurrencesOfString:@"metal::" withString:@""];
    return [t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
}

static BOOL BaseLayout(NSString *type, NSUInteger *size, NSUInteger *align) {
    NSString *t = NormalizedType(type);
    static NSDictionary<NSString *, NSArray<NSNumber *> *> *map;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map = @{
            @"char": @[@1, @1], @"bool": @[@1, @1], @"uchar": @[@1, @1],
            @"short": @[@2, @2], @"ushort": @[@2, @2], @"half": @[@2, @2],
            @"int": @[@4, @4], @"uint": @[@4, @4], @"float": @[@4, @4], @"half2": @[@4, @4],
            @"float2": @[@8, @8], @"int2": @[@8, @8], @"uint2": @[@8, @8], @"half4": @[@8, @8],
            @"float3": @[@16, @16], @"int3": @[@16, @16], @"uint3": @[@16, @16],
            @"float4": @[@16, @16], @"int4": @[@16, @16], @"uint4": @[@16, @16],
        };
    });
    NSArray *v = map[t];
    if (!v) return NO;
    *size = [v[0] unsignedIntegerValue];
    *align = [v[1] unsignedIntegerValue];
    return YES;
}

// Fills offsets (if non-nil) with one NSNumber per field.
static BOOL LayoutOfStruct(StructDef *def, NSDictionary<NSString *, StructDef *> *defs,
                           NSMutableDictionary<NSString *, NSValue *> *memo,
                           NSMutableArray<NSNumber *> *offsets);

static BOOL LayoutOfType(NSString *type, NSDictionary<NSString *, StructDef *> *defs,
                         NSMutableDictionary<NSString *, NSValue *> *memo,
                         NSUInteger *size, NSUInteger *align) {
    if (BaseLayout(type, size, align)) return YES;
    StructDef *def = defs[NormalizedType(type)];
    if (!def) return NO;
    if (!LayoutOfStruct(def, defs, memo, nil)) return NO;
    SALayout l;
    [memo[def.name] getValue:&l size:sizeof(l)];
    *size = l.size;
    *align = l.align;
    return YES;
}

static BOOL LayoutOfStruct(StructDef *def, NSDictionary<NSString *, StructDef *> *defs,
                           NSMutableDictionary<NSString *, NSValue *> *memo,
                           NSMutableArray<NSNumber *> *offsets) {
    NSValue *cached = memo[def.name];
    if (cached) {
        if (!offsets) return YES;
        // Recompute field offsets cheaply (only the size/align is memoized).
        SALayout l;
        [cached getValue:&l size:sizeof(l)];
        NSUInteger off = 0;
        for (Field *f in def.fields) {
            NSUInteger sz = 0, al = 0;
            if (!LayoutOfType(f.type, defs, memo, &sz, &al)) return NO;
            NSUInteger stride = f.count ? sz * f.count : sz;
            off = (off + al - 1) / al * al;
            [offsets addObject:@(off)];
            off += stride;
        }
        return YES;
    }
    SALayout l = {0, 1};
    NSUInteger off = 0;
    for (Field *f in def.fields) {
        NSUInteger sz = 0, al = 0;
        if (!LayoutOfType(f.type, defs, memo, &sz, &al)) return NO;
        NSUInteger stride = f.count ? sz * f.count : sz;
        off = (off + al - 1) / al * al;
        if (l.align < al) l.align = al;
        if (offsets) [offsets addObject:@(off)];
        off += stride;
    }
    l.size = (off + l.align - 1) / l.align * l.align;
    memo[def.name] = [NSValue valueWithBytes:&l objCType:@encode(SALayout)];
    return YES;
}

static NSDictionary<NSString *, StructDef *> *ParseStructs(NSString *source) {
    NSMutableDictionary *defs = [NSMutableDictionary dictionary];
    NSError *error = nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:
        @"struct\\s+([A-Za-z_]\\w*)\\s*\\{([^}]*)\\};" options:0 error:&error];
    for (NSTextCheckingResult *m in [re matchesInString:source options:0 range:NSMakeRange(0, source.length)]) {
        StructDef *def = [StructDef new];
        def.name = [source substringWithRange:[m rangeAtIndex:1]];
        NSString *body = [source substringWithRange:[m rangeAtIndex:2]];
        NSMutableArray *fields = [NSMutableArray array];
        for (NSString *chunk in [body componentsSeparatedByString:@";"]) {
            NSString *decl = chunk;
            NSRange comment = [decl rangeOfString:@"//"];
            if (comment.location != NSNotFound) decl = [decl substringToIndex:comment.location];
            decl = [decl stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (decl.length == 0) continue;
            NSRegularExpression *f = [NSRegularExpression regularExpressionWithPattern:
                @"^(.*?)\\s+([A-Za-z_]\\w*)\\s*(?:\\[\\s*(\\d+)\\s*\\])?$" options:0 error:&error];
            NSTextCheckingResult *fm = [f firstMatchInString:decl options:0 range:NSMakeRange(0, decl.length)];
            if (!fm) continue;
            Field *field = [Field new];
            field.type = [[decl substringWithRange:[fm rangeAtIndex:1]]
                stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            field.name = [decl substringWithRange:[fm rangeAtIndex:2]];
            if ([fm rangeAtIndex:3].location != NSNotFound)
                field.count = [[decl substringWithRange:[fm rangeAtIndex:3]] integerValue];
            [fields addObject:field];
        }
        def.fields = fields;
        defs[def.name] = def;
    }
    return defs;
}

// ---------------------------------------------------------------------------
// Mark 2: writing values into a laid-out struct
// ---------------------------------------------------------------------------

typedef NSDictionary<NSString *, id> *ValueMap;   // name -> NSArray<NSNumber *> or NSNumber

static NSArray<NSNumber *> *Vec4(float a, float b, float c, float d) {
    return @[@(a), @(b), @(c), @(d)];
}

static float NumberAt(NSArray<NSNumber *> *v, NSUInteger i) {
    return i < v.count ? v[i].floatValue : 0.0f;
}

@interface StructWriter : NSObject
@property (nonatomic, strong) NSDictionary<NSString *, StructDef *> *defs;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSValue *> *memo;
@end
@implementation StructWriter

- (NSUInteger)sizeOf:(NSString *)structName {
    StructDef *def = self.defs[structName];
    if (!def) return 0;
    if (!LayoutOfStruct(def, self.defs, self.memo, nil)) return 0;
    SALayout l;
    [self.memo[structName] getValue:&l size:sizeof(l)];
    return l.size;
}

// Fills the named struct into data at offset 0 (data must be sizeOf bytes).
- (void)fill:(NSString *)structName into:(NSMutableData *)data values:(ValueMap)values {
    StructDef *def = self.defs[structName];
    if (!def) return;
    NSMutableArray<NSNumber *> *offsets = [NSMutableArray array];
    if (!LayoutOfStruct(def, self.defs, self.memo, offsets)) return;
    if (getenv("CHROMA_DEBUG_LAYOUT")) {
        for (NSUInteger i = 0; i < def.fields.count; i++)
            fprintf(stderr, "  %s.%s @ %lu\n", structName.UTF8String,
                    def.fields[i].name.UTF8String, (unsigned long)offsets[i].unsignedIntegerValue);
    }
    uint8_t *p = data.mutableBytes;
    for (NSUInteger i = 0; i < def.fields.count; i++) {
        Field *f = def.fields[i];
        NSUInteger off = offsets[i].unsignedIntegerValue;
        [self writeField:f at:p + off values:values];
    }
}

- (void)writeField:(Field *)f at:(uint8_t *)p values:(ValueMap)values {
    NSString *t = NormalizedType(f.type);
    StructDef *nested = self.defs[f.type] ?: self.defs[t];
    if (nested) {
        // type_N is { float4 inner[N]; }
        Field *inner = nested.fields.firstObject;
        NSUInteger n = inner.count ? inner.count : 1;
        NSArray<NSNumber *> *special = values[f.name];
        for (NSUInteger i = 0; i < n; i++) {
            float row[4] = {0, 0, 0, 0};
            if ([f.name isEqualToString:@"key"]) {
                float palette[3][4] = {{0.95f, 0.8f, 0.25f, 1}, {0.25f, 0.55f, 0.95f, 1}, {0.9f, 0.3f, 0.45f, 1}};
                memcpy(row, palette[i % 3], sizeof(row));
            } else if ([f.name isEqualToString:@"paramSlots"] || [f.name isEqualToString:@"paramSlotsMore"]) {
                float slots[4][4] = {{0.5f, 0.5f, 0.5f, 0.5f}, {0.2f, 0.8f, 0.5f, 1},
                                     {1.0f, 0.0f, 0.5f, 0.5f}, {0.8f, 0.2f, 0.6f, 0.4f}};
                memcpy(row, slots[i % 4], sizeof(row));
            } else if ([f.name isEqualToString:@"lyricLines"]) {
                float lines[4][4] = {{0, 0, 0.0f, 4}, {0, 0, 0.8f, 6}, {0, 0, 0.9f, 5}, {0, 0, 1.0f, 7}};
                memcpy(row, lines[i % 4], sizeof(row));
            } else if ([f.name isEqualToString:@"lyricWords"]) {
                NSUInteger w = i % 24, rowIndex = i / 24;
                row[0] = w * 0.15f; row[1] = w * 0.15f + 0.12f;
                row[2] = 20.0f + rowIndex * 4 + w * 0.3f;
                row[3] = row[2] + 0.28f;
            } else if ([f.name isEqualToString:@"touches"] || [f.name isEqualToString:@"touchTimes"] ||
                       [f.name isEqualToString:@"elementStates"]) {
                row[0] = ([f.name isEqualToString:@"elementStates"] && i == 0) ? 1.0f : 0.0f;
            } else if ([f.name isEqualToString:@"elementRects"]) {
                // Tab-bar layout in normalized canvas coordinates: six tabs across the bottom.
                row[0] = (20.0f + (i % 6) * 82.0f) / kSize; row[1] = 0.84f;
                row[2] = 0.14f; row[3] = 0.14f;
            } else if ([f.name isEqualToString:@"labelRects"] || [f.name isEqualToString:@"labelSizes"] ||
                       [f.name isEqualToString:@"sightRects"] || [f.name isEqualToString:@"sightLines"] ||
                       [f.name isEqualToString:@"labelChars"]) {
                row[0] = (i % 4) * 0.1f; row[1] = i * 0.1f; row[2] = 0.05f; row[3] = 0.05f;
            } else if (special.count) {
                for (int k = 0; k < 4 && k < (int)special.count; k++) row[k] = NumberAt(special, k);
            } else {
                row[0] = 0.5f + 0.5f * sinf((float)i * 1.7f);
                row[1] = 0.5f + 0.5f * sinf((float)i * 2.3f + 1.0f);
                row[2] = 0.5f + 0.5f * sinf((float)i * 3.1f + 2.0f);
                row[3] = 1.0f;
            }
            memcpy(p + i * 16, row, 16);
        }
        return;
    }

    if ([t isEqualToString:@"char"] || [t isEqualToString:@"bool"] || [t isEqualToString:@"uchar"]) {
        return;   // padding and flags stay zero
    }
    NSArray<NSNumber *> *v = values[f.name];
    if ([v isKindOfClass:[NSNumber class]]) v = @[(NSNumber *)v];
    BOOL isInt = ([t isEqualToString:@"int"] || [t isEqualToString:@"uint"] ||
                  [t isEqualToString:@"int2"] || [t isEqualToString:@"uint2"] ||
                  [t isEqualToString:@"int3"] || [t isEqualToString:@"uint3"] ||
                  [t isEqualToString:@"int4"] || [t isEqualToString:@"uint4"]);
    NSUInteger components = 1;
    if ([t hasSuffix:@"2"]) components = 2;
    else if ([t hasSuffix:@"3"]) components = 3;
    else if ([t hasSuffix:@"4"]) components = 4;
    for (NSUInteger c = 0; c < components; c++) {
        if (isInt) {
            int32_t iv = v ? (int32_t)NumberAt(v, c) : 0;
            memcpy(p + c * 4, &iv, 4);
        } else {
            float fv = v ? NumberAt(v, c) : 0.0f;
            memcpy(p + c * 4, &fv, 4);
        }
    }
}

@end

// ---------------------------------------------------------------------------
// Mark 3: synthetic textures
// ---------------------------------------------------------------------------

static id<MTLTexture> MakeRGBA8(id<MTLDevice> device, int w, int h, int variant) {
    MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
                                                                                width:w height:h mipmapped:NO];
    d.usage = MTLTextureUsageShaderRead;
    d.storageMode = MTLStorageModeShared;
    id<MTLTexture> tex = [device newTextureWithDescriptor:d];
    uint8_t *px = calloc((size_t)w * h * 4, 1);
    for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
            float u = (float)x / (w - 1), v = (float)y / (h - 1);
            float r = 0, g = 0, b = 0, a = 1;
            float checker = (((x / 32) + (y / 32)) & 1) ? 1.0f : 0.75f;
            switch (variant) {
                case 0: // cover: warm gradient + checker
                    r = (0.25f + 0.75f * u) * checker;
                    g = (0.15f + 0.55f * v) * checker;
                    b = (0.75f - 0.45f * u) * checker;
                    { float dx = u - 0.5f, dy = v - 0.5f; float d = sqrtf(dx * dx + dy * dy);
                      if (d < 0.22f) { r = 0.95f; g = 0.85f; b = 0.55f; } }
                    break;
                case 1: // clip: cool gradient + diagonal stripes
                    r = 0.1f + 0.2f * u;
                    g = 0.35f + 0.55f * v;
                    b = 0.45f + 0.5f * (1 - u);
                    if (((int)((u + v) * 12) & 1)) { r += 0.18f; g += 0.18f; b += 0.18f; }
                    break;
                case 2: // state: swirl
                    r = 0.5f + 0.5f * sinf(u * 9.0f + v * 3.0f);
                    g = 0.5f + 0.5f * sinf(v * 8.0f + 1.5f);
                    b = 0.5f + 0.5f * sinf((u + v) * 7.0f + 3.0f);
                    break;
                case 3: { // logo: a bold rounded glyph with rainbow fill and a hollow counter
                    float dx = u - 0.5f, dy = v - 0.5f;
                    float qx = fabsf(dx) - 0.20f, qy = fabsf(dy) - 0.26f;
                    float outside = sqrtf(fmaxf(qx, 0) * fmaxf(qx, 0) + fmaxf(qy, 0) * fmaxf(qy, 0)) +
                                    fminf(fmaxf(qx, qy), 0) - 0.08f;
                    float hole = sqrtf(dx * dx + dy * dy) - 0.10f;
                    a = (outside < 0 && hole > 0) ? 1.0f : 0.0f;
                    float ang = atan2f(dy, dx) / 6.28318f + 0.5f;
                    r = 0.5f + 0.5f * sinf(ang * 6.28f);
                    g = 0.5f + 0.5f * sinf(ang * 6.28f + 2.1f);
                    b = 0.5f + 0.5f * sinf(ang * 6.28f + 4.2f);
                    break;
                }
                case 4: { // lyrics: 4 rows of word blocks, coverage in .x/.a
                    int row = y / (h / 4);
                    float rowv = (float)(y % (h / 4)) / (h / 4);
                    float xx = u * 20.0f;
                    int cell = (int)xx;
                    float within = xx - cell;
                    float width = 0.55f + 0.3f * sinf(cell * 1.7f + row);
                    float on = (within < width && rowv > 0.2f && rowv < 0.8f) ? 1.0f : 0.0f;
                    r = on; g = on * 0.85f; b = on * 0.95f; a = on;
                    break;
                }
                default: { // glyph atlas: horizontal text-like bars
                    int row = y / 32;
                    float rowv = (float)(y % 32) / 32.0f;
                    float on = (rowv > 0.25f && rowv < 0.75f && ((int)(u * 28) % 7) != 0) ? 1.0f : 0.0f;
                    r = on; g = on; b = on; a = on;
                    (void)row;
                    break;
                }
            }
            uint8_t *o = px + ((size_t)y * w + x) * 4;
            o[0] = (uint8_t)(fminf(fmaxf(r, 0), 1) * 255);
            o[1] = (uint8_t)(fminf(fmaxf(g, 0), 1) * 255);
            o[2] = (uint8_t)(fminf(fmaxf(b, 0), 1) * 255);
            o[3] = (uint8_t)(fminf(fmaxf(a, 0), 1) * 255);
        }
    }
    [tex replaceRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:0 withBytes:px bytesPerRow:(NSUInteger)w * 4];
    free(px);
    return tex;
}

// The state texture doubles as the previous frame and as a small record of bar
// geometry: row 0, texels 0..15 hold rings (centre, radius, intensity), colours
// and the glow. The gradient fills the rest so the state pass has something to
// read and the bar shaders have rings to light.
static id<MTLTexture> MakeState(id<MTLDevice> device) {
    MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
                                                                                width:kSize height:kSize mipmapped:NO];
    d.usage = MTLTextureUsageShaderRead;
    d.storageMode = MTLStorageModeShared;
    id<MTLTexture> tex = [device newTextureWithDescriptor:d];
    uint8_t *px = calloc((size_t)kSize * kSize * 4, 1);
    for (int y = 0; y < kSize; y++) {
        for (int x = 0; x < kSize; x++) {
            float u = (float)x / (kSize - 1), v = (float)y / (kSize - 1);
            float r = 0.5f + 0.5f * sinf(u * 9.0f + v * 3.0f);
            float g = 0.5f + 0.5f * sinf(v * 8.0f + 1.5f);
            float b = 0.5f + 0.5f * sinf((u + v) * 7.0f + 3.0f);
            uint8_t *o = px + ((size_t)y * kSize + x) * 4;
            o[0] = (uint8_t)(r * 255); o[1] = (uint8_t)(g * 255);
            o[2] = (uint8_t)(b * 255); o[3] = 255;
        }
    }
    uint8_t row0[16][4] = {0};
    for (int i = 7; i <= 12; i++) {
        // six rings sitting over the tabs
        float cx = 70.0f + (i - 7) * 75.0f, cy = kSize - 55.0f, radius = 42.0f, power = 1.0f;
        row0[i][0] = (uint8_t)cx; row0[i][1] = (uint8_t)cy;
        row0[i][2] = (uint8_t)radius; row0[i][3] = (uint8_t)(power * 255);
    }
    row0[13][0] = 255; row0[13][1] = 140; row0[13][2] = 60; row0[13][3] = 255;   // colour A
    row0[14][0] = 90; row0[14][1] = 160; row0[14][2] = 255; row0[14][3] = 255;   // colour B
    row0[15][0] = 255; row0[15][1] = 230; row0[15][2] = 8; row0[15][3] = 255;    // glow
    for (int i = 0; i < 16; i++) memcpy(px + i * 4, row0[i], 4);
    [tex replaceRegion:MTLRegionMake2D(0, 0, kSize, kSize) mipmapLevel:0
             withBytes:px bytesPerRow:(NSUInteger)kSize * 4];
    free(px);
    return tex;
}

static id<MTLTexture> MakeSound(id<MTLDevice> device, float energy) {
    MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Float
                                                                                width:256 height:2 mipmapped:NO];
    d.usage = MTLTextureUsageShaderRead;
    d.storageMode = MTLStorageModeShared;
    id<MTLTexture> tex = [device newTextureWithDescriptor:d];
    float rows[2][256];
    for (int i = 0; i < 256; i++) {
        float x = i / 255.0f;
        float spectrum = (expf(-x * 2.3f) * (0.55f + 0.45f * sinf(x * 40.0f + 0.5f)) +
                          0.15f * expf(-powf((x - 0.35f) * 8.0f, 2)) +
                          0.1f * expf(-powf((x - 0.7f) * 12.0f, 2))) * energy;
        rows[0][i] = fminf(fmaxf(spectrum, 0), 1);
        rows[1][i] = 0.5f + 0.45f * sinf(x * 18.85f) * energy;
    }
    [tex replaceRegion:MTLRegionMake2D(0, 0, 256, 2) mipmapLevel:0
             withBytes:rows bytesPerRow:256 * sizeof(float)];
    return tex;
}

static id<MTLTexture> MakeWord(id<MTLDevice> device) {
    MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Uint
                                                                                width:256 height:4 mipmapped:NO];
    d.usage = MTLTextureUsageShaderRead;
    d.storageMode = MTLStorageModeShared;
    id<MTLTexture> tex = [device newTextureWithDescriptor:d];
    uint32_t *px = calloc(256 * 4, sizeof(uint32_t));
    for (int y = 0; y < 4; y++)
        for (int x = 0; x < 256; x++) px[y * 256 + x] = (uint32_t)(x / 24);
    [tex replaceRegion:MTLRegionMake2D(0, 0, 256, 4) mipmapLevel:0
             withBytes:px bytesPerRow:256 * sizeof(uint32_t)];
    free(px);
    return tex;
}

static id<MTLTexture> MakeLineData(id<MTLDevice> device) {
    MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Float
                                                                                width:256 height:4 mipmapped:NO];
    d.usage = MTLTextureUsageShaderRead;
    d.storageMode = MTLStorageModeShared;
    id<MTLTexture> tex = [device newTextureWithDescriptor:d];
    float *px = calloc(256 * 4, sizeof(float));
    for (int x = 0; x < 256; x++) {
        // row 0: word glyph x0/x1/start/end, row 1: part data, rows 2/3: line rows
        px[0 * 256 + x] = x / 256.0f;
        px[1 * 256 + x] = x / 256.0f + 0.004f;
        px[0 * 256 + x] = 20.0f + x * 0.01f;
        px[1 * 256 + x] = 0.5f;
        px[2 * 256 + x] = 0.5f;
        px[3 * 256 + x] = 0.5f;
    }
    [tex replaceRegion:MTLRegionMake2D(0, 0, 256, 4) mipmapLevel:0
             withBytes:px bytesPerRow:256 * sizeof(float)];
    free(px);
    return tex;
}

// ---------------------------------------------------------------------------
// Mark 4: PNG output
// ---------------------------------------------------------------------------

static BOOL WritePNG(NSString *path, const uint8_t *rgba, int w, int h) {
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    NSData *data = [NSData dataWithBytes:rgba length:(NSUInteger)w * h * 4];
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)data);
    CGImageRef image = CGImageCreate(w, h, 8, 32, (size_t)w * 4, cs,
        kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder32Big, provider, NULL, false, kCGRenderingIntentDefault);
    BOOL ok = NO;
    if (image) {
        NSURL *url = [NSURL fileURLWithPath:path];
        CGImageDestinationRef dest = CGImageDestinationCreateWithURL((__bridge CFURLRef)url,
            CFSTR("public.png"), 1, NULL);
        if (dest) {
            CGImageDestinationAddImage(dest, image, NULL);
            ok = CGImageDestinationFinalize(dest);
            CFRelease(dest);
        }
        CGImageRelease(image);
    }
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(cs);
    return ok;
}

// ---------------------------------------------------------------------------
// Mark 5: Metal render
// ---------------------------------------------------------------------------

@class Runner;

@interface Feed : NSObject
+ (NSMutableDictionary *)frameValues;
+ (NSMutableDictionary *)lineValues;
@end
static NSMutableArray *gVariants = nil;

@interface Result : NSObject
@property (nonatomic, copy) NSString *shader;
@property (nonatomic, copy) NSString *pass;
@property (nonatomic) BOOL compiled;
@property (nonatomic) BOOL rendered;
@property (nonatomic) double nonBlack;   // fraction
@property (nonatomic) double mean;       // mean luminance
@property (nonatomic, copy) NSString *error;
@property (nonatomic, copy) NSString *file;
@end
@implementation Result
- (NSString *)tsv {
    return [NSString stringWithFormat:@"%@\t%@\t%@\t%@\t%.3f\t%.4f\t%@\t%@",
            self.shader, self.pass, self.compiled ? @"yes" : @"no",
            self.rendered ? @"yes" : @"no", self.nonBlack, self.mean,
            self.error.length ? [self.error stringByReplacingOccurrencesOfString:@"\t" withString:@" "] : @"-",
            self.file.length ? self.file : @"-"];
}
@end

@interface Runner : NSObject
@property (nonatomic, strong) id<MTLDevice> device;
@property (nonatomic, strong) id<MTLCommandQueue> queue;
@property (nonatomic, strong) id<MTLLibrary> library;
@property (nonatomic, strong) NSDictionary<NSString *, id<MTLTexture>> *textures;
@end

@implementation Runner

- (instancetype)init {
    self = [super init];
    _device = MTLCreateSystemDefaultDevice();
    if (_device) _queue = [_device newCommandQueue];
    return self;
}

- (NSDictionary<NSString *, id<MTLTexture>> *)makeTextures {
    id<MTLDevice> d = self.device;
    return @{
        @"cover": MakeRGBA8(d, kSize, kSize, 0),
        @"clip": MakeRGBA8(d, kSize, kSize, 1),
        @"state": MakeState(d),
        @"logo": MakeRGBA8(d, kSize, kSize, 3),
        @"lyrics": MakeRGBA8(d, kSize, kSize, 4),
        @"glyph": MakeRGBA8(d, kSize, kSize, 5),
        @"sound": MakeSound(d, 0.85f),
        @"soundQuiet": MakeSound(d, 0.2f),
        @"word": MakeWord(d),
        @"lineData": MakeLineData(d),
    };
}

// slot -> texture key for the main pass
- (NSString *)textureKeyForSlot:(NSUInteger)slot type:(NSString *)type linePass:(BOOL)linePass {
    if ([type containsString:@"uint"]) return @"word";
    if (linePass) {
        if (slot == 0) return @"glyph";
        if (slot == 1) return @"word";
        if (slot == 2) return @"lineData";
    }
    switch (slot) {
        case 0: return @"cover";
        case 1: return @"clip";
        case 2: return @"lineData";
        case 3: return @"sound";
        case 5: return @"lyrics";
        case 6: return @"state";
        case 10: return @"logo";
        default: return @"cover";
    }
}

- (NSDictionary<NSNumber *, NSString *> *)textureSlotsInSource:(NSString *)source {
    NSMutableDictionary *slots = [NSMutableDictionary dictionary];
    NSError *error = nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:
        @"texture2d<([^>]*)>[^;\\n]*?\\[\\[texture\\((\\d+)\\)\\]\\]" options:0 error:&error];
    for (NSTextCheckingResult *m in [re matchesInString:source options:0 range:NSMakeRange(0, source.length)]) {
        NSString *type = [source substringWithRange:[m rangeAtIndex:1]];
        NSInteger slot = [[source substringWithRange:[m rangeAtIndex:2]] integerValue];
        slots[@(slot)] = type;
    }
    return slots;
}

- (NSString *)firstFunctionOfKind:(NSString *)kind in:(NSString *)source {
    NSError *error = nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:
        [NSString stringWithFormat:@"(?m)^%@\\s+\\w+\\s+(\\w+)\\(", kind] options:0 error:&error];
    NSTextCheckingResult *m = [re firstMatchInString:source options:0 range:NSMakeRange(0, source.length)];
    return m ? [source substringWithRange:[m rangeAtIndex:1]] : nil;
}

- (BOOL)hasFunction:(NSString *)name in:(NSString *)source {
    NSError *error = nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:
        [NSString stringWithFormat:@"(?m)^(vertex|fragment)\\s+\\w+\\s+%@\\s*\\(", name] options:0 error:&error];
    return [re firstMatchInString:source options:0 range:NSMakeRange(0, source.length)] != nil;
}

- (Result *)renderShader:(NSString *)name manifestEntry:(NSDictionary *)entry {
    Result *result = [Result new];
    result.shader = name;
    result.pass = @"main";

    NSString *path = [gRoot stringByAppendingPathComponent:
        [NSString stringWithFormat:@"tweak/Resources/Chroma/Shaders/%@.metal", name]];
    NSError *readError = nil;
    NSString *source = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:&readError];
    if (!source) {
        result.error = [NSString stringWithFormat:@"cannot read %@: %@", path, readError.localizedDescription];
        return result;
    }

    // Compile: Chroma passes nil options except on the lyrics path (linemap), where it sets 2.4.
    MTLLanguageVersion wanted = [name isEqualToString:@"linemap"] ? MTLLanguageVersion2_4 : MTLLanguageVersion2_0;
    MTLLanguageVersion tried[2] = {wanted, wanted == MTLLanguageVersion2_4 ? MTLLanguageVersion2_0 : MTLLanguageVersion2_4};
    id<MTLLibrary> library = nil;
    NSError *error = nil;
    for (int attempt = 0; attempt < 2 && !library; attempt++) {
        MTLCompileOptions *options = [MTLCompileOptions new];
        options.languageVersion = tried[attempt];
        error = nil;
        library = [self.device newLibraryWithSource:source options:options error:&error];
        if (library && attempt > 0) {
            result.error = @"compiled only with metal2.4";
        }
    }
    if (!library) {
        result.error = error.localizedDescription ?: @"compile failed";
        return result;
    }
    result.compiled = YES;
    self.library = library;

    NSDictionary<NSString *, StructDef *> *defs = ParseStructs(source);
    StructWriter *writer = [StructWriter new];
    writer.defs = defs;
    writer.memo = [NSMutableDictionary dictionary];

    // Frame uniform (buffer 0).
    NSString *frameStruct = defs[@"ChromaFrame"] ? @"ChromaFrame" : (defs[@"ChromaLyricsFrame"] ? @"ChromaLyricsFrame" : nil);
    NSMutableData *frame = [NSMutableData dataWithLength:MAX([writer sizeOf:frameStruct ?: @""], (NSUInteger)16)];
    if (frameStruct) {
        NSMutableDictionary *values = [Feed frameValues];
        values[@"resolution"] = Vec4(kSize, kSize, 0, 0);
        values[@"viewSize"] = Vec4(kSize, kSize, 0, 0);
        [writer fill:frameStruct into:frame values:values];
    }

    // Line uniform (buffer 1, linemap only).
    NSMutableData *line = nil;
    if (defs[@"ChromaLine"]) {
        line = [NSMutableData dataWithLength:[writer sizeOf:@"ChromaLine"]];
        [writer fill:@"ChromaLine" into:line values:[Feed lineValues]];
    }

    // Choose passes: the main fragment, plus the state and line entry points when present.
    NSMutableArray<NSDictionary *> *passes = [NSMutableArray array];
    if ([self hasFunction:@"chromaFragment" in:source] && [self hasFunction:@"chromaVertex" in:source]) {
        [passes addObject:@{@"pass": @"main", @"v": @"chromaVertex", @"f": @"chromaFragment"}];
    } else if ([self hasFunction:@"chromaBackgroundFragment" in:source]) {
        [passes addObject:@{@"pass": @"main", @"v": @"chromaBackgroundVertex", @"f": @"chromaBackgroundFragment"}];
    } else if ([self hasFunction:@"chromaLineFragment" in:source]) {
        [passes addObject:@{@"pass": @"main", @"v": @"chromaLineVertex", @"f": @"chromaLineFragment"}];
    }
    if ([self hasFunction:@"chromaStateFragment" in:source]) {
        [passes addObject:@{@"pass": @"state", @"v": @"chromaVertex", @"f": @"chromaStateFragment"}];
    }
    if ([self hasFunction:@"chromaLineFragment" in:source] && ![passes.firstObject[@"f"] isEqualToString:@"chromaLineFragment"]) {
        [passes addObject:@{@"pass": @"line", @"v": @"chromaLineVertex", @"f": @"chromaLineFragment"}];
    }
    // A second main frame with different time/params for the scene shaders.
    NSString *kind = entry[@"kind"];
    if ([kind isEqualToString:@"scene"] && passes.count) {
        [passes addObject:@{@"pass": @"alt", @"v": passes[0][@"v"], @"f": passes[0][@"f"]}];
    }
    // The bar shaders draw different layers: 0 behind the glass, 1 the glass, 2 the front.
    BOOL hasBarLayer = [defs[@"ChromaFrame"].fields valueForKey:@"name"] &&
        [[defs[@"ChromaFrame"].fields valueForKey:@"name"] containsObject:@"barLayer"];
    if (hasBarLayer) {
        for (int layer = 0; layer <= 3; layer++) {
            if (layer == 1) continue;
            [passes addObject:@{@"pass": [NSString stringWithFormat:@"layer%d", layer],
                                @"v": @"chromaVertex", @"f": @"chromaFragment"}];
        }
    }

    NSDictionary<NSNumber *, NSString *> *slots = [self textureSlotsInSource:source];

    for (NSDictionary *pass in passes) {
        BOOL linePass = [pass[@"f"] isEqualToString:@"chromaLineFragment"];
        BOOL alt = [pass[@"pass"] isEqualToString:@"alt"];
        Result *r = [Result new];
        r.shader = name;
        r.compiled = YES;
        r.pass = pass[@"pass"];
        NSMutableData *frameForPass = [frame mutableCopy];
        if (alt) [self mutateFrame:frameForPass struct:frameStruct writer:writer];
        if ([pass[@"pass"] hasPrefix:@"layer"])
            [self setField:@"barLayer" inFrame:frameForPass struct:frameStruct writer:writer
                     value:(float)[[pass[@"pass"] substringFromIndex:5] intValue]];
        [self runPass:r pass:pass[@"pass"] vertex:pass[@"v"] fragment:pass[@"f"]
                source:source frame:frameForPass line:line slots:slots linePass:linePass];
        // accumulate into the summary result and also report variants separately
        if ([pass[@"pass"] isEqualToString:@"main"]) {
            result.rendered = r.rendered;
            result.nonBlack = r.nonBlack;
            result.mean = r.mean;
            result.file = r.file;
            if (r.error.length) result.error = r.error;
        } else {
            [gVariants addObject:r];
        }
    }
    return result;
}

- (void)setField:(NSString *)fieldName inFrame:(NSMutableData *)frame struct:(NSString *)frameStruct
          writer:(StructWriter *)writer value:(float)value {
    StructDef *def = writer.defs[frameStruct];
    if (!def) return;
    NSMutableArray<NSNumber *> *offsets = [NSMutableArray array];
    if (!LayoutOfStruct(def, writer.defs, writer.memo, offsets)) return;
    for (NSUInteger i = 0; i < def.fields.count; i++) {
        if (![def.fields[i].name isEqualToString:fieldName]) continue;
        uint8_t *p = frame.mutableBytes;
        NSUInteger off = offsets[i].unsignedIntegerValue;
        if ([NormalizedType(def.fields[i].type) isEqualToString:@"int"]) {
            int32_t iv = (int32_t)value;
            memcpy(p + off, &iv, 4);
        } else {
            memcpy(p + off, &value, 4);
        }
    }
}

- (void)mutateFrame:(NSMutableData *)frame struct:(NSString *)frameStruct writer:(StructWriter *)writer {
    if (!frameStruct) return;
    StructDef *def = writer.defs[frameStruct];
    NSMutableArray<NSNumber *> *offsets = [NSMutableArray array];
    if (!LayoutOfStruct(def, writer.defs, writer.memo, offsets)) return;
    uint8_t *p = frame.mutableBytes;
    for (NSUInteger i = 0; i < def.fields.count; i++) {
        Field *f = def.fields[i];
        NSUInteger off = offsets[i].unsignedIntegerValue;
        if ([f.name isEqualToString:@"paramSlots"] || [f.name isEqualToString:@"paramSlotsMore"]) {
            float slots[4][4] = {{1, 0, 0.5f, 1}, {0.5f, 0.5f, 0.5f, 0.5f},
                                 {0.2f, 0.8f, 0.5f, 1}, {0, 1, 0.5f, 0.5f}};
            memcpy(p + off, slots, sizeof(slots));
            continue;
        }
        if (![f.name isEqualToString:@"time"] && ![f.name isEqualToString:@"position"] &&
            ![f.name isEqualToString:@"progress"]) continue;
        float v = [f.name isEqualToString:@"time"] ? 9.0f : [f.name isEqualToString:@"position"] ? 90.0f : 0.5f;
        memcpy(p + off, &v, 4);
    }
}

- (void)runPass:(Result *)result pass:(NSString *)passName vertex:(NSString *)vertexName
       fragment:(NSString *)fragmentName source:(NSString *)source frame:(NSData *)frameData
           line:(NSData *)lineData slots:(NSDictionary<NSNumber *, NSString *> *)slots
       linePass:(BOOL)linePass {
    result.file = [gOutDir stringByAppendingPathComponent:
        [NSString stringWithFormat:@"%@%@.png", result.shader,
            [passName isEqualToString:@"main"] ? @"" : [@"-" stringByAppendingString:passName]]];

    id<MTLFunction> vf = [self libraryFunction:vertexName source:source];
    id<MTLFunction> ff = [self libraryFunction:fragmentName source:source];
    if (!vf || !ff) { result.error = @"entry point not found"; return; }

    MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
    pd.vertexFunction = vf;
    pd.fragmentFunction = ff;
    pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
    NSError *error = nil;
    id<MTLRenderPipelineState> pso = [self.device newRenderPipelineStateWithDescriptor:pd error:&error];
    if (!pso) { result.error = error.localizedDescription ?: @"pipeline failed"; return; }

    MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
                                                                                 width:kSize height:kSize mipmapped:NO];
    td.usage = MTLTextureUsageRenderTarget;
    td.storageMode = MTLStorageModePrivate;
    id<MTLTexture> target = [self.device newTextureWithDescriptor:td];
    id<MTLBuffer> readback = [self.device newBufferWithLength:(NSUInteger)kSize * kSize * 4
                                                      options:MTLResourceStorageModeShared];

    MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
    rp.colorAttachments[0].texture = target;
    rp.colorAttachments[0].loadAction = MTLLoadActionClear;
    rp.colorAttachments[0].storeAction = MTLStoreActionStore;
    rp.colorAttachments[0].clearColor = getenv("CHROMA_DEBUG_CLEAR")
        ? MTLClearColorMake(0, 1, 0, 1) : MTLClearColorMake(0, 0, 0, 0);

    id<MTLCommandBuffer> cb = [self.queue commandBuffer];
    id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:rp];
    [enc setRenderPipelineState:pso];
    if (frameData.length) {
        [enc setVertexBytes:frameData.bytes length:frameData.length atIndex:0];
        [enc setFragmentBytes:frameData.bytes length:frameData.length atIndex:0];
    }
    if (linePass && lineData.length) {
        [enc setVertexBytes:lineData.bytes length:lineData.length atIndex:1];
        [enc setFragmentBytes:lineData.bytes length:lineData.length atIndex:1];
    }
    for (NSNumber *slot in slots) {
        NSString *key = [self textureKeyForSlot:slot.unsignedIntegerValue type:slots[slot] linePass:linePass];
        [enc setFragmentTexture:self.textures[key] atIndex:slot.unsignedIntegerValue];
    }
    [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [enc endEncoding];

    id<MTLBlitCommandEncoder> blit = [cb blitCommandEncoder];
    [blit copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0)
               sourceSize:MTLSizeMake(kSize, kSize, 1) toBuffer:readback destinationOffset:0
              destinationBytesPerRow:(NSUInteger)kSize * 4 destinationBytesPerImage:(NSUInteger)kSize * kSize * 4];
    [blit endEncoding];
    [cb commit];
    [cb waitUntilCompleted];
    if (cb.error) { result.error = cb.error.localizedDescription ?: @"command buffer failed"; return; }

    const uint8_t *px = readback.contents;
    NSUInteger nonBlack = 0;
    double sum = 0;
    for (NSUInteger i = 0; i < (NSUInteger)kSize * kSize; i++) {
        uint8_t r = px[i * 4], g = px[i * 4 + 1], b = px[i * 4 + 2];
        if (r > 3 || g > 3 || b > 3) nonBlack++;
        sum += (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0;
    }
    result.nonBlack = (double)nonBlack / (kSize * kSize);
    result.mean = sum / (kSize * kSize);
    result.rendered = YES;
    // For "non-black" proof, alpha is ignored (written as RGBX).
    if (!WritePNG(result.file, px, kSize, kSize)) result.error = @"PNG write failed";
}

- (id<MTLFunction>)libraryFunction:(NSString *)name source:(NSString *)source {
    return [self.library newFunctionWithName:name];
}

@end

// ---------------------------------------------------------------------------
// Mark 6: the frame's values
// ---------------------------------------------------------------------------

@implementation Feed
+ (NSMutableDictionary *)frameValues {
    NSMutableDictionary *v = [NSMutableDictionary dictionary];
    v[@"resolution"] = Vec4(kSize, kSize, 0, 0);
    v[@"focus"] = Vec4(0.5, 0.5, 0, 0);
    v[@"focusRadius"] = @0.35;
    v[@"time"] = @3.0;
    v[@"deltaTime"] = @(1.0 / 60.0);
    v[@"frameIndex"] = @12;
    v[@"motion"] = @1.0;
    v[@"level"] = @0.65;
    v[@"bass"] = @0.8;
    v[@"mid"] = @0.5;
    v[@"treble"] = @0.55;
    v[@"beat"] = @0.5;
    v[@"beatCount"] = @8.0;
    v[@"bpm"] = @120.0;
    v[@"energy"] = @0.7;
    v[@"brightness"] = @0.6;
    v[@"position"] = @30.0;
    v[@"duration"] = @180.0;
    v[@"progress"] = @(1.0 / 6.0);
    v[@"playing"] = @1.0;
    v[@"sinceTrackChange"] = @30.0;
    v[@"trackSeed"] = @0.37;
    v[@"tilt"] = Vec4(0.3, -0.2, 0, 0);
    v[@"tiltSmooth"] = Vec4(0.28, -0.18, 0, 0);
    v[@"headroom"] = @2.0;
    v[@"clipReady"] = @1.0;
    v[@"textReady"] = @1.0;
    v[@"textAspect"] = Vec4(1.0, 0.35, 0.2, 0.1);
    v[@"color0_"] = Vec4(0.98, 0.55, 0.22, 1);
    v[@"color1_"] = Vec4(0.55, 0.32, 0.92, 1);
    v[@"color2_"] = Vec4(0.2, 0.8, 0.75, 1);
    v[@"accent"] = Vec4(1.0, 0.35, 0.62, 1);
    // lyrics
    v[@"lyricsReady"] = @1.0;
    v[@"lyricsTiming"] = @0.5;
    v[@"lyricIndex"] = @3.0;
    v[@"lyricCount"] = @12.0;
    v[@"safeArea"] = Vec4(0, 0, kSize, kSize);
    v[@"isTablet"] = @0.0;
    v[@"aspectRatio"] = @1.0;
    v[@"pixelsPerPoint"] = @2.0;
    v[@"landscape"] = @0.0;
    v[@"tap"] = Vec4(0, 0, 0, 0);
    v[@"touchCount"] = @0.0;
    v[@"touchDown"] = @0.0;
    v[@"sinceTouch"] = @10.0;
    v[@"pinch"] = @1.0;
    v[@"levelSmooth"] = @0.6;
    v[@"bassSmooth"] = @0.75;
    v[@"tapCount"] = @0.0;
    v[@"downCount"] = @0.0;
    v[@"upCount"] = @0.0;
    v[@"newTaps"] = @0.0;
    v[@"newDowns"] = @0.0;
    v[@"newUps"] = @0.0;
    // bar
    v[@"barLayer"] = @1.0;
    v[@"barContracted"] = @0.0;
    v[@"barHandOff"] = @0.0;
    v[@"barShown"] = @1.0;
    v[@"barCanvas"] = Vec4(kSize, kSize, kSize, 90);
    v[@"barRect"] = Vec4(0, kSize - 90, kSize, 90);
    v[@"barTab"] = Vec4(100, kSize - 90, 80, 90);
    v[@"barPress"] = Vec4(0, 0, 0, 0);
    v[@"barMorph"] = Vec4(0, 0, 0, 0);
    v[@"barInfo"] = Vec4(1, 1, 1, 1);
    v[@"barTrack"] = Vec4(0, 0, kSize, 64);
    // misc
    v[@"discReady"] = @1.0;
    v[@"discReal"] = @1.0;
    v[@"logoReady"] = @1.0;
    v[@"logoAspect"] = @1.0;
    v[@"logoReal"] = @1.0;
    v[@"photoReady"] = @1.0;
    v[@"beatPhase"] = @0.5;
    v[@"beatConfidence"] = @0.8;
    v[@"gyro"] = Vec4(0.1, 0.2, 0.3, 1);
    // lyrics frame
    v[@"viewSize"] = Vec4(kSize, kSize, 0, 0);
    v[@"pixelRatio"] = @2.0;
    v[@"column"] = Vec4(0, 0, 1, 1);
    v[@"anchor"] = @0.5;
    v[@"rate"] = @1.0;
    v[@"lineCount"] = @12.0;
    v[@"focusLine"] = @3.0;
    v[@"timing"] = @0.5;
    v[@"inBreak"] = @0.0;
    v[@"nextLineIn"] = @2.0;
    v[@"sinceLineChange"] = @1.0;
    v[@"reduceMotion"] = @0.0;
    v[@"sungColor"] = Vec4(1, 0.85, 0.3, 1);
    v[@"unsungColor"] = Vec4(0.8, 0.8, 0.85, 1);
    v[@"dim"] = @0.0;
    v[@"glow"] = @0.5;
    v[@"fade"] = @1.0;
    v[@"lowPower"] = @0.0;
    v[@"heard"] = @0.5;
    v[@"backgroundScale"] = @1.0;
    v[@"sightCount"] = @4.0;
    v[@"artworkReady"] = @1.0;
    v[@"em"] = @48.0;
    v[@"preview"] = @0.0;
    v[@"backgroundOn"] = @1.0;
    return v;
}

+ (NSMutableDictionary *)lineValues {
    NSMutableDictionary *v = [NSMutableDictionary dictionary];
    v[@"rect"] = Vec4(96, 96, 320, 96);
    v[@"size"] = Vec4(320, 96, 0, 0);
    v[@"scale"] = @1.0;
    v[@"fade"] = @1.0;
    v[@"texRect"] = Vec4(0, 0, 320, 96);
    v[@"texelsPerPoint"] = @2.0;
    v[@"em"] = @48.0;
    v[@"index"] = @1.0;
    v[@"kind"] = @0.0;
    v[@"distance"] = @0.0;
    v[@"state"] = @1.0;
    v[@"singing"] = @1.0;
    v[@"opacity"] = @1.0;
    v[@"start"] = @0.0;
    v[@"end"] = @2.0;
    v[@"duration"] = @2.0;
    v[@"now"] = @1.0;
    v[@"progress"] = @0.5;
    v[@"sungEnd"] = @2.0;
    v[@"seed"] = @0.5;
    v[@"side"] = @0.0;
    v[@"align"] = @0.0;
    v[@"blur"] = @0.0;
    v[@"wordCount"] = @6.0;
    v[@"rowCount"] = @1.0;
    v[@"activeWord"] = @2.0;
    v[@"lineTiming"] = @0.5;
    v[@"parts"] = @1.0;
    v[@"pad"] = @0.0;
    v[@"velocity"] = Vec4(0, 0, 0, 0);
    v[@"nextStart"] = @3.0;
    v[@"prevEnd"] = @(-1.0);
    return v;
}
@end

// ---------------------------------------------------------------------------
// Mark 7: main
// ---------------------------------------------------------------------------

static NSString *RepoRoot(void) {
    const char *env = getenv("CHROMA_ROOT");
    if (env && *env) return @(env);
    NSString *dir = [[NSFileManager defaultManager] currentDirectoryPath];
    for (int i = 0; i < 8; i++) {
        if ([[NSFileManager defaultManager] fileExistsAtPath:
             [dir stringByAppendingPathComponent:@"tweak/Resources/Chroma/Shaders/manifest.json"]]) return dir;
        dir = [dir stringByDeletingLastPathComponent];
    }
    return [[NSFileManager defaultManager] currentDirectoryPath];
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        gRoot = RepoRoot();
        gOutDir = [gRoot stringByAppendingPathComponent:@"harness/shaders/out"];
        [[NSFileManager defaultManager] createDirectoryAtPath:gOutDir withIntermediateDirectories:YES attributes:nil error:NULL];
        gVariants = [NSMutableArray array];

        NSString *only = nil;
        for (int i = 1; i < argc; i++) {
            if (strcmp(argv[i], "--only") == 0 && i + 1 < argc) only = @(argv[++i]);
        }

        NSString *manifestPath = [gRoot stringByAppendingPathComponent:@"tweak/Resources/Chroma/Shaders/manifest.json"];
        NSData *manifestData = [NSData dataWithContentsOfFile:manifestPath];
        NSDictionary *manifest = manifestData ? [NSJSONSerialization JSONObjectWithData:manifestData options:0 error:NULL] : nil;
        NSArray *entries = manifest[@"shaders"];
        if (!entries) {
            fprintf(stderr, "cannot read %s\n", manifestPath.UTF8String);
            return 1;
        }

        Runner *runner = [[Runner alloc] init];
        if (!runner.device) {
            fprintf(stderr, "no Metal device on this Mac\n");
            return 1;
        }
        runner.textures = [runner makeTextures];

        NSMutableArray<Result *> *results = [NSMutableArray array];
        for (NSDictionary *entry in entries) {
            NSString *name = entry[@"name"];
            if (only && ![name isEqualToString:only]) continue;
            Result *r = [runner renderShader:name manifestEntry:entry];
            runner.library = nil;
            [results addObject:r];
        }
        for (Result *r in gVariants) [results addObject:r];

        for (Result *r in results) printf("%s\n", r.tsv.UTF8String);

        if (only) return 0;

        // Summary counts.
        NSUInteger total = 0, compiled = 0, rendered = 0, nonBlack = 0;
        for (Result *r in results) {
            total++;
            if (r.compiled) compiled++;
            if (r.rendered) rendered++;
            if (r.rendered && r.nonBlack > 0) nonBlack++;
        }
        fprintf(stderr, "\nSUMMARY total=%lu compiled=%lu rendered=%lu nonBlack=%lu\n",
                (unsigned long)total, (unsigned long)compiled, (unsigned long)rendered, (unsigned long)nonBlack);
    }
    return 0;
}
