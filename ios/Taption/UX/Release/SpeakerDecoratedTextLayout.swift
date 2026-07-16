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

    nonisolated init(
        index: Int,
        text: String,
        speakerID: String?,
        speakerSlot: SpeakerSlot?,
        prefixText: String?,
        avatarToken: String?,
        avatarCropMode: SpeakerAvatarCropMode?,
        avatarShowsBorder: Bool?
    ) {
        self.index = index
        self.text = text
        self.speakerID = speakerID
        self.speakerSlot = speakerSlot
        self.prefixText = prefixText
        self.avatarToken = avatarToken
        self.avatarCropMode = avatarCropMode
        self.avatarShowsBorder = avatarShowsBorder
    }
}

enum SubtitleLongestLineAlignmentPolicy {
    nonisolated static func usesLongestLineFrame(
        lineCount: Int,
        iconAlignmentMode: SubtitleIconAlignmentMode
    ) -> Bool {
        lineCount > 1 || iconAlignmentMode == .longestLine
    }
}

enum SpeakerDecoratedTextLayout {
    nonisolated static func lines(
        for segment: SubtitleSegment,
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool,
        maxLines: Int = SubtitleMultilineTextPolicy.maxExplicitLineCount
    ) -> [SpeakerDecoratedTextLine] {
        lines(
            text: segment.text,
            speakerLineAssignments: segment.speakerLineAssignments,
            fallbackSpeaker: segment.speaker,
            settings: settings,
            isPremiumActive: isPremiumActive,
            maxLines: maxLines
        )
    }

    nonisolated static func lines(
        text: String,
        speakerLineAssignments: [String?]?,
        fallbackSpeaker: String?,
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool,
        maxLines: Int = SubtitleMultilineTextPolicy.maxExplicitLineCount
    ) -> [SpeakerDecoratedTextLine] {
        let displayLines = SubtitleLineDisplayPolicy.displayLines(for: text, maxLines: maxLines)
        let assignments = SpeakerPresentation.lineAssignments(
            storedAssignments: speakerLineAssignments,
            fallbackSpeaker: fallbackSpeaker,
            lineCount: displayLines.count
        )
        let distinctionStyle = settings.normalized.speakerDistinctionStyle
        // Dash formatting (J3) is a display-only decorator on multi-speaker cues;
        // it replaces the emoji/avatar decoration when selected (J4).
        let dashPrefixes = distinctionStyle == .dash && isPremiumActive
            ? SubtitleSpeakerDashPolicy.dashPrefixes(forLineSpeakerIDs: assignments)
            : Array(repeating: String?.none, count: assignments.count)

        var previousSpeakerID: String?
        return displayLines.enumerated().map { index, line in
            let speakerID = assignments[safe: index] ?? nil
            let slot = SpeakerPresentation.slotIfKnown(for: speakerID)
            let shouldShowDecoration = speakerID != nil && speakerID != previousSpeakerID
            previousSpeakerID = speakerID
            switch distinctionStyle {
            case .dash:
                return SpeakerDecoratedTextLine(
                    index: index,
                    text: line,
                    speakerID: speakerID,
                    speakerSlot: slot,
                    prefixText: dashPrefixes[safe: index] ?? nil,
                    avatarToken: nil,
                    avatarCropMode: nil,
                    avatarShowsBorder: nil
                )
            case .decoration:
                return SpeakerDecoratedTextLine(
                    index: index,
                    text: line,
                    speakerID: speakerID,
                    speakerSlot: slot,
                    prefixText: shouldShowDecoration ? prefix(for: speakerID, settings: settings, isPremiumActive: isPremiumActive) : nil,
                    avatarToken: shouldShowDecoration ? avatar(for: speakerID, settings: settings, isPremiumActive: isPremiumActive) : nil,
                    avatarCropMode: shouldShowDecoration ? avatarCropMode(for: speakerID, settings: settings, isPremiumActive: isPremiumActive) : nil,
                    avatarShowsBorder: shouldShowDecoration ? avatarShowsBorder(for: speakerID, settings: settings, isPremiumActive: isPremiumActive) : nil
                )
            }
        }
    }

    private nonisolated static func prefix(
        for speakerID: String?,
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool
    ) -> String? {
        guard isPremiumActive else { return nil }
        let prefix: String
        switch SpeakerPresentation.normalizedID(speakerID) {
        case "00":
            prefix = settings.normalized.speakerPrefix(for: 0)
        case "01":
            prefix = settings.normalized.speakerPrefix(for: 1)
        case "02":
            prefix = settings.normalized.speakerPrefix(for: 2)
        default:
            prefix = ""
        }
        return prefix.isEmpty ? nil : prefix
    }

    private nonisolated static func avatar(
        for speakerID: String?,
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool
    ) -> String? {
        guard isPremiumActive else { return nil }
        let avatar: String
        switch SpeakerPresentation.normalizedID(speakerID) {
        case "00":
            avatar = settings.normalized.speakerImage(for: 0)
        case "01":
            avatar = settings.normalized.speakerImage(for: 1)
        case "02":
            avatar = settings.normalized.speakerImage(for: 2)
        default:
            avatar = ""
        }
        return avatar.isEmpty ? nil : avatar
    }

    private nonisolated static func avatarCropMode(
        for speakerID: String?,
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool
    ) -> SpeakerAvatarCropMode? {
        guard isPremiumActive else { return nil }
        switch SpeakerPresentation.normalizedID(speakerID) {
        case "00":
            return settings.normalized.speakerAvatarCropMode(for: 0)
        case "01":
            return settings.normalized.speakerAvatarCropMode(for: 1)
        case "02":
            return settings.normalized.speakerAvatarCropMode(for: 2)
        default:
            return nil
        }
    }

    private nonisolated static func avatarShowsBorder(
        for speakerID: String?,
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool
    ) -> Bool? {
        guard isPremiumActive else { return nil }
        switch SpeakerPresentation.normalizedID(speakerID) {
        case "00":
            return settings.normalized.speakerAvatarShowsBorder(for: 0)
        case "01":
            return settings.normalized.speakerAvatarShowsBorder(for: 1)
        case "02":
            return settings.normalized.speakerAvatarShowsBorder(for: 2)
        default:
            return nil
        }
    }
}

private extension Array {
    nonisolated subscript(safe index: Int) -> Element? {
        guard indices.contains(index) else { return nil }
        return self[index]
    }
}
