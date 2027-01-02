import SwiftUI

struct AddLayerMenu: View {
    var model: EditorModel
    @Binding var mediaSource: MediaSource?

    private static let newLayerColor = RGBA(hex: 0x4C8DF0)

    var body: some View {
        Menu("Add Layer", systemImage: "plus") {
            Section {
                Button("Photo Library", systemImage: "photo.on.rectangle") { mediaSource = .photos }
                Button("Files", systemImage: "folder") { mediaSource = .files }
            }
            Button("Text", systemImage: "textformat") {
                let size = Double(model.settings.width) / 8
                model.addLayer(.text(TextContent(string: "Text", fontSize: size, color: .white)),
                               name: "Text", label: .pink)
            }
            Menu("Shape", systemImage: "star") {
                ForEach(ShapeContent.Kind.allCases, id: \.self) { kind in
                    Button(kind.title) { addShape(kind) }
                }
            }
            Button("Solid", systemImage: "square.fill") {
                model.addLayer(.solid(color: Self.newLayerColor, width: model.settings.width,
                                      height: model.settings.height), name: "Solid", label: .red)
            }
            Button("Null", systemImage: "dot.squareshape") {
                model.addLayer(.null, name: "Null", label: .gray)
            }
            Button("Adjustment", systemImage: "circle.lefthalf.filled") {
                model.addLayer(.adjustment, name: "Adjustment", label: .purple)
            }
            Button("Camera", systemImage: "video") {
                model.addLayer(.camera, name: "Camera", label: .teal)
            }
        }
    }

    private func addShape(_ kind: ShapeContent.Kind) {
        let side = (Double(min(model.settings.width, model.settings.height)) * 0.4).rounded()
        model.addLayer(.shape(ShapeContent(kind: kind, width: side, height: side, fill: Self.newLayerColor)),
                       name: kind.title, label: .blue)
    }
}
