import AVFoundation
import CoreGraphics
import Foundation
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
