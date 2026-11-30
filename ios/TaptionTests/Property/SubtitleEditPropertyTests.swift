import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// PROPTS1130: seeded generator. Every failure prints its seed, so a
/// counterexample replays exactly.
struct PropertySeededGenerator: RandomNumberGenerator {
    var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// PROPTS1130: a random subtitle document on the frame grid.
struct PropertyDocument {
    let fps: Double
    let totalFrames: Int
    let rows: [SubtitleSegment]

    static func row(_ index: Int, _ start: Int, _ end: Int, _ text: String, gap: Bool, fps: Double) -> SubtitleSegment {
        SubtitleSegment(
            index: index,
            start: FrameClockSync.time(for: start, fps: fps),
            end: FrameClockSync.time(for: end, fps: fps),
            text: text,
            isGap: gap,
            source: gap ? "WhisperKit Progressive Silence" : "WhisperKit Progressive"
        )
    }

    static func comfortFrames(_ fps: Double) -> Int {
        max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .ceil))
    }

    /// Speech rows in start order, never overlapping. With `storedSilence`
    /// every hole longer than the 0.1 s clamp carries a stored silence row,
    /// the shape speech recognition writes.
    static func random(
        using rng: inout PropertySeededGenerator,
        fpsChoices: [Double],
        storedSilence: Bool,
        speechRows: ClosedRange<Int> = 2...9
    ) -> PropertyDocument {
        let fps = fpsChoices.randomElement(using: &rng) ?? 30
        let comfort = comfortFrames(fps)
        var rows: [SubtitleSegment] = []
        var frame = Int.random(in: 0...24, using: &rng)
        if storedSilence, frame > comfort {
            rows.append(row(rows.count + 1, 0, frame, "", gap: true, fps: fps))
        }
        let count = Int.random(in: speechRows, using: &rng)
        for position in 0..<count {
            let length = Int.random(in: (comfort + 2)...240, using: &rng)
            rows.append(row(rows.count + 1, frame, frame + length, "S\(position)", gap: false, fps: fps))
            frame += length
            guard position + 1 < count, Bool.random(using: &rng) else { continue }
            let hole = Int.random(in: 1...200, using: &rng)
            if storedSilence, hole > comfort {
                rows.append(row(rows.count + 1, frame, frame + hole, "", gap: true, fps: fps))
            }
            frame += hole
        }
        return PropertyDocument(
            fps: fps,
            totalFrames: frame + Int.random(in: 0...60, using: &rng),
            rows: rows
        )
    }

    func range(_ row: SubtitleSegment) -> ClosedRange<Int> {
        FrameClockSync.segmentFrameRange(for: row, fps: fps)
    }

    func describe(_ rows: [SubtitleSegment]) -> String {
        rows.map { row in
            let r = range(row)
            return "\(row.isGap ? "_" : row.text)[\(r.lowerBound),\(r.upperBound))"
        }.joined(separator: " ")
    }

    @MainActor
    func makeModel() -> ContentViewModel {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: Double(totalFrames) / fps,
            currentFrame: 0,
            totalFrames: totalFrames,
            fps: fps,
            resolution: .zero,
            sourceName: "property.mp4"
        )
        model.subtitles = rows
        return model
    }
}

/// PROPTS1130: the SEGEDT1130 fixed grid, generalized. Random documents,
/// random SEQUENCES of edits; after every edit the document must stay well
/// formed, and the whole sequence must unwind through undo and replay through
/// redo exactly.
@MainActor
@Suite struct SubtitleEditSequencePropertyTests {
    struct Outcome {
        var documents = 0
        var edits = 0
        var changed = 0
        var pastVideoEnd = 0
        var kinds: [String: Int] = [:]
        var failures: [String] = []

        mutating func fail(_ seed: UInt64, _ doc: PropertyDocument, _ log: [String], _ violations: [String], after: String) {
            for kind in violations { kinds[String(kind.prefix(while: { $0 != "(" })), default: 0] += 1 }
            guard failures.count < 12 else { return }
            failures.append(
                "seed=\(seed) fps=\(doc.fps) total=\(doc.totalFrames)\n  doc: \(doc.describe(doc.rows))\n  ops: \(log.joined(separator: " | "))\n  -> \(violations.joined(separator: ",")) :: \(after)"
            )
        }

        var summary: String {
            "documents=\(documents) edits=\(edits) changed=\(changed) past_video_end=\(pastVideoEnd) violations=\(kinds.sorted { $0.key < $1.key })\n"
                + failures.joined(separator: "\n")
        }
    }

    static let behaviors: [(String, SubtitleBoundaryDragBehavior)] = [
        ("paired", .pairedBoundary),
        ("single", .singleEdge),
        ("singleMove", .singleEdgeMove),
        ("diamond", .diamondMove)
    ]

    static func structuralViolations(_ model: ContentViewModel, _ doc: PropertyDocument) -> (violations: [String], pastEnd: Bool) {
        var out: [String] = []
        let rows = model.subtitles
        if Set(rows.map(\.id)).count != rows.count { out.append("duplicate_id") }
        for row in rows {
            let r = doc.range(row)
            if r.upperBound <= r.lowerBound { out.append("empty_row") }
            if r.lowerBound < 0 { out.append("negative_start") }
            if !row.start.isFinite || !row.end.isFinite { out.append("non_finite") }
        }
        let sorted = rows.sorted { $0.start < $1.start }
        if sorted.map(\.id) != rows.map(\.id) { out.append("unsorted") }
        for (a, b) in zip(sorted, sorted.dropFirst()) where doc.range(a).upperBound > doc.range(b).lowerBound {
            out.append(a.isGap || b.isGap ? "overlap_with_silence" : "overlap_between_subtitles")
        }
        let pastEnd = rows.contains { doc.range($0).upperBound > doc.totalFrames }
        if !model.overlappingSubtitleIDs.isEmpty, !pastEnd {
            let cold = ContentViewModel(previewMode: false)
            cold.videoState = model.videoState
            cold.subtitles = model.subtitles
            out.append(cold.overlappingSubtitleIDs.isEmpty ? "overlap_warning_stale" : "overlap_warning_real")
        }
        return (Array(Set(out)).sorted(), pastEnd)
    }

    /// Picks and runs one random edit. Returns its label and whether the edit
    /// is one that must keep every speech row and its text.
    static func randomEdit(
        _ model: ContentViewModel,
        _ doc: PropertyDocument,
        using rng: inout PropertySeededGenerator,
        selectionMoves: Bool = false
    ) -> (label: String, keepsRealRows: Bool)? {
        let rows = model.subtitles
        let speech = rows.filter { !$0.isGap }
        let silence = rows.filter(\.isGap)
        guard !speech.isEmpty else { return nil }
        let offsets = [-400, -200, -120, -60, -30, -10, -3, -1, 1, 3, 10, 30, 60, 120, 200, 400]
        func target(_ origin: Int) -> Int {
            min(max(0, origin + (offsets.randomElement(using: &rng) ?? 1)), doc.totalFrames)
        }
        switch Int.random(in: 0..<(selectionMoves ? 16 : 10), using: &rng) {
        case 10...:
            // A range selection made the way the long-press drag makes it,
            // then moved as one block.
            let anchor = speech.randomElement(using: &rng)!
            let far = Int.random(in: 0...doc.totalFrames, using: &rng)
            guard let selection = SubtitleSegmentSelectionActionState.resolve(
                from: rows,
                anchorSegmentID: anchor.id,
                translationX: far >= doc.range(anchor).lowerBound ? 80 : -80,
                targetFrame: far,
                fps: doc.fps
            ) else { return ("selection_skipped", true) }
            let to = target(selection.startFrame)
            model.beginSubtitleSelectionMove(selection)
            model.finishSubtitleSelectionMove(selection, targetStartFrame: to)
            return ("selection_move \(selection.selectionCount) rows [\(selection.startFrame),\(selection.endFrame)) ->\(to)", true)
        case 0, 1, 2:
            let onSilence = !silence.isEmpty && Int.random(in: 0..<4, using: &rng) == 0
            let row = (onSilence ? silence : speech).randomElement(using: &rng)!
            let edge: SubtitleBoundaryEdge = Bool.random(using: &rng) ? .start : .end
            let (name, behavior) = behaviors.randomElement(using: &rng)!
            let r = doc.range(row)
            let origin = edge == .start ? r.lowerBound : r.upperBound
            let to = target(origin)
            model.beginSubtitleBoundaryDrag(segmentID: row.id, edge: edge, behavior: behavior)
            model.finishSubtitleBoundaryDrag(segmentID: row.id, edge: edge, behavior: behavior, targetFrame: to)
            return ("\(name) \(row.isGap ? "_@\(r.lowerBound)" : row.text).\(edge == .start ? "start" : "end") \(origin)->\(to)", true)
        case 3, 4:
            let row = speech.randomElement(using: &rng)!
            let origin = doc.range(row).lowerBound
            let to = target(origin)
            model.beginSubtitleSegmentMove(segmentID: row.id)
            _ = model.finishSubtitleSegmentMove(segmentID: row.id, targetStartFrame: to)
            return ("move \(row.text) \(origin)->\(to)", true)
        case 5:
            let row = speech.randomElement(using: &rng)!
            let r = doc.range(row)
            let delta = [-60, -20, -5, 5, 20, 60].randomElement(using: &rng)!
            _ = model.applySubtitleDurationWithRipple(
                for: row.id,
                newDuration: FrameClockSync.time(for: max(3, r.upperBound - r.lowerBound + delta), fps: doc.fps)
            )
            return ("duration \(row.text) \(delta)", true)
        case 6:
            let row = speech.randomElement(using: &rng)!
            let r = doc.range(row)
            guard r.upperBound - r.lowerBound >= 8 else { return ("split_skipped", true) }
            let at = Int.random(in: (r.lowerBound + 3)...(r.upperBound - 3), using: &rng)
            model.splitSubtitleSegment(segmentID: row.id, splitFrame: at, leftText: "\(row.text)l", rightText: "\(row.text)r")
            return ("split \(row.text)@\(at)", false)
        case 7:
            guard speech.count > 2 else { return ("delete_skipped", true) }
            let row = speech.randomElement(using: &rng)!
            model.deleteSubtitleRow(for: row.id)
            return ("delete \(row.text)", false)
        case 8:
            guard speech.count > 2 else { return ("merge_skipped", true) }
            let at = Int.random(in: 0..<(speech.count - 1), using: &rng)
            model.mergeSubtitleSegments(leftSegmentID: speech[at].id, rightSegmentID: speech[at + 1].id)
            return ("merge \(speech[at].text)+\(speech[at + 1].text)", false)
        default:
            guard let row = silence.randomElement(using: &rng) else { return ("silence_skipped", true) }
            let at = doc.range(row).lowerBound
            switch Int.random(in: 0..<3, using: &rng) {
            case 0:
                model.deleteSilenceSegment(row)
                return ("silence_delete@\(at)", true)
            case 1:
                _ = model.convertSilenceSegmentToSubtitle(row, text: "N\(at)")
                return ("silence_convert@\(at)", false)
            default:
                _ = model.addSubtitleFromSilenceSegment(row)
                return ("silence_add@\(at)", false)
            }
        }
    }

    static func runSequences(
        seeds: Range<UInt64>,
        fpsChoices: [Double],
        steps: Int,
        selectionMoves: Bool = false
    ) -> Outcome {
        var outcome = Outcome()
        for seed in seeds {
            var rng = PropertySeededGenerator(seed: seed)
            let doc = PropertyDocument.random(
                using: &rng,
                fpsChoices: fpsChoices,
                storedSilence: seed % 2 == 0
            )
            let model = doc.makeModel()
            outcome.documents += 1
            var log: [String] = []
            var history: [[SubtitleSegment]] = []
            var failed = false
            for _ in 0..<steps {
                let before = model.subtitles
                guard let edit = randomEdit(model, doc, using: &rng, selectionMoves: selectionMoves) else { break }
                outcome.edits += 1
                log.append(edit.label)
                let after = model.subtitles
                guard after != before else { continue }
                outcome.changed += 1
                history.append(before)
                var (violations, pastEnd) = structuralViolations(model, doc)
                if pastEnd { outcome.pastVideoEnd += 1 }
                if edit.keepsRealRows {
                    if Set(before.filter { !$0.isGap }.map(\.id)) != Set(after.filter { !$0.isGap }.map(\.id)) {
                        violations.append("real_row_lost_or_added")
                    }
                    let textBefore = Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0.text) })
                    if after.contains(where: { !$0.isGap && textBefore[$0.id] != nil && textBefore[$0.id] != $0.text }) {
                        violations.append("text_changed")
                    }
                }
                if !model.canUndoSubtitleEdit { violations.append("no_undo_step") }
                if !violations.isEmpty {
                    outcome.fail(seed, doc, log, violations, after: doc.describe(after))
                    failed = true
                    break
                }
            }
            guard !failed else { continue }
            // The whole sequence unwinds one step per edit, then replays.
            let final = model.subtitles
            var forward: [[SubtitleSegment]] = [final]
            var unwind: [String] = []
            for (depth, snapshot) in history.enumerated().reversed() {
                guard model.canUndoSubtitleEdit else {
                    unwind.append("undo_unavailable(step \(depth))")
                    break
                }
                model.undoSubtitleEdit()
                if model.subtitles != snapshot {
                    unwind.append("undo_does_not_restore(step \(depth): \(doc.describe(model.subtitles)))")
                    break
                }
                forward.append(snapshot)
            }
            if unwind.isEmpty {
                for (depth, snapshot) in forward.dropLast().reversed().enumerated() {
                    guard model.canRedoSubtitleEdit else {
                        unwind.append("redo_unavailable(step \(depth))")
                        break
                    }
                    model.redoSubtitleEdit()
                    if model.subtitles != snapshot {
                        unwind.append("redo_does_not_replay(step \(depth): \(doc.describe(model.subtitles)))")
                        break
                    }
                }
            }
            if !unwind.isEmpty {
                outcome.fail(seed, doc, log, unwind, after: doc.describe(final))
            }
        }
        return outcome
    }

    @Test func randomEditSequencesOnWholeFrameRatesStayWellFormedAndUnwind() {
        let outcome = Self.runSequences(seeds: 0..<1_500, fpsChoices: [24, 25, 30, 50, 60], steps: 8)
        print("PROPERTY edit_sequences_integer_fps \(outcome.summary)")
        #expect(outcome.kinds.isEmpty, "\(outcome.summary)")
        #expect(outcome.changed > 600)
    }

    @Test func randomEditSequencesOnBroadcastFrameRatesStayWellFormedAndUnwind() {
        let outcome = Self.runSequences(
            seeds: 10_000..<11_000,
            fpsChoices: [24000.0 / 1001.0, 30000.0 / 1001.0, 60000.0 / 1001.0],
            steps: 8
        )
        print("PROPERTY edit_sequences_broadcast_fps \(outcome.summary)")
        #expect(outcome.kinds.isEmpty, "\(outcome.summary)")
        #expect(outcome.changed > 400)
    }

    /// The same sequences with multi-row selection moves mixed in. Separate
    /// seeds, so the two searches above keep replaying the same edits.
    @Test func randomEditSequencesWithSelectionMovesStayWellFormedAndUnwind() {
        let outcome = Self.runSequences(
            seeds: 20_000..<21_500,
            fpsChoices: [24, 25, 30, 50, 60, 30000.0 / 1001.0, 60000.0 / 1001.0],
            steps: 8,
            selectionMoves: true
        )
        print("PROPERTY edit_sequences_selection_move \(outcome.summary)")
        #expect(outcome.kinds.isEmpty, "\(outcome.summary)")
        #expect(outcome.changed > 600)
    }
}

/// PROPTS1130: the damage scan and its repair, DMGREP1130 and the frame-143
/// history, as properties over random documents.
@Suite struct SubtitleDamageScanPropertyTests {
    typealias Policy = SubtitleDamageScanPolicy

    static func frames(_ row: SubtitleSegment, _ fps: Double) -> (Int, Int) {
        (
            FrameClockSync.frame(for: row.start, fps: fps, mode: .nearest),
            FrameClockSync.frame(for: row.end, fps: fps, mode: .nearest)
        )
    }

    /// A healthy document is never reported as broken in structure.
    @Test func healthyDocumentsCarryNoStructuralFinding() {
        var bad: [String] = []
        for seed in UInt64(0)..<2_000 {
            var rng = PropertySeededGenerator(seed: seed)
            let doc = PropertyDocument.random(
                using: &rng,
                fpsChoices: [24, 25, 30, 60, 24000.0 / 1001.0, 30000.0 / 1001.0, 60000.0 / 1001.0],
                storedSilence: seed % 2 == 0,
                speechRows: 2...40
            )
            let report = Policy.scan(segments: doc.rows, fps: doc.fps)
            let structural = report.findings.filter { $0.kind != .collapsedWithHole }
            if !structural.isEmpty || report.reordersByStartFrame {
                bad.append("seed=\(seed) fps=\(doc.fps) \(structural.map(\.kind.rawValue)) :: \(doc.describe(doc.rows))")
            }
        }
        #expect(bad.isEmpty, "\(bad.prefix(5).joined(separator: "\n"))")
    }

    /// Raw rewrite of a row's seconds, the way a legacy file could carry them.
    static func retimed(_ row: SubtitleSegment, start: TimeInterval, end: TimeInterval) -> SubtitleSegment {
        SubtitleSegment(
            id: row.id, index: row.index, start: start, end: end, text: row.text,
            isGap: row.isGap, source: row.source
        )
    }

    /// Injects overlaps, swapped boundaries, zero-length rows and order
    /// inversions into a healthy document.
    static func damaged(_ doc: PropertyDocument, using rng: inout PropertySeededGenerator) -> [SubtitleSegment] {
        var rows = doc.rows
        let hits = Int.random(in: 1...2, using: &rng)
        for _ in 0..<hits {
            let at = Int.random(in: 0..<rows.count, using: &rng)
            let (start, end) = frames(rows[at], doc.fps)
            switch Int.random(in: 0..<4, using: &rng) {
            case 0:
                let reach = Int.random(in: 1...300, using: &rng)
                rows[at] = rows[at].updatingTiming(startFrame: start, endFrame: end + reach, fps: doc.fps)
            case 1:
                rows[at] = retimed(rows[at], start: rows[at].end, end: rows[at].start)
            case 2:
                rows[at] = retimed(rows[at], start: rows[at].start, end: rows[at].start)
            default:
                let other = Int.random(in: 0..<rows.count, using: &rng)
                rows.swapAt(at, other)
            }
        }
        return rows
    }

    /// The repair never loses, adds or rewrites a row; every row it moves ends
    /// up with a positive length; it never makes the structure worse; and
    /// repeating it settles.
    @Test func repairKeepsEveryRowAndSettles() {
        var bad: [String] = []
        var repaired = 0
        for seed in UInt64(0)..<3_000 {
            var rng = PropertySeededGenerator(seed: seed)
            let doc = PropertyDocument.random(
                using: &rng,
                fpsChoices: [24, 25, 30, 60, 30000.0 / 1001.0],
                storedSilence: seed % 2 == 0,
                speechRows: 8...30
            )
            let input = Self.damaged(doc, using: &rng)
            let report = Policy.scan(segments: input, fps: doc.fps)
            let plan = Policy.repairPlan(for: report)
            guard !plan.isEmpty else { continue }
            repaired += 1
            let output = Policy.applyingRepair(plan, to: input)
            var problems: [String] = []
            if output.count != input.count { problems.append("row_count") }
            if Set(output.map(\.id)) != Set(input.map(\.id)) { problems.append("ids") }
            let byID = Dictionary(uniqueKeysWithValues: input.map { ($0.id, $0) })
            for row in output {
                guard let old = byID[row.id] else { continue }
                if old.text != row.text || old.isGap != row.isGap { problems.append("content_changed") }
                if plan.adjustments[row.id] != nil {
                    let (s, e) = Self.frames(row, doc.fps)
                    if row.isGap ? e < s : e <= s { problems.append("repaired_row_not_positive") }
                    if s < 0 { problems.append("repaired_row_negative_start") }
                }
            }
            func structuralCount(_ r: Policy.Report) -> Int {
                r.findingCount(of: .invertedBoundary) + r.findingCount(of: .excessiveOverlap)
                    + r.findingCount(of: .startOrderInversion)
            }
            let second = Policy.scan(segments: output, fps: doc.fps)
            if structuralCount(second) > structuralCount(report) { problems.append("repair_made_structure_worse") }
            // Repeating the offered repair must reach a fixed point.
            var current = output
            var settled = false
            for _ in 0..<4 {
                let next = Policy.repairPlan(for: Policy.scan(segments: current, fps: doc.fps))
                if next.isEmpty || Policy.applyingRepair(next, to: current) == current {
                    settled = true
                    break
                }
                current = Policy.applyingRepair(next, to: current)
            }
            if !settled { problems.append("repair_does_not_settle") }
            if !problems.isEmpty {
                bad.append("seed=\(seed) fps=\(doc.fps) \(Array(Set(problems)).sorted()) :: in \(doc.describe(input)) :: out \(doc.describe(output))")
            }
        }
        print("PROPERTY damage_repair repaired=\(repaired) bad=\(bad.count)")
        #expect(bad.isEmpty, "\(bad.prefix(5).joined(separator: "\n"))")
        #expect(repaired > 500)
    }

    /// The scan is a pure function of the rows: same rows, same report.
    @Test func scanIsDeterministic() {
        for seed in UInt64(0)..<300 {
            var rng = PropertySeededGenerator(seed: seed)
            let doc = PropertyDocument.random(using: &rng, fpsChoices: [30, 60], storedSilence: true, speechRows: 8...30)
            let input = Self.damaged(doc, using: &rng)
            #expect(Policy.scan(segments: input, fps: doc.fps) == Policy.scan(segments: input, fps: doc.fps))
        }
    }
}

/// PROPTS1130: finite rules checked over their whole domain. Where the domain
/// is finite this is a proof by enumeration, not a sample.
@Suite struct FiniteDomainPolicyProofTests {
    /// DMGREP1130: editor input is blocked exactly when at least one modal
    /// surface is up. All 128 input combinations.
    @Test func editorModalBlockIsTheDisjunctionOfEverySurface() {
        let paths: [WritableKeyPath<EditorModalInputBlockPolicy.Inputs, Bool>] = [
            \.isHelpPresented, \.hasSRTDocumentPreview, \.isQueueImportMenuPresented,
            \.isQueueSourceMenuPresented, \.isQueueOutputMenuPresented,
            \.isPickingQueueOutputFolder, \.hasSubtitleDamageRepairPrompt
        ]
        for mask in 0..<(1 << paths.count) {
            var inputs = EditorModalInputBlockPolicy.Inputs()
            for (bit, path) in paths.enumerated() { inputs[keyPath: path] = mask & (1 << bit) != 0 }
            #expect(EditorModalInputBlockPolicy.isBlocked(inputs) == (mask != 0), "mask=\(mask)")
        }
    }

    /// WAVJMP1129: the clip body's Button action never seeks to the clip
    /// start while a body pan is active or inside its release window.
    @Test func clipBodyButtonNeverSeeksDuringOrRightAfterABodyPan() {
        let window = NLEClipBodyButtonActionPolicy.panReleaseWindow
        var rng = PropertySeededGenerator(seed: 7)
        for _ in 0..<20_000 {
            let ended = Double.random(in: 0...10_000, using: &rng)
            let elapsed = Double.random(in: -2...3, using: &rng)
            let now = ended + elapsed
            #expect(!NLEClipBodyButtonActionPolicy.runsClipStartSeek(
                isBodyPanActive: true, lastBodyPanEndedAt: Bool.random(using: &rng) ? ended : nil, now: now
            ))
            let runs = NLEClipBodyButtonActionPolicy.runsClipStartSeek(
                isBodyPanActive: false, lastBodyPanEndedAt: ended, now: now
            )
            let measured = now - ended
            #expect(runs == (measured < 0 || measured > window), "ended=\(ended) now=\(now)")
        }
        #expect(NLEClipBodyButtonActionPolicy.runsClipStartSeek(isBodyPanActive: false, lastBodyPanEndedAt: nil, now: 0))
    }

    /// PLAYRT1129: a slide never leaves the band its button chose, moves the
    /// same way as the finger, and a second tap on the same button is 1x.
    @Test func playbackRateStaysInItsBandAndFollowsTheSlide() {
        let all = PlaybackRatePolicy.fasterSteps + PlaybackRatePolicy.slowerSteps
        for anchor in all {
            let direction = PlaybackRatePolicy.direction(of: anchor)!
            let band = PlaybackRatePolicy.steps(for: direction)
            var previous = -Float.infinity
            for translation in stride(from: CGFloat(-2_000), through: 2_000, by: 0.5) {
                let rate = PlaybackRatePolicy.rate(afterSliding: translation, from: anchor)
                #expect(band.contains(rate), "anchor=\(anchor) t=\(translation) rate=\(rate)")
                #expect(rate >= previous, "anchor=\(anchor) t=\(translation)")
                previous = rate
            }
            #expect(PlaybackRatePolicy.rate(afterSliding: 0, from: anchor) == anchor)
            #expect(PlaybackRatePolicy.rateAfterTapping(direction, current: anchor) == PlaybackRatePolicy.normalRate)
        }
        for direction in [PlaybackRateDirection.faster, .slower] {
            let first = PlaybackRatePolicy.rateAfterTapping(direction, current: PlaybackRatePolicy.normalRate)
            #expect(PlaybackRatePolicy.direction(of: first) == direction)
            #expect(PlaybackRatePolicy.rateAfterTapping(direction, current: first) == PlaybackRatePolicy.normalRate)
        }
        for translation in stride(from: CGFloat(-500), through: 500, by: 7) {
            #expect(PlaybackRatePolicy.rate(afterSliding: translation, from: 1) == 1)
        }
    }

    static let frameRates: [Double] = [
        24000.0 / 1001.0, 24, 25, 30000.0 / 1001.0, 30, 50, 60000.0 / 1001.0, 60, 120
    ]

    /// Frame -> seconds -> frame is the identity for every frame of a
    /// four-hour project at every supported rate, in every rounding mode.
    /// The frame-143 class of bug starts where this fails.
    @Test func frameToTimeToFrameIsTheIdentityForFourHours() {
        var failures: [String] = []
        for fps in Self.frameRates {
            let last = Int(4 * 3600 * fps)
            var nearest = 0, floor = 0, ceil = 0
            var firstBad: Int?
            for frame in 0...last {
                let time = FrameClockSync.time(for: frame, fps: fps)
                if FrameClockSync.frame(for: time, fps: fps, mode: .nearest) != frame { nearest += 1; firstBad = firstBad ?? frame }
                if FrameClockSync.frame(for: time, fps: fps, mode: .floor) != frame { floor += 1; firstBad = firstBad ?? frame }
                if FrameClockSync.frame(for: time, fps: fps, mode: .ceil) != frame { ceil += 1; firstBad = firstBad ?? frame }
            }
            if nearest + floor + ceil > 0 {
                failures.append("fps=\(fps) frames=\(last + 1) nearest=\(nearest) floor=\(floor) ceil=\(ceil) first=\(firstBad ?? -1)")
            }
        }
        print("PROPERTY frame_round_trip failures=\(failures)")
        #expect(failures.isEmpty, "\(failures.joined(separator: "\n"))")
    }

    /// A row written from frames reads back as exactly those frames.
    @Test func aRowWrittenFromFramesReadsBackAsThoseFrames() {
        var failures: [String] = []
        var rng = PropertySeededGenerator(seed: 11)
        for _ in 0..<200_000 {
            let fps = Self.frameRates.randomElement(using: &rng)!
            let start = Int.random(in: 0...1_500_000, using: &rng)
            let end = start + Int.random(in: 1...5_000, using: &rng)
            let row = PropertyDocument.row(1, start, end, "x", gap: false, fps: fps)
            let range = FrameClockSync.segmentFrameRange(for: row, fps: fps)
            if range != start...end, failures.count < 5 { failures.append("fps=\(fps) \(start)...\(end) -> \(range)") }
        }
        #expect(failures.isEmpty, "\(failures.joined(separator: "\n"))")
    }
}

/// PROPTS1130: how the cost of one edit grows with the number of rows.
/// Prints measurements; the assertion only guards against quadratic growth.
@MainActor
@Suite struct SubtitleEditScalingMeasurementTests {
    static func document(rows count: Int) -> PropertyDocument {
        let fps = 30.0
        var rows: [SubtitleSegment] = []
        var frame = 0
        for position in 0..<count {
            rows.append(PropertyDocument.row(rows.count + 1, frame, frame + 60, "S\(position)", gap: false, fps: fps))
            frame += 60
            if position % 3 == 0 {
                rows.append(PropertyDocument.row(rows.count + 1, frame, frame + 30, "", gap: true, fps: fps))
                frame += 30
            }
        }
        return PropertyDocument(fps: fps, totalFrames: frame, rows: rows)
    }

    static func milliseconds(_ body: () -> Void) -> Double {
        let clock = ContinuousClock()
        var best = Double.infinity
        for _ in 0..<3 {
            let elapsed = clock.measure(body)
            let ms = Double(elapsed.components.seconds) * 1_000 + Double(elapsed.components.attoseconds) / 1e15
            best = min(best, ms)
        }
        return best
    }

    @Test func oneEditCostGrowsNoWorseThanLinearlyWithRowCount() {
        var table: [String: [Int: Double]] = [:]
        let sizes = [500, 2_000, 8_000]
        for size in sizes {
            let doc = Self.document(rows: size)
            let speech = doc.rows.filter { !$0.isGap }
            let middle = speech[speech.count / 2]
            let end = doc.range(middle).upperBound
            table["scan", default: [:]][size] = Self.milliseconds {
                _ = SubtitleDamageScanPolicy.scan(segments: doc.rows, fps: doc.fps)
            }
            table["open_and_derive", default: [:]][size] = Self.milliseconds {
                let model = doc.makeModel()
                _ = model.timelineSubtitles
                _ = model.overlappingSubtitleIDs
            }
            let model = doc.makeModel()
            _ = model.timelineSubtitles
            var flip = false
            table["boundary_commit_and_derive", default: [:]][size] = Self.milliseconds {
                flip.toggle()
                model.beginSubtitleBoundaryDrag(segmentID: middle.id, edge: .end, behavior: .singleEdge)
                model.finishSubtitleBoundaryDrag(
                    segmentID: middle.id, edge: .end, behavior: .singleEdge, targetFrame: end - (flip ? 5 : 9)
                )
                _ = model.timelineSubtitles
                _ = model.overlappingSubtitleIDs
            }
            table["undo_and_derive", default: [:]][size] = Self.milliseconds {
                model.undoSubtitleEdit()
                _ = model.timelineSubtitles
            }
        }
        for (name, row) in table.sorted(by: { $0.key < $1.key }) {
            let cells = sizes.map { "n=\($0): \(String(format: "%.2f", row[$0] ?? -1)) ms" }.joined(separator: "  ")
            let growth = (row[8_000] ?? 0) / max(0.001, row[500] ?? 0.001)
            print("PERF \(name)  \(cells)  growth_16x_rows=\(String(format: "%.1f", growth))x")
            // 16x the rows: linear is 16x, quadratic is 256x.
            #expect(growth < 64, "\(name) grows \(growth)x for 16x rows")
        }
    }
}
