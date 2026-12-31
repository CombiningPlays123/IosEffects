#include "EffectCommon.h"

EFFECT(copyEffect) {
    return source.sample(edgeSampler, in.uv);
}

/// One direction of a Gaussian blur. p[0]: direction x, y, standard deviation in pixels.
EFFECT(blurEffect) {
    float2 step = p[0].xy / float2(source.get_width(), source.get_height());
    float sigma = p[0].z;
    int radius = min(int(ceil(sigma * 3)), 32);
    float4 sum = source.sample(edgeSampler, in.uv);
    float total = 1;
    // Sampling between two pixels reads both at once.
    for (int i = 1; i <= radius; i += 2) {
        float a = exp(-float(i * i) / (2 * sigma * sigma));
        float b = exp(-float((i + 1) * (i + 1)) / (2 * sigma * sigma));
        float weight = a + b;
        float offset = float(i) + b / weight;
        sum += weight * (source.sample(edgeSampler, in.uv + step * offset)
                         + source.sample(edgeSampler, in.uv - step * offset));
        total += 2 * weight;
    }
    return sum / total;
}

/// Applies an adjustment layer: `source` below, `second` with effects, `mask` where the layer covers.
fragment float4 adjustmentFragment(EffectVertex in [[stage_in]],
                                   texture2d<float> backdrop [[texture(0)]],
                                   texture2d<float> adjusted [[texture(1)]],
                                   texture2d<float> mask [[texture(2)]]) {
    uint2 pixel = uint2(in.position.xy);
    return mix(backdrop.read(pixel), adjusted.read(pixel), mask.read(pixel).a);
}
