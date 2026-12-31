#include "EffectCommon.h"

EFFECT(tintEffect) {
    float4 c = straight(source.sample(edgeSampler, in.uv));
    c.rgb = mix(c.rgb, mix(p[0].rgb, p[1].rgb, brightness(c.rgb)), p[2].x / 100);
    return premultiplied(c);
}
