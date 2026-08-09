import AVFoundation
import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Two-phase media-open metadata apply (build-538 "album video open is slow"
/// fix): phase 1 applies the exact timeline-critical core (duration/fps/
/// resolution) as soon as it loads so the timeline presents without waiting
/// for the extended-metadata sweep; phase 2 patches the display-only details
/// (codec, audio summary, source timecode) in afterwards. Each phase emits
/// `media_metadata_load_stage` rows naming its stages and elapsed_ms.
@MainActor
struct MediaMetadataStagedApplyTests {
    @Test func mediaOpenAppliesCoreTimelineThenSupplementDetails() async throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            waveformLoader: { request in Self.neverCompletingWaveform(request) },
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )

        model.loadVideo(from: try Self.fixtureURL())

        // Phase 1: the timeline grid becomes available from the core load.
        await waitForViewModelTasks(until: { model.videoState.totalFrames > 0 })
        #expect(model.videoState.totalFrames > 0)
        #expect(model.videoState.fps > 0)

        // Phase 2: the display-only details land afterwards without resetting
        // the timeline grid.
        let totalFramesAfterCore = model.videoState.totalFrames
        let fpsAfterCore = model.videoState.fps
        await waitForViewModelTasks(until: {
            !model.videoState.details.isAwaitingSupplement
        })
        #expect(model.videoState.details.codec != nil)
        #expect(model.videoState.totalFrames == totalFramesAfterCore)
        #expect(model.videoState.fps == fpsAfterCore)

        // Instrumentation: per-stage rows plus phase totals, core before
        // supplement.
        let stageRows = recorder.events.filter { $0.0 == "media_metadata_load_stage" }
        let stageNames = stageRows.compactMap { row -> String? in
            if case .string(let value)? = row.1["stage"] { return value }
            return nil
        }
        #expect(stageNames.contains("core_asset_properties"))
        #expect(stageNames.contains("core_video_track_properties"))
        #expect(stageNames.contains("core_total"))
        #expect(stageNames.contains("supplement_metadata_items"))
        #expect(stageNames.contains("supplement_details"))
        #expect(stageNames.contains("supplement_total"))
        let coreTotalIndex = try #require(stageNames.firstIndex(of: "core_total"))
        let supplementTotalIndex = try #require(stageNames.firstIndex(of: "supplement_total"))
        #expect(coreTotalIndex < supplementTotalIndex)
        #expect(stageRows.allSatisfy { row in
            if case .int(let elapsed)? = row.1["elapsed_ms"] { return elapsed >= 0 }
            return false
        })

        // The phase-2 apply announces the now-known codec through the codec
        // route diagnostic.
        #expect(recorder.events.contains { event, fields in
            event == "media_codec_route_diagnostic"
                && fields["source"] == .string("video_metadata_details")
        })

        // The timeline apply (cut-boundary store reset) happens with the core
        // apply — before the supplement total — so the timeline never waits
        // for the extended-metadata sweep.
        let orderedEvents = recorder.events.map(\.0)
        let storeUpdatedIndex = try #require(
            orderedEvents.firstIndex(of: "cut_boundary_candidate_store_updated")
        )
        let supplementDiagnosticIndex = try #require(
            recorder.events.firstIndex { event, fields in
                event == "media_codec_route_diagnostic"
                    && fields["source"] == .string("video_metadata_details")
            }
        )
        #expect(storeUpdatedIndex < supplementDiagnosticIndex)

        model.cancelWaveformLoad(resetState: true)
    }

    @Test func staleRequestDropsSupplementApply() async throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            waveformLoader: { request in Self.neverCompletingWaveform(request) },
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )

        model.loadVideo(from: try Self.fixtureURL())
        // Invalidate the request before the staged apply can land.
        model.metadataRequestID = UUID()
        model.metadataLoadTask?.cancel()
        await waitForViewModelTasks()

        // Neither phase applied to the stale presentation.
        #expect(model.videoState.totalFrames == 0)
        #expect(model.videoState.details.codec == nil)

        model.cancelWaveformLoad(resetState: true)
    }

    // MARK: - Helpers

    nonisolated private static func neverCompletingWaveform(
        _ request: WaveformAsyncLoadRequest
    ) -> Task<WaveformAsyncLoadResult, Never> {
        let requestID = request.requestID
        let durationHint = request.durationHint
        return Task.detached(priority: .utility) {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
            return WaveformAsyncLoadResult(
                requestID: requestID,
                waveform: WaveformPeakResult(waveform: [], duration: durationHint ?? 0),
                cache: .empty,
                elapsedMilliseconds: 0,
                isCancelled: true,
                cacheHit: false,
                cacheSource: "cancelled"
            )
        }
    }

    private static func fixtureURL() throws -> URL {
        let bundle = Bundle(for: MediaMetadataStagedApplyFixtureToken.self)
        return try #require(
            bundle.url(
                forResource: "waveform_frame_alignment_5994",
                withExtension: "mov",
                subdirectory: "Fixtures/WaveformFrameAlignment"
            ) ?? bundle.url(
                forResource: "waveform_frame_alignment_5994",
                withExtension: "mov"
            ),
            "Missing waveform frame-alignment fixture movie"
        )
    }
}

private final class MediaMetadataStagedApplyFixtureToken {}
