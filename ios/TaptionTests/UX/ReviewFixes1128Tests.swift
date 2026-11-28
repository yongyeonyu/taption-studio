import Foundation
import Testing
@testable import Taption

/// REVFIX1128: behavior tests for the fixes that came out of the four-angle
/// review `ios/Reports/REVIEW1128/result.md`.
struct ReviewFixes1128Tests {
    private func cueTimes(_ srt: String) -> [(start: Double, end: Double)] {
        srt.split(separator: "\n").compactMap { line in
            let parts = line.components(separatedBy: " --> ")
            guard parts.count == 2,
                  let start = seconds(parts[0]), let end = seconds(parts[1]) else { return nil }
            return (start, end)
        }
    }

    private func seconds(_ stamp: String) -> Double? {
        let fields = stamp.replacingOccurrences(of: ",", with: ":").split(separator: ":").compactMap { Double($0) }
        guard fields.count == 4 else { return nil }
        return fields[0] * 3600 + fields[1] * 60 + fields[2] + fields[3] / 1000
    }

    /// Finding 8: typing-effect rows are 1 to 3 frames long. Each was padded
    /// to 0.1 s, so it ran into the next row and players stacked the lines.
    @Test func typingEffectSRTCuesDoNotOverlap() {
        let lineID = UUID()
        let line = SubtitleSegment(id: lineID, index: 1, start: 1, end: 3, text: "표현을", speaker: "A")
        let settings = SubtitleTypingEffectSettings.empty
            .setting(lineID, enabled: true)
            .withSpeed(1.5)
        let rows = SubtitleTypingEffectPresentation.expandedForExport([line], fps: 30, settings: settings)
        #expect(rows.count > 2)
        let times = cueTimes(SRTFormatter.format(rows))
        #expect(times.count == rows.count)
        for (current, next) in zip(times, times.dropFirst()) {
            #expect(current.end <= next.start + 1e-9)
        }
        // The last row still ends where the line ends.
        #expect(times.last?.end == 3)
    }

    /// The cap never shortens a cue, and a lone short cue keeps its padding.
    @Test func shortCuePaddingStopsAtTheNextCueOnly() {
        #expect(SRTFormatter.normalizedEndTime(1.02, start: 1, nextCueStart: nil) == 1.1)
        #expect(SRTFormatter.normalizedEndTime(1.02, start: 1, nextCueStart: 5) == 1.1)
        #expect(abs(SRTFormatter.normalizedEndTime(1.02, start: 1, nextCueStart: 1.05) - 1.05) < 1e-9)
        // An overlapping next cue never pulls the end before the cue's own end.
        #expect(SRTFormatter.normalizedEndTime(2, start: 1, nextCueStart: 1.5) == 2)
        // A next cue that does not start later (unsorted input) changes nothing.
        #expect(SRTFormatter.normalizedEndTime(1.02, start: 1, nextCueStart: 0.5) == 1.1)
    }

    /// Finding 15: saving a memo or chapter title changes a marker's content
    /// kind but not its frame. The transcript key must move and the rows must
    /// rebuild, or the row flag keeps its old colour.
    @Test func aMarkerContentChangeRebuildsTheTranscriptRows() {
        func key(_ kinds: [TimelineMarkerContentKind]) -> SubtitleEditorScrubTranscriptLayoutKey {
            SubtitleEditorScrubTranscriptLayoutKey(
                subtitlesRevision: 1,
                projectionKey: .all,
                panelWidthPixels: 1000,
                textSizeStep: 0,
                hidesTimeTags: false,
                usesEditModeRowPresentation: false,
                viewportIndexGeneration: 1,
                visualState: SubtitleEditorScrubTranscriptVisualStateKey(
                    overlappingSubtitleIDs: [],
                    subtitleLintFindings: [:],
                    lowConfidenceSubtitleIDs: [],
                    unsavedSubtitleChanges: .empty,
                    timelineMarkerFrames: [120],
                    timelineMarkersFPS: 60,
                    interfaceSettings: EditorInterfaceSettings(),
                    showsSpeakerIcon: true,
                    timelineMarkerContentKinds: kinds
                )
            )
        }
        let kinds = TimelineMarkerContentKind.allCases
        #expect(kinds.count > 1)
        let before = key([.unannotated])
        let after = key([kinds.first { $0 != .unannotated } ?? .unannotated])
        #expect(before != after)
        #expect(!before.sharesRowReuseScope(with: after))
        #expect(before.sharesRowReuseScope(with: key([.unannotated])))
    }
}
