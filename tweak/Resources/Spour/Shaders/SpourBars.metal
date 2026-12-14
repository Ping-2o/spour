// SpourBars - the spectrum as rounded bars standing on a mirrored floor, with
// a waveform thread running through them.
//
// Original Spour work: written from the effect's behaviour (bars rise with the
// spectrum, their mirror fades out below the floor line, the waveform rides
// across the top). The frame block below is the port's ChromaFrame ABI, not
// the effect.
//
// Public-domain building block: the rounded-box signed distance is Inigo
// Quilez's (Shadertoy 4djSRW), used as-is.
#include <metal_stdlib>
using namespace metal;

// ---- frame ABI -----------------------------------------------------------------
struct KeyPalette { float4 inner[3]; };
struct ParamSlots { float4 inner[4]; };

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
    KeyPalette key;
    ParamSlots paramSlots;
};

// ---- helpers -------------------------------------------------------------------

// Rounded-box SDF, after Inigo Quilez (Shadertoy 4djSRW).
static float sdRoundBox(float2 p, float2 halfSize, float radius) {
    float2 q = abs(p) - halfSize + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

// The sound texture is 256x2: row 0 holds the spectrum, row 1 the waveform.
// `span` is how many texels of the row carry the signal.
static float soundRow(texture2d<float> sound, float x, uint row, uint span) {
    float t = clamp(x, 0.0, 1.0) * float(span - 1);
    uint i = min(uint(t), span - 2);
    float a = sound.read(uint2(i, row), 0).x;
    float b = sound.read(uint2(i + 1, row), 0).x;
    return mix(a, b, t - floor(t));
}

// ---- effect --------------------------------------------------------------------

static float4 drawBars(float2 uv, constant ChromaFrame &f, texture2d<float> sound) {
    // Work in a square, focus-centred field so the bars keep their shape at any aspect.
    float2 p = (uv - f.focus) * f.resolution / (0.5 * min(f.resolution.x, f.resolution.y));
    float px = 2.0 / min(f.resolution.x, f.resolution.y);

    float radius = max(f.focusRadius, 0.5);
    float halfWidth = radius * 1.12;
    float floorY = -0.8 * radius;
    float tall = radius * 1.55;
    const int columns = 32;
    float columnWidth = 2.0 * halfWidth / float(columns);

    float x01 = (p.x + halfWidth) / (2.0 * halfWidth);
    float inside = step(0.0, x01) * step(x01, 1.0);
    float column = clamp(floor(x01 * float(columns)), 0.0, float(columns - 1));

    // The low end of the spectrum is stretched so the bass takes more bars.
    float energy = soundRow(sound, pow((column + 0.5) / float(columns), 1.15), 0, 128) * inside;
    float h = max(energy, 0.015) * tall;

    float2 center = float2(-halfWidth + (column + 0.5) * columnWidth, floorY + h * 0.5);
    float2 halfBar = float2(columnWidth * 0.34, h * 0.5);
    float corner = min(halfBar.x, halfBar.y);

    float body = sdRoundBox(p - center, halfBar, corner);
    float mirror = sdRoundBox(float2(p.x, 2.0 * floorY - p.y) - center, halfBar, corner);

    float rise = clamp((p.y - floorY) / tall, 0.0, 1.0);
    float3 tint = mix(f.color0_.rgb, f.color1_.rgb, rise) * (0.7 + 0.6 * energy);

    float fill = (1.0 - smoothstep(-px, px, body)) * inside;
    float halo = exp(-max(body, 0.0) * 28.0) * 0.45 * energy * inside;
    float reflected = (1.0 - smoothstep(-px, px, mirror)) *
        exp(-max(floorY - p.y, 0.0) * 4.0) * step(p.y, floorY) * 0.28 * inside;
    float floorHalo = exp(-abs(p.y - floorY) * 3.5);

    float3 color = f.color2_.rgb * 0.1
        + f.color0_.rgb * floorHalo * (0.1 + 0.25 * f.bass)
        + f.color1_.rgb * f.beat * 0.05;
    color += tint * fill;
    color += mix(f.color0_.rgb, f.color1_.rgb, 0.5) * halo;
    color += tint * reflected;

    float waveY = floorY + tall * 0.55 + soundRow(sound, clamp(x01, 0.0, 1.0), 1, 256) * tall * 0.2;
    float lineD = abs(p.y - waveY);
    float threadLine = (1.0 - smoothstep(0.0, 2.0 * px, lineD)) + exp(-lineD * 60.0) * 0.35;
    color += mix(float3(1.0), f.color1_.rgb, 0.4) * threadLine * inside * (0.25 + 0.5 * f.level);

    float vignette = 1.0 - 0.7 * dot(uv - 0.5, uv - 0.5);
    return float4(color * vignette, 1.0);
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
                                         texture2d<float> chromaSoundTexture [[texture(3)]]) {
    float2 uv = position.xy / frame.resolution;
    uv.y = 1.0 - uv.y;
    float4 color = drawBars(uv, frame, chromaSoundTexture);
    // Guard against NaN/Inf from the spectrum, then clamp like the port does.
    bool4 bad = (as_type<uint4>(color) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    SpourFragmentOut out;
    out.color = select(clamp(color, 0.0, 1.0), float4(0.0), bad);
    return out;
}
