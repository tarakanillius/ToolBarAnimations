#include "../../Rendering/Common.h"

// Must match FireworksShow.Burst.
struct FireworksBurst {
    float4 colorA, colorB;
    float2 center, origin;     // points
    float age, life, radius, gravity;
    float drag, trail, size, seed;
    float kind, wind, water, cover;
    float count, glitter, turn, ripple;
};

// Same order as FireworksShow.Kind.
enum FireworksKind { peony, chrysanthemum, willow, palm, ring, crackle, heart, multi, bees, rising, fountain };

struct FireworksSparkOut {
    float4 position [[position]];
    // Head: -1...1 in both directions. Trail: y runs on from 1 to 2 while x stays across.
    float2 local;
    float4 color;
};

constant int fireworksSparkRows = 8;

// Evenly spread directions, nudged so the pattern does not look machine made.
static float3 fireworksSparkDirection(float i, float count, float seed) {
    float y = 1 - 2 * (i + 0.5) / count, around = i * 2.399963 + seed;
    y = clamp(y + (hash11(i * 1.7 + seed) - 0.5) * 0.14, -1.0, 1.0);
    around += (hash11(i * 3.1 + seed) - 0.5) * 0.35;
    return float3(sqrt(1 - y * y) * float2(cos(around), sin(around)), y).xzy;
}

static float3 fireworksSparkVelocity(float i, constant FireworksBurst &b) {
    float jitter = hash11(i * 5.3 + b.seed);
    switch (int(b.kind)) {
    case willow: {
        float3 d = fireworksSparkDirection(i, b.count, b.seed);
        d.y = d.y * 0.75 - 0.25;
        return d * (0.55 + 0.5 * jitter);
    }
    case palm: {
        // A few heavy fronds, each made of stars that fly almost together.
        float arms = 11, arm = fmod(i, arms), along = floor(i / arms) / max(1.0, b.count / arms);
        float3 d = fireworksSparkDirection(arm, arms, b.seed);
        d.y = d.y * 0.7 - 0.35;
        return normalize(d) * (1.0 - 0.22 * along) + (float3(jitter, hash11(i + b.seed), 0.5) - 0.5) * 0.07;
    }
    case ring: {
        float inner = i >= b.count * 0.7 ? 1 : 0;
        if (inner > 0) { return fireworksSparkDirection(i - b.count * 0.7, b.count * 0.3, b.seed) * 0.42; }
        float a = i / (b.count * 0.7) * 2 * M_PI_F;
        float3 d = float3(cos(a), sin(a) * 0.34, sin(a) * 0.9);
        float c = cos(b.turn), s = sin(b.turn);
        return float3(d.x * c - d.y * s, d.x * s + d.y * c, d.z) * (1 + 0.03 * jitter);
    }
    case heart: {
        float a = i / b.count * 2 * M_PI_F;
        float2 d = float2(pow(sin(a), 3.0), -(13 * cos(a) - 5 * cos(2 * a) - 2 * cos(3 * a) - cos(4 * a)) / 16.5);
        float c = cos(b.turn * 0.3), s = sin(b.turn * 0.3);
        return float3(d.x * c - d.y * s, d.x * s + d.y * c, 0) * (0.95 + 0.04 * jitter);
    }
    default:
        return fireworksSparkDirection(i, b.count, b.seed) * (0.88 + 0.16 * jitter);
    }
}

// Where a star is after `t` seconds of flight, slowed by air and pulled down.
static float2 fireworksSparkFlight(float2 from, float2 velocity, float t, float drag, constant FireworksBurst &b) {
    float slowed = 1 - exp(-drag * t);
    return from + velocity * slowed + float2(b.wind * t, b.gravity * (t - slowed / drag) / drag);
}

static float2 fireworksSparkPlace(float i, float3 v, float t, constant FireworksBurst &b) {
    t = max(t, 0.0);
    float2 velocity = v.xy * b.radius;
    if (int(b.kind) == multi) {
        // Every ninth star breaks again into a small burst of its own.
        float group = floor(i / 9), second = 0.62 + 0.16 * hash11(group + b.seed);
        float2 lead = fireworksSparkDirection(group, floor(b.count / 9), b.seed).xy * b.radius * 0.85;
        if (t < second) { return fireworksSparkFlight(b.center, lead, t, b.drag, b); }
        float a = fmod(i, 9.0) / 9 * 2 * M_PI_F + group;
        float2 split = float2(cos(a), sin(a)) * b.radius * 0.36 * (0.8 + 0.3 * hash11(i + b.seed));
        return fireworksSparkFlight(b.center, lead, t, b.drag, b) + split * (1 - exp(-4 * (t - second)));
    }
    float2 p = fireworksSparkFlight(b.center, velocity, t, b.drag, b);
    if (int(b.kind) == bees) {
        float wild = smoothstep(0.15, 0.8, t) * 2.6, phase = hash11(i + b.seed) * 40;
        p += float2(sin(t * 9 + phase), cos(t * 7.3 + phase * 1.7)) * wild;
    }
    return p;
}

// Path of a shell on its way up: fast at first, almost still at the top.
static float2 fireworksSparkShell(float share, constant FireworksBurst &b) {
    float s = saturate(share), up = 1 - (1 - s) * (1 - s);
    float sway = sin(s * 19 + b.seed) * 0.35 * (1 - s);
    return float2(mix(b.origin.x, b.center.x, s) + sway, mix(b.origin.y, b.center.y, up));
}

vertex FireworksSparkOut fireworksSparkVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                     constant FrameInfo &info [[buffer(0)]], constant FireworksBurst &b [[buffer(1)]]) {
    bool mirrored = instance >= uint(b.count);
    float i = mirrored ? instance - b.count : instance;
    int row = id >> 1;
    float side = float(id & 1) * 2 - 1;
    float chance = hash11(i * 2.3 + b.seed + 9);
    int kind = int(b.kind);

    float light = 1, age = b.age, trail = b.trail;
    float2 here, before;
    float back = row < 2 ? 0 : trail * float(row - 1) / (fireworksSparkRows - 2);
    float4 color = b.colorA;
    if (kind == rising) {
        // The shell itself, then sparks that drop off along the way.
        float share = age / b.life;
        if (i < 1) {
            here = fireworksSparkShell(share - back / b.life, b);
            before = fireworksSparkShell(share - (back + 0.03) / b.life, b);
            light = 0.9 * smoothstep(1.0, 0.8, share);
        } else {
            float born = i / b.count, t = age - born * b.life, last = 0.25 + 0.35 * chance;
            float2 from = fireworksSparkShell(born, b), drop = float2((chance - 0.5) * 5 + b.wind, 3 + 5 * hash11(i + b.seed));
            here = from + drop * max(0.0, t - back);
            before = here - drop * 0.02;
            light = t < 0 || t > last ? 0 : 0.6 * (1 - t / last);
        }
    } else if (kind == fountain) {
        // Sparks thrown up from a roof or a raft for as long as the fountain burns.
        float cycle = 0.95 + 0.35 * chance, t = fract(age / cycle + hash11(i * 7.7 + b.seed)) * cycle;
        float round = floor(age / cycle + hash11(i * 7.7 + b.seed));
        float2 v = float2((hash11(i + round * 13 + b.seed) - 0.5) * 0.62, -(0.75 + 0.35 * hash11(i * 3 + round))) * b.radius * 2.7;
        float u = max(0.0, t - back * 0.4);
        here = b.origin + v * u + float2(b.wind * u, b.radius * 1.9 * u * u);
        before = here - (v + float2(b.wind, b.radius * 3.8 * u)) * 0.02;
        light = 0.75 * (1 - t / cycle) * smoothstep(0.0, 0.08, t) * smoothstep(0.0, 0.4, age) * smoothstep(b.life, b.life - 0.8, age);
        color = mix(b.colorB, b.colorA, saturate(t / cycle * 1.6));
    } else {
        float3 v = fireworksSparkVelocity(i, b);
        here = fireworksSparkPlace(i, v, age - back, b);
        before = fireworksSparkPlace(i, v, age - back - 0.02, b);
        float life = b.life * (0.72 + 0.28 * chance), t = age / life;
        light = smoothstep(1.0, kind == willow || kind == palm ? 0.35 : 0.55, t) * (0.72 + 0.28 * v.z);
        color = mix(b.colorA, b.colorB, smoothstep(0.32, 0.5, t + 0.1 * (chance - 0.5)));
        if (kind == ring && i >= b.count * 0.7) { color = b.colorB; }
        // White hot when the shell opens.
        color = mix(float4(1, 0.96, 0.9, 1), color, smoothstep(0.0, 0.22, age));
        // The stars start on top of each other; together they would be a flat white disc.
        light *= mix(0.03, 1.0, smoothstep(0.0, 0.42, age)) * (kind == palm ? 0.42 : 1.0) + (kind == palm ? 0.0 : 0.4) * exp(-pow((age - 0.45) * 6, 2.0));
        float beat = hash11(floor(age * 24) + i * 17.3 + b.seed);
        light *= mix(1.0, beat > 0.55 ? 1.5 : 0.25, b.glitter * smoothstep(0.35, 0.6, t));
        if (kind == crackle) {
            float pop = smoothstep(0.5, 0.62, t) * step(t, 1.0);
            light = mix(light, beat > 0.86 ? 3.2 : 0.06, pop);
            color = mix(color, float4(1, 0.95, 0.8, 1), pop);
        }
    }

    float2 way = here - before;
    way = dot(way, way) > 1e-8 ? normalize(way) : float2(0, -1);
    float2 across = float2(-way.y, way.x);
    float pixel = 1 / info.scale, head = b.size + pixel;
    float wide = row < 2 ? head : mix(b.size * 0.62, 0.12, float(row - 1) / (fireworksSparkRows - 2)) + pixel;
    float2 place = here + across * side * wide + (row == 0 ? way * head : row == 1 ? -way * head : float2(0));
    if (trail <= 0 && row > 1) { place = here; }

    float gone = row < 2 ? 0 : float(row - 1) / (fireworksSparkRows - 2);
    color *= light;
    if (row >= 2) {
        // Trails cool down; long gold ones break up into glitter.
        float dust = b.glitter > 0 || kind == willow ? 0.45 + 0.9 * hash11(floor((age - back) * 30) + i * 3.3) : 1;
        color *= (1 - gone) * 0.62 * dust;
    }
    if (mirrored) {
        float depth = (b.water - place.y) * 0.5;
        float swing = sin(place.y * 1.9 + b.ripple * 2.3) + 0.6 * sin(place.y * 0.8 - b.ripple * 1.4 + place.x * 0.1);
        place = float2(place.x + swing * (0.4 + 0.07 * depth), b.water + depth);
        color *= b.water > 0 && depth > 0 ? 0.42 * exp(-depth * 0.05) : 0;
    } else if (b.water > 0 && place.y > b.water) {
        color *= 0;
    }
    FireworksSparkOut out;
    // Burned out stars, and reflections below the bar, are thrown away before they cost anything.
    bool isGone = max(b.colorA.a * light, 0.0) < 0.004 || (mirrored && (b.water - here.y) * 0.5 + b.water > info.size.y / info.scale + 3);
    out.position = isGone ? float4(0, 0, -1, 1) : toClip(place * info.scale, info);
    out.local = float2(side, row == 0 ? -1 : row == 1 ? 1 : 1 + gone);
    out.color = color;
    return out;
}

fragment float4 fireworksSparkFragment(FireworksSparkOut in [[stage_in]], constant FireworksBurst &b [[buffer(1)]]) {
    float2 p = in.local;
    float shape = p.y <= 1 ? exp(-dot(p, p) * 2.6) : exp(-p.x * p.x * 2.6) * 0.85;
    float core = p.y <= 1 ? exp(-dot(p, p) * 7.0) : 0;
    float3 light = in.color.rgb * shape * 1.25 + core * 0.55 * max(in.color.r, max(in.color.g, in.color.b));
    return float4(light, b.cover * saturate(max(light.r, max(light.g, light.b))));
}
