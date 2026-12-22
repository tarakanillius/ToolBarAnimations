#include "../../Rendering/Common.h"

// Must match FirefliesScene.Uniforms.
struct FirefliesGlow {
    float4 fly;       // color of the light
    float4 ambient;   // light of the night
    float4 haze;
    float4 blade;     // color of the grass
    float4 spore;     // color of the mushrooms, strength
    float4 pointer;   // x, amount, reach
    float unit;
    float clock;
    float bins;
    float wind;
};

// MARK: Lights

// Must match FirefliesSwarm.Light.
struct FirefliesLight {
    float4 color;
    float4 place;     // x, y, radius of the glow, size of the lamp
    float4 reach;     // radius of the light on its surroundings, strength
};

struct FirefliesLightOut {
    float4 position [[position]];
    float2 local;
    float4 color [[flat]];
    float core [[flat]];
};

// Light that brightens without burning out, also where the window is clear.
static float4 firefliesScreen(float3 color) {
    color = min(color, 1.0);
    return float4(color, max3(color.r, color.g, color.b));
}

static FirefliesLightOut firefliesQuad(float2 center, float radius, uint id, float4 color, float core, constant FrameInfo &info) {
    FirefliesLightOut out;
    out.local = float2(id & 1, id >> 1) * 2 - 1;
    out.position = toClip(center + out.local * radius, info);
    out.color = color;
    out.core = core / max(radius, 0.1);
    return out;
}

vertex FirefliesLightOut firefliesLitVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]], const device FirefliesLight *lights [[buffer(2)]]) {
    FirefliesLight light = lights[instance];
    return firefliesQuad(light.place.xy, light.reach.x, id, light.color * light.reach.y, 0, info);
}

// Lights up bark, moss and boughs around a firefly.
fragment float4 firefliesLitFragment(FirefliesLightOut in [[stage_in]], texture2d<float> relief [[texture(0)]], constant FrameInfo &info [[buffer(0)]]) {
    float r = dot(in.local, in.local);
    if (r >= 1) { return 0; }
    float fade = (1 - r) * (1 - r) / (1 + 7 * r);
    return float4(relief.read(uint2(pixelAt(in.position, info))).rgb * in.color.rgb * fade * 2.6, 0);
}

vertex FirefliesLightOut firefliesGlowVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]], const device FirefliesLight *lights [[buffer(2)]]) {
    FirefliesLight light = lights[instance];
    return firefliesQuad(light.place.xy, light.place.z, id, light.color, light.place.w, info);
}

fragment float4 firefliesGlowFragment(FirefliesLightOut in [[stage_in]]) {
    float r = length(in.local);
    if (r >= 1) { return 0; }
    float halo = (1 - r) * (1 - r);
    // A hot white core, a tight colored glow and a wide faint halo.
    float core = smoothstep(in.core * 1.3, in.core * 0.4, r), near = exp(-r / in.core * 0.55);
    float3 color = in.color.rgb * (halo * halo * 0.42 + near * 0.9) * halo + mix(in.color.rgb, float3(max3(in.color.r, in.color.g, in.color.b)), 0.7) * core;
    return firefliesScreen(color);
}

// Tiny lights deep between the trees; they need no simulation.
vertex FirefliesLightOut firefliesFarVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                            constant FirefliesGlow &u [[buffer(1)]], const device float4 *sparks [[buffer(2)]]) {
    float4 spark = sparks[instance];
    float t = u.clock * (0.16 + 0.12 * spark.w) + spark.z * 50, beat = fract(t);
    float pulse = smoothstep(0.0, 0.05, beat) * exp(-beat * 7);
    float2 wander = float2(sin(u.clock * 0.21 + spark.z * 40), sin(u.clock * 0.33 + spark.w * 70) * 0.5) * 5 * u.unit;
    // Each flash happens somewhere else.
    float2 jump = (hash22(float2(floor(t), instance)) - 0.5) * float2(16, 6) * u.unit;
    return firefliesQuad(spark.xy + wander + jump, 3.4 * u.unit, id, u.fly * pulse * 0.62, 0.38 * u.unit, info);
}

// MARK: Grass

// Must match FirefliesUndergrowth.Stalk.
struct FirefliesStalk {
    float4 shape;  // x, length, half width, lean
    float4 trait;  // seed, picture, depth, base above the bottom edge
};

// Light that reaches the ground at `x`.
static float firefliesGround(float x, const device float *field, constant FrameInfo &info, float bins) {
    float position = clamp(x / info.size.x * (bins - 1), 0.0, bins - 1.01);
    int i = int(position);
    return mix(field[i], field[i + 1], position - i);
}

static float firefliesBend(FirefliesStalk stalk, constant FirefliesGlow &u) {
    float s = stalk.shape.x / u.unit, seed = stalk.trait.x;
    float breeze = 0.5 + 0.5 * sin(s * 0.017 - u.clock * 0.55 + 1.3 * sin(s * 0.0053 - u.clock * 0.17));
    float d = (stalk.shape.x - u.pointer.x) / u.pointer.z;
    return stalk.shape.w + u.wind * (0.55 * breeze + 0.10 * sin(u.clock * (1.1 + seed) + seed * 40)) + u.pointer.y * d * 2.2 * exp(-d * d * 1.5);
}

struct FirefliesBladeOut {
    float4 position [[position]];
    float across;
    float width;
    float t;
    float3 root [[flat]];
    float3 tip [[flat]];
};

vertex FirefliesBladeOut firefliesBladeVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                              constant FirefliesGlow &u [[buffer(1)]], const device FirefliesStalk *stalks [[buffer(2)]], const device float *field [[buffer(3)]]) {
    FirefliesStalk blade = stalks[instance];
    float t = float(id / 2) / 5, side = (id & 1) ? 1 : -1, bend = clamp(firefliesBend(blade, u), -1.3, 1.3);
    float2 control = float2(blade.shape.w * 0.2, -0.55) * blade.shape.y, tip = float2(sin(bend), -cos(bend)) * blade.shape.y;
    float2 p = 2 * t * (1 - t) * control + t * t * tip, along = normalize(2 * (1 - t) * control + 2 * t * (tip - control) + float2(0, -1e-4));
    FirefliesBladeOut out;
    out.width = blade.shape.z * pow(1 - t, 0.7);
    out.across = side * (out.width + 1);
    out.position = toClip(float2(blade.shape.x, info.size.y + 2 - blade.trait.w) + p + float2(-along.y, along.x) * out.across, info);
    out.t = t;
    float light = firefliesGround(blade.shape.x, field, info, u.bins), near = blade.trait.z;
    float3 color = u.blade.rgb * (0.75 + 0.5 * blade.trait.x);
    out.root = mix(color * u.ambient.rgb * 0.25, u.haze.rgb, u.haze.w * (1 - near) * 0.5);
    out.tip = mix(color * u.ambient.rgb, u.haze.rgb, u.haze.w * (1 - near)) + color * u.fly.rgb * light * 1.5;
    return out;
}

fragment float4 firefliesBladeFragment(FirefliesBladeOut in [[stage_in]]) {
    float inside = saturate(in.width - abs(in.across) + 0.5);
    if (inside <= 0) { return 0; }
    float fold = in.across > 0 ? 1.15 : 0.8;
    return float4(mix(in.root, in.tip, in.t * in.t) * fold, 1) * inside;
}

// MARK: Ferns, reeds and mushrooms

struct FirefliesPlantOut {
    float4 position [[position]];
    float2 uv;
    float3 light;
    float4 haze [[flat]];
    float3 spore [[flat]];
    uint picture [[flat]];
};

// Mushrooms breathe light slowly, each at its own pace.
inline float firefliesPulse(float seed, float clock) { return 0.72 + 0.28 * sin(clock * (0.5 + 0.35 * seed) + seed * 60); }

vertex FirefliesPlantOut firefliesPlantVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                              constant FirefliesGlow &u [[buffer(1)]], const device FirefliesStalk *stalks [[buffer(2)]], const device float *field [[buffer(3)]]) {
    FirefliesStalk plant = stalks[instance];
    float t = float(id / 2) / 5, side = (id & 1) ? 1 : -1;
    bool isMushroom = plant.trait.y >= 5;
    float bend = isMushroom ? plant.shape.w * 0.4 : firefliesBend(plant, u) * 0.45;
    float2 tip = float2(sin(bend), -cos(bend)) * plant.shape.y, control = float2(0, -0.55) * plant.shape.y;
    float2 p = 2 * t * (1 - t) * control + t * t * tip, along = normalize(2 * (1 - t) * control + 2 * t * (tip - control) + float2(0, -1e-4));
    FirefliesPlantOut out;
    out.position = toClip(float2(plant.shape.x, info.size.y + 2 - plant.trait.w) + p + float2(-along.y, along.x) * side * plant.shape.z, info);
    out.uv = float2(side * (plant.trait.x > 0.5 ? 0.5 : -0.5) + 0.5, 1 - t);
    out.picture = uint(plant.trait.y);
    float light = firefliesGround(plant.shape.x + side * plant.shape.z * 0.8, field, info, u.bins), near = plant.trait.z;
    out.light = u.ambient.rgb * (0.35 + 0.65 * t) * (0.7 + 0.5 * plant.trait.x) + u.fly.rgb * light * (0.35 + 0.85 * t);
    out.haze = float4(u.haze.rgb, u.haze.w * (1 - near));
    out.spore = isMushroom ? u.spore.rgb * u.spore.w * firefliesPulse(plant.trait.x, u.clock) : 0;
    return out;
}

fragment float4 firefliesPlantFragment(FirefliesPlantOut in [[stage_in]], texture2d_array<float> sheet [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_zero);
    float4 color = sheet.sample(smooth, in.uv, in.picture, bias(-0.6));
    if (color.a <= 0) { return 0; }
    // The caps of the mushrooms are painted brighter than anything else, and shine by themselves.
    float shine = smoothstep(0.35, 0.95, dot(color.rgb, float3(0.33)));
    float3 lit = color.rgb * in.light + in.spore * (0.12 * color.a + 1.15 * shine);
    return float4(mix(lit, in.haze.rgb * color.a, in.haze.w), color.a);
}

vertex FirefliesLightOut firefliesHaloVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                             constant FirefliesGlow &u [[buffer(1)]], const device FirefliesStalk *stalks [[buffer(2)]]) {
    FirefliesStalk plant = stalks[instance];
    float2 center = float2(plant.shape.x, info.size.y - plant.trait.w - plant.shape.y * 0.55);
    return firefliesQuad(center, plant.shape.y * 2.1, id, u.spore * u.spore.w * firefliesPulse(plant.trait.x, u.clock) * 0.42, 0, info);
}

fragment float4 firefliesHaloFragment(FirefliesLightOut in [[stage_in]]) {
    float fade = saturate(1 - length(in.local));
    return firefliesScreen(in.color.rgb * fade * fade);
}
