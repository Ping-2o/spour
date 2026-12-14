// SpourCut - the lyrics one word at a time, big over the artwork, cut to the
// singing with colour blocks from the cover.
//
// Original Spour work: written from the effect's behaviour (each word is a
// "shot": laid out on a lyric sheet, scaled to fit, anchored to an edge, and
// slammed in or slid in on the beat; the previous word is cut away with a
// colour block; the artwork sits in a rounded card that opens to full screen;
// a subtitle strip at the bottom shows the line). The frame block is the port's
// ChromaFrame ABI, not the effect.
//
// Public-domain building block: the rounded-box SDF (Inigo Quilez, 4djSRW) and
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
    float3 ink;
    float shade;
    float motion;
    float subtitle;
};

// One word's stage placement.
struct Shot {
    int row;
    float first;
    float2 anchor;
    float2 cs;
    float s;
    float k;
    float2 mid;
    float2 span;
    float2 size;
    float2 dir;
    float2 key;
    float slide;
    float slam;
};

constant float3 kLuma = float3(0.2126, 0.7152, 0.0722);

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
    return SpourParams{ s.v[0].xyz, s.v[0].w, s.v[1].x, s.v[1].y };
}

// The classic Shadertoy hash21 (Inigo Quilez).
static float hash21(float2 q) {
    float2 p = fract(q * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

// Rounded-box SDF (Inigo Quilez, Shadertoy 4djSRW).
static float squareSd(float2 q, float rc) {
    float2 d = abs(q) - float2(1.0 - rc);
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - rc;
}

static float3 artwork(float2 uv, constant ChromaFrame &f, sampler samp,
                      texture2d<float> cover, texture2d<float> clip) {
    float2 size = float2(clip.get_width(), clip.get_height());
    float2 square = (uv - 0.5) * min(size.x, size.y) / size + 0.5;
    float4 c = cover.sample(samp, float2(uv.x, 1.0 - uv.y), level(0.0));
    float4 k = clip.sample(samp, float2(square.x, 1.0 - square.y), level(0.0));
    return mix(c, k, f.clipReady).xyz;
}

// One row of the lyrics glyph atlas, sampled at p.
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

// The word under x in a row, or -1 past the end.
static int lyricWordAt(int row, float x, constant ChromaFrame &f) {
    int r = clamp(row, 0, 3);
    int count = min(int(f.lyricLines.v[r].w), 24);
    int found = -1;
    for (int i = 0; i < count; i++) {
        if (x >= lyricWord(r, i, f).x) found = i;
    }
    if (count > 0 && x > lyricWord(r, count - 1, f).y + 0.25) found = -1;
    return found;
}

// ---- the shot language ---------------------------------------------------------

static float cutHash(float2 key, float n) {
    return hash21(key + float2(n * 0.1371, n * 0.7313));
}

static int rowWords(int r, constant ChromaFrame &f) {
    float4 line = f.lyricLines.v[r];
    if (line.w < 0.5) return line.z > 0.0 ? 1 : 0;
    return min(int(line.w), 24);
}

static float4 rowWord(int r, int i, constant ChromaFrame &f) {
    float4 line = f.lyricLines.v[r];
    if (line.w < 0.5) return float4(0.0, line.z, line.x, max(line.y, line.x));
    return lyricWord(r, i, f);
}

static float lineEnd(int r, int n, constant ChromaFrame &f) {
    float4 line = f.lyricLines.v[r];
    float end = max(line.y, line.x);
    if (n <= 0) return end;
    return max(line.x, min(end, rowWord(r, n - 1, f).w + 0.6));
}

// Lay one word on the sheet: its place, scale, direction and motion style.
static Shot layoutShot(int r, int i, float R, float floorY, float M,
                       constant ChromaFrame &f) {
    Shot o;
    float4 word = rowWord(r, i, f);
    float lineN = f.lyricIndex + float(r - 1);
    float2 key = float2(fract(lineN * 0.618034 + f.trackSeed * 7.31),
                        fract(float(i) * 0.414214 + lineN * 0.1234));
    o.row = r;
    o.first = i == 0 ? 1.0 : 0.0;
    o.key = key;
    o.span = word.xy;
    float ww = max(word.y - word.x, 0.05);

    bool turned = i > 0 && ww > 0.9 && ww < 6.0 && cutHash(key, 1.0) < 0.12 && M > 0.2;
    float angle = 0.0;
    if (turned) angle = 1.5707964;
    else if (cutHash(key, 2.0) < 0.4) angle = (cutHash(key, 3.0) - 0.5) * 0.14 * min(M, 1.0);
    o.cs = float2(cos(angle), sin(angle));

    float h4 = cutHash(key, 4.0);
    o.k = cutHash(key, 5.0) < 0.5 ? 0.86 + 0.3 * h4 : 1.0;
    o.mid = float2(0.5 * (word.x + word.y), 0.415);

    float2 ink = float2(ww * o.k, 0.61);
    float2 box = float2(ink.x * abs(o.cs.x) + ink.y * abs(o.cs.y),
                        ink.x * abs(o.cs.y) + ink.y * abs(o.cs.x));
    float top = 0.87 * R;
    float2 safe = float2(2.0 * top, top - floorY);
    float cap = R * mix(2.1, 1.45, abs(o.cs.y));
    o.s = min(min(safe.x / box.x, safe.y / box.y), cap);
    o.size = box * o.s;

    float2 room = 0.5 * (safe - o.size);
    float ax = floor(cutHash(key, 6.0) * 3.0) - 1.0;
    if (turned) ax = cutHash(key, 6.0) < 0.5 ? -1.0 : 1.0;
    float ay = floor(cutHash(key, 7.0) * 3.0) - 1.0;
    o.anchor = float2(ax * room.x, 0.5 * (top + floorY) + ay * room.y);

    float h8 = cutHash(key, 8.0);
    o.dir = h8 < 0.38 ? float2(0, 1) : h8 < 0.56 ? float2(0, -1)
          : h8 < 0.78 ? float2(1, 0) : float2(-1, 0);
    if (turned) o.dir = float2(0, 1);

    bool punch = cutHash(key, 9.0) < 0.25;
    o.slide = (punch ? 0.0 : 0.2) * M;
    o.slam = (punch ? 0.5 : 0.28) * M;
    return o;
}

// The word's glyph coverage in its own turned frame.
static float glyphs(Shot o, float2 d, float s, float texel, constant ChromaFrame &f,
                    sampler samp, texture2d<float> lyrics) {
    float2 local = float2(o.cs.x * d.x + o.cs.y * d.y, o.cs.x * d.y - o.cs.y * d.x);
    float2 q = o.mid + float2(local.x / (s * o.k), local.y / s);
    float c = lyric(q, o.row, f, samp, lyrics);
    float edge = clamp(0.5 * texel, 0.03, 0.5);
    float keep = smoothstep(o.span.x - 0.06, o.span.x - 0.02, q.x)
               * (1.0 - smoothstep(o.span.y + 0.02, o.span.y + 0.06, q.x));
    return smoothstep(0.5 - edge, 0.5 + edge, c) * keep;
}

// The word's ink, with its entrance spring and its exit push.
static float shotInk(Shot o, float2 p, float age, float out, float2 away, float R,
                     float M, float px, constant ChromaFrame &f, sampler samp,
                     texture2d<float> lyrics) {
    float a = max(age, 0.0);
    float scale = (1.0 + o.slam * exp(-a * 24.0) * cos(a * 34.0))
                + (0.025 * M) * (1.0 - exp(-a * 0.8));
    float2 shift = -o.dir * (o.slide * R * exp(-a * 26.0) * cos(a * 30.0));
    float alpha = smoothstep(0.0, 0.03, a);
    float u = 0.0;
    if (out >= 0.0) {
        u = clamp(out / (0.09 * clamp(M, 0.05, 1.0)), 0.0, 1.0);
        shift += (away * R) * (0.35 * u + (0.9 * u) * u);
        alpha *= (1.0 - u) * (1.0 - u);
    }
    if (alpha <= 0.001) return 0.0;
    float s = o.s * scale;
    float2 d = (p - o.anchor) - shift;
    d += (away * dot(d, away)) * ((1.0 / (1.0 + 2.2 * u)) - 1.0);
    float texel = (128.0 * px) / (s * min(o.k, 1.0));
    float cov = glyphs(o, d, s, texel, f, samp, lyrics);
    if (u > 0.0) cov = max(cov, 0.45 * glyphs(o, d + away * (0.16 * R * u), s, texel, f, samp, lyrics));
    return cov * alpha;
}

// The colour block that wipes a word away.
static float4 shotBlock(Shot o, float2 p, float age, float out, float2 away, float R,
                        float M, float px, constant ChromaFrame &f) {
    if (cutHash(o.key, 10.0) >= (o.first > 0.5 ? 0.8 : 0.2)) return float4(0.0);
    float h11 = cutHash(o.key, 11.0);
    float h12 = cutHash(o.key, 12.0);
    float3 colour = (h12 < 0.45 ? f.color0_.xyz
                    : h12 < 0.8 ? f.color1_.xyz : f.color2_.xyz * 1.6) * 0.94;
    float m = clamp(M, 0.05, 1.0);
    float a = max(age, 0.0) / m;
    float2 q = p / float2(R);
    float pq = px / R;

    bool small = o.size.x < 1.25 * R && abs(o.cs.y) < 0.5;
    int kind = h11 < 0.5 ? 1 : ((h11 < 0.75 && small) ? 3 : 2);
    if (o.first > 0.5) kind = h11 < 0.4 ? 0 : (h11 < 0.7 ? 2 : 1);

    float2 d = p - o.anchor;
    float mask = 1.0;
    if (kind == 1) {
        float across = o.cs.x * d.y - o.cs.y * d.x;
        mask = 1.0 - smoothstep(-px, px, abs(across) - 0.425 * o.s);
    } else if (kind == 2) {
        float ai = floor(cutHash(o.key, 13.0) * 4.0);
        float2 n = ai < 1.5 ? (ai < 0.5 ? float2(1, 0) : float2(0, 1))
                 : (ai < 2.5 ? float2(0.7071, 0.7071) : float2(0.7071, -0.7071));
        n *= cutHash(o.key, 14.0) < 0.5 ? -1.0 : 1.0;
        mask = smoothstep(-pq, pq, dot(q, n) - (cutHash(o.key, 15.0) - 0.5) * 0.5);
    } else if (kind == 3) {
        float pop = 1.0 - exp(-a * 28.0) * cos(a * 26.0);
        float rd = clamp(0.55 * max(o.size.x, o.size.y), 0.32 * R, 0.92 * R) * pop;
        mask = 1.0 - smoothstep(-px, px, length(d) - rd);
    }
    if (kind != 3) {
        float w = 1.0 - clamp(max(age, 0.0) / (0.085 * m), 0.0, 1.0);
        mask *= 1.0 - smoothstep(-pq, pq, dot(q, o.dir) - mix(-1.5, 1.5, 1.0 - w * w * w));
    }
    if (out >= 0.0) {
        float w = 1.0 - clamp(out / (0.085 * m), 0.0, 1.0);
        mask *= smoothstep(-pq, pq, dot(q, away) - mix(-1.5, 1.5, 1.0 - w * w * w));
    }
    return float4(colour, mask);
}

// Duotone grade of the artwork.
static float3 grade(float3 c, float shade, constant ChromaFrame &f) {
    float l = dot(c, kLuma);
    float3 low = f.color2_.xyz * 0.18;
    float3 high = mix(f.color0_.xyz, f.color1_.xyz, 0.3) * 0.6;
    float3 duo = mix(low, high, smoothstep(0.03, 0.85, l));
    return mix(c * 0.8, duo, shade) * mix(1.0, 0.75, shade);
}

static float contrastOf(float a, float b) {
    float x = pow(max(a, 0.0001), 2.2) + 0.05;
    float y = pow(max(b, 0.0001), 2.2) + 0.05;
    return max(x, y) / min(x, y);
}

// Pick ink that reads against what is under it.
static float3 pickInk(float3 want, float3 under, constant ChromaFrame &f) {
    float lu = dot(under, kLuma);
    float lw = dot(want, kLuma);
    float3 other = lw > 0.5 ? (f.color2_.xyz * 0.2 + float3(0.03)) : float3(1.0);
    float keep = max(smoothstep(2.9, 3.1, contrastOf(lw, lu)),
                     smoothstep(-0.4, 0.4,
                                contrastOf(lw, lu) - contrastOf(dot(other, kLuma), lu)));
    return mix(other, want, keep);
}

// ---- effect --------------------------------------------------------------------

static float4 cut(float2 uv, constant ChromaFrame &f, sampler samp,
                  texture2d<float> cover, texture2d<float> clip,
                  texture2d<float> lyrics) {
    SpourParams params = readParams(f);
    float2 p = focused(uv, f);
    float px = pixelSize(f);
    float R = max(f.focusRadius, 0.3);
    float pos = f.position;
    float M = params.motion;
    float ready = f.lyricsReady;
    float4 L1 = f.lyricLines.v[1];
    float4 L2 = f.lyricLines.v[2];

    int n0 = rowWords(0, f);
    int n1 = rowWords(1, f);
    bool lineOn = n1 > 0;
    float end1 = lineEnd(1, n1, f);
    float nextStart = L2.x > L1.x ? L2.x : 1000000.0;
    bool gapLong = (nextStart - end1) > 2.5;
    bool joined = n0 > 0 && (L1.x - lineEnd(0, n0, f)) <= 2.5;

    // The word being sung now, and the one just before it.
    int ownRow = -1, ownIndex = 0;
    int active = -1;
    for (int i = 0; i < 24; i++) {
        if (i >= n1) break;
        if (rowWord(1, i, f).z <= pos) active = i;
    }
    if (active >= 0) { ownRow = 1; ownIndex = active; }
    else if (lineOn && joined) { ownRow = 0; ownIndex = n0 - 1; }

    int prevRow = -1, prevIndex = 0;
    float cutAt = 0.0;
    if (ownRow == 1 && ownIndex > 0) {
        prevRow = 1; prevIndex = ownIndex - 1;
        cutAt = rowWord(1, ownIndex, f).z;
    } else if (ownRow == 1 && joined) {
        prevRow = 0; prevIndex = n0 - 1;
        cutAt = rowWord(1, 0, f).z;
    } else if (!lineOn && joined) {
        prevRow = 0; prevIndex = n0 - 1;
        cutAt = L1.x;
    }

    float away = 1.0;
    if (lineOn) away = gapLong ? smoothstep(end1 + 0.35, end1 + 0.35 + 0.6, pos) : 0.0;
    float back = (L2.z > 0.0 && L2.x > L1.x) ? smoothstep(L2.x - 0.6, L2.x - 0.05, pos) : 0.0;
    float k0 = clamp(ready * max(1.0 - away, back), 0.0, 1.0);
    float kk = k0 * k0 * (3.0 - 2.0 * k0);

    float2 res = f.resolution;
    float unit = 0.5 * min(res.x, res.y);
    float2 mid = ((float2(0.5) - f.focus) * res) / float2(unit);
    float fill = (0.5 * max(res.x, res.y) / unit) * 1.06;
    float2 centre = mid * kk;
    float side = mix(R, fill, kk);
    float sd = squareSd((p - centre) / float2(side), 0.035 * (1.0 - kk)) * side;
    float inside = 1.0 - smoothstep(-px, px, sd);

    float2 drift = (float2(sin(pos * 0.043), cos(pos * 0.031)) * 0.022) * kk;
    float2 artUV = (inside > 0.5 ? ((p - centre) / float2(2.0 * side) + 0.5)
                                : ((p - mid) / float2(2.0 * fill) + 0.5)) + drift;
    float b = inside > 0.5 ? 0.004 + 0.01 * kk : 0.02;
    float3 a0 = artwork(artUV, f, samp, cover, clip);
    float3 soft = 0.25 * (artwork(artUV + float2(b, 0.4 * b), f, samp, cover, clip)
                       + artwork(artUV + float2(-0.4 * b, b), f, samp, cover, clip)
                       + artwork(artUV - float2(b, 0.4 * b), f, samp, cover, clip)
                       + artwork(artUV - float2(-0.4 * b, b), f, samp, cover, clip));
    float3 graded = grade(soft, params.shade, f);
    float3 ambient = soft * 0.36 + f.color2_.xyz * 0.12;
    float3 col = mix(mix(ambient, graded, kk), mix(a0, graded, kk), inside);
    col *= 1.0 - ((1.0 - kk) * (1.0 - inside) * 0.5 * exp(-max(sd, 0.0) / (0.09 * R)));
    col *= 1.0 - 0.3 * kk * smoothstep(0.55, 1.45, length((uv - 0.5) * 2.0));

    float floorY = params.subtitle > 0.5 ? -0.78 * R : -0.87 * R;
    float zoom = 1.0 + 0.035 * f.beat * clamp(M, 0.0, 1.0) * f.playing;
    float2 pz = p / float2(zoom);
    float gate = (1.0 - smoothstep(-px, px, squareSd(p / float2(R), 0.035) * R)) * ready;
    float m = clamp(M, 0.05, 1.0);
    float leave = 0.09 * m;

    float3 under = col;
    float ink = 0.0;
    Shot own;
    float2 ownDir = float2(0.0, 1.0);
    float ownAge = 0.0, ownOut = -1.0;
    if (ownRow >= 0) {
        own = layoutShot(ownRow, ownIndex, R, floorY, M, f);
        ownDir = own.dir;
        ownAge = pos - rowWord(ownRow, ownIndex, f).z;
        if (ownRow == 1 && ownIndex == n1 - 1 && gapLong) ownOut = pos - (end1 + 0.35);
    }
    if (prevRow >= 0) {
        float cutAge = pos - cutAt;
        if (cutAge >= 0.0 && cutAge < leave) {
            Shot prev = layoutShot(prevRow, prevIndex, R, floorY, M, f);
            float prevAge = pos - rowWord(prevRow, prevIndex, f).z;
            float4 block = shotBlock(prev, pz, prevAge, cutAge, ownDir, R, M, px, f);
            under = mix(under, block.xyz, block.w * gate);
            ink = shotInk(prev, pz, prevAge, cutAge, ownDir, R, M, px, f, samp, lyrics);
        }
    }
    if (ownRow >= 0 && ownOut < leave) {
        float4 block = shotBlock(own, pz, ownAge, ownOut, own.dir, R, M, px, f);
        under = mix(under, block.xyz, block.w * gate);
        ink = 1.0 - (1.0 - ink) * (1.0 - shotInk(own, pz, ownAge, ownOut, own.dir, R, M, px, f, samp, lyrics));
    }

    // The subtitle strip along the bottom.
    float sub = 0.0;
    if (params.subtitle > 0.5 && lineOn && L1.z > 0.0) {
        float hs = min(0.11 * R, (1.74 * R) / L1.z);
        float2 rp = (p - float2(-0.87 * R, -0.955 * R)) / float2(hs);
        if (rp.y > -0.05 && rp.y < 1.05 && rp.x > -0.05 && rp.x < L1.z + 0.05) {
            float g = (0.25 * px) / hs;
            float cov = 0.25 * (lyric(rp + float2(-g, -g), 1, f, samp, lyrics)
                             + lyric(rp + float2(g, -g), 1, f, samp, lyrics)
                             + lyric(rp + float2(-g, g), 1, f, samp, lyrics)
                             + lyric(rp + float2(g, g), 1, f, samp, lyrics));
            float lit = 0.0;
            int wi = lyricWordAt(1, rp.x, f);
            if (wi >= 0) {
                float4 word = lyricWord(1, wi, f);
                float edge = mix(word.x, word.y, lyricSung(1, wi, f));
                lit = 1.0 - smoothstep(edge - 0.03, edge + 0.03, rp.x);
            }
            sub = cov * mix(0.38, 1.0, lit) * (1.0 - away);
        }
    }

    float3 chosen = pickInk(params.ink, under, f);
    float3 colour = mix(under, chosen, clamp(ink, 0.0, 1.0) * gate);
    colour = mix(colour, chosen, sub * gate);
    float grain = hash21(floor(uv * res) * 0.0173
                       + fract(floor(pos * 24.0) * float2(0.618, 0.382)));
    colour += float3((grain - 0.5) * 0.028 * kk);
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
                                         texture2d<float> chromaClipTexture [[texture(1)]],
                                         texture2d<float> chromaLyricsTexture [[texture(5)]]) {
    constexpr sampler chromaSampler(address::clamp_to_edge, filter::linear,
                                   mip_filter::linear, coord::normalized);
    float2 uv = position.xy / frame.resolution;
    uv.y = 1.0 - uv.y;
    float3 colour = cut(uv, frame, chromaSampler, chromaCoverTexture,
                        chromaClipTexture, chromaLyricsTexture).rgb;
    bool3 bad = (as_type<uint3>(colour) & uint3(0x7fffffffu)) > uint3(0x7f800000u);
    SpourFragmentOut out;
    out.color = float4(select(clamp(colour, 0.0, 1.0), float3(0.0), bad), 1.0);
    return out;
}
