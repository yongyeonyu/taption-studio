import Foundation
import Testing
@testable import Taption

/// In-app FCPXML save → load round trip: export a project to FCPXML, parse it
/// back, and reconstruct the app clip/subtitle model. This is the device-free
/// verification the owner asked for (FCPXML save/load inside the app).
struct FinalCutProjectImportAppModelTests {
    private func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
    private func lengthFrames(_ frames: Int) -> TimeInterval { (Double(frames) - 0.5) / 30.0 }
    private func video() -> FinalCutProjectExportVideo {
        FinalCutProjectExportVideo(displayName: "rt", duration: atFrame(200), fps: 30, width: 1920, height: 1080)
    }

    /// Builds sidecar lineage whose source + timeline geometry aligns exactly with
    /// the parsed spine (source/timeline taken straight from the parsed clips), so a
    /// test can vary only the lineage tokens/media length under test. Real saves
    /// produce this alignment because the sidecar stores the same clip geometry the
    /// spine was written from.
    private func alignedLineage(
        for parsed: FinalCutProjectImport.ParsedProject,
        instanceIDs: [String?],
        mediaFrames: [Int?]
    ) -> [FinalCutProjectImport.ClipSourceLineage] {
        parsed.clips.enumerated().map { index, clip in
            FinalCutProjectImport.ClipSourceLineage(
                sourceInstanceID: instanceIDs[index],
                sourceMediaFrameCount: mediaFrames[index],
                sourceURL: parsed.assetSources[clip.assetRef],
                timelineStart: FrameClockSync.time(for: clip.timelineStartFrame, fps: parsed.fps),
                sourceStart: FrameClockSync.time(for: clip.sourceStartFrame, fps: parsed.fps),
                duration: FrameClockSync.time(for: clip.durationFrame, fps: parsed.fps)
            )
        }
    }

    @Test func reconstructsClipsAndSubtitlesFromExportedFCPXML() throws {
        let src = URL(fileURLWithPath: "/tmp/movie.mov")
        let clips = [
            FinalCutProjectExportClip(fileURL: src, displayName: "ClipA",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)),
            FinalCutProjectExportClip(fileURL: src, displayName: "ClipB",
                                      timelineStart: atFrame(100), sourceStart: atFrame(100), duration: lengthFrames(100))
        ]
        // Subtitle inside clip A (does not span the cut) for a clean round trip.
        let subtitles = [SubtitleSegment(index: 1, start: atFrame(10), end: atFrame(30), text: "cap")]

        let xml = try FinalCutProjectExport.makeXML(
            video: video(), subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/tmp/rt.srt"), clips: clips
        )
        let recon = FinalCutProjectImport.reconstruct(FinalCutProjectImport.parse(xml))

        #expect(recon.clips.count == 2)
        #expect(recon.clips[0].timelineStartFrame == 0)
        #expect(recon.clips[0].sourceStartFrame == 0)
        #expect(recon.clips[0].sourceFrameCount == 100)
        #expect(recon.clips[0].kind == .video)
        #expect(abs(recon.clips[0].fps - 30) < 0.01)
        #expect(recon.clips[0].sourceURL?.absoluteString.contains("movie.mov") == true)
        #expect(recon.clips[1].timelineStartFrame == 100)
        #expect(recon.clips[1].sourceStartFrame == 100)
        // Same source → both clips resolve to the same URL.
        #expect(recon.clips[0].sourceURL == recon.clips[1].sourceURL)

        #expect(recon.subtitles.count == 1)
        #expect(recon.subtitles[0].text == "cap")
        // Sequence frame 10 (clip A at timeline 0) → ~10/30s.
        #expect(abs(recon.subtitles[0].start - 10.0 / 30.0) < 0.02)
    }

    @Test func subtitleInSecondClipUsesThatClipTimelineStart() throws {
        let src = URL(fileURLWithPath: "/tmp/movie.mov")
        let clips = [
            FinalCutProjectExportClip(fileURL: src, displayName: "ClipA",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)),
            FinalCutProjectExportClip(fileURL: src, displayName: "ClipB",
                                      timelineStart: atFrame(100), sourceStart: atFrame(100), duration: lengthFrames(100))
        ]
        // Subtitle at sequence frame 150 — inside clip B — must reconstruct to
        // ~150/30s on the timeline (owning clip start 100 + clip-local offset 50).
        let subtitles = [SubtitleSegment(index: 1, start: atFrame(150), end: atFrame(160), text: "B")]
        let xml = try FinalCutProjectExport.makeXML(
            video: video(), subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/tmp/rt.srt"), clips: clips
        )
        let recon = FinalCutProjectImport.reconstruct(FinalCutProjectImport.parse(xml))
        #expect(recon.subtitles.count == 1)
        #expect(abs(recon.subtitles[0].start - 150.0 / 30.0) < 0.02)
    }

    /// REVFIX1128 #9: a caption between two clips is written inside a
    /// `<gap>` with a gap-local offset. On reopen it landed at that offset
    /// from the sequence start, over the first clip.
    @Test func aCaptionInAGapBetweenClipsKeepsItsTimelinePosition() throws {
        let src = URL(fileURLWithPath: "/tmp/movie.mov")
        let clips = [
            FinalCutProjectExportClip(fileURL: src, displayName: "ClipA",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(150)),
            FinalCutProjectExportClip(fileURL: src, displayName: "ClipB",
                                      timelineStart: atFrame(300), sourceStart: atFrame(150), duration: lengthFrames(150))
        ]
        let subtitles = [SubtitleSegment(index: 1, start: atFrame(180), end: atFrame(210), text: "gap")]
        for representation in [FinalCutProjectExportSubtitleRepresentation.title, .caption(format: .itt, languageCode: "ko")] {
            let xml = try FinalCutProjectExport.makeXML(
                video: video(), subtitles: subtitles,
                srtSidecarURL: URL(fileURLWithPath: "/tmp/rt.srt"), clips: clips,
                subtitleRepresentation: representation
            )
            #expect(xml.contains("<gap name=\"FINALiER Timeline\""))
            let recon = FinalCutProjectImport.reconstruct(FinalCutProjectImport.parse(xml))
            #expect(recon.subtitles.count == 1, "\(representation)")
            #expect(recon.subtitles.first?.text == "gap")
            #expect(abs((recon.subtitles.first?.start ?? 0) - 180.0 / 30.0) < 0.02, "\(representation)")
        }
    }

    // MARK: - rev430 atomic C: reconstructed source-instance lineage

    /// A same-source clip split (one video cut into pieces) exports to one shared
    /// `<asset>` resource, so reconstruction must give every piece ONE shared,
    /// non-empty lineage token — the identity the direct-open route needs.
    @Test func reconstructSharesOneSourceInstanceIDAcrossSameSourceSplit() throws {
        let src = URL(fileURLWithPath: "/tmp/movie.mov")
        let clips = [
            FinalCutProjectExportClip(fileURL: src, displayName: "ClipA",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)),
            FinalCutProjectExportClip(fileURL: src, displayName: "ClipB",
                                      timelineStart: atFrame(100), sourceStart: atFrame(100), duration: lengthFrames(100))
        ]
        let xml = try FinalCutProjectExport.makeXML(
            video: video(), subtitles: [SubtitleSegment(index: 1, start: atFrame(5), end: atFrame(20), text: "x")],
            srtSidecarURL: URL(fileURLWithPath: "/tmp/rt.srt"), clips: clips
        )
        let recon = FinalCutProjectImport.reconstruct(FinalCutProjectImport.parse(xml))
        let ids = Set(recon.clips.map(\.sourceInstanceID))
        #expect(ids.count == 1)
        #expect(recon.clips.first?.sourceInstanceID.isEmpty == false)
    }

    /// Two different source files are two `<asset>` resources, so their clips must
    /// reconstruct to DISTINCT lineage tokens (never a shared single-source identity).
    @Test func reconstructAssignsDistinctSourceInstanceIDsForDifferentSources() throws {
        let srcA = URL(fileURLWithPath: "/tmp/a.mov")
        let srcB = URL(fileURLWithPath: "/tmp/b.mov")
        let clips = [
            FinalCutProjectExportClip(fileURL: srcA, displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)),
            FinalCutProjectExportClip(fileURL: srcB, displayName: "B",
                                      timelineStart: atFrame(100), sourceStart: 0, duration: lengthFrames(100))
        ]
        let xml = try FinalCutProjectExport.makeXML(
            video: video(), subtitles: [SubtitleSegment(index: 1, start: atFrame(5), end: atFrame(20), text: "x")],
            srtSidecarURL: URL(fileURLWithPath: "/tmp/rt.srt"), clips: clips
        )
        let recon = FinalCutProjectImport.reconstruct(FinalCutProjectImport.parse(xml))
        #expect(recon.clips.count == 2)
        #expect(recon.clips[0].sourceInstanceID != recon.clips[1].sourceInstanceID)
        #expect(recon.clips.allSatisfy { !$0.sourceInstanceID.isEmpty })
    }

    /// The token is derived deterministically (no random UUIDs), so reopening the
    /// same FCPXML repeatedly yields identical lineage every time — the property the
    /// classifier depends on across repeated reopen.
    @Test func reconstructSourceInstanceIDsAreStableAcrossRepeatedReconstruct() throws {
        let src = URL(fileURLWithPath: "/tmp/movie.mov")
        let clips = [
            FinalCutProjectExportClip(fileURL: src, displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)),
            FinalCutProjectExportClip(fileURL: src, displayName: "B",
                                      timelineStart: atFrame(100), sourceStart: atFrame(100), duration: lengthFrames(100))
        ]
        let xml = try FinalCutProjectExport.makeXML(
            video: video(), subtitles: [SubtitleSegment(index: 1, start: atFrame(5), end: atFrame(20), text: "x")],
            srtSidecarURL: URL(fileURLWithPath: "/tmp/rt.srt"), clips: clips
        )
        let first = FinalCutProjectImport.reconstruct(FinalCutProjectImport.parse(xml)).clips.map(\.sourceInstanceID)
        let second = FinalCutProjectImport.reconstruct(FinalCutProjectImport.parse(xml)).clips.map(\.sourceInstanceID)
        #expect(first == second)
    }

    /// The Taption sidecar's exact lineage wins over the derived token: two
    /// independent re-adds of the SAME file stay distinct (their real tokens), and
    /// the real source media length is restored so a trim can be told from a full
    /// cover. A count mismatch is ignored so the derived rule still applies.
    @Test func reconstructAppliesAuthoritativeSidecarLineageOverDerivedToken() throws {
        let src = URL(fileURLWithPath: "/tmp/movie.mov")
        let clips = [
            FinalCutProjectExportClip(fileURL: src, displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)),
            FinalCutProjectExportClip(fileURL: src, displayName: "B",
                                      timelineStart: atFrame(100), sourceStart: atFrame(100), duration: lengthFrames(100))
        ]
        let parsed = try FinalCutProjectImport.parse(
            FinalCutProjectExport.makeXML(
                video: video(), subtitles: [SubtitleSegment(index: 1, start: atFrame(5), end: atFrame(20), text: "x")],
                srtSidecarURL: URL(fileURLWithPath: "/tmp/rt.srt"), clips: clips
            )
        )

        // Derived default (no sidecar) shares one token for the same-source split.
        #expect(Set(FinalCutProjectImport.reconstruct(parsed).clips.map(\.sourceInstanceID)).count == 1)

        // Authoritative lineage from the sidecar (geometry aligned to the spine)
        // keeps two re-adds distinct and restores the real media length.
        let lineage = alignedLineage(
            for: parsed,
            instanceIDs: ["readd-a", "readd-b"],
            mediaFrames: [200, 200]
        )
        let overridden = FinalCutProjectImport.reconstruct(parsed, authoritativeLineage: lineage)
        #expect(overridden.clips.map(\.sourceInstanceID) == ["readd-a", "readd-b"])
        #expect(overridden.clips.allSatisfy { $0.sourceMediaFrameCount == 200 })

        // A count mismatch cannot align, so the derived rule takes over again.
        let mismatched = FinalCutProjectImport.reconstruct(
            parsed,
            authoritativeLineage: [
                FinalCutProjectImport.ClipSourceLineage(
                    sourceInstanceID: "only-one", sourceMediaFrameCount: 200,
                    sourceURL: src.standardizedFileURL.absoluteString,
                    timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)
                )
            ]
        )
        #expect(Set(mismatched.clips.map(\.sourceInstanceID)).count == 1)
        #expect(mismatched.clips.first?.sourceInstanceID != "only-one")
    }

    /// Owner 2026-07-25 ("클립에 해당하는 영상의 끝까지 늘어나게 해줘"): without a
    /// sidecar the media length used to default to each clip's OWN covered range,
    /// so every reopened clip reported zero trailing room and could never reveal
    /// material again. The clips cut from one asset collectively prove how far
    /// that media reaches, so each of them adopts the furthest source out-point
    /// its siblings reference.
    @Test func reconstructWithoutSidecarGivesSameSourceClipsTheSharedMediaLength() throws {
        let src = URL(fileURLWithPath: "/tmp/movie.mov")
        let clips = [
            FinalCutProjectExportClip(fileURL: src, displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)),
            FinalCutProjectExportClip(fileURL: src, displayName: "B",
                                      timelineStart: atFrame(100), sourceStart: atFrame(100), duration: lengthFrames(100))
        ]
        let parsed = try FinalCutProjectImport.parse(
            FinalCutProjectExport.makeXML(
                video: video(), subtitles: [SubtitleSegment(index: 1, start: atFrame(5), end: atFrame(20), text: "x")],
                srtSidecarURL: URL(fileURLWithPath: "/tmp/rt.srt"), clips: clips
            )
        )

        let recon = FinalCutProjectImport.reconstruct(parsed)
        #expect(recon.clips.map(\.sourceEndFrame) == [100, 200])
        #expect(recon.clips.allSatisfy { $0.sourceMediaFrameCount == 200 })
        // The first clip therefore retains real source room. The imported
        // clips are contiguous, so the no-ripple editor correctly waits for
        // timeline space instead of invading the following clip.
        #expect(recon.clips[0].sourceMediaFrameCount - recon.clips[0].sourceEndFrame == 100)
        let availability = try #require(
            NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: recon.clips[0].id,
                in: recon.clips,
                timelineFPS: 30
            )
        )
        #expect(!availability.canLengthenTrailing)
        #expect(availability.nextGapFrames == 0)
        #expect(availability.trailingLengthenRoomFrames == 0)
    }

    /// The floor never crosses assets: a second video's length says nothing about
    /// the first one's, so each asset keeps its own proven reach.
    @Test func reconstructMediaLengthFloorNeverCrossesDifferentSources() throws {
        let srcA = URL(fileURLWithPath: "/tmp/a.mov")
        let srcB = URL(fileURLWithPath: "/tmp/b.mov")
        let clips = [
            FinalCutProjectExportClip(fileURL: srcA, displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(40)),
            FinalCutProjectExportClip(fileURL: srcB, displayName: "B",
                                      timelineStart: atFrame(40), sourceStart: atFrame(100), duration: lengthFrames(60))
        ]
        let parsed = try FinalCutProjectImport.parse(
            FinalCutProjectExport.makeXML(
                video: video(), subtitles: [SubtitleSegment(index: 1, start: atFrame(5), end: atFrame(20), text: "x")],
                srtSidecarURL: URL(fileURLWithPath: "/tmp/rt.srt"), clips: clips
            )
        )

        let recon = FinalCutProjectImport.reconstruct(parsed)
        #expect(recon.clips.map(\.sourceMediaFrameCount) == [40, 160])
    }

    /// No partial trust: a lineage whose count matches but whose per-clip source or
    /// timeline geometry does NOT line up with the spine is rejected in full — every
    /// clip falls back to the deterministic derived token, and none of the sidecar
    /// tokens leak through. This is the guard against a corrupted or clip-for-clip
    /// misaligned sidecar binding a token/media length onto the wrong clip.
    @Test func reconstructRejectsMisalignedSidecarLineageAndFallsBackToDerived() throws {
        let src = URL(fileURLWithPath: "/tmp/movie.mov")
        let clips = [
            FinalCutProjectExportClip(fileURL: src, displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)),
            FinalCutProjectExportClip(fileURL: src, displayName: "B",
                                      timelineStart: atFrame(100), sourceStart: atFrame(100), duration: lengthFrames(100))
        ]
        let parsed = try FinalCutProjectImport.parse(
            FinalCutProjectExport.makeXML(
                video: video(), subtitles: [SubtitleSegment(index: 1, start: atFrame(5), end: atFrame(20), text: "x")],
                srtSidecarURL: URL(fileURLWithPath: "/tmp/rt.srt"), clips: clips
            )
        )
        let derived = FinalCutProjectImport.reconstruct(parsed).clips.map(\.sourceInstanceID)

        // A media length (999) far above any clip's source-out so "applied" would
        // be unmistakable — the derived fallback can only reach a clip's own source
        // end (≤ 200 here), so seeing 999 anywhere would prove a leak.
        let leakMediaFrames = 999

        // Wrong source URL at index 0 → the whole array is rejected.
        let wrongSource = [
            FinalCutProjectImport.ClipSourceLineage(
                sourceInstanceID: "keep-a", sourceMediaFrameCount: leakMediaFrames,
                sourceURL: URL(fileURLWithPath: "/tmp/OTHER.mov").standardizedFileURL.absoluteString,
                timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)
            ),
            FinalCutProjectImport.ClipSourceLineage(
                sourceInstanceID: "keep-b", sourceMediaFrameCount: leakMediaFrames,
                sourceURL: src.standardizedFileURL.absoluteString,
                timelineStart: atFrame(100), sourceStart: atFrame(100), duration: lengthFrames(100)
            )
        ]
        let rejectedSource = FinalCutProjectImport.reconstruct(parsed, authoritativeLineage: wrongSource)
        #expect(rejectedSource.clips.map(\.sourceInstanceID) == derived)
        #expect(!rejectedSource.clips.contains { $0.sourceInstanceID == "keep-a" || $0.sourceInstanceID == "keep-b" })
        // No partial trust: the rejected sidecar's media length never leaks either.
        #expect(!rejectedSource.clips.contains { $0.sourceMediaFrameCount == leakMediaFrames })

        // Right source, but a swapped/misaligned timeline placement at index 1
        // (clip B's slot carries clip A's start) → also rejected in full.
        let wrongTimeline = [
            FinalCutProjectImport.ClipSourceLineage(
                sourceInstanceID: "keep-a", sourceMediaFrameCount: leakMediaFrames,
                sourceURL: src.standardizedFileURL.absoluteString,
                timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)
            ),
            FinalCutProjectImport.ClipSourceLineage(
                sourceInstanceID: "keep-b", sourceMediaFrameCount: leakMediaFrames,
                sourceURL: src.standardizedFileURL.absoluteString,
                timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)
            )
        ]
        let rejectedTimeline = FinalCutProjectImport.reconstruct(parsed, authoritativeLineage: wrongTimeline)
        #expect(rejectedTimeline.clips.map(\.sourceInstanceID) == derived)
        #expect(!rejectedTimeline.clips.contains { $0.sourceMediaFrameCount == leakMediaFrames })
    }
}
