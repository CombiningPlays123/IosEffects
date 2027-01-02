import Foundation
import Observation
import QuartzCore

/// Everything the editor's panels share: the open project, selection, playback and undo.
@MainActor
@Observable
final class EditorModel {
    enum Quality: Double, CaseIterable, Identifiable {
        case full = 1, half = 0.5, quarter = 0.25

        var id: Self { self }
        var title: String {
            switch self {
            case .full: "Full"
            case .half: "Half"
            case .quarter: "Quarter"
            }
        }
    }

    private(set) var project: Project
    /// Goes up with every change to the project, so views can tell frames apart cheaply.
    private(set) var revision = 0
    /// Open compositions, from the main one to the precomp being edited.
    private(set) var compositionPath: [UUID]
    private(set) var history = EditHistory()
    private(set) var time = 0.0
    private(set) var isPlaying = false
    /// Fraction finished while a RAM preview renders, otherwise `nil`.
    private(set) var previewProgress: Double?
    private(set) var saveError: String?

    var selectedLayerID: UUID?
    /// What the viewer's touches are drawing, if anything.
    var drawing: DrawingSession?
    /// The outline whose points can be moved in the viewer.
    var editedPath: PathReference?
    var selectedPathPoint: Int?
    /// The spot being chosen for tracking.
    var trackingSession: TrackingSession?
    /// Fraction finished while a video is analyzed, otherwise `nil`.
    var trackingProgress: Double?
    var trackingError: String?
    var selectedKeyframes: Set<KeyframeReference> = []
    /// While on, tapping keyframes adds to the selection.
    var isMultiSelecting = false
    var keyframeClipboard: [CopiedKeyframes] = []
    var showsGraph = false
    var graphMode = GraphMode.value
    var graphPropertyID: String?
    var snapsInGraph = true
    /// The property whose expression is being written.
    var expressionTarget: PropertyReference?
    var inspectorTab = InspectorTab.layer
    var isLooping = true
    /// Keeps Scale's proportions when one of its numbers changes.
    var linksScale = true
    var quality = Quality.half
    var showsGuides = false
    var showsTransparency = false

    @ObservationIgnored let renderer: Renderer?
    @ObservationIgnored let cache = FrameCache()
    @ObservationIgnored let url: URL
    @ObservationIgnored var trackingTask: Task<Void, Never>?
    @ObservationIgnored private let store: ProjectStore
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var playTask: Task<Void, Never>?
    @ObservationIgnored private var hasUnsavedChanges = false

    init(project: Project, url: URL, store: ProjectStore) {
        self.project = project
        self.url = url
        self.store = store
        compositionPath = [project.mainCompositionID]
        renderer = Renderer()
        renderer?.footage.directory = MediaImporter.directory(in: url)
    }

    // MARK: Reading

    var compositionID: UUID { compositionPath.last ?? project.mainCompositionID }

    var composition: Composition {
        project.composition(compositionID)
            ?? Composition(name: "Missing", settings: CompositionSettings(width: 1080, height: 1920))
    }

    var settings: CompositionSettings { composition.settings }
    var selectedLayer: Layer? { composition.layer(selectedLayerID) }
    var geometry: LayerGeometry { LayerGeometry(composition: composition, time: time) }
    var frameDuration: Double { 1 / settings.frameRate }
    var frameCount: Int { max(Int((settings.duration * settings.frameRate).rounded()), 1) }
    var currentFrame: Int { Timecode.frame(at: time, frameRate: settings.frameRate) }

    var frameKey: FrameCache.Key {
        FrameCache.Key(revision: revision, compositionID: compositionID, scale: quality.rawValue,
                       showsBackground: !showsTransparency)
    }

    func snap(_ time: Double) -> Double { (time * settings.frameRate).rounded() / settings.frameRate }

    // MARK: Editing

    /// Changes the open composition as one undo step. Edits sharing a `mergeKey` combine until `endGesture()`.
    func edit(_ name: String, mergeKey: String? = nil, _ change: (inout Composition) -> Void) {
        let id = compositionID
        editProject(name, mergeKey: mergeKey) { $0.updateComposition(id, change) }
    }

    func editProject(_ name: String, mergeKey: String? = nil, _ change: (inout Project) -> Void) {
        var updated = project
        change(&updated)
        guard updated != project else { return }
        history.record(EditCommand(name: name, before: project, after: updated, mergeKey: mergeKey))
        replaceProject(updated)
    }

    func editLayer(_ id: UUID, _ name: String, mergeKey: String? = nil, _ change: (inout Layer) -> Void) {
        edit(name, mergeKey: mergeKey) { $0.updateLayer(id, change) }
    }

    func endGesture() { history.endMerging() }

    func undo() {
        if let project = history.undo() { replaceProject(project) }
    }

    func redo() {
        if let project = history.redo() { replaceProject(project) }
    }

    private func replaceProject(_ updated: Project) {
        stop()
        project = updated
        revision += 1
        compositionPath = compositionPath.filter { updated.composition($0) != nil }
        if compositionPath.isEmpty { compositionPath = [updated.mainCompositionID] }
        if selectedLayer == nil { selectedLayerID = nil }
        pruneKeyframeSelection()
        scheduleSave()
    }

    // MARK: Layers

    func addLayer(_ content: LayerContent, name: String, label: LayerLabel, mergeKey: String? = nil) {
        let center = Vec3(x: Double(settings.width) / 2, y: Double(settings.height) / 2)
        var layer = Layer(name: name, content: content,
                          transform: LayerTransform(anchorPoint: .zero, position: center),
                          inPoint: 0, outPoint: settings.duration)
        layer.label = label
        layer.unpackShape()
        if content == .camera {
            let zoom = LayerGeometry.defaultZoom(width: settings.width)
            layer.cameraZoom = AnimatableProperty(zoom)
            layer.transform = LayerTransform(anchorPoint: center, position: Vec3(x: center.x, y: center.y, z: -zoom))
        } else if content != .null, let size = project.size(of: layer, in: composition) {
            let anchor = Vec3(x: size.width / 2, y: size.height / 2)
            layer.transform = LayerTransform(anchorPoint: anchor, position: center)
        }
        edit("Add \(name)", mergeKey: mergeKey) { $0.insert(layer, above: selectedLayerID) }
        selectedLayerID = layer.id
        // New text is there to be typed in.
        if layer.isText { inspectorTab = .text }
        if layer.isShape { inspectorTab = .shape }
    }

    /// Resizing content keeps an untouched anchor point in the middle.
    func setContent(_ content: LayerContent, of id: UUID, mergeKey: String? = "content") {
        guard let name = composition.layer(id)?.name else { return }
        editLayer(id, "Edit \(name)", mergeKey: mergeKey) { layer in
            let old = layer.content.intrinsicSize
            layer.content = content
            guard let old, let new = content.intrinsicSize, !layer.transform.anchorPoint.isAnimated else { return }
            let anchor = layer.transform.anchorPoint.baseValue
            if abs(anchor.x - old.width / 2) < 0.01, abs(anchor.y - old.height / 2) < 0.01 {
                layer.transform.anchorPoint.setValue(Vec3(x: new.width / 2, y: new.height / 2, z: anchor.z), at: 0)
            }
        }
    }

    func deleteLayer(_ id: UUID) {
        edit("Delete Layer") { $0.removeLayer(id) }
    }

    func duplicateLayer(_ id: UUID) {
        var copy: UUID?
        edit("Duplicate Layer") { copy = $0.duplicateLayer(id) }
        selectedLayerID = copy ?? selectedLayerID
    }

    func splitLayer(_ id: UUID) {
        var later: UUID?
        edit("Split Layer") { later = $0.splitLayer(id, at: time) }
        selectedLayerID = later ?? selectedLayerID
    }

    func precompose(_ id: UUID) {
        var outer: UUID?
        editProject("Pre-compose") { outer = $0.precompose(id, in: compositionID) }
        selectedLayerID = outer ?? selectedLayerID
    }

    func openComposition(_ id: UUID) {
        guard project.composition(id) != nil, !compositionPath.contains(id) else { return }
        show([UUID](compositionPath + [id]))
    }

    func closeComposition() {
        guard compositionPath.count > 1 else { return }
        show([UUID](compositionPath.dropLast()))
    }

    private func show(_ path: [UUID]) {
        stop()
        compositionPath = path
        selectedLayerID = nil
        selectedKeyframes = []
        drawing = nil
        cancelTracking()
        seek(to: 0)
    }

    // MARK: Playback

    func seek(to newTime: Double) {
        time = snap(newTime).clamped(to: 0...(Double(frameCount - 1) / settings.frameRate))
    }

    func step(by frames: Int) {
        stop()
        seek(to: Double(currentFrame + frames) / settings.frameRate)
    }

    func togglePlayback() {
        if isPlaying || previewProgress != nil { stop() } else { play() }
    }

    func stop() {
        playTask?.cancel()
        playTask = nil
        if isPlaying { isPlaying = false }
        if previewProgress != nil { previewProgress = nil }
    }

    /// Plays in real time, dropping frames that take too long to draw.
    func play(frames range: Range<Int>? = nil) {
        stop()
        let range = range ?? 0..<frameCount
        let rate = settings.frameRate
        var first = range.contains(currentFrame) && currentFrame < range.upperBound - 1
            ? currentFrame : range.lowerBound
        isPlaying = true
        playTask = Task { [weak self] in
            var started = CACurrentMediaTime()
            while !Task.isCancelled {
                guard let self else { return }
                let frame = first + Int((CACurrentMediaTime() - started) * rate)
                if frame < range.upperBound {
                    if frame != self.currentFrame { self.time = Double(frame) / rate }
                } else if self.isLooping {
                    first = range.lowerBound
                    started = CACurrentMediaTime()
                    self.time = Double(first) / rate
                } else {
                    self.stop()
                    return
                }
                // Checking twice per frame keeps timing even without spinning.
                try? await Task.sleep(for: .seconds(0.5 / rate))
            }
        }
    }

    /// Renders frames ahead of time until the comp ends or memory runs out, then plays what was rendered.
    func startPreview() {
        stop()
        guard let renderer else { return }
        let key = frameKey
        let start = currentFrame < frameCount - 1 ? currentFrame : 0
        let rate = settings.frameRate
        let project = project
        previewProgress = 0
        playTask = Task { [weak self] in
            var end = start
            while end < (self?.frameCount ?? 0), !Task.isCancelled {
                guard let self else { return }
                if self.cache.frame(end, for: key) == nil {
                    guard let buffer = renderer.queue.makeCommandBuffer(),
                          let texture = renderer.renderFrame(
                            of: key.compositionID, in: project, at: Double(end) / rate, scale: key.scale,
                            showsBackground: key.showsBackground, using: buffer) else { break }
                    buffer.commit()
                    await buffer.completed()
                    if Task.isCancelled { return }
                    guard self.cache.store(texture, frame: end, for: key) else { break }
                }
                end += 1
                self.previewProgress = Double(end - start) / Double(self.frameCount - start)
                await Task.yield()
            }
            guard !Task.isCancelled, let self else { return }
            self.previewProgress = nil
            if end > start + 1 {
                self.time = Double(start) / rate
                self.play(frames: start..<end)
            }
        }
    }

    // MARK: Saving

    private func scheduleSave() {
        hasUnsavedChanges = true
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { self?.saveNow() }
        }
    }

    func saveNow() {
        guard hasUnsavedChanges else { return }
        saveTask?.cancel()
        project.modifiedAt = Date()
        do {
            try store.save(project, to: url)
            hasUnsavedChanges = false
            saveError = nil
        } catch {
            saveError = error.localizedDescription
        }
    }

    func dismissSaveError() { saveError = nil }
}
