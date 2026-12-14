// The lyrics renderer (LyricsRenderer.h) and the mod's own default lyrics shader.
#import "LyricsRenderer.h"
#import "LyricsProgram.h"
#import "LyricsTextures.h"
#include <stddef.h>

// Chroma's shader sources ship as files (the binary only names shader.metal), so this stands in for
// them: each word is a textured quad, its atlas coverage tinted from the unsung colour to the sung
// one as the song reaches it, with the backing vocal drawn dimmer. The Frame struct is SGLyrFrame's
// layout, field for field.
static NSString *const kSGLyrShader =
    @"#include <metal_stdlib>\n"
     "using namespace metal;\n"
     "struct Word { float4 frame; float4 uv; float4 timing; };\n"
     "struct Frame {\n"
     "    float2 size; float time; float pad;\n"
     "    float4 sung; float4 unsung; float4 glow; float4 translation;\n"
     "    float glowAmount; float wave; float blur; float smoothness; float fade;\n"
     "    float cascade; float dim; float lift; float backingAlpha; float backingScale;\n"
     "};\n"
     "struct Varyings { float4 position [[position]]; float2 uv; float lit; float alpha; };\n"
     "vertex Varyings lyricsVertex(uint vid [[vertex_id]],\n"
     "                             device const Word *words [[buffer(0)]],\n"
     "                             constant Frame &u [[buffer(1)]]) {\n"
     "    float2 corners[6] = { float2(0,0), float2(1,0), float2(0,1), float2(1,0), float2(1,1), float2(0,1) };\n"
     "    uint index = vid / 6;\n"
     "    float2 unit = corners[vid % 6];\n"
     "    Word word = words[index];\n"
     "    float2 point = word.frame.xy + unit * word.frame.zw;\n"
     "    float2 clip = float2(point.x / max(u.size.x, 1.0) * 2.0 - 1.0, 1.0 - point.y / max(u.size.y, 1.0) * 2.0);\n"
     "    float span = max(word.timing.y - word.timing.x, 1.0);\n"
     "    Varyings out;\n"
     "    out.position = float4(clip, 0.0, 1.0);\n"
     "    out.uv = mix(word.uv.xy, word.uv.zw, unit);\n"
     "    out.lit = saturate((u.time * 1000.0 - word.timing.x) / span);\n"
     "    out.alpha = word.timing.z > 0.5 ? u.backingAlpha : 1.0;\n"
     "    return out;\n"
     "}\n"
     "fragment float4 lyricsFragment(Varyings in [[stage_in]],\n"
     "                               constant Frame &u [[buffer(1)]],\n"
     "                               texture2d<float> atlas [[texture(0)]]) {\n"
     "    constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
     "    float coverage = atlas.sample(s, in.uv).r;\n"
     "    if (coverage <= 0.002) discard_fragment();\n"
     "    float4 color = mix(u.unsung, u.sung, in.lit);\n"
     "    color.rgb += u.glow.rgb * u.glowAmount * (1.0 - in.lit) * 0.35;\n"
     "    color.a = coverage * in.alpha;\n"
     "    return color;\n"
     "}\n"
     "vertex float4 lyricsBackdropVertex(uint vid [[vertex_id]]) {\n"
     "    float2 corners[3] = { float2(-1,-1), float2(3,-1), float2(-1,3) };\n"
     "    return float4(corners[vid], 0.0, 1.0);\n"
     "}\n"
     "fragment float4 lyricsBackdropFragment(constant Frame &u [[buffer(1)]]) {\n"
     "    return float4(u.unsung.rgb * 0.12, 1.0);\n"
     "}\n";

NSString *SGLyrDefaultShaderSource(void) {
    return kSGLyrShader;
}

#pragma mark - Chroma's lyrics contract

// Chroma's lyrics contract (Resources/Chroma/Shaders/linemap.metal): ChromaLyricsFrame at buffer 0
// and ChromaLine at buffer 1, the glyph atlas at texture 0, a word-index texture at 1 and the line's
// word and row records at 2. The structs below are the shader's own, field for field; the static
// asserts pin their size and the fields the shader indexes by offset.

typedef struct {
    simd_float2 resolution;
    simd_float2 viewSize;
    float pixelRatio;
    float time;
    float deltaTime;
    uint32_t frameIndex;
    simd_float4 safeArea;
    simd_float4 column;
    float anchor, position, duration, progress, playing, rate, sinceTrackChange, trackSeed;
    float lineCount, focusLine, focus, timing, inBreak, nextLineIn, sinceLineChange, reduceMotion;
    simd_float4 color0, color1, color2, accent, sungColor, unsungColor;
    float dim, glow, fade, lowPower;
    simd_float4 paramSlots[4];
    simd_float2 tilt;
    float beatPhase, level, bass, mid, treble, beat, beatCount, bpm, energy, brightness;
    float motion, heard, backgroundScale, sightCount;
    simd_float4 gyro;
    simd_float4 key[3];
    simd_float4 sightRects[16];
    simd_float4 sightLines[16];
    float artworkReady, em, landscape, preview, backgroundOn;
    char pad[12];
} SGLyrChromaFrame;

typedef struct {
    simd_float4 rect;
    simd_float2 size;
    float scale, fade;
    simd_float4 texRect;
    float texelsPerPoint, em, index, kind, distance, state, singing, opacity;
    float start, end, duration, now, progress, sungEnd, seed, side, align, blur;
    float wordCount, rowCount, activeWord, lineTiming, parts, pad;
    simd_float2 velocity;
    float nextStart, prevEnd;
} SGLyrChromaLine;

_Static_assert(sizeof(SGLyrChromaFrame) == 976, "SGLyrChromaFrame must match Chroma's ChromaLyricsFrame");
_Static_assert(offsetof(SGLyrChromaFrame, position) == 68, "position");
_Static_assert(offsetof(SGLyrChromaFrame, paramSlots) == 240, "paramSlots");
_Static_assert(offsetof(SGLyrChromaFrame, gyro) == 368, "gyro");
_Static_assert(offsetof(SGLyrChromaFrame, key) == 384, "key");
_Static_assert(offsetof(SGLyrChromaFrame, sightRects) == 432, "sightRects");
_Static_assert(offsetof(SGLyrChromaFrame, artworkReady) == 944, "artworkReady");
_Static_assert(sizeof(SGLyrChromaLine) == 160, "SGLyrChromaLine must match Chroma's ChromaLine");
_Static_assert(offsetof(SGLyrChromaLine, texRect) == 32, "texRect");
_Static_assert(offsetof(SGLyrChromaLine, start) == 80, "start");
_Static_assert(offsetof(SGLyrChromaLine, velocity) == 144, "velocity");

// The row a word sits in, from the box's rows (0 when none holds it).
static NSInteger SGLyrRowForWord(const SGLyrRowEntry *rows, NSUInteger count, NSUInteger word) {
    for (NSUInteger row = 0; row < count; row++) {
        if ((NSUInteger)rows[row].firstWord <= word && word < (NSUInteger)(rows[row].firstWord + rows[row].wordCount)) return (NSInteger)row;
    }
    return 0;
}

// What the contract needs of one line beyond the mod's atlas: a glyph atlas packed by layout (so the
// shader's point is a word's own position), the word index under each glyph, and the word and row
// records. Built from the mod's packed atlas and word records, so SGLyrTextures stays the source.
@interface SGLyrChromaLineData : NSObject
@property (nonatomic, strong) id<MTLTexture> glyphs, words, data;
@property (nonatomic) simd_float4 texRect;   // x, y, width, height in points
@property (nonatomic) NSUInteger wordCount, rowCount;
@property (nonatomic) float em, start, end;
@end

@implementation SGLyrChromaLineData

+ (instancetype)lineDataForBox:(SGLyrBox *)box textures:(SGLyrTextures *)line device:(id<MTLDevice>)device {
    if (!box || !line || !device || !box.wordCount || !line.glyphs) return nil;
    NSUInteger count = MIN(line.wordData.length / sizeof(SGLyrWordGPU), box.wordCount);
    if (!count) return nil;
    const SGLyrWordGPU *words = line.wordData.bytes;
    const uint8_t *coverage = line.glyphBytes.bytes;
    NSUInteger atlasWidth = line.glyphs.width, atlasHeight = line.glyphs.height;
    if (!coverage || !atlasWidth || !atlasHeight || line.glyphBytes.length < atlasWidth * atlasHeight) return nil;
    double scale = line.texelsPerPoint > 0 ? line.texelsPerPoint : 2;

    double minX = 1e30, minY = 1e30, maxX = -1e30, maxY = -1e30;
    for (NSUInteger index = 0; index < count; index++) {
        SGLyrWordGPU word = words[index];
        minX = MIN(minX, word.frame.x); minY = MIN(minY, word.frame.y);
        maxX = MAX(maxX, word.frame.x + word.frame.z); maxY = MAX(maxY, word.frame.y + word.frame.w);
    }
    if (maxX <= minX || maxY <= minY) return nil;
    minX -= 1; minY -= 1; maxX += 1; maxY += 1;
    NSUInteger width = MIN(MAX((NSUInteger)ceil((maxX - minX) * scale), 1), 4096);
    NSUInteger height = MIN(MAX((NSUInteger)ceil((maxY - minY) * scale), 1), 4096);

    uint8_t *ink = calloc(width * height, 1);
    uint32_t *ids = malloc(width * height * sizeof(uint32_t));
    if (!ink || !ids) { free(ink); free(ids); return nil; }
    for (NSUInteger index = 0; index < width * height; index++) ids[index] = 255;
    // Each word's packed glyph is copied to where the word is set, so atlas position is layout
    // position; the word index texture is filled over the same rect.
    for (NSUInteger index = 0; index < count; index++) {
        SGLyrWordGPU word = words[index];
        if (word.uv.z <= word.uv.x || word.uv.w <= word.uv.y) continue;
        double sx0 = word.uv.x * atlasWidth, sy0 = word.uv.y * atlasHeight;
        double sx1 = word.uv.z * atlasWidth, sy1 = word.uv.w * atlasHeight;
        double dx0 = (word.frame.x - minX) * scale, dy0 = (word.frame.y - minY) * scale;
        double dw = word.frame.z * scale, dh = word.frame.w * scale;
        if (dw < 1 || dh < 1) continue;
        NSInteger x0 = MAX(0, (NSInteger)dx0), y0 = MAX(0, (NSInteger)dy0);
        NSInteger x1 = MIN((NSInteger)width, (NSInteger)(dx0 + dw));
        NSInteger y1 = MIN((NSInteger)height, (NSInteger)(dy0 + dh));
        for (NSInteger y = y0; y < y1; y++) {
            for (NSInteger x = x0; x < x1; x++) {
                double u = (x - dx0) / dw, v = (y - dy0) / dh;
                NSInteger sx = MIN(MAX((NSInteger)(sx0 + u * (sx1 - sx0)), 0), (NSInteger)atlasWidth - 1);
                NSInteger sy = MIN(MAX((NSInteger)(sy0 + v * (sy1 - sy0)), 0), (NSInteger)atlasHeight - 1);
                uint8_t value = coverage[sy * atlasWidth + sx];
                NSUInteger offset = (NSUInteger)y * width + (NSUInteger)x;
                if (value > ink[offset]) ink[offset] = value;
                ids[offset] = (uint32_t)index;
            }
        }
    }

    // The contract's glyph is (ink, blur, glow, distance): the coverage is all three inks, so the
    // line's alpha (its glow) is the glyph, and the distance is what is left of the edge.
    uint8_t *rgba = malloc(width * height * 4);
    if (!rgba) { free(ink); free(ids); return nil; }
    for (NSUInteger offset = 0; offset < width * height; offset++) {
        uint8_t value = ink[offset];
        rgba[offset * 4 + 0] = value;
        rgba[offset * 4 + 1] = value;
        rgba[offset * 4 + 2] = value;
        rgba[offset * 4 + 3] = (uint8_t)(255 - value);
    }
    free(ink);

    MTLTextureDescriptor *glyphDescriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
        width:width height:height mipmapped:NO];
    glyphDescriptor.usage = MTLTextureUsageShaderRead;
    glyphDescriptor.storageMode = MTLStorageModeShared;
    id<MTLTexture> glyphs = [device newTextureWithDescriptor:glyphDescriptor];
    if (glyphs) [glyphs replaceRegion:MTLRegionMake2D(0, 0, width, height) mipmapLevel:0 withBytes:rgba bytesPerRow:width * 4];
    free(rgba);

    MTLTextureDescriptor *wordDescriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Uint
        width:width height:height mipmapped:NO];
    wordDescriptor.usage = MTLTextureUsageShaderRead;
    wordDescriptor.storageMode = MTLStorageModeShared;
    id<MTLTexture> wordTexture = [device newTextureWithDescriptor:wordDescriptor];
    if (wordTexture) [wordTexture replaceRegion:MTLRegionMake2D(0, 0, width, height) mipmapLevel:0 withBytes:ids bytesPerRow:width * 4];
    free(ids);
    if (!glyphs || !wordTexture) return nil;

    NSUInteger columns = MIN((NSUInteger)255, MAX((NSUInteger)1, MAX(box.wordCount, box.rowCount)));
    float *records = calloc(columns * 4 * 4, sizeof(float));
    if (!records) return nil;
    const SGLyrRowEntry *rows = box.rows;
    NSUInteger rowCount = MIN(box.rowCount, columns);
    float start = 1e30f, end = -1e30f, em = 0;
    for (NSUInteger index = 0; index < MIN(count, columns); index++) {
        SGLyrWordGPU word = words[index];
        NSInteger row = SGLyrRowForWord(rows, box.rowCount, index);
        float *first = records + (0 * columns + index) * 4;
        first[0] = (float)word.frame.x;
        first[1] = (float)(word.frame.x + word.frame.z);
        first[2] = (float)(word.timing.x / 1000.0);
        first[3] = (float)(word.timing.y / 1000.0);
        float *second = records + (1 * columns + index) * 4;
        second[0] = (float)row;
        second[1] = word.timing.z;
        second[2] = 0;
        second[3] = word.timing.w;
        start = MIN(start, first[2]);
        end = MAX(end, first[3]);
        em = MAX(em, (float)word.frame.w);
    }
    for (NSUInteger row = 0; row < rowCount; row++) {
        SGLyrRowEntry entry = rows[row];
        NSInteger part = entry.firstWord < (long)count ? (NSInteger)words[entry.firstWord].timing.z : 0;
        float *first = records + (2 * columns + row) * 4;
        first[0] = (float)entry.y;
        first[1] = (float)(entry.ascent + entry.descent);
        first[2] = (float)(entry.y + entry.ascent);
        first[3] = (float)part;
        float *second = records + (3 * columns + row) * 4;
        second[0] = (float)entry.x;
        second[1] = (float)(entry.x + entry.width);
        second[2] = (float)entry.firstWord;
        second[3] = (float)entry.wordCount;
        em = MAX(em, (float)(entry.ascent + entry.descent));
    }
    MTLTextureDescriptor *recordDescriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float
        width:columns height:4 mipmapped:NO];
    recordDescriptor.usage = MTLTextureUsageShaderRead;
    recordDescriptor.storageMode = MTLStorageModeShared;
    id<MTLTexture> record = [device newTextureWithDescriptor:recordDescriptor];
    if (record) [record replaceRegion:MTLRegionMake2D(0, 0, columns, 4) mipmapLevel:0 withBytes:records bytesPerRow:columns * 4 * sizeof(float)];
    free(records);
    if (!record) return nil;

    SGLyrChromaLineData *data = [SGLyrChromaLineData new];
    data.glyphs = glyphs;
    data.words = wordTexture;
    data.data = record;
    data.texRect = (simd_float4){(float)minX, (float)minY, (float)(maxX - minX), (float)(maxY - minY)};
    data.wordCount = count;
    data.rowCount = box.rowCount;
    data.em = em;
    data.start = start > 1e29f ? 0 : start;
    data.end = end < -1e29f ? 0 : end;
    return data;
}

@end

@implementation SGLyrRenderer {
    id<MTLDevice> _device;
    id<MTLTexture> _clear, _grey, _noWords, _noData, _silence;
    id<MTLTexture> _backdrop, _lineMap, _previous;
    id<MTLTexture> _images[4];
    id<MTLTexture> _artwork;
    BOOL _previousFresh, _bindsImages;
    SGLyrFrame _frame;
    SGLyrSound _sound;
    NSMapTable<SGLyrBox *, id<MTLBuffer>> *_bound;
}

- (id<MTLDevice>)device { return _device; }

- (instancetype)initWithDevice:(id<MTLDevice>)device {
    if (!(self = [super init])) return nil;
    _device = device;
    _bound = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsWeakMemory
                                  valueOptions:NSPointerFunctionsStrongMemory];
    _frame = (SGLyrFrame){0};
    _frame.size = (vector_float2){1, 1};
    _frame.sung = (vector_float4){1, 1, 1, 1};
    _frame.unsung = (vector_float4){0.45f, 0.45f, 0.45f, 1};
    _frame.glow = (vector_float4){1, 1, 1, 1};
    _frame.glowAmount = 0.35f;
    _frame.backingAlpha = 0.6f;
    _frame.backingScale = 0.7f;
    if (_device) {
        _clear = [self placeholder:MTLPixelFormatBGRA8Unorm value:0];
        _grey = [self placeholder:MTLPixelFormatBGRA8Unorm value:0x80];
        _silence = [self placeholder:MTLPixelFormatBGRA8Unorm value:0];
        _noWords = [self placeholder:MTLPixelFormatRGBA32Float value:0];
        _noData = [self placeholder:MTLPixelFormatRGBA32Float value:0];
    }
    return self;
}

// A one-pixel texture, for the bindings a pass has nothing for.
- (id<MTLTexture>)placeholder:(MTLPixelFormat)format value:(uint8_t)value {
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format
        width:1 height:1 mipmapped:NO];
    descriptor.usage = MTLTextureUsageShaderRead;
    descriptor.storageMode = MTLStorageModeShared;
    id<MTLTexture> texture = [_device newTextureWithDescriptor:descriptor];
    NSUInteger bytesPerPixel = format == MTLPixelFormatRGBA32Float ? 16 : 4;
    NSMutableData *pixels = [NSMutableData dataWithLength:bytesPerPixel];
    memset(pixels.mutableBytes, value, bytesPerPixel);
    [texture replaceRegion:MTLRegionMake2D(0, 0, 1, 1) mipmapLevel:0 withBytes:pixels.bytes bytesPerRow:bytesPerPixel];
    return texture;
}

- (void)dropTargets {
    _backdrop = nil;
    _lineMap = nil;
    _previous = nil;
    _previousFresh = NO;
    [_bound removeAllObjects];
}

- (void)setImage:(id<MTLTexture>)image slot:(NSUInteger)slot {
    if (slot > 3) return;
    _images[slot] = image;
    _bindsImages = YES;
}

- (id<MTLTexture>)target:(id<MTLTexture>)target format:(MTLPixelFormat)format width:(NSUInteger)width height:(NSUInteger)height {
    if (!_device || !width || !height) return nil;
    if (target && target.width == width && target.height == height && target.pixelFormat == format) return target;
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format
        width:width height:height mipmapped:NO];
    descriptor.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
    descriptor.storageMode = MTLStorageModePrivate;
    id<MTLTexture> created = [_device newTextureWithDescriptor:descriptor];
    _previous = created;
    _previousFresh = YES;
    return created;
}

- (void)bind:(id<MTLBuffer>)buffer frame:(const SGLyrFrame *)frame sound:(const SGLyrSound *)sound
    artwork:(id<MTLTexture>)artwork map:(const void *)map {
    if (frame) _frame = *frame;
    if (sound) _sound = *sound;
    _artwork = artwork;
}

- (void)bind:(id<MTLBuffer>)buffer line:(SGLyrBox *)line textures:(SGLyrTextures *)textures {
    if (!_device || !line || !textures.wordData.length) return;
    id<MTLBuffer> ready = buffer;
    if (!ready || ready.length < textures.wordData.length) {
        ready = [_device newBufferWithLength:textures.wordData.length options:MTLResourceStorageModeShared];
    }
    if (!ready) return;
    memcpy(ready.contents, textures.wordData.bytes, textures.wordData.length);
    [_bound setObject:ready forKey:line];
}

// The Chroma lyrics contract's pass: its frame and line at buffers 0 and 1, the layout-packed glyph
// atlas, word indices and line records at textures 0, 1 and 2. The background pair draws first when
// the shader has it; the line pair draws one quad per line.
- (void)encodeChroma:(id<MTLRenderCommandEncoder>)encoder program:(SGLyrProgram *)program
               frame:(const SGLyrFrame *)frame lines:(NSArray<SGLyrBox *> *)lines
            textures:(NSArray<SGLyrTextures *> *)textures sound:(const SGLyrSound *)sound
             artwork:(id<MTLTexture>)artwork target:(id<MTLTexture>)target {
    if (!encoder || !target || !program.chromaLine) return;
    SGLyrFrame look = frame ? *frame : _frame;
    SGLyrSound audio = sound ? *sound : _sound;
    SGLyrChromaFrame chroma = {0};
    chroma.resolution = (simd_float2){(float)target.width, (float)target.height};
    chroma.viewSize = look.size;
    chroma.pixelRatio = look.size.x > 0 ? (float)(target.width / look.size.x) : 1;
    chroma.time = look.time;
    chroma.position = look.time;
    chroma.playing = 1;
    chroma.rate = 1;
    chroma.anchor = 0.5f;
    chroma.focus = 0.5f;
    chroma.safeArea = (simd_float4){0, 0, look.size.x, look.size.y};
    chroma.column = chroma.safeArea;
    chroma.lineCount = (float)lines.count;
    chroma.color0 = look.sung;
    chroma.color1 = look.unsung;
    chroma.color2 = look.glow;
    chroma.accent = look.glow;
    chroma.sungColor = look.sung;
    chroma.unsungColor = look.unsung;
    chroma.dim = look.dim;
    chroma.glow = look.glowAmount;
    chroma.fade = look.fade;
    // The mod's frame parameters keep their controls: each lands in a Chroma slot.
    chroma.paramSlots[0] = (simd_float4){look.glowAmount, look.wave, look.blur, look.smoothness};
    chroma.paramSlots[1] = (simd_float4){look.cascade, look.dim, look.lift, look.backingAlpha};
    chroma.paramSlots[2] = (simd_float4){look.backingScale, 0, 0, 0};
    chroma.level = audio.level;
    chroma.bass = audio.low;
    chroma.mid = audio.mid;
    chroma.treble = audio.high;
    chroma.energy = audio.level;
    chroma.brightness = 1;
    chroma.motion = 1;
    chroma.bpm = 120;
    chroma.backgroundScale = 1;
    chroma.artworkReady = artwork ? 1 : 0;
    chroma.landscape = look.size.x > look.size.y;
    chroma.preview = 1;
    chroma.backgroundOn = program.chromaBackground ? 1 : 0;

    if (program.chromaBackgroundPipeline) {
        [encoder setRenderPipelineState:program.chromaBackgroundPipeline];
        [encoder setVertexBytes:&chroma length:sizeof(chroma) atIndex:0];
        [encoder setFragmentBytes:&chroma length:sizeof(chroma) atIndex:0];
        [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    }
    [encoder setRenderPipelineState:program.chromaLine];
    NSUInteger count = MIN(lines.count, textures.count);
    for (NSUInteger index = 0; index < count; index++) {
        SGLyrBox *box = lines[index];
        SGLyrTextures *line = textures[index];
        SGLyrChromaLineData *data = [SGLyrChromaLineData lineDataForBox:box textures:line device:_device];
        if (!data) continue;
        SGLyrChromaLine record = {0};
        record.rect = (simd_float4){0, 0, 0, 0};
        record.size = (simd_float2){data.texRect.z, data.texRect.w};
        record.scale = 1;
        record.fade = 1;
        record.texRect = data.texRect;
        record.texelsPerPoint = (float)line.texelsPerPoint;
        record.em = data.em;
        record.index = (float)index;
        record.kind = box.isBreak ? 1 : 0;
        record.singing = 1;
        record.opacity = 1;
        record.start = data.start;
        record.end = data.end;
        record.duration = data.end - data.start;
        record.now = look.time;
        record.progress = record.duration > 0 ? MIN(MAX((record.now - record.start) / record.duration, 0), 1) : 1;
        record.sungEnd = data.end;
        record.seed = (float)(index * 0.37);
        record.side = (float)box.align;
        record.align = (float)box.align;
        record.blur = look.blur;
        record.wordCount = (float)data.wordCount;
        record.rowCount = (float)data.rowCount;
        record.activeWord = -1;
        record.parts = (float)box.parts;
        record.nextStart = data.end;
        record.prevEnd = data.start;
        [encoder setVertexBytes:&chroma length:sizeof(chroma) atIndex:0];
        [encoder setVertexBytes:&record length:sizeof(record) atIndex:1];
        [encoder setFragmentBytes:&chroma length:sizeof(chroma) atIndex:0];
        [encoder setFragmentBytes:&record length:sizeof(record) atIndex:1];
        [encoder setFragmentTexture:data.glyphs atIndex:0];
        [encoder setFragmentTexture:data.words atIndex:1];
        [encoder setFragmentTexture:data.data atIndex:2];
        [encoder drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
    }
}

- (void)encode:(id<MTLCommandBuffer>)command target:(id<MTLTexture>)target program:(SGLyrProgram *)program
        frame:(const SGLyrFrame *)frame lines:(NSArray<SGLyrBox *> *)lines
     textures:(NSArray<SGLyrTextures *> *)textures sound:(const SGLyrSound *)sound artwork:(id<MTLTexture>)artwork {
    if (!command || !target || !(program.line || program.chromaLine)) return;
    if (frame) _frame = *frame;
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    MTLRenderPassColorAttachmentDescriptor *attachment = pass.colorAttachments[0];
    attachment.texture = target;
    attachment.loadAction = MTLLoadActionClear;
    attachment.clearColor = MTLClearColorMake(0, 0, 0, 0);
    attachment.storeAction = MTLStoreActionStore;
    id<MTLRenderCommandEncoder> encoder = [command renderCommandEncoderWithDescriptor:pass];
    if (!encoder) return;
    if (program.chroma) {
        [self encodeChroma:encoder program:program frame:frame lines:lines textures:textures
                    sound:sound artwork:artwork target:target];
        [encoder endEncoding];
        return;
    }
    [encoder setRenderPipelineState:program.line];
    SGLyrFrame uniforms = _frame;
    [encoder setVertexBytes:&uniforms length:sizeof(uniforms) atIndex:1];
    [encoder setFragmentBytes:&uniforms length:sizeof(uniforms) atIndex:1];
    [encoder setFragmentTexture:_grey ?: [self placeholder:MTLPixelFormatBGRA8Unorm value:0x80] atIndex:3];
    NSUInteger count = MIN(lines.count, textures.count);
    for (NSUInteger index = 0; index < count; index++) {
        SGLyrBox *box = lines[index];
        SGLyrTextures *line = textures[index];
        if (!line.glyphs || !line.wordData.length || !box.wordCount) continue;
        id<MTLBuffer> buffer = [_bound objectForKey:box];
        if (!buffer) {
            [self bind:nil line:box textures:line];
            buffer = [_bound objectForKey:box];
        }
        if (!buffer) continue;
        [encoder setVertexBuffer:buffer offset:0 atIndex:0];
        [encoder setFragmentTexture:line.glyphs atIndex:0];
        [encoder setFragmentTexture:line.words ?: _noWords atIndex:1];
        [encoder setFragmentTexture:line.data ?: _noData atIndex:2];
        [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:box.wordCount * 6];
    }
    [encoder endEncoding];
}

@end
