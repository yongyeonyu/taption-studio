import CryptoKit
import Foundation
import Testing
@testable import Taption

/// rev430 atomic E: the timeline subtitle + clip FRAME sidecars. The store saves
/// two sorted frame-range payloads bound to the canonical FCPXML/SRT by a
/// manifest-last commit; restore fails closed on any missing / corrupt /
/// cross-generation / hash / canonical / identity mismatch, so the caller
/// re-parses the canonical documents. Reopen hydrates the arrays and prewarms the
/// existing `FrameClockSegmentIndex` / `SyncedClipIndex` from the persisted frames.
struct AISSProjectTimelineFrameSidecarStoreTests {
    private typealias Store = AISSProjectTimelineFrameSidecarStore

    // 30 minutes at 59.94 fps: 1800s * 60000/1001 ≈ 107,892 frames.
    private static let ntscRate = Store.RationalRate(numerator: 60_000, denominator: 1_001)
    private static let totalFrames = 107_892
    private static let subtitleCount = 1_000
    private static let clipCount = 314

    private func makeProjectURL() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("tl-frame-sidecar-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("Sample.fcpxml")
    }

    private func hexSHA(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// 1,000 non-overlapping subtitles spread across the 30-minute timeline —
    /// stable ids, half-open [startFrame, endFrame). One record per subtitle.
    private func makeSubtitleRecords(count: Int = subtitleCount) -> [Store.SubtitleFrameRecord] {
        (0..<count).map { i in
            let start = i * 107
            return Store.SubtitleFrameRecord(
                id: UUID().uuidString,
                index: i + 1,
                startFrame: start,
                endFrame: start + 90,
                text: "caption line \(i)",
                speaker: i % 3 == 0 ? "Speaker \(i % 2)" : nil,
                isGap: i % 50 == 49,
                source: "stt"
            )
        }
    }

    /// 314 contiguous clips — stable ids, timeline and source both half-open.
    private func makeClipRecords(count: Int = clipCount) -> [Store.ClipFrameRecord] {
        (0..<count).map { i in
            let start = i * 343
            return Store.ClipFrameRecord(
                id: "clip_\(i)",
                trackID: "video_track_0",
                trackType: "video",
                trackOrder: 0,
                order: i,
                kind: "video",
                sourceInstanceID: "instance_\(i)",
                sourceRef: "file:///media/movie_\(i).mov",
                displayName: "Clip \(i)",
                timelineStartFrame: start,
                timelineEndFrame: start + 343,
                sourceStartFrame: 100,
                sourceEndFrame: 443,
                sourceMediaFrameCount: 90_000,
                sourceFPS: Self.ntscRate,
                sourceWidth: 1_920,
                sourceHeight: 1_080
            )
        }
    }

    @discardableResult
    private func saveLargeProject(
        projectURL: URL,
        subtitles: [Store.SubtitleFrameRecord],
        clips: [Store.ClipFrameRecord],
        fcpxml: Data,
        srt: Data,
        generation: Int,
        timelineFillerState: TaptionTimelineFillerState = .empty
    ) -> Bool {
        Store.save(
            subtitleRecords: subtitles,
            clipRecords: clips,
            timelineFillerState: timelineFillerState,
            fps: Self.ntscRate,
            totalFrames: Self.totalFrames,
            canonicalFCPXMLData: fcpxml,
            canonicalSRTData: srt,
            saveGeneration: generation,
            projectIdentity: projectURL.lastPathComponent,
            projectURL: projectURL
        )
    }

    // MARK: - URLs

    @Test func sidecarURLsLiveInsideTheProjectAssetsDirectory() {
        let projectURL = URL(fileURLWithPath: "/tmp/Sample.fcpxml")
        let assets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
        #expect(Store.subtitleSidecarURL(projectURL: projectURL)
            == assets.appendingPathComponent("timeline-subtitles.frames.json"))
        #expect(Store.clipSidecarURL(projectURL: projectURL)
            == assets.appendingPathComponent("timeline-clips.frames.json"))
        #expect(Store.manifestURL(projectURL: projectURL)
            == assets.appendingPathComponent("timeline-frames.manifest.json"))
    }

    // MARK: - Round trip: 1000 subtitles / 314 clips at 59.94 fps

    @Test func largeProjectRoundTripsExactStableIDsAndFrameRanges() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }

        let subtitles = makeSubtitleRecords()
        let clips = makeClipRecords()
        let fcpxml = Data("<fcpxml>\(subtitles.count)/\(clips.count)</fcpxml>".utf8)
        let srt = Data("1\n00:00:00,000 --> 00:00:01,000\nhi\n".utf8)
        #expect(saveLargeProject(
            projectURL: projectURL, subtitles: subtitles, clips: clips,
            fcpxml: fcpxml, srt: srt, generation: 1
        ))

        let outcome = Store.restore(
            projectURL: projectURL,
            expectedProjectIdentity: projectURL.lastPathComponent,
            canonicalFCPXMLData: fcpxml,
            canonicalSRTData: srt
        )
        guard case .restored(let hydrated) = outcome else {
            Issue.record("expected restored, got \(outcome)")
            return
        }
        // Exact stable ids + half-open frame ranges (already sorted by start).
        #expect(hydrated.subtitles == subtitles)
        #expect(hydrated.clips == clips)
        #expect(hydrated.subtitles.count == Self.subtitleCount)
        #expect(hydrated.clips.count == Self.clipCount)

        // Manifest records schema, identity, generation, rational fps/timebase,
        // total frames, canonical FCPXML/SRT SHA-256 + byte size, record counts.
        let manifest = hydrated.manifest
        #expect(manifest.schema == Store.schema)
        #expect(manifest.projectIdentity == projectURL.lastPathComponent)
        #expect(manifest.saveGeneration == 1)
        #expect(manifest.fps == Self.ntscRate)
        #expect(manifest.totalFrames == Self.totalFrames)
        #expect(manifest.canonicalFCPXMLSHA256 == hexSHA(fcpxml))
        #expect(manifest.canonicalFCPXMLByteSize == fcpxml.count)
        #expect(manifest.canonicalSRTSHA256 == hexSHA(srt))
        #expect(manifest.canonicalSRTByteSize == srt.count)
        #expect(manifest.subtitleRecordCount == Self.subtitleCount)
        #expect(manifest.clipRecordCount == Self.clipCount)
    }

    @Test func canonicalFillerExtendsManifestAndLegacyManifestDefaultsToEmpty() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        let subtitles = makeSubtitleRecords(count: 1)
        let clips = makeClipRecords(count: 1)
        let fcpxml = Data("<fcpxml/>".utf8)
        let srt = Data("1\n00:00:00,000 --> 00:00:01,000\nhi\n".utf8)
        let fillerEnd = Self.totalFrames + 24
        let filler = TaptionTimelineFillerState(clips: [
            TaptionTimelineFillerClip(
                edge: .trailing,
                startFrame: Self.totalFrames,
                endFrame: fillerEnd,
                fps: Self.ntscRate.framesPerSecond,
                canvasWidth: 1920,
                canvasHeight: 1080
            )
        ])

        #expect(saveLargeProject(
            projectURL: projectURL,
            subtitles: subtitles,
            clips: clips,
            fcpxml: fcpxml,
            srt: srt,
            generation: 1,
            timelineFillerState: filler
        ))
        guard case .restored(let hydrated) = Store.restore(
            projectURL: projectURL,
            expectedProjectIdentity: projectURL.lastPathComponent,
            canonicalFCPXMLData: fcpxml,
            canonicalSRTData: srt
        ) else {
            Issue.record("expected filler restore")
            return
        }
        #expect(hydrated.manifest.timelineFillerState == filler)
        #expect(hydrated.manifest.totalFrames == fillerEnd)

        let manifestData = try Data(contentsOf: Store.manifestURL(projectURL: projectURL))
        let jsonObject = try JSONSerialization.jsonObject(with: manifestData)
        var legacyObject = try #require(jsonObject as? [String: Any])
        legacyObject.removeValue(forKey: "timeline_filler_state")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyObject)
        let legacy = try JSONDecoder().decode(Store.Manifest.self, from: legacyData)
        #expect(legacy.timelineFillerState == nil)
    }

    @Test func v2RoundTripsSignedSubtitleFramesAndClipsPlaybackAtZero() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        let negative = Store.SubtitleFrameRecord(
            id: UUID().uuidString,
            index: 7,
            startFrame: -45,
            endFrame: 30,
            text: "signed",
            speaker: nil,
            isGap: false,
            source: "manual"
        )
        let fcpxml = Data("<fcpxml/>".utf8)
        let srt = Data("1\n00:00:00,000 --> 00:00:01,000\nsigned\n".utf8)

        #expect(saveLargeProject(
            projectURL: projectURL,
            subtitles: [negative],
            clips: makeClipRecords(count: 1),
            fcpxml: fcpxml,
            srt: srt,
            generation: 1
        ))
        guard case .restored(let hydrated) = Store.restore(
            projectURL: projectURL,
            expectedProjectIdentity: projectURL.lastPathComponent,
            canonicalFCPXMLData: fcpxml,
            canonicalSRTData: srt
        ) else {
            Issue.record("expected signed v2 restore")
            return
        }

        #expect(hydrated.manifest.schema == "taption.project.timeline_frames.v2")
        #expect(hydrated.subtitles == [negative])
        let segment = TimelineFrameSidecarIndexBuilder.subtitleSegments(
            from: hydrated.subtitles,
            fps: 30
        )[0]
        #expect(SubtitleTimeEditing.signedFrame(for: segment.start, fps: 30) == -45)
        #expect(SubtitleTimeEditing.signedFrame(for: segment.end, fps: 30) == 30)
        let index = TimelineFrameSidecarIndexBuilder.subtitleFrameIndex(
            from: hydrated.subtitles,
            fps: 30
        )
        #expect(index.activeSegmentID(currentFrame: 0) == UUID(uuidString: negative.id))
        #expect(Store.validate(subtitleRecords: [negative]))
        #expect(!Store.validate(
            subtitleRecords: [negative],
            allowsNegativeStart: false
        ))
    }

    // MARK: - Index prewarm + lookup from the persisted frames

    @Test func hydratedRecordsPrewarmSubtitleAndClipIndexesWithWorkingLookups() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }

        let subtitles = makeSubtitleRecords()
        let clips = makeClipRecords()
        let fcpxml = Data("<fcpxml/>".utf8)
        let srt = Data("srt".utf8)
        #expect(saveLargeProject(
            projectURL: projectURL, subtitles: subtitles, clips: clips,
            fcpxml: fcpxml, srt: srt, generation: 1
        ))
        guard case .restored(let hydrated) = Store.restore(
            projectURL: projectURL,
            expectedProjectIdentity: projectURL.lastPathComponent,
            canonicalFCPXMLData: fcpxml, canonicalSRTData: srt
        ) else {
            Issue.record("expected restored")
            return
        }

        // Prewarm the existing subtitle frame index directly from the persisted
        // ranges — 1,000 entries, frame + id lookups both resolve.
        let subtitleIndex = TimelineFrameSidecarIndexBuilder.subtitleFrameIndex(
            from: hydrated.subtitles, fps: Self.ntscRate.framesPerSecond
        )
        #expect(subtitleIndex.segmentCount == Self.subtitleCount)
        let middle = subtitles[500]
        let midFrame = middle.startFrame + 10
        #expect(subtitleIndex.activeSegmentID(currentFrame: midFrame)
            == UUID(uuidString: middle.id))
        #expect(subtitleIndex.segment(id: UUID(uuidString: middle.id)!)?.text == middle.text)
        // A frame in the gap after this subtitle (ends at startFrame+90, next
        // starts +107) resolves to no active subtitle.
        #expect(subtitleIndex.activeSegmentID(currentFrame: middle.startFrame + 100) == nil)

        // Prewarm the existing synced-clip index — 314 clips, frame + id lookups.
        let clipIndex = TimelineFrameSidecarIndexBuilder.clipIndex(from: hydrated.clips)
        #expect(clipIndex.clipCount == Self.clipCount)
        let targetClip = clips[200]
        #expect(clipIndex.syncedClipID(at: targetClip.timelineStartFrame + 5) == targetClip.id)
        #expect(clipIndex.clip(id: targetClip.id)?.timelineEndFrame == targetClip.timelineEndFrame)
    }

    // MARK: - Structure: sorted frame ranges, never one entry per frame

    @Test func sidecarStoresSortedFrameRangesNotPerFrameObjects() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }

        let subtitles = makeSubtitleRecords()
        let clips = makeClipRecords()
        #expect(saveLargeProject(
            projectURL: projectURL, subtitles: subtitles, clips: clips,
            fcpxml: Data("x".utf8), srt: Data("y".utf8), generation: 1
        ))

        // The on-disk payload has exactly one record per subtitle/clip — NOT one
        // per frame (a per-frame structure would hold ~107,892 entries).
        let subtitleData = try Data(contentsOf: Store.subtitleSidecarURL(projectURL: projectURL))
        let subtitleJSON = try JSONSerialization.jsonObject(with: subtitleData) as? [String: Any]
        let subtitleRecordsJSON = subtitleJSON?["records"] as? [Any]
        #expect(subtitleRecordsJSON?.count == Self.subtitleCount)
        #expect((subtitleRecordsJSON?.count ?? 0) < Self.totalFrames)

        let clipData = try Data(contentsOf: Store.clipSidecarURL(projectURL: projectURL))
        let clipJSON = try JSONSerialization.jsonObject(with: clipData) as? [String: Any]
        let clipRecordsJSON = clipJSON?["records"] as? [Any]
        #expect(clipRecordsJSON?.count == Self.clipCount)

        // Decoded payloads keep the same bounded record counts and sorted order.
        let subtitleSidecar = try JSONDecoder().decode(Store.SubtitleSidecar.self, from: subtitleData)
        #expect(subtitleSidecar.records.count == Self.subtitleCount)
        #expect(subtitleSidecar.records == subtitleSidecar.records.sorted(by: Store.subtitleOrder))
        let clipSidecar = try JSONDecoder().decode(Store.ClipSidecar.self, from: clipData)
        #expect(clipSidecar.records.count == Self.clipCount)
        #expect(clipSidecar.records == clipSidecar.records.sorted(by: Store.clipOrder))
    }

    // MARK: - Fail-closed fallbacks

    @Test func restoreFailsClosedWhenNoBundlePresentLegacyProject() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        // A project saved before atomic E has no manifest → legacy fallback.
        #expect(Store.restore(
            projectURL: projectURL, expectedProjectIdentity: projectURL.lastPathComponent,
            canonicalFCPXMLData: Data("a".utf8), canonicalSRTData: Data("b".utf8)
        ) == .miss(reason: "manifest_missing"))
    }

    @Test func restoreFailsClosedOnCanonicalFCPXMLOrSRTHashMismatch() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        let fcpxml = Data("<fcpxml>original</fcpxml>".utf8)
        let srt = Data("original srt".utf8)
        #expect(saveLargeProject(
            projectURL: projectURL, subtitles: makeSubtitleRecords(count: 5),
            clips: makeClipRecords(count: 3), fcpxml: fcpxml, srt: srt, generation: 1
        ))

        // The canonical FCPXML changed since the save → the sidecar is stale.
        #expect(Store.restore(
            projectURL: projectURL, expectedProjectIdentity: projectURL.lastPathComponent,
            canonicalFCPXMLData: Data("<fcpxml>edited</fcpxml>".utf8), canonicalSRTData: srt
        ) == .miss(reason: "canonical_fcpxml_mismatch"))

        // The canonical SRT changed since the save → stale as well.
        #expect(Store.restore(
            projectURL: projectURL, expectedProjectIdentity: projectURL.lastPathComponent,
            canonicalFCPXMLData: fcpxml, canonicalSRTData: Data("edited srt".utf8)
        ) == .miss(reason: "canonical_srt_mismatch"))
    }

    @Test func restoreFailsClosedOnProjectIdentityMismatch() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        let fcpxml = Data("f".utf8), srt = Data("s".utf8)
        #expect(saveLargeProject(
            projectURL: projectURL, subtitles: makeSubtitleRecords(count: 4),
            clips: makeClipRecords(count: 2), fcpxml: fcpxml, srt: srt, generation: 1
        ))
        #expect(Store.restore(
            projectURL: projectURL, expectedProjectIdentity: "DifferentProject.fcpxml",
            canonicalFCPXMLData: fcpxml, canonicalSRTData: srt
        ) == .miss(reason: "project_identity_mismatch"))
    }

    @Test func restoreFailsClosedOnCorruptSubtitlePayloadHashMismatch() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        let fcpxml = Data("f".utf8), srt = Data("s".utf8)
        #expect(saveLargeProject(
            projectURL: projectURL, subtitles: makeSubtitleRecords(count: 6),
            clips: makeClipRecords(count: 3), fcpxml: fcpxml, srt: srt, generation: 1
        ))

        // Tamper the subtitle sidecar without updating the manifest.
        let subtitleURL = Store.subtitleSidecarURL(projectURL: projectURL)
        var payload = try Data(contentsOf: subtitleURL)
        payload.append(contentsOf: [0x20, 0x20])
        try payload.write(to: subtitleURL, options: .atomic)

        #expect(Store.restore(
            projectURL: projectURL, expectedProjectIdentity: projectURL.lastPathComponent,
            canonicalFCPXMLData: fcpxml, canonicalSRTData: srt
        ) == .miss(reason: "subtitle_hash_mismatch"))
    }

    @Test func restoreFailsClosedOnCrossGenerationBetweenPayloadAndManifest() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        let assets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
        try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
        let fcpxml = Data("f".utf8), srt = Data("s".utf8)

        // Hand-craft payloads at generation 5 with a manifest that records their
        // exact hashes but a DIFFERENT generation (7): a torn write where the
        // manifest and payloads came from different saves.
        let subtitleSidecar = Store.SubtitleSidecar(
            schema: Store.schema, role: Store.subtitleRole,
            projectIdentity: projectURL.lastPathComponent, saveGeneration: 5,
            fps: Self.ntscRate, totalFrames: 100,
            records: makeSubtitleRecords(count: 3).sorted(by: Store.subtitleOrder)
        )
        let clipSidecar = Store.ClipSidecar(
            schema: Store.schema, role: Store.clipRole,
            projectIdentity: projectURL.lastPathComponent, saveGeneration: 5,
            fps: Self.ntscRate, totalFrames: 100,
            records: makeClipRecords(count: 2).sorted(by: Store.clipOrder)
        )
        let encoder = JSONEncoder()
        let subtitleData = try encoder.encode(subtitleSidecar)
        let clipData = try encoder.encode(clipSidecar)
        try subtitleData.write(to: Store.subtitleSidecarURL(projectURL: projectURL))
        try clipData.write(to: Store.clipSidecarURL(projectURL: projectURL))

        let manifest = Store.Manifest(
            schema: Store.schema, subtitleRole: Store.subtitleRole, clipRole: Store.clipRole,
            projectIdentity: projectURL.lastPathComponent,
            saveGeneration: 7,  // != payload generation 5
            fps: Self.ntscRate, totalFrames: 100,
            canonicalFCPXMLSHA256: hexSHA(fcpxml), canonicalFCPXMLByteSize: fcpxml.count,
            canonicalSRTSHA256: hexSHA(srt), canonicalSRTByteSize: srt.count,
            subtitleSidecarSHA256: hexSHA(subtitleData), subtitleSidecarByteSize: subtitleData.count,
            subtitleRecordCount: subtitleSidecar.records.count,
            clipSidecarSHA256: hexSHA(clipData), clipSidecarByteSize: clipData.count,
            clipRecordCount: clipSidecar.records.count,
            timelineFillerState: nil
        )
        try encoder.encode(manifest).write(to: Store.manifestURL(projectURL: projectURL))

        #expect(Store.restore(
            projectURL: projectURL, expectedProjectIdentity: projectURL.lastPathComponent,
            canonicalFCPXMLData: fcpxml, canonicalSRTData: srt
        ) == .miss(reason: "cross_generation"))
    }

    // MARK: - Monotonic generation + edit parity

    @Test func repeatedSaveIncrementsGenerationMonotonically() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        let fcpxml = Data("f".utf8), srt = Data("s".utf8)
        let subtitles = makeSubtitleRecords(count: 4)
        let clips = makeClipRecords(count: 2)

        let gen1 = Store.nextSaveGeneration(projectURL: projectURL)
        #expect(gen1 == 1)
        #expect(saveLargeProject(projectURL: projectURL, subtitles: subtitles, clips: clips,
                                 fcpxml: fcpxml, srt: srt, generation: gen1))

        let gen2 = Store.nextSaveGeneration(projectURL: projectURL)
        #expect(gen2 == 2)
        #expect(saveLargeProject(projectURL: projectURL, subtitles: subtitles, clips: clips,
                                 fcpxml: fcpxml, srt: srt, generation: gen2))

        let gen3 = Store.nextSaveGeneration(projectURL: projectURL)
        #expect(gen3 == 3)

        guard case .restored(let hydrated) = Store.restore(
            projectURL: projectURL, expectedProjectIdentity: projectURL.lastPathComponent,
            canonicalFCPXMLData: fcpxml, canonicalSRTData: srt
        ) else {
            Issue.record("expected restored")
            return
        }
        #expect(hydrated.manifest.saveGeneration == 2)
    }

    @Test func subtitleAndClipEditSaveParityUpdatesBothSidecars() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }

        var subtitles = makeSubtitleRecords(count: 5)
        var clips = makeClipRecords(count: 3)
        let fcpxmlV1 = Data("<fcpxml>v1</fcpxml>".utf8)
        let srtV1 = Data("srt v1".utf8)
        #expect(saveLargeProject(projectURL: projectURL, subtitles: subtitles, clips: clips,
                                 fcpxml: fcpxmlV1, srt: srtV1, generation: 1))

        // Edit a subtitle's text and a clip's timeline extent, then re-save. The
        // canonical documents change too, so the sidecar re-binds to the new bytes.
        let editedSubtitleID = subtitles[2].id
        subtitles[2] = Store.SubtitleFrameRecord(
            id: editedSubtitleID, index: subtitles[2].index,
            startFrame: subtitles[2].startFrame, endFrame: subtitles[2].endFrame,
            text: "EDITED caption", speaker: "Editor", isGap: false, source: "manual_add_row"
        )
        clips[1] = Store.ClipFrameRecord(
            id: clips[1].id, trackID: clips[1].trackID, trackType: clips[1].trackType,
            trackOrder: clips[1].trackOrder, order: clips[1].order, kind: clips[1].kind,
            sourceInstanceID: clips[1].sourceInstanceID, sourceRef: clips[1].sourceRef,
            displayName: clips[1].displayName,
            timelineStartFrame: clips[1].timelineStartFrame,
            timelineEndFrame: clips[1].timelineEndFrame + 50,  // extended
            sourceStartFrame: clips[1].sourceStartFrame,
            sourceEndFrame: clips[1].sourceEndFrame + 50,
            sourceMediaFrameCount: clips[1].sourceMediaFrameCount,
            sourceFPS: clips[1].sourceFPS, sourceWidth: clips[1].sourceWidth,
            sourceHeight: clips[1].sourceHeight
        )
        let fcpxmlV2 = Data("<fcpxml>v2 edited</fcpxml>".utf8)
        let srtV2 = Data("srt v2 edited".utf8)
        let gen2 = Store.nextSaveGeneration(projectURL: projectURL)
        #expect(saveLargeProject(projectURL: projectURL, subtitles: subtitles, clips: clips,
                                 fcpxml: fcpxmlV2, srt: srtV2, generation: gen2))

        // The stale V1 canonical no longer restores; the fresh V2 does and carries
        // the edits with the incremented generation.
        #expect(Store.restore(
            projectURL: projectURL, expectedProjectIdentity: projectURL.lastPathComponent,
            canonicalFCPXMLData: fcpxmlV1, canonicalSRTData: srtV1
        ) == .miss(reason: "canonical_fcpxml_mismatch"))

        guard case .restored(let hydrated) = Store.restore(
            projectURL: projectURL, expectedProjectIdentity: projectURL.lastPathComponent,
            canonicalFCPXMLData: fcpxmlV2, canonicalSRTData: srtV2
        ) else {
            Issue.record("expected restored")
            return
        }
        #expect(hydrated.manifest.saveGeneration == 2)
        #expect(hydrated.subtitles.first { $0.id == editedSubtitleID }?.text == "EDITED caption")
        #expect(hydrated.clips.first { $0.id == clips[1].id }?.timelineEndFrame
            == clips[1].timelineEndFrame)
    }

    // MARK: - Malformed input + staging hygiene

    @Test func saveRejectsMalformedRecordsWithoutWritingFiles() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }

        // endFrame <= startFrame is not a valid half-open range.
        let invalidSubtitle = Store.SubtitleFrameRecord(
            id: UUID().uuidString, index: 1, startFrame: 100, endFrame: 100,
            text: "bad", speaker: nil, isGap: false, source: nil
        )
        #expect(!Store.save(
            subtitleRecords: [invalidSubtitle], clipRecords: makeClipRecords(count: 1),
            fps: Self.ntscRate, totalFrames: 100,
            canonicalFCPXMLData: Data("f".utf8), canonicalSRTData: Data("s".utf8),
            saveGeneration: 1, projectIdentity: projectURL.lastPathComponent, projectURL: projectURL
        ))

        // Duplicate stable ids are rejected.
        let dupID = UUID().uuidString
        let dupA = Store.SubtitleFrameRecord(id: dupID, index: 1, startFrame: 0, endFrame: 10,
                                             text: "a", speaker: nil, isGap: false, source: nil)
        let dupB = Store.SubtitleFrameRecord(id: dupID, index: 2, startFrame: 20, endFrame: 30,
                                             text: "b", speaker: nil, isGap: false, source: nil)
        #expect(!Store.save(
            subtitleRecords: [dupA, dupB], clipRecords: [],
            fps: Self.ntscRate, totalFrames: 100,
            canonicalFCPXMLData: Data("f".utf8), canonicalSRTData: Data("s".utf8),
            saveGeneration: 1, projectIdentity: projectURL.lastPathComponent, projectURL: projectURL
        ))

        // An empty project identity is rejected.
        #expect(!Store.save(
            subtitleRecords: makeSubtitleRecords(count: 1), clipRecords: [],
            fps: Self.ntscRate, totalFrames: 100,
            canonicalFCPXMLData: Data("f".utf8), canonicalSRTData: Data("s".utf8),
            saveGeneration: 1, projectIdentity: "", projectURL: projectURL
        ))

        #expect(!FileManager.default.fileExists(atPath: Store.manifestURL(projectURL: projectURL).path))
        #expect(!FileManager.default.fileExists(atPath: Store.subtitleSidecarURL(projectURL: projectURL).path))
    }

    @Test func saveLeavesNoTempStagingArtifacts() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        let subtitles = makeSubtitleRecords(count: 8)
        let clips = makeClipRecords(count: 4)
        #expect(saveLargeProject(projectURL: projectURL, subtitles: subtitles, clips: clips,
                                 fcpxml: Data("f".utf8), srt: Data("s".utf8), generation: 1))
        // Re-save (destinations now exist → atomic replace path) must also leave no
        // `.tmp-` scratch behind.
        #expect(saveLargeProject(projectURL: projectURL, subtitles: subtitles, clips: clips,
                                 fcpxml: Data("f2".utf8), srt: Data("s2".utf8), generation: 2))
        let assets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
        let entries = try FileManager.default.contentsOfDirectory(atPath: assets.path)
        #expect(!entries.contains { $0.contains(".tmp-") })
        #expect(entries.contains("timeline-subtitles.frames.json"))
        #expect(entries.contains("timeline-clips.frames.json"))
        #expect(entries.contains("timeline-frames.manifest.json"))
    }

    // MARK: - Save-path record mapping + canonical line-up guard

    @Test func contentViewModelBuildersMapModelsToFrameRecordsAndRoundTrip() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }

        let fps = 60_000.0 / 1_001.0
        let avatarPerformance = SpeakerAvatarCuePerformance(
            modeOverride: .manual,
            manualSelection: SpeakerAvatarTileSelection(
                pack: .expression,
                tile: 5
            ),
            animationSeed: 314
        )
        let segments = [
            SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "one", source: "stt"),
            SubtitleSegment(
                index: 2,
                start: 1.5,
                end: 2.25,
                text: "two",
                speaker: "00",
                speakerAvatarLinePerformances: [avatarPerformance]
            ),
            SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "three", isGap: true)
        ]
        let clips = (0..<2).map { i in
            AISSProjectMappedClip(
                id: "clip_\(i)", order: i, kind: .video,
                sourceURL: URL(string: "file:///m\(i).mov"),
                displayName: "Clip \(i)",
                timelineStartFrame: i * 60, timelineEndFrame: (i + 1) * 60,
                timelineStart: Double(i), timelineEnd: Double(i + 1),
                sourceFrameCount: 60, sourceDuration: 1.0,
                sourceStartFrame: 0, sourceEndFrame: 60,
                sourceMediaFrameCount: 600, fps: fps, sourceSize: CGSize(width: 1920, height: 1080)
            )
        }

        let subtitleRecords = ContentViewModel.timelineSubtitleFrameRecords(from: segments, fps: fps)
        let clipRecords = ContentViewModel.timelineClipFrameRecords(from: clips)

        // Seconds → frame mapping is the canonical projection.
        #expect(subtitleRecords[0].startFrame == FrameClockSync.frame(for: 0.0, fps: fps, mode: .nearest))
        #expect(subtitleRecords[1].startFrame == FrameClockSync.frame(for: 1.5, fps: fps, mode: .nearest))
        #expect(subtitleRecords.map(\.text) == ["one", "two", "three"])
        #expect(
            subtitleRecords[1].speakerAvatarLinePerformances?.first
                == avatarPerformance.normalized
        )
        #expect(clipRecords[1].timelineStartFrame == 60)
        #expect(clipRecords[0].sourceFPS == Self.ntscRate)

        let rate = FrameTimeQuantizer.rate(for: fps)
        #expect(Store.save(
            subtitleRecords: subtitleRecords, clipRecords: clipRecords,
            fps: Store.RationalRate(numerator: Int(rate.numerator), denominator: Int(rate.denominator)),
            totalFrames: 120, canonicalFCPXMLData: Data("f".utf8), canonicalSRTData: Data("s".utf8),
            saveGeneration: 1, projectIdentity: projectURL.lastPathComponent, projectURL: projectURL
        ))
        guard case .restored(let hydrated) = Store.restore(
            projectURL: projectURL, expectedProjectIdentity: projectURL.lastPathComponent,
            canonicalFCPXMLData: Data("f".utf8), canonicalSRTData: Data("s".utf8)
        ) else {
            Issue.record("expected restored")
            return
        }
        // The rebuilt synced-clip index sees both clips at their timeline frames.
        let clipIndex = TimelineFrameSidecarIndexBuilder.clipIndex(from: hydrated.clips)
        #expect(clipIndex.clipCount == 2)
        #expect(clipIndex.syncedClipID(at: 70) == "clip_1")
        let restoredSubtitles = TimelineFrameSidecarIndexBuilder.subtitleSegments(
            from: hydrated.subtitles,
            fps: fps
        )
        #expect(
            restoredSubtitles[1].speakerAvatarPerformance(at: 0)
                == avatarPerformance.normalized
        )
    }

    @Test func canonicalLineUpGuardRejectsCountAndFrameMismatch() {
        let subtitleRecords = makeSubtitleRecords(count: 3)
        let clipRecords = makeClipRecords(count: 2)
        let hydrated = AISSProjectTimelineFrameSidecarStore.Hydrated(
            manifest: Store.Manifest(
                schema: Store.schema, subtitleRole: Store.subtitleRole, clipRole: Store.clipRole,
                projectIdentity: "p", saveGeneration: 1, fps: Self.ntscRate, totalFrames: 1000,
                canonicalFCPXMLSHA256: "", canonicalFCPXMLByteSize: 0,
                canonicalSRTSHA256: "", canonicalSRTByteSize: 0,
                subtitleSidecarSHA256: "", subtitleSidecarByteSize: 0, subtitleRecordCount: 3,
                clipSidecarSHA256: "", clipSidecarByteSize: 0, clipRecordCount: 2,
                timelineFillerState: nil
            ),
            subtitles: subtitleRecords, clips: clipRecords
        )
        let fps = Self.ntscRate.framesPerSecond
        let canonicalSubtitles = TimelineFrameSidecarIndexBuilder.subtitleSegments(
            from: subtitleRecords, fps: fps
        )
        let canonicalClips = TimelineFrameSidecarIndexBuilder.clips(from: clipRecords)

        // Exact match lines up.
        #expect(ContentViewModel.timelineFrameSidecarLinesUpWithCanonical(
            hydrated: hydrated, canonicalSubtitles: canonicalSubtitles,
            canonicalClips: canonicalClips, fps: fps
        ))
        let persistedGap = Store.SubtitleFrameRecord(
            id: UUID().uuidString,
            index: 99,
            startFrame: 90,
            endFrame: 107,
            text: "",
            speaker: nil,
            isGap: true,
            source: SubtitleTimelineRows.silenceSource
        )
        let hydratedWithGap = AISSProjectTimelineFrameSidecarStore.Hydrated(
            manifest: Store.Manifest(
                schema: Store.schema, subtitleRole: Store.subtitleRole, clipRole: Store.clipRole,
                projectIdentity: "p", saveGeneration: 1, fps: Self.ntscRate, totalFrames: 1000,
                canonicalFCPXMLSHA256: "", canonicalFCPXMLByteSize: 0,
                canonicalSRTSHA256: "", canonicalSRTByteSize: 0,
                subtitleSidecarSHA256: "", subtitleSidecarByteSize: 0, subtitleRecordCount: 4,
                clipSidecarSHA256: "", clipSidecarByteSize: 0, clipRecordCount: 2,
                timelineFillerState: nil
            ),
            subtitles: [subtitleRecords[0], persistedGap]
                + Array(subtitleRecords.dropFirst()),
            clips: clipRecords
        )
        // Native silence rows are extra sidecar truth; canonical SRT/FCPXML
        // still pairs against the real cue records only.
        #expect(ContentViewModel.timelineFrameSidecarLinesUpWithCanonical(
            hydrated: hydratedWithGap,
            canonicalSubtitles: canonicalSubtitles,
            canonicalClips: canonicalClips,
            fps: fps
        ))
        // A count mismatch (partial trust forbidden) does not.
        #expect(!ContentViewModel.timelineFrameSidecarLinesUpWithCanonical(
            hydrated: hydrated, canonicalSubtitles: Array(canonicalSubtitles.dropLast()),
            canonicalClips: canonicalClips, fps: fps
        ))
    }
}
