// SpourLogoEnamel - glossy enamel in a polished metal outline, like a pin;
// tilt the phone to move the reflection.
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

struct EnamelParams {
    int metalKind;
    float gloss;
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

static inline float3 metalColour(EnamelParams params) {
    switch (params.metalKind) {
        case 1: return float3(0.84, 0.86, 0.89);
        case 2: return float3(0.3, 0.31, 0.34);
        case 3: return float3(0.96, 0.7, 0.62);
        default: return float3(1.0, 0.79, 0.4);
    }
}

static float4 enamel(float2 uv, constant ChromaFrame &frame,
                     sampler s, texture2d<float> tex, EnamelParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);
    if (logo.w <= 0.0) return float4(0.0);

    float px = 1.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float pt = px * max(frame.pixelsPerPoint, 1.0);
    float aspect = max(frame.logoAspect, 0.001);
    float3 ink = logo.xyz / float3(max(logo.w, 0.0001));
    float2 tilt = tiltLight(frame.time * 0.7, frame);
    float2 toLight = normalize(tilt * 1.4 + float2(-0.45, 0.6));

    // How far the nearest edge is, by probing six directions.
    float width = max(0.85 * pt, 2.0 * px);
    float least = 1.0;
    for (int i = 0; i < 6; i++) {
        float a = float(i) * 1.0471976 + 0.26;
        least = min(least, logoAlpha(p + float2(cos(a), sin(a)) * width, frame, s, tex));
    }

    float enamelFill = smoothstep(0.35, 0.75, least);
    float2 slope = logoSlope(p, 0.5 * width, frame, s, tex);
    float2 outward = -slope / float2(max(length(slope), 0.0001));
    float facing = dot(outward, toLight) * min(length(slope) * 1.5, 1.0);

    float x = p.x / aspect;
    float polish = 0.62 + 0.18 * (p.y - 0.5) + 0.12 * sin((x * 7.0 + p.y * 3.0) - tilt.x * 4.0);
    float metalLight = polish + 0.45 * max(facing, 0.0) - 0.3 * max(-facing, 0.0);

    float3 base = metalColour(params);
    float3 metal = base * min(metalLight, 1.0)
                 + (float3(1.0) - base) * pow(max(facing, 0.0), 6.0) * 0.8;

    float dip = 1.0 - 0.14 * (1.0 - smoothstep(0.75, 1.0, least));
    float3 face = (dot(ink, float3(0.33)) > 0.97 ? float3(0.94) : ink) * dip;

    // A window reflection sliding across the enamel.
    float across = dot(float2(x, p.y) - float2(0.5, 0.5), float2(0.92847675, 0.3713907));
    float band = across + tilt.x * 0.55 + tilt.y * 0.25;
    float window = smoothstep(-0.11, -0.07, band) * (1.0 - smoothstep(0.03, 0.07, band));
    float shine = window * mix(0.15, 0.6, params.gloss);
    float3 enamelColour = face + (float3(1.0) - face) * shine;

    float3 colour = mix(min(metal, float3(1.0)), enamelColour, enamelFill);
    return float4(colour * logo.w, logo.w) * frame.logoReady;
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
    EnamelParams params;
    params.metalKind = static_cast<int>(rint(frame.paramSlots.v[0].x));
    params.gloss = frame.paramSlots.v[0].y;
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = enamel(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
