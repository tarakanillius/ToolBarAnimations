#include "../../Rendering/Common.h"
#include "Rain.h"

constexpr sampler rainSampler(filter::linear, mip_filter::linear, s_address::clamp_to_edge, t_address::clamp_to_edge);

static float rainNoise(float2 p) { return noise2(float2(0.86 * p.x + 0.5 * p.y, 0.86 * p.y - 0.5 * p.x)); }

static float3 rainSky(float2 p, float h, constant RainUniforms &u) {
    float2 q = p / h;
    float3 color = mix(u.skyTop.rgb, u.skyLow.rgb, pow(saturate(p.y / u.horizon), 1.3));
    float2 toward = (p - u.sun) / h;
    float glow = exp(-length(toward * float2(0.5, 1)) * 1.5);
    if (u.clouds > 0) {
        float2 c = float2(q.x * 0.55 - u.clock * 0.012, q.y * 1.7);
        float low = rainNoise(c), high = rainNoise(c * 2.3 + 0.5 * low + 9), fine = rainNoise(c * 5.1 + high + 3);
        float body = 0.5 * low + 0.32 * high + 0.18 * fine, dense = smoothstep(0.62 - 0.4 * u.clouds, 0.86 - 0.2 * u.clouds, body);
        float relief = saturate(0.5 + (high - 0.5) * 0.9 + (fine - 0.5) * 0.7);
        float3 cloud = mix(u.skyTop.rgb * 0.62, mix(u.skyTop.rgb, u.skyLow.rgb, 0.75) * 1.12, relief) + u.light.rgb * glow * 0.6 * relief;
        color = mix(color, cloud, dense * 0.85);
        // Lightning lights the clouds from inside.
        color += float3(0.62, 0.7, 1) * u.flash.y * exp(-abs(p.x - u.flash.x) / (h * 5)) * (0.25 + 0.75 * relief) * 0.8;
    }
    color += u.light.rgb * (glow * 0.55 + 0.7 * (1 - smoothstep(0.12, 0.17, length(toward))));
    return color + float3(0.5, 0.58, 0.9) * u.flash.y * 0.18;
}

static float3 rainScene(float2 p, float level, float2 size, constant RainUniforms &u, texture2d_array<float> picture) {
    float4 things = picture.sample(rainSampler, p / size, 0, metal::level(level));
    float3 sky = things.a > 0.99 ? float3(0) : rainSky(p, size.y, u);
    // Buildings and trees catch a little of the flash.
    things.rgb += things.a * float3(0.4, 0.48, 0.75) * u.flash.y * 0.16;
    return over(things, float4(sky, 1)).rgb;
}

// Sky and distance above, and the same again mirrored in the wet ground.
fragment float4 rainBack(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant RainUniforms &u [[buffer(1)]],
                         texture2d_array<float> picture [[texture(0)]]) {
    float2 p = in.position.xy, size = info.size;
    if (p.x > info.notch.x + 24 && p.x < info.notch.y - 24) { return 0; }
    float h = size.y;
    float3 color;
    if (p.y < u.horizon) {
        color = rainScene(p, 0, size, u, picture);
    } else {
        float down = (p.y - u.horizon) / max(h - u.horizon, 1.0);
        float2 spot = float2(p.x / h * 1.1, down * 1.5);
        float rough = rainNoise(spot * float2(7, 9)), pool = smoothstep(0.4, 0.62, rainNoise(spot + 5) * 0.75 + 0.25 * rough);
        pool = max(pool, 0.75 * exp(-down * 6));
        // Falling drops keep the surface trembling.
        float tremble = rainNoise(float2(p.x * 0.09, p.y * 0.55 + u.clock * 2.2)) - 0.5;
        float2 seen = float2(p.x + tremble * (3 + 9 * (1 - pool)) * (0.4 + down), u.horizon - (p.y - u.horizon) * 1.55 - tremble * 5);
        float3 mirror = rainScene(float2(seen.x, max(seen.y, 1.0)), 1 + 1.6 * (1 - pool), size, u, picture);
        // Lights smear into long vertical streaks.
        float4 high = picture.sample(rainSampler, float2(seen.x, max(seen.y - h * 0.16, 1.0)) / size, 0, level(2.0));
        float4 higher = picture.sample(rainSampler, float2(seen.x, max(seen.y - h * 0.34, 1.0)) / size, 0, level(3.0));
        mirror = mirror * 0.66 + max(high.rgb, higher.rgb) * 0.5;
        float grain = hash21(floor(p));
        float3 soil = u.ground.rgb * (0.55 + 0.45 * rough + 0.22 * grain + 0.3 * down);
        color = soil * (1 - 0.55 * pool * u.wet) + mirror * u.wet * mix(0.3, 0.86, pool) * (1 - 0.25 * down);
        color = mix(color, soil * 0.5, 0.35 * exp(-(p.y - u.horizon) * 0.6));
    }
    if (u.mist > 0) {
        float bank = rainNoise(float2(p.x / h * 0.8 - u.clock * 0.05, p.y / h * 1.6 + 2)) * 0.65 + 0.35 * rainNoise(float2(p.x / h * 2.2 - u.clock * 0.09, p.y / h * 3.1));
        float d = (p.y - u.horizon) / h;
        float veil = saturate(u.mist * (0.12 + 1.15 * smoothstep(0.3, 0.8, bank) * exp(-d * d * 14)));
        color = mix(color, mix(u.skyLow.rgb, u.rain.rgb, 0.12) + 0.1 * u.flash.y, veil * 0.8);
    }
    return dithered(float4(min(color, 1.0), 1), p);
}

// MARK: Falling drops

// Must match RainScene.Drop.
struct RainDrop {
    float place, start;   // 0...1
    float depth;          // 0 is far away
    float seed;
};

struct RainFall {
    float2 at;       // the drop, or where it hit
    float age;       // seconds since it hit; below 0 while it falls
    float2 speed;
};

// Every drop repeats: it falls, splashes, and starts again somewhere else.
static RainFall rainFall(RainDrop drop, constant FrameInfo &info, constant RainUniforms &u) {
    float h = info.size.y, end = mix(u.horizon + 1, h - 2, drop.depth);
    float pace = h * (3.1 + 3.4 * drop.depth), fallTime = (end + h * 0.4) / pace, rest = 0.42, period = fallTime + rest;
    float turn = u.fall / period + drop.start, round = floor(turn), t = (turn - round) * period;
    float lean = u.wind * (0.32 + 0.1 * sin(u.clock * 0.4 + drop.place * 5));
    float x = fract(drop.place + hash11(round * 7.31 + drop.seed * 811)) * (info.size.x + h) - h * 0.5;
    RainFall fall;
    fall.speed = float2(lean, 1) * pace;
    float y = min(t, fallTime) * pace - h * 0.4;
    fall.at = float2(x + lean * (y - end), y);
    fall.age = t - fallTime;
    return fall;
}

struct RainStreakOut {
    float4 position [[position]];
    float2 local;
    float4 color [[flat]];
};

vertex RainStreakOut rainStreakVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                      constant RainUniforms &u [[buffer(1)]], const device RainDrop *drops [[buffer(2)]],
                                      texture2d_array<float> picture [[texture(0)]]) {
    RainDrop drop = drops[instance];
    RainFall fall = rainFall(drop, info, u);
    float2 local = float2(id & 1, id >> 1);
    RainStreakOut out;
    out.local = local * 2 - 1;
    bool sheltered = u.shelter.w > 0 && abs(fall.at.x - u.shelter.x) < u.shelter.z && fall.at.y > u.shelter.y - 0.3 * u.shelter.z;
    if (fall.age > 0 || sheltered || (fall.at.x > info.notch.x + 8 && fall.at.x < info.notch.y - 8)) {
        out.position = float4(2, 2, 0, 1);
        out.color = 0;
        return out;
    }
    float2 along = normalize(fall.speed), across = float2(-along.y, along.x);
    float length = info.size.y * (0.2 + 0.36 * drop.depth) * u.streak, width = info.scale * (0.16 + 0.3 * drop.depth * drop.depth);
    out.position = toClip(fall.at - along * length * (1 - local.y) + across * (width + 0.5) * out.local.x, info);
    // Drops carry the colors of the lights behind them.
    float3 behind = u.hasScene > 0 ? picture.sample(rainSampler, fall.at / info.size, 0, level(4.0)).rgb : 0;
    float3 toSun = u.light.rgb * exp(-abs(fall.at.x - u.sun.x) / (info.size.y * 3.5)) * 0.6;
    out.color = float4(u.rain.rgb * (0.55 + 0.6 * u.flash.y) + behind * 1.5 + toSun, mix(0.8, 0.12, u.hasScene)) * (0.17 + 0.26 * drop.depth) * u.brightness;
    return out;
}

fragment float4 rainStreakFragment(RainStreakOut in [[stage_in]]) {
    float along = in.local.y * 0.5 + 0.5, side = 1 - in.local.x * in.local.x;
    return in.color * side * along * (1 - smoothstep(0.9, 1.0, along)) * 1.6;
}

struct RainSplashOut {
    float4 position [[position]];
    float2 local;
    float4 color [[flat]];
    float3 style [[flat]];
};

vertex RainSplashOut rainSplashVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                      constant RainUniforms &u [[buffer(1)]], const device RainDrop *drops [[buffer(2)]],
                                      texture2d_array<float> picture [[texture(0)]]) {
    RainDrop drop = drops[instance];
    RainFall fall = rainFall(drop, info, u);
    RainSplashOut out;
    float2 at = fall.at;
    float age = fall.age;
    bool onCloth = u.shelter.w > 0 && abs(at.x - u.shelter.x) < u.shelter.z * 0.95;
    if (age < 0 || onCloth || (at.x > info.notch.x + 8 && at.x < info.notch.y - 8)) {
        out.position = float4(2, 2, 0, 1);
        return out;
    }
    float t = age / 0.42, size = info.size.y * (0.045 + 0.075 * drop.depth) * (0.7 + 0.6 * drop.seed);
    out.local = float2(id & 1, id >> 1) * 2 - 1;
    out.position = toClip(at + out.local * float2(size * 1.25, size) + float2(0, -size * 0.35), info);
    float3 behind = u.hasScene > 0 ? picture.sample(rainSampler, float2(at.x, u.horizon * 0.7) / info.size, 0, level(4.0)).rgb : 0;
    out.color = float4(u.rain.rgb * 0.5 + behind * 0.9 + 0.4 * u.flash.y, mix(0.5, 0.15, u.hasScene)) * (0.3 + 0.4 * drop.depth) * u.splash;
    out.style = float3(t, drop.seed, size);
    return out;
}

// A flat ring that widens, a short crown and a few beads thrown up from it.
fragment float4 rainSplashFragment(RainSplashOut in [[stage_in]]) {
    float t = in.style.x, seed = in.style.y, pixel = 1 / in.style.z;
    float2 p = in.local;
    p.y = p.y - 0.35;
    float light = 0;
    float ring = length(p * float2(1.25, 3.6)), reach = 0.12 + 1.0 * sqrt(t), open = smoothstep(0.03, 0.2, t);
    light += saturate(1 - abs(ring - reach) / (0.1 + pixel * 2)) * (1 - t) * 0.6 * open;
    light += saturate(1 - abs(ring - reach * 0.5) / (0.1 + pixel * 2)) * (1 - t) * 0.3 * open;
    for (int i = 0; i < 4; i++) {
        float side = (i - 1.5) * 0.36 + (fract(seed * 7.1 + i * 0.37) - 0.5) * 0.3, up = 1.3 + fract(seed * 13 + i * 0.61) * 1.5;
        float2 bead = float2(side * (0.35 + t * 1.3), -(up * t - 2.6 * t * t));
        light += saturate(1.3 - length(p - bead) / (0.03 + pixel * 0.8)) * (1 - t) * 0.8;
    }
    return in.color * min(light, 1.1);
}
