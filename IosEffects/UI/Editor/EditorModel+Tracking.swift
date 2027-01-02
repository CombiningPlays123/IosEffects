import Foundation
import simd

/// A spot being chosen for tracking, in the layer's pixels.
struct TrackingSession: Equatable {
    var layerID: UUID
    var kind: MotionTrack.Kind
    var center: Vec2
    var size: Vec2
    /// How far beyond the box to look in the next frame.
    var reach: Double

    var box: CGRect { CGRect(x: center.x - size.x / 2, y: center.y - size.y / 2, width: size.x, height: size.y) }
}

enum TrackTarget: Equatable {
    case newNull
    case layer(UUID)
    /// A mask on the tracked layer.
    case mask(UUID)
}

extension EditorModel {
    // MARK: Importing

    /// Adds a video or picture as a layer that fits the frame, starting at the playhead.
    func importMedia(_ source: URL) async throws {
        let footage = try await MediaImporter.add(source, to: url)
        addFootage(footage, name: source.deletingPathExtension().lastPathComponent)
    }

    func addFootage(_ footage: FootageContent, name: String) {
        addLayer(.footage(footage), name: name, label: footage.kind == .video ? .teal : .green,
                 mergeKey: "import")
        guard let id = selectedLayerID else { return }
        let fit = min(Double(settings.width) / Double(footage.width), Double(settings.height) / Double(footage.height))
        // Part of adding the layer, so one undo takes back both.
        editLayer(id, "Add \(name)", mergeKey: "import") {
            $0.transform.scale = AnimatableProperty(Vec3(x: fit * 100, y: fit * 100, z: 100))
            guard footage.kind == .video else { return }
            $0.startTime = time
            $0.inPoint = time
            $0.outPoint = time + footage.duration
        }
        endGesture()
    }

    // MARK: Tracking

    func startTracking(_ kind: MotionTrack.Kind, on layer: Layer) {
        guard let footage = layer.footage, footage.kind == .video else { return }
        stop()
        drawing = nil
        endPathEditing()
        if !layer.isActive(at: time) { seek(to: layer.inPoint) }
        let width = Double(footage.width), height = Double(footage.height)
        let side = min(width, height) * (kind == .point ? 0.07 : 0.35)
        trackingSession = TrackingSession(layerID: layer.id, kind: kind, center: Vec2(x: width / 2, y: height / 2),
                                          size: Vec2(x: side, y: side), reach: min(width, height) * 0.06)
    }

    func cancelTracking() {
        trackingTask?.cancel()
        trackingTask = nil
        trackingProgress = nil
        trackingSession = nil
    }

    func track(_ direction: MotionAnalyzer.Direction) {
        guard let session = trackingSession else { return }
        analyze(session.layerID, kind: session.kind, area: session.box, reach: session.reach, start: time,
                direction: direction)
    }

    /// Follows the camera through the whole layer, then steadies it.
    func stabilize(_ layer: Layer, mode: Stabilizer.Mode) {
        guard let footage = layer.footage, footage.kind == .video else { return }
        stop()
        let frame = CGRect(x: 0, y: 0, width: footage.width, height: footage.height)
        analyze(layer.id, kind: .camera, area: frame, reach: Double(min(footage.width, footage.height)) * 0.06,
                start: layer.inPoint, direction: .forward, stabilizing: mode)
    }

    private func analyze(_ layerID: UUID, kind: MotionTrack.Kind, area: CGRect, reach: Double, start: Double,
                         direction: MotionAnalyzer.Direction, stabilizing mode: Stabilizer.Mode? = nil) {
        guard trackingTask == nil, let layer = composition.layer(layerID), let footage = layer.footage,
              layer.timeRemap == nil else { return }
        stop()
        let analyzer = MotionAnalyzer(url: MediaImporter.directory(in: url).appending(path: footage.fileName),
                                      footage: footage)
        let last = max(footage.duration, 0.001)
        let range = layer.layerTimeRange
        let low = range.lowerBound.clamped(to: 0...last)
        let request = MotionAnalyzer.Request(
            kind: kind, area: area, reach: reach, start: layer.sourceTime(at: start, geometry: geometry),
            range: low...max(range.upperBound.clamped(to: 0...last), low), direction: direction)
        trackingProgress = 0
        trackingTask = Task { [weak self] in
            let work = Task.detached(priority: .userInitiated) {
                try await analyzer.run(request) { progress in
                    Task { @MainActor in
                        // Late reports mustn't bring the progress bar back.
                        if self?.trackingProgress != nil { self?.trackingProgress = progress }
                    }
                }
            }
            let result = await withTaskCancellationHandler { await work.result } onCancel: { work.cancel() }
            guard let self, !Task.isCancelled else { return }
            trackingTask = nil
            trackingProgress = nil
            trackingSession = nil
            switch result {
            case .success(let track): add(track, to: layerID, stabilizing: mode)
            case .failure(let error): trackingError = error.localizedDescription
            }
        }
    }

    private func add(_ track: MotionTrack, to layerID: UUID, stabilizing mode: Stabilizer.Mode?) {
        guard track.frames.count > 1 else {
            trackingError = "The spot was lost right away. Try a bigger box, or one with more contrast."
            return
        }
        var track = track
        let count = (composition.layer(layerID)?.tracks.filter { $0.kind == track.kind }.count ?? 0) + 1
        switch track.kind {
        case .point: track.name = "Point \(count)"
        case .region: track.name = "Region \(count)"
        case .camera: track.name = "Camera"
        }
        editLayer(layerID, mode == nil ? "Track Motion" : "Stabilize", mergeKey: "track") {
            // One camera track per layer is enough.
            if let old = $0.tracks.first(where: { $0.kind == .camera }), track.kind == .camera {
                $0.effects.removeAll { $0.id == old.effectID }
                $0.tracks.removeAll { $0.id == old.id }
            }
            $0.tracks.append(track)
            if let mode { $0.applyStabilizer(track.id, mode: mode) }
        }
        endGesture()
        selectedLayerID = layerID
        inspectorTab = .motion
    }

    func applyStabilizer(_ trackID: UUID, on layerID: UUID, mode: Stabilizer.Mode) {
        editLayer(layerID, "Stabilize") { $0.applyStabilizer(trackID, mode: mode) }
    }

    func removeTrack(_ trackID: UUID, from layerID: UUID) {
        editLayer(layerID, "Remove Track") { layer in
            let effect = layer.tracks.first { $0.id == trackID }?.effectID
            layer.effects.removeAll { $0.id == effect }
            layer.tracks.removeAll { $0.id == trackID }
        }
    }

    /// Makes something follow a track.
    func applyTrack(_ trackID: UUID, of layerID: UUID, to target: TrackTarget, turns: Bool, grows: Bool) {
        guard let track = composition.layer(layerID)?.tracks.first(where: { $0.id == trackID }) else { return }
        var null: Layer?
        if target == .newNull {
            var layer = Layer(name: "\(track.name) Null", content: .null,
                              transform: LayerTransform(anchorPoint: .zero, position: .zero),
                              inPoint: 0, outPoint: settings.duration)
            layer.label = .gray
            null = layer
        }
        edit("Apply Track") { composition in
            if let null { composition.insert(null, above: layerID) }
            switch target {
            case .mask(let id): composition.follow(track, on: layerID, mask: id, now: time)
            case .layer(let id): composition.follow(track, on: layerID, with: id, now: time, turns: turns, grows: grows)
            case .newNull:
                if let null {
                    composition.follow(track, on: layerID, with: null.id, now: nil, turns: turns, grows: grows)
                }
            }
        }
        if let null { selectedLayerID = null.id }
    }
}
