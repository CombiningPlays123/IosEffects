import Foundation

/// Follows one small part of the picture by looking for the place that resembles it most.
struct PatchTracker: Sendable {
    /// Brightness around the tracked point, with its average removed and its contrast made even.
    private struct Patch {
        var halfWidth: Int
        var halfHeight: Int
        var values: [Float]

        /// `nil` when there's nothing to hold on to.
        init?(_ image: GrayImage, at center: Vec2, halfWidth: Int, halfHeight: Int, turnedBy turn: Affine = .identity) {
            self.halfWidth = halfWidth
            self.halfHeight = halfHeight
            values = []
            values.reserveCapacity((2 * halfWidth + 1) * (2 * halfHeight + 1))
            for y in -halfHeight...halfHeight {
                for x in -halfWidth...halfWidth {
                    let place = center + turn.turn(Vec2(x: Double(x), y: Double(y)))
                    values.append(image.sample(place.x, place.y))
                }
            }
            let mean = values.reduce(0, +) / Float(values.count)
            let size = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }.squareRoot()
            guard size > Float(values.count).squareRoot() * 0.75 else { return nil }
            values = values.map { ($0 - mean) / size }
        }

        /// Resemblance at a whole pixel: 1 is identical, 0 unrelated.
        func score(_ image: GrayImage, _ x: Int, _ y: Int) -> Float {
            guard x >= halfWidth, y >= halfHeight, x + halfWidth < image.width, y + halfHeight < image.height else {
                return -1
            }
            var sum: Float = 0, squares: Float = 0, product: Float = 0
            let columns = 2 * halfWidth + 1
            image.pixels.withUnsafeBufferPointer { pixels in
                values.withUnsafeBufferPointer { values in
                    for row in 0...(2 * halfHeight) {
                        let start = (y - halfHeight + row) * image.width + x - halfWidth
                        for column in 0..<columns {
                            let value = pixels[start + column]
                            sum += value
                            squares += value * value
                            product += value * values[row * columns + column]
                        }
                    }
                }
            }
            let spread = squares - sum * sum / Float(values.count)
            return spread > 1 ? product / spread.squareRoot() : 0
        }
    }

    /// Below this the match is a guess.
    static let lostScore = 0.5
    /// Below this the patch has changed enough to take a new look at it.
    private static let refreshScore = 0.88

    private(set) var position: Vec2
    private(set) var confidence = 1.0
    private let halfWidth: Int
    private let halfHeight: Int
    private let reach: Double
    private var patches: [Patch]

    /// Sizes are in pixels. `reach` is how far the point can move between two frames. `nil` on a featureless area.
    init?(_ image: ImagePyramid, at position: Vec2, width: Double, height: Double, reach: Double) {
        self.position = position
        self.reach = reach
        halfWidth = max(Int(width / 2), 4)
        halfHeight = max(Int(height / 2), 4)
        patches = Self.patches(image, at: position, halfWidth, halfHeight, reach: reach)
        if patches.isEmpty { return nil }
    }

    /// One patch for each level worth searching, full size first.
    private static func patches(_ image: ImagePyramid, at position: Vec2, _ halfWidth: Int, _ halfHeight: Int,
                                reach: Double, turnedBy turn: Affine = .identity) -> [Patch] {
        var result: [Patch] = []
        for (level, picture) in image.levels.enumerated() {
            let w = halfWidth >> level, h = halfHeight >> level
            // Small searches don't need smaller copies, and tiny patches match anywhere.
            guard level == 0 || (min(w, h) >= 4 && reach / Double(1 << level) >= 2),
                  let patch = Patch(picture, at: ImagePyramid.position(position, onLevel: level), halfWidth: w,
                                    halfHeight: h, turnedBy: turn) else { break }
            result.append(patch)
        }
        return result
    }

    /// Finds a spot of `reference` in another frame, allowing for how far the picture has turned and grown since.
    static func find(_ origin: Vec2, of reference: ImagePyramid, in image: ImagePyramid, motion: Affine, size: Double,
                     reach: Double) -> (position: Vec2, confidence: Double)? {
        guard let back = motion.inverse else { return nil }
        let half = max(Int(size / 2), 4)
        let patches = patches(reference, at: origin, half, half, reach: reach, turnedBy: back)
        guard !patches.isEmpty else { return nil }
        var tracker = PatchTracker(position: motion.apply(origin), half: half, reach: reach, patches: patches)
        return tracker.advance(to: image, refreshes: false) ? (tracker.position, tracker.confidence) : nil
    }

    private init(position: Vec2, half: Int, reach: Double, patches: [Patch]) {
        self.position = position
        halfWidth = half
        halfHeight = half
        self.reach = reach
        self.patches = patches
    }

    /// Finds the patch in the next frame, near where it was. Returns `false`, and stays put, when it's lost.
    mutating func advance(to image: ImagePyramid, refreshes: Bool = true) -> Bool {
        var level = min(patches.count, image.levels.count) - 1
        var center = ImagePyramid.position(position, onLevel: level)
        var radius = Int((reach / Double(1 << level)).rounded(.up))
        var found = (x: 0, y: 0, score: Float(-1))
        while true {
            found = Self.search(patches[level], image.levels[level], around: center, radius: radius)
            guard found.score > 0 else { return lose() }
            if level == 0 { break }
            level -= 1
            center = Vec2(x: (Double(found.x) + 0.5) * 2 - 0.5, y: (Double(found.y) + 0.5) * 2 - 0.5)
            radius = 2
        }
        confidence = Double(found.score)
        guard confidence >= Self.lostScore else { return lose() }
        position = refined(found, image.levels[0])
        if refreshes, confidence < Self.refreshScore {
            let fresh = Self.patches(image, at: position, halfWidth, halfHeight, reach: reach)
            if !fresh.isEmpty { patches = fresh }
        }
        return true
    }

    private mutating func lose() -> Bool {
        confidence = 0
        return false
    }

    private static func search(_ patch: Patch, _ image: GrayImage, around center: Vec2,
                               radius: Int) -> (x: Int, y: Int, score: Float) {
        let cx = Int(center.x.rounded()), cy = Int(center.y.rounded())
        var best = (x: cx, y: cy, score: Float(-1))
        for y in (cy - radius)...(cy + radius) {
            for x in (cx - radius)...(cx + radius) {
                let score = patch.score(image, x, y)
                if score > best.score { best = (x, y, score) }
            }
        }
        return best
    }

    /// The top of the curve through the best pixel and its neighbors.
    private func refined(_ best: (x: Int, y: Int, score: Float), _ image: GrayImage) -> Vec2 {
        func peak(_ before: Float, _ after: Float) -> Double {
            let bend = before - 2 * best.score + after
            guard before > -1, after > -1, bend < -1e-7 else { return 0 }
            return Double((before - after) / (2 * bend)).clamped(to: -0.5...0.5)
        }
        let patch = patches[0]
        let dx = peak(patch.score(image, best.x - 1, best.y), patch.score(image, best.x + 1, best.y))
        let dy = peak(patch.score(image, best.x, best.y - 1), patch.score(image, best.x, best.y + 1))
        return Vec2(x: Double(best.x) + dx, y: Double(best.y) + dy)
    }
}
