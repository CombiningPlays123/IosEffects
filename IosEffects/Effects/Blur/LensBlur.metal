#include "EffectCommon.h"

EFFECT(lensBlurEffect) {
    const float sides[6] = {0, 3, 4, 5, 6, 8};
    float count = sides[clamp(int(p[1].x), 0, 5)];
    float2 center = pointAt(in.uv, info);
    float4 sum = 0;
    float total = 0;
    for (int i = 0; i < 128; i++) {
        // A sunflower spiral covers a disc evenly.
        float angle = float(i) * 2.39996323;
        float radius = sqrt((float(i) + 0.5) / 128);
        if (count > 0) {
            float wedge = 2 * M_PI_F / count;
            float local = fract(angle / wedge) * wedge - wedge / 2;
            radius *= cos(wedge / 2) / cos(local);
        }
        float2 offset = float2(cos(angle), sin(angle)) * radius * p[0].x;
        float4 color = sampleAt(source, center + rotated(offset, p[2].x * M_PI_F / 180), info);
        float threshold = p[4].x / 100;
        float highlight = saturate((brightness(color.rgb) - threshold) / max(1 - threshold, 0.01));
        float weight = 1 + highlight * p[3].x / 100 * 20;
        sum += color * weight;
        total += weight;
    }
    return sum / total;
}
