import Foundation
import simd

extension Composition {
    /// The composition frames during which a track has something to say.
    private func moments(of track: MotionTrack, on layer: Layer) -> [Double] {
        guard let range = track.timeRange else { return [] }
        let rate = settings.frameRate
        let first = ((range.lowerBound + layer.startTime) * rate - 0.01).rounded(.up)
        let last = ((range.upperBound + layer.startTime) * rate + 0.01).rounded(.down)
        guard first <= last else { return [] }
        return (Int(first)...Int(last)).map { Double($0) / rate }
    }

    /// Keyframes a layer so it moves with a track. It keeps its distance from the spot as seen at `now`, or sits
    /// right on it when that's `nil`.
    mutating func follow(_ track: MotionTrack, on sourceID: UUID, with targetID: UUID, now: Double?,
                         turns: Bool, grows: Bool) {
        guard sourceID != targetID, let source = layer(sourceID), let target = layer(targetID) else { return }
        let moments = moments(of: track, on: source)
        guard let first = moments.first, let last = moments.last else { return }

        func spot(_ time: Double) -> (place: SIMD2<Double>, frame: MotionTrack.Frame)? {
            guard let frame = track.frame(at: source.layerTime(at: time)),
                  let place = PlaneProjection(LayerGeometry(composition: self, time: time).screenMatrix(for: source))
                    .toComposition(SIMD2(frame.x, frame.y)) else { return nil }
            return (place, frame)
        }
        var offset = SIMD2<Double>.zero
        let reference = (now ?? first).clamped(to: first...last)
        let geometry = LayerGeometry(composition: self, time: reference)
        guard let start = spot(reference) else { return }
        let position = geometry.value(target.transform.position, of: target)
        let scale = geometry.value(target.transform.scale, of: target)
        let rotation = geometry.value(target.transform.rotationZ, of: target)
        if now != nil, let place = PlaneProjection(geometry.positionPlaneMatrix(for: target, depth: position.z))
            .toComposition(SIMD2(position.x, position.y)) {
            offset = place - start.place
        }

        var positions = AnimatableProperty(position, isSpatial: true)
        var scales = AnimatableProperty(scale)
        var rotations = AnimatableProperty(rotation)
        for time in moments {
            guard let spot = spot(time) else { continue }
            // A track without a starting frame at scale 1 can't happen, but a follower compares against `now`.
            let growth = now == nil ? spot.frame.scale : spot.frame.scale / max(start.frame.scale, 1e-6)
            let turn = now == nil ? spot.frame.rotation : spot.frame.rotation - start.frame.rotation
            let carry = Affine.rotation(degrees: turns ? turn : 0) * .scale(grows ? growth : 1, grows ? growth : 1)
            let carried = carry.apply(Vec2(x: offset.x, y: offset.y))
            let place = spot.place + SIMD2(carried.x, carried.y)
            let plane = PlaneProjection(LayerGeometry(composition: self, time: time)
                .positionPlaneMatrix(for: target, depth: position.z))
            guard let local = plane.toPlane(place) else { continue }
            let moment = target.layerTime(at: time)
            positions.insert(Keyframe(time: moment, value: Vec3(x: local.x, y: local.y, z: position.z)))
            scales.insert(Keyframe(time: moment, value: Vec3(x: scale.x * growth, y: scale.y * growth, z: scale.z)))
            rotations.insert(Keyframe(time: moment, value: rotation + turn))
        }
        updateLayer(targetID) {
            $0.transform.position = positions
            if grows { $0.transform.scale = scales }
            if turns { $0.transform.rotationZ = rotations }
        }
    }

    /// Keyframes a mask's outline so it stays on what it covers now.
    mutating func follow(_ track: MotionTrack, on layerID: UUID, mask maskID: UUID, now: Double) {
        guard let layer = layer(layerID), let mask = layer.masks.first(where: { $0.id == maskID }) else { return }
        let moments = moments(of: track, on: layer)
        guard let first = moments.first, let last = moments.last else { return }
        let reference = layer.layerTime(at: now.clamped(to: first...last))
        let path = mask.pathProperty.value(at: reference)
        guard let start = track.frame(at: reference)?.motion(from: track.origin).inverse else { return }
        var property = AnimatableProperty(path)
        for time in moments {
            let moment = layer.layerTime(at: time)
            guard let frame = track.frame(at: moment) else { continue }
            property.insert(Keyframe(time: moment, value: path.transformed(frame.motion(from: track.origin) * start)))
        }
        updateLayer(layerID) { $0.updateMask(maskID) { $0.values["path"] = .path(property) } }
    }
}

extension Layer {
    /// Adds or updates the Transform effect that cancels a camera track.
    mutating func applyStabilizer(_ trackID: UUID, mode: Stabilizer.Mode) {
        guard let index = tracks.firstIndex(where: { $0.id == trackID }), let footage else { return }
        let size = CGSize(width: footage.width, height: footage.height)
        let steps = Stabilizer.steps(for: tracks[index], size: size, mode: mode)
        let middle = Vec3(x: size.width / 2, y: size.height / 2)
        var position = AnimatableProperty(middle), scale = AnimatableProperty(100.0), rotation = AnimatableProperty(0.0)
        for step in steps {
            position.insert(Keyframe(time: step.time, value: Vec3(x: step.position.x, y: step.position.y)))
            scale.insert(Keyframe(time: step.time, value: step.scale * 100))
            rotation.insert(Keyframe(time: step.time, value: step.rotation))
        }
        var effect = effects.first { $0.id == tracks[index].effectID } ?? EffectInstance(.transform, layerSize: size)
        effect.values["anchor"] = .point(AnimatableProperty(middle))
        effect.values["position"] = .point(position)
        effect.values["scaleX"] = .number(scale)
        effect.values["scaleY"] = .number(scale)
        effect.values["rotation"] = .number(rotation)
        tracks[index].effectID = effect.id
        if let old = effects.firstIndex(where: { $0.id == effect.id }) {
            effects[old] = effect
        } else {
            effects.insert(effect, at: 0)
        }
    }
}
