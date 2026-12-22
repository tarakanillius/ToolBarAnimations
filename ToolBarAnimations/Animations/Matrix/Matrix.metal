#include "../../Rendering/Common.h"

// Must match MatrixScene.Uniforms.
struct MatrixUniforms {
    float4 head, body, tail, second;
    float4 ripples[4];      // x, y, radius, strength
    int4 word[4];           // atlas pictures, -1 is a space
    float4 wordPlace;       // first column, row, length, progress 0...1
    float2 cell;            // pixels
    float2 origin;
    float clock, mutation;
    float trail;            // glyphs
    float density;
    float softness;         // mip levels of blur
    float brightness;
    float glow;
    float seed;
    float surge;            // x of a wave of light, far outside when there is none
    int columns, rows;
    int glyphs;
    int flow;               // 0 down, 1 to the right, 2 to the left
    int blend;              // 0 one color, 1 across the bar, 2 drifting, 3 per stream
    int flips;
    int solid;              // dark ink on a light menu bar
};

struct MatrixOut {
    float4 position [[position]];
    float2 uv;
    float4 ink [[flat]];
    float4 halo [[flat]];
    uint glyph [[flat]];
};

// How much the letter with this index has settled out of the rain, 0...1.
static float matrixResolved(float progress, float order) {
    return smoothstep(0.06 + order * 0.22, 0.16 + order * 0.22, progress) * (1 - smoothstep(0.76 + order * 0.14, 0.86 + order * 0.14, progress));
}

// One glyph of the grid. Glyphs stay where they are; the light falls through them.
vertex MatrixOut matrixGlyphVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                   constant MatrixUniforms &u [[buffer(1)]]) {
    MatrixOut out;
    out.position = float4(-2, -2, 0, 1);
    out.uv = 0;
    out.ink = out.halo = 0;
    out.glyph = 0;

    int column = int(instance) % u.columns, row = int(instance) / u.columns;
    float2 center = u.origin + (float2(column, row) + 0.5) * u.cell;
    if (info.notch.y > 0 && center.x > info.notch.x + u.cell.x && center.x < info.notch.y - u.cell.x) { return out; }

    float lane = u.flow == 0 ? column : row;
    float along = u.flow == 0 ? row : u.flow == 1 ? column : u.columns - 1 - column;
    float count = u.flow == 0 ? u.rows : u.columns;
    float4 laneRandom = float4(hash22(float2(lane, u.seed)), hash22(float2(lane, u.seed + 31)));

    // Drops follow each other through a lane; `behind` counts glyphs since the last one passed.
    float period = u.flow == 0 ? count + 1 + u.trail * (0.35 + 0.9 * laneRandom.z) : u.trail * (0.9 + 1.1 * laneRandom.z);
    float drops = (u.clock * (0.55 + 0.9 * laneRandom.x) - along) / period + laneRandom.y * 61;
    float drop = floor(drops), behind = (drops - drop) * period;
    float2 dropRandom = hash22(float2(drop, lane + u.seed * 7));
    float exists = step(dropRandom.x, u.density);
    float length = u.trail * (0.45 + 0.75 * dropRandom.y);
    float light = exists * exp(-1.7 * behind / length) * saturate((period - behind) * 0.4) * saturate(behind * 3 + 0.25);
    float white = exists * smoothstep(1.5, 0.35, behind) * saturate(behind * 4 + 0.2);

    // Glyphs change on their own, more often right behind the head.
    float cellRandom = hash21(float2(column, row) + u.seed * 13), steady = hash21(float2(row, column) + u.seed * 5);
    float haste = u.mutation * (0.12 + 0.9 * steady * steady * steady) + (behind < 3 ? u.mutation * 0.7 : 0);
    float turn = 0;

    float ripple = 0;
    for (int i = 0; i < 4; i++) {
        float4 r = u.ripples[i];
        float d = distance(center, r.xy) - r.z;
        ripple += r.w * exp(-d * d / (90 * info.scale * info.scale));
    }
    float touch = saturate(1.4 - distance(center, info.pointer) / (20 * info.scale));
    ripple = saturate(ripple + touch * 0.55);
    if (ripple > 0.12) { haste = 9; }

    float epoch = info.time * haste + cellRandom * 50;
    float glyph = floor(hash21(float2(floor(epoch), cellRandom * 977)) * u.glyphs);
    float mirrored = 1;
    if (u.flips) {
        // The glyph turns around its own axis while it changes.
        turn = saturate(fract(epoch) / clamp(0.16 * haste, 0.05, 0.45));
        mirrored = (hash11(floor(epoch) + cellRandom * 91) > 0.5 ? 1.0 : -1.0) * max(0.12, sin(turn * M_PI_2_F));
    }
    light *= 0.72 + 0.28 * sin(info.time * (0.7 + 2.5 * steady) + cellRandom * 60);
    light = max(light, ripple * (0.35 + 0.4 * cellRandom));
    white = max(white, ripple * 0.5 * step(0.6, cellRandom));

    float surge = (center.x - u.surge) / (46 * info.scale);
    surge = exp(-surge * surge) * step(0.25, cellRandom);
    light = max(light, surge * 0.75);
    white = max(white, surge * 0.45);

    // A little calmer where the menu text sits.
    if (info.size.x > 1000) {
        float middle = smoothstep(0.46, 0.3, abs(center.y / info.size.y - 0.5));
        light *= 1 - 0.18 * middle;
        white *= 1 - 0.3 * middle;
    }

    // Hidden words: letters flicker faster and faster, lock in one by one, and dissolve again.
    float swell = 1;
    if (u.wordPlace.z > 0) {
        float2 inWord = float2(column, row) - u.wordPlace.xy;
        float2 outside = max(float2(-inWord.x, abs(inWord.y)), float2(inWord.x - u.wordPlace.z + 1, 0));
        float hush = smoothstep(0.0, 0.2, u.wordPlace.w) * smoothstep(1.0, 0.85, u.wordPlace.w);
        if (outside.x <= 1.5 && outside.y <= 1.5) {
            light *= 1 - 0.75 * hush;
            white *= 1 - hush;
        }
        if (outside.x <= 0 && outside.y < 0.5) {
            int i = int(inWord.x);
            float order = hash11(i * 3.7 + u.wordPlace.x), resolved = matrixResolved(u.wordPlace.w, order);
            int letter = u.word[i / 4][i % 4];
            if (resolved > 0.5) { glyph = letter; mirrored = 1; }
            else if (hush > 0.05) { glyph = floor(hash21(float2(floor(info.time * 12), i)) * u.glyphs); }
            if (letter >= 0) {
                light = max(light, hush * (0.35 + 0.65 * resolved));
                white = max(white, resolved * (0.5 + 0.5 * smoothstep(1.0, 0.6, resolved)));
                swell = 1 + 0.12 * resolved;
            } else {
                light *= 1 - hush;
            }
        }
    }

    light *= u.brightness;
    if (light < 0.015 || glyph < 0) { return out; }

    float tone = u.blend == 0 ? 0 : u.blend == 1 ? smoothstep(0.04, 0.96, center.x / info.size.x)
        : u.blend == 2 ? 0.5 + 0.5 * sin(center.x / info.size.x * 7 - info.time * 0.25) : step(0.5, laneRandom.w);
    float3 body = mix(u.body.rgb, u.second.rgb, tone);
    float3 tail = mix(u.tail.rgb, u.second.rgb * 0.45, tone);
    float3 color = mix(tail, body, saturate(light * 1.7));
    color = mix(color, u.head.rgb, white);

    float2 corner = float2(id & 1, id >> 1);
    // Only bright glyphs in focus need the outer half of their picture, where the glow is.
    float reach = u.solid ? 0.6 : u.softness < 0 && light + white > 0.3 ? 1.0 : 0.7;
    float2 halfSize = u.cell.y * swell * reach;
    float2 local = (corner * 2 - 1) * halfSize;
    local.x *= mirrored;
    out.position = toClip(center + local, info);
    out.uv = 0.5 + (corner - 0.5) * reach;
    out.glyph = uint(glyph);
    out.ink = float4(color, 1) * saturate(light * 1.15 + white * 0.4 * u.brightness);
    out.halo = float4(mix(body, u.head.rgb, white * 0.35), 0) * u.glow * (light * 0.35 + white * 1.1 * u.brightness);
    return out;
}

fragment float4 matrixGlyph(MatrixOut in [[stage_in]], constant MatrixUniforms &u [[buffer(1)]],
                            texture2d_array<float> atlas [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_zero);
    float shape = atlas.sample(smooth, in.uv, in.glyph, bias(u.softness)).a;
    float4 color = in.ink * saturate(shape * 1.25);
    if (u.solid) { return color; }
    // The blurred mip levels of the same picture serve as bloom.
    float bloom = atlas.sample(smooth, in.uv, in.glyph, bias(u.softness + 1.7)).a;
    float2 far = in.uv * 2 - 1;
    float wide = saturate(1 - dot(far, far));
    return color + in.halo * (bloom * 0.6 + wide * wide * 0.3);
}

// Must match MatrixScene.Screen.
struct MatrixScreen {
    float4 top, bottom;
    float4 fog;
    float scanlines;
    float backdrop;
    float glitch;   // y of a passing tear, negative when there is none
};

// The dark room behind the glyphs, with slow drifts of light.
fragment float4 matrixBackdrop(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant MatrixScreen &u [[buffer(1)]]) {
    float2 p = pixelAt(in.position, info), q = p / info.scale;
    float y = p.y / info.size.y;
    float3 color = mix(u.top.rgb, u.bottom.rgb, y);
    float drift = noise2(float2(q.x / 120 - info.time * 0.03, q.y / 45 + info.time * 0.05));
    drift *= noise2(float2(q.x / 47 + info.time * 0.05, q.y / 30 - info.time * 0.11)) + 0.25;
    color += u.fog.rgb * drift * (0.35 + 0.65 * y);
    return dithered(float4(color, 1) * u.backdrop, p);
}

// Tube monitor: scanlines, a bright refresh band rolling down, darker edges.
fragment float4 matrixScreen(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]], constant MatrixScreen &u [[buffer(1)]]) {
    float2 p = pixelAt(in.position, info);
    float line = 0.5 + 0.5 * cos(p.y / (1.5 * info.scale) * 2 * M_PI_F);
    float edge = abs(p.y / info.size.y * 2 - 1);
    float dark = u.scanlines * (0.55 * line + 0.45 * edge * edge * edge);
    float roll = fract(info.time * 0.11) * 1.6 - 0.3 - p.y / info.size.y;
    float beam = exp(-roll * roll * 60) * 0.07 + 0.02 * hash21(p + fract(info.time) * 91);
    float tear = u.glitch >= 0 ? cover(abs(p.y - u.glitch) - info.scale * 1.5) * step(0.35, noise1(p.x / 60 + floor(info.time * 24) * 17)) * 0.22 : 0;
    return float4(u.fog.rgb * (beam + tear) * u.scanlines * 3, dark * 0.75);
}
