// SpourCard - the Plus membership card: a leaning laminate over the page, with
// holographic foil, a strip light in the studio, a punched slot, clearcoat
// smudges and scratches, and a printed face. The uniform block is the port's ABI.
#include <metal_stdlib>
using namespace metal;

struct Uniforms {
    float4 view;     // target width, height (px), px per pt, camera distance (pt)
    float4 card;     // middle (px), half width, half height (pt)
    float4 shape;    // corner radius, design scale
    float4 foil;     // middle (pt from the card's, y down), half side
    float4 slot;     // middle, half width, half height
    float4 shadow;   // offset (pt)
    float4 strip;    // strip light middle and normal across it, in room space
    float4 page;     // 1 on a light page, 0 on a dark one
    float4x4 tilt;
    float4x4 room;
};

struct CardVaryings {
    float4 position [[position]];
};

vertex CardVaryings pass_vertex(uint vid [[vertex_id]]) {
    float2 corner = float2((vid << 1) & 2, vid & 2);
    CardVaryings out;
    out.position = float4(corner * 2.0 - 1.0, 0.0, 1.0);
    return out;
}

// Signed distance to a rounded box centred on the origin.
static float roundedBoxDistance(float2 p, float2 halfSize, float radius) {
    float2 q = abs(p) - halfSize + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

// The direction pointing out of a rounded box at p.
static float2 boxOutward(float2 p, float2 halfSize, float radius) {
    float2 sign2 = float2(p.x >= 0.0 ? 1.0 : -1.0, p.y >= 0.0 ? 1.0 : -1.0);
    float2 q = abs(p) - halfSize + radius;
    if (q.x > 0.0 && q.y > 0.0) return sign2 * normalize(q);
    return q.x > q.y ? float2(sign2.x, 0.0) : float2(0.0, sign2.y);
}

// A parabolic bump of width w around c, clipped at zero.
static float bumpTerm(float x, float c, float w) {
    float t = (x - c) / w;
    return max(1.0 - t * t, 0.0);
}

// Roughly what a wavelength (nm) looks like, black outside 380...720.
static float3 cardSpectrum(float nm) {
    float x = (nm - 380.0) / 340.0;
    float3 c = float3(bumpTerm(x, 0.80, 0.30) + 0.35 * bumpTerm(x, 0.04, 0.10),
                      bumpTerm(x, 0.50, 0.25),
                      bumpTerm(x, 0.20, 0.24));
    return c * step(0.0, x) * step(x, 1.0);
}

static float luma709(float3 c) { return dot(c, float3(0.2126, 0.7152, 0.0722)); }

// A soft shoulder above 0.82 so highlights roll off instead of clipping flat.
static float3 softShoulder(float3 c) {
    float3 over = max(c - 0.82, 0.0);
    return min(c, 0.82) + 0.18 * (1.0 - exp(-over / 0.18));
}

static float3 toSRGB(float3 c) {
    c = max(c, 0.0);
    return select(1.055 * pow(c, 1.0 / 2.4) - 0.055, c * 12.92, c <= 0.0031308);
}

// The studio the laminate mirrors: a dim room, a long soft strip light with a
// thin one beside it, and a softbox low on the right. `d` is in room space;
// `rough` widens and dims every light alike. `across` is the distance across the
// strip, which the clearcoat uses to place its scratches.
static float3 studioRoom(float3 d, float rough, float4 strip, thread float &across) {
    float2 g = d.xy / max(d.z, 0.12);
    float3 c = mix(float3(0.004, 0.0038, 0.0036), float3(0.026, 0.028, 0.032),
                   smoothstep(-0.8, 0.8, g.y));
    float2 offset = g - strip.xy;
    float dd = dot(offset, strip.zw);
    float along = dot(offset, float2(strip.w, -strip.z));
    across = dd;
    float ends = smoothstep(1.2, 0.6, abs(along));
    float w = 0.024 + rough, h = 0.11 + rough;
    float core = exp(-dd * dd / (w * w)) * (0.024 / w);
    float halo = exp(-dd * dd / (h * h)) * (0.11 / h);
    float d2 = dd + 0.075, w2 = 0.009 + rough;
    float thin = exp(-d2 * d2 / (w2 * w2)) * (0.009 / w2);
    c += float3(1.0, 0.985, 0.96) * ends * (core * 6.0 + halo * 0.35 + thin * 2.4);
    float2 b = g - float2(0.36, -0.26);
    float rb = 0.09 + rough;
    c += float3(0.90, 0.95, 1.0) * exp(-dot(b, b) / (rb * rb)) * (0.0081 / (rb * rb)) * 1.8;
    return c;
}

// Hot-stamped holographic foil: a thin film whose colour slides with the view,
// a pinwheel of diffraction gratings (the mark in its own) that flash the
// spectrum as the light crosses them, and their fine lines.
static float3 holoFoil(float2 q, float2 f, float mark, float3 v, float3 l,
                       float noise, float3 mirror) {
    float thick = 330.0 + 120.0 * sin(f.x * 2.3 + f.y * 1.4 + 0.7)
                + 55.0 * sin(f.y * 4.2 - f.x * 2.9);
    thick += 1300.0 * dot(v.xy, float2(0.78, 0.62));
    float sinI = length(v.xy);
    float cosT = sqrt(max(1.0 - sinI * sinI / 2.1, 0.0));
    float3 film = 0.5 - 0.5 * cos(6.2831853 * 2.0 * 1.45 * thick * cosT / float3(640.0, 545.0, 465.0));

    // Twelve wedges whose gratings turn with them, softened where they meet.
    float a = atan2(f.y, f.x) / 0.5235988;
    float blend = smoothstep(0.86, 1.0, fract(a));
    float turn = mix(floor(a), floor(a) + 1.0, blend) * 0.5235988 + 0.35 * length(f);
    float2 sectorGrating = float2(cos(turn + 0.9), sin(turn + 0.9));
    float2 markGrating = float2(0.0, 1.0);
    float2 halfSum = l.xy + v.xy;
    float sectorLambda = abs(dot(halfSum, sectorGrating)) * 2300.0;
    float markLambda = abs(dot(halfSum, markGrating)) * 1800.0;
    float3 diffracted = mix(cardSpectrum(sectorLambda) + 0.6 * cardSpectrum(sectorLambda * 0.5),
                            cardSpectrum(markLambda) + 0.6 * cardSpectrum(markLambda * 0.5),
                            mark);

    float2 grating = normalize(mix(sectorGrating, markGrating, mark));
    float lc = dot(q, grating) / 1.1;
    float fade = saturate(1.5 - fwidth(lc) * 2.2);
    float lines = cos(6.2831853 * lc) * fade;

    float3 pastel = mix(float3(0.30), float3(1.0), film);
    float3 c = mix(float3(0.50, 0.51, 0.54), pastel, 0.9);
    c *= 1.0 - 0.3 * mark;
    c = c * (0.9 + 0.1 * lines) + diffracted * 0.5;
    // A light on the foil floods it with spectrum more than it whitens it.
    c += mirror * 0.12 * mix(float3(1.0), pastel, 0.7)
       + diffracted * min(luma709(mirror), 4.0) * 0.3;
    float glint = step(0.9975, fract(noise * 97.31 + dot(v.xy, float2(23.7, 31.1))
                                   + dot(l.xy, float2(17.3, -11.9))));
    c += glint * (0.12 + 3.0 * luma709(mirror));
    return c;
}

fragment float4 pass_fragment(CardVaryings in [[stage_in]], constant Uniforms &u [[buffer(0)]],
                              texture2d<float> print [[texture(0)]], texture2d<float> material [[texture(1)]],
                              texture2d<float> wear [[texture(2)]]) {
    constexpr sampler smp(filter::linear, address::clamp_to_edge);
    float cameraDistance = u.view.w, designScale = u.shape.y, radius = u.shape.x;
    float2 halfSize = u.card.zw;
    float2 p = (in.position.xy - u.card.xy) / u.view.z;

    // The ray through this pixel meets the leaning card.
    float3 rd = normalize(float3(p.x, -p.y, -cameraDistance));
    float3 ro = float3(0.0, 0.0, cameraDistance);
    float3x3 R = float3x3(u.tilt[0].xyz, u.tilt[1].xyz, u.tilt[2].xyz);
    float3x3 E = float3x3(u.room[0].xyz, u.room[1].xyz, u.room[2].xyz);
    float t = -dot(ro, R[2]) / dot(rd, R[2]);
    float3 local = transpose(R) * (ro + rd * t);
    float2 q = float2(local.x, -local.y);

    float edge = roundedBoxDistance(q, halfSize, radius);
    float fw = max(fwidth(edge), 0.02);
    float slotEdge = roundedBoxDistance(q - u.slot.xy, u.slot.zw, u.slot.w);
    float cover = saturate(0.5 - edge / fw) * saturate(0.5 + slotEdge / fw);

    // On the page under it: a wide soft shadow thrown down and away, and a tight
    // one where it rests.
    float wide = 1.0 - smoothstep(-16.0 * designScale, 24.0 * designScale,
                                 roundedBoxDistance(p - u.shadow.xy, halfSize - 4.0 * designScale, radius));
    float tight = 1.0 - smoothstep(-2.0 * designScale, 4.0 * designScale,
                                  roundedBoxDistance(p - u.shadow.xy * 0.25 - float2(0.0, 1.5 * designScale),
                                                     halfSize - 1.0 * designScale, radius));
    float lightPage = u.page.x;
    float shade = saturate(wide * mix(0.38, 0.07, lightPage) + tight * mix(0.32, 0.10, lightPage));

    float2 uv = q / (2.0 * halfSize) + 0.5;
    float4 paper = print.sample(smp, uv);
    float4 m = material.sample(smp, uv);
    float4 w = wear.sample(smp, uv);
    float2 texel = 1.0 / float2(material.get_width(), material.get_height());
    float mx = material.sample(smp, uv + float2(texel.x, 0.0)).g
             - material.sample(smp, uv - float2(texel.x, 0.0)).g;
    float my = material.sample(smp, uv + float2(0.0, texel.y)).g
             - material.sample(smp, uv - float2(0.0, texel.y)).g;

    // The surface normal in card space, y up: the laminate's rolled edge, the
    // slot's rim, the debossed mark, and the faint orange peel of the film.
    float3 nl = float3(0.0, 0.0, 1.0);
    float inside = -edge;
    float roll = 1.0 - smoothstep(0.0, 2.6 * designScale, inside);
    float2 away = boxOutward(q, halfSize, radius);
    nl.xy += float2(away.x, -away.y) * roll * roll * 1.6;
    float rim = 1.0 - smoothstep(0.0, 1.6 * designScale, slotEdge);
    float2 into = boxOutward(q - u.slot.xy, u.slot.zw, u.slot.w);
    nl.xy -= float2(into.x, -into.y) * rim * rim * 1.3;
    nl.xy += float2(-mx, my) * 1.2 * m.r;
    nl.xy += (float2(w.a, fract(w.a * 7.13)) - 0.5) * 0.0025;
    float3 N = normalize(R * normalize(nl));
    float3 V = -rd;
    float NV = saturate(dot(N, V));
    float3 Re = E * reflect(rd, N);

    float across, unused;
    float3 sharp = studioRoom(Re, 0.0, u.strip, across);
    float3 hazy = studioRoom(Re, 0.20, u.strip, unused);
    float fresnel = 0.04 + 0.96 * pow(1.0 - NV, 5.0);

    // Clearcoat: smudges blur the lights; scratches dull them where they sit and
    // throw them sideways, across their length, so they catch the light beside
    // the strip rather than in it.
    float3 spec = mix(sharp, hazy * 0.8, saturate(w.b * 1.4)) * fresnel;
    spec *= 1.0 - 0.5 * w.r;
    float angle = w.g * 3.14159265;
    float2 side = float2(-sin(angle), -cos(angle));
    float reach = across / max(abs(dot(side, u.strip.zw)), 0.05);
    spec += float3(1.0, 0.99, 0.97) * w.r * exp(-reach * reach / 0.07) * 0.26;
    spec += w.b * float3(0.012, 0.012, 0.013);

    float3 Ne = E * N;
    float light = 0.80 + 0.17 * saturate(dot(Ne, normalize(float3(-0.25, 0.55, 0.80))));
    float3 paperColor = paper.a > 0.0 ? paper.rgb / paper.a : float3(0.0);
    paperColor *= 1.0 - 0.018 * (w.a - 0.5);
    float2 f = (q - u.foil.xy) / u.foil.z;
    float3 lightDir = normalize(float3(u.strip.xy, 1.0));
    float3 vl = transpose(R) * V;
    float3 ll = transpose(R) * (transpose(E) * lightDir);
    float3 foiled = holoFoil(q, f, m.g, vl, ll, w.a, sharp);
    float3 lit = mix(paperColor * light, foiled, m.r) + spec;
    float3 printed = toSRGB(softShoulder(lit));

    // Past the paper the laminate is clear plastic, a little milky, over the
    // page. On a light page the milk is near white and its cut edge a thin grey
    // line; on a dark one the clear rim reads as a dark frame.
    float3 filmSpec = toSRGB(softShoulder(spec + w.b * 0.02));
    float edgeLine = (1.0 - smoothstep(0.0, 1.0 * designScale, inside)) * 0.22;
    float filmAlpha = saturate(mix(0.22, 0.5, lightPage) + edgeLine
                               + max(filmSpec.r, max(filmSpec.g, filmSpec.b)));
    float3 film = mix(float3(0.21) + edgeLine, float3(0.965, 0.97, 0.98) - edgeLine * 1.3, lightPage)
                + filmSpec;
    // The paper's cut edge, seen through the plastic as a thin light line.
    float cut = saturate(paper.a * (1.0 - paper.a) * 4.0) * 0.35;
    film += cut;
    filmAlpha = saturate(filmAlpha + cut);
    float4 card = float4(printed * paper.a + film * (1.0 - paper.a),
                         paper.a + filmAlpha * (1.0 - paper.a)) * cover;
    return card + float4(0.0, 0.0, 0.0, shade) * (1.0 - card.a);
}
