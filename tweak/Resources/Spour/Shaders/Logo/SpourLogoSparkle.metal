// SpourLogoSparkle - glitter on the letters, a slow band of light and star
// glints that follow the phone's tilt.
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

struct SparkleParams {
    float amount;
    float glints;
    float3 tint;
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

// Classic sin-dot hashes for the glitter cells.
static inline float hash1(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.547);
}

static inline float2 hash2(float2 p) {
    return fract(sin(float2(dot(p, float2(127.1, 311.7)),
                            dot(p, float2(269.5, 183.3)))) * 43758.547);
}

static float4 sparkle(float2 uv, constant ChromaFrame &frame,
                      sampler s, texture2d<float> tex, SparkleParams params) {
    float2 p = logoSpace(uv, frame);
    float aspect = max(frame.logoAspect, 0.001);
    float4 logo = logoAtlas(p, frame, s, tex);

    float amount = params.amount * frame.logoReady;
    float t = frame.time * params.speed;
    float2 tilt = tiltLight(t, frame);

    // Glitter: one faceted flake per cell, lit by the halfway vector.
    float2 tp = p * 419.0;
    float3 lit = normalize(float3(tilt * 1.3, 1.0));
    float3 halfway = normalize(lit + float3(0.0, 0.0, 1.0));
    float unitsPerPixel = 419.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float2 cell = floor(tp / float2(max(8.0, 3.0 * unitsPerPixel)));
    float3 facet = normalize(float3(hash2(cell) * 2.0 - float2(1.0), 0.85));
    float flake = pow(max(dot(facet, halfway), 0.0), 110.0)
                * (0.65 + 0.35 * sin(t * 1.1 + hash1(cell + float2(7.0)) * 6.2831855));

    // A soft band of light across the letters.
    float band = dot(float2(p.x / aspect, p.y) - float2(0.5), float2(0.9119215, 0.41036466));
    float k = (band - (tilt.x * 0.7 + tilt.y * 0.35)) / 0.09;
    float sheen = exp(-k * k);

    float3 colour = logo.xyz * (1.0 + 0.22 * sheen * amount)
                  + logo.w * (flake * 1.7 + sheen * 0.28) * amount * params.tint;

    // Star glints on a coarse grid, only where the logo is solid.
    float glint = 0.0;
    if (params.glints > 0.5) {
        float2 home = floor(tp / float2(46.0));
        for (int j = -1; j <= 1; j++) {
            for (int i = -1; i <= 1; i++) {
                float2 c = home + float2(float(i), float(j));
                float3 normal = normalize(float3(hash2(c + float2(9.0)) * 2.0 - float2(1.0), 0.7));
                float facing = dot(normal, halfway);
                if (facing <= 0.974) continue;
                float2 at = (c + hash2(c + float2(3.1))) * 46.0;
                if (logoAtlas(at / float2(419.0), frame, s, tex).w < 0.6) continue;
                float twinkle = smoothstep(0.35, 1.0, pow(facing, 40.0))
                              * (0.55 + 0.45 * sin(t * 0.8 + hash1(c) * 6.2831855));
                float2 d = abs(tp - at);
                float reach = 8.0 + 90.0 * twinkle;
                float arms = max(exp(-d.y * 0.32) * pow(max(0.0, 1.0 - d.x / reach), 2.0),
                                 exp(-d.x * 0.32) * pow(max(0.0, 1.0 - d.y / reach), 2.0));
                float2 q = tp - at;
                float core = exp(-dot(q, q) / (6.0 + 50.0 * twinkle));
                glint += (arms * 0.8 + core) * twinkle;
            }
        }
    }
    glint = clamp(glint * amount, 0.0, 1.0);
    return float4(min(colour + params.tint * glint, float3(1.0)), max(logo.w, glint));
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
    SparkleParams params;
    params.amount = frame.paramSlots.v[0].x;
    params.glints = frame.paramSlots.v[0].y;
    params.tint = float3(frame.paramSlots.v[0].z, frame.paramSlots.v[0].w, frame.paramSlots.v[1].x);
    params.speed = frame.paramSlots.v[1].y;
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = sparkle(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
