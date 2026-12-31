import SwiftUI

/// Every color and metric the interface uses. Views read it with `@Environment(\.theme)`.
struct Theme: Codable, Equatable, Sendable {
    var name: String
    var isDark: Bool
    var background: RGBA
    var panel: RGBA
    var raisedPanel: RGBA
    var border: RGBA
    var accent: RGBA
    var onAccent: RGBA
    var text: RGBA
    var secondaryText: RGBA
    var danger: RGBA
    var cornerRadius: Double

    static let darkPro = Theme(
        name: "Dark Pro",
        isDark: true,
        background: RGBA(hex: 0x121316),
        panel: RGBA(hex: 0x1C1E22),
        raisedPanel: RGBA(hex: 0x272A30),
        border: RGBA(hex: 0x363A42),
        accent: RGBA(hex: 0x5AA2F5),
        onAccent: RGBA(hex: 0x0B1420),
        text: RGBA(hex: 0xECEEF2),
        secondaryText: RGBA(hex: 0x9BA1AD),
        danger: RGBA(hex: 0xF0616D),
        cornerRadius: 10)
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme.darkPro
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

extension RGBA {
    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }

    init(_ color: Color) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        let unit: ClosedRange<Double> = 0...1
        self.init(r: Double(r).clamped(to: unit), g: Double(g).clamped(to: unit),
                  b: Double(b).clamped(to: unit), a: Double(a).clamped(to: unit))
    }
}
