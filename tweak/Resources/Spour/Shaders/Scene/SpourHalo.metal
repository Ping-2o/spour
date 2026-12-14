// SpourHalo - the cover spinning like a record in a ring of sound.
//
// Original Spour work: written from the effect's behaviour (a disc of the
// artwork turns slowly at the centre; the spectrum fans out around it as rays
// whose reach follows the sound, the waveform draws a ring at the rim, and a
// beat-driven rim glow sits over the edge). The frame block is the port's
// ChromaFrame ABI, not the effect.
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

static float2 focused(float2 uv, constant ChromaFrame &f) {
    float2 res = f.resolution;
    return ((uv - f.focus) * res) / (0.5 * min(res.x, res.y));
}

static float pixelSize(constant ChromaFrame &f) {
    return 2.0 / min(f.resolution.x, f.resolution.y);
}

// The sound texture is 256x2: row 0 the spectrum, row 1 the waveform. Each row
// is read with a linear blend between neighbouring texels.
static float soundAt(texture2d<float> sound, uint row, float x, uint lastTexel) {
    float t = clamp(x, 0.0, 1.0) * float(lastTexel);
    uint i = min(uint(t), lastTexel - 1u);
    float a = sound.read(uint2(i, row), 0).x;
    float b = sound.read(uint2(i + 1u, row), 0).x;
    return mix(a, b, t - floor(t));
}

static float spectrumAt(texture2d<float> sound, float x) {
    return soundAt(sound, 0, x, 127u);
}

static float waveAt(texture2d<float> sound, float x) {
    return soundAt(sound, 1, x, 255u);
}

// ---- effect --------------------------------------------------------------------

static float4 halo(float2 uv, constant ChromaFrame &f,
                   sampler samp, texture2d<float> cover, texture2d<float> sound) {
    float2 p = focused(uv, f);
    float px = pixelSize(f);
    float r = max(f.focusRadius, 0.5);

    float disc = r * 0.58 * ((1.0 + 0.05 * f.bass) + 0.035 * f.beat);
    float d = length(p);

    // Forty spectrum rays around the disc.
    float side = abs(atan2(p.x, p.y)) / 3.1415927;
    float slot = floor(side * 40.0);
    float band = spectrumAt(sound, (slot + 0.5) / 40.0);
    float across = abs(side - (slot + 0.5) / 40.0) * 3.1415927 * d
                 - (3.1415927 / 40.0 * 0.32) * d;
    float inner = disc * 1.12;
    float outer = inner + 0.03 + band * r * 0.55;
    float ray = max(across, max(inner - d, d - outer));
    float rayFill = 1.0 - smoothstep(-px, px, ray);
    float rayGlow = exp(-max(ray, 0.0) * 30.0) * 0.4 * band;
    float3 rayColour = mix(f.color0_.rgb, f.color1_.rgb,
                           clamp((d - inner) / (r * 0.55), 0.0, 1.0))
                     * (0.75 + 0.5 * band);

    // The waveform ring just inside the rim.
    float wave = waveAt(sound, side);
    float ringRadius = disc * 1.06 + wave * r * 0.035;
    float ringDistance = abs(d - ringRadius);
    float ring = (1.0 - smoothstep(0.0, 1.5 * px, ringDistance)) * 0.8
               + exp(-ringDistance * 70.0) * 0.25;

    // The artwork on the disc, turned by the motion.
    float spin = f.motion * 0.35;
    float2 turned = float2x2(float2(cos(spin), -sin(spin)),
                            float2(sin(spin), cos(spin))) * (p / disc);
    float3 art = cover.sample(samp, float2(turned.x * 0.5 + 0.5,
                                          1.0 - (turned.y * 0.5 + 0.5)), level(0.0)).rgb;

    float discFill = 1.0 - smoothstep(-px, px, d - disc);
    float rim = exp(-abs(d - disc) * 90.0) * (0.5 + f.beat);

    float3 colour = mix(f.color2_.rgb * 0.08, f.color0_.rgb * 0.28, exp(-d * 1.3))
                  * (0.85 + 0.35 * f.beat);
    colour += rayColour * rayFill + mix(f.color0_.rgb, f.color1_.rgb, 0.5) * rayGlow;
    colour += mix(float3(1.0), f.color1_.rgb, 0.5) * ring * (0.4 + 0.6 * f.level);
    colour = mix(colour, art, discFill);
    colour += f.color1_.rgb * rim * 0.35;
    return float4(colour, 1.0);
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
                                         constant ChromaFrame &frame [[buffer(0)]],
                                         texture2d<float> chromaCoverTexture [[texture(0)]],
                                         texture2d<float> chromaSoundTexture [[texture(3)]]) {
    constexpr sampler chromaSampler(address::clamp_to_edge, filter::linear,
                                   mip_filter::linear, coord::normalized);
    float2 uv = position.xy / frame.resolution;
    uv.y = 1.0 - uv.y;
    float3 colour = halo(uv, frame, chromaSampler, chromaCoverTexture, chromaSoundTexture).rgb;
    bool3 bad = (as_type<uint3>(colour) & uint3(0x7fffffffu)) > uint3(0x7f800000u);
    SpourFragmentOut out;
    out.color = float4(select(clamp(colour, 0.0, 1.0), float3(0.0), bad), 1.0);
    return out;
}
