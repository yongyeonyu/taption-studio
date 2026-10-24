import AVFoundation
import CoreGraphics
import Foundation
import FinalierProjectFormatKit
import Testing
@testable import Taption

/// rev430 — pure split, direct-source, zero-composition classifier and route.
///
/// A pure same-source clip split inserts a cut boundary only, so a single
/// direct-loaded-source timeline keeps emitting byte-identical media. These focused
/// tests pin the strict identity classifier (true case plus every disqualifying
/// case), the split-invariant media-output signature, and the manual-split runtime
/// route that keeps the current player / waveform request and exports the original
/// source with no AVComposition rebuild.
@MainActor
struct NLEPureSplitMediaTests {
    private let sourcePath = "/tmp/rev430-pure-split.mov"

    private func splitHalves(instanceID: String = "instance-a") -> [AISSProjectMappedClip] {
        [
            makeNLESaveClip(
                id: "clip_a",
                order: 0,
                sourcePath: sourcePath,
                startFrame: 0,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120,
                sourceInstanceID: instanceID
            ),
            makeNLESaveClip(
                id: "clip_a_cut_60",
                order: 1,
                sourcePath: sourcePath,
                startFrame: 60,
                endFrame: 120,
                sourceStartFrame: 60,
                sourceEndFrame: 120,
                sourceMediaFrameCount: 120,
                sourceInstanceID: instanceID
            )
        ]
    }

    // MARK: - Classifier true case

    @Test func pureSameSourceSplitIsSingleLoadedSourceIdentity() {
        #expect(ContentViewModel.nleTimelineOutputMatchesSingleLoadedSource(clips: splitHalves()))
    }

    // MARK: - Classifier false cases (any one violated condition → composition path)

    @Test func trimmedTailIsNotSingleLoadedSourceIdentity() {
        // The final clip stops short of the media length (a real trim).
        let clips = [
            makeNLESaveClip(
                id: "clip_a", order: 0, sourcePath: sourcePath,
                startFrame: 0, endFrame: 60,
                sourceStartFrame: 0, sourceEndFrame: 60,
                sourceMediaFrameCount: 120, sourceInstanceID: "instance-a"
            ),
            makeNLESaveClip(
                id: "clip_b", order: 1, sourcePath: sourcePath,
                startFrame: 60, endFrame: 110,
                sourceStartFrame: 60, sourceEndFrame: 110,
                sourceMediaFrameCount: 120, sourceInstanceID: "instance-a"
            )
        ]
        #expect(!ContentViewModel.nleTimelineOutputMatchesSingleLoadedSource(clips: clips))
    }

    @Test func reorderedSourceIsNotSingleLoadedSourceIdentity() {
        // Timeline order does not match source order (second half plays first).
        let clips = [
            makeNLESaveClip(
                id: "clip_a", order: 0, sourcePath: sourcePath,
                startFrame: 0, endFrame: 60,
                sourceStartFrame: 60, sourceEndFrame: 120,
                sourceMediaFrameCount: 120, sourceInstanceID: "instance-a"
            ),
            makeNLESaveClip(
                id: "clip_b", order: 1, sourcePath: sourcePath,
                startFrame: 60, endFrame: 120,
                sourceStartFrame: 0, sourceEndFrame: 60,
                sourceMediaFrameCount: 120, sourceInstanceID: "instance-a"
            )
        ]
        #expect(!ContentViewModel.nleTimelineOutputMatchesSingleLoadedSource(clips: clips))
    }

    @Test func timelineGapIsNotSingleLoadedSourceIdentity() {
        // A gap on the timeline between the two clips.
        let clips = [
            makeNLESaveClip(
                id: "clip_a", order: 0, sourcePath: sourcePath,
                startFrame: 0, endFrame: 60,
                sourceStartFrame: 0, sourceEndFrame: 60,
                sourceMediaFrameCount: 120, sourceInstanceID: "instance-a"
            ),
            makeNLESaveClip(
                id: "clip_b", order: 1, sourcePath: sourcePath,
                startFrame: 70, endFrame: 130,
                sourceStartFrame: 60, sourceEndFrame: 120,
                sourceMediaFrameCount: 120, sourceInstanceID: "instance-a"
            )
        ]
        #expect(!ContentViewModel.nleTimelineOutputMatchesSingleLoadedSource(clips: clips))
    }

    @Test func sourceOverlapIsNotSingleLoadedSourceIdentity() {
        // Gapless timeline but the source ranges overlap.
        let clips = [
            makeNLESaveClip(
                id: "clip_a", order: 0, sourcePath: sourcePath,
                startFrame: 0, endFrame: 60,
                sourceStartFrame: 0, sourceEndFrame: 60,
                sourceMediaFrameCount: 110, sourceInstanceID: "instance-a"
            ),
            makeNLESaveClip(
                id: "clip_b", order: 1, sourcePath: sourcePath,
                startFrame: 60, endFrame: 110,
                sourceStartFrame: 50, sourceEndFrame: 110,
                sourceMediaFrameCount: 110, sourceInstanceID: "instance-a"
            )
        ]
        #expect(!ContentViewModel.nleTimelineOutputMatchesSingleLoadedSource(clips: clips))
    }

    @Test func multiSourceIsNotSingleLoadedSourceIdentity() {
        // Two different source files concatenated.
        let clips = [
            makeNLESaveClip(
                id: "clip_a", order: 0, sourcePath: "/tmp/first.mov",
                startFrame: 0, endFrame: 60,
                sourceStartFrame: 0, sourceEndFrame: 60,
                sourceMediaFrameCount: 60, sourceInstanceID: "instance-a"
            ),
            makeNLESaveClip(
                id: "clip_b", order: 1, sourcePath: "/tmp/second.mov",
                startFrame: 60, endFrame: 120,
                sourceStartFrame: 0, sourceEndFrame: 60,
                sourceMediaFrameCount: 60, sourceInstanceID: "instance-b"
            )
        ]
        #expect(!ContentViewModel.nleTimelineOutputMatchesSingleLoadedSource(clips: clips))
    }

    @Test func differentSourceInstanceIsNotSingleLoadedSourceIdentity() {
        // Same file URL, but two independent media-adds (distinct instance lineage).
        // Contiguity/coverage look identical to a split, so ONLY the instance-id
        // check keeps this off the zero-composition route.
        let clips = [
            makeNLESaveClip(
                id: "clip_a", order: 0, sourcePath: sourcePath,
                startFrame: 0, endFrame: 60,
                sourceStartFrame: 0, sourceEndFrame: 60,
                sourceMediaFrameCount: 120, sourceInstanceID: "instance-a"
            ),
            makeNLESaveClip(
                id: "clip_b", order: 1, sourcePath: sourcePath,
                startFrame: 60, endFrame: 120,
                sourceStartFrame: 60, sourceEndFrame: 120,
                sourceMediaFrameCount: 120, sourceInstanceID: "instance-b"
            )
        ]
        #expect(!ContentViewModel.nleTimelineOutputMatchesSingleLoadedSource(clips: clips))
    }

    @Test func singleUntrimmedClipIsNotYetSplitIdentity() {
        // A single untrimmed clip already plays/exports through the direct source, so
        // the (>1 clip) zero-composition classifier does not apply.
        let clips = [
            makeNLESaveClip(
                id: "clip_a", order: 0, sourcePath: sourcePath,
                startFrame: 0, endFrame: 120,
                sourceStartFrame: 0, sourceEndFrame: 120,
                sourceMediaFrameCount: 120, sourceInstanceID: "instance-a"
            )
        ]
        #expect(!ContentViewModel.nleTimelineOutputMatchesSingleLoadedSource(clips: clips))
    }

    // MARK: - Split signature invariance (cut position never enters identity)

    @Test func splitSignatureIsInvariantToCutPositionButNotToTrim() {
        let whole = [
            makeNLESaveClip(
                id: "clip_a", order: 0, sourcePath: sourcePath,
                startFrame: 0, endFrame: 120,
                sourceStartFrame: 0, sourceEndFrame: 120,
                sourceMediaFrameCount: 120, sourceInstanceID: "instance-a"
            )
        ]
        func split(at cut: Int) -> [AISSProjectMappedClip] {
            [
                makeNLESaveClip(
                    id: "clip_a", order: 0, sourcePath: sourcePath,
                    startFrame: 0, endFrame: cut,
                    sourceStartFrame: 0, sourceEndFrame: cut,
                    sourceMediaFrameCount: 120, sourceInstanceID: "instance-a"
                ),
                makeNLESaveClip(
                    id: "clip_a_cut", order: 1, sourcePath: sourcePath,
                    startFrame: cut, endFrame: 120,
                    sourceStartFrame: cut, sourceEndFrame: 120,
                    sourceMediaFrameCount: 120, sourceInstanceID: "instance-a"
                )
            ]
        }
        let wholeSignature = ContentViewModel.nleMediaOutputSignature(clips: whole, timelineFPS: 30)
        // Every cut position coalesces back to the same media-output signature.
        #expect(ContentViewModel.nleMediaOutputSignature(clips: split(at: 40), timelineFPS: 30) == wholeSignature)
        #expect(ContentViewModel.nleMediaOutputSignature(clips: split(at: 80), timelineFPS: 30) == wholeSignature)
        // And the split proves media-unchanged in both directions.
        #expect(ContentViewModel.nleMediaOutputUnchanged(
            previousClips: whole, updatedClips: split(at: 40), timelineFPS: 30
        ))
        #expect(ContentViewModel.nleMediaOutputUnchanged(
            previousClips: split(at: 80), updatedClips: whole, timelineFPS: 30
        ))
        // A genuine trim (dropping the tail) changes the signature.
        let trimmed = [
            makeNLESaveClip(
                id: "clip_a", order: 0, sourcePath: sourcePath,
                startFrame: 0, endFrame: 100,
                sourceStartFrame: 0, sourceEndFrame: 100,
                sourceMediaFrameCount: 120, sourceInstanceID: "instance-a"
            )
        ]
        #expect(!ContentViewModel.nleMediaOutputUnchanged(
            previousClips: whole, updatedClips: trimmed, timelineFPS: 30
        ))
    }

    // MARK: - Manual-split runtime route (zero rebuild + original-source export)

    @Test func manualPureSplitKeepsPlayerWaveformAndExportsOriginalSource() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let sourceURL = URL(fileURLWithPath: sourcePath)
        appendNLEMetadataClip(
            to: model,
            sourceName: sourceURL.lastPathComponent,
            sourceURL: sourceURL,
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        // Production media-open records the loaded file; the lightweight metadata
        // helper does not, so set it to mirror a real single-source load.
        model.selectedVideoURL = sourceURL

        let waveformRequestBefore = model.waveformRequestID
        let clipID = try #require(model.nleTimelineClips.first?.id)

        #expect(model.splitNLEClip(clipID, atFrame: 60))
        #expect(model.nleTimelineClips.count == 2)

        // Zero-rebuild route: no composition rebuild started for a pure single-source
        // split, and the resident waveform request id is untouched (no reload).
        #expect(recorder.events.filter { $0.0 == "nle_multisource_composition_rebuild_started" }.isEmpty)
        #expect(model.waveformRequestID == waveformRequestBefore)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_split_media_preserved"
                && fields["pure_same_source_split"] == .bool(true)
                && fields["single_loaded_source_identity"] == .bool(true)
                && fields["composition_rebuild_requested"] == .bool(false)
                && fields["waveform_reload_requested"] == .bool(false)
                && fields["waveform_request_id"] == .string(waveformRequestBefore.uuidString)
                && fields["status"] == .string("zero_rebuild_zero_recompute")
        })

        // The raw (potentially giant) waveform cache key is no longer logged — only a
        // digest and a length, and the cut position never enters that identity.
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_split_media_preserved"
                && fields["waveform_cache_key_digest"] == .string("none")
                && fields["waveform_cache_key_length"] == .int(0)
                && fields["previous_waveform_cache_key"] == nil
                && fields["waveform_cache_key"] == nil
        })

        // Export identity: a pure split still burns from the ORIGINAL loaded source
        // (no composition override was built).
        #expect(model.nleTimelineOutputMatchesSingleLoadedSource)
        guard case .fileURL(let exportURL)? = model.burnedSubtitleVideoExportSource else {
            Issue.record("Expected the original loaded file as the pure-split export source.")
            return
        }
        #expect(exportURL == sourceURL)
    }
}

/// rev430 atomic B — existing pure-split project OPEN direct-source fast path.
///
/// Reopening a saved same-source clip-split project restores the per-clip model through
/// `replaceNLETimeline`. When the restored clips are a strict pure single-loaded-source
/// full-length identity AND the loaded playback selection is that same on-disk file, the
/// open must serve playback/waveform/export through the ORIGINAL file player once and
/// must NOT build the N-segment AVComposition. These tests pin the direct route (zero
/// composition rebuild), the loaded-source-mismatch and every classifier-false fallback
/// to the composition route (rebuild 1), and that a repeated reopen leaves no stale
/// composition override behind.
@MainActor
struct NLEPureSplitProjectOpenMediaTests {
    private func pureSplitClips(
        count: Int,
        sourcePath: String,
        instanceID: String = "instance-open",
        segmentFrames: Int = 10
    ) -> [AISSProjectMappedClip] {
        (0..<count).map { index in
            makeNLESaveClip(
                id: index == 0 ? "clip_open" : "clip_open_cut_\(index)",
                order: index,
                sourcePath: sourcePath,
                startFrame: index * segmentFrames,
                endFrame: (index + 1) * segmentFrames,
                sourceStartFrame: index * segmentFrames,
                sourceEndFrame: (index + 1) * segmentFrames,
                sourceMediaFrameCount: count * segmentFrames,
                sourceInstanceID: instanceID
            )
        }
    }

    // MARK: - Direct route (314-clip pure load → rebuild 0)

    @Test func pureSplitProjectOpenTakesDirectSourceRouteWithZeroCompositionRebuild() async throws {
        let recorder = AutomationEventRecorder()
        // The real source stays a tiny fixture; the 314-clip identity is metadata-driven
        // (the classifier walks the clip model, not the file), and the direct route opens
        // the original file exactly once — no per-clip composition segment is built. The
        // 1,000-subtitle shape is orthogonal to the media route, so it is not modelled.
        let sourceURL = temporaryNLEVideoURL(filename: "rev430b-pure-open.mov")
        try await makeTinyNLEVideo(at: sourceURL, frameCount: 30)
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        let clips = pureSplitClips(count: 314, sourcePath: sourceURL.path)
        model.videoState = .empty
        model.selectedVideoURL = sourceURL
        model.replaceNLETimeline(with: clips, selectedClipID: clips.first?.id, primaryFPS: 30)

        let routeEvent = recorder.events.last { $0.0 == "nle_project_open_media_route" }
        #expect(routeEvent?.1["route"] == .string("direct_source_identity"))
        #expect(routeEvent?.1["clip_count"] == .int(314))
        #expect(routeEvent?.1["composition_rebuild_requested"] == .bool(false))
        #expect(routeEvent?.1["nle_multisource_composition_rebuild_requested"] == .int(0))
        #expect(routeEvent?.1["nle_multisource_composition_rebuild_completed"] == .int(0))
        #expect(routeEvent?.1["single_loaded_source_identity"] == .bool(true))
        #expect(routeEvent?.1["player_present"] == .bool(false))
        #expect(routeEvent?.1["status"] == .string("player_preparation_scheduled"))
        // Player asset identity is recorded as a stable digest, never the raw URL/key.
        guard case .string(let digest)? = routeEvent?.1["player_asset_identity_digest"] else {
            Issue.record("Expected a player asset identity digest.")
            return
        }
        #expect(digest != "none")
        #expect(digest.count <= 16)
        #expect(digest != ContentViewModel.nleRuntimeSourceKey(for: sourceURL))
        #expect(!digest.contains(sourceURL.path))

        // No composition rebuild was ever requested or started for a pure single-source
        // reopen — the direct source player is ready instead.
        #expect(!recorder.events.contains { $0.0 == "nle_multisource_composition_rebuild_started" })
        #expect(!recorder.events.contains { $0.0 == "nle_multisource_composition_rebuild_completed" })
        await model.directProjectOpenPlayerPreparationTask?.value
        #expect(model.player != nil)
        #expect(recorder.events.contains { event, fields in
            event == "nle_project_open_media_route"
                && fields["status"] == .string("direct_source_ready")
                && fields["player_present"] == .bool(true)
        })
        #expect(model.loadedMediaRuntimeOverrides == nil)

        // Burned export uses the ORIGINAL loaded file (no composition override built).
        #expect(model.nleTimelineOutputMatchesSingleLoadedSource)
        guard case .fileURL(let exportURL)? = model.burnedSubtitleVideoExportSource else {
            Issue.record("Expected the original loaded file as the direct-open export source.")
            return
        }
        #expect(exportURL == sourceURL)
        await waitForViewModelTasks()
    }

    // MARK: - Loaded-source mismatch + every classifier-false case → composition route

    @Test func loadedSourceMismatchAndFalseCasesFallBackToCompositionRebuild() async throws {
        let sourceURL = temporaryNLEVideoURL(filename: "rev430b-false-primary.mov")
        let otherURL = temporaryNLEVideoURL(filename: "rev430b-false-other.mov")
        try await makeTinyNLEVideo(at: sourceURL, frameCount: 60)
        try await makeTinyNLEVideo(at: otherURL, frameCount: 60)

        func pure(_ instanceID: String) -> [AISSProjectMappedClip] {
            pureSplitClips(count: 3, sourcePath: sourceURL.path, instanceID: instanceID, segmentFrames: 20)
        }

        struct Scenario {
            let name: String
            let clips: [AISSProjectMappedClip]
            let selected: URL?
        }

        let scenarios: [Scenario] = [
            // Loaded-source mismatch: a pure single-source identity, but nothing loaded.
            Scenario(name: "no_loaded_source", clips: pure("instance-open"), selected: nil),
            // Loaded-source mismatch: the loaded file is a DIFFERENT source than the clips.
            Scenario(name: "different_loaded_source", clips: pure("instance-open"), selected: otherURL),
            // Independently re-added same-file instances: contiguous full cover, but
            // a distinct sourceInstanceID per clip (the Taption sidecar preserves the
            // separate lineage; reconstruction shares a token only within one asset
            // resource, never across independent re-adds).
            Scenario(
                name: "different_source_instance",
                clips: (0..<3).map { index in
                    makeNLESaveClip(
                        id: "clip_\(index)", order: index, sourcePath: sourceURL.path,
                        startFrame: index * 20, endFrame: (index + 1) * 20,
                        sourceStartFrame: index * 20, sourceEndFrame: (index + 1) * 20,
                        sourceMediaFrameCount: 60, sourceInstanceID: "instance-\(index)"
                    )
                },
                selected: sourceURL
            ),
            // Trimmed tail: the timeline covers only [0..40] of a 60-frame media.
            Scenario(
                name: "trimmed_tail",
                clips: [
                    makeNLESaveClip(
                        id: "clip_0", order: 0, sourcePath: sourceURL.path,
                        startFrame: 0, endFrame: 20, sourceStartFrame: 0, sourceEndFrame: 20,
                        sourceMediaFrameCount: 60, sourceInstanceID: "instance-open"
                    ),
                    makeNLESaveClip(
                        id: "clip_1", order: 1, sourcePath: sourceURL.path,
                        startFrame: 20, endFrame: 40, sourceStartFrame: 20, sourceEndFrame: 40,
                        sourceMediaFrameCount: 60, sourceInstanceID: "instance-open"
                    )
                ],
                selected: sourceURL
            ),
            // Multi-source concatenation.
            Scenario(
                name: "multi_source",
                clips: [
                    makeNLESaveClip(
                        id: "clip_a", order: 0, sourcePath: sourceURL.path,
                        startFrame: 0, endFrame: 30, sourceStartFrame: 0, sourceEndFrame: 30,
                        sourceMediaFrameCount: 30, sourceInstanceID: "instance-a"
                    ),
                    makeNLESaveClip(
                        id: "clip_b", order: 1, sourcePath: otherURL.path,
                        startFrame: 30, endFrame: 60, sourceStartFrame: 0, sourceEndFrame: 30,
                        sourceMediaFrameCount: 30, sourceInstanceID: "instance-b"
                    )
                ],
                selected: sourceURL
            )
        ]

        for scenario in scenarios {
            let recorder = AutomationEventRecorder()
            let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            })
            model.videoState = .empty
            if let selected = scenario.selected {
                model.selectedVideoURL = selected
            }
            model.replaceNLETimeline(
                with: scenario.clips,
                selectedClipID: scenario.clips.first?.id,
                primaryFPS: 30
            )

            let routeEvent = recorder.events.last { $0.0 == "nle_project_open_media_route" }
            #expect(
                routeEvent?.1["route"] == .string("composition_rebuild"),
                "\(scenario.name) should take the composition route"
            )
            #expect(
                !recorder.events.contains { event, fields in
                    event == "nle_project_open_media_route"
                        && fields["route"] == .string("direct_source_identity")
                },
                "\(scenario.name) must not take the direct route"
            )
            #expect(
                recorder.events.contains { $0.0 == "nle_multisource_composition_rebuild_started" },
                "\(scenario.name) should start one composition rebuild"
            )
            await waitForViewModelTasks()
        }
    }

    // MARK: - Repeated reopen leaves no stale composition override

    @Test func repeatedReopenClearsStaleCompositionOverride() async throws {
        let recorder = AutomationEventRecorder()
        let sourceURL = temporaryNLEVideoURL(filename: "rev430b-reopen.mov")
        try await makeTinyNLEVideo(at: sourceURL, frameCount: 40)
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        // A prior multi-source project left a composition export/waveform override
        // resident; a clean pure-split reopen must drop it so nothing stale leaks through.
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: nil,
            waveformSourceID: "nle_multisource_composition",
            waveformCacheKey: "stale_prior_project_key"
        )
        model.videoState = .empty
        model.selectedVideoURL = sourceURL
        let clips = pureSplitClips(count: 4, sourcePath: sourceURL.path)
        model.replaceNLETimeline(with: clips, selectedClipID: clips.first?.id, primaryFPS: 30)
        await model.directProjectOpenPlayerPreparationTask?.value

        // The direct route cleared the stale composition override and prepared the
        // original file player.
        #expect(model.loadedMediaRuntimeOverrides == nil)
        #expect(model.player != nil)
        let routeEvent = recorder.events.last { $0.0 == "nle_project_open_media_route" }
        #expect(routeEvent?.1["route"] == .string("direct_source_identity"))
        #expect(!recorder.events.contains { $0.0 == "nle_multisource_composition_rebuild_started" })
        guard case .fileURL(let exportURL)? = model.burnedSubtitleVideoExportSource else {
            Issue.record("Expected the original file export source after a clean direct reopen.")
            return
        }
        #expect(exportURL == sourceURL)

        // Reopen the same identity a second time — still direct, still no stale override.
        model.replaceNLETimeline(with: clips, selectedClipID: clips.first?.id, primaryFPS: 30)
        await model.directProjectOpenPlayerPreparationTask?.value
        #expect(model.loadedMediaRuntimeOverrides == nil)
        #expect(model.player != nil)
        #expect(!recorder.events.contains { $0.0 == "nle_multisource_composition_rebuild_started" })
        await waitForViewModelTasks()
    }
}

/// rev430 atomic C — a REAL saved FCPXML pure split reopened through the full
/// `loadFCPXMLProject` chain (write sidecar → parse → reconstruct → replaceNLETimeline).
/// The sidecar preserves the shared source-instance lineage and real media length the
/// interoperable FCPXML spine drops, so the reconstructed spine is a strict pure
/// single-loaded-source identity and the open serves the ORIGINAL file player once
/// instead of building the N-segment composition. Tail-trim and independent same-URL
/// re-adds must still take the composition route via that restored lineage.
@MainActor
struct NLEPureSplitFCPXMLReopenLineageTests {
    private func writeSavedProject(
        at projectURL: URL,
        videoURL: URL,
        mappedClips: [AISSProjectMappedClip],
        totalMediaFrames: Int
    ) throws {
        let video = FinalCutProjectExportVideo(
            fileURL: videoURL,
            displayName: videoURL.lastPathComponent,
            duration: FrameClockSync.time(for: totalMediaFrames, fps: 30),
            fps: 30,
            width: 160,
            height: 90
        )
        let exportClips = FinalCutProjectExport.exportClips(from: mappedClips)
        _ = try FinalierTestSupport.write(
            to: projectURL,
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 0.1, end: 0.4, text: "hi")],
            clips: exportClips,
            environment: .empty,
            styleSettings: SubtitleStyleSettings()
        )
    }

    private func routeEvent(
        _ recorder: AutomationEventRecorder
    ) -> (String, [String: AutomationLogValue])? {
        recorder.events.last { $0.0 == "nle_project_open_media_route" }
    }

    // MARK: - Genuine pure split → direct route with restored shared lineage

    @Test func savedPureSplitFCPXMLReopenTakesDirectRouteViaSidecarLineage() async throws {
        let videoURL = temporaryNLEVideoURL(filename: "rev430c-pure.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)
        let projectURL = videoURL.deletingLastPathComponent().appendingPathComponent("PureSplit.finalier")

        // One 60-frame source cut into 6 contiguous pieces sharing one instance — a
        // genuine pure split (cover == media).
        let mappedClips = (0..<6).map { index in
            makeNLESaveClip(
                id: index == 0 ? "cut" : "cut_\(index)",
                order: index,
                sourcePath: videoURL.path,
                startFrame: index * 10,
                endFrame: (index + 1) * 10,
                sourceStartFrame: index * 10,
                sourceEndFrame: (index + 1) * 10,
                sourceMediaFrameCount: 60,
                sourceInstanceID: "pure-split-instance"
            )
        }
        try writeSavedProject(at: projectURL, videoURL: videoURL, mappedClips: mappedClips, totalMediaFrames: 60)

        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.loadFinalierProject(from: projectURL)

        // Direct route fired — no composition build for a pure single-source reopen.
        #expect(routeEvent(recorder)?.1["route"] == .string("direct_source_identity"))
        #expect(routeEvent(recorder)?.1["composition_rebuild_requested"] == .bool(false))
        #expect(!recorder.events.contains { $0.0 == "nle_multisource_composition_rebuild_started" })
        #expect(model.loadedMediaRuntimeOverrides == nil)
        await model.directProjectOpenPlayerPreparationTask?.value
        #expect(model.player != nil)

        // The shared lineage was restored from the sidecar (one non-empty token
        // across all restored clips) and the timeline is a single-loaded-source identity.
        #expect(model.nleTimelineClips.count == 6)
        #expect(Set(model.nleTimelineClips.map(\.sourceInstanceID)).count == 1)
        #expect(model.nleTimelineClips.first?.sourceInstanceID.isEmpty == false)
        #expect(model.nleTimelineOutputMatchesSingleLoadedSource)

        // Burned export uses the ORIGINAL loaded file (no composition override built).
        guard case .fileURL(let exportURL)? = model.burnedSubtitleVideoExportSource else {
            Issue.record("Expected the original loaded file as the direct-open export source.")
            return
        }
        #expect(exportURL.lastPathComponent == videoURL.lastPathComponent)
        await waitForViewModelTasks()
    }

    // MARK: - Tail-trimmed split → composition route (real media length guards it)

    @Test func savedTailTrimmedSplitFCPXMLReopenTakesCompositionRoute() async throws {
        let videoURL = temporaryNLEVideoURL(filename: "rev430c-trim.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)
        let projectURL = videoURL.deletingLastPathComponent().appendingPathComponent("TrimSplit.finalier")

        // Split covering only [0,50] of a real 60-frame media — a genuine tail trim.
        // The sidecar preserves the real 60-frame media length, so the reopened
        // classifier can tell this is NOT a full-length identity.
        let mappedClips = (0..<5).map { index in
            makeNLESaveClip(
                id: index == 0 ? "cut" : "cut_\(index)",
                order: index,
                sourcePath: videoURL.path,
                startFrame: index * 10,
                endFrame: (index + 1) * 10,
                sourceStartFrame: index * 10,
                sourceEndFrame: (index + 1) * 10,
                sourceMediaFrameCount: 60,
                sourceInstanceID: "trim-split-instance"
            )
        }
        try writeSavedProject(at: projectURL, videoURL: videoURL, mappedClips: mappedClips, totalMediaFrames: 60)

        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.loadFinalierProject(from: projectURL)

        #expect(routeEvent(recorder)?.1["route"] == .string("composition_rebuild"))
        #expect(!recorder.events.contains { event, fields in
            event == "nle_project_open_media_route"
                && fields["route"] == .string("direct_source_identity")
        })
        #expect(recorder.events.contains { $0.0 == "nle_multisource_composition_rebuild_started" })
        #expect(!model.nleTimelineOutputMatchesSingleLoadedSource)
        await waitForViewModelTasks()
    }

    // MARK: - Independent same-URL re-adds → composition route (distinct lineage)

    @Test func savedDistinctReaddSameURLFCPXMLReopenTakesCompositionRoute() async throws {
        let videoURL = temporaryNLEVideoURL(filename: "rev430c-readd.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)
        let projectURL = videoURL.deletingLastPathComponent().appendingPathComponent("Readd.finalier")

        // Two independent adds of the SAME file, tiling [0,60] contiguously. Geometry
        // alone looks like a split, so ONLY the preserved distinct instance ids keep
        // this off the direct route.
        let mappedClips = [
            makeNLESaveClip(
                id: "add_a", order: 0, sourcePath: videoURL.path,
                startFrame: 0, endFrame: 30, sourceStartFrame: 0, sourceEndFrame: 30,
                sourceMediaFrameCount: 60, sourceInstanceID: "readd-a"
            ),
            makeNLESaveClip(
                id: "add_b", order: 1, sourcePath: videoURL.path,
                startFrame: 30, endFrame: 60, sourceStartFrame: 30, sourceEndFrame: 60,
                sourceMediaFrameCount: 60, sourceInstanceID: "readd-b"
            )
        ]
        try writeSavedProject(at: projectURL, videoURL: videoURL, mappedClips: mappedClips, totalMediaFrames: 60)

        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.loadFinalierProject(from: projectURL)

        // The distinct lineage survived the round trip, so the two same-URL instances
        // never collapse to a single-loaded-source identity.
        #expect(Set(model.nleTimelineClips.map(\.sourceInstanceID)).count == 2)
        #expect(routeEvent(recorder)?.1["route"] == .string("composition_rebuild"))
        #expect(!recorder.events.contains { event, fields in
            event == "nle_project_open_media_route"
                && fields["route"] == .string("direct_source_identity")
        })
        #expect(!model.nleTimelineOutputMatchesSingleLoadedSource)
        await waitForViewModelTasks()
    }
}
