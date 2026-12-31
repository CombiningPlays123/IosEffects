#include "EffectCommon.h"

EFFECT(tritoneEffect) {
    float4 c = straight(source.sample(edgeSampler, in.uv));
    float l = saturate(brightness(c.rgb));
    float3 toned = l < 0.5 ? mix(p[2].rgb, p[1].rgb, l * 2) : mix(p[1].rgb, p[0].rgb, l * 2 - 1);
    c.rgb = mix(toned, c.rgb, p[3].x / 100);
    return premultiplied(c);
}
