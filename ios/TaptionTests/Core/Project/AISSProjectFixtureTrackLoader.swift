// Test-only final/reference track loader over the legacy fixture reader.
// Production FINALiER has no editable final.srt track (PKG015F504).
import Foundation
@testable import Taption


enum AISSProjectEditableTrackLoadError: Error, Equatable {
    case missingEditableFinalTrack
    case unresolvedEditableFinalTrack(String)
    case finalTrackReadFailed(String)

    var description: String {
        switch self {
        case .missingEditableFinalTrack:
            return "Project does not include an editable final.srt track."
        case .unresolvedEditableFinalTrack(let path):
            return "Project final.srt path could not be resolved: \(path)"
        case .finalTrackReadFailed(let path):
            return "Project final.srt could not be read: \(path)"
        }
    }
}

nonisolated struct AISSProjectEditableTrackLoadResult: Equatable, Sendable {
    let document: AISSProjectDocument
    let mappedFields: AISSProjectMappedFields
    let track: AISSProjectResolvedTextTrack
    let trackURL: URL
    let subtitles: [SubtitleSegment]
    let referenceTracks: [AISSProjectReferenceTrackSnapshot]
}

nonisolated enum AISSProjectEditableTrackLoader {
    static func loadEditableFinalTrack(from projectURL: URL) throws -> AISSProjectEditableTrackLoadResult {
        let document = try AISSProjectReader.load(from: projectURL)
        return try loadEditableFinalTrack(from: document)
    }

    static func loadEditableFinalTrack(
        from document: AISSProjectDocument,
        readText: (URL) throws -> String = { try String(contentsOf: $0, encoding: .utf8) }
    ) throws -> AISSProjectEditableTrackLoadResult {
        let mappedFields = document.mappedFields()
        guard let track = mappedFields.editableFinalTrack else {
            throw AISSProjectEditableTrackLoadError.missingEditableFinalTrack
        }
        guard let trackURL = track.url else {
            throw AISSProjectEditableTrackLoadError.unresolvedEditableFinalTrack(track.path)
        }

        let content: String
        do {
            content = try readText(trackURL)
        } catch {
            throw AISSProjectEditableTrackLoadError.finalTrackReadFailed(trackURL.lastPathComponent)
        }

        return AISSProjectEditableTrackLoadResult(
            document: document,
            mappedFields: mappedFields,
            track: track,
            trackURL: trackURL,
            subtitles: SRTParser.parse(content),
            referenceTracks: mappedFields.referenceTextTracks.map {
                referenceTrackSnapshot(for: $0, readText: readText)
            }
        )
    }

    private static func referenceTrackSnapshot(
        for track: AISSProjectResolvedTextTrack,
        readText: (URL) throws -> String
    ) -> AISSProjectReferenceTrackSnapshot {
        guard let trackURL = track.url else {
            return AISSProjectReferenceTrackSnapshot(
                track: track,
                trackURL: nil,
                rawContent: nil,
                subtitles: [],
                readFailureDescription: "Reference track path could not be resolved."
            )
        }

        do {
            let content = try readText(trackURL)
            return AISSProjectReferenceTrackSnapshot(
                track: track,
                trackURL: trackURL,
                rawContent: content,
                subtitles: SRTParser.parse(content),
                readFailureDescription: nil
            )
        } catch {
            return AISSProjectReferenceTrackSnapshot(
                track: track,
                trackURL: trackURL,
                rawContent: nil,
                subtitles: [],
                readFailureDescription: "Reference track could not be read: \(trackURL.lastPathComponent)"
            )
        }
    }
}

extension NLEProjectGraphSnapshot {
    static func make(from loadResult: AISSProjectEditableTrackLoadResult) -> NLEProjectGraphSnapshot {
        make(from: loadResult, speechArtifacts: [])
    }

    static func make(
        from loadResult: AISSProjectEditableTrackLoadResult,
        speechArtifacts: [SpeechArtifactRange]
    ) -> NLEProjectGraphSnapshot {
        let referenceOverrides = Dictionary(
            uniqueKeysWithValues: loadResult.referenceTracks.map {
                ($0.track.key, $0.preservedSegmentCount)
            }
        )
        var captionSegmentsByTrackKey = [loadResult.track.key: loadResult.subtitles]
        for referenceTrack in loadResult.referenceTracks {
            captionSegmentsByTrackKey[referenceTrack.track.key] = referenceTrack.subtitles
        }
        return make(
            from: loadResult.mappedFields,
            editableSegmentCountOverride: loadResult.subtitles.count,
            referenceSegmentCountOverrides: referenceOverrides,
            captionSegmentsByTrackKey: captionSegmentsByTrackKey,
            speechArtifacts: speechArtifacts
        )
    }
}
