#include "../../Rendering/Common.h"

// Must match FirefliesScene.Forest. Lengths are in units: 1/39 of the height.
struct FirefliesForest {
    float4 top;
    float4 low;
    float4 trees;
    float4 mist;    // color, amount
    float4 moon;    // color, x
    float moonHeight;
    float moonSize;
    float density;
    float kind;     // 0 pines, 1 broadleaf, 2 birch
    float owl;      // where the owl's bough is, or below 0
    float pond;     // height of the water, or 0
    float shafts;
};

// What a pixel shows, and how it answers to light from a firefly.
struct FirefliesSurface {
    float3 color;
    float3 relief;
};

static void firefliesCover(thread FirefliesSurface &s, float3 color, float3 relief, float amount) {
    s.color = mix(s.color, color, amount);
    s.relief = mix(s.relief, relief, amount);
}

// A spruce with drooping, ragged boughs. `p` is measured from its foot, y up. Returns coverage and moonlit edge.
static float2 firefliesPine(float2 p, float height, float seed, float crisp, float side) {
    float t = 1 - p.y / height;
    if (t < 0 || p.y < -1 || abs(p.x) > height * 0.27) { return 0; }
    float tiers = 7 + floor(seed * 4), drop = abs(p.x) / height * 2.6, tier = (t + drop * 0.35) * tiers, f = fract(tier);
    float ragged = noise2(float2(p.x * 1.9 + seed * 60, p.y * 1.7)) - 0.5 + 0.35 * (hash11(floor(tier) + seed * 91) - 0.5);
    float reach = height * 0.19 * (0.05 + t * (0.45 + 0.60 * f)) * (1 + 0.55 * ragged);
    reach = t > 0.93 ? height * 0.016 : reach;
    float d = abs(p.x) - reach;
    float edge = smoothstep(-0.25, 0.9, p.x * side / max(reach, 0.2)) * (0.45 + 0.75 * smoothstep(0.65, 0.05, f));
    return float2(saturate(0.5 - d * crisp), edge);
}

// A broad tree: a trunk and a crown of many leafy clumps.
static float2 firefliesOak(float2 p, float height, float seed, float crisp, float side) {
    if (p.y < -1 || abs(p.x) > height * 0.5 || p.y > height * 1.12) { return 0; }
    float girth = height * 0.028 * (1.3 - p.y / height);
    float2 result = float2(saturate(0.5 - (abs(p.x - 0.4 * sin(p.y * 0.2 + seed * 9)) - girth) * crisp) * step(p.y, height * 0.75), 0.3);
    for (int k = 0; k < 11; k++) {
        float2 r = hash22(float2(k, seed * 90));
        float2 center = float2((r.x - 0.5) * height * 0.60, height * (0.48 + 0.46 * r.y));
        center.x *= 1 - 0.6 * smoothstep(0.65, 1.0, center.y / height);
        float radius = height * (0.10 + 0.08 * fract(r.x * 7));
        float2 e = p - center;
        float d = length(e) - radius * (0.86 + 0.3 * noise2(p * 1.5 + k));
        float inside = saturate(0.5 - d * crisp);
        result = mix(result, float2(1, saturate(0.35 + 0.5 * (e.x * side + e.y) / radius) * (0.6 + 0.6 * noise2(p * 2.1))), inside);
    }
    return result;
}

static void firefliesRow(thread FirefliesSurface &s, float2 q, constant FirefliesForest &u, float ground, float spacing, float2 heights, float seed, float haze, float3 mist, float crisp, float moonX) {
    float base = floor(q.x / spacing);
    for (int k = -2; k <= 2; k++) {
        float id = base + k;
        float4 r = float4(hash22(float2(id, seed)), hash22(float2(id, seed + 40)));
        float x = (id + r.x) * spacing;
        // Woods and clearings alternate.
        if (r.z > u.density * (0.45 + 1.1 * smoothstep(0.25, 0.6, noise1(x * 0.011 + seed * 3)))) { continue; }
        // Nothing stands right in front of the moon.
        if (haze < 0.7 && abs(x - moonX) < u.moonSize + (u.kind == 0 ? 5 : 12)) { continue; }
        float height = mix(heights.x, heights.y, r.y), side = sign(moonX - x);
        float2 p = float2(q.x - x, q.y - ground);
        bool isPine = u.kind == 0 || (u.kind == 2 && r.w > 0.75);
        float2 tree = isPine ? firefliesPine(p, height, r.w, crisp, side) : firefliesOak(p, height * 0.9, r.w, crisp, side);
        if (tree.x <= 0) { continue; }
        float shine = exp(-abs(moonX - x) / 110);
        // The foot of every tree stands in mist.
        float veil = saturate(haze + (1 - haze) * 0.55 * smoothstep(9.0, 0.0, p.y) * u.mist.w);
        float3 color = mix(u.trees.rgb * (0.75 + 0.5 * r.y), mist, veil) + u.moon.rgb * tree.y * (0.035 + 0.20 * shine) * (1 - 0.6 * haze);
        firefliesCover(s, color, u.trees.rgb * (0.4 + tree.y) * (1 - haze), tree.x);
    }
}

// Trunks close to the viewer that leave the picture at the top.
static void firefliesTrunks(thread FirefliesSurface &s, float2 q, constant FirefliesForest &u, float crisp, float moonX, float width) {
    const float cell = 44;
    float base = floor(q.x / cell);
    for (int k = -1; k <= 2; k++) {
        float id = base + k;
        float4 r = float4(hash22(float2(id, 5)), hash22(float2(id, 77)));
        float x = (id + 0.15 + 0.7 * r.x) * cell;
        bool isOwls = false;
        if (k == 2) {
            // The owl has a tree of its own.
            if (u.owl < 0) { continue; }
            x = u.owl + 13;
            isOwls = true;
        } else if (r.z > 0.25 + u.density * 0.6 || abs(x - moonX) < 13 || (u.owl > 0 && abs(x - u.owl) < 24) || (width < 400 && k != 0)) { continue; }
        float girth = (u.kind == 2 ? 1.0 : 1.7) * (0.7 + 0.8 * r.y), side = sign(moonX - x);
        float bow = (r.w - 0.5) * 0.16 * (q.y - 8) + 0.5 * sin(q.y * 0.13 + r.y * 20);
        // Roots spread at the foot; stubs of old branches break the outline.
        float reach = girth * (1.1 - 0.006 * q.y + 1.1 * exp(-(q.y - 3) * 0.33));
        float d = (q.x - x - bow) / reach;
        float knot = noise2(float2(q.y * 0.6 + id * 9, side)) * 0.16;
        float cover = saturate(0.5 - (abs(d) - 1 - knot * 0.5) * reach * crisp);
        // Boughs reach out to both sides.
        float bough = 1e3;
        for (int b = 0; b < 4; b++) {
            float2 h = hash22(float2(b + 3, id * 3 + (isOwls ? 900 : 0)));
            float dir = b % 2 ? 1 : -1, rise = 14 + 22 * h.x, slope = 0.25 + 0.5 * h.y;
            if (isOwls && b == 0) { dir = -1; rise = 15.8; slope = 0.05; }
            float along = (q.x - x - bow) * dir, span = isOwls && b == 0 ? 26 : 9 + 10 * h.y;
            if (along < 0 || along > span) { continue; }
            float middle = rise + slope * along - 0.008 * along * along + 0.35 * sin(along * 0.7 + h.x * 9);
            bough = min(bough, abs(q.y - middle) - (girth * 0.36 + 0.1) * (1 - 0.85 * along / span));
        }
        cover = max(cover, saturate(0.5 - bough * crisp));
        if (cover <= 0) { continue; }
        float round_ = sqrt(saturate(1 - d * d)), light = smoothstep(-0.2, 1.0, d * side);
        float bark = fbm(float2(d * reach * 1.7 + id * 7, q.y * 0.38), 4);
        float3 wood = u.trees.rgb * (0.55 + 0.8 * bark) + u.moon.rgb * light * (0.05 + 0.13 * exp(-abs(moonX - x) / 120)) * (0.3 + 1.3 * bark);
        float3 relief = float3(0.34, 0.27, 0.20) * (0.25 + 1.3 * bark) * (0.35 + 0.65 * round_);
        if (u.kind == 2) {
            // White birch bark with dark scars.
            float scar = smoothstep(0.62, 0.72, noise2(float2(d * 1.3 + id, q.y * 1.25 + id * 5)));
            float3 pale = mix(u.trees.rgb, u.moon.rgb, 0.34) * (0.55 + 0.6 * light) * (0.7 + 0.5 * bark);
            wood = mix(pale, u.trees.rgb * 0.5, scar);
            relief = float3(0.75, 0.74, 0.68) * (0.4 + 0.6 * round_) * mix(1.0, 0.2, scar);
        }
        // Moss grows upwards from the foot.
        float moss = smoothstep(13.0, 4.0, q.y + 9 * (bark - 0.5));
        wood = mix(wood, wood * float3(0.75, 1.15, 0.75), moss);
        relief = mix(relief, float3(0.22, 0.40, 0.12) * (0.4 + 1.2 * bark), moss * 0.7);
        firefliesCover(s, wood, relief, cover);
    }
}

// Foliage that hangs into the picture from above.
static void firefliesCanopy(thread FirefliesSurface &s, float2 q, constant FirefliesForest &u, float crisp, float moonX) {
    if (q.y < 24) { return; }
    const float cell = 2.1;
    float2 g = floor(q / cell);
    float keep = 1 - exp(-pow((q.x - moonX) / 26, 2.0));
    for (int j = 1; j >= -1; j--) {
        for (int i = -1; i <= 1; i++) {
            float2 id = g + float2(i, j);
            float3 r = float3(hash22(id + 3), hash21(id + 90));
            float2 center = (id + r.xy) * cell;
            float low = 40 - 13 * keep * (noise1(center.x * 0.021 + 60) * 0.75 + noise1(center.x * 0.09) * 0.45);
            if (center.y < low) { continue; }
            // Every clump is a tuft of leaves or needles.
            float2 e = q - center;
            float angle = atan2(e.y, e.x), star = 0.75 + 0.25 * cos(angle * (5 + floor(r.z * 4)) + r.x * 9);
            float d = length(e) - cell * (0.45 + 0.35 * r.y) * star;
            float light = saturate(0.4 - 0.3 * e.y) * 0.5 + r.z * 0.5;
            firefliesCover(s, u.trees.rgb * (0.45 + 0.6 * r.z) + u.moon.rgb * 0.035 * light, float3(0.16, 0.28, 0.12) * (0.5 + light), saturate(0.5 - d * crisp));
        }
    }
}

static FirefliesSurface firefliesPaint(float2 pixel, constant FrameInfo &info, constant FirefliesForest &u) {
    float unit = info.size.y / 39, width = info.size.x / unit;
    float2 q = float2(pixel.x, info.size.y - pixel.y) / unit;
    bool isWater = q.y < u.pond;
    float depth = u.pond - q.y;
    if (isWater) { q.y = u.pond + depth * 1.8; }
    float y = q.y / 39, moonX = u.moon.w / unit;
    float2 d = q - float2(moonX, u.moonHeight * 39);
    float glow = exp(-length(d * float2(0.42, 1)) / 20);

    FirefliesSurface s;
    s.relief = 0;
    s.color = mix(u.low.rgb, u.top.rgb, smoothstep(0.15, 1.0, y + 0.1 * (noise1(q.x * 0.01) - 0.5)));
    float cloud = smoothstep(0.45, 0.8, fbm(float2(q.x * 0.012, q.y * 0.09 + 7), 5));
    s.color += u.moon.rgb * (glow * 0.34 + cloud * (0.02 + 0.16 * glow));
    if (u.moonSize > 0) {
        float disc = length(d) - u.moonSize, seas = smoothstep(0.35, 0.7, fbm(d * 2.2 / u.moonSize + 21.5, 5));
        s.color += u.moon.rgb * 0.25 * exp(-max(disc, 0.0) * 0.25);
        s.color = mix(s.color, u.moon.rgb * mix(1.0, 0.70, seas) * (0.94 + 0.05 * (d.y - d.x) / u.moonSize), saturate(0.5 - disc * unit));
    }
    float3 mist = mix(u.mist.rgb, u.moon.rgb, 0.30 * glow);
    if (u.density > 0) {
        float hill = 12.5 + 3.5 * noise1(q.x * 0.012 + 4);
        firefliesRow(s, q, u, hill - 2, 3.1, float2(5, 11), 11, 0.80, mist, unit * 0.7, moonX);
        firefliesCover(s, mix(u.trees.rgb, mist, 0.80), u.trees.rgb * 0.1, saturate((hill - q.y) * unit * 0.5 + 0.5));
        s.color = mix(s.color, mist, u.mist.w * 0.55 * smoothstep(22.0, 9.0, q.y) * (0.5 + 0.8 * fbm(q * float2(0.02, 0.08), 3)));
        firefliesRow(s, q, u, 7.5, 7.5, float2(11, 22), 23, 0.55, mist, unit * 0.85, moonX);
        s.color = mix(s.color, mist, u.mist.w * 0.45 * smoothstep(17.0, 6.0, q.y) * (0.4 + 0.9 * fbm(q * float2(0.03, 0.1) + 9, 3)));
        firefliesRow(s, q, u, 5.5, 23, float2(24, 40), 41, 0.24, mist, unit, moonX);
    }
    float floorY = (u.pond > 0 ? u.pond + 1.2 : 6.0) + 1.8 * noise1(q.x * 0.045 + 30) + 0.8 * fbm(float2(q.x * 0.7, 2), 3);
    float soil = fbm(q * float2(0.5, 1.4), 4);
    float3 moss = u.trees.rgb * (0.8 + 1.2 * soil) + mix(mist, u.moon.rgb, 0.4) * float3(0.8, 1.05, 0.8) * 0.26 * exp(-max(floorY - q.y, 0.0) * 0.8) * (0.4 + soil);
    firefliesCover(s, moss, float3(0.18, 0.30, 0.11) * (0.3 + 1.3 * soil), saturate((floorY - q.y) * unit * 0.6 + 0.5));
    if (u.density > 0) {
        firefliesTrunks(s, q, u, unit, moonX, width);
        firefliesCanopy(s, q, u, unit * 0.8, moonX);
    }
    if (isWater) {
        // Still water holds a darker copy of the forest.
        s.color = mix(s.color, u.low.rgb, 0.15 + 0.03 * depth) * 0.80;
        s.relief = 0;
    }
    return s;
}

// Painted once, so there is time for four samples per pixel.
fragment float4 firefliesScenery(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant FirefliesForest &u [[buffer(1)]]) {
    float3 color = 0;
    for (int k = 0; k < 4; k++) { color += firefliesPaint(pixelAt(in.position, info) + float2(k & 1, k >> 1) * 0.5 - 0.25, info, u).color; }
    return dithered(float4(color / 4, 1), pixelAt(in.position, info));
}

fragment float4 firefliesRelief(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant FirefliesForest &u [[buffer(1)]]) {
    float3 relief = 0;
    for (int k = 0; k < 4; k++) { relief += firefliesPaint(pixelAt(in.position, info) + float2(k & 1, k >> 1) * 0.5 - 0.25, info, u).relief; }
    return float4(relief / 4, 1);
}

// What moves in the air: ripples, stars, shafts of moonlight and drifting mist.
fragment float4 firefliesNight(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant FirefliesForest &u [[buffer(1)]],
                               texture2d<float> scenery [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, coord::pixel);
    float unit = info.size.y / 39;
    float2 at = pixelAt(in.position, info), q = float2(at.x, info.size.y - at.y) / unit;
    float y = q.y / 39;
    if (q.y < u.pond) {
        float wave = noise2(float2(q.x * 0.11 + info.time * 0.10, q.y * 1.8 - info.time * 0.3)) - 0.5;
        at.x += wave * (u.pond - q.y) * 0.8 * unit;
    }
    float3 color = scenery.sample(smooth, at).rgb;
    float2 d = q - float2(u.moon.w / unit, u.moonHeight * 39);
    float bright = dot(color, float3(0.3, 0.5, 0.2)), sky = dot(mix(u.low.rgb, u.top.rgb, smoothstep(0.15, 1.0, y)), float3(0.3, 0.5, 0.2));
    if (y > 0.5) {
        // Stars show only where the sky is open.
        float2 cell = floor(q * 0.55), offset = (hash22(cell + 5) - 0.5) * 0.7;
        float star = step(0.975, hash21(cell)) * smoothstep(0.30, 0.05, length(q * 0.55 - cell - 0.5 - offset));
        color += star * (0.40 + 0.35 * sin(info.time * (1.2 + 2 * offset.x) + cell.x)) * smoothstep(0.75, 0.95, bright / max(sky, 0.01)) * smoothstep(0.3, 0.1, bright);
    }
    if (u.shafts > 0) {
        float along = d.x + q.y * 0.55;
        float shaft = smoothstep(0.40, 0.9, noise1(along * 0.095 + info.time * 0.015 + 50)) * (0.6 + 0.4 * noise1(along * 0.35 - info.time * 0.03 + 90));
        color += u.moon.rgb * shaft * u.shafts * 0.20 * exp(-abs(d.x) / 150) * (0.25 + 0.75 * y);
    }
    if (u.mist.w > 0 && y < 0.7) {
        float drift = noise2(float2(q.x * 0.017 - info.time * 0.022, q.y * 0.075 + info.time * 0.008)) * 0.65 + noise2(float2(q.x * 0.05 - info.time * 0.045, q.y * 0.16)) * 0.35;
        float glow = exp(-length(d * float2(0.42, 1)) / 20);
        color = mix(color, mix(u.mist.rgb, u.moon.rgb, 0.3 * glow), u.mist.w * 0.55 * smoothstep(0.32, 0.8, drift) * smoothstep(0.68, 0.12, y));
    }
    return float4(color, 1);
}
