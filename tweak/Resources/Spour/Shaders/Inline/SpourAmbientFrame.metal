// SpourAmbientFrame - the plate behind the glass with the sounds' light and
// weather on it, the water on the glass refracting it, and the embers in front.
// One pass, then the embers added on top.
#ifndef SGA_COMPOSED
#include "SpourAmbientCommon.metal"
#endif

// Four tileable noises made once: r large, g medium, b small, a fine.
fragment half4 sgaNoiseTexture(SGAVertex in [[stage_in]]) {
    float2 uv = in.position.xy / 256.0;
    return half4(fractalNoise(uv * 4.0, 301u, 4, 4),
                 fractalNoise(uv * 8.0, 303u, 4, 8),
                 fractalNoise(uv * 16.0, 307u, 3, 16),
                 valueNoise(uv * 48.0, 311u, 48));
}

// One plate pair sample: each plate with its own scroll and wrap, mixed by `blend`.
static float3 samplePlatePair(texture2d<float> a, texture2d<float> b, constant SGAFrame &f,
                              float2 pu, float lod, bool smooth) {
    float3 ca = 0.0, cb = 0.0;
    if (f.plateBlend < 0.998) {
        float2 u = float2(pu.x + f.scrollA, pu.y);
        if (smooth) ca = f.scrollA != 0.0 ? smoothSample(a, linearWrapX, u, lod)
                                         : smoothSample(a, linearClamp, u, lod);
        else ca = f.scrollA != 0.0 ? a.sample(linearWrapX, u, level(lod)).rgb
                                  : a.sample(linearClamp, u, level(lod)).rgb;
    }
    if (f.plateBlend > 0.002) {
        float2 u = float2(pu.x + f.scrollB, pu.y);
        if (smooth) cb = f.scrollB != 0.0 ? smoothSample(b, linearWrapX, u, lod)
                                         : smoothSample(b, linearClamp, u, lod);
        else cb = f.scrollB != 0.0 ? b.sample(linearWrapX, u, level(lod)).rgb
                                  : b.sample(linearClamp, u, level(lod)).rgb;
    }
    return mix(ca, cb, f.plateBlend);
}

// The fire's light: the scene's lit parts breathe with the flicker (the cabin's
// own fire most), and a warm glow rises from below the frame when the fire
// plays over another place.
static float3 firelight(float3 c, float2 su, constant SGAFrame &f) {
    if (f.fire < 0.001) return c;
    float flicker = mix(f.fireLeft, f.fireRight, smoothstep(0.15, 0.85, su.x));
    float2 o = (su - float2(0.5, 0.95)) * float2(1.0, 0.75);
    float reach = exp(-dot(o, o) * 3.0);
    float bright = smoothstep(0.05, 1.2, luma(c));
    float3 warm = float3(1.0, 0.46, 0.15);
    c *= 1.0 + f.fire * (flicker - 0.8) * (0.5 * reach + 0.9 * bright) * warm;
    float below = smoothstep(0.45, 1.1, su.y);
    return c + warm * f.fire * flicker * (0.035 * below * below + 0.008 * reach);
}

// Lightning: the clouds lit from inside around the bolt, the whole scene's
// exposure lifted in cold light.
static float3 lightning(float3 c, float2 su, float cloud, constant SGAFrame &f) {
    if (f.flash < 0.001) return c;
    float sky = smoothstep(0.72, 0.0, su.y);
    float near = exp(-pow((su.x - f.flashX) / 0.42, 2.0));
    float3 cold = float3(0.64, 0.76, 1.0);
    float3 lit = cold * f.flash * (sky * (0.035 + 0.11 * near) * (0.25 + 1.5 * cloud * cloud) + 0.006);
    return c * (1.0 + f.flash * 1.1 * cold) + lit;
}

// The cabin's fire, live and out of focus: an envelope narrowing as it rises,
// its emission two layers of noise moving up through it (the slower one bending
// the faster), so tongues form, tear off and fade.
static float3 hearthFlames(float2 su, float clock, float flicker, constant SGAFrame &f) {
    float2 g = float2(su.x, su.y * f.aspect);
    float2 q = float2((g.x - kHearth.x) / 0.16, (kHearth.y * f.aspect - g.y) / 0.34);
    if (abs(q.x) > 1.7 || q.y < -0.3 || q.y > 1.35) return 0.0;
    float rise = clock * 1.15;
    float slow = fractalNoise(float2(q.x * 1.8, q.y * 1.3 - rise * 0.8), 701u, 3, 0);
    float fast = fractalNoise(float2(q.x * 3.2 + (slow - 0.5) * 2.0, q.y * 2.4 - rise * 1.7), 709u, 3, 0);
    float sway = (slow - 0.5) * 0.7 * q.y;
    float width = 0.82 * pow(saturate(1.0 - q.y * 0.85), 0.6) + 0.06;
    float body = exp(-pow((q.x - sway) / width, 2.0));
    float heat = body * (1.15 - q.y * 0.9) + (fast - 0.5) * 1.1 * (0.3 + q.y) - 0.12;
    heat = saturate(heat) * smoothstep(-0.3, 0.02, q.y) * (1.0 - smoothstep(0.75, 1.3, q.y))
         * (0.75 + 0.35 * flicker);
    float3 colour = mix(float3(0.55, 0.06, 0.01), float3(1.0, 0.36, 0.06), smoothstep(0.05, 0.4, heat));
    colour = mix(colour, float3(1.0, 0.70, 0.32), smoothstep(0.55, 0.95, heat));
    return colour * heat * heat * 3.2;
}

// A 40 pt thumbnail graded to read as a picture: more exposure, contrast and
// colour, rolled off before white.
static float3 thumbnailGrade(float3 shown, float grade) {
    if (grade <= 0.0) return shown;
    float3 light = toLinear(saturate(shown)) * (1.0 + 0.9 * grade);
    float3 s = toSRGB(light / (1.0 + light * 0.3 * grade));
    s = (s - 0.35) * (1.0 + 0.3 * grade) + 0.35;
    float l = luma(s);
    return saturate(mix(float3(l), s, 1.0 + 0.25 * grade));
}

// Rain falling out there, behind the glass: thin streaks in two depths, slanted
// by the wind, catching whatever light is behind them.
static float rainfall(float2 g, float clock, constant SGAFrame &f) {
    float total = 0.0;
    for (int layer = 0; layer < 2; layer++) {
        float lane = layer == 0 ? 0.016 : 0.009;
        float speed = layer == 0 ? 2.4 : 1.6;
        float len = layer == 0 ? 0.11 : 0.06;
        float width = layer == 0 ? 0.0030 : 0.0018;
        float cell = layer == 0 ? 0.55 : 0.35;
        uint seed = 401u + uint(layer) * 13u;
        float2 q = float2(g.x - g.y * f.slant, g.y);
        float column = floor(q.x / lane);
        int ci = int(column);
        float v = speed * (0.8 + 0.4 * cellHash(int2(ci, 0), seed));
        float y = q.y - clock * v + cellHash(int2(ci, 1), seed) * cell;
        int cy = int(floor(y / cell));
        float fy = (y / cell - floor(y / cell)) * cell;
        float present = step(cellHash(int2(ci, cy), seed + 2u), f.rain * 0.6);
        float x = (q.x / lane - column - 0.5 - (cellHash(int2(ci, cy), seed + 3u) - 0.5) * 0.7) * lane;
        float across = exp(-pow(x / width, 2.0));
        float along = smoothstep(0.0, len * 0.6, fy) * (1.0 - smoothstep(len * 0.8, len, fy));
        total += present * across * along * (layer == 0 ? 1.0 : 0.55);
    }
    return total;
}

// The room's ambient light from the plates' last mips, held down: a fire or
// lamp in the plate would otherwise lift fog and mist into beige.
static float3 ambientAverage(texture2d<float> plateA, texture2d<float> plateB, constant SGAFrame &f) {
    float3 avg = mix(plateA.sample(linearClamp, float2(0.5), level(16.0)).rgb,
                     plateB.sample(linearClamp, float2(0.5), level(16.0)).rgb, f.plateBlend);
    return avg * min(1.0, 0.025 / max(luma(avg), 1e-4));
}

// Everything out there behind the glass, soft anyway, at half the water map's
// resolution over the whole scene: the plate blurred by distance and
// condensation, and the light and weather on it.
fragment half4 sgaBackground(SGAVertex in [[stage_in]], constant SGAFrame &f [[buffer(0)]],
                             texture2d<float> plateA [[texture(0)]], texture2d<float> plateB [[texture(1)]],
                             texture2d<float> cleared [[texture(3)]], texture2d<float> noise [[texture(4)]]) {
    float2 su = in.position.xy / f.resolution;
    float2 g = float2(su.x, su.y * f.aspect);
    float clock = f.time;

    float2 pu = (su - 0.5) / f.zoom + 0.5 + f.sway;
    float4 big = noise.sample(repeatSampler, g * 0.31 + float2(clock * 0.003, 0.0));
    if (f.ocean > 0.001) {
        // The swell moves the sea's reflections slowly, more toward the shore.
        float swell = noise.sample(repeatSampler,
                                   float2(g.x * 0.6 + clock * 0.012, g.y * 1.4 - clock * 0.02)).r - 0.5;
        pu.y += f.ocean * 0.006 * swell * smoothstep(0.46, 0.75, su.y);
    }

    // Condensation, heavier low on the glass and where no drop has run lately.
    float2 swept = cleared.sample(linearClamp, su).rg;
    float fogNoise = noise.sample(repeatSampler, g * 1.3).g;
    float fog = f.fog * (1.0 - swept.g)
              * smoothstep(0.2, 0.75, fogNoise * 0.8 + 0.25 + su.y * 0.3);
    float3 avg = ambientAverage(plateA, plateB, f);

    float3 bg = samplePlatePair(plateA, plateB, f, pu, f.blur + fog * 1.3, true);
    bg = firelight(bg, su, f);
    if (f.hearth > 0.01) {
        float flicker = mix(f.fireLeft, f.fireRight, smoothstep(0.35, 0.65, su.x));
        float live = f.hearth * smoothstep(0.0, 0.3, f.fire);
        bg += hearthFlames(su, clock, flicker, f) * live;
        // The room takes the fire's light and flicker: walls, beams, ceiling.
        float2 o = (float2(su.x, su.y * f.aspect) - float2(kHearth.x, kHearth.y * f.aspect - 0.12))
                 * float2(1.0, 0.65);
        float spill = 0.07 / (1.0 + dot(o, o) * 8.0) + 0.012 * smoothstep(0.3, 0.0, su.y);
        bg += float3(1.0, 0.44, 0.14) * spill * (flicker - 0.15) * live;
    }
    bg = lightning(bg, su, big.r, f);

    if (f.cafe > 0.001) {
        // People move between the lamps and the eye: each light swells and dims.
        float shimmer = noise.sample(repeatSampler, g * 1.6 + float2(clock * 0.011, -clock * 0.007)).b - 0.5;
        bg *= 1.0 + f.cafe * 0.7 * shimmer * smoothstep(0.03, 0.5, luma(bg));
    }
    if (f.forest > 0.001) {
        // Shafts of light falling through the canopy from up right, visible
        // where the air holds mist.
        float2 from = su - float2(0.72, -0.25);
        float angle = atan2(from.x, from.y * f.aspect);
        float rays = noise.sample(repeatSampler, float2(angle * 0.9 + clock * 0.0025, clock * 0.0015)).g;
        rays = smoothstep(0.42, 0.74, rays) * smoothstep(1.5, 0.15, length(from * float2(1.0, 0.7)));
        float haze = 0.5 + big.g;
        bg += float3(0.85, 0.95, 0.62) * rays * haze * f.forest * 0.16;
    }
    if (f.train > 0.001) {
        for (int i = 0; i < 4; i++) {
            float4 l = f.trainLights[i];
            if (l.w <= 0.0) continue;
            // A defocused light smeared by the speed, fading along its tail.
            float2 p = float2(su.x, su.y * f.aspect);
            float2 a = float2(l.x, l.y * f.aspect), b = a + float2(l.z, 0.0);
            float along = clamp((p.x - a.x) / max(l.z, 1e-4), 0.0, 1.0);
            float d = length(p - mix(a, b, along));
            float streak = (0.7 * exp(-pow(d / 0.016, 2.0)) + 0.3 * exp(-pow(d / 0.05, 2.0)))
                         * mix(1.0, 0.4, along);
            float3 col = (i & 1) ? float3(1.0, 0.72, 0.42) : float3(0.82, 0.88, 1.0);
            bg += col * l.w * streak * f.train * 0.6;
        }
    }
    if (f.wind > 0.001) {
        // Mist rolling past in two layers, one bending the other, lit by the
        // scene it hangs in.
        float2 drift = float2(clock * (0.004 + 0.016 * f.wind), clock * 0.001);
        float4 m1 = noise.sample(repeatSampler, g * float2(0.42, 0.85) - drift);
        float4 m2 = noise.sample(repeatSampler,
                                g * float2(0.85, 1.5) - drift * 1.8 + (m1.rg - 0.5) * 0.45);
        float mist = smoothstep(0.42, 0.88, m1.r * 0.55 + m2.g * 0.6)
                   * (0.55 + 0.45 * smoothstep(0.2, 0.75, su.y));
        float3 mistColour = avg * 0.9 + bg * 0.35 + float3(0.003, 0.0035, 0.0045);
        bg = mix(bg, mistColour, mist * f.wind * 0.32);
    }
    // Fogged glass scatters a little light of its own.
    bg = mix(bg, bg * 0.85 + avg * 0.22 + float3(0.0022, 0.0030, 0.0042), fog * 0.6);

    return half4(half3(bg), 1.0h);
}

fragment half4 sgaComposite(SGAVertex in [[stage_in]], constant SGAFrame &f [[buffer(0)]],
                            texture2d<float> plateA [[texture(0)]], texture2d<float> plateB [[texture(1)]],
                            texture2d<float> water [[texture(2)]], texture2d<float> background [[texture(3)]],
                            texture2d<float> noise [[texture(4)]]) {
    float2 uv = in.position.xy / f.resolution;
    float2 su = f.view.xy + uv * f.view.zw;
    float2 g = float2(su.x, su.y * f.aspect);
    float clock = f.time;

    // The water's height and slope from one gather: the slope is the lens.
    float4 hs = water.gather(linearClamp, su);
    float h = dot(hs, float4(0.25));
    float2 grad = float2((hs.y + hs.z) - (hs.x + hs.w), (hs.x + hs.y) - (hs.z + hs.w)) * 0.5;
    float wet = smoothstep(0.06, 0.55, h);

    float3 bg = background.sample(linearClamp, su).rgb;
    float3 avg = ambientAverage(plateA, plateB, f);
    if (f.ocean > 0.001 && su.y > 0.45) {
        // Glints where two moving wave patterns peak together, on the parts of
        // the sea already lit.
        float a = noise.sample(repeatSampler,
                               float2(g.x * 5.0 + clock * 0.021, g.y * 22.0 - clock * 0.034)).a;
        float b = noise.sample(repeatSampler,
                               float2(g.x * 6.3 - clock * 0.017, g.y * 27.0 + clock * 0.029)).a;
        float glint = pow(saturate(a * b * 1.7), 7.0) * smoothstep(0.46, 0.52, su.y);
        bg += float3(1.0, 0.92, 0.82) * glint * f.ocean * (0.03 + luma(bg) * 6.0);
    }
    if (f.rain > 0.001) {
        float fall = rainfall(g, clock, f);
        bg += fall * (avg * 0.25 + bg * 0.10 + 0.0008);
    }
    float3 colour = bg;
    if (wet > 0.0) {
        // A drop is a lens: it shows a wide patch of the scene, flipped, and
        // sharper than the blurred view around it. h * slope runs linearly from
        // the centre, so the image inverts evenly to the rim.
        float slope = length(grad);
        float2 bend = 17.0 * h * grad / f.waterSize;
        float2 pr = (su + bend - 0.5) / f.zoom + 0.5 + f.sway;
        float rim = smoothstep(1.6, 5.0, slope);
        float3 seen = samplePlatePair(plateA, plateB, f, pr, 0.4 + rim * 1.5, false) * 1.12;
        seen = firelight(seen, su + bend, f);
        float cloud = f.flash > 0.001
            ? noise.sample(repeatSampler,
                           (g + bend * float2(1.0, f.aspect)) * 0.31 + float2(clock * 0.003, 0.0)).r
            : 0.0;
        seen = lightning(seen, su + bend, cloud, f);
        // The rim bends light in from the dark room behind the viewer, so it
        // reads as a dark edge. Small beads are mostly rim; they darken less, or
        // the glass looks peppered.
        float body = smoothstep(0.4, 3.0, h);
        float3 inside = seen * (0.95 - (0.3 + 0.6 * body) * rim) + avg * 0.08 * rim;
        // Light the lens gathers into its lower side.
        inside += seen * 0.6 * smoothstep(0.15, 1.2, -grad.y) * (1.0 - rim);
        // A drop gathers from a wide cone, so against a dark scene it reads brighter.
        inside += bg * 0.22 * body * (1.0 - rim);
        float3 n = normalize(float3(-grad * 0.8, 1.0));
        float3 halfway = normalize(float3(-0.30, -0.62, 0.55) + float3(0.0, 0.0, 1.0));
        float spec = pow(saturate(dot(n, halfway)), 260.0);
        inside += f.lampTint.rgb * spec * (0.35 + 5.0 * f.flash) * body;
        colour = mix(bg, inside, wet);
    }

    // Darker toward the edges, under the controls and the status bar, so white
    // on it reads.
    float2 vq = (su - float2(0.5, 0.45)) * float2(1.1, 0.75);
    colour *= 1.0 - 0.45 * dot(vq, vq);
    colour *= mix(1.0, 0.5, smoothstep(0.55, 1.0, su.y));
    colour *= mix(1.0, 0.72, smoothstep(0.14, 0.0, su.y));
    colour *= f.brightness;

    // A soft shoulder so lamps roll off into white rather than clip.
    float3 knee = 0.72;
    colour = select(colour, knee + (1.0 - knee) * (1.0 - exp(-(colour - knee) / (1.0 - knee))),
                    colour > knee);
    float3 shown = toSRGB(colour);

    // Film grain for the brown noise, moving every frame and strongest in the
    // mids; a dither always.
    int2 px = int2(in.position.xy);
    uint seed = uint(f.grainSeed);
    float grain = cellHash(px, seed) + cellHash(px, seed + 7u) - 1.0;
    float mids = luma(shown);
    shown += grain * f.noise * 0.075 * (0.3 + mids * (1.0 - mids) * 2.8);
    shown = thumbnailGrade(shown, f.grade);
    shown += (cellHash(px, 977u) + cellHash(px, 983u) - 1.0) / 255.0;
    return half4(half3(saturate(shown)), 1.0h);
}

struct EmberVaryings {
    float4 position [[position]];
    float2 local;    // along, across, in units of the ember's width
    float half_;     // the streak's half length in the same units
    float4 colour;
};

// One quad per ember, laid along its velocity and as long as the way it moves
// while a 1/20 s shutter is open.
vertex EmberVaryings sgaEmberVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                   const device SGAEmber *embers [[buffer(0)]],
                                   constant SGAFrame &f [[buffer(1)]]) {
    SGAEmber e = embers[iid];
    float2 v = e.velocity;
    float speed = length(v);
    float2 dir = speed > 1e-5 ? v / speed : float2(0.0, -1.0);
    float2 side = float2(-dir.y, dir.x);
    float halfLen = speed * (1.0 / 20.0) * 0.5 / e.size;
    float2 corner = float2(float(vid & 1u), float(vid >> 1u)) * 2.0 - 1.0;
    float2 local = float2(corner.x * (halfLen + 2.5), corner.y * 2.5);
    float2 g = e.position - v * (1.0 / 60.0) + (dir * local.x + side * local.y) * e.size;
    float2 su = float2(g.x, g.y / f.aspect);
    float2 uv = (su - f.view.xy) / f.view.zw;
    EmberVaryings out;
    out.position = float4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0);
    out.local = local;
    out.half_ = halfLen;
    // Cooling from white-yellow through orange to a dull red as it rises.
    float3 hot = mix(float3(0.85, 0.16, 0.02), float3(1.0, 0.52, 0.12), smoothstep(0.0, 0.6, e.heat));
    hot = mix(hot, float3(1.0, 0.85, 0.55), smoothstep(0.7, 1.0, e.heat));
    out.colour = float4(hot, e.alpha * f.brightness * f.fire);
    return out;
}

fragment half4 sgaEmberFragment(EmberVaryings in [[stage_in]]) {
    float along = max(abs(in.local.x) - in.half_, 0.0);
    float d2 = along * along + in.local.y * in.local.y;
    // The same light spread over the streak: a longer one is fainter per pixel.
    float energy = 1.0 / (1.0 + in.half_ * 0.6);
    float a = exp(-d2 * 1.6) * energy * in.colour.a;
    return half4(half3(in.colour.rgb * a), 0.0h);
}

// A thumbnail's crop of the full render, averaged over each pixel's footprint
// so drops do not sparkle.
fragment half4 sgaCopy(SGAVertex in [[stage_in]], constant SGAFrame &f [[buffer(0)]],
                       texture2d<float> source [[texture(0)]]) {
    float2 uv = in.position.xy / f.resolution;
    float2 su = f.view.xy + uv * f.view.zw;
    float2 footprint = f.view.zw / f.resolution / 3.0;
    float3 c = 0.0;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++)
            c += source.sample(linearClamp, su + float2(x, y) * footprint).rgb;
    }
    return half4(half3(thumbnailGrade(c / 9.0, f.grade)), 1.0h);
}
