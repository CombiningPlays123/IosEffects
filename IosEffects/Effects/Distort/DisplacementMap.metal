#include "EffectCommon.h"

/// 0.5 means no movement, so a middle gray map changes nothing.
static float mapValue(float4 c, float channel) {
    int index = int(channel);
    if (index == 5) return 0.5;
    if (index == 4) return mix(0.5, brightness(straight(c).rgb), c.a);
    return index == 3 ? c.a : mix(0.5, straight(c)[index], c.a);
}

EFFECT(displacementMapEffect) {
    float4 map = second.sample(edgeSampler, in.uv);
    float2 amount = (float2(mapValue(map, p[1].x), mapValue(map, p[3].x)) * 2 - 1) * float2(p[2].x, p[4].x);
    float2 uv = uvAt(pointAt(in.uv, info) - amount, info);
    return p[5].x > 0.5 ? source.sample(mirrorSampler, uv) : source.sample(clearSampler, uv);
}
