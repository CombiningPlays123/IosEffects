import SwiftUI

struct TransportBar: View {
    static let height = 48.0

    @Bindable var model: EditorModel
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 0) {
            Text(Timecode.string(at: model.time, frameRate: model.settings.frameRate))
                .font(.footnote.weight(.medium).monospacedDigit())
                .foregroundStyle(theme.accent.color)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 12)

            button("Go to start", "backward.end.fill") {
                model.stop()
                model.seek(to: 0)
            }
            button("Previous frame", "backward.frame.fill") { model.step(by: -1) }
            button(model.isPlaying ? "Pause" : "Play", model.isPlaying ? "pause.fill" : "play.fill",
                   size: 22, action: model.togglePlayback)
            button("Next frame", "forward.frame.fill") { model.step(by: 1) }
            button("Go to end", "forward.end.fill") {
                model.stop()
                model.seek(to: model.settings.duration)
            }

            HStack(spacing: 0) {
                button("Loop", "repeat", isOn: model.isLooping) { model.isLooping.toggle() }
                if let progress = model.previewProgress {
                    Button(action: model.stop) {
                        ProgressView(value: progress).progressViewStyle(.circular)
                            .frame(width: 38, height: 44)
                    }
                    .accessibilityLabel("Cancel RAM preview")
                } else {
                    button("RAM preview", "bolt.fill", action: model.startPreview)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 4)
        }
        .frame(height: Self.height)
        .background(theme.panel.color)
    }

    private func button(_ title: String, _ symbol: String, size: Double = 15, isOn: Bool = false,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size))
                .foregroundStyle(isOn ? theme.accent.color : theme.text.color)
                .frame(width: 38, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}
