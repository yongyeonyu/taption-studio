import CoreGraphics
import SwiftUI

enum BottomMenuItemID: String, CaseIterable, Equatable {
    case openFiles
    case openVideo
    case openProject
    /// The merged 자동 자막 menu. It absorbed the standalone 영상 분석 entry
    /// (`vad`), whose VAD, cut-analysis and speaker settings became tabs of this
    /// one menu, so exactly one bottom-menu item now opens them.
    case stt
    case voice
    case style
    case settings
    case save
    case fcpxml
    case luma
    case youTubeChapters
    case help
    case exit
}

enum BottomMenuItemPresentation {
    static let selectedTextHex = "#FF0AA8"
    static let normalTextHex = "#F5F7FA"
    /// Owner batch 2026-08-04 #9d: quiet text buttons. Resting items sit one
    /// step down on a secondary ink; the ACTIVE item promotes to the primary
    /// ink and carries a 2pt theme-accent underline instead of a filled
    /// selection capsule, so the accent stays reserved for state.
    static let quietTextHex = "#B7BCC5"
    static let disabledTextOpacity: CGFloat = 0.30
    static let enabledTextOpacity: CGFloat = 0.96
    static let activeUnderlineThickness: CGFloat = 2
    static let activeUnderlineHorizontalInset: CGFloat = 6
    static let loweredTextOffsetRatio: CGFloat = 0
    static let mainMenuVerticalCenterRatio: CGFloat = 0.5
    static let exitChromePolicy = "textOnly"
    static let exitButtonRole: ButtonRole? = nil

    static func loweredTextOffsetY(forControlHeight controlHeight: CGFloat) -> CGFloat {
        max(0, controlHeight) * loweredTextOffsetRatio
    }

    static func mainMenuCenterY(forContainerHeight containerHeight: CGFloat) -> CGFloat {
        max(0, containerHeight) * mainMenuVerticalCenterRatio
    }

    static func selectedColor(whiteModeEnabled: Bool) -> Color {
        if whiteModeEnabled {
            return EditorChromePalette(isWhiteModeEnabled: true).accentPrimary
        }
        return EditorAccentThemeRuntime.currentTheme.menuSelectionAccent
    }

    static func foregroundHex(isEnabled: Bool, isSelected: Bool, isPressed: Bool = false) -> String {
        guard isEnabled else { return normalTextHex }
        return (isSelected || isPressed) ? selectedTextHex : normalTextHex
    }

    static func foregroundOpacity(isEnabled: Bool) -> CGFloat {
        isEnabled ? enabledTextOpacity : disabledTextOpacity
    }

    static func foregroundColor(
        isSelected: Bool,
        isPressed: Bool = false,
        whiteModeEnabled: Bool
    ) -> Color {
        // Owner batch 2026-08-04 #9d: active/pressed items read as PRIMARY
        // ink — the theme accent moved into the 2pt underline the button
        // styles draw, so text color no longer carries the accent.
        // (`selectedTextHex`/`foregroundHex` remain the legacy hex contract
        // exercised by policy tests; the quiet style does not render them.)
        if isSelected || isPressed {
            if whiteModeEnabled {
                return Color(red: 0.110, green: 0.145, blue: 0.214)
            }
            return SpeakerPalette.color(hex: normalTextHex)
        }
        if whiteModeEnabled {
            return Color(red: 0.286, green: 0.322, blue: 0.380)
        }
        return SpeakerPalette.color(hex: quietTextHex)
    }
}

enum BottomMenuProgressPresentation {
    static let barHeight: CGFloat = 4
    static let minimumVisibleFillFraction: CGFloat = 0.22
    static let progressLayerZIndex: Double = 8
    static let progressUsesLayoutNeutralOverlay = true

    static func showsInlineSTTProgress(isPhone: Bool) -> Bool {
        !isPhone
    }

    static func usesSolidSTTActivityTint(
        isRecognizing: Bool,
        showsInlineProgress: Bool
    ) -> Bool {
        isRecognizing && !showsInlineProgress
    }

    static func visibleFillFraction(_ progressFraction: Double) -> CGFloat {
        guard progressFraction.isFinite else { return minimumVisibleFillFraction }
        return min(1, max(minimumVisibleFillFraction, CGFloat(progressFraction)))
    }

    /// Whether the bottom "Video Analysis" (영상 분석) indicator should read as
    /// running. VAD (speech-region) analysis is a SEPARATE mode from video / cut
    /// analysis, so a VAD run must NOT light up the video-analysis indicator —
    /// while VAD is running the video-analysis value is 0 / off
    /// (owner: "vad 분석시 영상 분석 값은 0으로"). Only an actual clip / cut
    /// analysis (a published `clipAnalysisProgress`) counts as video analysis.
    static func videoAnalysisIndicatorActive(
        isVADSpeechRegionLoading: Bool,
        clipAnalysisProgress: Double?
    ) -> Bool {
        // `isVADSpeechRegionLoading` is intentionally ignored for the truthiness:
        // it is a parameter only so callers/tests document that a VAD run maps to
        // the 0/off state and never re-enters this indicator.
        _ = isVADSpeechRegionLoading
        return clipAnalysisProgress != nil
    }
}

nonisolated enum BottomMenuStatusPresentation {
    struct Layout: Equatable {
        let fontSize: CGFloat
        let lineHeight: CGFloat
        let lineSpacing: CGFloat

        /// Height of a rendered group of `lineCount` rows.
        func stackHeight(forLineCount lineCount: Int) -> CGFloat {
            guard lineCount > 0 else { return 0 }
            return lineHeight * CGFloat(lineCount)
                + lineSpacing * CGFloat(lineCount - 1)
        }

        /// Height of a full three-slot group.
        var stackHeight: CGFloat {
            stackHeight(
                forLineCount: BottomMenuStatusPresentation.maximumVisibleEntryCount
            )
        }
    }

    static let maximumVisibleEntryCount = 3
    static let portraitMaximumVisibleEntryCount = 1

    static func maximumVisibleEntryCount(isPortraitMode: Bool) -> Int {
        isPortraitMode ? portraitMaximumVisibleEntryCount : maximumVisibleEntryCount
    }

    static func messageLineLimit(isPortraitMode: Bool) -> Int? {
        isPortraitMode ? nil : 1
    }
    /// Owner directive: the bottom status log showed too little. The visible
    /// line count is pinned by the iPad footer band
    /// (`EditorBottomMenuLayoutMetrics.minimumPadHeight` = 44pt, and three
    /// 11.5pt rows already fill 34.5pt of it), so density is bought with dwell
    /// time and per-entry detail instead: an entry now stays legible long
    /// enough to read while the next ones arrive.
    static let visibleDuration: TimeInterval = 8
    static let rapidDuplicateInterval: TimeInterval = 0.75
    static let fontSize: CGFloat = 11
    /// Owner 668 screenshot fix ("바로 위 경계선과 하단 화면 라인 사이 중앙에
    /// 텍스트 3줄"): the phone footer band is only 42pt
    /// (`EditorBottomMenuLayoutMetrics.minimumPhoneHeight`), so the old
    /// 14pt/2pt rows (46pt for three lines) could never sit inside it with a
    /// margin. Rows are compacted until the full three-line group fits the
    /// band with visible top AND bottom margins after centering.
    static let lineHeight: CGFloat = 12
    static let lineSpacing: CGFloat = 1
    static let standardLayout = Layout(
        fontSize: fontSize,
        lineHeight: lineHeight,
        lineSpacing: lineSpacing
    )
    /// Compact metrics for the 44pt iPad footer band between the touchpad
    /// boundary and the device bottom: three 11.5pt rows (34.5pt) leave
    /// visible margins on both sides once the group is centered.
    static let padFooterLayout = Layout(
        fontSize: fontSize - 1,
        lineHeight: 11.5,
        lineSpacing: 0
    )

    /// Owner 668 screenshot fix: the visible group of log lines (1, 2 or 3)
    /// sits at the vertical CENTER of the footer band — the space between the
    /// boundary line above and the device bottom line — so the top and bottom
    /// margins are equal by construction for every line count. The view
    /// positions the group's center at this Y; anchoring the group to the
    /// band bottom again (the reported defect) fails the centering tests.
    static func statusLogGroupCenterY(inFooterBandHeight bandHeight: CGFloat) -> CGFloat {
        max(0, bandHeight) / 2
    }

    // MARK: - Touch-widget strip placement

    /// Owner (build 36): "화면 하단에 나오는 로그를 터치위젯 하단에 나오게 옮기자.
    /// 메뉴에 가려서 다 안보이는 경우가 있네."
    ///
    /// The log used to render at the center of the footer band — the same row as
    /// the bottom menu labels, and directly under every popup that rises from
    /// that bar. It now renders in the strip immediately ABOVE the band, which is
    /// the touch widget's own bottom edge: every editor layout places
    /// `.bottomMenu` exactly at the touch-widget column's `maxY`
    /// (`EditorPadLandscapeLayout.specs` and its portrait siblings), so the band's
    /// top edge *is* that boundary and no second frame has to be plumbed into the
    /// bar. These values are expressed in the footer band's own coordinate space,
    /// so the vertical anchor is negative.
    static let touchWidgetStripBottomGap: CGFloat = 2
    static let touchWidgetStripVerticalPadding: CGFloat = 4
    /// Leading-aligned, past the trackpad's bottom-leading `?` badge (30pt
    /// target + 5pt inset). Leading rather than centered so the popups that rise
    /// from the middle of the bottom bar do not land on top of it.
    static let touchWidgetStripLeadingInset: CGFloat = 40
    static let touchWidgetStripTrailingInset: CGFloat = 40
    static let touchWidgetStripMinimumWidth: CGFloat = 150
    static let touchWidgetStripMaximumWidth: CGFloat = 420

    static func touchWidgetStripHeight(layout: Layout) -> CGFloat {
        layout.stackHeight + touchWidgetStripVerticalPadding
    }

    /// Center Y of the strip, negative by construction so it sits fully above
    /// the footer band instead of on the menu row.
    ///
    /// `transportTopY`/`transportBottomY` are the playback transport's edges in
    /// the same band coordinate space. The transport overhangs this strip only
    /// while it sits in the BOTTOM lane; in the top lane it is up at the touch
    /// widget's head and while locked to the keyboard edge it is pushed down, so
    /// the strip yields exactly when the two rects would actually collide.
    static func touchWidgetStripCenterY(
        layout: Layout,
        transportTopY: CGFloat,
        transportBottomY: CGFloat
    ) -> CGFloat {
        let height = touchWidgetStripHeight(layout: layout)
        let restingCenterY = -(touchWidgetStripBottomGap + height / 2)
        let restingMinY = restingCenterY - height / 2
        let restingMaxY = restingCenterY + height / 2
        guard transportTopY < restingMaxY, transportBottomY > restingMinY else {
            return restingCenterY
        }
        return transportTopY - touchWidgetStripBottomGap - height / 2
    }

    static func touchWidgetStripWidth(bandWidth: CGFloat) -> CGFloat {
        let available = max(0, bandWidth)
            - touchWidgetStripLeadingInset
            - touchWidgetStripTrailingInset
        return max(
            touchWidgetStripMinimumWidth,
            min(touchWidgetStripMaximumWidth, available)
        )
    }

    static func touchWidgetStripCenterX(bandWidth: CGFloat) -> CGFloat {
        touchWidgetStripLeadingInset + touchWidgetStripWidth(bandWidth: bandWidth) / 2
    }

    private static let suppressedIdleMessages = [
        "Sample iPad UI inside the red frame.",
        "iPad preview sample."
    ]

    /// `HH:mm:ss` for an entry's insertion instant, in the device's own time
    /// zone. Purely numeric, so it carries no localizable copy.
    static func timestampLabel(forInsertedAt insertedAt: TimeInterval) -> String {
        let secondsInDay = 86_400
        let localSeconds = Int(insertedAt.rounded(.down))
            + TimeZone.current.secondsFromGMT(
                for: Date(timeIntervalSinceReferenceDate: insertedAt)
            )
        let normalized = ((localSeconds % secondsInDay) + secondsInDay) % secondsInDay
        let hour = normalized / 3_600
        let minute = (normalized % 3_600) / 60
        let second = normalized % 60
        return String(format: "%02d:%02d:%02d", hour, minute, second)
    }

    static func shouldEnqueue(_ statusMessage: String) -> Bool {
        let trimmed = statusMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty
            && !suppressedIdleMessages.contains(trimmed)
    }

    // MARK: - Severity and coalescing

    /// Four new reporting categories (waveform extraction, export/diarization
    /// percentages, autosave outcome, failure detail) now feed a log that is
    /// still only three rows tall. Rather than let them silently push each
    /// other off, entries are classified: progress lines *replace themselves*
    /// instead of stacking, and failures are protected from eviction.
    enum Severity: String, Equatable {
        /// Repeating progress for one long-running operation.
        case progress
        /// Routine completion / state change.
        case info
        /// Something went wrong and the user may need to act.
        case failure
    }

    /// Failures dwell twice as long as routine lines — they are the ones a user
    /// is most likely to have missed.
    static let failureVisibleDuration: TimeInterval = 16

    static func visibleDuration(for severity: Severity) -> TimeInterval {
        severity == .failure ? failureVisibleDuration : visibleDuration
    }

    private static let failureMarkers = [
        "failed", "failure", "error", "unavailable", "denied",
        "cannot", "can't", "couldn't", "not supported", "unsupported",
        "no audio", "missing"
    ]

    /// Classification is a *presentation* policy applied to the English source
    /// string before localization, deliberately not a parameter at the ~280
    /// `statusMessage` assignment sites: it works for every existing caller
    /// without touching any of them, and stays unit-testable in isolation.
    static func severity(for statusMessage: String) -> Severity {
        let lowered = statusMessage.lowercased()
        if failureMarkers.contains(where: { lowered.contains($0) }) {
            return .failure
        }
        // Matches both a filled "42%" and the "{percent}%" template.
        if statusMessage.contains("%") {
            return .progress
        }
        return .info
    }

    /// Identity of the operation a progress line belongs to: the message with
    /// its numbers stripped, so "Loading waveform... 20%" and
    /// "Loading waveform... 45%" collapse onto one row. Nil for anything that
    /// is not progress, which then stacks normally.
    static func coalescingKey(
        for statusMessage: String,
        replacements: [String: String] = [:]
    ) -> String? {
        guard severity(for: statusMessage) == .progress else { return nil }
        // A templated message is already its own identity — every tick of one
        // operation posts the identical template and differs only in the
        // substitutions.
        guard replacements.isEmpty else { return statusMessage }
        // A pre-filled message (the ~280 legacy `statusMessage` callers) needs
        // its numbers erased before two ticks look alike. Collapse each whole
        // digit run to one placeholder so "4 draft rows" and "91 draft rows"
        // still identify the same operation.
        var key = ""
        var previousWasNumber = false
        for character in statusMessage {
            if character.isNumber {
                if !previousWasNumber {
                    key.append("#")
                }
                previousWasNumber = true
            } else {
                key.append(character)
                previousWasNumber = false
            }
        }
        return key
    }
}

nonisolated struct BottomMenuStatusLogState: Equatable {
    struct Entry: Identifiable, Equatable {
        let id: UInt64
        let message: String
        let insertedAt: TimeInterval
        var severity: BottomMenuStatusPresentation.Severity = .info
        /// Non-nil for progress lines; a later update with the same key
        /// rewrites this row in place instead of consuming another of the
        /// three slots.
        var coalescingKey: String?
        /// Placeholder substitutions applied after `message` is localized.
        var replacements: [String: String] = [:]

        /// Wall-clock stamp shown ahead of the message. Derived from
        /// `insertedAt` rather than read from the clock at render time so the
        /// rendered value is stable across redraws and reproducible in tests.
        var timestampLabel: String {
            BottomMenuStatusPresentation.timestampLabel(forInsertedAt: insertedAt)
        }

        /// Stable per-entry accessibility identifier suffix.
        var accessibilityIdentifier: String {
            "label.status_log.entry.\(id)"
        }
    }

    private(set) var entries: [Entry] = []
    private var nextID: UInt64 = 0

    /// Storage stays newest-first for duplicate and expiry checks; rendering
    /// is chronological so a new entry owns the center line and pushes all
    /// existing lines upward.
    var displayEntries: [Entry] {
        Array(entries.reversed())
    }

    func displayEntries(isPortraitMode: Bool) -> [Entry] {
        Array(
            displayEntries.suffix(
                BottomMenuStatusPresentation.maximumVisibleEntryCount(
                    isPortraitMode: isPortraitMode
                )
            )
        )
    }

    @discardableResult
    mutating func enqueue(
        _ message: String,
        now: TimeInterval,
        replacements: [String: String] = [:]
    ) -> UInt64? {
        prune(now: now)
        guard BottomMenuStatusPresentation.shouldEnqueue(message) else { return nil }
        if let newest = entries.first,
           newest.message == message,
           now - newest.insertedAt < BottomMenuStatusPresentation.rapidDuplicateInterval {
            return nil
        }
        let severity = BottomMenuStatusPresentation.severity(for: message)
        let coalescingKey = BottomMenuStatusPresentation.coalescingKey(
            for: message,
            replacements: replacements
        )
        // Progress for an operation already on screen rewrites its own row.
        // Without this, a 25-second waveform extraction reporting every 10%
        // would evict every other message from a three-row log.
        if let coalescingKey,
           let index = entries.firstIndex(where: { $0.coalescingKey == coalescingKey }) {
            let existing = entries[index]
            entries[index] = Entry(
                id: existing.id,
                message: message,
                insertedAt: now,
                severity: severity,
                coalescingKey: coalescingKey,
                replacements: replacements
            )
            return existing.id
        }
        nextID &+= 1
        let entry = Entry(
            id: nextID,
            message: message,
            insertedAt: now,
            severity: severity,
            coalescingKey: coalescingKey,
            replacements: replacements
        )
        entries.insert(entry, at: 0)
        evictOverflow()
        return entry.id
    }

    /// Drops the oldest NON-failure row first. A failure is the one line a user
    /// must not miss, so routine progress can never push it off screen; only
    /// another failure can.
    private mutating func evictOverflow() {
        while entries.count > BottomMenuStatusPresentation.maximumVisibleEntryCount {
            if let index = entries.lastIndex(where: { $0.severity != .failure }) {
                entries.remove(at: index)
            } else {
                entries.removeLast()
            }
        }
    }

    mutating func remove(id: UInt64) {
        entries.removeAll { $0.id == id }
    }

    mutating func prune(now: TimeInterval) {
        entries.removeAll {
            now - $0.insertedAt
                >= BottomMenuStatusPresentation.visibleDuration(for: $0.severity)
        }
    }
}

extension Notification.Name {
    static let taptionEditorStatusEvent = Notification.Name("TaptionEditorStatusEvent")
}

enum EditorStatusEventCenter {
    static let messageKey = "message"
    /// Placeholder substitutions applied *after* localization.
    ///
    /// `statusMessage` is a plain `String`, so a caller that fills a
    /// `{percent}` / `{reason}` template before assigning it produces a string
    /// the catalog can no longer match — those messages render untranslated
    /// today. Progress reporting would multiply that problem, so the new
    /// high-frequency messages travel this channel instead: the *template*
    /// crosses the boundary and the log localizes it, then substitutes. This
    /// also keeps a 25-second extraction from republishing `@Published
    /// statusMessage` on every tick.
    static let replacementsKey = "replacements"

    @MainActor
    static func post(_ message: String, replacements: [String: String] = [:]) {
        NotificationCenter.default.post(
            name: .taptionEditorStatusEvent,
            object: nil,
            userInfo: [messageKey: message, replacementsKey: replacements]
        )
    }
}

enum BottomMenuSavePresentation {
    static let dirtyTextHex = "#FF3B30"

    static func dirtyColor() -> Color {
        SpeakerPalette.color(hex: dirtyTextHex)
    }
}

enum WhisperRecognitionMenuPresentation {
    static func isSystemManagedModel(_ modelID: WhisperRecognitionModelID) -> Bool {
        modelID == .appleSpeechTranscriber
    }

    static func isModelSelectable(
        _ modelID: WhisperRecognitionModelID,
        appleSpeechStatus: AppleSpeechTranscriberModelAvailabilityStatus =
            AppleSpeechTranscriberModelAvailability.currentStatus
    ) -> Bool {
        guard isSystemManagedModel(modelID) else { return true }
        return appleSpeechStatus.isEnabled
    }

    static func isModelReady(
        _ modelID: WhisperRecognitionModelID,
        state: WhisperRecognitionMenuState,
        appleSpeechStatus: AppleSpeechTranscriberModelAvailabilityStatus =
            AppleSpeechTranscriberModelAvailability.currentStatus
    ) -> Bool {
        if isSystemManagedModel(modelID) {
            return appleSpeechStatus.isEnabled
        }
        return state.installedModelIDs.contains(modelID)
    }

    /// Owner 2026-08-04 item 1: a model that is not downloaded exposes only its
    /// Download action — its selection checkbox is disabled and dimmed, so an
    /// undownloaded model can never be put into the STT1/STT2 lanes from the
    /// panel. A model that already holds a lane stays tappable, otherwise a
    /// restored or deleted-while-selected pick would be impossible to release.
    static func isModelSelectionEnabled(
        _ modelID: WhisperRecognitionModelID,
        state: WhisperRecognitionMenuState,
        appleSpeechStatus: AppleSpeechTranscriberModelAvailabilityStatus =
            AppleSpeechTranscriberModelAvailability.currentStatus
    ) -> Bool {
        guard isModelSelectable(modelID, appleSpeechStatus: appleSpeechStatus) else {
            return false
        }
        if state.slot(for: modelID) != nil { return true }
        return isModelReady(modelID, state: state, appleSpeechStatus: appleSpeechStatus)
    }

    /// Owner 2026-08-04 item 2: the download/cancel/delete labels in a model row
    /// sit one point under the shared metadata token. Declared here, and used
    /// only by that row, so no unrelated metadata label shrinks with it.
    static let modelRowActionLabelFontSize: CGFloat =
        TaptionTypographyMetrics.metadataFontSize - 1

    static func canDownloadModel(_ modelID: WhisperRecognitionModelID) -> Bool {
        WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: modelID)
    }

    static func canDeleteModel(_ modelID: WhisperRecognitionModelID) -> Bool {
        !isSystemManagedModel(modelID)
            && WhisperRecognitionModelCatalog.descriptor(for: modelID) != nil
    }

    /// Owner 2026-07-30: deselecting every model is legal, so Auto Caption must
    /// fail closed rather than quietly falling back to the launch default.
    static func canStartRecognition(
        _ state: WhisperRecognitionMenuState,
        appleSpeechStatus: AppleSpeechTranscriberModelAvailabilityStatus =
            AppleSpeechTranscriberModelAvailability.currentStatus
    ) -> Bool {
        guard let stt1ModelID = state.stt1ModelID else { return false }
        return (isModelReady(
            stt1ModelID,
            state: state,
            appleSpeechStatus: appleSpeechStatus
        ) || canDownloadModel(stt1ModelID))
            && !state.phase.isBusy
    }

    /// The STT2 lane is assignable to every model, but not every engine can
    /// drive it yet. `nil` means the current pair runs as selected.
    static func stt2LaneNoticeText(state: WhisperRecognitionMenuState) -> String? {
        switch state.stt2LaneUnavailability {
        case .none:
            return nil
        case .systemManagedEngineHasNoPostPass:
            return AppUIStrings.autoCaptionSTT2SystemEngineUnsupportedNotice
        case .systemManagedSTT1RunsWithoutPostPass:
            return AppUIStrings.autoCaptionSTT2SkippedBehindSystemSTT1Notice
        }
    }

    static func selectedModelStatusText(
        state: WhisperRecognitionMenuState,
        descriptor: WhisperRecognitionModelDescriptor?
    ) -> String {
        guard state.hasSelectedModel else {
            return AppUIStrings.autoCaptionNoModelSelectedStatus
        }
        let name = descriptor?.displayName ?? state.selectedModelID.rawValue
        if isSystemManagedModel(state.selectedModelID) {
            switch AppleSpeechTranscriberModelAvailability.currentStatus {
            case .available:
                return "\(name) · available"
            case .requiresIOS26:
                return "\(name) · requires iOS 26"
            case .frameworkUnavailable:
                return "\(name) · unavailable"
            }
        }
        if isModelReady(state.selectedModelID, state: state) {
            return "\(name) · downloaded"
        }
        if state.phase == .downloading {
            return "\(name) · downloading"
        }
        if !canDownloadModel(state.selectedModelID) {
            return "\(name) · unavailable"
        }
        return "\(name) · not downloaded"
    }

    static func modelTitle(
        for descriptor: WhisperRecognitionModelDescriptor,
        state: WhisperRecognitionMenuState
    ) -> String {
        if isSystemManagedModel(descriptor.id) {
            switch AppleSpeechTranscriberModelAvailability.currentStatus {
            case .available:
                return "\(descriptor.displayName) · available"
            case .requiresIOS26:
                return "\(descriptor.displayName) · requires iOS 26"
            case .frameworkUnavailable:
                return "\(descriptor.displayName) · unavailable"
            }
        }
        if state.modelInstallInfosByID[descriptor.id]?.isUpdateAvailable == true {
            return "\(descriptor.displayName) · update"
        }
        if state.installedModelIDs.contains(descriptor.id) {
            return "\(descriptor.displayName) · downloaded"
        }
        guard canDownloadModel(descriptor.id) else {
            return "\(descriptor.displayName) · unavailable"
        }
        return descriptor.displayName
    }

    static func rowTrailingText(
        for descriptor: WhisperRecognitionModelDescriptor,
        state: WhisperRecognitionMenuState
    ) -> String? {
        if isSystemManagedModel(descriptor.id) {
            switch AppleSpeechTranscriberModelAvailability.currentStatus {
            case .available:
                return "Available"
            case .requiresIOS26:
                return "Requires iOS 26"
            case .frameworkUnavailable:
                return "Unavailable"
            }
        }
        if state.modelInstallInfosByID[descriptor.id]?.isUpdateAvailable == true {
            return "Update"
        }
        if state.installedModelIDs.contains(descriptor.id) {
            return "Downloaded"
        }
        if !canDownloadModel(descriptor.id) {
            return "Unavailable"
        }
        return nil
    }
}

nonisolated enum STTRecognitionPopupTapAction: Equatable {
    case startRecognition
    case setSTT2(Bool)
    case promptSTT1Download
    case promptSTT2Download
    /// Every model was deselected, so there is no lane to start.
    case promptModelSelection
}

enum STTRecognitionPopupModelRowAction: String, Equatable, Sendable {
    case download
    case update
    case cancel
    case delete
}

enum STTRecognitionPopupInteractionPolicy {
    static func startTap(
        state: WhisperRecognitionMenuState,
        appleSpeechStatus: AppleSpeechTranscriberModelAvailabilityStatus =
            AppleSpeechTranscriberModelAvailability.currentStatus
    ) -> STTRecognitionPopupTapAction {
        // Nothing selected: never fall back to the launch default model.
        guard let stt1ModelID = state.stt1ModelID else { return .promptModelSelection }
        return WhisperRecognitionMenuPresentation.isModelReady(
            stt1ModelID,
            state: state,
            appleSpeechStatus: appleSpeechStatus
        ) ? .startRecognition : .promptSTT1Download
    }

    static func stt2Tap(enabled: Bool, state: WhisperRecognitionMenuState) -> STTRecognitionPopupTapAction {
        enabled && !state.isSTT2TurboInstalled ? .promptSTT2Download : .setSTT2(enabled)
    }

    static func modelRowActions(
        isInstalled: Bool,
        isDownloading: Bool,
        hasUpdate: Bool
    ) -> [STTRecognitionPopupModelRowAction] {
        if isDownloading { return [.cancel] }
        if hasUpdate { return [.update, .delete] }
        if isInstalled { return [.delete] }
        return [.download]
    }
}
