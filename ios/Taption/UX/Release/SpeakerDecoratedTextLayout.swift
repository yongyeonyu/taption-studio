import Foundation

struct SpeakerDecoratedTextLine: Equatable, Sendable {
    let index: Int
    let text: String
    let speakerID: String?
    let speakerSlot: SpeakerSlot?
    let prefixText: String?
    let avatarToken: String?
    let avatarCropMode: SpeakerAvatarCropMode?
    let avatarShowsBorder: Bool?
    let avatarBackgroundColorHex: String?
    let avatarBorderStyle: SpeakerAvatarBorderStyle?
    let avatarBorderColorHex: String?
    let textColorHex: String

    nonisolated init(
        index: Int,
        text: String,
        speakerID: String?,
        speakerSlot: SpeakerSlot?,
        prefixText: String?,
        avatarToken: String?,
        avatarCropMode: SpeakerAvatarCropMode?,
        avatarShowsBorder: Bool?,
        avatarBackgroundColorHex: String? = nil,
        avatarBorderStyle: SpeakerAvatarBorderStyle? = nil,
        avatarBorderColorHex: String? = nil,
        textColorHex: String = "#FFFFFF"
    ) {
        self.index = index
        self.text = text
        self.speakerID = speakerID
        self.speakerSlot = speakerSlot
        self.prefixText = prefixText
        self.avatarToken = avatarToken
        self.avatarCropMode = avatarCropMode
        self.avatarShowsBorder = avatarShowsBorder
        self.avatarBackgroundColorHex = avatarBackgroundColorHex
        self.avatarBorderStyle = avatarBorderStyle
        self.avatarBorderColorHex = avatarBorderColorHex
        self.textColorHex = textColorHex
    }
}

enum SubtitleLongestLineAlignmentPolicy {
    nonisolated static func usesLongestLineFrame(
        lineCount: Int,
        iconAlignmentMode: SubtitleIconAlignmentMode
    ) -> Bool {
        lineCount > 1 || iconAlignmentMode == .longestLine
    }

    /// Whether one decorated line pins its content to the shared frame's leading
    /// edge instead of following the caption alignment.
    ///
    /// Owner ("아이콘 정렬 메뉴를 눌러도 미리보기에서 차이가 안보임"): the
    /// on-canvas overlay only ever varied the shared *frame width*, and a
    /// multi-line cue already took that frame regardless of the mode, so the
    /// control could not change anything visible. The burned-in export has
    /// always had the real semantic — `rowX = contentX` for icon rows — so the
    /// overlay mirrors it here: icon rows line up in one column while every
    /// other row keeps the caption alignment.
    nonisolated static func pinsLineToLeadingEdge(
        iconAlignmentMode: SubtitleIconAlignmentMode,
        lineHasIcon: Bool
    ) -> Bool {
        iconAlignmentMode == .longestLine && lineHasIcon
    }
}

enum SpeakerDecoratedTextLayout {
    nonisolated static func lines(
        for segment: SubtitleSegment,
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool,
        maxLines: Int = SubtitleMultilineTextPolicy.maxExplicitLineCount,
        projectFrame: Int? = nil,
        fps: Double? = nil
    ) -> [SpeakerDecoratedTextLine] {
        let safeFPS = FrameTimeQuantizer.normalizeFPS(fps ?? 30)
        let frame = projectFrame ?? FrameClockSync.segmentFrameRange(
            for: segment,
            fps: safeFPS
        ).lowerBound
        let lineCount = SubtitleLineDisplayPolicy.displayLines(
            for: segment.text,
            maxLines: maxLines
        ).count
        let avatarTokens = (0..<lineCount).map { lineIndex in
            SpeakerAvatarFrameResolver.presentation(
                segment: segment,
                lineIndex: lineIndex,
                settings: settings,
                projectFrame: frame,
                fps: safeFPS
            )?.token
        }
        return lines(
            text: segment.text,
            speakerLineAssignments: segment.speakerLineAssignments,
            fallbackSpeaker: segment.speaker,
            settings: settings,
            isPremiumActive: isPremiumActive,
            maxLines: maxLines,
            avatarTokensByLine: avatarTokens
        )
    }

    nonisolated static func lines(
        text: String,
        speakerLineAssignments: [String?]?,
        fallbackSpeaker: String?,
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool,
        maxLines: Int = SubtitleMultilineTextPolicy.maxExplicitLineCount,
        avatarTokensByLine: [String?]? = nil
    ) -> [SpeakerDecoratedTextLine] {
        let displayLines = SubtitleLineDisplayPolicy.displayLines(for: text, maxLines: maxLines)
        let assignments = SpeakerPresentation.lineAssignments(
            storedAssignments: speakerLineAssignments,
            fallbackSpeaker: fallbackSpeaker,
            lineCount: displayLines.count
        )

        // Avatars and prefixes would shift one row of a text art.
        let isArt = FeaturePhoneArtPolicy.isArt(text)
        var previousSpeakerID: String?
        return displayLines.enumerated().map { index, line in
            let speakerID = assignments[safe: index] ?? nil
            let slot = SpeakerPresentation.slotIfKnown(for: speakerID)
            let shouldShowDecoration = !isArt
                && settings.normalized.isSpeakerEnabled
                && speakerID != nil
                && speakerID != previousSpeakerID
            previousSpeakerID = speakerID
            let resolvedAvatar: String? = {
                if let avatarTokensByLine, avatarTokensByLine.indices.contains(index) {
                    return avatarTokensByLine[index]
                }
                return avatar(
                    for: speakerID,
                    settings: settings,
                    isPremiumActive: isPremiumActive
                )
            }()
            return SpeakerDecoratedTextLine(
                index: index,
                text: line,
                speakerID: speakerID,
                speakerSlot: slot,
                prefixText: shouldShowDecoration ? prefix(for: speakerID, settings: settings, isPremiumActive: isPremiumActive) : nil,
                avatarToken: shouldShowDecoration ? resolvedAvatar : nil,
                avatarCropMode: shouldShowDecoration ? avatarCropMode(for: speakerID, settings: settings, isPremiumActive: isPremiumActive) : nil,
                avatarShowsBorder: shouldShowDecoration ? avatarShowsBorder(for: speakerID, settings: settings, isPremiumActive: isPremiumActive) : nil,
                avatarBackgroundColorHex: shouldShowDecoration ? avatarBackgroundColorHex(for: speakerID, settings: settings, isPremiumActive: isPremiumActive) : nil,
                avatarBorderStyle: shouldShowDecoration ? avatarBorderStyle(for: speakerID, settings: settings, isPremiumActive: isPremiumActive) : nil,
                avatarBorderColorHex: shouldShowDecoration ? avatarBorderColorHex(for: speakerID, settings: settings, isPremiumActive: isPremiumActive) : nil,
                textColorHex: textColorHex(for: speakerID, settings: settings)
            )
        }
    }

    private nonisolated static func prefix(
        for speakerID: String?,
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool
    ) -> String? {
        guard isPremiumActive,
              let index = SubtitleStyleSettings.slotIndex(forSpeakerID: speakerID) else { return nil }
        let prefix = settings.normalized.speakerPrefix(for: index)
        return prefix.isEmpty ? nil : prefix
    }

    private nonisolated static func avatar(
        for speakerID: String?,
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool
    ) -> String? {
        guard isPremiumActive,
              let index = SubtitleStyleSettings.slotIndex(forSpeakerID: speakerID) else { return nil }
        let avatar = settings.normalized.speakerImage(for: index)
        return avatar.isEmpty ? nil : avatar
    }

    private nonisolated static func avatarCropMode(
        for speakerID: String?,
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool
    ) -> SpeakerAvatarCropMode? {
        guard isPremiumActive,
              let index = SubtitleStyleSettings.slotIndex(forSpeakerID: speakerID) else { return nil }
        return settings.normalized.speakerAvatarCropMode(for: index)
    }

    private nonisolated static func avatarShowsBorder(
        for speakerID: String?,
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool
    ) -> Bool? {
        guard isPremiumActive,
              let index = SubtitleStyleSettings.slotIndex(forSpeakerID: speakerID) else { return nil }
        return settings.normalized.speakerAvatarShowsBorder(for: index)
    }

    private nonisolated static func avatarBackgroundColorHex(
        for speakerID: String?,
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool
    ) -> String? {
        guard isPremiumActive,
              let index = SubtitleStyleSettings.slotIndex(forSpeakerID: speakerID) else { return nil }
        let value = settings.normalized.speakerAvatarBackgroundColorHex(for: index)
        return value.isEmpty ? nil : value
    }

    private nonisolated static func avatarBorderStyle(
        for speakerID: String?,
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool
    ) -> SpeakerAvatarBorderStyle? {
        guard isPremiumActive,
              let index = SubtitleStyleSettings.slotIndex(forSpeakerID: speakerID) else { return nil }
        return settings.normalized.speakerAvatarBorderStyle(for: index)
    }

    private nonisolated static func avatarBorderColorHex(
        for speakerID: String?,
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool
    ) -> String? {
        guard isPremiumActive,
              let index = SubtitleStyleSettings.slotIndex(forSpeakerID: speakerID) else { return nil }
        return settings.normalized.speakerAvatarBorderColorHex(for: index)
    }

    private nonisolated static func textColorHex(
        for speakerID: String?,
        settings: SubtitleStyleSettings
    ) -> String {
        let normalized = settings.normalized
        guard normalized.isSpeakerEnabled,
              normalized.usesSpeakerColorTags,
              let index = SubtitleStyleSettings.slotIndex(forSpeakerID: speakerID) else {
            return normalized.textColorHex
        }
        return normalized.speakerColorHex(for: index)
    }
}

private extension Array {
    nonisolated subscript(safe index: Int) -> Element? {
        guard indices.contains(index) else { return nil }
        return self[index]
    }
}
