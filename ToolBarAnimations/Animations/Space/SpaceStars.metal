#include "SpaceCommon.h"

// Must match SpaceScene.Star.
struct SpaceStar {
    float4 color;
    float2 place;   // points, x inside one loop of the panorama
    float depth;    // 0 far, 1 near
    float size;
    float phase;
    float spikes;
};

struct SpaceStarOut {
    float4 position [[position]];
    float2 local;                    // points
    float4 color [[flat]];
    float size [[flat]];
    float spikes [[flat]];
};

vertex SpaceStarOut spaceStarVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                               constant FrameInfo &info [[buffer(0)]], constant SpaceUniforms &u [[buffer(1)]],
                               const device SpaceStar *stars [[buffer(2)]]) {
    SpaceStar star = stars[instance];
    float speed = 0.25 + 0.75 * star.depth;
    float loop = u.loop + 60;
    float x = fract((star.place.x - u.drift * speed) / loop) * loop - 30;
    float2 center = float2(x, star.place.y) - u.shift / info.scale * speed;
    float shimmer = 1 - u.twinkle * 0.45 * (0.5 + 0.5 * sin(u.time * (1 + 2.3 * fract(star.phase * 7.1)) + star.phase * 40));
    // Light passing near the hole is pushed outward.
    if (u.hole.z > 0) {
        float2 d = center - u.hole.xy / info.scale;
        float away = max(length(d), 0.5), ring = u.hole.z / info.scale * 1.9;
        center += d / away * ring * ring / (away + ring * 0.4);
    }
    float spikes = star.spikes * u.spikes;
    float reach = star.size * (spikes > 0 ? 9 : 2.6);
    SpaceStarOut out;
    out.local = (float2(id & 1, id >> 1) * 2 - 1) * reach;
    out.position = toClip((center + out.local) * info.scale, info);
    out.color = star.color * shimmer;
    out.size = star.size;
    out.spikes = spikes;
    return out;
}

fragment float4 spaceStarFragment(SpaceStarOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                                  constant SpaceUniforms &u [[buffer(1)]]) {
    float2 d = in.local / in.size;
    float away = dot(d, d);
    float core = exp(-away * 1.6);
    float3 light = mix(in.color.rgb, float3(1), core * 0.7) * core;
    if (in.spikes > 0) {
        float r = sqrt(away), edge = saturate(1 - r / 9);
        float2 a = abs(d);
        float cross = exp(-a.y * 4.5) * exp(-a.x * 0.5) + exp(-a.x * 4.5) * exp(-a.y * 0.5);
        light += in.color.rgb * (cross * 0.65 + 0.14 * exp(-r * 0.75)) * edge * in.spikes;
    }
    return float4(light, u.daylight * max(light.r, max(light.g, light.b)) * 0.5);
}

// MARK: Warp

struct SpaceWarpOut {
    float4 position [[position]];
    float2 local;                    // along 0...1, across -1...1
    float4 color [[flat]];
};

// Stars stream out from the camera housing. Each one is a line between where it was and where it is.
vertex SpaceWarpOut spaceWarpVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                               constant FrameInfo &info [[buffer(0)]], constant SpaceUniforms &u [[buffer(1)]],
                               const device SpaceStar *stars [[buffer(2)]]) {
    SpaceStar star = stars[instance];
    float age = u.warpTime * (0.10 + 0.13 * star.depth) + star.phase * 7;
    float round = floor(age), t = age - round;
    float2 r = float2(hash11(round * 7.3 + star.phase * 913), hash11(round * 3.1 + star.phase * 517));
    float span = info.size.x / info.scale / 2 + 40;
    // Most stars pass close to the bar's own plane; a few cross it steeply near the middle.
    float shape = info.size.y / info.size.x;
    float slope = (r.x - 0.5) * shape * (r.y > 0.45 ? 4.5 : 1 + 190 * r.y * r.y);
    float side = fract(star.phase * 61) < 0.5 ? -1 : 1;
    float now = span * (exp(4.2 * t) - 1) / 65.7;
    float then = span * max(0.0, exp(4.2 * (t - 0.055 * (0.4 + u.warp) * clamp(900 / span, 1.0, 2.4))) - 1) / 65.7;
    float along = id & 1, across = float(id >> 1) * 2 - 1;
    float x = mix(then, now, along), wide = star.size * (0.35 + 0.9 * t);
    float2 center = info.size / info.scale / 2 - u.shift / info.scale;
    SpaceWarpOut out;
    out.position = toClip((center + float2(side * x, slope * x + across * (wide + 0.5))) * info.scale, info);
    out.local = float2(along, across * (wide + 0.5) / wide);
    float shine = smoothstep(0.0, 0.3, t) * (0.35 + 0.65 * star.depth);
    out.color = float4(mix(star.color.rgb, u.gasC.rgb, 0.45), 1) * shine;
    return out;
}

fragment float4 spaceWarpFragment(SpaceWarpOut in [[stage_in]], constant SpaceUniforms &u [[buffer(1)]]) {
    float a = in.local.x, body = a * a * exp(-in.local.y * in.local.y * 2.2) * smoothstep(1.0, 0.97, a);
    float3 light = in.color.rgb * body + body * body * 0.5 * in.color.a;
    return float4(light, u.daylight * body * 0.5);
}
