// SpourLogoBrushed - brushed metal letters with a fine grain and a soft
// streak of light that follows the phone's tilt.
//
// Spour's own implementation, written from the effect's visual behaviour.
// The ChromaFrame block and the chromaVertex/chromaFragment entry points are
// the port's ABI. Public-domain building blocks are credited where used.

#include <metal_stdlib>
using namespace metal;

// ---------------------------------------------------------------------------
// ABI: the frame uniform (buffer 0). Field order and types are fixed by the
// host; only the names matter to the harness.
// ---------------------------------------------------------------------------
struct Row4 { float4 v[4]; };
struct Row3 { float4 v[3]; };
struct Row96 { float4 v[96]; };
struct Row32 { float4 v[32]; };
struct Row8 { float4 v[8]; };
struct Row2 { float4 v[2]; };

struct ChromaFrame {
    float2 resolution;
    float2 focus;
    float focusRadius;
    float time;
    float deltaTime;
    uint frameIndex;
    float motion;
    float level;
    float bass;
    float mid;
    float treble;
    float beat;
    float beatCount;
    float bpm;
    float energy;
    float brightness;
    float position;
    float duration;
    float progress;
    float playing;
    float sinceTrackChange;
    float trackSeed;
    float2 tilt;
    float clipReady;
    float textReady;
    float4 textAspect;
    float4 color0_;
    float4 color1_;
    float4 color2_;
    float4 accent;
    Row3 key;
    Row4 paramSlots;
    float lyricsReady;
    float lyricsTiming;
    float lyricIndex;
    float lyricCount;
    Row4 lyricLines;
    Row96 lyricWords;
    float4 safeArea;
    float isTablet;
    float aspectRatio;
    float pixelsPerPoint;
    float landscape;
    Row4 paramSlotsMore;
    Row4 touches;
    Row4 touchTimes;
    float4 tap;
    float touchCount;
    float touchDown;
    float sinceTouch;
    float pinch;
    Row32 elementRects;
    Row32 elementStates;
    float2 tiltSmooth;
    float levelSmooth;
    float bassSmooth;
    Row8 labelRects;
    Row8 labelSizes;
    float tapCount;
    float downCount;
    float upCount;
    int tapElement;
    float newTaps;
    float newDowns;
    float newUps;
    int downElement;
    int4 touchElements;
    Row2 labelChars;
    float discReady;
    float discReal;
    float logoReady;
    float logoAspect;
    float logoReal;
    float photoReady;
    float beatPhase;
    float beatConfidence;
};

// The knobs this effect exposes: tone of the metal, and how strong the grain is.
struct BrushParams {
    int tone;
    float grain;
};

// ---------------------------------------------------------------------------
// Small shared pieces
// ---------------------------------------------------------------------------

// Logo space: the focused square, scaled to the logo's own box.
static inline float2 logoSpace(float2 uv, constant ChromaFrame &frame) {
    float2 p = (uv - frame.focus) * frame.resolution
             / float2(0.5 * min(frame.resolution.x, frame.resolution.y));
    return p / float2(max(2.0 * frame.focusRadius, 1e-6))
         + float2(0.5 * frame.logoAspect, 0.5);
}

// One texel of the logo atlas, or zero outside the atlas box.
static inline float4 logoAtlas(float2 p, constant ChromaFrame &frame,
                               sampler s, texture2d<float> tex) {
    float aspect = frame.logoAspect;
    bool inside = aspect > 0.0 && p.x >= 0.0 && p.x <= aspect && p.y >= 0.0 && p.y <= 1.0;
    float4 c = tex.sample(s, float2(p.x / max(aspect, 1e-6), 1.0 - p.y), level(0.0));
    return inside ? c : float4(0.0);
}

// Dave Hoskins style 2D value hash, then smoothed value noise on top.
static inline float hash2d(float2 q) {
    float2 v = fract(q * float2(123.34, 456.21));
    v += dot(v, v + 45.32);
    return fract(v.x * v.y);
}

static inline float valueNoise(float2 p) {
    float2 cell = floor(p);
    float2 f = fract(p);
    float2 w = f * f * (3.0 - 2.0 * f);
    float a = hash2d(cell);
    float b = hash2d(cell + float2(1.0, 0.0));
    float c = hash2d(cell + float2(0.0, 1.0));
    float d = hash2d(cell + float2(1.0, 1.0));
    return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

// Light direction: a slow drift, replaced by the phone's tilt when it is held.
static inline float2 tiltLight(float t, constant ChromaFrame &frame) {
    float2 drift = float2(sin(t * 0.31) * 0.45, sin(t * 0.19 + 1.3) * 0.3);
    float held = min(length(frame.tilt) * 3.0, 1.0);
    return mix(drift, frame.tilt * 0.6, held);
}

// Coverage of the logo, used to read its edge slope.
static inline float logoAlpha(float2 p, constant ChromaFrame &frame,
                              sampler s, texture2d<float> tex) {
    return logoAtlas(p, frame, s, tex).w;
}

static inline float2 logoSlope(float2 p, float r, constant ChromaFrame &frame,
                               sampler s, texture2d<float> tex) {
    float dx = logoAlpha(p + float2(r, 0.0), frame, s, tex)
             - logoAlpha(p - float2(r, 0.0), frame, s, tex);
    float dy = logoAlpha(p + float2(0.0, r), frame, s, tex)
             - logoAlpha(p - float2(0.0, r), frame, s, tex);
    return float2(dx, dy);
}

// The metal's base colour for a chosen tone.
static inline float3 metalTone(float3 ink, BrushParams params) {
    switch (params.tone) {
        case 1:  return float3(0.92, 0.74, 0.44);
        case 2:  return float3(0.9, 0.56, 0.42);
        case 3:  return mix(ink / float3(max(max(max(ink.x, ink.y), ink.z), 0.05)), float3(1.0), 0.3);
        default: return float3(0.8, 0.82, 0.85);
    }
}

// ---------------------------------------------------------------------------
// Effect
// ---------------------------------------------------------------------------
static float4 brushed(float2 uv, constant ChromaFrame &frame,
                      sampler s, texture2d<float> tex, BrushParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);
    if (logo.w <= 0.0) return float4(0.0);

    // Pixel size in logo space, and how thick one point is.
    float px = 1.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float pt = px * max(frame.pixelsPerPoint, 1.0);

    float aspect = max(frame.logoAspect, 0.001);
    float3 ink = logo.xyz / float3(max(logo.w, 0.0001));
    float2 tilt = tiltLight(frame.time * 0.7, frame);

    // Three octaves of stretched noise: across the letters it is very fine,
    // along them it stretches into the brushed grain.
    float fine = max(0.3 * pt, 1.0 * px);
    float n1 = valueNoise(float2(p.x / (12.0 * pt), p.y / fine));
    float n2 = valueNoise(float2(p.x / (4.0 * pt), p.y / (2.2 * fine)) + float2(7.0));
    float n3 = valueNoise(float2(p.x / (40.0 * pt), p.y / (0.7 * fine)) + float2(3.0));
    float groove = n1 * 0.5 + n2 * 0.3 + n3 * 0.2;

    // A soft streak of light that slides with the tilt.
    float x = p.x / aspect;
    float band = (x - (0.5 - tilt.x * 0.9));
    float k = band / 0.11;
    float k2 = band / 0.45;
    float streak = exp(-k * k) * (0.45 + 0.9 * groove) + exp(-k2 * k2) * 0.18;

    // A gentle vertical shading, and the edge lit from the tilt direction.
    float room = 0.7 + 0.12 * (p.y - 0.5) * (1.0 + 2.0 * tilt.y);
    float2 toLight = normalize(tilt * 1.4 + float2(-0.45, 0.6));
    float2 slope = logoSlope(p, max(0.5 * pt, 1.2 * px), frame, s, tex);
    float facing = dot(-slope, toLight);

    float light = room + streak * 0.55
                + (groove - 0.5) * 0.25 * params.grain
                + 0.3 * max(facing, 0.0) - 0.25 * max(-facing, 0.0);

    float3 tone = metalTone(ink, params);
    float3 metal = tone * min(light, 1.0) + (float3(1.0) - tone) * max(light - 1.0, 0.0);
    return float4(min(metal, float3(1.0)) * logo.w, logo.w) * frame.logoReady;
}

// ---------------------------------------------------------------------------
// Entry points (ABI names)
// ---------------------------------------------------------------------------
struct ChromaVertexOut {
    float4 position [[position]];
};

vertex ChromaVertexOut chromaVertex(uint vid [[vertex_id]]) {
    float2 corner = float2(static_cast<float>((vid << 1u) & 2u), static_cast<float>(vid & 2u));
    ChromaVertexOut out;
    out.position = float4(corner * 2.0 - float2(1.0), 0.0, 1.0);
    return out;
}

fragment float4 chromaFragment(float4 position [[position]],
                               constant ChromaFrame &frame [[buffer(0)]],
                               texture2d<float> chromaLogoTexture [[texture(10)]]) {
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    BrushParams params;
    params.tone = static_cast<int>(rint(frame.paramSlots.v[0].x));
    params.grain = frame.paramSlots.v[0].y;
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = brushed(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
