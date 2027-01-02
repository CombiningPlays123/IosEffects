import Foundation

enum EffectLibrary {
    /// Every effect, in menu order. Never change an `id`: saved projects refer to it.
    static let all: [EffectDefinition] = [
        .gaussianBlur, .directionalBlur, .radialBlur, .lensBlur, .sharpen,
        .glow, .deepGlow, .rgbSplit, .findEdges, .mosaic, .posterize, .emboss, .scatter,
        .curves, .levels, .hueSaturation, .exposure, .brightnessContrast, .vibrance, .tint, .tritone, .gradientMap,
        .changeToColor, .fill, .invert,
        .transform, .turbulentDisplace, .waveWarp, .twirl, .bulge, .mirror, .polarCoordinates, .displacementMap,
        .opticsCompensation,
        .gradientRamp, .fourColorGradient, .fractalNoise, .lensFlare, .lightRays, .stroke, .checkerboard, .grid,
        .shake, .echo, .posterizeTime, .pixelMotionBlur,
        .personMatte, .chromaKey, .lumaKey, .simpleChoker, .matteChoker,
        .linearWipe, .radialWipe, .venetianBlinds, .blockDissolve, .gradientWipe,
        .dropShadow, .bevel, .setMatte, .forceMotionBlur
    ]

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static func definition(_ id: String) -> EffectDefinition? { byID[id] }

    static func search(_ text: String) -> [EffectDefinition] {
        let words = text.split(separator: " ")
        return all.filter { effect in
            words.allSatisfy {
                effect.title.localizedCaseInsensitiveContains($0)
                    || effect.category.title.localizedCaseInsensitiveContains($0)
            }
        }
    }
}
