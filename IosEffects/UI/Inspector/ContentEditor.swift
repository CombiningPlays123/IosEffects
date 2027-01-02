import SwiftUI

/// Settings that belong to one kind of layer: its text, color or size.
struct ContentEditor: View {
    var model: EditorModel
    var layer: Layer

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch layer.content {
            case .solid(let color, let width, let height):
                colorRow(color) { .solid(color: $0, width: width, height: height) }
            case .shape(let shape):
                colorRow(shape.fill) { fill in with(shape) { $0.fill = fill } }
                numberRow("Width", shape.width) { width in with(shape) { $0.width = width } }
                numberRow("Height", shape.height) { height in with(shape) { $0.height = height } }
            case .text(let text):
                TextStyleEditor(model: model, layer: layer, text: text)
            case .precomp(let id):
                Button("Open Composition") { model.openComposition(id) }
            case .footage(let footage):
                Text(footage.kind == .video
                     ? "\(footage.width) × \(footage.height), \(footage.frameRate.formatted(.number.precision(.fractionLength(0...2)))) fps, \(footage.duration.formatted(.number.precision(.fractionLength(1)))) s"
                     : "\(footage.width) × \(footage.height)")
                    .foregroundStyle(theme.secondaryText.color)
            case .null, .adjustment, .camera:
                EmptyView()
            }
        }
        .font(.callout)
        .foregroundStyle(theme.text.color)
    }

    private func with(_ shape: ShapeContent, _ change: (inout ShapeContent) -> Void) -> LayerContent {
        var copy = shape
        change(&copy)
        return .shape(copy)
    }

    private func change(to content: LayerContent) { model.setContent(content, of: layer.id) }

    private func colorRow(_ color: RGBA, _ content: @escaping (RGBA) -> LayerContent) -> some View {
        ColorPicker("Color", selection: Binding { color.color } set: { change(to: content(RGBA($0))) })
    }

    private func numberRow(_ title: String, _ value: Double,
                           _ content: @escaping (Double) -> LayerContent) -> some View {
        HStack {
            Text(title)
            Spacer()
            ScrubbableNumber(title: title, value: value, unit: " px",
                             onChange: { change(to: content($0.clamped(to: 1...8192))) }, onEnd: model.endGesture)
        }
    }
}
