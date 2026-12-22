#include "FireCommon.h"

// What burns, and what stands around it, is painted once. Channels hold light, not color:
// red = surface facing the fire, green = how hot it glows, blue = ash or haze, alpha = cover.
// Must match FireScene.Bed.
struct FireBed {
    float level;     // height of the flames' foot, points from the top
    float fuel;      // 0 logs, 1 coals
    float seed;
};

// MARK: Logs

struct FireBedHit {
    float4 light;
    bool found;
};

static FireBedHit fireBedLog(float2 q, float2 middle, float reach, float thick, float turn, float seed) {
    float c = cos(turn), s = sin(turn);
    float2 d = q - middle;
    d = float2(d.x * c + d.y * s, -d.x * s + d.y * c);
    // Broken outline: bark flakes and a gentle bend.
    d.y += 0.5 * sin(d.x / reach * 2 + seed) + 0.3 * (noise1(d.x / 1.7 + seed * 9) - 0.5);
    float edge = thick * (1 + 0.12 * (noise1(d.x / 6 + seed * 3) - 0.5));
    if (abs(d.y) > edge || abs(d.x) > reach) { return { 0, false }; }

    float a = d.y / edge, round = sqrt(max(0.0, 1 - a * a));
    float side = d.x < 0 ? -1 : 1;
    float rim = thick * 0.42 * round;
    if (abs(d.x) > reach - rim && hash11(seed + side) > 0.35) {
        // Sawn end with growth rings.
        float r = length(float2((abs(d.x) - reach + rim * 0.5) / 0.42, d.y)) / thick;
        float rings = 0.6 + 0.4 * sin(r * 17 + noise2(d * 2 + seed) * 3);
        return { float4(0.34 + 0.36 * rings, 0.5 * smoothstep(0.75, 1.0, abs(a)) * hash11(seed + 7), 0.15, 1), true };
    }
    // Bark in long plates; charred wood breaks into blocks with fire in the cracks.
    float around = asin(clamp(a, -1.0, 1.0)) * thick;
    float2 bark = float2(d.x / 5.5, around / 1.0) + seed * 13;
    float plates = fbm(bark, 4);
    float2 block = float2(d.x / 2.7 + 0.8 * noise1(around * 1.3 + seed * 5), around / 1.35 + 0.6 * noise1(d.x / 3 + seed));
    float2 cell = abs(fract(block) - 0.5);
    float crack = smoothstep(0.33, 0.5, max(cell.x, cell.y) + 0.12 * (noise2(q * 2.7) - 0.5));
    float charred = smoothstep(0.28, 0.6, noise1(d.x / 12 + seed * 7) + 0.25 * a);
    float heat = crack * charred * (0.35 + 0.65 * noise2(q / 3.5 + seed)) + 0.35 * charred * smoothstep(0.55, 1.0, a);
    float light = (0.28 + 0.72 * saturate(0.25 - a * 0.85)) * (0.35 + 0.95 * plates) * (1 - 0.6 * crack * charred) * (1 - 0.45 * charred);
    float ash = smoothstep(0.52, 0.75, noise2(q / 2.2 + seed * 3)) * charred * smoothstep(0.2, -0.7, a);
    return { float4(light, heat, ash * 0.8, 1), true };
}

static float4 fireBedLogs(float2 q, constant FireBed &bed, float bottom) {
    float4 color = 0;
    // Ground: ash and earth.
    float ground = bottom - 1.6 - 1.1 * noise1(q.x / 19 + 2);
    if (q.y > ground) {
        float grit = noise2(q * 1.9);
        color = float4(0.25 + 0.4 * grit, 0.55 * smoothstep(0.66, 0.85, noise2(q * 1.1 + 40)), 0.7, 1);
    }
    for (int row = 0; row < 3; row++) {
        float gap = 27, cell = floor(q.x / gap + row * 0.37);
        for (int n = -1; n <= 1; n++) {
            float id = cell + n, seed = hash11(id * 1.71 + row * 37 + bed.seed);
            if ((row == 2 && seed > 0.7) || (row == 0 && seed > 0.62)) { continue; }
            float thick = 2.0 + 1.5 * hash11(seed * 91 + 1), reach = 12 + 11 * hash11(seed * 53);
            float x = (id + 0.5 - row * 0.37 + 0.5 * (hash11(seed * 37) - 0.5)) * gap;
            float lift = row == 0 ? 5.6 : row == 1 ? 2.4 : 0.3;
            float turn = (hash11(seed * 17 + 4) - 0.5) * (row == 0 ? 0.6 : row == 1 ? 0.4 : 0.14);
            FireBedHit hit = fireBedLog(q, float2(x, bottom - lift - thick * 0.8), reach, thick, turn, seed * 20 + row);
            if (hit.found) {
                color = hit.light;
                if (row == 0) { color.r *= 0.6; }
            }
        }
    }
    return color;
}

// MARK: Coals

// Lumps in rows, the nearest in front. The deeper between them, the hotter.
static float4 fireBedCoals(float2 q, constant FireBed &bed, float bottom) {
    float mound = bottom - bed.level;
    float skyline = bed.level + mound * 0.45 * (1 - noise1(q.x / 34 + 5)) - 0.4;
    float4 color = q.y > skyline + 1.5 ? float4(0.05, 1.0, 0, 1) : 0;
    for (int row = 0; row < 4; row++) {
        float gap = 5.4 + row * 1.1, cell = floor(q.x / gap);
        for (int n = -1; n <= 1; n++) {
            float2 r = hash22(float2(cell + n, row * 7 + bed.seed));
            float2 r2 = hash22(float2(cell + n + 0.5, row * 7 + 31));
            float x = (cell + n + 0.5 + 0.6 * (r.x - 0.5)) * gap;
            float y = skyline + 1.3 + (bottom - skyline) * float(row) / 3.3 + (r.y - 0.5) * 1.8;
            float2 d = (q - float2(x, y)) / (float2(3.3, 2.5) * (0.72 + 0.6 * r2.x) * (0.85 + row * 0.09));
            float turn = r2.y * 3;
            d = float2(d.x * cos(turn) - d.y * sin(turn), d.x * sin(turn) + d.y * cos(turn));
            // Rounded, chipped blocks.
            float shape = pow(pow(abs(d.x), 2.7) + pow(abs(d.y), 2.7), 1 / 2.7) + 0.22 * (noise2(d * 2.3 + r * 40) - 0.5);
            if (shape > 1) { continue; }
            float grain = fbm(q * 1.1 + r * 60, 3);
            float vein = pow(1 - abs(noise2(q * 0.85 + r * 90) * 2 - 1), 5.0);
            float top = saturate(0.6 - (q.y - y) / 4.0);
            float heat = smoothstep(0.72, 1.0, shape) * 0.6 + vein * 0.5 * r2.x + 0.35 * smoothstep(0.6, 0.0, top);
            color = float4((0.2 + 0.8 * top) * (0.4 + 0.9 * grain) * (1 - 0.5 * shape * shape), heat * (0.45 + 0.8 * r.y), smoothstep(0.45, 0.8, grain + 0.3 * top) * top, 1);
        }
    }
    return color;
}

fragment float4 fireBedBake(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant FireBed &bed [[buffer(1)]]) {
    float4 sum = 0;
    float bottom = info.size.y / info.scale;
    for (int i = 0; i < 9; i++) {
        float2 q = (pixelAt(in.position, info) + (float2(i % 3, i / 3) - 1) / 3) / info.scale;
        sum += bed.fuel < 0.5 ? fireBedLogs(q, bed, bottom) : fireBedCoals(q, bed, bottom);
    }
    return sum / 9;
}

fragment float4 fireBed(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant FireUniforms &u [[buffer(1)]],
                        texture2d<float> noise [[texture(0)]], texture2d<float> bed [[texture(1)]]) {
    float2 p = pixelAt(in.position, info);
    if (fireHidden(p.x, info)) { return 0; }
    float4 baked = bed.read(uint2(p));
    if (baked.a <= 0) { return 0; }
    float2 q = p / info.scale;
    float light = fireLight(q.x, fireVigor(q.x, u), u) * (u.height > 0 ? 1 : 0.45);
    float bottom = info.size.y / info.scale;
    // Heat wanders through the bed like breath.
    float breath = fireNoise(noise, float2(q.x / 17 + u.time * 0.05, q.y / 12 - u.time * 0.09)).x;
    float pulse = smoothstep(0.28, 0.72, breath) * (0.75 + 0.25 * sin(u.time * 0.9 + q.x / 60));
    float near = exp(-pow((p.x - info.pointer.x) / (24 * info.scale), 2.0)) * u.stir;
    float glow = baked.g * (0.12 + 1.25 * pulse + 0.7 * near) * u.heat;

    float3 surface = mix(float3(0.16, 0.10, 0.07), float3(0.42, 0.39, 0.38), baked.b);
    float down = saturate((q.y - u.bed) / max(bottom - u.bed, 1.0));
    float3 color = surface * baked.r * (u.night.rgb * 1.6 + 0.03 + mix(u.middle.rgb, u.core.rgb, 0.2) * light * (u.height > 0 ? 3.4 : 1.5) * (1 - 0.6 * down));
    float3 ember = mix(u.edge.rgb * 0.8, u.middle.rgb, smoothstep(0.15, 0.6, glow));
    ember = mix(ember, u.core.rgb, smoothstep(0.75, 1.35, glow));
    color += ember * saturate(glow * 1.5) * 1.05;
    return dithered(float4(min(color, 1.0) * saturate(baked.a), baked.a), p);
}

// MARK: Backdrop

// A clearing at night: trunks at three distances, shrubs and stones that the fire picks out.
fragment float4 fireBackdropBake(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant FireBed &bed [[buffer(1)]]) {
    float4 sum = 0;
    for (int i = 0; i < 4; i++) {
        float2 q = (pixelAt(in.position, info) + float2(i % 2, i / 2) * 0.5 - 0.25) / info.scale;
        float4 color = 0;
        for (int row = 0; row < 3; row++) {
            float gap = row == 0 ? 8.5 : row == 1 ? 21 : 62, wide = row == 0 ? 1.0 : row == 1 ? 2.1 : 4.4;
            float cell = floor(q.x / gap);
            for (int n = -1; n <= 1; n++) {
                float seed = hash11((cell + n) * 1.9 + row * 61);
                if (seed > 0.72) { continue; }
                float lean = (hash11(seed * 71) - 0.5) * 0.16;
                float x = q.x - (cell + n + 0.5 + 0.7 * (hash11(seed * 33) - 0.5)) * gap - lean * (q.y - 20);
                float w = wide * (0.55 + 0.7 * hash11(seed * 19)) * (1 + 0.35 * smoothstep(20.0, 38.0, q.y)) + 0.25 * (noise1(q.y / 2 + seed * 50) - 0.5) * wide;
                // Bare branches, a few per trunk.
                float hang = q.y / 7 + seed * 9, branch = fract(hang);
                float side = hash11(floor(hang) + seed * 40) < 0.5 ? -1 : 1;
                float twig = x * side - w * 0.5;
                bool isTwig = twig > 0 && twig < wide * 3.4 && abs((branch - 0.6) * 7 + twig * 0.62) < 0.10 * wide * (1.6 - twig / (wide * 3.4)) + 0.14 && q.y < 30;
                if (abs(x) > w * 0.5 && !isTwig) { continue; }
                float a = saturate(abs(x) / (w * 0.5));
                float bark = 0.45 + 0.9 * noise2(float2(x * 2.6 / sqrt(wide), q.y / 3.2) + seed * 80);
                float lit = isTwig && abs(x) > w * 0.5 ? 0.5 : (0.35 + 0.65 * sqrt(1 - a * a)) * bark;
                color = float4(lit * (row == 0 ? 0.35 : row == 1 ? 0.65 : 0.95), 0, 1 - row * 0.45, 1);
            }
        }
        // Undergrowth.
        float bush = bed.level - 2.5 - 5.5 * pow(noise1(q.x / 23 + 14), 2.0) - 1.6 * noise1(q.x / 2.1) - 0.8 * noise1(q.x / 0.8);
        if (q.y > bush) { color = float4(0.12 + 0.75 * noise2(q * float2(1.6, 1.1)) * smoothstep(5.0, 0.0, q.y - bush), 0, 0.35, 1); }
        sum += color;
    }
    return sum / 4;
}

fragment float4 fireBackdrop(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant FireUniforms &u [[buffer(1)]],
                             texture2d<float> noise [[texture(0)]], texture2d<float> trees [[texture(1)]]) {
    float2 p = pixelAt(in.position, info), q = p / info.scale;
    if (fireHidden(p.x, info)) { return 0; }
    float high = u.bed - q.y, light = fireLight(q.x, fireVigor(q.x, u), u) * (u.fuel == 1 && u.height <= 0 ? 0.55 : 1);
    float haze = fireNoise(noise, float2(q.x / 60 + u.time * 0.01, q.y / 30)).y;
    float3 warm = mix(u.edge.rgb, u.middle.rgb, 0.55);
    float3 color = u.night.rgb * (0.7 + 0.5 * saturate(high / 34)) + warm * light * u.glow * exp(-max(high, 0.0) / 17) * 0.2 * (0.6 + 0.8 * haze);
    if (u.fuel == 3) {
        // More candles far behind, out of focus.
        float2 cell = floor(float2(q.x / 31, q.y / 17)), r = hash22(cell + 9);
        float2 d = q - (cell + 0.32 + 0.36 * r) * float2(31, 17);
        float size = 2.2 + 3.2 * hash21(cell + 50), off = length(d);
        float beat = 0.7 + 0.3 * noise1(u.flicker * 1.3 + r.x * 90);
        float disc = smoothstep(size + 0.6, size - 0.6, off) * (0.55 + 0.45 * smoothstep(size * 0.5, size, off));
        color += warm * disc * beat * 0.13 * u.glow * step(hash21(cell + 4), 0.6);
    }
    if (u.backdrop > 1.5) {
        float4 baked = trees.read(uint2(p));
        float far = baked.a > 0 ? baked.b / baked.a : 0;
        float3 tree = u.night.rgb * 0.5 * baked.a + warm * baked.r * light * u.glow * (1.7 * exp(-max(high, 0.0) / 14) + 0.10);
        tree = mix(tree, color * baked.a, far * 0.5);
        color = tree + color * (1 - baked.a);
    }
    color = mix(color, float3(0.80, 0.75, 0.73) + 0.5 * color, u.daylight);
    return dithered(float4(min(color, 1.0), 1), p);
}
