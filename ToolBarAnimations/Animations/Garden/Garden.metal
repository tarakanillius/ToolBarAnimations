#include "../../Rendering/Common.h"

// The meadow: grass, plants, dew and pollen. Everything that grows is bent by the same wind,
// here and in GardenField.swift, so visitors can sit on a moving flower.

// Must match GardenField.Uniforms. Lengths are in units: 1/39 of the height, a point on most Macs.
struct GardenMeadow {
    float4 wind;     // three phases, strength
    float4 gust;     // center, width, strength, clock
    float4 pointer;  // x, reach, amount, lean
    float4 root;
    float4 tip;
    float4 haze;     // color, amount
    float4 light;    // multiplies everything, sheen
    float4 sun;      // color, x
    float unit;      // pixels per unit
};

// Must match GardenField.Stalk.
struct GardenStalk {
    float4 shape;  // x, length, half width, lean
    float4 trait;  // seed, hue, depth, picture
};

inline float gardenBend(float x, float lean, float seed, float flex, constant GardenMeadow &m) {
    float s = x / m.unit;
    float push = 0.28 + 0.34 * sin(s * 0.0105 - m.wind.x) + 0.2 * sin(s * 0.027 - m.wind.y + 1.2 * sin(s * 0.0061 - m.wind.z));
    float g = (x - m.gust.x) / m.gust.y;
    push = push * m.wind.w + m.gust.z * exp(-g * g);
    float shiver = sin(m.gust.w * (2.1 + 1.7 * seed) + seed * 40) * (0.035 + 0.09 * abs(push));
    float bend = lean + (push + shiver) * flex;
    float d = (x - m.pointer.x) / m.pointer.y;
    bend += m.pointer.z * (d * 3.4 * exp(-d * d * 1.8)) + m.pointer.w * exp(-d * d * 0.7);
    return 1.35 * tanh(bend / 1.35);
}

// A point on the stalk's midline, and the direction it grows in.
inline float2 gardenMidline(float root, float length, float lean, float bend, float t, float height, thread float2 &along) {
    float2 control = float2(sin(lean * 0.5 + bend * 0.18), -0.98) * length * 0.52;
    float2 tip = float2(sin(bend), -cos(bend)) * length;
    along = normalize(2 * (1 - t) * control + 2 * t * (tip - control) + float2(0, -1e-4));
    return float2(root, height + 2) + 2 * t * (1 - t) * control + t * t * tip;
}

inline float gardenNearSun(float x, float4 sun, float unit) {
    float d = (x - sun.w) / (260 * unit);
    return exp(-d * d);
}

// MARK: Grass

struct GardenBladeOut {
    float4 position [[position]];
    float across;               // pixels from the midrib
    float width;                // half width here, in pixels
    float t;
    float light;
    float soft [[flat]];
    float3 root [[flat]];
    float3 tip [[flat]];
};

vertex GardenBladeOut gardenBladeVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                        constant GardenMeadow &m [[buffer(1)]], const device GardenStalk *stalks [[buffer(2)]]) {
    GardenStalk blade = stalks[instance];
    float seed = blade.trait.x, hue = blade.trait.y, depth = blade.trait.z;
    float t = float(id / 2) / 6, side = (id & 1) ? 1 : -1;
    float bend = gardenBend(blade.shape.x, blade.shape.w, seed, 1, m);
    float2 along;
    float2 p = gardenMidline(blade.shape.x, blade.shape.y, blade.shape.w, bend, t, info.size.y, along);
    GardenBladeOut out;
    // Depth above 1 marks blades right in front of the lens, out of focus.
    out.soft = depth > 1 ? 1.1 * m.unit : 1;
    out.width = blade.shape.z * pow(1 - t, 0.75) * (1.0 + 0.75 * t * (1 - t));
    out.across = side * (out.width + out.soft);
    out.position = toClip(p + float2(-along.y, along.x) * out.across, info);
    out.t = t;

    // Leaning blades show their pale side, which makes gusts visible as waves of light.
    float turned = smoothstep(0.25, 1.1, abs(bend - blade.shape.w));
    out.light = 0.82 + m.light.w * turned * t;
    float3 dry = float3(1.18, 0.98, 0.62) * dot(m.tip.rgb, float3(0.35, 0.55, 0.1));
    float3 tint = hue > 0.9 ? mix(m.tip.rgb, dry, 0.8) : mix(m.tip.rgb, m.tip.rgb * float3(0.66, 0.92, 0.90), hue);
    float near = saturate(depth), sun = gardenNearSun(blade.shape.x, m.sun, m.unit);
    float3 tip = mix(tint * m.light.rgb, m.haze.rgb, m.haze.w * (1 - near)) * (0.65 + 0.35 * near);
    float3 root = mix(m.root.rgb * m.light.rgb, m.haze.rgb, m.haze.w * (1 - near) * 0.6);
    if (depth > 1) { tip = mix(root, tip, 0.3); root *= 0.6; }
    // Blades near the sun glow against it.
    tip += m.sun.rgb * tint * 0.75 * sun;
    out.tip = tip;
    out.root = root;
    return out;
}

fragment float4 gardenBladeFragment(GardenBladeOut in [[stage_in]]) {
    float inside = in.width - abs(in.across);
    float cut = in.soft > 1 ? smoothstep(-1.0, 1.0, inside / in.soft) * 0.8 : saturate(inside + 0.5);
    if (cut <= 0) { return 0; }
    float u = in.across / max(in.width, 0.6);
    // Folded along the midrib: one half catches the light, the other falls into shade.
    float fold = u > 0 ? 1.15 - 0.2 * u : 0.76 + 0.12 * u;
    float rib = in.width > 1.3 ? 0.18 * exp(-u * u * 40) : 0;
    float3 color = mix(in.root, in.tip, smoothstep(0.05, 0.95, in.t)) * (fold + rib) * in.light;
    color += in.tip * 0.2 * smoothstep(0.7, 1.0, in.t);
    return float4(color, 1) * cut;
}

// MARK: Plants

struct GardenPlantOut {
    float4 position [[position]];
    float2 uv;
    float3 tint [[flat]];
    float4 haze [[flat]];
    float3 glow [[flat]];
    float blur [[flat]];
    uint picture [[flat]];
};

vertex GardenPlantOut gardenPlantVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                        constant GardenMeadow &m [[buffer(1)]], const device GardenStalk *stalks [[buffer(2)]]) {
    GardenStalk plant = stalks[instance];
    float t = float(id / 2) / 8, side = (id & 1) ? 1 : -1, near = plant.trait.z;
    float bend = gardenBend(plant.shape.x, plant.shape.w, plant.trait.x, 0.62, m);
    float2 along;
    float2 p = gardenMidline(plant.shape.x, plant.shape.y, plant.shape.w, bend, t, info.size.y, along);
    GardenPlantOut out;
    out.position = toClip(p + float2(-along.y, along.x) * side * plant.shape.z, info);
    out.uv = float2(side * (plant.trait.y > 0.5 ? 0.5 : -0.5) + 0.5, 1 - t);
    out.picture = uint(plant.trait.w);
    out.tint = m.light.rgb * (0.72 + 0.28 * near) * (0.9 + 0.2 * plant.trait.x);
    out.haze = float4(m.haze.rgb, m.haze.w * (1 - near) * 0.7);
    out.glow = m.sun.rgb * 0.4 * gardenNearSun(plant.shape.x, m.sun, m.unit);
    out.blur = (1 - near) * 0.9 - 0.7;
    return out;
}

fragment float4 gardenPlantFragment(GardenPlantOut in [[stage_in]], texture2d_array<float> sheet [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_zero);
    float4 color = sheet.sample(smooth, in.uv, in.picture, bias(in.blur));
    if (color.a <= 0) { return 0; }
    // The foot of the plant disappears in the shade of the grass.
    float shade = mix(0.35, 1.0, smoothstep(1.0, 0.6, in.uv.y));
    float3 lit = color.rgb * (in.tint * shade + in.glow);
    return float4(mix(lit, in.haze.rgb * color.a, in.haze.w), color.a);
}

// MARK: Dew

struct GardenDotOut {
    float4 position [[position]];
    float2 local;
    float4 color [[flat]];
    float core [[flat]];
};

// Must match GardenScene.Dew.
struct GardenDew {
    GardenMeadow meadow;
    float4 color;
    float radius;
    float share;
};

vertex GardenDotOut gardenDewVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                    constant GardenDew &u [[buffer(1)]], const device GardenStalk *stalks [[buffer(2)]]) {
    GardenStalk blade = stalks[instance];
    GardenDotOut out;
    float seed = fract(blade.trait.x * 17.31);
    if (seed >= u.share) {
        out.position = float4(-2, -2, 0, 1);
        out.local = 0;
        out.color = 0;
        out.core = 0;
        return out;
    }
    float bend = gardenBend(blade.shape.x, blade.shape.w, blade.trait.x, 1, u.meadow);
    float2 along;
    float2 p = gardenMidline(blade.shape.x, blade.shape.y, blade.shape.w, bend, 0.45 + 0.52 * fract(seed * 91.7), info.size.y, along);
    // A drop flashes when the swaying blade turns it into the light.
    float flash = pow(0.5 + 0.5 * sin(info.time * (0.5 + seed) + bend * 5 + seed * 900), 6.0);
    float radius = u.radius * (0.6 + 0.6 * flash);
    out.local = float2(id & 1, id >> 1) * 2 - 1;
    out.position = toClip(p + out.local * radius, info);
    out.core = (0.4 + 0.35 * fract(seed * 47)) * u.meadow.unit / radius;
    out.color = u.color * (0.25 + 0.9 * flash);
    return out;
}

fragment float4 gardenDotFragment(GardenDotOut in [[stage_in]]) {
    float r = length(in.local);
    if (r >= 1) { return 0; }
    float fade = 1 - r, core = smoothstep(in.core * 1.5, in.core * 0.5, r);
    // As much alpha as light, so it also shows where the window is clear.
    float3 color = min(in.color.rgb * (fade * fade * fade * 0.55 + core), 1.0);
    return float4(color, max3(color.r, color.g, color.b));
}

// MARK: Pollen

// Must match GardenScene.Pollen.
struct GardenPollen {
    float4 color;
    float4 sun;
    float2 drift;
    float size;
    float unit;
};

vertex GardenDotOut gardenPollenVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                       constant GardenPollen &u [[buffer(1)]], const device float4 *motes [[buffer(2)]]) {
    float4 mote = motes[instance];
    float depth = 0.35 + 0.65 * mote.z, time = info.time, width = info.size.x + 40 * u.unit;
    float2 p;
    p.x = fract(mote.x + u.drift.x * depth / width) * width - 20 * u.unit + sin(time * 0.31 + mote.w * 60) * 9 * u.unit;
    p.y = fract(mote.y - u.drift.y * depth * (0.3 + mote.w) / info.size.y) * (info.size.y + 8) - 4 + sin(time * (0.4 + 0.5 * mote.w) + mote.w * 90) * 3 * u.unit;
    float glow = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(time * (0.6 + mote.w) + mote.w * 200), 2.0);
    glow *= 0.5 + 0.9 * gardenNearSun(p.x, u.sun, u.unit);
    GardenDotOut out;
    out.local = float2(id & 1, id >> 1) * 2 - 1;
    out.position = toClip(p + out.local * (0.9 + 2.3 * mote.z * mote.z) * u.size * u.unit, info);
    out.core = 0.32;
    // Close motes are out of focus: larger and fainter.
    out.color = u.color * glow * mix(1.0, 0.42, mote.z);
    return out;
}
