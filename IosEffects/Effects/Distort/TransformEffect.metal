#include "EffectCommon.h"

EFFECT(transformEffect) {
    float2 scale = float2(p[2].x, p[3].x) / 100;
    if (abs(scale.x) < 1e-5 || abs(scale.y) < 1e-5) return 0;
    float2 offset = rotated(pointAt(in.uv, info) - p[1].xy, -p[5].x * M_PI_F / 180);
    offset.x += offset.y * tan(p[4].x * M_PI_F / 180);
    return sampleAt(source, p[0].xy + offset / scale, info) * p[6].x / 100;
}
