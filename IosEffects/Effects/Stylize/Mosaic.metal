#include "EffectCommon.h"

EFFECT(mosaicEffect) {
    float2 blocks = max(floor(float2(p[0].x, p[1].x)), 1.0);
    float2 cell = floor(pointAt(in.uv, info) / info.layer * blocks);
    float4 sum = 0;
    for (int y = 0; y < 6; y++) {
        for (int x = 0; x < 6; x++) {
            sum += sampleAt(source, (cell + (float2(x, y) + 0.5) / 6) / blocks * info.layer, info);
        }
    }
    return sum / 36;
}
