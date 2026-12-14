// SpourTotality - the cover as the Moon in a total eclipse: a corona,
// prominences and a diamond ring brighter than white on HDR screens.
//
// Original Spour work: written from the effect's behaviour (a dark disc of the
// artwork sits at the centre; the corona streams outward from angle-noise
// shaped by the bass and level; prominence loops lick the limb; a diamond ring
// swells with the beat; the whole sky is tone-mapped into the display's
// headroom). The frame block is the port's ChromaFrame ABI, not the effect. A
// tiny state texture carries one eased beat value between frames.
//
// Public-domain building block: the hash/value noise pair (Inigo Quilez's
// hash21 / value noise) and the smoothstep fbm built on it.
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

// The six tunables the runtime hands this shader in paramSlots.
struct SpourParams {
    float brightness;
    float diamond;
    float tint;
    float drift;
    float prominences;
    float stars;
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
    return SpourParams{ s.v[0].x, s.v[0].y, s.v[0].z, s.v[0].w, s.v[1].x, s.v[1].y };
}

static float4 stateAt(uint slot, texture2d<float> state) {
    return state.read(uint2(min(slot, 15u), 0), 0);
}

// Colour from display to linear light.
static float3 toLight(float3 c) {
    return pow(max(c, float3(0.000001)), float3(2.2));
}

// The classic Shadertoy hash21 (Inigo Quilez).
static float tHash(float2 q) {
    float2 p = fract(q * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static float tNoise(float2 p) {
    float2 cell = floor(p);
    float2 t = fract(p);
    float2 s = t * t * (3.0 - 2.0 * t);
    float a = tHash(cell);
    float b = tHash(cell + float2(1.0, 0.0));
    float c = tHash(cell + float2(0.0, 1.0));
    float d = tHash(cell + float2(1.0, 1.0));
    return mix(mix(a, b, s.x), mix(c, d, s.x), s.y);
}

// Three octaves, renormalised to roughly 0..1.
static float tFbm(float2 q) {
    float value = 0.0;
    float amplitude = 0.5;
    float2 p = q;
    for (int i = 0; i < 3; i++) {
        value += amplitude * tNoise(p);
        p = p * 2.07 + float2(5.3, 1.7);
        amplitude *= 0.5;
    }
    return value / 0.875;
}

// A soft star: a Gaussian core, a wide halo, and optional four-point rays.
static float starburst(float2 p, float2 centre, float size, float turn, float spikes,
                       constant ChromaFrame &f) {
    float2 d = p - centre;
    float r = length(d);
    float rays = 0.0;
    for (int k = 0; k < 3; k++) {
        float t = turn + float(k) * 1.0471976;
        float2 u = float2(cos(t), sin(t));
        float across = abs(d.x * u.y - d.y * u.x);
        float along = abs(dot(d, u));
        rays += exp(-across / max(size * 0.22, pixelSize(f))) * exp(-along / (size * 14.0));
    }
    return 12.0 * exp(-(r * r) / (size * size))
         + 1.6 * exp(-r / (size * 9.0))
         + 0.25 * exp(-r / (size * 40.0))
         + spikes * rays;
}

// Tone-map into the display headroom and encode to sRGB.
static float3 hdr(float3 light, constant ChromaFrame &f) {
    float3 x = max(light, 0.0);
    float room = max(f.headroom - 1.0, 0.0001);
    float3 shown = min(x, float3(1.0))
                 + room * (1.0 - exp(-max(x - 1.0, 0.0) / room));
    return select(1.055 * pow(max(shown, float3(0.000001)), float3(0.41666666)) - 0.055,
                  shown * 12.92, shown <= float3(0.0031308));
}

// One eased beat value kept between frames.
static float4 updateState(uint slot, float4 old, constant ChromaFrame &f) {
    if (slot != 0u) return old;
    float goal = f.beat * f.playing;
    float tau = (goal > old.x) ? 0.06 : 0.45;
    return float4(old.x + (goal - old.x) * (1.0 - exp(-f.deltaTime / tau)), 0.0, 0.0, 0.0);
}

// ---- effect --------------------------------------------------------------------

static float4 totality(float2 uv, constant ChromaFrame &f, sampler samp,
                       texture2d<float> cover, texture2d<float> state) {
    SpourParams params = readParams(f);
    float2 p = focused(uv, f);
    float px = pixelSize(f);
    float moon = max(f.focusRadius, 0.4) * 0.6;
    float r = length(p);
    float h = r - moon;

    float seed = f.trackSeed * 61.0;
    float drift = f.motion * 0.02 * params.drift;
    float eased = stateAt(0u, state).x;
    float strength = params.brightness * (0.6 + 0.4 * f.playing);
    float breath = (0.8 + 0.35 * f.levelSmooth) + 0.3 * f.bassSmooth;
    float3 base = toLight(f.color0_.rgb);
    float3 pearl = mix(float3(1.0, 0.96, 0.9),
                       base / float3(max(max(base.x, max(base.y, base.z)), 0.001)),
                       params.tint * 0.6);

    float3 light = float3(0.0025, 0.0035, 0.009)
                 + float3(0.028, 0.014, 0.004) * exp(-uv.y * 7.0);
    light += pearl * 0.012 * exp(-max(h, 0.0) * 3.0) * strength;

    if (params.stars > 0.5) {
        float2 cell = floor(p * 14.0);
        float h1 = tHash(cell + float2(seed));
        float h2 = tHash(cell + float2(7.1));
        float h3 = tHash(cell + float2(3.3));
        float2 spot = (cell + float2(0.2) + 0.6 * float2(h2, h3)) / float2(14.0);
        float twinkle = 0.75 + 0.25 * sin(f.time * (0.6 + h1) + h1 * 40.0);
        float star = exp(-dot(p - spot, p - spot) / ((px * px) * 1.4))
                   * step(0.9, h1) * (h1 - 0.88) * 3.5 * twinkle;
        float away = smoothstep(0.25, 0.9, h);
        light += float3(0.85, 0.9, 1.0) * star * away;
        float2 planet = float2(-0.62, 1.32 + 0.1 * f.trackSeed);
        light += float3(1.0, 0.95, 0.85) * starburst(p, planet, max(0.004, px), 0.4, 0.0, f)
               * 0.12 * away;
    }

    // The corona: angular noise turned into streamers, filaments and plumes.
    float a = atan2(p.y, p.x) + drift;
    float2 round = float2(cos(a), sin(a));
    float out = max(h, 0.0);
    float n = tFbm(round * 1.7 + float2(seed, out * 0.6 - drift));
    float reach = (0.11 + 0.24 * n * n) * breath;
    float falloff = pow(moon / max(r, moon), 2.5);
    float streamers = 1.4 * pow(n, 2.2) * exp(-out / reach) * falloff;
    float filamentNoise = tNoise(round * 16.0 + float2(seed * 0.37, out * 2.5 - drift * 3.0));
    float filaments = 0.7 * pow(filamentNoise, 4.0) * exp(-out / (0.1 * breath)) * falloff;
    float pole = pow(abs(round.y), 16.0);
    float brushNoise = tNoise(round * 6.0 + float2(seed));
    float brush = pow(0.5 + 0.5 * sin(a * 70.0 + 3.0 * brushNoise), 5.0);
    float plumes = 0.3 * pole * brush * exp(-out / 0.08);
    float inner = (3.5 * exp(-out / 0.014) + 0.6 * exp(-out / 0.07)) * (0.85 + 0.3 * n);
    float corona = (inner + streamers + filaments + plumes) * strength;

    // Prominence loops hugging the limb.
    float flames = 0.0;
    if (params.prominences > 0.5 && h > -0.01 && h < 0.24) {
        for (int i = 0; i < 4; i++) {
            float fi = float(i);
            if (tHash(float2(seed, fi * 3.1)) < 0.25) continue;
            float at = tHash(float2(fi * 1.7, seed)) * 6.2831855;
            float off = a - at;
            off -= 6.2831855 * floor((off + 3.1415927) / 6.2831855);
            float width = moon * (0.07 + 0.08 * tHash(float2(fi, seed + 2.0)));
            float tall = moon * (0.1 + 0.14 * tHash(float2(seed + 5.0, fi)));
            float2 q = float2(off * moon / width, out / tall);
            float waver = tNoise(q * 2.2 + float2(seed + fi * 9.0, -f.time * 0.06)) - 0.5;
            float threadLine = exp(-max(abs(length(q) - 1.0) + 0.35 * waver, 0.0) / 0.2);
            float haze = 0.4 * exp(-dot(q, q) * 0.8);
            flames += (threadLine + haze) * smoothstep(-0.004, 0.002, h);
        }
    }

    float chromosphere = exp(-out / 0.004) * step(0.0, h);
    float3 pink = float3(1.0, 0.22, 0.34);
    float phi = (0.7 + f.trackSeed * 6.2831855) + drift * 0.6;
    float2 along = float2(cos(phi), sin(phi));
    float2 bead = (moon + 0.003) * along;
    float swell = params.diamond * ((0.3 + 1.1 * eased) + 0.35 * f.levelSmooth) * strength;
    float size = max(0.005, px * 1.2);
    float diamond = starburst(p, bead, size, phi + 0.3, 1.4, f) * swell;
    for (int j = -1; j <= 1; j += 2) {
        float t = phi + float(j) * 0.075;
        float2 dir = float2(cos(t), sin(t));
        float2 delta = p - (moon + 0.001) * dir;
        diamond += 4.0 * exp(-dot(delta, delta) / ((size * size) * 0.5))
                 * swell * (0.4 + 0.6 * eased);
    }

    float inside = 1.0 - smoothstep(-px, px, h);
    float3 face = toLight(cover.sample(samp, float2((p.x / moon) * 0.5 + 0.5,
                                                   1.0 - ((p.y / moon) * 0.5 + 0.5)),
                                        level(0.0)).rgb);
    float edge = clamp(r / moon, 0.0, 1.0);
    float wrap = exp(-max(-h, 0.0) / 0.01) * 0.6 * strength;
    face = face * (1.0 - 0.3 * pow(edge, 6.0)) + pearl * wrap
         + float3(1.0, 0.97, 0.92) * diamond * 0.5;

    float3 sky = (light + pearl * corona
                 + pink * ((3.2 * flames) + (1.1 * chromosphere)) * strength)
               + float3(1.0, 0.97, 0.92) * diamond;
    return float4(hdr(mix(sky, face, inside), f), 1.0);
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
                                         texture2d<float> chromaStateTexture [[texture(6)]]) {
    constexpr sampler chromaSampler(address::clamp_to_edge, filter::linear,
                                   mip_filter::linear, coord::normalized);
    float2 uv = position.xy / frame.resolution;
    uv.y = 1.0 - uv.y;
    float3 colour = totality(uv, frame, chromaSampler, chromaCoverTexture, chromaStateTexture).rgb;
    bool3 bad = (as_type<uint3>(colour) & uint3(0x7fffffffu)) > uint3(0x7f800000u);
    float top = 1.055 * pow(max(frame.headroom, 1.0), 0.41666666) - 0.055;
    SpourFragmentOut out;
    out.color = float4(select(clamp(colour, 0.0, top), float3(0.0), bad), 1.0);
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
