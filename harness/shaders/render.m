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
static NSString *gRoot = nil;       // repo root
static NSString *gOutDir = nil;     // harness/shaders/out, or --out
static NSString *gShaderDir = nil;  // .../Shaders, or --dir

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
    t = [t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    // The Ambient header spells its shared fields with these (Metal build).
    if ([t isEqualToString:@"SGA_F2"]) return @"float2";
    if ([t isEqualToString:@"SGA_F4"]) return @"float4";
    return t;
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
            @"half3": @[@8, @8], @"half4": @[@8, @8],
            @"float2": @[@8, @8], @"int2": @[@8, @8], @"uint2": @[@8, @8],
            @"float3": @[@16, @16], @"int3": @[@16, @16], @"uint3": @[@16, @16],
            @"float4": @[@16, @16], @"int4": @[@16, @16], @"uint4": @[@16, @16],
            @"float2x2": @[@16, @8], @"float3x3": @[@48, @16], @"float4x4": @[@64, @16],
            @"int2x2": @[@16, @8], @"int3x3": @[@48, @16], @"int4x4": @[@64, @16],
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

static NSString *Trimmed(NSString *s) {
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

// Parses one struct body into fields. Handles comma-separated declarators
// (`float a, b, c;`), arrays and `[[attribute]]` annotations.
static void AppendStructFields(NSString *body, NSMutableArray<Field *> *fields) {
    NSError *error = nil;
    NSRegularExpression *firstRe = [NSRegularExpression regularExpressionWithPattern:
        @"(?s)^(.*?)\\s+([A-Za-z_]\\w*)\\s*(?:\\[\\s*(\\d+)\\s*\\])?$" options:0 error:&error];
    NSRegularExpression *moreRe = [NSRegularExpression regularExpressionWithPattern:
        @"(?s)^([A-Za-z_]\\w*)\\s*(?:\\[\\s*(\\d+)\\s*\\])?$" options:0 error:&error];

    // Comments first: one can hold a ';' ("the last tap; large when there was none"),
    // which would otherwise split a declaration in two.
    NSMutableArray<NSString *> *kept = [NSMutableArray array];
    for (NSString *line in [body componentsSeparatedByString:@"\n"]) {
        NSRange comment = [line rangeOfString:@"//"];
        [kept addObject:comment.location == NSNotFound ? line : [line substringToIndex:comment.location]];
    }
    NSString *clean = [kept componentsJoinedByString:@"\n"];
    while (YES) {
        NSRange a = [clean rangeOfString:@"/*"];
        if (a.location == NSNotFound) break;
        NSRange b = [clean rangeOfString:@"*/" options:0
                                  range:NSMakeRange(a.location, clean.length - a.location)];
        if (b.location == NSNotFound) break;
        clean = [clean stringByReplacingCharactersInRange:NSMakeRange(a.location, NSMaxRange(b) - a.location)
                                              withString:@""];
    }

    for (NSString *chunk in [clean componentsSeparatedByString:@";"]) {
        NSString *decl = chunk;
        NSRange comment = [decl rangeOfString:@"//"];
        if (comment.location != NSNotFound) decl = [decl substringToIndex:comment.location];
        // Drop [[position]], [[flat]], [[buffer(0)]]-style annotations.
        while (YES) {
            NSRange a = [decl rangeOfString:@"[["];
            if (a.location == NSNotFound) break;
            NSRange tail = NSMakeRange(a.location, decl.length - a.location);
            NSRange b = [decl rangeOfString:@"]]" options:0 range:tail];
            if (b.location == NSNotFound) break;
            decl = [decl stringByReplacingCharactersInRange:NSMakeRange(a.location, NSMaxRange(b) - a.location)
                                                withString:@""];
        }
        decl = Trimmed(decl);
        if (!decl.length) continue;
        NSArray<NSString *> *parts = [decl componentsSeparatedByString:@","];
        NSString *baseType = nil;
        for (NSUInteger pi = 0; pi < parts.count; pi++) {
            NSString *part = Trimmed(parts[pi]);
            if (!part.length) continue;
            NSString *type = nil, *name = nil;
            NSInteger count = 0;
            NSRegularExpression *re = pi == 0 ? firstRe : moreRe;
            NSTextCheckingResult *m = [re firstMatchInString:part options:0 range:NSMakeRange(0, part.length)];
            if (!m) continue;
            if (pi == 0) {
                type = Trimmed([part substringWithRange:[m rangeAtIndex:1]]);
                baseType = type;
                name = [part substringWithRange:[m rangeAtIndex:2]];
                if ([m rangeAtIndex:3].location != NSNotFound)
                    count = [[part substringWithRange:[m rangeAtIndex:3]] integerValue];
            } else {
                type = baseType;
                name = [part substringWithRange:[m rangeAtIndex:1]];
                if ([m rangeAtIndex:2].location != NSNotFound)
                    count = [[part substringWithRange:[m rangeAtIndex:2]] integerValue];
            }
            if (!type.length || !name.length) continue;
            Field *field = [Field new];
            field.type = type;
            field.name = name;
            if (count > 0) field.count = (NSUInteger)count;
            [fields addObject:field];
        }
    }
}

static NSDictionary<NSString *, StructDef *> *ParseStructs(NSString *source) {
    NSMutableDictionary *defs = [NSMutableDictionary dictionary];
    NSError *error = nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:
        @"struct\\s+([A-Za-z_]\\w*)\\s*\\{([^}]*)\\};" options:0 error:&error];
    for (NSTextCheckingResult *m in [re matchesInString:source options:0 range:NSMakeRange(0, source.length)]) {
        StructDef *def = [StructDef new];
        def.name = [source substringWithRange:[m rangeAtIndex:1]];
        NSMutableArray *fields = [NSMutableArray array];
        AppendStructFields([source substringWithRange:[m rangeAtIndex:2]], fields);
        def.fields = fields;
        defs[def.name] = def;
    }
    // typedef struct { ... } Name;  (SGAmbientShared.h's SGAFrame and friends)
    NSRegularExpression *tre = [NSRegularExpression regularExpressionWithPattern:
        @"typedef\\s+struct\\s*\\{([^}]*)\\}\\s*([A-Za-z_]\\w*)\\s*;" options:0 error:&error];
    for (NSTextCheckingResult *m in [tre matchesInString:source options:0 range:NSMakeRange(0, source.length)]) {
        StructDef *def = [StructDef new];
        def.name = [source substringWithRange:[m rangeAtIndex:2]];
        NSMutableArray *fields = [NSMutableArray array];
        AppendStructFields([source substringWithRange:[m rangeAtIndex:1]], fields);
        def.fields = fields;
        if (!defs[def.name]) defs[def.name] = def;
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
    NSArray *v = values[f.name];
    if ([v isKindOfClass:[NSNumber class]]) v = @[(NSNumber *)v];

    NSUInteger sz = 0, al = 0;
    if (!BaseLayout(t, &sz, &al)) return;
    if ([t hasPrefix:@"half"]) return;   // only output structs use half; no uniform block does
    NSUInteger elements = f.count ? f.count : 1;

    // Matrices: identity unless a flat 16-value list is given. Columns are 16 bytes.
    NSUInteger rows = 0, cols = 0;
    if ([t hasSuffix:@"2x2"]) { rows = 2; cols = 2; }
    else if ([t hasSuffix:@"3x3"]) { rows = 3; cols = 3; }
    else if ([t hasSuffix:@"4x4"]) { rows = 4; cols = 4; }
    if (rows) {
        BOOL isInt = [t hasPrefix:@"int"];
        for (NSUInteger e = 0; e < elements; e++) {
            uint8_t *base = p + e * sz;
            NSArray *mv = v;
            if (v.count && [v[0] isKindOfClass:[NSArray class]]) mv = v[e % v.count];
            for (NSUInteger c = 0; c < cols; c++) {
                for (NSUInteger r = 0; r < rows; r++) {
                    float value = (r == c) ? 1.0f : 0.0f;
                    if (mv.count >= rows * cols) value = NumberAt(mv, r * cols + c);
                    if (isInt) {
                        int32_t iv = (int32_t)value;
                        memcpy(base + c * 16 + r * 4, &iv, 4);
                    } else {
                        memcpy(base + c * 16 + r * 4, &value, 4);
                    }
                }
            }
        }
        return;
    }

    BOOL isInt = ([t isEqualToString:@"int"] || [t isEqualToString:@"uint"] ||
                  [t isEqualToString:@"int2"] || [t isEqualToString:@"uint2"] ||
                  [t isEqualToString:@"int3"] || [t isEqualToString:@"uint3"] ||
                  [t isEqualToString:@"int4"] || [t isEqualToString:@"uint4"]);
    NSUInteger components = 1;
    if ([t hasSuffix:@"2"]) components = 2;
    else if ([t hasSuffix:@"3"]) components = 3;
    else if ([t hasSuffix:@"4"]) components = 4;
    for (NSUInteger e = 0; e < elements; e++) {
        NSArray *vv = v;
        if (v.count && [v[0] isKindOfClass:[NSArray class]]) vv = v[e % v.count];
        for (NSUInteger c = 0; c < components; c++) {
            if (isInt) {
                int32_t iv = vv ? (int32_t)NumberAt(vv, c) : 0;
                memcpy(p + e * sz + c * 4, &iv, 4);
            } else {
                float fv = vv ? NumberAt(vv, c) : 0.0f;
                memcpy(p + e * sz + c * 4, &fv, 4);
            }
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

    NSString *path = [gShaderDir stringByAppendingPathComponent:
        [NSString stringWithFormat:@"%@.metal", name]];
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
// Mark 7: inline shaders (Inline/manifest.json)
// ---------------------------------------------------------------------------

// One drawable entry point of an inline program, with the buffers and textures
// its own vertex/fragment signatures declare.
@interface InlinePass : NSObject
@property (nonatomic, copy) NSString *fragment;
@property (nonatomic, copy) NSString *vertex;
@property (nonatomic) MTLPrimitiveType primitive;
@property (nonatomic) NSUInteger vertexCount;
@property (nonatomic) NSUInteger instanceCount;
@property (nonatomic, strong) NSDictionary<NSNumber *, NSData *> *vertexBuffers;
@property (nonatomic, strong) NSDictionary<NSNumber *, NSData *> *fragmentBuffers;
@property (nonatomic, strong) NSDictionary<NSNumber *, NSString *> *textures;
@end
@implementation InlinePass
@end

static NSString *InlineRead(NSString *path) {
    return [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
}

// kind (vertex|fragment), return type and parameter list of a function.
// Parameter lists can hold parentheses of their own ([[texture(0)]]), so the
// end is found by counting them, not with [^)]*.
static NSDictionary *InlineSignature(NSString *source, NSString *name) {
    NSError *error = nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:
        @"(?m)^(vertex|fragment)\\s+([A-Za-z_]\\w*)\\s+([A-Za-z_]\\w*)\\s*\\(" options:0 error:&error];
    for (NSTextCheckingResult *m in [re matchesInString:source options:0 range:NSMakeRange(0, source.length)]) {
        if (![[source substringWithRange:[m rangeAtIndex:3]] isEqualToString:name]) continue;
        NSUInteger open = NSMaxRange([m rangeAtIndex:0]) - 1;   // the '('
        NSUInteger i = open + 1;
        int depth = 1;
        while (i < source.length && depth > 0) {
            unichar c = [source characterAtIndex:i];
            if (c == '(') depth++;
            else if (c == ')') depth--;
            i++;
        }
        if (depth != 0) return nil;
        NSString *params = [source substringWithRange:NSMakeRange(open + 1, i - open - 2)];
        return @{ @"kind": [source substringWithRange:[m rangeAtIndex:1]],
                  @"ret": [source substringWithRange:[m rangeAtIndex:2]],
                  @"params": params };
    }
    return nil;
}

static NSArray<NSString *> *InlineFunctionNames(NSString *source, NSString *kind) {
    NSError *error = nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:
        [NSString stringWithFormat:@"(?m)^%@\\s+[A-Za-z_]\\w*\\s+([A-Za-z_]\\w*)\\s*\\(", kind]
        options:0 error:&error];
    NSMutableArray *names = [NSMutableArray array];
    for (NSTextCheckingResult *m in [re matchesInString:source options:0 range:NSMakeRange(0, source.length)])
        [names addObject:[source substringWithRange:[m rangeAtIndex:1]]];
    return names;
}

static NSString *InlineStageInType(NSString *params) {
    NSError *error = nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:
        @"([A-Za-z_]\\w*)\\s+[A-Za-z_]\\w*\\s*\\[\\[stage_in\\]\\]" options:0 error:&error];
    NSTextCheckingResult *m = [re firstMatchInString:params options:0 range:NSMakeRange(0, params.length)];
    return m ? [params substringWithRange:[m rangeAtIndex:1]] : nil;
}

// buffer index -> { type, pointer }
static NSDictionary<NSNumber *, NSDictionary *> *InlineBufferBindings(NSString *params) {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    NSError *error = nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:
        @"(?:const\\s+)?(?:constant|device)\\s+([A-Za-z_]\\w*)\\s*([&*])\\s*[A-Za-z_]\\w*\\s*\\[\\[buffer\\((\\d+)\\)\\]\\]"
        options:0 error:&error];
    for (NSTextCheckingResult *m in [re matchesInString:params options:0 range:NSMakeRange(0, params.length)]) {
        out[@([[params substringWithRange:[m rangeAtIndex:3]] integerValue])] = @{
            @"type": [params substringWithRange:[m rangeAtIndex:1]],
            @"pointer": @([[params substringWithRange:[m rangeAtIndex:2]] isEqualToString:@"*"]),
        };
    }
    return out;
}

// texture index -> declared name (all inline textures are texture2d<float>)
static NSDictionary<NSNumber *, NSString *> *InlineTextureBindings(NSString *params) {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    NSError *error = nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:
        @"texture2d<[^>]*>\\s+([A-Za-z_]\\w*)\\s*\\[\\[texture\\((\\d+)\\)\\]\\]" options:0 error:&error];
    for (NSTextCheckingResult *m in [re matchesInString:params options:0 range:NSMakeRange(0, params.length)])
        out[@([[params substringWithRange:[m rangeAtIndex:2]] integerValue])] =
            [params substringWithRange:[m rangeAtIndex:1]];
    return out;
}

static NSUInteger InlineArrayCount(NSString *type) {
    if ([type isEqualToString:@"SGADrop"] || [type isEqualToString:@"SGAWipe"] ||
        [type isEqualToString:@"Sprite"]) return 4;
    if ([type isEqualToString:@"SGAEmber"]) return 8;
    if ([type isEqualToString:@"Spin"]) return 3;
    return 4;
}

static NSString *InlineTextureKey(NSString *program, NSUInteger slot) {
    if ([program isEqualToString:@"GlassMark"]) return slot == 1 ? @"clip" : @"cover";
    if ([program isEqualToString:@"GlassLayers"]) return slot == 1 ? @"cover" : @"state";
    if ([program isEqualToString:@"Card"]) return slot == 0 ? @"cover" : slot == 1 ? @"clip" : @"state";
    if ([program isEqualToString:@"Disc"]) return slot == 0 ? @"cover" : slot == 1 ? @"clip" : @"state";
    if ([program isEqualToString:@"Cover"]) return slot == 1 ? @"clip" : @"cover";
    if ([program isEqualToString:@"Ambient"]) {
        switch (slot) {
            case 0: return @"cover";
            case 1: return @"clip";
            case 2: return @"state";
            case 3: return @"state";
            case 4: return @"lyrics";
            default: return @"state";
        }
    }
    return @"cover";
}

// The struct values the inline uniforms need: plausible fields, keyed by name.
// Structs that share a name (Uniforms, Frame) get a superset; fill only writes
// the fields a struct really declares.
static NSDictionary *InlineValues(NSString *type) {
    if ([type isEqualToString:@"GlassUniforms"]) {
        return @{ @"tilt": @[@0.18, @-0.12], @"time": @3.0, @"aspect": @1.0,
                  @"strength": @1.0, @"leanGain": @1.0, @"shiftGain": @1.0, @"limit": @0.35,
                  @"spot": @1.0, @"sparkle": @1.0, @"tapTime": @0.6, @"seeThrough": @1.0,
                  @"tap": @[@0.12, @0.15], @"lamp": @0.0,
                  @"frame": @[@0.0, @0.0, @1.0, @1.0] };
    }
    if ([type isEqualToString:@"Uniforms"]) {
        return @{ @"toLocal": @[ @[@1,@0,@0,@0, @0,@1,@0,@0, @0,@0,@1,@0, @0,@0,@0,@1],
                                @[@1,@0,@0,@0, @0,@1,@0,@0, @0,@0,@1,@0, @0,@0,@0,@1],
                                @[@1,@0,@0,@0, @0,@1,@0,@0, @0,@0,@1,@0, @0,@0,@0,@1],
                                @[@1,@0,@0,@0, @0,@1,@0,@0, @0,@0,@1,@0, @0,@0,@0,@1] ],
                  @"toWorld": @[ @[@1,@0,@0,@0, @0,@1,@0,@0, @0,@0,@1,@0, @0,@0,@0,@1],
                                 @[@1,@0,@0,@0, @0,@1,@0,@0, @0,@0,@1,@0, @0,@0,@0,@1],
                                 @[@1,@0,@0,@0, @0,@1,@0,@0, @0,@0,@1,@0, @0,@0,@0,@1],
                                 @[@1,@0,@0,@0, @0,@1,@0,@0, @0,@0,@1,@0, @0,@0,@0,@1] ],
                  @"bounds": @[ @[@-1,@-1,@1,@1], @[@-1,@-1,@1,@1], @[@-1,@-1,@1,@1], @[@-1,@-1,@1,@1] ],
                  @"clarity": @[@1,@1,@1,@1], @"view": @[@512,@512,@2.5,@600], @"anim": @[@0,@0.5,@0,@0],
                  @"card": @[@256,@256,@150,@210], @"shape": @[@28,@1,@0,@0],
                  @"foil": @[@256,@130,@55,@55], @"slot": @[@256,@110,@38,@8],
                  @"shadow": @[@0,@10,@0,@0], @"strip": @[@0.30,@0.55,@0.85,@0.5],
                  @"page": @[@0,@0,@0,@0],
                  @"light": @[@0.3,@0.55], @"rot": @0.5, @"px": @0.0039,
                  @"hasPrint": @1.0, @"hasMap": @0.0, @"seed": @0.37, @"detail": @1.0,
                  @"backRect": @[@0,@0,@1,@1], @"backMix": @0.5 };
    }
    if ([type isEqualToString:@"SGAFrame"]) {
        return @{ @"view": @[@0,@0,@1,@1],
                  @"trainLights": @[ @[@0.20,@0.50,@0.15,@0.8], @[@0.35,@0.55,@0.20,@0.6],
                                     @[@0.70,@0.60,@0.18,@0.5], @[@0.85,@0.45,@0.12,@0.4] ],
                  @"lampTint": @[@1.0,@0.70,@0.45,@1],
                  @"resolution": @[@512,@512], @"waterSize": @[@512,@512], @"sway": @[@0,@0],
                  @"aspect": @1.0, @"time": @3.0, @"grainSeed": @1.0, @"amp": @1.0,
                  @"brightness": @1.0, @"plateBlend": @0.5, @"scrollA": @0.0, @"scrollB": @0.0,
                  @"zoom": @1.08, @"rain": @0.5, @"thunder": @0.2, @"fire": @0.5, @"wind": @0.3,
                  @"noise": @0.2, @"ocean": @0.4, @"forest": @0.3, @"cafe": @0.2, @"train": @0.3,
                  @"blur": @0.5, @"fog": @0.3, @"flash": @0.0, @"flashX": @0.5,
                  @"fireLeft": @0.5, @"fireRight": @0.5, @"slant": @0.1,
                  @"wipeFade": @1.0, @"fogFade": @1.0, @"bead": @0.5, @"hearth": @0.5, @"grade": @0.0 };
    }
    if ([type isEqualToString:@"SGAPlate"])
        return @{ @"size": @[@512,@512], @"aspect": @1.0, @"place": @2.0 };
    if ([type isEqualToString:@"SGADrop"])
        return @{ @"position": @[@0.5,@0.5], @"radius": @0.05, @"stretch": @1.0 };
    if ([type isEqualToString:@"SGAWipe"])
        return @{ @"from": @[@0.2,@0.4], @"to": @[@0.8,@0.6], @"radius": @0.1 };
    if ([type isEqualToString:@"SGAEmber"])
        return @{ @"position": @[@0.5,@0.5], @"velocity": @[@0.0,@-0.1], @"size": @0.01,
                  @"heat": @0.8, @"alpha": @1.0 };
    if ([type isEqualToString:@"Sprite"])
        return @{ @"center": @[@0.5,@0.5], @"radius": @40.0, @"kind": @1.5,
                  @"color": @[@1.0,@0.5,@0.2,@1] };
    if ([type isEqualToString:@"Frame"]) {
        return @{ @"scaleX": @1.0, @"scaleY": @1.0, @"offsetX": @0.0, @"offsetY": @0.0,
                  @"time": @3.0, @"blend": @0.5, @"warp": @0.35, @"saturation": @1.1,
                  @"brightness": @1.0, @"ceiling": @1.0, @"shadeFrom": @0.5, @"shade": @0.2,
                  @"dither": @0.01, @"size": @[@512,@512], @"pixel": @1.0 };
    }
    if ([type isEqualToString:@"Tint"])
        return @{ @"r": @1.0, @"g": @0.4, @"b": @0.7, @"amount": @0.6 };
    if ([type isEqualToString:@"Spin"])
        return @{ @"sx": @1.0, @"sy": @1.0, @"time": @1.0, @"blend": @0.5,
                  @"shade": @0.1, @"saturation": @1.0 };
    if ([type isEqualToString:@"Spread"])
        return @{ @"x": @1, @"y": @0, @"reach": @4, @"falloff": @0.5 };
    if ([type isEqualToString:@"Backdrop"])
        return @{ @"scaleX": @1.0, @"scaleY": @1.0, @"offsetX": @0.0, @"offsetY": @0.0,
                  @"zoom": @1.0, @"lift": @0.0, @"shadeFrom": @0.5, @"shade": @0.2, @"dither": @0.01 };
    return @{};
}

@interface Runner (Inline)
- (NSArray<Result *> *)renderInlineOnly:(NSString *)only;
@end

@implementation Runner (Inline)

- (NSString *)ambientSourceAtRoot:(NSString *)root {
    NSString *dir = [root stringByAppendingPathComponent:@"Ambient"];
    NSArray<NSString *> *order = @[@"Scene.metal", @"SGAmbientShared.h", @"Common.metal",
                                  @"Plates.metal", @"Glass.metal", @"Frame.metal"];
    NSMutableArray *parts = [NSMutableArray array];
    for (NSString *file in order) {
        NSString *text = InlineRead([dir stringByAppendingPathComponent:file]);
        if (!text) return nil;
        [parts addObject:text];
    }
    return [parts componentsJoinedByString:@"\n"];
}

- (NSData *)inlineDataForBinding:(NSDictionary *)binding writer:(StructWriter *)writer {
    NSString *type = binding[@"type"];
    BOOL pointer = [binding[@"pointer"] boolValue];
    if (!writer.defs[type]) {
        // A bare scalar (Cover's `constant float &offset`).
        NSMutableData *data = [NSMutableData dataWithLength:16];
        float value = 1.0f;
        memcpy(data.mutableBytes, &value, sizeof(value));
        return data;
    }
    NSUInteger size = [writer sizeOf:type];
    if (!size) return nil;
    NSUInteger count = pointer ? InlineArrayCount(type) : 1;
    NSMutableData *out = [NSMutableData dataWithLength:size * count];
    for (NSUInteger i = 0; i < count; i++) {
        NSMutableData *one = [NSMutableData dataWithLength:size];
        [writer fill:type into:one values:InlineValues(type)];
        memcpy((uint8_t *)out.mutableBytes + i * size, one.bytes, size);
    }
    return out;
}

- (InlinePass *)inlinePassForFragment:(NSString *)fragment source:(NSString *)source
                               writer:(StructWriter *)writer program:(NSString *)program {
    NSDictionary *sig = InlineSignature(source, fragment);
    if (!sig || ![sig[@"kind"] isEqualToString:@"fragment"]) return nil;
    NSString *stageIn = InlineStageInType(sig[@"params"]);
    NSString *vertex = nil;
    for (NSString *candidate in InlineFunctionNames(source, @"vertex")) {
        NSDictionary *vs = InlineSignature(source, candidate);
        if (stageIn && [vs[@"ret"] isEqualToString:stageIn]) { vertex = candidate; break; }
    }
    if (!vertex) return nil;

    NSDictionary *vs = InlineSignature(source, vertex);
    InlinePass *pass = [InlinePass new];
    pass.fragment = fragment;
    pass.vertex = vertex;
    BOOL instanced = [vs[@"params"] containsString:@"instance_id"];
    pass.primitive = instanced ? MTLPrimitiveTypeTriangleStrip : MTLPrimitiveTypeTriangle;
    pass.vertexCount = instanced ? 4 : 3;
    pass.instanceCount = instanced ? InlineArrayCount(stageIn ?: @"") : 1;

    NSMutableDictionary *vb = [NSMutableDictionary dictionary], *fb = [NSMutableDictionary dictionary];
    for (NSNumber *index in InlineBufferBindings(vs[@"params"]))
        vb[index] = [self inlineDataForBinding:InlineBufferBindings(vs[@"params"])[index] writer:writer];
    for (NSNumber *index in InlineBufferBindings(sig[@"params"]))
        fb[index] = [self inlineDataForBinding:InlineBufferBindings(sig[@"params"])[index] writer:writer];
    pass.vertexBuffers = vb;
    pass.fragmentBuffers = fb;

    NSMutableDictionary *textures = [NSMutableDictionary dictionary];
    NSDictionary *ftex = InlineTextureBindings(sig[@"params"]);
    for (NSNumber *slot in ftex)
        textures[slot] = InlineTextureKey(program, slot.unsignedIntegerValue);
    pass.textures = textures;
    if (getenv("CHROMA_DEBUG_INLINE")) {
        fprintf(stderr, "  %s params: [%s] [%s]\n", program.UTF8String,
                [vs[@"params"] UTF8String], [sig[@"params"] UTF8String]);
        fprintf(stderr, "  %s: %s + %s, %lu verts x %lu, vb=", program.UTF8String,
                vertex.UTF8String, fragment.UTF8String,
                (unsigned long)pass.vertexCount, (unsigned long)pass.instanceCount);
        for (NSNumber *i in vb) fprintf(stderr, "%s:%lu ", i.stringValue.UTF8String,
                                      (unsigned long)[(NSData *)vb[i] length]);
        fprintf(stderr, "fb=");
        for (NSNumber *i in fb) fprintf(stderr, "%s:%lu ", i.stringValue.UTF8String,
                                      (unsigned long)[(NSData *)fb[i] length]);
        fprintf(stderr, "tex=");
        for (NSNumber *i in textures) fprintf(stderr, "%s:%s ", i.stringValue.UTF8String,
                                             [(NSString *)textures[i] UTF8String]);
        fprintf(stderr, "\n");
        for (NSNumber *i in vb) {
            NSData *d = vb[i];
            const float *fp = d.bytes;
            fprintf(stderr, "    vbuf[%s] =", i.stringValue.UTF8String);
            for (NSUInteger k = 0; k < d.length / 4 && k < 24; k++) fprintf(stderr, " %.3f", fp[k]);
            fprintf(stderr, "\n");
        }
        for (NSNumber *i in fb) {
            NSData *d = fb[i];
            const float *fp = d.bytes;
            fprintf(stderr, "    fbuf[%s] =", i.stringValue.UTF8String);
            for (NSUInteger k = 0; k < d.length / 4 && k < 24; k++) fprintf(stderr, " %.3f", fp[k]);
            fprintf(stderr, "\n");
        }
    }
    return pass;
}

- (void)runInlinePass:(Result *)result pass:(InlinePass *)pass source:(NSString *)source {
    id<MTLFunction> vf = [self.library newFunctionWithName:pass.vertex];
    id<MTLFunction> ff = [self.library newFunctionWithName:pass.fragment];
    if (!vf || !ff) { result.error = @"entry point not found"; return; }

    // A fragment that returns one float (the water map's height) needs a single-channel target.
    NSString *ret = InlineSignature(source, pass.fragment)[@"ret"];
    BOOL single = [ret isEqualToString:@"float"] || [ret isEqualToString:@"half"];
    MTLPixelFormat format = single ? MTLPixelFormatR32Float : MTLPixelFormatRGBA8Unorm;

    MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
    pd.vertexFunction = vf;
    pd.fragmentFunction = ff;
    pd.colorAttachments[0].pixelFormat = format;
    NSError *error = nil;
    id<MTLRenderPipelineState> pso = [self.device newRenderPipelineStateWithDescriptor:pd error:&error];
    if (!pso) { result.error = error.localizedDescription ?: @"pipeline failed"; return; }

    MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format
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
    for (NSNumber *index in pass.vertexBuffers) {
        NSData *data = pass.vertexBuffers[index];
        if (data.length) [enc setVertexBytes:data.bytes length:data.length atIndex:index.unsignedIntegerValue];
    }
    for (NSNumber *index in pass.fragmentBuffers) {
        NSData *data = pass.fragmentBuffers[index];
        if (data.length) [enc setFragmentBytes:data.bytes length:data.length atIndex:index.unsignedIntegerValue];
    }
    for (NSNumber *slot in pass.textures) {
        id<MTLTexture> tex = self.textures[pass.textures[slot]];
        if (!tex) continue;
        [enc setFragmentTexture:tex atIndex:slot.unsignedIntegerValue];
        [enc setVertexTexture:tex atIndex:slot.unsignedIntegerValue];
    }
    [enc drawPrimitives:pass.primitive vertexStart:0 vertexCount:pass.vertexCount
          instanceCount:pass.instanceCount];
    [enc endEncoding];

    id<MTLBlitCommandEncoder> blit = [cb blitCommandEncoder];
    [blit copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0)
               sourceSize:MTLSizeMake(kSize, kSize, 1) toBuffer:readback destinationOffset:0
              destinationBytesPerRow:(NSUInteger)kSize * 4 destinationBytesPerImage:(NSUInteger)kSize * kSize * 4];
    [blit endEncoding];
    [cb commit];
    [cb waitUntilCompleted];
    if (cb.error) { result.error = cb.error.localizedDescription ?: @"command buffer failed"; return; }

    uint8_t *rgba = calloc((size_t)kSize * kSize * 4, 1);
    if (single) {
        const float *fp = readback.contents;
        for (NSUInteger i = 0; i < (NSUInteger)kSize * kSize; i++) {
            float v = fminf(fmaxf(fp[i], 0.0f), 1.0f);
            uint8_t b = (uint8_t)(v * 255.0f + 0.5f);
            rgba[i * 4] = b; rgba[i * 4 + 1] = b; rgba[i * 4 + 2] = b; rgba[i * 4 + 3] = 255;
        }
    } else {
        memcpy(rgba, readback.contents, (size_t)kSize * kSize * 4);
    }
    NSUInteger nonBlack = 0;
    double sum = 0;
    for (NSUInteger i = 0; i < (NSUInteger)kSize * kSize; i++) {
        uint8_t r = rgba[i * 4], g = rgba[i * 4 + 1], b = rgba[i * 4 + 2];
        if (r > 3 || g > 3 || b > 3) nonBlack++;
        sum += (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0;
    }
    result.nonBlack = (double)nonBlack / (kSize * kSize);
    result.mean = sum / (kSize * kSize);
    result.rendered = YES;
    if (!WritePNG(result.file, rgba, kSize, kSize)) result.error = @"PNG write failed";
    free(rgba);
}

- (NSString *)inlinePrimaryPass:(NSString *)program {
    if ([program isEqualToString:@"GlassMark"]) return @"glass_fragment";
    if ([program isEqualToString:@"GlassLayers"]) return @"mark_fragment";
    if ([program isEqualToString:@"Ambient"]) return @"sgaComposite";
    if ([program isEqualToString:@"Card"]) return @"pass_fragment";
    if ([program isEqualToString:@"Disc"]) return @"disc_fragment";
    if ([program isEqualToString:@"Cover"]) return @"backdrop";
    if ([program isEqualToString:@"Sprite"]) return @"spriteFragment";
    if ([program isEqualToString:@"Host"]) return @"chromaHostCopy";
    if ([program isEqualToString:@"Present"]) return @"chromaPresentFragment";
    return nil;
}

- (NSArray<Result *> *)renderInlineProgram:(NSDictionary *)program root:(NSString *)root {
    NSString *name = program[@"name"];
    NSString *source = [name isEqualToString:@"Ambient"]
        ? [self ambientSourceAtRoot:root]
        : InlineRead([root stringByAppendingPathComponent:program[@"file"]]);
    if (!source) {
        Result *r = [Result new];
        r.shader = [@"inline-" stringByAppendingString:name];
        r.pass = @"main";
        r.error = @"cannot read source";
        return @[r];
    }

    MTLLanguageVersion tried[2] = {MTLLanguageVersion2_0, MTLLanguageVersion2_4};
    id<MTLLibrary> library = nil;
    NSError *error = nil;
    NSString *note = nil;
    for (int attempt = 0; attempt < 2 && !library; attempt++) {
        MTLCompileOptions *options = [MTLCompileOptions new];
        options.languageVersion = tried[attempt];
        error = nil;
        library = [self.device newLibraryWithSource:source options:options error:&error];
        if (library && attempt > 0) note = @"compiled only with metal2.4";
    }
    if (!library) {
        Result *r = [Result new];
        r.shader = [@"inline-" stringByAppendingString:name];
        r.pass = @"main";
        r.error = error.localizedDescription ?: @"compile failed";
        return @[r];
    }
    self.library = library;

    StructWriter *writer = [StructWriter new];
    writer.defs = ParseStructs(source);
    writer.memo = [NSMutableDictionary dictionary];

    NSMutableArray<NSString *> *fragments = [NSMutableArray array];
    NSString *primary = [self inlinePrimaryPass:name];
    if (primary) [fragments addObject:primary];
    NSArray *listed = program[@"entries"];
    if (listed.count) {
        for (NSString *entry in listed) {
            NSDictionary *sig = InlineSignature(source, entry);
            if (sig && [sig[@"kind"] isEqualToString:@"fragment"] && ![fragments containsObject:entry])
                [fragments addObject:entry];
        }
    } else {
        for (NSString *entry in InlineFunctionNames(source, @"fragment"))
            if (![fragments containsObject:entry]) [fragments addObject:entry];
    }

    NSMutableArray<Result *> *results = [NSMutableArray array];
    BOOL reportedPrimary = NO;
    for (NSString *fragment in fragments) {
        InlinePass *pass = [self inlinePassForFragment:fragment source:source writer:writer program:name];
        Result *r = [Result new];
        r.shader = [@"inline-" stringByAppendingString:name];
        r.pass = fragment;
        if (!pass) {
            r.error = @"no matching vertex entry point";
            [results addObject:r];
            continue;
        }
        BOOL isPrimary = [fragment isEqualToString:primary] || (!reportedPrimary && primary == nil);
        if (isPrimary) reportedPrimary = YES;
        r.compiled = YES;
        r.file = [gOutDir stringByAppendingPathComponent:
            [NSString stringWithFormat:@"inline-%@%@.png", name,
                isPrimary ? @"" : [@"-" stringByAppendingString:fragment]]];
        if (isPrimary && note) r.error = note;
        [self runInlinePass:r pass:pass source:source];
        [results addObject:r];
    }
    return results;
}

- (NSArray<Result *> *)renderInlineOnly:(NSString *)only {
    NSString *root = [gRoot stringByAppendingPathComponent:@"tweak/Resources/Chroma/Shaders/Inline"];
    NSData *data = [NSData dataWithContentsOfFile:[root stringByAppendingPathComponent:@"manifest.json"]];
    NSDictionary *manifest = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    NSMutableArray *programs = [NSMutableArray array];
    for (NSDictionary *entry in manifest[@"shaders"]) {
        if ([entry[@"area"] isEqualToString:@"ambient"]) continue;   // the composed program below
        if (![entry[@"entryPoints"] count]) continue;
        [programs addObject:@{ @"name": entry[@"name"], @"file": entry[@"file"],
                               @"entries": entry[@"entryPoints"] }];
    }
    [programs addObject:@{ @"name": @"Ambient", @"file": @"", @"entries": @[] }];

    NSMutableArray<Result *> *results = [NSMutableArray array];
    for (NSDictionary *program in programs) {
        if (only && ![program[@"name"] isEqualToString:only]) continue;
        [results addObjectsFromArray:[self renderInlineProgram:program root:root]];
        self.library = nil;
    }
    return results;
}

@end

// ---------------------------------------------------------------------------
// Mark 8: main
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

static NSString *AbsolutePath(NSString *path) {
    if (path.isAbsolutePath) return path;
    return [[[NSFileManager defaultManager] currentDirectoryPath] stringByAppendingPathComponent:path];
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        gRoot = RepoRoot();
        NSString *only = nil, *dir = nil, *outDir = nil;
        BOOL inlineMode = NO;
        NSString *onlyInline = nil;
        for (int i = 1; i < argc; i++) {
            if (strcmp(argv[i], "--only") == 0 && i + 1 < argc) only = @(argv[++i]);
            else if (strcmp(argv[i], "--inline") == 0) inlineMode = YES;
            else if (strcmp(argv[i], "--only-inline") == 0 && i + 1 < argc) onlyInline = @(argv[++i]);
            else if (strcmp(argv[i], "--dir") == 0 && i + 1 < argc) dir = @(argv[++i]);
            else if (strcmp(argv[i], "--out") == 0 && i + 1 < argc) outDir = @(argv[++i]);
        }
        // --dir renders another Shaders directory (with its own manifest) into --out,
        // so a rewrite can be compared against the reference without touching it.
        gShaderDir = dir ? AbsolutePath(dir)
            : [gRoot stringByAppendingPathComponent:@"tweak/Resources/Chroma/Shaders"];
        gOutDir = outDir ? AbsolutePath(outDir)
            : [gRoot stringByAppendingPathComponent:@"harness/shaders/out"];
        [[NSFileManager defaultManager] createDirectoryAtPath:gOutDir withIntermediateDirectories:YES attributes:nil error:NULL];
        gVariants = [NSMutableArray array];

        NSString *manifestPath = [gShaderDir stringByAppendingPathComponent:@"manifest.json"];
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

        if (inlineMode || onlyInline) {
            NSArray<Result *> *inlineResults = [runner renderInlineOnly:onlyInline];
            for (Result *r in inlineResults) printf("%s\n", r.tsv.UTF8String);
            if (!onlyInline) {
                NSUInteger total = 0, compiled = 0, rendered = 0, nonBlack = 0;
                for (Result *r in inlineResults) {
                    total++;
                    if (r.compiled) compiled++;
                    if (r.rendered) rendered++;
                    if (r.rendered && r.nonBlack > 0) nonBlack++;
                }
                fprintf(stderr, "\nINLINE SUMMARY total=%lu compiled=%lu rendered=%lu nonBlack=%lu\n",
                        (unsigned long)total, (unsigned long)compiled, (unsigned long)rendered,
                        (unsigned long)nonBlack);
            }
            return 0;
        }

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
