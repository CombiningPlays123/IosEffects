#include "EffectCommon.h"

EFFECT(strokeEffect) {
    float4 base = source.sample(edgeSampler, in.uv);
    float away = second.read(uint2(in.position.xy)).x;
    float size = p[1].x, position = p[4].x;
    // Outside strokes start slightly within the shape and go behind it, so no gap shows at soft edges.
    float inner = position == 0 ? -1 / info.scale : position == 1 ? -size / 2 : -size;
    float outer = position == 0 ? size : position == 1 ? size / 2 : 0;
    float edge = 1 / info.scale + p[2].x / 100 * size;
    float outside = saturate((outer - away) / edge + 0.5), inside = saturate((away - inner) / edge + 0.5);
    float cover = (position == 0 ? outside : outside * inside) * p[3].x / 100;
    if (position == 2) cover *= base.a;
    float4 stroke = float4(p[0].rgb, 1) * cover;
    if (p[5].x > 0.5) return position == 0 ? stroke * (1 - base.a) : stroke;
    return position == 0 ? over(base, stroke) : over(stroke, base);
}
