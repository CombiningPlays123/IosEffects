#include "EffectCommon.h"

EFFECT(mirrorEffect) {
    float2 point = pointAt(in.uv, info);
    float2 normal = directionFrom(p[1].x);
    float beyond = max(dot(point - p[0].xy, normal), 0.0);
    return sampleAt(source, point - 2 * beyond * normal, info);
}
