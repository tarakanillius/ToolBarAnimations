#include "../../Rendering/Common.h"

// Must match LavaScene.Uniforms.
struct LavaFlowUniforms {
    float4 hot, cool, edge, liquid;
    float2 touch;
    float clock, threshold;
    float glow, gloss, rim;
    float pools, background, size;
    float turbulence;
    float bin;
    int bins;
};

// How much warm fluid is near this pixel.
static float lavaFlowHeat(float2 p, constant LavaFlowUniforms &u, const device float *data) {
    int b = clamp(int(p.x / u.bin), 0, u.bins - 1);
    int first = int(data[b * 2]), count = int(data[b * 2 + 1]);
    const device float *blobs = data + u.bins * 2 + first * 4;
    float sum = 0;
    for (int i = 0; i < count; i++) {
        float2 d = p - float2(blobs[i * 4], blobs[i * 4 + 1]);
        float k = max(0.0, 1 - dot(d, d) * blobs[i * 4 + 2]);
        sum += k * k;
    }
    return sum;
}

// Distance to the nearest gap between plates, and a random number for the plate.
static float2 lavaPlates(float2 p) {
    float2 cell = floor(p), f = p - cell, nearest = 0, id = 0, centers[9];
    float best = 9;
    for (int i = 0; i < 9; i++) {
        float2 o = float2(i % 3 - 1, i / 3 - 1), d = o + 0.12 + 0.76 * hash22(cell + o) - f;
        centers[i] = d;
        float r = dot(d, d);
        if (r < best) { best = r; nearest = d; id = cell + o; }
    }
    float edge = 9;
    for (int i = 0; i < 9; i++) {
        float2 across = centers[i] - nearest;
        float r = dot(across, across);
        if (r > 0.0001) { edge = min(edge, dot(0.5 * (centers[i] + nearest), across) * rsqrt(r)); }
    }
    return float2(edge, hash21(id));
}

// Cooling crust that drifts on glowing rock.
fragment float4 lavaMolten(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                           constant LavaFlowUniforms &u [[buffer(1)]], const device float *data [[buffer(2)]]) {
    float2 p = pixelAt(in.position, info);
    if (p.x > info.notch.x + 24 && p.x < info.notch.y - 24) { return 0; }
    float2 q = p / info.size.y;
    float drift = u.clock * 0.045;
    float2 r = float2(q.x - drift, q.y) / (0.62 * u.size);
    float2 bend = float2(noise2(r * 1.5 + u.clock * 0.03), noise2(r * 1.5 + 31 - u.clock * 0.025)) - 0.5;
    float rough = noise2(r * 9), fine = noise2(r * 23 + 9);
    r += bend * (0.5 + 0.9 * u.turbulence) + (rough - 0.5) * 0.1;
    float2 plate = lavaPlates(r);

    // Some stretches are nearly molten, others almost cold.
    float region = noise1(q.x * 0.55 - drift * 0.6 + 4) * 0.75 + 0.45 * noise2(float2(q.x * 1.6 - drift * 2, q.y * 1.4 + u.clock * 0.05));
    float heat = saturate(region * 0.75 + 0.22 * lavaFlowHeat(p, u, data) - 0.1);
    float reach = (p.x - u.touch.x) / (info.size.y * 0.7);
    heat = saturate(heat + u.touch.y * 0.6 * exp(-reach * reach));

    float open = 0.012 + 0.13 * heat * heat;
    float d = plate.x - open - (fine - 0.5) * 0.03;
    float crack = 1 - smoothstep(-0.02, 0.022, d);
    // Crust: a rough dark surface lit from the upper left, paler on old plates.
    float bump = noise2((r + 0.035) * 9 - (rough - 0.5) * 0.1) - rough;
    float relief = 0.75 + 0.5 * (plate.y - 0.5) + bump * 1.1 + (fine - 0.5) * 0.55;
    float bevel = smoothstep(0.0, 0.09, d);
    float3 rock = u.liquid.rgb * max(relief, 0.1) * (0.55 + 0.5 * bevel);
    rock += u.edge.rgb * 0.16 * u.rim * smoothstep(0.55, 0.9, rough) * bevel * (1.2 - q.y);
    // Heat soaks into the crust next to the cracks.
    float soak = exp(-max(d, 0.0) * mix(26.0, 9.0, heat));
    float pulse = 0.86 + 0.14 * sin(u.clock * 0.8 + region * 14);
    rock += u.cool.rgb * soak * (0.16 + 0.95 * heat) * pulse * (0.4 + u.glow);
    // The melt itself: darker skin floats on the brightest part.
    float skin = noise2(float2(r.x * 5 - u.clock * 0.12, r.y * 7) + bend * 5);
    float temperature = saturate(pulse * (0.42 + 0.75 * heat) * (0.62 + 0.62 * skin) + saturate(-d * 3.5));
    float3 melt = mix(u.cool.rgb * 0.9, u.hot.rgb, smoothstep(0.35, 1.15, temperature));
    melt += float3(1, 0.9, 0.6) * 0.2 * u.gloss * smoothstep(0.85, 1.0, temperature);
    float3 color = mix(rock, melt, crack);
    return dithered(float4(min(color, 1.0), 1), p);
}

// Dyes curling through still water, lit from above.
fragment float4 lavaInk(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                        constant LavaFlowUniforms &u [[buffer(1)]], const device float *data [[buffer(2)]]) {
    float2 p = pixelAt(in.position, info);
    if (p.x > info.notch.x + 24 && p.x < info.notch.y - 24) { return 0; }
    float2 q = p / info.size.y, away = q - float2(u.touch.x / info.size.y, 0.55);
    // The pointer parts the ink, or gathers it.
    q += away * u.touch.y * 0.55 * exp(-dot(away, away) * 2.2);
    float t = u.clock * 0.05;
    float2 r = q * 1.05 / u.size;
    // Each fold bends the next one, which draws out the long curls.
    float fold = 1.2 + 1.5 * u.turbulence;
    float2 a = float2(noise2(r + float2(t, 4)), noise2(r + float2(7, -t))) - 0.5;
    float2 b = float2(noise2(r * 1.9 + a * fold * 1.7 + float2(-t, 19)), noise2(r * 1.9 + a * fold * 1.7 + float2(43, t))) - 0.5;
    float2 c = r * 2.4 + b * fold * 2.0;
    float body = noise2(c + float2(0, -t * 2)), detail = noise2(c * 2.7 + b * 4), hair = noise2(c * 6.1 + a * 9);
    float density = body * 0.68 + detail * 0.24 + hair * 0.1 + lavaFlowHeat(p, u, data) * 0.14 + 0.16 * a.y;
    float veil = smoothstep(0.36, 0.86, density);
    // Edges of a curl are folded sheets, so they look brighter than the inside.
    float ridge = pow(saturate(1 - abs(body - 0.52) * 5.5), 2.0) * (0.35 + 0.65 * detail);

    float hue = saturate(0.5 + 1.5 * a.x + 0.9 * b.y), other = saturate(0.5 + 1.8 * b.x);
    float3 dye = mix(u.cool.rgb, u.hot.rgb, smoothstep(0.25, 0.75, hue));
    dye = mix(dye, u.edge.rgb, smoothstep(0.62, 0.95, other) * 0.75);
    float3 color = u.liquid.rgb * (1.5 - q.y * 0.8);
    color += dye * veil * (0.24 + 0.38 * detail + 0.2 * (1 - q.y));
    color += dye * ridge * (0.12 + 0.5 * u.glow) * (0.3 + veil);
    color += u.edge.rgb * pow(ridge, 3.0) * hair * 0.35 * u.rim;
    return dithered(float4(min(color, 1.0), 1), p);
}
