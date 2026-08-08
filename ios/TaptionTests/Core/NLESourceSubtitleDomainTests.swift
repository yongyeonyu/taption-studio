import Foundation
import Testing
@testable import Taption

/// Raw source-caption layer: the producer side of the caption producer/playlist
/// split. These tests pin the frame-domain invariants, the recognition-coverage
/// semantics that make background auto-captioning safe, and the owner's
/// "수정본 우선, 미수정 구간만 원본" resolution rule.
struct NLESourceSubtitleDomainTests {
    private static let fps: Double = 30
    private static let mediaFrameCount = 900

    private static func entry(
        id: UUID = UUID(),
        _ startFrame: Int,
        _ endFrame: Int,
        text: String,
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

    // MARK: - Frame-domain invariants

    @Test("An entry is a half-open source-frame range of at least one frame")
    func entryFrameRangeIsHalfOpenAndNonDegenerate() {
        let normal = Self.entry(30, 60, text: "a")
        #expect(normal.frameRange == 30..<60)
        #expect(normal.frameCount == 30)

        let degenerate = Self.entry(30, 30, text: "b")
        #expect(degenerate.endFrame == 31)
        #expect(degenerate.frameCount == 1)

        let inverted = Self.entry(30, 10, text: "c")
        #expect(inverted.endFrame == 31)

        let negative = Self.entry(-5, 10, text: "d")
        #expect(negative.startFrame == 0)
        #expect(negative.endFrame == 10)
    }

    @Test("Avatar performance survives source-domain round trip and retiming")
    func avatarPerformanceIsPresentationOnlyPersistentMetadata() throws {
        let performance = SpeakerAvatarCuePerformance(
            modeOverride: .manual,
            manualSelection: SpeakerAvatarTileSelection(
                pack: .expression,
                tile: 14
            ),
            animationSeed: 0xCAFE
        )
        let entry = NLESourceSubtitleEntry(
            startFrame: 30,
            endFrame: 90,
            text: "hello",
            speaker: "00",
            speakerLineAssignments: ["00"],
            speakerAvatarLinePerformances: [performance],
            origin: .automaticRecognition,
            recognitionSource: "On-device"
        )
        let restored = try JSONDecoder().decode(
            NLESourceSubtitleEntry.self,
            from: JSONEncoder().encode(entry)
        )
        let retimed = restored.retimed(startFrame: 40, endFrame: 100)
        let edited = retimed.updatingText("edited")

        #expect(restored == entry)
        #expect(retimed.speakerAvatarLinePerformances?.first == performance.normalized)
        #expect(edited.speakerAvatarLinePerformances?.first == performance.normalized)
        #expect(edited.startFrame == 40)
        #expect(edited.endFrame == 100)
        #expect(edited.text == "edited")
    }

    @Test("Clamping narrows the frame range and keeps identity and text")
    func clampingPreservesIdentity() throws {
        let id = UUID()
        let subject = Self.entry(id: id, 100, 200, text: "hello")

        let straddling = try #require(subject.clamped(to: 150..<400))
        #expect(straddling.id == id)
        #expect(straddling.text == "hello")
        #expect(straddling.startFrame == 150)
        #expect(straddling.endFrame == 200)

        let inside = try #require(subject.clamped(to: 0..<1_000))
        #expect(inside == subject)

        #expect(subject.clamped(to: 200..<300) == nil)
        #expect(subject.clamped(to: 0..<100) == nil)
    }

    @Test("A domain sorts entries, clamps them to the media and rejects duplicate ids")
    func domainNormalizesEntries() throws {
        let shared = UUID()
        #expect(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [
                    Self.entry(id: shared, 0, 30, text: "a"),
                    Self.entry(id: shared, 60, 90, text: "b")
                ]
            ) == nil
        )

        let domain = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: 100,
                entries: [
                    Self.entry(60, 90, text: "late"),
                    Self.entry(0, 30, text: "early"),
                    Self.entry(90, 500, text: "overhang"),
                    Self.entry(200, 300, text: "beyond")
                ]
            )
        )
        #expect(domain.entries.map(\.text) == ["early", "late", "overhang"])
        #expect(domain.entries.last?.endFrame == 100)
        #expect(domain.isFullyRecognized)
    }

    @Test("A domain needs a positive grid and non-empty coverage")
    func domainRejectsUnusableGrids() {
        #expect(
            NLESourceSubtitleDomain(fps: Self.fps, mediaFrameCount: 0, entries: []) == nil
        )
        #expect(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [],
                recognizedRanges: []
            ) == nil
        )
    }

    // MARK: - Recognition coverage

    @Test("Coverage separates known silence from not-yet-recognized media")
    func coverageDistinguishesSilenceFromUnknown() throws {
        let domain = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [Self.entry(0, 30, text: "spoken")],
                recognizedRanges: [0..<300]
            )
        )
        // Inside coverage with no entry: provably silence.
        #expect(domain.recognizes(30..<300))
        // Outside coverage: unknown, and reported as owed work.
        #expect(!domain.recognizes(300..<400))
        #expect(domain.unrecognizedRanges(within: 0..<Self.mediaFrameCount) == [300..<900])
        #expect(domain.unrecognizedRanges(within: 200..<400) == [300..<400])
        #expect(domain.unrecognizedRanges(within: 0..<300).isEmpty)
        #expect(!domain.isFullyRecognized)
        #expect(domain.recognizedFrameCount == 300)
    }

    @Test("A background pass extends coverage and adopts only newly covered captions")
    func mergingExtendsCoverageWithoutDuplicatingTheSeam() throws {
        let existing = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [Self.entry(0, 30, text: "first"), Self.entry(240, 280, text: "seam")],
                recognizedRanges: [0..<300]
            )
        )
        let incoming = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [
                    // Re-recognized inside coverage the existing domain owns:
                    // must NOT be adopted, or the seam duplicates.
                    Self.entry(240, 280, text: "seam-again"),
                    Self.entry(320, 360, text: "fresh")
                ],
                recognizedRanges: [200..<600]
            )
        )
        let (merged, outcome) = NLESourceSubtitleDomain.merging(existing: existing, incoming: incoming)
        #expect(outcome == .extended(addedEntryCount: 1, addedFrameCount: 300))
        #expect(merged.entries.map(\.text) == ["first", "seam", "fresh"])
        #expect(merged.recognizedRanges == [0..<600])
    }

    @Test("Merging is fail-closed on no-new-coverage, full re-cover and grid change")
    func mergingOutcomes() throws {
        let existing = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [Self.entry(0, 30, text: "keep")],
                recognizedRanges: [0..<300]
            )
        )

        let subset = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [Self.entry(10, 20, text: "dupe")],
                recognizedRanges: [50..<200]
            )
        )
        let (unchanged, ignored) = NLESourceSubtitleDomain.merging(existing: existing, incoming: subset)
        #expect(ignored == .ignored(reason: "no_new_coverage"))
        #expect(unchanged == existing)

        let whole = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [Self.entry(0, 40, text: "rerun")]
            )
        )
        let (replaced, replacedOutcome) = NLESourceSubtitleDomain.merging(existing: existing, incoming: whole)
        #expect(replacedOutcome == .replaced(entryCount: 1))
        #expect(replaced == whole)

        let otherGrid = try #require(
            NLESourceSubtitleDomain(
                fps: 60,
                mediaFrameCount: 1_800,
                entries: [Self.entry(0, 40, text: "other")]
            )
        )
        let (regridded, regridOutcome) = NLESourceSubtitleDomain.merging(existing: existing, incoming: otherGrid)
        #expect(regridOutcome == .replaced(entryCount: 1))
        #expect(regridded == otherGrid)

        let (stored, storedOutcome) = NLESourceSubtitleDomain.merging(existing: nil, incoming: existing)
        #expect(storedOutcome == .stored(entryCount: 1))
        #expect(stored == existing)
    }

    // MARK: - Overlay and resolution

    @Test("Untouched captions resolve to the raw source entry")
    func untouchedCaptionsResolveToSource() throws {
        let domain = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [Self.entry(0, 30, text: "a"), Self.entry(60, 90, text: "b")]
            )
        )
        let resolved = NLESourceSubtitleResolver.resolve(domain: domain, overlay: .empty)
        #expect(resolved.map(\.entry.text) == ["a", "b"])
        #expect(resolved.allSatisfy { $0.provenance == .source })
    }

    @Test("An edited caption keeps its edit; its neighbours keep the original")
    func editedCaptionWinsOverSource() throws {
        let editedID = UUID()
        let domain = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [
                    Self.entry(id: editedID, 0, 30, text: "raw"),
                    Self.entry(60, 90, text: "untouched")
                ]
            )
        )
        let overlay = NLESourceSubtitleOverlay.empty
            .applyingEdit(Self.entry(id: editedID, 0, 30, text: "user text"))
        let resolved = NLESourceSubtitleResolver.resolve(domain: domain, overlay: overlay)
        #expect(resolved.map(\.entry.text) == ["user text", "untouched"])
        #expect(resolved.map(\.provenance) == [.revised, .source])
        // Identity is preserved, so a later edit still addresses the same caption.
        #expect(resolved.first?.id == editedID)
    }

    @Test("A recognition pass that rewrites the raw layer cannot erase an edit")
    func editSurvivesRawLayerReplacement() throws {
        let editedID = UUID()
        let overlay = NLESourceSubtitleOverlay.empty
            .applyingEdit(Self.entry(id: editedID, 0, 30, text: "user text"))
        // The raw entry the edit referred to is gone (a full re-recognition).
        let rebuilt = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [Self.entry(120, 150, text: "new machine text")]
            )
        )
        let resolved = NLESourceSubtitleResolver.resolve(domain: rebuilt, overlay: overlay)
        #expect(resolved.map(\.entry.text) == ["user text", "new machine text"])
        #expect(resolved.map(\.provenance) == [.revised, .source])
    }

    @Test("Removal hides a raw caption and reverting a revision restores the original")
    func removalAndRevertRoundTrip() throws {
        let removedID = UUID()
        let domain = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [
                    Self.entry(id: removedID, 0, 30, text: "raw"),
                    Self.entry(60, 90, text: "keep")
                ]
            )
        )
        let removed = NLESourceSubtitleOverlay.empty.applyingRemoval(entryID: removedID)
        #expect(NLESourceSubtitleResolver.resolve(domain: domain, overlay: removed).map(\.entry.text) == ["keep"])

        let reverted = removed.clearingRevision(entryID: removedID)
        #expect(reverted.isEmpty)
        let restored = NLESourceSubtitleResolver.resolve(domain: domain, overlay: reverted)
        #expect(restored.map(\.entry.text) == ["raw", "keep"])
        #expect(restored.allSatisfy { $0.provenance == .source })
    }

    @Test("User insertions resolve alongside raw captions and can be removed outright")
    func insertionsResolveAndDelete() throws {
        let insertedID = UUID()
        let domain = try #require(
            NLESourceSubtitleDomain(
                fps: Self.fps,
                mediaFrameCount: Self.mediaFrameCount,
                entries: [Self.entry(0, 30, text: "raw")]
            )
        )
        let overlay = NLESourceSubtitleOverlay.empty.applyingInsertion(
            Self.entry(id: insertedID, 45, 75, text: "typed", origin: .userInserted)
        )
        let resolved = NLESourceSubtitleResolver.resolve(domain: domain, overlay: overlay)
        #expect(resolved.map(\.entry.text) == ["raw", "typed"])
        #expect(resolved.map(\.provenance) == [.source, .inserted])

        let deleted = overlay.applyingRemoval(entryID: insertedID)
        #expect(deleted.isEmpty)
        #expect(NLESourceSubtitleResolver.resolve(domain: domain, overlay: deleted).count == 1)
    }

    @Test("An overlay normalizes into deterministic order regardless of write order")
    func overlayOrderingIsDeterministic() {
        let first = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let second = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        let forward = NLESourceSubtitleOverlay.empty
            .applyingEdit(Self.entry(id: first, 0, 30, text: "a"))
            .applyingEdit(Self.entry(id: second, 60, 90, text: "b"))
        let reverse = NLESourceSubtitleOverlay.empty
            .applyingEdit(Self.entry(id: second, 60, 90, text: "b"))
            .applyingEdit(Self.entry(id: first, 0, 30, text: "a"))
        #expect(forward == reverse)
        #expect(forward.revisions.map(\.entryID) == [first, second])
        // Re-editing the same caption replaces rather than accumulates.
        let reEdited = forward.applyingEdit(Self.entry(id: first, 0, 30, text: "a2"))
        #expect(reEdited.revisions.count == 2)
        #expect(reEdited.revision(for: first)?.entry?.text == "a2")
    }

    // MARK: - Codable determinism

    @Test("Domain and overlay round-trip to identical bytes")
    func codableRoundTripIsByteStable() throws {
        let editedID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
        let domain = try #require(
            NLESourceSubtitleDomain(
                fps: 30_000.0 / 1_001.0,
                mediaFrameCount: 1_000,
                entries: [
                    Self.entry(id: editedID, 0, 30, text: "안녕하세요"),
                    Self.entry(60, 90, text: "line two", origin: .importedFile)
                ],
                recognizedRanges: [0..<400, 500..<900]
            )
        )
        let overlay = NLESourceSubtitleOverlay.empty
            .applyingEdit(Self.entry(id: editedID, 0, 45, text: "고친 자막"))
            .applyingInsertion(Self.entry(120, 150, text: "새 줄", origin: .userInserted))

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]

        let domainData = try encoder.encode(domain)
        let decodedDomain = try JSONDecoder().decode(NLESourceSubtitleDomain.self, from: domainData)
        let reEncodedDomain = try encoder.encode(decodedDomain)
        #expect(decodedDomain == domain)
        #expect(reEncodedDomain == domainData)

        let overlayData = try encoder.encode(overlay)
        let decodedOverlay = try JSONDecoder().decode(NLESourceSubtitleOverlay.self, from: overlayData)
        let reEncodedOverlay = try encoder.encode(decodedOverlay)
        #expect(decodedOverlay == overlay)
        #expect(reEncodedOverlay == overlayData)
    }

    @Test("A decoded caption is renormalized rather than trusted")
    func decodingRenormalizesDegenerateSpans() throws {
        let payload = """
        {
          "id": "44444444-4444-4444-4444-444444444444",
          "start_frame": 90,
          "end_frame": 20,
          "text": "corrupt",
          "origin": "imported_file"
        }
        """
        let decoded = try JSONDecoder().decode(
            NLESourceSubtitleEntry.self,
            from: Data(payload.utf8)
        )
        #expect(decoded.startFrame == 90)
        #expect(decoded.endFrame == 91)
    }
}
