// SpourLogoStencil - sprayed through a stencil: slightly uneven paint and a
// fine mist of specks round the letters.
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

struct SprayParams {
    float overspray;
    float grain;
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

static inline float2 hash22(float2 p) {
    uint a = hashBits(p.x);
    uint b = pcg(hashBits(p.y) + 2654435769u);
    uint c = pcg(a ^ b);
    uint d = pcg(c);
    return float2(float(c >> 8u), float(d >> 8u)) / float2(16777216.0);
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

static inline float4 blurredMark(float2 p, float sigma, constant ChromaFrame &frame,
                                 sampler s, texture2d<float> tex) {
    float aspect = max(frame.logoAspect, 1e-6);
    float texels = float(tex.get_height());
    float top = float(tex.get_num_mip_levels() - 1u);
    float lod = clamp(log2(max(1.25 * sigma * texels, 1.0)), 0.0, top);
    float footprint = max(exp2(lod), 1.0) / texels;
    float spread = 1.63 * sigma;
    float4 sum = float4(0.0);
    float weight = 0.0;
    for (int i = 0; i < 7; i++) {
        float f = (float(i) + 0.5) / 7.0;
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

static float4 stencil(float2 uv, constant ChromaFrame &frame,
                      sampler s, texture2d<float> tex, SprayParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);

    float px = 1.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float pt = px * max(frame.pixelsPerPoint, 1.0);

    // Uneven paint: patches at two scales leave thin spots in the coverage.
    float2 q = p / float2(pt);
    float patches = valueNoise(q * 0.12) * 0.7 + valueNoise(q * 0.35 + float2(5.0)) * 0.3;
    float mist = valueNoise(p / float2(max(0.4 * pt, 1.3 * px)) + float2(11.0));
    float cover = 1.0 - params.grain * (0.22 * smoothstep(0.4, 0.75, patches)
                                      + 0.18 * smoothstep(0.55, 0.85, mist));

    float3 ink = logo.xyz / float3(max(logo.w, 0.0001));
    float paintA = logo.w * cover;

    // Overspray: a cell grid of specks, kept where the blurred mask is near.
    float reach = mix(0.6, 3.5, params.overspray) * pt;
    float4 wide = blurredMark(p, reach, frame, s, tex);
    float near = clamp(wide.w * 1.6, 0.0, 1.0);
    float cell = max(0.8 * pt, 2.4 * px);
    float2 c = floor(p / float2(cell));
    float2 offset = hash22(c + float2(3.7));
    float2 centre = (c + float2(0.2) + 0.6 * offset) * cell;
    float radius = cell * (0.14 + 0.22 * hash21(c + float2(9.1)));
    float speck = 1.0 - smoothstep(radius - 0.7 * px, radius + 0.7 * px,
                                  length(p - centre));
    float kept = step(hash21(c + float2(21.3)), near * near * (0.35 + 0.65 * params.overspray));
    float haze = near * 0.12 * params.overspray;
    float dust = min(speck * kept * 0.85 + haze, 1.0);
    float3 dustColour = wide.xyz / float3(max(wide.w, 0.0001));

    float4 paint = float4(ink * paintA, paintA);
    return (paint + float4(dustColour * dust, dust) * (1.0 - paintA)) * frame.logoReady;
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
    SprayParams params;
    params.overspray = frame.paramSlots.v[0].x;
    params.grain = frame.paramSlots.v[0].y;
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = stencil(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
