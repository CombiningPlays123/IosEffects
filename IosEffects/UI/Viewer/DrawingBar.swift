import SwiftUI

/// The viewer's drawing menu, which turns into a small toolbar while an outline is being drawn or changed.
struct DrawingBar: View {
    var model: EditorModel

    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 0) {
            if let progress = model.trackingProgress {
                ProgressView(value: progress).frame(width: 110).padding(.horizontal, 12)
                button("Stop", action: model.cancelTracking)
            } else if model.trackingSession != nil {
                icon("Track backward", "backward.frame") { model.track(.backward) }
                button("Track Both Ways") { model.track(.both) }
                icon("Track forward", "forward.frame") { model.track(.forward) }
                icon("Cancel tracking", "xmark", action: model.cancelTracking)
            } else if let session = model.drawing {
                Text(hint(for: session)).lineLimit(1).padding(.horizontal, 10)
                button(model.drawing?.path == nil ? "Cancel" : "Done", action: model.finishDrawing)
            } else if model.activePath != nil {
                if let index = model.selectedPathPoint {
                    icon("Round or sharpen point", "point.topleft.down.to.point.bottomright.curvepath",
                         action: model.togglePathCorner)
                    icon("Delete point \(index + 1)", "trash", action: model.deletePathPoint)
                } else {
                    Text("Drag points, or tap the line to add one").lineLimit(1).padding(.horizontal, 10)
                }
                button("Done", action: model.endPathEditing)
            } else {
                menu
            }
        }
        .font(.caption)
        .foregroundStyle(theme.text.color)
        .frame(minHeight: 34)
        .background(theme.raisedPanel.color, in: Capsule())
        .padding(8)
    }

    private var menu: some View {
        Menu {
            if let layer = model.selectedLayer, layer.content.supportsEffects, !layer.isLocked {
                Section("Mask on \(layer.name)") {
                    tools([.pen, .rectangle, .ellipse], .mask(layerID: layer.id))
                }
                if layer.isShape {
                    Section("Add to \(layer.name)") {
                        tools(DrawingSession.Tool.allCases, .shape(layerID: layer.id))
                    }
                }
            }
            Section("New Shape Layer") { tools(DrawingSession.Tool.allCases, .newShape) }
        } label: {
            Image(systemName: "pencil.tip.crop.circle")
                .font(.system(size: 18))
                .frame(width: 40, height: 34)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Draw")
    }

    private func tools(_ tools: [DrawingSession.Tool], _ target: DrawingSession.Target) -> some View {
        ForEach(tools) { tool in
            Button(tool.title, systemImage: tool.symbolName) { model.startDrawing(tool, target) }
        }
    }

    private func hint(for session: DrawingSession) -> String {
        guard session.tool == .pen else { return "Drag to draw" }
        return session.path == nil ? "Tap to place points, drag for curves" : "Tap the first point to close"
    }

    private func button(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).fontWeight(.semibold).foregroundStyle(theme.accent.color)
                .padding(.horizontal, 12)
                .frame(minHeight: 34)
                .contentShape(Rectangle())
        }
    }

    private func icon(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 15)).frame(width: 42, height: 34).contentShape(Rectangle())
        }
        .accessibilityLabel(title)
    }
}
