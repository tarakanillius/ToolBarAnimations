#include "TrainWorld.h"

// MARK: Sky

static float3 trainSky(float2 p, constant FrameInfo &info, constant TrainWorld &w) {
    float2 q = p / w.unit;
    float t = saturate(q.y / 58);
    float3 color = mix(w.zenith.rgb, w.horizon.rgb, pow(t, 1.2));
    float2 toOrb = q - w.orb.xy / w.unit;
    float far = length(toOrb * float2(0.5, 1));
    color += w.key.rgb * (exp(-far / 11) * 0.4 + exp(-far / 60) * 0.2);

    if (w.stars > 0) {
        float2 cell = floor(q / 6), d = q - cell * 6 - hash22(cell) * 5 - 0.5;
        float size = hash21(cell + 9);
        color += saturate(1.1 - length(d) * (2.5 - size)) * step(0.55, hash21(cell + 3)) * w.stars * (1 - t) * (0.3 + 0.7 * size)
            * (0.75 + 0.25 * sin(info.time * (1 + 2 * size) + size * 40)) * mix(float3(0.75, 0.86, 1), float3(1, 0.88, 0.72), step(0.8, size));
    }
    if (w.aurora > 0) {
        // Curtains: bright lower hems that fade upward, folded by slow noise.
        float fold = noise1(q.x / 150 + info.time * 0.02) * 26 + noise1(q.x / 47 - info.time * 0.045) * 9;
        float hem = 12 + fold - q.y;
        float rays = 0.45 + 0.55 * noise1(q.x / 5.5 + fold * 0.35 + info.time * 0.22);
        float curtain = smoothstep(-2.5, 1.5, hem) * exp(-max(hem, 0.0) / 13) * rays * smoothstep(0.25, 0.7, noise1(q.x / 210 - info.time * 0.012 + 40));
        color += mix(float3(0.12, 0.85, 0.5), float3(0.5, 0.25, 0.9), saturate(hem / 24)) * curtain * w.aurora * 0.6;
    }
    float disc = saturate((w.orb.z - length(toOrb)) * w.unit + 0.5);
    if (disc > 0) {
        // Dimming the day for the menu text must not dim the sun.
        float3 face = min(mix(w.key.rgb, float3(1, 0.92, 0.72), 0.6) * 1.05, 1.0) / w.exposure;
        if (w.orb.w > 0.5) { face = float3(0.97, 0.96, 0.9) * (1 - 0.3 * smoothstep(0.42, 0.7, noise2(toOrb * 0.42 + 40) * 0.6 + noise2(toOrb * 0.95 + 11) * 0.4)); }
        color = mix(color, face, disc);
    }
    if (w.meteor.z > 0) {
        float2 d = (p - w.meteor.xy) / w.unit, along = normalize(float2(-1, 0.3));
        float back = -dot(d, along), side = abs(d.x * along.y - d.y * along.x);
        if (back > -1 && back < 46) { color += float3(0.85, 0.93, 1) * saturate(1.1 - side) * exp(-max(back, 0.0) / 13) * w.meteor.z; }
    }
    if (w.clouds > 0 && t < 0.86) {
        float2 c = float2((q.x + w.scroll2.z) / 82, q.y / 15);
        float shape = fbm(c, 3) * 1.07 + (noise1(c.x * 0.29 + 3) - 0.5) * 0.5;
        float density = smoothstep(0.76 - 0.5 * w.clouds, 1.0 - 0.4 * w.clouds, shape);
        if (density > 0.01) {
            float2 toward = normalize(float2(-toOrb.x, -toOrb.y * 3 - 20)) * float2(0.16, 0.34);
            float lit = saturate((shape - noise2((c + toward) * 1.3) * 0.8) * 2.4 + 0.2);
            float3 cloud = mix(mix(w.haze.rgb, w.zenith.rgb, 0.35), w.horizon.rgb * 0.62 + w.key.rgb * 0.42, lit);
            color = mix(color, cloud, density * (0.55 + 0.35 * lit) * smoothstep(0.86, 0.68, t));
        }
    }
    return mix(color, w.haze.rgb, t * t * 0.3);
}

fragment float4 trainSkyFragment(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant TrainWorld &w [[buffer(1)]]) {
    float2 p = in.position.xy;
    // Land or water always covers the lower part.
    if (p.y > (trainShore + 4) * w.unit || trainIsHidden(p.x, info)) { return 0; }
    return trainFinish(trainSky(p, info, w), 1, p, w);
}

// MARK: Water

struct TrainQuad {
    float4 position [[position]];
    float2 place;           // units from the left end of the object, units from the top
    float size [[flat]];    // length in units
};

vertex TrainQuad trainWaterVertex(uint id [[vertex_id]], constant FrameInfo &info [[buffer(0)]], constant TrainWorld &w [[buffer(1)]]) {
    TrainQuad out;
    float2 p = float2((id & 1) * info.size.x, ((id >> 1) ? 69 : trainShore) * w.unit);
    out.position = toClip(p, info);
    out.place = p / w.unit;
    out.size = 0;
    return out;
}

fragment float4 trainWater(TrainQuad in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant TrainWorld &w [[buffer(1)]]) {
    if (trainIsHidden(in.position.x, info)) { return 0; }
    float2 q = in.place;
    float k = q.y - trainShore, x = q.x + w.scroll.y + (w.scroll.z - w.scroll.y) * saturate(k / 14);
    // Waves are flat lines near the horizon and grow toward the viewer.
    float grain = 0.55 + k * 0.24;
    float wave = noise2(float2(x / (11 * grain) + info.time * 0.12, k * 2.4 / grain - info.time * 0.55));
    float fine = noise2(float2(x / (3.4 * grain) - info.time * 0.3, k * 5.5 / grain + info.time * 0.7));
    float3 sky = mix(w.horizon.rgb, w.zenith.rgb, saturate(0.12 + k / 15 + (wave - 0.5) * 0.35));
    float3 color = mix(sky * 0.82, float3(0.06, 0.20, 0.26) * (w.ambient.rgb * 1.2 + w.key.rgb * 0.7), 0.3 + 0.2 * saturate(k / 10));
    // Land on the far side throws a dark reflection.
    color *= 1 - 0.3 * exp(-k / 2.6) * saturate(w.mountains * 2);
    float path = exp(-abs(q.x - w.orb.x / w.unit) / (16 + k * 5));
    float glint = smoothstep(0.62, 0.86, fine * 0.65 + wave * 0.45);
    color += w.key.rgb * glint * (0.1 + 0.95 * path) + w.horizon.rgb * 0.16 * smoothstep(0.7, 0.8, wave);
    color = mix(color, w.haze.rgb, 0.4 * exp(-k / 1.6));
    return trainFinish(color, 1, in.position.xy, w);
}

// MARK: Land

struct TrainLandOut {
    float4 position [[position]];
    float world;            // units along the layer
    float depth;            // pixels below the surface
    float slope;
    float3 broad;           // slow noise that differs per layer
    int layer [[flat]];
};

// A strip of columns; the surface is worked out per column, not per pixel.
vertex TrainLandOut trainLandVertex(uint id [[vertex_id]], constant FrameInfo &info [[buffer(0)]], constant TrainWorld &w [[buffer(1)]]) {
    int layer = w.layer;
    float step = layer == 4 ? 1.0 : layer == 0 ? 2.0 : 4.0;
    float offset = layer < 4 ? w.scroll[layer] : w.scroll2.y;
    // Columns stay fixed to the land, so its outline does not shimmer while it passes.
    float first = floor(offset / step) * step, world = first + float(id >> 1) * step;
    float height = trainHeight(layer, world, w), top = (trainBase(layer) - height) * w.unit;
    float x = (world - offset) * w.unit;
    float slope = (trainHeight(layer, world + 2, w) - trainHeight(layer, world - 2, w)) / 4;
    if (layer == 3) {
        // The ground gives way to a river under bridges.
        for (int i = 0; i < 2; i++) {
            float4 b = w.bridges[i];
            float inside = min(x - b.x, b.y - x) / w.unit;
            top = max(top, mix(top, 90 * w.unit, smoothstep(-4.0, 12.0, inside)));
        }
    }
    // Stop where the next layer is sure to cover the rest.
    float bottom = layer < 2 ? (trainShore + 5) * w.unit : layer == 2 ? 69 * w.unit : info.size.y;
    bottom = max(bottom, top);
    float y = (id & 1) ? bottom : top - 1.5;
    TrainLandOut out;
    out.position = toClip(float2(x, y), info);
    out.world = world;
    out.depth = y - top;
    out.slope = slope;
    out.broad = 0;
    if (layer == 1) { out.broad = float3(trainNoise(world, 64, 29), trainNoise(world, 128, 31), 0); }
    if (layer == 2) { out.broad = float3(trainNoise(world, 128, 47), trainNoise(world, 64, 91), trainLake(world, w)); }
    if (layer == 3) { out.broad = float3(trainNoise(world, 64, 77), trainNoise(world, 32, 79), 0); }
    out.layer = layer;
    return out;
}

fragment float4 trainLand(TrainLandOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant TrainWorld &w [[buffer(1)]]) {
    float2 p = in.position.xy;
    if (trainIsHidden(p.x, info)) { return 0; }
    float depth = in.depth / w.unit, y = p.y / w.unit, x = in.world;
    float sun = clamp((w.orb.x - p.x) / (700 * w.unit), -1.0, 1.0);
    // Slopes that face the sun are bright.
    float facing = 0.5 + 0.5 * clamp(-in.slope * sun * 2.2, -1.0, 1.0);
    float alpha = cover(-in.depth);
    float3 color;

    if (in.layer == 0) {
        float altitude = trainBase(0) - y;
        float folds = noise2(float2(x * 0.19 + depth * (in.slope > 0 ? 0.24 : -0.24), depth * 0.13 + x * 0.02));
        float crag = noise2(float2(x * 0.6, y * 0.7));
        float light = saturate(facing * 0.75 + (folds - 0.5) * 1.1 + 0.05);
        float3 stone = w.rock.rgb * (0.75 + 0.4 * crag);
        if (w.desert > 0.5) { stone *= 0.8 + 0.4 * noise1(y * 0.55 + noise1(x / 60) * 3); }
        float white = smoothstep(-2.0, 4.0, altitude + (folds - 0.5) * 20 + (crag - 0.5) * 6 - mix(27.0, 3.0, w.snow)) * (1 - w.desert);
        color = trainLit(mix(stone, float3(0.93, 0.96, 1), white), light * 0.95, w);
        color = mix(color, w.haze.rgb, 0.36 + 0.5 * smoothstep(26.0, 0.0, altitude));
    } else if (in.layer == 1) {
        // Wooded foothills: the tops of countless trees.
        float line = floor(depth / 2.1), shift = hash11(line) * 7;
        float2 inCell = float2(fract((x + shift) / 2.4) - 0.5, depth / 2.1 - line);
        float crown = saturate(1.25 - length(inCell * float2(1.5, 0.9)));
        float tone = 0.45 * hash21(float2(floor((x + shift) / 2.4), line)) + 0.55 * noise2(float2(x * 0.11, depth * 0.2));
        float woods = smoothstep(0.3, 0.6, in.broad.x + w.forests * 0.5 - 0.2) * (1 - w.desert);
        float3 open = mix(w.grass.rgb, w.field.rgb, in.broad.y) * 0.95, trees = w.forest.rgb * (0.65 + 0.6 * tone) * (0.55 + 0.6 * crown);
        color = mix(open, trees, woods);
        color = mix(color, float3(0.88, 0.92, 1), w.snow * (0.45 + 0.4 * tone * crown) * (1 - 0.35 * woods));
        color = trainLit(color, 0.2 + 0.6 * facing, w);
        color = mix(color, w.haze.rgb, 0.4 + 0.25 * smoothstep(0.0, 24.0, depth));
    } else if (in.layer == 2) {
        // A patchwork of fields that follows the slopes.
        float tilt = x + depth * (3 + 5 * in.broad.x);
        float plot = floor(tilt / 38), tone = hash11(fmod(plot, 4096) + 7), band = floor(depth / (4.5 + 3 * tone));
        float kind = hash21(float2(fmod(plot, 4096), band));
        color = mix(w.grass.rgb, w.field.rgb, smoothstep(0.3, 0.8, kind));
        color *= 0.86 + 0.22 * hash21(float2(plot, band) + 3);
        float rows = 0.5 + 0.5 * sin(tilt * (0.9 + tone) + band);
        color *= 1 - 0.16 * rows * step(0.45, kind) * (1 - w.desert);
        float hedge = saturate(1.2 - abs(fract(tilt / 38) - 0.02) * 38) * step(0.35, tone);
        color = mix(color, w.forest.rgb * 0.8, hedge * 0.8 * (1 - w.desert));
        if (w.desert > 0.5) { color = w.field.rgb * (0.82 + 0.3 * noise1(depth * 0.9 + in.broad.y * 9)); }
        color = mix(color, float3(0.9, 0.94, 1) * (0.85 + 0.15 * kind), w.snow * 0.92);
        // A pale beach where the hills meet water.
        float beach = in.broad.z;
        color = mix(color, float3(0.72, 0.63, 0.45), 0.7 * smoothstep(0.05, 0.4, beach) * smoothstep(52.0, 54.0, y));
        color = trainLit(color, 0.3 + 0.6 * facing + 0.12 * saturate(1 - depth / 2), w);
        float mist = noise2(float2(x / 90 + info.time * 0.01, y / 9));
        color = mix(color, w.haze.rgb, 0.12 + 0.3 * mist * saturate(depth / 8));
    } else if (in.layer == 3) {
        float blades = noise2(float2(x * 1.3, depth * 0.9)), wide = in.broad.x;
        color = mix(w.grass.rgb, w.field.rgb, smoothstep(0.35, 0.75, wide)) * (0.62 + 0.55 * blades);
        // Furrows lean with perspective.
        float furrow = 0.5 + 0.5 * sin((x + depth * 2.2) * 1.15);
        color *= 1 - 0.18 * furrow * smoothstep(0.5, 0.7, wide);
        float2 bloom = floor(float2(x / 1.3, depth / 1.1));
        float flower = step(0.975, hash21(bloom)) * smoothstep(0.45, 0.6, in.broad.y) * (1 - w.snow) * (1 - w.desert) * step(1.0, depth);
        color = mix(color, hash21(bloom + 5) > 0.5 ? float3(0.95, 0.85, 0.4) : float3(0.85, 0.4, 0.5), flower * 0.8);
        color = mix(color, float3(0.92, 0.95, 1) * (0.86 + 0.14 * blades), w.snow * 0.95);
        color = trainLit(color, 0.45 + 0.3 * facing, w);
        if (y > 69.4) {
            // Track bed: stones, sleepers and two bright rails.
            float along = x * 1.0 + (w.scroll2.x - w.scroll.w);
            float2 stone = floor(float2(along * 1.4, y * 1.6));
            float3 bed = mix(float3(0.40, 0.37, 0.34), w.rock.rgb, 0.35) * (0.6 + 0.6 * hash21(float2(fmod(stone.x, 8192), stone.y)));
            bed = mix(bed, float3(0.85, 0.9, 0.98), w.snow * 0.55);
            color = mix(color, trainLit(bed, 0.4, w), smoothstep(69.4, 69.9, y) * smoothstep(75.5, 74.0, y));
        }
    } else {
        float tone = trainNoise(x, 2, 101);
        color = mix(w.grass.rgb, w.forest.rgb, 0.5) * (0.35 + 0.4 * tone);
        if (w.desert > 0.5) { color = w.field.rgb * (0.4 + 0.25 * tone); }
        color = mix(color, float3(0.8, 0.86, 0.96) * (0.75 + 0.25 * tone), w.snow * 0.9);
        color = trainLit(color, 0.25 + 0.5 * saturate(1 - depth / 2), w);
    }
    return trainFinish(color, alpha, p, w);
}
