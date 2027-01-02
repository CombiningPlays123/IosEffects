import Foundation

/// Follows how an area moves, turns and grows by tracking many points in it and ignoring those that disagree.
struct RegionTracker: Sendable {
    private static let columns = 7
    private static let rows = 6
    private static let patchSize = 17.0
    private static let fewestPoints = 4
    /// How far a point can stray from the shared movement, in pixels.
    private static let tolerance = 1.5

    /// From the first frame to the current one.
    private(set) var motion = Affine.identity
    private(set) var confidence = 1.0

    private let region: CGRect
    private let reach: Double
    /// Where each point is in the frame it was chosen in.
    private var points: [Vec2]
    /// The frame the points were chosen in.
    private var reference: ImagePyramid
    /// From the first frame to the one the points were chosen in, and from there to now.
    private var base = Affine.identity
    private var current = Affine.identity
    private var chosen: Int

    /// `nil` when the region has too little detail.
    init?(_ image: ImagePyramid, region: CGRect, reach: Double) {
        self.region = region
        self.reach = reach
        reference = image
        points = Self.choose(in: image, region: region, motion: .identity, reach: reach)
        chosen = points.count
        guard points.count >= Self.fewestPoints else { return nil }
    }

    /// Returns `false` when the region is lost.
    mutating func advance(to image: ImagePyramid) -> Bool {
        // Always looking back at the same frame keeps small errors from adding up.
        let found = points.compactMap { point in
            PatchTracker.find(point, of: reference, in: image, motion: current, size: Self.patchSize, reach: reach)
                .map { (from: point, to: $0.position, confidence: $0.confidence) }
        }
        guard let fit = Self.fit(found.map { ($0.from, $0.to) }) else {
            confidence = 0
            return false
        }
        // Points that follow something else would only get worse.
        let kept = found.filter { (fit.apply($0.from) - $0.to).length <= Self.tolerance * 2 }
        points = kept.map(\.from)
        current = fit
        motion = current * base
        confidence = kept.reduce(0) { $0 + $1.confidence } / Double(max(kept.count, 1))
        // Take a new look once too much has left the picture or changed.
        if points.count < max(chosen * 6 / 10, Self.fewestPoints + 2) || confidence < 0.8 {
            let fresh = Self.choose(in: image, region: region, motion: motion, reach: reach)
            if fresh.count > points.count || (confidence < 0.8 && fresh.count >= Self.fewestPoints) {
                reference = image
                points = fresh
                chosen = fresh.count
                base = motion
                current = .identity
            }
        }
        return true
    }

    // MARK: Choosing points

    /// The most distinct corner in each part of the region.
    private static func choose(in image: ImagePyramid, region: CGRect, motion: Affine, reach: Double) -> [Vec2] {
        let picture = image.levels[0]
        let margin = patchSize / 2 + 2
        let scale = (motion.a * motion.a + motion.b * motion.b).squareRoot()
        let center = motion.apply(Vec2(x: region.midX, y: region.midY))
        let moved = CGRect(x: center.x - region.width * scale / 2, y: center.y - region.height * scale / 2,
                           width: region.width * scale, height: region.height * scale)
        let limits = CGRect(x: margin, y: margin, width: Double(picture.width) - 2 * margin,
                            height: Double(picture.height) - 2 * margin)
        let area = moved.intersection(limits)
        guard !area.isNull, area.width >= 4, area.height >= 4 else { return [] }
        var corners: [(place: Vec2, strength: Float)] = []
        let cellWidth = area.width / Double(columns), cellHeight = area.height / Double(rows)
        for row in 0..<rows {
            for column in 0..<columns {
                let x0 = area.minX + Double(column) * cellWidth, y0 = area.minY + Double(row) * cellHeight
                var best: (place: Vec2, strength: Float)?
                for y in stride(from: Int(y0), to: Int(y0 + cellHeight) + 1, by: 3) {
                    for x in stride(from: Int(x0), to: Int(x0 + cellWidth) + 1, by: 3) {
                        let strength = cornerStrength(picture, x, y)
                        if strength > best?.strength ?? 0 { best = (Vec2(x: Double(x), y: Double(y)), strength) }
                    }
                }
                if let best { corners.append(best) }
            }
        }
        let strongest = corners.map(\.strength).max() ?? 0
        return corners.filter { $0.strength > max(strongest * 0.01, 4) }.map(\.place)
    }

    /// High only where brightness changes in two directions, so movement along an edge can't go unnoticed.
    private static func cornerStrength(_ image: GrayImage, _ x: Int, _ y: Int) -> Float {
        let reach = 3
        guard x > reach, y > reach, x + reach + 1 < image.width, y + reach + 1 < image.height else { return 0 }
        var xx: Float = 0, yy: Float = 0, xy: Float = 0
        image.pixels.withUnsafeBufferPointer { pixels in
            for row in (y - reach)...(y + reach) {
                for column in (x - reach)...(x + reach) {
                    let index = row * image.width + column
                    let dx = pixels[index + 1] - pixels[index - 1]
                    let dy = pixels[index + image.width] - pixels[index - image.width]
                    xx += dx * dx
                    yy += dy * dy
                    xy += dx * dy
                }
            }
        }
        let half = (xx + yy) / 2, difference = (xx - yy) / 2
        return (half - (difference * difference + xy * xy).squareRoot()) / 49
    }

    // MARK: Shared movement

    /// The move, turn and scale that most pairs agree on.
    static func fit(_ pairs: [(from: Vec2, to: Vec2)]) -> Affine? {
        guard pairs.count >= fewestPoints else { return nil }
        var best: [(from: Vec2, to: Vec2)] = []
        for i in pairs.indices {
            for j in pairs.indices.dropFirst(i + 1) where (pairs[i].from - pairs[j].from).length > 8 {
                guard let guess = leastSquares([pairs[i], pairs[j]]) else { continue }
                let agreeing = pairs.filter { (guess.apply($0.from) - $0.to).length < tolerance }
                if agreeing.count > best.count { best = agreeing }
            }
        }
        guard best.count >= fewestPoints, best.count * 5 >= pairs.count * 2 else { return nil }
        return leastSquares(best)
    }

    private static func leastSquares(_ pairs: [(from: Vec2, to: Vec2)]) -> Affine? {
        let count = Double(pairs.count)
        let from = pairs.reduce(Vec2.zero) { $0 + $1.from } * (1 / count)
        let to = pairs.reduce(Vec2.zero) { $0 + $1.to } * (1 / count)
        var along = 0.0, across = 0.0, size = 0.0
        for pair in pairs {
            let p = pair.from - from, q = pair.to - to
            along += p.x * q.x + p.y * q.y
            across += p.x * q.y - p.y * q.x
            size += p.x * p.x + p.y * p.y
        }
        guard size > 1e-9 else { return nil }
        let a = along / size, b = across / size
        let turned = Affine(a: a, b: b, c: -b, d: a)
        let offset = to - turned.apply(from)
        return Affine(a: a, b: b, c: -b, d: a, x: offset.x, y: offset.y)
    }
}
