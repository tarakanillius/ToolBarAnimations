#include "../../Rendering/Common.h"

// Must match CityScene.Uniforms.
struct CityUniforms {
    float4 zenith, horizon, haze;
    float4 ambient, key;
    float4 warm, cool, lamp;
    float4 orb;         // sun or moon: x, y, radius, 1 for the moon
    float4 plane;       // x, y, direction, brightness of its trail
    float4 meteor;      // x, y, direction, brightness
    float4 train;       // left end, right end, direction, unused
    float2 river;
    float road;         // top of the road
    float unit;
    float lit;          // share of windows that are on
    float pace;         // how often windows switch
    float schedule;     // sum of `pace` over time
    float lamps, stars, clouds, cloudDrift, fog, wet, snow;
    float flash;        // lightning
    float exposure;
    float lift;         // fades toward paper white behind a light menu bar
};

// Pictures in the sheet: walls and lights of the far, middle and near row.
constant uint cityFar = 0, cityMiddle = 2, cityNear = 4;

static uint2 cityPixel(float2 p, constant FrameInfo &info) {
    return uint2(clamp(p, 0, info.size - 1));
}

// MARK: Windows

constant float3 cityFilmFirst[5] = { float3(0.05, 0.12, 0.4), float3(0.35, 0.03, 0.28), float3(0.02, 0.2, 0.26), float3(0.3, 0.07, 0.03), float3(0.14, 0.06, 0.36) };
constant float3 cityFilmSecond[5] = { float3(0.3, 0.85, 1), float3(1, 0.5, 0.35), float3(0.5, 1, 0.78), float3(1, 0.75, 0.4), float3(0.95, 0.45, 0.9) };

static float3 cityWindows(float4 texel, float2 p, float detail, constant FrameInfo &info, constant CityUniforms &u) {
    int kind = int(texel.r * 255 + 0.5);
    float id = floor(texel.g * 255 + 0.5) + floor(texel.a * 255 + 0.5) * 256;
    float tone = texel.b;
    float3 color = mix(u.warm.rgb, u.cool.rgb, smoothstep(0.55, 0.8, tone));
    color *= 0.8 + 0.4 * fract(tone * 7.3);

    if (kind > 230) {
        // Every window follows its own slow schedule and fades like a real lamp.
        float r = hash11(id * 0.618), rhythm = u.schedule * (0.5 + r) + r * 97;
        float slot = floor(rhythm), into = saturate((rhythm - slot) / max(0.0001, u.pace) * 2.5);
        float near = saturate(1 - distance(p, info.pointer) / (75 * u.unit));
        float share = max(u.lit, near * 1.4 * step(0.01, u.lit + near));
        float now = step(hash21(float2(id, slot)), share), before = step(hash21(float2(id, slot - 1)), share);
        float on = mix(before, now, into);
        // A television somewhere in the room.
        if (tone > 0.93) { color = u.cool.rgb * (0.5 + 0.5 * noise1(info.time * 5 + r * 300)); }
        return color * on * (0.38 + 0.62 * fract(r * 13.7)) * (0.86 + 0.28 * hash21(floor(p)));
    }
    float evening = saturate(u.lamps + 0.25);
    if (kind > 170) { return color * evening * (0.7 + 0.3 * hash11(floor(p.x / (3 * u.unit)) + id)); }
    if (kind > 120) {
        // Light walls play slow abstract films in two colors of their own.
        float2 q = floor(p / (1.4 * u.unit)), k = float2(hash11(id), hash11(id + 5));
        int pair = int(k.x * 5);
        float3 first = cityFilmFirst[pair], second = cityFilmSecond[pair];
        float part = fract(info.time * 0.045 + k.y), wave;
        if (part < 0.34) {
            wave = sin(q.x * 0.22 + info.time * 0.9 + sin(q.y * 0.5 + info.time * 0.5)) * 0.5 + 0.5;
        } else if (part < 0.67) {
            float2 c = q - float2(floor(p.x / (60 * u.unit)) * 43 + 21, 24);
            wave = 0.5 + 0.5 * sin(length(c) * 0.55 - info.time * 1.4);
        } else {
            wave = step(hash21(float2(q.x, floor(info.time * 0.8))), 0.55) * step(fract(q.y * 0.5), 0.6) * (0.4 + 0.6 * noise1(q.x * 0.6 + info.time));
        }
        float3 film = mix(first, second, wave);
        return film * (0.4 + 0.6 * u.lamps) * 0.8;
    }
    if (kind > 80) { return mix(u.lamp.rgb, u.cool.rgb, step(0.5, tone)) * evening * 0.9; }
    if (kind > 40) { return u.lamp.rgb * evening * (1.35 + 0.3 * sin(info.time * 2 + id * 1.7)); }
    return 0;
}

// MARK: Rows of buildings

// Depth is 0 for the front row and 1 for the horizon.
static float4 cityRow(texture2d_array<float> sheet, uint row, float2 p, float depth, constant FrameInfo &info, constant CityUniforms &u) {
    uint2 at = cityPixel(p, info);
    float4 wall = sheet.read(at, row, 0);
    if (wall.a < 0.01) { return 0; }
    float3 color = wall.rgb;
    float height = saturate((u.road - p.y) / (50 * u.unit));

    // Roofs and ledges catch the light of the sky; snow settles on them.
    float above = p.y < 1 ? 1 : sheet.read(cityPixel(p - float2(0, 1), info), row, 0).a;
    float edge = saturate(wall.a - above);
    if (u.snow > 0) {
        float drift = sheet.read(cityPixel(p - float2(0, 1.6 * u.unit), info), row, 0).a;
        color = mix(color, wall.a * float3(2.3, 2.1, 1.7), max(edge, saturate(wall.a - drift)) * u.snow);
    }
    float side = clamp((u.orb.x - p.x) / (900 * u.unit), -1.0, 1.0);
    float3 light = u.ambient.rgb * (0.95 + 0.4 * height) + u.key.rgb * 0.42 * (0.35 + 0.65 * height) * (0.8 + 0.2 * side);
    color = color * light + edge * u.key.rgb * 0.34 * wall.a + u.flash * wall.rgb * 0.8;

    // Street light washes up the lower floors.
    float street = u.lamps * exp(-max(0.0, u.road - p.y) / (14 * u.unit));
    if (street > 0.02 && depth < 0.5) { color += wall.rgb * u.lamp.rgb * street * (depth < 0.1 ? 1.25 : 0.7) * (0.5 + 0.7 * noise1(p.x / (34 * u.unit))); }

    float4 lights = sheet.read(at, row + 1, 0);
    float3 glow = 0;
    if (lights.r > 0) {
        // Dark glass mirrors the sky a little.
        color = mix(color, u.horizon.rgb * 0.5 * wall.a, 0.28);
        glow = cityWindows(lights, p, 1 - depth, info, u);
        color = color * (1 - 0.6 * saturate(dot(glow, 0.4))) + glow * (1 - depth * 0.55);
    }
    float haze = saturate(depth * (0.45 + 0.5 * u.fog) + u.fog * depth * (1 - height) * 0.6);
    color = mix(color, u.haze.rgb * wall.a, haze);
    return float4(color, wall.a);
}

static float4 cityTrain(float2 p, constant CityUniforms &u) {
    float2 q = float2(p.x - u.train.x, p.y - 42.4 * u.unit) / u.unit;
    float length = (u.train.y - u.train.x) / u.unit;
    if (q.y < 0 || q.y > 9.2 || q.x < 0 || q.x > length) { return 0; }
    float car = fmod(q.x, 62.0), index = floor(q.x / 62);
    float gap = smoothstep(0.0, 0.8, car) * smoothstep(61.0, 60.2, car);
    float ends = min(q.x, length - q.x);
    if (ends < 3 && q.y < 3 - ends) { return 0; }
    float3 color = mix(float3(0.62, 0.65, 0.7), float3(0.35, 0.38, 0.43), q.y / 9.2) * (u.ambient.rgb + u.key.rgb * 0.4);
    if (q.y > 5.8 && q.y < 7.0) { color = float3(0.7, 0.16, 0.13) * (u.ambient.rgb * 1.5 + 0.1); }
    if (q.y > 8) { color *= 0.3; }
    float pane = fmod(car - 3.0, 7.0);
    float glass = q.y > 2 && q.y < 5.4 && car > 3 && car < 59 && pane < 5.2;
    float rider = step(0.45, hash21(float2(floor((car - 3) / 7), index))) * step(length_squared(float2(pane - 2.6 - hash11(index + car - pane) * 0.6, (q.y - 4.8) * 0.8)), 1.1);
    color = mix(color, float3(1, 0.88, 0.66) * (0.9 - 0.7 * rider), glass * (0.35 + 0.65 * u.lamps));
    return float4(color * gap, 1) * (gap > 0.1 ? 1.0 : 0.55);
}

// MARK: Sky

static float3 citySky(float2 p, constant FrameInfo &info, constant CityUniforms &u) {
    float2 q = p / u.unit;
    float t = saturate(p.y / u.road);
    float3 color = mix(u.zenith.rgb, u.horizon.rgb, pow(t, 1.25));
    float2 toOrb = (p - u.orb.xy) / u.unit;
    float far = length(toOrb * float2(0.55, 1)), radius = u.orb.z / u.unit;
    color += u.key.rgb * (exp(-far / 13) * 0.35 + exp(-far / 55) * 0.18);

    if (u.stars > 0) {
        float2 cell = floor(q / 6), offset = hash22(cell) * 5 + 0.5, d = q - cell * 6 - offset;
        float size = hash21(cell + 9);
        float star = saturate(1.1 - length(d) * (2.4 - size)) * step(0.62, hash21(cell + 3));
        color += star * u.stars * (1 - t) * (0.35 + 0.65 * size) * (0.75 + 0.25 * sin(info.time * (1 + 2 * size) + size * 40)) * mix(float3(0.75, 0.85, 1), float3(1, 0.9, 0.75), step(0.8, size));
    }
    float disc = saturate((radius - length(toOrb)) * u.unit + 0.5);
    if (disc > 0) {
        float3 face = 1;
        if (u.orb.w > 0.5) {
            float sea = noise2(toOrb * 0.42 + 40) * 0.6 + noise2(toOrb * 0.95 + 11) * 0.4;
            face = float3(0.98, 0.96, 0.88) * (1 - 0.34 * smoothstep(0.42, 0.7, sea)) * (0.86 + 0.14 * saturate(1 - length(toOrb) / radius));
        } else {
            face = min(u.key.rgb * 1.3 + 0.25, 1.0);
        }
        color = mix(color, face, disc);
    }
    if (u.plane.w > 0) {
        float2 d = (p - u.plane.xy) / u.unit * float2(u.plane.z, 1);
        float trail = d.x < 0 && d.x > -150 ? exp(-d.y * d.y * (3.2 + d.x * 0.018)) * exp(d.x / 60) * u.plane.w : 0;
        color += trail * (u.horizon.rgb * 0.3 + u.key.rgb * 0.25);
        float body = saturate(1.4 - max(abs(d.x) * 0.45, abs(d.y) * 1.8));
        color = mix(color, u.ambient.rgb * 0.9 + 0.1, body * 0.8);
        float strobe = pow(saturate(sin(info.time * 5.2)), 24.0), beat = step(0.0, sin(info.time * 2.6));
        color += float3(1) * strobe * saturate(1.6 - length(d)) + float3(1, 0.12, 0.08) * beat * saturate(1.5 - length(d - float2(-2.6, 0))) + float3(0.1, 1, 0.3) * (1 - beat) * 0.6 * saturate(1.3 - length(d - float2(2.2, 0.4)));
    }
    if (u.meteor.w > 0) {
        float2 d = (p - u.meteor.xy) / u.unit, along = normalize(float2(u.meteor.z, 0.32));
        float back = -dot(d, along), side = abs(d.x * along.y - d.y * along.x);
        if (back > -1 && back < 46) { color += float3(0.85, 0.93, 1) * saturate(1.1 - side * (1 + back * 0.02)) * exp(-max(back, 0.0) / 13) * u.meteor.w; }
    }
    if (u.clouds > 0 && t < 0.84) {
        float2 c = float2(q.x / 74 - u.cloudDrift, q.y / 17);
        float shape = fbm(c, 3) * 1.07 + (noise1(c.x * 0.31 + 7) - 0.5) * 0.5;
        float density = smoothstep(0.78 - 0.56 * u.clouds, 1.02 - 0.42 * u.clouds, shape);
        if (density > 0.01) {
            float2 toward = normalize(float2(u.orb.x - p.x, (u.orb.y - p.y) * 3) + 0.01) * float2(0.16, 0.3);
            float lit = saturate((shape - noise2((c + toward) * 1.3) * 0.8) * 2.2 + 0.25);
            float3 cloud = mix(u.haze.rgb * 0.72, u.horizon.rgb * 0.75 + u.key.rgb * 0.32, lit);
            cloud += u.lamp.rgb * u.lamps * 0.05 * t + u.flash * (0.4 + 0.6 * lit);
            color = mix(color, cloud, density * 0.86 * smoothstep(0.84, 0.64, t));
        }
    }
    color += u.flash * 0.12;
    return mix(color, u.haze.rgb, u.fog * t * t * 0.65);
}

// MARK: Composition

static float cityMist(float2 p, constant FrameInfo &info, constant CityUniforms &u) {
    if (u.fog < 0.05) { return 0; }
    float2 q = p / u.unit;
    float low = saturate((q.y - 14) / 50);
    return u.fog * low * smoothstep(0.25, 0.85, noise2(float2(q.x / 85 - info.time * 0.03, q.y / 21)));
}

static float3 cityBehind(texture2d_array<float> sheet, float2 p, constant FrameInfo &info, constant CityUniforms &u) {
    float4 far = cityRow(sheet, cityFar, p, 0.72, info, u);
    if (far.a > 0.99) { return far.rgb; }
    return far.rgb + citySky(p, info, u) * (1 - far.a);
}

static float3 cityScape(texture2d_array<float> sheet, float2 p, float mist, constant FrameInfo &info, constant CityUniforms &u) {
    float4 color = cityRow(sheet, cityNear, p, 0, info, u);
    if (color.a > 0.99) { return color.rgb; }
    color = over(color, cityTrain(p, u));
    if (color.a > 0.99) { return color.rgb; }
    float4 middle = cityRow(sheet, cityMiddle, p, 0.34, info, u);
    middle.rgb = mix(middle.rgb, u.haze.rgb * middle.a, 0.6 * mist);
    color = over(color, middle);
    if (color.a > 0.99) { return color.rgb; }

    float shore = 55 * u.unit;
    float3 behind;
    if (p.x > u.river.x - 40 * u.unit && p.x < u.river.y + 40 * u.unit && p.y > shore) {
        // The river mirrors the far bank in broken streaks.
        float k = p.y - shore;
        float ripple = noise2(float2(p.x / (9 * u.unit), k / (0.9 * u.unit) - info.time * 0.9)) - 0.5;
        behind = cityBehind(sheet, float2(p.x + ripple * (2 + k) * 1.4, shore - 2 - k * 4.2), info, u) * 0.85;
        behind += (u.horizon.rgb + u.key.rgb) * 0.22 * (1 - 0.8 * u.fog) * smoothstep(0.2, 0.45, ripple) + u.lamp.rgb * u.lamps * 0.35 * smoothstep(0.25, 0.42, noise2(float2(p.x / (2.6 * u.unit), k * 0.8 - info.time * 1.3)) - 0.42) * noise1(p.x / (22 * u.unit));
    } else {
        behind = cityBehind(sheet, p, info, u);
    }
    behind = mix(behind, u.haze.rgb, 0.8 * mist);
    return color.rgb + behind * (1 - color.a);
}

fragment float4 cityFrame(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant CityUniforms &u [[buffer(1)]],
                          texture2d_array<float> sheet [[texture(0)]]) {
    float2 p = pixelAt(in.position, info);
    // Nobody sees what is behind the camera housing.
    if (p.x > info.notch.x + 2 && p.x < info.notch.y - 2) { return 0; }
    float mist = cityMist(p, info, u);
    float3 color;
    if (p.y < u.road) {
        color = cityScape(sheet, p, mist, info, u);
    } else {
        float2 q = p / u.unit;
        float k = (p.y - u.road) / u.unit;
        float grain = hash21(floor(p));
        float3 asphalt = float3(0.115, 0.118, 0.13) * (0.9 + 0.2 * grain) + 0.03 * noise2(float2(q.x / 30, q.y / 3));
        asphalt = mix(asphalt, float3(0.75, 0.8, 0.88) * (0.75 + 0.25 * noise2(float2(q.x / 9, q.y / 1.5))), u.snow * 0.55 * (0.4 + 0.6 * noise2(float2(q.x / 24, q.y * 0.55))));
        // Lane marks in the middle of the road.
        float mark = cover((abs(k - 5.4) - 0.35) * u.unit) * step(fract(q.x / 15), 0.5);
        asphalt = mix(asphalt, float3(0.7, 0.66, 0.5), mark * 0.7);
        color = asphalt * (u.ambient.rgb + u.key.rgb * 0.45);
        color += asphalt * u.lamp.rgb * u.lamps * (0.65 + 0.5 * noise1(p.x / (34 * u.unit)));

        // Reflections: a faint sheen when dry, long broken streaks when wet.
        float puddle = u.wet * smoothstep(0.2, 0.62, noise2(float2(q.x / 26, q.y / 5 + 3)) + 0.18);
        float ripple = noise2(float2(q.x / 5, k * 0.75 + info.time * 1.4 * u.wet)) - 0.5;
        float2 mirrored = float2(p.x + ripple * (1 + k) * 1.5 * u.unit, u.road - 2 * u.unit - k * 3.4 * u.unit);
        float3 image = cityRow(sheet, cityNear, mirrored, 0, info, u).rgb;
        image = 0.5 * (image + cityRow(sheet, cityNear, mirrored - float2(0, 3 * u.unit), 0, info, u).rgb);
        color = mix(color, image * 1.15 + u.horizon.rgb * 0.10, 0.06 + 0.24 * u.wet + 0.42 * puddle);
    }
    color = mix(color, u.haze.rgb + u.lamp.rgb * u.lamps * 0.06, (0.2 + 0.45 * u.fog * u.fog) * mist);
    color *= u.exposure;
    color = mix(color, float3(0.96, 0.97, 0.98), u.lift);
    return dithered(float4(saturate(color), 1), p);
}

// MARK: Rain and snow

// Must match CityScene.Fall.
struct CityFall {
    float4 color;
    float unit, slant, speed, road;
    int isSnow;
};

struct CityDropOut {
    float4 position [[position]];
    float2 local;
    float4 color [[flat]];
    int isSnow [[flat]];
};

vertex CityDropOut cityDropVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]], constant CityFall &u [[buffer(1)]]) {
    float2 r = hash22(float2(instance, 3)), s = hash22(float2(instance, 71));
    float near = s.x * s.x, tall = info.size.y + 20 * u.unit;
    float speed = (u.isSnow ? 13 + 16 * near : 190 + 150 * near) * u.speed * u.unit;
    float fall = r.y * tall + info.time * speed, turn = floor(fall / tall);
    float y = fall - turn * tall - 10 * u.unit;
    float x = fract(r.x + hash11(turn + instance * 0.37)) * (info.size.x + 60 * u.unit) - 30 * u.unit + y * u.slant;
    float2 corner = float2(id & 1, id >> 1) * 2 - 1;
    CityDropOut out;
    out.isSnow = u.isSnow;
    out.local = corner;
    float2 position;
    if (u.isSnow) {
        x += sin(info.time * (0.6 + s.y) + instance) * 5 * u.unit;
        position = float2(x, y) + corner * (0.6 + 1.5 * near) * u.unit;
        out.color = u.color * (0.45 + 0.5 * near);
    } else {
        // Drops end on the road in a small splash.
        float ground = u.road + s.y * (info.size.y - u.road);
        if (y > ground) {
            float age = (y - ground) / (10 * u.unit);
            position = float2(x, ground) + corner * float2(1 + 2.4 * age, 0.5 + 0.3 * age) * u.unit;
            out.color = age < 1 ? u.color * 0.5 * (1 - age) : 0;
        } else {
            float2 along = normalize(float2(u.slant, 1)), across = float2(along.y, -along.x);
            position = float2(x, y) + along * corner.y * (3.5 + 5 * near) * u.unit + across * corner.x * (0.3 + 0.3 * near) * u.unit;
            out.color = u.color * (0.3 + 0.4 * near);
        }
    }
    out.position = toClip(position, info);
    return out;
}

fragment float4 cityDrop(CityDropOut in [[stage_in]]) {
    float fade = in.isSnow ? saturate(1.15 - length(in.local)) : saturate(1 - abs(in.local.y)) * 1.4;
    return in.color * fade;
}
