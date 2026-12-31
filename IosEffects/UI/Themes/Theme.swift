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
    var keyframe: RGBA
    var timeline: RGBA
    var playhead: RGBA
    /// Two tones of the transparency grid.
    var checkerLight: RGBA
    var checkerDark: RGBA
    var cornerRadius: Double

    func color(for label: LayerLabel) -> Color {
        let hex: UInt32 = switch label {
        case .red: 0xC75555
        case .orange: 0xD0844A
        case .yellow: 0xC9AE4B
        case .green: 0x64A866
        case .teal: 0x4BA59D
        case .blue: 0x5585C9
        case .purple: 0x8468C4
        case .pink: 0xC4659B
        case .gray: 0x858A94
        }
        return RGBA(hex: hex).color
    }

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
        keyframe: RGBA(hex: 0xF2C14E),
        timeline: RGBA(hex: 0x17191D),
        playhead: RGBA(hex: 0x5AA2F5),
        checkerLight: RGBA(hex: 0x4A4D54),
        checkerDark: RGBA(hex: 0x3A3D43),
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
