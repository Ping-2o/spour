// SpourBarKitty - Hello Kitty lives on the tab bar: she dances to the song,
// runs to the tab you pick, dozes off when the music stops and hops when you
// tap her. Her drawing is after Darkk's Hello Kitty shader.
//
// Original Spour work: this is a rewrite of the drawing as Spour's own MSL -
// its own decomposition (an SDF toolkit, a painter that layers ink and fill
// through a silhouette, a character, a pose, and the layers), its own names and
// its own loops. The look follows the character it draws. The frame block is
// the port's ChromaFrame ABI, not the effect. State texels carry the dance
// clock, her mood, where she stands and runs, and the last tap.
//
// Public-domain building blocks: the ellipse / segment / box / triangle SDFs
// and the polynomial smooth-min are Inigo Quilez's (2D distance functions,
// iq 2015-2020); the fract-dot hash is his hash21.
#include <metal_stdlib>
using namespace metal;

// ---- frame ABI -----------------------------------------------------------------
struct TriRow { float4 v[3]; };
struct QuadRow { float4 v[4]; };
struct RadiusRows { float4 v[8]; };
struct ReservedRows { float4 v[85]; };
struct ElemRows { float4 v[32]; };
struct PairRow { float4 v[2]; };
struct WordRows { float4 v[96]; };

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
    RadiusRows labelRects;
    RadiusRows labelSizes;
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

// What the runtime hands her: the outfit and headphones colours, whether the
// kimono is on, and how sleepy she is.
struct KittyParams {
    float3 outfit;
    float3 phones;
    float kimono;
    float sleepy;
};

// Everything that moves the character in one frame.
struct Pose {
    float armR;
    float armL;
    float tilt;
    float nod;
    float squash;
    float hop;
    float lean;
    float flip;
    float happy;
    float wink;
    float shut;
    float dizzy;
    float blush;
    float2 look;
    float down;
    float bow;
    float foot;
    float foot2;
    float2 shift;
    float roll;
    float stars;
    float away;
    float scope;
    float binos;
    float2 aim;
};

// One dance move's contribution.
struct Groove {
    float ar;
    float al;
    float tilt;
    float nod;
    float hop;
    float lean;
};

// ---- palette -------------------------------------------------------------------

constant float3 kInk = float3(0.085, 0.03, 0.055);
constant float3 kPaper = float3(1.0, 0.985, 0.98);
constant float3 kNose = float3(0.98, 0.8, 0.16);
constant float2 kShoulder = float2(0.48, -0.76);
constant float3 kBlush = float3(1.0, 0.56, 0.66);
constant float3 kPlum = float3(0.27, 0.19, 0.31);
constant float3 kLens = float3(0.58, 0.83, 0.98);

// ---- shared helpers ------------------------------------------------------------

static float2 focused(float2 uv, constant ChromaFrame &f) {
    float2 res = f.resolution;
    return ((uv - f.focus) * res) / (0.5 * min(res.x, res.y));
}

static float pixelSize(constant ChromaFrame &f) {
    return 2.0 / min(f.resolution.x, f.resolution.y);
}

static float4 element(int id, constant ChromaFrame &f) {
    return f.elementRects.v[clamp(id, 0, 31)];
}

static float4 barRect(int id, constant ChromaFrame &f) {
    return element(id, f) * float4(f.barCanvas.xy, f.barCanvas.xy);
}

static float barRadius(int id, constant ChromaFrame &f) {
    int i = clamp(id, 0, 31);
    return f.barRadii.v[i / 4][i % 4];
}

static float2 barPoint(float2 uv, constant ChromaFrame &f) {
    return uv * f.barCanvas.xy;
}

static float barPixel(constant ChromaFrame &f) {
    return 1.0 / max(f.barCanvas.w, 0.000001);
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

// The classic Shadertoy hash21 (Inigo Quilez).
static float hash21(float2 q) {
    float2 p = fract(q * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static KittyParams readParams(constant ChromaFrame &f) {
    QuadRow s = f.paramSlots;
    return KittyParams{ s.v[0].xyz, float3(s.v[0].w, s.v[1].x, s.v[1].y),
                        s.v[1].z, s.v[1].w };
}

// ---- 2D SDF toolkit ------------------------------------------------------------

static float2 rot(float2 p, float a) {
    float c = cos(a), s = sin(a);
    return float2(c * p.x + s * p.y, c * p.y - s * p.x);
}

static float ellipseSd(float2 p, float2 r) {
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    if (k1 < 0.00001) return -min(r.x, r.y);
    return (k0 * (k0 - 1.0)) / k1;
}

static float segmentSd(float2 p, float2 a, float2 b) {
    float2 pa = p - a;
    float2 ba = b - a;
    return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

static float boxSd(float2 p, float2 h, float r) {
    float2 d = abs(p) - h + float2(r);
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

static float triangleSd(float2 p, float2 a, float2 b, float2 c) {
    float2 e0 = b - a, e1 = c - b, e2 = a - c;
    float2 v0 = p - a, v1 = p - b, v2 = p - c;
    float2 q0 = v0 - e0 * clamp(dot(v0, e0) / dot(e0, e0), 0.0, 1.0);
    float2 q1 = v1 - e1 * clamp(dot(v1, e1) / dot(e1, e1), 0.0, 1.0);
    float2 q2 = v2 - e2 * clamp(dot(v2, e2) / dot(e2, e2), 0.0, 1.0);
    float s = sign(e0.x * e2.y - e0.y * e2.x);
    float2 d = min(min(float2(dot(q0, q0), s * (v0.x * e0.y - v0.y * e0.x)),
                       float2(dot(q1, q1), s * (v1.x * e1.y - v1.y * e1.x))),
                   float2(dot(q2, q2), s * (v2.x * e2.y - v2.y * e2.x)));
    return -sqrt(d.x) * sign(d.y);
}

static float smoothMin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - (h * h * k * 0.25);
}

// A trapezoid, after Inigo Quilez.
static float trapezoidSd(float2 pin, float lo, float hi, float he) {
    float2 q = float2(abs(pin.x), pin.y);
    float2 k1 = float2(hi, he);
    float2 k2 = float2(hi - lo, 2.0 * he);
    float2 ca = float2(q.x - min(q.x, (q.y < 0.0) ? lo : hi), abs(q.y) - he);
    float2 cb = (q - k1) + k2 * clamp(dot(k1 - q, k2) / dot(k2, k2), 0.0, 1.0);
    bool inside = cb.x < 0.0 && ca.y < 0.0;
    float s = inside ? -1.0 : 1.0;
    return s * sqrt(min(dot(ca, ca), dot(cb, cb)));
}

// Two loops for the bow.
static float loopsSd(float2 p) {
    return ellipseSd(float2(abs(p.x) - 0.3, p.y), float2(0.26, 0.21));
}

static float knotSd(float2 p) {
    return ellipseSd(p, float2(0.125, 0.15));
}

// A little music note.
static float noteSd(float2 p) {
    float head = ellipseSd(rot(p, 0.4), float2(0.13, 0.095));
    float stem = segmentSd(p, float2(0.105, 0.03), float2(0.105, 0.43)) - 0.028;
    float flag = segmentSd(p, float2(0.105, 0.43), float2(0.3, 0.27)) - 0.036;
    return min(head, min(stem, flag));
}

// A "Z" for sleeping.
static float zedSd(float2 p, float a) {
    return min(segmentSd(p, float2(-a, a), float2(a, a)),
               min(segmentSd(p, float2(a, a), float2(-a, -a)),
                   segmentSd(p, float2(-a, -a), float2(a, -a))));
}

// ---- painter -------------------------------------------------------------------

static float coverage(float d, thread float &px) {
    return clamp(0.5 - d / px, 0.0, 1.0);
}

// Lay one shape down: its ink outline, then its fill; keep the silhouette.
static void paint(float d, float3 fill, float w, thread float3 &acc,
                  thread float &px, thread float &sil) {
    acc = mix(acc, kInk, coverage(d - w, px));
    acc = mix(acc, fill, coverage(d, px));
    sil = min(sil, d - w);
}

// ---- the character -------------------------------------------------------------

// The dance move for one segment.
static Groove groove(int id, float c) {
    float n = 0.5 + 0.5 * cos(6.2831855 * c);
    float nod = n * n;
    float l = cos(3.1415927 * c);
    float sw = l * (1.5 - 0.5 * l * l);
    float up = abs(sin(3.1415927 * c));
    switch (id) {
        case 1: return Groove{0.45 + 0.5 * nod, 0.45 + 0.5 * nod, 0.04 * sw, nod, 0.0, 0.0};
        case 2: return Groove{-0.4 + 0.55 * up, -0.4 + 0.55 * up, 0.06 * sw, 0.4 * nod, 0.16 * up, 0.0};
        case 3: return Groove{-0.75 + 0.3 * sw, -0.75 - 0.3 * sw, 0.06 * sw, 0.6 * nod, 0.0, 0.11 * sw};
        case 4: return Groove{mix(-0.8, 0.95, 0.5 + 0.5 * sw), mix(-0.8, 0.95, 0.5 - 0.5 * sw),
                              0.08 * sw, nod, 0.0, 0.0};
        default: return Groove{0.45 + 0.3 * sin(6.2831855 * c), -0.7, 0.13 * sw, nod, 0.0, 0.0};
    }
}

static int grooveAt(float seg, constant ChromaFrame &f) {
    float h = hash21(float2(seg, 5.0 + 17.0 * f.trackSeed));
    return int(clamp(fmod(seg * 2.0 + floor(h * 2.0), 5.0), -2147483600.0, 2147483500.0));
}

static void headphones(float2 g, float sc, float thump, KittyParams params,
                       thread float3 &acc, thread float &px, thread float &sil) {
    float band = max(abs(ellipseSd(g - float2(0.0, 0.08), float2(1.07, 0.9))) - 0.05, 0.3 - g.y) * sc;
    paint(band, params.phones, 0.045, acc, px, sil);
    float2 cup = float2(abs(g.x) - 1.04, g.y - 0.2);
    paint(boxSd(cup, float2(0.14, 0.27) * thump, 0.13) * sc, params.phones, 0.045, acc, px, sil);
    acc = mix(acc, mix(params.phones, kPaper, 0.6),
              coverage(ellipseSd(cup - float2(0.02, 0.0), float2(0.055, 0.15)) * sc, px));
}

static void armOf(float2 b, float a, float3 fill, float wide, thread float3 &acc,
                  thread float &px, thread float &sil) {
    float up = a - 0.75 * max(a - 0.55, 0.0);
    float2 q = rot((b - kShoulder) - 0.3 * float2(cos(up), sin(up)), up);
    paint(ellipseSd(q, float2(0.3, wide)), fill, 0.045, acc, px, sil);
}

static float torsoOf(float2 b) {
    float flare = 1.0 + 0.47 * clamp((-0.62 - b.y) / 0.74, 0.0, 1.0);
    float body = boxSd(float2(b.x / flare, b.y + 0.99), float2(0.45, 0.37), 0.13);
    float neck = ellipseSd(b - float2(0.0, -1.44), float2(0.04, 0.15));
    return max(body, -neck);
}

static void feet(float2 b, Pose p, float3 fill, thread float3 &acc,
                 thread float &px, thread float &sil) {
    float2 l = rot(b - float2(-0.31, -1.53 + 0.07 * p.foot2), -0.3 * p.foot2);
    paint(ellipseSd(l, float2(0.31, 0.165)), fill, 0.045, acc, px, sil);
    float2 r = rot(b - float2(0.31, -1.53 + 0.07 * p.foot), 0.3 * p.foot);
    paint(ellipseSd(r, float2(0.31, 0.165)), fill, 0.045, acc, px, sil);
}

static void classicLook(float2 b, Pose p, KittyParams params, thread float3 &acc,
                        thread float &px, thread float &sil) {
    armOf(b, p.armR, kPaper, 0.155, acc, px, sil);
    armOf(float2(-b.x, b.y), p.armL, kPaper, 0.155, acc, px, sil);
    feet(b, p, kPaper, acc, px, sil);
    float body = torsoOf(b);
    paint(body, params.outfit, 0.045, acc, px, sil);
    float belly = ellipseSd(b - float2(0.0, -0.7), float2(0.23, 0.17));
    acc = mix(acc, kInk, coverage(belly - 0.045, px) * coverage(body, px));
    acc = mix(acc, kPaper, coverage(belly, px) * coverage(body, px));
}

// One petal of a six-petal flower.
static float2 petal(float2 q) {
    float a = atan2(q.x, q.y + 0.00001);
    float fold = a - 1.2566371 * rint(a / 1.2566371);
    return length(q) * float2(cos(fold), sin(fold));
}

// A grid of little blossoms over a mask.
static void blossomPattern(float2 q, float3 deep, float mask, thread float3 &acc,
                           thread float &px) {
    if (mask <= 0.0) return;
    float row = floor(q.y / 0.25);
    float gx = q.x / 0.3 + 0.5 * row;
    float col = floor(gx);
    float n = fract(sin(col * 12.9898 + row * 78.233) * 43758.547);
    float2 c = float2((gx - col - 0.5) * 0.3, q.y - (row + 0.5) * 0.25);
    float size = 0.9 + 0.25 * n;
    float2 petalQ = petal(rot(c, 6.2832 * n)) / float2(size);
    bool white = fract((col + row) * 0.5) > 0.25;
    acc = mix(acc, white ? kPaper : deep,
              coverage((length(petalQ - float2(0.052, 0.0)) - 0.047) * size, px) * mask);
    acc = mix(acc, white ? deep : kNose, coverage(length(c) - 0.022 * size, px) * mask);
}

static void sleeveOf(float2 b, float a, float3 cloth, float3 deep, thread float3 &acc,
                     thread float &px, thread float &sil) {
    float up = a - 0.75 * max(a - 0.55, 0.0);
    float2 q = rot(b - kShoulder, up);
    paint(ellipseSd(q - float2(0.45, 0.03), float2(0.15, 0.125)), kPaper, 0.045, acc, px, sil);
    float d = trapezoidSd(float2(q.y + 0.05, q.x - 0.18), 0.1, 0.2, 0.17) - 0.05;
    paint(d, cloth, 0.045, acc, px, sil);
    blossomPattern(q + float2(0.03, 0.2), deep, coverage(d, px), acc, px);
}

static void sandalOf(float2 f, float3 deep, thread float3 &acc, thread float &px,
                     thread float &sil) {
    paint(boxSd(f - float2(0.0, -0.12), float2(0.32, 0.05), 0.04), deep, 0.045, acc, px, sil);
    float sole = ellipseSd(f - float2(0.0, 0.03), float2(0.31, 0.165));
    paint(sole, kPaper, 0.045, acc, px, sil);
    float strap = min(segmentSd(f, float2(0.0, -0.07), float2(-0.13, 0.12)),
                      segmentSd(f, float2(0.0, -0.07), float2(0.13, 0.12))) - 0.024;
    acc = mix(acc, deep, coverage(strap, px) * coverage(sole, px));
}

static void kimonoLook(float2 b, Pose p, KittyParams params, thread float3 &acc,
                       thread float &px, thread float &sil) {
    float3 deep = params.outfit;
    float3 cloth = mix(deep, kPaper, 0.66);
    sleeveOf(b, p.armR, cloth, deep, acc, px, sil);
    sleeveOf(float2(-b.x, b.y), p.armL, cloth, deep, acc, px, sil);
    sandalOf(rot(b - float2(-0.31, -1.53 + 0.07 * p.foot2), -0.3 * p.foot2), deep, acc, px, sil);
    sandalOf(rot(b - float2(0.31, -1.53 + 0.07 * p.foot), 0.3 * p.foot), deep, acc, px, sil);
    float body = trapezoidSd(float2(b.x, b.y + 1.01), 0.56, 0.36, 0.33) - 0.09;
    paint(body, cloth, 0.045, acc, px, sil);
    float under = coverage(body, px);
    if (under <= 0.0) return;
    blossomPattern(b + float2(0.02, 0.01), deep, under, acc, px);

    // The crossed collar, the obi and its cord.
    float seam = segmentSd(b, float2(-0.09, -1.15), float2(-0.15, -1.6));
    acc = mix(acc, kInk, coverage(seam - 0.016, px) * under);
    float vee = triangleSd(b, float2(-0.34, -0.6), float2(0.34, -0.6), float2(0.0, -0.95));
    acc = mix(acc, kPaper, coverage(vee, px) * under);
    float left = segmentSd(b, float2(-0.34, -0.6), float2(0.05, -1.0)) - 0.045;
    acc = mix(acc, kInk, coverage(left - 0.028, px) * under);
    acc = mix(acc, deep, coverage(left, px) * under);
    float right = segmentSd(b, float2(0.34, -0.6), float2(-0.12, -1.07)) - 0.045;
    acc = mix(acc, kInk, coverage(right - 0.028, px) * under);
    acc = mix(acc, deep, coverage(right, px) * under);

    float obi = abs(b.y + 1.1) - 0.095;
    acc = mix(acc, kInk, coverage(obi - 0.028, px) * under);
    acc = mix(acc, deep, coverage(obi, px) * under);

    float2 knot = b - float2(0.0, -1.1);
    float cord = min(abs(knot.y) - 0.02,
                     min(segmentSd(knot, float2(0.0), float2(-0.06, -0.12)),
                         segmentSd(knot, float2(0.0), float2(0.06, -0.12))) - 0.02);
    acc = mix(acc, kInk, coverage(cord - 0.018, px) * under);
    acc = mix(acc, kNose, coverage(cord, px) * under);
    float tie = length(knot) - 0.05;
    acc = mix(acc, kInk, coverage(tie - 0.022, px) * under);
    acc = mix(acc, kNose, coverage(tie, px) * under);
}

static void bow(float2 h, Pose p, float3 tint, thread float3 &acc, thread float &px,
                thread float &sil) {
    float2 q = rot(h - float2(0.6, 0.66), -0.38 + p.bow);
    paint(loopsSd(q), tint, 0.045, acc, px, sil);
    float crease = ellipseSd(float2(abs(q.x) - 0.27, q.y), float2(0.11, 0.075));
    acc = mix(acc, kInk, coverage(abs(crease) - 0.017, px));
    paint(knotSd(q), tint, 0.045, acc, px, sil);
}

static void hairBloom(float2 h, Pose p, float3 tint, thread float3 &acc,
                      thread float &px, thread float &sil) {
    float2 q = rot(h - float2(0.62, 0.68), -0.38 + p.bow);
    float2 pe = petal(q);
    float notch = (abs(pe.y) - (pe.x - 0.365) * 0.6) * 0.86;
    float bloom = min(max(ellipseSd(pe - float2(0.25, 0.0), float2(0.19, 0.165)), -notch),
                      length(q) - 0.13);
    paint(bloom, tint, 0.045, acc, px, sil);
    float under = coverage(bloom, px);
    acc = mix(acc, kInk, coverage((0.588 * pe.x - 0.809 * abs(pe.y)) - 0.013, px) * under);
    float stamen = min(segmentSd(pe, float2(0.1, 0.0), float2(0.22, 0.0)) - 0.013,
                       length(pe - float2(0.24, 0.0)) - 0.027);
    acc = mix(acc, kPaper, coverage(stamen, px) * under);
    paint(length(q) - 0.085, kNose, 0.028, acc, px, sil);
}

static int outfitKind(KittyParams params) {
    return params.kimono > 0.5 ? 1 : 0;
}

static void kittyBody(float2 k0, Pose p, float3 bowColour, float thump,
                      constant ChromaFrame &f, KittyParams params,
                      thread float3 &acc, thread float &px, thread float &sil) {
    float2 feetP = float2(0.0, -1.7);
    float across = (p.flip >= 0.0 ? 1.0 : -1.0) * max(abs(p.flip), 0.07);
    float2 middle = float2(0.0, -0.5);
    float2 kr = rot((k0 - p.shift) - middle, p.roll) + middle;
    float2 k = rot(float2(kr.x / across, kr.y - p.hop) - feetP, p.lean) + feetP;
    float2 b = float2(k.x, (k.y + 1.7) / p.squash - 1.7);

    int kind = outfitKind(params);
    if (kind == 1) kimonoLook(b, p, params, acc, px, sil);
    else classicLook(b, p, params, acc, px, sil);

    float sc = mix(1.0, 0.62, p.down);
    if (p.down > 0.5) {
        headphones((k - float2(0.0, -0.92 * p.down)) / float2(sc), sc, thump, params, acc, px, sil);
    }

    float2 neck = float2(0.0, -0.7);
    float2 h = rot((k - neck) - float2(0.0, -0.075 * p.nod), p.tilt) + neck;

    // Head and ears.
    float ear = triangleSd(float2(abs(h.x), h.y), float2(0.93, 0.22),
                           float2(0.72, 0.84), float2(0.26, 0.66)) - 0.07;
    float head = smoothMin(ellipseSd(h, float2(1.0, 0.74)), ear, 0.06);
    paint(head, kPaper, 0.045, acc, px, sil);

    float cheek = ellipseSd(float2(abs(h.x) - 0.68, h.y + 0.2), float2(0.17, 0.1));
    acc = mix(acc, kBlush, (0.75 * p.blush) * (1.0 - smoothstep(-0.07, 0.03, cheek)));

    // Eyes: open, blinking, happy arcs, winks, shut, dizzy.
    float since = fract(f.time / 3.9 + f.trackSeed);
    float blink = 1.0 - smoothstep(0.01, 0.028, abs(since - 0.5));
    float2 e = float2(abs(h.x) - 0.48, h.y + 0.02);
    float2 eo = e - float2(p.look.x * sign(h.x), p.look.y);
    float open = ellipseSd(eo, float2(0.068, 0.092 * mix(1.0, 0.12, blink)));
    float arc = max(abs(length(e + float2(0.0, 0.035)) - 0.088) - 0.024, -(e.y + 0.035) - 0.012);
    float lid = max(abs(length(e - float2(0.0, 0.05)) - 0.088) - 0.022, (e.y - 0.05) + 0.012);
    float squeeze = min(segmentSd(e, float2(0.08, 0.075), float2(-0.06, 0.0)),
                        segmentSd(e, float2(0.08, -0.075), float2(-0.06, 0.0))) - 0.022;
    float scopeSide = p.aim.x >= 0.0 ? 1.0 : -1.0;
    float eye = mix(coverage(open, px), coverage(arc, px),
                    max(max(p.happy, p.wink * step(0.0, h.x)),
                        p.scope * step(0.0, -h.x * scopeSide)));
    eye = mix(eye, coverage(lid, px), p.shut);
    eye = mix(eye, coverage(squeeze, px), p.dizzy);
    acc = mix(acc, kInk, eye);

    paint(ellipseSd(h - float2(0.0, -0.15), float2(0.09, 0.062)), kNose, 0.028, acc, px, sil);

    float2 w = float2(abs(h.x), h.y);
    float whiskers = min(segmentSd(w, float2(0.8, -0.03), float2(1.24, 0.0)),
                         min(segmentSd(w, float2(0.8, -0.18), float2(1.25, -0.23)),
                             segmentSd(w, float2(0.77, -0.33), float2(1.2, -0.45)))) - 0.02;
    acc = mix(acc, kInk, coverage(whiskers, px));
    sil = min(sil, whiskers);

    if (p.binos > 0.01) {
        float big = p.binos;
        float2 lens = float2(abs(h.x) - 0.4, h.y + 0.05) / float2(big);
        paint(min(ellipseSd(lens, float2(0.31, 0.28)),
                  boxSd(float2(h.x, h.y + 0.05) / float2(big), float2(0.2, 0.1), 0.04)) * big,
              kPlum, 0.045, acc, px, sil);
        acc = mix(acc, kLens, coverage(ellipseSd(lens, float2(0.22, 0.2)) * big, px));
        float2 one = float2(h.x - 0.4 * sign(h.x), h.y + 0.05) / float2(big);
        acc = mix(acc, kPaper, coverage((length(one - 0.09 * p.aim) - 0.065) * big, px));
    }

    if (p.down <= 0.5) {
        headphones((h - float2(0.0, -0.92 * p.down)) / float2(sc), sc, thump, params, acc, px, sil);
    }
    if (kind == 1) hairBloom(h, p, bowColour, acc, px, sil);
    else bow(h, p, bowColour, acc, px, sil);

    if (p.scope > 0.01) {
        float out = p.scope;
        float2 q = rot(h - float2(0.48 * scopeSide, -0.06), atan2(p.aim.y, p.aim.x));
        paint(boxSd(q - float2(1.0 * out, 0.0), float2(0.2 * out + 0.02, 0.17), 0.03), kNose, 0.045, acc, px, sil);
        paint(boxSd(q - float2(0.62 * out, 0.0), float2(0.2 * out + 0.02, 0.135), 0.03), kNose, 0.045, acc, px, sil);
        paint(boxSd(q - float2(0.24 * out, 0.0), float2(0.24 * out + 0.02, 0.1), 0.03), kNose, 0.045, acc, px, sil);
        acc = mix(acc, kLens, coverage(ellipseSd(q - float2(1.18 * out, 0.0), float2(0.035, 0.13)), px));
    }
}

// ---- where she stands ----------------------------------------------------------

// The glass top under x, from the islands that are actually there.
static float glassTopRaw(float x, constant ChromaFrame &f) {
    float g = -1.0;
    for (int i = 0; i < 6; i++) {
        int island = barIsland(i, f);
        int id = (i < 0) ? 0 : island;
        if (id < 0) break;
        if (f.elementStates.v[id].x < 0.5) continue;
        float4 r = barRect(id, f);
        if (r.z <= 0.0) continue;
        float rad = min(barRadius(id, f), 0.5 * min(r.z, r.w));
        float into = min(x - r.x, (r.x + r.z) - x);
        if (into < 0.0) continue;
        float end = max(rad - into, 0.0);
        g = max(g, (r.y + r.w) - rad + sqrt(max(rad * rad - end * end, 0.0)));
    }
    return g;
}

// The nearest island's top, or a smooth interpolation between two of them.
static float glassTop(float x, constant ChromaFrame &f) {
    float l = -1.0, r = -1.0, dl = 0.0, dr = 0.0;
    float direct = glassTopRaw(x, f);
    if (direct >= 0.0) return direct;
    for (int s = 1; s <= 12; s++) {
        float o = float(s) * 3.0;
        if (l < 0.0) { float v = glassTopRaw(x - o, f); if (v >= 0.0) { l = v; dl = o; } }
        if (r < 0.0) { float v = glassTopRaw(x + o, f); if (v >= 0.0) { r = v; dr = o; } }
    }
    if (l < 0.0) return r;
    if (r < 0.0) return l;
    float t = dl / (dl + dr);
    return mix(l, r, t) + 14.0 * sin(3.1415927 * t);
}

static float centreOf(int id, constant ChromaFrame &f) {
    float4 r = barRect(id, f);
    return r.x + 0.5 * r.z;
}

// Where she sits when nobody is running her anywhere.
static float homeX(constant ChromaFrame &f) {
    float4 capsule = barRect(1, f);
    if (capsule.z > 0.0) return centreOf(1, f) + 6.0;
    float4 other = barRect(28, f);
    if (other.z > 0.0) return centreOf(28, f);
    return 0.5 * f.barCanvas.x;
}

// The nearest point of glass to x.
static float nearestGlass(float x, constant ChromaFrame &f) {
    if (glassTopRaw(x, f) >= 0.0) return x;
    for (int s = 1; s <= 40; s++) {
        float o = float(s) * 4.0 + 10.0;
        if (glassTopRaw(x - o, f) >= 0.0) return x - o;
        if (glassTopRaw(x + o, f) >= 0.0) return x + o;
    }
    return x;
}

// ---- state ---------------------------------------------------------------------

static float4 stepState(uint slot, float4 old, constant ChromaFrame &f,
                        texture2d<float> state, KittyParams params) {
    float dt = clamp(f.deltaTime, 0.0, 0.1);
    if (slot == 0u) {
        float rate = f.bpm > 1.0 ? f.bpm / 60.0 : 1.9;
        float c = old.x + dt * rate * f.playing;
        float e = f.beatPhase - fract(c);
        e -= floor(e + 0.5);
        c += e * f.beatConfidence * min(dt * 6.0, 1.0) * f.playing;
        if (c > 4096.0) c -= 4096.0;
        bool poked = (f.time - stateAt(5u, state).x) < 3.0;
        float quiet = (f.playing < 0.5 && !poked) ? (old.y + dt) : 0.0;
        float asleep = old.z + (step(params.sleepy, quiet) - old.z) * (1.0 - exp(-dt * 2.5));
        return float4(c, quiet, asleep, 0.0);
    }
    if (slot == 1u) {
        float vibe = old.x + (f.playing - old.x) * (1.0 - exp(-dt * 5.0));
        float goal = step(0.5, fract(stateAt(0u, state).x / 16.0)) * f.playing;
        return float4(vibe, old.y + (goal - old.y) * (1.0 - exp(-dt * 10.0)), 0.0, 0.0);
    }
    if (slot == 3u) {
        if (f.barTab.w > old.x + 0.5 && f.barTab.y >= 0.0) {
            int tab = barTab(int(f.barTab.y), f);
            if (tab >= 0) return float4(f.barTab.w, centreOf(tab, f), f.time, 1.0);
        }
        return float4(max(old.x, f.barTab.w), old.yzw);
    }
    if (slot == 2u) {
        float4 tab = stateAt(3u, state);
        bool away = tab.w > 0.5 && (f.time - tab.z) < 7.0 && stateAt(0u, state).z < 0.5;
        float target = nearestGlass(away ? tab.y : homeX(f), f);
        if (old.w < 0.5) return float4(target, 1.0, 0.0, 1.0);
        float d = target - old.x;
        float stepX = clamp(d, -150.0 * dt, 150.0 * dt);
        float x = old.x + (abs(d) < 3.0 ? d * min(dt * 8.0, 1.0) : stepX);
        float running = abs(d) > 3.0 ? 1.0 : 0.0;
        float dir = abs(d) > 3.0 ? sign(d) : old.y;
        return float4(x, dir, old.z + (running - old.z) * (1.0 - exp(-dt * 10.0)), 1.0);
    }
    if (slot == 4u) {
        float4 at = stateAt(2u, state);
        return float4(at.w > 0.5 ? glassTop(at.x, f) : -1.0, 0.0, 0.0, 0.0);
    }
    if (slot == 5u) {
        float4 at = stateAt(2u, state);
        float2 feetAt = float2(at.x, stateAt(4u, state).x);
        float2 touch = barPoint(f.tap.xy, f) - feetAt;
        bool onHer = abs(touch.x) < 24.0 && touch.y > -6.0 && touch.y < 54.0;
        if (f.newTaps > 0.0 && onHer && at.w > 0.5) return float4(f.time, 0.0, 0.0, 0.0);
        return old;
    }
    return old;
}

// ---- pose ----------------------------------------------------------------------

static Pose poseOf(float clock, float vibe, float amp, float run, float dir,
                   constant ChromaFrame &f, texture2d<float> state) {
    Pose p = Pose{};
    float idle = 1.0 - vibe;
    float asleep = stateAt(0u, state).z;
    float awake = 1.0 - asleep;
    float seg = floor(clock / 8.0);
    float into = clock - seg * 8.0;
    Groove a = groove(grooveAt(seg - 1.0, f), clock);
    Groove b = groove(grooveAt(seg, f), clock);
    float t = smoothstep(0.0, 1.0, into);
    float lift = vibe * vibe * (3.0 - 2.0 * vibe);
    p.armR = mix(-0.7, mix(a.ar, b.ar, t), lift);
    p.armL = mix(-0.7, mix(a.al, b.al, t), lift);
    p.tilt = mix(a.tilt, b.tilt, t) * amp;
    p.nod = mix(a.nod, b.nod, t) * amp;
    p.hop = mix(a.hop, b.hop, t) * amp;
    p.lean = mix(a.lean, b.lean, t) * amp;
    p.flip = 1.0;
    if (hash21(float2(seg, 2.0)) < 0.3 && into < 1.0 && vibe > 0.5) {
        p.flip = cos(6.2831855 * t);
    }
    p.happy = stateAt(1u, state).y;
    float breath = sin(f.time * mix(1.7, 1.0, asleep)) * idle;
    p.squash = (1.0 - 0.05 * p.nod) + 0.012 * breath * (1.0 + asleep);
    p.nod -= 0.16 * breath;

    float turnT = f.time / 5.0;
    float u = clamp(fract(turnT) * 5.0 / 2.6, 0.0, 1.0);
    float s = sin(3.1415927 * u);
    float env = s * s * idle * awake;
    if (hash21(float2(floor(turnT), 9.0)) < 0.5) p.foot = max(sin(u * 6.2831855 * 3.0), 0.0) * env;
    else p.tilt += 0.17 * env;

    p.shut = asleep;
    p.tilt += 0.14 * asleep;
    p.nod += 0.6 * asleep;

    float since = f.time - stateAt(5u, state).x;
    float hop = (since >= 0.0 && since < 0.55)
        ? sin(3.1415927 * clamp(since / 0.55, 0.0, 1.0)) : 0.0;
    p.hop += 0.5 * hop;
    p.happy = max(p.happy, step(0.0, since) * (1.0 - smoothstep(0.55, 1.15, since)));
    p.armR = mix(p.armR, 1.0, hop);
    p.armL = mix(p.armL, 1.0, hop);
    p.blush = max(p.blush, hop);

    float pace = sin(f.time * 20.0);
    p.flip = mix(p.flip, dir, run);
    p.tilt *= 1.0 - run;
    p.nod *= 1.0 - run;
    p.hop *= 1.0 - run;
    p.lean = mix(p.lean, -dir * 0.13, run);
    p.hop += 0.1 * abs(pace) * run;
    p.foot = mix(p.foot, 1.5 * max(pace, 0.0), run);
    p.foot2 = mix(p.foot2, 1.5 * max(-pace, 0.0), run);
    p.armR = mix(p.armR, -0.3 + 0.7 * pace, run);
    p.armL = mix(p.armL, -0.3 - 0.7 * pace, run);
    p.happy = max(p.happy, run);
    p.shut *= 1.0 - run;
    return p;
}

// ---- layers --------------------------------------------------------------------

static float4 composite(float4 c, float3 fill, float a) {
    return c * (1.0 - a) + float4(fill * a, a);
}

static float4 frontLayer(float2 uv, constant ChromaFrame &f, texture2d<float> state,
                         KittyParams params, thread float3 &acc, thread float &px,
                         thread float &sil) {
    float4 col = float4(0.0);
    float4 spot = stateAt(2u, state);
    float g = stateAt(4u, state).x;
    if (spot.w < 0.5 || g < 0.0) return float4(0.0);
    float shown = (1.0 - smoothstep(0.05, 0.5, f.barHandOff)) * f.barShown;
    if (shown <= 0.0) return float4(0.0);

    float2 feetAt = float2(spot.x, g);
    float2 k = (barPoint(uv, f) - feetAt) / float2(18.5) - float2(0.0, 1.7);
    if (abs(k.x) > 2.9 || k.y < -2.1 || k.y > 3.2) return float4(0.0);

    float clock = stateAt(0u, state).x;
    float asleep = stateAt(0u, state).z;
    float vibe = stateAt(1u, state).x;
    float run = spot.z;
    float amp = vibe * (0.55 + 0.45 * smoothstep(0.1, 0.7, f.energy)) * (1.0 - run);
    Pose p = poseOf(clock, vibe, amp, run, spot.y, f, state);

    px = barPixel(f) / 18.5;
    float shadow = length(float2(k.x / 1.1, (k.y + 1.7 + 0.05) / 0.16));
    col = composite(col, float3(0.0), 0.35 * (1.0 - smoothstep(0.6, 1.0, shadow)));

    acc = kPaper;
    sil = 1000.0;
    kittyBody(k, p, params.outfit, 1.0 + 0.06 * f.bass * vibe, f, params, acc, px, sil);

    col = composite(col, float3(0.0), 0.3 * (1.0 - smoothstep(0.0, 0.18, sil - 0.07)));
    col = composite(col, acc, coverage(sil - 0.07, px));

    // Notes drifting up while she hears the song.
    float heard = vibe * (1.0 - run);
    if (heard > 0.01 && k.y > 0.2) {
        for (int i = 0; i < 2; i++) {
            float n = float(i);
            float t = fract(clock * 0.25 + n * 0.5);
            float side = i == 1 ? 1.0 : -1.0;
            float2 pos = float2(side * (1.2 + 0.25 * t) + 0.14 * sin(t * 7.0 + n * 2.1),
                                0.6 + 1.4 * t);
            float big = 0.75 + 0.35 * t;
            float d = noteSd(rot(k - pos, 0.25 * sin(t * 6.0 + n)) / float2(big)) * big;
            float a = heard * smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.7, 1.0, t));
            col = composite(col, kInk, a * coverage(d - 0.05, px));
            col = composite(col, kPaper, a * coverage(d, px));
        }
    }
    // Z's while she sleeps.
    if (asleep > 0.01 && k.y > 0.4) {
        for (int i = 0; i < 3; i++) {
            float t = fract(f.time * 0.3 + float(i) / 3.0);
            float2 pos = float2(-(0.75 + 0.7 * t) + 0.1 * sin(t * 6.0), 0.95 + 1.3 * t);
            float d = zedSd(rot(k - pos, 0.2), 0.07 + 0.09 * t) - 0.03;
            float a = asleep * smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.7, 1.0, t));
            col = composite(col, kInk, a * coverage(d - 0.04, px));
            col = composite(col, kPaper, a * coverage(d, px));
        }
    }
    return col * shown;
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
    KittyParams params = readParams(frame);
    float3 acc = float3(0.0);
    float px = 0.0, sil = 0.0;
    float2 uv = position.xy / frame.resolution;
    uv.y = 1.0 - uv.y;
    float4 color = float4(0.0);
    if (frame.barLayer == 2) color = frontLayer(uv, frame, chromaStateTexture, params, acc, px, sil);
    bool4 bad = (as_type<uint4>(color) & uint4(0x7fffffffu)) > uint4(0x7f800000u);
    SpourFragmentOut out;
    out.color = select(clamp(color, float4(0.0), float4(1.0)), float4(0.0), bad);
    return out;
}

struct SpourStateOut { float4 color [[color(0)]]; };

fragment SpourStateOut chromaStateFragment(float4 position [[position]],
                                           constant ChromaFrame &frame [[buffer(0)]],
                                           texture2d<float> chromaStateTexture [[texture(6)]]) {
    KittyParams params = readParams(frame);
    uint slot = uint(clamp(position.x, 0.0, 4294967000.0));
    float4 old = chromaStateTexture.read(uint2(int(slot), 0), 0);
    float4 next = stepState(slot, old, frame, chromaStateTexture, params);
    bool4 bad = (as_type<uint4>(next) & uint4(0x7fffffffu)) >= uint4(0x7f800000u);
    SpourStateOut out;
    out.color = select(next, float4(0.0), bad);
    return out;
}
