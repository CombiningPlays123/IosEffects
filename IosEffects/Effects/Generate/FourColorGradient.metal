#include "EffectCommon.h"

#include "EffectBlend.h"

EFFECT(fourColorGradientEffect) {
    float2 point = pointAt(in.uv, info);
    float power = 300 / (p[8].x + 50);
    float3 sum = 0;
    float total = 0;
    for (int i = 0; i < 4; i++) {
        float away = distance(point, p[i * 2].xy) / length(info.layer) + 0.01;
        float weight = pow(away, -power);
        sum += p[i * 2 + 1].rgb * weight;
        total += weight;
    }
    return generated(source.sample(edgeSampler, in.uv), sum / total, p[9].x / 100, p[10].x);
}
