// SpourAmbientGlass - the water on the glass: a map holding the water's height
// in its own pixels (small beads, drops and their tails, unioned by max), and
// the cleared map, where sliding drops swept beads and condensation away; it
// fades back as rain and fog settle again.
#ifndef SGA_COMPOSED
#include "SpourAmbientCommon.metal"
#endif

// Beads too small to simulate: a jittered grid in two sizes, each bead kept
// inside its cell so no neighbour needs looking at. A bead a drop swept away
// comes back once the cleared map has faded under its own mark.
fragment float sgaBeads(SGAVertex in [[stage_in]], constant SGAFrame &f [[buffer(0)]],
                       texture2d<float> cleared [[texture(0)]]) {
    float2 su = in.position.xy / f.waterSize;
    float2 g = float2(su.x, su.y * f.aspect);
    float h = 0.0;
    for (int layer = 0; layer < 2; layer++) {
        float cell = layer == 0 ? 0.0095 : 0.019;
        uint seed = 200u + uint(layer) * 31u;
        float2 q = g / cell;
        int2 id = int2(floor(q));
        float2 fq = q - floor(q);
        if (cellHash(id, seed) > f.bead * (layer == 0 ? 0.55 : 0.32)) continue;
        float rr = mix(0.10, layer == 0 ? 0.30 : 0.36, pow(cellHash(id, seed + 1u), 1.6));
        float2 centre = rr + cellHash2(id, seed + 2u) * (1.0 - 2.0 * rr);
        float2 at = (float2(id) + centre) * cell;
        float swept = cleared.sample(linearClamp, float2(at.x, at.y / f.aspect)).r;
        if (swept > 0.05 + 0.85 * cellHash(id, seed + 3u)) continue;
        float d = length(fq - centre) / rr;
        if (d < 1.0) h = max(h, rr * cell * f.waterSize.x * sqrt(1.0 - d * d) * 0.8);
    }
    return h;
}

struct DropVaryings {
    float4 position [[position]];
    float2 local;
    float radius;
    float stretch;
};

// Four vertices per drop as a strip; the quad reaches up over the tail a
// sliding drop drags behind it.
vertex DropVaryings sgaDropVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                  const device SGADrop *drops [[buffer(0)]],
                                  constant SGAFrame &f [[buffer(1)]]) {
    SGADrop d = drops[iid];
    float2 corner = float2(float(vid & 1u), float(vid >> 1u));
    float2 local = float2(mix(-1.15, 1.15, corner.x), mix(-1.15 * (1.0 + d.stretch), 1.15, corner.y));
    float2 g = d.position + local * d.radius;
    float2 su = float2(g.x, g.y / f.aspect);
    DropVaryings out;
    out.position = float4(su.x * 2.0 - 1.0, 1.0 - su.y * 2.0, 0.0, 1.0);
    out.local = local;
    out.radius = d.radius * f.waterSize.x;
    out.stretch = d.stretch;
    return out;
}

// A drop on upright glass: round and full at the bottom, its upper part drawn
// out and thinned into a tail while it slides, a little flatter than a hemisphere.
fragment float sgaDropFragment(DropVaryings in [[stage_in]]) {
    float2 p = in.local;
    float s = in.stretch;
    float t = clamp(-p.y / (1.0 + s), 0.0, 1.0);
    float2 q = p;
    if (p.y < 0.0) {
        q.y = p.y / (1.0 + s * 0.85) * (1.0 + 0.08 * (1.0 - min(s, 1.0)));
        q.x = p.x / max(1.0 - 0.22 * min(s, 1.0) * t * t, 0.5);
    }
    float d2 = dot(q, q);
    if (d2 >= 1.0) return 0.0;
    return in.radius * sqrt(1.0 - d2) * 0.82 * (1.0 - 0.2 * min(s, 1.0) * t);
}

// The cleared map fading back: multiplied by what it keeps of itself this frame.
fragment float4 sgaClearedFade(SGAVertex in [[stage_in]], constant SGAFrame &f [[buffer(0)]]) {
    return float4(f.wipeFade, f.fogFade, 1.0, 1.0);
}

struct WipeVaryings {
    float4 position [[position]];
    float2 g;
    float2 from;
    float2 to;
    float radius;
};

vertex WipeVaryings sgaWipeVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                  const device SGAWipe *wipes [[buffer(0)]],
                                  constant SGAFrame &f [[buffer(1)]]) {
    SGAWipe w = wipes[iid];
    float2 lo = min(w.from, w.to) - w.radius * 1.3, hi = max(w.from, w.to) + w.radius * 1.3;
    float2 corner = float2(float(vid & 1u), float(vid >> 1u));
    float2 g = mix(lo, hi, corner);
    float2 su = float2(g.x, g.y / f.aspect);
    WipeVaryings out;
    out.position = float4(su.x * 2.0 - 1.0, 1.0 - su.y * 2.0, 0.0, 1.0);
    out.g = g;
    out.from = w.from;
    out.to = w.to;
    out.radius = w.radius;
    return out;
}

fragment float4 sgaWipeFragment(WipeVaryings in [[stage_in]]) {
    float2 ab = in.to - in.from, ap = in.g - in.from;
    float t = clamp(dot(ap, ab) / max(dot(ab, ab), 1e-9), 0.0, 1.0);
    float d = length(ap - ab * t) / in.radius;
    float swept = 1.0 - smoothstep(0.55, 1.0, d);
    // Condensation clears wider than the drop itself: its film pulls the fog in.
    float fog = 1.0 - smoothstep(0.7, 1.25, d);
    return float4(swept, fog, 0.0, 0.0);
}
