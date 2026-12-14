// SpourLogoRim - a thin line of light on the edges that face it; tilt the
// phone to swing the light round.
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

struct RimParams {
    float amount;
    float depth;
    int style;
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

static inline float2 logoSlope(float2 p, float r, constant ChromaFrame &frame,
                               sampler s, texture2d<float> tex) {
    float dx = logoAtlas(p + float2(r, 0.0), frame, s, tex).w
             - logoAtlas(p - float2(r, 0.0), frame, s, tex).w;
    float dy = logoAtlas(p + float2(0.0, r), frame, s, tex).w
             - logoAtlas(p - float2(0.0, r), frame, s, tex).w;
    return float2(dx, dy);
}

static inline float2 tiltLight(float t, constant ChromaFrame &frame) {
    float2 drift = float2(sin(t * 0.31) * 0.45, sin(t * 0.19 + 1.3) * 0.3);
    float held = min(length(frame.tilt) * 3.0, 1.0);
    return mix(drift, frame.tilt * 0.6, held);
}

// Just the edge: a coloured line outside the letters, brighter where it faces.
static float4 rimLight(float2 p, float4 logo, float3 ink, float3 tint, float amount,
                       float depth, float pixel, float2 toLight2, float2 tiltVec,
                       constant ChromaFrame &frame, sampler s, texture2d<float> tex) {
    (void)tiltVec;
    float width = mix(1.0, 4.0, depth) * pixel;
    float2 sl = 0.5 * (logoSlope(p, width, frame, s, tex)
                    + logoSlope(p, 0.5 * width, frame, s, tex));
    float edge = min(length(sl), 1.0);
    float2 outward = -sl / float2(max(length(sl), 0.0001));
    float facing = smoothstep(0.05, 0.85, dot(outward, normalize(toLight2)));
    float rim = edge * facing * amount;
    float3 inside = mix(ink, tint, min(rim * 1.2, 1.0)) * logo.w;
    float outside = rim * (1.0 - logo.w);
    return float4(inside + tint * outside, logo.w + outside * 0.75) * frame.logoReady;
}

// The shallow bevel: a normal from the mask slope, lit from one side.
static float4 bevelLight(float2 p, float4 logo, float3 ink, float3 tint, float amount,
                         float depth, float pixel, float3 toLight,
                         constant ChromaFrame &frame, sampler s, texture2d<float> tex) {
    float bevel = mix(1.5 * pixel, 0.05, depth);
    float2 g = 0.5 * (logoSlope(p, bevel, frame, s, tex)
                   + logoSlope(p, 0.45 * bevel, frame, s, tex));
    float3 normal = normalize(float3(-g * 1.3, 1.0));
    float lit = dot(normal, toLight) - toLight.z;
    float up = max(lit, 0.0) * 2.2 * amount;
    float down = max(-lit, 0.0) * 2.0 * amount;

    float3 colour = ink * (1.0 - min(down, 0.8));
    colour += (tint - colour) * min(up, 1.0) * 0.85;
    float3 halfway = normalize(toLight + float3(0.0, 0.0, 1.0));
    float spec = pow(max(dot(normal, halfway), 0.0), 60.0) * min(length(g) * 3.0, 1.0) * amount;
    colour = min(colour + tint * spec * 0.6, float3(1.0));
    return float4(colour * logo.w, logo.w) * frame.logoReady;
}

static float4 rim(float2 uv, constant ChromaFrame &frame,
                  sampler s, texture2d<float> tex, RimParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);
    float pixel = 1.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float2 tiltVec = tiltLight(frame.time * params.speed, frame);
    float2 toLight2 = float2(-0.55, 0.65) + tiltVec * 1.5;
    float3 toLight = normalize(float3(toLight2, 1.1));
    float3 ink = logo.xyz / float3(max(logo.w, 0.0001));

    if (params.style == 1) {
        return rimLight(p, logo, ink, params.tint, params.amount, params.depth, pixel,
                        toLight2, tiltVec, frame, s, tex);
    }
    if (logo.w <= 0.0) return float4(0.0);
    return bevelLight(p, logo, ink, params.tint, params.amount, params.depth, pixel,
                      toLight, frame, s, tex);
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
    RimParams params;
    params.amount = frame.paramSlots.v[0].x;
    params.depth = frame.paramSlots.v[0].y;
    params.style = static_cast<int>(rint(frame.paramSlots.v[0].z));
    params.tint = float3(frame.paramSlots.v[0].w, frame.paramSlots.v[1].x, frame.paramSlots.v[1].y);
    params.speed = frame.paramSlots.v[1].z;
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = rim(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
