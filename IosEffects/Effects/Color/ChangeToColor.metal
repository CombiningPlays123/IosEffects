#include "EffectCommon.h"

EFFECT(changeToColorEffect) {
    float4 c = straight(source.sample(edgeSampler, in.uv));
    float3 color = rgbToHSL(saturate(c.rgb)), from = rgbToHSL(p[0].rgb), to = rgbToHSL(p[1].rgb);
    float hueDistance = abs(fract(color.x - from.x + 0.5) - 0.5) * 2;
    float3 distances = float3(hueDistance, abs(color.z - from.z), abs(color.y - from.y));
    float3 tolerance = float3(p[2].x, p[3].x, p[4].x) / 100;
    float softness = max(p[5].x / 100, 0.001);
    float3 near = 1 - smoothstep(tolerance, tolerance * (1 + softness) + softness * 0.2, distances);
    float match = near.x * near.y * near.z;
    if (p[6].x > 0.5) return float4(float3(match) * c.a, c.a);
    // Keep each pixel's own shading by moving it the same way as the chosen color.
    float3 changed = hslToRGB(float3(color.x + to.x - from.x, saturate(color.y + to.y - from.y),
                                     saturate(color.z + to.z - from.z)));
    c.rgb = mix(c.rgb, changed, match);
    return premultiplied(c);
}
