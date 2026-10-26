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

    /// A Photos-backed clip: no file URL anywhere, only a `ph://` identifier
    /// URL, exactly as `NLELoadedMediaTimelineSource.photoLibrary` produces.
    static func makePhotoClip(
        identifier: String,
        id: String = "photo_clip_0",
        order: Int = 0,
        timelineStartFrame: Int = 0,
        timelineEndFrame: Int = 300,
        sourceStartFrame: Int = 0,
        sourceEndFrame: Int = 300,
        sourceMediaFrameCount: Int = sourceMediaFrameCount,
        fps: Double = 30,
        usesPathForm: Bool = true
    ) -> AISSProjectMappedClip {
        let encoded = identifier
            .addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? identifier
        let sourceURL = URL(string: usesPathForm ? "ph:///\(encoded)" : "ph://\(encoded)")!
        let timelineFPS = 30.0
        let sourceFrameCount = max(1, sourceEndFrame - sourceStartFrame)
        return AISSProjectMappedClip(
            id: id,
            timelineTrackID: "video_track_0",
            timelineTrackType: "video",
            timelineTrackOrder: 0,
            order: order,
            kind: .video,
            sourceURL: sourceURL,
            displayName: "\(identifier).mov",
            timelineStartFrame: timelineStartFrame,
            timelineEndFrame: timelineEndFrame,
            timelineStart: FrameClockSync.time(for: timelineStartFrame, fps: timelineFPS),
            timelineEnd: FrameClockSync.time(for: timelineEndFrame, fps: timelineFPS),
            sourceFrameCount: sourceFrameCount,
            sourceDuration: FrameClockSync.time(for: sourceFrameCount, fps: fps),
            sourceStartFrame: sourceStartFrame,
            sourceEndFrame: sourceEndFrame,
            sourceMediaFrameCount: sourceMediaFrameCount,
            sourceMediaDuration: FrameClockSync.time(
                for: sourceMediaFrameCount,
                fps: fps
            ),
            fps: fps,
            sourceSize: CGSize(width: 1920, height: 1080)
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

    @Test func derivedAssemblyPermutesIndependentAudioSourcesByTimelineOrder() throws {
        let firstPeaks = Self.makeSourcePeaks()
        let secondPeaks = Array(Self.makeSourcePeaks().reversed())
        let firstClip = Self.makeClip(
            id: "clip_a",
            order: 1,
            timelineStartFrame: 150,
            timelineEndFrame: 300,
            sourceStartFrame: 0,
            sourceEndFrame: 150,
            path: "/tmp/nle-derived-assembly/first.mov"
        )
        let secondClip = Self.makeClip(
            id: "clip_b",
            order: 0,
            timelineStartFrame: 0,
            timelineEndFrame: 150,
            sourceStartFrame: 0,
            sourceEndFrame: 150,
            path: "/tmp/nle-derived-assembly/second.mov"
        )
        let domains = [
            "source-a": try Self.makeSourceDomain(peaks: firstPeaks),
            "source-b": try Self.makeSourceDomain(peaks: secondPeaks)
        ]

        let waveform = try Self.assembledWaveform(
            Self.assemble(
                clips: [firstClip, secondClip],
                domains: domains,
                sourceKeyByClipID: ["clip_a": "source-a", "clip_b": "source-b"]
            )
        )

        #expect(waveform.waveform == Array(secondPeaks[0..<500])
            + Array(firstPeaks[0..<500]))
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

    // MARK: - Photos-backed source identity

    /// The 01.05.02/534 device fault: the owner's project is Photos-backed, its
    /// clips carry `ph://` identifier URLs and have no file URL at all, so the
    /// file-only identity left the producer store permanently empty
    /// (`source_identity_missing` -> `no_source_peaks` -> 32.9 s re-decode).
    @Test func photoLibraryClipProducesStableSourceIdentity() throws {
        let clip = Self.makePhotoClip(identifier: "C44AF739-1111-2222-3333-444444444444/L0/001")
        let identity = try #require(NLEWaveformSourceIdentity.photoLibrary(for: clip))

        #expect(identity.hasPrefix("photos|"))
        #expect(identity.contains("C44AF739-1111-2222-3333-444444444444/L0/001"))
        // Same asset, same media: identical key across repeated resolution.
        #expect(NLEWaveformSourceIdentity.photoLibrary(for: clip) == identity)
    }

    /// `ph://X`, `ph:///X` (the DEX-184 healed path form) and percent-encoded
    /// spellings are the same asset and must not fragment the store.
    @Test func photoLibraryIdentityIsStableAcrossURLSpellings() throws {
        let raw = "C44AF739-1111-2222-3333-444444444444/L0/001"
        let hostForm = try #require(
            NLEWaveformSourceIdentity.photoLibrary(
                for: Self.makePhotoClip(identifier: raw, usesPathForm: false)
            )
        )
        let pathForm = try #require(
            NLEWaveformSourceIdentity.photoLibrary(
                for: Self.makePhotoClip(identifier: raw, usesPathForm: true)
            )
        )
        #expect(hostForm == pathForm)
    }

    /// Correctness bar: a different asset, or the same identifier at a
    /// different length, must never share peaks.
    @Test func photoLibraryIdentitySeparatesDifferentAssetsAndMedia() throws {
        let base = try #require(
            NLEWaveformSourceIdentity.photoLibrary(for: Self.makePhotoClip(identifier: "ASSET-A"))
        )
        let otherAsset = try #require(
            NLEWaveformSourceIdentity.photoLibrary(for: Self.makePhotoClip(identifier: "ASSET-B"))
        )
        // `AISSProjectMappedClip` clamps `sourceMediaFrameCount` up to
        // `sourceEndFrame`, so a shorter media has to shorten both.
        let otherFrameCount = try #require(
            NLEWaveformSourceIdentity.photoLibrary(
                for: Self.makePhotoClip(
                    identifier: "ASSET-A",
                    sourceEndFrame: 299,
                    sourceMediaFrameCount: 299
                )
            )
        )
        let otherDuration = try #require(
            NLEWaveformSourceIdentity.photoLibrary(
                identifier: "ASSET-A",
                sourceMediaFrameCount: Self.sourceMediaFrameCount,
                sourceMediaDuration: Self.sourceDuration + 0.5,
                fps: 30
            )
        )
        let otherRate = try #require(
            NLEWaveformSourceIdentity.photoLibrary(
                identifier: "ASSET-A",
                sourceMediaFrameCount: Self.sourceMediaFrameCount,
                sourceMediaDuration: Self.sourceDuration,
                fps: 24
            )
        )

        #expect(Set([base, otherAsset, otherFrameCount, otherDuration, otherRate]).count == 5)
    }

    /// No identifier, no media triple, no identity — the store stays empty and
    /// the caller re-extracts rather than guessing.
    @Test func photoLibraryIdentityFailsClosedWithoutProvableMedia() {
        #expect(
            NLEWaveformSourceIdentity.photoLibrary(
                for: Self.makeClip(
                    id: "file_clip",
                    order: 0,
                    timelineStartFrame: 0,
                    timelineEndFrame: 300,
                    sourceStartFrame: 0,
                    sourceEndFrame: 300
                )
            ) == nil
        )
        #expect(
            NLEWaveformSourceIdentity.photoLibrary(
                identifier: "  ",
                sourceMediaFrameCount: 300,
                sourceMediaDuration: 10,
                fps: 30
            ) == nil
        )
        #expect(
            NLEWaveformSourceIdentity.photoLibrary(
                identifier: "ASSET-A",
                sourceMediaFrameCount: 0,
                sourceMediaDuration: 10,
                fps: 30
            ) == nil
        )
        #expect(
            NLEWaveformSourceIdentity.photoLibrary(
                identifier: "ASSET-A",
                sourceMediaFrameCount: 300,
                sourceMediaDuration: 0,
                fps: 30
            ) == nil
        )
    }

    /// The full Photos path in pure form: a completed composition waveform
    /// decomposes onto the Photos source, and a later trim slices out of it.
    @Test func photoLibraryBackedTimelineDecomposesAndReassembles() throws {
        let peaks = Self.makeSourcePeaks()
        let openedClips = [
            Self.makePhotoClip(
                identifier: "ASSET-A",
                id: "clip_0",
                timelineEndFrame: 300,
                sourceEndFrame: 300
            )
        ]
        let sourceKey = try #require(
            NLEWaveformSourceIdentity.photoLibrary(for: openedClips[0])
        )

        let decomposed = NLEWaveformDerivedAssembly.decompose(
            timelinePeaks: peaks,
            timelineDuration: 10,
            clips: openedClips,
            timelineFPS: 30,
            sourceKeyByClipID: [openedClips[0].id: sourceKey]
        )
        guard case .decomposed(let domains) = decomposed else {
            Issue.record("expected decomposed outcome, got \(decomposed)")
            return
        }
        #expect(domains[sourceKey]?.isFullyCovered == true)

        let trimmedClips = [
            Self.makePhotoClip(
                identifier: "ASSET-A",
                id: "clip_0",
                timelineEndFrame: 210,
                sourceEndFrame: 210
            )
        ]
        let waveform = try Self.assembledWaveform(
            NLEWaveformDerivedAssembly.assemble(
                clips: trimmedClips,
                timelineFPS: 30,
                sourceKeyByClipID: [trimmedClips[0].id: sourceKey],
                domains: domains
            )
        )
        #expect(waveform.waveform == Array(peaks[0..<700]))
    }

    /// A second Photos asset must not be served the first asset's peaks.
    @Test func photoLibraryAssemblyFailsClosedForADifferentAsset() throws {
        let domain = try Self.makeSourceDomain()
        let firstKey = try #require(
            NLEWaveformSourceIdentity.photoLibrary(for: Self.makePhotoClip(identifier: "ASSET-A"))
        )
        let otherAssetClips = [
            Self.makePhotoClip(identifier: "ASSET-B", id: "clip_0")
        ]
        let otherKey = try #require(
            NLEWaveformSourceIdentity.photoLibrary(for: otherAssetClips[0])
        )
        #expect(firstKey != otherKey)

        #expect(
            Self.unavailableReason(
                NLEWaveformDerivedAssembly.assemble(
                    clips: otherAssetClips,
                    timelineFPS: 30,
                    sourceKeyByClipID: [otherAssetClips[0].id: otherKey],
                    domains: [firstKey: domain]
                )
            ) == "source_peaks_missing"
        )
    }

    // MARK: - Grid resolution robustness

    /// The peak count comes from the decoded composition duration while the
    /// presented duration is frame-exact; a frame or two of drift must not
    /// abandon the producer store.
    @Test func pointsPerSecondSurvivesCompositionVersusFrameTimeDrift() {
        let duration: TimeInterval = 1_624.32
        let peakCount = AudioWaveformExtractor.waveformPointCount(
            duration: duration,
            pointsPerSecond: 100
        )
        // Two frames of drift at 30 fps.
        let driftedDuration = duration + (2.0 / 30.0)
        #expect(
            NLEWaveformDerivedAssembly.resolvedPointsPerSecond(
                peakCount: peakCount,
                duration: driftedDuration
            ) == 100
        )
        // A genuinely inconsistent pair still fails closed.
        #expect(
            NLEWaveformDerivedAssembly.resolvedPointsPerSecond(
                peakCount: peakCount,
                duration: duration * 1.05
            ) == nil
        )
    }

    /// Retiming stays rejected even with the one-frame bookkeeping tolerance.
    @Test func oneFrameToleranceStillRejectsRealRetime() throws {
        let domain = try Self.makeSourceDomain()
        // 300 source frames in 299 timeline frames: composition bookkeeping.
        let bookkeepingClips = [
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 299,
                sourceStartFrame: 0,
                sourceEndFrame: 300
            )
        ]
        #expect(Self.unavailableReason(
            Self.assemble(clips: bookkeepingClips, domains: [Self.sourceKey: domain])
        ) == nil)

        // 300 source frames in 200 timeline frames: a real 1.5x speed change.
        let retimedClips = [
            Self.makeClip(
                id: "clip_0",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 200,
                sourceStartFrame: 0,
                sourceEndFrame: 300
            )
        ]
        #expect(Self.unavailableReason(
            Self.assemble(clips: retimedClips, domains: [Self.sourceKey: domain])
        ) == "time_scaled_run")
    }

    // MARK: - Model wiring

    @Test func compositionKeyRejectsSameSizeRewriteButRestoresUnchangedTopology() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("nle-waveform-identity-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let fixedDate = Date(timeIntervalSince1970: 1_600_000_000.125)
        try Data(repeating: 0x11, count: 4096).write(to: url)
        try FileManager.default.setAttributes([.modificationDate: fixedDate], ofItemAtPath: url.path)
        let original = Self.makeClip(id: "clip_0", order: 0, timelineStartFrame: 0,
            timelineEndFrame: 300, sourceStartFrame: 0, sourceEndFrame: 300, path: url.path)
        let trimmed = Self.makeClip(id: "clip_0", order: 0, timelineStartFrame: 0,
            timelineEndFrame: 210, sourceStartFrame: 0, sourceEndFrame: 210, path: url.path)
        func key(_ clip: AISSProjectMappedClip) -> String {
            ContentViewModel.nleMultisourceWaveformCacheKey(clips: [clip], timelineFPS: 30)
        }
        let originalKey = key(original)
        #expect(key(trimmed) != originalKey)
        #expect(key(original) == originalKey)
        let handle = try FileHandle(forWritingTo: url)
        try handle.write(contentsOf: Data(repeating: 0x22, count: 4096))
        try handle.close()
        try FileManager.default.setAttributes([.modificationDate: fixedDate], ofItemAtPath: url.path)
        #expect(key(original) != originalKey)
        let rewrittenKey = key(original)
        #expect(key(trimmed) != rewrittenKey)
        #expect(key(original) == rewrittenKey)
    }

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
            timelineFPS: 30,
            minimumTimelineFrames: model.nlePlaybackMinimumTimelineFrames()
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

    /// A Photos-backed project can clear its runtime override during teardown
    /// while the complete composition waveform is still resident. The save
    /// must retain that waveform under the exact cut-list fingerprint used on
    /// reopen instead of treating the absent file URL as "no canonical source."
    @MainActor @Test func photoLibraryProjectSaveWithResidentPeaksUsesTimelineFingerprint() throws {
        let context = try ModelContext(usesPhotoLibrarySource: true)
        defer { context.cleanUp() }
        let model = context.model
        let peaks = Self.makeSourcePeaks()

        context.presentCompositionWaveform(peaks: peaks, duration: 10)
        model.loadedMediaRuntimeOverrides = nil
        context.recorder2.reset()

        let projectURL = context.root.appendingPathComponent("PhotoResident.fcpxml")
        model.saveProjectBundledWaveformPeaksIfPossible(projectURL: projectURL)

        #expect(model.currentProjectWaveformFingerprint() == context.openKey)
        #expect(context.recorder2.contains { event, fields in
            event == "project_waveform_peak_asset_saved"
                && fields["saved"] == .bool(true)
                && fields["peak_source"] == .string("presented")
                && fields["peak_count"] == .int(peaks.count)
        })
        #expect(!context.recorder2.contains { event, _ in
            event == "project_waveform_peak_asset_save_skipped"
        })
        #expect(
            AISSProjectWaveformPeakAssetStore.restore(
                projectURL: projectURL,
                expectedFingerprint: context.openKey
            ) == .restored(
                WaveformPeakResult(waveform: peaks, duration: 10)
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

    /// The owner's exact device sequence, end to end on the model: a
    /// Photos-backed project restores its bundled waveform, that restore is
    /// promoted into the producer store on the spot, and the next trim is
    /// served by derived assembly with no extraction at all.
    @MainActor @Test func photoLibraryProjectRestorePromotesAndServesTrimWithoutExtraction() throws {
        let context = try ModelContext(usesPhotoLibrarySource: true)
        defer { context.cleanUp() }
        let model = context.model
        let peaks = Self.makeSourcePeaks()

        // Project open: bundle restore lands on the composition surface.
        context.presentCompositionWaveform(
            peaks: peaks,
            duration: 10,
            cacheSource: "project_bundle",
            elapsedMilliseconds: 98
        )

        // 534 logged `source_identity_missing` right here and dropped the peaks.
        #expect(!context.recorder2.contains { event, _ in
            event == "nle_waveform_source_peaks_promotion_skipped"
        })
        let sourceKey = try #require(
            NLEWaveformSourceIdentity.photoLibrary(for: context.openClips[0])
        )
        let promoted = try #require(model.nleWaveformSourcePeakStore.domain(for: sourceKey))
        #expect(promoted.isFullyCovered)
        #expect(context.recorder2.contains { event, fields in
            event == "nle_waveform_source_peaks_promoted"
                && fields["domain"] == .string("nle_composition")
                && fields["fully_covered"] == .bool(true)
        })

        // Trim: source [0, 210) at timeline [0, 210).
        let trimmedClips = [
            Self.makePhotoClip(
                identifier: context.photoLibraryIdentifier,
                id: "clip_0",
                timelineEndFrame: 210,
                sourceEndFrame: 210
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
        })
        // 534 logged `waveform_loaded elapsed_ms: 32876 cache_hit: false` here.
        #expect(context.recorder2.contains { event, fields in
            guard event == "waveform_loaded",
                  fields["cache_source"] == .string("derived_assembly"),
                  fields["cache_hit"] == .bool(true),
                  case .int(let elapsedMS)? = fields["elapsed_ms"] else {
                return false
            }
            return elapsedMS < 1_000
        })
        // 534's failure signature must be gone.
        #expect(!context.recorder2.contains { event, fields in
            event == "nle_multisource_waveform_derived_assembly_skipped"
                && fields["assembly_reason"] == .string("no_source_peaks")
        })
        #expect(!context.recorder2.contains { event, _ in
            event == "nle_multisource_waveform_reload_requested"
        })
        #expect(!context.recorder2.contains { event, _ in
            event == "waveform_load_started"
        })
    }

    // MARK: - Full-source producer fill (owner-confirmed structure)

    /// The 01.05.03/535 residual stall: a trailing extend reaches source media
    /// outside promoted coverage (`source_peaks_missing`) and used to pay a
    /// full composition re-decode. With the full-source peaks asset persisted
    /// in the project bundle, the same extend restores the producer from disk
    /// and assembles — zero decode.
    @MainActor @Test func fullSourceBundleAssetServesOutOfCoverageExtendWithoutDecode() async throws {
        let context = try ModelContext()
        defer { context.cleanUp() }
        let model = context.model
        let fullPeaks = Self.makeSourcePeaks()

        // Producer store only covers the previously trimmed range 0..<700.
        let partial = try Self.makeSourceDomain(
            peaks: fullPeaks.enumerated().map { $0.offset < 700 ? $0.element : 0 },
            coveredRanges: [0..<700]
        )
        model.nleWaveformSourcePeakStore.promote(partial, for: context.sourceKey)

        // The saved project bundle holds the FULL source peaks.
        let projectURL = context.root.appendingPathComponent("FullSource.fcpxml")
        let fullDomain = try Self.makeSourceDomain(peaks: fullPeaks)
        #expect(
            AISSProjectSourceWaveformPeakAssetStore.save(
                domain: fullDomain,
                sourceKey: context.sourceKey,
                projectURL: projectURL
            )
        )
        model.loadedAISSProjectURL = projectURL
        context.recorder2.reset()

        // Trailing extend to the whole source (openClips span all 300 frames):
        // peaks 0..<1000 are requested, 700..<1000 are out of coverage.
        model.reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
            reason: "clip_adjust",
            cacheKey: context.openKey
        )

        try await context.waitForEvent { event, _ in
            event == "nle_waveform_full_source_recovery_completed"
        }
        #expect(model.waveformPeaks == fullPeaks)
        #expect(context.recorder2.contains { event, fields in
            event == "project_waveform_source_peak_asset_restored"
                && fields["status"] == .string("ok")
        })
        #expect(context.recorder2.contains { event, fields in
            event == "nle_multisource_waveform_derived_assembly_applied"
                && fields["peak_count"] == .int(1_000)
        })
        // No decode of any kind was scheduled.
        #expect(!context.recorder2.contains { event, _ in
            event == "nle_waveform_full_source_extraction_started"
        })
        #expect(!context.recorder2.contains { event, _ in
            event == "nle_multisource_waveform_reload_requested"
        })
        #expect(!context.recorder2.contains { event, _ in
            event == "waveform_load_started"
        })
    }

    /// No bundle asset yet: the fill decodes the WHOLE SOURCE exactly once,
    /// promotes it fully covered, assembles the timeline from it, and persists
    /// the bundle asset — making that decode the project's last.
    @MainActor @Test func fullSourceExtractionFillsProducerOnceAndPersistsBundleAsset() async throws {
        let fullPeaks = Self.makeSourcePeaks()
        let stubbedLoader: @MainActor @Sendable (WaveformAsyncAssetLoadRequest)
            -> Task<WaveformAsyncLoadResult, Never> = { request in
            Task {
                WaveformAsyncLoader.makeResult(
                    requestID: request.requestID,
                    sourceID: request.sourceID,
                    durationHint: request.durationHint,
                    fps: request.fps,
                    waveform: WaveformPeakResult(waveform: fullPeaks, duration: 10),
                    elapsedMilliseconds: 7
                )
            }
        }
        let context = try ModelContext(waveformAssetLoader: stubbedLoader)
        defer { context.cleanUp() }
        let model = context.model

        let partial = try Self.makeSourceDomain(
            peaks: fullPeaks.enumerated().map { $0.offset < 700 ? $0.element : 0 },
            coveredRanges: [0..<700]
        )
        model.nleWaveformSourcePeakStore.promote(partial, for: context.sourceKey)
        let projectURL = context.root.appendingPathComponent("FullSourceExtract.fcpxml")
        model.loadedAISSProjectURL = projectURL
        context.recorder2.reset()

        model.reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
            reason: "clip_adjust",
            cacheKey: context.openKey
        )

        try await context.waitForEvent { event, _ in
            event == "nle_waveform_full_source_recovery_completed"
        }
        #expect(model.waveformPeaks == fullPeaks)
        #expect(context.recorder2.contains { event, _ in
            event == "nle_waveform_full_source_extraction_started"
        })
        #expect(context.recorder2.contains { event, fields in
            event == "nle_waveform_source_peaks_promoted"
                && fields["domain"] == .string("full_source")
                && fields["fully_covered"] == .bool(true)
        })
        // The producer now answers the whole source.
        let resident = try #require(
            model.nleWaveformSourcePeakStore.domain(for: context.sourceKey)
        )
        #expect(resident.isFullyCovered)

        // The bundle asset lands asynchronously and restores fully covered.
        try await context.waitForEvent { event, fields in
            event == "project_waveform_source_peak_asset_saved"
                && fields["saved"] == .bool(true)
        }
        let outcome = AISSProjectSourceWaveformPeakAssetStore.restore(
            projectURL: projectURL,
            sourceKey: context.sourceKey
        )
        guard case .restored(let restoredDomain) = outcome else {
            Issue.record("expected restored bundle asset, got \(outcome)")
            return
        }
        #expect(restoredDomain.isFullyCovered)
        #expect(restoredDomain.peaks == fullPeaks)
    }

    /// An unpromotable fill (empty decode) must fall back to the classic
    /// composition extraction — with recovery disabled so it cannot loop.
    @MainActor @Test func fullSourceRecoveryFailureFallsBackToCompositionExtraction() async throws {
        let stubbedLoader: @MainActor @Sendable (WaveformAsyncAssetLoadRequest)
            -> Task<WaveformAsyncLoadResult, Never> = { request in
            Task {
                WaveformAsyncLoader.makeResult(
                    requestID: request.requestID,
                    sourceID: request.sourceID,
                    durationHint: request.durationHint,
                    fps: request.fps,
                    waveform: WaveformPeakResult(waveform: [], duration: 0),
                    elapsedMilliseconds: 1
                )
            }
        }
        let context = try ModelContext(waveformAssetLoader: stubbedLoader)
        defer { context.cleanUp() }
        let model = context.model
        let fullPeaks = Self.makeSourcePeaks()

        let partial = try Self.makeSourceDomain(
            peaks: fullPeaks.enumerated().map { $0.offset < 700 ? $0.element : 0 },
            coveredRanges: [0..<700]
        )
        model.nleWaveformSourcePeakStore.promote(partial, for: context.sourceKey)
        context.recorder2.reset()

        model.reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
            reason: "clip_adjust",
            cacheKey: context.openKey
        )

        try await context.waitForEvent { event, fields in
            event == "nle_waveform_full_source_recovery_fallback"
                && fields["status"] == .string("composition_extraction_fallback")
        }
        try await context.waitForEvent { event, _ in
            event == "nle_multisource_waveform_reload_requested"
        }
    }

    /// The last `source_identity_missing` emission point: with NO clips at all,
    /// the direct promotion previously used the file identity only, so a
    /// Photos (`ph://`) selected video produced no identity. It now resolves
    /// the same Photos identity the composition path uses.
    @MainActor @Test func directSourcePromotionResolvesPhotosIdentityWithoutClips() throws {
        let context = try ModelContext()
        defer { context.cleanUp() }
        let model = context.model
        let peaks = Self.makeSourcePeaks()
        let encoded = context.photoLibraryIdentifier
            .addingPercentEncoding(withAllowedCharacters: .alphanumerics)!

        model.nleTimelineClips = []
        model.selectedVideoURL = URL(string: "ph:///\(encoded)")!
        model.loadedMediaRuntimeOverrides = nil
        model.videoState = context.videoState(totalFrames: 300, duration: 10)
        context.recorder2.reset()

        model.applyWaveformLoadResult(
            WaveformAsyncLoader.makeResult(
                requestID: model.waveformRequestID,
                sourceID: "photo.mov",
                durationHint: 10,
                fps: 30,
                waveform: WaveformPeakResult(waveform: peaks, duration: 10),
                elapsedMilliseconds: 100
            ),
            filename: "photo.mov"
        )

        let expectedKey = try #require(
            NLEWaveformSourceIdentity.photoLibrary(
                identifier: context.photoLibraryIdentifier,
                sourceMediaFrameCount: 300,
                sourceMediaDuration: 10,
                fps: 30
            )
        )
        let domain = try #require(
            model.nleWaveformSourcePeakStore.domain(for: expectedKey)
        )
        #expect(domain.isFullyCovered)
        #expect(context.recorder2.contains { event, fields in
            event == "nle_waveform_source_peaks_promoted"
                && fields["domain"] == .string("direct_source")
                && fields["fully_covered"] == .bool(true)
        })
        #expect(!context.recorder2.contains { event, _ in
            event == "nle_waveform_source_peaks_promotion_skipped"
        })
    }

    /// Every direct-branch skip now carries the residual-blocker diagnostics.
    @MainActor @Test func directSourcePromotionSkipCarriesDiagnostics() throws {
        let context = try ModelContext()
        defer { context.cleanUp() }
        let model = context.model
        let peaks = Self.makeSourcePeaks()

        model.nleTimelineClips = []
        model.selectedVideoURL = nil
        model.loadedMediaRuntimeOverrides = nil
        context.recorder2.reset()

        model.applyWaveformLoadResult(
            WaveformAsyncLoader.makeResult(
                requestID: model.waveformRequestID,
                sourceID: "unknown.mov",
                durationHint: 10,
                fps: 30,
                waveform: WaveformPeakResult(waveform: peaks, duration: 10),
                elapsedMilliseconds: 100
            ),
            filename: "unknown.mov"
        )

        #expect(context.recorder2.contains { event, fields in
            event == "nle_waveform_source_peaks_promotion_skipped"
                && fields["domain"] == .string("direct_source")
                && fields["reason"] == .string("source_identity_missing")
                && fields["photo_backed_clip_count"] != nil
                && fields["resolved_points_per_second"] != nil
        })
    }

    // MARK: - FEAT-027: the waveform describes the drawn timeline

    /// A hidden clip contributes no audio to the waveform the editor presents.
    ///
    /// This is the requirement the view model satisfies by handing the assembly
    /// the drawn clips (`nleWaveformTimelineClips`). Fed the stored clips, the
    /// assembly lays the hidden clip out at frames the drawn timeline no longer
    /// has, so the waveform comes back longer than the timeline it is drawn on
    /// and paints audio the composition does not play.
    @Test func aHiddenClipContributesNoAudioToTheDrawnWaveform() throws {
        let domain = try Self.makeSourceDomain()
        let stored = [
            Self.makeClip(
                id: "a",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 150,
                sourceStartFrame: 0,
                sourceEndFrame: 150
            ),
            makeNLESaveClip(
                id: "b",
                order: 1,
                sourcePath: Self.sourcePath,
                startFrame: 150,
                endFrame: 300,
                sourceStartFrame: 150,
                sourceEndFrame: 300,
                sourceMediaFrameCount: Self.sourceMediaFrameCount,
                isDeleted: true
            )
        ]
        let drawn = NLETimelineDisplay(clips: stored, fps: 30).projectedClips(stored)
        #expect(drawn.map(\.id) == ["a"])

        let storedWaveform = try Self.assembledWaveform(
            Self.assemble(clips: stored, domains: [Self.sourceKey: domain])
        )
        let drawnWaveform = try Self.assembledWaveform(
            Self.assemble(clips: drawn, domains: [Self.sourceKey: domain])
        )

        let drawnPeakCount = AudioWaveformExtractor.waveformPointCount(
            duration: 5,
            pointsPerSecond: Self.pointsPerSecond
        )
        #expect(storedWaveform.duration == 10)
        #expect(drawnWaveform.duration == 5)
        #expect(drawnWaveform.waveform.count == drawnPeakCount)
        // The drawn waveform is exactly the first clip's half of the stored one,
        // so the missing tail is the hidden clip's audio rather than a rounding
        // difference between two similar lengths.
        #expect(drawnWaveform.waveform == Array(storedWaveform.waveform[0..<drawnPeakCount]))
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

        let photoLibraryIdentifier = "C44AF739-1111-2222-3333-444444444444/L0/001"

        init(
            usesPhotoLibrarySource: Bool = false,
            waveformAssetLoader: (
                @MainActor @Sendable (WaveformAsyncAssetLoadRequest)
                    -> Task<WaveformAsyncLoadResult, Never>
            )? = nil
        ) throws {
            root = FileManager.default.temporaryDirectory
                .appendingPathComponent("NLEWaveformDerivedAssemblyModel", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            videoURL = root.appendingPathComponent("source.mov")
            try Data("derived-assembly-source".utf8).write(to: videoURL)
            let recorder = recorder2
            model = ContentViewModel(
                previewMode: false,
                waveformAssetLoader: waveformAssetLoader ?? WaveformAsyncLoader.load,
                automationLogger: { event, fields in
                    recorder.append(event, fields: fields)
                }
            )
            if usesPhotoLibrarySource {
                openClips = [
                    NLEWaveformDerivedAssemblyTests.makePhotoClip(
                        identifier: photoLibraryIdentifier,
                        id: "clip_0"
                    )
                ]
                sourceKey = try #require(
                    NLEWaveformSourceIdentity.photoLibrary(for: openClips[0])
                )
            } else {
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
                sourceKey = try #require(
                    WaveformAsyncLoader.canonicalMediaCacheKey(for: videoURL)
                )
            }
            let initialVideoState = VideoPresentationState(
                currentTime: 0,
                duration: 10,
                currentFrame: 0,
                totalFrames: 300,
                fps: 30,
                resolution: CGSize(width: 1920, height: 1080),
                sourceName: "source.mov"
            )
            openKey = ContentViewModel.nleMultisourceWaveformCacheKey(
                clips: openClips,
                timelineFPS: 30,
                minimumTimelineFrames: initialVideoState.totalFrames
            )
            model.nleTimelinePrimaryFPS = 30
            model.nleTimelineClips = openClips
            model.videoState = initialVideoState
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

        /// Simulates the one waveform the project open already pays for —
        /// either the cold decode or the bundled-asset restore.
        func presentCompositionWaveform(
            peaks: [Float],
            duration: TimeInterval,
            cacheSource: String = "extracted",
            elapsedMilliseconds: Int = 33_097
        ) {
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
                    elapsedMilliseconds: elapsedMilliseconds,
                    cacheHit: cacheSource != "extracted",
                    cacheSource: cacheSource
                ),
                filename: "nle_multisource_composition"
            )
        }

        /// Polls the recorder until `predicate` matches or the timeout throws,
        /// yielding MainActor so the model's async recovery tasks can progress.
        func waitForEvent(
            timeoutSeconds: TimeInterval = 10,
            _ predicate: (String, [String: AutomationLogValue]) -> Bool
        ) async throws {
            let deadline = ProcessInfo.processInfo.systemUptime + timeoutSeconds
            while !recorder2.contains(predicate) {
                guard ProcessInfo.processInfo.systemUptime < deadline else {
                    Issue.record("timed out waiting for expected automation event")
                    throw AssemblyTestFailure.notAssembled
                }
                try await Task.sleep(nanoseconds: 20_000_000)
            }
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
