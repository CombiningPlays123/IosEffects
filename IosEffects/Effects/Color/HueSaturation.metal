#include "EffectCommon.h"

EFFECT(hueSaturationEffect) {
    float4 c = straight(source.sample(edgeSampler, in.uv));
    float3 hsl = rgbToHSL(saturate(c.rgb));
    if (p[3].x > 0.5) {
        hsl.x = p[4].x / 360;
        hsl.y = p[5].x / 100;
    } else {
        hsl.x += p[0].x / 360;
        float s = p[1].x / 100;
        hsl.y = saturate(s > 0 ? hsl.y / max(1 - s, 0.01) : hsl.y * (1 + s));
    }
    float l = p[2].x / 100;
    c.rgb = hslToRGB(hsl);
    c.rgb = l > 0 ? mix(c.rgb, float3(1), l) : c.rgb * (1 + l);
    return premultiplied(c);
}
