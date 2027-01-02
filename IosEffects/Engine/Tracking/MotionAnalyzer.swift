import Foundation

/// Runs a tracker through a video, away from the main thread.
struct MotionAnalyzer: Sendable {
    enum Direction: Sendable {
        case both, forward, backward
    }

    struct Request: Sendable {
        var kind: MotionTrack.Kind
        /// The tracked area in the starting frame, in the video's own pixels.
        var area: CGRect
        /// How far it can move between two frames, in the same pixels.
        var reach: Double
        /// Source seconds.
        var start: Double
        var range: ClosedRange<Double>
        var direction = Direction.both
    }

    enum Failure: LocalizedError {
        case unreadable, noDetail

        var errorDescription: String? {
            switch self {
            case .unreadable: "The video couldn’t be read."
            case .noDetail: "There’s too little detail there to follow. Try a corner or a spot with more contrast."
            }
        }
    }

    /// One kind of tracker or the other.
    private enum Tracker {
        case patch(PatchTracker)
        case region(RegionTracker)

        init?(_ kind: MotionTrack.Kind, _ image: ImagePyramid, area: CGRect, reach: Double) {
            switch kind {
            case .point:
                guard let tracker = PatchTracker(image, at: Vec2(x: area.midX, y: area.midY), width: area.width,
                                                 height: area.height, reach: reach) else { return nil }
                self = .patch(tracker)
            case .region, .camera:
                guard let tracker = RegionTracker(image, region: area, reach: reach) else { return nil }
                self = .region(tracker)
            }
        }

        /// The movement since the starting frame. `nil` when it's lost.
        mutating func advance(to image: ImagePyramid, origin: Vec2) -> (motion: Affine, confidence: Double)? {
            switch self {
            case .patch(var tracker):
                guard tracker.advance(to: image) else { return nil }
                self = .patch(tracker)
                let moved = tracker.position - origin
                return (.translation(moved.x, moved.y), tracker.confidence)
            case .region(var tracker):
                guard tracker.advance(to: image) else { return nil }
                self = .region(tracker)
                // Trackers count whole pixels; places are measured from their corners.
                return (.translation(0.5, 0.5) * tracker.motion * .translation(-0.5, -0.5), tracker.confidence)
            }
        }
    }

    /// Tracking gains little from more pixels than this.
    private static let maxSide = 960.0

    var url: URL
    var footage: FootageContent

    /// Tracks until the range ends, the target is lost or the task is cancelled. `progress` gets 0 to 1.
    func run(_ request: Request, progress: @escaping @Sendable (Double) -> Void) async throws -> MotionTrack {
        guard let reader = await VideoReader(url: url, maxSide: Self.maxSide) else { throw Failure.unreadable }
        let frameLength = 1 / max(footage.frameRate, 1)
        reader.start(at: request.start - 1.5 * frameLength)
        defer { reader.stop() }
        var first: (time: Double, image: GrayImage)?
        while let next = reader.next({ (time: $0.time, image: GrayImage($0)) }) {
            if first == nil || next.time <= request.start + 0.001 { first = next }
            if next.time > request.start - frameLength + 0.001 { break }
        }
        guard let first else { throw Failure.unreadable }

        // Everything below happens in the small frames' pixels.
        let shrink = Affine.scale(Double(first.image.width) / Double(footage.width),
                                  Double(first.image.height) / Double(footage.height))
        let corner = shrink.apply(Vec2(x: request.area.minX, y: request.area.minY))
        let area = CGRect(x: corner.x, y: corner.y, width: request.area.width * shrink.a,
                          height: request.area.height * shrink.d)
        let image = ImagePyramid(first.image)
        let reach = max(request.reach * max(shrink.a, shrink.d), 4)
        guard let tracker = Tracker(request.kind, image, area: area, reach: reach) else { throw Failure.noDetail }
        let origin = Vec2(x: area.midX, y: area.midY)
        var found: [(time: Double, motion: Affine, confidence: Double)] = [(first.time, .identity, 1)]

        let goesForward = request.direction != .backward, goesBack = request.direction != .forward
        let ahead = goesForward ? max(request.range.upperBound - first.time, 0) : 0
        let behind = goesBack ? max(first.time - request.range.lowerBound, 0) : 0
        let total = max(ahead + behind, 0.001)

        if goesForward {
            var tracker = tracker
            while !Task.isCancelled, let next = reader.next({ (time: $0.time, image: GrayImage($0)) }),
                  next.time < request.range.upperBound {
                guard next.time > first.time + 0.0001 else { continue }
                guard let step = tracker.advance(to: ImagePyramid(next.image), origin: origin) else { break }
                found.append((next.time, step.motion, step.confidence))
                progress(((next.time - first.time) / total).clamped(to: 0...1))
            }
        }
        if goesBack {
            var tracker = tracker, limit = first.time, isLost = false
            // Videos only play forward, so they're read a second at a time.
            while !Task.isCancelled, !isLost, limit > request.range.lowerBound + 0.0001 {
                let from = max(limit - 1, 0)
                reader.start(at: from)
                var chunk: [(time: Double, image: GrayImage)] = []
                while let next = reader.next({ (time: $0.time, image: GrayImage($0)) }), next.time < limit - 0.0001 {
                    if next.time >= request.range.lowerBound - frameLength { chunk.append(next) }
                }
                guard let earliest = chunk.first?.time else { break }
                for next in chunk.reversed() {
                    guard !Task.isCancelled,
                          let step = tracker.advance(to: ImagePyramid(next.image), origin: origin) else {
                        isLost = true
                        break
                    }
                    found.insert((next.time, step.motion, step.confidence), at: 0)
                    progress(((ahead + first.time - next.time) / total).clamped(to: 0...1))
                }
                limit = earliest
            }
        }
        try Task.checkCancellation()
        let grow = Affine.scale(1 / shrink.a, 1 / shrink.d), center = grow.apply(origin)
        return MotionTrack(name: "", kind: request.kind, origin: center, frames: found.map {
            MotionTrack.Frame(time: $0.time, motion: grow * $0.motion * shrink, origin: center, confidence: $0.confidence)
        })
    }
}
