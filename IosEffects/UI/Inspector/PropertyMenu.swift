import SwiftUI

/// A property's name, which opens its expression and keyframe commands.
struct PropertyMenu: View {
    var model: EditorModel
    var layer: Layer
    var property: LayerProperty

    @Environment(\.theme) private var theme

    var body: some View {
        let expression = property.read(layer).expression
        let target = PropertyReference(layerID: layer.id, propertyID: property.id)
        Menu {
            if !property.isPath {
                Button(expression == nil ? "Add Expression" : "Edit Expression", systemImage: "function") {
                    model.expressionTarget = target
                }
            }
            if let expression {
                Button(expression.isEnabled ? "Turn Off Expression" : "Turn On Expression", systemImage: "power") {
                    var changed = expression
                    changed.isEnabled.toggle()
                    model.setExpression(changed, for: target)
                }
                Button("Remove Expression", systemImage: "trash", role: .destructive) {
                    model.setExpression(nil, for: target)
                }
            }
            if property.isAnimated(in: layer) {
                Section {
                    Button("Select All Keyframes", systemImage: "checklist") {
                        model.selectAllKeyframes(of: property, in: layer)
                    }
                    Button("Show in Graph Editor", systemImage: "point.topleft.down.to.point.bottomright.curvepath") {
                        model.graphPropertyID = property.id
                        model.showsGraph = true
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(property.title).lineLimit(1).minimumScaleFactor(0.8)
                if let expression {
                    Text("ƒ").bold().foregroundStyle(expression.isEnabled ? theme.keyframe.color
                                                     : theme.secondaryText.color)
                } else {
                    Image(systemName: "chevron.down").font(.system(size: 8)).foregroundStyle(theme.secondaryText.color)
                }
            }
            .font(.callout)
            .foregroundStyle(theme.text.color)
            .frame(minHeight: 34)
            .contentShape(Rectangle())
        }
    }
}
