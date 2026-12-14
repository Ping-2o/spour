// SpourPresent - the final present triangle, frame texture to drawable, pixel for pixel.
#include <metal_stdlib>
using namespace metal;

struct PresentOut {
    float4 position [[position]];
};

vertex PresentOut chromaPresentVertex(uint vid [[vertex_id]]) {
    float2 corner = float2(float((vid << 1) & 2), float(vid & 2));
    PresentOut out;
    out.position = float4(corner * 2.0 - 1.0, 0.0, 1.0);
    return out;
}

fragment float4 chromaPresentFragment(PresentOut in [[stage_in]], texture2d<float> frame [[texture(0)]]) {
    return frame.read(uint2(in.position.xy));
}
