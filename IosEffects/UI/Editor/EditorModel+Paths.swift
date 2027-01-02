import Foundation
import simd

/// What a finger on the viewer is drawing.
struct DrawingSession: Equatable {
    enum Tool: String, CaseIterable, Identifiable {
        case pen, rectangle, ellipse, star

        var id: Self { self }
        var title: String { rawValue.capitalized }

        var symbolName: String {
            switch self {
            case .pen: "pencil.tip"
            case .rectangle: "rectangle"
            case .ellipse: "circle"
            case .star: "star"
            }
        }
    }

    enum Target: Equatable {
        case mask(layerID: UUID)
        case newShape
        /// Another outline in a shape layer.
        case shape(layerID: UUID)
    }

    var tool: Tool
    var target: Target
    /// The outline being drawn, once there is one.
    var path: PathReference?
}

/// Points at the outline of a mask or a shape layer's path.
struct PathReference: Equatable {
    var layerID: UUID
    var ownerID: UUID

    var key: EffectParameterKey { EffectParameterKey(ownerID: ownerID, parameterID: "path") }
}

/// An outline on its layer at the current time.
struct ActivePath {
    var reference: PathReference
    var layer: Layer
    var shape: PathShape
    var space: PathSpace
}

extension EditorModel {
    /// Drawing and point editing take over the viewer's touches.
    var isWorkingOnPath: Bool { drawing != nil || activePath != nil }

    var usesViewerTouches: Bool { isWorkingOnPath || trackingSession != nil }

    /// The outline whose points are on show.
    var activePath: ActivePath? { (drawing?.path ?? editedPath).flatMap(path) }

    func path(_ reference: PathReference) -> ActivePath? {
        guard reference.layerID == selectedLayerID, let layer = selectedLayer, !layer.isLocked,
              layer.masks.contains(where: { $0.id == reference.ownerID })
                || layer.shapes?.item(reference.ownerID)?.kind == .path else { return nil }
        return ActivePath(reference: reference, layer: layer,
                          shape: geometry.value(layer[path: reference.key], of: layer),
                          space: geometry.pathSpace(of: reference.ownerID, on: layer))
    }

    // MARK: Editing points

    func editPath(of property: LayerProperty, on layer: Layer) {
        let parts = property.id.split(separator: ".")
        guard parts.count == 3, let owner = UUID(uuidString: String(parts[1])) else { return }
        editPath(PathReference(layerID: layer.id, ownerID: owner))
    }

    func editPath(_ reference: PathReference) {
        stop()
        drawing = nil
        selectedLayerID = reference.layerID
        selectedPathPoint = nil
        editedPath = reference
    }

    func endPathEditing() {
        editedPath = nil
        selectedPathPoint = nil
    }

    func setPath(_ shape: PathShape, of reference: PathReference, _ name: String = "Edit Path",
                 mergeKey: String? = nil) {
        editLayer(reference.layerID, name, mergeKey: mergeKey) {
            $0[path: reference.key].setValue(shape, at: $0.layerTime(at: time))
        }
    }

    func deletePathPoint() {
        guard let active = activePath, let index = selectedPathPoint, active.shape.points.indices.contains(index),
              active.shape.points.count > 2 else { return }
        var shape = active.shape
        shape.points.remove(at: index)
        setPath(shape, of: active.reference, "Delete Point")
        selectedPathPoint = nil
    }

    func togglePathCorner() {
        guard let active = activePath, let index = selectedPathPoint else { return }
        var shape = active.shape
        shape.toggleCorner(index)
        setPath(shape, of: active.reference, "Change Point")
    }

    // MARK: Drawing

    func startDrawing(_ tool: DrawingSession.Tool, _ target: DrawingSession.Target) {
        stop()
        endPathEditing()
        drawing = DrawingSession(tool: tool, target: target)
    }

    /// Ends the drawing and leaves its points ready to adjust.
    func finishDrawing() {
        guard let session = drawing else { return }
        if session.target == .newShape, let reference = session.path { fitLayer(to: reference) }
        drawing = nil
        endGesture()
        if let reference = session.path, path(reference) != nil { editPath(reference) }
    }

    /// Composition pixels to the space a new outline will be in.
    private func toOutline(_ point: SIMD2<Double>) -> Vec2? {
        switch drawing?.target {
        case .newShape where drawing?.path == nil:
            return Vec2(x: point.x - Double(settings.width) / 2, y: point.y - Double(settings.height) / 2)
        case .mask, .shape, .newShape:
            if let path = activePath { return path.space.toPath(point) }
            guard let layer = selectedLayer, let size = project.size(of: layer, in: composition),
                  let place = PlaneProjection(geometry.screenMatrix(for: layer)).toPlane(point) else { return nil }
            guard layer.isShape, case .shape = drawing?.target else { return Vec2(x: place.x, y: place.y) }
            return Vec2(x: place.x - size.width / 2, y: place.y - size.height / 2)
        case nil:
            return nil
        }
    }

    /// The pen's next point. Touching the first point again closes the outline.
    func addPenPoint(at point: SIMD2<Double>) {
        guard let place = toOutline(point) else { return }
        if let active = activePath {
            var shape = active.shape
            shape.points.append(PathPoint(place))
            setPath(shape, of: active.reference, "Draw Path")
        } else {
            // Adding reads `drawing`, so it has to finish before `drawing` is changed.
            let path = addOutline(PathShape(points: [PathPoint(place)], isClosed: false))
            drawing?.path = path
        }
    }

    /// Pulls handles out of the newest point while the finger is still down.
    func curvePenPoint(toward point: SIMD2<Double>) {
        guard let active = activePath, let place = active.space.toPath(point),
              let last = active.shape.points.indices.last else { return }
        var shape = active.shape
        let handle = place - shape.points[last].position
        shape.points[last].tangentOut = handle
        shape.points[last].tangentIn = handle * -1
        setPath(shape, of: active.reference, "Curve Point", mergeKey: "pen")
    }

    func closePenPath() {
        guard let active = activePath, active.shape.points.count > 1 else { return }
        var shape = active.shape
        shape.isClosed = true
        setPath(shape, of: active.reference, "Close Path")
        finishDrawing()
    }

    /// Adds an outline where the session says it belongs.
    private func addOutline(_ shape: PathShape) -> PathReference? {
        switch drawing?.target {
        case .mask(let id):
            guard let mask = addMask(shape, to: id) else { return nil }
            return PathReference(layerID: id, ownerID: mask)
        case .newShape:
            let item = ShapeItem.path(shape)
            addShapeLayer(.group("Path", item, fill: Self.shapeColor),
                          size: CGSize(width: settings.width, height: settings.height),
                          center: Vec2(x: Double(settings.width) / 2, y: Double(settings.height) / 2))
            return selectedLayerID.map { PathReference(layerID: $0, ownerID: item.id) }
        case .shape(let id):
            let item = ShapeItem.path(shape)
            addShape(.group("Path", item, fill: Self.shapeColor), to: id)
            return PathReference(layerID: id, ownerID: item.id)
        case nil:
            return nil
        }
    }

    /// A new pen layer starts out as big as the frame. This shrinks it to what was drawn.
    private func fitLayer(to reference: PathReference) {
        guard let active = path(reference), !active.shape.points.isEmpty else { return }
        let box = active.shape.cgPath.boundingBoxOfPath
        let width = max(box.width, 1).rounded(.up), height = max(box.height, 1).rounded(.up)
        let middle = Vec2(x: box.midX, y: box.midY)
        editLayer(reference.layerID, "Draw Path", mergeKey: "fit") {
            guard case .shape(var content) = $0.content else { return }
            content.width = width
            content.height = height
            $0.content = .shape(content)
            let old = $0.transform.position.baseValue
            $0.transform.position.setValue(Vec3(x: old.x + middle.x, y: old.y + middle.y), at: 0)
            $0.transform.anchorPoint.setValue(Vec3(x: width / 2, y: height / 2), at: 0)
            $0[path: reference.key].setValue(active.shape.moved(by: middle * -1), at: 0)
        }
    }

    /// Drags out a rectangle, ellipse or star between two corners. Returns what was made on the first call, and
    /// takes it back on the later ones.
    func drawBox(from start: SIMD2<Double>, to end: SIMD2<Double>, updating item: UUID?) -> UUID? {
        guard let session = drawing, let a = toOutline(start), let b = toOutline(end) else { return item }
        let box = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
        guard box.width > 2, box.height > 2 else { return item }
        if case .mask(let id) = session.target {
            let shape: PathShape = session.tool == .ellipse ? .ellipse(box) : .rectangle(box)
            guard let item else { return addMask(shape, to: id, mergeKey: "draw") }
            editLayer(id, "Draw Mask", mergeKey: "draw") { layer in
                layer.updateMask(item) { $0.values["path"] = .path(AnimatableProperty(shape)) }
            }
            return item
        }
        let size = CGSize(width: box.width.rounded(), height: box.height.rounded())
        let middle = Vec2(x: box.midX, y: box.midY)
        let outline: ShapeItem = switch session.tool {
        case .ellipse: .ellipse(width: size.width, height: size.height)
        case .star: .star(radius: min(size.width, size.height) / 2)
        case .pen, .rectangle: .rectangle(width: size.width, height: size.height)
        }
        var group = ShapeItem.group(session.tool.title, outline, fill: Self.shapeColor)
        if let item { group.id = item }
        switch session.target {
        case .shape(let id):
            group.values["position"] = .point(AnimatableProperty(Vec3(x: middle.x, y: middle.y)))
            if item == nil {
                addShape(group, to: id, mergeKey: "draw")
            } else {
                editLayer(id, "Draw Shape", mergeKey: "draw") { $0.shapes?.update(group.id) { $0 = group } }
            }
        default:
            let center = middle + Vec2(x: Double(settings.width) / 2, y: Double(settings.height) / 2)
            if item == nil {
                addShapeLayer(group, size: size, center: center, mergeKey: "draw")
            } else if let layer = selectedLayer {
                editLayer(layer.id, "Draw Shape", mergeKey: "draw") {
                    $0.content = .shape(ShapeContent(kind: .rectangle, width: size.width, height: size.height,
                                                     fill: Self.shapeColor))
                    $0.shapes = [group]
                    $0.transform = LayerTransform(anchorPoint: Vec3(x: size.width / 2, y: size.height / 2),
                                                  position: Vec3(x: center.x, y: center.y))
                }
            }
        }
        return group.id
    }

    /// Ends a dragged shape. Masks go on to point editing.
    func finishBox(_ item: UUID?) {
        guard let session = drawing, let item else { return }
        endGesture()
        drawing = nil
        if case .mask(let id) = session.target { editPath(PathReference(layerID: id, ownerID: item)) }
    }
}
