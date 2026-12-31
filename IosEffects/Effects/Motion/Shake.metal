#include "EffectCommon.h"

EFFECT(shakeEffect) {
    float2 point = pointAt(in.uv, info), center = info.layer / 2;
    bool mirrors = p[2].x > 0.5;
    if (mirrors && (any(point < 0) || any(point > info.layer))) return 0;
    int count = int(p[2].z);
    float4 sum = 0;
    for (int i = 0; i < count; i++) {
        float4 pose = mix(p[0], p[1], (float(i) + 0.5) / float(count));
        float2 from = center + rotated(point - center - pose.xy, -pose.z) / (pose.w * p[2].y);
        if (mirrors) {
            float2 t = fract(from / info.layer / 2) * 2;
            from = (1 - abs(1 - t)) * info.layer;
            // Stay half a pixel inside, or the edge would mix with the empty border.
            from = clamp(from, 0.5 / info.scale, info.layer - 0.5 / info.scale);
        }
        sum += sampleAt(source, from, info);
    }
    return sum / float(count);
}
