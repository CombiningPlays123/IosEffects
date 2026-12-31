#include "EffectCommon.h"

EFFECT(radialBlurEffect) {
    float2 center = p[1].xy;
    float2 offset = pointAt(in.uv, info) - center;
    float amount = p[0].x / 100;
    float travel = p[2].x < 0.5 ? amount * M_PI_F / 2 * length(offset) : amount * length(offset);
    int count = clamp(int(travel * info.scale), 1, 96);
    float4 sum = 0;
    for (int i = 0; i < count; i++) {
        float t = (float(i) + 0.5) / float(count) - 0.5;
        float2 moved = p[2].x < 0.5 ? rotated(offset, t * amount * M_PI_F / 2) : offset * (1 + t * amount);
        sum += sampleAt(source, center + moved, info);
    }
    return sum / float(count);
}
