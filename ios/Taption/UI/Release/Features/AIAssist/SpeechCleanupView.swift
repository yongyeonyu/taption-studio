import SwiftUI
import TaptionSpeechPolicy

/// Host overlay for the filler/silence cleanup popup (`AIASST1128`). Mounted
/// once by `ContentView`; renders nothing until the menu intent arrives.
struct SpeechCleanupOverlayView: View {
    @ObservedObject var coordinator: SpeechCleanupCoordinator
    let isEnabled: Bool
    let onPresent: () -> Void

    var body: some View {
        ZStack {
            Color.clear
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)
            if isEnabled, let state = coordinator.state {
                Color.black.opacity(TaptionDesignMetrics.modalScrimOpacity)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
                    .onTapGesture { if state.phase != .applying { coordinator.dismiss() } }
                SpeechCleanupView(coordinator: coordinator, state: state)
                    .shadow(color: Color.black.opacity(0.7), radius: 18, x: 0, y: 10)
            }
        }
        .background {
            if isEnabled, coordinator.state != nil {
                VideoSurfaceControlExclusion().ignoresSafeArea()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .taptionPresentSpeechCleanup)) { _ in
            guard isEnabled else { return }
            onPresent()
        }
    }
}

/// The popup card: renders `SpeechCleanupState`; every mutation goes through
/// the coordinator. Icon controls are icon-only; their meaning is in the
/// accessibility label.
struct SpeechCleanupView: View {
    @ObservedObject var coordinator: SpeechCleanupCoordinator
    let state: SpeechCleanupState

    @Environment(\.appUILocalization) private var localization
    @Environment(\.editorInterfaceSettings) private var settings

    private enum Layout {
        static let cardMaxWidth: CGFloat = 620
        static let screenMargin: CGFloat = 16
        static let listMaxHeight: CGFloat = 300
        static let stripHeight: CGFloat = 44
    }

    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
            header
            Divider().overlay(settings.palette.decorativeDivider)
            content
        }
        .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
        .foregroundStyle(settings.palette.primaryText)
        .padding(TaptionPopupMetrics.contentPadding)
        .frame(maxWidth: isPhone ? .infinity : Layout.cardMaxWidth, alignment: .topLeading)
        .taptionMainScreenPopupChrome(palette: settings.palette)
        .padding(.horizontal, isPhone ? 0 : Layout.screenMargin)
        .taptionPhoneSheetPlacement(
            isActive: isPhone,
            palette: settings.palette,
            onDismiss: { coordinator.dismiss() }
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.speech_cleanup")
    }

    private var header: some View {
        HStack(spacing: TaptionPopupMetrics.sectionSpacing) {
            Image(systemName: "waveform.path.badge.minus")
                .font(.system(size: TaptionPopupMetrics.iconSlotWidth, weight: .semibold))
                .foregroundStyle(settings.palette.accentPrimary)
                .accessibilityHidden(true)
            Text(localization.text(AppUIStrings.speechCleanupTitle))
                .taptionPopupTextStyle(.title, palette: settings.palette)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("label.speech_cleanup.title")
            Spacer(minLength: 4)
            iconButton("xmark", AppUIStrings.speechCleanupCloseButton, id: "button.speech_cleanup.close") {
                coordinator.dismiss()
            }
            .disabled(state.phase == .applying)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let reason = state.unavailable {
            message(unavailableMessage(reason), id: "label.speech_cleanup.unavailable")
        } else {
            Text(localization.text(AppUIStrings.speechCleanupIntro))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(settings.palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            switch state.phase {
            case .analyzing:
                HStack(spacing: 8) {
                    ProgressView()
                    message(AppUIStrings.speechCleanupAnalyzingMessage, id: "label.speech_cleanup.analyzing")
                }
            case .ready, .applying:
                if state.candidates.isEmpty {
                    message(AppUIStrings.speechCleanupEmptyMessage, id: "label.speech_cleanup.empty")
                } else {
                    candidateStrip
                    candidateList
                    footer
                }
            case .applied(let count, let frames):
                HStack {
                    Text(Self.appliedText(count: count, seconds: state.seconds(frames), localization: localization))
                    .accessibilityIdentifier("label.speech_cleanup.applied")
                    Spacer(minLength: 4)
                    iconButton("arrow.uturn.backward", AppUIStrings.speechCleanupUndoButton, id: "button.speech_cleanup.undo") {
                        coordinator.undoLastApply()
                    }
                }
            case .failed, .stale:
                HStack {
                    message(
                        state.phase == .stale ? AppUIStrings.speechCleanupStaleMessage : AppUIStrings.speechCleanupFailedMessage,
                        id: "label.speech_cleanup.problem"
                    )
                    Spacer(minLength: 4)
                    iconButton("arrow.clockwise", AppUIStrings.speechCleanupSearchAgainButton, id: "button.speech_cleanup.search_again") {
                        coordinator.present()
                    }
                }
            }
        }
    }

    // MARK: Strip (scrub selection)

    private var candidateStrip: some View {
        SpeechCleanupStrip(
            state: state,
            selectedColor: settings.palette.accentPrimary,
            idleColor: settings.palette.secondaryText,
            onScrub: { coordinator.scrub($0) }
        )
        .frame(height: Layout.stripHeight)
        .accessibilityElement()
        .accessibilityLabel(localization.text(AppUIStrings.speechCleanupStripLabel))
        .accessibilityHint(localization.text(AppUIStrings.speechCleanupStripHint))
        .accessibilityIdentifier("strip.speech_cleanup.candidates")
    }

    // MARK: List

    private var candidateList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                ForEach(state.candidates) { candidate in
                    row(candidate)
                }
            }
        }
        .frame(maxHeight: Layout.listMaxHeight)
    }

    private func row(_ candidate: SpeechCleanupCandidate) -> some View {
        let selected = state.selectedIDs.contains(candidate.id)
        let cuttable = candidate.kind.isCutSuggested
        return Button(action: { coordinator.toggle(candidate.id) }) {
            HStack(spacing: 10) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? settings.palette.accentPrimary : settings.palette.secondaryText)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(localization.text(kindTitle(candidate.kind)))
                        .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .semibold))
                    Text(rowDetail(candidate))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                        .foregroundStyle(settings.palette.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!cuttable || !state.isSelectable)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(cuttable ? localization.text(AppUIStrings.speechCleanupRowHint) : "")
        .accessibilityIdentifier("row.speech_cleanup.\(candidate.id)")
    }

    private var footer: some View {
        HStack(spacing: TaptionPopupMetrics.sectionSpacing) {
            Text(Self.summaryText(
                selected: state.selectedCandidates.count,
                total: state.candidates.filter { $0.kind.isCutSuggested }.count,
                seconds: state.seconds(state.selectedCutFrameCount),
                localization: localization
            ))
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
            .foregroundStyle(settings.palette.secondaryText)
            .accessibilityIdentifier("label.speech_cleanup.summary")
            Spacer(minLength: 4)
            iconButton("checklist.checked", AppUIStrings.speechCleanupSelectAllButton, id: "button.speech_cleanup.select_all") {
                coordinator.selectAllCuttable()
            }
            .disabled(!state.isSelectable)
            iconButton("checklist.unchecked", AppUIStrings.speechCleanupClearButton, id: "button.speech_cleanup.clear") {
                coordinator.clearSelection()
            }
            .disabled(!state.isSelectable || state.selectedIDs.isEmpty)
            if state.phase == .applying {
                ProgressView()
                    .frame(width: TaptionControlMetrics.minimumTouchTargetHeight)
            } else {
                iconButton("scissors", AppUIStrings.speechCleanupCutButton, id: "button.speech_cleanup.cut", prominent: true) {
                    Task { await coordinator.applySelected() }
                }
                .disabled(!state.isSelectable || state.selectedCutPlan.isEmpty)
            }
        }
    }

    // MARK: Helpers

    /// `AppUILocalization.text(_:replacements:)` keys include the braces.
    static func appliedText(count: Int, seconds: Double, localization: AppUILocalization) -> String {
        localization.text(AppUIStrings.speechCleanupAppliedTemplate, replacements: [
            "{count}": String(count),
            "{seconds}": secondsText(seconds)
        ])
    }

    static func summaryText(selected: Int, total: Int, seconds: Double, localization: AppUILocalization) -> String {
        localization.text(AppUIStrings.speechCleanupSummaryTemplate, replacements: [
            "{selected}": String(selected),
            "{total}": String(total),
            "{seconds}": secondsText(seconds)
        ])
    }

    private func iconButton(
        _ systemImage: String,
        _ label: String,
        id: String,
        prominent: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: prominent ? 18 : 15, weight: .bold))
                .foregroundStyle(prominent ? settings.palette.accentPrimary : settings.palette.secondaryText)
                .frame(
                    width: TaptionControlMetrics.minimumTouchTargetHeight,
                    height: TaptionControlMetrics.minimumTouchTargetHeight
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(localization.text(label))
        .accessibilityIdentifier(id)
    }

    private func message(_ source: String, id: String) -> some View {
        Text(localization.text(source))
            .foregroundStyle(settings.palette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(id)
    }

    private func unavailableMessage(_ reason: SpeechCleanupUnavailableReason) -> String {
        switch reason {
        case .noMedia: AppUIStrings.speechCleanupNoMediaMessage
        case .speechDetectionMissing: AppUIStrings.speechCleanupNeedsSpeechDetectionMessage
        case .hiddenClipsOrTransitions: AppUIStrings.speechCleanupHiddenClipsMessage
        }
    }

    private func kindTitle(_ kind: SpeechCleanupCandidateKind) -> String {
        switch kind {
        case .fillerCue: AppUIStrings.speechCleanupKindFillerCue
        case .fillerWord: AppUIStrings.speechCleanupKindFillerWord
        case .longSilence: AppUIStrings.speechCleanupKindLongSilence
        case .sparseSpeech: AppUIStrings.speechCleanupKindSparseSpeech
        }
    }

    private func rowDetail(_ candidate: SpeechCleanupCandidate) -> String {
        let start = Self.timecode(state.seconds(candidate.range.start))
        let length = Self.secondsText(state.seconds(candidate.range.length))
        let base = "\(start) · \(length) s"
        guard let text = candidate.matchedText, !text.isEmpty else { return base }
        return "\(base) · \(text)"
    }

    static func secondsText(_ seconds: Double) -> String {
        String(format: "%.1f", seconds)
    }

    static func timecode(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Whole-timeline strip of candidate bars. A horizontal drag (finger or
/// Pencil) reports the frames it covered; the coordinator selects.
struct SpeechCleanupStrip: View {
    let state: SpeechCleanupState
    let selectedColor: Color
    let idleColor: Color
    let onScrub: (SpeechCleanupFrameRange) -> Void

    @ObservedObject private var zigzagSetting = PencilZigzagSettingStore.shared
    @State private var dragSpan: ClosedRange<CGFloat>?

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(idleColor.opacity(0.12))
                ForEach(state.candidates) { candidate in
                    let x = Self.x(candidate.range.start, total: state.totalFrames, width: width)
                    let end = Self.x(candidate.range.end, total: state.totalFrames, width: width)
                    Rectangle()
                        .fill(state.selectedIDs.contains(candidate.id)
                              ? selectedColor
                              : idleColor.opacity(candidate.kind.isCutSuggested ? 0.55 : 0.25))
                        .frame(width: max(2, end - x), height: proxy.size.height * 0.6)
                        .offset(x: x, y: proxy.size.height * 0.2)
                }
                if let span = dragSpan {
                    Rectangle()
                        .fill(selectedColor.opacity(0.18))
                        .frame(width: max(1, span.upperBound - span.lowerBound))
                        .offset(x: span.lowerBound)
                }
                if zigzagSetting.isEnabled, state.totalFrames > 0 {
                    PencilZigzagCaptureOverlay(
                        isEnabled: zigzagSetting.isEnabled,
                        originX: 0,
                        pointsPerFrame: Double(width) / Double(state.totalFrames),
                        totalFrames: state.totalFrames,
                        previewStrokeColor: selectedColor,
                        onZigzagFrames: onScrub
                    )
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        let a = min(max(0, value.startLocation.x), width)
                        let b = min(max(0, value.location.x), width)
                        dragSpan = min(a, b)...max(a, b)
                    }
                    .onEnded { _ in
                        if let span = dragSpan {
                            onScrub(Self.frames(span, total: state.totalFrames, width: width))
                        }
                        dragSpan = nil
                    }
            )
        }
    }

    static func x(_ frame: Int, total: Int, width: CGFloat) -> CGFloat {
        guard total > 0 else { return 0 }
        return CGFloat(frame) / CGFloat(total) * width
    }

    static func frames(_ span: ClosedRange<CGFloat>, total: Int, width: CGFloat) -> SpeechCleanupFrameRange {
        guard width > 0, total > 0 else { return SpeechCleanupFrameRange(start: 0, end: 0) }
        let start = Int((span.lowerBound / width * CGFloat(total)).rounded(.down))
        let end = Int((span.upperBound / width * CGFloat(total)).rounded(.up))
        return SpeechCleanupFrameRange(start: max(0, start), end: min(total, end))
    }
}
