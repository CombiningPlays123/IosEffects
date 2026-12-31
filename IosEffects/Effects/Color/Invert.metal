#include "EffectCommon.h"

EFFECT(invertEffect) {
    float4 original = source.sample(edgeSampler, in.uv);
    float4 c = straight(original);
    float3 hsl = rgbToHSL(saturate(c.rgb));
    switch (int(p[0].x)) {
        case 0: c.rgb = 1 - c.rgb; break;
        case 1: c.r = 1 - c.r; break;
        case 2: c.g = 1 - c.g; break;
        case 3: c.b = 1 - c.b; break;
        case 4: c.rgb = hslToRGB(float3(hsl.x + 0.5, hsl.yz)); break;
        case 5: c.rgb = hslToRGB(float3(hsl.xy, 1 - hsl.z)); break;
        default: c.a = 1 - c.a; break;
    }
    return mix(premultiplied(c), original, p[1].x / 100);
}
