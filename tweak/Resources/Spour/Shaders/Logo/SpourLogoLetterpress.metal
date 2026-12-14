// SpourLogoLetterpress - the letters pressed into thick paper and inked by
// hand: the ink a little uneven, the edges of the bite catching the light.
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

struct PressParams {
    float pressure;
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

static inline float2 logoSlope(float2 p, float r, constant ChromaFrame &frame,
                               sampler s, texture2d<float> tex) {
    float dx = logoAtlas(p + float2(r, 0.0), frame, s, tex).w
             - logoAtlas(p - float2(r, 0.0), frame, s, tex).w;
    float dy = logoAtlas(p + float2(0.0, r), frame, s, tex).w
             - logoAtlas(p - float2(0.0, r), frame, s, tex).w;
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

static float4 letterpress(float2 uv, constant ChromaFrame &frame,
                          sampler s, texture2d<float> tex, PressParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);
    if (logo.w <= 0.0) return float4(0.0);

    float px = 1.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float pt = px * max(frame.pixelsPerPoint, 1.0);
    float3 ink = logo.xyz / float3(max(logo.w, 0.0001));

    float sway = 0.3 * sin(frame.time * 0.12);
    float2 toLight = normalize(float2(-0.75 + sway, 0.7));

    // The bite: two scales of the mask slope, lit on one side, shadowed on the other.
    float bite = max(mix(1.0, 3.2, params.pressure) * pt, 2.0 * px);
    float2 gFine = logoSlope(p, 0.4 * bite, frame, s, tex);
    float2 gCoarse = logoSlope(p, bite, frame, s, tex);
    float2 g = 0.5 * (gCoarse + gFine);
    float facing = dot(g, toLight);
    float shade = max(-facing, 0.0) * mix(0.3, 0.65, params.pressure);
    float lit = max(facing, 0.0) * mix(0.2, 0.45, params.pressure);

    // Hand-inked: mottled thin patches that let the paper through, less at the rim.
    float2 q = p / float2(pt);
    float mottle = valueNoise(q * 0.4) * 0.6 + valueNoise(q * 1.1 + float2(17.0)) * 0.4;
    float streaks = valueNoise(float2(q.x * 2.2 + q.y * 0.7, q.y * 1.3) + float2(41.0));
    float rim = min(length(gFine) * 1.5, 1.0);
    float thin = 0.16 * smoothstep(0.45, 0.8, mottle) + 0.14 * smoothstep(0.6, 0.9, streaks);
    float cover = 1.0 - params.grain * thin * (1.0 - rim);

    float3 colour = ink * (1.0 - shade);
    colour += (float3(1.0) - colour) * lit;
    float a = logo.w * cover;
    return float4(colour * a, a) * frame.logoReady;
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
    PressParams params;
    params.pressure = frame.paramSlots.v[0].x;
    params.grain = frame.paramSlots.v[0].y;
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = letterpress(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
