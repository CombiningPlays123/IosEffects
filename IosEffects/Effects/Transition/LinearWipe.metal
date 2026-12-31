#include "EffectCommon.h"

#include "EffectBlend.h"

EFFECT(linearWipeEffect) {
    float2 direction = directionFrom(p[1].x);
    float reach = max(dot(abs(direction), info.layer), 1e-3);
    float t = dot(pointAt(in.uv, info) - info.layer / 2, direction) / reach + 0.5;
    return source.sample(edgeSampler, in.uv) * remaining(t, p[0].x / 100, max(p[2].x, 1 / info.scale) / reach);
}
