#include "../../Rendering/Common.h"
#include "Rain.h"

constexpr sampler rainGlassSampler(filter::linear, mip_filter::linear, s_address::clamp_to_edge, t_address::clamp_to_edge);

// Must match RainScene.GlassUniforms.
struct RainGlassUniforms {
    float4 tint;        // color of the condensation
    float4 cars[4];     // headlights passing outside: x, y, radius, 1 white or -1 red
    float2 flash;
    float clock;
    float fog;          // condensation, 0 none
    float beads;        // amount of fine droplets
    float cell;         // size of a cell of the wiped map
    int columns, rows;
};

// The blurred street outside.
static float3 rainStreet(float2 p, float level, constant FrameInfo &info, constant RainGlassUniforms &u, texture2d_array<float> picture) {
    float3 color = picture.sample(rainGlassSampler, p / info.size, 0, metal::level(level)).rgb;
    for (int i = 0; i < 4; i++) {
        float d = length(p - u.cars[i].xy), r = u.cars[i].z;
        if (r <= 0 || d > r * 1.3) { continue; }
        float disc = (1 - smoothstep(r - 2 - level * 3, r + 2 + level * 3, d)) * (0.65 + 0.35 * d / r);
        color += (u.cars[i].w > 0 ? float3(1, 0.93, 0.76) : float3(1, 0.14, 0.08)) * disc * 0.42;
    }
    return color + float3(0.5, 0.58, 0.85) * u.flash.y * exp(-abs(p.x - u.flash.x) / (info.size.y * 5)) * 0.5;
}

// What a drop shows: the street upside down and much wider than the drop.
static float3 rainThrough(float2 p, float2 n, constant FrameInfo &info, constant RainGlassUniforms &u, texture2d_array<float> picture) {
    float h = info.size.y;
    float2 seen = float2(p.x - n.x * h * 1.1, h * (0.5 - 0.5 * n.y));
    // Drops gather light from all around, so they are never quite dark.
    return rainStreet(seen, 2.2, info, u, picture) * 1.35 + u.tint.rgb * 0.05;
}

static float rainWiped(float2 p, constant RainGlassUniforms &u, const device float *wiped) {
    float2 q = clamp(p / u.cell - 0.5, float2(0), float2(u.columns, u.rows) - 1.001);
    int2 i = int2(q);
    float2 f = q - float2(i);
    int at = i.y * u.columns + i.x;
    return mix(mix(wiped[at], wiped[at + 1], f.x), mix(wiped[at + u.columns], wiped[at + u.columns + 1], f.x), f.y);
}

// A window with fogged glass, seen from inside. Fine droplets sit in the fog; where the glass
// was wiped, or a drop ran down, it is clear.
fragment float4 rainGlass(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant RainGlassUniforms &u [[buffer(1)]],
                          const device float *wiped [[buffer(2)]], texture2d_array<float> picture [[texture(0)]]) {
    float2 p = pixelAt(in.position, info);
    if (p.x > info.notch.x + 24 && p.x < info.notch.y - 24) { return 0; }
    float clear = saturate(rainWiped(p, u, wiped));
    float veil = u.fog * (1 - clear) * (0.75 + 0.35 * noise2(p / info.size.y * 1.7));
    float3 color = rainStreet(p, 0, info, u, picture);
    if (veil > 0) {
        float3 soft = rainStreet(p, 3.2, info, u, picture);
        color = mix(color, soft * 0.95 + u.tint.rgb * 0.15, saturate(veil * 1.15));
    }
    // Two sizes of droplets in jittered cells.
    for (int layer = 0; layer < 2; layer++) {
        float cell = (layer == 0 ? 5.2 : 9.5) * info.scale * 0.5 * 1.35;
        float2 q = p / cell + layer * 37.3, id = floor(q), r = hash22(id + layer * 91);
        // Droplets crowd in some places and leave others almost dry.
        float chance = hash21(id + 13) + 0.75 * (noise2(p / info.size.y * 2.6 + layer * 9) - 0.35), radius = (0.13 + 0.27 * r.x * r.y) * saturate(1.3 - clear * 1.9);
        if (chance > u.beads * (layer == 0 ? 0.95 : 0.55) || radius < 0.05) { continue; }
        float2 d = (q - id - 0.5 - (r - 0.5) * (0.98 - 2 * radius)) / radius;
        float away = length(d), inside = saturate((1 - away) * radius * cell + 0.5);
        if (inside <= 0) { continue; }
        float3 drop = rainThrough(p, d * 0.9, info, u, picture) * (0.85 + 0.4 * d.y) * (1 - 0.45 * away * away * away * away);
        drop += 0.5 * saturate(1 - length(d - float2(-0.35, -0.42)) * 3.2);
        color = mix(color, drop, inside * 0.9);
    }
    return dithered(float4(min(color, 1.0), 1), p);
}

// Must match RainGlass.Look.
struct RainBead {
    float2 center;
    float2 halfSize;
    float seed;
    float tail;       // 0 round, 1 a long running drop
    float2 padding;
};

struct RainBeadOut {
    float4 position [[position]];
    float2 local;
    float3 style [[flat]];
};

vertex RainBeadOut rainBeadVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                  constant RainGlassUniforms &u [[buffer(1)]], const device RainBead *beads [[buffer(2)]]) {
    RainBead bead = beads[instance];
    float2 local = float2(id & 1, id >> 1) * 2 - 1;
    RainBeadOut out;
    out.position = toClip(bead.center + local * (bead.halfSize + 1.5), info);
    out.local = local * (bead.halfSize + 1.5) / bead.halfSize;
    out.style = float3(bead.halfSize.x, bead.seed, bead.tail);
    return out;
}

// A heavy drop: wobbly outline, dark upper rim, bright lower edge and a sharp glint.
fragment float4 rainBeadFragment(RainBeadOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant RainGlassUniforms &u [[buffer(1)]],
                                 texture2d_array<float> picture [[texture(0)]]) {
    float2 d = in.local;
    float seed = in.style.y, tail = in.style.z;
    // Running drops are narrow above and round below.
    d.x *= 1 + tail * 0.75 * saturate(-d.y);
    float angle = atan2(d.y, d.x), wobble = 1 + 0.07 * sin(angle * 2 + seed * 9) + 0.045 * sin(angle * 3 - seed * 17);
    float away = length(d) * wobble, inside = saturate((1 - away) * in.style.x + 0.5);
    if (inside <= 0) { return float4(0, 0, 0, saturate(1 - (away - 1) * in.style.x * 0.6) * 0.18); }
    float steep = away * away;
    float2 n = d * (0.45 + 0.55 * steep);
    float3 color = rainThrough(pixelAt(in.position, info), n, info, u, picture) * 1.12;
    color *= 1 - 0.6 * smoothstep(0.62, 1.0, away) * (0.55 - 0.45 * d.y);
    color += u.tint.rgb * 0.35 * smoothstep(0.5, 0.95, away) * saturate(d.y) * 0.8;
    color += 0.85 * saturate(1 - length((d - float2(-0.34, -0.46)) * float2(1, 1.35)) * 4.2);
    color += 0.25 * saturate(1 - length(d - float2(0.36, 0.5)) * 4.5);
    return float4(min(color, 1.0), 1) * inside;
}
