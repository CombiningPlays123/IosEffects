#include "EffectCommon.h"

EFFECT(lumaKeyEffect) {
    float4 c = source.sample(edgeSampler, in.uv);
    float light = brightness(straight(c).rgb), threshold = p[1].x / 100;
    float soft = max(p[3].x / 100, 0.002);
    float past;
    switch (int(p[0].x)) {
        case 0: past = light - threshold; break;
        case 1: past = threshold - light; break;
        case 2: past = abs(light - threshold) - p[2].x / 100; break;
        default: past = p[2].x / 100 - abs(light - threshold); break;
    }
    return c * smoothstep(-soft / 2, soft / 2, past);
}
