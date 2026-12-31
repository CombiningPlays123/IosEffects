#include <metal_stdlib>
using namespace metal;

// Colors are gamma-encoded sRGB with premultiplied alpha.

struct QuadUniforms {
    float4x4 matrix;   // layer pixels to clip space
    float4 color;      // straight alpha; used when untextured
    float2 size;       // layer pixels
    float2 padding;    // extra border, in layer pixels, that gives edges room to fade
    float2 origin;     // layer position of the top left corner
    float opacity;
    uint isTextured;
};

struct QuadVertex {
    float4 position [[position]];
    float2 uv;
};

vertex QuadVertex quadVertex(uint id [[vertex_id]], constant QuadUniforms &u [[buffer(0)]]) {
    float2 corner = float2(id & 1, id >> 1);
    float2 point = corner * (u.size + 2 * u.padding) - u.padding;
    QuadVertex out;
    out.position = u.matrix * float4(point + u.origin, 0, 1);
    out.uv = point / u.size;
    return out;
}

fragment float4 quadFragment(QuadVertex in [[stage_in]],
                             constant QuadUniforms &u [[buffer(0)]],
                             texture2d<float> source [[texture(0)]]) {
    constexpr sampler linearSampler(filter::linear, mip_filter::linear, address::clamp_to_edge);
    // Fades over the one pixel that straddles each edge.
    float2 width = max(fwidth(in.uv), 1e-7);
    float2 inside = min(in.uv, 1 - in.uv) / width + 0.5;
    float coverage = saturate(inside.x) * saturate(inside.y);
    float4 color = u.isTextured ? source.sample(linearSampler, in.uv)
                                : float4(u.color.rgb * u.color.a, u.color.a);
    return color * coverage * u.opacity;
}

struct ScreenVertex {
    float4 position [[position]];
    float2 uv;
};

vertex ScreenVertex screenVertex(uint id [[vertex_id]]) {
    float2 uv = float2((id << 1) & 2, id & 2);
    ScreenVertex out;
    out.position = float4(uv.x * 2 - 1, 1 - uv.y * 2, 0, 1);
    out.uv = uv;
    return out;
}

/// Puts a frame over a background color (premultiplied; transparent leaves the frame as it is).
fragment float4 resolveFragment(ScreenVertex in [[stage_in]],
                                constant float4 &background [[buffer(0)]],
                                texture2d<float> source [[texture(0)]]) {
    constexpr sampler linearSampler(filter::linear, address::clamp_to_edge);
    float4 color = source.sample(linearSampler, in.uv);
    return saturate(color + background * (1 - color.a));
}

// MARK: Blend modes

static float luminance(float3 c) { return dot(c, float3(0.3, 0.59, 0.11)); }

static float3 clipColor(float3 c) {
    float l = luminance(c);
    float low = min3(c.r, c.g, c.b);
    float high = max3(c.r, c.g, c.b);
    if (low < 0) c = l + (c - l) * l / (l - low);
    if (high > 1) c = l + (c - l) * (1 - l) / (high - l);
    return c;
}

static float3 setLuminance(float3 c, float l) { return clipColor(c + (l - luminance(c))); }

static float saturationOf(float3 c) { return max3(c.r, c.g, c.b) - min3(c.r, c.g, c.b); }

static float3 setSaturation(float3 c, float s) {
    float low = min3(c.r, c.g, c.b);
    float range = saturationOf(c);
    return range > 0 ? (c - low) * s / range : float3(0);
}

static float3 colorBurn(float3 b, float3 s) {
    return select(select(1 - min((1 - b) / max(s, 1e-6), 1.0), float3(0), s <= 0), float3(1), b >= 1);
}

static float3 colorDodge(float3 b, float3 s) {
    return select(select(min(b / max(1 - s, 1e-6), 1.0), float3(1), s >= 1), float3(0), b <= 0);
}

static float3 hardLight(float3 b, float3 s) {
    return select(1 - 2 * (1 - b) * (1 - s), 2 * b * s, s <= 0.5);
}

static float3 softLight(float3 b, float3 s) {
    float3 d = select(sqrt(b), ((16 * b - 12) * b + 4) * b, b <= 0.25);
    return select(b + (2 * s - 1) * (d - b), b - (1 - 2 * s) * b * (1 - b), s <= 0.5);
}

static float3 vividLight(float3 b, float3 s) {
    return select(colorDodge(b, 2 * s - 1), colorBurn(b, 2 * s), s <= 0.5);
}

// Case numbers follow the order of `BlendMode.allCases`.
static float3 blend(uint mode, float3 b, float3 s) {
    switch (mode) {
        case 2: return min(b, s);
        case 3: return b * s;
        case 4: return colorBurn(b, s);
        case 5: return max(b + s - 1, 0.0);
        case 6: return luminance(s) < luminance(b) ? s : b;
        case 7: case 11: return min(b + s, 1.0);
        case 8: return max(b, s);
        case 9: return b + s - b * s;
        case 10: return colorDodge(b, s);
        case 12: return luminance(s) > luminance(b) ? s : b;
        case 13: return hardLight(s, b);
        case 14: return softLight(b, s);
        case 15: return hardLight(b, s);
        case 16: return saturate(b + 2 * s - 1);
        case 17: return vividLight(b, s);
        case 18: return select(max(b, 2 * s - 1), min(b, 2 * s), s <= 0.5);
        case 19: return select(float3(0), float3(1), b + s >= 1);
        case 20: return abs(b - s);
        case 21: return b + s - 2 * b * s;
        case 22: return max(b - s, 0.0);
        case 23: return min(b / max(s, 1e-6), 1.0);
        case 24: return setLuminance(setSaturation(s, saturationOf(b)), luminance(b));
        case 25: return setLuminance(setSaturation(b, saturationOf(s)), luminance(b));
        case 26: return setLuminance(s, luminance(b));
        case 27: return setLuminance(b, luminance(s));
        default: return s;
    }
}

fragment float4 blendFragment(ScreenVertex in [[stage_in]],
                              constant uint &mode [[buffer(0)]],
                              texture2d<float> backdropTexture [[texture(0)]],
                              texture2d<float> sourceTexture [[texture(1)]]) {
    uint2 pixel = uint2(in.position.xy);
    float4 backdrop = backdropTexture.read(pixel);
    float4 source = sourceTexture.read(pixel);

    switch (mode) {
        case 1: { // dissolve: whole pixels appear in proportion to alpha
            float noise = fract(sin(dot(float2(pixel), float2(12.9898, 78.233))) * 43758.5453);
            return source.a > noise ? float4(source.rgb / source.a, 1) : backdrop;
        }
        case 28: return backdrop * source.a;
        case 29: return backdrop * luminance(source.rgb);
        case 30: return backdrop * (1 - source.a);
        case 31: return backdrop * (1 - luminance(source.rgb));
        case 32: return min(backdrop + source, 1.0);
        default: break;
    }

    float3 b = backdrop.a > 0 ? saturate(backdrop.rgb / backdrop.a) : float3(0);
    float3 s = source.a > 0 ? saturate(source.rgb / source.a) : float3(0);
    float3 mixed = mix(s, blend(mode, b, s), backdrop.a);
    return float4(mixed * source.a + backdrop.rgb * (1 - source.a),
                  source.a + backdrop.a * (1 - source.a));
}
