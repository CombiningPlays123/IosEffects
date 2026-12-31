#include "EffectCommon.h"

#include "EffectBlend.h"

EFFECT(gradientWipeEffect) {
    float t = saturate(brightness(second.sample(edgeSampler, in.uv).rgb));
    if (p[3].x > 0.5) t = 1 - t;
    return source.sample(edgeSampler, in.uv) * remaining(t, p[0].x / 100, p[1].x / 100);
}
