// SpourLogoEmbroidery - stitched in glossy thread; tilt the phone and the
// threads catch the light.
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

struct StitchParams {
    int kind;
    float sheen;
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

static inline float hash2d(float2 q) {
    float2 v = fract(q * float2(123.34, 456.21));
    v += dot(v, v + 45.32);
    return fract(v.x * v.y);
}

static inline float2 tiltLight(float t, constant ChromaFrame &frame) {
    float2 drift = float2(sin(t * 0.31) * 0.45, sin(t * 0.19 + 1.3) * 0.3);
    float held = min(length(frame.tilt) * 3.0, 1.0);
    return mix(drift, frame.tilt * 0.6, held);
}

// Alpha of the logo after a mip-blur with a soft border.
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
    float4 c = tex.sample(s, float2(inside.x / aspect, 1.0 - inside.y), level(lod));
    return (c.w * cover.x) * cover.y;
}

static inline float3 threadColour(float3 ink, StitchParams params) {
    switch (params.kind) {
        case 1: return float3(0.95, 0.76, 0.42);
        case 2: return float3(0.86, 0.88, 0.9);
        default: return ink;
    }
}

static float4 embroidery(float2 uv, constant ChromaFrame &frame,
                         sampler s, texture2d<float> tex, StitchParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);
    if (logo.w <= 0.0) return float4(0.0);

    float px = 1.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float pt = px * max(frame.pixelsPerPoint, 1.0);
    float sigma = max(1.5 * pt, 3.0 * px);
    float d = 0.8 * sigma;

    // The thread direction comes from the gradient of a blurred mask: its
    // "doubled angle" vector is the stitch's across direction.
    float gx = alphaBlur(p + float2(d, 0.0), sigma, frame, s, tex)
             - alphaBlur(p - float2(d, 0.0), sigma, frame, s, tex);
    float gy = alphaBlur(p + float2(0.0, d), sigma, frame, s, tex)
             - alphaBlur(p - float2(0.0, d), sigma, frame, s, tex);
    float2 doubled = float2(gx * gx - gy * gy, 2.0 * gx * gy);
    float strength = length(doubled);

    float wide = alphaBlur(p, 5.0 * pt, frame, s, tex);
    float broad = smoothstep(0.2, 0.38, wide);
    float satin = smoothstep(0.004, 0.03, strength) * (1.0 - broad);
    float2 v = mix(float2(-0.32328957, 0.9463001), doubled / float2(max(strength, 0.000001)), satin);

    float angle = 0.5 * atan2(v.y, v.x);
    float2 across = float2(cos(angle), sin(angle));
    float2 along = float2(-across.y, across.x);

    // Rows of stitches across the thread, each a rounded bulge.
    float spacing = max(mix(1.1, 2.6, params.size) * pt, 3.0 * px);
    float u = dot(p, along) / spacing;
    float row = floor(u);
    float w = fract(u) * 2.0 - 1.0;
    float bulge = sqrt(max(1.0 - w * w, 0.0));
    float seed = hash2d(float2(row, 7.0));
    float stitch = fract(dot(p, across) / (3.5 * pt) + seed);
    float ends = (1.0 - satin) * (1.0 - smoothstep(0.0, 0.08, stitch)
                                * (1.0 - smoothstep(0.92, 1.0, stitch)));

    // Thread shading: a cylinder normal across the stitch, lit and glossed.
    float2 tilt = tiltLight(frame.time * 0.7, frame);
    float3 toLight = normalize(float3(tilt * 1.3 + float2(-0.3, 0.45), 1.0));
    float3 halfway = normalize(toLight + float3(0.0, 0.0, 1.0));
    float3 normal = float3(along * w, bulge);
    float lAxis = dot(toLight.xy, across);
    float hAxis = dot(halfway.xy, across);
    float3 lFlat = normalize(toLight - float3(across * lAxis, 0.0));
    float3 hFlat = normalize(halfway - float3(across * hAxis, 0.0));
    float diffuse = max(dot(normal, lFlat), 0.0);
    float sheen = pow(max(dot(normal, hFlat), 0.0), 8.0) * pow(max(1.0 - hAxis * hAxis, 0.0), 6.0);

    float3 ink = logo.xyz / float3(max(logo.w, 0.0001));
    float3 yarn = threadColour(ink, params) * (0.9 + 0.1 * hash2d(float2(row, 3.0)));
    float3 colour = yarn * (0.55 + 0.45 * diffuse) * (1.0 - 0.35 * ends);
    float shine = (params.kind != 0 ? 0.9 : 0.55) * params.sheen;
    colour += (float3(1.0) - colour) * sheen * shine;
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
    StitchParams params;
    params.kind = static_cast<int>(rint(frame.paramSlots.v[0].x));
    params.sheen = frame.paramSlots.v[0].y;
    params.size = frame.paramSlots.v[0].z;
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = embroidery(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
