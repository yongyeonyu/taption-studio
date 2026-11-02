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

    @ObservedObject var model: ContentViewModel
    let anchors: [HelpCoreTutorialAnchor: CGRect]
    let onFinish: () -> Void

    @State private var index = 0
    @State private var start: HelpPracticeObservation?
    @State private var didComplete = false
    @State private var isFinished = false
    @State private var isKeyboardVisible = false
    @State private var recorder = HelpPracticeSessionRecorder()
    @State private var lastGesture: HelpPracticeResult?
    @State private var previousTap: HelpPracticePreviousTap?
    @State private var cardHeight: CGFloat = 160

    private let steps = HelpTourCatalog.practice
    private var step: HelpTourStep { steps[index] }
    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        GeometryReader { proxy in
            let target = isFinished ? nil : targetFrame()
            // Always at the top: the fingers need the touch widget and the transport below.
            let cardWidth = min(proxy.size.width - 32, 560)
            let topInset = proxy.safeAreaInsets.top + 8
            let cardFrame = CGRect(
                x: (proxy.size.width - cardWidth) / 2,
                y: max(topInset, 56),
                width: cardWidth,
                height: cardHeight
            )
            ZStack {
                // The same scrim, spotlight and connector as the tour, lighter so the
                // editor stays readable; it takes no touch, the fingers reach the editor.
                HelpTourChrome(
                    target: target,
                    card: cardFrame,
                    side: .above,
                    size: proxy.size,
                    dim: .practice,
                    palette: palette
                )
                card
                    .frame(width: cardWidth, alignment: .leading)
                    .background(palette.popupBackground)
                    .taptionSoftControlChrome(border: palette.border)
                    .background(VideoSurfaceControlExclusion())
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { cardHeight = $0 }
                    .position(x: cardFrame.midX, y: cardFrame.midY)
            }
            .background(HelpPracticeTouchObserver(onBegan: began, onMoved: moved, onEnded: ended, onCancelled: cancelled))
        }
        .ignoresSafeArea()
        .task(id: index) { await watch() }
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
            if isFinished {
                Text(text("help.practice.finished"))
                    .font(.system(size: bodySize, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                button("help.practice.end", identifier: "button.help.practice.end", prominent: true, action: onFinish)
            } else {
                Text(text("help.tutorial.core.stepCount")
                    .replacingOccurrences(of: "{current}", with: "\(index + 1)")
                    .replacingOccurrences(of: "{total}", with: "\(steps.count)"))
                    .font(.system(size: bodySize, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                    .accessibilityIdentifier("label.help.practice.progress")
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(text(step.headlineKey))
                            .font(.system(size: bodySize, weight: .semibold))
                            .foregroundStyle(palette.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(text(step.detailKey))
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

    /// Says what the touch widget saw when it was not what the step asks for.
    private var feedback: String? {
        guard let lastGesture, let expected = step.requirement?.gesture, lastGesture.kind != expected else { return nil }
        let message = appUILocalization.text(key: lastGesture.messageKey, source: "")
        // The classifier's keys already carry their braces.
        return lastGesture.replacements.reduce(message) { $0.replacingOccurrences(of: $1.key, with: $1.value) }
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

    // MARK: Checking

    /// Polls rather than observing every published value: the editor stays free of
    /// tutorial work on its input path, and a tenth of a second is soon enough to praise.
    private func watch() async {
        didComplete = false
        lastGesture = nil
        start = model.helpPracticeObservation(isKeyboardVisible: isKeyboardVisible)
        while !Task.isCancelled, !isFinished {
            try? await Task.sleep(for: .milliseconds(100))
            guard let start, !didComplete else { continue }
            let now = model.helpPracticeObservation(isKeyboardVisible: isKeyboardVisible)
            if step.isComplete(from: start, to: now, lastGesture: lastGesture?.kind) {
                didComplete = true
                try? await Task.sleep(for: .milliseconds(1_100))
                guard !Task.isCancelled else { return }
                advance()
                return
            }
        }
    }

    private func advance() {
        if index + 1 < steps.count {
            index += 1
        } else {
            isFinished = true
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
            lastGesture = live
        }
    }

    private func ended(_ id: Int, _ point: CGPoint, _ time: TimeInterval) {
        guard let finished = recorder.touchEnded(id: id, at: point, time: time) else { return }
        let result = HelpGesturePracticeClassifier.classify(finished, now: finished.endTime ?? time, previous: previousTap)
        previousTap = HelpGesturePracticeClassifier.previousTap(after: finished, result: result)
        lastGesture = result
    }

    private func cancelled() {
        recorder.cancel()
    }
}

/// Watches every touch in the window without taking one from the editor.
private final class HelpPracticeTouchRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    var onBegan: ((Int, CGPoint, TimeInterval) -> Void)?
    var onMoved: ((Int, CGPoint, TimeInterval) -> Void)?
    var onEnded: ((Int, CGPoint, TimeInterval) -> Void)?
    var onCancelled: (() -> Void)?

    private var identifiers: [ObjectIdentifier: Int] = [:]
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
            liveCount += 1
            onBegan?(identifier(for: touch), touch.location(in: view), touch.timestamp)
        }
        state = state == .possible ? .began : .changed
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches {
            onMoved?(identifier(for: touch), touch.location(in: view), touch.timestamp)
        }
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            onEnded?(identifier(for: touch), touch.location(in: view), touch.timestamp)
            identifiers[ObjectIdentifier(touch)] = nil
            liveCount = max(0, liveCount - 1)
        }
        state = liveCount == 0 ? .ended : .changed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        identifiers = [:]
        liveCount = 0
        onCancelled?()
        state = .cancelled
    }

    override func reset() {
        identifiers = [:]
        liveCount = 0
        super.reset()
    }
}

private struct HelpPracticeTouchObserver: UIViewRepresentable {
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
        uiView.recognizer.onBegan = onBegan
        uiView.recognizer.onMoved = onMoved
        uiView.recognizer.onEnded = onEnded
        uiView.recognizer.onCancelled = onCancelled
    }

    static func dismantleUIView(_ uiView: HostView, coordinator: ()) {
        uiView.recognizer.view?.removeGestureRecognizer(uiView.recognizer)
    }
}
