#include "../../Rendering/Common.h"

// Must match LeavesScene.Sky.
struct LeavesSky {
    float4 top;
    float4 low;
    float4 land;
    float4 leaf;    // tint of the distant canopy
    float4 sun;     // color, x
    float kind;     // 1 woods, 2 mountains, 3 night
    float rays;
    float mist;
    float height;   // of the sun above the bottom, 0...1
};

// MARK: Scenery, painted once

struct LeavesTrunk {
    float cover;
    float edge;   // light on the side that faces the sun
    float bark;
};

// A row of trunks.
static LeavesTrunk leavesTrunks(float2 q, float cell, float width, float soft, float seed, float sunX) {
    LeavesTrunk result = { 0, 0, 0 };
    float i = floor(q.x / cell);
    for (int k = -1; k <= 1; k++) {
        float id = i + k;
        float3 r = float3(hash22(float2(id, seed)), hash11(id + seed * 3));
        if (r.z > 0.78) { continue; }
        float x = (id + 0.1 + 0.8 * r.x) * cell + (r.y - 0.5) * 0.24 * (q.y - 12) + sin(q.y * 0.12 + r.y * 20) * 0.35;
        float girth = width * (0.5 + 0.9 * r.y) * (1.15 - 0.010 * q.y + 0.6 * exp(-(q.y - 5) * 0.4));
        float d = (q.x - x) / girth, inside = smoothstep(soft, -soft, (abs(d) - 1) * girth);
        float bark = noise2(float2(d * 3 + id * 7, q.y * 0.35)) * 0.6 + noise2(float2(d * 7 + id * 3, q.y * 0.9)) * 0.4;
        result.edge = mix(result.edge, smoothstep(-0.1, 1.0, d * sign(sunX - x)), inside);
        result.bark = mix(result.bark, bark, inside);
        result.cover = max(result.cover, inside);
    }
    return result;
}

// Foliage out of focus: many overlapping soft discs of light and shade.
static float4 leavesCrowns(float2 q, float cell, float low, float seed, float3 color, float3 sunlit) {
    float4 result = 0;
    float2 g = floor(q / cell);
    for (int j = 1; j >= -1; j--) {
        for (int i = -1; i <= 1; i++) {
            float2 id = g + float2(i, j);
            float3 r = float3(hash22(id + seed), hash21(id + seed * 2 + 9));
            float2 center = (id + r.xy) * cell;
            float thick = noise1(center.x * 0.030 + seed * 5) * 0.65 + noise1(center.x * 0.11 + seed * 9) * 0.35;
            if (r.z > smoothstep(low, low + 13, center.y + (thick - 0.5) * 26)) { continue; }
            float radius = cell * (0.42 + 0.42 * r.y), d = length(q - center) - radius;
            float disc = smoothstep(0.55, -0.35, d);
            float3 tone = color * (0.62 + 0.62 * fract(r.z * 17)) + sunlit * step(0.72, fract(r.z * 31));
            result = over(float4(tone, 1) * disc * 0.8, result);
        }
    }
    return result;
}

static float3 leavesWoods(float3 color, float2 q, float glow, float2 sun, constant LeavesSky &u) {
    const float3 cells = float3(6, 15, 43), widths = float3(0.42, 0.95, 2.3), softs = float3(0.4, 0.3, 0.55);
    float3 mist = mix(u.low.rgb, u.sun.rgb, glow * 0.45);
    float dim = u.kind == 3 ? 0.42 : 0.85;
    // A clearing around the moon.
    float open = u.kind == 3 ? smoothstep(8.0, 15.0, length((q - sun) * float2(0.8, 1))) : 1;
    for (int layer = 0; layer < 3; layer++) {
        float near = float(layer) / 2;
        // The floor of this distance, with shrubs along it.
        float floorY = 10.5 - layer * 2.6 + 2.2 * noise1(q.x * 0.03 + layer * 31);
        LeavesTrunk trunk = leavesTrunks(q, cells[layer], widths[layer], softs[layer], 3 + layer * 11, sun.x);
        float3 wood = mix(mist, u.land.rgb, 0.36 + 0.44 * near) * (0.80 + 0.4 * trunk.bark * near) + u.sun.rgb * trunk.edge * (0.03 + 0.20 * glow) * (0.5 + 0.8 * trunk.bark);
        color = mix(color, wood, trunk.cover * smoothstep(floorY - 1.5, floorY, q.y) * (layer > 0 ? open : 1));
        float3 leaf = mix(mist, u.leaf.rgb * dim, 0.36 + 0.24 * near);
        float4 crown = leavesCrowns(q, 2.2 + 0.8 * layer, 23 + 3 * near, layer * 19.7 + 2, leaf * (0.95 - 0.3 * near), u.sun.rgb * (0.05 + 0.22 * glow)) * open;
        color = crown.rgb * 0.9 + color * (1 - crown.a * 0.9);
        float shrub = floorY + 2.4 * noise1(q.x * 0.21 + layer * 9) * noise1(q.x * 0.045 + layer * 5);
        float below = shrub - q.y;
        float3 earth = mix(mist, mix(u.land.rgb, u.leaf.rgb * dim, 0.18), 0.35 + 0.35 * near) * (0.9 + 0.3 * noise2(q * float2(0.5, 1.6) + layer * 40));
        color = mix(color, earth + u.sun.rgb * glow * 0.07 * exp(-max(below, 0.0) * 0.6), smoothstep(-0.7, 0.7, below));
    }
    return color;
}

static float leavesRidge(float x, float seed, float base, float swell) {
    return base + swell * (noise1(x * 0.006 + seed) * 2 - 1) + swell * 0.4 * (noise1(x * 0.022 + seed * 3) - 0.5);
}

// A tiered tower among the trees, seen from afar. Distance to its outline.
static float leavesTower(float2 p) {
    float d = boxDistance(p - float2(0, 4.6), float2(1.1, 4.6), 0);
    for (int k = 0; k < 4; k++) {
        float2 r = p - float2(0, 2.6 + 2.2 * k);
        float eave = (3.1 - 0.42 * k) * (1 - 0.72 * saturate(r.y / 0.95));
        d = min(d, max(abs(r.x) - eave, abs(r.y - 0.4 - 0.05 * r.x * r.x * 0.5) - 0.5));
    }
    return min(d, boxDistance(p - float2(0, 11), float2(0.14, 1.8), 0));
}

static float3 leavesMountains(float3 color, float2 q, float3 haze, float unit, float width, constant LeavesSky &u) {
    // One great peak with snow on its shoulders.
    float px = q.x - width * (width > 600 ? 0.655 : 0.36), slope = abs(px);
    float rough = fbm(float2(q.x * 0.11, 3), 4) - 0.5;
    float peak = min(9.5 + 25 * exp(-slope / 46) + rough * 5 * smoothstep(2.0, 40.0, slope), 32.3 + rough * 1.6);
    float inside = saturate((peak - q.y) * unit + 0.5);
    float gully = fbm(float2(px * 0.35 / (0.4 + (35 - q.y) * 0.05), q.y * 0.10 + 5), 4);
    float snow = smoothstep(-1.6, 1.6, q.y - 21.5 + 13 * (gully - 0.5));
    float side = smoothstep(-7.0, 7.0, (u.sun.w / unit > q.x - px ? 1 : -1) * (px + (gully - 0.5) * 16));
    float3 rock = mix(haze, u.land.rgb, 0.50) * (0.75 + 0.5 * gully), white = mix(haze, float3(0.93, 0.93, 1.0), 0.30 + 0.38 * side);
    color = mix(color, mix(mix(rock, white, snow) * mix(0.84, 1.08, side), haze, smoothstep(20.0, 9.0, q.y) * 0.75), inside);

    float far = leavesRidge(q.x, 31, 14, 4.5) + 0.8 * fbm(float2(q.x * 0.5, 1), 3);
    color = mix(color, mix(haze, u.land.rgb, 0.50 - 0.025 * (far - q.y)) * (0.92 + 0.2 * noise2(q * float2(0.6, 1.1))), saturate((far - q.y) * unit + 0.5));
    float tower = leavesTower(q - float2(width * (width > 600 ? 0.775 : 0.74), 10.5));
    color = mix(color, mix(haze, u.land.rgb, 0.85) * 0.85, saturate(0.5 - tower * unit));
    // Round trees along the shore, some of them in blossom, back rows first.
    for (int row = 2; row >= 0; row--) {
        float cell = 2.6 - 0.3 * row, base = floor(q.x / cell);
        for (int k = -1; k <= 1; k++) {
            float id = base + k;
            float3 r = float3(hash22(float2(id, row * 7 + 1)), hash11(id * 1.7 + row * 31));
            float2 center = float2((id + r.x) * cell, 9.8 + row * 1.0 + 3.2 * r.y * noise1(id * 0.19 + row * 5));
            float2 p = (q - center) / float2(1, 0.85);
            float radius = cell * (0.55 + 0.3 * r.y), d = length(p) - radius;
            bool blooms = noise1(id * cell * 0.045 + 40) + 0.25 * (r.z - 0.5) > 0.56;
            float3 tone = blooms ? u.leaf.rgb * 0.80 : u.land.rgb * 1.05;
            tone *= 0.70 + 0.35 * saturate(0.5 + p.y / radius * 0.6) + 0.25 * noise2(q * 2.3);
            color = mix(color, mix(haze, tone, 0.80 - 0.14 * row), saturate(0.5 - d * unit * 0.8));
        }
    }
    return color;
}

static float3 leavesPaint(float2 pixel, constant FrameInfo &info, constant LeavesSky &u) {
    float unit = info.size.y / 39;
    float2 q = float2(pixel.x, info.size.y - pixel.y) / unit;
    // Mountains stand on the far shore of a lake, which mirrors them.
    const float shore = 9.2;
    bool isWater = u.kind == 2 && q.y < shore;
    float depth = shore - q.y;
    if (isWater) { q.y = shore + depth * 2.1; }
    float y = q.y / 39, sunX = u.sun.w / unit;
    float2 d = q - float2(sunX, u.height * 39);
    float glow = exp(-length(d * float2(0.32, 1)) / 24);
    float3 color = mix(u.low.rgb, u.top.rgb, smoothstep(0.1, 1.0, y + 0.12 * (noise1(q.x * 0.009) - 0.5)));
    float3 haze = mix(u.low.rgb, u.sun.rgb, glow * 0.45);
    if (u.kind != 1) {
        // Thin streaks of cloud.
        float cloud = smoothstep(0.42, 0.8, fbm(float2(q.x * 0.011, q.y * 0.11 + 7), 4)) * smoothstep(0.25, 0.6, y);
        color = mix(color, haze * 1.05, cloud * 0.45);
    }
    color += u.sun.rgb * glow * (u.kind == 3 ? 0.25 : 0.5);
    if (u.kind == 3) {
        float disc = length(d) - 6;
        float seas = smoothstep(0.35, 0.7, fbm(d * 0.36 + 21.5, 4));
        color = mix(color, u.sun.rgb * mix(1.02, 0.72, seas) * (0.93 + 0.016 * (d.y - d.x)), saturate(0.5 - disc * unit));
    }
    color = u.kind == 2 ? leavesMountains(color, q, haze, unit, info.size.x / unit, u) : leavesWoods(color, q, glow, float2(sunX, u.height * 39), u);
    if (isWater) { color = mix(color, u.land.rgb, 0.18 + 0.02 * depth) * 0.90; }
    return color;
}

// Painted once, so there is time for four samples per pixel.
fragment float4 leavesScenery(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant LeavesSky &u [[buffer(1)]]) {
    float3 color = 0;
    for (int k = 0; k < 4; k++) { color += leavesPaint(pixelAt(in.position, info) + float2(k & 1, k >> 1) * 0.5 - 0.25, info, u); }
    return dithered(float4(color / 4, 1), pixelAt(in.position, info));
}

// MARK: Air, painted every frame

fragment float4 leavesSky(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant LeavesSky &u [[buffer(1)]],
                          texture2d<float> scenery [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, coord::pixel);
    float unit = info.size.y / 39;
    float2 q = float2(in.position.x, info.size.y - pixelAt(in.position, info).y) / unit, at = pixelAt(in.position, info);
    float y = q.y / 39;
    float glint = 0;
    if (u.kind == 2 && q.y < 9.2) {
        // Ripples get wider towards the viewer.
        float depth = 9.2 - q.y, wave = noise2(float2(q.x * 0.10 + info.time * 0.12, q.y * 1.7 - info.time * 0.35)) - 0.5;
        at.x += wave * depth * 0.9 * unit;
        glint = smoothstep(0.27, 0.42, wave) * 0.16;
    }
    float3 color = scenery.sample(smooth, at).rgb;
    float2 d = q - float2(u.sun.w / unit, u.height * 39);
    if (u.kind == 3 && y > 0.4) {
        float2 cell = floor(q * 0.5), offset = (hash22(cell + 5) - 0.5) * 0.8;
        float star = step(0.985, hash21(cell)) * smoothstep(0.34, 0.05, length(q * 0.5 - cell - 0.5 - offset));
        color += star * (0.35 + 0.3 * sin(info.time * (1.2 + 2 * offset.x) + cell.x)) * smoothstep(0.35, 0.8, y) * saturate(1 - 5 * color.r);
    }
    float glow = exp(-length(d * float2(0.32, 1)) / 24);
    color += u.sun.rgb * glint * (0.3 + glow);
    if (u.rays > 0) {
        // Shafts of light between the trees.
        float along = d.x + q.y * 0.62;
        float shaft = smoothstep(0.35, 0.85, noise1(along * 0.085 + info.time * 0.02 + 50)) * (0.6 + 0.4 * noise1(along * 0.31 - info.time * 0.04 + 90));
        color += u.sun.rgb * shaft * u.rays * 0.28 * exp(-abs(d.x) / 230) * (0.3 + 0.7 * y);
    }
    if (u.mist > 0) {
        float drift = noise2(float2(q.x * 0.014 - info.time * 0.02, q.y * 0.07 + info.time * 0.01));
        color = mix(color, mix(u.low.rgb, u.sun.rgb, glow * 0.45), u.mist * 0.6 * smoothstep(0.35, 0.8, drift) * smoothstep(0.75, 0.15, y));
    }
    return float4(color, 1);
}
