// SpourLogoWetInk - freshly laid glossy ink, pooled at the edges, that mirrors
// a window as you tilt the phone.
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

struct InkParams {
    float gloss;
    float pooling;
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

static float4 wetInk(float2 uv, constant ChromaFrame &frame,
                     sampler s, texture2d<float> tex, InkParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);
    if (logo.w <= 0.0) return float4(0.0);

    float px = 1.0 / max(frame.focusRadius * min(frame.resolution.x, frame.resolution.y), 1.0);
    float pt = px * max(frame.pixelsPerPoint, 1.0);
    float aspect = max(frame.logoAspect, 0.001);
    float3 ink = logo.xyz / float3(max(logo.w, 0.0001));
    float2 tilt = tiltLight(frame.time * 0.7, frame);
    float3 toLight = normalize(float3(tilt * 1.4 + float2(-0.4, 0.55), 1.0));

    // The pooled edge, from the mask slope.
    float r = max(0.9 * pt, 1.8 * px);
    float2 g = 0.5 * (logoSlope(p, r, frame, s, tex) + logoSlope(p, 0.4 * r, frame, s, tex));
    float edge = min(length(g), 1.0);

    float pool = smoothstep(0.15, 0.7, edge) * params.pooling;
    float room = 0.95 - 0.16 * smoothstep(0.2, 0.85, (1.0 - p.y) + tilt.y * 0.3);
    float3 colour = mix(ink, ink * ink, pool * 0.6) * room;

    float3 normal = normalize(float3(-g * 1.8, 1.0));
    float3 halfway = normalize(toLight + float3(0.0, 0.0, 1.0));
    float glint = pow(max(dot(normal, halfway), 0.0), 90.0) * edge * 1.2;
    float away = max(-dot(normal.xy, toLight.xy), 0.0) * edge * 0.4;
    colour *= 1.0 - away;

    // A window reflected in the wet surface: a pane split by muntins.
    float2 centre = float2(0.32 - tilt.x * 0.8, 0.62 - tilt.y * 0.6);
    float2 d = (float2(p.x / aspect, p.y) - centre) * float2(aspect, 1.0);
    float pane = (1.0 - smoothstep(0.22, 0.32, abs(d.x)))
               * (1.0 - smoothstep(0.36, 0.5, abs(d.y)));
    float bars = max(1.0 - smoothstep(0.015, 0.03, abs(d.x)),
                     1.0 - smoothstep(0.015, 0.03, abs(d.y)));
    float mirror = pane * (1.0 - bars) * (1.0 - edge) * mix(0.2, 0.75, params.gloss);
    colour += (float3(1.0) - colour) * mirror;
    colour += float3(glint * mix(0.4, 1.0, params.gloss));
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
    InkParams params;
    params.gloss = frame.paramSlots.v[0].x;
    params.pooling = frame.paramSlots.v[0].y;
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = wetInk(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
