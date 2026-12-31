#include "EffectCommon.h"

/// Keeps only what's brighter than p[0], fading in above it.
EFFECT(brightPassEffect) {
    float4 c = source.sample(edgeSampler, in.uv);
    float level = max3(c.r, c.g, c.b);
    return c * smoothstep(p[0].x - 0.05, p[0].x + 0.15, level);
}

EFFECT(glowEffect) {
    float4 base = source.sample(edgeSampler, in.uv);
    float4 light = second.sample(edgeSampler, in.uv);
    if (p[0].y > 0.5) light.rgb = p[1].rgb * max3(light.r, light.g, light.b);
    light *= p[0].x;
    // Light adds up; alpha fills in so the glow shows on transparent layers.
    float alpha = saturate(base.a + max3(light.r, light.g, light.b) * (1 - base.a));
    return float4(base.rgb + light.rgb, alpha);
}
