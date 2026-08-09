import Combine
import QuartzCore
import UIKit

/// The retained subtitle-editor surface owns the pixels during row movement.
/// This protocol keeps the movement state machine independent from the UIKit
/// renderer while still allowing every gesture sample to publish visible state
/// synchronously before the input callback returns.
@MainActor
protocol SubtitleEditorRowReorderPreviewHost: AnyObject {
    var subtitleEditorRowReorderViewportHeight: CGFloat { get }

    func subtitleEditorRowReorderTargetID(atViewportY viewportY: CGFloat) -> UUID?

    func presentSubtitleEditorRowReorder(
        rows: [SubtitleSegment],
        sourceTargetIDs: [UUID],
        movingID: UUID,
        targetID: UUID,
        affectedIDs: Set<UUID>
    )

    func endSubtitleEditorRowReorderPresentation(
        canonicalRows: [SubtitleSegment]?
    )
}

nonisolated struct SubtitleEditorRowReorderPreview: Equatable, Sendable {
    let allRows: [SubtitleSegment]
    let visibleRows: [SubtitleSegment]
    let movingID: UUID
    let targetID: UUID
    let affectedIDs: Set<UUID>
}

/// Builds the editor-only reorder projection. Canonical subtitle data is never
/// written here: real rows move into the existing time slots, synthetic silence
/// rows are regenerated from those transient timings, and the timeline receives
/// no mutation until the coordinator's release callback commits once.
@MainActor
enum SubtitleEditorRowReorderPreviewPolicy {
    static func initial(
        allRows: [SubtitleSegment],
        visibleRowIDs: Set<UUID>,
        movingID: UUID
    ) -> SubtitleEditorRowReorderPreview? {
        guard allRows.contains(where: { $0.id == movingID && !$0.isGap }) else {
            return nil
        }
        return SubtitleEditorRowReorderPreview(
            allRows: allRows,
            visibleRows: allRows.filter { visibleRowIDs.contains($0.id) },
            movingID: movingID,
            targetID: movingID,
            affectedIDs: [movingID]
        )
    }

    static func resolve(
        allRows: [SubtitleSegment],
        visibleRowIDs: Set<UUID>,
        movingID: UUID,
        targetID: UUID,
        fps: Double
    ) -> SubtitleEditorRowReorderPreview? {
        if movingID == targetID {
            return initial(
                allRows: allRows,
                visibleRowIDs: visibleRowIDs,
                movingID: movingID
            )
        }

        let realRows = allRows.filter { !$0.isGap }
        guard let resolution = SubtitleEditorRowReorderPolicy.resolve(
            subtitles: realRows,
            movingID: movingID,
            targetID: targetID,
            fps: fps
        ) else {
            return nil
        }

        let duration = allRows.lazy.map(\.end).max() ?? 0
        let projectedRows = SubtitleTimelineRows.rows(
            for: resolution.subtitles,
            duration: duration,
            fps: fps,
            includeLeading: allRows.first?.isGap == true,
            includeTrailing: allRows.last?.isGap == true,
            assumeSortedByStartTime: true
        )
        let visibleRealRowIDs = visibleRowIDs.intersection(
            Set(realRows.map(\.id))
        )
        let includesSyntheticRows = allRows.contains { row in
            row.isGap && visibleRowIDs.contains(row.id)
        }

        let affectedIDs = Set(
            resolution.subtitles[resolution.affectedRange].map(\.id)
        )
        return SubtitleEditorRowReorderPreview(
            allRows: projectedRows,
            visibleRows: projectedRows.filter { row in
                row.isGap ? includesSyntheticRows : visibleRealRowIDs.contains(row.id)
            },
            movingID: movingID,
            targetID: targetID,
            affectedIDs: affectedIDs
        )
    }
}

/// Auto-scroll is deliberately edge-only. The list is stationary everywhere
/// else, then accelerates linearly inside the narrow top or bottom band.
nonisolated enum SubtitleEditorRowReorderEdgeScrollPolicy {
    static let activationInset: CGFloat = 30
    static let maximumPointsPerSecond: CGFloat = 520

    static func velocity(
        viewportY: CGFloat,
        viewportHeight: CGFloat
    ) -> CGFloat {
        guard viewportHeight > activationInset * 2 else { return 0 }
        if viewportY < activationInset {
            let depth = min(1, max(0, (activationInset - viewportY) / activationInset))
            return -maximumPointsPerSecond * depth
        }
        let lowerBoundary = viewportHeight - activationInset
        if viewportY > lowerBoundary {
            let depth = min(1, max(0, (viewportY - lowerBoundary) / activationInset))
            return maximumPointsPerSecond * depth
        }
        return 0
    }
}

/// Keeps hit testing reversible while the visible rows are already reordered.
/// Each visual real-row slot maps back to the source row that originally owned
/// that slot. Dragging the moving row back over its original slot therefore
/// resolves to `movingID` and restores the untouched ordering.
nonisolated enum SubtitleEditorRowReorderSlotProjection {
    static func sourceTargetIDs(
        rowIsGap: [Bool],
        sourceTargetIDs: [UUID]
    ) -> [UUID?] {
        var sourceOffset = 0
        return rowIsGap.map { isGap in
            guard !isGap else { return nil }
            defer { sourceOffset += 1 }
            guard sourceTargetIDs.indices.contains(sourceOffset) else {
                return nil
            }
            return sourceTargetIDs[sourceOffset]
        }
    }
}

/// VoiceOver and Switch Control use the same visible projection and canonical
/// release bridge as touch movement. Synthetic silence rows are never valid
/// destinations, and a filtered editor moves between the rows the user can
/// actually perceive.
nonisolated enum SubtitleEditorRowReorderAccessibilityPolicy {
    struct Destination: Equatable, Sendable {
        let targetID: UUID
        let position: Int
        let count: Int
    }

    static func destination(
        visibleRows: [SubtitleSegment],
        movingID: UUID,
        offset: Int
    ) -> Destination? {
        let realRows = visibleRows.filter { !$0.isGap }
        guard let sourceIndex = realRows.firstIndex(where: { $0.id == movingID }) else {
            return nil
        }
        let targetIndex = sourceIndex + offset
        guard realRows.indices.contains(targetIndex) else { return nil }
        return Destination(
            targetID: realRows[targetIndex].id,
            position: targetIndex + 1,
            count: realRows.count
        )
    }
}

/// Owns one subtitle-editor row-movement interaction. Preview rows are sent
/// directly to the retained surface; the canonical callback is invoked at most
/// once, on release. A successful preview remains visible until the model's
/// subtitle revision confirms the commit, preventing a one-frame rollback.
@MainActor
final class SubtitleEditorRowReorderCoordinator: NSObject, ObservableObject {
    @Published private(set) var preview: SubtitleEditorRowReorderPreview?

    private weak var previewHost: (any SubtitleEditorRowReorderPreviewHost)?
    private weak var scrollDriver: SubtitleEditorScrollDriver?
    private var sourceRows: [SubtitleSegment] = []
    private var visibleRowIDs: Set<UUID> = []
    private var sourceTargetIDs: [UUID] = []
    private var fps: Double = 30
    private var awaitingCanonicalCommit = false
    private var previousScrollEnabled: Bool?
    private var lastViewportY: CGFloat?
    private var edgeVelocity: CGFloat = 0
    private var displayLink: CADisplayLink?
    private var previousDisplayLinkTimestamp: CFTimeInterval?

    var isActive: Bool {
        preview != nil
    }

    var affectedSubtitleIDs: Set<UUID> {
        preview?.affectedIDs ?? []
    }

    var movingSubtitleID: UUID? {
        preview?.movingID
    }

    func register(host: any SubtitleEditorRowReorderPreviewHost) {
        let hostChanged = previewHost !== host
        previewHost = host
        if hostChanged, let preview {
            host.presentSubtitleEditorRowReorder(
                rows: preview.visibleRows,
                sourceTargetIDs: sourceTargetIDs,
                movingID: preview.movingID,
                targetID: preview.targetID,
                affectedIDs: preview.affectedIDs
            )
        }
    }

    @discardableResult
    func begin(
        movingID: UUID,
        allRows: [SubtitleSegment],
        visibleRows: [SubtitleSegment],
        fps: Double,
        scrollDriver: SubtitleEditorScrollDriver
    ) -> Bool {
        guard preview == nil,
              let previewHost,
              let initial = SubtitleEditorRowReorderPreviewPolicy.initial(
                allRows: allRows,
                visibleRowIDs: Set(visibleRows.map(\.id)),
                movingID: movingID
              ) else {
            return false
        }

        sourceRows = allRows
        visibleRowIDs = Set(visibleRows.map(\.id))
        sourceTargetIDs = visibleRows.lazy
            .filter { !$0.isGap }
            .map(\.id)
        self.fps = fps
        self.scrollDriver = scrollDriver
        awaitingCanonicalCommit = false
        previousScrollEnabled = scrollDriver.scrollView?.isScrollEnabled
        scrollDriver.scrollView?.isScrollEnabled = false
        preview = initial
        previewHost.presentSubtitleEditorRowReorder(
            rows: initial.visibleRows,
            sourceTargetIDs: sourceTargetIDs,
            movingID: initial.movingID,
            targetID: initial.targetID,
            affectedIDs: initial.affectedIDs
        )
        return true
    }

    func update(viewportY: CGFloat) {
        guard preview != nil, !awaitingCanonicalCommit, let previewHost else {
            return
        }
        lastViewportY = viewportY
        updateTarget(using: previewHost)

        edgeVelocity = SubtitleEditorRowReorderEdgeScrollPolicy.velocity(
            viewportY: viewportY,
            viewportHeight: previewHost.subtitleEditorRowReorderViewportHeight
        )
        if edgeVelocity == 0 {
            stopDisplayLink()
        } else {
            startDisplayLinkIfNeeded()
        }
    }

    func finish(
        commit: (UUID, UUID) -> Bool
    ) {
        guard let preview, !awaitingCanonicalCommit else { return }
        stopDisplayLink()
        restoreUserScrolling()

        guard preview.targetID != preview.movingID else {
            clearPreview()
            return
        }

        awaitingCanonicalCommit = true
        guard commit(preview.movingID, preview.targetID) else {
            awaitingCanonicalCommit = false
            clearPreview()
            return
        }
        // Keep the final retained presentation installed until
        // `canonicalSourceDidChange()` observes the model revision.
    }

    func cancel(canonicalRows: [SubtitleSegment]? = nil) {
        guard preview != nil else { return }
        stopDisplayLink()
        restoreUserScrolling()
        clearPreview(canonicalRows: canonicalRows)
    }

    /// Called from the panel's canonical subtitle-revision observer. It is the
    /// only successful-commit handoff back to the ordinary editor surface.
    func canonicalSourceDidChange(rows: [SubtitleSegment]) {
        guard preview != nil else { return }
        stopDisplayLink()
        restoreUserScrolling()
        clearPreview(canonicalRows: rows)
    }

    private func updateTarget(
        using host: any SubtitleEditorRowReorderPreviewHost
    ) {
        guard let current = preview,
              let lastViewportY,
              let targetID = host.subtitleEditorRowReorderTargetID(
                atViewportY: lastViewportY
              ),
              targetID != current.targetID,
              let next = SubtitleEditorRowReorderPreviewPolicy.resolve(
                allRows: sourceRows,
                visibleRowIDs: visibleRowIDs,
                movingID: current.movingID,
                targetID: targetID,
                fps: fps
              ) else {
            return
        }
        preview = next
        host.presentSubtitleEditorRowReorder(
            rows: next.visibleRows,
            sourceTargetIDs: sourceTargetIDs,
            movingID: next.movingID,
            targetID: next.targetID,
            affectedIDs: next.affectedIDs
        )
    }

    private func clearPreview(
        canonicalRows: [SubtitleSegment]? = nil
    ) {
        preview = nil
        sourceRows = []
        visibleRowIDs = []
        sourceTargetIDs = []
        awaitingCanonicalCommit = false
        lastViewportY = nil
        edgeVelocity = 0
        previewHost?.endSubtitleEditorRowReorderPresentation(
            canonicalRows: canonicalRows
        )
    }

    private func restoreUserScrolling() {
        if let previousScrollEnabled {
            scrollDriver?.scrollView?.isScrollEnabled = previousScrollEnabled
        }
        previousScrollEnabled = nil
    }

    private func startDisplayLinkIfNeeded() {
        guard displayLink == nil else { return }
        previousDisplayLinkTimestamp = nil
        let displayLink = CADisplayLink(
            target: self,
            selector: #selector(displayLinkDidFire(_:))
        )
        displayLink.preferredFrameRateRange = CAFrameRateRange(
            minimum: 30,
            maximum: 120,
            preferred: 120
        )
        displayLink.add(to: .main, forMode: .common)
        self.displayLink = displayLink
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
        previousDisplayLinkTimestamp = nil
    }

    @objc
    private func displayLinkDidFire(_ displayLink: CADisplayLink) {
        guard edgeVelocity != 0,
              let scrollDriver,
              let previewHost,
              preview != nil,
              !awaitingCanonicalCommit else {
            stopDisplayLink()
            return
        }

        defer { previousDisplayLinkTimestamp = displayLink.timestamp }
        guard let previousDisplayLinkTimestamp else { return }
        let elapsed = min(1.0 / 15.0, max(0, displayLink.timestamp - previousDisplayLinkTimestamp))
        guard elapsed > 0,
              let before = scrollDriver.currentContentOffsetY else {
            return
        }

        _ = scrollDriver.scrollTo(
            y: before + edgeVelocity * elapsed,
            animated: false
        )
        let after = scrollDriver.currentContentOffsetY ?? before
        if abs(after - before) < 0.01 {
            stopDisplayLink()
            return
        }
        updateTarget(using: previewHost)
    }
}
