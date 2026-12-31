#include "EffectCommon.h"

EFFECT(fillEffect) {
    float4 c = source.sample(edgeSampler, in.uv);
    return float4(mix(c.rgb, p[0].rgb * c.a, p[1].x / 100), c.a);
}
