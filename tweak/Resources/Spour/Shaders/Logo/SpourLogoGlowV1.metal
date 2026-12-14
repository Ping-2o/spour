// SpourLogoGlowV1 - a soft halo in the logo's own colour that breathes slowly
// round the letters.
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

struct GlowParams {
    float amount;
    float radius;
    float breathe;
    int tint;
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

static inline float2 hash22(float2 p) {
    uint a = hashBits(p.x);
    uint b = pcg(hashBits(p.y) + 2654435769u);
    uint c = pcg(a ^ b);
    uint d = pcg(c);
    return float2(float(c >> 8u), float(d >> 8u)) / float2(16777216.0);
}

static inline float3 haloLight(float4 halo, GlowParams params) {
    switch (params.tint) {
        case 1: return float3(1.0);
        case 2: return float3(1.0, 0.86, 0.66);
        default: {
            float3 c = halo.xyz / float3(max(halo.w, 0.0001));
            return c / float3(max(max(max(c.x, c.y), c.z), 0.2));
        }
    }
}

static float4 glow(float2 uv, constant ChromaFrame &frame,
                   sampler s, texture2d<float> tex, GlowParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);

    float radius = mix(0.03, 0.2, params.radius);
    float2 centre = p - frame.tilt * 0.015;

    // A dense golden-angle halo: each tap reads the logo, weighted to the centre.
    float2 pixel = floor(uv * frame.resolution);
    float2 seed = hash22(pixel);
    float spin = seed.x * 6.2831855;
    float4 sum = float4(0.0);
    float weight = 0.0;
    for (int i = 0; i < 32; i++) {
        float f = (float(i) + seed.y) / 32.0;
        float a = float(i) * 2.3999631 + spin;
        float w = exp(-2.2 * f);
        sum += logoAtlas(centre + float2(cos(a), sin(a)) * sqrt(f) * radius, frame, s, tex) * w;
        weight += w;
    }
    float4 halo = sum / float4(weight);

    float breath = 1.0 + params.breathe * 0.3 * sin(frame.time * 6.2831855 / 9.0);
    float strength = (1.0 - exp(-halo.w * 2.6)) * params.amount * breath;
    float4 haloGlow = float4(haloLight(halo, params) * strength, strength * 0.55);
    return (logo + haloGlow * (1.0 - logo.w)) * frame.logoReady;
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
    GlowParams params;
    params.amount = frame.paramSlots.v[0].x;
    params.radius = frame.paramSlots.v[0].y;
    params.breathe = frame.paramSlots.v[0].z;
    params.tint = static_cast<int>(rint(frame.paramSlots.v[0].w));
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = glow(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
