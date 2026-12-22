#include "TrainWorld.h"

// MARK: Scenery

// One row of trees and buildings. Must match TrainScene.Row.
struct TrainRow {
    TrainWorld world;
    int layer;          // which land it stands on; 4 is the track itself
    float spacing;      // units between two places
    float scale;        // size of the pictures
    float haze;
};

struct TrainPictureOut {
    float4 position [[position]];
    float2 uv;
    float3 light [[flat]];
    float haze [[flat]];
    float glow [[flat]];
    float cut;                      // pixels below the ground line
    uint picture [[flat]];
};

vertex TrainPictureOut trainSceneryVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                          constant TrainRow &u [[buffer(1)]]) {
    constant TrainWorld &w = u.world;
    TrainPictureOut out;
    out.position = float4(-2, -2, 0, 1);
    out.uv = 0;
    out.light = 0;
    out.haze = out.glow = out.cut = 0;
    out.picture = 0;

    bool isTrack = u.layer == 4;
    float offset = isTrack ? w.scroll2.x : w.scroll[u.layer];
    float cell = floor(offset / u.spacing) - 3 + float(instance), key = fmod(cell, floor(trainLap / u.spacing));
    float4 r = float4(hash22(float2(key, u.layer + 0.5)), hash22(float2(key, u.layer + 40.5)));
    float world = (cell + 0.15 + 0.7 * r.x) * u.spacing, x = (world - offset) * w.unit;

    // Trees gather in woods, houses in villages.
    float village = smoothstep(0.98 - 0.42 * w.villages, 1.04 - 0.42 * w.villages, trainNoise(world, 256, 131) + 0.25 * trainNoise(world, 1024, 133)) * step(0.01, w.villages);
    float woods = trainNoise(world, 128, 137) * 0.65 + trainNoise(world, 32, 139) * 0.35;
    bool isHouse = village * (isTrack ? 0 : 0.42) > r.y;
    float density = saturate((woods - 0.78 + 0.62 * w.forests) * 3) * (isTrack ? 0.55 : 1) * step(0.01, w.forests);
    if (!isHouse && r.y > density * (1 - 0.6 * village)) { return out; }
    if (u.layer == 2 && trainLake(world, w) > 0.18) { return out; }
    for (int i = 0; i < 2; i++) {
        if (u.layer >= 3 && x > w.bridges[i].x - 14 * w.unit && x < w.bridges[i].y + 14 * w.unit) { return out; }
    }

    // The first building of a country is the most common one.
    int picture = isHouse ? 4 + int(pow(r.z, 1.7) * 3.99) : int(r.z * 3.99);
    float size = 48 * u.scale * (isHouse ? 0.8 + 0.15 * r.w : 0.6 + 0.55 * r.w) * w.unit;
    float ground = isTrack ? 68.5 * w.unit : (trainBase(u.layer) - trainHeight(u.layer, world, w)) * w.unit + 1.2 * u.scale * w.unit;
    float2 corner = float2(id & 1, id >> 1);
    float2 at = float2(x + (corner.x - 0.5) * size, ground + (corner.y - 1) * size);
    if (!isHouse) { at.x += (1 - corner.y) * sin(info.time * (0.9 + r.w) + world * 0.13) * 0.018 * size; }
    out.position = toClip(at, info);
    out.uv = float2(r.w > 0.5 && !isHouse ? 1 - corner.x : corner.x, corner.y);
    out.light = (w.ambient.rgb + w.key.rgb * 0.55) * (0.82 + 0.36 * r.x);
    out.haze = u.haze;
    out.glow = isHouse ? w.night * step(0.12, r.x) : 0;
    out.picture = uint(picture);
    return out;
}

fragment float4 trainScenery(TrainPictureOut in [[stage_in]], constant TrainRow &u [[buffer(1)]], texture2d_array<float> sheet [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_zero);
    float4 paint = sheet.sample(smooth, in.uv, in.picture * 2, bias(-0.4));
    if (paint.a < 0.01) { return 0; }
    float3 color = paint.rgb * in.light;
    if (in.glow > 0) { color += sheet.sample(smooth, in.uv, in.picture * 2 + 1).rgb * u.world.lamp.rgb * in.glow * 2; }
    color = mix(color, u.world.haze.rgb * paint.a, in.haze);
    color = saturate(mix(color * u.world.exposure, float3(0.96, 0.97, 0.98) * paint.a, u.world.lift));
    return float4(color, paint.a);
}

// MARK: Poles and wires

struct TrainWireOut {
    float4 position [[position]];
    float2 place;       // units from the left end, units from the top of the bar
    float kind [[flat]];
};

constant float trainSpan = 128;

vertex TrainWireOut trainWireVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]], constant TrainWorld &w [[buffer(1)]]) {
    // A wide strip for the wires and a narrow one for the pole, to paint as few pixels as possible.
    bool isPole = instance & 1;
    float cell = floor(w.scroll2.x / trainSpan) - 1 + float(instance / 2);
    float2 place = isPole ? float2((id & 1) ? 17 : 0, (id >> 1) ? 69 : 22) : float2((id & 1) ? trainSpan + 6 : 6, w.layer == 0 ? ((id >> 1) ? 43 : 32) : ((id >> 1) ? 33 : 24.5));
    TrainWireOut out;
    out.position = toClip(float2((cell * trainSpan - w.scroll2.x + place.x - 6) * w.unit, place.y * w.unit), info);
    out.place = place;
    out.kind = isPole;
    return out;
}

// Layer 0: telegraph poles with sagging wires. Layer 1: masts and contact wire of an electric line.
fragment float4 trainWire(TrainWireOut in [[stage_in]], constant TrainWorld &w [[buffer(1)]]) {
    float2 q = in.place, d = float2(q.x - 6, q.y);
    float t = fract((q.x - 6) / trainSpan + 1), sag = 4 * t * (1 - t), u = w.unit;
    float wire = 0, post = 0;
    if (w.layer == 0) {
        wire = max(cover((abs(q.y - 33.2 - 4.2 * sag) - 0.22) * u), cover((abs(q.y - 36.4 - 4.8 * sag) - 0.22) * u)) * 0.7;
        post = max(cover((abs(d.x) - 0.75) * u) * step(30.5, q.y), max(cover(boxDistance(d - float2(0, 33.6), float2(4.2, 0.45), 0.2) * u), cover(boxDistance(d - float2(0, 36.8), float2(3.4, 0.45), 0.2) * u)));
        for (int i = 0; i < 2; i++) { post = max(post, cover(boxDistance(float2(abs(d.x) - 3.2 + i * 1.6, q.y - 32.8), float2(0.35, 0.6), 0.2) * u)); }
    } else {
        float carrier = 25.6 + 3.6 * sag, hanger = abs(fract(t * 8) - 0.5) * trainSpan / 8;
        wire = max(cover((abs(q.y - carrier) - 0.24) * u), cover((abs(q.y - 31.4) - 0.24) * u)) * 0.85;
        wire = max(wire, cover((hanger - 0.18) * u) * step(carrier, q.y) * step(q.y, 31.4) * 0.5);
        post = max(cover((abs(d.x) - 0.9) * u) * step(23.5, q.y), cover(boxDistance(d - float2(4.5, 25), float2(4.8, 0.45), 0.2) * u));
        post = max(post, cover((abs(q.y - 33.6 + (d.x - 1) * 0.3) - 0.4) * u) * step(0.0, d.x) * step(d.x, 9.0));
    }
    float alpha = in.kind > 0.5 ? post : wire;
    if (alpha < 0.01) { return 0; }
    float3 color = trainLit(mix(float3(0.16, 0.15, 0.16), w.layer == 0 ? float3(0.30, 0.21, 0.15) : float3(0.36, 0.40, 0.42), post) * (d.x < -0.1 ? 1.3 : 0.9), 0.5, w);
    return trainFinish(color, alpha * 0.92, in.position.xy, w);
}

// MARK: Bridges

vertex TrainWireOut trainBridgeVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]], constant TrainWorld &w [[buffer(1)]]) {
    float4 b = w.bridges[instance];
    float2 p = float2((id & 1) ? b.y : b.x, ((id >> 1) ? 78.0 : 38.0) * w.unit);
    TrainWireOut out;
    out.position = b.y > b.x ? toClip(p, info) : float4(-2, -2, 0, 1);
    out.place = float2((p.x - b.x) / w.unit, p.y / w.unit);
    out.kind = b.z;
    return out;
}

fragment float4 trainBridge(TrainWireOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant TrainWorld &w [[buffer(1)]]) {
    float2 q = in.place;
    float u = w.unit, alpha = 0;
    float3 color = 0;
    if (q.y > 66.5) {
        // River in the gorge.
        float k = q.y - 66.5;
        float wave = noise2(float2(q.x / 7 - info.time * 0.5, k * 1.2 + info.time * 0.8));
        color = mix(w.horizon.rgb * 0.5 + w.zenith.rgb * 0.25, float3(0.05, 0.17, 0.2) * (w.ambient.rgb + w.key.rgb), 0.45);
        color += (w.key.rgb * 0.35 + 0.05) * smoothstep(0.66, 0.85, wave);
        color *= 0.75 + 0.25 * saturate((k - 5) / 6);
        alpha = 1;
    }
    if (in.kind > 0.5) {
        // Trusses: a chord above, a girder below and crossing braces.
        float bay = 27, t = fract(q.x / bay);
        float height = (q.y - 45) / 24;
        float cross = min(abs(t - height), abs(1 - t - height)) * bay * 0.66;
        float lines = min(cross - 0.45, min(t, 1 - t) * bay - 0.6);
        float truss = q.y > 45 ? cover(lines * u) : 0;
        truss = max(truss, cover((abs(q.y - 45) - 0.95) * u));
        truss = max(truss, cover((abs(q.y - 71) - 1.6) * u));
        float pier = cover((abs(fract(q.x / 108) - 0.5) * 108 - 3.5) * u) * step(72.0, q.y);
        float3 steel = mix(float3(0.30, 0.40, 0.38), float3(0.52, 0.20, 0.15), step(1.5, in.kind)) * (q.y < 46 || (q.y > 69.4 && q.y < 70.2) ? 1.35 : 0.85);
        steel *= 0.9 + 0.2 * step(0.5, fract(q.x / 2.2)) * step(69.4, q.y);
        color = mix(color, trainLit(steel, 0.45, w), truss);
        color = mix(color, trainLit(float3(0.46, 0.44, 0.42), 0.4, w), pier);
        alpha = max(alpha, max(truss, pier));
    } else {
        // Stone arches.
        float bay = 31, across = (fract(q.x / bay) - 0.5) * bay;
        float opening = (length(float2(across / 12.6, (q.y - 80) / 8.2)) - 1) * 8;
        float stone = step(69.0, q.y) * cover(-opening * u);
        float ring = cover((abs(opening - 0.7) - 0.6) * u);
        float2 block = floor(float2(q.x / 3.4 + 0.5 * fmod(floor(q.y / 1.7), 2.0), q.y / 1.7));
        float3 wall = float3(0.52, 0.47, 0.41) * (0.75 + 0.4 * hash21(block)) * (1 + 0.25 * ring);
        wall *= q.y < 70.2 ? 1.25 : 1;
        color = mix(color, trainLit(mix(wall, float3(0.9, 0.94, 1), w.snow * step(q.y, 70.0) * 0.8), 0.45, w), stone);
        alpha = max(alpha, stone);
    }
    if (alpha < 0.01) { return 0; }
    return trainFinish(color, alpha, in.position.xy, w);
}

// MARK: Tunnel

vertex TrainWireOut trainTunnelVertex(uint id [[vertex_id]], constant FrameInfo &info [[buffer(0)]], constant TrainWorld &w [[buffer(1)]]) {
    float2 p = float2((id & 1) ? w.tunnel.y : w.tunnel.x, (id >> 1) * info.size.y);
    TrainWireOut out;
    out.position = toClip(p, info);
    out.place = float2(p.x - w.tunnel.x, p.y) / w.unit;
    out.kind = 0;
    return out;
}

// The mountain cut open: rock above, the lit bore below.
fragment float4 trainTunnel(TrainWireOut in [[stage_in]], constant TrainWorld &w [[buffer(1)]]) {
    float2 q = in.place;
    float length = (w.tunnel.y - w.tunnel.x) / w.unit, inside = min(q.x, length - q.x), u = w.unit;
    // The slope rises from the portals.
    float rough = noise1(q.x / 9) * 5 + noise1(q.x / 3.1) * 1.6;
    float surface = 34 - inside * 0.36 + (rough - 3) * saturate(inside / 10);
    if (q.y < surface - 1) { return 0; }
    float bore = 37.5, depth = q.y - surface;
    float3 color;
    float alpha = cover((surface - q.y) * u);
    if (q.y > bore && q.y < 69.6) {
        // Brick lining, lamps every so often, soot under the ceiling.
        float2 brick = floor(float2(q.x / 4 + 0.5 * fmod(floor(q.y / 1.8), 2.0), q.y / 1.8));
        color = float3(0.20, 0.17, 0.15) * (0.6 + 0.5 * hash21(brick));
        float rib = cover((abs(fract(q.x / 46) - 0.5) * 46 - 1.4) * u);
        color = mix(color, float3(0.26, 0.24, 0.23), rib * 0.7);
        float2 lamp = float2((fract(q.x / 92 + 0.25) - 0.5) * 92, q.y - 42);
        float shine = exp(-::length(lamp * float2(0.8, 1)) / 11);
        color = color * (0.28 + shine * 2.6 * w.lamp.rgb + 0.8 * exp(-inside / 24)) + w.lamp.rgb * cover((::length(lamp * float2(0.6, 1)) - 0.9) * u);
        color *= smoothstep(bore, bore + 7, q.y) * 0.6 + 0.4;
    } else if (q.y >= 69.6) {
        float2 stone = floor(q * float2(1.4, 1.6));
        color = float3(0.22, 0.20, 0.19) * (0.5 + 0.6 * hash21(stone));
    } else {
        // Layers of rock, darker with depth, grass on the surface.
        float layers = noise1((q.y + noise1(q.x / 40) * 16 + q.x * 0.05) * 0.42), grain = noise2(q * float2(0.35, 0.6));
        float3 stone = mix(w.rock.rgb, float3(0.3, 0.26, 0.24), 0.35) * (0.7 + 0.7 * layers + 0.45 * grain) * (0.55 + 0.45 * exp(-depth / 30));
        stone *= 1 - 0.4 * smoothstep(0.1, 0.0, abs(layers - 0.5));
        float3 turf = mix(w.grass.rgb, float3(0.92, 0.95, 1), w.snow) * (0.8 + 0.3 * grain);
        color = trainLit(mix(turf, stone, smoothstep(1.4, 3.4, depth + grain * 1.6)), 0.4, w);
        // Fitted stones around the bore.
        float ring = smoothstep(bore - 3.2, bore - 2.8, q.y);
        color = mix(color, trainLit(float3(0.48, 0.45, 0.42) * (0.7 + 0.4 * hash11(floor(q.x / 3))), 0.35, w), ring);
    }
    // Portals.
    if (inside < 7 && q.y > 33 && q.y < 70) {
        float2 block = floor(float2(inside / 3.5, q.y / 2.6));
        color = trainLit(float3(0.56, 0.52, 0.47) * (0.72 + 0.4 * hash21(block)) * (inside < 0.8 ? 1.3 : 1.0), 0.5, w);
    }
    return trainFinish(color, alpha, in.position.xy, w);
}

// MARK: Snow and rain

// Must match TrainScene.Fall.
struct TrainFall {
    float4 color;
    float unit, drift, travel;
    int isSnow;
};

struct TrainDropOut {
    float4 position [[position]];
    float2 local;
    float4 color [[flat]];
    int isSnow [[flat]];
};

vertex TrainDropOut trainDropVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]], constant TrainFall &u [[buffer(1)]]) {
    float2 r = hash22(float2(instance, 3)), s = hash22(float2(instance, 71));
    float near = s.x * s.x, tall = info.size.y + 20 * u.unit, wide = info.size.x + 40 * u.unit;
    float fall = r.y * tall + info.time * (u.isSnow ? 12 + 14 * near : 180 + 120 * near) * u.unit;
    float turn = floor(fall / tall), y = fall - turn * tall - 10 * u.unit;
    // Seen from the train, everything in the air sweeps past.
    float x = fract(r.x + hash11(turn + instance * 0.37) - u.travel * (0.35 + 0.65 * near) * u.unit / wide) * wide - 20 * u.unit;
    float2 corner = float2(id & 1, id >> 1) * 2 - 1;
    TrainDropOut out;
    out.isSnow = u.isSnow;
    out.local = corner;
    float2 position = float2(x, y);
    if (u.isSnow) {
        position.y += sin(info.time * (0.7 + s.y) + instance) * 3 * u.unit;
        position += corner * float2(1 + u.drift * 0.6, 1) * (0.6 + 1.5 * near) * u.unit;
        out.color = u.color * (0.4 + 0.5 * near);
    } else {
        float2 along = normalize(float2(-u.drift, 1)), across = float2(along.y, -along.x);
        position += along * corner.y * (3.5 + 5 * near) * u.unit + across * corner.x * (0.3 + 0.3 * near) * u.unit;
        out.color = u.color * (0.3 + 0.4 * near);
    }
    out.position = toClip(position, info);
    return out;
}

fragment float4 trainDrop(TrainDropOut in [[stage_in]]) {
    return in.color * (in.isSnow ? saturate(1.15 - length(in.local)) : saturate(1.4 - 1.4 * abs(in.local.y)));
}
