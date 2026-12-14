// SpourLogoChalk - chalk on a board: grainy, streaky strokes and a faint
// dust below the letters.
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

struct ChalkParams {
    float grain;
    float dust;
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

// Mip-blurred read of the logo with a soft border, for chalk dust and wideness.
static inline float4 logoBlur(float2 p, float sigma, constant ChromaFrame &frame,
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
    return c * (cover.x * cover.y);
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

static float4 chalk(float2 uv, constant ChromaFrame &frame,
                    sampler s, texture2d<float> tex, ChalkParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);

    float px = 1.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float pt = px * max(frame.pixelsPerPoint, 1.0);
    float3 ink = logo.xyz / float3(max(logo.w, 0.0001));

    // Chalk is a pale, slightly warm attempt at the ink colour.
    float3 colour = mix(ink, float3(1.0), 0.12) * 0.96;
    if (params.tint == 1) colour = float3(0.94, 0.94, 0.91);

    // Streaky grain: one noise in screen space, one stretched along the stroke
    // direction, one broad clump that modulates the streak.
    float2 q = p / float2(max(0.4 * pt, 1.3 * px));
    float n1 = valueNoise(q);
    float2 slant = float2(0.94, -0.34);
    float n2 = valueNoise(float2(dot(q, slant) * 0.16, dot(q, float2(-slant.y, slant.x)) * 0.7) + float2(13.0));
    float n3 = valueNoise(q * 0.05 + float2(2.0));
    float streak = n2 * (0.6 + 0.4 * n3);
    float skip = smoothstep(0.42, 0.78, n1 * 0.6 + streak * 0.5);

    // Where the mark is broad, the grain bites harder.
    float4 wide = logoBlur(p, 1.2 * pt, frame, s, tex);
    float broad = smoothstep(0.4, 0.85, wide.w);
    float cover = 1.0 - params.grain * mix(0.22, 0.62, broad) * skip;
    float a = logo.w * cover;

    // A little chalk dust that has fallen below the stroke.
    float4 below = logoBlur(p + float2(0.0, 1.6 * pt), 1.8 * pt, frame, s, tex);
    float dust = below.w * 0.16 * params.dust;
    return (float4(colour * a, a) + float4(colour * dust, dust) * (1.0 - a)) * frame.logoReady;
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
    ChalkParams params;
    params.grain = frame.paramSlots.v[0].x;
    params.dust = frame.paramSlots.v[0].y;
    params.tint = static_cast<int>(rint(frame.paramSlots.v[0].z));
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = chalk(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
