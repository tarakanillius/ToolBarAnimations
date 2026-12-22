#pragma once
#include "../../Rendering/Common.h"

// Must match FireScene.Uniforms.
struct FireUniforms {
    float4 core, middle, edge, night;
    float rise, flicker, time, wind;      // the first two are clocks that run faster in a lively fire
    float height, bed, turbulence, brightness;
    float smoke, glow, fuel, backdrop;
    float daylight, stir, heat;
    float gaps;      // how low the fire gets between groups of flames
    float2 crack;    // a log that just burst: place in points, seconds since
};

constexpr sampler fireWrap(filter::linear, address::repeat);

// The baked noise repeats every eight cells without a seam. Four unrelated channels.
inline float4 fireNoise(texture2d<float> noise, float2 cells) { return noise.sample(fireWrap, cells / 8); }

inline bool fireHidden(float x, constant FrameInfo &info) { return x > info.notch.x + 1 && x < info.notch.y - 1; }

// How fiercely the fire burns around `x` (points), about 0.1...1.2: groups of tall
// flames with gaps where only embers glow.
inline float fireVigor(float x, constant FireUniforms &u) {
    float slow = noise1(x / 46 + 7) * 0.6 + noise1(x / 21 - u.flicker * 0.11 + 40) * 0.55;
    return u.gaps + (1.22 - u.gaps) * smoothstep(0.25, 0.92, slow);
}

// Flames jump up for a moment where a log has cracked.
inline float fireFlare(float x, constant FireUniforms &u) {
    float d = (x - u.crack.x) / 24;
    return exp(-d * d) * smoothstep(0.0, 0.12, u.crack.y) * exp(-u.crack.y * 1.5);
}

// Unsteady light the fire throws around `x`.
inline float fireLight(float x, float vigor, constant FireUniforms &u) {
    float beat = noise1(u.flicker * 1.9 + x / 70) * 0.5 + noise1(u.flicker * 4.7 + x / 40) * 0.2;
    return (0.55 + beat) * (0.5 + 0.6 * vigor + 0.8 * fireFlare(x, u)) * u.brightness;
}

// Pointer push on hot gas at a height above the bed: away from the pointer, more at the tips.
inline float fireStir(float2 q, float high, constant FrameInfo &info, constant FireUniforms &u) {
    float2 d = q - info.pointer / info.scale;
    return u.stir * clamp(d.x, -14.0, 14.0) * exp(-d.x * d.x / 260) * saturate(high / 9) * 0.75;
}
