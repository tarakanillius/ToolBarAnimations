#include "../../Rendering/Common.h"

// Must match FireworksScene.Uniforms.
struct FireworksUniforms {
    float4 skyTop, skyLow, window, facade;
    float horizon;      // waterline or bottom, points
    float water, stars;
    float smoke;
    float lights;
    float time, daylight;
    float glow, sky;
};

// One burst as a lamp. Must match FireworksScene.Lamp.
struct FireworksLamp {
    float4 color;       // alpha is the brightness left
    float2 center;      // points
    float radius, age;
};

static float3 fireworksLampLight(float2 q, constant FireworksUniforms &u, const device FireworksLamp *lamps, float spread) {
    float3 sum = 0;
    for (int i = 0; i < int(u.lights); i++) {
        FireworksLamp lamp = lamps[i];
        float reach = lamp.radius * spread;
        if (abs(q.x - lamp.center.x) > reach * 3.4) { continue; }
        float2 d = (q - lamp.center) / reach;
        float away = dot(d, d);
        sum += lamp.color.rgb * lamp.color.a / (1 + 5 * away) * saturate(1.4 - 0.12 * away);
    }
    // A finale lights the smoke, but never washes the picture out.
    return sum / (1 + 0.55 * max(sum.r, max(sum.g, sum.b)));
}

fragment float4 fireworksSky(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                             constant FireworksUniforms &u [[buffer(1)]], const device FireworksLamp *lamps [[buffer(2)]]) {
    float2 p = pixelAt(in.position, info);
    if (p.x > info.notch.x + 1 && p.x < info.notch.y - 1) { return 0; }
    float2 q = p / info.scale;
    bool wet = u.water > 0 && q.y > u.horizon;
    float ripple = 0;
    if (wet) {
        float depth = q.y - u.horizon;
        ripple = noise2(float2(q.x / 11, depth * 1.7 - u.time * 0.8)) - 0.5 + 0.5 * (noise2(float2(q.x / 3.4, depth * 3.4 + u.time * 0.7)) - 0.5);
        q = float2(q.x + ripple * (2 + depth), u.horizon - depth * 2.4 - ripple * 3);
    }
    float4 color = 0;
    if (u.sky > 0) {
        float up = saturate(1 - q.y / max(u.horizon, 1.0));
        color = float4(mix(u.skyLow.rgb, u.skyTop.rgb, smoothstep(0.0, 0.85, up)), 1);
        // The city lights the haze above it, more over busy districts.
        color.rgb += u.window.rgb * 0.11 * exp(-up * 3.4) * (0.35 + noise1(q.x / 120 + 2));
        float2 cell = floor(q / 9), r = hash22(cell);
        if (!wet && hash21(cell + 40) < u.stars) {
            float2 d = q - (cell + 0.15 + 0.7 * r) * 9;
            color.rgb += exp(-dot(d, d) * 6) * (0.3 + 0.8 * r.y * r.y) * (0.75 + 0.25 * sin(u.time * (1 + r.x * 2) + r.y * 30)) * up;
        }
    }
    float3 glow = fireworksLampLight(q, u, lamps, 1.7);
    color.rgb += glow * u.glow * (u.sky > 0 ? 0.62 : 0.12);

    if (wet) {
        color.rgb = color.rgb * (0.62 + 0.5 * ripple) + (glow * 0.22 + u.skyLow.rgb * 0.3) * smoothstep(0.18, 0.5, ripple);
    }
    if (u.sky <= 0) { color.a = max(color.a, u.daylight * max(color.r, max(color.g, color.b))); }
    return dithered(min(color, 1.0), p);
}

// MARK: Smoke

// Cloud pattern, painted once; sampling it is much cheaper than noise.
fragment float4 fireworksClouds(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]]) {
    return float4(float3(fbm(pixelAt(in.position, info) / 13.8, 5)), 1);
}

// Must match FireworksScene.Puff.
struct FireworksPuff {
    float4 color;       // light it catches; alpha is how thick it is
    float2 center;      // points
    float size, age;
};

struct FireworksPuffOut {
    float4 position [[position]];
    float2 local;
    float2 cloud;
    float4 color [[flat]];
    float floor [[flat]];
};

vertex FireworksPuffOut fireworksPuffVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                   constant FrameInfo &info [[buffer(0)]], constant FireworksPuff *puffs [[buffer(1)]],
                                   constant float &horizon [[buffer(2)]]) {
    FireworksPuff puff = puffs[instance];
    FireworksPuffOut out;
    out.local = float2(id & 1, id >> 1) * 2 - 1;
    float2 place = puff.center + out.local * puff.size;
    out.position = toClip(place * info.scale, info);
    out.cloud = place / 210 + float2(puff.age * -0.012, puff.age * 0.005);
    out.color = puff.color;
    out.floor = horizon * info.scale;
    return out;
}

// Smoke hangs where a shell opened, drifts away and catches the light of the next ones.
fragment float4 fireworksPuffFragment(FireworksPuffOut in [[stage_in]], texture2d<float> clouds [[texture(0)]], constant FrameInfo &info [[buffer(0)]]) {
    float r = dot(in.local, in.local);
    if (r > 1 || pixelAt(in.position, info).y > in.floor) { return 0; }
    constexpr sampler wrap(filter::linear, address::mirrored_repeat);
    float bend = clouds.sample(wrap, in.cloud * 1.4 + 0.37).r;
    float cloud = clouds.sample(wrap, in.cloud + 0.05 * bend).r;
    float thick = in.color.a * (1 - r) * (1 - r) * smoothstep(0.28, 0.72, cloud);
    return float4(in.color.rgb * (0.5 + 0.9 * cloud), 1) * thick;
}

// MARK: City

// Must match FireworksScene.Skyline.
struct FireworksSkyline {
    float horizon, tall, windows;
    float kind;      // 0 city, 1 lakeside hills
    float bridge;    // middle of the bridge in points, 0 without
};

// One building. Channels: red = facade that catches light, green = lit window,
// blue = far away, alpha = cover.
static float4 fireworksCityBuilding(float2 q, float base, float wide, float tall, float seed, float windows, float far) {
    float x = abs(q.x), y = base - q.y;      // y points up here
    float r = hash11(seed + 3), top = tall;
    float span = wide / 2;
    if (r < 0.18) {
        // Stepped tower.
        span = y > tall * 0.86 ? wide * 0.16 : y > tall * 0.66 ? wide * 0.32 : wide / 2;
    } else if (r < 0.30) {
        // Spire.
        span = y > tall * 0.72 ? wide * 0.5 * max(0.0, (tall - y) / (tall * 0.28)) : wide / 2;
        top = tall * 1.05;
    } else if (r < 0.42) {
        // Slanted roof.
        top = tall - (q.x / wide + 0.5) * wide * 0.45;
    } else if (r < 0.50) {
        // Dome.
        float cap = tall - wide * 0.4;
        if (y > cap) { span = sqrt(max(0.0, wide * wide * 0.25 - pow((y - cap) * 1.25, 2.0))); }
    }
    bool mast = r > 0.5 && r < 0.68 && x < 0.16 && y > 0 && y < tall + wide * 0.55;
    bool tank = r > 0.8 && abs(q.x - wide * 0.15) < 0.75 && y > 0 && y < tall + 1.5;
    if (mast || tank) { return float4(0.35, 0, far, 1); }
    if (x > span || y > top || y < 0) { return 0; }
    // The left side and the roof line face the show.
    float edge = smoothstep(0.7, 0.0, min(top - y, (span - x) * 1.6));
    float face = 0.22 + 0.16 * hash11(seed + 8) + 0.5 * edge + 0.12 * step(0.5, fract(y * 0.62));
    float2 grid = float2(hash11(seed + 21) < 0.4 ? 1.0 : 1.4, hash11(seed + 17) < 0.5 ? 1.5 : 1.9);
    float2 cell = floor(float2(q.x + wide, y) / grid), inside = fract(float2(q.x + wide, y) / grid);
    // Whole floors tend to be lit together in offices.
    float busy = 0.55 * hash21(cell + seed * 7) + 0.45 * hash11(cell.y + seed * 3);
    bool pane = inside.x > 0.2 && inside.x < 0.85 && inside.y > 0.2 && inside.y < 0.8 && span - x > 0.4 && top - y > 0.8;
    float lit = pane && busy < windows * 0.66 ? 0.25 + 0.75 * hash21(cell + 31 + seed) : 0;
    return float4(face, lit, far, 1);
}

static float4 fireworksCityRow(float2 q, constant FireworksSkyline &s, float gap, float tall, float far) {
    float4 found = 0;
    float cell = floor(q.x / gap);
    for (int n = -1; n <= 1; n++) {
        float id = cell + n, seed = id * 1.93 + far * 400;
        if (hash11(seed + 50) > 0.93) { continue; }
        float x = (id + 0.5 + 0.35 * (hash11(seed) - 0.5)) * gap;
        float district = noise1(x / 120 + far * 9 + 2);
        float height = tall * (0.28 + 0.6 * district * district + 0.5 * pow(hash11(seed + 12), 2.5) * (0.35 + district));
        float4 building = fireworksCityBuilding(float2(q.x - x, q.y), s.horizon, gap * (0.62 + 0.45 * hash11(seed + 6)), height, seed, s.windows, far);
        if (building.a > 0) { found = building; }
    }
    return found;
}

// A suspension bridge in front of the harbor: two towers, hanging cables and a lit roadway.
static float4 fireworksCityBridge(float2 q, float y) {
    const float reach = 62;
    float x = abs(q.x);
    if (x > reach || y < 0 || y > 22) { return 0; }
    const float tower = 34, top = 20, road = 5.2;
    float sag = x < tower ? road + 1.5 + (top - road - 1.5) * pow(x / tower, 2.0) : road + (top - road) * pow((reach - x) / (reach - tower), 1.6);
    bool pillar = abs(x - tower) < 0.85 && (abs(abs(x - tower) - 0.6) < 0.28 || fract(y / 4.2) < 0.14 || y < road);
    bool cable = abs(y - sag) < 0.24;
    bool hanger = y > road && y < sag && fract(x / 2.4) < 0.09;
    bool deck = abs(y - road) < 0.45;
    float bulb = (cable && fract(x / 2.4 + 0.25) < 0.25) || (deck && fract(x / 1.7) < 0.3) ? 0.8 : 0;
    if (bulb > 0 || pillar || cable || deck) { return float4(pillar ? 0.75 : 0.5, bulb, 0, 1); }
    return hanger ? float4(0.4, 0, 0, 0.6) : 0;
}

static float4 fireworksCityHills(float2 q, constant FireworksSkyline &s) {
    float y = s.horizon - q.y;
    float back = s.tall * (0.35 + 1.1 * noise1(q.x / 130 + 3)) + 2.2 * noise1(q.x / 24) + 0.7 * noise1(q.x / 7), front = s.tall * 0.42 * noise1(q.x / 85 + 20) + 1.6;
    float4 color = 0;
    if (y > 0 && y < back) { color = float4(0.2 + 0.35 * smoothstep(1.6, 0.0, back - y) + 0.2 * noise2(q * float2(0.4, 0.9)), 0, 0.8, 1); }
    // Round trees on the near shore, with houses between them.
    float cell = floor(q.x / 2.6);
    float crown = 0;
    for (int n = -1; n <= 1; n++) {
        float id = cell + n, wide = 1.3 + 1.3 * hash11(id + 3);
        float d = q.x - (id + 0.5 + 0.4 * (hash11(id) - 0.5)) * 2.6;
        crown = max(crown, front + (hash11(id + 7) * 2.2) + sqrt(max(0.0, wide * wide - d * d)) - 1.6);
    }
    if (y > 0 && y < crown) {
        float leaves = noise2(q * 2.3);
        color = float4(0.10 + 0.8 * smoothstep(1.8, 0.0, crown - y) * leaves + 0.25 * leaves, 0, 0.15, 1);
    }
    float id = floor(q.x / 7.5), seed = id * 2.7;
    float village = noise1(id * 7.5 / 90 + 6);
    if (hash11(seed) < smoothstep(0.35, 0.75, village) * 0.9) {
        float wide = 1.5 + 1.2 * hash11(seed + 1), tall = 1.7 + 1.3 * hash11(seed + 2), foot = 0.2 + 1.5 * hash11(seed + 3);
        float x = q.x - (id + 0.5) * 7.5, h = y - foot;
        float roof = tall + (wide - abs(x)) * 0.8;
        if (abs(x) < wide && h > 0 && h < roof) {
            bool pane = h > 0.55 && h < 1.35 && abs(abs(x) - wide * 0.5) < 0.38;
            color = float4(h > tall ? 0.5 : 0.25, pane && hash11(seed + 9) < s.windows * 1.5 ? 0.3 : 0, 0, 1);
        }
    }
    return color;
}

fragment float4 fireworksSkylineBake(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                                     constant FireworksSkyline &s [[buffer(1)]]) {
    float4 sum = 0;
    for (int i = 0; i < 9; i++) {
        float2 q = (pixelAt(in.position, info) + (float2(i % 3, i / 3) - 1) / 3) / info.scale;
        float4 color;
        if (s.kind > 0.5) {
            color = fireworksCityHills(q, s);
        } else {
            color = fireworksCityRow(q, s, 5.2, s.tall * 0.95, 1);
            float4 middle = fireworksCityRow(q + 77, s, 7.8, s.tall * 0.8, 0.5);
            if (middle.a > 0 && q.y <= s.horizon) { color = middle; }
            float4 near = fireworksCityRow(q + 311, s, 11.5, s.tall * 0.62, 0);
            if (near.a > 0 && q.y <= s.horizon) { color = near; }
            if (q.y > s.horizon) { color = 0; }
            if (s.bridge > 0) {
                float4 bridge = fireworksCityBridge(float2(q.x - s.bridge, q.y), s.horizon - q.y);
                if (bridge.a > 0) { color = bridge; }
            }
        }
        sum += color;
    }
    return sum / 9;
}

static float4 fireworksCityColor(float4 baked, float2 q, constant FireworksUniforms &u, const device FireworksLamp *lamps) {
    if (baked.a <= 0) { return 0; }
    float far = baked.b / baked.a;
    float3 glow = fireworksLampLight(q, u, lamps, 2.6);
    float3 wall = u.facade.rgb * (0.12 * baked.a + 1.0 * baked.r) + (u.facade.rgb * 3 + 0.4) * glow * baked.r;
    // Street light rises between the houses.
    wall += u.window.rgb * 0.16 * baked.a * exp(-(u.horizon - q.y) * 0.3);
    float2 home = floor(q / float2(1.7, 2.1));
    float hue = hash21(home + 5), blink = noise1(u.time * 0.08 + hue * 90);
    float3 lamp = mix(u.window.rgb, hue > 0.8 ? float3(0.7, 0.88, 1) : float3(1, 0.62, 0.3), hue * 0.55);
    wall += lamp * baked.g * mix(4.2, 2.0, far) * (blink < 0.16 ? 0.12 : 1);
    float3 haze = u.skyLow.rgb * 1.15 + glow * 0.13;
    return float4(min(mix(wall, haze * baked.a, far * 0.6), 1.0), baked.a);
}

fragment float4 fireworksLand(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                              constant FireworksUniforms &u [[buffer(1)]], const device FireworksLamp *lamps [[buffer(2)]],
                              texture2d<float> land [[texture(0)]]) {
    float2 p = pixelAt(in.position, info), q = p / info.scale;
    if (p.x > info.notch.x + 1 && p.x < info.notch.y - 1) { return 0; }
    constexpr sampler smooth(filter::linear, address::clamp_to_edge);
    if (u.water > 0 && q.y > u.horizon) {
        float depth = q.y - u.horizon;
        float ripple = noise2(float2(q.x / 7, depth * 2.1 - u.time * 0.9)) - 0.5;
        float2 from = float2(q.x + ripple * (0.6 + depth * 0.5), u.horizon - 0.2 - depth * 1.5 - ripple * 0.8);
        float4 color = fireworksCityColor(land.sample(smooth, from * info.scale / info.size), from, u, lamps);
        // Windows stretch into long streaks on the water.
        float streak = 0;
        for (int i = 1; i < 5; i++) { streak += land.sample(smooth, (from + float2(0, -i * 1.6)) * info.scale / info.size).g; }
        color.rgb += u.window.rgb * streak * 0.16 * (0.6 + ripple) * exp(-depth * 0.12);
        return min(color * (0.5 + 0.25 * ripple) * exp(-depth * 0.06), 1.0);
    }
    return fireworksCityColor(land.read(uint2(p)), q, u, lamps);
}

// MARK: Lanterns

struct FireworksLanternOut {
    float4 position [[position]];
    float2 local;      // points
    float light [[flat]];
    float hue [[flat]];
};

// Paper lanterns drifting on the lake. Must match FireworksScene.Lantern.
struct FireworksLantern { float x, depth, seed, size; };

vertex FireworksLanternOut fireworksLanternVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                         constant FrameInfo &info [[buffer(0)]], constant FireworksUniforms &u [[buffer(1)]],
                                         const device FireworksLantern *lanterns [[buffer(2)]]) {
    FireworksLantern l = lanterns[instance];
    float loop = info.size.x / info.scale + 40;
    float x = fract((l.x + u.time * (0.35 + 0.5 * l.depth)) / loop) * loop - 20;
    float deep = (info.size.y / info.scale - u.horizon - 1.5) * l.depth + 0.6;
    float2 center = float2(x, u.horizon + deep + 0.22 * sin(u.time * 1.3 + l.seed * 40));
    FireworksLanternOut out;
    out.local = (float2(id & 1, id >> 1) * 2 - 1) * 6;
    out.position = toClip((center + out.local * l.size) * info.scale, info);
    out.light = 0.85 + 0.15 * noise1(u.time * 4 + l.seed * 100);
    out.hue = l.seed;
    return out;
}

fragment float4 fireworksLanternFragment(FireworksLanternOut in [[stage_in]]) {
    float2 p = in.local;
    float3 tone = mix(float3(1, 0.62, 0.22), float3(1, 0.36, 0.3), step(0.72, in.hue));
    float box = boxDistance(p - float2(0, -1.1), float2(0.85, 1.05), 0.3);
    float body = saturate(0.5 - box * 3);
    float3 paper = tone * (0.75 + 0.5 * exp(-dot(p - float2(0, -0.7), p - float2(0, -0.7)) * 1.5)) * in.light;
    float below = p.y > 0 ? exp(-p.x * p.x * 1.4) * exp(-p.y * 0.75) * (0.55 + 0.45 * sin(p.y * 6)) : 0;
    float glow = 0.22 * exp(-length(p - float2(0, -1)) * 0.8) * saturate(1.5 - length(p) / 4);
    return float4(paper * body + tone * (glow + below * 0.5) * in.light, body);
}
