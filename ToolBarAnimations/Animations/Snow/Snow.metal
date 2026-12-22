#include "../../Rendering/Common.h"

// Must match SnowScene.Ground.
struct GroundUniforms {
    float4 snow;
    float4 shade;
    float cell;
    int count;
};

// Settled snow: a soft surface with light on the crest, blue shade below and slow glints.
fragment float4 snowGround(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                           constant GroundUniforms &u [[buffer(1)]], const device float *heights [[buffer(2)]]) {
    float2 p = in.position.xy;
    float position = clamp(p.x / u.cell, 0.0, float(u.count) - 1.01);
    int i = int(position);
    float f = position - i, smoothed = f * f * (3 - 2 * f);
    float surface = mix(heights[i], heights[i + 1], smoothed);
    float slope = (heights[i + 1] - heights[i]) / u.cell;
    float depth = p.y - (info.size.y - surface);
    if (depth < -1) { return 0; }

    float light = saturate(1 - depth / (info.scale * 9)) * (0.85 - slope * 1.6);
    float4 color = mix(u.shade, u.snow, saturate(light + 0.12));
    float2 grain = floor(p / info.scale);
    float sparkle = step(0.985, hash21(grain)) * pow(saturate(sin(info.time * 1.3 + hash21(grain + 7) * 40)), 12.0);
    color.rgb = min(color.rgb + sparkle * 0.5, 1.0);
    return dithered(color * cover(-depth), p);
}
