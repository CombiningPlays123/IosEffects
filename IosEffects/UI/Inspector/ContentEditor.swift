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
                TextField("Text", text: Binding { text.string } set: { string in
                    change(to: with(text) { $0.string = string })
                }, axis: .vertical)
                .padding(10)
                .background(theme.raisedPanel.color, in: RoundedRectangle(cornerRadius: 6))
                numberRow("Font size", text.fontSize) { size in with(text) { $0.fontSize = size } }
                colorRow(text.color) { color in with(text) { $0.color = color } }
            case .precomp(let id):
                Button("Open Composition") { model.openComposition(id) }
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

    private func with(_ text: TextContent, _ change: (inout TextContent) -> Void) -> LayerContent {
        var copy = text
        change(&copy)
        return .text(copy)
    }

    /// Resizing content keeps an untouched anchor point in the middle.
    private func change(to content: LayerContent) {
        model.editLayer(layer.id, "Edit \(layer.name)", mergeKey: "content") { layer in
            let old = layer.content.intrinsicSize
            layer.content = content
            guard let old, let new = content.intrinsicSize, !layer.transform.anchorPoint.isAnimated else { return }
            let anchor = layer.transform.anchorPoint.baseValue
            if abs(anchor.x - old.width / 2) < 0.01, abs(anchor.y - old.height / 2) < 0.01 {
                layer.transform.anchorPoint.setValue(Vec3(x: new.width / 2, y: new.height / 2, z: anchor.z), at: 0)
            }
        }
    }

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
