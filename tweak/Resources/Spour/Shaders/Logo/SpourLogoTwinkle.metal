// SpourLogoTwinkle - a few little stars open and fade slowly on the letters,
// one after another.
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

struct TwinkleParams {
    float amount;
    float density;
    float size;
    float speed;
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

static inline uint pcg(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

static inline uint hashBits(float x) {
    uint bits = as_type<uint>(x);
    return (bits & 2147483647u) == 0u ? 0u : bits;
}

static inline float2 hash22(float2 p) {
    uint a = hashBits(p.x);
    uint b = pcg(hashBits(p.y) + 2654435769u);
    uint c = pcg(a ^ b);
    uint d = pcg(c);
    return float2(float(c >> 8u), float(d >> 8u)) / float2(16777216.0);
}

static inline float3 starLight(float3 ink, TwinkleParams params) {
    switch (params.tint) {
        case 1: return float3(1.0, 0.88, 0.68);
        case 2: return mix(ink / float3(max(max(max(ink.x, ink.y), ink.z), 0.05)), float3(1.0), 0.35);
        default: return float3(1.0);
    }
}

static float4 twinkle(float2 uv, constant ChromaFrame &frame,
                      sampler s, texture2d<float> tex, TwinkleParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);

    float pixel = 1.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float reach = mix(0.1, 0.4, params.size);
    float grid = 2.0 * reach;
    float2 corner = floor(p / float2(grid) - float2(0.5));
    float t = frame.time * params.speed;

    float3 light = float3(0.0);
    float cover = 0.0;

    for (int j = 0; j <= 1; j++) {
        for (int i = 0; i <= 1; i++) {
            float2 c = corner + float2(float(i), float(j));
            float2 h0 = hash22(c + float2(0.5));
            if (h0.x > params.density) continue;

            // Each cell owns a star on its own slow cycle, nudged by the tilt.
            float2 h1 = hash22(c + float2(9.7));
            float cycle = 5.0 + 3.0 * h1.x;
            float2 h2 = hash22(c + float2(5.3));
            float nudge = dot(frame.tilt, h2 * 2.0 - float2(1.0)) * 0.35;
            float x = fract(t / cycle + h0.y + nudge);
            float life = smoothstep(0.0, 0.15, x) * (1.0 - smoothstep(0.3, 0.48, x));
            if (life <= 0.0) continue;

            // Find a point on the logo for this star.
            float2 at = float2(0.0);
            float4 under = float4(0.0);
            for (int k = 0; k < 4; k++) {
                float2 hk = hash22((c + float2(3.1)) + float2(float(k) * 13.7));
                at = ((c + float2(0.1)) + 0.8 * hk) * grid;
                under = logoAtlas(at, frame, s, tex);
                if (under.w >= 0.5) break;
            }

            // Keep stars inside the letters, away from their edges.
            float edge = min(min(logoAtlas(at + float2(0.12, 0.0), frame, s, tex).w,
                                logoAtlas(at - float2(0.12, 0.0), frame, s, tex).w),
                             min(logoAtlas(at + float2(0.0, 0.12), frame, s, tex).w,
                                 logoAtlas(at - float2(0.0, 0.12), frame, s, tex).w));
            if (under.w < 0.5 || edge > 0.5) continue;

            float2 d = abs(p - at);
            float size = reach * (0.6 + 0.4 * fract(h1.x * 7.31)) * (0.4 + 0.6 * life);
            float thin = 1.1 * pixel + 0.006 * life;
            float arms = max(exp(-d.y / thin) * pow(max(0.0, 1.0 - d.x / size), 2.0),
                             exp(-d.x / thin) * pow(max(0.0, 1.0 - d.y / size), 2.0));
            float core = exp(-dot(d, d) / (size * size * 0.025));
            float star = (arms * 0.9 + core) * life;
            light += starLight(under.xyz / float3(max(under.w, 0.0001)), params) * star;
            cover = max(cover, star);
        }
    }

    cover = min(cover * params.amount, 1.0);
    light = min(light * params.amount, float3(1.0));
    return (float4(light, cover) + logo * (1.0 - cover)) * frame.logoReady;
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
    TwinkleParams params;
    params.amount = frame.paramSlots.v[0].x;
    params.density = frame.paramSlots.v[0].y;
    params.size = frame.paramSlots.v[0].z;
    params.speed = frame.paramSlots.v[0].w;
    params.tint = static_cast<int>(rint(frame.paramSlots.v[1].x));
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = twinkle(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
