#include "EffectCommon.h"

/// Color without its brightness.
static float2 chroma(float3 c) {
    float y = brightness(c);
    return float2((c.b - y) * 0.564, (c.r - y) * 0.713);
}

EFFECT(chromaKeyEffect) {
    float4 c = straight(source.sample(edgeSampler, in.uv));
    float3 screen = p[0].rgb;
    // Shadows on the screen are the same hue with less color, so also compare direction.
    float2 key = chroma(screen), color = chroma(c.rgb);
    float strength = max(length(key), 1e-3);
    float along = dot(color, key) / strength, across = abs(color.x * key.y - color.y * key.x) / strength;
    float likeness = saturate((along - across * 1.2) / strength);
    float gain = p[1].x / 100, soft = max(p[2].x / 100, 0.01);
    float matte = 1 - smoothstep(1 - gain - soft, 1 - gain + soft * 0.2, likeness);
    matte = saturate((matte - p[3].x / 100) / max((p[4].x - p[3].x) / 100, 0.001));
    int view = int(p[6].x);
    if (view == 2) return source.sample(edgeSampler, in.uv);
    if (view == 1) return float4(float3(matte) * c.a, c.a);

    // Spill makes the screen's main channel higher than the other two. Bring it back down.
    int strongest = screen.g >= screen.r && screen.g >= screen.b ? 1 : screen.b >= screen.r ? 2 : 0;
    float others = max(c[(strongest + 1) % 3], c[(strongest + 2) % 3]);
    c[strongest] = mix(c[strongest], min(c[strongest], others), p[5].x / 100);
    c.a *= matte;
    return premultiplied(c);
}
