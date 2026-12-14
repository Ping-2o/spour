// SpourAmbientPlates - what is behind the glass, drawn once when a place comes
// up in linear light, with lamps above 1 so they still glow after the blur.
// Everything here is already out of focus; the composite blurs it further. A
// photo from the library replaces a place's plate, and both get the same mip
// pyramid.
#ifndef SGA_COMPOSED
#include "SpourAmbientCommon.metal"
#endif

// A defocused light: an even disc with the slightly brighter edge real lenses
// give, clipped toward the frame corners into a cat's eye by the lens barrel.
static float defocusDisc(float2 p, float2 c, float r, float aspect) {
    float d = length(p - c) / r;
    float soft = clamp(0.012 / r, 0.06, 0.45);
    float body = 1.0 - smoothstep(1.0 - soft, 1.0, d);
    body *= 0.86 + 0.22 * smoothstep(0.5, 0.96, d);
    float2 mid = float2(0.5, aspect * 0.5);
    float2 out = (c - mid) / float2(0.5, aspect * 0.5);
    float edge = smoothstep(0.55, 1.25, length(out));
    float2 shift = normalize(c - mid + 1e-4) * r * 0.55 * edge;
    float clip = 1.0 - smoothstep(1.0 - soft, 1.0, length(p - c + shift) / r);
    return body * clip;
}

static float softGlow(float2 p, float2 c, float r) {
    float2 d = (p - c) / r;
    return exp(-dot(d, d));
}

// A soft-edged rectangle: 1 inside lo..hi, falling off over `soft`.
static float softBox(float2 p, float2 lo, float2 hi, float soft) {
    float2 a = smoothstep(lo - soft, lo + soft, p) * (1.0 - smoothstep(hi - soft, hi + soft, p));
    return a.x * a.y;
}

// ---------------------------------------------------------------------------
// rain: a city street at night behind the window
// ---------------------------------------------------------------------------

static float3 rainPlate(float2 uv, float aspect) {
    float2 g = float2(uv.x, uv.y * aspect);
    float horizon = 0.45 * aspect;
    float2 vp = float2(0.74, horizon);
    float v = uv.y;

    float3 c = mix(float3(0.016, 0.024, 0.040), float3(0.055, 0.070, 0.092),
                   smoothstep(0.0, 0.5, v));
    c += float3(0.030, 0.030, 0.032) * exp(-pow((v - 0.45) / 0.07, 2.0));
    c *= 0.8 + 0.4 * fractalNoise(g * float2(2.2, 4.4), 3u, 4, 0) * smoothstep(0.52, 0.1, v);

    // The facades either side, receding to the vanishing point in blocks of
    // their own heights.
    float side = g.x < vp.x ? -1.0 : 1.0;
    float s = side < 0.0 ? (vp.x - g.x) / vp.x : (g.x - vp.x) / (1.0 - vp.x);
    s = max(s, 1e-3);
    float depth = 1.0 / s;
    int block = int(floor(depth * 0.8 + (side > 0.0 ? 0.4 : 0.0)));
    float tall = mix(0.55, 1.25, cellHash(int2(block, side > 0.0 ? 1 : 0), 5u));
    float top = vp.y + (-0.15 * aspect * tall - vp.y) * s * tall;
    float ground = vp.y + (0.80 * aspect - vp.y) * s;
    float soft = 0.012 + 0.02 * s;
    float facade = smoothstep(top - soft, top + soft, g.y)
                 * (1.0 - smoothstep(ground - soft, ground + soft, g.y));
    float3 wall = float3(0.013, 0.018, 0.026) * (0.6 + 0.8 * smoothstep(top, ground, g.y));
    // Lit windows in the facade's own grid, packed by perspective into glitter
    // toward the far end.
    float height = (ground - g.y) / max(ground - top, 1e-3);
    float2 cell = float2(depth * 3.2, height * mix(9.0, 14.0, tall));
    int2 id = int2(floor(cell)) + int2(side > 0.0 ? 400 : 0, 0);
    float2 f = fract(cell);
    float lit = step(0.72, cellHash(id, 9u));
    float3 tone = mix(float3(1.0, 0.62, 0.30), float3(0.75, 0.82, 1.0),
                      step(0.78, cellHash(id, 11u)));
    float pane = softBox(f, float2(0.25, 0.22), float2(0.75, 0.70), 0.22 + 0.25 * (1.0 - s));
    float3 windows = tone * lit * pane * mix(0.015, 0.10, cellHash(id, 13u))
                   * smoothstep(0.02, 0.2, s);
    c = mix(c, wall + windows, facade);

    // The wet street: dark asphalt below the kerbs that picks up lights as
    // long ripples.
    float kerb = vp.y + (0.80 * aspect - vp.y) * clamp(abs(g.x - vp.x) / vp.x, 0.0, 1.0);
    float road = smoothstep(kerb - 0.01, kerb + 0.03, g.y) * step(horizon, g.y);
    c = mix(c, float3(0.016, 0.021, 0.029), road);
    float ripple = 0.45 + 0.55 * fractalNoise(float2(g.x * 70.0, g.y * 7.0), 21u, 3, 0);

    float3 light = 0.0;
    // Street lamps on both kerbs, sodium amber with the odd whiter one, near
    // ones big and soft.
    for (int k = 0; k < 2; k++) {
        float dir = k == 0 ? -1.0 : 1.0;
        for (int i = 0; i < 7; i++) {
            float d = 1.0 + (float(i) + (k == 0 ? 0.0 : 0.5)
                            + (cellHash(int2(i, k), 29u) - 0.5) * 0.5) * 1.3;
            float si = 1.0 / d;
            float lift = (cellHash(int2(i, k), 35u) - 0.5) * 0.22 * aspect;
            float2 p = float2(vp.x + dir * (k == 0 ? vp.x + 0.10 : 1.10 - vp.x) * si,
                             vp.y + (0.33 * aspect + lift - vp.y) * si);
            float r = 0.10 * si + 0.009;
            float3 col = cellHash(int2(i, k), 31u) > 0.8 ? float3(1.0, 0.78, 0.55)
                                                        : float3(1.0, 0.42, 0.10);
            float energy = 2.4 * pow(0.109 / r, 0.2) * mix(0.6, 1.0, cellHash(int2(i, k), 33u));
            light += col * energy * defocusDisc(g, p, r, aspect);
            light += col * 0.05 * energy * softGlow(g, p, r * 3.5);
            float floorY = vp.y + (0.80 * aspect - vp.y) * si;
            float above = floorY - p.y;
            float2 q = float2((g.x - p.x) / (r * 0.6),
                             (g.y - (floorY + above * 0.7)) / (above * 0.8 + r));
            light += col * energy * 0.11 * exp(-dot(q, q)) * ripple * road;
        }
    }
    // Traffic down the street: tail lights on the near lane, headlights the
    // other way.
    for (int i = 0; i < 6; i++) {
        float d = 1.6 + float(i) * 1.7 + cellHash(int2(i, 3), 41u);
        float si = 1.0 / d;
        bool tail = (i & 1) == 0;
        float lane = tail ? -0.10 : 0.12;
        float2 p = float2(vp.x + lane * si * 2.2, vp.y + (0.74 * aspect - vp.y) * si);
        float r = 0.030 * si + 0.004;
        float gap = 0.11 * si;
        float3 col = tail ? float3(1.0, 0.06, 0.03) * 1.6 : float3(1.0, 0.92, 0.80) * 2.2;
        float pair = defocusDisc(g, p - float2(gap, 0.0), r, aspect)
                   + defocusDisc(g, p + float2(gap, 0.0), r, aspect);
        light += col * pair;
        float2 q = float2((g.x - p.x) / (gap + r), (g.y - p.y - r * 3.0) / (r * 6.0 + 0.02));
        light += col * 0.16 * exp(-dot(q, q)) * ripple;
    }
    // A signal at the corner, green, and its smear on the road.
    float2 sig = float2(0.83, 0.43 * aspect);
    float3 green = float3(0.08, 1.0, 0.42) * 1.2;
    light += green * defocusDisc(g, sig, 0.024, aspect) + green * 0.05 * softGlow(g, sig, 0.08);
    float2 sq = float2((g.x - sig.x) / 0.02, (g.y - 0.93 * aspect) / 0.12);
    light += green * 0.10 * exp(-dot(sq, sq)) * ripple;

    // The air holds the light a little: a low haze over the street.
    c += light;
    c += float3(0.020, 0.024, 0.030) * exp(-pow((v - 0.50) / 0.16, 2.0));
    return c;
}

// ---------------------------------------------------------------------------
// fire: a cabin, the fireplace low in the frame
// ---------------------------------------------------------------------------

static float3 firePlate(float2 uv, float aspect) {
    float2 g = float2(uv.x, uv.y * aspect);
    float2 fire = float2(kHearth.x, kHearth.y * aspect - 0.10);
    float2 off = (g - fire) * float2(1.0, 0.7);
    // How much of the fire's light reaches a point: close and bright, then a
    // long soft tail.
    float lit = 0.10 + 1.5 / (1.0 + dot(off, off) * 14.0);

    // Wooden walls in planks of their own tone.
    float plank = floor(g.x * 8.0);
    float tone = 0.65 + 0.5 * cellHash(int2(int(plank), 0), 3u);
    float grain = 0.85 + 0.3 * valueNoise(float2(g.x * 40.0, g.y * 1.5), 5u, 0);
    float seam = 1.0 - 0.45 * exp(-pow(fract(g.x * 8.0) / 0.035, 2.0));
    float3 wall = float3(0.040, 0.019, 0.008) * tone * grain * seam;
    float3 c = wall * lit;
    // Ceiling beams across the top, their undersides catching the fire.
    float beamY = fract(g.y * 5.0);
    float beam = smoothstep(0.30, 0.0, uv.y) * smoothstep(0.55, 0.6, beamY)
               * (1.0 - smoothstep(0.85, 0.9, beamY));
    c = mix(c, float3(0.05, 0.022, 0.009) * lit * (0.6 + 0.8 * smoothstep(0.6, 0.88, beamY)),
            beam * 0.8);

    // A dark window above, the night outside and the room's glow faint on it.
    float win = softBox(g, float2(0.12, 0.13 * aspect), float2(0.46, 0.38 * aspect), 0.012);
    float3 night = mix(float3(0.003, 0.005, 0.010), float3(0.006, 0.009, 0.014), uv.y / 0.38);
    night += float3(1.0, 0.55, 0.2) * 0.05 * defocusDisc(g, float2(0.38, 0.31 * aspect), 0.010, aspect);
    night += float3(0.03, 0.013, 0.004) * smoothstep(0.24 * aspect, 0.38 * aspect, g.y);
    float bars = max(exp(-pow((g.x - 0.29) / 0.007, 2.0)),
                     exp(-pow((g.y - 0.255 * aspect) / 0.007, 2.0)));
    night = mix(night, wall * lit * 1.4, bars);
    c = mix(c, night, win);

    // The stone surround: each stone a cell, its face lit by how near the fire
    // it is, its lower edge brighter since the light comes from below.
    float stoneArea = softBox(g, float2(0.15, 0.49 * aspect), float2(0.85, aspect * 1.05), 0.008);
    float2 sp = g * float2(8.0, 11.0);
    float row = floor(sp.y);
    int2 sid = int2(floor(sp + float2(row * 0.5, 0.0)));
    float2 sf = fract(sp + float2(row * 0.5, 0.0));
    float mortar = smoothstep(0.0, 0.12, min(min(sf.x, 1.0 - sf.x), min(sf.y, 1.0 - sf.y)));
    float3 stone = float3(0.050, 0.036, 0.026) * (0.5 + 0.8 * cellHash(sid, 7u))
                 * (0.3 + 0.7 * mortar) * (0.8 + 0.4 * sf.y);
    float2 so = (g - fire) * float2(1.0, 1.1);
    stone *= 0.15 + 5.0 / (1.0 + dot(so, so) * 26.0);
    c = mix(c, stone, stoneArea);
    // The mantel beam, its underside lit, with candles on it.
    float mantel = softBox(g, float2(0.11, 0.455 * aspect), float2(0.89, 0.49 * aspect), 0.006);
    float under = smoothstep(0.455 * aspect, 0.49 * aspect, g.y);
    c = mix(c, float3(0.06, 0.026, 0.010) * (0.4 + 2.2 * under * under)
               * (0.6 + 0.6 * exp(-pow((g.x - 0.5) / 0.25, 2.0))), mantel);
    float3 candle = float3(1.0, 0.58, 0.22);
    c += candle * 1.4 * (defocusDisc(g, float2(0.23, 0.432 * aspect), 0.018, aspect)
                        + defocusDisc(g, float2(0.28, 0.425 * aspect), 0.014, aspect)
                        + defocusDisc(g, float2(0.78, 0.43 * aspect), 0.016, aspect));
    c += candle * 0.03 * softGlow(g, float2(0.26, 0.43 * aspect), 0.12);

    // The firebox: sooty, its back wall glowing with heat, coals along its floor.
    float baseY = kHearth.y * aspect;
    float2 ho = (g - float2(0.5, 0.665 * aspect)) / float2(0.23, 0.19 * aspect);
    float arch = ho.y < 0.0 ? length(ho) : abs(ho.x);
    float opening = (1.0 - smoothstep(0.92, 1.0, arch)) * (1.0 - smoothstep(0.98, 1.02, ho.y));
    float backGlow = exp(-pow((g.x - 0.5) / 0.14, 2.0)) * smoothstep(0.50 * aspect, baseY, g.y);
    float3 inside = float3(0.012, 0.006, 0.002) + float3(0.30, 0.09, 0.02) * backGlow;
    float2 bedP = (g - float2(0.5, baseY + 0.008)) / float2(0.13, 0.02);
    float coals = exp(-dot(bedP, bedP)) * (0.5 + 0.9 * valueNoise(g * float2(90.0, 60.0), 63u, 0));
    inside += float3(1.0, 0.30, 0.05) * coals * 1.6;
    c = mix(c, inside, opening);
    // The hearth's stone ledge in front, lit hot from just above.
    float ledge = softBox(g, float2(0.19, 0.855 * aspect), float2(0.81, 0.89 * aspect), 0.006);
    c = mix(c, float3(0.28, 0.12, 0.04) * exp(-pow((g.x - 0.5) / 0.17, 2.0))
               + float3(0.014, 0.009, 0.006), ledge);
    // The glow the fire throws into the room's air.
    c += float3(1.0, 0.42, 0.12) * 0.06 * softGlow(g, fire, 0.32);
    c += float3(1.0, 0.45, 0.14) * 0.025 * softGlow(g, fire, 0.9);
    return c;
}

// ---------------------------------------------------------------------------
// ocean: an empty beach at blue hour
// ---------------------------------------------------------------------------

static float3 oceanPlate(float2 uv, float aspect) {
    float2 g = float2(uv.x, uv.y * aspect);
    float horizon = 0.46;
    float v = uv.y;
    float3 c;
    float sunX = 0.64;
    if (v < horizon) {
        float t = v / horizon;
        c = mix(float3(0.006, 0.016, 0.050), float3(0.040, 0.085, 0.140), pow(t, 1.4));
        c = mix(c, float3(0.09, 0.115, 0.125), pow(t, 6.0) * 0.8);
        c += float3(0.10, 0.065, 0.02) * exp(-pow((v - horizon) / 0.022, 2.0))
           * exp(-pow((g.x - sunX) / 0.5, 2.0));
        // Long soft clouds, darker than the sky with lit undersides near the horizon.
        float cl = fractalNoise(float2(g.x * 1.6, g.y * 6.0), 71u, 5, 0);
        float band = smoothstep(0.45, 0.75, cl) * smoothstep(0.05, 0.25, t)
                   * (1.0 - smoothstep(0.85, 1.0, t));
        c = mix(c, c * 0.55 + float3(0.02, 0.016, 0.018) * t, band);
    } else {
        float t = (v - horizon) / (1.0 - horizon);
        // The sea mirrors the sky, darker, in long swells, with a path of light
        // under the brightest sky.
        float3 sky = mix(float3(0.09, 0.11, 0.12), float3(0.03, 0.07, 0.11), sqrt(t));
        float swell = fractalNoise(float2(g.x * 3.0, g.y * 40.0 / (1.0 + t * 4.0)), 81u, 4, 0);
        c = sky * mix(0.35, 0.65, swell) * (1.0 - t * 0.55) + float3(0.004, 0.018, 0.022);
        float path = exp(-pow((g.x - sunX) / (0.08 + t * 0.35), 2.0)) * (1.0 - t * 0.7);
        c += float3(0.15, 0.13, 0.10) * path * smoothstep(0.35, 0.8, swell) * 0.9;
        // Breaking waves as soft bands of foam, then wet sand that holds the sky.
        for (int i = 0; i < 3; i++) {
            float at = 0.50 + float(i) * 0.13;
            float shape = fractalNoise(float2(g.x * 2.5 + float(i) * 7.0, 0.0), 91u + uint(i), 4, 0);
            float y = at + (shape - 0.5) * 0.05;
            float broken = fractalNoise(float2(g.x * 9.0 + float(i) * 5.0, t * 20.0), 95u + uint(i), 3, 0);
            float foam = exp(-pow((t - y) / (0.010 + 0.014 * float(i)), 2.0))
                       * smoothstep(0.35, 0.75, broken);
            c += float3(0.22, 0.25, 0.27) * foam * (0.42 - float(i) * 0.1);
            c *= 1.0 - 0.25 * exp(-pow((t - y - 0.03) / 0.03, 2.0));
        }
        float sand = smoothstep(0.86, 0.93,
                                t + (valueNoise(float2(g.x * 4.0, 0.0), 97u, 0) - 0.5) * 0.04);
        float3 wet = mix(float3(0.03, 0.04, 0.05), float3(0.05, 0.045, 0.04), t) + sky * 0.25 * path;
        c = mix(c, wet, sand);
    }
    // A boat's light far out.
    c += float3(1.0, 0.7, 0.4) * 0.9 * defocusDisc(g, float2(0.23, horizon * aspect - 0.004), 0.007, aspect);
    c += float3(0.7, 0.85, 1.0) * 0.6 * defocusDisc(g, float2(0.86, horizon * aspect - 0.003), 0.005, aspect);
    return c;
}

// ---------------------------------------------------------------------------
// forest: pines in morning mist
// ---------------------------------------------------------------------------

static float3 forestPlate(float2 uv, float aspect) {
    float2 g = float2(uv.x, uv.y * aspect);
    float2 sun = float2(0.64, 0.22 * aspect);
    float2 so = (g - sun) * float2(1.0, 0.6);
    float glow = 1.0 / (1.0 + dot(so, so) * 7.0);
    // Mist lit from behind: bright and pale where the sun is, deep green toward
    // the edges and the ground.
    float3 air = mix(float3(0.012, 0.028, 0.016), float3(0.20, 0.23, 0.17), glow);
    air += float3(0.55, 0.52, 0.36) * pow(glow, 5.0);
    float3 c = air;
    // Four depths of trunks: far ones thin and nearly lost in the mist, near
    // ones wide, dark and soft.
    for (int layer = 0; layer < 4; layer++) {
        float depth = float(layer) / 3.0;
        float spacing = mix(0.055, 0.30, depth);
        float x = g.x / spacing + float(layer) * 3.7;
        int id = int(floor(x));
        float within = fract(x) - 0.5 - (cellHash(int2(id, layer), 101u) - 0.5) * 0.55;
        float lean = (cellHash(int2(id, layer), 103u) - 0.5) * 0.06;
        float wid = mix(0.07, 0.20, cellHash(int2(id, layer), 107u)) * (0.8 + 0.3 * uv.y);
        float soft = mix(0.02, 0.16, depth * depth);
        float trunk = 1.0 - smoothstep(wid - soft, wid + soft,
                                      abs(within + lean * (uv.y - 0.5) / spacing));
        trunk *= step(mix(0.15, 0.35, depth), cellHash(int2(id, layer), 109u));
        // Atmospheric perspective: the farther, the more lit air in front of the bark.
        float haze = mix(0.82, 0.05, depth);
        float3 bark = float3(0.004, 0.006, 0.004)
                    * (0.7 + 0.6 * valueNoise(float2(g.x * 30.0, g.y * 3.0), 105u, 0));
        float3 rim = float3(0.06, 0.06, 0.04) * pow(glow, 2.0) * (1.0 - depth);
        c = mix(c, mix(bark + rim, air, haze), trunk);
    }
    // Branches closing the top, the moss floor the bottom.
    float canopy = smoothstep(0.45, 0.8,
                              fractalNoise(g * float2(7.0, 9.0), 111u, 4, 0) + (0.12 - uv.y) * 2.4);
    c = mix(c, float3(0.005, 0.012, 0.006), canopy * 0.85);
    float floorY = smoothstep(0.72, 0.9,
                              uv.y + (valueNoise(float2(g.x * 3.0, 0.0), 113u, 0) - 0.5) * 0.06);
    float3 moss = float3(0.010, 0.018, 0.009) * (0.6 + 0.8 * fractalNoise(g * 9.0, 117u, 3, 0));
    moss += float3(0.05, 0.06, 0.03) * glow * smoothstep(0.75, 0.95, uv.y);
    c = mix(c, moss, floorY);
    // Low mist lying in the clearing.
    c += float3(0.06, 0.07, 0.06) * exp(-pow((uv.y - 0.62) / 0.12, 2.0))
       * (0.6 + 0.5 * fractalNoise(g * float2(1.5, 6.0), 119u, 3, 0));
    return c;
}

// ---------------------------------------------------------------------------
// cafe: a corner table on a rainy evening
// ---------------------------------------------------------------------------

static float3 cafePlate(float2 uv, float aspect) {
    float2 g = float2(uv.x, uv.y * aspect);
    float3 c = mix(float3(0.016, 0.009, 0.005), float3(0.045, 0.026, 0.013),
                   smoothstep(0.1, 0.55, uv.y));
    c *= 1.0 - 0.6 * smoothstep(0.6, 1.0, uv.y);
    // The window at the right, the street outside blue and wet.
    float win = softBox(g, float2(0.70, 0.18 * aspect), float2(1.10, 0.62 * aspect), 0.02);
    float3 street = mix(float3(0.006, 0.011, 0.020), float3(0.016, 0.024, 0.034), uv.y / 0.62)
                  * (0.7 + 0.6 * fractalNoise(g * float2(6.0, 3.0), 135u, 3, 0));
    street += float3(0.6, 0.75, 1.0) * 0.25 * defocusDisc(g, float2(0.86, 0.40 * aspect), 0.035, aspect);
    street += float3(1.0, 0.6, 0.25) * 0.35 * defocusDisc(g, float2(0.95, 0.47 * aspect), 0.028, aspect);
    float mullion = exp(-pow((g.x - 0.86) / 0.006, 2.0)) + exp(-pow((g.y - 0.40 * aspect) / 0.006, 2.0));
    c = mix(c, mix(street, float3(0.012, 0.007, 0.004), saturate(mullion)), win);
    // A shelf of bottles and cups behind the counter: small glints, amber and
    // the odd green.
    float3 light = 0.0;
    for (int i = 0; i < 26; i++) {
        float2 h = cellHash2(int2(i, 7), 131u);
        float2 p = float2(0.04 + h.x * 0.62,
                         (0.40 + 0.07 * cellHash(int2(i, 9), 133u) + (i % 2) * 0.06) * aspect);
        float r = 0.008 + 0.014 * h.y;
        float3 col = h.y > 0.85 ? float3(0.35, 0.9, 0.5) : float3(1.0, 0.62, 0.28);
        light += col * (0.25 + 0.6 * cellHash(int2(i, 11), 137u)) * defocusDisc(g, p, r, aspect);
    }
    // String lights along the top, warm and tiny.
    for (int i = 0; i < 18; i++) {
        float x = (float(i) + 0.5) / 18.0 * 1.1 - 0.05;
        float sag = 0.10 + 0.035 * sin(3.14159 * fract(x * 2.0));
        float2 p = float2(x, sag * aspect);
        light += float3(1.0, 0.68, 0.32) * 1.3 * defocusDisc(g, p, 0.011, aspect);
    }
    // Pendant lamps: big warm discs, the nearest one huge and soft.
    float3 lampCol = float3(1.0, 0.56, 0.20);
    float4 lamps[4] = { float4(0.18, 0.21, 0.11, 1.4), float4(0.46, 0.27, 0.075, 1.6),
                        float4(0.64, 0.30, 0.05, 1.8), float4(0.34, 0.33, 0.035, 2.0) };
    for (int i = 0; i < 4; i++) {
        float2 p = float2(lamps[i].x, lamps[i].y * aspect);
        light += lampCol * lamps[i].w * defocusDisc(g, p, lamps[i].z, aspect);
        light += lampCol * 0.06 * lamps[i].w * softGlow(g, p, lamps[i].z * 4.0);
    }
    // The tables catch the lamps as soft horizontal sheens.
    float table = softBox(g, float2(-0.1, 0.66 * aspect), float2(0.75, 0.74 * aspect), 0.03);
    c = mix(c, float3(0.025, 0.013, 0.006), table);
    light += lampCol * 0.08 * table * exp(-pow((g.x - 0.38) / 0.3, 2.0))
           * (0.6 + 0.4 * fractalNoise(g * float2(4.0, 30.0), 139u, 3, 0));
    return c + light;
}

// ---------------------------------------------------------------------------
// train: the dark countryside from a night train, tiling across so it can run past
// ---------------------------------------------------------------------------

static float3 trainPlate(float2 uv, float aspect) {
    float2 g = float2(uv.x, uv.y * aspect);
    float horizon = 0.50;
    float3 c = mix(float3(0.003, 0.006, 0.015), float3(0.016, 0.022, 0.034),
                   smoothstep(0.0, horizon, uv.y));
    // The towns' glow on low clouds, varying along the horizon.
    float town = fractalNoise(float2(uv.x * 4.0, 0.0), 141u, 3, 4);
    c += float3(0.032, 0.026, 0.018) * smoothstep(0.35, 0.8, town)
       * exp(-pow((uv.y - horizon + 0.03) / 0.07, 2.0));
    c *= 0.85 + 0.3 * fractalNoise(float2(uv.x * 6.0, uv.y * 8.0), 143u, 4, 6)
       * smoothstep(horizon, 0.0, uv.y);
    // The land: a dark ridge line, then fields falling toward the tracks.
    float ridge = horizon + (fractalNoise(float2(uv.x * 8.0, 0.0), 147u, 4, 8) - 0.5) * 0.03;
    float land = smoothstep(ridge - 0.004, ridge + 0.004, uv.y);
    float3 field = float3(0.004, 0.005, 0.008)
                 * (0.7 + 0.6 * fractalNoise(float2(uv.x * 10.0, uv.y * 30.0), 149u, 3, 10));
    c = mix(c, field, land);
    // Distant lights in clusters along the horizon and a few lone farms nearer,
    // all wrapping across.
    float3 light = 0.0;
    for (int i = 0; i < 40; i++) {
        float2 h = cellHash2(int2(i, 1), 151u);
        float cluster = floor(h.x * 5.0);
        float x = fract(cluster * 0.211 + 0.07 + (h.y - 0.5) * 0.12);
        float near = step(0.8, cellHash(int2(i, 3), 153u));
        float y = mix(ridge + 0.004 + h.y * 0.01, 0.56 + h.x * 0.08, near) * aspect;
        float r = mix(0.004 + 0.004 * h.y, 0.010 + 0.008 * h.x, near);
        float dx = g.x - x;
        dx -= floor(dx + 0.5);
        float3 col = cellHash(int2(i, 5), 157u) > 0.65 ? float3(0.85, 0.9, 1.0)
                                                      : float3(1.0, 0.55, 0.2);
        light += col * mix(1.6, 2.4, near)
               * defocusDisc(float2(0.5 + dx, g.y), float2(0.5, y), r, aspect);
    }
    return c + light;
}

fragment half4 sgaPlate(SGAVertex in [[stage_in]], constant SGAPlate &p [[buffer(0)]]) {
    float2 uv = in.position.xy / p.size;
    int place = int(p.place + 0.5);
    float3 c;
    switch (place) {
        case 2: c = firePlate(uv, p.aspect); break;
        case 3: c = oceanPlate(uv, p.aspect); break;
        case 4: c = forestPlate(uv, p.aspect); break;
        case 6: c = cafePlate(uv, p.aspect); break;
        case 7: c = trainPlate(uv, p.aspect); break;
        default: c = rainPlate(uv, p.aspect); break;
    }
    return half4(half3(max(c, 0.0)), 1.0h);
}

// A photo, aspect-filled already: into linear light, its brightest parts lifted
// back above 1 so lamps clipped in the JPEG still bloom once the plate blurs.
fragment half4 sgaPhotoPlate(SGAVertex in [[stage_in]], texture2d<float> photo [[texture(0)]],
                             constant SGAPlate &p [[buffer(0)]]) {
    float2 uv = in.position.xy / p.size;
    float3 c = toLinear(photo.sample(linearClamp, uv).rgb);
    float l = luma(c);
    c *= 1.0 + 3.0 * pow(smoothstep(0.55, 1.0, l), 2.0);
    return half4(half3(c), 1.0h);
}

// One mip from the one above: thirteen taps in a rough disc (a separable tent
// would leave blurred lights square).
static float3 mipReduce(texture2d<float> above, sampler s, float2 position) {
    float2 size = float2(above.get_width(), above.get_height());
    float2 uv = position * 2.0 / size;
    float2 o = 1.0 / size;
    float3 c = above.sample(s, uv).rgb * 0.125;
    c += (above.sample(s, uv + float2(-o.x, -o.y)).rgb + above.sample(s, uv + float2(o.x, -o.y)).rgb
        + above.sample(s, uv + float2(-o.x, o.y)).rgb + above.sample(s, uv + float2(o.x, o.y)).rgb) * 0.125;
    c += (above.sample(s, uv + float2(-2.0 * o.x, 0.0)).rgb + above.sample(s, uv + float2(2.0 * o.x, 0.0)).rgb
        + above.sample(s, uv + float2(0.0, -2.0 * o.y)).rgb + above.sample(s, uv + float2(0.0, 2.0 * o.y)).rgb) * 0.0625;
    c += (above.sample(s, uv + 2.0 * float2(-o.x, -o.y)).rgb + above.sample(s, uv + 2.0 * float2(o.x, -o.y)).rgb
        + above.sample(s, uv + 2.0 * float2(-o.x, o.y)).rgb + above.sample(s, uv + 2.0 * float2(o.x, o.y)).rgb) * 0.03125;
    return c;
}

fragment half4 sgaDownsample(SGAVertex in [[stage_in]], texture2d<float> above [[texture(0)]]) {
    return half4(half3(mipReduce(above, linearClamp, in.position.xy)), 1.0h);
}

// The same for a plate that tiles across, so its mips stay seamless where it wraps.
fragment half4 sgaDownsampleWrap(SGAVertex in [[stage_in]], texture2d<float> above [[texture(0)]]) {
    return half4(half3(mipReduce(above, linearWrapX, in.position.xy)), 1.0h);
}
