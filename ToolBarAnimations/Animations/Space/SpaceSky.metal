#include "SpaceCommon.h"

// MARK: Baked background

// Must match SpaceScene.Backdrop.
struct SpaceBackdrop {
    float4 gasA, gasB, gasC, sky;
    float nebula, dust, stars, galaxies;
    float seed;
};

// Distant galaxies: tilted discs with a warm core and loose blue arms.
static float3 spaceSkyGalaxies(float2 p, float2 cell, float amount, float biggest) {
    float2 id = floor(p / cell), r = hash22(id + 5 + biggest);
    if (hash21(id + 77 + biggest) > amount) { return 0; }
    float2 d = p - (id + 0.3 + 0.4 * r) * cell;
    float turn = r.x * 6.28, size = biggest * (0.25 + 0.75 * pow(r.y, 2.0));
    d = float2(d.x * cos(turn) - d.y * sin(turn), d.x * sin(turn) + d.y * cos(turn)) / size;
    d.y /= 0.25 + 0.7 * hash21(id + 31);
    float away = length(d);
    if (away > 2.2) { return 0; }
    float arms = 0.5 + 0.5 * sin(2 * atan2(d.y, d.x) + 6 * log(away + 0.15) * (r.x > 0.5 ? 1 : -1));
    float speckle = 0.7 + 0.6 * noise2(d * 5 + id);
    float3 cool = mix(float3(0.5, 0.65, 1), float3(1, 0.7, 0.5), hash21(id + 13));
    return (float3(1, 0.86, 0.66) * exp(-away * away * 14) + cool * arms * speckle * exp(-away * 2.3) * 0.75) * (0.35 + 0.65 * r.y);
}

static float3 spaceSkyDust(float2 p, float cell, float chance, float size) {
    float2 id = floor(p / cell), r = hash22(id + 1.7);
    if (hash21(id + 23) > chance) { return 0; }
    float2 d = p - (id + 0.2 + 0.6 * r) * cell;
    float power = hash21(id + 57);
    return mix(float3(1, 0.8, 0.62), float3(0.7, 0.83, 1), r.x) * exp(-dot(d, d) / (size * size)) * (0.15 + 0.85 * power * power);
}

// Clouds of gas in real depth: light builds up along the line of sight and dust in front hides it.
// The picture is wrapped around a cylinder, so it can scroll forever without a seam.
fragment float4 spaceBackdrop(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                              constant SpaceBackdrop &u [[buffer(1)]]) {
    float2 p = pixelAt(in.position, info) / info.scale;
    float around = p.x / (info.size.x / info.scale) * 2 * M_PI_F;
    float radius = info.size.x / info.scale / (2 * M_PI_F) / 34;
    float2 out = float2(cos(around), sin(around));
    float3 light = 0;
    float clear = 1;
    if (u.nebula > 0) {
        for (int i = 0; i < 18; i++) {
            float deep = i / 18.0;
            float3 q = float3(out * (radius + deep * 1.7), p.y / 34 + u.seed);
            float broad = spaceNoise(q * 0.42 + 3.1);
            float3 bend = float3(spaceNoise(q * 1.1 + 9), spaceNoise(q * 1.1 + 31), spaceNoise(q * 1.1 + 57)) - 0.5;
            float gas = spaceLayers(q * 1.25 + bend * 1.9, 5);
            float density = smoothstep(0.47, 0.8, gas + (broad - 0.5) * 0.75);
            // Thin bright sheets where two flows meet.
            float sheet = pow(saturate(1 - abs(spaceLayers(q * 2.1 + bend * 2.6 + 40, 4) - 0.47) * 6.5), 3.0) * density;
            float dark = smoothstep(0.5, 0.66, spaceLayers(q * 1.9 + bend * 2.3 + 70, 5) + (broad - 0.5) * 0.35) * u.dust;
            float hot = smoothstep(0.68, 1.0, broad + 0.35 * density);
            float3 tone = mix(u.gasA.rgb, u.gasB.rgb, smoothstep(0.3, 0.7, spaceNoise(q * 0.7 + 21)));
            tone = mix(tone, u.gasC.rgb, saturate(hot * hot * 0.75 + sheet * 0.4));
            light += clear * tone * (density * density * (0.32 + 0.9 * hot) + sheet * 0.95) * 0.105 * u.nebula;
            clear *= exp(-(dark * (0.25 + density) * 0.62 + density * 0.05));
        }
    }
    float glow = max(light.r, max(light.g, light.b));
    light = light / (1 + 0.8 * glow);
    float3 color = u.sky.rgb * (0.7 + 0.6 * noise1(around * 3 + u.seed)) + light;
    float behind = mix(1.0, clear, 0.85);
    // Stars gather where the gas is.
    float crowd = 0.3 + 0.5 * smoothstep(0.02, 0.4, glow);
    color += spaceSkyDust(p, 3.1, crowd * u.stars, 0.34) * 0.55 * behind;
    color += spaceSkyDust(p + 71, 8.7, 0.62 * u.stars, 0.46) * 0.9 * behind;
    color += spaceSkyGalaxies(p, float2(17, 13), u.galaxies, 2.4) * behind * 0.9;
    color += spaceSkyGalaxies(p, float2(74, max(39.0, info.size.y / info.scale)), u.galaxies, 11) * behind * 1.7;
    color = min(color, 1.0) + (hash21(pixelAt(in.position, info)) - 0.5) / 200;
    return float4(color, 1);
}

// MARK: Black hole

// Swirling gas at `r` (in event-horizon radii) and angle `a`. Two copies fade in turn, so the
// fast inner part never winds up into thin lines.
static float spaceHoleGas(float r, float a, float time) {
    float sum = 0;
    for (int i = 0; i < 2; i++) {
        float phase = fract(time / 14 + i * 0.5), weight = 1 - abs(phase * 2 - 1);
        float turn = a + (phase - 0.5) * 14 * 2.6 / pow(r, 1.5);
        float2 q = float2(cos(turn), sin(turn));
        float n = spaceLayers(float3(q * (0.9 + r * 0.16), r * 1.5 + i * 9), 4);
        float lanes = noise1(r * 3.1 + 2 * n + i * 5);
        sum += weight * saturate(n * 1.1 + lanes * 0.75 - 0.35);
    }
    return sum;
}

// Follows one ray of light past the hole. Returns the light of the disc on its way; `leaving`
// is where the ray ends up pointing and `clear` how much of the background gets through.
static float3 spaceHoleLight(float2 q, constant SpaceUniforms &u, thread float2 &leaving, thread float &clear) {
    float3 at = float3(q, -22), way = float3(0, 0, 1), sum = 0;
    // The disc is seen almost from its edge, leaning a little.
    const float3 up = normalize(float3(0.10, -1, -0.17));
    const float3 east = normalize(cross(up, float3(0, 0, 1))), north = cross(east, up);
    float spin = dot(cross(at, way), cross(at, way));
    clear = 1;
    for (int i = 0; i < 64; i++) {
        float r = length(at);
        if (r < 1.0) { clear = 0; break; }
        if (at.z > 22) { break; }
        float step = clamp(r * 0.18, 0.05, 2.5);
        float3 next = at + way * step;
        way = normalize(way - 1.5 * spin * at / pow(r, 5.0) * step);
        float before = dot(at, up), after = dot(next, up);
        if (before * after < 0) {
            float3 hit = mix(at, next, before / (before - after));
            float d = length(hit);
            if (d > 2.7 && d < 17) {
                float angle = atan2(dot(hit, north), dot(hit, east));
                float3 orbit = normalize(cross(up, hit));
                // Gas coming toward us is brighter and bluer than gas going away.
                float toward = 1 / (1 + 0.62 / sqrt(d - 1) * dot(orbit, way) * 1.1);
                float heat = pow(2.7 / d, 1.15) * toward;
                float gas = spaceHoleGas(d, angle, u.time) * smoothstep(2.7, 3.3, d) * smoothstep(17.0, 7.0, d);
                float3 tone = mix(u.gasA.rgb * 0.8, u.gasC.rgb, smoothstep(0.12, 0.62, heat));
                tone = mix(tone, float3(1, 0.97, 0.92), smoothstep(0.65, 1.5, heat));
                sum += clear * tone * gas * toward * toward * (0.55 + 2.0 * heat) * u.hole.w;
                clear *= 1 - 0.75 * saturate(gas * 1.2);
            }
        }
        at = next;
    }
    leaving = way.xy / max(way.z, 0.15);
    return sum;
}

fragment float4 spaceSky(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                         constant SpaceUniforms &u [[buffer(1)]], texture2d<float> backdrop [[texture(0)]]) {
    float2 p = pixelAt(in.position, info);
    if (spaceHidden(p.x, info)) { return 0; }
    constexpr sampler wrap(filter::linear, s_address::repeat, t_address::mirrored_repeat);
    float2 scroll = float2(u.drift * 0.22 * info.scale, 0) + u.shift * 0.25;
    float3 color;
    if (u.warp > 0) {
        // The nebula rushes past: distance from the vanishing point becomes depth.
        float2 d = (p - info.size * 0.5) / info.scale;
        float away = length(d * float2(1, 3)) + 6;
        float2 q = float2(log(away) * 210 - u.warpTime * 26, 19 + 17 * sin(atan2(d.y * 5, abs(d.x)) * 2));
        color = 0;
        for (int i = 0; i < 4; i++) { color += backdrop.sample(wrap, (q + float2(i * 9, i * 0.6)) * info.scale / info.size).rgb * 0.25; }
        color = color * color * 1.1 * smoothstep(4.0, 160.0, away) + u.gasC.rgb * (0.3 * exp(-away / 60) + 0.06 * exp(-away / 260));
    } else {
        float3 light = 0;
        float clear = 1;
        float2 offset = 0;
        if (u.hole.z > 0) {
            float2 q = (p - u.hole.xy) / (u.hole.z / 2.6);
            if (abs(q.x) < 20) {
                // Two rays per pixel where edges are sharp.
                light = spaceHoleLight(q, u, offset, clear);
                if (abs(q.x) < 5) {
                    float2 ignored;
                    float other;
                    light = (min(light, 1.4) + min(spaceHoleLight(q + float2(0.5, 0.5) * 2.6 / u.hole.z, u, ignored, other), 1.4)) / 2;
                    clear = (clear + other) / 2;
                }
                offset *= 30 * info.scale * smoothstep(20.0, 9.0, abs(q.x));
            }
            // Glare of the disc, stretched sideways like in a lens.
            light += u.gasC.rgb * (0.16 * exp(-length(q * float2(0.12, 0.5))) + 0.10 * exp(-abs(q.y) * 0.7 - abs(q.x) * 0.035)) * u.hole.w;
        }
        color = backdrop.sample(wrap, (p + scroll + offset) / info.size).rgb * clear + light;
    }
    color = color / (1 + 0.18 * max(color.r, max(color.g, color.b)));
    color = mix(color, float3(0.86, 0.87, 0.93) + 0.35 * color, u.daylight);
    return dithered(float4(min(color, 1.0), 1), p);
}
