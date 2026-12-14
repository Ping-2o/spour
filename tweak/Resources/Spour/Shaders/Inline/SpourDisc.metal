// SpourDisc - the vinyl disc in the album disc viewer.
//
// The disc is a flat circle lit from one side: grooves, a printed label, a clear
// plastic rim over the backdrop, and wear that only shows where the light glints.
// The uniform block is the port's ABI (same name, fields and order).
//
// The visible-spectrum fit is based on Alan Zucconi's public-domain wavelength
// approximation, re-expressed with a helper.

#include <metal_stdlib>
using namespace metal;

struct Uniforms { float2 light; float rot; float px; float hasPrint; float hasMap; float seed; float detail;
                  float4 backRect; float backMix; float pad0; float pad1; float pad2; };

struct DiscVaryings {
    float4 position [[position]];
    float2 p;
};

vertex DiscVaryings disc_vertex(uint vid [[vertex_id]]) {
    float2 corner = float2((vid << 1) & 2, vid & 2) * 2.0 - 1.0;
    DiscVaryings out;
    out.position = float4(corner, 0.0, 1.0);
    out.p = corner;
    return out;
}

// One lobe of the spectrum fit: a parabola clipped to [0, 1].
static float3 spectralLobe(float3 slope, float3 offset) {
    float3 fall = 1.0 - slope * slope;
    return clamp(fall - offset, 0.0, 1.0);
}

// Roughly what a wavelength in nm looks like.
static float3 visibleSpectrum(float nm) {
    float x = (nm - 400.0) / 300.0;
    if (x < 0.0 || x > 1.0) return float3(0.0);
    return spectralLobe(float3(3.54585104, 2.93225262, 2.41593945)
                            * (x - float3(0.69549072, 0.49228336, 0.27699880)),
                        float3(0.02312639, 0.15225084, 0.52607955))
         + spectralLobe(float3(3.90307140, 3.21182957, 3.96587128)
                            * (x - float3(0.11748627, 0.86755042, 0.66077860)),
                        float3(0.84897130, 0.88445281, 0.73949448));
}

static float discHash(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

// A smooth 1D value noise, used for the arc scratches.
static float grain1(float x) {
    float cell = floor(x), f = fract(x);
    float a = discHash(float2(cell, 3.1)), b = discHash(float2(cell + 1.0, 3.1));
    return mix(a, b, f * f * (3.0 - 2.0 * f));
}

static float segmentDistance(float2 p, float2 a, float2 b) {
    float2 ab = b - a;
    float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
    return length(p - a - ab * t);
}

// The clear plastic rim: a faint grey slab over the backdrop, with lit edges where
// its faces turn to the light and a soft streak. Returns rgb, and the alpha by
// reference.
static float3 plasticRim(float2 p, float2 rd, float r, float pixel, float streak, float edges,
                         float3 plasticTint, float backMix, float4 backRect,
                         texture2d<float> backdrop, sampler s, thread float &plasticAlpha) {
    plasticAlpha = 0.16 + 0.12 * streak + 0.5 * saturate(edges);
    float3 plastic = plasticTint * 0.16 + float3(streak * 0.2 + edges * 0.6);
    if (backMix <= 0.0) return plastic;

    // What is behind, seen through a slab: pushed outwards near the hole and the
    // ridge, a little dimmer and cooler.
    float inner = exp(-pow((r - 0.122) / (pixel * 1.6 + 0.002), 2.0));
    float ridge = exp(-pow((r - 0.19) / (pixel * 1.6 + 0.0025), 2.0))
                + exp(-pow((r - 0.993) / (pixel * 1.6 + 0.002), 2.0));
    float2 bend = rd * (0.006 + 0.03 * (inner + ridge));
    float2 at = p + bend;
    float2 buv = backRect.xy + float2(at.x * 0.5 + 0.5, 0.5 - at.y * 0.5) * backRect.zw;
    float3 behind = backdrop.sample(s, buv).rgb * float3(0.86, 0.88, 0.92);
    plastic = mix(plastic, behind + plasticTint * 0.05 + float3(streak * 0.2 + edges * 0.6), backMix);
    plasticAlpha = mix(plasticAlpha, 1.0, backMix);
    return plastic;
}

// Ring scratches, straight scratches and dust, weighted by how much the light
// glints off them at this point.
static float wearDetail(float2 q, float2 halfVector, float r, float pixel, float seed,
                        float glint, float2x2 turn) {
    float detail = 0.0;

    // Fine circular scratches: a ring is a scratch only where its hash says so and
    // where the grain along the arc is high.
    float rings = 0.33 / pixel;
    float id = floor(r * rings), f = fract(r * rings);
    float h = discHash(float2(id, seed));
    float arc = step(0.93, h)
              * smoothstep(0.45, 0.7, grain1(atan2(q.y, q.x) * (2.0 + h * 6.0) + h * 50.0));
    detail += arc * (1.0 - abs(f - 0.5) * 2.0) * 0.5 * glint;

    // A handful of long straight scratches; each catches the light where the half
    // vector crosses it.
    float2 halfInDisc = turn * normalize(halfVector + float2(1e-4));
    for (int i = 0; i < 7; i++) {
        float fi = float(i) + seed * 7.31;
        float2 at = float2(discHash(float2(fi, 1.7)), discHash(float2(fi, 9.2))) * 1.4 - 0.7;
        float ang = discHash(float2(fi, 4.4)) * 6.2832;
        float len = 0.08 + 0.3 * discHash(float2(fi, 6.1));
        float2 dir = float2(cos(ang), sin(ang));
        float d = segmentDistance(q, at - dir * len, at + dir * len);
        float line = exp(-pow(d / (pixel * 0.7), 2.0)) * (0.4 + 0.6 * discHash(float2(fi, 2.2)));
        detail += line * exp(-pow(dot(halfInDisc, dir), 2.0) * 30.0) * (0.25 + glint) * 0.55;
    }

    // Dust: rare specks, each a soft dot at a jittered place in its cell.
    float2 dustCell = floor(q * 70.0), dustF = fract(q * 70.0) - 0.5;
    float dustH = discHash(dustCell + seed * 13.0);
    float2 jitter = float2(discHash(dustCell + 1.3), discHash(dustCell + 7.7)) - 0.5;
    float speck = step(0.988, dustH)
                * (1.0 - smoothstep(0.03, 0.09 + 0.05 * discHash(dustCell + 2.9),
                                    length(dustF - jitter * 0.6)));
    detail += speck * (0.1 + 0.9 * glint) * 0.45;
    return detail;
}

fragment float4 disc_fragment(DiscVaryings in [[stage_in]], constant Uniforms &u [[buffer(0)]],
                              texture2d<float> print [[texture(0)]], texture2d<float> material [[texture(1)]],
                              texture2d<float> backdrop [[texture(2)]]) {
    constexpr sampler s(filter::linear, mip_filter::linear, address::clamp_to_edge);
    float2 p = in.p;
    float r = length(p), aa = u.px * 1.2;
    float body = (1.0 - smoothstep(1.0 - aa, 1.0, r)) * smoothstep(0.118, 0.118 + aa, r);
    if (body <= 0.0) return float4(0.0);

    // The disc's own frame, which turns with it.
    float c = cos(u.rot), sn = sin(u.rot);
    float2x2 turn = float2x2(float2(c, sn), float2(-sn, c));
    float2 q = turn * p;
    float2 uv = float2(q.x * 0.5 + 0.5, 0.5 - q.y * 0.5);

    // The light and the eye over a flat disc; the grooves run round it.
    float2 radial = p / max(r, 1e-4), tangent = float2(-radial.y, radial.x);
    float3 P = float3(p, 0.0), lightPos = float3(u.light * 1.8, 1.5);
    float3 L = normalize(lightPos - P), V = normalize(float3(0.0, 0.0, 3.2) - P);
    float3 H = L + V;
    float3 Hn = normalize(H);
    float ht = abs(dot(tangent, H.xy)), hr = dot(radial, H.xy);
    float lum = 0.5 + 0.5 * dot(radial, normalize(u.light + float2(1e-4))) * min(length(u.light), 1.0);
    float3 env = mix(float3(0.3, 0.31, 0.35), float3(0.8, 0.81, 0.85),
                     clamp(0.62 - 0.32 * p.y + 0.18 * p.x - 0.25 * (lum - 0.5), 0.0, 1.0));

    // What is where: the server's map for CD art, else the disc's own geometry
    // with the print as ink.
    float4 lab = print.sample(s, uv);
    float la = lab.a * u.hasPrint;
    float3 inkc = lab.rgb / max(lab.a, 1e-3);
    float metal, rough, clear;
    if (u.hasMap > 0.5) {
        float3 m = material.sample(s, uv).rgb;
        metal = m.r; rough = m.g; clear = m.b;
        // The hole and the edge follow the art's own.
        body *= smoothstep(0.015, 0.06, lab.a);
        if (body <= 0.0) return float4(0.0);
    } else {
        clear = (1.0 - smoothstep(0.19, 0.194, r)) + smoothstep(0.972, 0.976, r);
        metal = (1.0 - la) * (1.0 - clear);
        rough = mix(0.07, 0.55, la);
    }
    float ink = max(1.0 - metal - clear, 0.0);

    // Bare metal: a mirror along the radius and, where the data is, a grating.
    // Rough metal spreads the streak and dulls the rainbow.
    float data = smoothstep(0.37, 0.374, r) * (1.0 - smoothstep(0.972, 0.976, r));
    float width = 80.0 / (1.0 + rough * 10.0);
    float streak = exp(-ht * ht * width) * exp(-hr * hr * 1.2) * (1.0 - rough * 0.6);
    float3 rain = float3(0.0);
    for (int m = 1; m <= 3; m++) rain += visibleSpectrum(ht * 1600.0 / float(m)) / float(m);
    rain *= (0.55 + 0.45 * exp(-hr * hr * 0.8)) * clamp(1.0 - rough * 2.0, 0.0, 1.0);
    float grooves = 0.965 + 0.035 * sin(r * 820.0)
                  + 0.025 * (discHash(floor(float2(r * 400.0, atan2(q.y, q.x) * 60.0))) - 0.5);
    // A scanned silver keeps some of its shade and cast.
    float3 tint = u.hasMap > 0.5 ? mix(float3(1.0), clamp(inkc / 0.62, 0.55, 1.3), 0.4) : float3(1.0);
    float3 silver = env * grooves * tint * (data > 0.5 ? 0.86 : 1.0)
                  + streak * 1.05 + rain * (data * 0.9 + (1.0 - data) * 0.12);

    // Ink under the lacquer: mostly diffuse, a weak clear-coat shine and a hint of
    // the streak through thin ink.
    float coat = pow(saturate(Hn.z), 90.0) * 0.16 + exp(-ht * ht * 12.0) * exp(-hr * hr * 1.6) * 0.07;
    float3 inked = inkc * (0.80 + 0.26 * env.r) + coat * (1.0 - rough * 0.5);

    // Clear plastic: lit edges where its faces turn to the light.
    float2 lightDir = normalize(u.light + float2(1e-4));
    float inner = exp(-pow((r - 0.122) / (u.px * 1.6 + 0.002), 2.0));
    float ridge = exp(-pow((r - 0.19) / (u.px * 1.6 + 0.0025), 2.0))
                + exp(-pow((r - 0.993) / (u.px * 1.6 + 0.002), 2.0));
    float edges = inner * (0.35 + 0.65 * saturate(-dot(radial, lightDir)))
                + ridge * (0.35 + 0.65 * saturate(dot(radial, lightDir)));
    float3 plasticTint = u.hasMap > 0.5 ? mix(float3(0.84, 0.86, 0.9), inkc, 0.3) : float3(0.84, 0.86, 0.9);
    float plasticA = 0.0;
    float3 plastic = plasticRim(p, radial, r, u.px, streak, edges, plasticTint,
                                u.backMix, u.backRect, backdrop, s, plasticA);

    // Wear that shows only where the light glints.
    float glint = exp(-ht * ht * 16.0) * exp(-hr * hr * 0.5);
    float detail = wearDetail(q, H.xy, r, u.px, u.seed, glint, turn);
    detail *= u.detail * (0.4 + 0.6 * (metal + clear));

    float3 col = silver * metal + inked * ink + plastic * clear + detail;
    float a = metal + ink + clear * plasticA;
    a = saturate(a + detail * 0.5);
    return float4(col * body, a * body);
}
