import Foundation

extension EditorModel {
    static let shapeColor = RGBA(hex: 0x4C8DF0)

    // MARK: Shape layers

    func addShapeLayer(_ item: ShapeItem, size: CGSize, center: Vec2, mergeKey: String? = nil) {
        var layer = Layer(name: item.name,
                          content: .shape(ShapeContent(kind: .rectangle, width: size.width, height: size.height,
                                                       fill: Self.shapeColor)),
                          transform: LayerTransform(anchorPoint: Vec3(x: size.width / 2, y: size.height / 2),
                                                    position: Vec3(x: center.x, y: center.y)),
                          inPoint: 0, outPoint: settings.duration)
        layer.shapes = [item]
        edit("Add \(item.name)", mergeKey: mergeKey) { $0.insert(layer, above: selectedLayerID) }
        selectedLayerID = layer.id
        inspectorTab = .shape
    }

    func editShapes(of layerID: UUID, _ name: String, mergeKey: String? = nil,
                    _ change: (inout [ShapeItem]) -> Void) {
        editLayer(layerID, name, mergeKey: mergeKey) {
            $0.unpackShape()
            var items = $0.shapes ?? []
            change(&items)
            $0.shapes = items
        }
    }

    /// Adds an item to a group, or to the layer itself. Outlines and groups go on top; paints and operators go
    /// last, where they affect everything above them.
    func addShape(_ item: ShapeItem, to layerID: UUID, in groupID: UUID? = nil, mergeKey: String? = nil) {
        func add(to items: inout [ShapeItem]) {
            switch item.kind {
            case .group, .rectangle, .ellipse, .star, .path: items.insert(item, at: 0)
            case .fill, .stroke, .gradientFill, .gradientStroke:
                // New paints cover older ones, but stay below the outlines they paint.
                let index = items.firstIndex { ShapeItem.Kind.paints.contains($0.kind) }
                let last = items.lastIndex { ShapeItem.Kind.outlines.contains($0.kind) || $0.kind == .group }
                items.insert(item, at: max(index ?? items.count, last.map { $0 + 1 } ?? 0))
            case .trim, .repeater, .offset, .roundCorners, .wiggle: items.append(item)
            }
        }
        editShapes(of: layerID, "Add \(item.name)", mergeKey: mergeKey) { items in
            if let groupID { items.update(groupID) { add(to: &$0.items) } } else { add(to: &items) }
        }
    }

    func moveShape(_ id: UUID, by offset: Int, on layerID: UUID) {
        editShapes(of: layerID, "Reorder Shapes") {
            $0.withSiblings(of: id) { siblings, index in
                guard siblings.indices.contains(index + offset) else { return }
                siblings.swapAt(index, index + offset)
            }
        }
    }

    func duplicateShape(_ id: UUID, on layerID: UUID) {
        editShapes(of: layerID, "Duplicate Shape") {
            $0.withSiblings(of: id) { siblings, index in siblings.insert(siblings[index].copied(), at: index + 1) }
        }
    }

    func removeShape(_ id: UUID, from layerID: UUID) {
        editShapes(of: layerID, "Remove Shape") { $0.remove(id) }
    }

    // MARK: Masks

    @discardableResult
    func addMask(_ path: PathShape, to layerID: UUID, mergeKey: String? = nil) -> UUID? {
        guard let layer = composition.layer(layerID), layer.content.supportsEffects else { return nil }
        let labels: [LayerLabel] = [.yellow, .teal, .pink, .orange, .green, .purple]
        let count = layer.masks.count
        let mask = Mask(name: "Mask \(count + 1)", path: path, label: labels[count % labels.count])
        editLayer(layerID, "Add Mask", mergeKey: mergeKey) { $0.masks.append(mask) }
        return mask.id
    }

    /// A mask of a ready-made outline in the middle of the layer.
    func addCenteredMask(_ tool: DrawingSession.Tool, to layerID: UUID) {
        guard let layer = composition.layer(layerID), let box = geometry.box(of: layer, in: project) else { return }
        let inner = box.insetBy(dx: box.width * 0.15, dy: box.height * 0.15)
        if let id = addMask(tool == .ellipse ? .ellipse(inner) : .rectangle(inner), to: layerID) {
            editPath(PathReference(layerID: layerID, ownerID: id))
        }
    }

    func moveMask(_ id: UUID, by offset: Int, on layerID: UUID) {
        editLayer(layerID, "Reorder Masks") {
            guard let index = $0.masks.firstIndex(where: { $0.id == id }),
                  $0.masks.indices.contains(index + offset) else { return }
            $0.masks.swapAt(index, index + offset)
        }
    }

    func duplicateMask(_ id: UUID, on layerID: UUID) {
        editLayer(layerID, "Duplicate Mask") {
            guard let index = $0.masks.firstIndex(where: { $0.id == id }) else { return }
            var copy = $0.masks[index]
            copy.id = UUID()
            copy.name += " copy"
            $0.masks.insert(copy, at: index + 1)
        }
    }

    func setMatte(_ matte: TrackMatte?, of layerID: UUID) {
        edit(matte == nil ? "Remove Track Matte" : "Track Matte") { $0.setMatte(matte, of: layerID) }
    }
}
