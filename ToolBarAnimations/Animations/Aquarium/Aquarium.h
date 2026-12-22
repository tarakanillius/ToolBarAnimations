#pragma once
#include <metal_stdlib>
using namespace metal;

// Must match AquariumScene.Uniforms.
struct AquariumUniforms {
    float4 top, deep, light, sand, plant, glow;
    float clock;
    float rays, caustics;
    float floor;       // 0 without a sea floor
    float isPond;
    float isShadow;
    float dark;        // how much things glow by themselves
};
