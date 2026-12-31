#include "EffectCommon.h"

#include "EffectBlend.h"

EFFECT(gradientRampEffect) {
    float2 along = p[2].xy - p[0].xy, offset = pointAt(in.uv, info) - p[0].xy;
    float t = p[4].x < 0.5 ? dot(offset, along) / max(dot(along, along), 1e-3) : length(offset) / max(length(along), 1e-3);
    t += (hash(float3(floor(in.position.xy), 1)) - 0.5) * p[5].x / 100;
    return generated(source.sample(edgeSampler, in.uv), mix(p[1].rgb, p[3].rgb, saturate(t)), p[6].x / 100, p[7].x);
}
