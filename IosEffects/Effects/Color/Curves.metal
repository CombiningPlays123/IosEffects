#include "EffectCommon.h"

EFFECT(curvesEffect) {
    float4 c = straight(source.sample(edgeSampler, in.uv));
    // Aim at the middle of each step in the table.
    float3 x = (saturate(c.rgb) * 255 + 0.5) / 256;
    c.rgb = float3(second.sample(edgeSampler, float2(x.r, 0.5)).r, second.sample(edgeSampler, float2(x.g, 0.5)).g,
                   second.sample(edgeSampler, float2(x.b, 0.5)).b);
    return premultiplied(c);
}
