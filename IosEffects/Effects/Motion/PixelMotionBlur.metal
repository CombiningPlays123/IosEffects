#include "EffectCommon.h"

/// Averages the area each small pixel covers.
EFFECT(shrinkEffect) {
    float2 px = p[0].x / float2(source.get_width(), source.get_height()) / 4;
    float4 sum = 0;
    for (int y = 0; y < 4; y++) {
        for (int x = 0; x < 4; x++) sum += source.sample(edgeSampler, in.uv + (float2(x, y) - 1.5) * px);
    }
    return sum / 16;
}

/// Improves a guess of where each block went. The flow is a fraction of the picture's size.
EFFECT(flowEffect) {
    float2 px = 1 / float2(source.get_width(), source.get_height());
    float2 guess = third.sample(edgeSampler, in.uv).xy;
    float2 best = guess;
    float lowest = INFINITY;
    for (int y = -2; y <= 2; y++) {
        for (int x = -2; x <= 2; x++) {
            float2 flow = guess + float2(x, y) * px;
            // A slight preference for staying put settles flat areas.
            float cost = 0.02 * length(float2(x, y)) + 0.01 * length(flow / px);
            for (int j = -1; j <= 1; j++) {
                for (int i = -1; i <= 1; i++) {
                    float2 at = in.uv + float2(i, j) * px;
                    float4 difference = abs(source.sample(edgeSampler, at) - second.sample(edgeSampler, at + flow));
                    cost += dot(difference, float4(1));
                }
            }
            if (cost < lowest) {
                lowest = cost;
                best = flow;
            }
        }
    }
    return float4(best, 0, 1);
}

EFFECT(flowBlurEffect) {
    float2 flow = second.sample(edgeSampler, in.uv).xy * p[0].x;
    int count = max(int(p[1].x), 1);
    float4 sum = 0;
    for (int i = 0; i < count; i++) {
        sum += source.sample(edgeSampler, in.uv + flow * ((float(i) + 0.5) / float(count) - 0.5));
    }
    return sum / float(count);
}
