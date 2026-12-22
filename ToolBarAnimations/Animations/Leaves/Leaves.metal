#include "../../Rendering/Common.h"

// Must match LeavesScene.Air. Lengths are in units: 1/39 of the height.
struct LeavesAir {
    float4 wind;     // three phases, strength
    float4 gust;     // center, width, strength, clock
    float4 pointer;  // x, y, amount, reach
    float4 light;    // multiplies everything
    float4 haze;     // color, amount
    float4 sun;      // color, x
    float4 wood;
    float unit;
};

// Must match LeavesScene.Leaf.
struct LeavesLeaf {
    float4 place;  // x, y, size, alpha
    float4 pose;   // swing, pitch, turn, curl
    float4 look;   // picture, shade, depth, seed
};

// The same push as in LeavesAir.swift, about -0.3...1.
inline float leavesPush(float x, constant LeavesAir &air) {
    float s = x / air.unit, g = (x - air.gust.x) / air.gust.y;
    float push = 0.3 + 0.32 * sin(s * 0.0102 - air.wind.x) + 0.2 * sin(s * 0.026 - air.wind.y + 1.2 * sin(s * 0.0058 - air.wind.z));
    return push * air.wind.w + air.gust.z * exp(-g * g);
}

// Branches hang from the top edge: the lower a point, the further it swings.
inline float2 leavesSway(float2 p, constant LeavesAir &air) {
    float reach = max(p.y / air.unit + 3, 0.0), push = leavesPush(p.x, air);
    float shiver = sin(air.gust.w * 1.9 + p.x / air.unit * 0.09) * (0.02 + 0.05 * abs(push));
    float2 away = p - air.pointer.xy;
    float near = air.pointer.z * exp(-dot(away, away) / (air.pointer.w * air.pointer.w));
    return float2((push * 0.17 + shiver) * reach, -abs(push) * 0.05 * reach) * air.unit + near * float2(sign(away.x) * 3.5, -1.5) * air.unit;
}

// MARK: Leaves

struct LeavesOut {
    float4 position [[position]];
    float2 uv;
    float3 light;
    float4 haze [[flat]];
    float alpha [[flat]];
    float blur [[flat]];
    uint picture [[flat]];
};

// Turns a slightly curled leaf in space. The strip runs from the stem to the tip.
static LeavesOut leavesPlace(LeavesLeaf leaf, uint id, constant FrameInfo &info, constant LeavesAir &air) {
    float t = float(id / 2) / 4, side = (id & 1) ? 1 : -1, along = t * 2 - 1, curl = leaf.pose.w;
    // Bent along its length and folded a little along the midrib.
    float3 p = float3(side, along, curl * (along * along - 0.4) + abs(side) * 0.16);
    float3 n = normalize(float3(-side * 0.32, -2 * curl * along, 1));
    float ct = cos(leaf.pose.z), st = sin(leaf.pose.z), cp = cos(leaf.pose.y), sp = sin(leaf.pose.y), cs = cos(leaf.pose.x), ss = sin(leaf.pose.x);
    p.xy = float2(p.x * ct - p.y * st, p.x * st + p.y * ct);
    n.xy = float2(n.x * ct - n.y * st, n.x * st + n.y * ct);
    p.yz = float2(p.y * cp - p.z * sp, p.y * sp + p.z * cp);
    n.yz = float2(n.y * cp - n.z * sp, n.y * sp + n.z * cp);
    p.xy = float2(p.x * cs - p.y * ss, p.x * ss + p.y * cs);
    n.xy = float2(n.x * cs - n.y * ss, n.x * ss + n.y * cs);

    LeavesOut out;
    out.position = toClip(leaf.place.xy + p.xy * leaf.place.z, info);
    out.uv = float2(side * 0.5 + 0.5, 0.5 - along * 0.5);
    bool back = n.z < 0;
    float3 toLight = normalize(float3(leaf.place.x < air.sun.w ? 0.5 : -0.5, -0.75, 0.55));
    float direct = dot(back ? -n : n, toLight);
    // Light also shines through the thin blade from behind.
    float sun = (leaf.place.x - air.sun.w) / (240 * air.unit), glow = exp(-sun * sun);
    float lit = 0.52 + 0.55 * max(direct, 0.0) + 0.30 * max(-direct, 0.0) * (0.5 + glow);
    // Petals are so thin that they hardly have a dark side.
    bool isPetal = leaf.look.x >= 12;
    if (isPetal) { lit = mix(lit, 1.05, 0.6); }
    float depth = leaf.look.z;
    out.light = (lit * air.light.rgb + air.sun.rgb * glow * 0.28) * leaf.look.y * (0.7 + 0.3 * depth);
    // The underside is paler.
    out.light = !back ? out.light : isPetal ? out.light * float3(1, 0.88, 0.95) : out.light * float3(0.86, 0.90, 0.92) + 0.05;
    out.haze = float4(air.haze.rgb, air.haze.w * saturate(1 - depth));
    out.alpha = leaf.place.w;
    out.blur = depth > 1 ? 2.2 : (1 - depth) * 1.1 - 0.7;
    out.picture = uint(leaf.look.x);
    return out;
}

vertex LeavesOut leavesFallingVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                     constant LeavesAir &air [[buffer(1)]], const device LeavesLeaf *leaves [[buffer(2)]]) {
    return leavesPlace(leaves[instance], id, info, air);
}

// Leaves on the ground lift at one end when wind or the pointer passes.
vertex LeavesOut leavesCarpetVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                    constant LeavesAir &air [[buffer(1)]], const device LeavesLeaf *leaves [[buffer(2)]]) {
    LeavesLeaf leaf = leaves[instance];
    float seed = leaf.look.w, push = max(leavesPush(leaf.place.x, air) - 0.25, 0.0);
    float d = (leaf.place.x - air.pointer.x) / air.pointer.w;
    float stir = push * (0.6 + seed) + air.pointer.z * exp(-d * d) * 0.7;
    leaf.pose.y -= stir * (0.45 + 0.35 * sin(air.gust.w * (9 + 7 * seed) + seed * 50));
    leaf.pose.x += stir * 0.25 * sin(air.gust.w * (6 + 5 * seed) + seed * 90);
    leaf.place.y -= stir * 0.9 * air.unit;
    return leavesPlace(leaf, id, info, air);
}

// Leaves and blossoms that still hold on to their twig, hinged at the stem.
vertex LeavesOut leavesHangingVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                     constant LeavesAir &air [[buffer(1)]], const device LeavesLeaf *leaves [[buffer(2)]]) {
    LeavesLeaf leaf = leaves[instance];
    float seed = leaf.look.w, push = leavesPush(leaf.place.x, air);
    float2 joint = leaf.place.xy + leavesSway(leaf.place.xy, air);
    float flutter = sin(air.gust.w * (3.1 + 4 * seed) + seed * 70) * (0.07 + 0.30 * abs(push));
    leaf.pose.x += -push * 0.5 + flutter;
    leaf.pose.y += flutter * 0.9 + push * 0.4;
    // The stem end of the picture is at along = -1.
    float2 tip = float2(sin(leaf.pose.x), -cos(leaf.pose.x)) * cos(leaf.pose.y);
    leaf.place.xy = joint - tip * leaf.place.z * (leaf.pose.z == 0 ? 0.9 : 0.0);
    return leavesPlace(leaf, id, info, air);
}

fragment float4 leavesFragment(LeavesOut in [[stage_in]], texture2d_array<float> sheet [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_zero);
    float4 color = sheet.sample(smooth, in.uv, in.picture, bias(in.blur));
    if (color.a <= 0) { return 0; }
    return float4(mix(color.rgb * in.light, in.haze.rgb * color.a, in.haze.w), color.a) * in.alpha;
}

// MARK: Branches

// Must match LeavesTree.Twig. A curve that gets thinner.
struct LeavesTwig {
    float4 ends;   // from, to
    float4 shape;  // control point, half width at both ends
    float4 look;   // depth, seed
};

struct LeavesTwigOut {
    float4 position [[position]];
    float across;
    float width;
    float along;
    float seed [[flat]];
    float3 color [[flat]];
};

vertex LeavesTwigOut leavesTwigVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant FrameInfo &info [[buffer(0)]],
                                      constant LeavesAir &air [[buffer(1)]], const device LeavesTwig *twigs [[buffer(2)]]) {
    LeavesTwig twig = twigs[instance];
    float t = float(id / 2) / 6, side = (id & 1) ? 1 : -1;
    float2 a = twig.ends.xy, b = twig.shape.xy, c = twig.ends.zw;
    float2 p = mix(mix(a, b, t), mix(b, c, t), t), along = normalize(mix(b - a, c - b, t) + 1e-4);
    LeavesTwigOut out;
    out.width = mix(twig.shape.z, twig.shape.w, t);
    out.across = side * (out.width + 1);
    out.position = toClip(p + leavesSway(p, air) + float2(-along.y, along.x) * out.across, info);
    out.along = t * length(c - a) / air.unit;
    out.seed = twig.look.y;
    out.color = mix(air.haze.rgb * air.haze.w + air.wood.rgb * air.light.rgb * (1 - air.haze.w), air.wood.rgb * air.light.rgb, twig.look.x);
    return out;
}

fragment float4 leavesTwigFragment(LeavesTwigOut in [[stage_in]], constant LeavesAir &air [[buffer(1)]]) {
    float inside = saturate(in.width - abs(in.across) + 0.5);
    if (inside <= 0) { return 0; }
    // Round wood, lit from above, with knots and cracks in the bark.
    float u = in.across / max(in.width, 0.5);
    float bark = noise2(float2(in.along * 1.1 + in.seed * 40, u * 2.2)) * 0.5 + noise2(float2(in.along * 4 + in.seed * 9, u * 3)) * 0.3;
    float light = 0.45 + 0.75 * sqrt(saturate(1 - u * u)) * (0.5 + 0.5 * -u * sign(in.across * u + 1e-3)) + bark * 0.7;
    return float4(in.color * light, 1) * inside;
}
