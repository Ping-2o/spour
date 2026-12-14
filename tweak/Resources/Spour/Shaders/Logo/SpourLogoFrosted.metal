// SpourLogoFrosted - etched, milky glass letters with polished edges that catch
// the light as you tilt the phone.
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

struct FrostParams {
    float frost;
    float edge;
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

static float4 frosted(float2 uv, constant ChromaFrame &frame,
                      sampler s, texture2d<float> tex, FrostParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);
    if (logo.w <= 0.0) return float4(0.0);

    float px = 1.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float pt = px * max(frame.pixelsPerPoint, 1.0);
    float aspect = max(frame.logoAspect, 0.001);
    float3 ink = logo.xyz / float3(max(logo.w, 0.0001));
    float2 tilt = tiltLight(frame.time * 0.7, frame);
    float2 toLight = normalize(tilt * 1.5 + float2(-0.5, 0.65));

    // Polished edge: a two-scale slope, lit where it faces the light.
    float r = max(0.75 * pt, 1.6 * px);
    float2 g = 0.5 * (logoSlope(p, r, frame, s, tex) + logoSlope(p, 0.45 * r, frame, s, tex));
    float edge = min(length(g), 1.0);
    float facing = dot(-g / float2(max(length(g), 0.0001)), toLight);
    float glint = edge * (0.25 + 0.75 * smoothstep(-0.1, 0.9, facing)) * params.edge * 1.3;
    float dim = edge * smoothstep(0.1, 0.9, -facing) * 0.3;

    // Frosted grain: two octaves of noise, plus a soft band of light.
    float2 q = p / float2(max(0.35 * pt, 1.1 * px));
    float frost = (valueNoise(q) - 0.5) * 0.7 + (valueNoise(q * 0.21 + float2(9.0)) - 0.5) * 0.5;
    float across = dot(float2(p.x / aspect, p.y) - float2(0.5), float2(0.8944272, 0.4472136))
                 - (tilt.x * 0.6 + tilt.y * 0.3);
    float glow = exp(-across * across / 0.06);
    float inner = min(length(logoSlope(p, 2.2 * r, frame, s, tex)), 1.0);

    float3 glass = mix(ink, float3(1.0), 0.3)
                 * ((0.92 + 0.06 * frost) + 0.06 * glow + 0.08 * inner) * (1.0 - dim);
    float milk = mix(0.55, 0.92, params.frost) + 0.08 * glow + 0.12 * inner;
    float4 body = float4(glass * milk, milk);
    float4 light = float4(float3(glint), glint * 0.6);
    float4 lit = body + light * (1.0 - body.w * 0.5);
    return min(lit, float4(1.0)) * logo.w * frame.logoReady;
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
    FrostParams params;
    params.frost = frame.paramSlots.v[0].x;
    params.edge = frame.paramSlots.v[0].y;
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = frosted(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
