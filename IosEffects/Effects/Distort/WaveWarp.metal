#include "EffectCommon.h"

EFFECT(waveWarpEffect) {
    float2 point = pointAt(in.uv, info);
    float2 direction = directionFrom(p[3].x);
    float t = dot(point, direction) / p[2].x - info.time * p[4].x + p[5].x / 360;
    float f = fract(t), wave;
    switch (int(p[0].x)) {
        case 0: wave = sin(t * 2 * M_PI_F); break;
        case 1: wave = f < 0.5 ? 1 : -1; break;
        case 2: wave = 1 - 4 * abs(f - 0.5); break;
        case 3: wave = 2 * f - 1; break;
        default: wave = valueNoise(float3(t * 2, 0, 0)) * 2 - 1; break;
    }
    return sampleAt(source, point + float2(-direction.y, direction.x) * wave * p[1].x, info);
}
