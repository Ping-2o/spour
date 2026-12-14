// SpourHost - the full-screen host triangle and the copy every composed pass starts from.
#include <metal_stdlib>
using namespace metal;

struct HostVaryings {
    float4 position [[position]];
    float2 uv;
};

vertex HostVaryings chromaHostVertex(uint vid [[vertex_id]]) {
    float2 corner = float2((vid << 1) & 2, vid & 2);
    HostVaryings out;
    out.position = float4(corner * 2.0 - 1.0, 0.0, 1.0);
    out.uv = float2(corner.x, 1.0 - corner.y);
    return out;
}

constexpr sampler hostSampler(filter::linear, address::clamp_to_edge);

fragment float4 chromaHostCopy(HostVaryings in [[stage_in]], texture2d<float> frame [[texture(0)]]) {
    return frame.sample(hostSampler, in.uv);
}
