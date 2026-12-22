#include "AuroraCommon.h"

// The land is painted once into a picture whose channels hold light, not color:
// red = snow facing the sky, green = haze, blue = bright rim, alpha = cover.
// Must match AuroraScene.Land.
struct AuroraLand {
    float horizon;
    float peaks;
    float forest;
    float water;
    float snow;
    float cabins;
};

static float auroraLandRidges(float2 p, int octaves) {
    float sum = 0, amount = 0.5, carry = 1;
    for (int i = 0; i < octaves; i++) {
        float n = 1 - abs(noise2(p) * 2 - 1);
        n *= n;
        sum += n * amount * carry;
        carry = saturate(n * 1.6);
        p = float2(1.6 * p.x + 1.2 * p.y, -1.2 * p.x + 1.6 * p.y) + 7.7;
        amount *= 0.48;
    }
    return sum;
}

static float auroraLandHeight(float2 p, float peaks, int octaves) {
    float away = length(p);
    float massif = 0.2 + 1.15 * smoothstep(0.15, 0.85, noise2(p * 0.4 + 4.1));
    return 0.31 * peaks * massif * auroraLandRidges(p * 0.62 + 20, octaves) * smoothstep(3.5, 8.0, away);
}

// Looks out over real terrain: the panorama turns with x, so near and far peaks relate naturally.
static float4 auroraLandPeaks(float2 p, float unit, constant AuroraLand &land) {
    float turn = p.x / unit * 0.00165 + 0.4, slope = (land.horizon - p.y) / unit * 0.00165;
    float2 look = float2(sin(turn), cos(turn));
    if (slope < -0.003 || slope > 0.07 * max(1.0, land.peaks)) { return 0; }
    const float eye = 0.03;
    float previous = 3.6, distance = -1;
    for (int i = 0; i < 110; i++) {
        float d = 3.6 + i * 0.105;
        if (auroraLandHeight(look * d, land.peaks, 5) > eye + slope * d) { distance = d; break; }
        previous = d;
    }
    if (distance < 0) { return 0; }
    for (int i = 0; i < 6; i++) {
        float middle = (previous + distance) / 2;
        if (auroraLandHeight(look * middle, land.peaks, 5) > eye + slope * middle) { distance = middle; } else { previous = middle; }
    }
    float2 at = look * distance;
    float e = 0.006;
    float h = auroraLandHeight(at, land.peaks, 8);
    float3 normal = normalize(float3(h - auroraLandHeight(at + float2(e, 0), land.peaks, 8), e,
                                     h - auroraLandHeight(at + float2(0, e), land.peaks, 8)));
    // Light falls from the sky ahead and a little from the left.
    float2 side = float2(look.y, -look.x);
    float3 from = normalize(float3(look.x * 0.15 - side.x * 0.75, 0.62, look.y * 0.15 - side.y * 0.75));
    float lit = saturate(dot(normal, from));
    float holds = smoothstep(0.5, 0.7, normal.y + 0.18 * noise2(at * 60) + (h * 0.7 - 0.12) + (land.snow - 0.6) * 0.8);
    float shine = mix(0.16, 1.0, holds * step(0.01, land.snow)) * (0.06 + 1.1 * pow(lit, 2.0));
    return float4(shine, smoothstep(4.0, 15.0, distance), 0, 1);
}

// A conifer standing at `foot`: ragged tiers that carry snow on top.
static float4 auroraLandTree(float2 p, float2 foot, float tall, float seed, float snow) {
    float v = (p.y - (foot.y - tall)) / tall;
    if (v < 0 || v > 1.08) { return 0; }
    float x = p.x - foot.x - (hash11(seed + 5) - 0.5) * 0.06 * tall * (1 - v);
    float tiers = 5 + floor(hash11(seed) * 4);
    float side = x < 0 ? 17 : 0;
    float tier = pow(v, 0.85) * tiers + 0.35 * hash11(seed + side), step = fract(tier);
    float spread = 0.7 + 0.5 * hash11(floor(tier) * 3.1 + seed + side);
    float reach = tall * 0.21 * pow(v, 0.8) * (0.42 + 0.58 * step) * spread + 0.1;
    float trunk = v > 0.9 ? tall * 0.025 : 0;
    if (abs(x) > (v < 0.94 ? reach : trunk)) { return 0; }
    float laden = smoothstep(0.65, 0.1, step) * smoothstep(0.25, 0.9, abs(x) / reach + 0.35);
    return float4(0.05 + 0.6 * laden * snow, 0, smoothstep(0.55, 1.0, abs(x) / reach) * (1 - 0.6 * v), 1);
}

static float4 auroraLandForest(float2 q, float ground, constant AuroraLand &land) {
    // Three rows, the nearest drawn last.
    float4 found = 0;
    for (int row = 0; row < 3; row++) {
        float gap = row == 0 ? 1.5 : row == 1 ? 4.2 : 11;
        float cell = floor(q.x / gap);
        for (int n = -1; n <= 1; n++) {
            float id = cell + n, seed = id * 1.37 + row * 71;
            float x = (id + 0.5 + 0.75 * (hash11(seed + 2) - 0.5)) * gap;
            float grove = noise1(x / 62 + row * 13 + 2);
            if (hash11(seed + 9) > smoothstep(row == 0 ? 0.25 : 0.34, 0.75, grove) * land.forest * 1.5) { continue; }
            float tall = (row == 0 ? 3.6 : row == 1 ? 6.6 : 11.5) * (0.45 + 0.85 * hash11(seed + 4)) * (0.7 + 0.5 * grove);
            if (land.water > 0) { tall *= 0.62; }
            float foot = -ground + row * (land.water > 0 ? 0.2 : 0.9);
            float4 tree = auroraLandTree(q, float2(x, foot), tall, seed, land.snow);
            tree.y = tree.w * (row == 0 ? 0.3 : row == 1 ? 0.12 : 0);
            if (tree.w > 0) { found = tree; }
        }
    }
    return found;
}

// Small log house: x and y from the middle of its floor, in points.
static float4 auroraLandCabin(float2 q) {
    float roof = -3.2 - (2.5 - abs(q.x) * 0.72);
    if (abs(q.x) < 3.4 && q.y > roof && q.y < roof + 1.1) { return float4(0.85, 0, 0.3, 1); }
    bool chimney = abs(q.x - 1.5) < 0.42 && q.y < -3 && q.y > -6.3;
    bool walls = abs(q.x) < 2.6 && q.y <= 0.3 && q.y > roof;
    return walls || chimney ? float4(0.07 + 0.04 * step(0.5, fract(q.y * 1.2)), 0, 0, 1) : 0;
}

fragment float4 auroraLandBake(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                               constant AuroraLand &land [[buffer(1)]]) {
    float unit = info.scale;
    float4 sum = 0;
    for (int i = 0; i < 6; i++) {
        float2 p = pixelAt(in.position, info) + float2((i % 2) * 0.5 - 0.25, (i / 2) / 3.0 - 0.333);
        float4 color = land.peaks > 0 ? auroraLandPeaks(p, unit, land) : 0;
        float2 q = float2(p.x, p.y - land.horizon) / unit;
        float ground = auroraGround(q.x, land.water > 0);
        if (q.y > -ground) {
            // Snow field, or a narrow shore of dark stones.
            float depth = q.y + ground;
            float soft = noise2(float2(q.x / 9, depth * 0.8 + noise1(q.x / 30) * 4));
            color = land.water > 0 ? float4(0.10 + 0.25 * hash21(floor(q * float2(0.9, 2))) * land.snow, 0.05, 0, 1)
                : float4(mix(0.2, 0.42 + 0.3 * soft + 0.25 * exp(-depth * 1.5), land.snow), 0, 0, 1);
        }
        float4 tree = land.forest > 0 ? auroraLandForest(q, ground, land) : 0;
        if (tree.w > 0) { color = tree; }
        for (int c = 0; land.cabins > 0 && c < 4; c++) {
            float x = auroraCabin(c, info.size.x / unit);
            float4 house = auroraLandCabin(float2(q.x - x, q.y + auroraGround(x, land.water > 0) - 0.3));
            if (house.w > 0) { color = house; }
        }
        sum += color;
    }
    return sum / 6;
}

// Turns the picture of light into color under the sky of this moment.
static float4 auroraLandColor(float4 baked, float2 p, constant FrameInfo &info, constant AuroraUniforms &u) {
    float3 glow = mix(u.low.rgb, u.mid.rgb, 0.5) * auroraEnergy(p.x, info, u) * u.brightness;
    float3 ambient = mix(u.skyTop.rgb, u.skyLow.rgb, 0.4);
    float3 color = u.land.rgb * (ambient * 1.1 + 0.008) * (0.5 * baked.a + 3.4 * baked.r) + u.land.rgb * glow * (baked.r * 0.5 + baked.b * 0.22);
    float3 haze = u.skyLow.rgb + glow * 0.07;
    float far = baked.a > 0 ? baked.g / baked.a : 0;
    color = mix(color, haze * baked.a, far * 0.55);
    return float4(min(color, baked.a), baked.a);
}

// Warm windows and the light they throw on the snow.
static float3 auroraLandLamps(float2 q, float width, constant AuroraUniforms &u) {
    float3 light = 0;
    for (int i = 0; i < 4; i++) {
        float x = auroraCabin(i, width);
        float2 d = q - float2(x, -auroraGround(x, u.water > 0) - 0.6);
        if (abs(d.x) > 26) { continue; }
        float flicker = 0.92 + 0.08 * noise1(u.twinkle * 3 + i * 40);
        float2 pane = abs(float2(abs(d.x) - 1.05, d.y - 0.1)) - float2(0.55, 0.62);
        light += u.lamp.rgb * flicker * (1.1 * saturate(0.5 - max(pane.x, pane.y) * 2) + 0.3 * exp(-dot(d * float2(0.6, 1), d * float2(0.6, 1)) / 14));
    }
    return light;
}

fragment float4 auroraGroundFragment(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                                     constant AuroraUniforms &u [[buffer(1)]], texture2d<float> land [[texture(0)]]) {
    float2 p = pixelAt(in.position, info);
    if (auroraHidden(p.x, info) || p.y < u.horizon - 40 * info.scale) { return 0; }
    constexpr sampler smooth(filter::linear, address::clamp_to_edge);
    float2 q = float2(p.x, p.y - u.horizon) / info.scale;
    float4 color;
    if (u.water > 0 && q.y > 0) {
        // Upside-down land on moving water: long flat ripples that grow toward the viewer.
        float2 wave = float2(p.x / (17 * info.scale), q.y * 1.5 - u.rays * 0.55);
        float ripple = noise2(wave) - 0.5 + 0.5 * (noise2(wave * float2(3.1, 2.3) + 40) - 0.5);
        float2 from = float2(p.x + ripple * (1.5 + q.y * 1.2) * info.scale, u.horizon - (q.y * 2.15 + ripple * (0.6 + q.y * 0.22)) * info.scale - 1);
        color = auroraLandColor(land.sample(smooth, from / info.size), from, info, u) * float4(0.62, 0.66, 0.74, 0.85);
        float glint = smoothstep(0.24, 0.5, ripple) * exp(-q.y * 0.06);
        color.rgb += (mix(u.low.rgb, u.mid.rgb, 0.6) * auroraEnergy(p.x, info, u) * u.brightness * 0.25 + u.skyLow.rgb * 0.25) * glint;
        // A line of light where the water meets the shore.
        color.rgb += u.skyLow.rgb * 0.5 * exp(-q.y * 2.5);
        if (u.cabins > 0) {
            float2 lamp = float2(q.x + ripple * (2 + q.y), -q.y * 0.8 - 1);
            color.rgb += auroraLandLamps(lamp, info.size.x / info.scale, u) * 0.5 * (0.5 + ripple);
        }
    } else {
        float4 baked = land.read(uint2(p));
        if (baked.a == 0 && q.y < -14) { return 0; }
        color = auroraLandColor(baked, p, info, u);
        if (u.cabins > 0) { color.rgb += auroraLandLamps(q, info.size.x / info.scale, u) * color.a; }
        // Mist resting on the shore.
        float mist = exp(-abs(q.y + 1.5) / 3.2) * noise1(q.x / 46 - u.flow * 1.4 + 11) * 0.3;
        color = over(float4((u.skyLow.rgb * 1.1 + u.mid.rgb * 0.05) * mist, mist), color);
    }
    return dithered(min(color, 1.0), p);
}
