// SpourPoster - the lyrics set word by word as a type poster on a halftone
// print of the cover.
//
// Original Spour work: written from the effect's behaviour (the words of a line
// are broken into a few stacked rows, each row scaled to fit the sheet; every
// word's glyphs are cut from the lyric atlas, revealed with a drop-in and
// crossed by a sung-progress bar; the sheet fades between the previous and the
// current line, and the print underneath is the cover halftoned into the cover's
// own inks). The frame block is the port's ChromaFrame ABI, not the effect.
//
// Public-domain building blocks: the rounded-box SDF (Inigo Quilez, 4djSRW) and
// the fract-dot hash21.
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

// The four tunables the runtime hands this shader in paramSlots.
struct SpourParams {
    float halftone;
    float3 ink;
    float backdrop;
    float ghost;
};

// The laid-out sheet: up to four rows of words.
struct Sheet {
    int count;
    int4 w0_;
    int4 w1_;
    float4 k;
    float4 sx0_;
    float4 sx1_;
    float4 yb;
    float left;
    float height;
    float fs;
};

// ---- helpers -------------------------------------------------------------------

static float2 focused(float2 uv, constant ChromaFrame &f) {
    float2 res = f.resolution;
    return ((uv - f.focus) * res) / (0.5 * min(res.x, res.y));
}

static float pixelSize(constant ChromaFrame &f) {
    return 2.0 / min(f.resolution.x, f.resolution.y);
}

static SpourParams readParams(constant ChromaFrame &f) {
    QuadRow s = f.paramSlots;
    return SpourParams{ s.v[0].x, s.v[0].yzw, s.v[1].x, s.v[1].y };
}

// The classic Shadertoy hash21 (Inigo Quilez).
static float hash21(float2 q) {
    float2 p = fract(q * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

// Rounded-box SDF (Inigo Quilez, Shadertoy 4djSRW).
static float sheetBox(float2 q, float r) {
    float2 d = abs(q) - float2(1.0 - r);
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

static float easeOutQuart(float x) {
    float u = 1.0 - clamp(x, 0.0, 1.0);
    return 1.0 - u * u * u * u;
}

static float easeOutBack(float x) {
    float u = clamp(x, 0.0, 1.0) - 1.0;
    return 1.0 + 2.2 * u * u * u + 1.2 * u * u;
}

static float3 vivid(float3 c) {
    return c / float3(max(max(c.x, c.y), max(c.z, 0.2)));
}

static float sharpen(float c, float m) {
    return clamp((c - 0.5) * m + 0.5, 0.0, 1.0);
}

// A rotated halftone screen at a fixed pitch, its dot sized by tone.
static float halftoneDot(float2 q, float angle, float tone, float qpx) {
    float c = cos(angle), s = sin(angle);
    float2 r = float2(c * q.x + s * q.y, c * q.y - s * q.x) / float2(0.03);
    float2 cell = fract(r) - float2(0.5);
    float radius = sqrt(clamp(tone, 0.0, 1.2)) * 0.56;
    float aa = qpx / 0.03;
    return 1.0 - smoothstep(radius - aa, radius + aa, length(cell));
}

// The lyrics atlas: four rows of glyphs.
static float lyric(float2 p, int row, constant ChromaFrame &f, sampler samp,
                   texture2d<float> tex) {
    int r = clamp(row, 0, 3);
    float2 size = float2(tex.get_width(), tex.get_height());
    float height = size.y / 4.0;
    float top = float(r) * height;
    float y = clamp(top + (1.0 - p.y) * height, top + 0.5, top + height - 0.5);
    float coverage = tex.sample(samp, float2((p.x * height) / size.x, y / size.y),
                                level(0.0)).x;
    bool inside = p.x >= 0.0 && p.x <= f.lyricLines.v[r].z && p.y >= 0.0 && p.y <= 1.0;
    return inside ? coverage : 0.0;
}

// One word's record: x0, x1, start, end.
static float4 lyricWord(int row, int i, constant ChromaFrame &f) {
    return f.lyricWords.v[clamp(row, 0, 3) * 24 + clamp(i, 0, 23)];
}

static float lyricSung(int row, int i, constant ChromaFrame &f) {
    float4 w = lyricWord(row, i, f);
    return clamp((f.position - w.z) / max(w.w - w.z, 0.05), 0.0, 1.0);
}

// Break a line into stacked rows and scale each to the sheet.
static Sheet layoutSheet(int row, constant ChromaFrame &f) {
    Sheet P;
    P.fs = 1.0;
    float4 line = f.lyricLines.v[row];
    int n = min(int(line.w), 24);
    if (n < 1 || line.z <= 0.0) return P;

    float start = lyricWord(row, 0, f).x;
    float span = max(lyricWord(row, n - 1, f).y - start, 0.05);
    if (line.z > 15.9 && n > 1) {
        float ink = 0.0;
        for (int i = 0; i < n; i++) {
            float4 w = lyricWord(row, i, f);
            ink += w.y - w.x;
        }
        P.fs = clamp(((span - ink) / float(n - 1)) / 0.18, 0.6, 1.0);
    }

    float box = 0.55 * P.fs;
    float lines = clamp(rint(sqrt((1.64 * span) / P.fs)), 1.0, 4.0);
    float aim = span / lines;
    bool odd = ((int(f.lyricIndex) + row + 1) & 1) == 1;
    float4 pattern = odd ? float4(0.75, 1.3, 0.85, 1.1) : float4(1.3, 0.7, 1.15, 0.85);
    int breaks = lines < 1.5 ? 0 : min(int(lines), 3);

    float headX = start;
    float prevEnd = lyricWord(row, 0, f).y;
    int count = 0;
    int head = 0;
    int4 w0 = int4(0), w1 = int4(0);
    for (int i = 1; i < n; i++) {
        float4 w = lyricWord(row, i, f);
        float goal = aim * pattern[min(count, 3)];
        if (count < breaks && (w.y - headX) > goal * 1.15 && (prevEnd - headX) > goal * 0.45) {
            if (count < 4) { w0[count] = head; w1[count] = i - 1; }
            count++;
            head = i;
            headX = w.x;
        }
        prevEnd = w.y;
    }
    if (count < 4) w0[count] = head;
    if (count < 4) w1[count] = n - 1;
    count++;

    float kcap = 0.688 / box;
    float total = 0.0;
    for (int j = 0; j < 4; j++) {
        if (j >= count) continue;
        float a = lyricWord(row, w0[j], f).x;
        float b = lyricWord(row, w1[j], f).y;
        float k = min(1.72 / max(b - a, 0.05), kcap);
        P.sx0_[j] = a;
        P.sx1_[j] = b;
        P.k[j] = k;
        total += k * box;
    }
    float gaps = 0.05 * float(count - 1);
    float fit = min(1.0, (1.72 - gaps) / max(total, 0.001));
    P.height = total * fit + gaps;

    float y = 0.5 * P.height;
    float widest = 0.0;
    for (int j = 0; j < 4; j++) {
        if (j >= count) continue;
        float k = P.k[j] * fit;
        P.k[j] = k;
        P.yb[j] = y - k * 0.44 * P.fs;
        widest = max(widest, k * (P.sx1_[j] - P.sx0_[j]));
        y -= k * box + 0.05;
    }
    P.left = -0.5 * widest;
    P.w0_ = w0;
    P.w1_ = w1;
    P.count = count;
    return P;
}

// The words' ink, the sung-progress bar, and the glyph edge, in one pass.
static float3 posterInk(float2 q, int row, Sheet P, float4 lift, float sharp,
                        float qpx, constant ChromaFrame &f, sampler samp,
                        texture2d<float> lyrics) {
    float3 ink = float3(0.0);
    float floorY = 0.25 - 0.19 * P.fs;
    for (int j = 0; j < 4; j++) {
        if (j >= P.count) break;
        float k = P.k[j];
        float ry = ((q.y - P.yb[j]) - lift[j]) / k + 0.25;
        if (ry < floorY || ry > 0.25 + 0.72 * P.fs) continue;
        float rx = P.sx0_[j] + (q.x - P.left) / k;
        if (rx < P.sx0_[j] - 0.02 || rx > P.sx1_[j] + 0.02) continue;

        int wi = P.w0_[j];
        for (int i = wi + 1; i <= P.w1_[j]; i++) {
            if (rx >= lyricWord(row, i, f).x - 0.04) wi = i;
        }
        float4 word = lyricWord(row, wi, f);
        float m = max(1.0, k * sharp);
        float reveal = clamp((f.position - word.z) / 0.17, 0.0, 1.0);
        float solid = 0.0;
        if (reveal > 0.0) {
            float drop = (1.0 - easeOutBack(reveal)) * 0.9 * P.fs;
            solid = sharpen(lyric(float2(rx, ry + drop), row, f, samp, lyrics), m);
        }
        float base = sharpen(lyric(float2(rx, ry), row, f, samp, lyrics), m);

        float pr = qpx / k;
        float len = max(word.y - word.x, 0.001);
        float gone = smoothstep(0.0, 1.0, clamp((f.position - word.w) / 0.2, 0.0, 1.0));
        float xl = word.x + len * gone;
        float xr = word.x + len * lyricSung(row, wi, f);
        float bd = max(max(xl - rx, rx - xr), abs(ry - (0.25 - 0.085 * P.fs)) - 0.03 * P.fs);
        float bar = (f.position >= word.z && xr > xl)
                  ? 1.0 - smoothstep(-0.6 * pr, 0.6 * pr, bd) : 0.0;
        ink = max(ink, float3(solid, base, bar));
    }
    return ink;
}

// The halftoned print of the cover, in the cover's own inks.
static float3 printOf(float2 q, float qpx, float grain, constant ChromaFrame &f,
                      sampler samp, texture2d<float> cover, texture2d<float> clip,
                      SpourParams params) {
    float push = f.beat * f.playing;
    float3 art = mix(cover.sample(samp, float2((q.x / (1.0 + 0.014 * push)) * 0.5 + 0.5,
                                              1.0 - ((q.y / (1.0 + 0.014 * push)) * 0.5 + 0.5)),
                                    level(0.0)).xyz,
                     clip.sample(samp, float2((q.x / (1.0 + 0.014 * push)) * 0.5 + 0.5,
                                              1.0 - ((q.y / (1.0 + 0.014 * push)) * 0.5 + 0.5)),
                                 level(0.0)).xyz,
                     f.clipReady);
    float lum = dot(art, float3(0.299, 0.587, 0.114));
    float toneA = smoothstep(0.06, 0.95, lum) * (1.0 + 0.1 * push);
    float toneB = clamp(1.0 - abs(lum - 0.42) * 2.4, 0.0, 1.0) * 0.75;
    float3 inkA = vivid(f.color0_.xyz) * 0.5 * params.backdrop;
    float3 inkB = vivid(f.color1_.xyz) * 0.34 * params.backdrop;
    float3 paper = f.color2_.xyz * 0.22 + float3(0.018);
    float a = toneA, b = toneB;
    float noise = 0.035;
    if (params.halftone > 0.5) {
        a = halftoneDot(q, 0.26, toneA, qpx);
        b = halftoneDot(q + float2(0.0035, -0.0025), 1.31, toneB, qpx);
        noise = 0.015;
    }
    return (paper + inkA * a + inkB * b * (1.0 - 0.5 * a)) * (1.0 + noise * grain);
}

// ---- effect --------------------------------------------------------------------

static float4 poster(float2 uv, constant ChromaFrame &f, sampler samp,
                     texture2d<float> cover, texture2d<float> clip,
                     texture2d<float> lyrics) {
    SpourParams params = readParams(f);
    float2 p = focused(uv, f);
    float R = max(f.focusRadius, 0.2);
    float2 q = p / float2(R);
    float qpx = pixelSize(f) / R;

    float grain = hash21(floor(uv * f.resolution)) * 2.0 - 1.0;
    float drift = f.motion * 0.02;
    // two layers of smooth noise for the wall behind the sheet
    float2 np = p * 0.9 + float2(drift, -0.7 * drift) + float2(f.trackSeed * 17.0);
    float2 cell = floor(np), t = fract(np), s = t * t * (3.0 - 2.0 * t);
    float n1 = mix(mix(hash21(cell), hash21(cell + float2(1, 0)), s.x),
                   mix(hash21(cell + float2(0, 1)), hash21(cell + float2(1, 1)), s.x), s.y);
    float2 np2 = p * 0.6 - float2(0.5 * drift, drift) + float2(3.1);
    float2 cell2 = floor(np2), t2 = fract(np2), s2 = t2 * t2 * (3.0 - 2.0 * t2);
    float n2 = mix(mix(hash21(cell2), hash21(cell2 + float2(1, 0)), s2.x),
                   mix(hash21(cell2 + float2(0, 1)), hash21(cell2 + float2(1, 1)), s2.x), s2.y);

    float3 bg = mix(f.color2_.xyz * 0.5, f.color0_.xyz * 0.34, n1 * 0.8);
    bg = mix(bg, f.color1_.xyz * 0.3, n2 * n2 * 0.5);
    bg *= 1.0 - 0.3 * smoothstep(0.8, 2.4, length(p));
    float sheetSd = sheetBox(q + float2(0.0, 0.04), 0.05);
    bg *= 1.0 - 0.5 * (1.0 - smoothstep(0.0, 0.22, sheetSd));
    bg *= 1.0 + 0.02 * grain;

    float paperSd = sheetBox(q, 0.05);
    if (paperSd > 2.0 * qpx) return float4(bg, 1.0);

    float pos = f.position;
    float4 prv = f.lyricLines.v[0];
    float4 cur = f.lyricLines.v[1];
    float4 nxt = f.lyricLines.v[2];
    bool hasCur = cur.z > 0.0 && cur.w >= 1.0;
    float nextStart = nxt.z > 0.0 ? nxt.x : pos + 100.0;
    float arriving = 1.0 - smoothstep(nextStart - 0.45, nextStart, pos);
    float art = arriving;
    float posterFade = 0.0;
    if (hasCur) {
        float away = (nextStart - cur.y) > 2.0 ? smoothstep(cur.y + 0.25, cur.y + 0.85, pos) : 0.0;
        posterFade = 1.0 - away;
        art = away * arriving;
    }
    float lyr = f.lyricsReady;
    float artF = 1.0 - lyr * (1.0 - art);
    float typeA = lyr * posterFade;

    float3 sheet = float3(0.0);
    if (artF > 0.001) {
        sheet = mix(cover.sample(samp, float2(q.x * 0.5 + 0.5, 1.0 - (q.y * 0.5 + 0.5)),
                                 level(0.0)).xyz,
                    clip.sample(samp, float2(q.x * 0.5 + 0.5, 1.0 - (q.y * 0.5 + 0.5)),
                                level(0.0)).xyz,
                    f.clipReady);
    }
    if (artF < 0.999) sheet = mix(printOf(q, qpx, grain, f, samp, cover, clip, params), sheet, artF);

    if (typeA > 0.002 && paperSd < qpx) {
        float sharp = 1.2 / (qpx * 128.0);
        float age = pos - cur.x;
        bool fresh = age < 0.54;
        bool showOld = fresh && prv.z > 0.0 && prv.w >= 1.0 && (cur.x - prv.y) <= 2.0;
        Sheet now = layoutSheet(1, f);
        Sheet old;
        if (showOld) old = layoutSheet(0, f);
        float travel = 1.08 + 0.5 * max(now.height, old.height);
        float4 liftN = float4(0.0);
        if (fresh) {
            for (int j = 0; j < 4; j++) {
                liftN[j] = -travel * (1.0 - easeOutQuart((age - 0.035 * float(j)) / 0.42));
            }
        }
        float3 ink = posterInk(q, 1, now, liftN, sharp, qpx, f, samp, lyrics) * typeA;
        if (showOld) {
            float e = easeOutQuart(age / 0.42);
            ink = max(ink, posterInk(q, 0, old, float4(travel * e), sharp, qpx, f, samp, lyrics)
                           * lyr * (1.0 - 0.4 * e));
        }
        float3 bar = mix(vivid(f.color0_.xyz), float3(1.0), 0.12);
        sheet = mix(sheet, bar, ink.z);
        sheet = mix(sheet, params.ink, max(ink.y * params.ghost, ink.x));
    }

    float inSheet = 1.0 - smoothstep(-qpx, qpx, paperSd);
    return float4(mix(bg, sheet, inSheet), 1.0);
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
                                         texture2d<float> chromaClipTexture [[texture(1)]],
                                         texture2d<float> chromaLyricsTexture [[texture(5)]]) {
    constexpr sampler chromaSampler(address::clamp_to_edge, filter::linear,
                                   mip_filter::linear, coord::normalized);
    float2 uv = position.xy / frame.resolution;
    uv.y = 1.0 - uv.y;
    float3 colour = poster(uv, frame, chromaSampler, chromaCoverTexture,
                          chromaClipTexture, chromaLyricsTexture).rgb;
    bool3 bad = (as_type<uint3>(colour) & uint3(0x7fffffffu)) > uint3(0x7f800000u);
    SpourFragmentOut out;
    out.color = float4(select(clamp(colour, 0.0, 1.0), float3(0.0), bad), 1.0);
    return out;
}
