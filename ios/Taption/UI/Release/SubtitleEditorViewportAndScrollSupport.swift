import SwiftUI
import Combine
import UIKit

struct SubtitleEditorViewportWindowResolution {
    let range: Range<Int>
    let topSpacerHeight: CGFloat
    let bottomSpacerHeight: CGFloat
    let contentHeight: CGFloat
}

/// Keeps the O(n) prefix-offset/index build behind the document revision and
/// serves O(log n) viewport windows on scroll/playback ticks.
final class SubtitleEditorViewportWindowCache: ObservableObject {
    private var lastSignature: SubtitleEditorViewportIndexInvalidationPolicy.Signature?
    private var index = SubtitleEditorViewportIndex(subtitles: [])
    private var retainedRange: Range<Int>?
    private var lastContentOffsetY: CGFloat?
    private var lastMovementDirection = SubtitleEditorViewportWindowPolicy.MovementDirection.stationary
    private var exactIndexBuildTask: Task<SubtitleEditorViewportIndexBuildResult, Never>?
    private var exactIndexBuildGeneration = 0
    private var lastFocusAnchorDiagnosticAt: TimeInterval?

    /// Bumped every time a width-aware exact index replaces the synchronous
    /// approximate one. The approximate index counts explicit newlines only,
    /// so a row that soft-wraps is one line too short until this lands.
    /// Surfaces that snapshot row heights (the retained scrub transcript) must
    /// fold this into their layout key, otherwise they keep drawing the
    /// approximate heights while the shipping list has already switched to the
    /// exact ones — which reads as the editor changing between scrolling and
    /// resting.
    private(set) var installedIndexGeneration = 0

    var contentHeight: CGFloat {
        index.contentHeight
    }

    func resolve(
        subtitlesRevision: Int,
        subtitles: [SubtitleSegment],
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
            displayScale: displayScale,
            metrics: buildMetrics
        )
        let action = SubtitleEditorViewportIndexInvalidationPolicy.action(
            previous: lastSignature,
            next: signature,
            installedRowCount: index.rowCount
        )
        if action != .keepInstalledIndex {
            let approximateBuildStarted = ProcessInfo.processInfo.systemUptime
            if action == .rebuildFromApproximate {
                // Keep the first editor render inside the interaction budget.
                // Exact width-aware wrapping for every subtitle is independent
                // of project truth and can be prepared on another core; the
                // lightweight index provides immediate rows, scrolling and hit
                // testing in the meantime.
                // Probe scope (measurement only): this O(n) rebuild runs inside
                // a SwiftUI body evaluation, so when it fires during an armed
                // gesture it must be named instead of folding into
                // `unattributed`.
                MainActorStallProbe.shared.beginScope("subtitle_editor_viewport_index_rebuild")
                index = SubtitleEditorViewportIndex(
                    subtitles: subtitles,
                    settings: settings,
                    maxLineCount: maxLineCount
                )
                MainActorStallProbe.shared.endScope("subtitle_editor_viewport_index_rebuild")
                retainedRange = nil
            }
            // `.preserveInstalledIndexAndRebuild` intentionally leaves `index`
            // and `retainedRange` untouched: the materialized rows keep their
            // current offsets (zero blank frames) while the background pass
            // rebuilds the exact index for the new inputs.
            lastSignature = signature
            scheduleExactIndexBuild(
                signature: signature,
                subtitles: subtitles,
                metrics: buildMetrics,
                rebuildAction: action,
                approximateBuildElapsedMS: max(
                    0,
                    ProcessInfo.processInfo.systemUptime - approximateBuildStarted
                ) * 1_000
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

    private func scheduleExactIndexBuild(
        signature: SubtitleEditorViewportIndexInvalidationPolicy.Signature,
        subtitles: [SubtitleSegment],
        metrics: SubtitleEditorViewportIndexBuildMetrics,
        rebuildAction: SubtitleEditorViewportIndexInvalidationPolicy.Action,
        approximateBuildElapsedMS: Double
    ) {
        let subtitlesRevision = signature.subtitlesRevision
        exactIndexBuildTask?.cancel()
        exactIndexBuildGeneration = exactIndexBuildGeneration == Int.max
            ? 1
            : exactIndexBuildGeneration + 1
        let generation = exactIndexBuildGeneration
        let started = ProcessInfo.processInfo.systemUptime
        let task = Task.detached(priority: .userInitiated) {
            // Geometry commonly settles twice while the project shell replaces
            // the browser. Debounce the exact all-row pass so the obsolete
            // width is cancelled before it consumes a core. Do not map the
            // complete subtitle document on the main actor before this gate:
            // an ㄴ-handle drag produced 75 schedules for 648 rows while only
            // 16 survived the debounce in the attached iPad log.
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else {
                return SubtitleEditorViewportIndexBuildResult(
                    rowOffsets: [],
                    rowIndexByID: [:]
                )
            }
            let items = subtitles.map {
                SubtitleEditorViewportIndexBuildItem(
                    id: $0.id,
                    text: $0.text,
                    isGap: $0.isGap
                )
            }
            AutomationLogger.shared.log(
                "subtitle_editor_viewport_index_background_started",
                fields: [
                    "subtitle_count": .int(items.count),
                    "subtitles_revision": .int(subtitlesRevision),
                    "approximate_build_elapsed_ms": .double(approximateBuildElapsedMS),
                    "rebuild_action": .string(
                        rebuildAction == .preserveInstalledIndexAndRebuild
                            ? "preserve_installed_rows"
                            : "approximate_swap"
                    ),
                    "mapping_actor": .string("detached_after_debounce"),
                    "status": .string("started")
                ]
            )
            return SubtitleEditorViewportIndexBuilder.build(
                items: items,
                metrics: metrics
            )
        }
        exactIndexBuildTask = task
        Task { @MainActor [weak self] in
            let result = await task.value
            guard let self,
                  !task.isCancelled,
                  self.exactIndexBuildGeneration == generation,
                  self.lastSignature?.subtitlesRevision == subtitlesRevision,
                  result.rowOffsets.count == subtitles.count + 1,
                  result.rowIndexByID.count == subtitles.count else {
                return
            }
            // Probe scope (measurement only): the install itself is O(1) swaps,
            // but `objectWillChange` schedules a full editor re-render. Naming
            // the block ties a mid-gesture install to this suspect in the
            // stall row (130 installs were observed in one 538 session).
            MainActorStallProbe.shared.beginScope("subtitle_editor_viewport_index_install")
            self.index = SubtitleEditorViewportIndex(
                rowOffsets: result.rowOffsets,
                rowIndexByID: result.rowIndexByID
            )
            self.installedIndexGeneration = self.installedIndexGeneration == Int.max
                ? 0
                : self.installedIndexGeneration + 1
            self.retainedRange = nil
            self.exactIndexBuildTask = nil
            AutomationLogger.shared.log(
                "subtitle_editor_viewport_index_background_completed",
                fields: [
                    "subtitle_count": .int(subtitles.count),
                    "subtitles_revision": .int(subtitlesRevision),
                    "background_build_elapsed_ms": .double(
                        max(0, ProcessInfo.processInfo.systemUptime - started) * 1_000
                    ),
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
        uiView.updateScrollbarAppearance()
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
            trackView.backgroundColor = UIColor(
                red: 17 / 255,
                green: 24 / 255,
                blue: 28 / 255,
                alpha: SubtitleEditorPanelLayoutMetrics.scrollbarTrackOpacity
            )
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

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            let touchCaptureWidth: CGFloat = 16
            return point.x >= bounds.width - touchCaptureWidth && point.y >= 0 && point.y <= bounds.height
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            updateScrollbarAppearance()
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            scrollDriver?.isScrollbarDragging = true
            beginTrackingTouches(touches)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            handleTouches(touches)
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
    var onScrollOffsetChangedForScrollbar: ((CGFloat) -> Void)?
    var isScrollbarDragging: Bool = false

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
            notifyCurrentContentOffset()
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
        contentOffsetObservation = scrollView.observe(\.contentOffset, options: [.initial, .new]) { [weak self] scrollView, _ in
            self?.notifyScrollOffset(max(0, scrollView.contentOffset.y))
        }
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

    func setOnScrollOffsetChanged(_ handler: @escaping (CGFloat) -> Void) {
        onScrollOffsetChanged = handler
        notifyCurrentContentOffset()
    }

    func setOnScrollMovementSettledChanged(_ handler: @escaping (Bool) -> Void) {
        onScrollMovementSettledChanged = handler
        handler(isMovementSettled)
    }

    private func notifyCurrentContentOffset() {
        guard let scrollView else {
            return
        }
        notifyScrollOffset(max(0, scrollView.contentOffset.y))
    }

    private func notifyScrollOffset(_ offsetY: CGFloat) {
        let notify: () -> Void = { [weak self] in
            self?.handleScrollOffset(offsetY)
        }
        if Thread.isMainThread {
            notify()
        } else {
            DispatchQueue.main.async(execute: notify)
        }
    }

    private func handleScrollOffset(_ offsetY: CGFloat) {
        let didMove = lastNotifiedOffsetY.map { abs($0 - offsetY) > 0.5 } ?? false
        lastNotifiedOffsetY = offsetY
        if didMove {
            setMovementSettled(false)
            armMovementSettleTimer()
        }
        onScrollOffsetChanged?(offsetY)
        onScrollOffsetChangedForScrollbar?(offsetY)
    }

    private func setMovementSettled(_ settled: Bool) {
        guard isMovementSettled != settled else { return }
        isMovementSettled = settled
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
        scrollDriver.setOnScrollOffsetChanged(onScrollOffsetChanged)
        scrollDriver.setOnScrollMovementSettledChanged(onScrollMovementSettledChanged)
        resolverView.onResolveScrollView = { scrollView in
            scrollDriver.attach(scrollView: scrollView)
        }
        resolverView.resolveIfNeeded()
    }

    private final class ResolverView: UIView {
        var onResolveScrollView: ((UIScrollView) -> Void)?

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            resolveIfNeeded()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            resolveIfNeeded()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            resolveIfNeeded()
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
