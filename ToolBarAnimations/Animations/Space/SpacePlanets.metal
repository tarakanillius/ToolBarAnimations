#include "SpaceCommon.h"

// Must match SpaceScene.Planet.
struct SpacePlanet {
    float4 colorA, colorB, colorC, air;
    float4 sun, sunColor;
    float2 center;    // points
    float radius;
    float kind;       // 0 gas, 1 rock, 2 ice, 3 living, 4 molten
    float turn;       // radians the surface has rotated
    float lean;       // radians the axis leans
    float ring;       // outer edge of the rings in radii, 0 without
    float seed;
    float time;
    float padding;
};

struct SpacePlanetOut {
    float4 position [[position]];
    float2 local;     // in planet radii
};

vertex SpacePlanetOut spacePlanetVertex(uint id [[vertex_id]], constant FrameInfo &info [[buffer(0)]],
                                   constant SpacePlanet &planet [[buffer(1)]]) {
    float reach = max(planet.ring, 1 + 7 / planet.radius) + 0.05;
    SpacePlanetOut out;
    out.local = (float2(id & 1, id >> 1) * 2 - 1) * reach;
    out.position = toClip((planet.center + out.local * planet.radius) * info.scale, info);
    return out;
}

struct SpacePlanetSkin {
    float3 color;
    float3 glow;
    float bump;     // tilts the light a little
    float wet;
};

static SpacePlanetSkin spacePlanetSkin(float3 q, float lat, constant SpacePlanet &planet, float zoom, float time) {
    SpacePlanetSkin skin = { planet.colorA.rgb, 0, 0, 0 };
    float s = planet.seed;
    if (planet.kind < 0.5) {
        // Bands sheared by turbulence, and one long-lived storm.
        float3 flow = float3(q.x * 2.4, lat * 7, q.z * 2.4) + s;
        float curl = spaceLayers(flow + spaceNoise(flow * 1.7) * 1.4, 4) - 0.47;
        float place = lat + curl * 0.13;
        float band = noise1(place * 6.5 + s) * 0.65 + noise1(place * 19 + s * 3) * 0.35;
        float3 color = mix(planet.colorA.rgb, planet.colorB.rgb, smoothstep(0.25, 0.7, band));
        color = mix(color, planet.colorC.rgb, smoothstep(0.62, 0.85, noise1(place * 11 + 40 + s)) * 0.8);
        color *= 0.86 + 0.6 * curl + 0.18 * spaceNoise(float3(q.x * 9, lat * 60, q.z * 9) + s);
        float2 spot = float2(atan2(q.x, q.z), lat - 0.32);
        spot.x = (spot.x - 0.6) * 0.95;
        float storm = length(spot * float2(1, 2.1));
        float swirl = noise1(storm * 34 + atan2(spot.y * 2.1, spot.x) * 1.2 + 3.77);
        color = mix(color, planet.colorC.rgb * (0.75 + 0.4 * swirl), smoothstep(0.30, 0.2, storm));
        color *= 1 - 0.3 * smoothstep(0.06, 0.0, abs(storm - 0.27));
        skin.color = color * (1 - 0.25 * lat * lat);
    } else if (planet.kind < 1.5) {
        float land = spaceLayers(q * 2.2 * zoom + s, 5), fine = spaceLayers(q * 9 * zoom + s, 3);
        skin.color = mix(planet.colorA.rgb, planet.colorB.rgb, smoothstep(0.35, 0.62, land)) * (0.65 + 0.7 * fine);
        skin.bump = (land - spaceLayers((q + float3(-0.05, -0.03, 0)) * 2.2 * zoom + s, 5)) * 5;
        for (int i = 0; i < 16; i++) {
            float2 r = hash22(float2(i * 3.7 + s, i + 2 * s));
            float size = 0.07 + 0.26 * pow(hash11(i + s * 7), 3.0);
            float tall = r.x * 2 - 1, around = r.y * 6.283;
            float3 pit = float3(sqrt(1 - tall * tall) * float2(cos(around), sin(around)), tall).xzy;
            float3 d = q - pit;
            float away = length(d) / size;
            if (away > 1.5) { continue; }
            // Bright rim, shaded bowl.
            float slope = -smoothstep(0.0, 0.85, away) * smoothstep(1.0, 0.85, away) + smoothstep(0.9, 1.0, away) * smoothstep(1.5, 1.0, away) * 0.7;
            skin.bump += slope * dot(normalize(d + 1e-4), float3(-0.75, -0.5, 0.3)) * 1.1;
            skin.color *= 1 - 0.28 * smoothstep(1.0, 0.7, away);
        }
        skin.color = mix(skin.color, planet.colorC.rgb, smoothstep(0.86, 0.95, abs(lat) + 0.25 * (land - 0.5)));
    } else if (planet.kind < 2.5) {
        // Ice: smooth plains crossed by long cracks at several scales.
        float plain = spaceLayers(q * 1.8 * zoom + s, 4);
        float3 bend = q * 3 * zoom + plain * 1.5 + s;
        float crack = pow(1 - abs(spaceNoise(bend) * 2 - 1), 14.0) + 0.6 * pow(1 - abs(spaceNoise(bend * 2.3 + 9) * 2 - 1), 12.0);
        skin.color = mix(planet.colorA.rgb, planet.colorB.rgb, smoothstep(0.3, 0.65, plain)) * (0.85 + 0.3 * spaceNoise(q * 22 * zoom));
        skin.color = mix(skin.color, planet.colorC.rgb, saturate(crack) * 0.75);
        skin.wet = 0.35;
    } else if (planet.kind < 3.5) {
        float land = spaceLayers(q * 1.9 * zoom + s, 6);
        float shore = smoothstep(0.49, 0.505, land);
        float dry = spaceNoise(q * 3.1 * zoom + 8 + s);
        float3 ground = mix(planet.colorB.rgb, planet.colorC.rgb, smoothstep(0.35, 0.7, dry)) * (0.5 + 1.1 * spaceNoise(q * 13 * zoom));
        float3 sea = planet.colorA.rgb * (0.55 + 0.9 * smoothstep(0.36, 0.5, land));
        skin.color = mix(sea, ground, shore);
        skin.color = mix(skin.color, float3(0.92, 0.96, 1), smoothstep(0.8, 0.9, abs(lat) + 0.2 * (land - 0.5)));
        float3 wind = q * 2.6 * zoom + float3(time * 0.004, 0, 0);
        float cloud = spaceLayers(wind + spaceNoise(wind * 1.3) * 1.2 + 60, 5) + 0.3 * (spaceNoise(wind * 0.35 + 5) - 0.5) + 0.2 * (spaceNoise(wind * 7) - 0.5);
        cloud = smoothstep(0.52, 0.74, cloud);
        skin.color = mix(skin.color, float3(0.95, 0.97, 1), cloud * 0.9);
        float towns = smoothstep(0.62, 0.8, spaceNoise(q * 5 * zoom + 30)) * smoothstep(0.55, 0.8, spaceNoise(q * 34 * zoom));
        skin.glow = float3(1, 0.72, 0.35) * towns * shore * (1 - cloud) * 1.3;
        skin.wet = (1 - shore) * (1 - cloud);
    } else {
        float crust = spaceLayers(q * 2.4 * zoom + s, 5);
        float seam = 1 - abs(spaceLayers(q * 3.2 * zoom + 20 + s, 4) * 2 - 0.94);
        skin.color = mix(planet.colorA.rgb, planet.colorB.rgb, crust) * (0.5 + crust);
        skin.glow = mix(planet.colorC.rgb, float3(1, 0.85, 0.5), smoothstep(0.93, 1.0, seam)) * pow(saturate(seam), 9.0) * (0.55 + 0.9 * spaceNoise(q * 2 + time * 0.06));
    }
    return skin;
}

fragment float4 spacePlanetFragment(SpacePlanetOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                                    constant SpacePlanet &planet [[buffer(1)]]) {
    if (spaceHidden(in.position.x, info)) { return 0; }
    float2 p = in.local;
    float r = length(p), pixel = 1 / (planet.radius * info.scale);
    float3 sun = planet.sun.xyz;
    float c = cos(planet.lean), s = sin(planet.lean);
    float3 axis = float3(s * 0.94, -c * 0.94, 0.34);

    float4 color = 0;
    float inside = saturate(0.5 + (1 - r) / pixel);
    if (inside > 0) {
        float3 n = float3(p, sqrt(max(0.0, 1 - r * r)));
        if (r > 1) { n = normalize(n); }
        float3 east = normalize(cross(axis, float3(0, 0, 1))), front = cross(east, axis);
        float lat = dot(n, axis);
        float a = dot(n, east), b = dot(n, front);
        float ct = cos(planet.turn), st = sin(planet.turn);
        float3 q = float3(a * ct - b * st, lat, a * st + b * ct);
        float zoom = clamp(planet.radius / 60, 1.0, 9.0);
        SpacePlanetSkin skin = spacePlanetSkin(q, lat, planet, zoom, planet.time);
        float facing = dot(n, sun) + skin.bump * 0.16;
        float day = smoothstep(-0.10, 0.42, facing) * (0.35 + 0.65 * saturate(facing + 0.25));
        if (planet.ring > 0) {
            // Shadow of the rings on the cloud tops.
            float t = -dot(n, axis) / dot(sun, axis);
            float hit = length(n + sun * t);
            if (t > 0 && hit > 1.3 && hit < planet.ring) { day *= 0.45 + 0.35 * noise1(hit * 21); }
        }
        float3 light = skin.color * (day * planet.sunColor.rgb + 0.012 + planet.air.rgb * planet.air.a * 0.09 * smoothstep(-0.3, 0.3, facing));
        light += skin.glow * smoothstep(0.25, -0.12, dot(n, sun));
        if (planet.kind > 3.5) { light += skin.glow * 0.55; }
        float shine = pow(saturate(dot(normalize(sun + float3(0, 0, 1)), n)), 60.0) * skin.wet;
        light += planet.sunColor.rgb * shine * 0.6;
        // From orbit the whole surface lies under blue air.
        if (zoom > 1.5) { light = mix(light, planet.air.rgb * day, 0.16 * planet.air.a); }
        // Air thickens toward the edge and turns warm at the line between day and night.
        float rim = exp(-(1 - r) * planet.radius / (0.09 * min(planet.radius, 28.0)));
        float dusk = smoothstep(-0.25, 0.1, facing) * smoothstep(0.35, 0.05, facing);
        float3 air = mix(planet.air.rgb, float3(1, 0.5, 0.25), dusk * 0.55);
        light = mix(light, air, rim * smoothstep(-0.2, 0.5, facing) * planet.air.a * 0.85);
        color = float4(min(light, 1.0), 1) * inside;
    }
    if (r > 1 - pixel && planet.air.a > 0) {
        float high = (r - 1) * planet.radius;
        float lit = smoothstep(-0.35, 0.6, dot(p / r, sun.xy) + 0.15);
        float3 halo = planet.air.rgb * (0.75 * exp(-high * 1.5) + 0.2 * exp(-high * 0.55)) * lit * planet.air.a;
        color.rgb += halo * (1 - inside);
    }
    if (planet.ring > 0) {
        // Where the line of sight meets the plane of the rings.
        float depth = -dot(p, axis.xy) / axis.z;
        float3 at = float3(p, depth);
        float d = length(at);
        bool visible = depth > 0 || r > 1;
        if (d > 1.22 && d < planet.ring && visible) {
            float t = (d - 1.22) / (planet.ring - 1.22);
            float grain = 0.45 * noise1(d * 17 + 3) + 0.35 * noise1(d * 46) + 0.2 * noise1(d * 110);
            float body = smoothstep(0.0, 0.10, t) * smoothstep(1.0, 0.95, t) * (0.25 + 1.0 * grain);
            body *= 1 - 0.92 * smoothstep(0.035, 0.02, abs(t - 0.64));
            body *= mix(0.4, 1.0, smoothstep(0.12, 0.3, t));
            float behind = dot(at, sun);
            float shade = behind < 0 && length(at - sun * behind) < 1 ? 0.07 : 1;
            float3 tone = mix(planet.colorB.rgb, planet.colorC.rgb, noise1(d * 9)) * planet.sunColor.rgb * shade * 0.85;
            float alpha = saturate(body * 1.15);
            color = over(float4(tone * alpha, alpha), color);
        }
    }
    return color;
}

// MARK: Asteroids

// Must match SpaceScene.Rock.
struct SpaceRock {
    float2 place;
    float size;
    float depth;
    float seed;
    float spin;
};

struct SpaceRockOut {
    float4 position [[position]];
    float2 local;
    float size [[flat]];
    float depth [[flat]];
    float seed [[flat]];
    float turn [[flat]];
};

vertex SpaceRockOut spaceRockVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                               constant FrameInfo &info [[buffer(0)]], constant SpaceUniforms &u [[buffer(1)]],
                               const device SpaceRock *rocks [[buffer(2)]]) {
    SpaceRock rock = rocks[instance];
    float loop = u.loop + 60, speed = 0.8 + 2.6 * rock.depth;
    float x = fract((rock.place.x - u.drift * speed) / loop) * loop - 30;
    float bob = sin(u.time * 0.11 * (1 + rock.seed) + rock.seed * 50) * 1.2;
    float2 center = float2(x, rock.place.y + bob) - u.shift / info.scale * speed * 0.6;
    SpaceRockOut out;
    out.local = (float2(id & 1, id >> 1) * 2 - 1) * 1.35;
    out.position = toClip((center + out.local * rock.size) * info.scale, info);
    out.size = rock.size;
    out.depth = rock.depth;
    out.seed = rock.seed;
    out.turn = u.time * rock.spin + rock.seed * 30;
    return out;
}

fragment float4 spaceRockFragment(SpaceRockOut in [[stage_in]], constant FrameInfo &info [[buffer(0)]],
                                  constant SpaceUniforms &u [[buffer(1)]]) {
    float2 p = in.local;
    float r = length(p);
    if (r > 1.3) { return 0; }
    float c = cos(in.turn), s = sin(in.turn), seed = in.seed * 91;
    float2 spun = float2(p.x * c - p.y * s, p.x * s + p.y * c);
    // A lumpy potato: long in one direction, with dents.
    float2 oval = spun * float2(0.82 + 0.2 * in.seed, 1.18);
    float edge = 0.98 + 0.34 * (spaceNoise(float3(normalize(spun + 1e-4) * 1.6, seed)) - 0.5) + 0.12 * (spaceNoise(float3(normalize(spun + 1e-4) * 4.3, seed)) - 0.5);
    float gap = (length(oval) - edge) * in.size * info.scale;
    float inside = cover(gap);
    if (inside <= 0) { return 0; }
    float z = sqrt(saturate(1 - dot(oval, oval) / (edge * edge)));
    float3 normal = float3(p, z);
    float detail = 0;
    if (in.size > 0.9) {
        float3 q = float3(spun, z) * 3.1 + seed;
        float h = spaceLayers(q, 3);
        float2 slope = float2(spaceLayers(q + float3(0.35, 0, 0), 3) - h, spaceLayers(q + float3(0, 0.35, 0), 3) - h);
        normal.xy -= float2(slope.x * c + slope.y * s, -slope.x * s + slope.y * c) * 3.2;
        detail = h - 0.45;
    }
    normal = normalize(normal);
    float light = saturate(dot(normal, u.sun.xyz)) * 1.15 + 0.035;
    float3 tone = mix(float3(0.42, 0.36, 0.32), float3(0.62, 0.5, 0.38), fract(in.seed * 17)) * (0.85 + 1.2 * detail);
    float3 color = tone * light * u.sunColor.rgb * (0.4 + 0.6 * in.depth);
    // Faint fill from the nebula on the dark side.
    color += u.gasB.rgb * 0.05 * (1 - z);
    return float4(color, 1) * inside;
}

// MARK: Comet

// Must match SpaceScene.Comet.
struct SpaceComet {
    float2 head;      // points
    float2 tail;      // vector to the end of the straight tail
    float light;
    float time;
};

struct SpaceCometOut {
    float4 position [[position]];
    float2 local;     // points along and across the tail
    float length [[flat]];
};

vertex SpaceCometOut spaceCometVertex(uint id [[vertex_id]], constant FrameInfo &info [[buffer(0)]], constant SpaceComet &comet [[buffer(1)]]) {
    float size = length(comet.tail);
    float2 along = comet.tail / size, across = float2(-along.y, along.x);
    SpaceCometOut out;
    out.local = float2(mix(-12.0, size, float(id & 1)), (float(id >> 1) * 2 - 1) * 20);
    out.position = toClip((comet.head + along * out.local.x + across * out.local.y) * info.scale, info);
    out.length = size;
    return out;
}

fragment float4 spaceCometFragment(SpaceCometOut in [[stage_in]], constant SpaceComet &comet [[buffer(1)]]) {
    float2 p = in.local;
    float t = max(p.x, 0.0) / in.length, r = length(p);
    float fade = smoothstep(1.0, 0.0, t);
    // Blue gas streams straight back in threads; pale dust falls behind in a wide curve.
    float strands = 0.5 + 0.8 * noise2(float2(p.y * 1.4 / (0.4 + t), p.x * 0.05 - comet.time * 1.6));
    float gas = exp(-pow(p.y / (0.7 + 3.0 * t), 2.0)) * fade * fade * strands * step(0.0, p.x);
    float bend = p.y - 13 * t * t;
    float dust = exp(-pow(bend / (1.1 + 6.5 * t), 2.0)) * pow(fade, 2.5) * step(0.0, p.x) * (0.75 + 0.5 * noise2(float2(bend * 0.8, p.x * 0.09 - comet.time)));
    float coma = 0.6 * exp(-r * 0.75) + 1.4 * exp(-r * r * 1.4);
    float3 light = float3(0.35, 0.65, 1) * gas * 0.55 + float3(1, 0.88, 0.68) * dust * 0.42 + float3(0.75, 1, 0.95) * coma;
    return float4(light * comet.light, 0);
}
