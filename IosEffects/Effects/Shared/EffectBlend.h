#ifndef EffectBlend_h
#define EffectBlend_h

#include "EffectCommon.h"

/// Puts a generated color on the original picture, keeping its shape. Modes match `EffectParameter.blendModes`.
inline float4 generated(float4 original, float3 color, float opacity, float mode) {
    float4 c = straight(original);
    float3 b = c.rgb, result = color;
    switch (int(mode)) {
        case 1: result = b + color; break;
        case 2: result = b * color; break;
        case 3: result = 1 - (1 - b) * (1 - color); break;
        case 4: result = select(1 - 2 * (1 - b) * (1 - color), 2 * b * color, b < 0.5); break;
        case 5: result = abs(b - color); break;
        default: break;
    }
    c.rgb = mix(b, result, opacity);
    return premultiplied(c);
}

/// How much still shows during a wipe. `t` runs from 0, which disappears first, to 1.
inline float remaining(float t, float completion, float feather) {
    if (completion <= 0) return 1;
    if (completion >= 1) return 0;
    feather = max(feather, 1e-5);
    return saturate((t - mix(-feather, 1.0, completion)) / feather);
}

#endif
