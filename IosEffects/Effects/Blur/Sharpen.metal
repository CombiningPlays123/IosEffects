#include "EffectCommon.h"

EFFECT(sharpenEffect) {
    float2 px = 1 / float2(source.get_width(), source.get_height());
    float4 center = source.sample(edgeSampler, in.uv);
    float4 around = (source.sample(edgeSampler, in.uv + float2(px.x, 0)) + source.sample(edgeSampler, in.uv - float2(px.x, 0))
                     + source.sample(edgeSampler, in.uv + float2(0, px.y)) + source.sample(edgeSampler, in.uv - float2(0, px.y))) / 4;
    float3 color = center.rgb + (center.rgb - around.rgb) * p[0].x / 50;
    return float4(clamp(color, 0.0, max(center.a, max3(center.r, center.g, center.b))), center.a);
}
