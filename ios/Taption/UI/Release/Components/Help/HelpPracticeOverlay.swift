import GameController
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// The coach over the real editor. It takes no touch outside its card, so everything the
/// reader does goes to the editor; it only watches, and moves on when the step is done.
struct HelpPracticeOverlay: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize
    @ScaledMetric(relativeTo: .body) private var minimumHit: CGFloat = 44
    @AppStorage(HelpKeyboardLayout.storageKey) private var keyboardLayoutRaw = HelpKeyboardLayout.apple.rawValue

    @ObservedObject var model: ContentViewModel
    let anchors: [HelpCoreTutorialAnchor: CGRect]
    /// The steps to walk, before this device's availability filter. Help's chapters pass
    /// `HelpTourCatalog.practice`; the first start passes `HelpTourCatalog.firstRun`.
    var steps: [HelpTourStep] = HelpTourCatalog.practice
    /// Steps already done in an earlier session: the card opens at the first step not in
    /// this set (or at the first step again when every step is done).
    var completedStepIDs: Set<String> = []
    /// The first start's finish card points to Help for the rest; a chapter's says the
    /// chapter is done.
    var isFirstRun = false
    /// The chapter the finish card offers next; nil after the last chapter.
    var nextChapter: HelpTourChapter? = nil
    /// Continues into `nextChapter` without leaving the sample.
    var onNextChapter: (HelpTourChapter) -> Void = { _ in }
    /// Called with the step id when its check passed, and never on Skip.
    var onStepComplete: (String) -> Void = { _ in }
    let onFinish: () -> Void

    @State private var index = 0
    @State private var didPositionAtResume = false
    @State private var start: HelpPracticeObservation?
    @State private var didComplete = false
    @State private var isFinished = false
    @State private var isKeyboardVisible = false
    @State private var recorder = HelpPracticeSessionRecorder()
    @State private var lastGesture: HelpPracticeResult?
    @State private var previousTap: HelpPracticePreviousTap?
    @State private var cardHeight: CGFloat = 160
    /// The card in window coordinates: touches that start here (Skip, Finish) are the
    /// reader talking to the coach, not a gesture for the editor, so the watch skips them.
    @State private var cardFrame: CGRect = .zero
    /// Bumps once per wrong recognised action; the ring pulses once on each change.
    @State private var wrongActionPulse = 0
    @State private var isPulsing = false

    private var availableSteps: [HelpTourStep] {
        HelpTourCatalog.available(
            steps,
            isPad: UIDevice.current.userInterfaceIdiom == .pad,
            hasHardwareKeyboard: GCKeyboard.coalesced != nil
        )
    }
    private var step: HelpTourStep { availableSteps[min(index, availableSteps.count - 1)] }
    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        GeometryReader { proxy in
            let target = isFinished || availableSteps.isEmpty ? nil : targetFrame()
            let cardWidth = min(proxy.size.width - 32, 560)
            let layout = HelpPracticeCardPlacement.layout(
                container: proxy.size,
                cardSize: CGSize(width: cardWidth, height: cardHeight),
                topInset: proxy.safeAreaInsets.top + 8,
                spotlight: target.map { HelpConnectorGeometry.spotlight(around: $0, metrics: .standard) }
            )
            let cardRect = layout.frame
            ZStack {
                // The same scrim, spotlight and connector as the tour, lighter so the
                // editor stays readable; it takes no touch, the fingers reach the editor.
                HelpTourChrome(
                    target: target,
                    card: cardRect,
                    side: layout.side,
                    size: proxy.size,
                    dim: .practice,
                    palette: palette
                )
                if let target {
                    // One pulse on a wrong action, over the chrome's still ring.
                    let ring = HelpConnectorGeometry.spotlight(around: target, metrics: .standard)
                    RoundedRectangle(cornerRadius: HelpTourChromeMetrics.standard.spotlightCornerRadius, style: .continuous)
                        .stroke(palette.accentPrimary, lineWidth: HelpTourChromeMetrics.standard.strokeWidth)
                        .frame(width: ring.width, height: ring.height)
                        .position(x: ring.midX, y: ring.midY)
                        .scaleEffect(isPulsing ? 1.04 : 1)
                        .opacity(isPulsing ? 1 : 0)
                        .animation(.easeInOut(duration: 0.18), value: isPulsing)
                        .allowsHitTesting(false)
                }
                targetProbe(target: target)
                card
                    .frame(width: cardWidth, alignment: .leading)
                    .background(palette.popupBackground)
                    .taptionSoftControlChrome(border: palette.border)
                    .background(VideoSurfaceControlExclusion())
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { cardHeight = $0 }
                    .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { cardFrame = $0 }
                    .position(x: cardRect.midX, y: cardRect.midY)
            }
            .background(HelpPracticeTouchObserver(
                ignoredFrame: cardFrame,
                onBegan: began, onMoved: moved, onEnded: ended, onCancelled: cancelled
            ))
        }
        .ignoresSafeArea()
        .onAppear {
            guard !didPositionAtResume else { return }
            didPositionAtResume = true
            index = HelpTourProgressStore.firstIncompleteIndex(in: availableSteps, completed: completedStepIDs)
        }
        .task(id: index) { await watch() }
        .task(id: wrongActionPulse) {
            guard wrongActionPulse > 0 else { return }
            isPulsing = true
            try? await Task.sleep(for: .milliseconds(200))
            isPulsing = false
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isKeyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isKeyboardVisible = false
        }
    }

    // MARK: Card

    private func text(_ key: String) -> String {
        appUILocalization.text(key: key, source: "")
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isFinished || availableSteps.isEmpty {
                if let nextChapter {
                    // Owner 2026-11-06: each chapter asks before running into the next.
                    Text(text("help.practice.chapterFinished")
                        .replacingOccurrences(of: "{next}", with: text("help.tour.chapter.\(nextChapter.rawValue)")))
                        .accessibilityIdentifier("label.help.practice.finished")
                        .font(.system(size: bodySize, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        button("help.practice.end", identifier: "button.help.practice.end", prominent: false, action: onFinish)
                        Spacer(minLength: 0)
                        button("help.practice.nextChapter", identifier: "button.help.practice.nextChapter", prominent: true) {
                            onNextChapter(nextChapter)
                        }
                    }
                } else {
                    Text(text(
                        isFirstRun ? "help.practice.firstRunFinished"
                            : steps.first?.chapter.isShortcutChapter == true ? "help.practice.shortcutsFinished"
                            : "help.practice.finished"
                    ))
                        .accessibilityIdentifier("label.help.practice.finished")
                        .font(.system(size: bodySize, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    button("help.practice.end", identifier: "button.help.practice.end", prominent: true, action: onFinish)
                }
            } else {
                Text(text("help.tutorial.core.stepCount")
                    .replacingOccurrences(of: "{current}", with: "\(index + 1)")
                    .replacingOccurrences(of: "{total}", with: "\(availableSteps.count)"))
                    .font(.system(size: bodySize, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                    .accessibilityIdentifier("label.help.practice.progress")
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(text(step.headlineKey))
                            .font(.system(size: bodySize, weight: .semibold))
                            .foregroundStyle(palette.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(detailText)
                            .font(.system(size: bodySize))
                            .foregroundStyle(palette.chromeInk(0.85))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let specID = step.previewSpecID, let spec = HelpGestureSpecCatalog.spec(for: specID) {
                        HelpGestureLoopThumbnail(
                            spec: spec,
                            copy: HelpGuideCopy(localization: appUILocalization),
                            showsHand: true
                        )
                        .id(step.id)
                        .frame(width: 190)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
                if let actionID = step.shortcutActionID {
                    HelpShortcutKeyboardView(chord: shortcutChord(actionID), layout: keyboardLayout)
                        .id(step.id)
                    if GCKeyboard.coalesced == nil {
                        Text(text("help.practice.shortcutKeyboardNeeded"))
                            .font(.system(size: bodySize))
                            .foregroundStyle(palette.chromeInk(0.72))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("label.help.practice.keyboardNeeded")
                    }
                }
                if didComplete {
                    Label(text("help.practice.done"), systemImage: "checkmark.circle.fill")
                        .font(.system(size: bodySize, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                        .accessibilityIdentifier("label.help.practice.done")
                } else if let feedback {
                    Text(feedback)
                        .font(.system(size: bodySize))
                        .foregroundStyle(palette.accentWarning)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("label.help.practice.feedback")
                }
                HStack(spacing: 8) {
                    button("help.practice.end", identifier: "button.help.practice.end", prominent: false, action: onFinish)
                    Spacer(minLength: 0)
                    button("help.practice.skip", identifier: "button.help.practice.skip", prominent: false, action: advance)
                }
            }
        }
        .padding(TaptionPopupMetrics.contentPadding)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.help.practice")
    }

    private var keyboardLayout: HelpKeyboardLayout {
        HelpKeyboardLayout(rawValue: keyboardLayoutRaw) ?? .apple
    }

    private func shortcutChord(_ actionID: String) -> SpecialButtonKeyChord? {
        HelpShortcutPractice.chord(for: actionID, overrides: model.keyboardShortcutOverrides)
    }

    /// A shortcut step names the reader's own chord on the chosen keyboard.
    private var detailText: String {
        let detail = text(step.detailKey)
        guard let actionID = step.shortcutActionID, let chord = shortcutChord(actionID) else { return detail }
        return detail.replacingOccurrences(of: "{keys}", with: keyboardLayout.keyLabels(for: chord).joined(separator: "+"))
    }

    /// Says what the touch widget saw when it was not what the step asks for. A button
    /// step expects a tap, so any other recognised gesture is the wrong action there.
    private var feedback: String? {
        guard let lastGesture, Self.isWrongAction(lastGesture.kind, for: step) else { return nil }
        let message = appUILocalization.text(key: lastGesture.messageKey, source: "")
        // The classifier's keys already carry their braces.
        return lastGesture.replacements.reduce(message) { $0.replacingOccurrences(of: $1.key, with: $1.value) }
    }

    /// Pure, so the table test can check it: a recognised gesture other than the step's
    /// gesture, or a finger gesture on a button step, does not advance and is reported.
    static func isWrongAction(_ gesture: HelpPracticeResult.Kind, for step: HelpTourStep) -> Bool {
        guard gesture != .waiting, gesture != .notRecognized else { return false }
        if let expected = step.requirement?.gesture { return gesture != expected }
        return gesture != .tap && gesture != .doubleTap
    }

    private func button(
        _ key: String,
        identifier: String,
        prominent: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(text(key))
                .font(.system(size: bodySize, weight: .semibold))
                .foregroundStyle(prominent ? palette.accentOnPrimary : palette.accentPrimary)
                .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                .frame(minHeight: minimumHit)
                .background(prominent ? palette.accentPrimaryStrongFill : palette.subtleControlFill)
                .taptionSoftControlChrome(border: prominent ? palette.accentPrimaryStrongFill : palette.border)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private func targetFrame() -> CGRect? {
        step.anchors.regions.compactMap { anchors[$0] }.reduce(CGRect?.none) { $0?.union($1) ?? $1 }
    }

    /// Automation-only: the ring is drawn, so a UI test reads its frame here instead of
    /// guessing where the touch widget is.
    @ViewBuilder
    private func targetProbe(target: CGRect?) -> some View {
        if ProcessInfo.processInfo.environment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] == "1" {
            let label: String = target.map {
                String(format: "%.1f|%.1f|%.1f|%.1f", locale: Locale(identifier: "en_US_POSIX"), $0.minX, $0.minY, $0.width, $0.height)
            } ?? "none"
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement()
                .accessibilityIdentifier("probe.help.practice.target")
                .accessibilityLabel(Text(verbatim: label))
        }
    }

    // MARK: Checking

    /// Polls rather than observing every published value: the editor stays free of
    /// tutorial work on its input path, and a tenth of a second is soon enough to praise.
    /// A step with a `setup` waits for it before taking its start observation, so what the
    /// reader does to get ready is not mistaken for the step itself.
    private func watch() async {
        didComplete = false
        lastGesture = nil
        start = nil
        guard !availableSteps.isEmpty else { return }
        if !isFinished, step.startsInNormalSearchMode {
            TimelinePlayheadKnobModeStore.shared.setPlaybackSearchMode(.normal)
        }
        while !Task.isCancelled, !isFinished {
            if start == nil {
                let now = model.helpPracticeObservation(isKeyboardVisible: isKeyboardVisible)
                if step.setup?.holds(now) ?? true { start = now }
                try? await Task.sleep(for: .milliseconds(100))
                continue
            }
            try? await Task.sleep(for: .milliseconds(100))
            guard let start, !didComplete else { continue }
            let now = model.helpPracticeObservation(isKeyboardVisible: isKeyboardVisible)
            if step.isComplete(from: start, to: now, lastGesture: lastGesture?.kind) {
                didComplete = true
                onStepComplete(step.id)
                try? await Task.sleep(for: .milliseconds(1_100))
                guard !Task.isCancelled else { return }
                advance()
                return
            }
        }
    }

    private func advance() {
        if index + 1 < availableSteps.count {
            index += 1
        } else {
            isFinished = true
        }
    }

    /// Keeps the card and pulses the ring when the touch widget saw something other than
    /// the asked action; the step does not move on.
    private func noteGesture(_ result: HelpPracticeResult) {
        let wasWrong = lastGesture.map { Self.isWrongAction($0.kind, for: step) } ?? false
        lastGesture = result
        if Self.isWrongAction(result.kind, for: step), !wasWrong {
            wrongActionPulse += 1
        }
    }

    // MARK: Touches

    private func began(_ id: Int, _ point: CGPoint, _ time: TimeInterval) {
        recorder.touchBegan(id: id, at: point, time: time)
    }

    private func moved(_ id: Int, _ point: CGPoint, _ time: TimeInterval) {
        recorder.touchMoved(id: id, to: point, time: time)
        if let session = recorder.session,
           let live = HelpGesturePracticeClassifier.classify(session, now: time, previous: previousTap),
           live.isRecognized {
            noteGesture(live)
        }
    }

    private func ended(_ id: Int, _ point: CGPoint, _ time: TimeInterval) {
        guard let finished = recorder.touchEnded(id: id, at: point, time: time) else { return }
        let result = HelpGesturePracticeClassifier.classify(finished, now: finished.endTime ?? time, previous: previousTap)
        previousTap = HelpGesturePracticeClassifier.previousTap(after: finished, result: result)
        if let result { noteGesture(result) }
    }

    private func cancelled() {
        recorder.cancel()
    }
}

/// Watches every touch in the window without taking one from the editor. Touches that
/// begin inside `ignoredFrame` (the coach's card) are left out entirely, so a tap on Skip
/// never becomes the first half of a double tap for the next step.
private final class HelpPracticeTouchRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    var onBegan: ((Int, CGPoint, TimeInterval) -> Void)?
    var onMoved: ((Int, CGPoint, TimeInterval) -> Void)?
    var onEnded: ((Int, CGPoint, TimeInterval) -> Void)?
    var onCancelled: (() -> Void)?
    var ignoredFrame: CGRect = .zero

    private var identifiers: [ObjectIdentifier: Int] = [:]
    private var ignored: Set<ObjectIdentifier> = []
    private var nextIdentifier = 0
    private var liveCount = 0

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }

    private func identifier(for touch: UITouch) -> Int {
        let key = ObjectIdentifier(touch)
        if let existing = identifiers[key] { return existing }
        nextIdentifier += 1
        identifiers[key] = nextIdentifier
        return nextIdentifier
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            let location = touch.location(in: view)
            if ignoredFrame.contains(location) {
                ignored.insert(ObjectIdentifier(touch))
                continue
            }
            liveCount += 1
            onBegan?(identifier(for: touch), location, touch.timestamp)
        }
        state = state == .possible ? .began : .changed
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches where !ignored.contains(ObjectIdentifier(touch)) {
            onMoved?(identifier(for: touch), touch.location(in: view), touch.timestamp)
        }
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            let key = ObjectIdentifier(touch)
            if ignored.remove(key) != nil { continue }
            onEnded?(identifier(for: touch), touch.location(in: view), touch.timestamp)
            identifiers[key] = nil
            liveCount = max(0, liveCount - 1)
        }
        state = liveCount == 0 ? .ended : .changed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        identifiers = [:]
        ignored = []
        liveCount = 0
        onCancelled?()
        state = .cancelled
    }

    override func reset() {
        identifiers = [:]
        ignored = []
        liveCount = 0
        super.reset()
    }
}

private struct HelpPracticeTouchObserver: UIViewRepresentable {
    let ignoredFrame: CGRect
    let onBegan: (Int, CGPoint, TimeInterval) -> Void
    let onMoved: (Int, CGPoint, TimeInterval) -> Void
    let onEnded: (Int, CGPoint, TimeInterval) -> Void
    let onCancelled: () -> Void

    final class HostView: UIView {
        let recognizer = HelpPracticeTouchRecognizer(target: nil, action: nil)

        override func didMoveToWindow() {
            super.didMoveToWindow()
            recognizer.view?.removeGestureRecognizer(recognizer)
            window?.addGestureRecognizer(recognizer)
        }
    }

    func makeUIView(context: Context) -> HostView {
        let view = HostView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: HostView, context: Context) {
        uiView.recognizer.ignoredFrame = ignoredFrame
        uiView.recognizer.onBegan = onBegan
        uiView.recognizer.onMoved = onMoved
        uiView.recognizer.onEnded = onEnded
        uiView.recognizer.onCancelled = onCancelled
    }

    static func dismantleUIView(_ uiView: HostView, coordinator: ()) {
        uiView.recognizer.view?.removeGestureRecognizer(uiView.recognizer)
    }
}
