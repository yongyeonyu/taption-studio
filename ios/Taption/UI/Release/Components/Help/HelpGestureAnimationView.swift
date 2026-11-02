import SwiftUI

/// Pure text builders for a gesture spec, shared by the view and its tests.
enum HelpGestureAnimationText {
    static func phaseLabel(_ spec: HelpGestureSpec, _ index: Int, copy: HelpGuideCopy) -> String {
        guard spec.phases.indices.contains(index) else { return "" }
        return copy.text(
            spec.phaseKey(index),
            replacements: HelpGestureNumberFormat.replacements(spec.phases[index].values)
        ) ?? ""
    }

    /// "0.4-1.1 s" built from numbers and the localized seconds unit.
    static func timeRange(_ phase: HelpGesturePhase, copy: HelpGuideCopy) -> String {
        let unit = copy.text("help.guidebook.gesture.ui.unit.seconds") ?? ""
        let start = HelpGestureNumberFormat.string(phase.start)
        let end = HelpGestureNumberFormat.string(phase.end)
        return "\(start)\u{2013}\(end) \(unit)".trimmingCharacters(in: .whitespaces)
    }

    static func fingersText(_ spec: HelpGestureSpec, copy: HelpGuideCopy) -> String {
        copy.text(HelpGestureCopyKeys.fingers(spec.maximumFingerCount)) ?? ""
    }

    /// The full VoiceOver description: title, fingers, then every localized phase.
    static func accessibilityDescription(_ spec: HelpGestureSpec, copy: HelpGuideCopy) -> String {
        var parts: [String] = []
        if let title = copy.text(spec.titleKey) { parts.append(title) }
        let fingers = fingersText(spec, copy: copy)
        if !fingers.isEmpty { parts.append(fingers) }
        for index in spec.phases.indices {
            let label = phaseLabel(spec, index, copy: copy)
            guard !label.isEmpty else { continue }
            let text = copy.text(
                "help.guidebook.gesture.ui.phase.a11y",
                replacements: [
                    "{number}": String(index + 1),
                    "{total}": String(spec.phases.count),
                    "{time}": timeRange(spec.phases[index], copy: copy),
                    "{label}": label
                ]
            ) ?? label
            parts.append(text)
        }
        if let note = copy.text(spec.noteKey) { parts.append(note) }
        return parts.joined(separator: " ")
    }
}

/// Animated, scrubbable help for one touch-widget gesture, driven only by its
/// `HelpGestureSpec`. Honours Reduce Motion by not playing and showing the key
/// frame of the selected step.
struct HelpGestureAnimationView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize
    @ScaledMetric(relativeTo: .body) private var metaSize = TaptionTypographyMetrics.metadataFontSize
    @ScaledMetric(relativeTo: .body) private var controlSide: CGFloat = 44

    let spec: HelpGestureSpec
    let copy: HelpGuideCopy
    /// Comparison pages show two examples side by side and only play them.
    let offersTryIt: Bool

    @State private var clock: HelpGesturePlaybackClock
    @State private var sandbox: HelpTryItSandbox?
    @State private var recorder = HelpPracticeSessionRecorder()
    @State private var liveSession: HelpPracticeSession?
    @State private var tryItResult: HelpPracticeResult?
    @State private var previousTap: HelpPracticePreviousTap?
    @State private var isOnScreen = false
    @State private var resumeAfterInterruption = false

    init(spec: HelpGestureSpec, copy: HelpGuideCopy, offersTryIt: Bool = true) {
        self.spec = spec
        self.copy = copy
        self.offersTryIt = offersTryIt
        _clock = State(initialValue: HelpGesturePlaybackClock(duration: spec.duration))
    }

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    private var units: HelpGestureRenderUnits {
        HelpGestureRenderUnits(
            points: copy.text("help.guidebook.gesture.ui.unit.points") ?? "",
            seconds: copy.text("help.guidebook.gesture.ui.unit.seconds") ?? ""
        )
    }

    private var timelineIsRunning: Bool {
        clock.isPlaying && isOnScreen && scenePhase == .active && !reduceMotion && sandbox == nil
    }

    private var now: TimeInterval { Date.timeIntervalSinceReferenceDate }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let sandbox {
                tryItContent(sandbox)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !timelineIsRunning)) { context in
                    let time = clock.time(at: context.date.timeIntervalSinceReferenceDate)
                    VStack(alignment: .leading, spacing: 10) {
                        stageCard(time: time)
                        if offersTryIt { tryItToggle }
                        controls(time: time)
                        phaseStrip(time: time)
                        phaseList(time: time)
                    }
                }
            }
            if reduceMotion, let hint = copy.text("help.guidebook.gesture.ui.reducedMotion") {
                Text(hint)
                    .font(.system(size: metaSize))
                    .foregroundStyle(palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("label.help.gesture.reduced_motion")
            }
            if let note = copy.text(spec.noteKey) {
                Text(note)
                    .font(.system(size: bodySize))
                    .foregroundStyle(palette.chromeInk(0.85))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
                    .accessibilityIdentifier("label.help.gesture.note.\(spec.id)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            isOnScreen = true
            applyMotionPreference()
        }
        .onDisappear {
            clock.pause(at: now)
            isOnScreen = false
        }
        .onChange(of: reduceMotion) { _, _ in applyMotionPreference() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                resumeAfterInterruption = clock.isPlaying
                clock.pause(at: now)
            } else if resumeAfterInterruption, !reduceMotion {
                resumeAfterInterruption = false
                clock.play(at: now)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.help.gesture.\(spec.id)")
    }

    // MARK: Try it

    private var tryItToggle: some View {
        let isTrying = sandbox != nil
        return Button {
            toggleTryIt()
        } label: {
            Label(
                copy.text(isTrying ? "help.guidebook.tryIt.stop" : "help.guidebook.tryIt.start") ?? "",
                systemImage: isTrying ? "play.rectangle" : "hand.draw"
            )
            .font(.system(size: bodySize, weight: .semibold))
            .foregroundStyle(isTrying ? palette.accentPrimary : palette.accentOnPrimary)
            .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
            .frame(maxWidth: .infinity, minHeight: controlSide)
            .background(isTrying ? palette.subtleControlFill : palette.accentPrimaryStrongFill)
            .taptionSoftControlChrome(border: isTrying ? palette.border : palette.accentPrimaryStrongFill)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("button.help.gesture.try_it")
    }

    private func tryItContent(_ sandbox: HelpTryItSandbox) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HelpTryItStage(
                spec: spec,
                sandbox: sandbox,
                onTouches: HelpTryItTouchHandlers(
                    onBegan: { id, point, time in
                        recorder.touchBegan(id: id, at: point, time: time)
                        liveSession = recorder.session
                    },
                    onMoved: { id, point, time in
                        recorder.touchMoved(id: id, to: point, time: time)
                        liveSession = recorder.session
                    },
                    onEnded: { id, point, time in
                        guard let finished = recorder.touchEnded(id: id, at: point, time: time) else {
                            liveSession = recorder.session
                            return
                        }
                        let result = HelpGesturePracticeClassifier.classify(
                            finished, now: finished.endTime ?? 0, previous: previousTap
                        )
                        previousTap = HelpGesturePracticeClassifier.previousTap(after: finished, result: result)
                        tryItResult = result
                        liveSession = nil
                    },
                    onCancelled: {
                        recorder.cancel()
                        liveSession = nil
                    }
                )
            )
            .frame(maxWidth: .infinity)
            tryItToggle
            tryItResultLabel
            phaseList(time: 0)
        }
    }

    private var tryItResultLabel: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: liveSession == nil)) { _ in
            let live = liveSession.flatMap {
                HelpGesturePracticeClassifier.classify($0, now: CACurrentMediaTime(), previous: previousTap)
            }
            let result = live ?? tryItResult
            let message = result.flatMap { copy.text($0.messageKey, replacements: $0.replacements) }
                ?? copy.text("help.guidebook.practice.idle") ?? ""
            Text(message)
                .font(.system(size: bodySize))
                .foregroundStyle(palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: controlSide, alignment: .leading)
                .accessibilityIdentifier("label.help.practice.result")
        }
    }

    private func toggleTryIt() {
        if let sandbox {
            sandbox.stop()
            self.sandbox = nil
            recorder = HelpPracticeSessionRecorder()
            liveSession = nil
            tryItResult = nil
            previousTap = nil
            applyMotionPreference()
        } else {
            clock.pause(at: now)
            sandbox = HelpTryItSandbox(start: HelpRealStageContent.make(spec: spec, frame: spec.frame(at: 0)))
        }
    }

    // MARK: Time

    /// Autoplay unless Reduce Motion is on; then show the key frame of step 2
    /// (or 1) and let the reader step through the key frames.
    private func applyMotionPreference() {
        if reduceMotion {
            clock.pause(at: now)
            let index = min(1, max(0, spec.phases.count - 1))
            clock.seek(to: spec.phases.isEmpty ? 0 : spec.phases[index].keyTime, at: now)
        } else {
            clock.seek(to: 0, at: now)
            clock.play(at: now)
        }
    }

    private func togglePlayback() {
        if clock.isPlaying { clock.pause(at: now) } else { clock.play(at: now) }
    }

    private func toggleSpeed() {
        clock.setRate(clock.isHalfSpeed ? HelpGesturePlaybackClock.normalRate : HelpGesturePlaybackClock.halfRate, at: now)
    }

    private func select(phase index: Int) {
        guard spec.phases.indices.contains(index) else { return }
        clock.pause(at: now)
        clock.seek(to: spec.phases[index].keyTime, at: now)
    }

    // MARK: Stage

    private func stageCard(time: TimeInterval) -> some View {
        let frame = spec.frame(at: time)
        let renderer = HelpGestureSceneRenderer(spec: spec, palette: palette, units: units)
        return Group {
            if HelpRealWidgetStage.supports(spec.scene) {
                HelpRealWidgetStage(spec: spec, frame: frame, renderer: renderer)
            } else if HelpRealTransportStage.supports(spec.scene) {
                HelpRealTransportStage(spec: spec, frame: frame, renderer: renderer)
            } else {
                Canvas { context, size in
                    var drawing = context
                    renderer.draw(frame, in: &drawing, size: size)
                }
                .aspectRatio(spec.stage.width / spec.stage.height, contentMode: .fit)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel(Text(HelpGestureAnimationText.accessibilityDescription(spec, copy: copy)))
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier("canvas.help.gesture.\(spec.id)")
    }

    // MARK: Controls

    private func controls(time: TimeInterval) -> some View {
        HStack(spacing: 10) {
            Button {
                togglePlayback()
            } label: {
                Image(systemName: clock.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: HelpLayoutMetrics.sectionTitleFontSize, weight: .semibold))
                    .foregroundStyle(palette.accentOnPrimary)
                    .frame(width: controlSide, height: controlSide)
                    .background(Circle().fill(palette.accentPrimary))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(copy.text(clock.isPlaying ? "help.guidebook.gesture.ui.pause" : "help.guidebook.gesture.ui.play") ?? ""))
            .accessibilityIdentifier("button.help.gesture.play")

            Button {
                toggleSpeed()
            } label: {
                Text(verbatim: "0.5x")
                    .font(TaptionTypographyMetrics.timecodeFont(size: metaSize, weight: .semibold))
                    .foregroundStyle(clock.isHalfSpeed ? palette.accentOnPrimary : palette.primaryText)
                    .frame(minWidth: controlSide, minHeight: controlSide)
                    .background(
                        Capsule().fill(clock.isHalfSpeed ? palette.accentPrimary : palette.subtleControlFill)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(copy.text("help.guidebook.gesture.ui.halfSpeed") ?? ""))
            .accessibilityValue(Text(copy.text(clock.isHalfSpeed ? "help.guidebook.gesture.ui.on" : "help.guidebook.gesture.ui.off") ?? ""))
            .accessibilityAddTraits(clock.isHalfSpeed ? .isSelected : [])
            .accessibilityIdentifier("button.help.gesture.half_speed")

            Slider(
                value: Binding(
                    get: { spec.clamped(time) },
                    set: { clock.seek(to: $0, at: now) }
                ),
                in: 0...spec.duration,
                onEditingChanged: { editing in
                    if editing {
                        resumeAfterInterruption = clock.isPlaying
                        clock.pause(at: now)
                    } else if resumeAfterInterruption, !reduceMotion {
                        resumeAfterInterruption = false
                        clock.play(at: now)
                    }
                }
            )
            .tint(palette.accentPrimary)
            .accessibilityLabel(Text(copy.text("help.guidebook.gesture.ui.position") ?? ""))
            .accessibilityValue(Text(sliderValueText(time: time)))
            .accessibilityIdentifier("slider.help.gesture.position")

            Text(verbatim: "\(String(format: "%.1f", time)) / \(HelpGestureNumberFormat.string(spec.duration))")
                .font(.system(size: metaSize, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.chromeInk(0.7))
                .fixedSize()
                .accessibilityHidden(true)
        }
    }

    private func sliderValueText(time: TimeInterval) -> String {
        let index = spec.phaseIndex(at: time)
        let label = HelpGestureAnimationText.phaseLabel(spec, index, copy: copy)
        return copy.text(
            "help.guidebook.gesture.ui.phase.value",
            replacements: [
                "{number}": String(index + 1),
                "{total}": String(spec.phases.count),
                "{label}": label
            ]
        ) ?? label
    }

    // MARK: Phase strip and list

    private func phaseStrip(time: TimeInterval) -> some View {
        let active = spec.phaseIndex(at: time)
        return GeometryReader { proxy in
            ZStack(alignment: .leading) {
                ForEach(Array(spec.phases.enumerated()), id: \.offset) { index, phase in
                    let x = proxy.size.width * phase.start / spec.duration
                    let width = max(6, proxy.size.width * phase.duration / spec.duration - 3)
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(index == active
                            ? palette.accentPrimary
                            : (index < active ? palette.accentPrimary.opacity(0.35) : palette.subtleControlFill))
                        .frame(width: width, height: 22)
                        .overlay(
                            Text(verbatim: String(index + 1))
                                .font(.system(size: TaptionTypographyMetrics.compactPreviewFontSize, weight: .semibold))
                                .foregroundStyle(index == active ? palette.accentOnPrimary : palette.chromeInk(0.75))
                                .opacity(width > 16 ? 1 : 0)
                        )
                        .offset(x: x)
                        .onTapGesture { select(phase: index) }
                }
                Rectangle()
                    .fill(palette.primaryText.opacity(0.8))
                    .frame(width: 2, height: 28)
                    .offset(x: proxy.size.width * min(1, time / spec.duration) - 1)
            }
            .frame(height: 28)
        }
        .frame(height: 28)
        .accessibilityHidden(true)
    }

    private func phaseList(time: TimeInterval) -> some View {
        let active = spec.phaseIndex(at: time)
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(spec.phases.enumerated()), id: \.offset) { index, phase in
                let label = HelpGestureAnimationText.phaseLabel(spec, index, copy: copy)
                if !label.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        HelpGuideCalloutBadge(number: index + 1)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: HelpGestureAnimationText.timeRange(phase, copy: copy))
                                .font(.system(size: metaSize, weight: .semibold, design: .monospaced))
                                .foregroundStyle(index == active ? palette.accentPrimary : palette.chromeInk(0.6))
                            Text(label)
                                .font(.system(size: bodySize, weight: index == active ? .semibold : .regular))
                                .foregroundStyle(index == active ? palette.primaryText : palette.chromeInk(0.85))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, TaptionDesignMetrics.tightSpacing)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(index == active ? palette.accentPrimary.opacity(0.10) : Color.clear)
                    )
                    .contentShape(Rectangle())
                    .onTapGesture { select(phase: index) }
                    .accessibilityIdentifier("row.help.gesture.phase.\(index + 1)")
                }
            }
        }
        .accessibilityHidden(true)
    }
}
