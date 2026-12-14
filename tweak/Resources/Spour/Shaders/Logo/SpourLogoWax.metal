// SpourLogoWax - soft, rounded wax that glows a little where it is thin, with a
// gentle sheen that follows the phone's tilt.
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

struct WaxParams {
    int tint;
    float depth;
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

static inline float2 logoSlope(float2 p, float r, constant ChromaFrame &frame,
                               sampler s, texture2d<float> tex) {
    float dx = logoAtlas(p + float2(r, 0.0), frame, s, tex).w
             - logoAtlas(p - float2(r, 0.0), frame, s, tex).w;
    float dy = logoAtlas(p + float2(0.0, r), frame, s, tex).w
             - logoAtlas(p - float2(0.0, r), frame, s, tex).w;
    return float2(dx, dy);
}

static inline float alphaBlur(float2 p, float sigma, constant ChromaFrame &frame,
                              sampler s, texture2d<float> tex) {
    float aspect = max(frame.logoAspect, 1e-6);
    float texels = float(tex.get_height());
    float top = float(tex.get_num_mip_levels() - 1u);
    float lod = clamp(log2(max(1.25 * sigma * texels, 1.0)), 0.0, top);
    float footprint = max(exp2(lod), 1.0) / texels;
    float2 depth = min(p, float2(aspect, 1.0) - p);
    float2 cover = clamp(float2(0.5) + depth / float2(footprint), float2(0.0), float2(1.0));
    float2 inside = clamp(p, float2(0.0), float2(aspect, 1.0));
    return (tex.sample(s, float2(inside.x / aspect, 1.0 - inside.y), level(lod)).w
            * cover.x) * cover.y;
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

static inline float2 tiltLight(float t, constant ChromaFrame &frame) {
    float2 drift = float2(sin(t * 0.31) * 0.45, sin(t * 0.19 + 1.3) * 0.3);
    float held = min(length(frame.tilt) * 3.0, 1.0);
    return mix(drift, frame.tilt * 0.6, held);
}

static inline float3 waxColour(float3 ink, WaxParams params) {
    switch (params.tint) {
        case 1: return float3(0.7, 0.12, 0.13);
        case 2: return float3(0.96, 0.92, 0.82);
        default: return ink * float3(1.0, 0.97, 0.9);
    }
}

static float4 wax(float2 uv, constant ChromaFrame &frame,
                  sampler s, texture2d<float> tex, WaxParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);
    if (logo.w <= 0.0) return float4(0.0);

    float px = 1.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float pt = px * max(frame.pixelsPerPoint, 1.0);
    float3 ink = logo.xyz / float3(max(logo.w, 0.0001));
    float2 tilt = tiltLight(frame.time * 0.6, frame);
    float3 toLight = normalize(float3(tilt * 1.3 + float2(-0.35, 0.5), 1.0));

    // A rounded surface: the mask slope plus two soft dents from noise.
    float r = max(mix(0.8, 3.0, params.depth) * pt, 2.0 * px);
    float2 g = 0.6 * logoSlope(p, r, frame, s, tex) + 0.4 * logoSlope(p, 0.4 * r, frame, s, tex);
    float2 q = p / float2(5.0 * pt);
    float2 dent = float2(valueNoise(q) - 0.5, valueNoise(q + float2(7.3)) - 0.5) * 0.18;
    float3 normal = normalize(float3(-g * 1.2 + dent, 1.0));
    float diffuse = clamp(dot(normal, toLight) / max(toLight.z, 0.2), 0.0, 1.6);

    float3 halfway = normalize(toLight + float3(0.0, 0.0, 1.0));
    float spec = pow(max(dot(normal, halfway), 0.0), mix(8.0, 36.0, params.gloss))
               * mix(0.12, 0.5, params.gloss);

    // Thin wax glows: the blurred mask's falloff says how thin it is here.
    float thin = 1.0 - smoothstep(0.5, 0.97, alphaBlur(p, 1.4 * pt, frame, s, tex));
    float3 base = waxColour(ink, params);
    float3 glow = min(base * 1.12 + float3(0.07, 0.03, 0.0), float3(1.0));
    float3 colour = mix(base * base * 0.94, glow, 0.15 + 0.8 * thin) * (0.74 + 0.26 * diffuse);
    colour += (float3(1.0) - colour) * spec;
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
    WaxParams params;
    params.tint = static_cast<int>(rint(frame.paramSlots.v[0].x));
    params.depth = frame.paramSlots.v[0].y;
    params.gloss = frame.paramSlots.v[0].z;
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = wax(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
