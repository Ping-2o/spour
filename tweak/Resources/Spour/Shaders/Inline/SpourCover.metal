// SpourCover - the now-playing backdrop, after Apple's style: the cover tinted,
// blurred, spun in three copies and blended, warped between two covers, and
// graded. Each entry point keeps its contract name; the helpers are Spour's.
//
// Public-domain blocks:
// - the 2D simplex noise is Stefan Gustavson / Ashima Arts' public-domain
//   implementation, restated here with Spour names.
// - the colour-table fit and the blur are standard shader building blocks.

#include <metal_stdlib>
using namespace metal;

struct CoverVaryings {
    float4 position [[position]];
};

vertex CoverVaryings cover(uint id [[vertex_id]]) {
    float2 corner = float2((id << 1) & 2, id & 2);
    CoverVaryings out;
    out.position = float4(corner * 2.0 - 1.0, 0.0, 1.0);
    return out;
}

constexpr sampler smoothSampler(filter::linear, address::clamp_to_edge);

// ---------------------------------------------------------------------------
// tint: pull the cover's darks towards a colour.
// ---------------------------------------------------------------------------

struct Tint { float r, g, b, amount; };

fragment half4 tint(CoverVaryings in [[stage_in]], texture2d<float> source [[texture(0)]],
                    constant Tint &t [[buffer(0)]]) {
    float4 c = source.sample(smoothSampler,
                             in.position.xy / float2(source.get_width(), source.get_height()));
    float luma = dot(c.rgb, float3(0.299, 0.587, 0.114));
    float dark = 1.0 - smoothstep(0.0, 0.5, luma);
    c.rgb = mix(c.rgb, float3(t.r, t.g, t.b), dark * t.amount);
    return half4(c);
}

// ---------------------------------------------------------------------------
// kawase / blend: the cheap blur and the two-texture mix.
// ---------------------------------------------------------------------------

fragment half4 kawase(CoverVaryings in [[stage_in]], texture2d<float> t [[texture(0)]],
                      constant float &offset [[buffer(0)]]) {
    float2 texel = 1.0 / float2(t.get_width(), t.get_height());
    float2 uv = in.position.xy * texel, o = offset * texel;
    float4 c = t.sample(smoothSampler, uv + float2(-o.x, -o.y))
             + t.sample(smoothSampler, uv + float2(o.x, -o.y))
             + t.sample(smoothSampler, uv + float2(-o.x, o.y))
             + t.sample(smoothSampler, uv + o);
    return half4(c * 0.25);
}

fragment half4 blend(CoverVaryings in [[stage_in]], texture2d<float> a [[texture(0)]],
                     texture2d<float> b [[texture(1)]], constant float &amount [[buffer(0)]]) {
    float2 uv = in.position.xy / float2(a.get_width(), a.get_height());
    return half4(mix(a.sample(smoothSampler, uv), b.sample(smoothSampler, uv), amount));
}

// ---------------------------------------------------------------------------
// warp: two covers bent into each other by noise, then graded.
// ---------------------------------------------------------------------------

// Simplex noise, public domain (Gustavson / Ashima Arts), with Spour names.
static float3 reduce289(float3 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
static float2 reduce289(float2 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
static float3 scramble(float3 x) { return reduce289(((x * 34.0) + 1.0) * x); }

static float simplex2(float2 v) {
    const float4 C = float4(0.211324865405187, 0.366025403784439,
                            -0.577350269189626, 0.024390243902439);
    float2 i = floor(v + dot(v, C.yy));
    float2 x0 = v - i + dot(i, C.xx);
    float2 i1 = (x0.x > x0.y) ? float2(1.0, 0.0) : float2(0.0, 1.0);
    float4 x12 = x0.xyxy + C.xxzz;
    x12.xy -= i1;
    i = reduce289(i);
    float3 p = scramble(scramble(i.y + float3(0.0, i1.y, 1.0)) + i.x + float3(0.0, i1.x, 1.0));
    float3 m = max(0.5 - float3(dot(x0, x0), dot(x12.xy, x12.xy), dot(x12.zw, x12.zw)), 0.0);
    m = m * m;
    m = m * m;
    float3 x = 2.0 * fract(p * C.www) - 1.0;
    float3 h = abs(x) - 0.5;
    float3 ox = floor(x + 0.5);
    float3 a0 = x - ox;
    m *= 1.79284291400159 - 0.85373472095314 * (a0 * a0 + h * h);
    float3 g;
    g.x = a0.x * x0.x + h.x * x0.y;
    g.yz = a0.yz * x12.xz + h.yz * x12.yw;
    return 130.0 * dot(m, g);
}

static float hash3(float3 p) {
    p = fract(p * 0.1031);
    p += dot(p, p.zyx + 31.32);
    return fract((p.x + p.y) * p.z);
}

struct Frame {
    float scaleX, scaleY, offsetX, offsetY;
    float time, blend, warp, saturation, brightness, ceiling, shadeFrom, shade, dither;
};

fragment half4 warp(CoverVaryings in [[stage_in]], texture2d<float> from [[texture(0)]],
                    texture2d<float> to [[texture(1)]], constant Frame &f [[buffer(0)]]) {
    // Where in the picture this pixel is; past its edges the edge carries on.
    float2 v = in.position.xy * float2(f.scaleX, f.scaleY) + float2(f.offsetX, f.offsetY);
    float2 uv = clamp(v, 0.0, 1.0);
    float t = f.time * 0.05;

    // Two scales of noise, strongest in the middle, bend the lookup.
    float2 centre = uv - 0.5;
    float weight = 1.0 - smoothstep(0.0, 0.7, length(centre));
    float n1 = simplex2(uv * 0.35 + float2(t, t * 0.7));
    float n2 = simplex2(uv * 0.35 + float2(-t * 0.8, t * 0.5) + float2(50.0, 50.0));
    float n3 = simplex2(uv * 0.9 + float2(t * 1.2, -t) + float2(100.0, 0.0));
    float n4 = simplex2(uv * 0.9 + float2(-t, t * 1.1) + float2(0.0, 100.0));
    float2 bend = float2(n1 * 0.65 + n3 * 0.35, n2 * 0.65 + n4 * 0.35) * weight;
    float2 p = clamp(uv + bend * f.warp, 0.0, 1.0);

    float3 c = mix(from.sample(smoothSampler, p).rgb, to.sample(smoothSampler, p).rgb, f.blend);
    c *= 1.0 - dot(centre, centre) * 0.3;
    float gray = dot(c, float3(0.299, 0.587, 0.114));
    c = max(mix(float3(gray), c, f.saturation), 0.0);

    // Held under the ceiling with a soft knee, in light rather than in code
    // values (gamma 2 is near enough).
    float3 light = c * c;
    float lum = dot(light, float3(0.2126, 0.7152, 0.0722));
    float knee = f.ceiling * 0.6;
    if (lum > knee) {
        float held = knee + (f.ceiling - knee) * (1.0 - exp(-(lum - knee) / (f.ceiling - knee)));
        c *= sqrt(held / lum);
    }
    c *= f.brightness * (1.0 - f.shade * clamp((v.y - f.shadeFrom) / (1.0 - f.shadeFrom), 0.0, 1.0));
    c += (hash3(float3(floor(in.position.xy), 0.0)) - 0.5) * f.dither;
    return half4(half3(c), 1.0h);
}

// ---------------------------------------------------------------------------
// spin / spun: three copies of the cover turning over each other.
// ---------------------------------------------------------------------------

// Each copy: scale, centre x and y in halves of the long side, seconds a turn.
constant float4 kCopies[3] = { float4(1.4, 0.0, 0.0, 120.0),
                               float4(0.7, -0.25, 0.15, 70.0),
                               float4(0.7, 0.7, 0.7, 90.0) };

struct Spin { float sx, sy, time, blend, shade, saturation; };

struct SpunVaryings {
    float4 position [[position]];
    float2 uv;
    uint copy [[flat]];
};

static float2 rotate2(float2 p, float angle) {
    float c = cos(angle), s = sin(angle);
    return float2(c * p.x + s * p.y, c * p.y - s * p.x);
}

vertex SpunVaryings spin(uint id [[vertex_id]], uint copy [[instance_id]],
                         constant Spin &s [[buffer(0)]]) {
    float2 corner = float2((id & 1) ? 1.0 : -1.0, (id & 2) ? 1.0 : -1.0);
    float4 m = kCopies[copy];
    float turn = s.time * 6.2831855;
    float2 p = rotate2(corner, turn / m.w) * m.x + m.yz;
    if (copy == 2) p = rotate2(p, turn / kCopies[0].w);
    SpunVaryings out;
    out.position = float4(p * float2(s.sx, s.sy), 0.0, 1.0);
    out.uv = float2(corner.x * 0.5 + 0.5, 0.5 - corner.y * 0.5);
    out.copy = copy;
    return out;
}

// Darkened a little more for each copy on top, then saturated; values past 0
// and 1 are kept for the blur.
fragment half4 spun(SpunVaryings in [[stage_in]], texture2d<float> from [[texture(0)]],
                    texture2d<float> to [[texture(1)]], constant Spin &s [[buffer(0)]]) {
    float3 c = mix(from.sample(smoothSampler, in.uv).rgb, to.sample(smoothSampler, in.uv).rgb, s.blend);
    c *= 1.0 - (s.shade + 0.0075 * float(in.copy));
    float luma = dot(c, float3(0.2126, 0.7152, 0.0722));
    return half4(half3(luma + (c - luma) * s.saturation), 1.0h);
}

// ---------------------------------------------------------------------------
// spread: one direction of a Gaussian blur, leaving out what lies past the edges.
// ---------------------------------------------------------------------------

struct Spread { int x, y, reach; float falloff; };

fragment half4 spread(CoverVaryings in [[stage_in]], texture2d<float> t [[texture(0)]],
                      constant Spread &s [[buffer(0)]]) {
    int2 size = int2(t.get_width(), t.get_height());
    int2 p = int2(in.position.xy), step = int2(s.x, s.y);
    float3 sum = float3(0.0);
    float total = 0.0;
    for (int i = -s.reach; i <= s.reach; i++) {
        int2 q = p + step * i;
        if (q.x < 0 || q.y < 0 || q.x >= size.x || q.y >= size.y) continue;
        float w = exp(-float(i * i) * s.falloff);
        sum += t.read(uint2(q)).rgb * w;
        total += w;
    }
    return half4(half3(sum / max(total, 1e-5)), 1.0h);
}

// ---------------------------------------------------------------------------
// backdrop: Apple's 32-cube grade, fitted.
// ---------------------------------------------------------------------------

// Round red and round blue have their chroma pulled in with the hue kept;
// greens, yellows, cyans and magentas pass as they are.
static float3 tame(float3 c) {
    float hi = max(c.r, max(c.g, c.b)), lo = min(c.r, min(c.g, c.b)), chroma = hi - lo;
    if (chroma < 1e-4) return c;
    float h = hi == c.r ? fmod((c.g - c.b) / chroma + 6.0, 6.0)
            : hi == c.g ? (c.b - c.r) / chroma + 2.0
                        : (c.r - c.g) / chroma + 4.0;
    float red = 1.0 - smoothstep(0.16, 0.85, min(h, 6.0 - h));
    float blue = 1.0 - smoothstep(0.16, 0.85, abs(h - 4.0));
    float top = hi - (0.308 * red + 0.292 * blue) * chroma;
    float bottom = lo + (0.059 * red + 0.036 * blue) * chroma;
    return bottom + (c - lo) * ((top - bottom) / chroma);
}

struct Backdrop { float scaleX, scaleY, offsetX, offsetY, zoom, lift, shadeFrom, shade, dither; };

fragment half4 backdrop(CoverVaryings in [[stage_in]], texture2d<float> t [[texture(0)]],
                        constant Backdrop &f [[buffer(0)]]) {
    float2 v = in.position.xy * float2(f.scaleX, f.scaleY) + float2(f.offsetX, f.offsetY);
    float3 c = t.sample(smoothSampler, 0.5 + (v - 0.5) / f.zoom).rgb;
    c = tame(clamp(mix(c, float3(1.0), f.lift), 0.0, 1.0));
    c *= 1.0 - f.shade * clamp((v.y - f.shadeFrom) / (1.0 - f.shadeFrom), 0.0, 1.0);
    c += (hash3(float3(floor(in.position.xy), 0.0)) - 0.5) * f.dither;
    return half4(half3(c), 1.0h);
}
