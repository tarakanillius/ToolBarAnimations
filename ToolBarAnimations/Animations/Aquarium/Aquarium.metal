#include "../../Rendering/Common.h"
#include "Aquarium.h"

// Light bent by the surface: a net of bright lines that opens and closes.
static float aquariumCaustics(float2 p, float time) {
    float2 q = p + 0.35 * float2(sin(p.y * 1.3 + time * 0.5), cos(p.x * 1.1 - time * 0.4));
    float a = noise2(q + float2(time * 0.21, time * 0.13)), b = noise2(q * 1.13 + float2(17 - time * 0.17, 5 + time * 0.19));
    float line = 1 - abs(a - b) * 1.5;
    float l2 = line * line, l4 = l2 * l2;
    return l4 * l4 * l2;
}

// Distance to the nearest of some scattered points, and a random number for it.
static float2 aquariumCells(float2 p) {
    // The four cells around the point are enough: anything farther is in the dark gaps.
    float2 cell = floor(p - 0.5), f = p - cell;
    float best = 9, id = 0;
    for (int i = 0; i < 4; i++) {
        float2 o = float2(i % 2, i / 2), r = hash22(cell + o), d = o + 0.15 + 0.7 * r - f;
        float distance = dot(d, d);
        if (distance < best) { best = distance; id = r.x + r.y * 0.37; }
    }
    return float2(sqrt(best), fract(id * 7.3));
}

static float aquariumRidge(float x, float seed, float scale) {
    return 0.6 * noise1(x / scale + seed) + 0.28 * noise1(x / scale * 2.7 + seed * 3) + 0.12 * noise1(x / scale * 7.1 + seed * 5);
}

// Water, light from the surface, rocks in the distance and the sea floor.
fragment float4 aquariumBack(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant AquariumUniforms &u [[buffer(1)]]) {
    float2 p = pixelAt(in.position, info);
    if (p.x > info.notch.x + 24 && p.x < info.notch.y - 24) { return 0; }
    float h = info.size.y, t = u.clock;
    float2 q = p / h;
    // Big soft differences keep the long bar from looking uniform.
    float region = noise1(q.x * 0.24 + 5), depth = q.y;
    float3 water = mix(u.top.rgb, u.deep.rgb, smoothstep(-0.1, 1.0, depth + 0.35 * (region - 0.5)));
    water *= 0.82 + 0.36 * region;

    float shafts = 0;
    if (u.rays > 0) {
        float lean = q.x + q.y * 0.55;
        float broad = noise1(lean * 0.9 - t * 0.03) * noise1(lean * 2.3 + 40 + t * 0.05), fine = noise1(lean * 6.5 - t * 0.09 + 80);
        shafts = smoothstep(0.16, 0.75, broad) * (0.55 + 0.6 * fine) * exp(-depth * 1.25);
        water += u.light.rgb * shafts * u.rays * 0.62;
        // The surface itself, seen from below.
        if (depth < 0.24) {
            float surface = aquariumCaustics(float2(q.x * 3.2, q.y * 9 + 3), t * 1.2);
            water += u.light.rgb * surface * u.rays * 0.4 * (1 - smoothstep(0.0, 0.24, depth + 0.05 * noise1(q.x * 3)));
        }
    }

    if (u.floor > 0) {
        // Two rows of rocks sink into the haze, the nearer one darker and rougher.
        float line = 1 - u.floor * (0.13 + 0.1 * noise1(q.x * 0.8 + 2) + 0.03 * noise1(q.x * 3.1));
        float sandy = saturate((q.y - line) * h * 0.8 + 0.5);
        for (int i = 0; i < 2 && sandy < 1; i++) {
            float ridge = aquariumRidge(q.x + i * 9, 3 + i * 11, i == 0 ? 1.9 : 1.15);
            float top = 1 - u.floor * (i == 0 ? 0.2 + 0.93 * ridge * ridge : 0.08 + 1.5 * ridge * ridge * ridge);
            float inside = saturate((q.y - top) * h * 0.7 + 0.5);
            if (inside <= 0) { continue; }
            // Weathered stone: ledges that tilt, broken up by smaller lumps.
            float below = q.y - top, lump = noise2(float2(q.x * 5.1 + q.y * 3.2, q.y * 7.4 - q.x * 2.3 + i * 7));
            float fine = noise2(float2(q.x * 13.7 - q.y * 9.1, q.y * 17.3 + q.x * 8.2)), ledge = 0.5 + 0.5 * sin(below * 46 + lump * 7 + q.x * 2);
            float edge = exp(-below * 24) * (0.4 + 0.6 * fine), tone = 0.45 * lump + 0.3 * fine + 0.25 * ledge;
            float3 rock = mix(u.deep.rgb * 0.7, u.top.rgb * 0.68, 0.15 + 0.6 * tone * tone + 0.15 * exp(-below * 6));
            if (i == 1) {
                rock *= 0.72 + 0.4 * tone;
                // Growth on the upper sides.
                rock = mix(rock, mix(u.plant.rgb, u.glow.rgb, noise1(q.x * 3.3)) * 0.5, 0.35 * smoothstep(0.55, 0.8, fine) * exp(-below * 9));
            }
            rock += u.light.rgb * edge * (0.08 + 0.6 * shafts) * (i == 0 ? 0.35 : 0.55);
            water = mix(water, rock, inside * (i == 0 ? 0.55 : 0.88));
        }
        // Sand with ripples, pebbles and dancing light. It leans away from us.
        if (sandy > 0) {
            float below = saturate((q.y - line) / 0.2);
            float2 ground = float2(q.x * 5, below * 5);
            float ripple = 0.5 + 0.5 * sin(ground.y * 4.5 + 2.5 * noise2(ground * float2(0.8, 0.5)) * 3.0);
            float grain = hash21(floor(p)), stone = noise2(ground * float2(4.3, 2.2));
            float3 sand = u.sand.rgb * (0.42 + 0.3 * ripple * below + 0.16 * grain + 0.25 * below);
            sand = mix(sand, u.sand.rgb * 0.3, smoothstep(0.74, 0.86, stone) * 0.75);
            sand += u.light.rgb * u.sand.rgb * aquariumCaustics(float2(q.x * 4.4, below * 2.4), t) * u.caustics * (0.35 + 0.7 * below);
            sand = mix(sand, water, 0.55 * (1 - below) + 0.1);
            water = mix(water, sand, sandy);
        }
    }
    return dithered(float4(min(water, 1.0), 1), p);
}

// A pond from above: pebbles under clear dark water.
fragment float4 aquariumPond(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant AquariumUniforms &u [[buffer(1)]]) {
    float2 p = pixelAt(in.position, info);
    if (p.x > info.notch.x + 24 && p.x < info.notch.y - 24) { return 0; }
    float2 q = p / info.size.y;
    float wobble = 0.012 * sin(q.y * 11 + u.clock * 0.9) + 0.01 * sin(q.x * 9 - u.clock * 0.7);
    float2 seen = q + wobble;
    float deep = smoothstep(0.25, 0.75, 0.65 * noise2(q * float2(0.55, 0.9) + 3) + 0.35 * noise2(q * float2(1.7, 2) + 9));
    float2 stone = aquariumCells(seen * 5.5);
    float dome = saturate(1.05 - stone.x * 1.5), speck = hash21(floor(p / 2));
    // Round stones, lit from the upper left, in greys and browns.
    float3 pebble = u.sand.rgb * (0.35 + 0.8 * stone.y) * mix(float3(1.1, 0.95, 0.8), float3(0.85, 1, 1.05), fract(stone.y * 5));
    float3 color = pebble * (0.12 + 1.05 * dome) * (0.86 + 0.28 * speck);
    color = mix(color * (0.7 + 0.6 * u.top.rgb), u.deep.rgb, 0.22 + 0.68 * deep);
    color += u.top.rgb * 0.2 * (1 - deep);
    float net = aquariumCaustics(seen * float2(4.6, 4.9), u.clock * 1.1);
    color += u.light.rgb * net * u.caustics * (0.4 - 0.26 * deep);
    return dithered(float4(min(color, 1.0), 1), p);
}

// The pond's surface: sky light sliding over it, and rings where something touches it.
fragment float4 aquariumSurface(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant AquariumUniforms &u [[buffer(1)]],
                                const device float *rings [[buffer(2)]]) {
    float2 p = pixelAt(in.position, info);
    if (p.x > info.notch.x + 24 && p.x < info.notch.y - 24) { return 0; }
    float2 q = p / info.size.y;
    float sheen = noise2(float2(q.x * 0.8 + q.y * 0.5 - u.clock * 0.02, q.y * 1.6 + u.clock * 0.03));
    float3 light = u.light.rgb * smoothstep(0.62, 0.95, sheen) * 0.13 * u.rays;
    int count = int(rings[0]);
    for (int i = 0; i < count; i++) {
        float age = rings[3 + i * 4], strength = rings[4 + i * 4];
        float2 d = p - float2(rings[1 + i * 4], rings[2 + i * 4]);
        float reach = age * 26 * info.scale;
        if (abs(d.x) > reach + 12) { continue; }
        float away = length(d) - reach;
        light += u.light.rgb * strength * sin(away * 0.55 / info.scale * 2) * exp(-away * away / (30 * info.scale * info.scale)) * saturate(1 - age / 2.6) * 0.3;
    }
    return float4(max(light, 0.0), 0);
}
