#include "EffectCommon.h"

EFFECT(findEdgesEffect) {
    float2 px = max(info.scale, 1.0) / float2(source.get_width(), source.get_height());
    float3 s[9];
    for (int y = 0; y < 3; y++) {
        for (int x = 0; x < 3; x++) s[y * 3 + x] = source.sample(edgeSampler, in.uv + float2(x - 1, y - 1) * px).rgb;
    }
    float3 gx = s[2] + 2 * s[5] + s[8] - s[0] - 2 * s[3] - s[6];
    float3 gy = s[6] + 2 * s[7] + s[8] - s[0] - 2 * s[1] - s[2];
    float3 edge = saturate(sqrt(gx * gx + gy * gy));
    float4 original = source.sample(edgeSampler, in.uv);
    float3 result = p[0].x > 0.5 ? edge : 1 - edge;
    return mix(float4(result * original.a, original.a), original, p[1].x / 100);
}
