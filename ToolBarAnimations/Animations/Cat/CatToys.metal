#include "../../Rendering/Common.h"

// Must match CatToys.Yarn.
struct CatYarn {
    float4 place;  // x, y, radius, angle
    float4 color;
    float4 light;
};

struct CatYarnOut {
    float4 position [[position]];
    float2 local;
};

vertex CatYarnOut catYarnVertex(uint id [[vertex_id]], constant FrameInfo &info [[buffer(0)]], constant CatYarn &ball [[buffer(1)]]) {
    CatYarnOut out;
    out.local = (float2(id & 1, id >> 1) * 2 - 1) * (1 + 1 / ball.place.z);
    out.position = toClip(ball.place.xy + out.local * ball.place.z, info);
    return out;
}

// A ball wound from many turns of wool that roll with it.
fragment float4 catYarnFragment(CatYarnOut in [[stage_in]], constant CatYarn &ball [[buffer(1)]]) {
    float r2 = dot(in.local, in.local), cut = saturate((1 - sqrt(r2)) * ball.place.z + 0.5);
    if (cut <= 0) { return 0; }
    float3 n = float3(in.local, sqrt(saturate(1 - r2)));
    float c = cos(ball.place.w), s = sin(ball.place.w);
    float3 m = float3(n.x * c + n.y * s, -n.x * s + n.y * c, n.z);
    // Three windings at different tilts, one on top of the other.
    float strand = 0;
    const float3 axes[3] = { float3(0.80, 0.55, 0.24), float3(-0.50, 0.75, 0.43), float3(0.15, -0.40, 0.90) };
    for (int k = 0; k < 3; k++) {
        float latitude = dot(m, axes[k]);
        float wound = 0.5 + 0.5 * cos(latitude * 24 + k);
        if (k == 0 || abs(dot(m, axes[(k + 1) % 3])) < 0.46) { strand = wound; }
    }
    float light = saturate(dot(n, normalize(float3(ball.light.w * 0.5, -0.75, 0.6))) * 0.6 + 0.45);
    float3 color = ball.color.rgb * (0.45 + 0.75 * light) * (0.62 + 0.5 * strand) * ball.light.rgb;
    return float4(color + 0.10 * strand * light, 1) * cut;
}
