#include "EffectCommon.h"

#include "EffectBlend.h"

EFFECT(gridEffect) {
    float2 cell = float2(p[1].x, p[2].x), offset = pointAt(in.uv, info) - p[0].xy;
    float2 away = (0.5 - abs(fract(offset / cell) - 0.5)) * cell;
    float soft = max(p[4].x, 1 / info.scale);
    float cover = p[3].x > 0 ? saturate((p[3].x / 2 - min(away.x, away.y)) / soft + 0.5) : 0;
    if (p[5].x > 0.5) cover = 1 - cover;
    float4 base = source.sample(edgeSampler, in.uv);
    if (p[9].x > 0.5) return generated(base, p[6].rgb, p[7].x / 100, p[8].x) * cover;
    return generated(base, p[6].rgb, p[7].x / 100 * cover, p[8].x);
}
