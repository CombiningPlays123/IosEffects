#include "EffectCommon.h"

EFFECT(echoEffect) {
    float4 now = source.sample(edgeSampler, in.uv), echo = second.sample(edgeSampler, in.uv) * p[0].x;
    switch (int(p[1].x)) {
        case 0: return over(now, echo);
        case 1: return over(echo, now);
        case 2: return float4(now.rgb + echo.rgb, saturate(now.a + echo.a));
        case 3: return now + echo - now * echo;
        case 4: return max(now, echo);
        default: return mix(now, second.sample(edgeSampler, in.uv), p[0].x / 2);
    }
}
