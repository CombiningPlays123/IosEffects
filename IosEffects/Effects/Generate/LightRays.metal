#include "EffectCommon.h"

/// Smears light away from p[0], reaching p[1] of the way back to it.
EFFECT(raySweepEffect) {
    float2 offset = pointAt(in.uv, info) - p[0].xy;
    float4 sum = 0;
    float total = 0;
    for (int i = 0; i < 48; i++) {
        float t = float(i) / 48;
        float weight = 1 - t * 0.8;
        sum += sampleAt(source, p[0].xy + offset * (1 - t * p[1].x), info) * weight;
        total += weight;
    }
    return sum / total;
}

EFFECT(lightRaysEffect) {
    float4 base = source.sample(edgeSampler, in.uv);
    float3 light = second.sample(edgeSampler, in.uv).rgb;
    float2 offset = pointAt(in.uv, info) - p[0].xy;
    float2 around = normalize(offset + 1e-4) * 12;
    float shimmer = valueNoise(float3(around, p[5].x / 60)) * valueNoise(float3(around * 3, p[5].x / 40)) * 3;
    light *= p[2].x * mix(1.0, shimmer, p[4].x / 100);
    if (p[6].x > 0.5) light = p[7].rgb * max3(light.r, light.g, light.b);
    float level = saturate(max3(light.r, light.g, light.b));
    return float4(base.rgb + light, saturate(base.a + level * (1 - base.a)));
}
