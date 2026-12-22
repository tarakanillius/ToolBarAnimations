#include "../../Rendering/Common.h"

// Must match OceanScene.Uniforms.
struct OceanUniforms {
    float4 skyTop, skyLow, light, deep, shallow, foam;
    float4 beam;      // lamp x, y, turn in radians, strength
    float4 flash;     // lightning x and strength
    float2 lamp;      // sun or moon, in pixels
    float clock;
    float height, length, chop;
    float foamAmount, glitter, glow;
    float clouds, stars, aurora, haze;
    float isMoon;
    float cell;
    int count;
};

// MARK: Waves

// Height above the resting line, and the slope along x. Must match OceanWaves in OceanScene.swift.
static float2 oceanWave(float x, int layer, float h, constant OceanUniforms &u) {
    float wavelength = h * (1.4 + 0.95 * layer) * u.length, amount = h * (0.026 + 0.03 * layer) * u.height;
    float sharp = 0.5 + 1.5 * u.chop, height = 0, slope = 0, share = 0.62;
    for (int i = 0; i < 3; i++) {
        float k = 6.2832 / wavelength, angle = k * x - sqrt(0.58 * h * k) * u.clock + layer * 2.1 + i * 1.7;
        float swell = exp(sharp * (sin(angle) - 1));
        height += share * (2 * swell - 0.7);
        slope += share * 2 * swell * sharp * cos(angle) * k;
        wavelength *= 0.53;
        share *= 0.5;
    }
    // Sets of higher and lower waves, so the pattern never repeats.
    float set = 0.5 + noise1(x / (h * 3.7) - u.clock * 0.06 + layer * 17);
    return float2(height, slope) * amount * set;
}

static float oceanRest(int layer, float h) { return h * (0.575 + 0.125 * layer); }

// The surface the pointer stirs.
static float oceanRipple(float x, constant OceanUniforms &u, const device float *ripples) {
    float at = clamp(x / u.cell, 0.0, float(u.count) - 1.01);
    int i = int(at);
    return mix(ripples[i], ripples[i + 1], smoothstep(0.0, 1.0, at - i));
}

// Short flashes of light on the water: dashes in rows, each with its own rhythm.
static float oceanGlints(float2 p, float width, float rowHeight, constant OceanUniforms &u) {
    float row = floor(p.y / rowHeight), across = p.x / width + hash11(row + 3) * 19, cell = floor(across), f = across - cell;
    float2 r = hash22(float2(cell, row));
    float twinkle = smoothstep(0.35, 1.0, sin(u.clock * (0.9 + 1.6 * r.x) + r.y * 80));
    float ends = 1 - abs(2 * f - 1), middle = 1 - abs(2 * fract(p.y / rowHeight) - 1);
    return twinkle * smoothstep(0.1 + 0.5 * r.y, 0.75 + 0.2 * r.y, ends) * (0.45 + 0.55 * middle);
}

// Noise on a tilted grid, so it never shows rows and columns.
static float oceanGrain(float2 p) {
    return noise2(float2(0.86 * p.x + 0.5 * p.y, 0.86 * p.y - 0.5 * p.x));
}

// One rolling wave in front of the sea, seen from the side.
static float4 oceanLayer(float2 p, int layer, float h, constant OceanUniforms &u, const device float *ripples) {
    // Nothing to work out where even the highest wave does not reach.
    if (p.y < oceanRest(layer, h) - h * (0.026 + 0.03 * layer) * u.height * 2.15 - h * 0.25) { return 0; }
    float2 wave = oceanWave(p.x, layer, h, u);
    float stir = oceanRipple(p.x + layer * 3, u, ripples) * (0.4 + 0.3 * layer);
    float surface = oceanRest(layer, h) - wave.x - stir, depth = p.y - surface;
    if (depth < -1) { return 0; }

    float near = layer / 3.0, tall = h * (0.026 + 0.03 * layer) * max(u.height, 0.05);
    float crest = saturate(wave.x / tall * 0.62 + 0.18), d = max(depth, 0.0) / h;
    // Light shines through the thin top of a wave, most of all in front of the sun.
    float toLamp = exp(-abs(p.x - u.lamp.x) / (h * 7));
    float thin = exp(-d * (17 - 7 * near)) * crest;
    float3 color = mix(u.deep.rgb * (1.05 - 0.35 * near), u.shallow.rgb, saturate(thin * (0.62 + 0.5 * toLamp) + 0.1 * (1 - near)));
    color += u.light.rgb * u.shallow.rgb * thin * toLamp * 0.4;

    // Small ripples on the face mirror the sky.
    float2 face = float2(p.x / h * 4.6 - u.clock * 0.14, d * (26 - 10 * near) - wave.x / h * 5 + layer * 9);
    float small = oceanGrain(face), fine = oceanGrain(face * float2(2.6, 2.4) + float2(-u.clock * 0.35, 5));
    float tone = 0.55 * small + 0.45 * fine;
    float mirror = smoothstep(0.42, 0.9, tone - wave.y * 0.5 + 0.12 * near);
    color += mix(u.skyLow.rgb, u.skyTop.rgb, 0.4) * mirror * (0.42 - 0.12 * near);
    color *= 0.68 + 0.6 * tone;

    // Broken light of the sun or moon on the ripples.
    float offset = (p.x - u.lamp.x) / (h * (1.0 + 1.5 * near));
    float path = exp(-offset * offset) * u.glitter;
    if (path > 0.01) {
        float glint = oceanGlints(float2(p.x, depth + 60), h * (0.07 + 0.05 * near), 2 + near, u);
        color += u.light.rgb * path * (glint * smoothstep(0.35, 0.62, tone + 0.15 * crest) * 1.1 + 0.16 * tone);
    }

    // Whitecaps: lace that shows where a crest passes, and thin streaks left on its back.
    if (u.foamAmount > 0 && d < 0.2) {
        float2 lace = float2(p.x / h * 9 - u.clock * 0.1, d * 30 + layer * 5);
        float web = oceanGrain(lace + 1.7 * small), holes = 1 - abs(oceanGrain(lace * 2.3 + 9) * 2 - 1);
        float reach = 0.9 - 0.75 * u.foamAmount;
        float cap = smoothstep(reach, reach + 0.45, crest * 0.8 + 0.45 * web - d * (7 - 2 * near));
        float streak = smoothstep(0.5, 0.95, web * 0.6 + holes * 0.5) * (exp(-d * 8) - 0.2) * 0.87 * u.foamAmount;
        float white = saturate(cap * (1 - smoothstep(0.25, 0.95, holes * 0.8 + d * 3)) + streak + saturate(abs(stir) * 0.12) * exp(-d * 30) * web);
        float3 foam = u.foam.rgb * (0.75 + 0.25 * toLamp) * (0.75 + 0.25 * near) * (1 - d * 1.5);
        color = mix(color, foam, white * 0.9);
        color += u.shallow.rgb * u.glow * (white * 0.7 + 0.3 * cap);
    }
    // Plankton lights up wherever the water moves.
    if (u.glow > 0) {
        float2 grain = floor(float2(p.x - u.clock * 2, p.y - wave.x * 0.3) / 2.0);
        float speck = step(0.985, hash21(grain)) * pow(0.5 + 0.5 * sin(u.clock * 1.5 + hash21(grain + 3) * 40), 5.0);
        color += u.shallow.rgb * u.glow * (exp(-d * 16) * crest * 0.75 + speck * (0.25 + crest) + saturate(abs(stir) * 0.3) * exp(-d * 9));
    }
    // A bright line where the surface turns away from us; far waves sink into the haze.
    color += mix(u.skyLow.rgb, u.light.rgb, 0.4 * toLamp) * exp(-max(depth, 0.0) * 0.9) * 0.3;
    color = mix(color, u.skyLow.rgb, (1 - near) * (0.12 + 0.35 * u.haze));
    color += u.skyLow.rgb * u.flash.y * 0.25 * mirror;
    return float4(min(color, 1.0), 1) * cover(-depth);
}

// MARK: Sky

// Long banks that fray into wisps.
static float oceanClouds(float2 q, constant OceanUniforms &u, int octaves) {
    q = float2(q.x * 0.62 - u.clock * 0.006 + 0.3 * q.y, q.y * 2.1 + 3);
    float sum = 0, amount = 0.5;
    for (int i = 0; i < octaves; i++) {
        sum += amount * oceanGrain(q);
        q = q * float2(2.15, 1.95) + 7.7 + 0.35 * sum;
        amount *= 0.5;
    }
    return sum + amount;
}

static float3 oceanSky(float2 p, float h, constant OceanUniforms &u) {
    float2 q = p / h;
    float up = saturate(1 - q.y / 0.46), toLamp = abs(p.x - u.lamp.x) / h;
    float3 color = mix(u.skyLow.rgb, u.skyTop.rgb, pow(up, 0.7));
    // Warm light spreads along the horizon around the sun.
    color += u.light.rgb * (0.3 * exp(-toLamp * 0.45) * (1 - up * 0.75) + 0.1 * exp(-toLamp * 0.13) * (1 - up)) * (1 - 0.65 * u.isMoon);

    if (u.stars > 0) {
        float2 grid = floor(p / 5), at = fract(p / 5) * 5 - (1 + 3 * hash22(grid + 5));
        float star = hash21(grid);
        star = star > 1 - 0.09 * u.stars ? hash21(grid + 11) : 0;
        float twinkle = 0.65 + 0.35 * sin(u.clock * (1 + star) + star * 90);
        color += star * star * twinkle * saturate(1.15 - length(at) / (0.6 + 0.6 * star)) * smoothstep(0.0, 0.35, up) * 0.9;
    }
    if (u.aurora > 0) {
        // Curtains: a folded lower edge with rays that fade upwards.
        for (int i = 0; i < 2; i++) {
            float strength = noise1(q.x * 0.22 - u.clock * 0.013 + i * 13);
            if (strength < 0.25) { continue; }
            float fold = noise1(q.x * 0.5 + i * 31 + u.clock * 0.02) + 0.35 * noise1(q.x * 1.7 - u.clock * 0.05 + i * 7);
            float edge = 0.14 + 0.24 * fold, above = edge - q.y;
            if (above < -0.05) { continue; }
            float rays = 0.45 + 0.55 * noise1(q.x * 9 + 6 * fold - u.clock * 0.12);
            float body = smoothstep(-0.05, 0.02, above) * exp(-max(above, 0.0) * 6.5) * rays * smoothstep(0.25, 0.8, strength);
            color += mix(float3(0.15, 0.95, 0.55), float3(0.5, 0.25, 0.9), saturate(above * 3.6)) * body * u.aurora * 0.75;
        }
    }
    float2 toward = (p - u.lamp) / h;
    float away = length(toward), radius = 0.115;
    // Heavy clouds hide the disc.
    float veil = smoothstep(0.65, 0.88, u.clouds), disc = saturate((radius - away) * h + 0.5) * (1 - veil);
    if (u.isMoon > 0) {
        float seas = noise2(toward * 24 + 4) * 0.6 + noise2(toward * 50) * 0.4;
        color = mix(color, u.light.rgb * (0.72 + 0.34 * (1 - smoothstep(0.3, 0.7, seas))), disc);
        color += u.light.rgb * (0.3 * exp(-max(away - radius, 0.0) * 9) + 0.1 * exp(-away * 1.8)) * (1 - disc);
    } else {
        color += u.light.rgb * (disc * 0.85 + 0.42 * exp(-max(away - radius, 0.0) * 7) + 0.16 * exp(-away * 1.7));
    }

    if (u.clouds > 0) {
        float cloud = oceanClouds(q, u, 4), low = 0.64 - 0.48 * u.clouds;
        float density = smoothstep(low, low + 0.2, cloud);
        // Thin out in front of the sun, so it always shines through.
        density *= 1 - (0.7 - 0.65 * veil) * exp(-away * away * 5);
        if (density > 0.01) {
            float2 lean = float2(clamp((u.lamp.x - p.x) / (h * 4), -1.0, 1.0) * 0.07, (u.lamp.y / h - q.y) * 0.15 - 0.035);
            float lit = saturate(0.62 + (cloud - oceanClouds(q + lean, u, 2)) * 3.6 - 0.8 * (cloud - low));
            float3 dark = mix(u.skyLow.rgb, u.skyTop.rgb, 0.6) * (0.85 - 0.25 * u.clouds);
            float3 bright = mix(u.skyLow.rgb, u.light.rgb, 0.45 + 0.35 * exp(-toLamp * 0.16)) * (0.95 - 0.35 * u.isMoon);
            float3 shade = mix(dark, bright, lit * lit * (3 - 2 * lit));
            // Thin edges glow around the sun.
            shade += u.light.rgb * (1 - density) * exp(-toLamp * 0.6) * 0.5;
            shade += float3(0.75, 0.8, 1) * u.flash.y * exp(-abs(p.x - u.flash.x) / (h * 2.6)) * (0.3 + lit);
            color = mix(color, shade, density * 0.92);
        }
    }
    color += float3(0.6, 0.68, 0.95) * u.flash.y * 0.3 * exp(-abs(p.x - u.flash.x) / (h * 5));
    return mix(color, u.skyLow.rgb, u.haze * 0.8 * (1 - up));
}

// The turning light of the lighthouse, seen through sea air.
static float oceanBeam(float2 p, float h, constant OceanUniforms &u) {
    float2 d = p - u.beam.xy;
    float across = cos(u.beam.z), reach = h * 9 * abs(across) + 1, along = d.x * sign(across);
    float width = h * 0.022 + abs(d.x) * 0.045;
    float line = along > 0 ? exp(-d.y * d.y / (width * width)) * saturate(1 - along / reach) * saturate(1 - along / reach) : 0;
    float facing = pow(saturate(sin(u.beam.z)), 24.0);
    float lamp = exp(-length(d) / (h * 0.05)) * (0.7 + facing) + facing * 0.6 * exp(-length(d) / (h * 0.3));
    return (line * 0.62 * (0.3 + 0.7 * abs(across)) + lamp) * u.beam.w;
}

// Sky, and the open sea up to the horizon.
fragment float4 oceanBack(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                          constant OceanUniforms &u [[buffer(1)]], const device float *ripples [[buffer(2)]]) {
    float2 p = pixelAt(in.position, info);
    if (p.x > info.notch.x + 24 && p.x < info.notch.y - 24) { return 0; }
    float h = info.size.y, horizon = h * 0.46;
    if (p.y > oceanRest(1, h) + h * 0.14 * u.height + 6) { return float4(u.deep.rgb, 1); }
    float3 color;
    if (p.y < horizon) {
        color = oceanSky(p, h, u);
    } else {
        // Rows get closer together towards the horizon.
        float down = (p.y - horizon) / h, far = 1 / (down + 0.022);
        float2 q = float2(p.x / h * (1.6 + 0.09 * far), far * 1.5 + u.clock * 0.22);
        float swell = oceanGrain(q * float2(0.9, 0.55)), small = oceanGrain(q * float2(3.1, 1.5) + float2(u.clock * 0.2, 0));
        float slope = 0.55 * swell + 0.45 * small, mirror = exp(-down * 7);
        float3 sky = mix(u.skyLow.rgb, u.skyTop.rgb, 0.25 + 0.5 * slope);
        color = mix(u.deep.rgb * (0.75 + 0.5 * slope), sky, saturate(mirror * 0.62 + (slope - 0.5) * 0.5));
        color = mix(color, u.shallow.rgb, 0.16 * smoothstep(0.55, 0.85, slope) * (1 - mirror));
        // The glitter path starts narrow and widens towards us.
        float spread = h * (0.16 + 3.4 * down), offset = (p.x - u.lamp.x) / spread;
        float path = exp(-offset * offset) * u.glitter;
        if (path > 0.01) {
            float glint = oceanGlints(p, h * (0.035 + 0.3 * down), 1.5, u);
            color += u.light.rgb * path * (0.25 + 0.2 * slope + glint * 1.1 * (0.4 + small)) * 0.9;
        }
        color += float3(0.6, 0.68, 0.95) * u.flash.y * 0.3 * mirror * exp(-abs(p.x - u.flash.x) / (h * 3));
        color = mix(color, u.skyLow.rgb, (0.35 + 0.6 * u.haze) * exp(-down * 34));
        float4 wave = oceanLayer(p, 0, h, u, ripples);
        color = over(wave, float4(color, 1)).rgb;
    }
    if (u.beam.w > 0) {
        float beam = oceanBeam(p, h, u);
        color += float3(1, 0.9, 0.66) * beam * (p.y < horizon ? 1.0 : 0.6);
    }
    return dithered(float4(min(color, 1.0), 1), p);
}

// The waves in front of the boat.
fragment float4 oceanFront(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                           constant OceanUniforms &u [[buffer(1)]], const device float *ripples [[buffer(2)]]) {
    float2 p = pixelAt(in.position, info);
    float h = info.size.y;
    if (p.y < oceanRest(1, h) - h * 0.2 * u.height - 14) { return 0; }
    if (p.x > info.notch.x + 24 && p.x < info.notch.y - 24) { return 0; }
    float4 color = 0;
    for (int layer = 3; layer > 0 && color.a < 0.999; layer--) {
        color = over(color, oceanLayer(p, layer, h, u, ripples));
    }
    return dithered(color, p);
}
