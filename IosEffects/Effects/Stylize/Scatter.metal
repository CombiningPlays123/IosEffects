#include "EffectCommon.h"

EFFECT(scatterEffect) {
    float2 pixel = floor(in.position.xy);
    float2 offset = (hash2(float3(pixel, p[2].x + 1)) * 2 - 1) * p[0].x;
    if (p[1].x == 1) offset.y = 0;
    if (p[1].x == 2) offset.x = 0;
    return sampleAt(source, pointAt(in.uv, info) + offset, info);
}
