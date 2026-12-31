#include "EffectCommon.h"

#include "EffectBlend.h"

EFFECT(radialWipeEffect) {
    float2 offset = pointAt(in.uv, info) - p[2].xy;
    float t = fract(atan2(offset.x, -offset.y) / (2 * M_PI_F) - p[1].x / 360);
    if (p[3].x == 1) t = 1 - t;
    if (p[3].x == 2) t = 1 - abs(2 * t - 1);
    float around = 2 * M_PI_F * max(length(offset), 1.0) * (p[3].x == 2 ? 0.5 : 1);
    float feather = min(max(p[4].x, 1 / info.scale) / around, 1.0);
    return source.sample(edgeSampler, in.uv) * remaining(t, p[0].x / 100, feather);
}
