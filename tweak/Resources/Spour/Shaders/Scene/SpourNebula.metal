// SpourNebula - a slow cloud of the cover's colours, stirred by the bass.
//
// Original Spour work: written from the effect's behaviour (domain-warped value
// noise: two fbm samples bend the field, two more bend it again, and the bass
// pushes the last warp; the cover's three colours tint the cloud, a radial glow
// and a beat ring sit over it, and the vignette closes it). The frame block is
// the port's ChromaFrame ABI, not the effect.
//
// Public-domain building blocks: the fract-dot hash and the smoothstep value
// noise are the classic Shadertoy pair (Inigo Quilez's hash21 / value noise).
#include <metal_stdlib>
using namespace metal;

// ---- frame ABI -----------------------------------------------------------------
struct TriRow { float4 v[3]; };
struct QuadRow { float4 v[4]; };
struct WordRows { float4 v[96]; };
struct ElemRows { float4 v[32]; };
struct LabelRows { float4 v[8]; };
struct PairRow { float4 v[2]; };

struct ChromaFrame {
    float2 resolution;
    float2 focus;
    float focusRadius;
    float time;
    float deltaTime;
    uint frameIndex;
    float motion;
    float level;
    float bass;
    float mid;
    float treble;
    float beat;
    float beatCount;
    float bpm;
    float energy;
    float brightness;
    float position;
    float duration;
    float progress;
    float playing;
    float sinceTrackChange;
    float trackSeed;
    float2 tilt;
    float clipReady;
    float textReady;
    float4 textAspect;
    float4 color0_;
    float4 color1_;
    float4 color2_;
    float4 accent;
    TriRow key;
    QuadRow paramSlots;
    float lyricsReady;
    float lyricsTiming;
    float lyricIndex;
    float lyricCount;
    QuadRow lyricLines;
    WordRows lyricWords;
    float4 safeArea;
    float isTablet;
    float aspectRatio;
    float pixelsPerPoint;
    float landscape;
    QuadRow paramSlotsMore;
    QuadRow touches;
    QuadRow touchTimes;
    float4 tap;
    float touchCount;
    float touchDown;
    float sinceTouch;
    float pinch;
    ElemRows elementRects;
    ElemRows elementStates;
    float2 tiltSmooth;
    float levelSmooth;
    float bassSmooth;
    LabelRows labelRects;
    LabelRows labelSizes;
    float tapCount;
    float downCount;
    float upCount;
    int tapElement;
    float newTaps;
    float newDowns;
    float newUps;
    int downElement;
    int4 touchElements;
    PairRow labelChars;
    float discReady;
    float discReal;
    float logoReady;
    float logoAspect;
    float logoReal;
    float photoReady;
    float beatPhase;
    float beatConfidence;
    float4 imageReady;
    float imagesReady;
    float headroom;
    float imagesSpareB;
    float imagesSpareC;
};

// ---- helpers -------------------------------------------------------------------

// The focused square field: uv mapped to a square around the focus point.
static float2 focused(float2 uv, constant ChromaFrame &f) {
    float2 res = f.resolution;
    return ((uv - f.focus) * res) / (0.5 * min(res.x, res.y));
}

// Classic Shadertoy hash21 (Inigo Quilez): a cheap 2D -> 1D hash.
static float hash21(float2 q) {
    float2 p = fract(q * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

// Smoothstep value noise over the integer lattice.
static float valueNoise(float2 p) {
    float2 cell = floor(p);
    float2 t = fract(p);
    float2 s = t * t * (3.0 - 2.0 * t);
    float a = hash21(cell);
    float b = hash21(cell + float2(1.0, 0.0));
    float c = hash21(cell + float2(0.0, 1.0));
    float d = hash21(cell + float2(1.0, 1.0));
    return mix(mix(a, b, s.x), mix(c, d, s.x), s.y);
}

// Five octaves, each rotated 37 degrees and scaled by 2.02.
static float fbm(float2 start) {
    float sum = 0.0;
    float amplitude = 0.5;
    float2 p = start;
    const float2x2 turn = float2x2(float2(0.8, 0.6), float2(-0.6, 0.8));
    for (int i = 0; i < 5; i++) {
        sum += amplitude * valueNoise(p);
        p = (turn * p) * 2.02 + float2(17.0);
        amplitude *= 0.5;
    }
    return sum;
}

// ---- effect --------------------------------------------------------------------

static float3 nebula(float2 uv, constant ChromaFrame &f) {
    float2 p = focused(uv, f) * 0.6;
    float t = f.motion * 0.6;

    // First warp: two noise fields, drifting in opposite directions.
    float2 warp = float2(fbm(p + float2(0.0, 0.1 * t)),
                         fbm((p + float2(5.2, 1.3)) - float2(0.08 * t)));
    // Second warp: bent again by the first, the bass widening its reach.
    float2 swell = float2(fbm((p + 2.2 * warp + float2(1.7, 9.2)) + float2(0.12 * t)),
                          fbm((p + 2.2 * warp + float2(8.3, 2.8)) - float2(0.1 * t)));
    float cloud = fbm(p + (2.4 + f.bass) * swell);

    float3 hue = mix(f.color0_.rgb, f.color1_.rgb, smoothstep(0.3, 0.7, warp.x));
    float3 colour = f.color2_.rgb * 0.12 + hue * smoothstep(0.2, 0.75, cloud) * 1.05;

    // Hot core where the cloud is dense, brighter with the treble.
    colour += mix(hue, float3(1.0), 0.35)
            * pow(clamp(cloud * 1.2, 0.0, 1.0), 5.0) * (0.4 + 1.4 * f.treble);

    float d = length(focused(uv, f));
    colour += hue * 0.12 * exp(-d) * (0.5 + f.level);
    // A slow ring, pulsing with the beat.
    colour += f.color1_.rgb * max(sin(d * 14.0 - f.time * 7.0), 0.0) * exp(-d * 1.6) * f.beat * 0.2;

    colour *= 0.6 + 0.5 * f.level;
    float2 c = uv - 0.5;
    float vignette = 1.0 - 1.1 * dot(c, c);
    return colour * vignette;
}

// ---- entry points --------------------------------------------------------------

struct SpourVertexOut { float4 position [[position]]; };

vertex SpourVertexOut chromaVertex(uint id [[vertex_id]]) {
    float2 corner = float2((id << 1) & 2, id & 2);
    SpourVertexOut out;
    out.position = float4(corner * 2.0 - 1.0, 0.0, 1.0);
    return out;
}

struct SpourFragmentOut { float4 color [[color(0)]]; };

fragment SpourFragmentOut chromaFragment(float4 position [[position]],
                                         constant ChromaFrame &frame [[buffer(0)]]) {
    float2 uv = position.xy / frame.resolution;
    uv.y = 1.0 - uv.y;
    float3 colour = nebula(uv, frame);
    bool3 bad = (as_type<uint3>(colour) & uint3(0x7fffffffu)) > uint3(0x7f800000u);
    SpourFragmentOut out;
    out.color = float4(select(clamp(colour, 0.0, 1.0), float3(0.0), bad), 1.0);
    return out;
}
