import Foundation

enum BlendMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case normal, dissolve
    case darken, multiply, colorBurn, linearBurn, darkerColor
    case add, lighten, screen, colorDodge, linearDodge, lighterColor
    case overlay, softLight, hardLight, linearLight, vividLight, pinLight, hardMix
    case difference, exclusion, subtract, divide
    case hue, saturation, color, luminosity
    case stencilAlpha, stencilLuma, silhouetteAlpha, silhouetteLuma, alphaAdd

    var id: Self { self }

    /// Matches the `switch` in `Shaders.metal`.
    var shaderIndex: UInt32 { UInt32(Self.allCases.firstIndex(of: self) ?? 0) }

    /// "colorBurn" becomes "Color Burn".
    var title: String {
        rawValue.reduce(into: "") { result, character in
            if character.isUppercase { result.append(" ") }
            result.append(character)
        }.capitalized
    }
}
