import CoreGraphics
import Foundation

enum TimelineEditingAvailabilityPolicy {
    static func isEditingAllowed(
        showsSegmentBlocks: Bool,
        zoomAllowsEditing: Bool,
        hasActiveEditingSession: Bool
    ) -> Bool {
        showsSegmentBlocks && (zoomAllowsEditing || hasActiveEditingSession)
    }

    static func shouldDismissEditor(
        isEditingAllowed: Bool,
        hasEditingOrKeyboardContext: Bool,
        preservesSoftwareKeyboardEditingSession: Bool
    ) -> Bool {
        !isEditingAllowed
            && hasEditingOrKeyboardContext
            && !preservesSoftwareKeyboardEditingSession
    }
}

struct TimelineZoomState: Equatable, Sendable {
    static let fitScale: Double = 1
    static let maximumScale: Double = 4_800
    static let fitPinchThreshold: Double = 0.22
    static let detailedPinchSensitivity: Double = 0.42
    /// STRICT 0...100% ZOOM CONTRACT.
    ///
    /// The old 960,000-pt cap saturated a 1,366-pt iPad viewport at 77.3%, so
    /// the toolbar advanced through 81/86/91/96/100 while the timeline pixels
    /// did not move. Retained timeline pages are four-viewports wide, not full
    /// logical-width bitmaps, so allowing the full scale keeps GPU residency
    /// bounded. Do not lower this below `maximumScale * 4_096` or reintroduce a
    /// dynamic viewport-aware equivalent without the 78->100% regression test.
    static let maximumFullZoomViewportWidth: CGFloat = 4_096
    static let maximumContentWidth: CGFloat =
        CGFloat(maximumScale) * maximumFullZoomViewportWidth

    // IMPORTANT!! A continuous pinch previews through the shared retained
    // CALayer transform and commits this scalar only once on release. Publishing
    // `scale` at touch-input cadence rebuilt ruler/waveform/clip/subtitle
    // geometry and left the clip-delete control trailing old frames. Explicit,
    // infrequent writes retain their owner diagnostic below.
    private(set) var scale: Double
    private var interactionStartScale: Double

    /// Presentation-only reference viewport used while the normal timeline
    /// host and the narrower editing host are being swapped.  It is never
    /// persisted and never changes subtitle timing; it keeps the logical
    /// frame-to-X width stable while only the visible viewport/offset changes.
    /// A nil value retains the ordinary viewport-fitting behavior.
    private var logicalPresentationViewportWidth: CGFloat?

    /// True between `beginPinch` and the pinch-ending/discrete-zoom
    /// mutations while a continuous zoom gesture drives the scale.
    /// Feeds movement-coalescing of static render surfaces (#6 levers
    /// A/D); a stale `true` only defers re-rasterization within the
    /// crispness bound, never correctness.
    private(set) var isPinchInteractionActive = false

    init(scale: Double = Self.fitScale) {
        let clampedScale = Self.canonicalDisplayScale(scale)
        self.scale = clampedScale
        self.interactionStartScale = clampedScale
        self.logicalPresentationViewportWidth = nil
    }

    var isFitToView: Bool {
        abs(scale - Self.fitScale) < 0.0001
    }

    /// The logarithmic percentage shown by the timeline zoom controls.
    /// Keep policy decisions on this shared conversion so a displayed 50%
    /// never disagrees with the render LOD selected for that same frame.
    var displayPercent: Int {
        Self.displayPercent(forScale: scale)
    }

    static func displayPercent(forScale scale: Double) -> Int {
        let logMin = log(fitScale)
        let logMax = log(maximumScale)
        let logCurrent = log(clampedScale(scale))
        let progress = logMax > logMin ? (logCurrent - logMin) / (logMax - logMin) : 0
        return Int((progress * 100).rounded())
    }

    /// Exact inverse of the logarithmic percentage displayed by the zoom rail.
    ///
    /// Device performance gates use this to exercise 0%, 50%, and 100% without
    /// approximating 50% through the discrete 1.5x toolbar steps. Production
    /// callers may also use it whenever a percentage must map to the same scale
    /// the user sees.
    static func scale(forDisplayPercent percent: Int) -> Double {
        let clampedPercent = min(100, max(0, percent))
        guard clampedPercent > 0 else { return fitScale }
        guard clampedPercent < 100 else { return maximumScale }
        let progress = Double(clampedPercent) / 100
        let logScale = log(fitScale) + progress * (log(maximumScale) - log(fitScale))
        return canonicalDisplayScale(exp(logScale))
    }

    /// DEBUG/physical-XCUI seam. An exact requested percentage is accepted only
    /// from the explicit test environment and is otherwise absent.
    static func requestedPhysicalBenchmarkDisplayPercent(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Int? {
        guard let rawValue = environment["TAPTION_UI_TEST_TIMELINE_ZOOM_PERCENT"],
              let percent = Int(rawValue),
              (0...100).contains(percent) else {
            return nil
        }
        return percent
    }

    /// Timeline editing is intentionally limited to the owner-defined detail
    /// range: the triangle preset (the configured visible-duration window) up
    /// through maximum zoom. Wider views remain a lightweight read-only
    /// overview even when they are no longer exactly fit-to-view.
    ///
    /// Owner 538 regression (time-tag popup / speaker badge dead at open):
    /// project open seeds the triangle preset from the FRAME-QUANTIZED
    /// duration (`triangleZoomScale` over `totalFrames`, owner B5) while this
    /// gate reads the RAW asset duration once media attaches. The two disagree
    /// by up to half a frame, so a strict `>=` with only an absolute 1e-4
    /// epsilon classified the seeded preset itself as "wider than triangle"
    /// and silently hit-test-disabled every subtitle editor row control. The
    /// relative tolerance below accepts any scale within 0.5% of the triangle
    /// threshold — far below one 1.5x zoom step, so a genuine overview zoom
    /// can never slip through.
    static let timelineEditingScaleRelativeTolerance = 0.995

    func allowsTimelineEditing(
        totalDuration: TimeInterval,
        detailWindowDuration: TimeInterval
    ) -> Bool {
        let threshold = Self.timelineEditingScaleThreshold(
            totalDuration: totalDuration,
            detailWindowDuration: detailWindowDuration
        )
        return scale + 0.0001 >= threshold * Self.timelineEditingScaleRelativeTolerance
    }

    static func timelineEditingScaleThreshold(
        totalDuration: TimeInterval,
        detailWindowDuration: TimeInterval
    ) -> Double {
        let safeTotalDuration = max(0, totalDuration.isFinite ? totalDuration : 0)
        let safeDetailWindow = max(0.001, detailWindowDuration.isFinite ? detailWindowDuration : 0.001)
        return clampedScale(max(fitScale, safeTotalDuration / safeDetailWindow))
    }

    mutating func beginPinch() {
        interactionStartScale = scale
        isPinchInteractionActive = true
    }

    mutating func updatePinch(magnification: CGFloat) {
        scale = pinchPreviewScale(magnification: magnification)
    }

    mutating func updateDetailedPinch(
        magnification: CGFloat,
        sensitivity: Double = Self.detailedPinchSensitivity
    ) {
        updatePinch(magnification: Self.detailedPinchMagnification(magnification, sensitivity: sensitivity))
    }

    /// Non-publishing preview used by the live GPU pinch path. Every retained
    /// surface consumes the resulting width ratio in the same input callback;
    /// the model scale, undo/persistence observers and SwiftUI layout stay
    /// untouched until the final gesture sample.
    func pinchPreviewScale(magnification: CGFloat) -> Double {
        let nextScale = interactionStartScale * max(0.01, Double(magnification))
        return Self.clampedScale(nextScale)
    }

    func detailedPinchPreviewScale(
        magnification: CGFloat,
        sensitivity: Double = Self.detailedPinchSensitivity
    ) -> Double {
        pinchPreviewScale(
            magnification: Self.detailedPinchMagnification(
                magnification,
                sensitivity: sensitivity
            )
        )
    }

    func detailedPinchEndScale(
        magnification: CGFloat,
        fitThreshold: Double = Self.fitPinchThreshold,
        sensitivity: Double = Self.detailedPinchSensitivity
    ) -> Double {
        let rawMagnification = Double(magnification)
        guard rawMagnification.isFinite, rawMagnification > fitThreshold else {
            return Self.fitScale
        }
        return detailedPinchPreviewScale(
            magnification: magnification,
            sensitivity: sensitivity
        )
    }

    mutating func endPinch(magnification: CGFloat, fitThreshold: Double = Self.fitPinchThreshold) {
        if Double(magnification) <= fitThreshold {
            fitToView()
            return
        }
        updatePinch(magnification: magnification)
        interactionStartScale = scale
        isPinchInteractionActive = false
    }

    mutating func endDetailedPinch(
        magnification: CGFloat,
        fitThreshold: Double = Self.fitPinchThreshold,
        sensitivity: Double = Self.detailedPinchSensitivity
    ) {
        let rawMagnification = Double(magnification)
        if rawMagnification.isFinite, rawMagnification <= fitThreshold {
            fitToView()
            return
        }
        updateDetailedPinch(magnification: magnification, sensitivity: sensitivity)
        interactionStartScale = scale
        isPinchInteractionActive = false
    }

    /// System gesture cancellation: settle the interaction flag without
    /// changing the committed scale. Leaving the flag stuck `true` would
    /// freeze the movement-retention fast path indefinitely.
    mutating func cancelPinch() {
        interactionStartScale = scale
        isPinchInteractionActive = false
    }

    mutating func fitToView(probeSource: String = "unspecified") {
        _ = probeSource
        scale = Self.fitScale
        interactionStartScale = Self.fitScale
        isPinchInteractionActive = false
        logicalPresentationViewportWidth = nil
    }

    mutating func zoomToScale(_ targetScale: Double, probeSource: String = "unspecified") {
        _ = probeSource
        scale = Self.canonicalDisplayScale(targetScale)
        interactionStartScale = scale
        isPinchInteractionActive = false
    }

    mutating func zoomIn(multiplier: Double = 1.5) {
        let nextScale = scale * max(1.01, multiplier)
        scale = Self.clampedScale(nextScale)
        interactionStartScale = scale
        isPinchInteractionActive = false
    }

    mutating func zoomOut(divisor: Double = 1.5) {
        let nextScale = scale / max(1.01, divisor)
        scale = Self.clampedScale(nextScale)
        interactionStartScale = scale
        isPinchInteractionActive = false
    }

    mutating func setVisibleDuration(
        seconds visibleSeconds: TimeInterval,
        totalDuration: TimeInterval,
        // Oscillation probe: this one function writes both observed scales --
        // the guard falls back to fitToView (scale 1) while the else-branch
        // yields totalDuration/visibleSeconds (216.57). Attribute each write so
        // a session shows which caller and which input flips the branch.
        probeSource: String = "unspecified"
    ) {
        let safeVisibleSeconds = max(0.001, visibleSeconds.isFinite ? visibleSeconds : 0.001)
        let safeTotalDuration = max(0, totalDuration.isFinite ? totalDuration : 0)
        let previousScale = scale
        guard safeTotalDuration > safeVisibleSeconds else {
            Self.logZoomWrite(
                source: probeSource,
                branch: "guard_fit_to_view",
                visibleSeconds: safeVisibleSeconds,
                totalDuration: safeTotalDuration,
                previousScale: previousScale,
                nextScale: Self.fitScale
            )
            fitToView()
            return
        }
        let nextScale = Self.clampedScale(safeTotalDuration / safeVisibleSeconds)
        Self.logZoomWrite(
            source: probeSource,
            branch: "scaled",
            visibleSeconds: safeVisibleSeconds,
            totalDuration: safeTotalDuration,
            previousScale: previousScale,
            nextScale: nextScale
        )
        scale = nextScale
        interactionStartScale = scale
        isPinchInteractionActive = false
    }

    /// The scale the triangle preset resolves to for a given media duration — the
    /// pure value behind `setVisibleDuration`, so callers that must SEED the zoom
    /// (owner B5: forcing the triangle preset on every project open) land on
    /// exactly the same scale the triangle toolbar button produces.
    static func triangleZoomScale(
        totalDuration: TimeInterval,
        visibleSeconds: TimeInterval
    ) -> Double {
        let safeVisibleSeconds = max(0.001, visibleSeconds.isFinite ? visibleSeconds : 0.001)
        let safeTotalDuration = max(0, totalDuration.isFinite ? totalDuration : 0)
        guard safeTotalDuration > safeVisibleSeconds else { return fitScale }
        return clampedScale(safeTotalDuration / safeVisibleSeconds)
    }

    private static var zoomWriteGeneration = 0
    private static func logZoomWrite(
        source: String,
        branch: String,
        visibleSeconds: TimeInterval,
        totalDuration: TimeInterval,
        previousScale: Double,
        nextScale: Double
    ) {
        zoomWriteGeneration += 1
        AutomationLogger.shared.log(
            "timeline_zoom_scale_write_probe",
            fields: [
                "probe_generation": .int(zoomWriteGeneration),
                "probe_source": .string(source),
                "probe_branch": .string(branch),
                "probe_visible_seconds": .double((visibleSeconds * 1000).rounded() / 1000),
                "probe_total_duration": .double((totalDuration * 1000).rounded() / 1000),
                "probe_previous_scale": .double((previousScale * 100).rounded() / 100),
                "probe_next_scale": .double((nextScale * 100).rounded() / 100),
                "probe_changed": .bool(previousScale != nextScale)
            ]
        )
    }

    mutating func zoomToOneFrameRulerScale(
        totalFrames: Int,
        viewportWidth: CGFloat,
        minimumFrameSpacing: CGFloat = TimelineRulerTickPolicy.minimumFrameTickPixelSpacing
    ) {
        scale = Self.oneFrameRulerScale(
            totalFrames: totalFrames,
            viewportWidth: viewportWidth,
            minimumFrameSpacing: minimumFrameSpacing
        )
        interactionStartScale = scale
        isPinchInteractionActive = false
    }

    /// Starts the presentation-only logical-width lease used by an
    /// normal/editing host transition.  The reference is intentionally the
    /// normal host's viewport: the edit host may be narrower, but a subtitle
    /// frame must not become a different on-screen length merely because the
    /// video player is present.  Callers release it through `fitToView()` or
    /// `clearLogicalPresentationWidth()` when the user explicitly returns to
    /// viewport-fit behavior.
    mutating func preserveLogicalPresentationWidth(viewportWidth: CGFloat) {
        let resolvedWidth = max(1, viewportWidth.isFinite ? viewportWidth : 1)
        logicalPresentationViewportWidth = resolvedWidth
    }

    mutating func clearLogicalPresentationWidth() {
        logicalPresentationViewportWidth = nil
    }

    var logicalPresentationContentWidth: CGFloat? {
        guard let reference = logicalPresentationViewportWidth else {
            return nil
        }
        return Self.contentWidth(forScale: scale, fitting: reference)
    }

    func contentWidth(fitting viewportWidth: CGFloat) -> CGFloat {
        let resolvedViewportWidth = max(1, viewportWidth.isFinite ? viewportWidth : 1)
        guard let logicalWidth = logicalPresentationContentWidth else {
            return Self.contentWidth(forScale: scale, fitting: resolvedViewportWidth)
        }
        return max(resolvedViewportWidth, logicalWidth)
    }

    static func contentWidth(
        forScale scale: Double,
        fitting viewportWidth: CGFloat
    ) -> CGFloat {
        let baseWidth = max(1, viewportWidth)
        let scaledWidth = baseWidth * CGFloat(scale)
        return max(baseWidth, min(Self.maximumContentWidth, scaledWidth))
    }

    static func clampedScale(_ value: Double) -> Double {
        min(Self.maximumScale, max(Self.fitScale, value))
    }

    /// A displayed 0% is a behavioral contract, not merely rounded chrome.
    /// Collapse every scale that rounds to 0% onto the exact fit scale so the
    /// viewport, low-zoom LOD, and overview seek policy cannot disagree.
    static func canonicalDisplayScale(_ value: Double) -> Double {
        let clamped = clampedScale(value)
        return displayPercent(forScale: clamped) == 0 ? fitScale : clamped
    }

    static func oneFrameRulerScale(
        totalFrames: Int,
        viewportWidth: CGFloat,
        minimumFrameSpacing: CGFloat = TimelineRulerTickPolicy.minimumFrameTickPixelSpacing
    ) -> Double {
        let safeTotalFrames = max(1, totalFrames)
        let safeViewportWidth = max(1, viewportWidth.isFinite ? viewportWidth : 1)
        let safeFrameSpacing = max(1, minimumFrameSpacing.isFinite ? minimumFrameSpacing : 1)
        let visibleFrameCapacity = max(1, Int(floor(safeViewportWidth / safeFrameSpacing)))
        let rawScale = Double(safeTotalFrames) / Double(visibleFrameCapacity)
        return min(clampedScale(rawScale), maximumEffectiveScale(fitting: safeViewportWidth))
    }

    static func maximumEffectiveScale(fitting viewportWidth: CGFloat) -> Double {
        let safeViewportWidth = max(1, viewportWidth.isFinite ? viewportWidth : 1)
        return max(fitScale, min(maximumScale, Double(maximumContentWidth / safeViewportWidth)))
    }

    static func detailedPinchMagnification(
        _ magnification: CGFloat,
        sensitivity: Double = Self.detailedPinchSensitivity
    ) -> CGFloat {
        let raw = Double(magnification)
        let safeMagnification = raw.isFinite ? max(0.05, raw) : 1
        let safeSensitivity = min(1, max(0.05, sensitivity))
        return CGFloat(pow(safeMagnification, safeSensitivity))
    }
}
