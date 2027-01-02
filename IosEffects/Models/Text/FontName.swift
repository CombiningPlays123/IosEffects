import CoreText
import UIKit

/// Fonts are saved by name: a PostScript name, or `system.<weight>` and `system.<design>.<weight>` for Apple's own.
enum FontName {
    static let standard = "system.bold"

    static let designs: [(id: String, title: String)] = [
        ("", "System"), ("rounded", "System Rounded"), ("serif", "System Serif"), ("mono", "System Mono")
    ]
    static let weights: [(id: String, title: String, weight: UIFont.Weight)] = [
        ("thin", "Thin", .thin), ("light", "Light", .light), ("regular", "Regular", .regular),
        ("medium", "Medium", .medium), ("semibold", "Semibold", .semibold), ("bold", "Bold", .bold),
        ("heavy", "Heavy", .heavy), ("black", "Black", .black)
    ]

    static func system(design: String, weight: String) -> String {
        (["system", design, weight].filter { !$0.isEmpty }).joined(separator: ".")
    }

    /// The font, or the standard one when it isn't on this device.
    static func font(_ name: String, size: Double) -> CTFont {
        let parts = name.split(separator: ".").map(String.init)
        if parts.first != "system", let font = UIFont(name: name, size: size) { return font as CTFont }
        let weight = weights.first { $0.id == parts.last }?.weight ?? .bold
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        let design: UIFontDescriptor.SystemDesign = switch parts.count == 3 ? parts[1] : "" {
        case "rounded": .rounded
        case "serif": .serif
        case "mono": .monospaced
        default: .default
        }
        guard design != .default, let descriptor = base.fontDescriptor.withDesign(design) else { return base as CTFont }
        return UIFont(descriptor: descriptor, size: size) as CTFont
    }

    static func title(_ name: String) -> String {
        let parts = name.split(separator: ".").map(String.init)
        guard parts.first == "system" else {
            return UIFont(name: name, size: 12).map { CTFontCopyFullName($0 as CTFont) as String } ?? "\(name) (missing)"
        }
        let design = designs.first { $0.id == (parts.count == 3 ? parts[1] : "") }?.title ?? "System"
        return "\(design) \(weights.first { $0.id == parts.last }?.title ?? "Bold")"
    }
}
