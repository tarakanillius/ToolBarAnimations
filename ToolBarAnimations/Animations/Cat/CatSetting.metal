#include "../../Rendering/Common.h"

// Where the cat lives. Must match CatScene.Setting. Lengths are in units: 1/39 of the height.
struct CatSetting {
    float4 top;
    float4 low;
    float4 land;
    float4 wood;     // fence, roof or window sill
    float4 glow;     // lamps, windows and the moon; w is its x in units
    float kind;      // 1 fence, 2 roofs, 3 window
    float ground;    // height the cat walks on
    float life;      // lit windows, or rain on the glass
};

static float catWindowLight(float2 id, float share) { return step(1 - share, hash21(id)) * (0.55 + 0.45 * hash21(id + 9)); }

// MARK: Roofs at night

static float3 catCity(float3 color, float2 q, constant CatSetting &u) {
    // Haze and far streets close the gaps between the houses.
    color = mix(color, mix(u.low.rgb, u.land.rgb, 0.42), smoothstep(23.0, 18.0, q.y - 3 * noise1(floor(q.x / 5))));
    for (int layer = 0; layer < 3; layer++) {
        float cell = 13 + layer * 9, id = floor(q.x / cell), local = q.x - id * cell;
        float4 r = float4(hash22(float2(id, layer * 7 + 3)), hash22(float2(id, layer * 7 + 90)));
        float height = u.ground + mix(17, 6, layer * 0.5) * (0.45 + 0.8 * r.x) + 1.5, width = cell * (0.80 + 0.20 * r.y);
        float middle = abs(local - width * 0.5);
        // Gabled, flat or stepped roofs, some with a chimney.
        float roof = r.z < 0.5 ? height + max(0.0, 4.2 - middle * 0.62) : r.z < 0.75 ? height + step(middle, width * 0.22) * 2.2 : height;
        float chimney = step(abs(local - width * (0.2 + 0.5 * r.w)), 0.8) * step(q.y, height + 4.4 + r.w);
        float inside = max(step(local, width) * step(q.y, roof), chimney);
        float3 wall = mix(u.low.rgb, u.land.rgb, 0.45 + 0.24 * layer) * (0.85 + 0.3 * r.w);
        wall *= 1 - 0.25 * smoothstep(height - 0.6, height, q.y) * step(q.y, roof) + 0.15 * smoothstep(0.35, 0.65, noise2(q * float2(0.8, 2.6)));
        wall += u.glow.rgb * 0.04 * smoothstep(roof - 1.0, roof, q.y);
        float2 pane = float2(2.3 + 0.5 * layer, 3.1 + 0.5 * layer), g = float2(local - 0.8, q.y - u.ground) / pane, cellId = floor(g);
        float2 f = (g - cellId - 0.5) * pane;
        float frame = step(abs(f.x), pane.x * 0.24) * step(abs(f.y), pane.y * 0.27) * step(q.y, height - 1.4) * step(1.0, local) * step(local, width - 1.6);
        float lit = catWindowLight(cellId + float2(id * 17, layer * 31), u.life * 0.42);
        float cross_ = 1 - 0.6 * max(step(abs(f.x), 0.10), step(abs(f.y - 0.2), 0.10));
        float3 light = mix(u.glow.rgb, float3(1, 0.95, 0.82), 0.3 * hash21(cellId + id)) * (0.55 + 0.2 * layer) * (0.75 + 0.35 * smoothstep(-0.8, 0.8, f.y));
        wall = mix(wall, mix(wall * 0.55, light, lit) * cross_, frame);
        color = mix(color, wall, inside);
        color += u.glow.rgb * 0.035 * lit * exp(-dot(f, f) * 0.5) * inside;
    }
    return color;
}

static float3 catTiles(float2 q, constant CatSetting &u) {
    float depth = u.ground - q.y;
    // Rounded tiles in offset rows below a ridge of caps.
    if (depth < 1.7) {
        float f = fract(q.x / 5.2), lip = smoothstep(0.90, 0.97, f);
        float round_ = 1 - pow(depth / 1.7, 2.0) * 0.55;
        return u.wood.rgb * (0.62 + 0.75 * smoothstep(0.55, 0.0, depth)) * round_ * (1 - 0.45 * lip) * (0.85 + 0.3 * hash11(floor(q.x / 5.2)));
    }
    float row = floor((depth - 1.7) / 1.9), x = q.x / 2.3 + 0.5 * fmod(row, 2.0), f = fract(x) - 0.5, d = fract((depth - 1.7) / 1.9);
    float edge = d - (0.78 - 1.1 * f * f);
    float shade = (0.42 + 0.35 * d) * (1 - 0.55 * smoothstep(0.0, 0.10, edge)) * (0.75 + 0.45 * hash21(float2(floor(x), row)));
    return u.wood.rgb * shade * (0.85 + 0.3 * noise2(q * 2.2)) * (1 - 0.06 * depth);
}

// MARK: Garden fence

// Leafy crowns, softer the farther they are, with light from the lamp's side.
static float3 catTrees(float3 color, float2 q, int layer, constant CatSetting &u) {
    float cell = 30 - 6 * layer, blur = 0.16 - 0.05 * layer, home = floor(q.x / cell);
    for (int i = -1; i <= 1; i++) {
        float id = home + i;
        float4 r = float4(hash22(float2(id, layer * 13 + 5)), hash22(float2(id, layer * 13 + 60)));
        if (r.w < 0.16) { continue; }
        float2 size = float2(6.5 + 4 * r.y, 7 + 5 * r.z) * (1 - 0.17 * layer);
        float2 center = float2((id + 0.25 + 0.5 * r.x) * cell, u.ground + size.y * 0.9 + 5.5 - 3.5 * layer + 3 * r.w), e = (q - center) / size;
        float clumps = fbm(q * 0.30 + id * 7 + layer * 31, 4), leaves = fbm(q * 0.95 + id * 3, 4);
        float crown = length(e) - 1 + (clumps - 0.5) * 0.75 + (leaves - 0.5) * 0.65;
        float trunk = max(abs(q.x - center.x + 0.5 * sin(q.y * 0.3 + id)) - 0.65, q.y - center.y) / size.x;
        float3 tone = mix(u.low.rgb, u.land.rgb, 0.66 + 0.15 * layer);
        color = mix(color, tone * 0.55, smoothstep(blur * 0.4, -blur * 0.4, trunk));
        float side = u.glow.w > center.x ? 1 : -1, lit = saturate(dot(e, float2(side * 0.6, 0.7)) + (clumps - 0.5) * 2.4);
        tone = tone * (0.55 + 0.75 * clumps + 1.3 * (leaves - 0.5)) + (u.glow.rgb * 0.13 + tone * 0.35) * lit * lit;
        color = mix(color, tone, smoothstep(blur, -blur, crown));
    }
    return color;
}

static float3 catGarden(float3 color, float2 q, constant CatSetting &u) {
    color = catTrees(color, q, 0, u);
    // Neighbours are at home: small houses between the trees.
    float cell = 58, id = floor(q.x / cell), local = q.x - (id + 0.3 + 0.4 * hash11(id + 3)) * cell, y = q.y - u.ground;
    float wall = max(abs(local) - 8, y - 9.0), roof = max(abs(local) * 0.62 + y - 15.6, 8.6 - y), chimney = max(abs(local - 4.5) - 0.9, y - 16.0);
    float3 stone = mix(u.low.rgb, u.land.rgb, 0.60);
    color = mix(color, stone * 0.75, smoothstep(0.15, -0.15, chimney));
    color = mix(color, stone * 1.12, smoothstep(0.15, -0.15, wall));
    float2 pane = float2(abs(abs(local) - 4.4), abs(y - 5.4));
    float window = max(pane.x - 1.35, pane.y - 1.7), cross_ = min(pane.x, abs(pane.y - 0.3)) - 0.13;
    color += u.glow.rgb * 0.20 * exp(-max(window, 0.0) * 0.7) * step(wall, 0.0);
    color = mix(color, u.glow.rgb * 0.82 * smoothstep(-0.05, 0.08, cross_) + stone * 0.3, smoothstep(0.12, -0.12, window));
    color = mix(color, stone * (0.62 + 0.12 * step(0.5, fract(y * 0.8))), smoothstep(0.15, -0.15, roof));
    color = catTrees(color, q, 1, u);
    color = catTrees(color, q, 2, u);
    // A hedge right behind the fence.
    float hedge = y - 2.6 - 2.4 * noise1(q.x * 0.10) - 1.5 * fbm(q * 0.8, 3), leaves = fbm(q * 1.4, 4);
    color = mix(color, mix(u.low.rgb, u.land.rgb, 0.92) * (0.45 + 1.1 * leaves), smoothstep(0.2, -0.2, hedge));
    // A string of small lamps hangs across the garden.
    float span = 66, t = fract(q.x / span), rope = 35.5 - 22 * t * (1 - t), bulb = 5.5;
    color = mix(color, color * 0.35, smoothstep(0.16, 0.06, abs(q.y - rope)) * 0.8);
    float index = floor(q.x / bulb), at = (index + 0.5) * bulb, s = fract(at / span);
    float2 d = q - float2(at, 35.5 - 22 * s * (1 - s) - 0.75);
    float3 lamp = mix(u.glow.rgb, float3(1, 0.95, 0.85), 0.35);
    color += u.glow.rgb * 0.30 * exp(-length(d) * 0.9);
    return mix(color, lamp, smoothstep(0.62, 0.42, length(d * float2(1.15, 0.9))));
}

static float4 catLeafCluster(float2 q, constant CatSetting &u) {
    // Ivy climbs over the fence in places.
    float4 result = 0;
    float2 g = floor(q / 1.5);
    for (int j = 1; j >= -1; j--) {
        for (int i = -1; i <= 1; i++) {
            float2 id = g + float2(i, j);
            float3 r = float3(hash22(id + 71), hash21(id + 15));
            float2 center = (id + r.xy) * 1.5, e = q - center;
            float spread = noise1(center.x * 0.045 + 12) * 1.5 - 0.86;
            if (center.y > u.ground - 1.2 + spread * 2.2 || spread < 0.28 * r.z + 0.04 * (u.ground - center.y)) { continue; }
            float a = (r.z - 0.5) * 2.4, c = cos(a), s = sin(a);
            e = float2(e.x * c - e.y * s, e.x * s + e.y * c);
            // A pointed leaf with a pale vein.
            float d = max(abs(e.x) - 0.75 * (0.75 - e.y) * 0.75, -e.y - 0.75 + abs(e.x) * 0.5);
            float leaf = smoothstep(0.08, -0.08, d);
            float3 tone = mix(u.land.rgb, float3(0.32, 0.52, 0.16), 0.65) * (0.55 + 0.7 * r.y) * (1 + 0.35 * smoothstep(0.12, 0.0, abs(e.x)) + 0.25 * e.x);
            result = over(float4(tone, 1) * leaf, result);
        }
    }
    return result;
}

static float3 catFence(float3 color, float2 q, constant CatSetting &u) {
    float depth = u.ground - q.y;
    float grain = fbm(float2(q.x * 0.10, q.y * 3.2), 4);
    if (depth < 1.5) {
        // The rail on top, where the cat walks.
        float seam = smoothstep(0.985, 0.995, fract(q.x / 58));
        return u.wood.rgb * (0.70 + 0.55 * grain) * (0.80 + 0.45 * smoothstep(0.5, 0.0, depth) - 0.3 * smoothstep(1.0, 1.5, depth)) * (1 - 0.6 * seam);
    }
    float cell = 5.4, id = floor(q.x / cell), f = (fract(q.x / cell) - 0.5) * cell;
    float board = abs(f) - 2.35;
    float lines = fbm(float2(q.x * 2.6 + id * 7, q.y * 0.35), 4), shade = smoothstep(4.2, 1.5, depth);
    float2 knot = float2(f - (hash11(id) - 0.5) * 2, depth - 2.5 - 2.4 * hash11(id + 40));
    float3 wood = u.wood.rgb * (0.48 + 0.5 * lines) * (0.82 + 0.3 * hash11(id + 7)) * (1 - 0.45 * shade) * (1 - 0.4 * smoothstep(0.5, 0.2, length(knot * float2(1.3, 1))));
    wood *= 1 + 0.25 * smoothstep(0.35, 0.0, abs(board + 0.25)) * sign(f);
    float nail = smoothstep(0.22, 0.12, length(float2(abs(f) - 1.3, depth - 2.4)));
    wood = mix(wood, u.wood.rgb * 0.25, nail);
    return mix(wood, color * 0.35, smoothstep(-0.06, 0.06, board));
}

// MARK: Window

static float3 catRoom(float2 q, constant CatSetting &u, float width) {
    const float pane = 74;
    float id = floor(q.x / pane), f = (fract(q.x / pane) - 0.5) * pane, y = q.y - u.ground;
    // Outside: the lights of a wet evening, far out of focus.
    float3 color = mix(u.low.rgb, u.top.rgb, smoothstep(0.0, 34.0, y));
    color = mix(color, u.land.rgb, 0.55 * smoothstep(0.35, 0.65, noise1(q.x * 0.06) + (9 - y) * 0.03));
    for (int layer = 0; layer < 2; layer++) {
        float cell = layer ? 7 : 12;
        float2 g = floor(q / cell);
        for (int j = -1; j <= 1; j++) {
            for (int i = -1; i <= 1; i++) {
                float2 c = g + float2(i, j);
                float4 r = float4(hash22(c + layer * 40), hash22(c + 77));
                if (r.z > 0.34) { continue; }
                float2 center = (c + r.xy) * cell;
                float radius = cell * (0.10 + 0.12 * r.w), d = length(q - center) - radius;
                float3 tone = r.w > 0.7 ? float3(1, 0.42, 0.30) : r.w > 0.5 ? float3(0.55, 0.80, 1) : u.glow.rgb;
                color += tone * smoothstep(0.5, -0.5, d) * (0.10 + 0.08 * smoothstep(-1.2, 0.0, d)) * smoothstep(30.0, 14.0, center.y);
            }
        }
    }
    // Frame: posts between the panes, a rail and thin glazing bars.
    float post = abs(abs(f) - pane * 0.5) - 1.9, bar = abs(f) - 0.45, rail = abs(y - 26) - 0.45;
    float frame = min(post, min(bar, rail));
    float3 wood = u.wood.rgb * (0.62 + 0.25 * fbm(float2(q.x * 2.2, q.y * 0.3), 3));
    color = mix(color, wood * (0.75 + 0.35 * smoothstep(0.5, -0.5, frame + 0.4)), smoothstep(0.05, -0.05, frame));
    color *= 1 - 0.35 * smoothstep(1.2, 0.0, frame) * step(0.0, frame);
    // Curtains gather beside every post.
    float side = pane * 0.5 - abs(f), hem = 8.5 + 2.2 * sin(id * 3.7) + 3.5 * smoothstep(18.0, 34.0, y);
    float fold = sin(side * 2.1 + 0.6 * sin(y * 0.12 + id)) * 0.5 + 0.5;
    float cloth = smoothstep(0.25, -0.25, side - hem - 0.5 * fold);
    float3 linen = mix(u.wood.rgb, u.glow.rgb, 0.45) * (0.24 + 0.36 * fold) * (0.8 + 0.2 * noise2(q * 5));
    return mix(color, linen, cloth);
}

static float3 catSill(float2 q, constant CatSetting &u) {
    float depth = u.ground - q.y, grain = fbm(float2(q.x * 0.07, q.y * 2.6 + 3), 5);
    float3 wood = u.wood.rgb * (0.72 + 0.5 * grain);
    return depth < 2.6 ? wood * (0.95 + 0.25 * smoothstep(0.6, 0.0, depth)) : wood * (0.55 - 0.05 * (depth - 2.6)) * (1 - 0.35 * smoothstep(3.1, 2.6, depth));
}

static float3 catPaint(float2 pixel, constant FrameInfo &info, constant CatSetting &u) {
    float unit = info.size.y / 39;
    float2 q = float2(pixel.x, info.size.y - pixel.y) / unit;
    float y = q.y / 39;
    bool isBelow = q.y < u.ground;
    float3 color = mix(u.low.rgb, u.top.rgb, smoothstep(0.15, 0.95, y + 0.08 * (noise1(q.x * 0.01) - 0.5)));
    if (u.kind == 3) { return isBelow ? catSill(q, u) : catRoom(q, u, info.size.x / unit); }

    float cloud = smoothstep(0.45, 0.8, fbm(float2(q.x * 0.012, q.y * 0.10 + 7), 5));
    float2 d = q - float2(u.glow.w, u.kind == 2 ? 29 : 17);
    float glow = exp(-length(d * float2(0.4, 1)) / 17);
    color += u.glow.rgb * (0.10 * cloud + 0.26 * glow);
    if (u.kind == 2) {
        float disc = length(d) - 5.4, seas = smoothstep(0.35, 0.7, fbm(d * 0.42 + 21.5, 5));
        color += u.glow.rgb * 0.16 * exp(-max(disc, 0.0) * 0.25);
        color = mix(color, mix(u.glow.rgb, float3(1), 0.45) * mix(1.0, 0.76, seas), saturate(0.5 - disc * unit));
        color = catCity(color, q, u);
        return isBelow ? catTiles(q, u) : color;
    }
    color = catGarden(color, q, u);
    if (isBelow) { color = catFence(color, q, u); }
    float4 ivy = catLeafCluster(q, u);
    return ivy.rgb + color * (1 - ivy.a);
}

// Painted once, so there is time for four samples per pixel.
fragment float4 catScenery(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant CatSetting &u [[buffer(1)]]) {
    float3 color = 0;
    for (int k = 0; k < 4; k++) { color += catPaint(pixelAt(in.position, info) + float2(k & 1, k >> 1) * 0.5 - 0.25, info, u); }
    return dithered(float4(color / 4, 1), pixelAt(in.position, info));
}

// What changes: twinkling stars and windows, floating dust, rain on the glass.
fragment float4 catAir(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant CatSetting &u [[buffer(1)]], texture2d<float> scenery [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, coord::pixel);
    float unit = info.size.y / 39;
    float2 at = pixelAt(in.position, info), q = float2(at.x, info.size.y - at.y) / unit;
    if (q.y < u.ground) { return scenery.sample(smooth, at); }
    if (u.kind == 3 && u.life > 0) {
        // Drops run down the pane and bend the light behind them.
        float2 cell = float2(2.6, 9), g = q / cell;
        float column = floor(g.x), speed = 0.10 + 0.22 * hash11(column + 3);
        g.y += info.time * speed + hash11(column) * 7;
        float2 id = float2(column, floor(g.y)), f = (g - floor(g) - 0.5) * cell, r = hash22(id);
        if (r.x < u.life * 0.75) {
            f.x -= (r.y - 0.5) * 1.5 + 0.12 * sin(q.y * 1.5 + r.x * 20);
            float drop = length(f * float2(1, 0.75)) - 0.36, streak = max(abs(f.x) - 0.09, -f.y) + 0.02 * f.y;
            float wet = saturate(0.5 - drop * unit) + 0.35 * saturate(0.5 - streak * unit) * smoothstep(4.0, 0.0, f.y);
            float3 behind = scenery.sample(smooth, at + float2(f.x, -f.y) * 7 * unit).rgb;
            float curtain = scenery.sample(smooth, at).r;
            float frame = (fract(q.x / 74) - 0.5) * 74, glass = step(abs(frame), 25.0) * step(0.8, abs(frame)) * step(0.8, abs(q.y - u.ground - 26));
            return float4(mix(scenery.sample(smooth, at).rgb, behind * 1.25 + 0.05 + 0.10 * smoothstep(0.1, 0.3, f.y + f.x), wet * glass * step(curtain, 2.0)), 1);
        }
    }
    float3 color = scenery.sample(smooth, at).rgb;
    if (u.kind == 2 && q.y > 16) {
        float2 cell = floor(q * 0.55), offset = (hash22(cell + 5) - 0.5) * 0.7;
        float star = step(0.98, hash21(cell)) * smoothstep(0.30, 0.05, length(q * 0.55 - cell - 0.5 - offset));
        float sky = dot(mix(u.low.rgb, u.top.rgb, smoothstep(0.15, 0.95, q.y / 39)), float3(1)), here = dot(color, float3(1));
        color += star * (0.40 + 0.35 * sin(info.time * (1.2 + 2 * offset.x) + cell.x)) * smoothstep(0.9, 1.0, here / sky) * smoothstep(0.9, 0.5, here) * smoothstep(16.0, 24.0, q.y);
    }
    return float4(color, 1);
}
