// SpourLyricsLines - the lyrics-line contract: draw one line of glyphs and
// light the words that are being sung.
//
// Original Spour work: written from the contract's behaviour (glyph coverage
// in r, soft edge in g, glow in b, distance in a; the word map says which word
// a point belongs to and the line data says when it starts and ends). The
// frame and line blocks below are the port's ABI, not the effect.
#include <metal_stdlib>
using namespace metal;

// ---- frame ABI -----------------------------------------------------------------
struct ParamSlots { float4 inner[4]; };
struct KeyPalette { float4 inner[3]; };
struct SightRect { float4 inner[16]; };
struct SightLine { float4 inner[16]; };

struct ChromaLyricsFrame {
    float2 resolution;
    float2 viewSize;
    float pixelRatio;
    float time;
    float deltaTime;
    uint frameIndex;
    float4 safeArea;
    float4 column;
    float anchor;
    float position;
    float duration;
    float progress;
    float playing;
    float rate;
    float sinceTrackChange;
    float trackSeed;
    float lineCount;
    float focusLine;
    float focus;
    float timing;
    float inBreak;
    float nextLineIn;
    float sinceLineChange;
    float reduceMotion;
    float4 color0_;
    float4 color1_;
    float4 color2_;
    float4 accent;
    float4 sungColor;
    float4 unsungColor;
    float dim;
    float glow;
    float fade;
    float lowPower;
    ParamSlots paramSlots;
    float2 tilt;
    float beatPhase;
    float level;
    float bass;
    float mid;
    float treble;
    float beat;
    float beatCount;
    float bpm;
    float energy;
    float brightness;
    float motion;
    float heard;
    float backgroundScale;
    float sightCount;
    float4 gyro;
    KeyPalette key;
    SightRect sightRects;
    SightLine sightLines;
    float artworkReady;
    float em;
    float landscape;
    float preview;
    float backgroundOn;
    char pad[12];
};

struct ChromaLine {
    float4 rect;
    float2 size;
    float scale;
    float fade;
    float4 texRect;
    float texelsPerPoint;
    float em;
    float index;
    float kind;
    float distance;
    float state;
    float singing;
    float opacity;
    float start;
    float end;
    float duration;
    float now;
    float progress;
    float sungEnd;
    float seed;
    float side;
    float align;
    float blur;
    float wordCount;
    float rowCount;
    float activeWord;
    float lineTiming;
    float parts;
    float pad;
    float2 velocity;
    float nextStart;
    float prevEnd;
};

// ---- helpers -------------------------------------------------------------------

// One word as the line-data texture lays it out (rows 0 and 1).
struct WordRecord {
    float x0, x1;
    float start, end;
    int row, part;
    uint flags;
    int index;
};

// One text row (rows 2 and 3).
struct RowRecord {
    float top, height, baseline;
    int part;
    float x0, x1;
    int firstWord, wordCount;
};

constant uint kWordRTL = 4u;

static float4 glyphAt(float2 p, constant ChromaLine &line, sampler s,
                      texture2d<float> glyphs) {
    float2 uv = (p - line.texRect.xy) / max(line.texRect.zw, float2(0.0001));
    if (any(uv < 0.0) || any(uv > 1.0)) return float4(0.0);
    return glyphs.sample(s, uv, level(0.0));
}

static int wordAt(float2 p, constant ChromaLine &line, texture2d<uint> words) {
    int2 size = int2(words.get_width(), words.get_height());
    float2 uv = (p - line.texRect.xy) / max(line.texRect.zw, float2(0.0001));
    int2 texel = clamp(int2(floor(uv * float2(size))), int2(0), size - 1);
    int id = int(words.read(uint2(texel), 0).x);
    return (id >= 255 || id >= int(line.wordCount)) ? -1 : id;
}

static WordRecord wordRecord(int i, texture2d<float> data) {
    int k = clamp(i, 0, 254);
    float4 a = data.read(uint2(k, 0), 0);
    float4 b = data.read(uint2(k, 1), 0);
    return WordRecord{a.x, a.y, a.z, a.w, int(b.x), int(b.y), uint(b.z), int(b.w)};
}

static RowRecord rowRecord(int j, texture2d<float> data) {
    int k = clamp(j, 0, 255);
    float4 a = data.read(uint2(k, 2), 0);
    float4 b = data.read(uint2(k, 3), 0);
    return RowRecord{a.x, a.y, a.z, int(a.w), b.x, b.y, int(b.z), int(b.w)};
}

// The moment the singing front passes x inside this word.
static float sweepTime(WordRecord w, float x) {
    float s = clamp((x - w.x0) / max(w.x1 - w.x0, 0.001), 0.0, 1.0);
    if (w.flags & kWordRTL) s = 1.0 - s;
    return mix(w.start, w.end, s);
}

// The front's time at this point, or a far-future sentinel outside any word.
static float sweepAt(float2 p, constant ChromaLine &line, texture2d<uint> words,
                     texture2d<float> data) {
    int id = wordAt(p, line, words);
    if (id < 0) return 10000.0;
    return sweepTime(wordRecord(id, data), p.x);
}

// How long ago the front passed this point; negative means not yet sung.
static float ageAt(float2 p, constant ChromaLine &line, texture2d<uint> words,
                   texture2d<float> data) {
    return line.now - sweepAt(p, line, words, data);
}

static float4 lyric(float2 p, constant ChromaLine &line, sampler s,
                    texture2d<float> glyphs, texture2d<uint> words,
                    texture2d<float> data) {
    float4 g = glyphAt(p, line, s, glyphs);
    float lit = ageAt(p, line, words, data) >= 0.0 ? 1.0 : 0.0;
    float weight = clamp(line.opacity, 0.0, 1.0);
    // r is the crisp ink, b the glow; the glow is what follows the singing.
    return float4(g.x, g.z, g.z * lit, g.z * line.singing) * weight;
}

static float4 finish(float4 c, float fade) {
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, 0.0, 1.0), float4(0.0), bad) * clamp(fade, 0.0, 1.0);
}

struct SpourFragmentOut { float4 color [[color(0)]]; };

// ---- line pass -----------------------------------------------------------------

struct LineVarying {
    float4 position [[position]];
    float2 point [[user(loc0)]];
};

vertex LineVarying chromaLineVertex(uint id [[vertex_id]],
                                    constant ChromaLyricsFrame &frame [[buffer(0)]],
                                    constant ChromaLine &line [[buffer(1)]]) {
    float2 corner = float2(id & 1, (id >> 1) & 1);
    float2 local = line.texRect.xy + corner * line.texRect.zw;
    float2 view = line.rect.xy + local * line.scale;
    float2 clip = view / frame.viewSize * 2.0 - 1.0;
    LineVarying out;
    out.position = float4(clip.x, -clip.y, 0.0, 1.0);
    out.point = local;
    return out;
}

fragment SpourFragmentOut chromaLineFragment(LineVarying in [[stage_in]],
                                             constant ChromaLyricsFrame &frame [[buffer(0)]],
                                             constant ChromaLine &line [[buffer(1)]],
                                             texture2d<float> chromaGlyphTexture [[texture(0)]],
                                             texture2d<uint> chromaWordTexture [[texture(1)]],
                                             texture2d<float> chromaLineDataTexture [[texture(2)]]) {
    constexpr sampler glyphSampler(coord::normalized, address::clamp_to_edge,
                                   filter::linear);
    float4 color = lyric(in.point, line, glyphSampler, chromaGlyphTexture,
                         chromaWordTexture, chromaLineDataTexture);
    return SpourFragmentOut{finish(color, line.fade)};
}

// ---- background pass -----------------------------------------------------------

struct BackgroundVarying {
    float4 position [[position]];
    float2 point [[user(loc0)]];
};

vertex BackgroundVarying chromaBackgroundVertex(uint id [[vertex_id]],
                                               constant ChromaLyricsFrame &frame [[buffer(0)]]) {
    float2 corner = float2((id << 1) & 2, id & 2);
    BackgroundVarying out;
    out.position = float4(corner * 2.0 - 1.0, 0.0, 1.0);
    out.point = float2(corner.x, 1.0 - corner.y) * frame.viewSize;
    return out;
}

fragment SpourFragmentOut chromaBackgroundFragment(BackgroundVarying in [[stage_in]],
                                                   constant ChromaLyricsFrame &frame [[buffer(0)]]) {
    // The lyrics page draws its own backdrop; the contract's background is clear.
    return SpourFragmentOut{finish(float4(0.0), frame.fade)};
}
