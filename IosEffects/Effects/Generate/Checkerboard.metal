#include "EffectCommon.h"

#include "EffectBlend.h"

EFFECT(checkerboardEffect) {
    float2 cell = float2(p[1].x, p[2].x), offset = pointAt(in.uv, info) - p[0].xy;
    // Signed distance to the nearest line on each axis; the product's sign alternates like a checkerboard.
    float2 wave = (abs(fract(offset / cell / 2) - 0.5) - 0.25) * 2 * cell;
    float2 soft = clamp(wave / max(p[3].x, 1 / info.scale), -0.5, 0.5) * 2;
    float cover = 0.5 + 0.5 * soft.x * soft.y;
    float4 base = source.sample(edgeSampler, in.uv);
    if (p[7].x > 0.5) return generated(base, p[4].rgb, p[5].x / 100, p[6].x) * cover;
    return generated(base, p[4].rgb, p[5].x / 100 * cover, p[6].x);
}
