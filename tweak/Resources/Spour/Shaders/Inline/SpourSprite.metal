// SpourSprite - instanced sprites for the spatial voice preview: soft dots, and
// rings with a coloured core, an inner and an outer falloff.
#include <metal_stdlib>
using namespace metal;

// The per-instance and per-frame blocks keep the port's ABI (same names, fields, order).
struct Sprite { float2 center; float radius; float kind; float4 color; };
struct Frame { float2 size; float pixel; };

struct SpriteVaryings {
    float4 position [[position]];
    float2 local;
    float radius [[flat]];
    float kind [[flat]];
    float4 color [[flat]];
};

vertex SpriteVaryings spriteVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                   const device Sprite *sprites [[buffer(0)]],
                                   constant Frame &frame [[buffer(1)]]) {
    Sprite sprite = sprites[iid];
    // A quad one pixel larger than the sprite on each side, so the edge can fade.
    float2 corner = float2((vid & 1) ? 1.0 : -1.0, (vid & 2) ? 1.0 : -1.0) * (sprite.radius + frame.pixel);
    float2 p = sprite.center + corner;
    SpriteVaryings out;
    out.position = float4(p.x / frame.size.x * 2.0 - 1.0, 1.0 - p.y / frame.size.y * 2.0, 0.0, 1.0);
    out.local = corner;
    out.radius = sprite.radius;
    out.kind = sprite.kind;
    out.color = sprite.color;
    return out;
}

fragment half4 spriteFragment(SpriteVaryings in [[stage_in]], constant Frame &frame [[buffer(0)]]) {
    float d = length(in.local);
    // A plain dot: the colour, with a one-pixel soft edge.
    if (in.kind < 0.5) return half4(in.color * saturate((in.radius - d) / frame.pixel + 0.5));

    // A ring: a bright core, a light inner band and a coloured outer falloff. `loud`
    // is the instance's extra ring strength above the first kind.
    float t = d / in.radius;
    float a = in.color.a;
    float loud = in.kind - 1.0;
    float3 accent = in.color.rgb;
    float3 light = mix(accent, float3(1.0), 0.5);
    float4 core = float4(a);
    float4 inner = float4(light, 1.0) * 0.95 * a;
    float4 outer = float4(accent, 1.0) * 0.32 * a * (0.6 + 0.4 * loud);
    float4 c;
    if (t < 0.16) c = mix(core, inner, t / 0.16);
    else if (t < 0.34) c = mix(inner, outer, (t - 0.16) / 0.18);
    else c = mix(outer, float4(0.0), saturate((t - 0.34) / 0.66));
    return half4(c);
}
