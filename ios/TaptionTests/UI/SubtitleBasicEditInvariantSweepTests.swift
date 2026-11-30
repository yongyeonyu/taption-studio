import Foundation
import Testing
@testable import Taption

/// SEGEDT1130: every basic subtitle edit, run across a grid of targets on a
/// recognition-shaped document (speech rows with stored silence rows between
/// them) and on a plain document (no stored silence). After each edit the
/// document must stay well formed, and one undo must restore it exactly.
@MainActor
@Suite struct SubtitleBasicEditInvariantSweepTests {
    static let fps = 30.0
    static let totalFrames = 600

    struct Fixture {
        let name: String
        let rows: [SubtitleSegment]
    }

    static func row(_ index: Int, _ start: Int, _ end: Int, _ text: String, gap: Bool = false) -> SubtitleSegment {
        SubtitleSegment(
            index: index,
            start: FrameClockSync.time(for: start, fps: fps),
            end: FrameClockSync.time(for: end, fps: fps),
            text: text,
            isGap: gap,
            source: gap ? "WhisperKit Progressive Silence" : "WhisperKit Progressive"
        )
    }

    static func fixtures() -> [Fixture] {
        [
            Fixture(name: "stored_silence", rows: [
                row(1, 0, 4, "", gap: true),
                row(2, 4, 107, "A"),
                row(3, 107, 193, "B"),
                row(4, 193, 373, "", gap: true),
                row(5, 373, 442, "C"),
                row(6, 442, 505, "", gap: true),
                row(7, 505, 570, "D")
            ]),
            Fixture(name: "plain", rows: [
                row(1, 4, 107, "A"),
                row(2, 107, 193, "B"),
                row(3, 373, 442, "C"),
                row(4, 505, 570, "D")
            ])
        ]
    }

    static func makeModel(_ fixture: Fixture) -> ContentViewModel {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: Double(totalFrames) / fps,
            currentFrame: 0,
            totalFrames: totalFrames,
            fps: fps,
            resolution: .zero,
            sourceName: "basic-edit-sweep.mp4"
        )
        model.subtitles = fixture.rows
        return model
    }

    static func range(_ row: SubtitleSegment) -> ClosedRange<Int> {
        FrameClockSync.segmentFrameRange(for: row, fps: fps)
    }

    static func describe(_ rows: [SubtitleSegment]) -> String {
        rows.map { row in
            let r = range(row)
            return "\(row.isGap ? "_" : row.text)[\(r.lowerBound),\(r.upperBound))"
        }.joined(separator: " ")
    }

    /// Structural rules that hold after any edit.
    static func structuralViolations(_ model: ContentViewModel) -> [String] {
        var out: [String] = []
        let rows = model.subtitles
        if Set(rows.map(\.id)).count != rows.count { out.append("duplicate_id") }
        for row in rows {
            let r = range(row)
            if r.upperBound <= r.lowerBound { out.append("empty_row") }
            if r.lowerBound < 0 { out.append("negative_start") }
        }
        let sorted = rows.sorted { $0.start < $1.start }
        if sorted.map(\.id) != rows.map(\.id) { out.append("unsorted") }
        for (a, b) in zip(sorted, sorted.dropFirst()) where range(a).upperBound > range(b).lowerBound {
            out.append(a.isGap || b.isGap ? "overlap_with_silence" : "overlap_between_subtitles")
        }
        let flagged = model.overlappingSubtitleIDs
        if !flagged.isEmpty {
            let names = model.timelineSubtitles.filter { flagged.contains($0.id) }.map { $0.isGap ? "_" : $0.text }
            // Two measurements separate the causes: the largest raw-seconds
            // overlap between neighbours, and what a cold rebuild of the same
            // rows reports.
            let ordered = model.subtitles.sorted { $0.start < $1.start }
            let rawOverlap = zip(ordered, ordered.dropFirst()).map { $0.end - $1.start }.max() ?? 0
            let cold = ContentViewModel(previewMode: false)
            cold.videoState = model.videoState
            cold.subtitles = model.subtitles
            let coldCount = cold.overlappingSubtitleIDs.count
            let pastEnd = ordered.contains { range($0).upperBound > totalFrames }
            let kind = pastEnd ? "past_video_end" : (coldCount == 0 ? "stale_after_edit" : (rawOverlap > 0 ? "real_overlap" : "other"))
            out.append("overlap_warning_\(kind)(\(names.joined(separator: "+")) raw=\(rawOverlap) cold=\(coldCount))")
        }
        return Array(Set(out)).sorted()
    }

    struct Tally {
        var cases = 0
        var changed = 0
        var allowedPastVideoEnd = 0
        var failures: [String] = []
        var kinds: [String: Int] = [:]

        mutating func record(_ label: String, _ violations: [String], after: String) {
            // Running past the end of the video is allowed and warned about;
            // it is counted, not failed.
            let pastEnd = violations.filter { $0.hasPrefix("overlap_warning_past_video_end") }
            allowedPastVideoEnd += pastEnd.count
            let violations = violations.filter { !$0.hasPrefix("overlap_warning_past_video_end") }
            guard !violations.isEmpty else { return }
            for kind in violations { kinds[String(kind.prefix(while: { $0 != "(" })), default: 0] += 1 }
            if failures.count < 40 {
                failures.append("\(label) -> \(violations.joined(separator: ",")) :: \(after)")
            }
        }

        var summary: String {
            "cases=\(cases) changed=\(changed) past_video_end_warned=\(allowedPastVideoEnd) violations=\(kinds.sorted { $0.key < $1.key })\n"
                + failures.joined(separator: "\n")
        }
    }

    /// Runs one edit on a fresh model, checks the structure, then checks undo.
    static func run(
        _ fixture: Fixture,
        label: String,
        tally: inout Tally,
        keepsRealRows: Bool = true,
        edit: (ContentViewModel) -> Void
    ) {
        let model = makeModel(fixture)
        let before = model.subtitles
        edit(model)
        tally.cases += 1
        let after = model.subtitles
        guard after != before else { return }
        tally.changed += 1
        var violations = structuralViolations(model)
        if keepsRealRows {
            let realBefore = before.filter { !$0.isGap }.map(\.id)
            let realAfter = after.filter { !$0.isGap }.map(\.id)
            if Set(realBefore) != Set(realAfter) { violations.append("real_row_lost_or_added") }
            let textBefore = Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0.text) })
            for row in after where !row.isGap {
                if let old = textBefore[row.id], old != row.text { violations.append("text_changed") }
            }
        }
        if model.canUndoSubtitleEdit {
            model.undoSubtitleEdit()
            if model.subtitles != before { violations.append("undo_does_not_restore(\(describe(model.subtitles)))") }
        } else {
            violations.append("no_undo_step")
        }
        tally.record("\(fixture.name) \(label)", Array(Set(violations)).sorted(), after: describe(after))
    }

    static func targets(around frame: Int) -> [Int] {
        let offsets = [-400, -200, -120, -60, -30, -10, -3, -1, 1, 3, 10, 30, 60, 120, 200, 400]
        return Array(Set(offsets.map { min(max(0, frame + $0), totalFrames) })).sorted()
    }

    static let behaviors: [(String, SubtitleBoundaryDragBehavior)] = [
        ("paired", .pairedBoundary),
        ("single", .singleEdge),
        ("singleMove", .singleEdgeMove),
        ("diamond", .diamondMove)
    ]

    static func speechBoundarySweep(_ behaviors: [(String, SubtitleBoundaryDragBehavior)]) -> Tally {
        var tally = Tally()
        for fixture in fixtures() {
            for row in fixture.rows where !row.isGap {
                for (edgeName, edge) in [("start", SubtitleBoundaryEdge.start), ("end", .end)] {
                    let origin = edge == .start ? range(row).lowerBound : range(row).upperBound
                    for (behaviorName, behavior) in behaviors {
                        for target in targets(around: origin) {
                            run(fixture, label: "\(behaviorName) \(row.text).\(edgeName) \(origin)->\(target)", tally: &tally) { model in
                                model.beginSubtitleBoundaryDrag(segmentID: row.id, edge: edge, behavior: behavior)
                                model.finishSubtitleBoundaryDrag(segmentID: row.id, edge: edge, behavior: behavior, targetFrame: target)
                            }
                        }
                    }
                }
            }
        }
        return tally
    }

    @Test func singleEdgeAndDiamondDragsOnSpeechRowsKeepTheDocumentWellFormed() {
        let tally = Self.speechBoundarySweep(Self.behaviors.filter { $0.0 != "paired" })
        print("SWEEP boundary_speech_single_diamond \(tally.summary)")
        #expect(tally.kinds.isEmpty, "\(tally.summary)")
        #expect(tally.changed > 100)
    }

    /// SEGEDT1130 R1: a paired boundary released far past its neighbour
    /// squeezes the following rows; stored silence rows must give way.
    @Test func pairedDragsOnSpeechRowsKeepTheDocumentWellFormed() {
        let tally = Self.speechBoundarySweep(Self.behaviors.filter { $0.0 == "paired" })
        print("SWEEP boundary_speech_paired \(tally.summary)")
        #expect(tally.kinds.isEmpty, "\(tally.summary)")
        #expect(tally.changed > 30)
    }

    @Test func boundaryDragOnSilenceRowsKeepsTheDocumentWellFormed() {
        var tally = Tally()
        let fixture = Self.fixtures()[0]
        for row in fixture.rows where row.isGap {
            for (edgeName, edge) in [("start", SubtitleBoundaryEdge.start), ("end", .end)] {
                let origin = edge == .start ? Self.range(row).lowerBound : Self.range(row).upperBound
                for (behaviorName, behavior) in Self.behaviors {
                    for target in Self.targets(around: origin) {
                        Self.run(fixture, label: "\(behaviorName) silence@\(Self.range(row).lowerBound).\(edgeName) \(origin)->\(target)", tally: &tally) { model in
                            model.beginSubtitleBoundaryDrag(segmentID: row.id, edge: edge, behavior: behavior)
                            model.finishSubtitleBoundaryDrag(segmentID: row.id, edge: edge, behavior: behavior, targetFrame: target)
                        }
                    }
                }
            }
        }
        print("SWEEP boundary_silence \(tally.summary)")
        // SEGEDT1130 R2: a silence row the ripple shrinks below 0.1 s is
        // removed, not padded back over the subtitle.
        #expect(tally.kinds.isEmpty, "\(tally.summary)")
    }

    @Test func segmentMoveKeepsTheDocumentWellFormed() {
        var tally = Tally()
        for fixture in Self.fixtures() {
            for row in fixture.rows where !row.isGap {
                let origin = Self.range(row).lowerBound
                for target in Self.targets(around: origin) {
                    Self.run(fixture, label: "move \(row.text) \(origin)->\(target)", tally: &tally) { model in
                        model.beginSubtitleSegmentMove(segmentID: row.id)
                        _ = model.finishSubtitleSegmentMove(segmentID: row.id, targetStartFrame: target)
                    }
                }
            }
        }
        print("SWEEP segment_move \(tally.summary)")
        #expect(tally.kinds.isEmpty, "\(tally.summary)")
        #expect(tally.changed > 20)
    }

    @Test func timeFieldEditKeepsTheDocumentWellFormed() {
        var tally = Tally()
        for fixture in Self.fixtures() {
            for row in fixture.rows where !row.isGap {
                let r = Self.range(row)
                for delta in [-60, -20, -5, 5, 20, 60] {
                    Self.run(fixture, label: "timing \(row.text) start\(delta)", tally: &tally) { model in
                        model.updateSubtitleTimingFrames(for: row.id, startFrame: max(0, r.lowerBound + delta), endFrame: r.upperBound)
                    }
                    Self.run(fixture, label: "timing \(row.text) end\(delta)", tally: &tally) { model in
                        model.updateSubtitleTimingFrames(for: row.id, startFrame: r.lowerBound, endFrame: r.upperBound + delta)
                    }
                    Self.run(fixture, label: "duration \(row.text) \(delta)", tally: &tally) { model in
                        _ = model.applySubtitleDurationWithRipple(
                            for: row.id,
                            newDuration: FrameClockSync.time(for: max(3, r.upperBound - r.lowerBound + delta), fps: Self.fps)
                        )
                    }
                }
            }
        }
        print("SWEEP time_field \(tally.summary)")
        // SEGEDT1130 R3: a typed time that reaches into another subtitle is
        // committed as typed and warned about (owner-visible warning); it must
        // never overlap a stored silence row or break the structure.
        let typedOverSubtitle = tally.failures.filter {
            $0.contains("overlap_between_subtitles")
        }
        let other = tally.failures.filter {
            !$0.contains("overlap_between_subtitles") || $0.contains("overlap_with_silence")
        }
        #expect(other.isEmpty, "\(other)")
        #expect(tally.kinds["overlap_with_silence"] == nil, "\(tally.summary)")
        #expect(typedOverSubtitle.count == 12, "\(tally.summary)")
        // The ripple duration edit itself must stay clean.
        let durationFailures = tally.failures.filter { $0.contains(" duration ") }
        #expect(durationFailures.isEmpty, "\(durationFailures)")
    }

    @Test func splitDeleteAndSilenceEditsKeepTheDocumentWellFormed() {
        var tally = Tally()
        for fixture in Self.fixtures() {
            let real = fixture.rows.filter { !$0.isGap }
            for row in real {
                let r = Self.range(row)
                for split in [r.lowerBound + 3, (r.lowerBound + r.upperBound) / 2, r.upperBound - 3] {
                    Self.run(fixture, label: "split \(row.text)@\(split)", tally: &tally, keepsRealRows: false) { model in
                        model.splitSubtitleSegment(segmentID: row.id, splitFrame: split, leftText: "L", rightText: "R")
                    }
                }
                Self.run(fixture, label: "delete \(row.text)", tally: &tally, keepsRealRows: false) { model in
                    model.deleteSubtitleRow(for: row.id)
                }
            }
            for silence in fixture.rows where silence.isGap {
                let at = Self.range(silence).lowerBound
                Self.run(fixture, label: "silence_delete@\(at)", tally: &tally) { model in
                    model.deleteSilenceSegment(silence)
                }
                Self.run(fixture, label: "silence_convert@\(at)", tally: &tally, keepsRealRows: false) { model in
                    _ = model.convertSilenceSegmentToSubtitle(silence, text: "New")
                }
                Self.run(fixture, label: "silence_add@\(at)", tally: &tally, keepsRealRows: false) { model in
                    _ = model.addSubtitleFromSilenceSegment(silence)
                }
            }
        }
        print("SWEEP split_delete_silence \(tally.summary)")
        #expect(tally.kinds.isEmpty, "\(tally.summary)")
        #expect(tally.changed > 10)
    }

    /// SEGEDT1130 R4: merging two subtitles across a stored silence row
    /// removes that row.
    @Test func mergeKeepsTheDocumentWellFormed() {
        var tally = Tally()
        for fixture in Self.fixtures() {
            let real = fixture.rows.filter { !$0.isGap }
            for (left, right) in zip(real, real.dropFirst()) {
                Self.run(fixture, label: "merge \(left.text)+\(right.text)", tally: &tally, keepsRealRows: false) { model in
                    model.mergeSubtitleSegments(leftSegmentID: left.id, rightSegmentID: right.id)
                }
            }
        }
        print("SWEEP merge \(tally.summary)")
        #expect(tally.kinds.isEmpty, "\(tally.summary)")
        #expect(tally.changed >= 6)
    }
}
