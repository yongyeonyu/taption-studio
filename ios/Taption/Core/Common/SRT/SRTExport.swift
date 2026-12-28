import CryptoKit
import Foundation
import TaptionFileSupportKit

enum SRTExport {
    nonisolated static func exactMediaStem(
        capturedDisplayName: String?,
        selectedVideoURL: URL?,
        primaryClipDisplayName: String?,
        sourceName: String?
    ) -> String? {
        let selectedVideoName = selectedVideoURL?.isFileURL == true
            ? selectedVideoURL?.lastPathComponent
            : nil
        let candidates = [
            capturedDisplayName,
            selectedVideoName,
            primaryClipDisplayName,
            sourceFilenameComponent(sourceName)
        ]

        for candidate in candidates {
            if let stem = exactFilenameStem(candidate) {
                return stem
            }
        }
        return nil
    }

    nonisolated static func exactMediaSRTFilename(
        capturedDisplayName: String?,
        selectedVideoURL: URL?,
        primaryClipDisplayName: String?,
        sourceName: String?
    ) -> String? {
        exactMediaStem(
            capturedDisplayName: capturedDisplayName,
            selectedVideoURL: selectedVideoURL,
            primaryClipDisplayName: primaryClipDisplayName,
            sourceName: sourceName
        ).map { "\($0).srt" }
    }

    nonisolated static func defaultFilename(for sourceURL: URL?) -> String {
        if let sourceURL {
            let filename = sourceURL.lastPathComponent
            if !filename.isEmpty {
                return filename
            }
        }
        return "edited_subtitles.srt"
    }

    nonisolated static func nextSaveAsFilename(for sourceURL: URL?) -> String {
        let fallbackStem = "edited_subtitles"
        let extensionName = normalizedExtension(for: sourceURL)
        let sourceStem = sourceURL?.deletingPathExtension().lastPathComponent ?? fallbackStem
        let (baseStem, preferredStartIndex) = normalizedSaveAsStem(from: sourceStem)
        let directoryURL = sourceURL?.deletingLastPathComponent()
        var index = preferredStartIndex

        while let directoryURL {
            let candidateURL = directoryURL.appending(path: numberedFilename(stem: baseStem, index: index, pathExtension: extensionName))
            if !FileManager.default.fileExists(atPath: candidateURL.path) {
                break
            }
            index += 1
        }

        return numberedFilename(stem: baseStem, index: index, pathExtension: extensionName)
    }

    nonisolated static func contents(
        for segments: [SubtitleSegment],
        speakerColorMode: SRTSpeakerColorMode = .plain,
        styleSettings: SubtitleStyleSettings? = nil,
        emphasis: SubtitleEmphasis = .empty
    ) -> String {
        SRTFormatter.format(
            segments,
            speakerColorMode: speakerColorMode,
            styleSettings: styleSettings,
            emphasis: emphasis
        )
    }

    private nonisolated static func normalizedExtension(for sourceURL: URL?) -> String {
        if let pathExtension = sourceURL?.pathExtension.trimmingCharacters(in: .whitespacesAndNewlines),
           !pathExtension.isEmpty {
            return pathExtension
        }
        return "srt"
    }

    private nonisolated static func exactFilenameStem(_ filename: String?) -> String? {
        guard var value = validSourceName(filename)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty,
              !value.lowercased().hasPrefix("ph://") else {
            return nil
        }
        if let finalDot = value.lastIndex(of: "."),
           finalDot != value.startIndex,
           value.index(after: finalDot) != value.endIndex {
            value = String(value[..<finalDot])
        }
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let guarded = value
            .components(separatedBy: invalid)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return guarded.isEmpty ? nil : guarded
    }

    private nonisolated static func validSourceName(_ value: String?) -> String? {
        guard let value else { return nil }
        let parts = value.split(whereSeparator: \Character.isWhitespace)
        if parts.count == 2,
           Int(parts[0]) != nil,
           parts[1].lowercased() == "clips" {
            return nil
        }
        return value
    }

    private nonisolated static func sourceFilenameComponent(_ value: String?) -> String? {
        guard let value,
              !value.lowercased().hasPrefix("ph://") else {
            return nil
        }
        return value.split(whereSeparator: { $0 == "/" || $0 == "\\" })
            .last
            .map(String.init) ?? value
    }

    private nonisolated static func normalizedSaveAsStem(from sourceStem: String) -> (base: String, nextIndex: Int) {
        let fallbackStem = "edited_subtitles"
        let trimmed = sourceStem.trimmingCharacters(in: .whitespacesAndNewlines)
        let stem = trimmed.isEmpty ? fallbackStem : trimmed
        guard let underscoreIndex = stem.lastIndex(of: "_") else {
            return (stem, 0)
        }
        let suffixStart = stem.index(after: underscoreIndex)
        let suffix = stem[suffixStart...]
        guard !suffix.isEmpty,
              suffix.allSatisfy(\.isNumber),
              let currentIndex = Int(suffix) else {
            return (stem, 0)
        }

        let base = String(stem[..<underscoreIndex])
        return (base.isEmpty ? fallbackStem : base, currentIndex + 1)
    }

    private nonisolated static func numberedFilename(
        stem: String,
        index: Int,
        pathExtension: String
    ) -> String {
        let suffix = String(format: "%02d", max(0, index))
        return "\(stem)_\(suffix).\(pathExtension)"
    }
}

enum AIReviewSurfaceVisibility: String, Codable, Sendable {
    case hidden
    case betaOnly = "beta_only"
    case releaseBlocked = "release_blocked"
}

enum AIReviewIntegrationPolicy {
    nonisolated static let manualRoundTripVisibility: AIReviewSurfaceVisibility = .betaOnly
    nonisolated static let structuredAPISurface: AIReviewSurfaceVisibility = .hidden
    nonisolated static let chatGPTAppsConnectorSurface: AIReviewSurfaceVisibility = .hidden
    nonisolated static let desktopCompanionSurface: AIReviewSurfaceVisibility = .hidden
    nonisolated static let sendsSourceMedia = false
    nonisolated static let requiresExplicitExternalDisclosure = true
    nonisolated static let requiresProviderCostDisclosure = true
}

struct AIReviewSegmentRecord: Codable, Equatable, Sendable {
    let segmentID: String
    let index: Int
    let start: TimeInterval
    let end: TimeInterval
    let originalText: String
    let userEdited: Bool
    let protectedTerms: [String]
}

struct AIReviewBundleManifest: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let projectChecksum: String
    let mediaDuration: TimeInterval
    let languageIdentifier: String
    let subtitleCount: Int
    let sourceRuntime: String
    let bundleChecksum: String
}

struct AIReviewBundle: Equatable, Sendable {
    let manifest: AIReviewBundleManifest
    let subtitlesSRT: String
    let segmentsJSON: String
    let instructionsMarkdown: String
}

enum AIReviewImportRejectionReason: String, Codable, Sendable {
    case projectChecksumMismatch = "project_checksum_mismatch"
    case subtitleCountMismatch = "subtitle_count_mismatch"
    case unauthorizedTimecodeChange = "unauthorized_timecode_change"
    case invalidTimecodeOrder = "invalid_timecode_order"
    case emptyReviewedText = "empty_reviewed_text"
}

struct AIReviewImportValidationResult: Equatable, Sendable {
    let accepted: Bool
    let rejectionReason: AIReviewImportRejectionReason?
    let changeCount: Int
    let reviewedSegments: [SubtitleSegment]

    nonisolated static func rejected(_ reason: AIReviewImportRejectionReason) -> AIReviewImportValidationResult {
        AIReviewImportValidationResult(
            accepted: false,
            rejectionReason: reason,
            changeCount: 0,
            reviewedSegments: []
        )
    }
}

enum AIReviewBundleBuilder {
    nonisolated static func build(
        segments: [SubtitleSegment],
        mediaDuration: TimeInterval,
        languageIdentifier: String,
        sourceRuntime: String,
        userEditedSegmentIDs: Set<UUID> = [],
        protectedTerms: [String] = []
    ) throws -> AIReviewBundle {
        let normalizedSegments = normalizedReviewSegments(segments)
        let output = SRTFormatter.outputCues(normalizedSegments)
        let records = output.map { segment in
            AIReviewSegmentRecord(
                segmentID: segment.id.uuidString,
                index: segment.index,
                start: segment.start,
                end: segment.end,
                originalText: segment.text,
                userEdited: userEditedSegmentIDs.contains(segment.id),
                protectedTerms: protectedTerms
            )
        }
        let encoder = TaptionJSONFileStore.makeEncoder(.prettySorted)
        let segmentsData = try encoder.encode(records)
        let segmentsJSON = String(data: segmentsData, encoding: .utf8) ?? "[]"
        let subtitlesSRT = SRTFormatter.formatOutput(output, speakerColorMode: .plain, styleSettings: nil, emphasis: .empty)
        let projectChecksum = checksum(
            segments: normalizedSegments,
            mediaDuration: mediaDuration,
            languageIdentifier: languageIdentifier
        )
        let instructions = instructionsMarkdown(
            languageIdentifier: languageIdentifier,
            sourceRuntime: sourceRuntime
        )
        let bundleChecksum = checksum(strings: [subtitlesSRT, segmentsJSON, instructions])
        let manifest = AIReviewBundleManifest(
            schemaVersion: 1,
            projectChecksum: projectChecksum,
            mediaDuration: mediaDuration,
            languageIdentifier: languageIdentifier,
            subtitleCount: normalizedSegments.count,
            sourceRuntime: sourceRuntime,
            bundleChecksum: bundleChecksum
        )
        return AIReviewBundle(
            manifest: manifest,
            subtitlesSRT: subtitlesSRT,
            segmentsJSON: segmentsJSON,
            instructionsMarkdown: instructions
        )
    }

    nonisolated static func normalizedReviewSegments(_ segments: [SubtitleSegment]) -> [SubtitleSegment] {
        segments
            .filter(SRTFormatter.shouldFormat)
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.index < rhs.index
            }
    }

    nonisolated static func checksum(
        segments: [SubtitleSegment],
        mediaDuration: TimeInterval,
        languageIdentifier: String
    ) -> String {
        let payload = segments.map {
            [
                $0.id.uuidString,
                String($0.index),
                String(format: "%.3f", $0.start),
                String(format: "%.3f", $0.end),
                $0.text
            ].joined(separator: "\u{1f}")
        }.joined(separator: "\u{1e}")
        return checksum(strings: [
            String(format: "%.3f", mediaDuration),
            languageIdentifier,
            payload
        ])
    }

    nonisolated static func checksum(strings: [String]) -> String {
        let joined = strings.joined(separator: "\u{1d}")
        let digest = SHA256.hash(data: Data(joined.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private nonisolated static func instructionsMarkdown(
        languageIdentifier: String,
        sourceRuntime: String
    ) -> String {
        """
        # Taption AI Review Instructions

        Language: \(languageIdentifier)
        Source runtime: \(sourceRuntime)

        Return corrected subtitle text only as valid SRT or strict JSON.
        Preserve segment order, segment count, timecodes, and ids.
        Do not add, delete, split, merge, or move segments unless the user explicitly asks for suggestion mode.
        Preserve names, numbers, speaker labels, and protected terms unless the reason is clearly marked.
        """
    }
}

enum AIReviewImportValidator {
    nonisolated static func validateTextOnlySRT(
        _ reviewedSRT: String,
        projectChecksum: String,
        manifest: AIReviewBundleManifest,
        originalSegments: [SubtitleSegment],
        timeTolerance: TimeInterval = 0.001
    ) -> AIReviewImportValidationResult {
        let original = AIReviewBundleBuilder.normalizedReviewSegments(originalSegments)
        guard projectChecksum == manifest.projectChecksum else {
            return .rejected(.projectChecksumMismatch)
        }
        let currentProjectChecksum = AIReviewBundleBuilder.checksum(
            segments: original,
            mediaDuration: manifest.mediaDuration,
            languageIdentifier: manifest.languageIdentifier
        )
        guard currentProjectChecksum == manifest.projectChecksum else {
            return .rejected(.projectChecksumMismatch)
        }
        let reviewed = SRTParser.parse(reviewedSRT)
            .filter { !$0.isGap }
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.index < rhs.index
            }
        guard reviewed.count == manifest.subtitleCount,
              reviewed.count == original.count else {
            return .rejected(.subtitleCountMismatch)
        }
        guard reviewed.allSatisfy({ !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            return .rejected(.emptyReviewedText)
        }

        let output = SRTFormatter.outputCues(original)
        for index in reviewed.indices {
            if index > 0, reviewed[index].start < reviewed[index - 1].end {
                return .rejected(.invalidTimecodeOrder)
            }
            guard abs(reviewed[index].start - output[index].start) <= timeTolerance,
                  abs(reviewed[index].end - output[index].end) <= timeTolerance else {
                return .rejected(.unauthorizedTimecodeChange)
            }
        }

        let merged = zip(original, reviewed).map { originalSegment, reviewedSegment in
            SubtitleSegment(
                id: originalSegment.id,
                index: originalSegment.index,
                start: originalSegment.start,
                end: originalSegment.end,
                text: reviewedSegment.text,
                speaker: originalSegment.speaker,
                speakerLineAssignments: originalSegment.speakerLineAssignments,
                speakerAvatarLinePerformances: originalSegment.speakerAvatarLinePerformances,
                isGap: originalSegment.isGap,
                source: "ai_review_manual_srt"
            )
        }
        let changeCount = zip(original, merged).filter { $0.text != $1.text }.count
        return AIReviewImportValidationResult(
            accepted: true,
            rejectionReason: nil,
            changeCount: changeCount,
            reviewedSegments: merged
        )
    }
}
