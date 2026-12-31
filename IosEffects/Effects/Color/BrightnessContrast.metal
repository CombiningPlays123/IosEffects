#include "EffectCommon.h"

EFFECT(brightnessContrastEffect) {
    float4 c = straight(source.sample(edgeSampler, in.uv));
    float contrast = p[1].x / 100;
    float slope = contrast > 0 ? 1 / max(1 - contrast, 0.01) : 1 + contrast;
    c.rgb = saturate((c.rgb + p[0].x / 255 - 0.5) * slope + 0.5);
    return premultiplied(c);
}
