#include "../../Rendering/Common.h"

// Must match GardenScene.Sky.
struct GardenSky {
    float4 top;
    float4 low;
    float4 land;
    float4 sun;     // color, x
    float kind;     // 1 soft focus, 2 hills, 3 night
    float bokeh;
    float rays;
    float height;   // of the sun above the bottom, 0...1
};

// One ridge line; returns its height above the bottom.
static float gardenRidge(float x, float seed, float base, float swell) {
    return base + swell * (noise1(x * 0.0065 + seed) - 0.5) * 2 + swell * 0.35 * (noise1(x * 0.021 + seed * 3) - 0.5);
}

// Distant bushes and trees, far out of focus: overlapping soft discs of foliage.
static float3 gardenSoftLand(float3 color, float2 q, constant GardenSky &u) {
    for (int layer = 0; layer < 3; layer++) {
        float cell = 9 - 2 * layer, top = 25 - 6 * layer;
        float2 g = floor(q / cell);
        for (int j = 1; j >= -1; j--) {
            for (int i = -1; i <= 1; i++) {
                float2 id = g + float2(i, j);
                float3 r = float3(hash22(id + layer * 13.7), hash21(id + layer * 5.1 + 9));
                float2 center = (id + r.xy) * cell;
                float limit = top + 20 * (noise1(center.x * 0.013 + layer * 21) - 0.5);
                float disc = smoothstep(cell * 0.75, cell * 0.12, length(q - center)) * smoothstep(limit + 4, limit - 6, center.y);
                float3 tone = mix(u.low.rgb, u.land.rgb, 0.55 + 0.2 * layer) * (0.72 + 0.6 * r.z);
                color = mix(color, tone, disc * 0.55);
            }
        }
    }
    return color;
}

// Round tree crowns side by side, about 0...1.
static float gardenCrowns(float x, float width, float seed) {
    float i = floor(x / width), f = (x / width - i) * 2 - 1;
    return hash11(i + seed) * sqrt(saturate(1 - f * f));
}

static float3 gardenHills(float3 color, float2 q, float3 haze, float crisp, constant GardenSky &u) {
    float far = gardenRidge(q.x, 11, 21, 6), middle = gardenRidge(q.x, 57, 16, 7), near = gardenRidge(q.x, 93, 11, 6);
    if (q.y > max(far, max(middle, near)) + 7) { return color; }
    // Woods and single tall trees stand on the nearer ridges.
    float grove = smoothstep(0.45, 0.65, noise1(q.x * 0.013 + 8));
    middle += 2.6 * grove * max(gardenCrowns(q.x, 2.3, 5), gardenCrowns(q.x + 0.9, 3.1, 70));
    float slot = floor(q.x / 5), lone = step(0.86, hash11(slot + 300)) * (1 - grove);
    middle += lone * (3 + 3.5 * hash11(slot + 9)) * saturate(1 - abs(q.x - slot * 5 - 2.5) / 0.9);
    near += 3.4 * smoothstep(0.5, 0.65, noise1(q.x * 0.017 + 30)) * max(gardenCrowns(q.x, 3.4, 21), gardenCrowns(q.x + 1.4, 4.3, 44));
    // Every ridge is lit along its edge and sinks into mist below it.
    float3 ridges = float3(far, middle, near), depth = ridges - q.y, inside = saturate(depth * crisp + 0.5);
    float3 clear = float3(0.36, 0.62, 0.88) * mix(float3(1), float3(0.35, 0.45, 0.6), smoothstep(0.0, 12.0, depth));
    float3 edge = 1 + float3(0.10, 0.22, 0.3) * exp(-max(depth, 0.0) * 1.3);
    for (int k = 0; k < 3; k++) { color = mix(color, mix(haze, u.land.rgb, clear[k]) * edge[k], inside[k]); }
    return color;
}

static float gardenBokeh(float2 q, float time) {
    float sum = 0;
    for (int layer = 0; layer < 2; layer++) {
        float cell = layer ? 23 : 41;
        float2 g = q / cell + layer * 7.3, i = floor(g);
        float4 r = float4(hash22(i), hash22(i + 31.7));
        if (r.z > 0.62) { continue; }
        float radius = cell * (0.10 + 0.13 * r.w);
        float d = length((g - i - 0.5) * cell - (r.xy - 0.5) * (cell - 2 * radius)) - radius;
        sum += saturate(0.5 - d * 0.7) * (0.55 + 0.45 * smoothstep(-2.5, 0.0, d)) * (0.55 + 0.45 * sin(time * (0.15 + 0.25 * r.w) + r.x * 40));
    }
    return sum;
}

static float3 gardenStars(float2 q, float y, float time) {
    float2 cell = floor(q * 0.5), offset = (hash22(cell + 5) - 0.5) * 0.8;
    float star = step(0.985, hash21(cell)) * smoothstep(0.34, 0.05, length(q * 0.5 - cell - 0.5 - offset));
    return star * (0.4 + 0.35 * sin(time * (1.2 + 2 * offset.x) + cell.x)) * smoothstep(0.3, 0.8, y);
}

// What never moves.
static float3 gardenPaint(float2 pixel, constant FrameInfo &info, constant GardenSky &u) {
    // Units of 1/39 of the height, y counted up from the bottom.
    float unit = info.size.y / 39;
    float2 q = float2(pixel.x, info.size.y - pixel.y) / unit;
    float y = q.y / 39;
    float2 d = q - float2(u.sun.w / unit, u.height * 39);
    float glow = exp(-length(d * float2(0.35, 1)) / 26);
    float3 color = mix(u.low.rgb, u.top.rgb, smoothstep(0.12, 0.95, y + 0.10 * (noise1(q.x * 0.008) - 0.5)));
    float3 haze = mix(u.low.rgb, u.sun.rgb, glow * 0.5);
    if (u.kind == 2) {
        // Long evening clouds, lit from below.
        float cloud = smoothstep(0.42, 0.75, fbm(float2(q.x * 0.010, q.y * 0.10 + 7), 5)) * smoothstep(0.4, 0.75, y);
        color = mix(color, haze * 1.05, cloud * 0.5);
    }
    color += u.sun.rgb * glow * (u.kind == 3 ? 0.3 : 0.55);
    if (u.kind == 3) {
        // A full moon with darker seas, slightly shaded towards one edge.
        float disc = length(d) - 5.2, seas = smoothstep(0.35, 0.7, fbm(d * 0.40 + 21.5, 4));
        float3 moon = u.sun.rgb * mix(1.0, 0.72, seas) * (0.93 + 0.018 * (d.y - d.x));
        color += u.sun.rgb * 0.22 * exp(-max(disc, 0.0) * 0.22);
        color = mix(color, moon, saturate(0.5 - disc * unit));
    }
    color = u.kind == 1 ? gardenSoftLand(color, q, u) : gardenHills(color, q, haze, unit, u);
    // Ground mist gathers where the grass begins.
    color = mix(color, haze, 0.35 * smoothstep(0.42, 0.10, y));
    return color;
}

// Painted once, so there is time for four samples per pixel.
fragment float4 gardenScenery(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant GardenSky &u [[buffer(1)]]) {
    float3 color = 0;
    for (int k = 0; k < 4; k++) { color += gardenPaint(pixelAt(in.position, info) + float2(k & 1, k >> 1) * 0.5 - 0.25, info, u); }
    return dithered(float4(color / 4, 1), pixelAt(in.position, info));
}

fragment float4 gardenSky(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant GardenSky &u [[buffer(1)]],
                          texture2d<float> scenery [[texture(0)]]) {
    float3 color = scenery.read(uint2(pixelAt(in.position, info))).rgb;
    float unit = info.size.y / 39;
    float2 q = float2(in.position.x, info.size.y - pixelAt(in.position, info).y) / unit;
    float y = q.y / 39;
    // The lawn covers the rest.
    if (y < 0.14) { return float4(color, 1); }
    float2 d = q - float2(u.sun.w / unit, u.height * 39);
    if (u.kind == 3) { color += gardenStars(q, y, info.time) * saturate(1.4 - 4 * color.r); }
    if (u.bokeh > 0) {
        float glow = exp(-length(d * float2(0.35, 1)) / 26);
        color += mix(u.sun.rgb, u.low.rgb, 0.35) * gardenBokeh(q, info.time) * u.bokeh * (0.08 + 0.14 * glow);
    }
    if (u.rays > 0) {
        // Shafts of light that fan out from the sun and slowly change.
        float angle = d.x / (abs(d.y - 40) + 14);
        float shaft = noise1(angle * 3.2 + info.time * 0.03 + 50) * noise1(angle * 7.1 - info.time * 0.05 + 90);
        color += u.sun.rgb * shaft * u.rays * 0.35 * exp(-abs(d.x) / 170) * (0.35 + 0.65 * y);
    }
    return float4(color, 1);
}
