import Foundation

enum GraphMode: String, CaseIterable, Identifiable {
    case value, speed

    var id: Self { self }
    var title: String { rawValue.capitalized }
}

extension EditorModel {
    // MARK: Selection

    func select(_ keyframe: KeyframeReference) {
        if isMultiSelecting {
            selectedKeyframes.formSymmetricDifference([keyframe])
        } else {
            selectedKeyframes = [keyframe]
        }
        graphPropertyID = keyframe.propertyID
    }

    func selectAllKeyframes(of property: LayerProperty, in layer: Layer) {
        let all = Set(property.keyframes(in: layer).map {
            KeyframeReference(layerID: layer.id, propertyID: property.id, keyframeID: $0.id)
        })
        selectedLayerID = layer.id
        graphPropertyID = property.id
        selectedKeyframes = isMultiSelecting ? selectedKeyframes.union(all) : all
    }

    func pruneKeyframeSelection() {
        guard !selectedKeyframes.isEmpty else { return }
        let composition = composition
        let groups = Dictionary(grouping: selectedKeyframes, by: \.property)
        selectedKeyframes = Set(groups.flatMap { reference, group -> [KeyframeReference] in
            guard let found = composition.property(reference) else { return [] }
            let existing = Set(found.property.keyframes(in: found.layer).map(\.id))
            return group.filter { existing.contains($0.keyframeID) }
        })
    }

    // MARK: Editing

    func editSelectedKeyframes(_ name: String,
                               _ change: (inout any KeyframedProperty, Set<UUID>) -> Void) {
        let selection = selectedKeyframes
        edit(name) { $0.modifyKeyframes(selection, change) }
    }

    func applyEasyEase(incoming: Bool = true, outgoing: Bool = true) {
        editSelectedKeyframes("Easy Ease") { $0.applyEasyEase(incoming: incoming, outgoing: outgoing, to: $1) }
    }

    func applyStyle(_ style: KeyframeStyle) {
        editSelectedKeyframes(style.title) { $0.applyStyle(style, to: $1) }
    }

    func setPathCurved(_ curved: Bool) {
        editSelectedKeyframes(curved ? "Curve Motion Path" : "Straighten Motion Path") {
            $0.setPathCurved(curved, for: $1)
        }
    }

    func deleteSelectedKeyframes() {
        editSelectedKeyframes("Delete Keyframes") { $0.removeKeyframes($1) }
    }

    /// Always moves from where the drag began, so keyframes passed over along the way survive.
    func moveSelectedKeyframes(from original: Composition, by offset: Double) {
        let selection = selectedKeyframes
        edit("Move Keyframes", mergeKey: "keyframes") { composition in
            var moved = original
            moved.modifyKeyframes(selection) { $0.moveKeyframes($1, by: offset) }
            composition = moved
        }
    }

    func copySelectedKeyframes() { keyframeClipboard = composition.copy(selectedKeyframes) }

    var canPasteKeyframes: Bool {
        guard let layer = selectedLayer, !layer.isLocked else { return false }
        return keyframeClipboard.contains { layer.property($0.propertyID) != nil }
    }

    /// Pastes onto the selected layer, starting at the playhead.
    func pasteKeyframes() {
        guard let layer = selectedLayer, canPasteKeyframes else { return }
        let offset = layer.layerTime(at: time)
        var pasted: Set<KeyframeReference> = []
        editLayer(layer.id, "Paste Keyframes") { layer in
            for copied in keyframeClipboard {
                guard let property = layer.property(copied.propertyID) else { continue }
                let layerID = layer.id
                property.modify(&layer) { target in
                    for id in target.paste(copied.keyframes, offset: offset) {
                        pasted.insert(KeyframeReference(layerID: layerID, propertyID: copied.propertyID, keyframeID: id))
                    }
                }
            }
        }
        selectedKeyframes = pasted
        graphPropertyID = pasted.first?.propertyID ?? graphPropertyID
    }

    // MARK: Graph Editor

    /// The animated property on show: the chosen one, or the selected layer's first.
    var graphProperty: LayerProperty? {
        guard let layer = selectedLayer else { return nil }
        let animated = layer.timelineProperties.filter { $0.isAnimated(in: layer) }
        return animated.first { $0.id == graphPropertyID } ?? animated.first
    }

    // MARK: Expressions

    func setExpression(_ expression: PropertyExpression?, for target: PropertyReference) {
        guard let found = composition.property(target) else { return }
        editLayer(target.layerID, expression == nil ? "Remove Expression" : "Edit Expression") {
            found.property.modify(&$0) { $0.expression = expression }
        }
    }

    /// Runs an expression at the playhead and reports its value or what's wrong with it.
    func test(_ expression: PropertyExpression, on target: PropertyReference) -> Result<[Double], ExpressionError> {
        guard let found = composition.property(target) else { return .failure(ExpressionError("This layer is gone")) }
        let context = geometry.expressionContext(for: found.layer)
        let layerTime = found.layer.layerTime(at: time)
        func run<Value>(_ property: AnimatableProperty<Value>) -> Result<[Double], ExpressionError> {
            do {
                return .success(try property.result(of: expression, at: layerTime, in: context).components)
            } catch {
                return .failure(error as? ExpressionError ?? ExpressionError(error.localizedDescription))
            }
        }
        let result = switch found.property.reference {
        case .number(let path): run(found.layer[keyPath: path])
        case .vector(let path): run(found.layer[keyPath: path])
        case .color(let path): run(found.layer[keyPath: path])
        case .path(let path): run(found.layer[keyPath: path])
        }
        return result.map { Array($0.prefix(found.property.componentCount)) }
    }
}
