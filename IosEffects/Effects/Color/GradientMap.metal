#include "EffectCommon.h"

EFFECT(gradientMapEffect) {
    float4 c = straight(source.sample(edgeSampler, in.uv));
    float3 hsl = rgbToHSL(saturate(c.rgb));
    float inputs[7] = {brightness(c.rgb), c.r, c.g, c.b, hsl.x, hsl.y, c.a};
    float t = saturate(inputs[clamp(int(p[0].x), 0, 6)]) * p[5].x + p[6].x / 360;
    // Without wrapping, plain settings must still reach the last color at full brightness.
    bool wraps = p[7].x > 0.5;
    t = t == 1 ? 1 : fract(t);
    float position = t * (wraps ? 4 : 3);
    int index = min(int(position), wraps ? 3 : 2);
    float3 from = p[1 + index].rgb;
    float3 to = p[1 + (index + 1) % 4].rgb;
    c.rgb = mix(mix(from, to, position - float(index)), c.rgb, p[8].x / 100);
    return premultiplied(c);
}
