#include "EffectCommon.h"

EFFECT(posterizeEffect) {
    float4 c = straight(source.sample(edgeSampler, in.uv));
    float levels = max(floor(p[0].x), 2.0);
    c.rgb = min(floor(saturate(c.rgb) * levels), levels - 1) / (levels - 1);
    return premultiplied(c);
}
