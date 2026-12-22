#pragma once
#include "../../Rendering/Common.h"

// Must match SpaceScene.Uniforms.
struct SpaceUniforms {
    float4 gasA, gasB, gasC, sky;
    // Direction toward the sun and its color.
    float4 sun, sunColor;
    // Middle of the black hole in pixels, its shadow radius and brightness.
    float4 hole;
    float2 shift;       // pointer parallax in pixels
    float drift;        // how far the ship has travelled, in points
    float time;
    float nebula, dust, stars, spikes;
    float warp;
    float warpTime, daylight, twinkle, loop;
};

inline bool spaceHidden(float x, constant FrameInfo &info) { return x > info.notch.x + 1 && x < info.notch.y - 1; }

inline float spaceHash(float3 p) {
    p = fract(p * float3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.zyx + 31.32);
    return fract((p.x + p.y) * p.z);
}

inline float spaceNoise(float3 p) {
    float3 i = floor(p), f = p - i;
    f = f * f * (3 - 2 * f);
    float4 low = float4(spaceHash(i), spaceHash(i + float3(1, 0, 0)), spaceHash(i + float3(0, 1, 0)), spaceHash(i + float3(1, 1, 0)));
    float4 high = float4(spaceHash(i + float3(0, 0, 1)), spaceHash(i + float3(1, 0, 1)), spaceHash(i + float3(0, 1, 1)), spaceHash(i + 1));
    float4 z = mix(low, high, f.z);
    return mix(mix(z.x, z.y, f.x), mix(z.z, z.w, f.x), f.y);
}

inline float spaceLayers(float3 p, int octaves) {
    float sum = 0, amount = 0.5;
    for (int i = 0; i < octaves; i++) {
        sum += amount * spaceNoise(p);
        p = p * 2.03 + 11.7;
        amount *= 0.5;
    }
    return sum;
}
