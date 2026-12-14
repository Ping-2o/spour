// SpourBarMetaballs - blobs of the cover's colours drift, merge and split under
// the glass, lighting its edge on HDR screens.
//
// Original Spour work: written from the effect's behaviour (eight blobs orbit
// inside the bar's box, each carrying a radius; their inverse-square fields add
// up, and the summed field both colours and shapes the goo; the field spills
// softly outside the bar's shape, and its rim is lifted into the headroom for
// the glass layer). The frame block is the port's ChromaFrame ABI, not the
// effect.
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

static int barIsland(int i, constant ChromaFrame &f) {
    return (i >= 0 && i < min(int(f.barInfo.y), 6)) ? 16 + i : -1;
}

// ---- helpers -------------------------------------------------------------------

// Display-referred -> linear, boosted into the headroom, back to sRGB.
static float3 lift(float3 c, float gain, constant ChromaFrame &f) {
    float3 x = max(c, 0.0);
    float3 light = select(pow((x + 0.055) / 1.055, float3(2.4)), x / 12.92,
                          x <= float3(0.04045));
    float top = max(max(light.x, light.y), light.z);
    float room = max(f.headroom - 1.0, 0.0001);
    float3 boosted = light * (1.0 + gain * (f.headroom - 1.0) * smoothstep(0.4, 1.0, top));
    float3 shown = min(max(boosted, 0.0), float3(1.0))
                 + room * (1.0 - exp(-max(max(boosted, 0.0) - 1.0, 0.0) / room));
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

// ---- effect --------------------------------------------------------------------

// One orbiting blob: position inside the bar box and a radius.
static float3 blob(int i, float t, constant ChromaFrame &f) {
    float fi = float(i);
    float4 box = f.barRect;
    float x = box.x + box.z * (0.5 + 0.48 * sin(t * (0.11 + 0.03 * fi) + fi * 1.7));
    float y = box.y + box.w * (0.5 + 0.36 * sin(t * (0.17 + 0.02 * fi) + fi * 2.3));
    float radius = (26.0 + 8.0 * sin(fi * 3.1)) + 6.0 * f.bassSmooth;
    return float3(x, y, radius);
}

// Sum of the eight blobs' fields, with the field-weighted colour.
static float4 goo(float2 p, constant ChromaFrame &f) {
    float field = 0.0;
    float3 colour = 0.0;
    float t = f.motion * 1.4;
    for (int i = 0; i < 8; i++) {
        float3 b = blob(i, t, f);
        float2 q = p - b.xy;
        float w = (b.z * b.z) / (dot(q, q) + 1.0);
        field += w;
        float3 c = (i % 3 == 0) ? vivid(f.color0_.xyz, f)
                  : (i % 3 == 1) ? vivid(f.color1_.xyz, f)
                  : vivid(f.color2_.xyz, f);
        colour += c * w;
    }
    return float4(colour / float3(max(field, 0.001)), field);
}

static float4 behind(float2 uv, constant ChromaFrame &f) {
    float d = pieces(uv, f);
    float m = (d < 0.0) ? 1.0 : exp(-d / 6.0) * 0.7;
    if (m < 0.002) return float4(0.0);
    float4 g = goo(barPoint(uv, f), f);
    float field = g.w;
    float body = smoothstep(0.7, 1.6, field);
    float sk = (field - 1.0) * 2.5;
    float skin = exp(-sk * sk);
    float k = m * (0.35 + 0.65 * f.playing);
    float3 c = min(g.xyz * (body * (0.75 - 0.25 * smoothstep(2.0, 6.0, field)) + skin * 0.3) * k,
                   float3(1.0));
    return float4(c, body * 0.8 * k);
}

static float4 glass(float2 uv, constant ChromaFrame &f) {
    float room = min(f.headroom - 1.0, 1.0);
    if (room <= 0.0) return float4(0.0);
    float d = pieces(uv, f);
    float rim = 1.0 - smoothstep(0.0, 2.5, abs(d + 1.2));
    if (rim <= 0.0) return float4(0.0);
    float4 g = goo(barPoint(uv, f), f);
    float k = rim * smoothstep(2.5, 6.0, g.w) * (0.35 + 0.65 * f.playing) * room;
    return float4(lift(g.xyz * k, 1.5, f), 0.0);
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
    float4 color = float4(0.0);
    if (frame.barLayer == 0) color = behind(uv, frame);
    else if (frame.barLayer == 1) color = glass(uv, frame);
    bool4 bad = (as_type<uint4>(color) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    float top = 1.055 * pow(max(frame.headroom, 1.0), 0.41666666) - 0.055;
    SpourFragmentOut out;
    out.color = select(clamp(color, float4(0.0), float4(top, top, top, 1.0)),
                       float4(0.0), bad);
    return out;
}
