import Foundation
import Testing
@testable import Taption

struct QCReportFormatterTests {
    private func cue(_ start: TimeInterval, _ end: TimeInterval, _ text: String, speaker: String? = nil,
                     isGap: Bool = false) -> SubtitleSegment {
        SubtitleSegment(index: 1, start: start, end: end, text: text, speaker: speaker, isGap: isGap)
    }

    @Test func emptyReportIsHeaderOnlyCSVAndZeroFindingsText() {
        let segments = [cue(0, 1, "Fine")]

        #expect(QCReportFormatter.content(for: .csv, segments: segments, findings: [:], fps: 30)
            == "cue,start_frame,end_frame,start_timecode,end_timecode,kind,observed,limit,speaker,text,detail\r\n")
        #expect(QCReportFormatter.content(for: .plainText, segments: segments, findings: [:], fps: 30)
            == "findings: 0\ncues_with_findings: 0\n")
    }

    @Test func rowsFollowSRTCueNumbersTimecodesAndFramesInDeterministicOrder() {
        let first = cue(0, 1, "Skipped gap", isGap: true)
        let second = cue(1.001, 2.5, "첫 줄\n둘째 줄", speaker: "00")
        let third = cue(3, 3, "Short")
        let findings: [UUID: [SubtitleLintFinding]] = [
            third.id: [SubtitleLintFinding(kind: .tooShortDuration, observed: 0.1, limit: 0.5)],
            second.id: [
                SubtitleLintFinding(kind: .tooLong, observed: 52, limit: 42),
                SubtitleLintFinding(kind: .tooFast, observed: 25.456, limit: 20)
            ],
            first.id: [SubtitleLintFinding(kind: .tooLong, observed: 1, limit: 0)]
        ]

        let rows = QCReportFormatter.rows(segments: [first, second, third], findings: findings, fps: 29.97)

        #expect(rows.map(\.cue) == [1, 1, 2])
        #expect(rows.map(\.kind) == ["tooFast", "tooLong", "tooShortDuration"])
        #expect(rows[0].startTimecode == SRTFormatter.timestampString(for: 1.001))
        #expect(rows[0].endTimecode == SRTFormatter.timestampString(for: 2.5))
        let fps = FrameClockSync.normalizeFPS(29.97)
        #expect(rows[0].startFrame == FrameClockSync.frame(for: 1.001, fps: fps))
        #expect(rows[0].endFrame == FrameClockSync.frame(for: 2.5, fps: fps))
        #expect(rows[0].observed == "25.46")
        #expect(rows[1].observed == "52")
        #expect(rows[0].speaker == "Speaker 1")
        #expect(rows[0].text == "첫 줄 둘째 줄")
        // SRT end normalisation: a zero-length cue ends 0.1 s after it starts.
        #expect(rows[2].endTimecode == SRTFormatter.timestampString(for: 3.1))
        #expect(QCReportFormatter.rows(segments: [first, second, third], findings: findings, fps: 29.97) == rows)
    }

    @Test func framesAreEmptyWithoutAVideoFrameRate() {
        let segment = cue(1, 2, "x")
        let rows = QCReportFormatter.rows(
            segments: [segment],
            findings: [segment.id: [SubtitleLintFinding(kind: .tooLong, observed: 2, limit: 1)]],
            fps: nil
        )

        #expect(rows[0].startFrame == nil)
        #expect(QCReportFormatter.csv(rows).contains("\r\n1,,,00:00:01,000,00:00:02,000,tooLong,2,1,,x,\r\n")
            == false)
        #expect(QCReportFormatter.csv(rows).contains("1,,,\"00:00:01,000\""))
    }

    @Test func csvEscapesCommasQuotesNewlinesKoreanAndFormulaMarkers() {
        let segment = cue(0, 2, "He said, \"안녕\"\n=SUM(A1)")
        let flagged = cue(2, 3, "=HYPERLINK(\"x\")")
        let rows = QCReportFormatter.rows(
            segments: [segment, flagged],
            findings: [
                segment.id: [SubtitleLintFinding(kind: .anomalousWord, observed: 1, limit: 0, detail: "a,b")],
                flagged.id: [SubtitleLintFinding(kind: .tooLong, observed: 1, limit: 0)]
            ],
            fps: 30
        )
        let csv = QCReportFormatter.csv(rows)
        let lines = csv.components(separatedBy: "\r\n")

        #expect(lines[1].hasSuffix(",\"He said, \"\"안녕\"\" =SUM(A1)\",\"a,b\""))
        #expect(lines[2].contains(",\"'=HYPERLINK(\"\"x\"\")\","))
        #expect(QCReportFormatter.csvField("plain") == "plain")
        #expect(QCReportFormatter.csvField("a\nb") == "\"a\nb\"")
        #expect(QCReportFormatter.utf8ByteOrderMark == "\u{FEFF}")
    }

    @Test func csvNeutralizesFormulaMarkersInTheSpeakerColumn() {
        let row = QCReportFormatter.Row(
            cue: 1, startFrame: nil, endFrame: nil,
            startTimecode: "00:00:01,000", endTimecode: "00:00:02,000",
            kind: "tooLong", observed: "2", limit: "1",
            speaker: "=HYPERLINK(\"x\")", text: "hi", detail: ""
        )
        let csv = QCReportFormatter.csv([row])
        #expect(!csv.contains(",=HYPERLINK"))
        #expect(!csv.contains(",\"=HYPERLINK"))
    }

    @Test func longSnippetsAreTruncatedAndTextReportListsEveryField() {
        let long = String(repeating: "가", count: 120)
        let segment = cue(0, 2, long, speaker: "01")
        let text = QCReportFormatter.content(
            for: .plainText,
            segments: [segment],
            findings: [segment.id: [SubtitleLintFinding(kind: .tooLong, observed: 120, limit: 42, detail: "d")]],
            fps: 24
        )

        #expect(text == """
        findings: 1
        cues_with_findings: 1

        cue: 1
        start: 00:00:00,000 (frame 0)
        end: 00:00:02,000 (frame 48)
        kind: tooLong
        observed: 120
        limit: 42
        speaker: Speaker 2
        text: \(String(repeating: "가", count: 79))\u{2026}
        detail: d

        """)
    }
}
