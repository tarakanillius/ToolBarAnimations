#include "../../Rendering/Common.h"

// Must match LavaScene.Uniforms.
struct LavaUniforms {
    float4 hot, cool, edge, liquid;
    float2 touch;
    float clock, threshold;
    float glow, gloss, rim;
    float pools, background, size;
    float turbulence;
    float bin;
    int bins;
};

// The fluid at one pixel.
struct LavaField {
    float density;   // above the threshold is inside
    float2 slope;
    float heat;
    float reach;     // turns the slope into a direction: 1 at the rim of a lone drop
};

struct LavaSurface {
    float cover;     // 1 inside
    float3 normal;   // like a drop: flat in the middle, steep at the rim
};

static LavaField lavaField(float2 p, constant FrameInfo &info, constant LavaUniforms &u, const device float *data) {
    LavaField field = { 0, 0, 0, 0 };
    int b = clamp(int(p.x / u.bin), 0, u.bins - 1);
    int first = int(data[b * 2]), count = int(data[b * 2 + 1]);
    const device float *blobs = data + u.bins * 2 + first * 4;
    for (int i = 0; i < count; i++) {
        float2 d = p - float2(blobs[i * 4], blobs[i * 4 + 1]);
        float k = 1 - dot(d, d) * blobs[i * 4 + 2];
        if (k <= 0) { continue; }
        // The cube fades in so gently that merged drops show no seam.
        float strength = k * k * k;
        field.density += strength;
        field.slope -= 6 * k * k * blobs[i * 4 + 2] * d;
        field.heat += strength * blobs[i * 4 + 3];
        field.reach += strength * rsqrt(blobs[i * 4 + 2]);
    }
    float weight = field.density, rim = 1 - pow(u.threshold, 1.0 / 3);
    field.reach /= sqrt(rim);
    if (u.pools > 0) {
        float h = info.size.y, x = p.x / h;
        float low = h * (0.34 + 0.2 * sin(x * 1.1 + u.clock * 0.13) + 0.13 * sin(x * 2.3 - u.clock * 0.19));
        float k = 1 - (h - p.y) / max(low, 2.0);
        if (k > 0) {
            field.density += k * k * k;
            field.slope.y += 3 * k * k / max(low, 2.0);
            field.heat += k * k * k;
            field.reach += k * k * k * 2 * low * (1 - k) / rim;
            weight += k * k * k;
        }
        float high = h * (0.22 + 0.17 * sin(x * 1.7 - u.clock * 0.11 + 2));
        k = 1 - p.y / max(high, 2.0);
        if (k > 0) {
            field.density += k * k * k;
            field.slope.y -= 3 * k * k / max(high, 2.0);
            field.reach += k * k * k * 2 * high * (1 - k) / rim;
            weight += k * k * k;
        }
    }
    field.heat /= max(weight, 0.001);
    field.reach /= max(weight, 0.001);
    return field;
}

static LavaSurface lavaSurface(LavaField field, float threshold) {
    float steep = length(field.slope);
    // Distance to the rim in pixels, which gives a one pixel wide edge at any size.
    float distance = (field.density - threshold) / max(steep, 0.004);
    // Two estimates of how far out this pixel is, 0 in the middle and 1 at the rim. The slope is
    // smooth where drops meet, the density is right near the rim; take the smaller, softly.
    float root = pow(max(field.density, 0.001), 1.0 / 3), fill = 1 - root;
    float outer = (fill + sqrt(fill * fill + 0.01)) * 0.5 / (1 - pow(threshold, 1.0 / 3));
    float tilt = steep * field.reach / (6 * root * root), tilt2 = tilt * tilt;
    float2 side = -field.slope / max(steep, 1e-5) * min(1.0, 1.05 * tilt * sqrt(outer / sqrt(tilt2 * tilt2 + outer * outer)));
    return { saturate(distance + 0.5), float3(side, sqrt(saturate(1 - dot(side, side)))) };
}

static bool lavaIsHidden(float2 p, constant FrameInfo &info) {
    return p.x > info.notch.x + 24 && p.x < info.notch.y - 24;
}

// Liquid behind the drops: warm at the bottom where the lamp is, with faint slow drops far away.
static float3 lavaLiquid(float2 p, constant FrameInfo &info, constant LavaUniforms &u) {
    float2 q = p / info.size.y;
    float3 color = u.liquid.rgb * (0.75 + 0.5 * noise1(q.x * 0.5 + 3)) * mix(0.55, 1.15, q.y);
    float lamp = 0.6 + 0.4 * noise1(q.x * 0.35 - 7 + u.clock * 0.01);
    color += mix(u.cool.rgb, u.hot.rgb, 0.25) * exp((q.y - 1.05) * 3.2) * 0.42 * lamp * (0.3 + u.glow);
    // Out of focus drops give the liquid depth.
    for (int i = 0; i < 2; i++) {
        float cellWidth = 1.5 + i * 0.9, x = q.x / cellWidth + i * 0.37 + u.clock * (0.004 - 0.007 * i), cell = floor(x);
        float2 seed = hash22(float2(cell, 11 + i));
        float y = 0.5 + 0.55 * sin(u.clock * (0.07 + 0.05 * seed.x) + seed.y * 40);
        float2 d = float2((fract(x) - 0.5) * cellWidth, (q.y - y) * 0.92);
        float r = 0.17 + 0.16 * seed.x;
        color += mix(u.cool.rgb, u.hot.rgb, q.y * 0.5) * (1 - smoothstep(r - 0.08, r + 0.13, length(d))) * 0.13;
    }
    return color;
}

fragment float4 lavaWax(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                        constant LavaUniforms &u [[buffer(1)]], const device float *data [[buffer(2)]]) {
    float2 p = pixelAt(in.position, info);
    if (lavaIsHidden(p, info)) { return 0; }
    float level = p.y / info.size.y;
    LavaField field = lavaField(p, info, u, data);
    LavaSurface s = lavaSurface(field, u.threshold);

    float4 color = 0;
    if (s.cover < 1) {
        if (u.background > 0) { color = float4(lavaLiquid(p, info, u), 1); }
        // Light that leaks out of the wax into the liquid.
        float halo = saturate(field.density / u.threshold);
        color.rgb += mix(u.cool.rgb, u.hot.rgb, field.heat * 0.6) * halo * halo * 0.5 * u.glow;
    }
    if (s.cover > 0) {
        float3 n = s.normal;
        float warmth = saturate(field.heat * 0.55 + level * 0.6 - 0.12);
        float3 base = mix(u.cool.rgb, u.hot.rgb, warmth * warmth * (3 - 2 * warmth));
        // Lit from the lamp below, with light scattering through the soft edges.
        float below = saturate(0.5 + 0.5 * n.y), core = n.z * n.z;
        float3 wax = base * (0.12 + 0.62 * below + 0.26 * core);
        wax += u.hot.rgb * pow(below, 3.0) * (1 - n.z) * 0.55 * (0.4 + u.glow);
        wax += base * base * core * 0.5 * u.glow;
        wax *= mix(1.0, 0.62, saturate(-n.y) * (1 - core));
        // A thin colored rim on the upper side and the reflection of a window.
        float fresnel = pow(1 - n.z, 2.2);
        wax += u.edge.rgb * fresnel * (0.35 + 0.65 * saturate(-n.y - n.x * 0.4)) * u.rim * 0.9;
        float toward = saturate(dot(n, normalize(float3(-0.45, -0.62, 0.95))));
        float shine = pow(toward, 90.0) * 0.75 + pow(toward, 14.0) * 0.14;
        float glint = pow(saturate(dot(n, normalize(float3(0.5, 0.55, 0.8)))), 40.0) * 0.18;
        wax += (shine + glint) * u.gloss * mix(u.edge.rgb, float3(1), 0.7);
        color = over(float4(wax, 1) * s.cover, color);
    }
    return dithered(min(color, 1.0), p);
}

// What a polished drop sees: a dark room with softboxes above and a warm floor.
static float3 lavaRoom(float3 r, constant LavaUniforms &u, float shift) {
    float up = -r.y;
    float3 color = mix(u.cool.rgb * 1.1, u.cool.rgb * 0.15, smoothstep(-0.05, 0.35, up));
    color += u.hot.rgb * 0.16 * (1 - smoothstep(-0.5, 0.05, up));
    color += u.edge.rgb * 0.5 * exp(-abs(up + 0.04) * 11);
    color += u.hot.rgb * 0.3 * (1 - smoothstep(-1.0, -0.25, up));
    // Two softboxes with a gap between them, and a narrow strip light.
    float box = smoothstep(0.3, 0.42, up) * (1 - smoothstep(0.8, 0.95, up)), across = r.x + shift;
    box *= smoothstep(-0.72, -0.62, across) * (1 - smoothstep(0.08, 0.18, across))
         + 0.5 * smoothstep(0.36, 0.42, across) * (1 - smoothstep(0.54, 0.62, across));
    color += u.hot.rgb * box;
    color += u.hot.rgb * 0.55 * saturate(1 - abs(up + 0.42 + r.x * 0.12) * 13) * (1 - smoothstep(0.3, 0.7, abs(r.x)));
    return color;
}

fragment float4 lavaChrome(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                           constant LavaUniforms &u [[buffer(1)]], const device float *data [[buffer(2)]]) {
    float2 p = pixelAt(in.position, info);
    if (lavaIsHidden(p, info)) { return 0; }
    float2 q = p / info.size.y;
    LavaField field = lavaField(p, info, u, data);
    LavaSurface s = lavaSurface(field, u.threshold);
    float4 color = 0;
    if (s.cover < 1) {
        if (u.background > 0) {
            float3 wall = u.liquid.rgb * (1.5 - q.y * 0.9) * (0.7 + 0.6 * noise1(q.x * 0.6));
            wall += u.edge.rgb * 0.1 * exp(-abs(q.y - 0.05) * 5) * noise1(q.x * 0.9 + 5 + u.clock * 0.02);
            color = float4(wall, 1);
        }
        // Light thrown by the metal, and the dark gap right around it.
        float halo = saturate(field.density / u.threshold);
        color.rgb *= 1 - 0.5 * halo * halo * halo;
        color.rgb += u.edge.rgb * halo * halo * 0.22 * u.glow;
    }
    if (s.cover > 0) {
        float3 n = s.normal;
        // Slow ripples keep the metal alive.
        float wobble = 0.05 + 0.13 * u.turbulence;
        n.xy += wobble * n.z * float2(sin(q.y * 7 + q.x * 5 + u.clock * 0.5), sin(q.x * 8.5 - u.clock * 0.42));
        n = normalize(n);
        float3 r = reflect(float3(0, 0, -1), n);
        float3 metal = lavaRoom(r, u, 0.12 * sin(q.x * 0.8 + u.clock * 0.05)) * (0.55 + 0.5 * u.gloss);
        float fresnel = pow(1 - s.normal.z, 4.0);
        metal += u.edge.rgb * fresnel * u.rim * (0.35 + 0.65 * saturate(s.normal.x * 0.6 + s.normal.y));
        // Edges darken first, so the drop keeps a crisp outline.
        metal *= 1 - 0.45 * smoothstep(0.55, 0.92, 1 - s.normal.z) * (1 - u.rim * 0.4);
        color = over(float4(metal, 1) * s.cover, color);
    }
    return dithered(min(color, 1.0), p);
}

// Color of a thin film; `thickness` is in wavelengths of green light.
static float3 lavaFilm(float thickness) {
    return 0.5 - 0.5 * cos(thickness * float3(0.83, 1.0, 1.2) * 6.2832);
}

fragment float4 lavaBubbles(FullOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                            constant LavaUniforms &u [[buffer(1)]], const device float *data [[buffer(2)]]) {
    float2 p = pixelAt(in.position, info);
    if (lavaIsHidden(p, info)) { return 0; }
    float2 q = p / info.size.y;
    LavaField field = lavaField(p, info, u, data);
    LavaSurface s = lavaSurface(field, u.threshold);
    float4 color = 0;
    float3 n = s.normal;
    // The wall behind bends where a bubble is in front of it.
    float2 seen = q + n.xy * (1 - n.z) * 0.35 * s.cover;
    if (u.background > 0) {
        float3 wall = u.liquid.rgb * (1.25 - 0.5 * seen.y);
        float a = noise1(seen.x * 0.45 + u.clock * 0.011), b = noise1(seen.x * 0.6 + 40 - u.clock * 0.014);
        wall += u.cool.rgb * 0.2 * a * a * (1 - seen.y * 0.6) + u.hot.rgb * 0.17 * b * b * seen.y;
        color = float4(wall, 1);
    }
    if (s.cover > 0) {
        // Soap drains down: thin and dark on top, thicker and wilder below.
        float2 w = q * 2.2 / u.size + float2(0, u.clock * 0.05);
        float swirl = noise2(w + 1.6 * noise2(w * 0.8 + u.clock * 0.07));
        float thickness = 0.35 + 1.5 * (1 - n.z) + (0.5 + 1.4 * u.turbulence) * swirl + 0.35 * n.y;
        float3 film = lavaFilm(thickness) * mix(float3(1), mix(u.cool.rgb, u.hot.rgb, swirl), 0.45);
        float edge = 1 - n.z, body = 0.13 + 0.85 * edge + 0.5 * pow(edge, 5.0);
        float3 light = film * body * (0.5 + 0.8 * u.glow);
        light += u.edge.rgb * pow(edge, 5.0) * u.rim * 0.7;
        // A curved highlight in front, and its small copy upside down on the back wall.
        float2 back = n.xy - float2(0.52, 0.55);
        float ring = length(n.xy), around = dot(n.xy, normalize(float2(-0.65, -0.76))) / max(ring, 0.01);
        float pane = smoothstep(0.62, 0.7, ring) * (1 - smoothstep(0.78, 0.86, ring)) * smoothstep(0.86, 0.95, around);
        light += (pane * 0.75 + exp(-dot(back, back) * 70) * 0.35) * u.gloss * u.edge.rgb;
        color.rgb = color.rgb * (1 - 0.25 * edge * s.cover) + light * s.cover;
        color.a = max(color.a, s.cover * saturate(body * 0.6));
    } else {
        float halo = saturate(field.density / u.threshold);
        color.rgb += u.cool.rgb * halo * halo * 0.07 * u.glow;
    }
    return dithered(min(color, 1.0), p);
}
