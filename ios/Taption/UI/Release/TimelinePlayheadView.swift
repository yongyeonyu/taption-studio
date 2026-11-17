import SwiftUI
import Foundation

// PreferenceKey for measuring widget widths
struct PlayheadWidgetWidthPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct PlayheadSubtitleMeasurementPolicy {
    static let fallbackWidth: CGFloat = 240

    static func acceptsWidthMeasurement(_ width: CGFloat) -> Bool {
        width.isFinite && width > 0
    }
}

enum PlayheadSubtitleTextLayoutPolicy {
    static func usesTwoLineLayout(_ text: String) -> Bool {
        text.unicodeScalars.contains { CharacterSet.newlines.contains($0) }
    }

    static func lineLimit(for text: String) -> Int {
        usesTwoLineLayout(text) ? 2 : 1
    }

    static func usesFixedHorizontalSize(for text: String) -> Bool {
        !usesTwoLineLayout(text)
    }
}

enum PlayheadSubtitlePreviewColorPolicy {
    static let activeSubtitleForegroundHex = "#FFF200"

    static var activeSubtitleForeground: Color {
        EditorAccentThemeRuntime.currentTheme.subtitlePreviewAccent
    }

    static func usesActiveSubtitleForeground(for text: String) -> Bool {
        !text.isEmpty
    }
}

struct PlayheadUnifiedOverlayPlacement: Equatable {
    let timeX: CGFloat
    let subtitleX: CGFloat
    let timeWidth: CGFloat
    let subtitleWidth: CGFloat
}

struct PlayheadPlacementTransactionDiagnostics: Equatable {
    let lineX: CGFloat
    let handleCenterX: CGFloat
    let handleCenterY: CGFloat
    let gripCenterX: CGFloat
    let gripCenterY: CGFloat
    let gripRestingCenterY: CGFloat
    let handleTouchCenterY: CGFloat
    let expectedRailMinY: CGFloat
    let expectedRailMaxY: CGFloat
    let dragIntent: String
    let visualPositionSource: String
    let liveProjectionX: CGFloat
    let liveProjectionVisualPositionSuppressed: Bool

    init(
        lineX: CGFloat,
        handleCenterX: CGFloat,
        handleCenterY: CGFloat,
        gripCenterX: CGFloat,
        gripCenterY: CGFloat,
        gripRestingCenterY: CGFloat,
        handleTouchCenterY: CGFloat,
        expectedRailMinY: CGFloat,
        expectedRailMaxY: CGFloat,
        dragIntent: String,
        visualPositionSource: String = "base_visible_playhead",
        liveProjectionX: CGFloat? = nil,
        liveProjectionVisualPositionSuppressed: Bool = false
    ) {
        self.lineX = lineX
        self.handleCenterX = handleCenterX
        self.handleCenterY = handleCenterY
        self.gripCenterX = gripCenterX
        self.gripCenterY = gripCenterY
        self.gripRestingCenterY = gripRestingCenterY
        self.handleTouchCenterY = handleTouchCenterY
        self.expectedRailMinY = expectedRailMinY
        self.expectedRailMaxY = expectedRailMaxY
        self.dragIntent = dragIntent
        self.visualPositionSource = visualPositionSource
        self.liveProjectionX = liveProjectionX ?? lineX
        self.liveProjectionVisualPositionSuppressed = liveProjectionVisualPositionSuppressed
    }

    var handleLineDesyncPx: CGFloat {
        abs(handleCenterX - lineX)
    }

    var gripLineDesyncPx: CGFloat {
        abs(gripCenterX - lineX)
    }

    var liveProjectionLeadPx: CGFloat {
        abs(liveProjectionX - lineX)
    }

    var handleYOutOfRail: Bool {
        PlayheadPlacementTransactionDiagnosticPolicy.isHandleYOutOfRail(
            handleCenterY: handleCenterY,
            railMinY: expectedRailMinY,
            railMaxY: expectedRailMaxY
        )
    }

    var gripDetachedWhileIdle: Bool {
        PlayheadPlacementTransactionDiagnosticPolicy.isGripDetachedWhileIdle(
            gripCenterY: gripCenterY,
            gripRestingCenterY: gripRestingCenterY,
            dragIntent: dragIntent
        )
    }
}

enum PlayheadPlacementTransactionDiagnosticPolicy {
    static let tolerance: CGFloat = 0.5

    static func redGripCenterY(gripRestingCenterY: CGFloat, dragOffsetY: CGFloat) -> CGFloat {
        return gripRestingCenterY + SubtitleSegmentSliceGesture.playheadSliceOffsetY(
            translationY: dragOffsetY,
            maxOffsetY: abs(dragOffsetY)
        )
    }

    static func dragIntent(
        visualState: PlayheadVisualState,
        sliceOffsetY: CGFloat
    ) -> String {
        if abs(sliceOffsetY) > tolerance {
            return "slice_visual_offset"
        }
        if visualState == .moving {
            return "playhead_drag"
        }
        return "idle"
    }

    static func isHandleYOutOfRail(
        handleCenterY: CGFloat,
        railMinY: CGFloat,
        railMaxY: CGFloat
    ) -> Bool {
        guard handleCenterY.isFinite,
              railMinY.isFinite,
              railMaxY.isFinite,
              railMaxY >= railMinY else {
            return true
        }
        return handleCenterY < railMinY - tolerance
            || handleCenterY > railMaxY + tolerance
    }

    static func isGripDetachedWhileIdle(
        gripCenterY: CGFloat,
        gripRestingCenterY: CGFloat,
        dragIntent: String
    ) -> Bool {
        guard dragIntent == "idle",
              gripCenterY.isFinite,
              gripRestingCenterY.isFinite else {
            return false
        }
        return abs(gripCenterY - gripRestingCenterY) > tolerance
    }
}

enum PlayheadWidgetPlacementDiagnosticPolicy {
    static let playbackOKSampleInterval: TimeInterval = 2.0

    static func shouldEvaluate(isInteractionActive: Bool) -> Bool {
        !isInteractionActive
    }

    static func shouldLog(
        signatureChanged: Bool,
        layoutSignatureChanged: Bool,
        isPlaying: Bool,
        isFailure: Bool,
        elapsedSinceLastLog: TimeInterval?
    ) -> Bool {
        guard signatureChanged else { return false }
        if !isPlaying || isFailure { return true }
        guard let elapsedSinceLastLog else { return false }
        if layoutSignatureChanged { return elapsedSinceLastLog >= playbackOKSampleInterval }
        return elapsedSinceLastLog >= playbackOKSampleInterval
    }
}

enum PlayheadUnifiedOverlayPlacementPolicy {
    static let sideInset: CGFloat = 4
    static let playheadGap: CGFloat = 2
    static let widgetGap: CGFloat = 4
    static let minimumTimeWidgetWidth: CGFloat = 108
    static let minimumSubtitleWidgetWidth: CGFloat = PlayheadSubtitleMeasurementPolicy.fallbackWidth
    static let fallbackTimeWidgetMeasuredWidth: CGFloat = minimumTimeWidgetWidth

    static func resolve(
        showTime: Bool,
        showSubtitle: Bool,
        playheadX: CGFloat,
        viewportWidth: CGFloat,
        measuredTimeWidth: CGFloat,
        measuredSubtitleWidth: CGFloat
    ) -> PlayheadUnifiedOverlayPlacement {
        let width = max(0, viewportWidth)
        let x = min(max(0, playheadX), width)
        let timeWidth = sanitizedWidth(
            measuredTimeWidth,
            viewportWidth: width,
            minimumWidth: minimumTimeWidgetWidth
        )
        let subtitleWidth = sanitizedWidth(
            measuredSubtitleWidth,
            viewportWidth: width,
            minimumWidth: minimumSubtitleWidgetWidth
        )

        var timeX: CGFloat = 0
        var subtitleX: CGFloat = 0

        if showTime && showSubtitle {
            let leftLimit = timeWidth + playheadGap + sideInset
            let rightLimit = width - subtitleWidth - playheadGap - sideInset

            if leftLimit >= rightLimit {
                timeX = clampedOrigin(x - playheadGap - timeWidth, widgetWidth: timeWidth, viewportWidth: width)
                subtitleX = clampedOrigin(timeX + timeWidth + widgetGap, widgetWidth: subtitleWidth, viewportWidth: width)
                if subtitleX < timeX + timeWidth + widgetGap {
                    timeX = clampedOrigin(subtitleX - widgetGap - timeWidth, widgetWidth: timeWidth, viewportWidth: width)
                }
            } else if x < leftLimit {
                timeX = sideInset
                subtitleX = clampedOrigin(timeX + timeWidth + widgetGap, widgetWidth: subtitleWidth, viewportWidth: width)
            } else if x > rightLimit {
                subtitleX = clampedOrigin(width - sideInset - subtitleWidth, widgetWidth: subtitleWidth, viewportWidth: width)
                timeX = clampedOrigin(subtitleX - widgetGap - timeWidth, widgetWidth: timeWidth, viewportWidth: width)
            } else {
                // Owner 07-18: time/frame hugs the LEFT side of the playhead;
                // subtitle preview starts immediately on its RIGHT.
                timeX = clampedOrigin(
                    x - playheadGap - timeWidth,
                    widgetWidth: timeWidth,
                    viewportWidth: width
                )
                subtitleX = clampedOrigin(
                    x + playheadGap,
                    widgetWidth: subtitleWidth,
                    viewportWidth: width
                )
            }
        } else if showTime {
            timeX = clampedOrigin(
                x - playheadGap - timeWidth,
                widgetWidth: timeWidth,
                viewportWidth: width
            )
        } else if showSubtitle {
            subtitleX = clampedOrigin(x + playheadGap, widgetWidth: subtitleWidth, viewportWidth: width)
        }

        return PlayheadUnifiedOverlayPlacement(
            timeX: timeX,
            subtitleX: subtitleX,
            timeWidth: timeWidth,
            subtitleWidth: subtitleWidth
        )
    }

    static func hasMinimumWidthViolation(
        appliedWidth: CGFloat,
        requiredMinimumWidth: CGFloat,
        viewportWidth: CGFloat,
        tolerance: CGFloat = 0.5
    ) -> Bool {
        let availableWidth = viewportWidth - sideInset * 2
        guard availableWidth >= requiredMinimumWidth else { return false }
        return appliedWidth + tolerance < requiredMinimumWidth
    }

    static func hasPendingMeasuredWidthExpansion(
        appliedWidth: CGFloat,
        measuredWidth: CGFloat,
        viewportWidth: CGFloat,
        tolerance: CGFloat = 0.5
    ) -> Bool {
        guard measuredWidth.isFinite, measuredWidth > 0 else { return false }
        let availableWidth = max(0, viewportWidth - sideInset * 2)
        guard availableWidth > 0 else { return false }
        let expectedWidth = min(measuredWidth, availableWidth)
        return appliedWidth + tolerance < expectedWidth
    }

    private static func sanitizedWidth(
        _ measuredWidth: CGFloat,
        viewportWidth: CGFloat,
        minimumWidth: CGFloat
    ) -> CGFloat {
        let maximumWidth = max(0, viewportWidth - sideInset * 2)
        guard maximumWidth > 0 else { return 0 }
        let widthFloor = min(minimumWidth, maximumWidth)
        guard measuredWidth.isFinite, measuredWidth > 0 else {
            return widthFloor
        }
        return min(max(widthFloor, measuredWidth), maximumWidth)
    }

    private static func clampedOrigin(
        _ origin: CGFloat,
        widgetWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        let maxOrigin = max(sideInset, viewportWidth - sideInset - widgetWidth)
        return min(max(sideInset, origin), maxOrigin)
    }
}

nonisolated enum PlayheadReadoutVisualContract {
    static let cornerRadius: CGFloat = 4
}

// Decoupled Time/Frame Widget (placed on the left of the tail line)
struct PlayheadTimeFrameWidget: View {
    let timeText: String
    let frameText: String
    let onTap: (() -> Void)?
    let onWidthMeasured: (CGFloat) -> Void

    @Environment(\.editorInterfaceSettings) private var settings

    var body: some View {
        let size = CGFloat(8 + settings.displayedTextSizeStep + 5)
        VStack(alignment: .leading, spacing: 1) {
            // Owner batch 2026-08-04 #9c: both readouts use the shared
            // monospaced timecode metric so the playhead widget and the
            // subtitle-editor time tags share one numeric face.
            Text(timeText)
                .font(TaptionTypographyMetrics.timecodeFont(size: size, weight: .bold))
                .foregroundStyle(settings.palette.primaryText)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("widget.playhead.time_frame")
            Text(frameText)
                .font(TaptionTypographyMetrics.timecodeFont(size: size, weight: .heavy))
                .foregroundStyle(settings.palette.infoAccentColor)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, TaptionDesignMetrics.tightSpacing)
        .padding(.vertical, 3)
        .background(settings.palette.surfaceRecessed.opacity(0.92))
        .cornerRadius(PlayheadReadoutVisualContract.cornerRadius)
        .contentShape(Rectangle())
        .onTapGesture {
            onTap?()
        }
        .background(
            GeometryReader { proxy in
                Color.clear
                    .preference(key: PlayheadWidgetWidthPreferenceKey.self, value: proxy.size.width)
            }
        )
        .onPreferenceChange(PlayheadWidgetWidthPreferenceKey.self) { width in
            if width > 0 {
                onWidthMeasured(width)
            }
        }
    }
}

// Decoupled Subtitle Preview Widget (placed on the right of tail line)
struct PlayheadSubtitleWidget: View {
    let activeSubtitleText: String
    let isPlaying: Bool
    let onWidthMeasured: (CGFloat) -> Void

    @Environment(\.editorInterfaceSettings) private var settings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        let size = CGFloat(8 + settings.displayedTextSizeStep + 5)
        let displayText = activeSubtitleText.isEmpty
            ? appUILocalization.text(AppUIStrings.playheadNoSubtitleMessage)
            : activeSubtitleText
        let usesActiveForeground = PlayheadSubtitlePreviewColorPolicy
            .usesActiveSubtitleForeground(for: activeSubtitleText)
        Text(displayText)
            .accessibilityIdentifier("widget.playhead.subtitle_preview")
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(
                usesActiveForeground
                    ? PlayheadSubtitlePreviewColorPolicy.activeSubtitleForeground
                    : settings.palette.mutedText
            )
            .lineLimit(PlayheadSubtitleTextLayoutPolicy.lineLimit(for: displayText))
            .fixedSize(
                horizontal: PlayheadSubtitleTextLayoutPolicy.usesFixedHorizontalSize(for: displayText),
                vertical: true
            )
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(settings.palette.surfaceRecessed.opacity(0.92))
            .cornerRadius(PlayheadReadoutVisualContract.cornerRadius)
            .overlay(
                RoundedRectangle(cornerRadius: PlayheadReadoutVisualContract.cornerRadius)
                    .stroke(settings.palette.border, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.35), radius: 3, y: 1)
            .background {
                GeometryReader { proxy in
                    Color.clear
                        .preference(key: PlayheadWidgetWidthPreferenceKey.self, value: proxy.size.width)
                }
            }
            .onPreferenceChange(PlayheadWidgetWidthPreferenceKey.self) { width in
                if PlayheadSubtitleMeasurementPolicy.acceptsWidthMeasurement(width) {
                    onWidthMeasured(width)
                }
            }
    }
}

// Bounds-aware unified container for decoupled widgets
struct PlayheadUnifiedOverlayView: View {
    let timeText: String
    let frameText: String
    let activeSubtitleText: String
    /// Exact project frame the widget's time/frame text was rendered for.
    ///
    /// IMPORTANT!! Owner contract 8 makes one frame-based variable the reference
    /// point for every surface, but `playhead_time_widget_placement_sample`
    /// carried no frame field at all, so a device log could never join the
    /// widget to the `timeline_drag_surface_frame_sync` lane record that covers
    /// the same instant — the widget was structurally fail-open. This is
    /// diagnostic payload only: it is deliberately kept OUT of both placement
    /// signatures so a moving playhead cannot turn a placement diagnostic into a
    /// per-frame log write.
    let projectFrame: Int
    let totalFrames: Int
    let clampedXPosition: CGFloat
    let viewportWidth: CGFloat
    let rulerHeight: CGFloat
    let isPlaying: Bool
    let placementDiagnostics: PlayheadPlacementTransactionDiagnostics
    /// Top-aligns both readouts on the lane top (iPhone portrait) instead of
    /// centering them on the ruler, which pushed half of the taller badge up
    /// into the transport pill.
    var hangsBelowLaneTop = false
    let onTapTimeFrame: (() -> Void)?

    @State private var measuredTimeWidth: CGFloat = PlayheadUnifiedOverlayPlacementPolicy.fallbackTimeWidgetMeasuredWidth
    @State private var measuredSubtitleWidth: CGFloat = PlayheadSubtitleMeasurementPolicy.fallbackWidth
    @State private var lastTimeFramePlacementDiagnosticSignature: String?
    @State private var lastTimeFramePlacementDiagnosticLayoutSignature: String?
    @State private var lastTimeFramePlacementDiagnosticUptime: TimeInterval?
    @State private var coalescedTimeFramePlacementDiagnosticCount = 0
    @Environment(\.editorInterfaceSettings) private var settings

    var body: some View {
        let showTime = settings.showsTimeFrameWidget
            && settings.timeFrameWidgetLocation == .playhead
        let showSub = settings.showsSubtitlePreviewWidget
        let placement = PlayheadUnifiedOverlayPlacementPolicy.resolve(
            showTime: showTime,
            showSubtitle: showSub,
            playheadX: clampedXPosition,
            viewportWidth: viewportWidth,
            measuredTimeWidth: measuredTimeWidth,
            measuredSubtitleWidth: measuredSubtitleWidth
        )

        return Group {
            if showTime || showSub {
                ZStack(alignment: .topLeading) {
                    if showTime {
                        PlayheadTimeFrameWidget(timeText: timeText, frameText: frameText, onTap: onTapTimeFrame) { width in
                            if abs(measuredTimeWidth - width) >= 0.5 {
                                measuredTimeWidth = width
                            }
                        }
                        .frame(minWidth: placement.timeWidth, alignment: .leading)
                        .frame(height: rulerHeight, alignment: hangsBelowLaneTop ? .top : .center)
                        .offset(x: placement.timeX)
                    }

                    if showSub {
                        PlayheadSubtitleWidget(activeSubtitleText: activeSubtitleText, isPlaying: isPlaying) { width in
                            if abs(measuredSubtitleWidth - width) >= 0.5 {
                                measuredSubtitleWidth = width
                            }
                        }
                        .frame(minWidth: placement.subtitleWidth, alignment: .leading)
                        .frame(minHeight: rulerHeight, alignment: hangsBelowLaneTop ? .top : .center)
                        .offset(x: placement.subtitleX)
                    }
                }
                .frame(minHeight: rulerHeight)
                .offset(y: hangsBelowLaneTop ? laneHangOffset : 0)
                .onAppear {
                    recordTimeFrameWidgetPlacementDiagnosticIfNeeded(
                        placement: placement,
                        showTime: showTime,
                        showSubtitle: showSub
                    )
                }
                .onChange(of: placement) { _, newPlacement in
                    recordTimeFrameWidgetPlacementDiagnosticIfNeeded(
                        placement: newPlacement,
                        showTime: showTime,
                        showSubtitle: showSub
                    )
                }
            }
        }
    }

    /// The ruler's upper band above the second marks stays empty; the phone
    /// transport pill ends there, so the readouts start just below it.
    private var laneHangOffset: CGFloat {
        rulerHeight * TimelineWaveformPlayheadMetrics.rulerSecondMarkTopY
            / TimelineWaveformPlayheadMetrics.rulerHeight + 2
    }

    private func recordTimeFrameWidgetPlacementDiagnosticIfNeeded(
        placement: PlayheadUnifiedOverlayPlacement,
        showTime: Bool,
        showSubtitle: Bool
    ) {
        guard showTime,
              PlayheadWidgetPlacementDiagnosticPolicy.shouldEvaluate(
                isInteractionActive:
                    BackgroundAnalysisInteractionGate.shared
                        .isInteractionActive
                    || TimelineInputFramePresentationTransaction.shared
                        .activeGeneration != nil
              ) else {
            return
        }
        let tolerance: CGFloat = 0.5
        let timeWidthExpansionPending = PlayheadUnifiedOverlayPlacementPolicy.hasPendingMeasuredWidthExpansion(
            appliedWidth: placement.timeWidth,
            measuredWidth: measuredTimeWidth,
            viewportWidth: viewportWidth,
            tolerance: tolerance
        )
        let subtitleWidthExpansionPending = showSubtitle
            && PlayheadUnifiedOverlayPlacementPolicy.hasPendingMeasuredWidthExpansion(
                appliedWidth: placement.subtitleWidth,
                measuredWidth: measuredSubtitleWidth,
                viewportWidth: viewportWidth,
                tolerance: tolerance
            )
        guard !timeWidthExpansionPending && !subtitleWidthExpansionPending else {
            return
        }
        let sideInset = PlayheadUnifiedOverlayPlacementPolicy.sideInset
        let playheadGap = PlayheadUnifiedOverlayPlacementPolicy.playheadGap
        let expectedLeftWhenSpaceAvailable = clampedXPosition - playheadGap - placement.timeWidth >= sideInset
        let timeMaxX = placement.timeX + placement.timeWidth
        let subtitleMaxX = placement.subtitleX + placement.subtitleWidth
        let timeMinimumWidthViolation = PlayheadUnifiedOverlayPlacementPolicy.hasMinimumWidthViolation(
            appliedWidth: placement.timeWidth,
            requiredMinimumWidth: PlayheadUnifiedOverlayPlacementPolicy.minimumTimeWidgetWidth,
            viewportWidth: viewportWidth,
            tolerance: tolerance
        )
        let subtitleMinimumWidthViolation = showSubtitle
            && PlayheadUnifiedOverlayPlacementPolicy.hasMinimumWidthViolation(
                appliedWidth: placement.subtitleWidth,
                requiredMinimumWidth: PlayheadUnifiedOverlayPlacementPolicy.minimumSubtitleWidgetWidth,
                viewportWidth: viewportWidth,
                tolerance: tolerance
            )
        let isOutOfBounds = placement.timeX < sideInset - tolerance
            || timeMaxX > viewportWidth - sideInset + tolerance
        let isUnexpectedRightSide = expectedLeftWhenSpaceAvailable
            && placement.timeX >= clampedXPosition - tolerance
        let overlapsPlayheadWhenSpaceAvailable = expectedLeftWhenSpaceAvailable
            && timeMaxX > clampedXPosition - playheadGap + tolerance
        let placementSide: String = {
            if timeMaxX <= clampedXPosition - playheadGap + tolerance {
                return "left"
            }
            if placement.timeX >= clampedXPosition + playheadGap - tolerance {
                return "right"
            }
            return "overlap"
        }()
        let signature = [
            roundedSignature(placement.timeX),
            roundedSignature(placement.timeWidth),
            roundedSignature(placement.subtitleWidth),
            roundedSignature(viewportWidth),
            roundedSignature(clampedXPosition),
            placementSide,
            isOutOfBounds ? "1" : "0",
            isUnexpectedRightSide ? "1" : "0",
            overlapsPlayheadWhenSpaceAvailable ? "1" : "0",
            timeMinimumWidthViolation ? "1" : "0",
            subtitleMinimumWidthViolation ? "1" : "0"
        ].joined(separator: "|")
        let layoutSignature = [
            roundedSignature(placement.timeWidth),
            roundedSignature(placement.subtitleWidth),
            roundedSignature(viewportWidth),
            placementSide,
            isOutOfBounds ? "1" : "0",
            isUnexpectedRightSide ? "1" : "0",
            overlapsPlayheadWhenSpaceAvailable ? "1" : "0",
            timeMinimumWidthViolation ? "1" : "0",
            subtitleMinimumWidthViolation ? "1" : "0"
        ].joined(separator: "|")
        let now = ProcessInfo.processInfo.systemUptime
        let signatureChanged = lastTimeFramePlacementDiagnosticSignature != signature
        let layoutSignatureChanged = lastTimeFramePlacementDiagnosticLayoutSignature != layoutSignature
        let isFailure = isOutOfBounds
            || isUnexpectedRightSide
            || overlapsPlayheadWhenSpaceAvailable
            || timeMinimumWidthViolation
            || subtitleMinimumWidthViolation
            || placementDiagnostics.handleLineDesyncPx > tolerance
            || placementDiagnostics.gripLineDesyncPx > tolerance
            || placementDiagnostics.handleYOutOfRail
            || placementDiagnostics.gripDetachedWhileIdle
        let elapsedSinceLastLog = lastTimeFramePlacementDiagnosticUptime.map { now - $0 }
        guard PlayheadWidgetPlacementDiagnosticPolicy.shouldLog(
            signatureChanged: signatureChanged,
            layoutSignatureChanged: layoutSignatureChanged,
            isPlaying: isPlaying,
            isFailure: isFailure,
            elapsedSinceLastLog: elapsedSinceLastLog
        ) else {
            if signatureChanged {
                coalescedTimeFramePlacementDiagnosticCount += 1
            }
            return
        }
        let coalescedCount = coalescedTimeFramePlacementDiagnosticCount
        coalescedTimeFramePlacementDiagnosticCount = 0
        lastTimeFramePlacementDiagnosticSignature = signature
        lastTimeFramePlacementDiagnosticLayoutSignature = layoutSignature
        lastTimeFramePlacementDiagnosticUptime = now

        AutomationLogger.shared.log(
            "playhead_time_widget_placement_sample",
            fields: [
                // Contract 8 join key. Without it this record could not be
                // matched against the lane record for the same instant.
                "project_frame": .int(projectFrame),
                "total_frames": .int(totalFrames),
                "playhead_time_widget_origin_x": .double(round2(Double(placement.timeX))),
                "playhead_time_widget_width": .double(round2(Double(placement.timeWidth))),
                "playhead_time_widget_measured_width": .double(round2(Double(measuredTimeWidth))),
                "playhead_time_widget_applied_width": .double(round2(Double(placement.timeWidth))),
                "playhead_time_widget_min_width": .double(
                    round2(Double(PlayheadUnifiedOverlayPlacementPolicy.minimumTimeWidgetWidth))
                ),
                "playhead_widget_width_contract": .string("intrinsic_min_width"),
                "playhead_time_widget_max_x": .double(round2(Double(timeMaxX))),
                "viewport_width": .double(round2(Double(viewportWidth))),
                "playhead_x": .double(round2(Double(clampedXPosition))),
                "playhead_widget_position_source": .string(placementDiagnostics.visualPositionSource),
                "playhead_live_projection_x": .double(round2(Double(placementDiagnostics.liveProjectionX))),
                "playhead_live_projection_lead_px": .double(round2(Double(placementDiagnostics.liveProjectionLeadPx))),
                "live_projection_visual_position_suppressed": .bool(
                    placementDiagnostics.liveProjectionVisualPositionSuppressed
                ),
                "playhead_time_widget_placement_side": .string(placementSide),
                "playhead_time_widget_out_of_bounds": .bool(isOutOfBounds),
                "playhead_time_widget_unexpected_right_side": .bool(isUnexpectedRightSide),
                "playhead_time_widget_overlap_when_space_available": .bool(overlapsPlayheadWhenSpaceAvailable),
                "playhead_time_widget_expected_left_when_space_available": .bool(expectedLeftWhenSpaceAvailable),
                "playhead_time_widget_min_width_violation": .bool(timeMinimumWidthViolation),
                "subtitle_preview_widget_visible": .bool(showSubtitle),
                "subtitle_preview_widget_origin_x": .double(round2(Double(placement.subtitleX))),
                "subtitle_preview_widget_measured_width": .double(round2(Double(measuredSubtitleWidth))),
                "subtitle_preview_widget_applied_width": .double(round2(Double(placement.subtitleWidth))),
                "subtitle_preview_widget_max_x": .double(round2(Double(subtitleMaxX))),
                "subtitle_preview_widget_min_width": .double(
                    round2(Double(PlayheadUnifiedOverlayPlacementPolicy.minimumSubtitleWidgetWidth))
                ),
                "subtitle_preview_widget_min_width_violation": .bool(subtitleMinimumWidthViolation),
                "playhead_line_x": .double(round2(Double(placementDiagnostics.lineX))),
                "playhead_handle_center_x": .double(round2(Double(placementDiagnostics.handleCenterX))),
                "playhead_handle_center_y": .double(round2(Double(placementDiagnostics.handleCenterY))),
                "playhead_grip_center_x": .double(round2(Double(placementDiagnostics.gripCenterX))),
                "playhead_grip_center_y": .double(round2(Double(placementDiagnostics.gripCenterY))),
                "playhead_grip_resting_center_y": .double(round2(Double(placementDiagnostics.gripRestingCenterY))),
                "playhead_handle_touch_center_y": .double(round2(Double(placementDiagnostics.handleTouchCenterY))),
                "playhead_handle_expected_rail_min_y": .double(round2(Double(placementDiagnostics.expectedRailMinY))),
                "playhead_handle_expected_rail_max_y": .double(round2(Double(placementDiagnostics.expectedRailMaxY))),
                "playhead_drag_intent": .string(placementDiagnostics.dragIntent),
                "playhead_handle_line_desync_px": .double(round2(Double(placementDiagnostics.handleLineDesyncPx))),
                "playhead_grip_line_desync_px": .double(round2(Double(placementDiagnostics.gripLineDesyncPx))),
                "playhead_handle_y_out_of_rail": .bool(placementDiagnostics.handleYOutOfRail),
                "playhead_grip_detached_while_idle": .bool(placementDiagnostics.gripDetachedWhileIdle),
                "is_playing": .bool(isPlaying),
                "c107b_playhead_widget_diagnostic_coalesced_count": .int(coalescedCount),
                "c107b_playhead_widget_diagnostic_interval_ms": .int(
                    Int((elapsedSinceLastLog ?? 0) * 1000)
                ),
                "c107b_playhead_widget_diagnostic_policy": .string(
                    isPlaying && !isFailure ? "coalesced_playback_ok" : "immediate"
                ),
                "status": .string(
                    isFailure
                        ? "failed"
                        : "ok"
                )
            ]
        )
    }

    private func roundedSignature(_ value: CGFloat) -> String {
        String(Int((Double(value) * 10).rounded()))
    }

    private func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}

// TimelineViewportPlayheadView (웨이브폼 영역에서 플레이헤드 마커 + 라인 + 프리뷰 팝업 렌더링)
struct TimelineViewportPlayheadView: View {
    let xPosition: CGFloat
    let showsLine: Bool
    let lineEndY: CGFloat?
    let lineOpacity: CGFloat
    let visualState: PlayheadVisualState
    let isPlayheadSnapped: Bool
    let whiteModeEnabled: Bool
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    /// Help-screenshot force-state seam. DEBUG + internal-channel gated so release
    /// builds are provably inert (this evaluates to `false` outside DEBUG).
    static var forcesFineScrubPlayhead: Bool {
        #if DEBUG
        return HelpScreenshotForceState.isEnabled("AISS_FORCE_FINE_SCRUB_PLAYHEAD")
        #else
        return false
        #endif
    }

    var body: some View {
        GeometryReader { proxy in
            let clampedXPosition = min(max(0, xPosition), max(0, proxy.size.width))
            let resolvedLineHeight = max(1, min(proxy.size.height, lineEndY ?? proxy.size.height))
            // Help-screenshot seam (DEBUG + internal only): the purple frame-precise
            // scrub playhead is normally only visible mid long-press. When
            // AISS_FORCE_FINE_SCRUB_PLAYHEAD is set on an internal DEBUG build the
            // waveform playhead renders in its `.moving` (purple) appearance
            // statically so the `help_timeline_frame_scrub` slide can be captured.
            // Release builds ignore the flag entirely and render exactly as today.
            let effectiveVisualState = TimelineViewportPlayheadView.forcesFineScrubPlayhead
                ? PlayheadVisualState.moving
                : visualState
            let accent = Color.playheadAccent(
                for: effectiveVisualState,
                whiteModeEnabled: whiteModeEnabled
            )
            let lineColor = accent

            ZStack(alignment: .topLeading) {
                if showsLine {
                    Rectangle()
                        .fill(lineColor.opacity(lineOpacity))
                        .frame(width: 1, height: resolvedLineHeight)
                        .position(x: clampedXPosition, y: resolvedLineHeight / 2)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// PlayheadInteractiveSliceOverlay (기존 EditorCanvasView.swift에서 이전)
struct PlayheadInteractiveSliceOverlay: View {
    let xPosition: CGFloat
    let ovalHandleVisualState: PlayheadVisualState
    let ovalHandleCenterY: CGFloat
    let ovalHandleTouchHeight: CGFloat
    let gripRestingCenterY: CGFloat
    let clipTopY: CGFloat
    let clipBottomY: CGFloat
    let segmentTopY: CGFloat
    let segmentBlockHeight: CGFloat
    let subtitleBottomY: CGFloat
    let externalSliceDragOffsetY: CGFloat
    let playheadScrubLayout: TimelineViewportLayout
    let timelineTotalFrames: Int
    let editTarget: TimelineSliceEditTarget
    let target: PlayheadSliceTarget?
    let silenceTarget: PlayheadSilenceTarget?
    let clipTarget: PlayheadClipSliceTarget?
    let beanAnchor: PlayheadSelectionBeanAnchor?
    let isPlaying: Bool
    let allowsClipActions: Bool
    /// KEYBOARD/UX honesty (07-18): the clip-boundary delete detent may only
    /// arm where the planner can actually heal-join the seam.
    var allowsClipBoundaryDelete: Bool = true
    let allowsSubtitleActions: Bool
    let onBeginSliceDrag: () -> Void
    let onSliceDragActivityChanged: (Bool) -> Void
    let onBeginPlayheadScrub: () -> Void
    let onPlayheadScrubActivityChanged: (Bool) -> Void
    let onScrubPlayheadFrame: (Int, Bool) -> Void
    let onCommitSlice: (PlayheadSliceTarget) -> Void
    let onCommitSilenceAdd: (PlayheadSilenceTarget) -> Void
    let onCommitClipSlice: (PlayheadClipSliceTarget) -> Void
    let onCommitClipBoundaryDelete: () -> Void
    let onCommitSubtitleDelete: (UUID) -> Void
    let onCommitSilenceDelete: (PlayheadSilenceTarget) -> Void
    let onSliceDragOffsetChanged: (CGFloat) -> Void
    // Owner P5': a stationary long-press on the knob opens the playhead action
    // popup. Kept separate from the slice drag (which needs movement), so the
    // two do not contend.
    var onKnobLongPress: () -> Void = {}
    /// Owner (07-25): overlay-space rects carved OUT of the playhead handle's
    /// touch shape so the clip strip's cut-boundary ✕ merge control stays
    /// tappable when the playhead parks on the seam. Touches inside these
    /// rects fall through to the widget layers below; every other point of
    /// the handle keeps the scrub/slice gesture unchanged.
    var touchExclusionRects: [CGRect] = []

    @State private var isDragging = false
    /// Review B9: arm capability is frozen when the slice drag begins so the
    /// guide and the release commit answer from the same clock (the live
    /// planner scan can flip mid-gesture as the playhead moves).
    @State private var clipBoundaryDeleteArmedAtDragStart = true
    @State private var dragIntent: PlayheadHandleDragIntentDecision = .pending
    @State private var dragStartLocY: CGFloat = 0
    @State private var dragCurrentLocY: CGFloat = 0
    @State private var playheadDragStartLayout: TimelineViewportLayout?
    @State private var beanPhase: PlayheadSelectionBeanPhase = .resting
    @State private var sliceTemporalDetentState = PlayheadSliceTemporalDetentState()
    @State private var temporallyResolvedSliceOffsetY: CGFloat = 0
    @State private var lastRawSliceOffsetY: CGFloat = 0
    @State private var sliceTemporalDetentTask: Task<Void, Never>?
    /// Reset by SwiftUI on lift AND on system cancellation; only the lift runs
    /// `.onEnded` (`TimelineHandleGestureInterruptionPolicy`).
    @GestureState private var isHandleGestureLive = false
    /// Reference box: the per-input-frame write must not invalidate this body.
    @State private var scrubInterruptionScratch = PlayheadHandleScrubInterruptionScratch()
    /// Owner 668: the red grip changes SHAPE with the active trackpad mode
    /// (circle / wide ellipse while shuttling / square while precise-scrubbing).
    /// Read-only here — the shape is resolved once by `PlayheadKnobShapePolicy`
    /// so the two modes cannot each reshape this pixel on their own. Publishes
    /// twice per gesture, never per input frame.
    @ObservedObject private var knobModeStore = TimelinePlayheadKnobModeStore.shared
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var isScrubbingActive: Bool {
        ovalHandleVisualState == .moving && dragIntent == .pending && !isDragging
    }

    var body: some View {
        let effectiveVisualState = isSliceVisualActive ? PlayheadVisualState.moving : ovalHandleVisualState
        let accent = Color.playheadAccent(
            for: effectiveVisualState,
            whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
        )
        let knobDiameter = CGFloat(PlayheadVisualState.subtitleTrackMarkerDiameter)
        let gripShape = knobModeStore.knobShape
        let gripSize = PlayheadKnobShapePolicy.size(
            for: gripShape,
            shuttleRate: knobModeStore.renderedShuttleRate,
            preciseScrubRate: knobModeStore.renderedPreciseScrubRate
        )
        let frontKnobAccent = editorInterfaceSettings.palette.playheadFrontKnobAccent
        let rearKnobAccent = editorInterfaceSettings.palette.playheadRearKnobAccent
        let guideStyle = currentGuideStyle
        let guideColor = currentGuideColor

        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: xPosition, y: segmentTopY))
                path.addLine(to: CGPoint(x: xPosition, y: segmentTopY + segmentBlockHeight))
            }
            .stroke(guideColor, style: guideStyle)
            .allowsHitTesting(false)
            .opacity((revealsSliceKnob && currentGuideAction?.target == .subtitle) ? 1.0 : 0.0)
            .zIndex(1)

            Path { path in
                path.move(to: CGPoint(x: xPosition, y: currentHandleLineStartY))
                path.addLine(to: CGPoint(x: xPosition, y: guideLineEndY))
            }
            .stroke(guideColor, style: guideStyle)
            .allowsHitTesting(false)
            .opacity(revealsSliceKnob ? 1.0 : 0.0)
            .zIndex(1)

            Circle()
                .fill(isCommitAvailable ? accent : accent.opacity(0.48))
                .frame(width: knobDiameter, height: knobDiameter)
                .overlay(
                    Circle()
                        .stroke(editorInterfaceSettings.palette.chromeInk(0.86), lineWidth: 1)
                )
                .shadow(color: accent.opacity(0.65), radius: 8, y: 2)
                .position(x: xPosition, y: draggingKnobCenterY)
                .allowsHitTesting(false)
                .opacity(revealsSliceKnob ? 1.0 : 0.0)
                .zIndex(2)

            // "빨콩". One shape source: idle circle, wide ellipse while the
            // trackpad shuttle is engaged, square while the precise scrub is
            // engaged. The switch is instant on purpose — this whole overlay
            // runs with `transaction.disablesAnimations`, and an implicit
            // animation here would also animate the per-input-frame position
            // updates it shares a transaction with.
            RoundedRectangle(
                cornerRadius: gripShape.cornerRadius(
                    preciseScrubRate: knobModeStore.renderedPreciseScrubRate
                ),
                style: .continuous
            )
                .fill(frontKnobAccent)
                .frame(width: gripSize.width, height: gripSize.height)
                .overlay(
                    RoundedRectangle(
                        cornerRadius: gripShape.cornerRadius(
                            preciseScrubRate: knobModeStore.renderedPreciseScrubRate
                        ),
                        style: .continuous
                    )
                        .stroke(editorInterfaceSettings.palette.chromeInk(0.88), lineWidth: 0.8)
                )
                .position(x: xPosition, y: redKnobCenterY)
                .allowsHitTesting(false)
                .zIndex(4)
                .opacity(redKnobOpacity)

            if let shuttleRateText = PlayheadKnobRateLabelPolicy.text(
                shuttleRate: knobModeStore.shuttleRate,
                isShuttling: knobModeStore.isShuttling,
                preciseScrubRate: knobModeStore.preciseScrubRate,
                isPreciseScrubbing: knobModeStore.isPreciseScrubbing
            ) {
                Text(shuttleRateText)
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .padding(.horizontal, 3)
                    .padding(.vertical, 1)
                    .background(
                        Capsule(style: .continuous)
                            .fill(editorInterfaceSettings.palette.popupBackground)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(editorInterfaceSettings.palette.popupBorder, lineWidth: 0.7)
                    )
                    .fixedSize()
                    .position(x: xPosition + 15, y: redKnobCenterY)
                    .allowsHitTesting(false)
                    .zIndex(3)
            }

            // "초록콩" remains visible whenever the current slice target is
            // actionable, but clip/subtitle selection no longer changes its
            // resting height: both start at the common playhead center.
            //
            // Owner: the red grip's shape change (circle / wide ellipse while
            // shuttling / square while precise-scrubbing) applies here too.
            // Same `gripShape` read from the same `knobModeStore` above — the
            // two knobs can never disagree on shape at a given instant — only
            // rescaled to the green bean's own resting diameter so the ratio
            // (2.5x-wide ellipse, 1:1 square) stays identical to the red one.
            if showsRestingSelectionBean {
                let greenBeanSize = PlayheadKnobShapePolicy.size(
                    for: gripShape,
                    scaledToRestingDiameter: knobDiameter,
                    shuttleRate: knobModeStore.renderedShuttleRate,
                    preciseScrubRate: knobModeStore.renderedPreciseScrubRate
                )
                RoundedRectangle(
                    cornerRadius: gripShape.cornerRadius(
                        preciseScrubRate: knobModeStore.renderedPreciseScrubRate
                    ) * knobDiameter / max(1, PlayheadKnobShapePolicy.restingDiameter),
                    style: .continuous
                )
                    .fill(rearKnobAccent)
                    .frame(width: greenBeanSize.width, height: greenBeanSize.height)
                    .overlay(
                        RoundedRectangle(
                            cornerRadius: gripShape.cornerRadius(
                                preciseScrubRate: knobModeStore.renderedPreciseScrubRate
                            ) * knobDiameter / max(1, PlayheadKnobShapePolicy.restingDiameter),
                            style: .continuous
                        )
                            .stroke(editorInterfaceSettings.palette.chromeInk(0.86), lineWidth: 1)
                    )
                    .shadow(color: rearKnobAccent.opacity(0.5), radius: 6, y: 1)
                    .position(x: xPosition, y: restingSelectionBeanCenterY)
                    .allowsHitTesting(false)
                    .opacity(0.92)
                    .zIndex(1.6)
            }

            let handleTouchWidth = CGFloat(PlayheadVisualState.subtitleTrackHandleTouchTargetSize)
            Rectangle()
                .fill(Color.white.opacity(0.001))
                .frame(
                    width: handleTouchWidth,
                    height: ovalHandleTouchHeight
                )
                .contentShape(
                    PlayheadHandleTouchShape(
                        holes: localHandleTouchHoles(
                            handleTouchWidth: handleTouchWidth
                        )
                    )
                )
                .position(x: xPosition, y: ovalHandleCenterY)
                .allowsHitTesting(!isScrubbingActive)
                .highPriorityGesture(playheadSliceGesture)
                .onChange(of: isHandleGestureLive) { wasLive, isLive in
                    // One main-queue hop: whichever order SwiftUI delivers the
                    // reset and `.onEnded` in, a lift has cleared the intent by
                    // the time this runs, so only a cancellation recovers.
                    DispatchQueue.main.async {
                        guard TimelineHandleGestureInterruptionPolicy.isInterruption(
                            wasLive: wasLive,
                            isLive: isLive,
                            holdsDragState: dragIntent != .pending
                        ) else { return }
                        recoverInterruptedHandleDrag(reason: "gesture_cancelled")
                    }
                }
                .onDisappear {
                    recoverInterruptedHandleDrag(reason: "disappeared")
                }
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.55, maximumDistance: 10)
                        .onEnded { _ in
                            guard !isDragging, dragIntent == .pending else { return }
                            onKnobLongPress()
                        }
                )
                .zIndex(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .transaction { transaction in
            transaction.disablesAnimations = true
            transaction.animation = nil
        }
        .onAppear {
            logSelectionBeanPositionResolvedIfNeeded(beanAnchor)
        }
        .onChange(of: beanAnchor) { _, newAnchor in
            logSelectionBeanPositionResolvedIfNeeded(newAnchor)
        }
    }

    /// Converts the overlay-space `touchExclusionRects` into the handle touch
    /// rectangle's local coordinate space (its frame is centered on
    /// `(xPosition, ovalHandleCenterY)`).
    private func localHandleTouchHoles(handleTouchWidth: CGFloat) -> [CGRect] {
        guard !touchExclusionRects.isEmpty else { return [] }
        let originX = xPosition - handleTouchWidth / 2
        let originY = ovalHandleCenterY - ovalHandleTouchHeight / 2
        return touchExclusionRects.map { rect in
            rect.offsetBy(dx: -originX, dy: -originY)
        }
    }

    private var currentHandleLineStartY: CGFloat {
        gripRestingCenterY + CGFloat(PlayheadVisualState.subtitleTrackMarkerDiameter / 2)
    }

    /// 50% detent for the handle drag (owner queue (b)). Only the local handle
    /// drag routes through this geometric detent — the two-finger trackpad
    /// offset (`externalSliceDragOffsetY`) already arrives geometrically mapped
    /// to the band's 50% midpoint (the overlay applies
    /// `geometricTwoFingerVisualOffsetY` before passing it in) and must not be
    /// detented again.
    private var currentDragDetentResolution: PlayheadHandleDragDetentResolution? {
        guard isDragging else { return nil }
        let rawOffsetY = temporallyResolvedSliceOffsetY
        if rawOffsetY > 0 {
            return SubtitleSegmentSliceGesture.handleDragDetentResolution(
                rawOffsetY: rawOffsetY,
                restingY: gripRestingCenterY,
                bandTopY: segmentTopY,
                bandBottomY: subtitleBottomY
            )
        }
        if rawOffsetY < 0 {
            return SubtitleSegmentSliceGesture.handleDragDetentResolution(
                rawOffsetY: rawOffsetY,
                restingY: gripRestingCenterY,
                bandTopY: clipTopY,
                bandBottomY: clipBottomY
            )
        }
        return PlayheadHandleDragDetentResolution(
            detentedOffsetY: 0,
            travelPastMidpoint: nil
        )
    }

    /// The slice offset every visual and the release action resolve from.
    private var currentSliceOffsetY: CGFloat {
        currentDragDetentResolution?.detentedOffsetY ?? externalSliceDragOffsetY
    }

    private var draggingKnobCenterY: CGFloat {
        guideResolution(for: currentSliceOffsetY).centerY
    }

    private var guideLineEndY: CGFloat {
        switch currentGuideAction {
        case .clipBoundaryDelete:
            return clipTopY
        case .subtitleDelete:
            return subtitleBottomY
        default:
            return draggingKnobCenterY
        }
    }

    private var redKnobCenterY: CGFloat {
        draggingKnobCenterY
    }

    private var redKnobOpacity: Double {
        1
    }

    private var isCommitAvailable: Bool {
        switch currentGuideAction {
        case .clipSplit:
            return clipTarget != nil
        case .clipBoundaryDelete:
            return allowsClipActions
        case .subtitleSplit:
            return target != nil || silenceTarget != nil
        case .subtitleDelete:
            return target != nil || silenceTarget != nil
        case nil:
            return false
        }
    }

    private var revealsSliceKnob: Bool {
        isSliceVisualActive && effectiveOvalHandleIsPurple
    }

    private var isSliceVisualActive: Bool {
        abs(currentSliceOffsetY) >= CGFloat(PlayheadVisualState.subtitleTrackSliceKnobRevealThreshold)
    }

    private var showsRestingSelectionBean: Bool {
        beanAnchor != nil && !isSliceVisualActive
    }

    private var restingSelectionBeanCenterY: CGFloat {
        PlayheadSelectionBeanPolicy.restingCenterY(
            playheadCenterY: gripRestingCenterY
        )
    }

    private var effectiveOvalHandleIsPurple: Bool {
        isSliceVisualActive || ovalHandleVisualState == .moving
    }

    private var currentGuideAction: PlayheadSliceGestureAction? {
        guideResolution(for: currentSliceOffsetY).action
    }

    private var currentGuideStyle: StrokeStyle {
        if currentGuideAction?.isDelete == true {
            return StrokeStyle(lineWidth: 2, lineCap: .round)
        }
        return StrokeStyle(lineWidth: 2, lineCap: .round, dash: [4, 4])
    }

    private var currentGuideColor: Color {
        if currentGuideAction?.isDelete == true {
            return editorInterfaceSettings.palette.destructiveAccent
        }
        if currentGuideAction != nil {
            return editorInterfaceSettings.palette.accentWarning
        }
        return Color.playheadAccent(
            for: ovalHandleVisualState,
            whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
        )
        .opacity(0.9)
    }

    private func guideResolution(for offsetY: CGFloat) -> PlayheadSliceGuideResolution {
        if offsetY < 0, !allowsClipActions {
            return PlayheadSliceGuideResolution(action: nil, centerY: gripRestingCenterY)
        }
        if offsetY > 0, !allowsSubtitleActions {
            return PlayheadSliceGuideResolution(action: nil, centerY: gripRestingCenterY)
        }
        let resolution = SubtitleSegmentSliceGesture.guideResolution(
            restingY: gripRestingCenterY,
            dragOffsetY: offsetY,
            clipTopY: clipTopY,
            clipBottomY: clipBottomY,
            subtitleTopY: segmentTopY,
            subtitleBottomY: subtitleBottomY
        )
        guard let action = resolution.action else { return resolution }
        if action == .clipBoundaryDelete,
           !(isDragging ? clipBoundaryDeleteArmedAtDragStart : allowsClipBoundaryDelete) {
            // Non-joinable seam: no red delete arm — the gesture resolves to
            // nothing rather than promising a delete that will be ignored.
            return PlayheadSliceGuideResolution(action: nil, centerY: gripRestingCenterY)
        }
        switch action.target {
        case .clip:
            return allowsClipActions ? resolution : PlayheadSliceGuideResolution(action: nil, centerY: gripRestingCenterY)
        case .subtitle:
            return allowsSubtitleActions ? resolution : PlayheadSliceGuideResolution(action: nil, centerY: gripRestingCenterY)
        }
    }

    private var playheadSliceGesture: some Gesture {
        DragGesture(minimumDistance: TimelineTrackpadGesturePolicy.playheadHandleAxisTranslationThreshold, coordinateSpace: .local)
            .updating($isHandleGestureLive) { _, isLive, _ in isLive = true }
            .onChanged { value in
                if dragIntent == .pending {
                    switch TimelineTrackpadGesturePolicy.playheadHandleDragIntent(translation: value.translation) {
                    case .pending:
                        return
                    case .slice:
                        dragIntent = .slice
                        isDragging = true
                        clipBoundaryDeleteArmedAtDragStart = allowsClipBoundaryDelete
                        dragStartLocY = gripRestingCenterY
                        sliceTemporalDetentTask?.cancel()
                        sliceTemporalDetentState.reset()
                        temporallyResolvedSliceOffsetY = 0
                        lastRawSliceOffsetY = 0
                        onBeginSliceDrag()
                        onSliceDragActivityChanged(true)
                        logHandleTouchRoute("slice")
                    case .playheadDrag:
                        dragIntent = .playheadDrag
                        playheadDragStartLayout = playheadScrubLayout
                        onBeginPlayheadScrub()
                        onPlayheadScrubActivityChanged(true)
                        logHandleTouchRoute("scrub")
                    }
                }

                switch dragIntent {
                case .slice:
                    dragCurrentLocY = gripRestingCenterY + value.translation.height
                    updateTemporalSliceOffset(
                        rawOffsetY: value.translation.height,
                        now: ProcessInfo.processInfo.systemUptime
                    )
                    let detentResolution = currentDragDetentResolution
                    // Report the detented offset so the parent-side visuals and
                    // diagnostics see the same plateau the local knob renders.
                    onSliceDragOffsetChanged(
                        detentResolution?.detentedOffsetY ?? value.translation.height
                    )
                    updateSelectionBeanPhase(
                        travelPastMidpoint: detentResolution?.travelPastMidpoint,
                        rawOffsetY: value.translation.height,
                        isDragging: true
                    )
                case .playheadDrag:
                    let scrubFrame = playheadFrame(
                        forHorizontalTranslation: value.translation.width
                    )
                    scrubInterruptionScratch.lastScrubFrame = scrubFrame
                    onScrubPlayheadFrame(scrubFrame, false)
                case .pending:
                    break
                }
            }
            .onEnded { value in
                switch dragIntent {
                case .slice:
                    guard isDragging else {
                        resetDragState()
                        return
                    }
                    // Resolve the action from the detented drag offset, not the
                    // clamped knob center: past the detent the offset sits at or
                    // beyond the delete edge, and re-deriving it from the clamped
                    // center would fold it back into the magnet window.
                    let finalOffsetY = currentSliceOffsetY
                    let finalBeanPhase = beanPhase

                    defer {
                        onSliceDragActivityChanged(false)
                        onSliceDragOffsetChanged(0)
                        updateSelectionBeanPhase(
                            travelPastMidpoint: nil,
                            rawOffsetY: 0,
                            isDragging: false
                        )
                        withAnimation(.easeOut(duration: 0.12)) {
                            sliceTemporalDetentTask?.cancel()
                            sliceTemporalDetentTask = nil
                            sliceTemporalDetentState.reset()
                            temporallyResolvedSliceOffsetY = 0
                            lastRawSliceOffsetY = 0
                            resetDragState()
                        }
                    }

                    guard let action = guideResolution(
                        for: finalOffsetY
                    ).action else { return }
                    if action.isDelete, finalBeanPhase == .deleteArmed, let beanAnchor {
                        logSelectionBeanInteraction(
                            event: "delete_push_committed",
                            anchor: beanAnchor,
                            snapped: false,
                            deleteTriggered: true
                        )
                    }
                    switch action {
                    case .clipSplit:
                        if let clipTarget {
                            onCommitClipSlice(clipTarget)
                        }
                    case .clipBoundaryDelete:
                        guard clipBoundaryDeleteArmedAtDragStart else { break }
                        onCommitClipBoundaryDelete()
                    case .subtitleSplit:
                        if let target {
                            onCommitSlice(target)
                        } else if let silenceTarget {
                            onCommitSilenceAdd(silenceTarget)
                        }
                    case .subtitleDelete:
                        if let target {
                            onCommitSubtitleDelete(target.segmentID)
                        } else if let silenceTarget {
                            onCommitSilenceDelete(silenceTarget)
                        }
                    }
                case .playheadDrag:
                    onScrubPlayheadFrame(
                        playheadFrame(forHorizontalTranslation: value.translation.width),
                        true
                    )
                    onPlayheadScrubActivityChanged(false)
                    resetDragState()
                case .pending:
                    resetDragState()
                }
            }
    }

    private func playheadFrame(forHorizontalTranslation translationX: CGFloat) -> Int {
        let layout = playheadDragStartLayout ?? playheadScrubLayout
        let adjustedTranslation = editorInterfaceSettings.invertsTrackpadDirection ? -translationX : translationX
        let viewportX = layout.playheadScreenX + adjustedTranslation
        return layout.frame(atViewportX: viewportX, totalFrames: timelineTotalFrames)
    }

    private func updateTemporalSliceOffset(rawOffsetY: CGFloat, now: TimeInterval) {
        lastRawSliceOffsetY = rawOffsetY
        let offsets = temporalDetentOffsets(for: rawOffsetY)
        temporallyResolvedSliceOffsetY = sliceTemporalDetentState.resolve(
            rawOffsetY: rawOffsetY,
            splitOffsetY: offsets.split,
            deleteOffsetY: offsets.delete,
            now: now
        )
        scheduleTemporalSlicePromotionIfNeeded(now: now)
    }

    private func temporalDetentOffsets(for rawOffsetY: CGFloat) -> (split: CGFloat, delete: CGFloat) {
        let direction = rawOffsetY == 0
            ? (sliceTemporalDetentState.pendingDirection != 0
                ? sliceTemporalDetentState.pendingDirection
                : sliceTemporalDetentState.direction)
            : (rawOffsetY > 0 ? 1 : -1)
        let splitOffsetY: CGFloat
        if direction >= 0 {
            splitOffsetY = ((segmentTopY + subtitleBottomY) / 2) - gripRestingCenterY
        } else {
            splitOffsetY = ((clipTopY + clipBottomY) / 2) - gripRestingCenterY
        }
        let deleteOffsetY = direction >= 0
            ? splitOffsetY + SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
            : splitOffsetY - SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
        return (splitOffsetY, deleteOffsetY)
    }

    private func scheduleTemporalSlicePromotionIfNeeded(now: TimeInterval) {
        sliceTemporalDetentTask?.cancel()
        sliceTemporalDetentTask = nil
        guard let remaining = sliceTemporalDetentState.activeDwellRemaining(at: now),
              remaining > 0 else {
            return
        }
        sliceTemporalDetentTask = Task { @MainActor in
            try? await Task.sleep(
                nanoseconds: UInt64((remaining * 1_000_000_000).rounded(.up))
            )
            guard !Task.isCancelled,
                  isDragging,
                  dragIntent == .slice else {
                return
            }
            updateTemporalSliceOffset(
                rawOffsetY: lastRawSliceOffsetY,
                now: ProcessInfo.processInfo.systemUptime
            )
            let detentResolution = currentDragDetentResolution
            onSliceDragOffsetChanged(
                detentResolution?.detentedOffsetY ?? temporallyResolvedSliceOffsetY
            )
            updateSelectionBeanPhase(
                travelPastMidpoint: detentResolution?.travelPastMidpoint,
                rawOffsetY: lastRawSliceOffsetY,
                isDragging: true
            )
        }
    }

    /// Advances the green-bean state machine and emits the transition-only
    /// diagnostics rows (owner directive): `playhead_handle_slice_detent` on
    /// detent enter/exit, plus a `green_bean_interaction` row when the magnet
    /// snaps. Never logs per drag tick — only on phase changes involving the
    /// magnet or the delete arm (`isLoggablePhaseTransition`).
    private func updateSelectionBeanPhase(
        travelPastMidpoint: CGFloat?,
        rawOffsetY: CGFloat,
        isDragging: Bool
    ) {
        let nextPhase = PlayheadSelectionBeanPolicy.phase(
            travelPastMidpoint: travelPastMidpoint,
            isDragging: isDragging
        )
        guard nextPhase != beanPhase else { return }
        let previousPhase = beanPhase
        beanPhase = nextPhase
        guard PlayheadSelectionBeanPolicy.isLoggablePhaseTransition(
            from: previousPhase,
            to: nextPhase
        ) else { return }
        let direction = rawOffsetY > 0 ? "subtitle" : (rawOffsetY < 0 ? "clip" : "none")
        // ratio: finger travel relative to the 50% catch point — 1.0 exactly at
        // the catch, >1 while pushing past it.
        let travel = travelPastMidpoint ?? 0
        let midpointTravel = abs(rawOffsetY) - travel
        let ratio = midpointTravel > 0 ? Double(abs(rawOffsetY) / midpointTravel) : 0
        AutomationLogger.shared.log(
            "playhead_handle_slice_detent",
            fields: [
                "ratio": .double((ratio * 100).rounded() / 100),
                "engaged": .bool(nextPhase == .magnetSnapped),
                "released_past": .bool(nextPhase == .deleteArmed),
                "direction": .string(direction),
                "phase": .string(nextPhase.rawValue),
                "previous_phase": .string(previousPhase.rawValue)
            ]
        )
        if nextPhase == .magnetSnapped, let beanAnchor {
            logSelectionBeanInteraction(
                event: "magnet_snapped",
                anchor: beanAnchor,
                snapped: true,
                deleteTriggered: false
            )
        }
    }

    /// Position-resolve diagnostics: one row per anchor change while paused
    /// (playback crossings would produce a row per segment — that is playback
    /// telemetry, not interaction debugging, so it is skipped).
    private func logSelectionBeanPositionResolvedIfNeeded(
        _ anchor: PlayheadSelectionBeanAnchor?
    ) {
        guard !isPlaying,
              PlayheadWidgetPlacementDiagnosticPolicy.shouldEvaluate(
                isInteractionActive:
                    BackgroundAnalysisInteractionGate.shared
                        .isInteractionActive
                    || TimelineInputFramePresentationTransaction.shared
                        .activeGeneration != nil
              ),
              let anchor else {
            return
        }
        logSelectionBeanInteraction(
            event: "position_resolved",
            anchor: anchor,
            snapped: false,
            deleteTriggered: false
        )
    }

    private func logSelectionBeanInteraction(
        event: String,
        anchor: PlayheadSelectionBeanAnchor,
        snapped: Bool,
        deleteTriggered: Bool
    ) {
        AutomationLogger.shared.log(
            "green_bean_interaction",
            fields: [
                "event": .string(event),
                "target_kind": .string(anchor.targetKind.rawValue),
                "midpoint_frame": .int(anchor.midpointFrame),
                "snapped": .bool(snapped),
                "delete_triggered": .bool(deleteTriggered)
            ]
        )
    }

    private func resetDragState() {
        sliceTemporalDetentTask?.cancel()
        sliceTemporalDetentTask = nil
        isDragging = false
        dragIntent = .pending
        dragStartLocY = 0
        dragCurrentLocY = 0
        playheadDragStartLayout = nil
        scrubInterruptionScratch.lastScrubFrame = nil
    }

    /// A cancelled handle drag never reaches `.onEnded`. Close it exactly as a
    /// lift would, minus any slice commit: the open scrub is finished at the
    /// frame every surface already shows (one final commit), the slice guide
    /// and parent drag flags return to rest, and the next touch starts fresh.
    private func recoverInterruptedHandleDrag(reason: String) {
        let recovery = TimelineHandleGestureInterruptionPolicy.playheadHandleRecovery(
            intent: dragIntent,
            lastScrubFrame: scrubInterruptionScratch.lastScrubFrame
        )
        switch recovery {
        case .none:
            return
        case let .finishScrub(frame):
            if let frame {
                onScrubPlayheadFrame(frame, true)
            }
            onPlayheadScrubActivityChanged(false)
        case .discardSlice:
            onSliceDragActivityChanged(false)
            onSliceDragOffsetChanged(0)
            updateSelectionBeanPhase(
                travelPastMidpoint: nil,
                rawOffsetY: 0,
                isDragging: false
            )
            sliceTemporalDetentState.reset()
            temporallyResolvedSliceOffsetY = 0
            lastRawSliceOffsetY = 0
        }
        AutomationLogger.shared.log(
            "playhead_handle_drag_interrupted",
            fields: [
                "reason": .string(reason),
                "recovery": .string(String(describing: recovery))
            ]
        )
        resetDragState()
    }

    /// Owner regression (07-25, "빨콩이 올라가지 않음"): no silent failures.
    /// One row per resolved handle gesture (and per seam ✕ tap, logged at the
    /// tap site) records where the touch routed and whether the clip-direction
    /// raise was allowed, so the next device log can adjudicate a dead raise
    /// without reproduction.
    private func logHandleTouchRoute(_ route: String) {
        AutomationLogger.shared.log(
            "playhead_handle_touch_route",
            fields: [
                "boundary_x_touch_route": .string(route),
                "allows_clip_actions": .bool(allowsClipActions),
                "allows_clip_boundary_delete": .bool(allowsClipBoundaryDelete),
                "allows_subtitle_actions": .bool(allowsSubtitleActions),
                "edit_target": .string(editTarget.rawValue)
            ]
        )
    }
}

/// Last scrub frame of the in-flight playhead-handle drag, kept outside view
/// state so the per-input-frame write never invalidates the overlay body.
@MainActor
private final class PlayheadHandleScrubInterruptionScratch {
    var lastScrubFrame: Int?
}

/// The playhead handle's touch shape with optional rectangular holes carved
/// out (owner 07-25: the seam ✕ merge control must win over the playhead in
/// its own tiny hit region). With no holes this is exactly the previous
/// `Rectangle()` content shape.
struct PlayheadHandleTouchShape: Shape {
    let holes: [CGRect]

    func path(in rect: CGRect) -> Path {
        guard !holes.isEmpty else { return Path(rect) }
        var carved = Path(rect).cgPath
        for hole in holes {
            let clipped = hole.intersection(rect)
            guard !clipped.isNull, !clipped.isEmpty else { continue }
            carved = carved.subtracting(Path(clipped).cgPath)
        }
        return Path(carved)
    }
}
