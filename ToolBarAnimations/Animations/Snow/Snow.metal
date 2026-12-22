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
    float2 p = pixelAt(in.position, info);
    float position = clamp(p.x / u.cell, 0.0, float(u.count) - 1.01);
    int i = int(position);
    float f = position - i, smoothed = f * f * (3 - 2 * f);
    float surface = mix(heights[i], heights[i + 1], smoothed);
    // Blend the slopes of neighboring cells, or the light would change in steps.
    float before = heights[max(0, i - 1)], after = heights[min(u.count - 1, i + 2)];
    float slope = mix(heights[i + 1] - before, after - heights[i], f) / (2 * u.cell);
    float depth = p.y - (info.size.y - surface);
    if (depth < -1) { return 0; }

    float light = saturate(1 - depth / (info.scale * 9)) * (0.85 - slope * 1.6);
    float4 color = mix(u.shade, u.snow, saturate(light + 0.12));
    float2 grain = floor(p / info.scale);
    float sparkle = step(0.985, hash21(grain)) * pow(saturate(sin(info.time * 1.3 + hash21(grain + 7) * 40)), 12.0);
    color.rgb = min(color.rgb + sparkle * 0.5, 1.0);
    return dithered(color * cover(-depth), p);
}

// Must match SnowScene.Landscape.
struct SnowLandscape {
    float4 near;
    float4 far;
    float4 snow;
    float4 window;
    float base;      // height of the ground, pixels
    float trees;     // 0...1
    float cabins;    // 0 or 1
};

// One spruce: tiers of branches, each with snow on its upper side. Returns coverage and snow.
static float2 snowTree(float2 p, float height, float seed) {
    float t = 1 + p.y / height;  // 0 at the tip, 1 at the foot
    if (t < 0 || t > 1.02 || abs(p.x) > height * 0.3) { return 0; }
    float tiers = 4 + floor(seed * 3), tier = t * tiers, f = fract(tier);
    float ragged = (hash21(float2(floor(p.x * 0.7), floor(tier) + seed * 50)) - 0.5) * 0.12;
    float halfWidth = height * 0.27 * (0.08 + t * (0.55 + 0.45 * f)) * (1 + ragged);
    float inside = cover(abs(p.x) - halfWidth);
    float load = smoothstep(0.55, 0.05, f + ragged * 2 + 0.25 * abs(p.x) / max(halfWidth, 1.0));
    return float2(inside, inside * load * (0.65 + 0.35 * step(p.x, 0.0)));
}

static float4 snowForest(float2 p, float ground, float spacing, float size, float seed, float density, float4 dark, float4 snow) {
    float4 result = 0;
    float cell = floor(p.x / spacing);
    for (int k = -1; k <= 1; k++) {
        float id = cell + k, chance = hash21(float2(id, seed));
        // Trees stand in groups with clearings between them.
        float grove = noise1(id * 0.13 + seed * 7);
        if (chance > density * smoothstep(0.25, 0.6, grove) * 1.6) { continue; }
        float2 jitter = hash22(float2(id, seed + 3));
        float height = size * (0.55 + 0.6 * jitter.y);
        float2 tree = snowTree(p - float2((id + 0.2 + 0.6 * jitter.x) * spacing, ground), height, jitter.x);
        if (tree.x > 0) { result = over(mix(dark, snow, tree.y * 0.75) * tree.x, result); }
    }
    return result;
}

// A small cabin with a lit window, light on the snow and smoke from the chimney.
static float4 snowCabin(float2 p, float s, float time, constant SnowLandscape &u) {
    if (abs(p.x) > 60 * s || p.y > 8 * s) { return 0; }
    float4 result = 0;
    float rise = -(p.y + 19 * s) / s;
    if (rise > 0) {
        float bend = (noise1(rise * 0.09 - time * 0.35) - 0.3) * rise * 0.9;
        float width = 1.2 + rise * 0.16, puff = noise2(float2(p.x / s * 0.35, rise * 0.22 - time * 1.1));
        result = u.snow * 0.6 * smoothstep(width, 0, abs(p.x / s - 6.5 - bend)) * smoothstep(0.15, 0.75, puff) * exp(-rise * 0.05);
    }
    result = over(u.near * cover(boxDistance(p - float2(6.5, -17) * s, float2(1.4, 3.5) * s, 0)), result);
    result = over(u.snow * cover(boxDistance(p - float2(6.5, -20.8) * s, float2(1.8, 0.7) * s, 0.6 * s)), result);
    float logs = 0.82 + 0.18 * smoothstep(0.1, 0.4, fract(p.y / (1.9 * s)));
    float4 wood = float4(mix(u.near.rgb, float3(0.30, 0.17, 0.10), 0.6) * logs, 1);
    result = over(wood * cover(boxDistance(p - float2(0, -5) * s, float2(10.5, 5.5) * s, 0)), result);
    // Distance below the roof line, which peaks at the middle.
    float below = p.y + 18.5 * s - abs(p.x) * 0.62;
    result = over(wood * cover(max(max(-below, p.y + 10 * s), abs(p.x) - 10.5 * s)), result);
    float roof = max(max(-below, below - 3.4 * s), abs(p.x) - 13.5 * s);
    result = over(mix(u.snow, u.far, saturate(below / (5 * s))) * cover(roof), result);
    for (int k = -1; k <= 1; k += 2) {
        float2 w = p - float2(k * 4.8, -5.6) * s;
        float flicker = 0.92 + 0.08 * noise1(time * 2.3 + k * 9);
        result += float4(u.window.rgb, 0) * 0.30 * flicker * exp(-dot(w, w) / (60 * s * s));
        float bars = step(0.45 * s, abs(w.x)) * step(0.45 * s, abs(w.y));
        result = over(mix(u.near, u.window * flicker, bars) * cover(boxDistance(w, float2(2.4, 2.3) * s, 0.4 * s)), result);
    }
    return result;
}

// Winter forest behind the falling snow: two rows of hills with trees, and a cabin or two.
fragment float4 snowLandscape(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                              constant SnowLandscape &u [[buffer(1)]]) {
    float2 p = pixelAt(in.position, info);
    float s = info.size.y / 78 * 2, floorY = info.size.y - u.base;
    float farHill = floorY - (5 + 11 * noise1(p.x / (150 * s)) + 3 * noise1(p.x / (38 * s) + 40)) * s;
    float nearHill = floorY - (1 + 6 * noise1(p.x / (90 * s) + 90)) * s;
    float4 color = 0;
    if (u.trees > 0) {
        color = snowForest(p, farHill + s, 5.5 * s, 11 * s, 11, u.trees, mix(u.far, u.near, 0.25), u.snow) * 0.75;
    }
    color = over(mix(u.snow, u.far, saturate(0.35 + (p.y - farHill) / (12 * s))) * 0.8 * cover(farHill - p.y), color);
    if (u.trees > 0) {
        color = over(snowForest(p, nearHill + 2 * s, 11 * s, 23 * s, 29, u.trees * 0.8, u.near, u.snow), color);
    }
    color = over(mix(u.snow, u.far, saturate(0.2 + (p.y - nearHill) / (14 * s))) * cover(nearHill - p.y), color);
    if (u.cabins > 0) {
        const float places[2] = { info.size.x > 1000 ? 0.335 : 0.68, 0.70 };
        for (int k = 0; k < (info.size.x > 1000 ? 2 : 1); k++) {
            color = over(snowCabin(p - float2(places[k] * info.size.x, floorY - 3 * s), s * 0.66, info.time + k * 31, u), color);
        }
    }
    return dithered(color, p);
}
