#include "EffectCommon.h"

/// Adds one mask to those before it. p[0]: mode, p[1]: opacity, p[2]: inverted, p[3]: starting value, or -1 to
/// continue from `source`. Coverage is in the red channel.
EFFECT(maskCombineEffect) {
    float a = p[3].x >= 0 ? p[3].x : source.sample(edgeSampler, in.uv).r;
    float m = second.sample(edgeSampler, in.uv).r;
    m = (p[2].x > 0.5 ? 1 - m : m) * p[1].x;
    switch (int(p[0].x)) {
        case 1: a = a + m - a * m; break;
        case 2: a = a * (1 - m); break;
        case 3: a = a * m; break;
        case 4: a = max(a, m); break;
        case 5: a = min(a, m); break;
        case 6: a = abs(a - m); break;
        default: break;
    }
    return float4(a, 0, 0, 1);
}

EFFECT(maskApplyEffect) {
    return source.sample(edgeSampler, in.uv) * second.sample(edgeSampler, in.uv).r;
}

/// Shows `source` where the matte in `second` is opaque or bright. p[0]: kind.
EFFECT(matteEffect) {
    uint2 pixel = uint2(in.position.xy);
    float4 matte = second.read(pixel);
    int kind = int(p[0].x);
    float amount = saturate(kind < 2 ? matte.a : brightness(matte.rgb));
    return source.read(pixel) * (kind % 2 == 1 ? 1 - amount : amount);
}
