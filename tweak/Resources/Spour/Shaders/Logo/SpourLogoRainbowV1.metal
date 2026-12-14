// SpourLogoRainbowV1 - colours flow slowly through the letters; tilt the phone
// to turn their direction.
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

struct RainbowParams {
    float amount;
    int palette;
    float scale;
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

static inline float2 tiltLight(float t, constant ChromaFrame &frame) {
    float2 drift = float2(sin(t * 0.31) * 0.45, sin(t * 0.19 + 1.3) * 0.3);
    float held = min(length(frame.tilt) * 3.0, 1.0);
    return mix(drift, frame.tilt * 0.6, held);
}

static inline float3 ring(float x, float3 a, float3 b, float3 c) {
    float k = fract(x) * 3.0;
    float f = smoothstep(0.0, 1.0, fract(k));
    if (k < 1.0) return mix(a, b, f);
    if (k < 2.0) return mix(b, c, f);
    return mix(c, a, f);
}

static inline float3 rainbowSpectrum(float x) {
    float hue = 0.6 * abs(fract(x) * 2.0 - 1.0);
    float3 k = clamp(abs(fract(float3(hue) + float3(1.0, 0.6666667, 0.33333334)) * 6.0 - float3(3.0)) - float3(1.0),
                     float3(0.0), float3(1.0));
    return mix(float3(1.0), k, 0.58);
}

static inline float3 palette(float x, float3 ink, RainbowParams params) {
    switch (params.palette) {
        case 1: return ring(x, float3(1.0, 0.42, 0.45), float3(1.0, 0.64, 0.36), float3(1.0, 0.85, 0.45));
        case 2: return ring(x, float3(0.2, 0.78, 1.0), float3(0.3, 0.92, 0.76), float3(0.25, 0.5, 1.0));
        case 3: return min(ink * (0.62 + 0.55 * (0.5 + 0.5 * cos(6.2831855 * x))), float3(1.0));
        default: return rainbowSpectrum(x);
    }
}

static float4 rainbow(float2 uv, constant ChromaFrame &frame,
                      sampler s, texture2d<float> tex, RainbowParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);
    if (logo.w <= 0.0) return float4(0.0);

    float aspect = max(frame.logoAspect, 1.0);
    // The tilt turns the direction the colours flow in.
    float2 light = tiltLight(frame.time * 0.6, frame);
    float turn = (0.35 + light.x * 0.9) - light.y * 0.4;
    float x = dot(p, float2(cos(turn), sin(turn))) / aspect * params.scale
            - frame.time * params.speed * 0.12;

    float3 ink = logo.xyz / float3(max(logo.w, 0.0001));
    float lum = dot(ink, float3(0.2126, 0.7152, 0.0722));
    float3 colour = palette(x, ink, params) * (params.palette == 3 ? 1.0 : mix(0.8, 1.0, lum));
    return float4(mix(ink, colour, params.amount) * logo.w, logo.w) * frame.logoReady;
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
    RainbowParams params;
    params.amount = frame.paramSlots.v[0].x;
    params.palette = static_cast<int>(rint(frame.paramSlots.v[0].y));
    params.scale = frame.paramSlots.v[0].z;
    params.speed = frame.paramSlots.v[0].w;
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = rainbow(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
