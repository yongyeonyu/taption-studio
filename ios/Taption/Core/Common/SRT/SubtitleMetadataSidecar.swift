import Foundation
import TaptionFileSupportKit

nonisolated struct SubtitleMetadataApplicationResult: Equatable, Sendable {
    let subtitles: [SubtitleSegment]
    let styleSettings: SubtitleStyleSettings
    let didApplySegmentMetadata: Bool
}

nonisolated struct SubtitleMetadataSidecar: Codable, Equatable, Sendable {
    nonisolated struct StoredSegmentMetadata: Codable, Equatable, Sendable {
        let cueIndex: Int
        let startMilliseconds: Int
        let endMilliseconds: Int
        let normalizedText: String
        let speaker: String?
        let speakerLineAssignments: [String?]?
        let speakerAvatarLinePerformances: [SpeakerAvatarCuePerformance?]?

        nonisolated init(cueIndex: Int, segment: SubtitleSegment) {
            self.cueIndex = cueIndex
            self.startMilliseconds = Self.milliseconds(for: segment.start)
            self.endMilliseconds = Self.milliseconds(for: segment.end)
            self.normalizedText = SubtitleTextPolicy.normalizeImportedText(segment.text)
            self.speaker = segment.speaker
            self.speakerLineAssignments = segment.speakerLineAssignments
            self.speakerAvatarLinePerformances = segment.speakerAvatarLinePerformances
        }

        nonisolated var hasSpeakerMetadata: Bool {
            if speaker != nil {
                return true
            }
            return speakerLineAssignments?.contains(where: { $0 != nil }) == true
                || speakerAvatarLinePerformances?.contains(where: { $0 != nil }) == true
        }

        nonisolated func matches(_ segment: SubtitleSegment, cueIndex: Int) -> Bool {
            self.cueIndex == cueIndex &&
                startMilliseconds == Self.milliseconds(for: segment.start) &&
                endMilliseconds == Self.milliseconds(for: segment.end) &&
                normalizedText == SubtitleTextPolicy.normalizeImportedText(segment.text)
        }

        nonisolated func applying(to segment: SubtitleSegment) -> SubtitleSegment {
            SubtitleSegment(
                id: segment.id,
                index: segment.index,
                start: segment.start,
                end: segment.end,
                text: segment.text,
                speaker: speaker,
                speakerLineAssignments: speakerLineAssignments,
                speakerAvatarLinePerformances: speakerAvatarLinePerformances,
                isGap: segment.isGap,
                source: segment.source
            )
        }

        private nonisolated static func milliseconds(for time: TimeInterval) -> Int {
            Int((max(0, time.isFinite ? time : 0) * 1000).rounded())
        }
    }

    static let formatIdentifier = "taption.subtitle.metadata"
    static let currentVersion = 2

    let format: String
    let version: Int
    let savedAt: Date
    let styleSettings: SubtitleStyleSettings
    let segments: [StoredSegmentMetadata]

    init(
        savedAt: Date = Date(),
        styleSettings: SubtitleStyleSettings,
        segments: [StoredSegmentMetadata]
    ) {
        self.format = Self.formatIdentifier
        self.version = Self.currentVersion
        self.savedAt = savedAt
        self.styleSettings = styleSettings.normalized
        self.segments = segments
    }

    static func snapshot(
        for subtitles: [SubtitleSegment],
        styleSettings: SubtitleStyleSettings
    ) -> SubtitleMetadataSidecar? {
        snapshot(outputCues: SRTFormatter.outputCues(subtitles), styleSettings: styleSettings)
    }

    static func snapshot(
        outputCues: [SubtitleSegment],
        styleSettings: SubtitleStyleSettings
    ) -> SubtitleMetadataSidecar? {
        let normalizedStyle = styleSettings.normalized
        let storedSegments = outputCues
            .enumerated()
            .map { offset, segment in
                StoredSegmentMetadata(cueIndex: offset + 1, segment: segment)
            }

        guard hasPersistableMetadata(
            styleSettings: normalizedStyle,
            segments: storedSegments
        ) else {
            return nil
        }

        return SubtitleMetadataSidecar(
            styleSettings: normalizedStyle,
            segments: storedSegments
        )
    }

    static func sidecarURL(forSRTURL srtURL: URL) -> URL {
        srtURL.appendingPathExtension("taption.json")
    }

    nonisolated static func isSidecarFile(_ url: URL) -> Bool {
        url.lastPathComponent.lowercased().hasSuffix(".taption.json")
    }

    static func loadIfPresent(
        alongside srtURL: URL,
        readData: (URL) throws -> Data = { try Data(contentsOf: $0) }
    ) throws -> SubtitleMetadataSidecar? {
        let url = sidecarURL(forSRTURL: srtURL)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(SubtitleMetadataSidecar.self, from: readData(url))
    }

    @discardableResult
    static func sync(
        snapshot: SubtitleMetadataSidecar?,
        alongside srtURL: URL,
        writeData: (Data, URL) throws -> Void = { data, url in
            try data.write(to: url, options: .atomic)
        },
        removeItem: (URL) throws -> Void = { try FileManager.default.removeItem(at: $0) }
    ) throws -> URL? {
        let url = sidecarURL(forSRTURL: srtURL)
        guard let snapshot else {
            if FileManager.default.fileExists(atPath: url.path) {
                try removeItem(url)
            }
            return nil
        }

        let encoder = TaptionJSONFileStore.makeEncoder(.prettySorted)
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(snapshot)
        try writeData(data, url)
        return url
    }

    func applying(to subtitles: [SubtitleSegment]) -> SubtitleMetadataApplicationResult {
        let normalizedStyle = styleSettings.normalized
        guard subtitles.count == segments.count else {
            return SubtitleMetadataApplicationResult(
                subtitles: subtitles,
                styleSettings: normalizedStyle,
                didApplySegmentMetadata: false
            )
        }

        for (offset, pair) in zip(subtitles, segments).enumerated() {
            guard pair.1.matches(pair.0, cueIndex: offset + 1) else {
                return SubtitleMetadataApplicationResult(
                    subtitles: subtitles,
                    styleSettings: normalizedStyle,
                    didApplySegmentMetadata: false
                )
            }
        }

        let updatedSubtitles = zip(subtitles, segments).map { subtitle, stored in
            stored.applying(to: subtitle)
        }
        return SubtitleMetadataApplicationResult(
            subtitles: updatedSubtitles,
            styleSettings: normalizedStyle,
            didApplySegmentMetadata: true
        )
    }

    private static func hasPersistableMetadata(
        styleSettings: SubtitleStyleSettings,
        segments: [StoredSegmentMetadata]
    ) -> Bool {
        // Every presentation slot counts, S4 included: a prefix or avatar set only
        // on S4 is still metadata the sidecar has to carry.
        if styleSettings.hasSpeakerAppearanceCustomization {
            return true
        }

        return segments.contains(where: \.hasSpeakerMetadata)
    }
}
