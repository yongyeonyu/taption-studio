import Foundation

enum AISSProjectFinalTrackSaveError: Error, Equatable, LocalizedError {
    case missingEditableFinalTrack
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingEditableFinalTrack:
            return "Project final.srt path is not available."
        case .writeFailed(let filename):
            return "Project final.srt could not be saved: \(filename)"
        }
    }
}

nonisolated struct AISSProjectFinalTrackSaveResult: Equatable, Sendable {
    let trackURL: URL
    let subtitleCount: Int
    let referenceTrackCount: Int
    let content: String
}

enum AISSProjectFinalTrackSaver {
    static func saveFinalTrack(
        subtitles: [SubtitleSegment],
        to trackURL: URL?,
        speakerColorMode: SRTSpeakerColorMode = .plain,
        styleSettings: SubtitleStyleSettings? = nil,
        preserving referenceTracks: [AISSProjectReferenceTrackSnapshot],
        writeText: (String, URL) throws -> Void = { content, url in
            try content.write(to: url, atomically: true, encoding: .utf8)
        }
    ) throws -> AISSProjectFinalTrackSaveResult {
        guard let trackURL else {
            throw AISSProjectFinalTrackSaveError.missingEditableFinalTrack
        }

        let content = SRTExport.contents(
            for: subtitles,
            speakerColorMode: speakerColorMode,
            styleSettings: styleSettings
        )
        do {
            try writeText(content, trackURL)
        } catch {
            throw AISSProjectFinalTrackSaveError.writeFailed(trackURL.lastPathComponent)
        }

        return AISSProjectFinalTrackSaveResult(
            trackURL: trackURL,
            subtitleCount: subtitles.filter { !$0.isGap }.count,
            referenceTrackCount: referenceTracks.count,
            content: content
        )
    }
}
