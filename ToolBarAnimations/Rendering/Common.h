// Shared by all shaders. Colors are premultiplied sRGB; positions are pixels with y pointing down.
#pragma once
#include <metal_stdlib>
using namespace metal;

// Must match FrameInfo in Frame.swift.
struct FrameInfo {
    float2 size;
    float2 pointer;
    float2 notch;
    float scale;
    float time;
    float top;  // where this frame starts in the picture it shares with others
};

struct FullOut {
    float4 position [[position]];
};

// The pixel a fragment belongs to. Never use its position directly: frames share pictures.
inline float2 pixelAt(float4 position, constant FrameInfo &info) { return float2(position.x, position.y - info.top); }

// Pixel position to clip space.
inline float4 toClip(float2 p, constant FrameInfo &info) {
    return float4(p.x / info.size.x * 2 - 1, 1 - p.y / info.size.y * 2, 0, 1);
}

// MARK: Random and noise

inline float hash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    return fract(p * (p + p));
}

inline float hash21(float2 p) {
    float3 q = fract(float3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

inline float2 hash22(float2 p) {
    float3 q = fract(float3(p.xyx) * float3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.xx + q.yz) * q.zy);
}

// Smooth noise, 0...1, one feature per unit.
inline float noise1(float x) {
    float i = floor(x), f = x - i;
    return mix(hash11(i), hash11(i + 1), f * f * (3 - 2 * f));
}

inline float noise2(float2 p) {
    float2 i = floor(p), f = p - i;
    f = f * f * (3 - 2 * f);
    return mix(mix(hash21(i), hash21(i + float2(1, 0)), f.x), mix(hash21(i + float2(0, 1)), hash21(i + 1), f.x), f.y);
}

// Layered noise, about 0...1.
inline float fbm(float2 p, int octaves) {
    float sum = 0, amount = 0.5;
    for (int i = 0; i < octaves; i++) {
        sum += amount * noise2(p);
        p = float2(1.6 * p.x + 1.2 * p.y, -1.2 * p.x + 1.6 * p.y) + 17.3;
        amount *= 0.5;
    }
    return sum;
}

// Wind that travels to the right in gusts; about -0.3...1.
inline float windAt(float x, float time, float scale) {
    float gust = noise1(x / (250 * scale) - time * 0.42 + 100) * 2 - 1;
    float flutter = noise1(x / (80 * scale) - time * 1.3 + 300) * 2 - 1;
    return 0.35 + 0.5 * gust + 0.15 * flutter;
}

// MARK: Shapes and color

// 1 inside, 0 outside, smooth over one pixel. `d` is the distance to the edge, negative inside.
inline float cover(float d) { return saturate(0.5 - d); }

inline float boxDistance(float2 p, float2 halfSize, float radius) {
    float2 q = abs(p) - halfSize + radius;
    return length(max(q, 0)) + min(max(q.x, q.y), 0.0) - radius;
}

// Paints premultiplied `top` over `bottom`.
inline float4 over(float4 top, float4 bottom) { return top + bottom * (1 - top.a); }

// Hides banding in soft gradients.
inline float4 dithered(float4 color, float2 pixel) {
    return color + (hash21(pixel) - 0.5) / 255 * color.a;
}
