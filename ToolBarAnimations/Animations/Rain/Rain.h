#pragma once
#include <metal_stdlib>
using namespace metal;

// Must match RainScene.Uniforms.
struct RainUniforms {
    float4 skyTop, skyLow, light, rain, ground;
    float2 flash;      // lightning x and strength
    float2 sun;        // position; far away without a sun
    float clock, fall; // time, and time scaled by the speed of the rain
    float horizon;     // where the ground begins, in pixels
    float wind, streak, brightness;
    float mist, wet, clouds;
    float hasScene;    // 0 leaves the menu bar visible behind the rain
    float splash;
};
