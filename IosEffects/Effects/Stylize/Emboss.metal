#include "EffectCommon.h"

EFFECT(embossEffect) {
    float2 offset = directionFrom(p[0].x) * p[1].x;
    float2 point = pointAt(in.uv, info);
    float4 original = source.sample(edgeSampler, in.uv);
    float3 lit = source.sample(edgeSampler, uvAt(point - offset, info)).rgb;
    float3 shaded = source.sample(edgeSampler, uvAt(point + offset, info)).rgb;
    float3 relief = (lit - shaded) * p[2].x / 100;
    float3 result = p[3].x > 0.5 ? straight(original).rgb + relief : float3(0.5 + brightness(relief));
    return mix(float4(saturate(result) * original.a, original.a), original, p[4].x / 100);
}
