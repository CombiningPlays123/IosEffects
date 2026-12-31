#include "EffectCommon.h"

#include "EffectBlend.h"

EFFECT(blockDissolveEffect) {
    float2 cell = floor(pointAt(in.uv, info) / float2(p[1].x, p[2].x));
    float t = hash(float3(cell + 500, 3));
    return source.sample(edgeSampler, in.uv) * remaining(t, p[0].x / 100, p[3].x / 100);
}
