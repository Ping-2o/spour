// SpourLogoFloatV1 - the logo hovers and bobs slowly over a soft shadow; tilt
// the phone for depth.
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

struct FloatParams {
    float lift;
    float bob;
    float shadow;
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

// --- PCG hash -------------------------------------------------------------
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

static float4 floatEffect(float2 uv, constant ChromaFrame &frame,
                          sampler s, texture2d<float> tex, FloatParams params) {
    float2 p = logoSpace(uv, frame);

    float period = mix(10.0, 5.0, params.bob);
    float rise = 0.5 + 0.5 * sin(frame.time * 6.2831855 / period);
    float lift = mix(0.0, 0.07, params.lift);
    float height = lift * (0.3 + 0.7 * rise);

    float4 logo = logoAtlas(p - float2(frame.tilt.x * 0.03,
                                      (height - 0.5 * lift) + frame.tilt.y * 0.02), frame, s, tex);
    float2 shadowAt = p - float2(-frame.tilt.x * 0.025, (-0.035 - height * 0.8) - 0.5 * lift);
    float radius = 0.025 + height * 0.7;

    // A per-pixel spin angle so the shadow's taps don't form a visible rosette.
    float2 pixel = floor(uv * frame.resolution);
    float2 seed = hash22(pixel);
    float spin = seed.x * 6.2831855;

    float sum = 0.0;
    float weight = 0.0;
    for (int i = 0; i < 12; i++) {
        float f = (float(i) + seed.y) / 12.0;
        float a = float(i) * 2.3999631 + spin;
        float w = exp(-2.5 * f);
        sum += logoAtlas(shadowAt + float2(cos(a), sin(a)) * sqrt(f) * radius, frame, s, tex).w * w;
        weight += w;
    }
    float shade = (sum / weight) * params.shadow * mix(0.75, 0.45, rise);
    return (logo + float4(0.0, 0.0, 0.0, shade) * (1.0 - logo.w)) * frame.logoReady;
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
    FloatParams params;
    params.lift = frame.paramSlots.v[0].x;
    params.bob = frame.paramSlots.v[0].y;
    params.shadow = frame.paramSlots.v[0].z;
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = floatEffect(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
