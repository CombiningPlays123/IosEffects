#include "EffectCommon.h"

/// Places the matte over the layer's own area. p[0]: threshold, p[1]: softness, p[2]: keep the background instead.
EFFECT(personMatteEffect) {
    float2 uv = pointAt(in.uv, info) / info.layer;
    float person = source.sample(edgeSampler, uv).r;
    float reach = max(p[1].x / 2, 0.01);
    float amount = smoothstep(p[0].x - reach, p[0].x + reach, person);
    return float4(p[2].x > 0.5 ? 1 - amount : amount, 0, 0, 1);
}

EFFECT(personCutEffect) {
    float4 color = source.sample(edgeSampler, in.uv);
    float amount = second.sample(edgeSampler, in.uv).r;
    return p[0].x > 0.5 ? float4(float3(amount) * color.a, color.a) : color * amount;
}
