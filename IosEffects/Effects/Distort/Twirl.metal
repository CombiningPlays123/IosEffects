#include "EffectCommon.h"

EFFECT(twirlEffect) {
    float2 point = pointAt(in.uv, info);
    float2 offset = point - p[2].xy;
    float radius = max(info.layer.x, info.layer.y) * p[1].x / 100;
    float inside = saturate(1 - length(offset) / max(radius, 1e-3));
    return sampleAt(source, p[2].xy + rotated(offset, -p[0].x * M_PI_F / 180 * inside * inside), info);
}
