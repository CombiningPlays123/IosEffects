#include "EffectCommon.h"

// xy: offset to the nearest covered pixel, zw: to the nearest uncovered one.
constant float farAway = 10000;

EFFECT(distanceSeedEffect) {
    float a = source.read(uint2(in.position.xy)).a;
    return a >= 0.5 ? float4(0, 0, farAway, farAway) : float4(farAway, farAway, 0, 0);
}

EFFECT(distanceFloodEffect) {
    int2 pixel = int2(in.position.xy);
    int2 size = int2(source.get_width(), source.get_height());
    float4 best = source.read(uint2(pixel));
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            int2 offset = int2(x, y) * int(p[0].x);
            int2 other = pixel + offset;
            if (any(other < 0) || any(other >= size)) continue;
            float4 found = source.read(uint2(other));
            float2 covered = found.xy + float2(offset), clear = found.zw + float2(offset);
            if (found.x < farAway && length_squared(covered) < length_squared(best.xy)) best.xy = covered;
            if (found.z < farAway && length_squared(clear) < length_squared(best.zw)) best.zw = clear;
        }
    }
    return best;
}

EFFECT(distanceFinishEffect) {
    int2 pixel = int2(in.position.xy);
    int2 last = int2(source.get_width(), source.get_height()) - 1;
    float4 field = source.read(uint2(pixel));
    bool isInside = field.x == 0 && field.y == 0;
    float2 offset = isInside ? field.zw : field.xy;
    // How much of that pixel is covered says where in it the outline runs.
    float a = second.read(uint2(clamp(pixel + int2(round(offset)), int2(0), last))).a;
    float away = length(offset) - abs(a - 0.5);
    return float4((isInside ? -away : away) / info.scale, field.xy, 1);
}
