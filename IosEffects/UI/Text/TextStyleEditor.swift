import SwiftUI

/// A text layer's words, font, spacing, colors and paragraph box.
struct TextStyleEditor: View {
    var model: EditorModel
    var layer: Layer
    var text: TextContent

    @Environment(\.theme) private var theme
    @State private var showsFonts = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Text", text: Binding { text.string } set: { string in change { $0.string = string } },
                      axis: .vertical)
                .padding(10)
                .background(theme.raisedPanel.color, in: RoundedRectangle(cornerRadius: 6))
            fontRow
            number("Size", \.fontSize, unit: " px", range: 1...8192)
            number("Tracking", \.tracking, range: -500...5000)
            leadingRow
            Picker("Alignment", selection: Binding { text.alignment } set: { value in
                change(merging: false) { $0.alignment = value }
            }) {
                ForEach(TextContent.Alignment.allCases, id: \.self) {
                    Image(systemName: $0.symbolName).accessibilityLabel($0.title).tag($0)
                }
            }
            .pickerStyle(.segmented)
            fillAndStroke
            paragraphBox
        }
        .sheet(isPresented: $showsFonts) {
            FontPicker(selection: text.font) { font in change(merging: false) { $0.font = font } }
        }
        #if DEBUG
        .onAppear { if DemoProject.screen == "fonts" { showsFonts = true } }
        #endif
    }

    private var fontRow: some View {
        HStack {
            Text("Font")
            Spacer()
            Button { showsFonts = true } label: {
                HStack(spacing: 4) {
                    Text(FontName.title(text.font)).lineLimit(1)
                    Image(systemName: "chevron.right").font(.caption2)
                }
                .frame(minHeight: 34)
                .contentShape(Rectangle())
            }
        }
    }

    private var leadingRow: some View {
        HStack {
            Text("Leading")
            Spacer()
            if text.leading != nil {
                Button("Auto") { change(merging: false) { $0.leading = nil } }
            }
            ScrubbableNumber(title: "Leading", value: text.leading ?? TextLayout.layout(for: text).lineHeight,
                             unit: text.leading == nil ? " auto" : " px",
                             onChange: { value in change { $0.leading = value.clamped(to: 1...8192) } },
                             onEnd: model.endGesture)
        }
    }

    @ViewBuilder
    private var fillAndStroke: some View {
        HStack {
            Toggle("Fill", isOn: toggle(\.hasFill)).fixedSize()
            Spacer()
            color("Fill color", \.color).opacity(text.hasFill ? 1 : 0.4)
        }
        HStack {
            Text("Stroke")
            Spacer()
            ScrubbableNumber(title: "Stroke width", value: text.strokeWidth, unit: " px", step: 0.25,
                             onChange: { value in change { $0.strokeWidth = value.clamped(to: 0...500) } },
                             onEnd: model.endGesture)
            color("Stroke color", \.strokeColor).opacity(text.strokeWidth > 0 ? 1 : 0.4)
        }
        if text.strokeWidth > 0 && text.hasFill {
            Toggle("Stroke over fill", isOn: toggle(\.isStrokeOnTop))
        }
    }

    @ViewBuilder
    private var paragraphBox: some View {
        Toggle("Paragraph box", isOn: Binding { text.box != nil } set: { isOn in
            let comp = model.settings
            change(merging: false) {
                $0.box = isOn ? Vec2(x: (Double(comp.width) * 0.8).rounded(), y: (Double(comp.height) * 0.3).rounded())
                    : nil
            }
        })
        if let box = text.box {
            HStack {
                Text("Box size")
                Spacer()
                side("Box width", box.x) { $0.box?.x = $1 }
                side("Box height", box.y) { $0.box?.y = $1 }
            }
            if TextLayout.layout(for: text).isCutOff {
                Label("Some text doesn’t fit in the box", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(theme.danger.color)
            }
        }
    }

    private func side(_ title: String, _ value: Double,
                      _ set: @escaping (inout TextContent, Double) -> Void) -> some View {
        ScrubbableNumber(title: title, value: value, unit: " px",
                         onChange: { value in change { set(&$0, value.clamped(to: 1...8192)) } },
                         onEnd: model.endGesture)
    }

    private func number(_ title: String, _ path: WritableKeyPath<TextContent, Double>, unit: String = "",
                        range: ClosedRange<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            ScrubbableNumber(title: title, value: text[keyPath: path], unit: unit,
                             onChange: { value in change { $0[keyPath: path] = value.clamped(to: range) } },
                             onEnd: model.endGesture)
        }
    }

    private func color(_ title: String, _ path: WritableKeyPath<TextContent, RGBA>) -> some View {
        ColorPicker(title, selection: Binding { text[keyPath: path].color } set: { value in
            change { $0[keyPath: path] = RGBA(value) }
        })
        .labelsHidden()
        .frame(minHeight: 34)
    }

    private func toggle(_ path: WritableKeyPath<TextContent, Bool>) -> Binding<Bool> {
        Binding { text[keyPath: path] } set: { value in change(merging: false) { $0[keyPath: path] = value } }
    }

    private func change(merging: Bool = true, _ change: (inout TextContent) -> Void) {
        var copy = text
        change(&copy)
        model.setContent(.text(copy), of: layer.id, mergeKey: merging ? "content" : nil)
    }
}
