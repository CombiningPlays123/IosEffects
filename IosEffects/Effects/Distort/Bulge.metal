#include "EffectCommon.h"

EFFECT(bulgeEffect) {
    float2 point = pointAt(in.uv, info);
    float2 offset = point - p[2].xy;
    float inside = saturate(1 - length(offset / float2(p[0].x, p[1].x)));
    return sampleAt(source, p[2].xy + offset * (1 - p[3].x * inside * inside), info);
}
