import Foundation

struct PropertyReference: Hashable, Identifiable {
    var layerID: UUID
    var propertyID: String

    var id: Self { self }
}

struct KeyframeReference: Hashable {
    var layerID: UUID
    var propertyID: String
    var keyframeID: UUID

    var property: PropertyReference { PropertyReference(layerID: layerID, propertyID: propertyID) }
}

/// Keyframes copied from one property.
struct CopiedKeyframes: Equatable {
    var propertyID: String
    /// Times are relative to the earliest keyframe copied.
    var keyframes: [KeyframeSummary]
}

extension Composition {
    func property(_ reference: PropertyReference) -> (layer: Layer, property: LayerProperty)? {
        guard let layer = layer(reference.layerID), let property = layer.property(reference.propertyID) else {
            return nil
        }
        return (layer, property)
    }

    /// Runs a change once per property that owns some of `keyframes`. Locked layers are left alone.
    mutating func modifyKeyframes(_ keyframes: Set<KeyframeReference>,
                                  _ change: (inout any KeyframedProperty, Set<UUID>) -> Void) {
        for (reference, group) in Dictionary(grouping: keyframes, by: \.property) {
            guard let found = property(reference), !found.layer.isLocked else { continue }
            updateLayer(reference.layerID) { layer in
                found.property.modify(&layer) { change(&$0, Set(group.map(\.keyframeID))) }
            }
        }
    }

    /// Times in composition seconds.
    func copy(_ keyframes: Set<KeyframeReference>) -> [CopiedKeyframes] {
        let groups = Dictionary(grouping: keyframes, by: \.property).compactMap { reference, group -> CopiedKeyframes? in
            guard let (layer, property) = self.property(reference) else { return nil }
            let ids = Set(group.map(\.keyframeID))
            var copies = property.keyframes(in: layer).filter { ids.contains($0.id) }
            for index in copies.indices { copies[index].time += layer.startTime }
            return copies.isEmpty ? nil : CopiedKeyframes(propertyID: reference.propertyID, keyframes: copies)
        }
        guard let first = groups.flatMap(\.keyframes).map(\.time).min() else { return [] }
        return groups.map { group in
            var group = group
            for index in group.keyframes.indices { group.keyframes[index].time -= first }
            return group
        }
    }
}
