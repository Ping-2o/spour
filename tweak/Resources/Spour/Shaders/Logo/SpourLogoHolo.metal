// SpourLogoHolo - pastel rainbow foil on the letters whose colours turn in
// place as the phone tilts.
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

struct HoloParams {
    float amount;
    float spread;
    float grain;
    float speed;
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

static inline float2 driftLight(float t) {
    return float2(sin(t * 0.31) * 0.45, sin(t * 0.19 + 1.3) * 0.3);
}

// Five pastel stops blended around a ring.
static inline float3 holoStop(int i) {
    switch (clamp(i, 0, 4)) {
        case 0: return float3(0.6, 0.8, 1.0);
        case 1: return float3(0.55, 0.95, 1.0);
        case 2: return float3(0.7, 1.0, 0.8);
        case 3: return float3(1.0, 0.9, 0.58);
        default: return float3(1.0, 0.72, 0.72);
    }
}

static inline float3 foilRamp(float x) {
    float k = abs(fract(x * 0.5) * 2.0 - 1.0) * 3.999;
    int i = static_cast<int>(floor(k));
    return mix(holoStop(i), holoStop(min(i + 1, 4)), smoothstep(0.0, 1.0, fract(k)));
}

static float4 holo(float2 uv, constant ChromaFrame &frame,
                   sampler s, texture2d<float> tex, HoloParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);
    if (logo.w <= 0.0) return float4(0.0);

    float aspect = max(frame.logoAspect, 0.001);
    float pixel = 1.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float2 drift = driftLight(frame.time * params.speed);
    float held = min(length(frame.tilt) * 3.0, 1.0);
    float2 tilt = mix(drift, frame.tilt * 0.6, held);
    float3 ink = logo.xyz / float3(max(logo.w, 0.0001));

    // Per-cell grain, and a warped direction field that shifts the rainbow.
    float2 cell = floor(p / float2(max(0.012, 3.0 * pixel)));
    float grain = (hash21(cell) - 0.5) * params.grain;
    float2 dir = float2(0.8574929, 0.5144958);
    float2 warp = float2(valueNoise(p * 1.1 + float2(3.0)),
                        valueNoise(p * 1.1 + float2(41.0))) * 2.0 - float2(1.0);
    float turn = dot(warp, frame.tilt * 0.6 * held) * 2.2;
    float phase = dot(p, dir) * 0.9 * params.spread + dot(drift, float2(1.1, 0.7)) + turn + grain * 0.3;

    float3 colour = foilRamp(phase);

    // A bright band where the tilt brings the foil into the light.
    float band = dot(float2(p.x / aspect, p.y) - float2(0.5), float2(0.9119215, 0.41036466))
               - (tilt.x * 0.7 + tilt.y * 0.35);
    float facing = exp(-band * band / 0.06);
    float flash = smoothstep(0.93, 1.0, hash21(cell + float2(17.0))) * facing * (0.5 + 0.5 * params.grain);

    colour = colour * (0.78 + 0.3 * facing) + float3(flash * 0.6);
    float lum = dot(ink, float3(0.2126, 0.7152, 0.0722));
    float3 foiled = min(colour * mix(0.5, 1.0, lum), float3(1.0));
    return float4(mix(ink, foiled, params.amount) * logo.w, logo.w) * frame.logoReady;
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
    HoloParams params;
    params.amount = frame.paramSlots.v[0].x;
    params.spread = frame.paramSlots.v[0].y;
    params.grain = frame.paramSlots.v[0].z;
    params.speed = frame.paramSlots.v[0].w;
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = holo(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
