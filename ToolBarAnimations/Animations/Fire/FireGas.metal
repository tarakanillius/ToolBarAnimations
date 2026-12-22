#include "FireCommon.h"

// Round burners seen from the side: flames stand in a ring, some in front and some behind.
constant float fireGasStep = 112, fireGasReach = 34, fireGasDeep = 2.6;
constant uint fireGasJets = 24;

static float fireGasMiddle(float index) { return (index + 0.5) * fireGasStep + (hash11(index + 5) - 0.5) * 26; }

// Each burner is turned up differently and wavers a little.
static float fireGasPower(float index, constant FireUniforms &u) {
    return (0.72 + 0.4 * hash11(index * 3 + 1)) * (0.93 + 0.14 * noise1(u.flicker * 1.3 + index * 17));
}

fragment float4 fireGas(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                        constant FireUniforms &u [[buffer(1)]], texture2d<float> noise [[texture(0)]]) {
    float2 p = pixelAt(in.position, info), q = p / info.scale;
    if (fireHidden(p.x, info)) { return 0; }
    float index = floor(q.x / fireGasStep), power = fireGasPower(index, u);
    float2 d = q - float2(fireGasMiddle(index), u.bed);
    float wide = d.x / fireGasReach;
    float light = power * u.brightness;
    float3 blue = mix(u.edge.rgb, u.middle.rgb, 0.4);
    float3 color = blue * u.glow * light * 0.30 * exp(-wide * wide * 0.8 - abs(d.y + 5) / 10);
    float alpha = 0;

    // Enamel stove top with a blurred mirror of the flames.
    float top = u.bed + 4.6;
    if (q.y > top) {
        float t = q.y - top;
        float speck = fireNoise(noise, q / 5).x;
        color = float3(0.035, 0.038, 0.046) * (0.8 + 0.4 * speck) + blue * light * exp(-wide * wide * 1.1) * (0.42 * exp(-t / 1.6) + 0.06);
        color += float3(0.5, 0.55, 0.62) * exp(-t * t * 9) * 0.16;
        alpha = 1;
    }
    // Skirt with ports, then the cap over it.
    float bow = fireGasDeep * sqrt(saturate(1 - wide * wide));
    float brushed = 0.75 + 0.5 * fireNoise(noise, float2(q.x / 14, q.y * 1.3)).y;
    float skirt = max(abs(d.x) - fireGasReach - 1, max(-d.y, d.y - bow - 3.0));
    if (skirt < 0.5) {
        float round = sqrt(saturate(1 - wide * wide * 0.96));
        float3 steel = float3(0.15, 0.155, 0.17) * brushed * (0.25 + 0.75 * round) * (0.7 + 0.6 * exp(-pow((wide + 0.45) * 4, 2.0)));
        steel += blue * light * 0.55 * exp(-abs(d.y - bow) / 1.1) + float3(0.7, 0.15, 0.03) * u.heat * 0.20 * exp(-abs(d.y - bow + 0.4) / 0.8);
        color = mix(color, steel, cover(skirt * info.scale));
        alpha = max(alpha, cover(skirt * info.scale));
    }
    float cap = (length(d / float2(fireGasReach - 1.5, fireGasDeep - 0.5)) - 1) * (fireGasDeep - 0.5);
    if (cap < 0.5) {
        float sheen = 0.5 + 0.5 * wide * sign(d.x);
        float3 iron = float3(0.05, 0.052, 0.06) * brushed + blue * light * (0.12 + 0.34 * sheen * sheen);
        iron += float3(0.6, 0.65, 0.75) * 0.12 * smoothstep(0.5, 0.0, abs(cap + 0.35));
        color = mix(color, iron, cover(cap * info.scale));
        alpha = max(alpha, cover(cap * info.scale));
    }
    return dithered(float4(min(color, 1.0), max(alpha, u.daylight * max(color.b, color.g))), p);
}

struct FireJetOut {
    float4 position [[position]];
    float2 local;                  // points from the port, y up
    float2 shape [[flat]];         // height and width of the flame
    float bend [[flat]];
    float shade [[flat]];
    float dust [[flat]];
    float seed [[flat]];
};

vertex FireJetOut fireJetVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                constant FrameInfo &info [[buffer(0)]], constant FireUniforms &u [[buffer(1)]]) {
    float burner = instance / fireGasJets, k = instance % fireGasJets;
    // The far half of the ring comes first, so near flames cover it.
    float angle = (k + 0.5) / fireGasJets * 2 * M_PI_F + M_PI_F;
    float2 ring = float2(cos(angle), sin(angle));
    float2 port = float2(fireGasMiddle(burner) + ring.x * fireGasReach, u.bed + ring.y * fireGasDeep);
    float seed = hash11(instance * 1.37 + 2);
    float power = fireGasPower(burner, u) * (0.88 + 0.12 * noise1(u.flicker * 6 + seed * 90) + 0.12 * noise1(u.flicker * 0.9 + k * 0.4));
    float tall = u.height * power * (0.94 + 0.10 * ring.y);
    FireJetOut out;
    float2 corner = float2(id & 1, id >> 1), local = float2((corner.x * 2 - 1) * 8, mix(-1.0, tall * 1.12, corner.y));
    // Jets leave the ring outward and then turn up.
    float away = port.x - info.pointer.x / info.scale;
    float push = u.stir * clamp(away / 3, -5.0, 5.0) * exp(-away * away / 240);
    out.bend = ring.x * 2.6 + push + u.wind * 3 + (noise1(u.flicker * 2.1 + seed * 60) - 0.5) * 1.7 * u.turbulence;
    out.shape = float2(tall, 2.5 + 0.5 * ring.y);
    out.shade = (ring.y > 0 ? 1.0 : 0.6) * u.brightness;
    out.dust = smoothstep(0.90, 0.98, noise1(u.flicker * 0.8 + seed * 200));
    out.seed = seed;
    out.local = local;
    out.position = toClip((port + float2(local.x, -local.y)) * info.scale, info);
    return out;
}

// Below 1 inside a slim flame, which is `tall` high.
static float fireGasCone(float x, float y, float wide, float tall) {
    float v = saturate(y / tall);
    return abs(x) / max(wide * pow(v + 0.03, 0.35) * pow(1.02 - v, 0.72) * 1.55, 0.02);
}

fragment float4 fireJetFragment(FireJetOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant FireUniforms &u [[buffer(1)]]) {
    float v = in.local.y / in.shape.x, s = saturate(v);
    float x = in.local.x - in.bend * pow(s, 0.8) - 0.35 * sin(v * 7 - u.rise * 6 + in.seed * 50) * s * u.turbulence;
    float ends = smoothstep(-0.06, 0.02, v) * smoothstep(1.06, 0.88, v);
    float outer = fireGasCone(x, in.local.y, in.shape.y, in.shape.x), inner = fireGasCone(x, in.local.y, in.shape.y * 0.55, in.shape.x * 0.42);
    // A pale mantle, brightest at its edge, around a sharp bright cone.
    float mantle = smoothstep(1.15, 0.6, outer) * (0.42 + 0.55 * smoothstep(0.3, 0.95, outer)) * mix(1.0, 0.42, s) * ends;
    float shell = (smoothstep(0.42, 0.0, abs(inner - 0.82)) + 0.35 * smoothstep(1.0, 0.4, inner)) * smoothstep(0.46, 0.38, v) * ends;
    float3 color = (u.edge.rgb * 0.75 + u.middle.rgb * 0.35) * mantle + mix(u.middle.rgb, u.core.rgb, 0.65) * shell * 0.9;
    // Dust now and then burns orange in a tip.
    color += float3(1, 0.42, 0.08) * in.dust * smoothstep(1.0, 0.3, outer) * smoothstep(0.35, 0.75, v) * ends * 0.8;
    float alpha = max(mantle * 0.45, saturate(shell) * 0.7);
    return float4(min(color * in.shade, 1.0), max(alpha, u.daylight * max(mantle, saturate(shell)) * 0.9));
}
