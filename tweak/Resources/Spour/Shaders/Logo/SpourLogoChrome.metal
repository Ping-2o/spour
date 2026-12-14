// SpourLogoChrome - polished chrome letters reflecting a bright horizon that
// rolls as the phone tilts.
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

struct ChromeParams {
    float amount;
    float bevel;
    float roughness;
    float crinkle;
    int tone;
};

// --- shared geometry ------------------------------------------------------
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

static inline float2 tiltLight(float t, constant ChromaFrame &frame) {
    float2 drift = float2(sin(t * 0.31) * 0.45, sin(t * 0.19 + 1.3) * 0.3);
    float held = min(length(frame.tilt) * 3.0, 1.0);
    return mix(drift, frame.tilt * 0.6, held);
}

// --- gradient noise -------------------------------------------------------
static inline uint pcg(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

static inline uint hashBits(float x) {
    uint bits = as_type<uint>(x);
    return (bits & 2147483647u) == 0u ? 0u : bits;
}

static inline float hashUnit(uint v) {
    return float(pcg(v) >> 8u) / 16777216.0;
}

static inline float hash21(float2 p) {
    uint a = hashBits(p.x);
    uint b = pcg(hashBits(p.y) + 2654435769u);
    return hashUnit(a ^ b);
}

static inline float2 gradient2(float2 cell) {
    float a = hash21(cell) * 6.2831855;
    return float2(cos(a), sin(a));
}

static inline float perlin(float2 p) {
    float2 i = floor(p);
    float2 f = p - i;
    float2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float a = dot(gradient2(i), f);
    float b = dot(gradient2(i + float2(1.0, 0.0)), f - float2(1.0, 0.0));
    float c = dot(gradient2(i + float2(0.0, 1.0)), f - float2(0.0, 1.0));
    float d = dot(gradient2(i + float2(1.0, 1.0)), f - float2(1.0, 1.0));
    return 1.4142135 * mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// --- studio light ---------------------------------------------------------
// A soft horizon: dark floor, bright sky, and a thin bright line at the horizon.
static inline float studio(float e, float rough) {
    float w = 0.03 + rough * 0.3;
    float sky = mix(0.6, 1.0, smoothstep(0.0, 0.9, e));
    float ground = mix(0.08 + rough * 0.3, 0.45, 1.0 - smoothstep(-1.1, -0.15, e));
    float line = exp(-e * e / ((0.02 + rough * 0.12) * (0.02 + rough * 0.12)));
    return mix(ground, sky, smoothstep(-w, w, e)) + line * mix(0.8, 0.35, rough);
}

static inline float3 metalTint(float3 ink, ChromeParams params) {
    switch (params.tone) {
        case 1: return float3(1.0, 0.78, 0.38);
        case 2: return float3(0.98, 0.72, 0.64);
        case 3: return float3(0.96, 0.6, 0.42);
        case 4: return mix(ink / float3(max(max(max(ink.x, ink.y), ink.z), 0.05)), float3(1.0), 0.2);
        default: return float3(0.93, 0.95, 0.98);
    }
}

static float4 chrome(float2 uv, constant ChromaFrame &frame,
                     sampler s, texture2d<float> tex, ChromeParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);
    if (logo.w <= 0.0) return float4(0.0);

    float aspect = max(frame.logoAspect, 0.001);
    float pixel = 1.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float2 tilt = tiltLight(frame.time * 0.8, frame);
    float3 ink = logo.xyz / float3(max(logo.w, 0.0001));

    // The bevel is read as a two-scale slope of the mask.
    float bevel = mix(1.5 * pixel, 0.045, params.bevel);
    float2 g = 0.5 * (logoSlope(p, bevel, frame, s, tex)
                   + logoSlope(p, 0.45 * bevel, frame, s, tex));

    // Crinkles bend the normal with a couple of perlin octaves.
    float2 bend = float2(0.0);
    if (params.crinkle > 0.0) {
        float2 q = p * 30.0;
        float n0 = perlin(q) + 0.5 * perlin(q * 2.3 + float2(7.0));
        float nx = perlin(q + float2(0.35, 0.0)) + 0.5 * perlin((q + float2(0.35, 0.0)) * 2.3 + float2(7.0));
        float ny = perlin(q + float2(0.0, 0.35)) + 0.5 * perlin((q + float2(0.0, 0.35)) * 2.3 + float2(7.0));
        bend = (float2(nx - n0, ny - n0) / float2(0.35)) * 0.14 * params.crinkle;
    }
    float3 normal = normalize(float3(-g * 1.6 - bend, 1.0));

    // The reflected horizon: vertical position plus the tilt, and the roll.
    float x = p.x / aspect - 0.5;
    float e = (p.y - 0.52) * 1.15 + normal.y * 1.4 - tilt.y * 0.7 + (x * tilt.x) * 0.5;
    float bright = studio(e, params.roughness);

    // A narrow strip of reflected light, then a specular glint.
    float strip = normal.x * 1.4 + x * 0.7 - tilt.x * 0.9;
    bright += exp(-strip * strip / 0.02) * 0.45 * (1.0 - params.roughness * 0.6);
    float3 toLight = normalize(float3(tilt * 1.3 + float2(-0.3, 0.5), 1.0));
    float3 halfway = normalize(toLight + float3(0.0, 0.0, 1.0));
    bright += pow(max(dot(normal, halfway), 0.0), mix(160.0, 30.0, params.roughness)) * 0.8;

    float3 tint = metalTint(ink, params);
    float3 metal = tint * min(bright, 1.0) + (float3(1.0) - tint) * max(bright - 1.0, 0.0);
    return float4(mix(ink, min(metal, float3(1.0)), params.amount) * logo.w, logo.w) * frame.logoReady;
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
    ChromeParams params;
    params.amount = frame.paramSlots.v[0].x;
    params.bevel = frame.paramSlots.v[0].y;
    params.roughness = frame.paramSlots.v[0].z;
    params.crinkle = frame.paramSlots.v[0].w;
    params.tone = static_cast<int>(rint(frame.paramSlots.v[1].x));
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = chrome(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
