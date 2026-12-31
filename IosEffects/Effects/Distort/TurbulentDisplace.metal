#include "EffectCommon.h"

EFFECT(turbulentDisplaceEffect) {
    float2 point = pointAt(in.uv, info);
    float3 place = float3((point - p[3].xy) / p[2].x, p[5].x / 180);
    float2 n = float2(fractal(place, p[4].x, 0.5, 2), fractal(place + float3(43.7, 91.3, 0), p[4].x, 0.5, 2)) * 2 - 1;
    int type = int(p[0].x);
    if (type == 1 || type == 2) {
        // Push along the slope of the noise, or around it.
        float e = 0.05;
        float here = fractal(place, p[4].x, 0.5, 2);
        n = float2(fractal(place + float3(e, 0, 0), p[4].x, 0.5, 2) - here,
                   fractal(place + float3(0, e, 0), p[4].x, 0.5, 2) - here) / e;
        n = clamp(type == 1 ? n : float2(-n.y, n.x), -1.0, 1.0);
    }
    if (type == 3) n.y = 0;
    if (type == 4) n.x = 0;
    return sampleAt(source, point + n * p[1].x, info);
}
