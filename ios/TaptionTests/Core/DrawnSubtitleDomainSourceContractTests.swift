import Foundation
import Testing

/// FEAT-027 4b-iii closed the export half of the subtitle domain on 2026-10-27:
/// the list an export writes is projected onto the drawn timeline, so a subtitle
/// hidden with its clip is no longer written at a time the composition has. The
/// same day the speech marks started being drawn from the drawn timeline, which
/// is what puts them under the footage they describe.
///
/// The projection itself is not re-tested here — `NLETimelineDisplayTests`
/// already pins every case of it. What this file guards is the seam, because the
/// seam has a trap that no behavioural test would catch:
///
/// one caller *writes the corrected list back over `subtitles`*
/// (`applyFrameQuantizationOverlapCorrectionIfNeeded`). If that caller used the
/// projecting accessor, the write-back would delete the rows a restore needs and
/// slide the survivors left. A hide would then become permanent the first time a
/// project loaded at a fractional fps — and the screen would look correct while
/// it happened, because the projected result is exactly what the drawing shows.
@Suite("Drawn subtitle domain source contract")
struct DrawnSubtitleDomainSourceContractTests {
    private static let importCorrection =
        "Taption/UI/Release/ContentViewModel+ImportCorrection.swift"

    @Test func theExportListIsProjectedAndTheStoredListIsNot() throws {
        let source = try EditorSourceContractReader.read(Self.importCorrection)

        let exportBody = try Self.body(
            of: "func correctedSubtitlesForCurrentFPS()",
            in: source
        )
        #expect(
            exportBody.contains("projectedSubtitles("),
            "the export accessor must project; otherwise a burned export writes stored times into a shorter composition"
        )

        let storedBody = try Self.body(
            of: "func correctedStoredSubtitlesForCurrentFPS()",
            in: source
        )
        #expect(
            !storedBody.contains("projectedSubtitles"),
            "the stored accessor must stay on stored time — it feeds a write-back"
        )
        #expect(!storedBody.contains("subtitlesOnDrawnTimeline"))
    }

    @Test func theWriteBackUsesTheStoredList() throws {
        let source = try EditorSourceContractReader.read(Self.importCorrection)
        let writeBack = try Self.body(
            of: "func applyFrameQuantizationOverlapCorrectionIfNeeded",
            in: source
        )

        #expect(writeBack.contains("let corrected = correctedStoredSubtitlesForCurrentFPS()"))
        #expect(
            !writeBack.contains("let corrected = correctedSubtitlesForCurrentFPS()"),
            "writing the projected list back over `subtitles` would make a hide permanent"
        )
        #expect(writeBack.contains("subtitles = corrected"))
    }

    /// The project file and the crash-recovery backup are written beside the
    /// stored clips, hidden ones included. Projecting their subtitles would drop
    /// a hidden clip's rows on disk and slide the rest under the wrong footage,
    /// and "restore clip" would bring the picture back without its captions.
    @Test func theProjectSaveAndTheBackupWriteTheStoredList() throws {
        let save = try EditorSourceContractReader.read("Taption/UI/Release/ContentViewModel+FCPXMLSave.swift")
        #expect(save.contains("let correctedSubtitles = correctedStoredSubtitlesForCurrentFPS()"))
        #expect(!save.contains("let correctedSubtitles = correctedSubtitlesForCurrentFPS()"))

        let backup = try EditorSourceContractReader.read("Taption/UI/Release/ContentViewModel+Autosave.swift")
        #expect(backup.contains("usesStoredTimeline: true"))
        #expect(!backup.contains("srtExportDocument.content"))

        let model = try EditorSourceContractReader.read("Taption/UI/Release/ContentViewModel.swift")
        let persisted = try Self.body(of: "private var exportedSubtitlesForPersistence", in: model)
        #expect(persisted.contains("correctedStoredSubtitlesForCurrentFPS()"))
    }

    /// The strip prefers the drawn transition snapshot over the stored one without
    /// checking revisions, so every writer of the stored snapshot must rebuild the
    /// drawn one too. Otherwise adding a dissolve to a project with a hidden clip
    /// falls back to stored geometry, and undo shows the previous dissolve.
    @Test func everyStoredTransitionSnapshotWriterRebuildsTheDrawnOne() throws {
        let model = try EditorSourceContractReader.read("Taption/UI/Release/ContentViewModel.swift")
        let transitions = try Self.body(of: "@Published var nleClipTransitions", in: model)
        #expect(transitions.contains("coordinator.drawnProjectionSnapshot ="))

        let coordinator = try EditorSourceContractReader.read(
            "Taption/UI/Release/Features/ClipTransition/NLEClipTransitionCoordinator.swift"
        )
        let details = try Self.body(of: "var nleClipTransitionDetailsByPair", in: coordinator)
        #expect(details.contains("coordinator.drawnProjectionSnapshot ="))
    }

    /// A future path that assigns the projecting list back over the stored one is
    /// the same bug in a new place, so the rule is enforced across the whole
    /// release surface rather than in the one file it was fixed in.
    @Test func noReleaseFileAssignsTheProjectedListOverTheStoredOne() throws {
        let releaseDirectory = Self.iosRoot
            .appendingPathComponent("Taption/UI/Release")
        let files = try FileManager.default
            .contentsOfDirectory(at: releaseDirectory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }

        #expect(files.count > 20, "the release surface should not have collapsed to a handful of files")

        var offenders: [String] = []
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
                // Assignment to the stored list, with the projecting accessor on
                // the same line. A read-only comparison or a log field is not an
                // assignment and is left alone.
                guard line.contains("subtitles = "),
                      line.contains("correctedSubtitlesForCurrentFPS") else { continue }
                offenders.append("\(file.lastPathComponent): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        #expect(offenders.isEmpty, "projected subtitles were assigned over the stored list: \(offenders)")
    }

    /// The speech marks are painted over the waveform, and the waveform is the
    /// composition's — drawn. The strip is the surface that paints them, so the
    /// guard reads the line that feeds it rather than the accessor alone: an
    /// accessor nobody calls is exactly the defect this pair of commits fixed for
    /// the export list.
    @Test func theStripPaintsDrawnSpeechMarks() throws {
        let source = try EditorSourceContractReader.read("Taption/ContentView.swift")
        #expect(
            source.contains("model.waveformSpeechRangesOnDrawnTimeline"),
            "the strip must paint the drawn marks; stored times point at footage a delete removed"
        )
    }

    /// The subtitle write-back trap, in the speech domain. Assigning the
    /// projected ranges back over `waveformSpeechRanges` would hand the cut
    /// engine, VAD and every clip remap a timeline whose hole has been closed —
    /// and the drawing would look right while it happened.
    @Test func noReleaseFileAssignsTheProjectedRangesOverTheStoredOnes() throws {
        let releaseDirectory = Self.iosRoot
            .appendingPathComponent("Taption/UI/Release")
        let files = try FileManager.default
            .contentsOfDirectory(at: releaseDirectory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }

        var offenders: [String] = []
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
                guard line.contains("waveformSpeechRanges = "),
                      line.contains("waveformSpeechRangesOnDrawnTimeline") else { continue }
                offenders.append("\(file.lastPathComponent): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        #expect(offenders.isEmpty, "projected speech ranges were assigned over the stored list: \(offenders)")
    }

    /// The rows the strip draws, and the index it hit-tests with, both have to be
    /// the drawn ones. A projection that nobody asks for draws nothing, which is
    /// the defect the export half found the hard way.
    @Test func theStripDrawsDrawnRowsAndHitTestsThem() throws {
        let source = try EditorSourceContractReader.read("Taption/ContentView.swift")
        #expect(
            source.contains("model.timelineSubtitlesOnDrawnTimeline"),
            "the strip must draw the drawn rows; stored times point at footage a delete removed"
        )
        #expect(
            source.contains("model.timelineSubtitleFrameIndexOnDrawnTimeline"),
            "the hit-test index must follow the drawing, or a tap lands on the row next to the one under the finger"
        )
    }

    /// Every strip gesture speaks drawn frames and every write is a stored frame,
    /// so each of the four entry points has to translate before it reads the
    /// document. This is a wiring guard: it fails if a future edit drops one, and
    /// the translation itself is pinned by
    /// `ContentViewModelTests+DrawnStripFrames.swift`.
    @Test func everyStripTimingEntryPointTranslates() throws {
        let source = try EditorSourceContractReader.read(
            "Taption/UX/Release/ContentViewModel+SubtitleDrag.swift"
        )
        let expectations = [
            ("func finishSubtitleBoundaryDrag(", "storedStripBoundaryFrame"),
            ("func finishSubtitleSegmentMove(", "storedStripStartFrame"),
            ("func finishSubtitleSelectionMove(", "storedStripSelectionStartFrame"),
        ]
        for (signature, translation) in expectations {
            let body = try Self.body(of: signature, in: source)
            #expect(
                body.contains(translation),
                "\(signature) must translate its target through \(translation)"
            )
        }
        let planBody = try Self.body(
            of: "func applySubtitleSegmentUXCommitPlan(",
            in: source
        )
        #expect(
            planBody.contains("timelineSubtitlesOnDrawnTimeline"),
            "the plan's source revision was hashed over the strip's list, so it must be compared against the same list"
        )
    }

    /// The two boundary-alignment gestures search stored rows with the playhead.
    ///
    /// They were written before there were two timelines, so they read
    /// `videoState.currentFrame` — which is drawn now — and searched a context
    /// built from `timelineSubtitles` with it. On a compressed timeline that picks
    /// the boundary nearest a frame number that means something else. The guard is
    /// on the *use*, not the declaration: `playheadFrame` may stay for the log.
    @Test func theBoundaryAlignmentGesturesSearchWithTheStoredPlayhead() throws {
        let source = try EditorSourceContractReader.read(
            "Taption/UX/Release/ContentViewModel+SubtitleDrag.swift"
        )
        let expectations: [(signature: String, searches: [String])] = [
            (
                "func handleTabShortcutPressed(",
                ["resolveTabTimingTarget(", "applyTabTimingSilenceBridgeIfNeeded(", "adjustSubtitleBoundary("]
            ),
            (
                "func handleTrackpadNearestSubtitleBoundaryPressed(",
                ["nearestTrackpadBoundaryTarget(", "adjustSubtitleBoundary("]
            ),
        ]
        for (signature, searches) in expectations {
            let body = try Self.body(of: signature, in: source)
            #expect(
                body.contains("let storedPlayheadFrame = self.storedPlayheadFrame"),
                "\(signature) must derive the stored playhead before it searches"
            )
            for search in searches {
                let call = try #require(
                    body.range(of: search),
                    "\(signature) no longer calls \(search); this guard needs a new anchor"
                )
                let tail = body[call.upperBound...].prefix(400)
                #expect(
                    tail.contains("storedPlayheadFrame"),
                    "\(signature) passes the drawn playhead to \(search)"
                )
            }
        }
    }

    // MARK: - Helpers

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    /// The text of one function, from its signature to the closing brace that
    /// sits at the enclosing extension's indentation.
    private static func body(of signature: String, in source: String) throws -> String {
        let start = try #require(
            source.range(of: signature),
            "\(signature) is gone; this guard needs a new anchor"
        )
        let rest = source[start.lowerBound...]
        guard let end = rest.range(of: "\n    }") else {
            return String(rest)
        }
        return String(rest[..<end.upperBound])
    }
}
