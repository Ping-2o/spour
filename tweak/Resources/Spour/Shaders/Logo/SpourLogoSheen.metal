// SpourLogoSheen - a soft band of light crosses the letters every few seconds;
// tilt the phone to move it yourself.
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

struct SheenParams {
    float amount;
    float width;
    float angle;
    float every;
    float contrast;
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

static inline float3 sheenLight(SheenParams params) {
    return params.tint == 1 ? float3(1.0, 0.92, 0.78) : float3(1.0);
}

static float4 sheen(float2 uv, constant ChromaFrame &frame,
                    sampler s, texture2d<float> tex, SheenParams params) {
    float2 p = logoSpace(uv, frame);
    float4 logo = logoAtlas(p, frame, s, tex);
    if (logo.w <= 0.0) return float4(0.0);

    float aspect = max(frame.logoAspect, 0.001);
    float amount = params.amount * frame.logoReady;
    float3 ink = logo.xyz / float3(max(logo.w, 0.0001));

    // The band runs across the logo at an angle, and sweeps with time.
    float lean = params.angle * 0.017453292519943295474;
    float2 across = float2(cos(lean), -sin(lean));
    float x = dot(p - float2(0.5 * aspect, 0.5), across);
    float reach = 0.5 * (aspect * abs(across.x) + abs(across.y)) + 2.0 * params.width;
    float phase = fract(frame.time / max(params.every, 1.0));
    float sweep = mix(-reach, reach, smoothstep(0.0, 0.4, phase));

    // Holding the phone steers the band instead.
    float held = min(length(frame.tilt) * 3.0, 1.0);
    float steered = (frame.tilt.x * 0.9 + frame.tilt.y * 0.3) * reach;
    float centre = mix(sweep, steered, held);

    float k = (x - centre) / max(params.width, 0.01);
    float k2 = k / 0.3;
    float band = min(exp(-k * k) * 0.75 + exp(-k2 * k2) * 0.5, 1.0);
    float flank = exp(-k * k / 9.0);
    float shade = 1.0 - params.contrast * amount * max(flank - band, 0.0);

    float3 light = sheenLight(params);
    if (params.tint == 2) {
        light = mix(ink / float3(max(max(max(ink.x, ink.y), ink.z), 0.05)), float3(1.0), 0.45);
    }
    float3 lit = float3(1.0) - (float3(1.0) - ink * shade) * (float3(1.0) - light * band * amount);
    return float4(lit * logo.w, logo.w);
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
    SheenParams params;
    params.amount = frame.paramSlots.v[0].x;
    params.width = frame.paramSlots.v[0].y;
    params.angle = frame.paramSlots.v[0].z;
    params.every = frame.paramSlots.v[0].w;
    params.contrast = frame.paramSlots.v[1].x;
    params.tint = static_cast<int>(rint(frame.paramSlots.v[1].y));
    float2 uv = float2(position.x / frame.resolution.x,
                      1.0 - position.y / frame.resolution.y);
    float4 c = sheen(uv, frame, s, chromaLogoTexture, params);
    bool4 bad = (as_type<uint4>(c) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    return select(clamp(c, float4(0.0), float4(1.0)), float4(0.0), bad);
}
