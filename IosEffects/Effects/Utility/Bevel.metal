#include "EffectCommon.h"

EFFECT(bevelEffect) {
    float4 c = source.sample(edgeSampler, in.uv);
    float2 px = 1.5 / float2(source.get_width(), source.get_height());
    float away = second.sample(edgeSampler, in.uv).x;
    float2 outward = float2(second.sample(edgeSampler, in.uv + float2(px.x, 0)).x - second.sample(edgeSampler, in.uv - float2(px.x, 0)).x,
                            second.sample(edgeSampler, in.uv + float2(0, px.y)).x - second.sample(edgeSampler, in.uv - float2(0, px.y)).x);
    float steepness = length(outward);
    if (steepness < 1e-5 || c.a <= 0) return c;
    float depth = saturate(-away / p[0].x);
    float slope = p[4].x > 0.5 ? sqrt(1 - depth * depth) * step(depth, 0.999) : saturate((1 - depth) * p[0].x * info.scale);
    float lit = dot(outward / steepness, directionFrom(p[1].x)) * slope * p[3].x / 100;
    float3 color = lit > 0 ? c.rgb + p[2].rgb * lit * c.a : c.rgb * (1 + max(lit, -1.0));
    return float4(color, c.a);
}
