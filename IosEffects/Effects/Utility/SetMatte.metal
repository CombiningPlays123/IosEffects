#include "EffectCommon.h"

EFFECT(setMatteEffect) {
    float4 matte = second.sample(edgeSampler, in.uv);
    int channel = int(p[1].x);
    float amount = channel == 0 ? matte.a : channel == 1 ? brightness(matte.rgb) : matte[channel - 2];
    if (p[2].x > 0.5) amount = 1 - amount;
    return source.sample(edgeSampler, in.uv) * saturate(amount);
}
