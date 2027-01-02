#include <metal_stdlib>
using namespace metal;

struct GlyphUniforms {
    float4x4 matrix;   // layer pixels to clip space
    float4 color;      // premultiplied tint
    float2 origin;     // layer position of the picture's top left corner
    float2 size;       // layer pixels
    float2 padding;    // extra border, in layer pixels, for the blur to spread into
    float2 blur;       // blur radius as a fraction of the picture
};

struct GlyphVertex {
    float4 position [[position]];
    float2 uv;
};

vertex GlyphVertex glyphVertex(uint id [[vertex_id]], constant GlyphUniforms &u [[buffer(0)]]) {
    float2 corner = float2(id & 1, id >> 1);
    float2 point = corner * (u.size + 2 * u.padding) - u.padding;
    GlyphVertex out;
    out.position = u.matrix * float4(point + u.origin, 0, 1);
    out.uv = point / u.size;
    return out;
}

fragment float4 glyphFragment(GlyphVertex in [[stage_in]],
                              constant GlyphUniforms &u [[buffer(0)]],
                              texture2d<float> glyph [[texture(0)]]) {
    constexpr sampler clear(filter::linear, mip_filter::linear, address::clamp_to_zero);
    if (u.blur.x <= 0) { return glyph.sample(clear, in.uv) * u.color; }

    // A coarse Gaussian that reads smaller mipmaps as its steps grow, so wide blurs stay smooth and cheap.
    float2 step = u.blur / 4;
    float2 texels = step * float2(glyph.get_width(), glyph.get_height());
    float lod = max(log2(max(max(texels.x, texels.y), 0.01)) + 1.0, 0.0);
    float4 sum = 0;
    float total = 0;
    for (int y = -4; y <= 4; y++) {
        for (int x = -4; x <= 4; x++) {
            float2 offset = float2(x, y);
            float weight = exp(-2.0 * dot(offset, offset) / 16.0);
            sum += glyph.sample(clear, in.uv + offset * step, level(lod)) * weight;
            total += weight;
        }
    }
    return sum / total * u.color;
}
