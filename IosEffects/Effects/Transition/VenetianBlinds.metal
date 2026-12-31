#include "EffectCommon.h"

#include "EffectBlend.h"

EFFECT(venetianBlindsEffect) {
    float t = fract(dot(pointAt(in.uv, info), directionFrom(p[1].x)) / p[2].x);
    float feather = min(max(p[3].x, 1 / info.scale) / p[2].x, 1.0);
    return source.sample(edgeSampler, in.uv) * remaining(t, p[0].x / 100, feather);
}
