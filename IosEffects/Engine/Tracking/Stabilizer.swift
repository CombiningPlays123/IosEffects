import Foundation

/// Turns a shaky camera track into the movement that cancels it.
enum Stabilizer {
    enum Mode: String, CaseIterable, Identifiable {
        case smooth, locked

        var id: Self { self }
        var title: String { self == .smooth ? "Smooth Motion" : "No Motion" }
    }

    struct Step: Equatable {
        var time: Double
        /// Where the middle of the picture goes, in layer pixels.
        var position: Vec2
        /// 1 is 100%.
        var scale: Double
        /// Degrees.
        var rotation: Double
    }

    /// Hiding more than this costs too much of the picture.
    static let maxZoom = 1.6

    /// Includes one zoom for the whole clip that keeps empty edges out of view.
    static func steps(for track: MotionTrack, size: CGSize, mode: Mode, smoothing seconds: Double = 0.6) -> [Step] {
        guard !track.frames.isEmpty else { return [] }
        let center = Vec2(x: size.width / 2, y: size.height / 2)
        // Every frame's movement, described by what happens to the middle of the picture.
        let raw = track.frames.map {
            MotionTrack.Frame(time: $0.time, motion: $0.motion(from: track.origin), origin: center)
        }
        let wanted = mode == .locked ? raw.map { MotionTrack.Frame(time: $0.time, x: center.x, y: center.y) }
            : smoothed(raw, seconds: seconds)
        let fixes = zip(raw, wanted).map { raw, wanted in
            wanted.motion(from: center) * (raw.motion(from: center).inverse ?? .identity)
        }
        let zoom = zoomHidingEdges(fixes, size: size, center: center)
        return zip(raw, fixes).map { raw, fix in
            let frame = MotionTrack.Frame(time: raw.time, motion: fix, origin: center)
            let place = center + (Vec2(x: frame.x, y: frame.y) - center) * zoom
            return Step(time: raw.time, position: place, scale: frame.scale * zoom, rotation: frame.rotation)
        }
    }

    /// A weighted average over nearby frames.
    private static func smoothed(_ frames: [MotionTrack.Frame], seconds: Double) -> [MotionTrack.Frame] {
        // Turning past half a circle mustn't look like a jump back.
        var angles: [Double] = []
        for frame in frames {
            let last = angles.last ?? 0
            angles.append(frame.rotation + 360 * ((last - frame.rotation) / 360).rounded())
        }
        return frames.indices.map { index in
            var total = 0.0, x = 0.0, y = 0.0, size = 0.0, angle = 0.0
            for other in frames.indices {
                let distance = (frames[other].time - frames[index].time) / max(seconds, 0.001)
                guard abs(distance) < 3 else { continue }
                let weight = exp(-distance * distance / 2)
                total += weight
                x += weight * frames[other].x
                y += weight * frames[other].y
                size += weight * log(max(frames[other].scale, 1e-6))
                angle += weight * angles[other]
            }
            return MotionTrack.Frame(time: frames[index].time, x: x / total, y: y / total, scale: exp(size / total),
                                     rotation: angle / total)
        }
    }

    private static func zoomHidingEdges(_ fixes: [Affine], size: CGSize, center: Vec2) -> Double {
        let inverses = fixes.compactMap(\.inverse)
        /// Whether every corner of the frame shows part of the picture.
        func isCovered(_ zoom: Double) -> Bool {
            inverses.allSatisfy { inverse in
                [(0.0, 0.0), (1.0, 0.0), (0.0, 1.0), (1.0, 1.0)].allSatisfy { corner in
                    let place = Vec2(x: size.width * corner.0, y: size.height * corner.1)
                    let source = inverse.apply(center + (place - center) * (1 / zoom))
                    return source.x >= -0.01 && source.y >= -0.01 && source.x <= size.width + 0.01
                        && source.y <= size.height + 0.01
                }
            }
        }
        if isCovered(1) { return 1 }
        var low = 1.0, high = maxZoom
        guard isCovered(high) else { return high }
        for _ in 0..<20 {
            let middle = (low + high) / 2
            if isCovered(middle) { high = middle } else { low = middle }
        }
        return high
    }
}
