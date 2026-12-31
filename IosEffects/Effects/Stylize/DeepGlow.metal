#include "EffectCommon.h"

EFFECT(scaleLightEffect) { return source.sample(edgeSampler, in.uv) * p[0].x; }

EFFECT(addLightEffect) {
    return source.sample(edgeSampler, in.uv) + second.sample(edgeSampler, in.uv) * p[0].x;
}
