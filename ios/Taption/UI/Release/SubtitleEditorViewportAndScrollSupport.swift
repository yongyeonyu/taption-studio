import SwiftUI
import Combine
import QuartzCore
import UIKit

struct SubtitleEditorViewportWindowResolution {
    let range: Range<Int>
    let topSpacerHeight: CGFloat
    let bottomSpacerHeight: CGFloat
    let contentHeight: CGFloat
}

/// One scheduled exact-index pass plus the clock samples that describe it.
///
/// D-4: every duration below is a delta of the same `CACurrentMediaTime()`
/// clock, sampled at the phase it names. The previous single
/// `background_build_elapsed_ms` started on the main actor at schedule time and
/// stopped after the install hop, so it folded the 250 ms debounce sleep, the
/// detached-task start latency and the main-actor resume latency into a number
/// labelled "build" — which is why an index over zero subtitles was recorded at
/// 270.9 ms.
private struct SubtitleEditorViewportScheduledExactIndexBuild: Sendable {
    let result: SubtitleEditorViewportIndexBuildResult
    /// Absolute `CACurrentMediaTime()` sample taken when the pass was
    /// scheduled, shipped in the log so any elapsed field can be re-derived.
    let scheduledAt: CFTimeInterval
    let scheduleLatencyMS: Double
    let debounceWaitMS: Double
    /// Input marshalling between the debounce gate and the row-wrapping pass
    /// (document mapping + the `started` record). It is real post-debounce work
    /// and was the last span no field accounted for, so a build number that
    /// looks small can no longer hide it inside `total_elapsed_ms`.
    let prepareElapsedMS: Double
    let buildElapsedMS: Double
    let buildFinishedAt: CFTimeInterval
}

/// Keeps the O(n) prefix-offset/index build behind the document revision and
/// serves O(log n) viewport windows on scroll/playback ticks.
final class SubtitleEditorViewportWindowCache: ObservableObject {
    private var lastSignature: SubtitleEditorViewportIndexInvalidationPolicy.Signature?
    private var index = SubtitleEditorViewportIndex(subtitles: [])
    /// The document the last accepted signature described. Retaining the array
    /// is an O(1) reference copy (the model already copies on every mutation
    /// because `subtitles` has a `didSet`), and it is what lets the resolve
    /// classify an incoming commit as a retime, a bounded edit or a document
    /// replacement instead of assuming the worst from a revision bump alone.
    private var lastResolvedSubtitles: [SubtitleSegment] = []
    private var retainedRange: Range<Int>?
    private var lastContentOffsetY: CGFloat?
    private var lastMovementDirection = SubtitleEditorViewportWindowPolicy.MovementDirection.stationary
    private var exactIndexBuildTask: Task<SubtitleEditorViewportScheduledExactIndexBuild, Never>?
    private var exactIndexBuildGeneration = 0
    private var lastFocusAnchorDiagnosticAt: TimeInterval?

    /// Advances only when a row-height input actually moved (row content or
    /// build metrics) — never on a bare revision bump. It is the validity token
    /// for an in-flight background pass: the old guard compared
    /// `subtitlesRevision`, so a retime commit landing mid-flight discarded a
    /// still-correct exact index and left the started/completed counts apart.
    private var rowContentGeneration = 0
    /// The `rowContentGeneration` the installed `index` describes.
    private var installedRowContentGeneration = 0
    /// True while `index` holds width-aware exact offsets (not the synchronous
    /// approximate ones). Only an exact index may be incrementally spliced.
    private var installedIndexIsExact = false
    private var installedExactMetrics: SubtitleEditorViewportIndexBuildMetrics?

    /// Distinguishes concurrently live caches in the log. Two editor panels can
    /// briefly coexist across a SwiftUI identity change, which is the only way
    /// two `background_completed` records can share a millisecond timestamp
    /// while reporting different elapsed values.
    private let cacheInstanceID: String = String(UUID().uuidString.prefix(8)).lowercased()
    private var rebuildReasonCounts: [SubtitleEditorViewportIndexRebuildReason: Int] = [:]
    private var suppressedRebuildTotal = 0
    private var lastSuppressionSummaryAt: CFTimeInterval?
    private static let suppressionSummaryInterval: CFTimeInterval = 1.0

    /// Bumped every time width-aware exact row offsets are installed — by the
    /// background pass replacing the synchronous approximate index, and equally
    /// by the incremental splice replacing a bounded run of exact rows. The
    /// approximate index counts explicit newlines only, so a row that
    /// soft-wraps is one line too short until this lands.
    /// Surfaces that snapshot row heights (the retained scrub transcript) must
    /// fold this into their layout key, otherwise they keep drawing the
    /// approximate heights while the shipping list has already switched to the
    /// exact ones — which reads as the editor changing between scrolling and
    /// resting. Any new install path must advance this counter.
    private(set) var installedIndexGeneration = 0

    var contentHeight: CGFloat {
        index.contentHeight
    }

    func resolve(
        subtitlesRevision: Int,
        subtitles: [SubtitleSegment],
        projectionKey: SubtitleEditorSpeakerFilterProjectionKey = .all,
        settings: EditorInterfaceSettings,
        maxLineCount: Int,
        layoutWidth: CGFloat,
        displayScale: CGFloat,
        textLayoutCache: SubtitleEditorRowTextLayoutCache,
        contentOffsetY: CGFloat,
        viewportHeight: CGFloat,
        isMovementSettled: Bool,
        requiredRowID: UUID?
    ) -> SubtitleEditorViewportWindowResolution {
        // The invalidation key is the resolved set of height inputs — never
        // whole `EditorInterfaceSettings` identity. Popup apply/cancel paths
        // (settings revert on outside-tap, VAD apply, defaults load) mutate
        // settings identity freely without moving a single row; keying on
        // identity made every such dismissal discard the exact index for the
        // approximate one, which snaps the scroll content height and blanked
        // the visible rows until the next drag (owner 538 report).
        let buildMetrics = SubtitleEditorViewportIndexBuildMetrics(
            wrappingWidth: SubtitleEditorPanelLayoutMetrics.subtitleTextWrappingWidth(
                forPanelWidth: layoutWidth
            ),
            fontSize: EditorTextScaleMetrics.editorFontSize(for: settings),
            maxLineCount: maxLineCount,
            singleLineRowHeight: EditorTextScaleMetrics.editorSingleLineRowHeight(
                for: settings
            ),
            multiLineRowHeight: EditorTextScaleMetrics.editorMultiLineRowHeight(
                for: settings
            ),
            subtitleLineSpacing: SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing
        )
        let signature = SubtitleEditorViewportIndexInvalidationPolicy.Signature(
            subtitlesRevision: subtitlesRevision,
            subtitleCount: subtitles.count,
            projectionKey: projectionKey,
            displayScale: displayScale,
            metrics: buildMetrics
        )
        // C-4: a signature change no longer implies an all-row rebuild. The
        // decision below names WHY the signature moved, because only the cause
        // separates a retime commit (must cost nothing — row heights read no
        // timing field) from a one-row text edit (must cost one row) from a
        // panel resize (must cost the document).
        var classifiedDiff: SubtitleEditorViewportRowContentDiff.Result?
        let decision = SubtitleEditorViewportIndexRebuildPolicy.decide(
            previous: lastSignature,
            next: signature,
            installedRowCount: index.rowCount,
            installedIndexIsExactForInstalledContent: installedIndexIsExact
                && installedExactMetrics == buildMetrics
                && installedRowContentGeneration == rowContentGeneration
                && lastResolvedSubtitles.count == index.rowCount,
            rowContentDiff: {
                let diff = SubtitleEditorViewportRowContentDiff.classify(
                    before: lastResolvedSubtitles,
                    after: subtitles,
                    maximumReplacementWidth: SubtitleEditorViewportIndexRebuildPolicy
                        .maximumReplacementWidth
                )
                classifiedDiff = diff
                return diff
            }
        )
        if decision.reason != .signatureUnchanged {
            rebuildReasonCounts[decision.reason, default: 0] += 1
        }

        var resolvedAction = decision.action
        if resolvedAction == .incrementalSplice {
            if let diff = classifiedDiff,
               case let .boundedReplacement(beforeRange, afterRange) = diff.shape,
               let spliced = SubtitleEditorViewportIndexBuilder.splice(
                installedRowOffsets: index.rowOffsets,
                installedRowIndexByID: index.rowIndexByID,
                before: lastResolvedSubtitles,
                after: subtitles,
                beforeRange: beforeRange,
                afterRange: afterRange,
                metrics: buildMetrics
               ) {
                installIncrementalSplice(
                    spliced,
                    signature: signature,
                    subtitles: subtitles,
                    metrics: buildMetrics,
                    reason: decision.reason,
                    replacedRowCount: max(beforeRange.count, afterRange.count)
                )
                resolvedAction = .keepInstalledIndex
            } else {
                // Fail-closed: any splice precondition that cannot be proven
                // falls back to the pass that rebuilds every row.
                resolvedAction = index.rowCount == subtitles.count
                    ? .preserveInstalledIndexAndRebuild
                    : .rebuildFromApproximate
            }
        }

        switch resolvedAction {
        case .keepInstalledIndex:
            if decision.reason != .signatureUnchanged, lastSignature != signature {
                // Row heights cannot have moved, so the installed index — and
                // any exact pass already in flight for this row content — stay
                // valid. Adopt the new signature and snapshot only.
                lastSignature = signature
                lastResolvedSubtitles = subtitles
                suppressedRebuildTotal += 1
                logRebuildSuppressionSummaryIfNeeded(
                    reason: decision.reason,
                    signature: signature
                )
            }
        case .incrementalSplice:
            break
        case .rebuildFromApproximate, .preserveInstalledIndexAndRebuild:
            advanceRowContentGeneration()
            var approximateBuildElapsedMS: Double?
            if resolvedAction == .rebuildFromApproximate {
                // Keep the first editor render inside the interaction budget.
                // Exact width-aware wrapping for every subtitle is independent
                // of project truth and can be prepared on another core; the
                // lightweight index provides immediate rows, scrolling and hit
                // testing in the meantime.
                // Probe scope (measurement only): this O(n) rebuild runs inside
                // a SwiftUI body evaluation, so when it fires during an armed
                // gesture it must be named instead of folding into
                // `unattributed`.
                let approximateBuildStarted = CACurrentMediaTime()
                MainActorStallProbe.shared.beginScope("subtitle_editor_viewport_index_rebuild")
                index = SubtitleEditorViewportIndex(
                    subtitles: subtitles,
                    settings: settings,
                    maxLineCount: maxLineCount
                )
                MainActorStallProbe.shared.endScope("subtitle_editor_viewport_index_rebuild")
                retainedRange = nil
                installedIndexIsExact = false
                installedExactMetrics = nil
                installedRowContentGeneration = rowContentGeneration
                // D-4: only measured when the approximate pass actually ran.
                // The old event emitted this field unconditionally, so the
                // preserve path reported the cost of two clock reads
                // (8.3e-05 ms) next to real 5.9 ms builds under one name.
                approximateBuildElapsedMS = max(
                    0,
                    CACurrentMediaTime() - approximateBuildStarted
                ) * 1_000
            }
            // `.preserveInstalledIndexAndRebuild` intentionally leaves `index`
            // and `retainedRange` untouched: the materialized rows keep their
            // current offsets (zero blank frames) while the background pass
            // rebuilds the exact index for the new inputs.
            lastSignature = signature
            lastResolvedSubtitles = subtitles
            scheduleExactIndexBuild(
                signature: signature,
                subtitles: subtitles,
                metrics: buildMetrics,
                rebuildAction: resolvedAction,
                rebuildReason: decision.reason,
                approximateBuildElapsedMS: approximateBuildElapsedMS
            )
        }

        if let lastContentOffsetY {
            let delta = contentOffsetY - lastContentOffsetY
            if delta > 0.5 {
                lastMovementDirection = .towardLaterRows
            } else if delta < -0.5 {
                lastMovementDirection = .towardEarlierRows
            }
        }
        lastContentOffsetY = contentOffsetY

        let range = SubtitleEditorViewportWindowPolicy.resolve(
            index: index,
            contentOffsetY: contentOffsetY,
            viewportHeight: viewportHeight,
            previousRange: retainedRange,
            isMovementSettled: isMovementSettled,
            lastMovementDirection: lastMovementDirection,
            requiredRowID: requiredRowID
        )
        retainedRange = range
        logFocusAnchorDiagnosticIfNeeded(
            requiredRowID: requiredRowID,
            contentOffsetY: contentOffsetY,
            viewportHeight: viewportHeight
        )
        return SubtitleEditorViewportWindowResolution(
            range: range,
            topSpacerHeight: index.topSpacerHeight(for: range),
            bottomSpacerHeight: index.bottomSpacerHeight(for: range),
            contentHeight: index.contentHeight
        )
    }

    /// Contract 16 verification for the shipping subtitle list, which owns the
    /// focused row in both normal and edit mode.
    ///
    /// `editor_anchor_zone` names which of the three owner-specified regions the
    /// focused row is in (`head` = 맨 위에서 시작, `center_locked` = 중앙 고정,
    /// `tail` = 맨 하단). `editor_center_violation` is the only failure signal:
    /// it fires when the document is long enough to hold the row at the centre
    /// but the row drifted away from it. Head/tail offsets are contract, not
    /// drift, so they never raise it.
    ///
    /// Everything here is O(1) — one dictionary lookup plus arithmetic — and the
    /// emit itself is rate limited, because this runs inside a SwiftUI body
    /// evaluation on every scroll and playback tick.
    private func logFocusAnchorDiagnosticIfNeeded(
        requiredRowID: UUID?,
        contentOffsetY: CGFloat,
        viewportHeight: CGFloat
    ) {
        guard let requiredRowID,
              viewportHeight > 0,
              let rowRange = index.verticalRange(for: requiredRowID) else {
            return
        }
        let rowCenterY = (rowRange.minY + rowRange.maxY) / 2
        let contentHeight = index.contentHeight
        let zone = SubtitleEditorBoundaryFocusPolicy.anchorZone(
            rowCenterY: rowCenterY,
            contentHeight: contentHeight,
            viewportHeight: viewportHeight
        )
        let focusYRatio = SubtitleEditorBoundaryFocusPolicy.focusYRatio(
            rowCenterY: rowCenterY,
            contentOffsetY: contentOffsetY,
            viewportHeight: viewportHeight
        )
        let isViolation = SubtitleEditorBoundaryFocusPolicy.isCenterViolation(
            zone: zone,
            focusYRatio: focusYRatio
        )
        let now = ProcessInfo.processInfo.systemUptime
        guard SubtitleEditorFocusAnchorDiagnosticPolicy.shouldLog(
            isViolation: isViolation,
            now: now,
            lastLoggedAt: lastFocusAnchorDiagnosticAt
        ) else {
            return
        }
        lastFocusAnchorDiagnosticAt = now
        AutomationLogger.shared.log(
            "subtitle_editor_focus_anchor",
            fields: [
                "surface_role": .string("subtitle_editor_shipping_list"),
                "editor_focus_row_index": .int(
                    index.rowIndexByID[requiredRowID] ?? -1
                ),
                "editor_focus_y_ratio": .double(focusYRatio),
                "editor_anchor_zone": .string(zone.rawValue),
                "editor_center_violation": .bool(isViolation),
                "row_count": .int(index.rowCount),
                "content_height": .double(Double(contentHeight)),
                "viewport_height": .double(Double(viewportHeight)),
                "content_offset_y": .double(Double(contentOffsetY)),
                "status": .string(
                    isViolation ? "contract_16_violation" : "ok"
                )
            ]
        )
    }

    private func advanceRowContentGeneration() {
        rowContentGeneration = rowContentGeneration == Int.max ? 1 : rowContentGeneration + 1
    }

    private func bumpInstalledIndexGeneration() {
        installedIndexGeneration = installedIndexGeneration == Int.max
            ? 0
            : installedIndexGeneration + 1
    }

    /// Installs a bounded re-layout produced on the main actor. This counts as
    /// an exact-index install: `installedIndexGeneration` must advance so the
    /// retained scrub transcript resnapshots the row heights it mirrors.
    private func installIncrementalSplice(
        _ spliced: SubtitleEditorViewportIndexBuildResult,
        signature: SubtitleEditorViewportIndexInvalidationPolicy.Signature,
        subtitles: [SubtitleSegment],
        metrics: SubtitleEditorViewportIndexBuildMetrics,
        reason: SubtitleEditorViewportIndexRebuildReason,
        replacedRowCount: Int
    ) {
        let startedAt = CACurrentMediaTime()
        MainActorStallProbe.shared.beginScope("subtitle_editor_viewport_index_incremental_splice")
        index = SubtitleEditorViewportIndex(
            rowOffsets: spliced.rowOffsets,
            rowIndexByID: spliced.rowIndexByID
        )
        retainedRange = nil
        lastSignature = signature
        lastResolvedSubtitles = subtitles
        advanceRowContentGeneration()
        installedRowContentGeneration = rowContentGeneration
        installedIndexIsExact = true
        installedExactMetrics = metrics
        bumpInstalledIndexGeneration()
        // Any pass still in flight was mapped from superseded row content; its
        // install guard would reject it anyway.
        exactIndexBuildTask?.cancel()
        exactIndexBuildTask = nil
        MainActorStallProbe.shared.endScope("subtitle_editor_viewport_index_incremental_splice")
        AutomationLogger.shared.log(
            "subtitle_editor_viewport_index_incremental_spliced",
            fields: [
                "cache_instance": .string(cacheInstanceID),
                "subtitle_count": .int(subtitles.count),
                "subtitles_revision": .int(signature.subtitlesRevision),
                "rebuild_reason": .string(reason.rawValue),
                "rebuild_action": .string("incremental_splice"),
                "replaced_row_count": .int(replacedRowCount),
                "started_at_ms": .double(startedAt * 1_000),
                "splice_elapsed_ms": .double(max(0, CACurrentMediaTime() - startedAt) * 1_000),
                "installed_index_generation": .int(installedIndexGeneration),
                "rebuild_reason_histogram": .string(rebuildReasonHistogram()),
                "status": .string("installed")
            ]
        )
    }

    /// Rate-limited roll-up of the rebuilds that were skipped outright. Emitting
    /// one record per suppressed commit would flood a retime drag, and the
    /// cumulative histogram is what actually answers "what caused the 107".
    private func logRebuildSuppressionSummaryIfNeeded(
        reason: SubtitleEditorViewportIndexRebuildReason,
        signature: SubtitleEditorViewportIndexInvalidationPolicy.Signature
    ) {
        let now = CACurrentMediaTime()
        if let lastSuppressionSummaryAt,
           now - lastSuppressionSummaryAt < Self.suppressionSummaryInterval {
            return
        }
        lastSuppressionSummaryAt = now
        AutomationLogger.shared.log(
            "subtitle_editor_viewport_index_rebuild_suppressed",
            fields: [
                "cache_instance": .string(cacheInstanceID),
                "subtitle_count": .int(signature.subtitleCount),
                "subtitles_revision": .int(signature.subtitlesRevision),
                "rebuild_reason": .string(reason.rawValue),
                "rebuild_action": .string("none"),
                "suppressed_total": .int(suppressedRebuildTotal),
                "suppressed_timing_only": .int(
                    rebuildReasonCounts[.timingOnly] ?? 0
                ),
                "suppressed_revision_bump_no_layout_change": .int(
                    rebuildReasonCounts[.revisionBumpNoLayoutChange] ?? 0
                ),
                "started_at_ms": .double(now * 1_000),
                "rebuild_reason_histogram": .string(rebuildReasonHistogram()),
                "status": .string("suppressed")
            ]
        )
    }

    /// `reason=count` pairs in a stable order so one log line carries the whole
    /// trigger distribution for the session.
    private func rebuildReasonHistogram() -> String {
        rebuildReasonCounts
            .map { "\($0.key.rawValue)=\($0.value)" }
            .sorted()
            .joined(separator: ";")
    }

    private func scheduleExactIndexBuild(
        signature: SubtitleEditorViewportIndexInvalidationPolicy.Signature,
        subtitles: [SubtitleSegment],
        metrics: SubtitleEditorViewportIndexBuildMetrics,
        rebuildAction: SubtitleEditorViewportIndexInvalidationPolicy.Action,
        rebuildReason: SubtitleEditorViewportIndexRebuildReason,
        approximateBuildElapsedMS: Double?
    ) {
        let subtitlesRevision = signature.subtitlesRevision
        exactIndexBuildTask?.cancel()
        exactIndexBuildGeneration = exactIndexBuildGeneration == Int.max
            ? 1
            : exactIndexBuildGeneration + 1
        let generation = exactIndexBuildGeneration
        let contentGeneration = rowContentGeneration
        let instance = cacheInstanceID
        let reasonValue = rebuildReason.rawValue
        let actionValue = rebuildAction == .preserveInstalledIndexAndRebuild
            ? "preserve_installed_rows"
            : "approximate_swap"
        let histogram = rebuildReasonHistogram()
        // D-4: one clock, sampled per phase. `scheduledAt` also ships as an
        // absolute value so every elapsed field can be checked after the fact.
        let scheduledAt = CACurrentMediaTime()
        let task = Task.detached(priority: .userInitiated) {
            let debounceStartedAt = CACurrentMediaTime()
            // Geometry commonly settles twice while the project shell replaces
            // the browser. Debounce the exact all-row pass so the obsolete
            // width is cancelled before it consumes a core. Do not map the
            // complete subtitle document on the main actor before this gate:
            // an ㄴ-handle drag produced 75 schedules for 648 rows while only
            // 16 survived the debounce in the attached iPad log.
            try? await Task.sleep(nanoseconds: 250_000_000)
            let buildStartedAt = CACurrentMediaTime()
            guard !Task.isCancelled else {
                return SubtitleEditorViewportScheduledExactIndexBuild(
                    result: SubtitleEditorViewportIndexBuildResult(
                        rowOffsets: [],
                        rowIndexByID: [:]
                    ),
                    scheduledAt: scheduledAt,
                    scheduleLatencyMS: max(0, debounceStartedAt - scheduledAt) * 1_000,
                    debounceWaitMS: max(0, buildStartedAt - debounceStartedAt) * 1_000,
                    prepareElapsedMS: 0,
                    buildElapsedMS: 0,
                    buildFinishedAt: buildStartedAt
                )
            }
            let items = subtitles.map {
                SubtitleEditorViewportIndexBuildItem(
                    id: $0.id,
                    text: $0.text,
                    isGap: $0.isGap
                )
            }
            var startedFields: [String: AutomationLogValue] = [
                "cache_instance": .string(instance),
                "subtitle_count": .int(items.count),
                "subtitles_revision": .int(subtitlesRevision),
                "rebuild_reason": .string(reasonValue),
                "rebuild_action": .string(actionValue),
                "row_content_generation": .int(contentGeneration),
                "started_at_ms": .double(scheduledAt * 1_000),
                "schedule_latency_ms": .double(
                    max(0, debounceStartedAt - scheduledAt) * 1_000
                ),
                "debounce_wait_ms": .double(
                    max(0, buildStartedAt - debounceStartedAt) * 1_000
                ),
                "rebuild_reason_histogram": .string(histogram),
                "mapping_actor": .string("detached_after_debounce"),
                "status": .string("started")
            ]
            if let approximateBuildElapsedMS {
                startedFields["approximate_build_elapsed_ms"] = .double(approximateBuildElapsedMS)
            }
            AutomationLogger.shared.log(
                "subtitle_editor_viewport_index_background_started",
                fields: startedFields
            )
            let buildRunStartedAt = CACurrentMediaTime()
            let result = SubtitleEditorViewportIndexBuilder.build(
                items: items,
                metrics: metrics
            )
            let buildFinishedAt = CACurrentMediaTime()
            return SubtitleEditorViewportScheduledExactIndexBuild(
                result: result,
                scheduledAt: scheduledAt,
                scheduleLatencyMS: max(0, debounceStartedAt - scheduledAt) * 1_000,
                debounceWaitMS: max(0, buildStartedAt - debounceStartedAt) * 1_000,
                prepareElapsedMS: max(0, buildRunStartedAt - buildStartedAt) * 1_000,
                buildElapsedMS: max(0, buildFinishedAt - buildRunStartedAt) * 1_000,
                buildFinishedAt: buildFinishedAt
            )
        }
        exactIndexBuildTask = task
        Task { @MainActor [weak self] in
            let scheduled = await task.value
            let dropReason: String?
            if self == nil {
                // C-4: the cache can be released while the detached pass is in
                // flight (project close, editor teardown). Returning here
                // without a record left the schedule with a `started` line and
                // no terminal line, which reads as a never-finished build.
                dropReason = "owner_deallocated"
            } else if task.isCancelled {
                dropReason = "cancelled"
            } else if self?.exactIndexBuildGeneration != generation {
                dropReason = "superseded_schedule"
            } else if self?.rowContentGeneration != contentGeneration {
                // Row content moved after this pass was mapped. Retime commits
                // no longer land here: they leave `rowContentGeneration` alone.
                dropReason = "superseded_row_content"
            } else if scheduled.result.rowOffsets.count != subtitles.count + 1
                || scheduled.result.rowIndexByID.count != subtitles.count {
                dropReason = "row_count_mismatch"
            } else {
                dropReason = nil
            }
            guard dropReason == nil, let self else {
                AutomationLogger.shared.log(
                    "subtitle_editor_viewport_index_background_dropped",
                    fields: [
                        "cache_instance": .string(instance),
                        "subtitle_count": .int(subtitles.count),
                        "subtitles_revision": .int(subtitlesRevision),
                        "rebuild_reason": .string(reasonValue),
                        "drop_reason": .string(dropReason ?? "unknown"),
                        "row_content_generation": .int(contentGeneration),
                        "started_at_ms": .double(
                            DiagnosticsClock.startedAtMilliseconds(scheduled.scheduledAt)
                        ),
                        // D-4: the dropped record used to ship only the build
                        // number and the total, so a 370 ms drop looked like
                        // unexplained work. It now decomposes exactly like the
                        // installed record.
                        "schedule_latency_ms": .double(scheduled.scheduleLatencyMS),
                        "debounce_wait_ms": .double(scheduled.debounceWaitMS),
                        "prepare_elapsed_ms": .double(scheduled.prepareElapsedMS),
                        "background_build_elapsed_ms": .double(scheduled.buildElapsedMS),
                        "total_elapsed_ms": .double(
                            DiagnosticsClock.elapsedMilliseconds(since: scheduled.scheduledAt)
                        ),
                        "status": .string("dropped")
                    ]
                )
                return
            }
            // Probe scope (measurement only): the install itself is O(1) swaps,
            // but `objectWillChange` schedules a full editor re-render. Naming
            // the block ties a mid-gesture install to this suspect in the
            // stall row (130 installs were observed in one 538 session).
            MainActorStallProbe.shared.beginScope("subtitle_editor_viewport_index_install")
            let installedAt = CACurrentMediaTime()
            self.index = SubtitleEditorViewportIndex(
                rowOffsets: scheduled.result.rowOffsets,
                rowIndexByID: scheduled.result.rowIndexByID
            )
            self.bumpInstalledIndexGeneration()
            self.retainedRange = nil
            self.exactIndexBuildTask = nil
            self.installedIndexIsExact = true
            self.installedExactMetrics = metrics
            self.installedRowContentGeneration = contentGeneration
            AutomationLogger.shared.log(
                "subtitle_editor_viewport_index_background_completed",
                fields: [
                    "cache_instance": .string(instance),
                    "subtitle_count": .int(subtitles.count),
                    "subtitles_revision": .int(subtitlesRevision),
                    "rebuild_reason": .string(reasonValue),
                    "rebuild_action": .string(actionValue),
                    "row_content_generation": .int(contentGeneration),
                    // Absolute schedule sample: every duration below is a delta
                    // of the same clock and can be re-derived from the log.
                    "started_at_ms": .double(scheduled.scheduledAt * 1_000),
                    "schedule_latency_ms": .double(scheduled.scheduleLatencyMS),
                    "debounce_wait_ms": .double(scheduled.debounceWaitMS),
                    // Post-debounce input marshalling, kept separate so no real
                    // work sits outside a named field.
                    "prepare_elapsed_ms": .double(scheduled.prepareElapsedMS),
                    // The row-wrapping pass only. Not the debounce, not the
                    // queue wait, not the main-actor resume.
                    "background_build_elapsed_ms": .double(scheduled.buildElapsedMS),
                    "install_latency_ms": .double(
                        max(0, installedAt - scheduled.buildFinishedAt) * 1_000
                    ),
                    "total_elapsed_ms": .double(
                        max(0, installedAt - scheduled.scheduledAt) * 1_000
                    ),
                    "installed_index_generation": .int(self.installedIndexGeneration),
                    "status": .string("installed")
                ]
            )
            self.objectWillChange.send()
            MainActorStallProbe.shared.endScope("subtitle_editor_viewport_index_install")
        }
    }

    func verticalRange(for id: UUID) -> (minY: CGFloat, maxY: CGFloat)? {
        index.verticalRange(for: id)
    }

    func displayIndex(for id: UUID) -> Int {
        (index.rowIndexByID[id] ?? 0) + 1
    }

    deinit {
        exactIndexBuildTask?.cancel()
    }
}

enum SubtitleEditorScrollCoordinateSpace {
    static let name = "subtitle-editor-scroll"
}

struct SubtitleEditorScrollOffsetPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct SubtitleEditorScrollbarView: UIViewRepresentable {
    let contentHeight: CGFloat
    let viewportHeight: CGFloat
    let contentOffsetY: CGFloat
    let scrollDriver: SubtitleEditorScrollDriver
    let onScrollRequest: (CGFloat) -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    func makeUIView(context: Context) -> ScrollbarTouchView {
        let view = ScrollbarTouchView()
        view.onScrollRequest = onScrollRequest
        view.scrollDriver = scrollDriver
        return view
    }

    func updateUIView(_ uiView: ScrollbarTouchView, context: Context) {
        uiView.contentHeight = contentHeight
        uiView.viewportHeight = viewportHeight
        uiView.contentOffsetY = contentOffsetY
        uiView.onScrollRequest = onScrollRequest
        uiView.scrollDriver = scrollDriver
        // The thumb is UIKit, so the theme has to be pushed in on every update
        // or it would keep whatever hue it was born with across theme switches.
        uiView.thumbColor = UIColor(editorInterfaceSettings.palette.infoAccentColor)
            .withAlphaComponent(editorInterfaceSettings.whiteModeEnabled ? 1 : 0.98)
        // Owner 2026-08-04 #8 — "화이트 테마에서 자막에디터 스크롤 배경이 검정인데
        // 화이트 테마 톤으로 변경". The groove behind the thumb was a raw
        // `UIColor(red: 17/255, green: 24/255, blue: 28/255)` written into the
        // view's initializer, so it stayed near-black under every theme and
        // painted an opaque black bar down the light editor's trailing edge.
        // It reads the palette's recessed-well token instead: dark themes keep
        // a carved-in near-black, light themes get their own paper tone.
        uiView.trackColor = Self.trackColor(
            palette: editorInterfaceSettings.palette
        )
        uiView.updateScrollbarAppearance()
    }

    /// One definition of the groove tone for both the initial UIKit seed and
    /// every later theme push, so the two can never disagree.
    static func trackColor(palette: EditorChromePalette) -> UIColor {
        UIColor(palette.surfaceRecessed).withAlphaComponent(
            SubtitleEditorPanelLayoutMetrics.scrollbarTrackOpacity
        )
    }

    final class ScrollbarTouchView: UIView {
        var contentHeight: CGFloat = 0
        var viewportHeight: CGFloat = 0
        var contentOffsetY: CGFloat = 0
        // Seeded from the process-wide mirror because init runs with no SwiftUI
        // environment; updateUIView overwrites it with the live palette.
        var thumbColor: UIColor = UIColor(EditorAccentThemeRuntime.currentTheme.infoAccent).withAlphaComponent(0.98) {
            didSet {
                guard thumbColor != oldValue else { return }
                thumbView.backgroundColor = thumbColor
            }
        }
        /// Seeded from the process-wide theme mirror for the same reason as
        /// `thumbColor`: init runs with no SwiftUI environment, and
        /// `updateUIView` overwrites it with the live palette.
        var trackColor: UIColor = SubtitleEditorScrollbarView.trackColor(
            palette: .runtimeMirror
        ) {
            didSet {
                guard trackColor != oldValue else { return }
                trackView.backgroundColor = trackColor
            }
        }
        var onScrollRequest: ((CGFloat) -> Void)?
        var scrollDriver: SubtitleEditorScrollDriver? {
            didSet {
                scrollDriver?.onScrollOffsetChangedForScrollbar = { [weak self] offsetY in
                    guard let self else { return }
                    self.contentOffsetY = offsetY
                    self.updateScrollbarAppearance()
                }
            }
        }

        private let trackView = UIView()
        private let thumbView = UIView()
        private var activeThumbGrabOffsetY: CGFloat?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isAccessibilityElement = true
            accessibilityIdentifier = "scrollbar.subtitle_editor"
            accessibilityLabel = "Subtitle editor scrollbar"
            accessibilityTraits = .adjustable
            backgroundColor = .clear
            clipsToBounds = false
            isMultipleTouchEnabled = false

            trackView.isUserInteractionEnabled = false
            trackView.backgroundColor = trackColor
            trackView.layer.cornerRadius = SubtitleEditorPanelLayoutMetrics.alwaysVisibleScrollbarWidth / 2
            trackView.layer.cornerCurve = .continuous
            addSubview(trackView)

            thumbView.isUserInteractionEnabled = false
            thumbView.backgroundColor = thumbColor
            thumbView.layer.cornerRadius = SubtitleEditorPanelLayoutMetrics.alwaysVisibleScrollbarWidth / 2
            thumbView.layer.cornerCurve = .continuous
            addSubview(thumbView)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        /// Owner (build 39, device): this is the surviving video-drag leak.
        ///
        /// The rule is "the trailing grab band of my own bounds", but it used to
        /// be written as `point.x >= bounds.width - 16` with no upper bound —
        /// an unbounded half-plane. `hitTest` asks a subview's `point(inside:)`
        /// instead of testing its frame, so every touch on the video stage (to
        /// the right of the editor panel, same vertical band) resolved to this
        /// view and drove the list through `setContentOffset`, which no part of
        /// the stage-pan ownership fix can block.
        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            SubtitleEditorScrollbarTouchCapturePolicy.capturesTouch(
                atLocalPoint: point,
                bounds: bounds,
                trailingOverhang: SubtitleEditorPanelLayoutMetrics.scrollbarTrailingInset
            )
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            updateScrollbarAppearance()
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard allowsScrollDrive else { return }
            scrollDriver?.isScrollbarDragging = true
            beginTrackingTouches(touches)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            handleTouches(touches)
        }

        /// While a video-stage pan owns the live touch the subtitle editor does
        /// not scroll AT ALL. The suspension in `VideoSurfaceDragOwnershipManager`
        /// can only reach `UIScrollView`s; this surface writes the offset
        /// directly, so it answers the same published owner itself.
        private var allowsScrollDrive: Bool {
            SubtitleEditorScrollbarTouchCapturePolicy.allowsDrive(
                hasLiveStagePanOwner: VideoStagePanOwnershipState.shared.hasLivePanOwner
            )
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            handleTouches(touches)
            activeThumbGrabOffsetY = nil
            scrollDriver?.isScrollbarDragging = false
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            activeThumbGrabOffsetY = nil
            scrollDriver?.isScrollbarDragging = false
        }

        override func accessibilityIncrement() {
            let step = max(1, effectiveMaximumContentOffset * 0.1)
            onScrollRequest?(min(effectiveMaximumContentOffset, contentOffsetY + step))
        }

        override func accessibilityDecrement() {
            let step = max(1, effectiveMaximumContentOffset * 0.1)
            onScrollRequest?(max(0, contentOffsetY - step))
        }

        func updateScrollbarAppearance() {
            let height = effectiveViewportHeight
            let metrics = SubtitleEditorScrollbarMetrics.resolve(
                contentHeight: contentHeight,
                viewportHeight: height,
                contentOffsetY: contentOffsetY
            )
            let trackWidth = SubtitleEditorPanelLayoutMetrics.alwaysVisibleScrollbarWidth
            let trackX = max(0, bounds.width - trackWidth)
            trackView.frame = CGRect(x: trackX, y: 0, width: trackWidth, height: bounds.height)
            thumbView.frame = CGRect(
                x: trackX,
                y: metrics.thumbOffsetY,
                width: trackWidth,
                height: metrics.thumbHeight
            )

            let progress = effectiveMaximumContentOffset > 0
                ? min(max(0, contentOffsetY / effectiveMaximumContentOffset), 1)
                : 0
            accessibilityValue = "\(Int(progress * 100)) percent"
        }

        private var effectiveViewportHeight: CGFloat {
            max(1, max(viewportHeight, bounds.height))
        }

        private var effectiveMaximumContentOffset: CGFloat {
            max(0, contentHeight - effectiveViewportHeight)
        }

        private func handleTouches(_ touches: Set<UITouch>) {
            guard allowsScrollDrive else { return }
            guard let touch = touches.first else {
                return
            }
            let location = touch.location(in: self)
            let metrics = SubtitleEditorScrollbarMetrics.resolve(
                contentHeight: contentHeight,
                viewportHeight: effectiveViewportHeight,
                contentOffsetY: contentOffsetY
            )
            let locationY = location.y
            let thumbGrabOffsetY = activeThumbGrabOffsetY ?? (metrics.thumbHeight / 2)
            let targetOffsetY = SubtitleEditorScrollbarMetrics.contentOffset(
                forThumbOffsetY: locationY - thumbGrabOffsetY,
                contentHeight: contentHeight,
                viewportHeight: effectiveViewportHeight
            )
            onScrollRequest?(targetOffsetY)
        }

        private func beginTrackingTouches(_ touches: Set<UITouch>) {
            guard let touch = touches.first else {
                return
            }
            let location = touch.location(in: self)
            if thumbView.frame.contains(location) {
                activeThumbGrabOffsetY = location.y - thumbView.frame.minY
            } else {
                activeThumbGrabOffsetY = nil
            }
            handleTouches(touches)
        }
    }
}

final class SubtitleEditorScrollDriver {
    private static let movementSettleInterval: TimeInterval = 0.12
    weak var scrollView: UIScrollView?
    private var contentOffsetObservation: NSKeyValueObservation?
    private var onScrollOffsetChanged: ((CGFloat) -> Void)?
    private var onScrollMovementSettledChanged: ((Bool) -> Void)?
    private var lastNotifiedOffsetY: CGFloat?
    private var movementSettleTimer: Timer?
    private var isMovementSettled = true
    /// Bounded leak probe (`subtitle_editor_scroll_offset_changed`). See
    /// `SubtitleEditorScrollLeakProbePolicy`: the editor's own motion had no
    /// automation event at all, so "the video pan owned the touch" could be
    /// proven on device while "and the editor stayed still" could not.
    private var lastLeakProbeRowAt: TimeInterval?
    private var leakProbeRowCount = 0
    /// The writer of the live movement session, carried to its closing row.
    private var lastMovementSource:
        SubtitleEditorScrollLeakProbePolicy.MovementSource?
    var onScrollOffsetChangedForScrollbar: ((CGFloat) -> Void)?
    /// Promoted retained scrub transcript mirror (owner 07-29). Fired from the
    /// same KVO turn that moves the shipping list's pixels, so the transcript
    /// can never present a different scroll position than the list beneath it.
    var onScrollOffsetChangedForScrubMirror: ((CGFloat) -> Void)?
    var isScrollbarDragging: Bool = false
    /// One coalesced seed per main-loop turn. See `scheduleCurrentValueSeed`.
    private var hasPendingCurrentValueSeed = false
    /// Test seam: the source of the most recent delivery to the subscribers.
    private(set) var lastNotificationSource:
        SubtitleEditorScrollNotificationSource?

    /// Live offset for late mirror registration; the KVO stream only reports
    /// changes after the observer exists.
    var currentContentOffsetY: CGFloat? {
        scrollView.map { max(0, $0.contentOffset.y) }
    }

    var isManualScrollActive: Bool {
        if isScrollbarDragging { return true }
        guard let scrollView else { return false }
        return scrollView.isDragging || scrollView.isTracking || scrollView.isDecelerating
    }

    deinit {
        BackgroundAnalysisInteractionGate.shared.setActive(
            false,
            for: .scrub,
            source: "subtitle_editor_scroll"
        )
        contentOffsetObservation?.invalidate()
        movementSettleTimer?.invalidate()
    }

    func attach(scrollView: UIScrollView) {
        guard self.scrollView !== scrollView else {
            scheduleCurrentValueSeed(source: .attachReentrySeed)
            return
        }
        // Sticky attachment: once the subtitle list's scroll view is bound,
        // the driver must never migrate to a different live scroll view.
        // Popup presentation (settings/STT/VAD/video-info all host their own
        // ScrollViews) can transiently steer the resolver's tree walk onto a
        // popup's scroll view; attaching it published that popup's offset 0,
        // reset the materialized row window to the document top and blanked
        // the visible rows until the next drag (owner 538 report). A new
        // scroll view is accepted only after the bound one dies with the
        // panel it belonged to.
        if let currentScrollView = self.scrollView,
           currentScrollView.window != nil,
           currentScrollView.bounds.height >= 20 {
            AutomationLogger.shared.log(
                "subtitle_editor_scroll_driver_foreign_attach_rejected",
                fields: [
                    "current_offset_y": .double(Double(currentScrollView.contentOffset.y)),
                    "foreign_offset_y": .double(Double(scrollView.contentOffset.y)),
                    "status": .string("rejected")
                ]
            )
            return
        }
        contentOffsetObservation?.invalidate()
        self.scrollView = scrollView
        // IMPORTANT!! `.initial` is deliberately absent. `attach` is reached
        // from `ResolverView.resolveIfNeeded()`, which runs inside
        // `updateUIView` and `layoutSubviews` — both SwiftUI view-update
        // phases. The `.initial` sample fired the subscribers there, and the
        // subtitle editor's subscriber writes `@State` (`scrollOffsetY`,
        // `isScrollMovementSettled`). The current value is delivered by the
        // deferred seed below instead; every real movement still arrives
        // synchronously through `.new`.
        contentOffsetObservation = scrollView.observe(\.contentOffset, options: [.new]) { [weak self] scrollView, _ in
            self?.notifyScrollOffset(
                max(0, scrollView.contentOffset.y),
                source: .liveScroll
            )
        }
        scheduleCurrentValueSeed(source: .attachSeed)
    }

    @discardableResult
    func scrollTo(y: CGFloat, animated: Bool = false) -> Bool {
        guard let scrollView else {
            return false
        }
        let maximumOffsetY = max(0, scrollView.contentSize.height - scrollView.bounds.height)
        let clampedTargetY = min(max(0, y), maximumOffsetY)
        scrollView.setContentOffset(CGPoint(x: 0, y: clampedTargetY), animated: animated)
        return true
    }

    /// Registration happens in `SubtitleEditorScrollViewResolver.updateUIView`,
    /// i.e. inside the SwiftUI view update. The handler therefore receives its
    /// first value on the next main-loop turn, never synchronously.
    func setOnScrollOffsetChanged(_ handler: @escaping (CGFloat) -> Void) {
        onScrollOffsetChanged = handler
        scheduleCurrentValueSeed(source: .handlerRegistrationSeed)
    }

    func setOnScrollMovementSettledChanged(_ handler: @escaping (Bool) -> Void) {
        onScrollMovementSettledChanged = handler
        scheduleCurrentValueSeed(source: .handlerRegistrationSeed)
    }

    /// Restates the current scroll position (and settle flag) to whichever
    /// handlers are registered when the turn runs.
    ///
    /// A seed carries no new information — the KVO stream reports every real
    /// movement — so deferring it cannot delay any surface. What it does remove
    /// is the `@State` write that every seed call site performed from inside a
    /// SwiftUI view update. Seeds coalesce: many registrations in one update
    /// produce one delivery.
    private func scheduleCurrentValueSeed(
        source: SubtitleEditorScrollNotificationSource
    ) {
        guard !hasPendingCurrentValueSeed else { return }
        hasPendingCurrentValueSeed = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.hasPendingCurrentValueSeed = false
            if let scrollView = self.scrollView {
                self.handleScrollOffset(
                    max(0, scrollView.contentOffset.y),
                    source: source
                )
            }
            self.onScrollMovementSettledChanged?(self.isMovementSettled)
        }
    }

    private func notifyScrollOffset(
        _ offsetY: CGFloat,
        source: SubtitleEditorScrollNotificationSource
    ) {
        let notify: () -> Void = { [weak self] in
            self?.handleScrollOffset(offsetY, source: source)
        }
        if Thread.isMainThread {
            notify()
        } else {
            DispatchQueue.main.async(execute: notify)
        }
    }

    private func handleScrollOffset(
        _ offsetY: CGFloat,
        source: SubtitleEditorScrollNotificationSource
    ) {
        lastNotificationSource = source
        // Diagnostic attribution only (no shipping behavior reads it): names
        // the view-update phase if one is still on the stack when subscribers
        // write their state.
        SubtitleEditorScrollNotificationPhaseProbe.noteDelivery(
            source: source,
            offsetY: offsetY
        )
        let didMove = lastNotifiedOffsetY.map { abs($0 - offsetY) > 0.5 } ?? false
        lastNotifiedOffsetY = offsetY
        if didMove {
            // Sampled before the settle flag flips, so the first movement of a
            // session is recorded as `begin` rather than as another `move`.
            let wasMoving = !isMovementSettled
            setMovementSettled(false)
            armMovementSettleTimer()
            emitScrollOwnershipProbe(
                offsetY: offsetY,
                isMoving: true,
                wasMoving: wasMoving,
                source: source
            )
        }
        onScrollOffsetChanged?(offsetY)
        onScrollOffsetChangedForScrollbar?(offsetY)
        onScrollOffsetChangedForScrubMirror?(offsetY)
    }

    /// One row per movement-session edge, plus at most one sampled row per
    /// `movementRowInterval` in between.
    ///
    /// `active_video_pan` is the field the owner's report needs: it is read from
    /// the video stage's live pan owner on the same main-actor turn that moved
    /// these pixels, so a single row states both facts at once instead of
    /// requiring a timestamp join across two event families.
    private func emitScrollOwnershipProbe(
        offsetY: CGFloat,
        isMoving: Bool,
        wasMoving: Bool,
        source: SubtitleEditorScrollNotificationSource
    ) {
        guard SubtitleEditorScrollLeakProbePolicy.emits(
            recordedRowCount: leakProbeRowCount
        ) else {
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        guard let phase = SubtitleEditorScrollLeakProbePolicy.phase(
            isMoving: isMoving,
            wasMoving: wasMoving,
            now: now,
            lastMovementRowAt: lastLeakProbeRowAt
        ) else {
            return
        }
        if isMoving {
            lastLeakProbeRowAt = now
        } else {
            lastLeakProbeRowAt = nil
        }
        leakProbeRowCount += 1
        let isTracking = scrollView?.isTracking ?? false
        let isDragging = scrollView?.isDragging ?? false
        let isDecelerating = scrollView?.isDecelerating ?? false
        let ownership = VideoStagePanOwnershipState.shared
        // The leaking path names itself. `is_user_driven` is true for three
        // different surfaces, and the one that survived every ownership fix —
        // the raw-touch scrollbar — was hiding inside it.
        let resolvedSource = SubtitleEditorScrollLeakProbePolicy.source(
            isTracking: isTracking,
            isDragging: isDragging,
            isDecelerating: isDecelerating,
            isScrollbarDragging: isScrollbarDragging,
            isScrubHandoffWindowOpen: SubtitleEditorScrollNotificationPhaseProbe
                .isHandoffAttributionWindowOpen,
            isSeedDelivery: source != .liveScroll
        )
        // The closing row is emitted by the settle timer, after the finger and
        // its flags are gone — and it is exactly the row that lands inside an
        // owned video pan. It reports the session's own writer, not the empty
        // state left behind it.
        let movementSource: SubtitleEditorScrollLeakProbePolicy.MovementSource
        if isMoving {
            movementSource = resolvedSource
            lastMovementSource = resolvedSource
        } else {
            movementSource = lastMovementSource ?? resolvedSource
            lastMovementSource = nil
        }
        AutomationLogger.shared.log(
            "subtitle_editor_scroll_offset_changed",
            fields: [
                "phase": .string(phase.rawValue),
                "offset_y": .double(Double(offsetY)),
                "source": .string(movementSource.rawValue),
                "is_user_driven": .bool(
                    SubtitleEditorScrollLeakProbePolicy.isUserDriven(
                        isTracking: isTracking,
                        isDragging: isDragging,
                        isDecelerating: isDecelerating,
                        isScrollbarDragging: isScrollbarDragging
                    )
                ),
                "active_video_pan": .bool(ownership.hasLivePanOwner),
                "video_pan_stage_id": .string(
                    ownership.panOwnerStageIdentifier ?? ""
                ),
                "is_tracking": .bool(isTracking),
                "is_dragging": .bool(isDragging),
                "is_decelerating": .bool(isDecelerating),
                "is_scrollbar_dragging": .bool(isScrollbarDragging),
                "is_scroll_enabled": .bool(scrollView?.isScrollEnabled ?? false),
                "notification_source": .string(source.rawValue),
                "row_index": .int(leakProbeRowCount)
            ]
        )
    }

    private func setMovementSettled(_ settled: Bool) {
        guard isMovementSettled != settled else { return }
        isMovementSettled = settled
        if settled {
            emitScrollOwnershipProbe(
                offsetY: lastNotifiedOffsetY ?? currentContentOffsetY ?? 0,
                isMoving: false,
                wasMoving: true,
                source: lastNotificationSource ?? .liveScroll
            )
        }
        BackgroundAnalysisInteractionGate.shared.setActive(
            !settled,
            for: .scrub,
            source: "subtitle_editor_scroll"
        )
        onScrollMovementSettledChanged?(settled)
    }

    private func armMovementSettleTimer() {
        if movementSettleTimer == nil {
            let timer = Timer(timeInterval: 3_600, repeats: true) { [weak self] timer in
                timer.fireDate = .distantFuture
                self?.setMovementSettled(true)
            }
            timer.fireDate = .distantFuture
            RunLoop.main.add(timer, forMode: .common)
            movementSettleTimer = timer
        }
        movementSettleTimer?.fireDate = Date(
            timeIntervalSinceNow: Self.movementSettleInterval
        )
    }
}

struct SubtitleEditorScrollViewResolver: UIViewRepresentable {
    let scrollDriver: SubtitleEditorScrollDriver
    let onScrollOffsetChanged: (CGFloat) -> Void
    let onScrollMovementSettledChanged: (Bool) -> Void

    func makeUIView(context: Context) -> UIView {
        let view = ResolverView(frame: .zero)
        scrollDriver.setOnScrollOffsetChanged(onScrollOffsetChanged)
        scrollDriver.setOnScrollMovementSettledChanged(onScrollMovementSettledChanged)
        view.isUserInteractionEnabled = false
        view.onResolveScrollView = { scrollView in
            scrollDriver.attach(scrollView: scrollView)
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard let resolverView = uiView as? ResolverView else {
            return
        }
        SubtitleEditorScrollNotificationPhaseProbe.withPhase(
            .scrollResolverUpdateUIView
        ) {
            scrollDriver.setOnScrollOffsetChanged(onScrollOffsetChanged)
            scrollDriver.setOnScrollMovementSettledChanged(onScrollMovementSettledChanged)
            resolverView.onResolveScrollView = { scrollView in
                scrollDriver.attach(scrollView: scrollView)
            }
            resolverView.resolveIfNeeded()
        }
    }

    private final class ResolverView: UIView {
        var onResolveScrollView: ((UIScrollView) -> Void)?

        // IMPORTANT!! Observation scope only — the probe pushes a name and pops
        // it, and nothing in this path reads the phase, so the resolve order is
        // byte-for-byte what it was. Left unwrapped, these two entry points
        // reported `none` (= "not in a view update") while being the most
        // likely violator: SwiftUI installs a representable's view from inside
        // its own update/layout pass, so a state write reached from here is a
        // view-update write that the probe was silently classifying as clean.
        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            SubtitleEditorScrollNotificationPhaseProbe.withPhase(
                .scrollResolverDidMoveToSuperview
            ) {
                resolveIfNeeded()
            }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            SubtitleEditorScrollNotificationPhaseProbe.withPhase(
                .scrollResolverDidMoveToWindow
            ) {
                resolveIfNeeded()
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            SubtitleEditorScrollNotificationPhaseProbe.withPhase(
                .scrollResolverLayoutSubviews
            ) {
                resolveIfNeeded()
            }
        }

        func resolveIfNeeded() {
            var currentView: UIView? = self
            while let candidate = currentView {
                if let scrollView = candidate as? UIScrollView,
                   isUsableSubtitleListScrollView(scrollView) {
                    onResolveScrollView?(scrollView)
                    return
                }
                if let scrollView = nearestUsableScrollView(in: candidate) {
                    onResolveScrollView?(scrollView)
                    return
                }
                currentView = candidate.superview
            }
        }

        private func nearestUsableScrollView(in root: UIView) -> UIScrollView? {
            var best: (scrollView: UIScrollView, score: CGFloat)?

            func visit(_ view: UIView, depth: Int) {
                if let scrollView = view as? UIScrollView,
                   isUsableSubtitleListScrollView(scrollView) {
                    let area = max(0, scrollView.bounds.width) * max(0, scrollView.bounds.height)
                    let score = area - CGFloat(depth) * 1_000
                    if best == nil || score > best!.score {
                        best = (scrollView, score)
                    }
                }
                for subview in view.subviews {
                    visit(subview, depth: depth + 1)
                }
            }

            visit(root, depth: 0)
            return best?.scrollView
        }

        private func isUsableSubtitleListScrollView(_ scrollView: UIScrollView) -> Bool {
            guard !(scrollView is UITextView) else { return false }
            return scrollView.bounds.height >= 20
        }
    }
}
