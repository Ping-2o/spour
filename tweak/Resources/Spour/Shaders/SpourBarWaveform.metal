// SpourBarWaveform - one oscilloscope thread through the tab-bar capsule and
// on across the tab islands, tinted by the cover colours.
//
// Original Spour work: written from the effect's behaviour (a wave line sits
// inside each bar's rounded shape, the capsule carries the brightest strand,
// the islands echo it, and the tabs dim what passes under them). The frame
// block below is the port's ChromaFrame ABI, not the effect.
//
// Public-domain building block: the rounded-box signed distance is Inigo
// Quilez's (Shadertoy 4djSRW), used as-is.
#include <metal_stdlib>
using namespace metal;

// ---- frame ABI -----------------------------------------------------------------
struct KeyPalette { float4 inner[3]; };
struct ParamSlots { float4 inner[4]; };
struct BarRadii { float4 inner[8]; };
struct BarReserved { float4 inner[85]; };
struct TouchPoints { float4 inner[4]; };
struct ElementRects { float4 inner[32]; };
struct ElementStates { float4 inner[32]; };
struct LabelRects { float4 inner[8]; };
struct LabelSizes { float4 inner[8]; };
struct LabelChars { float4 inner[2]; };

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
    int barLayer;
    float barContracted;
    float barHandOff;
    float barShown;
    float4 barCanvas;
    float4 barRect;
    float4 barTab;
    float4 barPress;
    float4 barMorph;
    float4 barInfo;
    float4 barTrack;
    BarRadii barRadii;
    BarReserved barReserved;
    float4 safeArea;
    float isTablet;
    float aspectRatio;
    float pixelsPerPoint;
    float landscape;
    ParamSlots paramSlotsMore;
    TouchPoints touches;
    TouchPoints touchTimes;
    float4 tap;
    float touchCount;
    float touchDown;
    float sinceTouch;
    float pinch;
    ElementRects elementRects;
    ElementStates elementStates;
    float2 tiltSmooth;
    float levelSmooth;
    float bassSmooth;
    LabelRects labelRects;
    LabelSizes labelSizes;
    float tapCount;
    float downCount;
    float upCount;
    int tapElement;
    float newTaps;
    float newDowns;
    float newUps;
    int downElement;
    int4 touchElements;
    LabelChars labelChars;
    float discReady;
    float discReal;
    float logoReady;
    float logoAspect;
    float logoReal;
    float photoReady;
    float beatPhase;
    float beatConfidence;
};

// ---- helpers -------------------------------------------------------------------

// Rounded-box SDF, after Inigo Quilez (Shadertoy 4djSRW).
static float sdRoundBox(float2 p, float2 halfSize, float radius) {
    float2 q = abs(p) - halfSize + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

static float3 punchy(float3 c, float3 accent) {
    float hi = max(max(c.r, c.g), c.b);
    float lo = min(min(c.r, c.g), c.b);
    float sat = (hi - lo) / max(hi, 0.001);
    float accentHi = max(max(accent.r, accent.g), accent.b);
    float3 accentUnit = accent / max(accentHi, 0.05);
    return mix(accentUnit, c / max(hi, 0.05), smoothstep(0.08, 0.3, sat));
}

// The sound texture is 256x2: row 0 holds the spectrum, row 1 the waveform.
static float soundRow(texture2d<float> sound, float x, uint row, uint span) {
    float t = clamp(x, 0.0, 1.0) * float(span - 1);
    uint i = min(uint(t), span - 2);
    float a = sound.read(uint2(i, row), 0).x;
    float b = sound.read(uint2(i + 1, row), 0).x;
    return mix(a, b, t - floor(t));
}

static float4 elementRect(int id, constant ChromaFrame &f) {
    int i = clamp(id, 0, 31);
    return f.elementRects.inner[i];
}

static float4 elementState(int id, constant ChromaFrame &f) {
    int i = clamp(id, 0, 31);
    return f.elementStates.inner[i];
}

// An element rect scaled into canvas pixels, and its corner radius.
static float4 barRect(int id, constant ChromaFrame &f) {
    return elementRect(id, f) * float4(f.barCanvas.xy, f.barCanvas.xy);
}

static float barRadius(int id, constant ChromaFrame &f) {
    int i = clamp(id, 0, 31);
    return f.barRadii.inner[i / 4][i % 4];
}

static float barCoverage(float2 uv, int id, constant ChromaFrame &f) {
    float4 r = barRect(id, f);
    if (r.z <= 0.0 || r.w <= 0.0) return 0.0;
    float2 halfSize = 0.5 * r.zw;
    float radius = clamp(barRadius(id, f), 0.0, min(halfSize.x, halfSize.y));
    float2 p = uv * f.barCanvas.xy - r.xy - halfSize;
    float d = sdRoundBox(p, halfSize, radius);
    float px = 1.0 / max(f.barCanvas.w, 0.000001);
    return 1.0 - smoothstep(-0.5 * px, 0.5 * px, d);
}

// The tab elements are the bar's own slots 22..27, the islands 16..21.
static int tabElement(int i, constant ChromaFrame &f) {
    return (i >= 0 && i < min(int(f.barInfo.x), 6)) ? 22 + i : -1;
}

static int islandElement(int i, constant ChromaFrame &f) {
    return (i >= 0 && i < min(int(f.barInfo.y), 6)) ? 16 + i : -1;
}

// One strand of the oscilloscope inside bar `id`.
static float strand(float2 uv, int id, float amplitude, constant ChromaFrame &f,
                    texture2d<float> sound) {
    float cover = barCoverage(uv, id, f);
    if (cover <= 0.0) return 0.0;
    float4 r = barRect(id, f);
    float2 p = uv * f.barCanvas.xy;
    float wave = soundRow(sound, uv.x, 1, 256) * f.playing;
    float dy = abs(p.y - (r.y + 0.5 * r.w + wave * amplitude * r.w));
    return (exp(-(dy * dy) / 0.9) + 0.35 * exp(-dy / 5.0)) * cover;
}

// The tabs sit above the glass: their state dims the strand that crosses them.
static float tabGuard(float2 uv, constant ChromaFrame &f) {
    float g = 1.0 - 0.55 * barCoverage(uv, 2, f) - 0.4 * barCoverage(uv, 3, f);
    float2 p = uv * f.barCanvas.xy;
    for (int i = 0; i < 6; i++) {
        int tab = tabElement(i, f);
        if (tab < 0) break;
        float4 r = barRect(tab, f);
        float near = 1.0 - smoothstep(6.0, 16.0,
            length(p - r.xy - float2(0.5 * r.z, 0.58 * r.w)));
        float4 state = elementState(tab, f);
        g = min(g, 1.0 - near * mix(0.55, 0.9, state.z) * state.x);
    }
    return max(g, 0.0);
}

// ---- effect --------------------------------------------------------------------

static float4 barGlass(float2 uv, constant ChromaFrame &f, texture2d<float> sound) {
    float3 c0 = punchy(f.color0_.rgb, f.accent.rgb);
    float3 c1 = punchy(f.color1_.rgb, f.accent.rgb);

    // The capsule's strand fades out where the capsule itself ends.
    float4 capsule = barRect(1, f);
    float2 p = uv * f.barCanvas.xy;
    float clear = capsule.z > 0.0
        ? smoothstep(capsule.x + capsule.z, capsule.x + capsule.z + 10.0, p.x) : 1.0;

    float3 color = mix(c0, c1, uv.x) * strand(uv, 0, 0.36, f, sound) * clear;
    for (int i = 0; i < 6; i++) {
        int island = islandElement(i, f);
        if (island < 0) break;
        color += mix(c1, c0, uv.x) * strand(uv, island, 0.3, f, sound) * 0.8;
    }

    color *= tabGuard(uv, f) * (0.9 + 0.3 * f.levelSmooth);
    return float4(color, 0.15 * max(max(color.r, color.g), color.b));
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
    // Only the glass layer draws; the other layers are the bar's own chrome.
    float4 color = frame.barLayer == 1 ? barGlass(uv, frame, chromaSoundTexture) : float4(0.0);
    bool4 bad = (as_type<uint4>(color) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    SpourFragmentOut out;
    out.color = select(clamp(color, 0.0, 1.0), float4(0.0), bad);
    return out;
}
