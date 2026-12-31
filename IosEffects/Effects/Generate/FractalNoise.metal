#include "EffectCommon.h"

#include "EffectBlend.h"

EFFECT(fractalNoiseEffect) {
    float2 offset = rotated(pointAt(in.uv, info) - p[7].xy, -p[4].x * M_PI_F / 180);
    float3 place = float3(offset / (float2(p[5].x, p[6].x) * 1.2), p[10].x / 180);
    int type = int(p[0].x);
    float n = 0, total = 0, strength = 1;
    for (int octave = 0; octave < 10 && float(octave) < p[8].x; octave++) {
        float weight = strength * saturate(p[8].x - float(octave));
        float value = type == 3 ? hash(float3(floor(place.xy), floor(place.z * 4))) : valueNoise(place);
        if (type == 1) value = abs(value * 2 - 1);
        if (type == 2) value = 1 - abs(value * 2 - 1);
        n += weight * value;
        total += weight;
        strength *= p[9].x / 100;
        place = float3((type == 3 ? place.xy : rotated(place.xy, 0.5)) * 2 + 17.3, place.z + 5.1);
    }
    n = saturate((n / total - 0.5) * p[2].x / 100 + 0.5 + p[3].x / 100);
    if (p[1].x > 0.5) n = 1 - n;
    return generated(source.sample(edgeSampler, in.uv), float3(n), p[11].x / 100, p[12].x);
}
