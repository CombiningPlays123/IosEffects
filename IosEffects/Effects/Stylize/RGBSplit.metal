#include "EffectCommon.h"

EFFECT(rgbSplitEffect) {
    float2 point = pointAt(in.uv, info);
    // Lens style grows toward the edges, the way cheap glass splits color.
    float2 outward = (point - info.layer / 2) / (length(info.layer) / 2);
    float2 offset = mix(directionFrom(p[1].x), outward, p[2].x / 100) * p[0].x;
    float4 red = sampleAt(source, point - offset, info);
    float4 green = sampleAt(source, point, info);
    float4 blue = sampleAt(source, point + offset, info);
    return float4(red.r, green.g, blue.b, max3(red.a, green.a, blue.a));
}
