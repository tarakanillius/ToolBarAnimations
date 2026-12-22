#include "../../Rendering/Common.h"

// A cat sculpted from soft tapered limbs in three dimensions. A ray per pixel finds the
// surface, which then gets fur, a coat pattern, light, shade and eyes. Limbs that cannot touch
// a pixel are dropped before its ray starts, so few are left to look at on the way.
// Lengths are in cat units; x points right, y up and z to the viewer.

// Must match CatActor.Look.
struct CatLook {
    float4 frame;    // origin on the ground, pixels per cat unit, number of limbs
    float4 head;     // center of the head, how far the eyes are open
    float4 forward;  // where the nose points, width of the pupils
    float4 up;       // top of the head, fluff
    float4 side;     // left cheek
    float4 ears;     // how far the right and the left ear are laid back
    float4 base;     // color, pattern
    float4 second;   // color
    float4 third;    // color, seed
    float4 eye;
    float4 light;    // color, side it comes from
    float4 rim;      // color, strength
};

// Must match CatActor.Limb.
struct CatLimb {
    float4 a;      // start, radius
    float4 b;      // end, radius
    float4 style;  // part, place along the part at the start and at the end, seed
};

// Parts 1 and 2 are the legs.
constant int catTorso = 0, catTail = 3;
constant int catMost = 14;

struct CatOut {
    float4 position [[position]];
    float2 p;
};

vertex CatOut catVertex(uint id [[vertex_id]], constant FrameInfo &info [[buffer(0)]], constant CatLook &cat [[buffer(1)]], constant float4 &box [[buffer(2)]]) {
    CatOut out;
    out.p = mix(box.xy, box.zw, float2(id & 1, id >> 1));
    out.position = toClip(float2(cat.frame.x + out.p.x * cat.frame.z, cat.frame.y - out.p.y * cat.frame.z), info);
    return out;
}

// What can be seen from one pixel.
struct CatNear {
    int count;
    int index[catMost];
    bool head;
    float3x3 toHead;
    float3 center;
    float3x3 ears[2];  // across, along and out of the right and the left ear
};

static float catLimbDistance(float3 p, constant CatLimb &limb, thread float &t) {
    float3 pa = p - limb.a.xyz, ba = limb.b.xyz - limb.a.xyz;
    t = saturate(dot(pa, ba) / max(dot(ba, ba), 1e-4));
    return length(pa - ba * t) - mix(limb.a.w, limb.b.w, t);
}

static float catBlend(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

static float catEgg(float3 p, float3 r) {
    float a = length(p / r), b = length(p / (r * r));
    return a * (a - 1) / max(b, 1e-3);
}

// MARK: Head

constant float3 catEyeball = float3(1.24, 0.20, 0.78), catEyeAhead = float3(0.83, 0.0, 0.558);
constant float3 catEarRoot = float3(-0.30, 1.12, 1.08);
constant float catEarHeight = 2.25, catHeadSize = 1.16;

// An ear stands on the corner of the skull; laying it back turns it outwards.
static float3x3 catEarFrame(float side, float back) {
    float3 along = normalize(float3(-0.12 - 0.7 * back, 1 - 0.25 * back, side * (0.34 + 0.5 * back)));
    float3 out = float3(0.86 - 0.9 * back, 0.05, side * (0.50 + 0.4 * back));
    out = normalize(out - along * dot(out, along));
    return float3x3(cross(along, out), along, out);
}

// Place on an ear: across, up, and out of its hollow side.
static float3 catOnEar(float3 q, thread const CatNear &near) {
    int side = q.z > 0;
    float3 e = (q - float3(catEarRoot.xy, side ? catEarRoot.z : -catEarRoot.z)) * near.ears[side];
    // Its edges curl forward.
    e.z -= 0.55 * e.x * e.x - 0.12;
    return e;
}

static float catEarDistance(float3 e) {
    // A triangle with bulging sides and a rounded tip, as thin as a leaf.
    float edge = dot(float2(abs(e.x), e.y) - float2(1.04, -0.05), float2(0.905, 0.425)) + 0.045 * (e.y - 1.0) * (e.y - 1.0);
    edge = max(edge, -e.y - 0.6);
    float2 far = max(float2(edge + 0.10, abs(e.z) - 0.05), 0.0);
    return (length(far) + min(max(edge + 0.10, abs(e.z) - 0.05), 0.0) - 0.09) * 0.88;
}

// Skull, cheeks, bridge of the nose, whisker pads, chin and ears. `q` runs to the nose, up, and to the side.
static float catHeadDistance(float3 q, thread const CatNear &near) {
    float far = length(q - float3(0, 0.6, 0));
    if (far > 4.3) { return far - 3.5; }
    float3 p = float3(q.xy, abs(q.z));
    // The ears are the only part up there.
    if (q.y > 2.3) { return catEarDistance(catOnEar(q, near)); }
    float d = catEgg(p - float3(-0.40, 0.22, 0), float3(1.95, 1.55, 1.72));
    d = catBlend(d, length((p - float3(0.05, -0.50, 0.82)) * float3(0.92, 1, 1)) - 1.12, 0.7);
    float3 bridge = float3(1.42, -0.72, 0), pa = p - float3(0.75, 0.42, 0);
    float t = saturate(dot(pa, bridge) / dot(bridge, bridge));
    d = catBlend(d, length(pa - bridge * t) - mix(0.88, 0.40, t), 0.45);
    if (q.x > 0.4) {
        d = catBlend(d, length(p - float3(1.93, -0.72, 0.31)) - 0.49, 0.22);
        d = catBlend(d, length(p - float3(1.68, -1.14, 0)) - 0.36, 0.25);
        // Sockets, with the eyeballs in them.
        float socket = 0.40 - length(p - float3(1.93, 0.24, 1.16)), h = max(0.35 - abs(d - socket), 0.0) / 0.35;
        d = max(d, socket) + h * h * 0.0875;
        d = catBlend(d, length(p - catEyeball) - 0.60, 0.12);
    }
    if (q.y < 0.3) { return d; }
    return catBlend(d, catEarDistance(catOnEar(q, near)), 0.28);
}

static float3 catOnHead(float3 p, thread const CatNear &near) { return (p - near.center) * near.toHead / catHeadSize; }

// How softly a limb melts into the others.
static float catMelt(int part) { return part == catTorso ? 1.5 : part == catTail ? 0.7 : 1.1; }

static float catDistance(float3 p, constant CatLimb *limbs, thread const CatNear &near) {
    float result = 1e3, t;
    for (int i = 0; i < near.count; i++) {
        constant CatLimb &limb = limbs[near.index[i]];
        result = catBlend(result, catLimbDistance(p, limb, t), catMelt(int(limb.style.x)));
    }
    return near.head ? catBlend(result, catHeadDistance(catOnHead(p, near), near) * catHeadSize, 0.6) : result;
}

// MARK: Coat

// Dark bands of uneven width.
static float catBands(float x, float width) { return smoothstep(-0.05, 0.55, sin(x) + 0.35 * sin(x * 0.47 + 1.3) - 1 + 2 * width); }

// `along` runs from the rump (0) to the neck (1.1), `up` from the belly (-1) to the back (1).
static float3 catBodyCoat(constant CatLook &cat, float along, float up) {
    int pattern = int(cat.base.w);
    float seed = cat.third.w, wobble = noise2(float2(along * 6 + seed, up * 2.2)) - 0.5;
    float3 base = cat.base.rgb;
    if (pattern == 1) {
        base = mix(base, cat.third.rgb, 0.72 * smoothstep(-0.25, -0.95, up + wobble * 0.3));
        // Narrow, broken bands that lean back and thin out towards the belly.
        float bend = noise2(float2(along * 9 + seed, up * 3.1 + 11)) - 0.5, gap = noise2(float2(along * 13 + 4 * seed, up * 4.5));
        float bands = smoothstep(-0.25, 0.75, sin(along * 47 + up * 2.6 + bend * 3.6 + wobble * 2.4) - 0.10 + 0.30 * up) * smoothstep(0.16, 0.42, gap) * smoothstep(-0.8, -0.1, up);
        // A dark line runs down the spine.
        return mix(base, cat.second.rgb, max(bands * 0.68, smoothstep(0.80, 0.99, up) * 0.65));
    }
    if (pattern == 2) { return mix(base, cat.second.rgb, smoothstep(0.06, -0.10, up + 0.50 - smoothstep(0.70, 1.1, along) * 0.75 + wobble * 0.45)); }
    if (pattern == 3) {
        // Bent coordinates give the patches ragged, rounded outlines.
        float2 at = float2(along * 3.1, up * 1.1), bend = float2(noise2(at * 2.3 + seed), noise2(at * 2.3 + seed + 20)) * 1.1;
        float a = noise2(at + bend + seed + 3), b = noise2(at * 1.1 + bend.yx + seed + 40);
        base = mix(cat.third.rgb, cat.base.rgb, smoothstep(0.46, 0.51, a + wobble * 0.12) * smoothstep(-0.7, -0.4, up));
        return mix(base, cat.second.rgb, smoothstep(0.55, 0.60, b + wobble * 0.12) * smoothstep(-0.5, -0.2, up));
    }
    if (pattern == 4) { return mix(base, mix(base, cat.second.rgb, 0.40), smoothstep(0.1, 1.0, up + wobble * 0.3)); }
    return mix(base, cat.second.rgb, smoothstep(0.0, -1.0, up) * 0.4);
}

// `t` runs from the shoulder or hip (0) to the toes (1).
static float3 catLegCoat(constant CatLook &cat, float t, float seed) {
    int pattern = int(cat.base.w);
    float3 base = cat.base.rgb;
    if (pattern == 1) {
        float3 color = mix(base, cat.second.rgb, catBands(t * 42 + seed, 0.45) * 0.62 * smoothstep(0.95, 0.75, t));
        return mix(color, cat.third.rgb, smoothstep(0.82, 0.96, t) * 0.7);
    }
    if (pattern == 2) { return mix(base, cat.second.rgb, smoothstep(0.70, 0.76, t)); }
    if (pattern == 3) { return mix(hash11(seed + cat.third.w) > 0.5 ? base : cat.second.rgb, cat.third.rgb, smoothstep(0.28, 0.36, t + 0.2 * hash11(seed * 3))); }
    if (pattern == 4) { return mix(base, cat.second.rgb, smoothstep(0.40, 0.90, t)); }
    return base;
}

static float3 catTailCoat(constant CatLook &cat, float t) {
    int pattern = int(cat.base.w);
    float3 base = cat.base.rgb, dark = cat.second.rgb;
    if (pattern == 1) { return mix(base, dark, max(catBands(t * 44, 0.5) * 0.78, smoothstep(0.84, 0.92, t))); }
    if (pattern == 2) { return mix(base, dark, smoothstep(0.88, 0.92, t)); }
    if (pattern == 3) { return mix(dark, base, smoothstep(0.44, 0.50, t)); }
    if (pattern == 4) { return mix(base, dark, smoothstep(-0.2, 0.4, t)); }
    return base;
}

// `q` runs from the center of the head to the nose, up, and to the side.
static float3 catHeadCoat(constant CatLook &cat, float3 q) {
    int pattern = int(cat.base.w);
    float3 base = cat.base.rgb, dark = cat.second.rgb;
    float side = abs(q.z), muzzle = smoothstep(1.15, 0.65, length((q - float3(2.0, -0.95, 0)) * float3(0.7, 1.15, 0.9)));
    if (pattern == 1) {
        // The M on the forehead, lines from the eyes over the cheeks, pale spectacles and chin.
        float brow = smoothstep(0.15, 0.75, sin(side * 8.2 + 1.2)) * smoothstep(0.62, 0.95, q.y) * smoothstep(-1.6, -0.2, q.x);
        float cheek = smoothstep(0.25, 0.8, sin((q.y + q.x * 0.22) * 7.2 + 0.4)) * smoothstep(1.35, 0.8, q.x) * smoothstep(1.0, 1.35, side) * smoothstep(0.55, 0.2, q.y);
        base = mix(base, dark, max(brow, cheek) * 0.80);
        float spectacles = smoothstep(0.80, 0.50, length((q.yz - float2(0.26, sign(q.z) * 1.02)) * float2(1.0, 0.85))) * smoothstep(1.1, 1.5, q.x);
        base = mix(base, cat.third.rgb, 0.32 * spectacles);
        return mix(base, cat.third.rgb, muzzle * 0.90);
    }
    if (pattern == 2) { return mix(base, dark, smoothstep(0.10, -0.10, side - 0.04 - 1.15 * smoothstep(0.15, -1.1, q.y)) * smoothstep(0.0, 0.8, q.x)); }
    if (pattern == 3) {
        base = q.z + 0.4 * sin(q.y * 1.9) > 0 ? base : dark;
        return mix(base, cat.third.rgb, smoothstep(0.12, -0.10, side - 0.10 - 1.4 * smoothstep(0.4, -1.0, q.y)) * smoothstep(-0.2, 0.6, q.x));
    }
    if (pattern == 4) { return mix(base, dark, smoothstep(2.3, 0.9, length((q - float3(1.9, -0.25, 0)) * float3(0.9, 1, 1)))); }
    return mix(base, dark, muzzle * 0.35);
}

// Paints eyes, nose and mouth. Returns how much of the fur's light the spot keeps.
static float catFace(thread float3 &color, float3 q, constant CatLook &cat, float crisp) {
    float side = q.z < 0 ? -1 : 1, open = cat.head.w, z = abs(q.z), keep = 1;
    if (q.x > 1.1 && z > 0.3) {
        float3 e = float3(q.x, q.y, z) - catEyeball;
        float2 at = float2(dot(e, float3(-catEyeAhead.z, 0, catEyeAhead.x)), e.y);
        // The outer corner is higher than the inner one.
        at.y -= at.x * 0.14;
        // On a tiny cat the eyes must not drown in their dark rims.
        const float small = saturate(4.0 / cat.frame.z - 0.25);
        const float2 size = float2(0.49, 0.40) * (1 + 0.28 * small);
        float arc = sqrt(saturate(1 - at.x * at.x / (size.x * size.x)));
        // The upper lid is flatter than the lower one and does most of the closing.
        float lids = max(at.y - size.y * arc * mix(-0.80, 1.0, open), -at.y - size.y * arc);
        float eye = max(lids, abs(at.x) - size.x);
        float corner = max(abs(at.y + 0.08 - 0.7 * (at.x + 0.50)) - 0.06, abs(at.x + 0.58) - 0.12);
        color = mix(color, color * 0.10, saturate(0.5 - (min(eye - mix(0.035, 0.09 - 0.05 * small, open), corner) * crisp)) * mix(0.75, 0.90, open));
        float seen = open > 0.12 ? saturate(0.5 - eye * crisp) : 0;
        if (seen > 0) {
            float r = length(at / size.x);
            float3 iris = cat.eye.rgb * (1 + 0.55 * small) * mix(1.0, 0.45, smoothstep(0.55, 1.0, r));
            iris = mix(iris, iris * float3(1.05, 0.82, 0.55), smoothstep(0.65, 0.25, r) * 0.7);
            float slit = length(at / float2(mix(0.10, 0.34, cat.forward.w), 0.40)) - 1;
            iris *= 1 - 0.97 * saturate(0.5 - slit * 0.25 * crisp);
            // The lid throws a shadow on the ball.
            iris *= 0.50 + 0.50 * smoothstep(0.40, 0.08, at.y);
            iris += 0.75 * saturate(0.5 - (length(at - float2(0.13 * sign(cat.light.w) * side, 0.14)) - 0.065) * crisp);
            color = mix(color, iris, seen);
            keep = 1 - 0.8 * seen;
        }
    }
    if (q.x > 1.9) {
        bool isDark = int(cat.base.w) == 4 || (int(cat.base.w) == 0 && dot(cat.base.rgb, float3(1)) < 1.6);
        float nose = max(z * 0.80 - (q.y + 0.66) * 0.62, q.y + 0.34 - 0.10 * z);
        color = mix(color, isDark ? float3(0.10, 0.075, 0.08) : float3(0.62, 0.35, 0.32), saturate(0.5 - nose * crisp));
        // A short line down from the nose that parts below the whisker pads.
        float split = max(z - 0.035, abs(q.y + 0.78) - 0.14), mouth = max(abs(q.y + 0.98 - 0.30 * (z - 0.25) * (z - 0.25) * 4 + 0.05 * z) - 0.035, z - 0.44);
        color *= 1 - 0.45 * saturate(0.5 - min(split, mouth) * crisp);
    }
    return keep;
}

// MARK: Picture

// What the rays of one pixel share: where to start, and how much light gets there.
struct CatShared {
    float front, back;
    float open, shade;
    bool isLit;
    bool showsFace;
};

static float4 catRay(float2 at, thread CatShared &shared, constant CatLook &cat, constant CatLimb *limbs, thread const CatNear &near) {
    float crisp = cat.frame.z, fluff = cat.up.w, hair = 0.12 + 0.75 * fluff;
    // Walk along the ray, remembering where it passed closest: the soft outline needs it.
    float3 p = float3(at, shared.front);
    float closest = 1e3, closestZ = p.z;
    for (int i = 0; i < 24 && p.z > shared.back; i++) {
        float d = catDistance(p, limbs, near);
        if (d < closest) { closest = d; closestZ = p.z; }
        if (d < 0.025) { break; }
        p.z -= max(d * 0.92, 0.035);
    }
    p.z = closestZ;
    if (closest > hair + 0.4) { return 0; }
    shared.showsFace = shared.showsFace || closest > 0.03;
    // The other rays of this pixel end nearby.
    shared.front = min(shared.front, closestZ + 0.9);

    const float2 h = float2(0.07, -0.07);
    float3 n = normalize(h.xyy * catDistance(p + h.xyy, limbs, near) + h.yyx * catDistance(p + h.yyx, limbs, near)
                       + h.yxy * catDistance(p + h.yxy, limbs, near) + h.xxx * catDistance(p + h.xxx, limbs, near));
    if (closest > 0.03) { n = normalize(float3(n.xy, max(n.z, 0.0) * 0.4)); }

    // Each part nearby gives its color; the closer it is, the more it counts.
    float3 color = 0, flow = 0, q = 0, body = 0;
    float total = 1e-6, place = 0, head = 0, hollow = 0, strandSide = 0;
    for (int k = 0; k < near.count; k++) {
        constant CatLimb &limb = limbs[near.index[k]];
        float t, d = catLimbDistance(p, limb, t), w = exp(-max(d, -0.6) * 4);
        if (w < 0.004) { continue; }
        int part = int(limb.style.x);
        float along = mix(limb.style.y, limb.style.z, t);
        float3 axis = normalize(limb.b.xyz - limb.a.xyz + float3(1e-3, 0, 0)), out = p - mix(limb.a.xyz, limb.b.xyz, t);
        float3 fur = 0;
        if (part == catTorso) {
            float3 top = normalize(float3(0, 1, 0) - axis * axis.y);
            // The place on the body blends, not the color, so markings run on over its bends.
            body += w * float3(along, clamp(dot(out, top) / max(length(out), 0.5), -1.0, 1.0), 1);
        } else if (part == catTail) {
            fur = catTailCoat(cat, along);
        } else {
            fur = catLegCoat(cat, along, limb.style.w);
            // The coat of the body flows over the shoulder and the thigh.
            w *= mix(0.08, 1.0, smoothstep(0.08, 0.42, along));
        }
        color += fur * w;
        flow += axis * w;
        // Hair is combed along the limb and moves with it.
        place += w * (along * 34 + part * 7);
        strandSide += w * dot(out, normalize(cross(axis, float3(0.1, 0.2, 1))));
        total += w;
    }
    if (body.z > 0) { color += body.z * catBodyCoat(cat, body.x / body.z, body.y / body.z); }
    if (near.head) {
        q = catOnHead(p, near);
        float w = exp(-clamp(catHeadDistance(q, near), -0.2, 4.0) * 9) * 6;
        float3 fur = catHeadCoat(cat, q), e = catOnEar(q, near);
        float ear = smoothstep(0.25, 0.75, e.y) * smoothstep(0.30, 0.12, abs(e.z));
        if (ear > 0) {
            float3 back = int(cat.base.w) == 4 ? cat.second.rgb : int(cat.base.w) == 3 ? (q.z > 0 ? cat.base.rgb : cat.second.rgb) : mix(cat.base.rgb, cat.second.rgb, int(cat.base.w) == 1 ? 0.25 : 0.0);
            // Skin in the hollow, pale hair in front of it, a furry edge around it.
            float edge = 1 - e.y / catEarHeight - abs(e.x) * 0.88, inside = step(0.0, e.z) * smoothstep(0.03, 0.20, edge);
            float3 skin = mix(float3(0.50, 0.30, 0.26), cat.base.rgb, 0.30) * (0.55 + 0.45 * smoothstep(0.2, 1.5, e.y));
            float tuft = smoothstep(0.35, 0.75, noise2(float2(e.x * 9 + e.y * 2, e.y * 1.6 + 5))) * smoothstep(1.3, 0.4, e.y);
            skin = mix(skin, mix(cat.base.rgb, float3(0.92, 0.87, 0.80), 0.6), tuft * 0.75);
            fur = mix(fur, mix(back, skin, inside), ear);
            hollow = inside * ear;
        }
        color += fur * w;
        head = w;
        total += w;
        // Hair on the face grows away from the nose.
        place += w * length(q - float3(2.4, -0.4, 0)) * 3.2;
        strandSide += w * atan2(q.y + 0.3, abs(q.z) + 0.2) * 2.4;
        flow += w * normalize(near.toHead * (q - float3(2.4, -0.4, 0)));
    }
    color /= total;
    place /= total;
    strandSide /= total;
    head /= total;
    shared.showsFace = shared.showsFace || head > 0.4;

    float strand = noise2(float2(place * 0.45 + strandSide * 0.6, strandSide * 3.4 + 30)) * 0.55 + noise2(float2(place * 1.1, strandSide * 7.5 + 70)) * 0.45 - 0.5;
    // Inside the body it is solid; only the hair along the outline is frayed.
    float cut = closest < 0.03 ? 1 : saturate(0.75 - (closest - (strand + 0.35) * hair * (1 - 0.8 * head)) * crisp);
    if (cut <= 0) { return 0; }

    float keep = head > 0.5 ? catFace(color, q, cat, crisp * 1.6) : 1;
    float3 painted = color;
    // Tufts lean this way and that, which breaks up the light.
    n = normalize(n + flow / total * strand * mix(0.34, 0.16, head) * keep);
    color *= 1 + strand * mix(0.46, 0.34, head) * keep;

    float3 toLight = normalize(float3(cat.light.w * 0.45, 0.72, 0.62));
    float direct = saturate(dot(n, toLight) * 0.72 + 0.28), reach = mix(1.1, 0.5, head);
    if (!shared.isLit) {
        shared.isLit = true;
        shared.open = saturate(0.32 + catDistance(p + n * reach, limbs, near) / reach * 0.70);
        shared.shade = saturate(0.30 + catDistance(p + n * 0.25 + toLight * reach * 1.3, limbs, near) / reach * 0.62);
    }
    float open = shared.open, shade = shared.shade;
    float sky = 0.5 + 0.5 * n.y, ground = saturate(1 - p.y / 5) * saturate(-n.y + 0.3);
    float3 lit = color * cat.light.rgb * (direct * direct * shade * 1.10 + (0.22 + 0.30 * sky) * open);
    lit += color * cat.rim.rgb * 0.12 * ground * open;
    // Light shines through the hair along the outline and through thin ears.
    float edge = pow(1 - saturate(n.z), 3.0), toward = saturate(dot(n.xy, toLight.xy) * 1.1 + 0.2);
    lit += (color * 0.80 + 0.04) * cat.rim.rgb * cat.rim.w * edge * toward * (0.35 + 0.65 * shade) * mix(0.80, 0.50, head);
    lit += cat.light.rgb * 0.05 * pow(saturate(dot(n, normalize(toLight + float3(0, 0, 1)))), 12.0) * open * (1 + 2 * strand);
    lit += color * cat.rim.rgb * hollow * 0.16;
    // Eyes are wet and have their own shade.
    lit = mix(painted * (0.40 + 0.60 * cat.light.rgb), lit, keep);
    return float4(saturate(lit), 1) * cut;
}

fragment float4 catFragment(CatOut in [[stage_in]], constant CatLook &cat [[buffer(1)]], constant CatLimb *limbs [[buffer(2)]]) {
    float hair = 0.12 + 0.75 * cat.up.w, front = -1e3, back = 1e3;
    CatNear near;
    near.count = 0;
    for (int i = 0; i < int(cat.frame.w) && near.count < catMost; i++) {
        float2 a = limbs[i].a.xy, ba = limbs[i].b.xy - a;
        float t = saturate(dot(in.p - a, ba) / max(dot(ba, ba), 1e-4)), thick = max(limbs[i].a.w, limbs[i].b.w);
        float reach = int(limbs[i].style.x) == catTorso ? 0.9 : 0.6;
        if (length(in.p - a - ba * t) - max(mix(limbs[i].a.w, limbs[i].b.w, t), thick * 0.55) < reach + hair) {
            near.index[near.count++] = i;
            front = max(front, max(limbs[i].a.z, limbs[i].b.z) + thick + 0.4);
            back = min(back, min(limbs[i].a.z, limbs[i].b.z) - thick - 0.4);
        }
    }
    near.center = cat.head.xyz;
    near.toHead = float3x3(cat.forward.xyz, cat.up.xyz, cat.side.xyz);
    near.head = length(in.p - near.center.xy - cat.up.xy * 0.5) < 4.2;
    if (near.head) {
        near.ears[0] = catEarFrame(-1, cat.ears.x);
        near.ears[1] = catEarFrame(1, cat.ears.y);
        front = max(front, near.center.z + 3.5);
        back = min(back, near.center.z - 3.0);
    }
    if (near.count == 0 && !near.head) { return 0; }

    CatShared shared = { front, back, 1, 1, false, false };
    float4 first = catRay(in.p, shared, cat, limbs, near);
    if (!near.head || !shared.showsFace) { return first; }
    // The face is small and full of detail, so its pixels get four rays.
    float quarter = 0.25 / cat.frame.z;
    float4 sum = first;
    const float2 around[3] = { float2(1.2, 0.5), float2(-1.0, 0.9), float2(-0.2, -1.3) };
    for (int i = 0; i < 3; i++) {
        sum += catRay(in.p + around[i] * quarter, shared, cat, limbs, near);
    }
    return sum * 0.25;
}
