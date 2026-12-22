#include "AuroraCommon.h"

// One star per cell at most, away from the cell's edge so it is never cut.
static float3 auroraStars(float2 p, float cell, float chance, float size, float twinkle) {
    float2 id = floor(p / cell), r = hash22(id + 11);
    float kind = hash21(id + 3.7);
    if (kind > chance) { return 0; }
    float2 d = p - (id + 0.15 + 0.7 * r) * cell;
    float power = hash21(id + 91);
    float radius = size * (0.55 + 0.7 * power * power);
    float shimmer = 0.72 + 0.28 * sin(twinkle * (1.2 + 3 * r.x) + r.y * 40) * sin(twinkle * (0.7 + r.y) + r.x * 30);
    float3 tint = mix(float3(1, 0.84, 0.7), float3(0.72, 0.84, 1), smoothstep(0.1, 0.7, r.x));
    return tint * exp(-dot(d, d) / (radius * radius)) * (0.25 + 0.75 * power * power) * shimmer;
}

fragment float4 auroraSky(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                          constant AuroraUniforms &u [[buffer(1)]]) {
    float2 p = pixelAt(in.position, info);
    if (auroraHidden(p.x, info)) { return 0; }
    float unit = info.scale, line = u.horizon;
    bool mirrored = u.water > 0 && p.y > line;
    if (!mirrored && p.y > line + 2) { return u.skyLow; }
    float2 q = p;
    if (mirrored) { q.y = max(0.0, line - (p.y - line) * 2.2); }
    float up = saturate(1 - q.y / line);
    float4 color = mix(u.skyLow, u.skyTop, smoothstep(0.0, 0.85, up + 0.08 * noise1(p.x / (180 * unit))));

    // Air lit from inside by the curtains, strongest just above the hills.
    float energy = auroraEnergy(p.x, info, u);
    float veil = exp(-pow((up - 0.42) / 0.42, 2.0));
    float4 air = mix(u.mid, u.high, smoothstep(0.45, 1.0, up));
    float3 light = air.rgb * veil * energy * u.brightness * 0.2;

    if (!mirrored) {
        // The Milky Way: a faint uneven band leaning across the picture.
        float along = (p.x - p.y * 2.5) / unit;
        float milky = pow(noise1(along / 260 + 5.3), 3.0) * (0.5 + 0.5 * noise2(float2(along / 14, p.y / (9 * unit))));
        light += float3(0.55, 0.62, 0.85) * milky * 0.16 * u.stars * (1 - u.daylight);
        float show = u.stars * smoothstep(0.02, 0.35, up) * (1 - 0.8 * u.daylight);
        if (show > 0) {
            float chance = 0.35 + 0.5 * milky;
            light += show * 1.3 * auroraStars(p, 6.5 * unit, chance * u.stars, 0.42 * unit, u.twinkle);
            light += show * 1.7 * auroraStars(p + 333, 29 * unit, 0.62 * u.stars, 0.8 * unit, u.twinkle);
        }
        if (u.meteorLight > 0) {
            float2 tail = u.meteor.zw, d = p - u.meteor.xy;
            float t = saturate(dot(d, tail) / dot(tail, tail));
            float gap = length(d - tail * t), width = mix(0.75, 0.25, t) * unit;
            float streak = exp(-gap * gap / (width * width)) * pow(1 - t, 1.6);
            float head = exp(-dot(d, d) / (2.4 * unit * unit)) + 0.12 * exp(-length(d) / (4 * unit));
            light += float3(0.9, 0.97, 1) * (streak + head) * u.meteorLight;
        }
    } else {
        light *= 0.6;
        color.rgb *= 0.75;
    }
    color.rgb = min(color.rgb + light, 1.0);
    return dithered(color, p);
}

// MARK: Curtains

struct AuroraCurtain {
    // Resting height of the lower edge and its share of the bar.
    float base, height;
    float seed, light;
    // Size of the folds and how fast they travel.
    float fold, speed;
    float hue, padding;
};

struct AuroraCurtainOut {
    float4 position [[position]];
    float along;
    float up;
    float density;
    float energy;
    float group;
    float hue [[flat]];
    float seed [[flat]];
    float light [[flat]];
    float mirror [[flat]];
};

// A sheet of light seen from the ground. Where it runs toward us its rays crowd together and
// shine brightest. The swing stays just short of doubling back, which would leave hard edges.
static float auroraSheet(float s, AuroraCurtain c, constant AuroraUniforms &u) {
    float t = u.flow * c.speed;
    float wide = noise1(s / (95 * c.fold) + t + c.seed) * 2 - 1;
    float small = noise1(s / (31 * c.fold) - t * 1.7 + c.seed * 3) * 2 - 1;
    return s + (wide * 23.5 + small * 2.3) * c.fold * u.folds;
}

vertex AuroraCurtainOut auroraCurtainVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                      constant FrameInfo &info [[buffer(0)]], constant AuroraUniforms &u [[buffer(1)]],
                                      const device AuroraCurtain *curtains [[buffer(2)]]) {
    bool mirrored = u.water > 0;
    AuroraCurtain c = curtains[instance];
    float width = info.size.x / info.scale, margin = 110;
    float s = -margin + (width + 2 * margin) * float(id >> 1) / 1199.0;
    float step = (width + 2 * margin) / 1199.0;
    float x = auroraSheet(s, c, u), next = auroraSheet(s + step, c, u);

    float t = u.flow * c.speed;
    // A quarter wave apart from the sideways swing, so folds loop toward and away from us.
    float nearer = noise1(s / (95 * c.fold) + t + c.seed + 0.45) * 2 - 1;
    float near = exp(-pow((x * info.scale - info.pointer.x) / (45 * info.scale), 2.0)) * u.bend;
    float sky = u.horizon / info.scale;
    float base = sky * (c.base + nearer * 0.24 * u.folds) + near * 2.5;
    float tall = sky * c.height * u.height * (0.75 + 0.5 * noise1(s / 40 + c.seed * 7 + t * 2)) * (1 + 0.18 * nearer);
    float side = id & 1;
    float2 place = float2(x + side * (x / width - 0.5) * 5, base - side * tall);
    if (mirrored) { place.y = sky + (sky - place.y) * 0.46; }

    AuroraCurtainOut out;
    out.position = toClip(place * info.scale, info);
    out.along = s;
    out.up = side;
    out.density = min(1 / max(abs(next - x) / step, 0.001), 5.0);
    out.energy = auroraEnergy(x * info.scale, info, u) * smoothstep(0.12, 0.62, noise1(s / 130 + c.seed * 11 - t * 0.6)) * (1 + near);
    out.group = noise1(s / 13 + c.seed * 57 + u.rays * 0.35);
    out.hue = c.hue;
    out.seed = c.seed;
    out.light = c.light;
    out.mirror = mirrored;
    return out;
}

fragment float4 auroraCurtainFragment(AuroraCurtainOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                                      constant AuroraUniforms &u [[buffer(1)]]) {
    float s = in.along, up = in.up, fade = 1;
    if (in.energy < 0.025 || auroraHidden(in.position.x, info)) { return 0; }
    if (in.mirror > 0) {
        float depth = (pixelAt(in.position, info).y - u.horizon) / info.scale;
        if (depth < 0) { return 0; }
        float wobble = noise2(float2(in.position.x / (13 * info.scale), depth * 1.3 - u.rays * 0.7)) - 0.5;
        s += wobble * (1.5 + depth);
        up = saturate(up + wobble * 0.12);
        fade = 0.75 * exp(-depth * 0.05) * (0.7 + 0.6 * wobble);
    }
    // Rays: fine vertical strands that light up in groups and drift along the sheet.
    float seed = in.seed * 57, t = u.rays;
    float group = in.group;
    float strand = noise1(s / 3.1 + seed - t * 0.5), fine = noise1(s / 1.15 + seed + t * 0.8);
    float ray = saturate(0.2 + 0.75 * strand * (0.45 + 0.55 * fine) + 0.4 * group);
    ray = mix(0.75, ray * ray * 1.8, u.rayStrength);
    float reach = mix(0.75, 0.3 + 0.8 * group * (0.5 + 0.5 * strand), u.rayStrength);

    float h = up / reach;
    float glow = exp(-h * 0.82);
    float edge = smoothstep(0.0, 0.05 + 0.05 * fine, up);
    float body = edge * glow * (glow * glow + 0.16) * smoothstep(1.0, 0.6, up);
    float4 tone = mix(u.low, u.mid, smoothstep(0.02, 0.3, h));
    tone = mix(tone, u.high, smoothstep(0.35, 1.25, h + in.hue * 0.5 + 0.35 * (group - 0.5)));
    float hem = saturate(1 - abs(up - 0.05) / 0.09);
    hem *= hem * smoothstep(0.35, 1.9, in.energy * ray);

    float density = 0.35 + 0.65 * sqrt(in.density);
    float power = in.energy * in.light * density * u.brightness * fade;
    float3 light = tone.rgb * body * ray * power + u.fringe.rgb * hem * power * 0.7;
    // Bright spots lean to white slightly instead of clipping to a flat color.
    light = light / (1 + 0.45 * max(light.r, max(light.g, light.b)));
    return float4(light, u.daylight * saturate(max(light.r, max(light.g, light.b))) * 0.85);
}
