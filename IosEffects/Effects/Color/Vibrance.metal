#include "EffectCommon.h"

EFFECT(vibranceEffect) {
    float4 c = straight(source.sample(edgeSampler, in.uv));
    float high = max3(c.r, c.g, c.b), low = min3(c.r, c.g, c.b);
    // Dull colors change most, and skin tones (red over green over blue) less.
    float skin = c.r > c.g && c.g > c.b ? 0.5 : 1;
    float amount = 1 + p[0].x / 100 * (1 - saturate(high - low)) * skin;
    amount *= 1 + p[1].x / 100;
    c.rgb = saturate(mix(float3(brightness(c.rgb)), c.rgb, amount));
    return premultiplied(c);
}
