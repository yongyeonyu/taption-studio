import AVFoundation
import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Producer-model waveform reuse: a timeline edit must re-slice the resident
/// source peaks, never re-decode. These tests pin the exact peak-index mapping,
/// the run coalescing shared with `NLEMultisourceCompositionBuilder`, and every
/// fail-closed guard that sends an unprovable topology back to extraction.
struct NLEWaveformDerivedAssemblyTests {
    private static let pointsPerSecond = 100
    private static let sourceMediaFrameCount = 300
    private static let sourceDuration: TimeInterval = 10
    private static let sourcePath = "/tmp/nle-derived-assembly/source.mov"
    private static let sourceKey = "canonical|source.mov|1|2"

    /// Repeating 0...1 ramp: every 100-peak window contains 1.0, so the
    /// assembly's final normalize is the identity and slices can be compared
    /// value for value.
    private static func makeSourcePeaks(count: Int = 1_000) -> [Float] {
        (0..<count).map { Float($0 % 100) / 99 }
    }

    private static func makeSourceDomain(
        peaks: [Float] = makeSourcePeaks(),
        coveredRanges: [Range<Int>]? = nil
    ) throws -> NLEWaveformSourcePeakDomain {
        try #require(
            NLEWaveformSourcePeakDomain(
                pointsPerSecond: pointsPerSecond,
                duration: sourceDuration,
                peaks: peaks,
                coveredRanges: coveredRanges ?? [0..<peaks.count]
            )
        )
    }

    private static func makeClip(
        id: String,
        order: Int,
        timelineStartFrame: Int,
        timelineEndFrame: Int,
        sourceStartFrame: Int,
        sourceEndFrame: Int,
        timelineTrackOrder: Int = 0,
        path: String = sourcePath
    ) -> AISSProjectMappedClip {
        makeNLESaveClip(
            id: id,
            order: order,
            sourcePath: path,
            timelineTrackOrder: timelineTrackOrder,
            startFrame: timelineStartFrame,
            endFrame: timelineEndFrame,
            sourceStartFrame: sourceStartFrame,
            sourceEndFrame: sourceEndFrame,
            sourceMediaFrameCount: sourceMediaFrameCount
        )
    }

    private static func assemble(
        clips: [AISSProjectMappedClip],
        domains: [String: NLEWaveformSourcePeakDomain],
        sourceKeyByClipID: [String: String]? = nil
    ) -> NLEWaveformDerivedAssembly.AssemblyOutcome {
        NLEWaveformDerivedAssembly.assemble(
            clips: clips,
            timelineFPS: 30,
            sourceKeyByClipID: sourceKeyByClipID
                ?? Dictionary(uniqueKeysWithValues: clips.map { ($0.id, sourceKey) }),
            domains: domains
        )
    }

    private static func assembledWaveform(
        _ outcome: NLEWaveformDerivedAssembly.AssemblyOutcome
    ) throws -> WaveformPeakResult {
        guard case .assembled(let waveform, _, _) = outcome else {
            Issue.record("expected assembled outcome, got \(outcome)")
            throw AssemblyTestFailure.notAssembled
        }
        return waveform
    }

    private static func unavailableReason(
        _ outcome: NLEWaveformDerivedAssembly.AssemblyOutcome
    ) -> String? {
        guard case .unavailable(let reason) = outcome else { return nil }
        return reason
    }

    enum AssemblyTestFailure: Error {
        case notAssembled
    }

    // MARK: - Exact slicing

    @Test func derivedAssemblyReproducesWholeSourceForUntrimmedSingleClip() throws {
        let peaks = Self.makeSourcePeaks()
        let domain = try Self.makeSourceDomain(peaks: peaks)
        let clips = [
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 300,
                sourceStartFrame: 0,
                sourceEndFrame: 300
            )
        ]

        let waveform = try Self.assembledWaveform(
            Self.assemble(clips: clips, domains: [Self.sourceKey: domain])
        )

        #expect(waveform.waveform.count == 1_000)
        #expect(waveform.waveform == peaks)
        #expect(abs(waveform.duration - 10) < 0.000_001)
    }

    @Test func derivedAssemblySlicesExactBoundaryFramesForTrimmedClip() throws {
        let peaks = Self.makeSourcePeaks()
        let domain = try Self.makeSourceDomain(peaks: peaks)
        // Head trim 30 frames (1.0 s), tail trim 30 frames: source [30, 270)
        // placed at timeline [0, 240).
        let clips = [
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 240,
                sourceStartFrame: 30,
                sourceEndFrame: 270
            )
        ]

        let waveform = try Self.assembledWaveform(
            Self.assemble(clips: clips, domains: [Self.sourceKey: domain])
        )

        #expect(waveform.waveform.count == 800)
        #expect(waveform.waveform == Array(peaks[100..<900]))
        #expect(abs(waveform.duration - 8) < 0.000_001)
    }

    @Test func derivedAssemblyCoalescesPureSplitBackIntoTheWholeSource() throws {
        let peaks = Self.makeSourcePeaks()
        let domain = try Self.makeSourceDomain(peaks: peaks)
        // A pure split: two contiguous halves of the same source. The composition
        // builder coalesces them into a single audio insertion, so the assembly
        // must reproduce the untouched source byte for byte.
        let clips = [
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 150,
                sourceStartFrame: 0,
                sourceEndFrame: 150
            ),
            Self.makeClip(
                id: "clip_1",
                order: 1,
                timelineStartFrame: 150,
                timelineEndFrame: 300,
                sourceStartFrame: 150,
                sourceEndFrame: 300
            )
        ]

        let outcome = Self.assemble(clips: clips, domains: [Self.sourceKey: domain])
        let waveform = try Self.assembledWaveform(outcome)

        guard case .assembled(_, _, let runCount) = outcome else {
            Issue.record("expected assembled outcome")
            return
        }
        #expect(runCount == 1)
        #expect(waveform.waveform == peaks)
    }

    @Test func derivedAssemblyFollowsTimelineOrderWhenClipsAreReordered() throws {
        let peaks = Self.makeSourcePeaks()
        let domain = try Self.makeSourceDomain(peaks: peaks)
        // Second half first: timeline order, not source order, drives the output.
        let clips = [
            Self.makeClip(
                id: "clip_1",
                order: 1,
                timelineStartFrame: 0,
                timelineEndFrame: 150,
                sourceStartFrame: 150,
                sourceEndFrame: 300
            ),
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 150,
                timelineEndFrame: 300,
                sourceStartFrame: 0,
                sourceEndFrame: 150
            )
        ]

        let outcome = Self.assemble(clips: clips, domains: [Self.sourceKey: domain])
        let waveform = try Self.assembledWaveform(outcome)

        guard case .assembled(_, _, let runCount) = outcome else {
            Issue.record("expected assembled outcome")
            return
        }
        #expect(runCount == 2)
        #expect(waveform.waveform == Array(peaks[500..<1_000]) + Array(peaks[0..<500]))
    }

    @Test func derivedAssemblyFillsTimelineGapsWithSilence() throws {
        let peaks = Self.makeSourcePeaks()
        let domain = try Self.makeSourceDomain(peaks: peaks)
        // 30-frame (1.0 s) gap between the two clips: the composition inserts
        // silence there, so the assembly must too.
        let clips = [
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 150,
                sourceStartFrame: 0,
                sourceEndFrame: 150
            ),
            Self.makeClip(
                id: "clip_1",
                order: 1,
                timelineStartFrame: 180,
                timelineEndFrame: 330,
                sourceStartFrame: 150,
                sourceEndFrame: 300
            )
        ]

        let waveform = try Self.assembledWaveform(
            Self.assemble(clips: clips, domains: [Self.sourceKey: domain])
        )

        #expect(waveform.waveform.count == 1_100)
        #expect(Array(waveform.waveform[0..<500]) == Array(peaks[0..<500]))
        #expect(Array(waveform.waveform[500..<600]) == Array(repeating: Float(0), count: 100))
        #expect(Array(waveform.waveform[600..<1_100]) == Array(peaks[500..<1_000]))
    }

    // MARK: - Fail-closed guards

    @Test func derivedAssemblyFailsClosedWhenSourcePeaksAreMissing() throws {
        let clips = [
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 300,
                sourceStartFrame: 0,
                sourceEndFrame: 300
            )
        ]

        #expect(
            Self.unavailableReason(Self.assemble(clips: clips, domains: [:]))
                == "no_source_peaks"
        )

        let otherDomain = try Self.makeSourceDomain()
        #expect(
            Self.unavailableReason(
                Self.assemble(clips: clips, domains: ["other_source": otherDomain])
            ) == "source_peaks_missing"
        )
    }

    @Test func derivedAssemblyFailsClosedWhenSourceIdentityIsUnknown() throws {
        let domain = try Self.makeSourceDomain()
        let clips = [
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 300,
                sourceStartFrame: 0,
                sourceEndFrame: 300
            )
        ]

        #expect(
            Self.unavailableReason(
                Self.assemble(
                    clips: clips,
                    domains: [Self.sourceKey: domain],
                    sourceKeyByClipID: [:]
                )
            ) == "source_identity_missing"
        )
    }

    @Test func derivedAssemblyFailsClosedWhenRequestedSourceRangeIsUncovered() throws {
        // Only the first half of the source was ever observed; a trim that
        // reaches past it must re-extract instead of painting zeros.
        let domain = try Self.makeSourceDomain(coveredRanges: [0..<500])
        let clips = [
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 150,
                sourceStartFrame: 120,
                sourceEndFrame: 270
            )
        ]

        #expect(
            Self.unavailableReason(
                Self.assemble(clips: clips, domains: [Self.sourceKey: domain])
            ) == "source_peaks_missing"
        )
    }

    @Test func derivedAssemblyFailsClosedForRetimedClip() throws {
        let domain = try Self.makeSourceDomain()
        // 300 source frames compressed into 150 timeline frames: the composition
        // resamples the audio, so slicing would be wrong.
        let clips = [
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 150,
                sourceStartFrame: 0,
                sourceEndFrame: 300
            )
        ]

        #expect(
            Self.unavailableReason(
                Self.assemble(clips: clips, domains: [Self.sourceKey: domain])
            ) == "time_scaled_run"
        )
    }

    @Test func derivedAssemblyFailsClosedForMultiTrackTimeline() throws {
        let domain = try Self.makeSourceDomain()
        let clips = [
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 150,
                sourceStartFrame: 0,
                sourceEndFrame: 150
            ),
            Self.makeClip(
                id: "clip_1",
                order: 1,
                timelineStartFrame: 0,
                timelineEndFrame: 150,
                sourceStartFrame: 150,
                sourceEndFrame: 300,
                timelineTrackOrder: 1
            )
        ]

        #expect(
            Self.unavailableReason(
                Self.assemble(clips: clips, domains: [Self.sourceKey: domain])
            ) == "multi_track_timeline"
        )
    }

    @Test func derivedAssemblyFailsClosedForSourceRangePastMediaEnd() throws {
        let domain = try Self.makeSourceDomain()
        let clips = [
            makeNLESaveClip(
                id: "clip_0",
                order: 0,
                sourcePath: Self.sourcePath,
                startFrame: 0,
                endFrame: 300,
                sourceStartFrame: 300,
                sourceEndFrame: 600,
                sourceMediaFrameCount: 300
            )
        ]

        #expect(
            Self.unavailableReason(
                Self.assemble(clips: clips, domains: [Self.sourceKey: domain])
            ) == "source_range_out_of_bounds"
        )
    }

    // MARK: - Round trip

    @Test func decomposeThenAssembleRoundTripsTheTimelineWaveform() throws {
        let peaks = Self.makeSourcePeaks()
        let clips = [
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 120,
                sourceStartFrame: 30,
                sourceEndFrame: 150
            ),
            Self.makeClip(
                id: "clip_1",
                order: 1,
                timelineStartFrame: 120,
                timelineEndFrame: 240,
                sourceStartFrame: 180,
                sourceEndFrame: 300
            )
        ]
        let sourceKeyByClipID = Dictionary(
            uniqueKeysWithValues: clips.map { ($0.id, Self.sourceKey) }
        )
        let timelinePeaks = Array(peaks[100..<500]) + Array(peaks[600..<1_000])

        let decomposed = NLEWaveformDerivedAssembly.decompose(
            timelinePeaks: timelinePeaks,
            timelineDuration: 8,
            clips: clips,
            timelineFPS: 30,
            sourceKeyByClipID: sourceKeyByClipID
        )
        guard case .decomposed(let domains) = decomposed else {
            Issue.record("expected decomposed outcome, got \(decomposed)")
            return
        }
        let domain = try #require(domains[Self.sourceKey])
        #expect(domain.pointsPerSecond == 100)
        #expect(domain.peaks.count == 1_000)
        #expect(domain.coveredRanges == [100..<500, 600..<1_000])
        #expect(domain.isFullyCovered == false)
        #expect(Array(domain.peaks[100..<500]) == Array(peaks[100..<500]))
        #expect(Array(domain.peaks[600..<1_000]) == Array(peaks[600..<1_000]))
        // Never claims coverage it did not observe.
        #expect(domain.covers(500..<600) == false)

        let reassembled = try Self.assembledWaveform(
            Self.assemble(clips: clips, domains: domains)
        )
        #expect(reassembled.waveform == timelinePeaks)
    }

    @Test func decomposedSourcePeaksServeALaterTrimWithoutExtraction() throws {
        let peaks = Self.makeSourcePeaks()
        let openedClips = [
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 300,
                sourceStartFrame: 0,
                sourceEndFrame: 300
            )
        ]
        let decomposed = NLEWaveformDerivedAssembly.decompose(
            timelinePeaks: peaks,
            timelineDuration: 10,
            clips: openedClips,
            timelineFPS: 30,
            sourceKeyByClipID: [openedClips[0].id: Self.sourceKey]
        )
        guard case .decomposed(let domains) = decomposed else {
            Issue.record("expected decomposed outcome, got \(decomposed)")
            return
        }
        #expect(domains[Self.sourceKey]?.isFullyCovered == true)

        // The exact edit that used to cost a 33 s full re-decode: trim the tail.
        let trimmedClips = [
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 210,
                sourceStartFrame: 0,
                sourceEndFrame: 210
            )
        ]
        let waveform = try Self.assembledWaveform(
            Self.assemble(clips: trimmedClips, domains: domains)
        )
        #expect(waveform.waveform == Array(peaks[0..<700]))
    }

    // MARK: - Grid resolution and promotion merge

    @Test func resolvedPointsPerSecondMatchesTheExtractorGrid() {
        #expect(
            NLEWaveformDerivedAssembly.resolvedPointsPerSecond(
                peakCount: 1_000,
                duration: 10
            ) == 100
        )
        #expect(
            NLEWaveformDerivedAssembly.resolvedPointsPerSecond(
                peakCount: AudioWaveformExtractor.waveformPointCount(
                    duration: 1_624.88,
                    pointsPerSecond: 100
                ),
                duration: 1_624.88
            ) == 100
        )
        #expect(
            NLEWaveformDerivedAssembly.resolvedPointsPerSecond(
                peakCount: 0,
                duration: 10
            ) == nil
        )
    }

    @MainActor @Test func sourcePeakPromotionReplacesOnlyWithBetterCoverage() throws {
        let peaks = Self.makeSourcePeaks()
        let store = NLEWaveformSourcePeakStore()
        let partial = try Self.makeSourceDomain(peaks: peaks, coveredRanges: [0..<500])
        let full = try Self.makeSourceDomain(peaks: peaks)

        #expect(store.promote(partial, for: Self.sourceKey).label == "stored")
        #expect(store.promote(full, for: Self.sourceKey).label == "replaced")
        #expect(store.domain(for: Self.sourceKey)?.isFullyCovered == true)
        // A strictly narrower observation must not shrink what is already known.
        #expect(store.promote(partial, for: Self.sourceKey).label == "ignored_no_new_coverage")
        #expect(store.domain(for: Self.sourceKey)?.isFullyCovered == true)
    }

    @MainActor @Test func sourcePeakPromotionExtendsCoverageWhenCalibrationOverlapExists() throws {
        let peaks = Self.makeSourcePeaks()
        let store = NLEWaveformSourcePeakStore()
        let head = try Self.makeSourceDomain(peaks: peaks, coveredRanges: [0..<600])
        let tail = try Self.makeSourceDomain(peaks: peaks, coveredRanges: [400..<1_000])

        #expect(store.promote(head, for: Self.sourceKey).label == "stored")
        #expect(store.promote(tail, for: Self.sourceKey).label == "extended")
        let merged = try #require(store.domain(for: Self.sourceKey))
        #expect(merged.coveredRanges == [0..<1_000])
        #expect(merged.isFullyCovered)
    }

    @MainActor @Test func sourcePeakPromotionIgnoresDisjointObservationItCannotCalibrate() throws {
        let peaks = Self.makeSourcePeaks()
        let store = NLEWaveformSourcePeakStore()
        let head = try Self.makeSourceDomain(peaks: peaks, coveredRanges: [0..<400])
        let tail = try Self.makeSourceDomain(peaks: peaks, coveredRanges: [600..<1_000])

        #expect(store.promote(head, for: Self.sourceKey).label == "stored")
        #expect(store.promote(tail, for: Self.sourceKey).label == "ignored_no_calibration_overlap")
        #expect(store.domain(for: Self.sourceKey)?.coveredRanges == [0..<400])
    }

    /// Device-scale sanity: the owner's 27-minute source is ~162k peaks. The
    /// decode it replaced measured 32.9-35.7 s; the slice must stay in the
    /// millisecond range even with a very generous bound for a loaded machine.
    @Test func derivedAssemblyAtDeviceScaleStaysInMilliseconds() throws {
        let mediaFrameCount = 48_750
        let duration: TimeInterval = 1_625
        let peakCount = AudioWaveformExtractor.waveformPointCount(
            duration: duration,
            pointsPerSecond: 100
        )
        #expect(peakCount == 162_500)
        let peaks = (0..<peakCount).map { Float($0 % 100) / 99 }
        let domain = try #require(
            NLEWaveformSourcePeakDomain(
                pointsPerSecond: 100,
                duration: duration,
                peaks: peaks
            )
        )
        let trimmedClips = [
            makeNLESaveClip(
                id: "clip_0",
                order: 0,
                sourcePath: Self.sourcePath,
                startFrame: 0,
                endFrame: 48_000,
                sourceStartFrame: 0,
                sourceEndFrame: 48_000,
                sourceMediaFrameCount: mediaFrameCount
            )
        ]

        let startedAt = ProcessInfo.processInfo.systemUptime
        let waveform = try Self.assembledWaveform(
            Self.assemble(clips: trimmedClips, domains: [Self.sourceKey: domain])
        )
        let elapsedMilliseconds = (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000

        #expect(waveform.waveform.count == 160_000)
        #expect(waveform.waveform == Array(peaks[0..<160_000]))
        #expect(elapsedMilliseconds < 500)
    }

    // MARK: - Model wiring

    /// End-to-end proof of the owner's reported fault: after a completed
    /// composition waveform, a trim must present a new waveform without any
    /// extraction — the path that measured 32.9 s / 33.1 s / 35.7 s on device.
    @MainActor @Test func trimAfterCompletedWaveformPresentsDerivedPeaksWithoutExtraction() throws {
        let context = try ModelContext()
        defer { context.cleanUp() }
        let model = context.model
        let peaks = Self.makeSourcePeaks()

        context.presentCompositionWaveform(peaks: peaks, duration: 10)

        let promoted = try #require(
            model.nleWaveformSourcePeakStore.domain(for: context.sourceKey)
        )
        #expect(promoted.isFullyCovered)
        #expect(promoted.pointsPerSecond == 100)

        // Trim the tail: source [0, 210) at timeline [0, 210).
        let trimmedClips = [
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 210,
                sourceStartFrame: 0,
                sourceEndFrame: 210,
                path: context.videoURL.path
            )
        ]
        model.nleTimelineClips = trimmedClips
        model.videoState = context.videoState(totalFrames: 210, duration: 7)
        let trimmedKey = ContentViewModel.nleMultisourceWaveformCacheKey(
            clips: trimmedClips,
            timelineFPS: 30
        )
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: nil,
            waveformSourceID: "nle_multisource_composition",
            waveformCacheKey: trimmedKey
        )
        context.recorder2.reset()

        model.reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
            reason: "clip_adjust",
            cacheKey: trimmedKey
        )

        #expect(model.waveformPeaks == Array(peaks[0..<700]))
        #expect(context.recorder2.contains { event, fields in
            event == "nle_multisource_waveform_derived_assembly_applied"
                && fields["reason"] == .string("clip_adjust")
                && fields["peak_count"] == .int(700)
                && fields["status"] == .string("assembled_without_decode")
        })
        #expect(context.recorder2.contains { event, fields in
            event == "waveform_loaded"
                && fields["cache_source"] == .string("derived_assembly")
                && fields["cache_hit"] == .bool(true)
        })
        // The extraction path must not have been entered at all.
        #expect(!context.recorder2.contains { event, _ in
            event == "nle_multisource_waveform_reload_requested"
        })
        #expect(!context.recorder2.contains { event, _ in
            event == "waveform_load_started"
        })
    }

    /// The second-order fault: a project save landing while the waveform
    /// surface is momentarily empty logged `peak_count:0` and wrote nothing, so
    /// the bundled canonical asset stayed fingerprinted to an older cut list.
    @MainActor @Test func projectSaveWithEmptyWaveformSurfaceStillWritesDerivedCanonicalAsset() throws {
        let context = try ModelContext()
        defer { context.cleanUp() }
        let model = context.model
        let peaks = Self.makeSourcePeaks()

        context.presentCompositionWaveform(peaks: peaks, duration: 10)

        // Trim, then blank the surface exactly like a rebuild placeholder does.
        let trimmedClips = [
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 210,
                sourceStartFrame: 0,
                sourceEndFrame: 210,
                path: context.videoURL.path
            )
        ]
        model.nleTimelineClips = trimmedClips
        model.videoState = context.videoState(totalFrames: 210, duration: 7)
        model.waveformPeaks = []
        model.waveformCache = .empty
        let trimmedKey = ContentViewModel.nleMultisourceWaveformCacheKey(
            clips: trimmedClips,
            timelineFPS: 30
        )
        context.recorder2.reset()

        let projectURL = context.root.appendingPathComponent("Derived.fcpxml")
        model.saveProjectBundledWaveformPeaksIfPossible(projectURL: projectURL)

        #expect(context.recorder2.contains { event, fields in
            event == "project_waveform_peak_asset_saved"
                && fields["saved"] == .bool(true)
                && fields["peak_source"] == .string("derived_assembly")
                && fields["peak_count"] == .int(700)
        })
        #expect(!context.recorder2.contains { event, _ in
            event == "project_waveform_peak_asset_save_skipped"
        })
        // The asset is fingerprinted with the CURRENT cut list, so the reopen
        // lookup hits instead of failing closed on a stale fingerprint.
        #expect(
            AISSProjectWaveformPeakAssetStore.restore(
                projectURL: projectURL,
                expectedFingerprint: trimmedKey
            ) == .restored(
                WaveformPeakResult(waveform: Array(peaks[0..<700]), duration: 7)
            )
        )
    }

    /// Fail-closed at the model boundary: with no resident source peaks the
    /// reload must still take the extraction path.
    @MainActor @Test func trimWithoutResidentSourcePeaksFallsBackToExtraction() throws {
        let context = try ModelContext()
        defer { context.cleanUp() }
        let model = context.model

        model.reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
            reason: "clip_adjust",
            cacheKey: context.openKey
        )

        #expect(context.recorder2.contains { event, fields in
            event == "nle_multisource_waveform_derived_assembly_skipped"
                && fields["assembly_reason"] == .string("no_source_peaks")
                && fields["status"] == .string("extraction_fallback")
        })
        #expect(context.recorder2.contains { event, _ in
            event == "nle_multisource_waveform_reload_requested"
        })
    }

    // MARK: - Model test harness

    @MainActor
    final class ModelContext {
        let root: URL
        let videoURL: URL
        let model: ContentViewModel
        let recorder2 = ResettableRecorder()
        let sourceKey: String
        let openClips: [AISSProjectMappedClip]
        let openKey: String

        init() throws {
            root = FileManager.default.temporaryDirectory
                .appendingPathComponent("NLEWaveformDerivedAssemblyModel", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            videoURL = root.appendingPathComponent("source.mov")
            try Data("derived-assembly-source".utf8).write(to: videoURL)
            sourceKey = try #require(
                WaveformAsyncLoader.canonicalMediaCacheKey(for: videoURL)
            )
            let recorder = recorder2
            model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            })
            openClips = [
                NLEWaveformDerivedAssemblyTests.makeClip(
                    id: "clip_0",
                    order: 0,
                    timelineStartFrame: 0,
                    timelineEndFrame: 300,
                    sourceStartFrame: 0,
                    sourceEndFrame: 300,
                    path: videoURL.path
                )
            ]
            openKey = ContentViewModel.nleMultisourceWaveformCacheKey(
                clips: openClips,
                timelineFPS: 30
            )
            model.nleTimelinePrimaryFPS = 30
            model.nleTimelineClips = openClips
            model.videoState = videoState(totalFrames: 300, duration: 10)
            model.player = AVPlayer(playerItem: AVPlayerItem(asset: AVMutableComposition()))
            model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
                exportSource: nil,
                waveformSourceID: "nle_multisource_composition",
                waveformCacheKey: openKey
            )
        }

        func videoState(totalFrames: Int, duration: TimeInterval) -> VideoPresentationState {
            VideoPresentationState(
                currentTime: 0,
                duration: duration,
                currentFrame: 0,
                totalFrames: totalFrames,
                fps: 30,
                resolution: CGSize(width: 1920, height: 1080),
                sourceName: "source.mov"
            )
        }

        /// Simulates the one cold decode that the project open already pays for.
        func presentCompositionWaveform(peaks: [Float], duration: TimeInterval) {
            model.captureNLEWaveformSourcePromotionContext(
                cacheKey: openKey,
                clips: openClips,
                timelineFPS: 30
            )
            model.applyWaveformLoadResult(
                WaveformAsyncLoader.makeResult(
                    requestID: model.waveformRequestID,
                    sourceID: "nle_multisource_composition",
                    durationHint: duration,
                    fps: 30,
                    waveform: WaveformPeakResult(waveform: peaks, duration: duration),
                    elapsedMilliseconds: 33_097
                ),
                filename: "nle_multisource_composition"
            )
        }

        func cleanUp() {
            try? FileManager.default.removeItem(at: root)
        }
    }

    final class ResettableRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [(String, [String: AutomationLogValue])] = []

        func append(_ event: String, fields: [String: AutomationLogValue]) {
            lock.lock()
            storage.append((event, fields))
            lock.unlock()
        }

        func reset() {
            lock.lock()
            storage.removeAll()
            lock.unlock()
        }

        func contains(
            _ predicate: (String, [String: AutomationLogValue]) -> Bool
        ) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            return storage.contains { predicate($0.0, $0.1) }
        }
    }
}
