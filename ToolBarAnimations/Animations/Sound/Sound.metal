#include "../../Rendering/Common.h"

// Must match SoundScene.Uniforms.
struct SoundUniforms {
    float4 colors[3];
    float reach;
    float lineWidth;
    float phase;
    float trail;
    float glow;
    float glowRadius;
    float taper;
    int count;
    int style;     // 0 hills, 1 layers, 2 flow, 3 wave
    int centered;
    int resting;
    int byLevel;
};

// Catmull-Rom curve through the values, t in 0...1.
static float curve(const device float *v, int count, float t) {
    float position = saturate(t) * (count - 1);
    int i = min(int(position), count - 1);
    float f = position - i;
    float a = v[max(0, i - 1)], b = v[i], c = v[min(count - 1, i + 1)], d = v[min(count - 1, i + 2)];
    return clamp(b + 0.5 * f * (c - a + f * (2 * a - 5 * b + 4 * c - d + f * (3 * (b - c) + d - a))), -1.0, 1.0);
}

static float ends(float x, constant FrameInfo &info, float width) {
    float t = saturate(min(x, info.size.x - x) / width);
    return t * t * (3 - 2 * t);
}

// A stroke along y = height(x), with an even weight on slopes, plus its glow.
static float4 stroke(float distance, float slope, float4 color, float width, constant SoundUniforms &u) {
    float d = abs(distance) / sqrt(1 + slope * slope);
    float halo = u.glow > 0 ? u.glow * 0.6 * exp(-d * d / (u.glowRadius * u.glowRadius)) : 0;
    return color * max(cover(d - width / 2), halo);
}

fragment float4 soundFragment(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                              constant SoundUniforms &u [[buffer(1)]], const device float *data [[buffer(2)]]) {
    float2 p = pixelAt(in.position, info);
    float t = p.x / info.size.x, dt = 1 / info.size.x, middle = info.size.y / 2, ground = middle + u.reach / 2;
    float end = ends(p.x, info, u.taper);
    float4 gradient = mix(u.colors[0], u.colors[2], t), result = 0;

    if (u.style == 2) {
        const float3 turns = float3(1.1, 1.6, 2.2) * u.taper, speeds = float3(1, -1.3, 1.7), offsets = float3(0, 1.9, 4.1);
        float energy = data[0] + data[1] + data[2], envelope = 4 * t * (1 - t), span = (u.reach - u.lineWidth) / 2;
        for (int k = 0; k < 3; k++) {
            float strength = min(1.0, 0.15 * energy + 0.85 * data[k]), size = envelope * envelope * strength * span;
            float angle = t * turns[k] * 2 * M_PI_F + u.phase * speeds[k] + offsets[k];
            float y = sin(angle) * size, slope = cos(angle) * size * turns[k] * 2 * M_PI_F * dt;
            float4 color = u.byLevel ? mix(u.colors[0], u.colors[2], strength) : u.colors[k];
            result = over(color * 0.33 * cover(abs(p.y - middle) - abs(y)), result);
            float visible = u.resting ? max(0.3, min(1.0, strength * 4)) : min(1.0, strength * 6);
            result = over(stroke(p.y - middle + y, slope, color, u.lineWidth * 0.8, u) * visible * saturate(envelope * 3), result);
        }
        return dithered(result, p);
    }

    if (u.style == 3) {
        float span = max(1.0, (u.reach - u.lineWidth) / 2);
        for (int k = 2; k >= 0; k--) {
            float strength = k == 0 ? 1 : k == 1 ? u.trail * 0.6 : u.trail * 0.35;
            if (strength <= 0) { continue; }
            const device float *v = data + k * u.count;
            float level = curve(v, u.count, t) * end, next = curve(v, u.count, t + dt) * end;
            if (!u.resting) { strength *= saturate(abs(level) * 40 + data[3 * u.count]); }
            float4 color = u.byLevel ? mix(u.colors[0], u.colors[2], abs(level)) : gradient;
            result = over(stroke(p.y - middle + level * span, (next - level) * span, color, u.lineWidth, u) * strength * saturate(end * 1.5), result);
        }
        return result;
    }

    float base = u.centered ? middle : ground, reach = u.centered ? u.reach / 2 : u.reach;
    float height = u.centered ? abs(p.y - base) : base - p.y;
    if (u.style == 1) {
        // Tallest and slowest at the back; each layer sways on its own.
        const float3 sizes = float3(0.55, 0.78, 1), rates = float3(0.4, 0.65, 0.5), starts = float3(4, 2, 0);
        for (int k = 2; k >= 0; k--) {
            float shift = 0.09 * sin(u.phase * rates[k] + starts[k]);
            float size = max(0.0, curve(data + k * u.count, u.count, t + shift)) * end * reach * sizes[k];
            float shade = 0.62 + 0.38 * saturate(height / max(size, 1.0));
            if (height > -0.5) { result = over(u.colors[k] * 0.8 * shade * cover(height - max(size, u.resting ? info.scale / 2 : 0)), result); }
        }
        return dithered(result, p);
    }

    float level = max(0.0, curve(data, u.count, t)) * end, next = max(0.0, curve(data, u.count, t + dt)) * end;
    float size = level * (reach - u.lineWidth / 2), slope = (next - level) * reach;
    float4 color = u.byLevel ? mix(u.colors[0], u.colors[2], level) : gradient;
    if (height > -0.5) { result = color * cover(height - size) * mix(0.08, 0.6, saturate(height / max(size, 1.0))); }
    float visible = u.resting ? max(0.25, min(1.0, size / u.lineWidth)) : min(1.0, size / u.lineWidth);
    return dithered(over(stroke(height - size, slope, color, u.lineWidth, u) * visible, result), p);
}
