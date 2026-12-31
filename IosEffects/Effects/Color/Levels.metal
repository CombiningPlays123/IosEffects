#include "EffectCommon.h"

EFFECT(levelsEffect) {
    float4 c = straight(source.sample(edgeSampler, in.uv));
    float low = p[1].x / 255, high = p[2].x / 255;
    float4 moved = pow(saturate((c - low) / max(high - low, 1e-4)), 1 / max(p[3].x, 0.01));
    moved = mix(float4(p[4].x), float4(p[5].x), moved) / 255;
    int channel = int(p[0].x);
    if (channel == 0) c.rgb = moved.rgb;
    else c[channel - 1] = moved[channel - 1];
    return premultiplied(c);
}
