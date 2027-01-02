import Foundation

extension Composition {
    func layer(_ id: UUID?) -> Layer? { layers.first { $0.id == id } }

    mutating func updateLayer(_ id: UUID, _ change: (inout Layer) -> Void) {
        guard let index = layers.firstIndex(where: { $0.id == id }) else { return }
        change(&layers[index])
    }

    /// Adds a layer directly above `other`, or on top of everything.
    mutating func insert(_ layer: Layer, above other: UUID? = nil) {
        let index = layers.firstIndex { $0.id == other } ?? 0
        layers.insert(layer, at: index)
    }

    mutating func removeLayer(_ id: UUID) {
        layers.removeAll { $0.id == id }
        for index in layers.indices {
            if layers[index].parentID == id { layers[index].parentID = nil }
            if layers[index].matte?.layerID == id { layers[index].matte = nil }
        }
    }

    @discardableResult
    mutating func duplicateLayer(_ id: UUID) -> UUID? {
        guard var copy = layer(id) else { return nil }
        copy.id = UUID()
        copy.name += " 2"
        insert(copy, above: id)
        return copy.id
    }

    /// Cuts a layer in two at `time`. The later half goes on top and its ID is returned.
    @discardableResult
    mutating func splitLayer(_ id: UUID, at time: Double) -> UUID? {
        guard let original = layer(id), time > original.inPoint, time < original.outPoint,
              let copyID = duplicateLayer(id) else { return nil }
        updateLayer(id) { $0.outPoint = time }
        updateLayer(copyID) { $0.inPoint = time }
        return copyID
    }

    /// Moves a layer up (`-1`) or down (`1`) the stack.
    mutating func moveLayer(_ id: UUID, by offset: Int) {
        guard let index = layers.firstIndex(where: { $0.id == id }) else { return }
        let target = (index + offset).clamped(to: 0...(layers.count - 1))
        layers.insert(layers.remove(at: index), at: target)
    }

    /// Slides the whole layer, keyframes included.
    mutating func slideLayer(_ id: UUID, by offset: Double) {
        updateLayer(id) {
            $0.inPoint += offset
            $0.outPoint += offset
            $0.startTime += offset
        }
    }

    func isAncestor(_ candidate: UUID, of id: UUID) -> Bool {
        var visited: Set<UUID> = []
        var next = layer(id)?.parentID
        while let current = next, visited.insert(current).inserted {
            if current == candidate { return true }
            next = layer(current)?.parentID
        }
        return false
    }

    func canParent(_ child: UUID, to parent: UUID) -> Bool {
        child != parent && !isAncestor(child, of: parent)
    }
}
