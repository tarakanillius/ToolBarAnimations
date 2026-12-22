#include "../../Rendering/Common.h"

// Must match GardenVisitors.Wing.
struct GardenWing {
    float4 place;  // x, y, size, yaw
    float4 pose;   // flap, pitch, side, picture
};

struct GardenWingOut {
    float4 position [[position]];
    float2 uv;
    float3 light [[flat]];
    uint picture [[flat]];
};

// One wing, hinged on a body that can turn towards and away from the viewer.
vertex GardenWingOut gardenWingVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                      constant float4 &light [[buffer(1)]], const device GardenWing *wings [[buffer(2)]]) {
    GardenWing wing = wings[instance];
    float yaw = wing.place.w, pitch = wing.pose.y, flap = wing.pose.x;
    float3 forward = float3(cos(yaw) * cos(pitch), sin(pitch), sin(yaw) * cos(pitch));
    float3 up = float3(-cos(yaw) * sin(pitch), cos(pitch), -sin(yaw) * sin(pitch));
    float3 outward = cross(forward, up) * wing.pose.z * cos(flap) + up * sin(flap);
    float2 uv = float2(id & 1, id >> 1);
    float3 p = (outward * uv.x + forward * (0.56 - uv.y) * 1.15) * wing.place.z;
    GardenWingOut out;
    // Seen slightly from above.
    out.position = toClip(wing.place.xy + float2(p.x, -(p.y * 0.9 + p.z * 0.44)), info);
    out.uv = uv;
    float facing = abs(cross(forward, outward).y);
    out.light = light.rgb * (0.66 + 0.4 * facing);
    out.picture = uint(wing.pose.w);
    return out;
}

fragment float4 gardenWingFragment(GardenWingOut in [[stage_in]], texture2d_array<float> sheet [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_zero);
    float4 color = sheet.sample(smooth, in.uv, in.picture, bias(-0.6));
    return float4(color.rgb * in.light, color.a);
}
