#include "FireCommon.h"

// Must match FireScene.Candle.
struct FireCandle {
    float4 wax;
    float x, foot;            // points
    float wide, tall;
    float seed, lean;
    float flame, padding;
};

struct FireCandleOut {
    float4 position [[position]];
    float2 local;             // points from the wick's foot, y up
    uint index [[flat]];
    float light [[flat]];
    float push [[flat]];
};

vertex FireCandleOut fireCandleVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                  constant FrameInfo &info [[buffer(0)]], constant FireUniforms &u [[buffer(1)]],
                                  const device FireCandle *candles [[buffer(2)]]) {
    FireCandle c = candles[instance];
    float2 corner = float2(id & 1, id >> 1);
    // Wide enough for the halo, tall enough from the table to above the flame.
    float2 local = float2((corner.x * 2 - 1) * 24, mix(-c.tall - 4.0, 30.0, corner.y));
    FireCandleOut out;
    out.local = local;
    out.position = toClip((float2(c.x + local.x, c.foot - c.tall - local.y)) * info.scale, info);
    out.index = instance;
    out.light = 0.86 + 0.14 * noise1(u.flicker * 3.1 + c.seed * 100) - 0.10 * smoothstep(0.75, 0.9, noise1(u.flicker * 0.8 + c.seed * 40));
    // Drafts wander along the row; the pointer brings its own.
    float draft = (noise1(c.x / 60 - u.flicker * 0.35) - 0.5) * 1.6 + (noise1(u.flicker * 2.4 + c.seed * 70) - 0.5) * 0.7;
    float d = c.x - info.pointer.x / info.scale;
    out.push = draft * u.turbulence + u.wind * 1.8 + u.stir * clamp(d / 3, -2.6, 2.6) * exp(-d * d / 220);
    return out;
}

static float4 fireCandleBody(float2 q, constant FireUniforms &u, FireCandle c, float light) {
    // Wax that ran down and froze: every drip has its own length.
    float slot = floor((q.x / c.wide + 1) * 3.5), run = c.tall * (0.12 + 0.75 * hash11(slot + c.seed * 91)) * step(0.42, hash11(slot * 3 + c.seed * 57));
    float bead = fract((q.x / c.wide + 1) * 3.5) - 0.5;
    float down = -q.y;
    float drip = down < run ? sqrt(saturate(1 - bead * bead * 4)) : sqrt(saturate(1 - bead * bead * 4 - pow((down - run) / 0.7, 2.0)));
    float edge = c.wide * (1 + 0.05 * noise1(q.y * 0.8 + c.seed * 30)) + 0.32 * step(down, run) * step(0.8, abs(q.x) / c.wide);
    // Soft uneven rim around the pool of melted wax.
    float brim = 0.35 * noise1(q.x * 1.6 + c.seed * 20) + 0.55 * pow(abs(q.x) / c.wide, 4.0);
    float gap = max(abs(q.x) - edge, q.y - brim) * 2;
    float base = max(abs(q.x) - (c.wide + 1.1 * smoothstep(1.6, 0.0, q.y + c.tall)), q.y + c.tall - 1.5) * 2;
    float filled = max(cover(gap), cover(base)) * step(-c.tall, q.y);
    if (filled <= 0) { return 0; }
    float a = clamp(q.x / edge, -1.0, 1.0), round = sqrt(1 - a * a);
    // Light sinks into the wax and leaves it again lower down, warmer.
    float inside = exp(-down / (4.2 + c.wide)) * (0.65 + 0.35 * round) * light;
    float3 warm = c.wax.rgb * mix(float3(1, 0.62, 0.32), float3(1, 0.86, 0.62), inside);
    float3 color = c.wax.rgb * (0.05 + 0.10 * round) + warm * inside * 0.92;
    color += u.middle.rgb * 0.05 * light * round;
    color *= 0.86 + 0.2 * drip + 0.12 * (0.5 - bead) * step(down, run + 0.6);
    // Glossy melt at the top.
    color += u.core.rgb * exp(-pow((q.y - brim + 0.5) / 0.3, 2.0)) * 0.25 * light * round;
    return float4(min(color, 1.0), 1) * filled;
}

fragment float4 fireCandleFragment(FireCandleOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                                   constant FireUniforms &u [[buffer(1)]], const device FireCandle *candles [[buffer(2)]]) {
    if (fireHidden(in.position.x, info)) { return 0; }
    FireCandle c = candles[in.index];
    float2 q = in.local;
    float light = in.light * u.brightness;
    float4 color = 0;
    if (abs(q.x) < c.wide + 2.5 && q.y < 1.5) { color = fireCandleBody(q, u, c, light); }

    // Curved wick with a glowing tip.
    float wickTall = 1.7, bow = 0.35 * sin(c.seed * 40);
    float2 w = float2(q.x - bow * pow(saturate(q.y / wickTall), 2.0), q.y);
    float wick = cover((max(abs(w.x) - 0.17, max(-0.4 - w.y, w.y - wickTall))) * info.scale);
    float3 cotton = mix(float3(0.05, 0.03, 0.03), float3(1, 0.35, 0.08), smoothstep(1.0, 1.7, q.y));
    color = over(float4(cotton, 1) * wick, color);

    float tall = c.flame * u.height * (0.93 + 0.12 * in.light), v = (q.y - 0.55) / tall;
    if (v > -0.12 && v < 1.25) {
        float bend = in.push * v * v * 1.5 + 0.25 * sin(v * 5 - u.rise * 5 + c.seed * 60) * v * u.turbulence;
        float x = q.x - bend - bow * 0.5;
        float s = saturate(v);
        // A drop: full below, drawn out to a fine point.
        float wide = tall * 0.158 * pow(s + 0.02, 0.42) * pow(1.001 - s, 0.85) * 2.05;
        float d = abs(x) / max(wide, 0.03);
        float soft = 0.55 / max(wide * info.scale, 0.8);
        float body = smoothstep(1 + soft + 0.12, 1 - soft - 0.16, d) * smoothstep(1.02, 0.9, v) * smoothstep(-0.1, 0.03, v);
        float deep = saturate(1 - d);
        float3 tone = mix(u.middle.rgb, u.core.rgb, smoothstep(0.0, 0.5, deep + 0.25 * s));
        tone = mix(tone, float3(1, 0.99, 0.93), 0.5 * smoothstep(0.35, 0.9, deep) * smoothstep(0.2, 0.5, v));
        // Dark hollow around the wick, blue where fresh air comes in.
        float hollow = exp(-pow((v - 0.13) / 0.12, 2.0)) * smoothstep(0.15, 0.8, deep);
        float power = mix(1.0, 0.45, hollow) * mix(0.55, 1.0, smoothstep(0.02, 0.38, v));
        float blue = smoothstep(0.26, 0.02, v) * (0.45 + 0.55 * smoothstep(0.7, 0.1, deep));
        float3 fire = tone * power * (1 - 0.75 * blue) + float3(0.14, 0.34, 1) * blue * 0.75;
        color = over(float4(fire * light, 0.92) * body, color);
        color = min(color, 1.0);
    }

    // Halo: a bright heart and a wide faint veil.
    float2 h = q - float2(in.push * 0.4, tall * 0.5);
    float r = length(h * float2(1, 0.88));
    float halo = (0.40 * exp(-r / 3.1) + 0.17 * exp(-r / 8)) * smoothstep(24.0, 10.0, r) * light * u.glow;
    float3 glow = mix(u.middle.rgb, u.core.rgb, 0.3) * halo;
    color.rgb += glow * (1 - color.rgb * 0.6);
    color.a = max(color.a, u.daylight * halo);
    return min(color, 1.0);
}

// The table the candles stand on: dark wood with their light and soft reflections on it.
fragment float4 fireTable(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant FireUniforms &u [[buffer(1)]],
                          texture2d<float> noise [[texture(0)]]) {
    float2 p = pixelAt(in.position, info), q = p / info.scale;
    if (q.y < u.bed || fireHidden(p.x, info)) { return 0; }
    float t = (q.y - u.bed) / max(info.size.y / info.scale - u.bed, 0.5);
    float grain = fireNoise(noise, float2(q.x / 40, q.y * 1.1)).z * 0.7 + 0.4 * fireNoise(noise, float2(q.x / 9, q.y * 2.3)).x;
    float plank = smoothstep(0.35, 0.15, abs(fmod(q.x + 7 * floor(t * 2), 71.0) - 35));
    float light = (0.5 + 0.25 * noise1(q.x / 26 + 4) + 0.12 * noise1(u.flicker * 2 + q.x / 30)) * u.brightness;
    float3 color = float3(0.30, 0.15, 0.08) * (0.3 + 1.1 * grain) * (1 - 0.6 * plank);
    color *= u.middle.rgb * light * mix(1.1, 0.35, t) + 0.05;
    color += u.middle.rgb * 0.28 * light * exp(-t * 9);
    return float4(color, 1);
}
