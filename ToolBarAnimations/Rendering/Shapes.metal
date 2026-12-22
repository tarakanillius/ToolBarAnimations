#include "Common.h"

vertex FullOut fullVertex(uint id [[vertex_id]]) {
    return { float4(float2(id & 1, id >> 1) * 2 - 1, 0, 1) };
}

// MARK: Shapes

struct Shape {
    float2 center;
    float2 halfSize;
    float4 color;
    float rotation;
    float radius;
    float softness;
    float stroke;
};

struct ShapeOut {
    float4 position [[position]];
    float2 local;
    float2 halfSize [[flat]];
    float4 color [[flat]];
    float3 style [[flat]];
};

vertex ShapeOut shapeVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                            constant FrameInfo &info [[buffer(0)]], const device Shape *shapes [[buffer(1)]]) {
    Shape shape = shapes[instance];
    float2 local = (float2(id & 1, id >> 1) * 2 - 1) * (shape.halfSize + shape.softness + shape.stroke * 0.5 + 1);
    float c = cos(shape.rotation), s = sin(shape.rotation);
    ShapeOut out;
    out.position = toClip(shape.center + float2(local.x * c - local.y * s, local.x * s + local.y * c), info);
    out.local = local;
    out.halfSize = shape.halfSize;
    out.color = shape.color;
    out.style = float3(shape.radius, shape.softness, shape.stroke);
    return out;
}

fragment float4 shapeFragment(ShapeOut in [[stage_in]]) {
    float d = boxDistance(in.local, in.halfSize, in.style.x);
    if (in.style.z > 0) { d = abs(d) - in.style.z * 0.5; }
    if (in.style.y <= 0) { return in.color * cover(d); }
    float fade = saturate(1 - d / in.style.y);
    return in.color * fade * fade;
}

// MARK: Sprites

struct Sprite {
    float2 center;
    float2 halfSize;
    float4 tint;
    float rotation;
    float frame;
    float2 padding;
};

struct SpriteOut {
    float4 position [[position]];
    float2 uv;
    float4 tint [[flat]];
    uint frame [[flat]];
};

vertex SpriteOut spriteVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                              constant FrameInfo &info [[buffer(0)]], const device Sprite *sprites [[buffer(1)]]) {
    Sprite sprite = sprites[instance];
    float2 uv = float2(id & 1, id >> 1), local = (uv * 2 - 1) * sprite.halfSize;
    float c = cos(sprite.rotation), s = sin(sprite.rotation);
    SpriteOut out;
    out.position = toClip(sprite.center + float2(local.x * c - local.y * s, local.x * s + local.y * c), info);
    out.uv = uv;
    out.tint = sprite.tint;
    out.frame = uint(max(0.0, sprite.frame));
    return out;
}

fragment float4 spriteFragment(SpriteOut in [[stage_in]], texture2d_array<float> sheet [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_zero);
    return sheet.sample(smooth, in.uv, in.frame) * in.tint;
}
