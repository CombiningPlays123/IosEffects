#ifndef EffectCommon_h
#define EffectCommon_h

#include <metal_stdlib>
using namespace metal;

// Colors are gamma-encoded sRGB with premultiplied alpha. Points are in layer pixels, y down.

struct EffectInfo {
    float2 origin;  // layer position of the canvas's top left corner
    float2 canvas;  // layer pixels
    float2 layer;   // layer pixels
    float scale;    // texture pixels per layer pixel
    float time;     // seconds
};

struct EffectVertex {
    float4 position [[position]];
    float2 uv;
};

/// Every effect pass has the same inputs: `p` holds its parameters in order, one float4 each.
#define EFFECT(name) \
    fragment float4 name(EffectVertex in [[stage_in]], constant EffectInfo &info [[buffer(0)]], \
                         constant float4 *p [[buffer(1)]], texture2d<float> source [[texture(0)]], \
                         texture2d<float> second [[texture(1)]], \
                         texture2d<float> third [[texture(2)]])

constexpr sampler edgeSampler(filter::linear, address::clamp_to_edge);
constexpr sampler clearSampler(filter::linear, address::clamp_to_zero);
constexpr sampler mirrorSampler(filter::linear, address::mirrored_repeat);

inline float2 pointAt(float2 uv, constant EffectInfo &info) { return info.origin + uv * info.canvas; }
inline float2 uvAt(float2 point, constant EffectInfo &info) { return (point - info.origin) / info.canvas; }

/// The picture at a layer position; transparent beyond the canvas.
inline float4 sampleAt(texture2d<float> source, float2 point, constant EffectInfo &info) {
    return source.sample(clearSampler, uvAt(point, info));
}

inline float4 straight(float4 c) { return c.a > 1e-5 ? float4(c.rgb / c.a, c.a) : float4(0); }
inline float4 premultiplied(float4 c) { return float4(c.rgb * c.a, c.a); }
inline float brightness(float3 c) { return dot(c, float3(0.299, 0.587, 0.114)); }
inline float4 over(float4 top, float4 bottom) { return top + bottom * (1 - top.a); }

/// Degrees clockwise from straight up.
inline float2 directionFrom(float degrees) {
    float a = degrees * M_PI_F / 180;
    return float2(sin(a), -cos(a));
}

inline float2 rotated(float2 v, float radians) {
    float s = sin(radians), c = cos(radians);
    return float2(v.x * c - v.y * s, v.x * s + v.y * c);
}

inline float3 toLinear(float3 c) { return pow(max(c, 0.0), 2.2); }
inline float3 toGamma(float3 c) { return pow(max(c, 0.0), 1 / 2.2); }

inline float3 rgbToHSL(float3 c) {
    float high = max3(c.r, c.g, c.b), low = min3(c.r, c.g, c.b);
    float l = (high + low) / 2, d = high - low;
    if (d < 1e-5) return float3(0, 0, l);
    float s = d / max(1 - abs(2 * l - 1), 1e-5);
    float h = high == c.r ? (c.g - c.b) / d + (c.g < c.b ? 6 : 0) : high == c.g ? (c.b - c.r) / d + 2 : (c.r - c.g) / d + 4;
    return float3(h / 6, s, l);
}

inline float3 hslToRGB(float3 c) {
    float3 k = saturate(abs(fmod(fract(c.x) * 6 + float3(0, 4, 2), 6) - 3) - 1);
    return c.z + c.y * (k - 0.5) * (1 - abs(2 * c.z - 1));
}

inline float hash(float3 p) {
    p = fract(p * 0.1031);
    p += dot(p, p.zyx + 31.32);
    return fract((p.x + p.y) * p.z);
}

inline float2 hash2(float3 p) { return float2(hash(p), hash(p + 71.7)); }

/// Smooth random values between 0 and 1.
inline float valueNoise(float3 p) {
    float3 i = floor(p), f = fract(p);
    f = f * f * f * (f * (f * 6 - 15) + 10);
    float4 low = float4(hash(i), hash(i + float3(1, 0, 0)), hash(i + float3(0, 1, 0)), hash(i + float3(1, 1, 0)));
    i.z += 1;
    float4 high = float4(hash(i), hash(i + float3(1, 0, 0)), hash(i + float3(0, 1, 0)), hash(i + float3(1, 1, 0)));
    float4 slice = mix(low, high, f.z);
    float2 row = mix(slice.xz, slice.yw, f.x);
    return mix(row.x, row.y, f.y);
}

/// Layered noise between about 0 and 1. `complexity` can be fractional.
inline float fractal(float3 p, float complexity, float influence, float scaling) {
    float sum = 0, total = 0, strength = 1;
    for (int octave = 0; octave < 10 && float(octave) < complexity; octave++) {
        float weight = strength * saturate(complexity - float(octave));
        sum += weight * valueNoise(p);
        total += weight;
        strength *= influence;
        p = float3(rotated(p.xy, 0.5) * scaling + 17.3, p.z + 5.1);
    }
    return total > 0 ? sum / total : 0.5;
}

#endif
