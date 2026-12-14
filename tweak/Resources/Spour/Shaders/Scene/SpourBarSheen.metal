// SpourBarSheen - a sweep of light crosses the glass every four beats and when
// you pick a tab.
//
// Original Spour work: written from the effect's behaviour (a diagonal band of
// light runs across the bar's shape and its islands; the band's position comes
// from the time since the last beat or tab change, kept in one state texel; the
// glass shows it tinted by the accent, the front layer shows it as a bright lip
// on the bar's edge, lifted into the display's headroom). The frame block is the
// port's ChromaFrame ABI, not the effect.
#include <metal_stdlib>
using namespace metal;

// ---- frame ABI -----------------------------------------------------------------
struct TriRow { float4 v[3]; };
struct QuadRow { float4 v[4]; };
struct WordRows { float4 v[96]; };
struct ElemRows { float4 v[32]; };
struct LabelRows { float4 v[8]; };
struct PairRow { float4 v[2]; };
struct RadiusRows { float4 v[8]; };
struct ReservedRows { float4 v[85]; };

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
    RadiusRows barRadii;
    ReservedRows barReserved;
};

// ---- bar coordinate helpers ----------------------------------------------------

static float4 barElement(int id, constant ChromaFrame &f) {
    return f.elementRects.v[clamp(id, 0, 31)];
}

static float4 barRect(int id, constant ChromaFrame &f) {
    return barElement(id, f) * float4(f.barCanvas.xy, f.barCanvas.xy);
}

static float barRadius(int id, constant ChromaFrame &f) {
    int i = clamp(id, 0, 31);
    return f.barRadii.v[i / 4][i % 4];
}

static float barPixel(constant ChromaFrame &f) {
    return 1.0 / max(f.barCanvas.w, 0.000001);
}

static float2 barPoint(float2 uv, constant ChromaFrame &f) {
    return uv * f.barCanvas.xy;
}

// Rounded-box SDF of one bar element, in bar pixels.
static float barSdf(float2 uv, int id, constant ChromaFrame &f) {
    float4 r = barRect(id, f);
    if (r.z <= 0.0 || r.w <= 0.0) return 10000.0;
    float2 extent = 0.5 * r.zw;
    float radius = clamp(barRadius(id, f), 0.0, min(extent.x, extent.y));
    float2 q = abs(barPoint(uv, f) - r.xy - extent) - extent + float2(radius);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

// The tab elements are the bar's own slots 22..27, the islands 16..21.
static int barTab(int i, constant ChromaFrame &f) {
    return (i >= 0 && i < min(int(f.barInfo.x), 6)) ? 22 + i : -1;
}

static int barIsland(int i, constant ChromaFrame &f) {
    return (i >= 0 && i < min(int(f.barInfo.y), 6)) ? 16 + i : -1;
}

static float4 stateAt(uint slot, texture2d<float> state) {
    return state.read(uint2(min(slot, 15u), 0), 0);
}

// ---- helpers -------------------------------------------------------------------

// Display-referred -> linear, then tone-map into the headroom and back to sRGB.
static float3 lift(float3 c, float gain, constant ChromaFrame &f) {
    float3 x = max(c, 0.0);
    float3 light = select(pow((x + 0.055) / 1.055, float3(2.4)), x / 12.92,
                          x <= float3(0.04045));
    float top = max(max(light.x, light.y), light.z);
    float room = f.headroom;
    float3 boosted = light * (1.0 + gain * (room - 1.0) * smoothstep(0.4, 1.0, top));
    float3 shown = min(max(boosted, 0.0), float3(1.0))
                 + max(room - 1.0, 0.0001)
                 * (1.0 - exp(-max(max(boosted, 0.0) - 1.0, 0.0) / max(room - 1.0, 0.0001)));
    return select(1.055 * pow(max(shown, float3(0.000001)), float3(0.41666666)) - 0.055,
                  shown * 12.92, shown <= float3(0.0031308));
}

// The cover colour, pushed toward the accent when it is saturated.
static float3 vivid(float3 c, constant ChromaFrame &f) {
    float hi = max(max(c.x, c.y), c.z);
    float sat = (hi - min(min(c.x, c.y), c.z)) / max(hi, 0.001);
    float3 a = f.accent.xyz;
    return mix(a / float3(max(max(max(a.x, a.y), a.z), 0.05)),
               c / float3(max(hi, 0.05)),
               smoothstep(0.08, 0.3, sat));
}

// The bar's shape: the glass plus every island.
static float pieces(float2 uv, constant ChromaFrame &f) {
    float d = barSdf(uv, 0, f);
    for (int i = 0; i < 6; i++) {
        int island = barIsland(i, f);
        if (island < 0) break;
        d = min(d, barSdf(uv, island, f));
    }
    return d;
}

// The band of light: a wide soft line and a narrow bright one, running
// diagonally as it ages.
static float band(float2 p, constant ChromaFrame &f, texture2d<float> state) {
    float age = f.time - stateAt(0u, state).x;
    float x = (p.x - f.barRect.x) + ((p.y - f.barRect.y - 0.5 * f.barRect.w) * 0.55);
    float k = ((x + 60.0) - age * 520.0) / 16.0;
    float k2 = ((x + 26.0) - age * 520.0) / 7.0;
    return exp(-k * k) + 0.5 * exp(-k2 * k2);
}

// One eased state texel: the time the band started, the beat count and the tab.
static float4 updateState(uint slot, float4 old, constant ChromaFrame &f) {
    if (slot != 0u) return old;
    bool bar = f.playing > 0.5 && floor(f.beatCount / 4.0) > floor(old.y / 4.0);
    bool tab = f.barTab.w > old.z;
    if (bar || tab || old.x == 0.0) {
        return float4(max(f.time, 0.001), f.beatCount, f.barTab.w, 0.0);
    }
    return float4(old.x, f.beatCount < old.y ? f.beatCount : old.y, old.z, 0.0);
}

// ---- effect --------------------------------------------------------------------

static float4 sheenGlass(float2 uv, constant ChromaFrame &f, texture2d<float> state) {
    float d = pieces(uv, f);
    if (d > 1.0) return float4(0.0);
    float3 tint = vivid(f.color0_.xyz, f);
    float inside = 1.0 - smoothstep(-barPixel(f), 0.0, d);
    float glow = band(barPoint(uv, f), f, state);
    float3 c = ((mix(float3(1.0), tint, 0.35) * glow) * 0.7 + tint * 0.05) * inside;
    return float4(min(c, float3(1.0)), 0.0);
}

static float4 sheenFront(float2 uv, constant ChromaFrame &f, texture2d<float> state) {
    float d = pieces(uv, f);
    float lip = 1.0 - smoothstep(0.0, 1.5, abs(d + 1.0));
    if (lip <= 0.0) return float4(0.0);
    float k = band(barPoint(uv, f), f, state) * lip;
    return float4(lift(float3(k), 1.6, f), 0.25 * k);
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
                                         texture2d<float> chromaStateTexture [[texture(6)]]) {
    float2 uv = position.xy / frame.resolution;
    uv.y = 1.0 - uv.y;
    float4 color = float4(0.0);
    if (frame.barLayer == 1) color = sheenGlass(uv, frame, chromaStateTexture);
    else if (frame.barLayer == 2) color = sheenFront(uv, frame, chromaStateTexture);
    bool4 bad = (as_type<uint4>(color) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    float top = 1.055 * pow(max(frame.headroom, 1.0), 0.41666666) - 0.055;
    SpourFragmentOut out;
    out.color = select(clamp(color, float4(0.0), float4(top, top, top, 1.0)),
                       float4(0.0), bad);
    return out;
}

struct SpourStateOut { float4 color [[color(0)]]; };

fragment SpourStateOut chromaStateFragment(float4 position [[position]],
                                           constant ChromaFrame &frame [[buffer(0)]],
                                           texture2d<float> chromaStateTexture [[texture(6)]]) {
    uint slot = uint(clamp(position.x, 0.0, 4294967000.0));
    float4 old = chromaStateTexture.read(uint2(int(slot), 0), 0);
    float4 next = updateState(slot, old, frame);
    bool4 bad = (as_type<uint4>(next) & uint4(0x7fffffffu)) >= uint4(0x7f800000u);
    SpourStateOut out;
    out.color = select(next, float4(0.0), bad);
    return out;
}
