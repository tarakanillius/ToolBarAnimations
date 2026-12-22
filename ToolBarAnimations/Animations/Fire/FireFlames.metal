#include "FireCommon.h"

// MARK: Noise picture

static float fireTileNoise(float2 p, float period, float seed) {
    float2 i = floor(p), f = p - i;
    f = f * f * (3 - 2 * f);
    float2 a = fmod(i, period), b = fmod(i + 1, period);
    float2 s = float2(seed, seed * 1.7);
    return mix(mix(hash21(a + s), hash21(float2(b.x, a.y) + s), f.x), mix(hash21(float2(a.x, b.y) + s), hash21(b + s), f.x), f.y);
}

static float fireTileLayers(float2 p, float seed, int layers, bool ridged) {
    float sum = 0, amount = 0.5, period = 8;
    for (int i = 0; i < layers; i++) {
        float n = fireTileNoise(p, period, seed + i * 13);
        sum += amount * (ridged ? 1 - abs(n * 2 - 1) : n);
        p *= 2;
        period *= 2;
        amount *= 0.5;
    }
    return sum;
}

fragment float4 fireNoiseBake(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]]) {
    float2 p = pixelAt(in.position, info) / info.size * 8;
    return float4(fireTileLayers(p, 3, 6, false), fireTileLayers(p, 57, 6, false), fireTileLayers(p, 101, 6, true), fireTileLayers(p, 163, 2, false) * 1.3);
}

// MARK: Open fire

// Heat of one sheet of flame, 0...1. Gas speeds up as it rises, so noise is stretched upward
// and slides aside more and more toward the tips.
static float fireFlameSheet(float2 q, float high, float size, float seed, float tall, texture2d<float> noise, constant FireUniforms &u) {
    if (high > tall * 2.1 + 5) { return 0; }
    float2 drift = fireNoise(noise, float2(q.x / 15 + seed, high / 24 - u.rise * 0.75 + seed * 3) / size).xy - 0.5;
    float x = q.x + drift.x * (2 + high * 0.95) * u.turbulence;
    float up = high + drift.y * 5 * u.turbulence;
    // Each tongue has its own height that grows and collapses.
    float reach = tall * (0.35 + 1.15 * fireNoise(noise, float2(x / 11 + seed * 5, u.rise * 0.33 + seed)).w);
    float share = up / max(reach, 0.5);
    if (share > 1.5) { return 0; }
    float body = fireNoise(noise, float2(x / 6.2 + seed * 7, up / 23 - u.rise * 1.1) / size).x;
    float lick = fireNoise(noise, float2(x / 3.4 - seed, up / 15 - u.rise * 1.6) / size).z;
    float density = body * 0.86 + lick * 0.36 - 0.22 - share * 0.46;
    return smoothstep(0.0, 0.46, density) * (1 - 0.3 * saturate(share));
}

static float3 fireFlameColor(float heat, constant FireUniforms &u) {
    float3 color = mix(u.edge.rgb * 0.7, u.edge.rgb, smoothstep(0.0, 0.22, heat));
    color = mix(color, u.middle.rgb, smoothstep(0.16, 0.5, heat));
    color = mix(color, u.core.rgb, smoothstep(0.52, 0.95, heat));
    return color;
}

fragment float4 fireFlames(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                           constant FireUniforms &u [[buffer(1)]], texture2d<float> noise [[texture(0)]]) {
    float2 p = pixelAt(in.position, info), q = p / info.scale;
    if (fireHidden(p.x, info)) { return 0; }
    float high = u.bed - q.y;
    float vigor = fireVigor(q.x, u), light = fireLight(q.x, vigor, u);
    float near = exp(-pow((p.x - info.pointer.x) / (26 * info.scale), 2.0)) * u.stir;
    float tall = u.height * vigor * (1 + 0.45 * near + 0.7 * fireFlare(q.x, u));

    // Warm air around the fire.
    float3 color = u.middle.rgb * u.glow * light * (0.34 * exp(-max(high, 0.0) / (5 + tall * 0.7)) + 0.05);
    float alpha = 0;

    float above = smoothstep(tall * 0.35, tall * 1.1 + 5, high) * u.smoke * 0.6;
    if (above > 0.01) {
        float2 s = float2((q.x - u.wind * high * 0.5) / 26, high / 21 - u.rise * 0.3);
        float curl = fireNoise(noise, s * 0.7 + 3).y;
        float cloud = fireNoise(noise, s + curl * 0.9).x;
        float thick = smoothstep(0.42, 0.8, cloud) * above;
        color = mix(color, u.night.rgb * 1.4 + 0.045 + 0.55 * u.daylight + u.edge.rgb * light * 0.16 * exp(-high / 26), thick);
        alpha = thick * 0.8;
    }

    if (u.height > 0 && high > -5 && high < tall * 2.6 + 6) {
        float2 bent = float2(q.x - u.wind * max(high, 0.0) * 0.42 - fireStir(q, high, info, u), q.y);
        float back = fireFlameSheet(bent + 31, high, 1.35, 0.37, tall * 1.25, noise, u);
        float mid = fireFlameSheet(bent, high, 1.0, 0.0, tall, noise, u);
        float front = fireFlameSheet(bent - 47, high + 1.5, 0.72, 0.71, tall * 0.62, noise, u);
        // Fuel gas close to the bed is still too cool to shine.
        float birth = smoothstep(-4.0, 2.5, high);
        // Sheets add up like light: one alone is red, several in a line burn yellow.
        float cool = mix(1.0, 0.62, saturate(high / max(tall * 1.1, 1.0)));
        float heat = 1 - exp(-(0.34 * back + 0.62 * mid + 0.55 * front) * cool * 1.75);
        // Close to the fuel there is not enough air yet; it burns dark and red.
        heat *= mix(0.42, 1.0, smoothstep(-5.0, 5.0, high + 3 * (fireNoise(noise, float2(q.x / 5, u.rise * 0.8)).y - 0.5)));
        float cover = smoothstep(0.02, 0.30, heat);
        // Threads of darker gas keep the bright parts from looking flat.
        float strand = heat < 0.02 ? 0 : fireNoise(noise, float2(bent.x / 4.6 + mid * 0.7, high / 21 - u.rise * 1.3)).z;
        heat *= 0.76 + 0.42 * smoothstep(0.3, 0.8, strand);
        float3 fire = fireFlameColor(heat, u) * cover * birth * u.brightness * (0.92 + 0.16 * light);
        color = color * (1 - cover * birth * 0.8) + fire;
        alpha = max(alpha, cover * birth * mix(0.55, 0.95, u.daylight));
    }
    color = min(color, 1.0);
    alpha = max(alpha, u.daylight * max(color.r, color.g) * 0.8);
    // The faintest glow needs its own dither, as it has no alpha.
    color = max(color + (hash21(p) - 0.5) / 200, 0.0);
    return float4(color, alpha);
}

// MARK: Sparks

// Must match FireScene.Spark.
struct FireSpark {
    float x, period, delay, size;
    float seed, speed;
};

struct FireSparkOut {
    float4 position [[position]];
    float2 local;
    float4 color [[flat]];
};

static float2 fireSparkAt(FireSpark s, float start, float t, float round, constant FireUniforms &u) {
    // Hot sparks shoot up, slow down as they cool, and are carried off by eddies.
    float up = s.speed * (t * 1.25 - 0.28 * t * t);
    float swing = sin(t * (2.3 + s.seed * 2) + s.seed * 40 + round) * (0.8 + 2.2 * t) + sin(t * 6.1 + s.seed * 90) * 0.7;
    return float2(start + swing * u.turbulence + u.wind * t * 11, u.bed - 1 - up);
}

vertex FireSparkOut fireSparkVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                    constant FrameInfo &info [[buffer(0)]], constant FireUniforms &u [[buffer(1)]],
                                    const device FireSpark *sparks [[buffer(2)]]) {
    FireSpark s = sparks[instance];
    float clock = u.flicker / s.period + s.delay, round = floor(clock), share = clock - round;
    float life = s.period * 0.8, t = share * s.period;
    // Every round starts from a new place, more often where the fire is fierce.
    float start = fract(s.x + round * 0.618) * info.size.x / info.scale;
    float vigor = fireVigor(start, u);
    float2 now = fireSparkAt(s, start, t, round, u), before = fireSparkAt(s, start, max(0.0, t - 0.06), round, u);
    now.x += fireStir(now, u.bed - now.y, info, u) * 1.4;
    before.x += fireStir(before, u.bed - before.y, info, u) * 1.4;
    float2 way = now - before;
    float stretch = length(way);
    way = stretch > 0.001 ? way / stretch : float2(0, -1);
    float left = 1 - t / life;
    float pixel = 0.7 / info.scale, radius = s.size * (0.6 + 0.4 * left);
    float2 local = float2(id & 1, id >> 1) * 2 - 1;
    float2 across = float2(-way.y, way.x);
    float2 place = (now + before) / 2 + across * local.x * (radius + pixel) + way * local.y * (stretch / 2 + radius + pixel);
    FireSparkOut out;
    bool isGone = left <= 0 || hash11(round * 3.7 + s.seed * 77) > vigor * 1.1;
    out.position = isGone ? float4(0, 0, -1, 1) : toClip(place * info.scale, info);
    out.local = local;
    float glimmer = 0.65 + 0.35 * sin(t * 31 + s.seed * 60);
    float3 color = mix(u.edge.rgb, mix(u.middle.rgb, u.core.rgb, smoothstep(0.5, 1.0, left)), smoothstep(0.0, 0.45, left));
    out.color = float4(color, 1) * smoothstep(0.0, 0.25, left) * smoothstep(0.0, 0.05, share) * glimmer;
    return out;
}

// A cracking log throws a fan of sparks that fall back in arcs.
vertex FireSparkOut fireCrackVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                    constant FrameInfo &info [[buffer(0)]], constant FireUniforms &u [[buffer(1)]]) {
    float2 r = hash22(float2(instance, u.crack.x)), r2 = hash22(float2(instance + 60, u.crack.x));
    float angle = (r.x - 0.5) * 2.3, speed = 22 + 85 * r.y * r.y, life = 0.5 + 1.3 * r2.x, t = u.crack.y;
    float2 aim = float2(sin(angle), -cos(angle)) * speed;
    float slow = (1 - exp(-t * 1.8)) / 1.8;
    float2 speedNow = aim * exp(-t * 1.8) + float2(u.wind * 9, 26 * t);
    float2 now = float2(u.crack.x, u.bed) + aim * slow + float2(u.wind * 9 * t, 13 * t * t);
    float2 way = normalize(speedNow + 0.001), across = float2(-way.y, way.x);
    float left = 1 - t / life, trail = min(length(speedNow) * 0.035, 3.0) * smoothstep(0.0, 0.05, t);
    float pixel = 0.7 / info.scale, radius = 0.2 + 0.26 * r2.y;
    float2 local = float2(id & 1, id >> 1) * 2 - 1;
    float2 place = now - way * trail / 2 + across * local.x * (radius + pixel) + way * local.y * (trail / 2 + radius + pixel);
    FireSparkOut out;
    out.position = left <= 0 ? float4(0, 0, -1, 1) : toClip(place * info.scale, info);
    out.local = local;
    out.color = float4(mix(u.middle.rgb, u.core.rgb, smoothstep(0.3, 0.9, left)), 1) * smoothstep(0.0, 0.4, left);
    return out;
}

fragment float4 fireSparkFragment(FireSparkOut in [[stage_in]], constant FireUniforms &u [[buffer(1)]]) {
    float shape = exp(-dot(in.local, in.local) * 2.4);
    return float4(in.color.rgb * shape * 1.5 + in.color.a * shape * shape * 0.35, in.color.a * shape * mix(0.3, 0.9, u.daylight));
}
