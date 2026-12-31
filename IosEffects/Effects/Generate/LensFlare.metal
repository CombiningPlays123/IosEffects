#include "EffectCommon.h"

EFFECT(lensFlareEffect) {
    float size = min(info.layer.x, info.layer.y) * p[2].x / 100;
    float2 offset = (pointAt(in.uv, info) - p[0].xy) / size;
    float r = length(offset), angle = atan2(offset.y, offset.x);
    int type = int(p[3].x);
    float3 tint = p[4].rgb;

    float3 light = 0.02 / (r * r + 0.012) * mix(tint, float3(1), exp(-r * 14));
    light += tint * 0.35 * exp(-r * 4);
    // Uneven spikes.
    float spikes = pow(abs(cos(angle * 4 + 0.4)), 60.0) + 0.6 * pow(abs(cos(angle * 7 + 1.3)), 90.0);
    if (type != 2) light += tint * spikes * 0.3 * exp(-r * 5);
    if (type != 1) light += float3(1, 0.5, 0.3) * 0.18 * exp(-pow((r - 0.42) * 40, 2.0));
    if (type == 2) light += float3(0.35, 0.6, 1) * exp(-abs(offset.y) * 90) * exp(-abs(offset.x) * 1.2);

    // Ghosts line up through the middle of the picture.
    float2 toMiddle = (info.layer / 2 - p[0].xy) / size;
    const float places[6] = {0.45, 0.8, 1.25, 1.6, 2.0, 2.5};
    const float sizes[6] = {0.05, 0.03, 0.09, 0.05, 0.14, 0.07};
    for (int i = 0; i < (type == 1 ? 6 : 4); i++) {
        float d = distance(offset, toMiddle * places[i]) / sizes[i];
        float3 color = hslToRGB(float3(fract(0.08 + float(i) * 0.23), 0.7, 0.6));
        light += color * 0.12 * smoothstep(1.0, 0.85, d) * (0.4 + 0.6 * d);
    }
    light *= p[1].x / 100;
    float4 base = source.sample(edgeSampler, in.uv);
    float level = saturate(max3(light.r, light.g, light.b));
    return float4(base.rgb + light * (1 - 0.5 * base.rgb), saturate(base.a + level * (1 - base.a)));
}
