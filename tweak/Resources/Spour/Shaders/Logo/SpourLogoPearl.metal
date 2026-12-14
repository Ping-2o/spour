// SpourLogoPearl - milky nacre whose soft colours shift in place as you tilt
// the phone.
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

struct PearlParams {
    float amount;
    float size;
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

static inline float2 grad2(float2 cell) {
    float a = hash21(cell) * 6.2831855;
    return float2(cos(a), sin(a));
}

static inline float perlin(float2 p) {
    float2 i = floor(p);
    float2 f = p - i;
    float2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float a = dot(grad2(i), f);
    float b = dot(grad2(i + float2(1.0, 0.0)), f - float2(1.0, 0.0));
    float c = dot(grad2(i + float2(0.0, 1.0)), f - float2(0.0, 1.0));
    float d = dot(grad2(i + float2(1.0, 1.0)), f - float2(1.0, 1.0));
    return 1.4142135 * mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static inline float2 tiltLight(float t, constant ChromaFrame &frame) {
    float2 drift = float2(sin(t * 0.31) * 0.45, sin(t * 0.19 + 1.3) * 0.3);
    float held = min(length(frame.tilt) * 3.0, 1.0);
    return mix(drift, frame.tilt * 0.6, held);
}

// Five pearl tints blended around a ring.
static inline float3 nacreStop(int i) {
    switch (clamp(i, 0, 4)) {
        case 0: return float3(1.0, 0.8, 0.86);
        case 1: return float3(1.0, 0.88, 0.76);
        case 2: return float3(0.97, 0.95, 0.78);
        case 3: return float3(0.8, 0.96, 0.86);
        default: return float3(0.76, 0.9, 1.0);
    }
}

static inline float3 nacre(float x) {
    float k = abs(fract(x * 0.5) * 2.0 - 1.0) * 3.999;
    int i = static_cast<int>(floor(k));
    return mix(nacreStop(i), nacreStop(min(i + 1, 4)), smoothstep(0.0, 1.0, fract(k)));
}

// The growth rings: a warped gradient field that the nacre phase rides on.
static inline float growth(float2 q) {
    float2 warp = float2(perlin(q * 0.23), perlin(q * 0.23 + float2(5.2)));
    float rings = perlin(float2(q.x * 0.22, q.y * 0.4) + warp * 0.8);
    return q.y * 0.55 + q.x * 0.12 + rings * 1.5;
}

static float4 pearl(float2 uv, constant ChromaFrame &frame,
                    sampler s, texture2d<float> tex, PearlParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);
    if (logo.w <= 0.0) return float4(0.0);

    float px = 1.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float pt = px * max(frame.pixelsPerPoint, 1.0);
    float3 ink = logo.xyz / float3(max(logo.w, 0.0001));
    float2 tilt = tiltLight(frame.time * 0.7, frame);

    // Rings plus their slope give the phase and the sheen direction.
    float2 q = p / float2(mix(3.0, 8.0, params.size) * pt);
    float g0 = growth(q);
    float2 lean = float2(growth(q + float2(0.25, 0.0)) - g0,
                        growth(q + float2(0.0, 0.25)) - g0) / float2(0.25);
    float phase = g0 * 0.6 + dot(lean, tilt) * 0.8 + dot(tilt, float2(0.4, 0.25));

    float3 film = nacre(phase);
    float layers = 0.5 + 0.5 * sin(g0 * 18.849556);
    float sheen = clamp(dot(lean, tilt) * 0.25, 0.0, 0.18);
    float3 base = mix(ink, float3(0.96, 0.95, 0.93), 0.35);
    float3 colour = base * mix(float3(1.0), film, 0.7 * params.amount) * (0.9 + 0.06 * layers)
                  + float3(sheen);
    return float4(min(colour, float3(1.0)) * logo.w, logo.w) * frame.logoReady;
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
    PearlParams params;
    params.amount = frame.paramSlots.v[0].x;
    params.size = frame.paramSlots.v[0].y;
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = pearl(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
