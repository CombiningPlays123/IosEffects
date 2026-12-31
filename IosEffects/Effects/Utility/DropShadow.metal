#include "EffectCommon.h"

EFFECT(dropShadowEffect) {
    float2 point = pointAt(in.uv, info) - directionFrom(p[2].x) * p[3].x;
    float4 shadow = float4(p[0].rgb, 1) * sampleAt(second, point, info).a * p[1].x / 100;
    return p[5].x > 0.5 ? shadow : over(source.sample(edgeSampler, in.uv), shadow);
}
