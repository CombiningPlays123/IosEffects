#include "EffectCommon.h"

EFFECT(opticsCompensationEffect) {
    float2 offset = pointAt(in.uv, info) - p[2].xy;
    float half_diagonal = length(info.layer) / 2;
    float angle = p[0].x * M_PI_F / 360;
    float r = length(offset) / half_diagonal;
    if (angle < 1e-3 || r < 1e-5) return source.sample(edgeSampler, in.uv);
    float bent = p[1].x > 0.5 ? atan(r * tan(angle)) / angle : tan(min(r * angle, 1.55)) / tan(angle);
    return sampleAt(source, p[2].xy + offset * bent / r, info);
}
