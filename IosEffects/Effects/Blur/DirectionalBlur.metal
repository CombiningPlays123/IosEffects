#include "EffectCommon.h"

EFFECT(directionalBlurEffect) {
    float2 step = directionFrom(p[0].x) * p[1].x / info.canvas;
    float pixels = length(step * float2(source.get_width(), source.get_height()));
    int count = clamp(int(pixels), 1, 96);
    float4 sum = 0;
    for (int i = 0; i < count; i++) {
        sum += source.sample(clearSampler, in.uv + step * ((float(i) + 0.5) / float(count) - 0.5));
    }
    return sum / float(count);
}
