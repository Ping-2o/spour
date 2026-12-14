// SpourLogoNeon - the letters light up like a neon sign: a pale tube in a soft
// haze of the logo's colour.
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

struct NeonParams {
    float amount;
    float haze;
    float core;
    float flicker;
    int tint;
    float3 custom;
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

// Mip-blurred logo, nine taps on a golden-angle spiral.
static inline float4 softMark(float2 p, float sigma, constant ChromaFrame &frame,
                              sampler s, texture2d<float> tex) {
    float aspect = max(frame.logoAspect, 1e-6);
    float texels = float(tex.get_height());
    float top = float(tex.get_num_mip_levels() - 1u);
    float lod = clamp(log2(max(1.25 * sigma * texels, 1.0)), 0.0, top);
    float footprint = max(exp2(lod), 1.0) / texels;
    float spread = 1.63 * sigma;
    float4 sum = float4(0.0);
    float weight = 0.0;
    for (int i = 0; i < 9; i++) {
        float f = (float(i) + 0.5) / 9.0;
        float a = float(i) * 2.3999631;
        float2 q = p + float2(cos(a), sin(a)) * sqrt(f) * spread;
        float2 depth = min(q, float2(aspect, 1.0) - q);
        float2 cover = clamp(float2(0.5) + depth / float2(footprint), float2(0.0), float2(1.0));
        float2 inside = clamp(q, float2(0.0), float2(aspect, 1.0));
        float w = exp(-2.2 * f);
        sum += tex.sample(s, float2(inside.x / aspect, 1.0 - inside.y), level(lod))
             * (w * cover.x * cover.y);
        weight += w;
    }
    return sum / float4(weight);
}

// The tube's colour: a chosen tint, else the ink (warm white when it is grey).
static inline float3 tubeColour(float3 ink, NeonParams params) {
    if (params.tint == 1) return params.custom;
    float top = max(max(ink.x, ink.y), ink.z);
    bool grey = (top - min(min(ink.x, ink.y), ink.z)) < 0.18 * max(top, 0.05);
    return grey ? float3(1.0, 0.86, 0.7) : ink / float3(max(top, 0.05));
}

static float4 neon(float2 uv, constant ChromaFrame &frame,
                   sampler s, texture2d<float> tex, NeonParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);

    float4 halo = softMark(p, 0.48 * mix(0.06, 0.24, params.haze), frame, s, tex);

    // The tube's cross-section from the alpha gradient, one pixel wide.
    float px = 2.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float2 across = float2(logoAtlas(p + float2(px, 0.0), frame, s, tex).w
                         - logoAtlas(p - float2(px, 0.0), frame, s, tex).w,
                           logoAtlas(p + float2(0.0, px), frame, s, tex).w
                         - logoAtlas(p - float2(0.0, px), frame, s, tex).w);
    float rim = min(length(across), 1.0);

    float3 tube = tubeColour(halo.xyz / float3(max(halo.w, 0.0001)), params);
    float beat = fract(frame.time / 9.3);
    float dip = params.flicker * 0.4 * smoothstep(0.0, 0.01, beat)
              * (1.0 - smoothstep(0.012, 0.035, beat));
    float power = params.amount * (1.0 - dip);
    float3 core = mix(tube, float3(1.0), params.core * (1.0 - 0.8 * rim));
    float3 lit = mix(logo.xyz / float3(max(logo.w, 0.0001)), core, min(power * 1.3, 1.0));
    float strength = (1.0 - exp(-halo.w * 3.0)) * power;
    float4 haze = float4(tube * strength, strength * 0.5);
    return (float4(lit * logo.w, logo.w) + haze * (1.0 - logo.w)) * frame.logoReady;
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
    NeonParams params;
    params.amount = frame.paramSlots.v[0].x;
    params.haze = frame.paramSlots.v[0].y;
    params.core = frame.paramSlots.v[0].z;
    params.flicker = frame.paramSlots.v[0].w;
    params.tint = static_cast<int>(rint(frame.paramSlots.v[1].x));
    params.custom = float3(frame.paramSlots.v[1].y, frame.paramSlots.v[1].z, frame.paramSlots.v[1].w);
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = neon(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
