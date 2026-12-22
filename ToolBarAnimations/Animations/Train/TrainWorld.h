#pragma once
#include "../../Rendering/Common.h"

// Everything the shaders of the journey share. Must match TrainScene.World.
// Lengths are units: 1/78 of the height of the bar.
struct TrainWorld {
    float4 zenith, horizon, haze, ambient, key;
    float4 orb;                         // sun or moon: x, y, radius in units, 1 for the moon
    float4 grass, field, forest, rock;  // colors of the land
    float4 lamp;
    float4 bridges[2];                  // left and right end in pixels, kind
    float4 tunnel;                      // left and right end in pixels
    float4 scroll;                      // distance traveled by peaks, ridge, hills, meadow
    float4 scroll2;                     // distance traveled by track, verge, clouds
    float4 meteor;                      // x, y in pixels, brightness
    float unit;
    float night;
    float stars, clouds, aurora;
    float mountains, forests, villages, water;
    float snow, desert;
    float exposure, lift;
    int layer;
    float2 padding;
};

// The land repeats after this many units, far longer than anyone watches one layer.
constant float trainLap = 262144;

// Smooth noise with features `wave` units wide; `wave` must be a power of two.
inline float trainNoise(float x, float wave, float seed) {
    float v = x / wave, i = floor(v), f = v - i, laps = trainLap / wave;
    return mix(hash11(fmod(i, laps) + seed), hash11(fmod(i + 1, laps) + seed), f * f * (3 - 2 * f));
}

inline float trainFold(float x, float wave, float seed) {
    float n = 1 - abs(2 * trainNoise(x, wave, seed) - 1);
    return n * n;
}

// Share of open water at a place in the hills.
inline float trainLake(float x, constant TrainWorld &w) {
    if (w.water <= 0) { return 0; }
    float dry = 1.02 - w.water;
    return smoothstep(dry, dry + 0.12, trainNoise(x, 1024, 5) * 0.85 + trainNoise(x, 256, 9) * 0.15);
}

constant float trainShore = 54;

// Height of the land in units above its base line.
inline float trainHeight(int layer, float x, constant TrainWorld &w) {
    if (layer == 0) {
        float region = 0.55 + 0.45 * trainNoise(x, 512, 1);
        float peaks = trainFold(x, 128, 11) * 0.52 + trainFold(x, 64, 23) * 0.24 + trainFold(x, 32, 37) * 0.13 + trainFold(x, 8, 41) * 0.05 + trainNoise(x, 4, 43) * 0.03;
        if (w.desert > 0.5) {
            // Table mountains with steep sides.
            float mesa = trainNoise(x, 128, 11) * 0.7 + trainNoise(x, 32, 23) * 0.3;
            peaks = smoothstep(0.42, 0.5, mesa) * 0.52 + smoothstep(0.62, 0.66, mesa) * 0.18 + mesa * 0.16;
        }
        return peaks * region * w.mountains * 84;
    }
    if (layer == 1) {
        float roll = trainNoise(x, 256, 3) * 0.5 + trainNoise(x, 64, 13) * 0.32 + trainNoise(x, 16, 17) * 0.12;
        return roll * (8 + 26 * w.mountains) + 1;
    }
    if (layer == 2) {
        float roll = trainNoise(x, 256, 53) * 0.58 + trainNoise(x, 64, 59) * 0.3 + trainNoise(x, 16, 61) * 0.08;
        return roll * 18 - trainLake(x, w) * 26;
    }
    if (layer == 3) { return trainNoise(x, 256, 71) * 4 + trainNoise(x, 32, 73) * 1.3; }
    // Tufts at the bottom edge.
    return trainNoise(x, 64, 83) * 3 + trainNoise(x, 4, 89) * 2.6 + trainNoise(x, 2, 97) * 1.4;
}

inline float trainBase(int layer) {
    return layer == 0 ? 55.0 : layer == 1 ? 55.5 : layer == 2 ? 62.0 : layer == 3 ? 67.0 : 78.5;
}

// Nobody sees what is behind the camera housing.
inline bool trainIsHidden(float x, constant FrameInfo &info) { return x > info.notch.x + 2 && x < info.notch.y - 2; }

// Sunlight and shade for a surface of this color.
inline float3 trainLit(float3 color, float light, constant TrainWorld &w) {
    return color * (w.ambient.rgb + w.key.rgb * light);
}

inline float4 trainFinish(float3 color, float alpha, float2 p, constant TrainWorld &w) {
    color = saturate(mix(color * w.exposure, float3(0.96, 0.97, 0.98), w.lift));
    return dithered(float4(color * alpha, alpha), p);
}
