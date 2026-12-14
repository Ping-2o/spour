// SpourLogoRiso - grainy riso ink, with a second colour printed slightly out of
// register underneath.
//
// Spour's own implementation, written from the effect's visual behaviour.
// The ChromaFrame block and the chromaVertex/chromaFragment entry points are
// the port's ABI.

#include <metal_stdlib>
using namespace metal;

struct Row4 { float4 v[4]; };
struct Row3 { float4 v[3]; };
struct Row96 { float4 v[96]; };
struct Row32 { float4 v[32]; };
struct Row8 { float4 v[8]; };
struct Row2 { float4 v[2]; };

struct ChromaFrame {
    float2 resolution; float2 focus; float focusRadius; float time; float deltaTime;
    uint frameIndex; float motion; float level; float bass; float mid; float treble;
    float beat; float beatCount; float bpm; float energy; float brightness; float position;
    float duration; float progress; float playing; float sinceTrackChange; float trackSeed;
    float2 tilt; float clipReady; float textReady; float4 textAspect;
    float4 color0_; float4 color1_; float4 color2_; float4 accent;
    Row3 key; Row4 paramSlots;
    float lyricsReady; float lyricsTiming; float lyricIndex; float lyricCount;
    Row4 lyricLines; Row96 lyricWords; float4 safeArea;
    float isTablet; float aspectRatio; float pixelsPerPoint; float landscape;
    Row4 paramSlotsMore; Row4 touches; Row4 touchTimes; float4 tap;
    float touchCount; float touchDown; float sinceTouch; float pinch;
    Row32 elementRects; Row32 elementStates; float2 tiltSmooth;
    float levelSmooth; float bassSmooth; Row8 labelRects; Row8 labelSizes;
    float tapCount; float downCount; float upCount; int tapElement;
    float newTaps; float newDowns; float newUps; int downElement; int4 touchElements;
    Row2 labelChars; float discReady; float discReal; float logoReady;
    float logoAspect; float logoReal; float photoReady; float beatPhase; float beatConfidence;
};

struct RisoParams {
    int second;
    float offset;
    float grain;
};

static inline float2 logoSpace(float2 uv, constant ChromaFrame &frame) {
    float2 p = (uv - frame.focus) * frame.resolution
             / float2(0.5 * min(frame.resolution.x, frame.resolution.y));
    return p / float2(max(2.0 * frame.focusRadius, 1e-6))
         + float2(0.5 * frame.logoAspect, 0.5);
}

static inline float4 logoAtlas(float2 p, constant ChromaFrame &frame,
                               sampler s, texture2d<float> tex) {
    float aspect = frame.logoAspect;
    bool inside = aspect > 0.0 && p.x >= 0.0 && p.x <= aspect && p.y >= 0.0 && p.y <= 1.0;
    float4 c = tex.sample(s, float2(p.x / max(aspect, 1e-6), 1.0 - p.y), level(0.0));
    return inside ? c : float4(0.0);
}

static inline uint pcg(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

static inline uint hashBits(float x) {
    uint bits = as_type<uint>(x);
    return (bits & 2147483647u) == 0u ? 0u : bits;
}

static inline float hash21(float2 p) {
    uint a = hashBits(p.x);
    uint b = pcg(hashBits(p.y) + 2654435769u);
    return float(pcg(a ^ b) >> 8u) / 16777216.0;
}

static inline float hash2d(float2 q) {
    float2 v = fract(q * float2(123.34, 456.21));
    v += dot(v, v + 45.32);
    return fract(v.x * v.y);
}

static inline float valueNoise(float2 p) {
    float2 cell = floor(p);
    float2 f = fract(p);
    float2 w = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash2d(cell), hash2d(cell + float2(1, 0)), w.x),
               mix(hash2d(cell + float2(0, 1)), hash2d(cell + float2(1, 1)), w.x), w.y);
}

static inline float2 grad2(float2 cell) {
    float a = hash21(cell) * 6.2831855;
    return float2(cos(a), sin(a));
}

// 2D simplex noise, scaled to roughly -1..1.
static inline float simplexNoise(float2 p) {
    float2 i = floor(p + (p.x + p.y) * 0.36602542);
    float2 a = (p - i) + (i.x + i.y) * 0.21132487;
    float2 o = (a.x > a.y) ? float2(1.0, 0.0) : float2(0.0, 1.0);
    float2 b = (a - o) + float2(0.21132487);
    float2 c = (a - float2(1.0)) + float2(2.0 * 0.21132487);
    float3 t = max(float3(0.5) - float3(dot(a, a), dot(b, b), dot(c, c)), float3(0.0));
    float3 n = t * t * t * t * float3(dot(a, grad2(i)), dot(b, grad2(i + o)), dot(c, grad2(i + float2(1.0))));
    return 70.0 * (n.x + n.y + n.z);
}

// One ink's coverage: a laid-paper density broken up by grain and a simplex field.
static inline float inkCover(float2 q, float seed, RisoParams params) {
    float laid = valueNoise(q * 0.09 + float2(seed)) * 0.7
               + valueNoise((q * 0.3 + float2(seed)) + float2(3.3)) * 0.3;
    float density = 1.0 - params.grain * (0.14 + 0.36 * smoothstep(0.35, 0.75, laid));
    float n = 0.5 + 0.5 * simplexNoise(q + float2(seed * 3.1));
    return clamp((density - n) * 3.5 + 0.55, 0.0, 1.0);
}

static inline float3 secondInk(RisoParams params) {
    switch (params.second) {
        case 1: return float3(0.0, 0.47, 0.75);
        case 2: return float3(1.0, 0.91, 0.0);
        default: return float3(1.0, 0.28, 0.69);
    }
}

static float4 riso(float2 uv, constant ChromaFrame &frame,
                   sampler s, texture2d<float> tex, RisoParams params) {
    float px = 1.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float pt = px * max(frame.pixelsPerPoint, 1.0);
    float2 p = logoSpace(uv, frame);
    float2 q = p / float2(max(0.8 * pt, 2.2 * px));

    float4 logo = logoAtlas(p, frame, s, tex);
    float3 ink = logo.xyz / float3(max(logo.w, 0.0001));
    float topA = logo.w * inkCover(q, 0.0, params) * 0.94;

    float4 under = float4(0.0);
    if (params.second != 3) {
        // The second plate is printed a little off-register.
        float2 shift = float2(0.8, -0.6) * mix(0.3, 2.5, params.offset) * pt;
        float4 lower = logoAtlas(p - shift, frame, s, tex);
        float a = lower.w * inkCover(q, 57.0, params) * 0.92;
        under = float4(secondInk(params) * a, a);
    }
    return (float4(ink * topA, topA) + under * (1.0 - topA)) * frame.logoReady;
}

struct ChromaVertexOut { float4 position [[position]]; };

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
    RisoParams params;
    params.second = static_cast<int>(rint(frame.paramSlots.v[0].x));
    params.offset = frame.paramSlots.v[0].y;
    params.grain = frame.paramSlots.v[0].z;
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = riso(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
