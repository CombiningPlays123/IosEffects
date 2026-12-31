#include "EffectCommon.h"

EFFECT(polarCoordinatesEffect) {
    float2 point = pointAt(in.uv, info), center = info.layer / 2, target;
    if (p[1].x < 0.5) {
        float2 offset = point - center;
        float turn = fract(atan2(offset.x, -offset.y) / (2 * M_PI_F));
        target = float2(turn * info.layer.x, length(offset) / center.y * info.layer.y);
    } else {
        float angle = point.x / info.layer.x * 2 * M_PI_F;
        target = center + float2(sin(angle), -cos(angle)) * point.y / 2;
    }
    return sampleAt(source, mix(point, target, p[0].x / 100), info);
}
