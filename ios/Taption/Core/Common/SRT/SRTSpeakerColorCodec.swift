import Foundation

enum SRTSpeakerColorMode: String, CaseIterable, Codable, Sendable {
    case plain
    case speakerColorTags
}

enum SRTSpeakerColorCodec {
    nonisolated private static let fontTagPattern = #"</?font\b[^>]*>"#
    nonisolated private static let fontWrapperPattern = #"(?is)^\s*<font\b([^>]*)>(.*)</font>\s*$"#
    nonisolated private static let fontColorPattern = #"(?i)\bcolor\s*=\s*['"]?\s*([^'"\s>]+)\s*['"]?"#

    struct DecodedLine: Equatable, Sendable {
        let text: String
        let speakerID: String?
    }

    nonisolated static func decodeLines(
        _ rawLines: [String],
        speakerColorMap: [String: String],
        allowsSpeakerColorMapping: Bool
    ) -> [DecodedLine] {
        // A text art keeps its spacing; only line ends are trimmed.
        let isArt = FeaturePhoneArtPolicy.isArt(
            rawLines.map { strippedFontTags(from: $0) }.joined(separator: "\n")
        )
        return rawLines.flatMap { untrimmed in
            let rawLine = untrimmed.trimmingCharacters(in: .whitespacesAndNewlines)
            let extractedColor = extractedColorHex(from: rawLine)
            let normalizedText = isArt
                ? FeaturePhoneArtPolicy.trimmingLineEnd(strippedFontTags(from: untrimmed))
                : SubtitleTextPolicy.normalizeImportedText(strippedFontTags(from: rawLine))
            let speakerID = allowsSpeakerColorMapping
                ? speakerColorMap[normalizedColorHex(extractedColor)]
                : nil
            let splitLines = normalizedText
                .components(separatedBy: "\n")
                .filter { !$0.isEmpty }
            return splitLines.map { line in
                DecodedLine(
                    text: line,
                    speakerID: speakerID
                )
            }
        }
    }

    nonisolated static func formattedLines(
        for segment: SubtitleSegment,
        mode: SRTSpeakerColorMode,
        styleSettings: SubtitleStyleSettings? = nil,
        emphasis: [SubtitleEmphasisSpan] = []
    ) -> [String] {
        let normalizedText = normalizedExportText(segment.text)
        guard !normalizedText.isEmpty else { return [] }

        // EMPHDS1213: emphasis tags go inside the speaker wrapper, so the
        // outer `<font color>` keeps meaning the speaker of the line.
        let lines = SubtitleEmphasisSRT.decorated(
            lines: normalizedText.components(separatedBy: "\n"),
            spans: emphasis
        )
        guard mode == .speakerColorTags else {
            return lines
        }

        let speakerAssignments = SpeakerPresentation.lineAssignments(
            storedAssignments: segment.speakerLineAssignments,
            fallbackSpeaker: segment.speaker,
            lineCount: lines.count
        )
        return lines.enumerated().map { offset, line in
            let speakerID = speakerAssignments.indices.contains(offset)
                ? speakerAssignments[offset]
                : segment.speaker
            let colorHex: String?
            if let styleSettings {
                let normalizedStyle = styleSettings.normalized
                colorHex = normalizedStyle.isSpeakerEnabled
                    ? normalizedStyle.speakerColorHex(forSpeakerID: speakerID)
                    : nil
            } else {
                colorHex = SpeakerPresentation.colorHex(for: speakerID)
            }
            guard let colorHex else {
                return line
            }
            return #"<font color="\#(colorHex)">\#(line)</font>"#
        }
    }

    nonisolated static func normalizedColorHex(_ rawValue: String?) -> String {
        guard let rawValue else { return "" }
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        let prefixed = trimmed.hasPrefix("#") ? trimmed : "#\(trimmed)"
        let hex = prefixed.uppercased()
        if hex.count == 4 {
            let values = Array(hex.dropFirst())
            return "#\(values[0])\(values[0])\(values[1])\(values[1])\(values[2])\(values[2])"
        }
        return hex
    }

    private nonisolated static func extractedColorHex(from rawLine: String) -> String? {
        guard let wrapperRange = rawLine.range(
            of: fontWrapperPattern,
            options: [.regularExpression, .caseInsensitive]
        ) else {
            return nil
        }

        let wrapped = String(rawLine[wrapperRange])
        guard let colorRange = wrapped.range(
            of: fontColorPattern,
            options: [.regularExpression, .caseInsensitive]
        ) else {
            return nil
        }

        let colorToken = wrapped[colorRange]
        let components = colorToken.split(separator: "=")
        guard let candidate = components.last else { return nil }
        return candidate
            .replacingOccurrences(of: "\"", with: "")
            .replacingOccurrences(of: "'", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private nonisolated static func strippedFontTags(from rawLine: String) -> String {
        rawLine.replacingOccurrences(
            of: fontTagPattern,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
    }

    private nonisolated static func normalizedExportText(_ value: String) -> String {
        let isArt = FeaturePhoneArtPolicy.isArt(value)
        return value
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{2028}", with: "\n")
            .components(separatedBy: "\n")
            .map {
                isArt
                    ? FeaturePhoneArtPolicy.trimmingLineEnd($0)
                    : $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}
