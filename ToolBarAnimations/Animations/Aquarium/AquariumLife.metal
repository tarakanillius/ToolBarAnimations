#include "../../Rendering/Common.h"
#include "Aquarium.h"

// MARK: Fish

// Must match AquariumFish.Look.
struct AquariumFishLook {
    float2 center;
    float2 halfSize;
    float facing;      // -1 to the left, 1 to the right, between while turning
    float phase;       // of the tail beat
    float bend;        // strength of the tail beat
    float tilt;        // radians, clockwise
    float kind;
    float fog;
    float glow;
    float shade;
};

struct AquariumFishOut {
    float4 position [[position]];
    float2 uv;
    float light;
    uint kind [[flat]];
    float2 fogGlow [[flat]];
};

// A strip from tail to head. A wave runs down the body and grows towards the tail.
vertex AquariumFishOut aquariumFishVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                          constant AquariumUniforms &u [[buffer(1)]], const device AquariumFishLook *fish [[buffer(2)]]) {
    AquariumFishLook f = fish[instance];
    float2 uv = float2(float(id / 2) / 13.0, float(id & 1));
    float back = 1 - uv.x, along = uv.x * 2 - 1, side = uv.y * 2 - 1;
    float grow = f.bend * (0.1 + 0.9 * back * back), angle = f.phase - 4.6 * back;
    float swing = grow * sin(angle), slope = -4.6 * grow * cos(angle) * 0.5;
    float2 local;
    float light = f.shade;
    if (u.isPond > 0) {
        // Seen from above the body really bends.
        float2 normal = normalize(float2(-slope, 1));
        local = float2(along, 0) * f.halfSize.x + float2(0, swing * f.halfSize.x) + normal * side * f.halfSize.y;
        light *= 1 + 0.25 * slope * side;
    } else {
        // Seen from the side the tail swings towards us and away, which narrows and widens it.
        float turn = sqrt(max(0.0, 1 - f.facing * f.facing));
        local = float2(along * f.facing + swing * (0.55 + turn), side * (1 + 0.16 * swing + 0.05 * turn)) * f.halfSize;
        light *= 1 + 0.5 * slope * sign(f.facing) - 0.25 * turn;
    }
    float c = cos(f.tilt), s = sin(f.tilt);
    local = float2(local.x * c - local.y * s, local.x * s + local.y * c);
    if (u.isShadow > 0) { local += float2(5, 9) * info.scale * 0.5; }
    AquariumFishOut out;
    out.position = toClip(f.center + local, info);
    out.uv = uv;
    out.light = light;
    out.kind = uint(f.kind);
    out.fogGlow = float2(f.fog, f.glow);
    return out;
}

fragment float4 aquariumFishFragment(AquariumFishOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                                     constant AquariumUniforms &u [[buffer(1)]], texture2d_array<float> sheet [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_zero);
    float4 color = sheet.sample(smooth, in.uv, in.kind);
    if (color.a < 0.004) { return 0; }
    if (u.isShadow > 0) { return float4(0, 0, 0, color.a * 0.32); }
    float2 p = pixelAt(in.position, info) / info.size.y;
    // Light from the surface plays over the backs.
    float net = 1 - abs(noise2(p * 7 + u.clock * 0.35) - noise2(p * 7.7 - u.clock * 0.3)) * 2.4;
    float back = u.isPond > 0 ? 0.5 : saturate(1.15 - in.uv.y * 1.5);
    float3 lit = color.rgb * in.light * (1 + u.light.rgb * pow(saturate(net), 5.0) * back * u.caustics * 1.1);
    float3 water = mix(u.top.rgb, u.deep.rgb, p.y) * color.a;
    lit = mix(lit, water, in.fogGlow.x);
    // Only the bright organs shine by themselves.
    float bright = max(color.r, max(color.g, color.b));
    lit += color.rgb * in.fogGlow.y * smoothstep(0.4, 0.85, bright) * 1.6;
    return float4(min(lit, color.a), color.a);
}

// MARK: Jellyfish

// Must match AquariumJelly.Look.
struct AquariumJellyLook {
    float4 color;
    float2 center;
    float2 halfSize;
    float phase;
    float tilt;
    float fog;
    float seed;
};

struct AquariumJellyOut {
    float4 position [[position]];
    float2 local;
    float4 color [[flat]];
    float3 style [[flat]];
};

vertex AquariumJellyOut aquariumJellyVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                            constant AquariumUniforms &u [[buffer(1)]], const device AquariumJellyLook *jellies [[buffer(2)]]) {
    AquariumJellyLook jelly = jellies[instance];
    float2 local = float2(id & 1, id >> 1) * 2 - 1, at = local * jelly.halfSize;
    float c = cos(jelly.tilt), s = sin(jelly.tilt);
    AquariumJellyOut out;
    out.position = toClip(jelly.center + float2(at.x * c - at.y * s, at.x * s + at.y * c), info);
    out.local = local;
    out.color = jelly.color;
    out.style = float3(jelly.phase, jelly.fog, jelly.seed);
    return out;
}

// Like smoothstep, but may also run downwards.
static float aquariumStep(float from, float to, float x) {
    float t = saturate((x - from) / (to - from));
    return t * t * (3 - 2 * t);
}

// A see-through bell that squeezes and relaxes, trailing arms and threads. `local` runs -1...1.
fragment float4 aquariumJellyFragment(AquariumJellyOut in [[stage_in]], constant AquariumUniforms &u [[buffer(1)]]) {
    float2 p = in.local;
    // Threads stay at least a pixel wide on small animals.
    float fine = max(0.034, fwidth(p.x) * 1.4);
    float phase = in.style.x, seed = in.style.z;
    // Quick squeeze, slow release.
    float squeeze = pow(0.5 + 0.5 * sin(phase), 2.0);
    float wide = 0.74 - 0.2 * squeeze, high = 0.36 + 0.09 * squeeze, rim = -0.42 + 0.05 * squeeze;
    float3 tint = in.color.rgb, light = 0;
    float alpha = 0;

    float2 q = float2(p.x / wide, (p.y - rim) / high);
    float curl = 0.045 * cos(q.x * 21) * (1 - 0.5 * squeeze);
    if (q.y < curl + 0.12 && abs(q.x) < 1.05) {
        float d = length(float2(q.x, min(q.y, 0.0)));
        float inside = aquariumStep(1.02, 0.96, d) * aquariumStep(curl + 0.12, curl + 0.02, q.y);
        float skin = pow(saturate(d), 5.0);
        // Ribs meet at the top of the bell.
        float fan = q.x / max(0.25, sqrt(saturate(1 - q.y * q.y)) + 0.05);
        float ribs = pow(0.5 + 0.5 * cos(fan * 15), 3.0) * aquariumStep(-1.0, -0.2, q.y);
        float shine = exp(-dot(q - float2(-0.38, -0.68), q - float2(-0.38, -0.68)) * 16);
        light += tint * inside * (0.16 + 0.5 * skin + 0.2 * ribs + 0.32 * aquariumStep(-0.3, 0.05, q.y));
        light += (0.5 * shine + 0.2 * skin * saturate(-q.y)) * inside;
        // The stomach: a soft clover that shimmers through the bell.
        float2 middle = float2(q.x * 1.25, (q.y + 0.36) * 1.9);
        float clover = length(middle) - 0.4 - 0.1 * cos(atan2(middle.y, middle.x) * 4);
        light += mix(tint, float3(1, 0.92, 0.85), 0.4) * inside * (0.3 * aquariumStep(0.12, -0.15, clover) + 0.22 * exp(-clover * clover * 90));
        alpha += inside * (0.12 + 0.3 * skin);
    }
    float down = p.y - rim;
    if (down > 0) {
        // Frilly arms in the middle, thin threads from the rim. Both trail behind the bell.
        float tail = down / 1.42, swing = 0.17 * tail;
        for (int i = 0; i < 4; i++) {
            float at = (i - 1.5) * 0.15 * (1 - 0.35 * tail) + swing * 1.3 * sin(phase * 0.5 - down * 4.2 + i * 1.3 + seed);
            float frill = 0.055 + 0.028 * sin(down * 23 + i * 2.4 - phase) * (1 - tail);
            float d = abs(p.x - at), fade = saturate(1 - tail * (1.1 + 0.25 * fract(i * 0.61 + seed))) * aquariumStep(0.0, 0.08, down);
            float arm = aquariumStep(frill, frill * 0.3, d) * fade;
            light += tint * arm * (0.2 + 0.32 * aquariumStep(frill * 0.55, frill, d)) + mix(tint, float3(1), 0.4) * exp(-d * 70) * fade * 0.3;
            alpha += arm * 0.1;
        }
        for (int i = 0; i < 8; i++) {
            float start = (i - 3.5) * 0.262 * wide, length = 0.75 + 0.5 * fract(i * 0.37 + seed);
            float at = start * (1 - 0.3 * tail) + swing * sin(phase * 0.5 - down * 3.1 + i * 0.8 + seed * 3);
            float strand = aquariumStep(fine, 0.0, abs(p.x - at)) * saturate(1 - tail * length);
            light += tint * strand * 0.4;
        }
    }
    // Its own light in the water around it.
    float halo = exp(-dot(p - float2(0, rim), p - float2(0, rim)) * 3.2) * saturate(1.2 - length(p));
    light += tint * halo * 0.16 * u.dark;
    return float4(light * (1 - in.style.y), alpha * (1 - in.style.y * 0.6)) * in.color.a;
}

// MARK: Plants

// Must match AquariumPlants.Blade.
struct AquariumBlade {
    float2 root;
    float height, width;
    float phase;
    float along;      // where a leaf sits on its stalk, 0 for the stalk itself
    float side;       // -1 or 1 for leaves
    float kind;       // 0 grass, 1 kelp, 2 anemone
    float fog;
    float hue;
};

struct AquariumBladeOut {
    float4 position [[position]];
    float2 local;
    float width;
    float light;
    float3 color [[flat]];
    float kind [[flat]];
};

// The current leans plants over, more so further up; the pointer pushes them aside.
static float2 aquariumStem(float2 root, float height, float phase, float t, float soft, constant FrameInfo &info, float clock) {
    float s = clock * 0.75 - root.x / (info.size.y * 1.6);
    float lean = 0.2 * sin(s) + 0.1 * sin(s * 1.9 + phase) + 0.1;
    float snake = 0.055 * sin(t * 6 - clock * 1.1 + phase);
    float2 p = root + float2((lean * t * t + snake * t) * height * soft, -t * height);
    float2 away = p - info.pointer;
    float reach = info.size.y * 0.55, push = saturate(1 - length(away) / reach);
    p.x += sign(away.x) * push * push * reach * 0.4 * t;
    return p;
}

vertex AquariumBladeOut aquariumBladeVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                            constant AquariumUniforms &u [[buffer(1)]], const device AquariumBlade *blades [[buffer(2)]]) {
    AquariumBlade b = blades[instance];
    float t = float(id / 2) / (b.along > 0 ? 6.0 : 10.0), side = float(id & 1) * 2 - 1;
    float2 p, normal;
    float width = b.width;
    if (b.along > 0) {
        // A leaf: it streams away from its stalk and flutters.
        float2 base = aquariumStem(b.root, b.height, b.phase, b.along, 1, info, u.clock);
        float flutter = sin(u.clock * 1.3 + b.phase * 3 + b.along * 9 - t * 3.5);
        float angle = b.side * (0.95 + 0.15 * sin(u.clock * 0.6 + b.along * 7)) - 0.35 * b.side * t + 0.2 * flutter * t;
        float length = b.width * 5.2;
        float2 direction = float2(sin(angle), -cos(angle) * 0.75 + 0.35 * t);
        p = base + direction * length * t;
        normal = normalize(float2(-direction.y, direction.x));
        width *= sin((0.04 + 0.93 * t) * 3.1416);
    } else {
        float soft = b.kind > 1.5 ? 1.5 : 1.0;
        p = aquariumStem(b.root, b.height, b.phase, t, soft, info, u.clock);
        float2 ahead = aquariumStem(b.root, b.height, b.phase, t + 0.05, soft, info, u.clock) - p;
        normal = normalize(float2(-ahead.y, ahead.x));
        if (b.kind > 1.5) { width *= t < 0.85 ? 0.75 : 1.25 * sqrt(saturate(1 - pow((t - 0.92) * 11, 2.0))) + 0.3; }
        else if (b.kind < 0.5) { width *= (1 - t) * (0.55 + 1.6 * t); }
        else { width *= 0.3; }
    }
    AquariumBladeOut out;
    out.position = toClip(p + normal * side * (width * 0.5 + 0.5), info);
    out.local = float2(side, t);
    float3 leaf = mix(u.plant.rgb, u.plant.rgb.yxz * float3(1.3, 0.9, 0.6), b.hue * 0.55);
    if (b.kind > 1.5) { leaf = mix(u.glow.rgb, float3(1, 0.85, 0.75), 0.3 + 0.3 * b.hue); }
    float3 water = mix(u.top.rgb, u.deep.rgb, saturate(p.y / info.size.y));
    out.color = mix(leaf, water, b.fog);
    out.width = width;
    out.kind = b.kind;
    // Brighter towards the surface, where light falls through the leaves.
    float level = 1 - p.y / info.size.y;
    out.light = (0.5 + 0.75 * level) * (b.along > 0 ? 0.85 + 0.35 * t : 0.7 + 0.45 * t);
    return out;
}

fragment float4 aquariumBladeFragment(AquariumBladeOut in [[stage_in]], constant AquariumUniforms &u [[buffer(1)]]) {
    float edge = saturate((1 - abs(in.local.x)) * (in.width * 0.5 + 0.5));
    float rib = 1 - smoothstep(0.0, 0.35, abs(in.local.x));
    float3 color = in.color * in.light * (0.82 + 0.3 * in.local.x * 0.6);
    color += in.color * u.light.rgb * (0.32 * rib + 0.22 * saturate(in.local.x)) * in.light * (0.5 + u.rays);
    if (in.kind > 1.5) { color = mix(color, float3(1, 0.95, 0.92) * (0.4 + 0.6 * in.light), smoothstep(0.8, 0.95, in.local.y) * 0.65); }
    return float4(min(color, 1.0), 1) * edge;
}
