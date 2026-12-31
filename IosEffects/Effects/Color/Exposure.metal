#include "EffectCommon.h"

EFFECT(exposureEffect) {
    float4 c = straight(source.sample(edgeSampler, in.uv));
    // Stops of light only make sense on linear values.
    float3 light = toLinear(c.rgb) * exp2(p[0].x) + p[1].x;
    c.rgb = pow(toGamma(light), 1 / p[2].x);
    return premultiplied(c);
}
