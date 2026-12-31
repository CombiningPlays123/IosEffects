#include "EffectCommon.h"

EFFECT(matteChokerEffect) {
    float4 c = source.sample(edgeSampler, in.uv), soft = second.sample(edgeSampler, in.uv);
    float middle = 0.5 + p[0].x * 0.48;
    float width = max(p[1].x * min(middle, 1 - middle) * 2, 0.02);
    float alpha = saturate((soft.a - middle) / width + 0.5);
    float3 color = c.a > 0.05 ? straight(c).rgb : straight(soft).rgb;
    return float4(color * alpha, alpha);
}
