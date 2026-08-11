import AVFoundation
import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Owner (build 39, device, 영상 정보 with screenshot): on a real reopened
/// project the popup showed only 해상도 and fps — 비디오 코덱 read "알 수 없음"
/// and the video/audio technical rows read "정보 없음".
///
/// The build-39 session log carries the same failure verbatim:
///
/// - `nle_project_open_media_route {clip_count: 1, route: "composition_rebuild"}`
///   then `project_photo_video_restored {source: "photo_library_project"}`;
/// - **zero** `media_metadata_load_stage` rows in the whole session;
/// - `video_info_opened {codec: "Information unknown", container/bitrate/
///   pixel_format/chroma/color_primaries/transfer/ycbcr_matrix/hdr/audio/
///   audio_format: "Information not available"}`.
///
/// Root cause: `videoState.details` is filled only by the media-open staged
/// sweep (`startMetadataLoad`, reachable only from `openLoadedMedia`). A project
/// reopen attaches runtime media and never runs it, so `details` stays `.empty`
/// — and because `.empty.isAwaitingSupplement == false`, the row policy
/// classifies every missing field as "the file declares nothing" instead of
/// "still checking".
///
/// These tests drive the popup's own end-to-end path — store load -> published
/// entries -> section rebuild — for the reopened-project state.
@MainActor
struct VideoInfoProjectReopenMetadataTests {
    // MARK: Reproduction

    @Test func reopenedProjectStateAloneReproducesTheDeviceEmptiness() {
        let state = Self.reopenedProjectState()

        // Exactly the owner's screenshot and the `video_info_opened` row.
        let rows = state.multiclipVideoInfoDetailSections(for: [Self.clip()]).flatMap(\.rows)
        #expect(rows.first { $0.id == "resolution" }?.value == "1920x1080")
        #expect(rows.first { $0.id == "fps" }?.value == "60 fps")
        #expect(rows.first { $0.id == "codec" }?.value == AppUIStrings.videoInfoUnknownValue)
        for id in ["container", "bitrate", "pixel_format", "chroma", "color_primaries",
                   "transfer", "ycbcr", "hdr", "audio", "audio_format"] {
            #expect(rows.first { $0.id == id }?.value == AppUIStrings.videoInfoUnavailableValue)
        }
        // And the presentation says so: nothing was ever read for it.
        #expect(state.hasUnreadSourceDetails)
    }

    // MARK: End-to-end fix

    @Test func popupSourceLoadFillsTheReopenedProjectRowsEndToEnd() async throws {
        let url = try await VideoInfoMetadataFieldResolutionTests.writeH264Fixture(
            name: "video_info_reopen"
        )
        defer { try? FileManager.default.removeItem(at: url) }

        let state = Self.reopenedProjectState()
        let clip = Self.clip(sourceURL: url)
        let store = VideoInfoSourceMetadataStore(log: { _, _ in })
        let references = state.usedVideoSourceReferences(for: [clip])

        // A reopened single-source project does request its source read.
        #expect(references.map(\.key) == [VideoPresentationState.usedVideoSourceKey(for: clip)])

        store.load(references)

        // While the read runs, no row accuses the file.
        let loadingRows = state.multiclipVideoInfoDetailSections(
            for: [clip],
            sourceMetadata: store.entries
        ).flatMap(\.rows)
        #expect(loadingRows.first { $0.id == "codec" }?.value == AppUIStrings.videoInfoCheckingValue)
        #expect(loadingRows.first { $0.id == "container" }?.value == AppUIStrings.videoInfoCheckingValue)
        #expect(!loadingRows.contains { $0.value == AppUIStrings.videoInfoUnavailableValue })
        #expect(!loadingRows.contains { $0.value == AppUIStrings.videoInfoUnknownValue })
        // Frame truth is untouched by the pending read.
        #expect(loadingRows.first { $0.id == "resolution" }?.value == "1920x1080")
        #expect(loadingRows.first { $0.id == "fps" }?.value == "60 fps")

        try await Self.waitForLoadedEntry(in: store, key: references[0].key)

        let rows = state.multiclipVideoInfoDetailSections(
            for: [clip],
            sourceMetadata: store.entries
        ).flatMap(\.rows)
        #expect(rows.first { $0.id == "codec" }?.value.contains("H.264") == true)
        #expect(rows.first { $0.id == "container" }?.value == "MP4")
        #expect(rows.first { $0.id == "chroma" }?.value == "4:2:0")
        #expect(rows.first { $0.id == "pixel_format" }?.value == "yuv420p")
        #expect(rows.first { $0.id == "hdr" }?.value == "SDR")
        #expect(rows.first { $0.id == "file_size" }?.value != AppUIStrings.videoInfoUnavailableValue)
        #expect(rows.first { $0.id == "bitrate" }?.value != AppUIStrings.videoInfoUnavailableValue)
        // The fixture is silent: the summary says so once and the per-field
        // audio rows are hidden rather than repeating 정보 없음 five times.
        #expect(rows.first { $0.id == "audio" }?.value == AppUIStrings.videoInfoNoAudioTrackValue)
        for id in ["audio_format", "audio_sample_rate", "audio_channels",
                   "audio_bitrate", "audio_bit_depth"] {
            #expect(!rows.contains { $0.id == id })
        }
        #expect(!rows.contains { $0.value == AppUIStrings.videoInfoUnknownValue })
        #expect(!rows.contains { $0.value == AppUIStrings.videoInfoCheckingValue })
        // Frame truth is still the project's, never the six-frame source file's.
        #expect(rows.first { $0.id == "resolution" }?.value == "1920x1080")
        #expect(rows.first { $0.id == "fps" }?.value == "60 fps")
    }

    @Test func cancelledPopupLoadCanRestartInsteadOfCheckingForever() async throws {
        let url = try await VideoInfoMetadataFieldResolutionTests.writeH264Fixture(
            name: "video_info_cancel_reload"
        )
        defer { try? FileManager.default.removeItem(at: url) }

        let state = Self.reopenedProjectState()
        let clip = Self.clip(sourceURL: url)
        let key = VideoPresentationState.usedVideoSourceKey(for: clip)
        let recorder = AutomationEventRecorder()
        let store = VideoInfoSourceMetadataStore(
            log: { event, fields in recorder.append(event, fields: fields) }
        )
        let references = state.usedVideoSourceReferences(for: [clip])

        store.load(references)
        #expect(store.entries[key] == .loading)
        store.cancelPendingLoads()
        #expect(store.entries[key] == nil)

        store.load(
            references,
            reconciliationSnapshot: { entries in
                state.videoInfoDiagnosticSnapshot(for: [clip], sourceMetadata: entries)
            }
        )
        try await Self.waitForLoadedEntry(in: store, key: key)
        try await Self.waitForDiagnostic(in: recorder, event: "video_info_metadata_reconciled")

        #expect(recorder.events.filter { $0.0 == "video_info_metadata_reconciled" }.count == 1)
        guard case .loaded(let details) = try #require(store.entries[key]) else {
            Issue.record("restarted metadata load did not settle")
            return
        }
        #expect(details.codec?.contains("H.264") == true)
    }

    @Test func reopenedProjectLogsPendingThenTheExactDisplayedMetadataSnapshot() async throws {
        let url = try await VideoInfoMetadataFieldResolutionTests.writeH264Fixture(
            name: "video_info_reconciled"
        )
        defer { try? FileManager.default.removeItem(at: url) }

        let state = Self.reopenedProjectState()
        let clip = Self.clip(sourceURL: url)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )
        model.videoState = state
        model.nleTimelineClips = [clip]

        model.openVideoInfo()

        let opened = try #require(
            recorder.events.last(where: { $0.0 == "video_info_opened" })?.1
        )
        #expect(opened["status"] == .string("pending"))
        #expect(opened["metadata_status"] == .string("pending"))
        #expect(opened["source_count"] == .int(1))
        #expect(opened["codec"] == nil)
        #expect(opened["container"] == nil)

        let store = VideoInfoSourceMetadataStore(
            log: { event, fields in recorder.append(event, fields: fields) }
        )
        let references = state.usedVideoSourceReferences(for: [clip])
        store.load(
            references,
            reconciliationSnapshot: { entries in
                state.videoInfoDiagnosticSnapshot(for: [clip], sourceMetadata: entries)
            }
        )
        try await Self.waitForLoadedEntry(in: store, key: references[0].key)
        try await Self.waitForDiagnostic(in: recorder, event: "video_info_metadata_reconciled")

        let relevantEvents = recorder.events.filter {
            $0.0 == "video_info_opened" || $0.0 == "video_info_metadata_reconciled"
        }
        #expect(relevantEvents.map(\.0) == [
            "video_info_opened",
            "video_info_metadata_reconciled"
        ])
        let reconciled = try #require(relevantEvents.last?.1)
        #expect(reconciled["status"] == .string("ok"))
        #expect(reconciled["metadata_status"] == .string("resolved"))

        let snapshot = state.videoInfoDiagnosticSnapshot(
            for: [clip],
            sourceMetadata: store.entries
        )
        #expect(reconciled["displayed_row_count"] == .int(snapshot.displayedRows.count))
        #expect(reconciled["displayed_rows"] == .string(snapshot.encodedDisplayedRows))
        #expect(snapshot.displayedRows.first { $0.rowID == "codec" }?.value.contains("H.264") == true)
        #expect(snapshot.displayedRows.first { $0.rowID == "container" }?.value == "MP4")

        // The asynchronous metadata reconciliation is diagnostic/presentation
        // only. Project frame truth stays authoritative.
        #expect(model.videoState.totalFrames == 101_555)
        #expect(model.videoState.normalizedFPS == 60)
        #expect(model.videoState.resolution == CGSize(width: 1920, height: 1080))
    }

    @Test func aPresentationThatAlreadyCarriesItsReadIsNeverOverriddenByTheStore() {
        var mediaOpenDetails = VideoFileExtendedMetadata.empty
        mediaOpenDetails.container = "MOV"
        mediaOpenDetails.codec = "HEVC / H.265"
        mediaOpenDetails.audioTrackCount = 1
        mediaOpenDetails.audioSummary = "1 track | AAC | 2 ch | 48.0 kHz"
        var state = Self.reopenedProjectState()
        state.details = mediaOpenDetails

        var otherSource = VideoFileExtendedMetadata.empty
        otherSource.container = "MP4"
        otherSource.codec = "H.264 / AVC"
        let clip = Self.clip()
        let rows = state.multiclipVideoInfoDetailSections(
            for: [clip],
            sourceMetadata: [VideoPresentationState.usedVideoSourceKey(for: clip): .loaded(otherSource)]
        ).flatMap(\.rows)

        #expect(!state.hasUnreadSourceDetails)
        #expect(rows.first { $0.id == "codec" }?.value == "HEVC / H.265")
        #expect(rows.first { $0.id == "container" }?.value == "MOV")
    }

    // MARK: Photos-backed and unreadable sources

    @Test func photosBackedSourceLoadsThroughTheRuntimeAssetInsteadOfThePhURL() async throws {
        let url = try await VideoInfoMetadataFieldResolutionTests.writeH264Fixture(
            name: "video_info_photos"
        )
        defer { try? FileManager.default.removeItem(at: url) }

        // What a Photos-restored project actually holds: a `ph://` source URL
        // `AVURLAsset` cannot open, plus the runtime asset the editor resolved.
        let photoURL = try #require(URL(string: "ph://8B5C1B0E-6F1E-4E2E-9C2A-2C0E1B1A1D77/L0/001"))
        let withoutAsset = VideoInfoUsedSourceReference(key: "photo", url: photoURL)
        let withAsset = VideoInfoUsedSourceReference(
            key: "photo",
            url: photoURL,
            asset: AVURLAsset(url: url)
        )

        let unresolvable = VideoInfoSourceMetadataStore(log: { _, _ in })
        unresolvable.load([withoutAsset])
        #expect(
            unresolvable.entries["photo"]
                == .unavailable(reason: "non_file_source_url_without_runtime_asset")
        )

        let resolvable = VideoInfoSourceMetadataStore(log: { _, _ in })
        resolvable.load([withAsset])
        try await Self.waitForLoadedEntry(in: resolvable, key: "photo")
        guard case .loaded(let details) = try #require(resolvable.entries["photo"]) else {
            Issue.record("Photos runtime asset did not resolve")
            return
        }
        #expect(details.codec?.contains("H.264") == true)
        #expect(details.container == "MP4")
    }

    @Test func anUnreadableSourceKeepsTheHonestRowsInsteadOfCheckingForever() {
        let state = Self.reopenedProjectState()
        let clip = Self.clip()
        let rows = state.multiclipVideoInfoDetailSections(
            for: [clip],
            sourceMetadata: [
                VideoPresentationState.usedVideoSourceKey(for: clip): .unavailable(reason: "no_source_url")
            ]
        ).flatMap(\.rows)

        #expect(rows.first { $0.id == "codec" }?.value == AppUIStrings.videoInfoUnknownValue)
        #expect(!rows.contains { $0.value == AppUIStrings.videoInfoCheckingValue })
    }

    // MARK: Device-check diagnostic

    @Test func theStoreEmitsOneBoundedDiagnosticRowPerPopup() async throws {
        let url = try await VideoInfoMetadataFieldResolutionTests.writeH264Fixture(
            name: "video_info_diagnostic"
        )
        defer { try? FileManager.default.removeItem(at: url) }

        let recorder = AutomationEventRecorder()
        let store = VideoInfoSourceMetadataStore(
            log: { event, fields in recorder.append(event, fields: fields) }
        )
        let missing = try #require(URL(string: "ph://missing/L0/001"))
        store.load([
            VideoInfoUsedSourceReference(key: "file", url: url),
            VideoInfoUsedSourceReference(key: "photo", url: missing)
        ])
        try await Self.waitForLoadedEntry(in: store, key: "file")
        try await Self.waitForDiagnostic(in: recorder)

        let rows = recorder.events.filter { $0.0 == "video_info_source_metadata_loaded" }
        #expect(rows.count == 1)
        let fields = try #require(rows.first?.1)
        #expect(fields["source_count"] == .int(2))
        #expect(fields["loaded_source_count"] == .int(1))
        #expect(fields["unavailable_source_count"] == .int(1))
        #expect(fields["status"] == .string("partial"))
        #expect(fields["reason"] == .string("non_file_source_url_without_runtime_asset"))
        #expect(fields["runtime_asset_source_count"] == .int(0))
        #expect(fields["non_file_url_source_count"] == .int(1))
        // Per-source resolved-field counts, bounded so a many-source timeline
        // cannot grow the field without limit.
        let perSource = try #require(fields["per_source_resolved_field_counts"])
        guard case .string(let counts) = perSource else {
            Issue.record("per_source_resolved_field_counts is not a string")
            return
        }
        let parts = counts.split(separator: ",").map(String.init)
        #expect(parts.count == 2)
        #expect((Int(parts[0]) ?? 0) > 0)
        #expect(parts[1] == "0")
        let resolvedFieldCount = try #require(fields["resolved_field_count"])
        #expect(resolvedFieldCount == .int(Int(parts[0]) ?? 0))
        #expect(VideoInfoSourceMetadataStore.diagnosticSourceDetailLimit > 0)
    }

    @Test func resolvedFieldCountCountsOnlyTheFieldsTheReadAnswered() {
        var details = VideoFileExtendedMetadata.empty
        details.container = "MP4"
        details.codec = "H.264 / AVC"
        details.audioTrackCount = 0

        #expect(details.resolvedFieldCount == 3)
        #expect(VideoFileExtendedMetadata.empty.resolvedFieldCount == 0)
    }

    // MARK: Fixtures

    /// The exact presentation a reopened project leaves behind: real frame
    /// truth, no source metadata at all.
    private static func reopenedProjectState() -> VideoPresentationState {
        VideoPresentationState(
            currentTime: 0,
            duration: 1_692.5833333333333,
            currentFrame: 0,
            totalFrames: 101_555,
            fps: 60,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "How to Filter Your Ideal Type A Married Person's Guide.mp4",
            details: .empty
        )
    }

    private static func clip(sourceURL: URL? = nil) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: "reopened",
            order: 0,
            kind: .video,
            sourceURL: sourceURL ?? URL(fileURLWithPath: "/tmp/reopened_project_source.mp4"),
            displayName: "How to Filter Your Ideal Type A Married Person's Guide.mp4",
            timelineStartFrame: 0,
            timelineEndFrame: 101_555,
            timelineStart: 0,
            timelineEnd: 1_692.5833333333333,
            sourceFrameCount: 101_555,
            sourceDuration: 1_692.5833333333333,
            fps: 60,
            sourceSize: CGSize(width: 1920, height: 1080)
        )
    }

    private static func waitForLoadedEntry(
        in store: VideoInfoSourceMetadataStore,
        key: String
    ) async throws {
        for _ in 0..<400 {
            if case .loaded(let details) = store.entries[key], !details.isAwaitingSupplement {
                return
            }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        Issue.record("source metadata never landed for \(key)")
    }

    private static func waitForDiagnostic(
        in recorder: AutomationEventRecorder,
        event: String = "video_info_source_metadata_loaded"
    ) async throws {
        for _ in 0..<400 {
            if recorder.events.contains(where: { $0.0 == event }) {
                return
            }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        Issue.record("\(event) was never emitted")
    }
}
