#include "EffectCommon.h"

EFFECT(simpleChokerEffect) {
    uint2 pixel = uint2(in.position.xy);
    float4 c = source.read(pixel), field = second.read(pixel);
    float alpha = p[0].x == 0 ? c.a : saturate(0.5 - (field.x + p[0].x) * info.scale);
    if (p[1].x > 0.5) return float4(float3(alpha), 1);
    // Growing outward repeats the color of the closest covered pixel.
    if (c.a < 0.5) {
        int2 last = int2(source.get_width(), source.get_height()) - 1;
        c = source.read(uint2(clamp(int2(pixel) + int2(round(field.yz)), int2(0), last)));
    }
    return float4(straight(c).rgb * alpha, alpha);
}
