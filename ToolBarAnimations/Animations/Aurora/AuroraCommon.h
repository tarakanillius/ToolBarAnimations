#pragma once
#include "../../Rendering/Common.h"

// Must match AuroraScene.Uniforms.
struct AuroraUniforms {
    float4 low, mid, high, fringe;
    float4 skyTop, skyLow, land, lamp;
    // Head of the shooting star and the vector to the end of its tail.
    float4 meteor;
    float flow, rays, pulse, twinkle;
    float brightness, rayStrength, height, folds;
    float stars, horizon, water, meteorLight;
    float pulses, cabins, daylight, bend;
};

// Nothing needs painting behind the camera housing.
inline bool auroraHidden(float x, constant FrameInfo &info) { return x > info.notch.x + 1 && x < info.notch.y - 1; }

// How strongly the lights burn at `x`. Curtains, sky, snow and water all ask here, so they agree.
inline float auroraEnergy(float x, constant FrameInfo &info, constant AuroraUniforms &u) {
    float p = x / info.scale;
    float slow = noise1(p / 210 - u.flow * 0.5 + 40) * 0.75 + noise1(p / 75 + u.flow * 0.9 + 9) * 0.35;
    float wave = noise1(p / 120 - u.pulse * 0.9 + 70);
    float near = exp(-pow((x - info.pointer.x) / (70 * info.scale), 2.0));
    return (0.25 + 0.95 * smoothstep(0.2, 0.85, slow)) * (1 + u.pulses * 1.3 * pow(wave, 4.0)) + near * 0.5;
}

// Height of the ground above the horizon line, in points.
inline float auroraGround(float p, bool water) {
    if (water) { return 0.4 + 1.1 * noise1(p / 60 + 3); }
    return 0.4 + 3.2 * noise1(p / 95 + 3) + 0.9 * noise1(p / 23 + 8);
}

// Middle of cabin number `i`, in points.
inline float auroraCabin(int i, float width) {
    const float places[4] = { 0.262, 0.418, 0.587, 0.853 };
    return width < 400 ? width * 0.7 + i * 1000 : places[i & 3] * width;
}
