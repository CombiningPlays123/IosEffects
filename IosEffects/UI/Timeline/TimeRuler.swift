import SwiftUI

struct TimeRuler: View {
    static let height = 30.0

    var model: EditorModel
    var scale: TimelineScale

    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { context, size in
            let interval = scale.tickInterval()
            let first = max(Int(scale.time(at: 0) / interval), 0)
            let last = min(Int(scale.time(at: size.width) / interval), Int(scale.duration / interval + 0.001))
            guard first <= last else { return }
            for index in first...last {
                let time = Double(index) * interval
                let x = scale.x(at: time)
                context.fill(Path(CGRect(x: x, y: size.height - 8, width: 1, height: 8)),
                             with: .color(theme.secondaryText.color))
                context.draw(Text(label(for: time)).font(.system(size: 9).monospacedDigit())
                    .foregroundStyle(theme.secondaryText.color), at: CGPoint(x: x, y: 11))
                for part in 1..<5 {
                    let minor = scale.x(at: time + interval * Double(part) / 5)
                    context.fill(Path(CGRect(x: minor, y: size.height - 4, width: 1, height: 4)),
                                 with: .color(theme.border.color))
                }
            }
        }
        .background(theme.panel.color)
        .overlay {
            TouchSurface(onTap: { scrub(to: $0.x) }, onPan: { scrub(to: $0.location.x) })
        }
        .accessibilityElement()
        .accessibilityLabel("Playhead")
        .accessibilityValue(Timecode.string(at: model.time, frameRate: model.settings.frameRate))
        .accessibilityAdjustableAction { model.step(by: $0 == .increment ? 1 : -1) }
    }

    private func scrub(to x: Double) {
        model.stop()
        model.seek(to: scale.time(at: x))
    }

    private func label(for time: Double) -> String {
        let code = Timecode.string(at: time, frameRate: scale.frameRate)
        // Drop the hours, and the frames when ticks are whole seconds apart.
        let parts = code.split(separator: ":")
        return scale.tickInterval() >= 1 ? parts[1...2].joined(separator: ":") : parts[2...3].joined(separator: ":")
    }
}
