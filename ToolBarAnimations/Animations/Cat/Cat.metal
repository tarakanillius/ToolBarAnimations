#include "../../Rendering/Common.h"

// A cat made of soft tapered limbs. Every pixel finds the limbs around it, blends them like
// clay and reads its fur, pattern and light from the rounded surface that results.
// Lengths are in cat units; a standing cat is about ten of them high at the shoulder.

// Must match CatActor.Body.
struct CatBody {
    float4 frame;        // origin on the ground, pixels per cat unit, facing
    float4 hipBelly;
    float4 chestHead;
    float4 girth;        // hip, belly, chest, tail
    float4 foreNear[2];  // shoulder, elbow; wrist, paw
    float4 foreFar[2];
    float4 hindNear[2];  // hip, knee; hock, toe
    float4 hindFar[2];
    float4 tail[5];
    float4 face;         // yaw, pitch, roll, how far the eyes are open
    float4 mood;         // left ear, right ear, pupil, tail in front
    float4 base;         // color, pattern
    float4 second;       // color, fluff
    float4 third;        // color, seed
    float4 eye;
    float4 light;        // color, side it comes from
    float4 rim;          // color, strength
};

struct CatOut {
    float4 position [[position]];
    float2 p;
};

vertex CatOut catVertex(uint id [[vertex_id]], constant FrameInfo &info [[buffer(0)]], constant CatBody &cat [[buffer(1)]], const device float4 *box [[buffer(2)]]) {
    float2 corner = mix(box[0].xy, box[0].zw, float2(id & 1, id >> 1));
    CatOut out;
    out.position = toClip(corner, info);
    out.p = float2(corner.x - cat.frame.x, cat.frame.y - corner.y) / cat.frame.z;
    out.p.x /= cat.frame.w;
    return out;
}

// What the limbs around a pixel add up to.
struct CatClay {
    float sum;
    float3 bend;    // direction on the rounded surface and how far along the body
    float distance;
};

static void catLimb(thread CatClay &clay, float2 p, float2 a, float2 b, float ra, float rb, float alongA, float alongB, float soft) {
    float2 ab = b - a;
    float t = saturate(dot(p - a, ab) / max(dot(ab, ab), 1e-4)), r = mix(ra, rb, t);
    float2 away = p - a - ab * t;
    float d = length(away) - r, w = exp(-d * soft);
    clay.sum += w;
    clay.bend += w * float3(away / r, mix(alongA, alongB, t));
}

static void catFinish(thread CatClay &clay, float soft) {
    clay.distance = -log(max(clay.sum, 1e-9)) / soft;
    clay.bend /= max(clay.sum, 1e-9);
}

static CatClay catClay() { return { 0, 0, 0 }; }

// MARK: Coat

static float3 catStripes(float3 base, float3 dark, float x, float amount) {
    float line = smoothstep(0.10, 0.62, sin(x)) * amount;
    return mix(base, dark, line);
}

// Color of the fur. `along` runs from the hip (0) to the chest (1), `up` from belly to back.
static float3 catCoat(constant CatBody &cat, float along, float up, float2 p) {
    int pattern = int(cat.base.w);
    float seed = cat.third.w;
    float3 base = cat.base.rgb;
    float wobble = noise2(float2(along * 5 + seed, up * 2.2)) - 0.5;
    if (pattern == 1) {
        // Tabby: dark bands over the back that fade towards a pale belly.
        base = mix(base, mix(base, cat.third.rgb, 0.65), smoothstep(-0.15, -0.95, up));
        return catStripes(base, cat.second.rgb, along * 24 + wobble * 3.4 + up * 1.2, smoothstep(-0.55, 0.35, up) * 0.75);
    }
    if (pattern == 2) {
        // Tuxedo: white chest and belly.
        float white = smoothstep(0.04, -0.12, up + 0.42 - smoothstep(0.62, 1.05, along) * 0.75 + wobble * 0.4);
        return mix(base, cat.second.rgb, white);
    }
    if (pattern == 3) {
        // Calico: large patches of two colors on white.
        float a = noise2(float2(along * 2.7 + seed, up * 1.1 + 3)), b = noise2(float2(along * 3.1 + seed + 40, up * 1.2 + 9));
        base = mix(cat.third.rgb, cat.base.rgb, smoothstep(0.50, 0.56, a) * smoothstep(-0.75, -0.45, up));
        return mix(base, cat.second.rgb, smoothstep(0.58, 0.64, b) * smoothstep(-0.55, -0.25, up));
    }
    if (pattern == 4) { return mix(base, mix(base, cat.second.rgb, 0.32), smoothstep(0.2, 1.0, up)); }
    // Plain, a little paler below.
    return mix(base, cat.second.rgb, smoothstep(-0.2, -1.0, up) * 0.35);
}

static float3 catLegCoat(constant CatBody &cat, float t, float2 p, float seed) {
    int pattern = int(cat.base.w);
    // `t` runs from the shoulder (0) to the paw (1).
    if (pattern == 1) { return catStripes(cat.base.rgb, cat.second.rgb, t * 21 + seed, 0.55 * smoothstep(1.0, 0.7, t)); }
    if (pattern == 2) { return mix(cat.base.rgb, cat.second.rgb, smoothstep(0.66, 0.74, t)); }
    if (pattern == 3) { return mix(hash11(seed + cat.third.w) > 0.5 ? cat.base.rgb : cat.second.rgb, cat.third.rgb, smoothstep(0.30, 0.42, t + 0.2 * hash11(seed * 3))); }
    if (pattern == 4) { return mix(cat.base.rgb, cat.second.rgb, smoothstep(0.35, 0.95, t)); }
    return cat.base.rgb;
}

static float3 catTailCoat(constant CatBody &cat, float t) {
    int pattern = int(cat.base.w);
    if (pattern == 1) { return mix(catStripes(cat.base.rgb, cat.second.rgb, t * 38, 0.75), cat.second.rgb, smoothstep(0.86, 0.94, t)); }
    if (pattern == 2) { return mix(cat.base.rgb, cat.second.rgb, smoothstep(0.86, 0.92, t)); }
    if (pattern == 3) { return mix(cat.second.rgb, cat.base.rgb, smoothstep(0.42, 0.52, t)); }
    if (pattern == 4) { return mix(mix(cat.base.rgb, cat.second.rgb, 0.4), cat.second.rgb, smoothstep(0.0, 0.5, t)); }
    return cat.base.rgb;
}

// Light on a rounded furry surface. `n` lies in the picture plane, the rest points to the viewer.
static float3 catLight(constant CatBody &cat, float3 color, float2 n, float dim, float fur, float rim = 1) {
    float r2 = min(dot(n, n), 1.0), z = sqrt(1 - r2);
    n.x *= sign(cat.frame.w);
    float3 toLight = normalize(float3(cat.light.w * 0.55, 0.75, 0.55));
    float direct = dot(float3(n, z), toLight), wrap = saturate(direct * 0.62 + 0.38);
    float3 lit = color * (0.34 + 0.86 * wrap * wrap) * cat.light.rgb * dim * (1 + fur);
    // Fur glows along the edge that faces the light.
    float edge = smoothstep(0.45, 1.0, r2) * saturate(dot(n, toLight.xy) * 1.1 + 0.15);
    lit += (color * 0.65 + 0.16) * cat.rim.rgb * cat.rim.w * edge * dim * rim;
    // Sheen of a smooth coat.
    lit += cat.light.rgb * 0.10 * pow(saturate(dot(float3(n, z), normalize(toLight + float3(0, 0, 1)))), 14.0) * dim;
    return lit;
}

// MARK: Head

static float catEllipse(float2 p, float2 r) {
    float k = length(p / r);
    return (k - 1) * min(r.x, r.y);
}

// Paints the head into `result`. `q` is measured from its center.
static float4 catHead(float4 result, float2 q, constant CatBody &cat, float crisp) {
    const float R = 3.7;
    float roll = cat.face.z, c = cos(roll), s = sin(roll);
    q = float2(q.x * c + q.y * s, -q.x * s + q.y * c);
    if (dot(q, q) > 72) { return result; }
    float yaw = cat.face.x, pitch = cat.face.y, turned = sin(yaw), front = cos(yaw);
    int pattern = int(cat.base.w);
    float fur = (noise2(q * float2(3.1, 2.2) + 7) - 0.5) * 0.30;
    float3 dark = cat.second.rgb, points = pattern == 4 ? dark : cat.base.rgb;

    // Ears, the far one first.
    for (int k = 0; k < 2; k++) {
        float side = (yaw >= 0) == (k == 0) ? 1 : -1, angle = yaw + side * 0.68;
        float flick = side > 0 ? cat.mood.y : cat.mood.x;
        float2 foot = float2(sin(angle) * R * 0.80, R * 0.60 + pitch * 0.6);
        float2 tip = foot + float2(side * 0.75 * front + turned * 0.35 + flick * 1.5 * (front > 0.5 ? side : -1), 3.35 - 0.8 * abs(flick));
        float width = 1.45 * mix(0.72, 1.0, abs(cos(angle)));
        CatClay ear = catClay();
        catLimb(ear, q, foot, tip, width, 0.16, 0, 1, 2.4);
        catFinish(ear, 2.4);
        float inside = saturate(0.5 - (ear.distance + fur * 0.4) * crisp);
        if (inside > 0) {
            float3 color = pattern == 3 ? (side > 0 ? cat.base.rgb : dark) : points;
            float3 lit = catLight(cat, color, ear.bend.xy * 0.8, k == 0 ? 0.78 : 1, fur);
            // The pink inside shows when the ear faces the viewer.
            float open = saturate(cos(angle) * 1.5) * saturate(1 - length(ear.bend.xy) * 1.35) * smoothstep(0.95, 0.35, ear.bend.z);
            lit = mix(lit, float3(0.86, 0.52, 0.50) * cat.light.rgb * (0.55 + 0.35 * ear.bend.z), open * 0.8);
            result = over(float4(lit, 1) * inside, result);
        }
    }

    // Skull, cheeks and muzzle.
    float2 muzzle = float2(turned * R * 0.98, -R * 0.32 + pitch * R * 0.75);
    CatClay skull = catClay();
    catLimb(skull, q, float2(-0.45, 0.10), float2(0.45, 0.10), R * 0.90, R * 0.90, 0, 0, 2.2);
    catLimb(skull, q, float2(-1.15 * front - 0.3 * turned, -0.95), float2(1.15 * front + 0.6 * turned, -0.95), R * 0.66, R * 0.66, 0, 0, 2.2);
    catLimb(skull, q, muzzle * 0.8, muzzle, 1.45, 1.22, 1, 1, 2.2);
    catFinish(skull, 2.2);
    float inside = saturate(0.5 - (skull.distance + fur) * crisp);
    if (inside > 0) {
        float2 n = clamp(q / R, -1.0, 1.0) * 0.55 + skull.bend.xy * 0.45, f = float2(q.x - turned * R * 0.55, q.y - pitch * R * 0.6);
        float3 color = cat.base.rgb;
        if (pattern == 1) {
            color = catStripes(color, dark, abs(f.x) * 4.2 + 0.3, smoothstep(0.8, 1.7, f.y) * 0.8);
            color = catStripes(color, dark, f.y * 4.6 + 1.0, smoothstep(1.8, 2.6, abs(f.x)) * smoothstep(1.2, 0.2, f.y) * 0.7);
            color = mix(color, mix(color, cat.third.rgb, 0.8), smoothstep(1.9, 0.9, length((q - muzzle) * float2(0.8, 1.1))));
        } else if (pattern == 2) {
            // A white blaze that widens over the muzzle.
            color = mix(color, dark, smoothstep(0.25, -0.15, abs(f.x) - 0.22 - 1.5 * smoothstep(0.7, -1.7, f.y)));
        } else if (pattern == 3) {
            float split = f.x + 0.5 * sin(f.y * 1.7);
            color = mix(split > 0 ? cat.base.rgb : dark, cat.third.rgb, smoothstep(0.35, -0.1, abs(f.x) - 0.3 - 1.9 * smoothstep(0.8, -1.4, f.y)));
        } else if (pattern == 4) {
            color = mix(color, dark, smoothstep(3.3, 1.0, length((q - muzzle * 0.8) * float2(0.95, 0.85))));
        } else {
            color = mix(color, cat.second.rgb, 0.25 * smoothstep(1.9, 0.9, length(q - muzzle)));
        }
        float3 lit = catLight(cat, color, n, 1, fur * 0.7);

        // Eyes sit on the round skull and get narrower as they turn away.
        float open = cat.face.w;
        for (int k = 0; k < 2; k++) {
            float angle = yaw + (k ? 0.47 : -0.47), narrow = cos(angle);
            if (narrow < 0.30) { continue; }
            float2 e = q - float2(sin(angle) * R * 0.93, 0.28 + pitch * R * 0.8);
            float2 size = float2(1.02 * narrow + 0.08, 1.02);
            if (open > 0.12) {
                // Almond shape: lids close from above and below.
                float lids = abs(e.y + 0.04) - size.y * open * sqrt(saturate(1 - pow(e.x / size.x, 2.0)));
                float eye = max(catEllipse(e, size), lids);
                lit = mix(lit, lit * 0.16, saturate(0.5 - (eye - 0.15) * crisp));
                float iris = saturate(0.5 - eye * crisp);
                float3 color = cat.eye.rgb * (0.72 + 0.5 * smoothstep(0.7, -0.9, e.y)) * (0.75 + 0.25 * cat.light.rgb);
                float2 gaze = e - float2(turned * 0.12, 0);
                float pupil = catEllipse(gaze, float2(mix(0.22, 0.82, cat.mood.z) * (0.4 + 0.6 * narrow), 0.86));
                color = mix(color, float3(0.02, 0.02, 0.03), saturate(0.5 - pupil * crisp));
                color += 0.95 * saturate(0.5 - (length(e - float2(0.32, 0.38)) - 0.26) * crisp);
                lit = mix(lit, color, iris);
            } else {
                // Closed: a contented curve.
                float curve = abs(e.y + 0.30 - 0.42 * pow(e.x / size.x, 2.0) * 1.0) - 0.15;
                lit = mix(lit, lit * 0.2, saturate(0.5 - max(curve, abs(e.x) - size.x) * crisp));
            }
        }
        // Nose and mouth.
        float2 nose = q - float2(turned * (R + 1.05), -R * 0.13 + pitch * R * 0.75);
        float tip = max(abs(nose.x) * 0.95 + nose.y * -0.75 - 0.30, nose.y - 0.24);
        lit = mix(lit, (pattern == 0 || pattern == 4 ? float3(0.30, 0.20, 0.20) : float3(0.88, 0.46, 0.46)) * cat.light.rgb, saturate(0.5 - tip * crisp));
        float2 mouth = q - float2(turned * (R + 0.65), -R * 0.40 + pitch * R * 0.75);
        float smile = max(abs(mouth.y - 0.30 * abs(mouth.x) + 0.05) - 0.09, abs(mouth.x) - 0.85 * (0.4 + 0.6 * front));
        lit = mix(lit, lit * 0.35, saturate(0.5 - smile * crisp) * 0.8);
        result = over(float4(lit, 1) * inside, result);
    }

    // Whiskers.
    float2 w = q - muzzle;
    for (int side = -1; side <= 1; side += 2) {
        float reach = side * front + turned * 0.35;
        if (side * front + turned < -0.2 && abs(turned) > 0.6) { continue; }
        for (int k = -1; k <= 1; k++) {
            float along = w.x * sign(reach + 1e-3), t = saturate(along / (5.2 * (0.45 + 0.55 * abs(reach))));
            float line = abs(w.y - k * (0.22 + 0.42 * along) + 0.16 * along * along * 0.3) - 0.04;
            float hair = saturate(0.75 - line * crisp) * step(0.9, along) * step(t, 0.999) * (1 - 0.6 * t);
            result = over(float4(mix(cat.light.rgb, float3(1), 0.4), 1) * hair * 0.40, result);
        }
    }
    return result;
}

// MARK: Body

// One leg: three bones and a paw with toes. Its upper end melts into the body behind it.
static float4 catLeg(float4 result, float2 p, constant float4 *bones, float3 thick, constant CatBody &cat, float dim, float seed, float crisp, float onBody) {
    CatClay leg = catClay();
    catLimb(leg, p, bones[0].xy, bones[0].zw, thick.x, thick.y, 0.0, 0.4, 2.6);
    catLimb(leg, p, bones[0].zw, bones[1].xy, thick.y, thick.z, 0.4, 0.75, 2.6);
    catLimb(leg, p, bones[1].xy, bones[1].zw + float2(0, 0.80), thick.z, 0.84, 0.75, 0.92, 2.6);
    catLimb(leg, p, bones[1].zw + float2(0, 0.80), bones[1].zw + float2(0.75, 0.72), 0.86, 0.74, 0.95, 1.0, 2.6);
    catFinish(leg, 2.6);
    float fur = (noise2(p * float2(4.2, 1.7) + seed) - 0.5) * 0.28;
    float melt = onBody * smoothstep(0.42, 0.12, leg.bend.z);
    float inside = saturate(0.5 - (leg.distance + fur * 0.35) * crisp) * mix(1.0, smoothstep(0.0, -1.3, leg.distance), melt);
    if (inside <= 0) { return result; }
    float3 lit = catLight(cat, catLegCoat(cat, leg.bend.z, p, seed), leg.bend.xy * (1 - 0.45 * melt), dim, fur, 1 - 0.85 * onBody);
    // Lines between the toes.
    float2 toe = p - bones[1].zw;
    float gap = min(abs(toe.x - 0.62), abs(toe.x - 1.12)) - 0.06;
    lit *= 1 - 0.45 * saturate(0.6 - max(gap, toe.y - 0.62) * crisp) * step(0.0, toe.x);
    return over(float4(lit, 1) * inside, result);
}

static float4 catTail(float4 result, float2 p, constant CatBody &cat, float crisp, float dim) {
    CatClay tail = catClay();
    float girth = cat.girth.w;
    for (int k = 0; k < 9; k++) {
        float2 a = k % 2 ? cat.tail[k / 2].zw : cat.tail[k / 2].xy, b = k % 2 ? cat.tail[k / 2 + 1].xy : cat.tail[k / 2].zw;
        float t = float(k) / 9;
        catLimb(tail, p, a, b, girth * (1.0 - 0.25 * t), girth * (1.0 - 0.25 * (t + 0.11)), t, t + 0.111, 3.0);
    }
    catFinish(tail, 3.0);
    float fur = (noise2(p * float2(3.4, 2.1)) - 0.5) * (0.35 + cat.second.w);
    float inside = saturate(0.5 - (tail.distance + fur * (0.15 + 0.7 * cat.second.w)) * crisp);
    if (inside <= 0) { return result; }
    return over(float4(catLight(cat, catTailCoat(cat, tail.bend.z), tail.bend.xy, dim, fur), 1) * inside, result);
}

fragment float4 catFragment(CatOut in [[stage_in]], constant CatBody &cat [[buffer(1)]]) {
    float2 p = in.p;
    float crisp = cat.frame.z;
    float4 result = 0;
    const float3 fore = float3(1.60, 1.05, 0.78), hind = float3(2.60, 1.42, 0.76);
    result = catLeg(result, p, cat.hindFar, hind, cat, 0.58, 3, crisp, 0);
    result = catLeg(result, p, cat.foreFar, fore, cat, 0.58, 1, crisp, 0);
    bool isFront = cat.mood.w > 0.5;
    if (!isFront) { result = catTail(result, p, cat, crisp, 0.92); }

    float2 hip = cat.hipBelly.xy, belly = cat.hipBelly.zw, chest = cat.chestHead.xy, head = cat.chestHead.zw;
    CatClay body = catClay();
    catLimb(body, p, hip, belly, cat.girth.x, cat.girth.y, 0, 0.5, 1.5);
    catLimb(body, p, belly, chest, cat.girth.y, cat.girth.z, 0.5, 0.92, 1.5);
    catLimb(body, p, chest, mix(chest, head, 0.75), cat.girth.z * 0.86, 2.35, 0.95, 1.12, 1.5);
    catFinish(body, 1.5);
    // Hair grows along the back and moves with it.
    float2 spine = normalize(chest - hip), side = float2(-spine.y, spine.x);
    float strand = noise2(float2(dot(p - hip, spine) * 3.4 + dot(p - hip, side) * 0.8, dot(p - hip, side) * 1.4) + 60) - 0.5;
    float fur = strand * (0.26 + cat.second.w * 0.8);
    float inside = saturate(0.5 - (body.distance + fur * (0.25 + 0.6 * cat.second.w)) * crisp);
    if (inside > 0) {
        // The surface normal turns with the spine, so "up" is always the back of the cat.
        float2 n = body.bend.xy;
        float up = dot(n, side);
        float3 lit = catLight(cat, catCoat(cat, body.bend.z, up, p), n, 1, fur * 0.8);
        // Soft shade behind the shoulder and in front of the thigh.
        float shoulder = length((p - cat.foreNear[0].xy) * float2(1, 0.8)), thigh = length(p - mix(cat.hindNear[0].xy, cat.hindNear[0].zw, 0.4));
        lit *= 1 - 0.16 * smoothstep(0.7, 0.0, abs(shoulder - 2.7)) - 0.20 * smoothstep(0.8, 0.0, abs(thigh - 3.3));
        result = over(float4(lit, 1) * inside, result);
    }
    result = catLeg(result, p, cat.hindNear, hind, cat, 1, 4, crisp, inside);
    result = catLeg(result, p, cat.foreNear, fore, cat, 1, 2, crisp, inside);
    if (isFront) { result = catTail(result, p, cat, crisp, 1); }
    return catHead(result, p - head, cat, crisp);
}

// MARK: Yarn

// Must match CatToys.Yarn.
struct CatYarn {
    float4 place;  // x, y, radius, angle
    float4 color;
    float4 light;
};

struct CatYarnOut {
    float4 position [[position]];
    float2 local;
};

vertex CatYarnOut catYarnVertex(uint id [[vertex_id]], constant FrameInfo &info [[buffer(0)]], constant CatYarn &ball [[buffer(1)]]) {
    CatYarnOut out;
    out.local = (float2(id & 1, id >> 1) * 2 - 1) * (1 + 1 / ball.place.z);
    out.position = toClip(ball.place.xy + out.local * ball.place.z, info);
    return out;
}

// A ball wound from many turns of wool that roll with it.
fragment float4 catYarnFragment(CatYarnOut in [[stage_in]], constant CatYarn &ball [[buffer(1)]]) {
    float r2 = dot(in.local, in.local), cut = saturate((1 - sqrt(r2)) * ball.place.z + 0.5);
    if (cut <= 0) { return 0; }
    float3 n = float3(in.local, sqrt(saturate(1 - r2)));
    float c = cos(ball.place.w), s = sin(ball.place.w);
    float3 m = float3(n.x * c + n.y * s, -n.x * s + n.y * c, n.z);
    // Three windings at different tilts, one on top of the other.
    float strand = 0;
    const float3 axes[3] = { float3(0.80, 0.55, 0.24), float3(-0.50, 0.75, 0.43), float3(0.15, -0.40, 0.90) };
    for (int k = 0; k < 3; k++) {
        float latitude = dot(m, axes[k]);
        float wound = 0.5 + 0.5 * cos(latitude * 24 + k);
        if (k == 0 || abs(dot(m, axes[(k + 1) % 3])) < 0.46) { strand = wound; }
    }
    float light = saturate(dot(n, normalize(float3(ball.light.w * 0.5, -0.75, 0.6))) * 0.6 + 0.45);
    float3 color = ball.color.rgb * (0.45 + 0.75 * light) * (0.62 + 0.5 * strand) * ball.light.rgb;
    return float4(color + 0.10 * strand * light, 1) * cut;
}
