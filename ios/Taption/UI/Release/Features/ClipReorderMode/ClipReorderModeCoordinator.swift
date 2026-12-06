import Combine
import CoreGraphics
import Foundation

struct ClipReorderDocumentIdentity: Equatable {
    let loadedProjectURL: URL?
    let editableFinalTrackURL: URL?
    let selectedVideoURL: URL?
    let photoLibraryIdentifier: String?
}

enum ClipReorderSubtitleAuthority: Equatable {
    case visibleTimeline
    case sourceStructure
}

nonisolated struct ClipEditSubtitlePreviewRow: Equatable, Sendable {
    let text: String
    let startsNewGroup: Bool
    var subtitleID: UUID? = nil
}

nonisolated struct ClipReorderClipFocusPlan: Equatable, Sendable {
    let clipID: String
    let targetFrame: Int
    let subtitleID: UUID?

    static func resolve(
        clipID: String,
        clips: [AISSProjectMappedClip],
        subtitles: [SubtitleSegment],
        fps: Double
    ) -> Self? {
        guard let clip = clips.first(where: {
            $0.id == clipID && $0.isVideoTimelineClip
        }) else {
            return nil
        }
        let targetFrame = max(0, clip.timelineStartFrame)
        let eligibleSubtitles = subtitles.filter {
            !$0.isGap && !$0.isBlankSubtitle
        }
        return Self(
            clipID: clip.id,
            targetFrame: targetFrame,
            subtitleID: FrameClockSync.activeSegmentID(
                in: eligibleSubtitles,
                currentFrame: targetFrame,
                fps: fps
            )
        )
    }
}

struct ClipReorderDocumentSnapshot: Equatable {
    let documentIdentity: ClipReorderDocumentIdentity
    let timeline: NLETimelineEditSnapshot
    let subtitles: [SubtitleSegment]
    let subtitleSourceRevision: Int
    let subtitleAuthority: ClipReorderSubtitleAuthority
    let selectedSubtitleID: UUID?
    let playheadFrame: Int
    /// The retained waveform producer is immutable for the lifetime of Clip
    /// Edit. Keeping its identity and render revision in the entry snapshot
    /// prevents a later background reload from changing the source frame
    /// domain of an active permutation.
    let waveformSourceID: String?
    let waveformRevision: UInt64?
    let waveformCache: WaveformLowResolutionCache?
    let waveformSourceTotalFrames: Int?

    init(
        documentIdentity: ClipReorderDocumentIdentity,
        timeline: NLETimelineEditSnapshot,
        subtitles: [SubtitleSegment],
        subtitleSourceRevision: Int,
        subtitleAuthority: ClipReorderSubtitleAuthority,
        selectedSubtitleID: UUID?,
        playheadFrame: Int,
        waveformSourceID: String? = nil,
        waveformRevision: UInt64? = nil,
        waveformCache: WaveformLowResolutionCache? = nil,
        waveformSourceTotalFrames: Int? = nil
    ) {
        self.documentIdentity = documentIdentity
        self.timeline = timeline
        self.subtitles = subtitles
        self.subtitleSourceRevision = subtitleSourceRevision
        self.subtitleAuthority = subtitleAuthority
        self.selectedSubtitleID = selectedSubtitleID
        self.playheadFrame = playheadFrame
        self.waveformSourceID = waveformSourceID
        self.waveformRevision = waveformRevision
        self.waveformCache = waveformCache
        self.waveformSourceTotalFrames = waveformSourceTotalFrames
    }

    static func == (lhs: ClipReorderDocumentSnapshot, rhs: ClipReorderDocumentSnapshot) -> Bool {
        lhs.documentIdentity == rhs.documentIdentity
            && lhs.timeline == rhs.timeline
            && lhs.subtitles == rhs.subtitles
            && lhs.subtitleSourceRevision == rhs.subtitleSourceRevision
            && lhs.subtitleAuthority == rhs.subtitleAuthority
            && lhs.selectedSubtitleID == rhs.selectedSubtitleID
            && lhs.playheadFrame == rhs.playheadFrame
            && lhs.waveformSourceID == rhs.waveformSourceID
            && lhs.waveformRevision == rhs.waveformRevision
            && lhs.waveformSourceTotalFrames == rhs.waveformSourceTotalFrames
    }
}

struct ClipReorderThumbnailDescriptor: Identifiable, Equatable, Sendable {
    let id: String
    let displayName: String
    let sourceURL: URL?
    let sourceFrame: Int
    let fallbackSourceFrame: Int
    let aspectRatio: CGFloat
    let cacheIdentity: String
    let subtitleTexts: [String]
    let subtitleRows: [ClipEditSubtitlePreviewRow]

    init(
        clip: AISSProjectMappedClip,
        resolvedSourceURL: URL? = nil,
        subtitleTexts: [String] = [],
        subtitleRows: [ClipEditSubtitlePreviewRow]? = nil,
        fileRevisionByURL: inout [URL: String]
    ) {
        let effectiveSourceURL = resolvedSourceURL ?? clip.sourceURL
        id = clip.id
        displayName = clip.displayName
        sourceURL = effectiveSourceURL
        let sourceCount = max(0, clip.sourceEndFrame - clip.sourceStartFrame)
        sourceFrame = clip.sourceStartFrame + (sourceCount / 2)
        fallbackSourceFrame = clip.sourceStartFrame
        aspectRatio = clip.sourceSize.flatMap {
            ClipReorderThumbnailLayoutPolicy.aspectRatio(
                width: $0.width,
                height: $0.height
            )
        } ?? ClipReorderThumbnailLayoutPolicy.fallbackAspectRatio
        let fileRevision: String
        if let effectiveSourceURL {
            if let cached = fileRevisionByURL[effectiveSourceURL] {
                fileRevision = cached
            } else {
                fileRevision = Self.fileRevision(for: effectiveSourceURL)
                fileRevisionByURL[effectiveSourceURL] = fileRevision
            }
        } else {
            fileRevision = "immutable"
        }
        cacheIdentity = [
            clip.id,
            clip.sourceInstanceID,
            effectiveSourceURL?.absoluteString ?? "missing",
            fileRevision,
            String(clip.sourceStartFrame),
            String(clip.sourceEndFrame),
            String(format: "%.4f", aspectRatio)
        ].joined(separator: "|")
        let resolvedSubtitleRows = subtitleRows ?? subtitleTexts.map {
            ClipEditSubtitlePreviewRow(text: $0, startsNewGroup: false)
        }
        self.subtitleRows = resolvedSubtitleRows
        self.subtitleTexts = resolvedSubtitleRows.map(\.text)
    }

    init(
        clip: AISSProjectMappedClip,
        resolvedSourceURL: URL? = nil,
        subtitleTexts: [String] = [],
        subtitleRows: [ClipEditSubtitlePreviewRow]? = nil
    ) {
        var fileRevisionByURL: [URL: String] = [:]
        self.init(
            clip: clip,
            resolvedSourceURL: resolvedSourceURL,
            subtitleTexts: subtitleTexts,
            subtitleRows: subtitleRows,
            fileRevisionByURL: &fileRevisionByURL
        )
    }

    /// Clips of one source share a file, so a batch stats each URL once.
    private static func fileRevision(for url: URL) -> String {
        guard url.isFileURL,
              let attributes = try? FileManager.default.attributesOfItem(
                atPath: url.path
              ) else {
            return "immutable"
        }
        return [
            String((attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0),
            String((attributes[.size] as? NSNumber)?.uint64Value ?? 0)
        ].joined(separator: "|")
    }
}

nonisolated enum ClipEditSubtitlePreviewPolicy {
    static func rowsByClipID(
        clips: [AISSProjectMappedClip],
        subtitles: [SubtitleSegment]
    ) -> [String: [ClipEditSubtitlePreviewRow]] {
        let orderedClips = clips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        guard !orderedClips.isEmpty else { return [:] }
        let orderedSubtitles = subtitles.filter { subtitle in
            !subtitle.isGap
                && !subtitle.text.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty
        }.sorted { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            if lhs.index != rhs.index { return lhs.index < rhs.index }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        var output: [String: [ClipEditSubtitlePreviewRow]] = [:]
        output.reserveCapacity(orderedClips.count)
        var previousSubtitleByClipID: [String: SubtitleSegment] = [:]
        var firstCandidateClipIndex = 0
        for subtitle in orderedSubtitles {
            while firstCandidateClipIndex < orderedClips.count,
                  orderedClips[firstCandidateClipIndex].timelineEnd <= subtitle.start {
                firstCandidateClipIndex += 1
            }
            var clipIndex = firstCandidateClipIndex
            while clipIndex < orderedClips.count {
                let clip = orderedClips[clipIndex]
                guard clip.timelineStart < subtitle.end else { break }
                if subtitle.start < clip.timelineEnd,
                   subtitle.end > clip.timelineStart {
                    let startsNewGroup = previousSubtitleByClipID[clip.id].map {
                        subtitle.start > $0.end
                    } ?? false
                    output[clip.id, default: []].append(
                        ClipEditSubtitlePreviewRow(
                            text: subtitle.text,
                            startsNewGroup: startsNewGroup,
                            subtitleID: subtitle.id
                        )
                    )
                    previousSubtitleByClipID[clip.id] = subtitle
                }
                clipIndex += 1
            }
        }
        return output
    }

    static func textsByClipID(
        clips: [AISSProjectMappedClip],
        subtitles: [SubtitleSegment]
    ) -> [String: [String]] {
        rowsByClipID(clips: clips, subtitles: subtitles).mapValues {
            $0.map(\.text)
        }
    }

    static func texts(
        for clip: AISSProjectMappedClip,
        subtitles: [SubtitleSegment]
    ) -> [String] {
        textsByClipID(clips: [clip], subtitles: subtitles)[clip.id] ?? []
    }
}

struct ClipReorderModePresentation: Equatable {
    static let idle = ClipReorderModePresentation(
        isActive: false,
        orderedThumbnails: [],
        sourceClipIDs: [],
        activeClipID: nil,
        draggedClipID: nil,
        hasChanges: false,
        canDeleteSelection: false,
        revision: 0
    )

    let isActive: Bool
    let orderedThumbnails: [ClipReorderThumbnailDescriptor]
    let sourceClipIDs: [String]
    let activeClipID: String?
    let draggedClipID: String?
    let hasChanges: Bool
    let canDeleteSelection: Bool
    let revision: Int
}

/// Coalesces the potentially whole-document clip/subtitle preview to the
/// scene's display cadence. The thumbnail permutation itself is still
/// published synchronously by `ClipReorderModeCoordinator.move`, so a 240 Hz
/// pointer stream never waits for subtitle remapping or player work. At most
/// the newest order is consumed on a 120 Hz display tick.
@MainActor
final class ClipReorderDocumentPreviewScheduler: SceneDisplayRefreshClient {
    private var refreshCoordinator: SceneDisplayRefreshCoordinator?
    private var hasRefreshLease = false
    private var pendingApply: (() -> Void)?

    init(refreshCoordinator: SceneDisplayRefreshCoordinator? = nil) {
        self.refreshCoordinator = refreshCoordinator
    }

    func schedule(_ apply: @escaping () -> Void) {
        pendingApply = apply
        guard !hasRefreshLease else { return }
        let coordinator = refreshCoordinator
            ?? SceneDisplayRefreshCoordinatorRegistry.shared.coordinator(
                for: .current
            )
        refreshCoordinator = coordinator
        coordinator.acquireContinuousLease(
            reason: .timelineDragPreview,
            client: self
        )
        hasRefreshLease = true
    }

    @discardableResult
    func flush() -> Bool {
        guard let apply = pendingApply else {
            stop()
            return false
        }
        pendingApply = nil
        stop()
        apply()
        return true
    }

    func cancel() {
        pendingApply = nil
        stop()
    }

    func sceneDisplayRefreshDidTick(_ tick: SceneDisplayRefreshTick) {
        _ = tick
        _ = flush()
    }

    private func stop() {
        guard hasRefreshLease else { return }
        refreshCoordinator?.releaseLease(self)
        hasRefreshLease = false
    }
}

@MainActor
final class ClipReorderModeCoordinator: ObservableObject {
    @Published private(set) var presentation: ClipReorderModePresentation = .idle
    @Published private(set) var navigationRevision: UInt64 = 0
    let navigationTargets = PassthroughSubject<String, Never>()

    private(set) var documentSnapshot: ClipReorderDocumentSnapshot?
    private(set) var expectedTimelineRevision: Int?
    private(set) var expectedSubtitleSourceRevision: Int?
    private(set) var usedProjectionCache = false
    /// LAYDRG1205: whether this session ever applied a move. A lift that
    /// never moved closes without restoring a document it did not touch.
    private(set) var didApplyMove = false
    private var policySnapshot: NLEClipEditSessionEngineAdapter.Snapshot?
    private var thumbnailsByID: [String: ClipReorderThumbnailDescriptor] = [:]
    /// Hidden clips (FEAT-027) the session carries but never presents.
    private var hiddenClipIDs: Set<String> = []
    private let documentPreviewScheduler: ClipReorderDocumentPreviewScheduler
    private let presentationLatencyRecorder = ClipReorderLatencyRecorder()
    private var selectionSubscription: AnyCancellable?
    private var frameSubscription: AnyCancellable?

    /// Observe navigation without seeking back into its source. Combine delivers
    /// the new selection inside the model's input callback, not on a later tick.
    func followSelection(from model: ContentViewModel) {
        selectionSubscription = model.$selectedNLEClipID
            .compactMap { $0 }
            .sink { [weak self] clipID in
                guard let self, self.presentation.draggedClipID == nil else { return }
                _ = self.select(clipID: clipID)
            }
        frameSubscription = Publishers.Merge(
            model.$videoState.map(\.currentFrame),
            model.playTimePublisher.map(\.currentFrame)
        )
            .filter { [weak model] _ in
                guard let model else { return false }
                return !model.isPlaying && !model.playbackController.isPlaying
            }
            .removeDuplicates()
            .sink { [weak self, weak model] frame in
                guard let self, let model,
                      self.presentation.draggedClipID == nil,
                      let clipID = model.syncedNLEClipID(at: frame),
                      self.presentation.activeClipID != clipID else { return }
                _ = self.select(clipID: clipID)
            }
    }

    init(
        documentPreviewScheduler: ClipReorderDocumentPreviewScheduler? = nil
    ) {
        self.documentPreviewScheduler = documentPreviewScheduler
            ?? ClipReorderDocumentPreviewScheduler()
    }

    @discardableResult
    func begin(
        documentSnapshot: ClipReorderDocumentSnapshot,
        clips: [AISSProjectMappedClip],
        preferredClipID: String?,
        resolvedSourceURLByClipID: [String: URL] = [:],
        projectionCache: NLEClipEditSessionEngineAdapter.ProjectionCache? = nil,
        presentationSubtitles: [SubtitleSegment]? = nil,
        speechTimelineAnalysis: SpeechTimelineAnalysis? = nil,
        expectedTimelineRevision: Int? = nil
    ) -> Bool {
        guard !presentation.isActive else { return false }
        presentationLatencyRecorder.begin()
        // FEAT-027: a hidden clip stays in the session's permutation so its
        // hole travels with the order, but it is never a thumbnail.
        let sessionHiddenClipIDs = Set(
            documentSnapshot.timeline.nleTimelineClips
                .filter { $0.isVideoTimelineClip && $0.isDeleted }
                .map(\.id)
        )
        let orderedClips = clips
            .filter { $0.isVideoTimelineClip && !$0.isDeleted }
            .filter { !sessionHiddenClipIDs.contains($0.id) }
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        guard sessionHiddenClipIDs.isEmpty || orderedClips.count > 1 else {
            return false
        }
        let sessionPreferredClipID = sessionHiddenClipIDs.isEmpty
            ? preferredClipID
            : preferredClipID.flatMap { sessionHiddenClipIDs.contains($0) ? nil : $0 }
                ?? orderedClips.first?.id
        guard let firstClip = orderedClips.first,
              orderedClips.allSatisfy({ clip in
                  clip.timelineTrackID == firstClip.timelineTrackID
                      && clip.timelineTrackType == firstClip.timelineTrackType
                      && clip.timelineTrackOrder == firstClip.timelineTrackOrder
              }) else {
            return false
        }
        guard let snapshot = NLEClipEditSessionEngineAdapter.begin(
            clips: documentSnapshot.timeline.nleTimelineClips,
            subtitles: documentSnapshot.subtitles,
            transitions: documentSnapshot.timeline.nleClipTransitions,
            transitionDetails: documentSnapshot.timeline.nleClipTransitionDetails,
            selectedClipID: sessionPreferredClipID,
            timelineFPS: documentSnapshot.timeline.nleTimelinePrimaryFPS,
            projectionCache: projectionCache,
            speechTimelineAnalysis: speechTimelineAnalysis,
            vadSpeechRanges: documentSnapshot.timeline.waveformSpeechRanges
        ), snapshot.canReorder else {
            return false
        }
        let subtitleRowsByClipID = ClipEditSubtitlePreviewPolicy.rowsByClipID(
            clips: orderedClips,
            subtitles: presentationSubtitles ?? documentSnapshot.subtitles
        )
        var fileRevisionByURL: [URL: String] = [:]
        let descriptors = orderedClips.map { clip in
            ClipReorderThumbnailDescriptor(
                clip: clip,
                resolvedSourceURL: resolvedSourceURLByClipID[clip.id],
                subtitleRows: subtitleRowsByClipID[clip.id] ?? [],
                fileRevisionByURL: &fileRevisionByURL
            )
        }
        thumbnailsByID = Dictionary(uniqueKeysWithValues: descriptors.map { ($0.id, $0) })
        self.documentSnapshot = documentSnapshot
        didApplyMove = false
        hiddenClipIDs = sessionHiddenClipIDs
        self.expectedTimelineRevision = expectedTimelineRevision
        expectedSubtitleSourceRevision = documentSnapshot.subtitleSourceRevision
        policySnapshot = snapshot
        usedProjectionCache = snapshot.usedProjectionCache
        let activeClipID = snapshot.selectedClipID
        publish(snapshot: snapshot, activeClipID: activeClipID, draggedClipID: nil)
        return true
    }

    @discardableResult
    func move(clipID: String, to targetIndex: Int) -> [String]? {
        guard applyMove(clipID: clipID, to: targetIndex) else { return nil }
        return policySnapshot?.orderedClipIDs
    }

    /// Allocation-minimized entry point for the live pointer path. The current
    /// permutation is read only on the coalesced display tick instead of being
    /// returned and retained by every input callback.
    @discardableResult
    func moveForLivePreview(clipID: String, to targetIndex: Int) -> Bool {
        applyMove(clipID: clipID, to: targetIndex)
    }

    @discardableResult
    func select(clipID: String) -> Bool {
        guard let current = policySnapshot,
              current.orderedClipIDs.contains(clipID) else {
            return false
        }
        navigationRevision &+= 1
        guard current.selectedClipID != clipID else {
            navigationTargets.send(clipID)
            return true
        }
        guard policySnapshot?.select(clipID: clipID) == true,
              let snapshot = policySnapshot else {
            return false
        }
        publish(snapshot: snapshot, activeClipID: clipID, draggedClipID: nil)
        return true
    }

    func recordExpectedTimelineRevision(_ revision: Int) {
        guard presentation.isActive else { return }
        expectedTimelineRevision = revision
    }

    func recordExpectedSubtitleSourceRevision(_ revision: Int) {
        guard presentation.isActive else { return }
        expectedSubtitleSourceRevision = revision
    }

    func hasDocumentConflict(
        currentDocumentIdentity: ClipReorderDocumentIdentity,
        timelineRevision: Int,
        subtitleSourceRevision: Int
    ) -> Bool {
        guard presentation.isActive, let documentSnapshot else { return true }
        if documentSnapshot.documentIdentity != currentDocumentIdentity {
            return true
        }
        if let expectedTimelineRevision,
           expectedTimelineRevision != timelineRevision {
            return true
        }
        if let expectedSubtitleSourceRevision,
           expectedSubtitleSourceRevision != subtitleSourceRevision {
            return true
        }
        return false
    }

    @discardableResult
    func refreshThumbnails(
        clips: [AISSProjectMappedClip],
        resolvedSourceURLByClipID: [String: URL],
        presentationSubtitles: [SubtitleSegment]? = nil
    ) -> Bool {
        guard let snapshot = policySnapshot else { return false }
        let clipByID = Dictionary(
            clips.filter(\.isVideoTimelineClip).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let subtitleRowsByClipID = documentSnapshot.map { documentSnapshot in
            ClipEditSubtitlePreviewPolicy.rowsByClipID(
                clips: clips,
                subtitles: presentationSubtitles ?? documentSnapshot.subtitles
            )
        } ?? [:]
        var fileRevisionByURL: [URL: String] = [:]
        let presentedClipIDs = hiddenClipIDs.isEmpty
            ? snapshot.orderedClipIDs
            : snapshot.orderedClipIDs.filter { !hiddenClipIDs.contains($0) }
        let descriptors = presentedClipIDs.compactMap { clipID in
            clipByID[clipID].map { clip in
                ClipReorderThumbnailDescriptor(
                    clip: clip,
                    resolvedSourceURL: resolvedSourceURLByClipID[clipID],
                    subtitleRows: subtitleRowsByClipID[clipID] ?? [],
                    fileRevisionByURL: &fileRevisionByURL
                )
            }
        }
        guard descriptors.count == presentedClipIDs.count,
              descriptors != presentation.orderedThumbnails else {
            return false
        }
        thumbnailsByID = Dictionary(uniqueKeysWithValues: descriptors.map { ($0.id, $0) })
        publish(
            snapshot: snapshot,
            activeClipID: presentation.activeClipID,
            draggedClipID: presentation.draggedClipID
        )
        return true
    }

    func endDrag() {
        guard let snapshot = policySnapshot else { return }
        publish(
            snapshot: snapshot,
            activeClipID: presentation.activeClipID,
            draggedClipID: nil
        )
        logPresentationLatencyIfNeeded()
    }

    @discardableResult
    func reset() -> NLEClipEditSessionEngineAdapter.PreviewPlan? {
        guard let plan = policySnapshot?.reset(),
              let snapshot = policySnapshot else { return nil }
        publish(
            snapshot: snapshot,
            activeClipID: snapshot.selectedClipID,
            draggedClipID: nil
        )
        return plan
    }

    func stageDeleteSelected() -> NLEClipEditSessionEngineAdapter.PreviewPlan? {
        guard let plan = policySnapshot?.stageDeleteSelected(),
              let snapshot = policySnapshot else { return nil }
        thumbnailsByID = thumbnailsByID.filter { snapshot.orderedClipIDs.contains($0.key) }
        publish(
            snapshot: snapshot,
            activeClipID: snapshot.selectedClipID,
            draggedClipID: nil
        )
        return plan
    }

    func scheduleDocumentPreview(_ apply: @escaping () -> Void) {
        guard presentation.isActive else { return }
        documentPreviewScheduler.schedule(apply)
    }

    func scheduleCurrentDocumentOrderPreview(
        _ apply: @escaping (_ orderedClipIDs: [String], _ activeClipID: String?) -> Void
    ) {
        guard presentation.isActive else { return }
        documentPreviewScheduler.schedule { [weak self] in
            guard let self,
                  let snapshot = self.policySnapshot,
                  self.presentation.isActive else {
                return
            }
            let startedUptime = ProcessInfo.processInfo.systemUptime
            apply(snapshot.orderedClipIDs, snapshot.selectedClipID)
            self.presentationLatencyRecorder.record(
                milliseconds: (
                    ProcessInfo.processInfo.systemUptime - startedUptime
                ) * 1_000
            )
        }
    }

    @discardableResult
    func flushScheduledDocumentPreview() -> Bool {
        documentPreviewScheduler.flush()
    }

    func cancelScheduledDocumentPreview() {
        documentPreviewScheduler.cancel()
    }

    func finish() {
        selectionSubscription = nil
        frameSubscription = nil
        documentPreviewScheduler.cancel()
        documentSnapshot = nil
        didApplyMove = false
        hiddenClipIDs.removeAll()
        expectedTimelineRevision = nil
        expectedSubtitleSourceRevision = nil
        usedProjectionCache = false
        policySnapshot = nil
        thumbnailsByID.removeAll(keepingCapacity: true)
        presentation = .idle
    }

    private func publish(
        snapshot: NLEClipEditSessionEngineAdapter.Snapshot,
        activeClipID: String?,
        draggedClipID: String?
    ) {
        let previousActiveClipID = presentation.activeClipID
        presentation = ClipReorderModePresentation(
            isActive: true,
            orderedThumbnails: snapshot.orderedClipIDs.compactMap { thumbnailsByID[$0] },
            sourceClipIDs: hiddenClipIDs.isEmpty
                ? snapshot.sourceClipIDs
                : snapshot.sourceClipIDs.filter { !hiddenClipIDs.contains($0) },
            activeClipID: activeClipID,
            draggedClipID: draggedClipID,
            hasChanges: snapshot.hasChanges,
            canDeleteSelection: snapshot.canDeleteSelection && draggedClipID == nil,
            revision: snapshot.revision
        )
        if let activeClipID, activeClipID != previousActiveClipID {
            navigationTargets.send(activeClipID)
        }
    }

    /// The thumbnails are the visible clips only, so a thumbnail index has to
    /// be turned into the session's index, which still counts hidden clips.
    /// The target is the slot of the visible clip currently at that index.
    private func sessionTargetIndex(forThumbnailIndex targetIndex: Int) -> Int? {
        guard !hiddenClipIDs.isEmpty else { return targetIndex }
        guard let orderedClipIDs = policySnapshot?.orderedClipIDs else { return nil }
        var visibleIndex = 0
        for (index, clipID) in orderedClipIDs.enumerated()
        where !hiddenClipIDs.contains(clipID) {
            if visibleIndex == targetIndex { return index }
            visibleIndex += 1
        }
        return nil
    }

    private func applyMove(clipID: String, to thumbnailIndex: Int) -> Bool {
        guard !hiddenClipIDs.contains(clipID),
              let targetIndex = sessionTargetIndex(forThumbnailIndex: thumbnailIndex),
              policySnapshot?.move(
                clipID: clipID,
                to: targetIndex
              ) == true,
              let updated = policySnapshot else {
            return false
        }
        didApplyMove = true
        publish(snapshot: updated, activeClipID: clipID, draggedClipID: clipID)
        return true
    }

    private func logPresentationLatencyIfNeeded() {
        let latency = presentationLatencyRecorder.finish()
        guard latency.sampleCount > 0 else { return }
        Task.detached(priority: .utility) {
            let budget = InteractionFrameBudgetPolicy.visiblePresentationMilliseconds
            AutomationLogger.shared.log(
                "nle_clip_edit_presentation_latency",
                fields: [
                    "sample_count": .int(latency.sampleCount),
                    "retained_sample_count": .int(latency.retainedSampleCount),
                    "p50_ms": .double(latency.p50Milliseconds),
                    "p95_ms": .double(latency.p95Milliseconds),
                    "max_ms": .double(latency.maximumMilliseconds),
                    "budget_ms": .double(budget),
                    "status": .string(
                        latency.p95Milliseconds <= budget
                            && latency.maximumMilliseconds <= budget
                            ? "ok"
                            : "over_budget"
                    )
                ]
            )
        }
    }
}

extension ClipReorderModeCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \ClipReorderModeCoordinator.presentation,
            \ClipReorderModeCoordinator._presentation,
            \ClipReorderModeCoordinator.navigationRevision,
            \ClipReorderModeCoordinator._navigationRevision
        ]
    }
}
