// SpourGlassMark - the welcome mark's glass, lit live.
//
// The still of the mark (base) and its surface map (shape: x/y normal, b thickness)
// are lit by drifting studio beams that lean with the phone. A tap sends a crest of
// refraction through the picture, and while `sparkle` is on the rims catch glints and
// the glass carries flakes. An optional lamp behind the glass adds its glow and god
// rays.
//
// Written for Spour from the effect's behaviour. The two integer hashes are the
// well-known David Hoskins style hashes (public domain).

#include <metal_stdlib>
using namespace metal;

// The uniform block is the port's ABI: same struct name, fields and order.
struct GlassUniforms {
    float2 tilt;      // phone lean in uv (x right, y down), clamped to `limit`
    float time;       // seconds since the mark arrived
    float aspect;     // picture width / height
    float strength;   // added light over the still
    float leanGain;   // how far the lean shifts the beams
    float shiftGain;  // how far the lean shifts the picture under the glass
    float limit;      // largest lean
    float spot;       // 1: a bright hologram spot slides against the lean
    float sparkle;    // 1: rim glints and glass flakes
    float tapTime;    // seconds since the last tap (large when none)
    float seeThrough; // 1: the dark glass lets a light page through
    float2 tap;       // tap position, picture heights from the middle
    float lamp;       // >0: the banner lamp's brightness behind the glass
    float pad2;
    float4 frame;     // picture rect in the target: uv origin and size
};

struct GlassVaryings {
    float4 position [[position]];
    float2 uv;
};

vertex GlassVaryings glass_vertex(uint vid [[vertex_id]]) {
    float2 corner = float2((vid << 1) & 2, vid & 2);
    GlassVaryings out;
    out.position = float4(corner * 2.0 - 1.0, 0.0, 1.0);
    out.uv = float2(corner.x, 1.0 - corner.y);
    return out;
}

// The streaks inside the mark run up and to the right; this is the axis we read
// their position along (uv, y down).
constant float2 kBeamAxis = float2(0.515, 0.857);

// One soft band per period. The width is in periods, and both edges are soft so
// the 8-bit surface map does not draw its steps as hard lines.
static float beamBand(float along, float periods, float phase, float width) {
    float f = fract(along * periods + phase);
    float edge = min(f, 1.0 - f) / width;
    return exp(-edge * edge);
}

// The light a bevel reflects: a few drifting beams of different widths, then
// tighter, hotter ones.
static float studioLight(float along, float clock) {
    float light = beamBand(along, 1.3, 0.80 + clock * 0.045, 0.07) * 0.5;
    light += beamBand(along, 2.1, 0.10 - clock * 0.030, 0.09) * 0.6;
    light += beamBand(along, 3.7, 0.55 + clock * 0.038, 0.035) * 1.3;
    light += beamBand(along, 6.3, 0.30 - clock * 0.024, 0.03) * 0.9;
    return light;
}

// Hoskins-style integer hashes, public domain.
static float hash12(float2 p) {
    float3 q = fract(float3(p.x, p.y, p.x) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

static float2 hash22(float2 p) {
    float3 q = fract(float3(p.x, p.y, p.x) * float3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.xx + q.yz) * q.zy);
}

// The 3x3 cells around a point, in the order the stars are accumulated.
constant int2 kNeighbours[9] = {
    int2(-1, -1), int2(0, -1), int2(1, -1),
    int2(-1, 0),  int2(0, 0),  int2(1, 0),
    int2(-1, 1),  int2(0, 1),  int2(1, 1)
};

// Four-point star glints on the glass, most of them on the rims. A glint flashes
// when the lean lines its facet up with the light, and now and then on its own.
static float3 glintField(float2 p, float2 lean, float clock, float pixel,
                         float limit, float2 aspect,
                         texture2d<float> base, texture2d<float> shape, sampler s) {
    float3 sum = 0.0;
    const float cell = 0.11;
    float2 cellIndex = floor(p / cell);
    for (int n = 0; n < 9; n++) {
        float2 id = cellIndex + float2(kNeighbours[n]);
        if (hash12(id) > 0.5) continue;
        float2 centre = (id + 0.15 + 0.7 * hash22(id)) * cell;
        float2 centreUV = centre / aspect + 0.5;
        float4 atCentre = base.sample(s, centreUV, level(0));
        if (atCentre.a < 0.6) continue;
        float2 normal = shape.sample(s, centreUV, level(0)).rg * 2.0 - 1.0;
        float rim = smoothstep(0.04, 0.35, pow(1.0 - sqrt(saturate(1.0 - dot(normal, normal))), 2.0));
        float phase = fract(clock / (3.5 + 5.0 * hash12(id + 7.0)) + hash12(id + 3.0));
        float spark = smoothstep(0.0, 0.04, phase) * (1.0 - smoothstep(0.04, 0.13, phase));
        float2 miss = lean - (hash22(id + 11.0) * 2.0 - 1.0) * limit;
        float caught = exp(-dot(miss, miss) / (0.035 * 0.035));
        float k = max(spark * 0.35, caught) * (0.25 + 0.75 * rim);
        if (k < 0.003) continue;
        float size = (0.045 + 0.03 * hash12(id + 17.0)) * (0.6 + 0.4 * k);
        float2 d = p - centre;
        // Every star's rays sit at 30 degrees.
        d = float2(0.866 * d.x - 0.5 * d.y, 0.5 * d.x + 0.866 * d.y);
        float rayWidth = max(size * 0.035, pixel * 0.7);
        float core = exp(-dot(d, d) / (size * size * 0.025));
        float rays = exp(-abs(d.x) / rayWidth) * exp(-d.y * d.y / (size * size * 0.5))
                   + exp(-abs(d.y) / rayWidth) * exp(-d.x * d.x / (size * size * 0.5));
        float3 colour = mix(float3(1.0), 0.5 + 0.5 * atCentre.rgb / max(atCentre.a, 0.01), 0.35);
        sum += (core * 1.4 + rays * 0.55) * k * colour;
    }
    return sum;
}

// Flakes in the glass: tiny mirrors at their own angles, lit only while the lean
// points them at the light. They drift a little so a still phone still twinkles.
static float flakeField(float2 p, float2 lean, float clock, float pixel, float limit) {
    float sum = 0.0;
    const float cell = 0.022;
    float2 cellIndex = floor(p / cell);
    float sigma = max(0.006, pixel * 1.3);
    for (int n = 0; n < 9; n++) {
        float2 id = cellIndex + float2(kNeighbours[n]);
        if (hash12(id + 1.7) > 0.7) continue;
        float2 centre = (id + 0.2 + 0.6 * hash22(id + 2.3)) * cell;
        float2 facet = (hash22(id + 5.1) * 2.0 - 1.0) * limit * 1.1
                     + 0.03 * float2(sin(clock * 0.7 + id.x * 1.3), cos(clock * 0.6 + id.y * 1.7));
        float2 miss = lean - facet;
        float caught = exp(-dot(miss, miss) / (0.04 * 0.04));
        if (caught < 0.01) continue;
        float2 d = p - centre;
        float r2 = dot(d, d) / (sigma * sigma);
        sum += (exp(-r2) + 0.12 * exp(-r2 * 0.12)) * caught;
    }
    return sum;
}

// The banner's lamp: a tall soft light behind the glass, sliding from the mark's
// left edge to the word's end and back every 6 s. `q` and `lx` are picture heights
// from the middle.
static float lampAt(float2 q, float lx) {
    float2 e = float2((q.x - lx) / 0.15, q.y / 0.8);
    return exp(-dot(e, e));
}

// White light with half of the glass's own colour in it. `c` is premultiplied.
static float3 lampColour(float4 c) {
    float3 own = c.a > 0.002 ? c.rgb / c.a : float3(1.0);
    own /= max(max(max(own.r, own.g), own.b), 0.05);
    return mix(float3(1.0, 0.95, 0.92), own, 0.5);
}

// Premultiplied out. The pictures were lit against black, so see-through keeps
// only their light: alpha as small as the colour allows.
static float4 finishGlass(float3 rgb, float alpha, float seeThrough) {
    rgb = min(rgb, 1.0);
    if (seeThrough > 0.5) alpha = max(max(rgb.r, rgb.g), rgb.b);
    if (alpha < 0.002) return float4(0.0);
    return float4(rgb, alpha);
}

// The tap's ripple: refraction in the picture and a crest that catches light.
struct TapRipple {
    float2 uv;
    float crest;
};

static TapRipple tapRipple(float2 uv, float2 aspect, float tapAge, float2 tapAt) {
    TapRipple out;
    out.uv = uv;
    out.crest = 0.0;
    if (tapAge >= 2.5) return out;
    float2 d = (uv - 0.5) * aspect - tapAt;
    float dist = length(d);
    float front = tapAge * 1.4;
    float ring = exp(-pow((dist - front) / 0.07, 2.0)) * exp(-tapAge * 2.6)
               * smoothstep(0.0, 0.05, tapAge);
    out.uv = uv - normalize(d + 1e-5) * cos((dist - front) * 45.0) * ring * 0.02 / aspect;
    out.crest = ring;
    return out;
}

// What the surface map says about this point, plus the picture under it.
struct GlassBody {
    float4 colour;  // premultiplied picture
    float alpha;
    float3 tint;    // the picture's colour, normalised
    float height;   // 0 at the rims, 1 on the tops
    float2 normal;  // x right, y up
    float facing;   // n.z
    float fresnel;
};

static GlassBody readGlassBody(texture2d<float> base, texture2d<float> shape, sampler s,
                               float2 uv, float2 aspect, float2 lean, float shiftGain) {
    float3 surface = shape.sample(s, uv).rgb;
    GlassBody body;
    body.normal = surface.rg * 2.0 - 1.0;
    body.height = surface.b;
    body.facing = sqrt(saturate(1.0 - dot(body.normal, body.normal)));

    // Thick glass carries its picture a little with the lean while the outline
    // stays put: coverage comes from the unshifted sample, so a thin stroke can
    // not lose its inside.
    float4 plain = base.sample(s, uv);
    float4 shifted = base.sample(s, uv - lean * body.height * 0.04 * shiftGain / aspect);
    float w = smoothstep(0.05, 0.5, shifted.a);
    body.colour = float4(mix(plain.rgb, shifted.rgb / max(shifted.a, 0.001) * plain.a, w), plain.a);
    body.alpha = body.colour.a;

    body.tint = body.alpha > 0.002 ? body.colour.rgb / body.alpha : float3(1.0);
    float peak = max(max(body.tint.r, body.tint.g), body.tint.b);
    body.tint = mix(float3(1.0), body.tint / max(peak, 0.05), 0.55);
    body.fresnel = 0.04 + 0.96 * pow(1.0 - body.facing, 2.0);
    return body;
}

// Reflections: what a surface tilted by the normal sees, plus where it is, so a
// beam runs along a rim as it slides.
static float3 rimReflections(float2 p, float2 normalUV, float2 lean, float gain,
                             float clock, float3 tint, float fresnel) {
    float3 env;
    for (int ch = 0; ch < 3; ch++) {
        // Red bends least and blue most: the rims split into rainbow fringes.
        float2 bent = normalUV * (0.9 + 0.1 * float(ch));
        float x = dot(p * 0.7 + bent * 0.55 + lean * 0.8 * gain, kBeamAxis);
        env[ch] = studioLight(x, clock);
    }
    return env * fresnel * tint * 2.0;
}

fragment float4 glass_fragment(GlassVaryings in [[stage_in]],
                               texture2d<float> base [[texture(0)]],
                               texture2d<float> shape [[texture(1)]],
                               constant GlassUniforms &u [[buffer(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_zero);
    float2 aspect = float2(u.aspect, 1.0);
    float2 uv = (in.uv - u.frame.xy) / u.frame.zw;
    float pixel = abs(dfdy(uv.y));   // one pixel, in picture heights
    float clock = u.time;
    float2 lean = u.tilt;

    TapRipple ripple = tapRipple(uv, aspect, u.tapTime, u.tap);
    GlassBody body = readGlassBody(base, shape, s, ripple.uv, aspect, lean, u.shiftGain);
    float2 p = (uv - 0.5) * aspect;
    float2 normalUV = float2(body.normal.x, -body.normal.y);

    float3 light = rimReflections(p, normalUV, lean, u.leanGain, clock, body.tint, body.fresnel);

    // Light through the tops: the same beams, fainter and in the glass's colour,
    // sliding the other way.
    float x2 = dot(p * 0.9 - normalUV * 0.3 + lean * 0.5 * u.leanGain, kBeamAxis) + 0.37;
    float3 through = studioLight(x2, -clock * 1.3) * body.tint * 0.16 * (0.3 + 0.7 * body.height);

    // Every few seconds a broad light crosses the tops, bent where the glass curves.
    float cycle = fract((clock + 1.5) / 7.0);
    float front = dot(p, kBeamAxis) + dot(normalUV, kBeamAxis) * 0.12
                + dot(lean, kBeamAxis) * 0.3 * u.leanGain;
    float reach = (u.aspect * kBeamAxis.x + kBeamAxis.y) / (kBeamAxis.x + kBeamAxis.y);
    float sweep = exp(-pow((front - (cycle * 2.4 - 1.0) * reach) / 0.06, 2.0));
    float3 sheen = sweep * (0.3 + 0.6 * body.fresnel) * mix(float3(1.0), body.tint, 0.3);

    // A bright spot, as on a hologram, sliding against the lean and bent by the surface.
    float3 spot = 0.0;
    if (u.spot > 0.5) {
        float2 d = p + lean / u.limit * aspect * 0.5 + normalUV * 0.25;
        spot = exp(-dot(d, d) / 0.045) * (0.55 + 1.4 * body.fresnel)
             * mix(float3(1.0), body.tint, 0.25) * 1.1;
    }

    float3 rgb = body.colour.rgb + body.alpha * (light + through + sheen + spot) * u.strength;
    float alpha = body.alpha;

    if (u.sparkle > 0.5) {
        float3 glints = glintField(p, lean, clock, pixel, u.limit, aspect, base, shape, s) * 1.5;
        rgb += glints;
        alpha = max(alpha, min(max(max(glints.r, glints.g), glints.b), 1.0));
        rgb += flakeField(p, lean, clock, pixel, u.limit) * body.alpha
             * (0.35 + 0.65 * body.height) * mix(body.tint, float3(1.0), 0.45) * 2.2;
    }
    rgb += body.alpha * ripple.crest * (0.5 + 1.2 * body.fresnel)
         * mix(float3(1.0), body.tint, 0.4);

    if (u.lamp > 0) {
        constexpr sampler sm(filter::linear, mip_filter::linear, address::clamp_to_zero);
        float lx = (u.aspect + 0.4) * (0.5 - 0.5 * cos(clock * 2.0 * M_PI_F / 6.0))
                 - u.aspect * 0.5 - 0.2;
        // Through the glass, bent by its surface.
        rgb += body.alpha * lampAt(p + normalUV * 0.06 + lean * 0.3 * u.leanGain, lx)
             * lampColour(body.colour) * u.lamp * (0.6 + 0.4 * body.height);
        // The lit glass blooms a little.
        float4 soft = base.sample(sm, uv, level(3.5));
        float3 glow = lampAt(p, lx) * soft.a * lampColour(soft) * u.lamp * 0.35;
        // God rays: each point gathers the bright glass on its line to the lamp, so
        // every lit stroke throws a shaft into the dark, fading away from the glass.
        float away = length(max(abs(p) - (aspect * 0.5 - 0.14), 0.0));
        float fade = exp(-away / 0.83);
        float3 rays = 0.0;
        if (fade > 0.02) {
            float2 from = float2(lx, 0.0);
            float3 gathered = 0.0;
            float weightSum = 0.0;
            float weight = 1.0;
            // Each pixel starts its steps a little apart, so the steps blur into
            // the shaft instead of drawing lines.
            float jitter = hash12(in.position.xy);
            for (int i = 0; i < 16; i++) {
                float2 q = from + (p - from) * (1.0 - 0.6 * (float(i) + jitter) / 16.0);
                float4 g = base.sample(sm, q / aspect + 0.5, level(3.0));
                gathered += weight * (g.a * lampAt(q, lx) * lampColour(g) * u.lamp
                                    + max(g.rgb - 0.45, 0.0) / 0.55);
                weightSum += weight;
                weight *= 0.86;
            }
            rays = gathered / weightSum * 0.75 * fade;
        }
        // Screen, so the light adds without clipping the glass.
        float3 add = glow + rays;
        rgb = rgb / (1.0 + max(rgb - 0.85, 0.0) * 0.9);
        rgb = rgb + add * (1.0 - min(rgb, 1.0));
        alpha = max(alpha, min(max(max(rgb.r, rgb.g), rgb.b), 1.0));
        return finishGlass(rgb, alpha, u.seeThrough);
    }

    // A soft shoulder instead of a hard clip, so stacked light stays a highlight.
    rgb = rgb / (1.0 + max(rgb - 0.85, 0.0) * 0.9);
    return finishGlass(rgb, alpha, u.seeThrough);
}
