// SpourBarRipple - beats ripple out from the cover and a tab you pick, under
// the glass and along its edge.
//
// Original Spour work: written from the effect's behaviour (a little state
// texture holds the last beat, the cover and accent colours, a slow glow at the
// capsule, and the ages of six rings; each beat or tab change restarts one ring
// from the cover or the picked tab, and the rings light the bar's shape and its
// rim). The frame block is the port's ChromaFrame ABI, not the effect.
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

// The state texels this shader keeps.
constant uint kSeen = 6u;
constant uint kDrawn = 7u;
constant uint kColourA = 13u;
constant uint kColourB = 14u;
constant uint kGlow = 15u;

// ---- bar coordinate helpers ----------------------------------------------------

static float4 barElement(int id, constant ChromaFrame &f) {
    return f.elementRects.v[clamp(id, 0, 31)];
}

static float4 barRect(int id, constant ChromaFrame &f) {
    return barElement(id, f) * float4(f.barCanvas.xy, f.barCanvas.xy);
}

static float2 barCentre(int id, constant ChromaFrame &f) {
    float4 r = barRect(id, f);
    return r.xy + 0.5 * r.zw;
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

// ---- effect --------------------------------------------------------------------

// The two shapes this shader cares about: the glass, and the nearest island.
static float islandSdf(float2 uv, int i, constant ChromaFrame &f) {
    int id = barIsland(i, f);
    return id < 0 ? 10000.0 : barSdf(uv, id, f);
}

static float2 pieces(float2 uv, constant ChromaFrame &f) {
    float near = min(min(islandSdf(uv, 0, f), islandSdf(uv, 1, f)),
                     min(islandSdf(uv, 2, f), islandSdf(uv, 3, f)));
    float glass = barSdf(uv, 0, f);
    near = min(near, min(islandSdf(uv, 4, f), islandSdf(uv, 5, f)));
    return float2(glass, near);
}

// How much a tab's own glyph dims what passes under it.
static float glyph(float2 p, int i, constant ChromaFrame &f) {
    int id = barTab(i, f);
    if (id < 0) return 1.0;
    float4 r = barRect(id, f);
    float2 off = p - (r.xy + float2(0.5 * r.z, 0.58 * r.w));
    float far = dot(off, off);
    if (far >= 256.0) return 1.0;
    float4 st = f.elementStates.v[clamp(id, 0, 31)];
    return 1.0 - ((1.0 - smoothstep(6.0, 16.0, sqrt(far))) * st.x * mix(0.5, 0.9, st.z));
}

static float guard(float2 uv, float2 p, float2 near, constant ChromaFrame &f) {
    float g = 1.0;
    if (near.x < 8.0) {
        g = 1.0 - 0.5 * (1.0 - smoothstep(-2.0, 8.0, min(barSdf(uv, 2, f), barSdf(uv, 3, f))));
    }
    if (near.y < 16.0) {
        g = min(g, min(min(glyph(p, 0, f), glyph(p, 1, f)),
                       min(glyph(p, 2, f), glyph(p, 3, f))));
        g = min(g, min(glyph(p, 4, f), glyph(p, 5, f)));
    }
    return g;
}

// Light from one ring: a soft band at its radius, a brighter inside edge.
static float3 ringLight(float2 p, uint slot, float3 a, float3 b, texture2d<float> state) {
    float4 ring = stateAt(slot, state);
    if (ring.w <= 0.0) return float3(0.0);
    float x = length((p - ring.xy) * float2(1.0, 1.15)) - ring.z;
    float band = exp(-(x * x) / 50.0);
    if (x <= 0.0) band += 0.4 * exp(x / 26.0);
    return mix(a, b, ring.z / 374.0) * (band * ring.w);
}

// All six rings plus the capsule glow.
static float3 barLight(float2 p, texture2d<float> state) {
    float3 a = stateAt(kColourA, state).xyz;
    float3 b = stateAt(kColourB, state).xyz;
    float3 sum = ringLight(p, kDrawn, a, b, state)
               + ringLight(p, 8u, a, b, state)
               + ringLight(p, 9u, a, b, state)
               + ringLight(p, 10u, a, b, state)
               + ringLight(p, 11u, a, b, state)
               + ringLight(p, 12u, a, b, state);
    float4 glow = stateAt(kGlow, state);
    if (glow.w > 0.0) sum += a * (glow.w * exp(-length(p - glow.xy) * glow.z));
    return sum;
}

// Advance one state texel: the beat clock, the cover colours, the glow, the rings.
static float4 updateState(uint slot, float4 old, constant ChromaFrame &f, texture2d<float> state) {
    float4 seen = stateAt(kSeen, state);
    bool beat = f.beatCount > seen.x + 0.5 && f.playing > 0.5 && f.beat > 0.3;
    bool tab = f.barTab.w > seen.y && f.barTab.y >= 0.0;
    bool fresh = beat || tab;

    if (slot == kSeen) {
        float clock = (f.beatCount < seen.x) ? f.beatCount : max(seen.x, f.beatCount);
        return float4(clock, f.barTab.w, seen.z + (fresh ? 1.0 : 0.0), 0.0);
    }
    if (slot == kColourA) return float4(vivid(f.color0_.xyz, f), 0.0);
    if (slot == kColourB) return float4(vivid(f.color1_.xyz, f), 0.0);
    if (slot == kGlow) {
        float4 capsule = barRect(1, f);
        if (capsule.z <= 0.0) return float4(0.0);
        return float4(barCentre(1, f), 1.0 / (26.0 + 10.0 * f.bassSmooth), 0.22 * f.playing);
    }

    uint i = (slot >= kDrawn) ? (slot - kDrawn) : slot;
    float4 ring = stateAt(i, state);
    if (fresh && int(i) == (int(seen.z) % 6)) {
        int tabId = barTab(int(f.barTab.y), f);
        float origin = tab ? float(tabId) : 1.0;
        ring = float4(f.time,
                      tab ? 1.0 : clamp(0.45 + 0.8 * f.bass, 0.4, 1.0),
                      1.0, origin);
    }
    if (slot < kDrawn) return ring;

    float age = f.time - ring.x;
    int origin = int(ring.w);
    if (ring.z < 0.5 || age < 0.0 || age > 2.2 || barRect(origin, f).z <= 0.0) {
        return float4(0.0);
    }
    return float4(barCentre(origin, f), age * 170.0, (1.0 - age / 2.2) * ring.y * 1.6);
}

// ---- layers --------------------------------------------------------------------

static float4 behind(float2 uv, constant ChromaFrame &f, texture2d<float> state) {
    float m = 1.0;
    float2 near = pieces(uv, f);
    float d = min(near.x, near.y);
    if (d >= 0.0) m = exp(-d / 7.0) * 0.8;
    if (m < 0.002) return float4(0.0);
    float2 p = barPoint(uv, f);
    float3 c = barLight(p, state) * m * 1.4 * guard(uv, p, near, f);
    return float4(min(c, float3(1.0)), 0.4 * max(max(c.x, c.y), c.z));
}

static float4 glass(float2 uv, constant ChromaFrame &f, texture2d<float> state) {
    float2 near = pieces(uv, f);
    float rim = 1.0 - smoothstep(0.0, 2.5, abs(min(near.x, near.y) + 1.2));
    if (rim <= 0.0) return float4(0.0);
    float2 p = barPoint(uv, f);
    float3 c = barLight(p, state) * rim * 0.9 * guard(uv, p, near, f);
    return float4(lift(c, 1.2, f), 0.0);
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
    if (frame.barLayer == 0) color = behind(uv, frame, chromaStateTexture);
    else if (frame.barLayer == 1) color = glass(uv, frame, chromaStateTexture);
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
    float4 next = updateState(slot, old, frame, chromaStateTexture);
    bool4 bad = (as_type<uint4>(next) & uint4(0x7fffffffu)) >= uint4(0x7f800000u);
    SpourStateOut out;
    out.color = select(next, float4(0.0), bad);
    return out;
}
