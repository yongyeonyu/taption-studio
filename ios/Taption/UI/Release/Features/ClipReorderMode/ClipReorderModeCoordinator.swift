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

struct ClipReorderDocumentSnapshot: Equatable {
    let documentIdentity: ClipReorderDocumentIdentity
    let timeline: NLETimelineEditSnapshot
    let subtitles: [SubtitleSegment]
    let subtitleSourceRevision: Int
    let subtitleAuthority: ClipReorderSubtitleAuthority
    let selectedSubtitleID: UUID?
    let playheadFrame: Int
}

struct ClipReorderThumbnailDescriptor: Identifiable, Equatable, Sendable {
    let id: String
    let displayName: String
    let sourceURL: URL?
    let sourceFrame: Int
    let fallbackSourceFrame: Int
    let aspectRatio: CGFloat
    let cacheIdentity: String
    let firstSubtitleText: String?

    init(
        clip: AISSProjectMappedClip,
        resolvedSourceURL: URL? = nil,
        firstSubtitleText: String? = nil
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
        if let effectiveSourceURL, effectiveSourceURL.isFileURL,
           let attributes = try? FileManager.default.attributesOfItem(
            atPath: effectiveSourceURL.path
           ) {
            fileRevision = [
                String((attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0),
                String((attributes[.size] as? NSNumber)?.uint64Value ?? 0)
            ].joined(separator: "|")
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
        self.firstSubtitleText = firstSubtitleText
    }
}

nonisolated enum ClipReorderFirstSubtitlePolicy {
    static func text(
        for clip: AISSProjectMappedClip,
        subtitles: [SubtitleSegment]
    ) -> String? {
        subtitles
            .lazy
            .filter { subtitle in
                !subtitle.isGap
                    && !subtitle.text.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    ).isEmpty
                    && subtitle.start < clip.timelineEnd
                    && subtitle.end > clip.timelineStart
            }
            .min { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.index != rhs.index { return lhs.index < rhs.index }
                return lhs.id.uuidString < rhs.id.uuidString
            }?
            .text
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
        revision: 0
    )

    let isActive: Bool
    let orderedThumbnails: [ClipReorderThumbnailDescriptor]
    let sourceClipIDs: [String]
    let activeClipID: String?
    let draggedClipID: String?
    let hasChanges: Bool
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

    private(set) var documentSnapshot: ClipReorderDocumentSnapshot?
    private(set) var expectedTimelineRevision: Int?
    private(set) var expectedSubtitleSourceRevision: Int?
    private var policySnapshot: NLEClipReorderModeEngineAdapter.Snapshot?
    private var thumbnailsByID: [String: ClipReorderThumbnailDescriptor] = [:]
    private let documentPreviewScheduler: ClipReorderDocumentPreviewScheduler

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
        resolvedSourceURLByClipID: [String: URL] = [:]
    ) -> Bool {
        guard !presentation.isActive else { return false }
        let orderedClips = clips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        guard let firstClip = orderedClips.first,
              orderedClips.allSatisfy({ clip in
                  clip.timelineTrackID == firstClip.timelineTrackID
                      && clip.timelineTrackType == firstClip.timelineTrackType
                      && clip.timelineTrackOrder == firstClip.timelineTrackOrder
              }) else {
            return false
        }
        guard let snapshot = NLEClipReorderModeEngineAdapter.begin(
            clipIDs: orderedClips.map(\.id)
        ), snapshot.canReorder else {
            return false
        }
        let descriptors = orderedClips.map { clip in
            ClipReorderThumbnailDescriptor(
                clip: clip,
                resolvedSourceURL: resolvedSourceURLByClipID[clip.id],
                firstSubtitleText: ClipReorderFirstSubtitlePolicy.text(
                    for: clip,
                    subtitles: documentSnapshot.subtitles
                )
            )
        }
        thumbnailsByID = Dictionary(uniqueKeysWithValues: descriptors.map { ($0.id, $0) })
        self.documentSnapshot = documentSnapshot
        expectedSubtitleSourceRevision = documentSnapshot.subtitleSourceRevision
        policySnapshot = snapshot
        let activeClipID = preferredClipID.flatMap { id in
            snapshot.orderedClipIDs.contains(id) ? id : nil
        } ?? snapshot.orderedClipIDs.first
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
        guard let snapshot = policySnapshot,
              snapshot.orderedClipIDs.contains(clipID) else {
            return false
        }
        guard presentation.activeClipID != clipID else {
            return true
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
        resolvedSourceURLByClipID: [String: URL]
    ) -> Bool {
        guard let snapshot = policySnapshot else { return false }
        let clipByID = Dictionary(
            clips.filter(\.isVideoTimelineClip).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let descriptors = snapshot.orderedClipIDs.compactMap { clipID in
            clipByID[clipID].map { clip in
                ClipReorderThumbnailDescriptor(
                    clip: clip,
                    resolvedSourceURL: resolvedSourceURLByClipID[clipID],
                    firstSubtitleText: documentSnapshot.flatMap { documentSnapshot in
                        ClipReorderFirstSubtitlePolicy.text(
                            for: clip,
                            subtitles: documentSnapshot.subtitles
                        )
                    }
                )
            }
        }
        guard descriptors.count == snapshot.orderedClipIDs.count,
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
    }

    @discardableResult
    func reset() -> Bool {
        guard policySnapshot?.reset() == true,
              let snapshot = policySnapshot else { return false }
        publish(
            snapshot: snapshot,
            activeClipID: presentation.activeClipID,
            draggedClipID: nil
        )
        return true
    }

    func scheduleDocumentPreview(_ apply: @escaping () -> Void) {
        guard presentation.isActive else { return }
        documentPreviewScheduler.schedule(apply)
    }

    func scheduleCurrentDocumentPreview(
        _ apply: @escaping (_ orderedClipIDs: [String], _ activeClipID: String) -> Void
    ) {
        guard presentation.isActive else { return }
        documentPreviewScheduler.schedule { [weak self] in
            guard let self,
                  let snapshot = self.policySnapshot,
                  self.presentation.isActive,
                  let activeClipID = self.presentation.activeClipID else {
                return
            }
            apply(snapshot.orderedClipIDs, activeClipID)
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
        documentPreviewScheduler.cancel()
        documentSnapshot = nil
        expectedTimelineRevision = nil
        expectedSubtitleSourceRevision = nil
        policySnapshot = nil
        thumbnailsByID.removeAll(keepingCapacity: true)
        presentation = .idle
    }

    private func publish(
        snapshot: NLEClipReorderModeEngineAdapter.Snapshot,
        activeClipID: String?,
        draggedClipID: String?
    ) {
        presentation = ClipReorderModePresentation(
            isActive: true,
            orderedThumbnails: snapshot.orderedClipIDs.compactMap { thumbnailsByID[$0] },
            sourceClipIDs: snapshot.sourceClipIDs,
            activeClipID: activeClipID,
            draggedClipID: draggedClipID,
            hasChanges: snapshot.hasChanges,
            revision: snapshot.revision
        )
    }

    private func applyMove(clipID: String, to targetIndex: Int) -> Bool {
        guard let expectedRevision = policySnapshot?.revision,
              policySnapshot?.move(
                clipID: clipID,
                to: targetIndex,
                expectedRevision: expectedRevision
              ) == true,
              let updated = policySnapshot else {
            return false
        }
        publish(snapshot: updated, activeClipID: clipID, draggedClipID: clipID)
        return true
    }
}
