import Foundation
import Testing
@testable import Taption

/// Ingest builders and the owner's file-priority rule:
/// "파일 자막 우선 — 파일이 있는 구간은 그것이 raw의 진실. 자동자막은 파일이
/// 덮지 않은 구간만 채움."
struct NLESourceSubtitleIngestTests {
    private static let fps: Double = 30
    private static let mediaFrameCount = 900

    private static func entry(
        id: UUID = UUID(),
        _ startFrame: Int,
        _ endFrame: Int,
        _ text: String,
        origin: NLESourceSubtitleOrigin = .automaticRecognition
    ) -> NLESourceSubtitleEntry {
        NLESourceSubtitleEntry(
            id: id,
            startFrame: startFrame,
            endFrame: endFrame,
            text: text,
            origin: origin
        )
    }

    private static func segment(
        id: UUID = UUID(),
        index: Int,
        start: TimeInterval,
        end: TimeInterval,
        text: String,
        isGap: Bool = false
    ) -> SubtitleSegment {
        SubtitleSegment(id: id, index: index, start: start, end: end, text: text, isGap: isGap)
    }

    // MARK: - Imported file domain

    @Test("An imported file becomes source-frame entries covering exactly its caption ranges")
    func importedFileDomainCoversCaptionRangesOnly() throws {
        let firstID = UUID()
        let secondID = UUID()
        let domain = try #require(
            NLESourceSubtitleIngest.importedFileDomain(
                segments: [
                    Self.segment(id: firstID, index: 1, start: 1, end: 2, text: "하나"),
                    Self.segment(index: 2, start: 2, end: 4, text: "", isGap: true),
                    Self.segment(id: secondID, index: 3, start: 10, end: 12, text: "둘")
                ],
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount
            )
        )
        // Gap rows are never captions; real rows quantize onto the source grid.
        #expect(domain.entries.count == 2)
        #expect(domain.entries[0].id == firstID)
        #expect(domain.entries[0].frameRange == 30..<60)
        #expect(domain.entries[1].id == secondID)
        #expect(domain.entries[1].frameRange == 300..<360)
        #expect(domain.entries.allSatisfy { $0.origin == .importedFile })
        // Coverage is the union of caption ranges — the media the file never
        // captioned stays "not yet recognized", which is exactly the backlog
        // the automatic pass is allowed to fill.
        #expect(domain.recognizedRanges == [30..<60, 300..<360])
        #expect(!domain.isFullyRecognized)
    }

    @Test("A file with no ingestible captions produces no domain")
    func emptyImportedFileProducesNoDomain() {
        #expect(
            NLESourceSubtitleIngest.importedFileDomain(
                segments: [Self.segment(index: 1, start: 0, end: 5, text: "", isGap: true)],
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount
            ) == nil
        )
        #expect(
            NLESourceSubtitleIngest.importedFileDomain(
                segments: [Self.segment(index: 1, start: 1, end: 2, text: "x")],
                fps: Self.fps,
                mediaFrameCount: 0
            ) == nil
        )
    }

    @Test("A caption starting beyond the media end is dropped, not wrapped")
    func importedFileCaptionBeyondMediaEndIsDropped() throws {
        let domain = try #require(
            NLESourceSubtitleIngest.importedFileDomain(
                segments: [
                    Self.segment(index: 1, start: 1, end: 2, text: "in bounds"),
                    Self.segment(index: 2, start: 40, end: 41, text: "beyond media")
                ],
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount
            )
        )
        #expect(domain.entries.count == 1)
        #expect(domain.recognizedRanges == [30..<60])
    }

    // MARK: - Automatic recognition partial domain

    @Test("A recognized chunk claims exactly its listened range")
    func automaticRecognitionDomainClaimsChunkRange() throws {
        let domain = try #require(
            NLESourceSubtitleIngest.automaticRecognitionDomain(
                entries: [Self.entry(120, 150, "auto")],
                recognizedRange: 100..<200,
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount
            )
        )
        #expect(domain.recognizedRanges == [100..<200])
        #expect(domain.entries.count == 1)
        #expect(
            NLESourceSubtitleIngest.automaticRecognitionDomain(
                entries: [],
                recognizedRange: 950..<960,
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount
            ) == nil
        )
    }

    // MARK: - File-priority automatic promotion

    private static func fileDomain() throws -> NLESourceSubtitleDomain {
        try #require(
            NLESourceSubtitleIngest.importedFileDomain(
                segments: [
                    Self.segment(index: 1, start: 1, end: 2, text: "파일 하나"),
                    Self.segment(index: 2, start: 10, end: 12, text: "파일 둘")
                ],
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount
            )
        )
    }

    @Test("Automatic captions fill only the ranges the file left uncovered")
    func automaticFillsOnlyUncoveredRanges() throws {
        let existing = try Self.fileDomain() // covers 30..<60, 300..<360
        let gapEntry = Self.entry(120, 180, "gap speech")
        let overlappingEntry = Self.entry(40, 90, "overlaps file caption")
        let incoming = try #require(
            NLESourceSubtitleIngest.automaticRecognitionDomain(
                entries: [gapEntry, overlappingEntry],
                recognizedRange: 0..<Self.mediaFrameCount,
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount
            )
        )
        let (merged, outcome) = NLESourceSubtitleIngest.promotingAutomaticRecognition(
            existing: existing,
            incoming: incoming
        )
        // The gap caption is adopted; the caption overlapping the file's range
        // is dropped — the file's 구간 is untouchable.
        #expect(merged.entries.map(\.id).contains(gapEntry.id))
        #expect(!merged.entries.map(\.id).contains(overlappingEntry.id))
        // Every file caption survives verbatim.
        for fileEntry in existing.entries {
            #expect(merged.entries.contains(fileEntry))
        }
        #expect(merged.isFullyRecognized)
        guard case .extended(let addedEntryCount, let addedFrameCount) = outcome else {
            Issue.record("expected extended, got \(outcome)")
            return
        }
        #expect(addedEntryCount == 1)
        #expect(addedFrameCount == Self.mediaFrameCount - existing.recognizedFrameCount)
    }

    @Test("A full re-recognition can never replace a domain holding file captions")
    func fullReRecognitionCannotReplaceFileCaptions() throws {
        let existing = try Self.fileDomain()
        let incoming = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [Self.entry(0, 900, "wall of auto text")]
            )
        )
        // Phase-1 merging would take its full-replacement branch here; the
        // file-priority merge must extend instead.
        let phase1 = NLESourceSubtitleDomain.merging(existing: existing, incoming: incoming)
        guard case .replaced = phase1.outcome else {
            Issue.record("precondition: phase-1 merge no longer replaces")
            return
        }
        let (merged, outcome) = NLESourceSubtitleIngest.promotingAutomaticRecognition(
            existing: existing,
            incoming: incoming
        )
        for fileEntry in existing.entries {
            #expect(merged.entries.contains(fileEntry))
        }
        // The wall-of-text caption overlaps the file ranges, so it is dropped.
        #expect(merged.entries.count == existing.entries.count)
        guard case .extended = outcome else {
            Issue.record("expected extended, got \(outcome)")
            return
        }
    }

    @Test("No new coverage over a file-holding domain is ignored")
    func noNewCoverageIsIgnored() throws {
        let existing = try Self.fileDomain()
        let incoming = try #require(
            NLESourceSubtitleIngest.automaticRecognitionDomain(
                entries: [Self.entry(35, 45, "dup")],
                recognizedRange: 30..<60,
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount
            )
        )
        let (merged, outcome) = NLESourceSubtitleIngest.promotingAutomaticRecognition(
            existing: existing,
            incoming: incoming
        )
        #expect(merged == existing)
        #expect(outcome == .ignored(reason: "no_new_coverage"))
    }

    @Test("A grid mismatch is rejected while file captions exist")
    func gridMismatchIsRejectedWithFileCaptions() throws {
        let existing = try Self.fileDomain()
        let incoming = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount + 100,
                entries: [Self.entry(0, 100, "other grid")]
            )
        )
        let (merged, outcome) = NLESourceSubtitleIngest.promotingAutomaticRecognition(
            existing: existing,
            incoming: incoming
        )
        #expect(merged == existing)
        #expect(outcome == .ignored(reason: "grid_mismatch_file_protected"))
    }

    @Test("Without file captions the promotion matches the phase-1 merge exactly")
    func withoutFileCaptionsPromotionMatchesPhase1() throws {
        let existing = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [Self.entry(0, 30, "auto old")],
                recognizedRanges: [0..<300]
            )
        )
        let incoming = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [Self.entry(400, 500, "auto new")],
                recognizedRanges: [300..<600]
            )
        )
        let expected = NLESourceSubtitleDomain.merging(existing: existing, incoming: incoming)
        let actual = NLESourceSubtitleIngest.promotingAutomaticRecognition(
            existing: existing,
            incoming: incoming
        )
        #expect(actual.domain == expected.domain)
        #expect(actual.outcome == expected.outcome)
    }

    // MARK: - Imported-file merge over an existing domain

    @Test("A (re)imported file evicts overlapping automatic captions and replaces old file captions")
    func importedFileMergeTakesPriority() throws {
        let survivingAuto = Self.entry(600, 660, "auto far away")
        let evictedAuto = Self.entry(40, 90, "auto under new file")
        let oldFile = Self.entry(700, 730, "old file line", origin: .importedFile)
        let existing = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [survivingAuto, evictedAuto, oldFile],
                recognizedRanges: [0..<Self.mediaFrameCount]
            )
        )
        let incoming = try #require(
            NLESourceSubtitleIngest.importedFileDomain(
                segments: [Self.segment(index: 1, start: 1, end: 2, text: "새 파일")],
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount
            )
        )
        let (merged, outcome) = NLESourceSubtitleIngest.mergingImportedFile(
            existing: existing,
            incoming: incoming
        )
        let mergedIDs = Set(merged.entries.map(\.id))
        #expect(mergedIDs.contains(survivingAuto.id))
        #expect(!mergedIDs.contains(evictedAuto.id))
        // The new file wholesale replaces the previous file's captions.
        #expect(!mergedIDs.contains(oldFile.id))
        #expect(merged.entries.contains(incoming.entries[0]))
        guard case .replaced = outcome else {
            Issue.record("expected replaced, got \(outcome)")
            return
        }
    }
}
