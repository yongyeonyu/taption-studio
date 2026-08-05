import Foundation
import FluidAudio
import TaptionCoreEngine

/// Second 화자 인식 engine: FluidAudio's offline (VBx) CoreML pipeline.
///
/// License record (paid, closed-source App Store product):
///  - SDK  — FluidAudio, Apache-2.0, pinned to v0.15.5
///    (commit 19600a485baa4998812e4654b70d2bab8f2c9949).
///  - Weights — `FluidInference/speaker-diarization-coreml`, CC-BY-4.0, ungated,
///    pinned to revision 1ed7a662fdc7109e36d822db793ee6eebdaf8594. The
///    CC-BY attribution duty was accepted by the owner on 2026-08-05 and is
///    discharged by the Open Source Licenses Help topic.
///
/// Two rules make this a *Taption* engine rather than a bolted-on SDK:
///
///  1. **The app owns the artifacts.** FluidAudio's `ModelHub` will happily
///     download unpinned weights when a required file is missing. We only ever
///     hand it a directory that `SpeakerDiarizationEngineArtifactVerifier` has
///     already verified file-by-file, so the SDK's own fetch path is never
///     reached. `prepareModels()` — the API that downloads — is deliberately
///     never called.
///  2. **Subtitle truth stays ours.** FluidAudio returns a speaker *timeline*.
///     It never sees a subtitle, never proposes timing and never edits text.
///     Its segments are converted into the same labeled windows the first-party
///     engine produces, and then run through the identical
///     `speakerLabel` / `anchoredSpeakerIDMapping` attribution, so both engines
///     assign speakers by exactly the same rule.
@available(iOS 17.0, *)
nonisolated enum FluidAudioSpeakerDiarizer {
    /// Graded by Taption's own three-way confidence, so the
    /// provisional/indeterminate presentation is identical for both engines.
    ///
    /// The VBx pipeline emits no silhouette and its `qualityScore` was measured
    /// as a constant 1.0, so `clusterScore` carries a silhouette computed over
    /// the speaker embeddings the pipeline returns — the same kind of statistic
    /// the first-party engine produces, under cosine distance.
    static func analyze(
        audio: SpeakerDiarizationAudio,
        subtitles: [SubtitleSegment],
        maximumSpeakers: Int = OnDeviceSpeakerDiarizer.maximumSpeakerCount,
        modelDirectory: URL,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> SpeakerDiarizationAnalysisResult {
        let candidates = subtitles
            .filter {
                !$0.isGap
                    && $0.end > $0.start
                    && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            .sorted {
                if $0.start != $1.start { return $0.start < $1.start }
                return $0.end < $1.end
            }
        guard !candidates.isEmpty else {
            throw SpeakerDiarizationError.noAnalyzableSubtitles
        }
        guard !audio.samples.isEmpty, audio.sampleRate > 0 else {
            throw SpeakerDiarizationError.noAudioTrack
        }

        let manager = OfflineDiarizerManager()
        // Load ONLY from the verified directory. No `prepareModels()`, so no
        // unpinned download can happen behind the owner's back.
        let models = try await OfflineDiarizerModels.load(from: modelDirectory)
        manager.initialize(models: models)
        onProgress?(0.1)

        let scale = 1.0 / Double(Int16.max)
        var samples = [Float]()
        samples.reserveCapacity(audio.samples.count)
        for sample in audio.samples {
            samples.append(Float(Double(sample) * scale))
        }
        if Task.isCancelled { throw SpeakerDiarizationError.cancelled }

        let result = try await manager.process(audio: samples) { processed, total in
            guard total > 0 else { return }
            onProgress?(0.1 + (Double(processed) / Double(total)) * 0.85)
        }
        if Task.isCancelled { throw SpeakerDiarizationError.cancelled }

        return assemble(
            segments: result.segments,
            candidates: candidates,
            maximumSpeakers: maximumSpeakers,
            analyzedWindowCount: result.segments.count,
            onProgress: onProgress
        )
    }

    /// Pure conversion, exposed so the mapping can be tested without CoreML.
    static func assemble(
        segments: [TimedSpeakerSegment],
        candidates: [SubtitleSegment],
        maximumSpeakers: Int = OnDeviceSpeakerDiarizer.maximumSpeakerCount,
        analyzedWindowCount: Int,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) -> SpeakerDiarizationAnalysisResult {
        let ordered = segments
            .filter { $0.endTimeSeconds > $0.startTimeSeconds }
            .sorted { $0.startTimeSeconds < $1.startTimeSeconds }
        guard !ordered.isEmpty else {
            return SpeakerDiarizationAnalysisResult(
                assignments: candidates.map {
                    SpeakerDiarizationAssignment(segmentID: $0.id, speakerID: "00")
                },
                speakerCount: candidates.isEmpty ? 0 : 1,
                clusterScore: 0,
                analyzedSegmentCount: candidates.count,
                analyzedWindowCount: analyzedWindowCount,
                separationConfidence: .indeterminate
            )
        }

        // FluidAudio's speaker ids are opaque strings; first-appearance order is
        // what makes them stable small integers, and the cap is what keeps every
        // emitted id inside a renderable `SpeakerPresentation` slot.
        var labelByFluidID: [String: Int] = [:]
        var nextLabel = 0
        var labeledWindows: [(start: TimeInterval, end: TimeInterval, label: Int)] = []
        labeledWindows.reserveCapacity(ordered.count)
        for segment in ordered {
            let label: Int
            if let existing = labelByFluidID[segment.speakerId] {
                label = existing
            } else if nextLabel < max(1, min(maximumSpeakers, OnDeviceSpeakerDiarizer.maximumSpeakerCount)) {
                label = nextLabel
                labelByFluidID[segment.speakerId] = nextLabel
                nextLabel += 1
            } else {
                // Past the cap: fold into the nearest already-known speaker
                // rather than emitting an id no badge or SRT color can render.
                label = 0
                labelByFluidID[segment.speakerId] = 0
            }
            labeledWindows.append(
                (TimeInterval(segment.startTimeSeconds), TimeInterval(segment.endTimeSeconds), label)
            )
        }

        let speakerIDByLabel = OnDeviceSpeakerDiarizer.anchoredSpeakerIDMapping(
            labeledWindows: labeledWindows,
            subtitles: candidates
        )
        let assignments = candidates.map { segment in
            let label = OnDeviceSpeakerDiarizer.speakerLabel(
                start: segment.start,
                end: segment.end,
                labeledWindows: labeledWindows
            )
            let speakerID = speakerIDByLabel[label] ?? label
            return SpeakerDiarizationAssignment(
                segmentID: segment.id,
                speakerID: String(format: "%02d", speakerID)
            )
        }
        let speakerCount = max(1, Set(assignments.map(\.speakerID)).count)

        // Separation score.
        //
        // Measured on the simulator 2026-08-05: the offline VBx pipeline returns
        // `qualityScore` = 1.0 for every segment, so a duration-weighted mean of
        // it is a constant and would make this engine permanently "confident" —
        // a fake signal, which is worse than none. The real, comparable
        // statistic is a silhouette over the speaker embeddings the pipeline
        // already returns, so that is what the shared policy grades.
        let quality = embeddingSilhouette(
            embeddings: ordered.map(\.embedding),
            labels: labeledWindows.map(\.label)
        )
        let distinctLabels = Set(labeledWindows.map(\.label))
        let minorityShare = SpeakerDiarizationSeparationPolicy.minorityWindowShare(
            labels: labeledWindows.map(\.label)
        )
        let confidence = speakerCount > 1
            ? SpeakerDiarizationSeparationPolicy.confidence(
                clusterScore: quality,
                clusterCount: distinctLabels.count,
                minorityWindowShare: minorityShare
            )
            : .indeterminate

        onProgress?(1)
        return SpeakerDiarizationAnalysisResult(
            assignments: assignments,
            speakerCount: speakerCount,
            clusterScore: quality,
            analyzedSegmentCount: assignments.count,
            clusterScoreByCount: [distinctLabels.count: quality],
            analyzedWindowCount: analyzedWindowCount,
            subtitleWindowCount: labeledWindows.count,
            speechWindowCount: labeledWindows.count,
            separationConfidence: confidence,
            selectedClusterCount: distinctLabels.count,
            minorityWindowShare: minorityShare
        )
    }

    /// Mean silhouette of the per-segment speaker embeddings under cosine
    /// distance, sampled like the first-party engine so both numbers mean the
    /// same thing when they reach `SpeakerDiarizationSeparationPolicy`.
    static func embeddingSilhouette(embeddings: [[Float]], labels: [Int]) -> Double {
        guard embeddings.count == labels.count, embeddings.count > 2 else { return 0 }
        let unit: [[Double]] = embeddings.map { vector in
            let values = vector.map(Double.init)
            let norm = sqrt(values.reduce(0) { $0 + $1 * $1 })
            guard norm > 0.000_001 else { return values }
            return values.map { $0 / norm }
        }
        let clusters = Dictionary(grouping: unit.indices, by: { labels[$0] })
        guard clusters.count > 1 else { return 0 }
        let sampled: [Int]
        if unit.count <= 320 {
            sampled = Array(unit.indices)
        } else {
            let step = Double(unit.count - 1) / 319.0
            sampled = (0..<320).map { Int((Double($0) * step).rounded()) }
        }
        var total = 0.0
        for index in sampled {
            let own = labels[index]
            let peers = (clusters[own] ?? []).filter { $0 != index }
            let within = peers.isEmpty
                ? 0
                : peers.reduce(0) { $0 + cosineDistance(unit[index], unit[$1]) }
                    / Double(peers.count)
            var nearestOther = Double.infinity
            for (label, members) in clusters where label != own && !members.isEmpty {
                let distance = members.reduce(0) {
                    $0 + cosineDistance(unit[index], unit[$1])
                } / Double(members.count)
                nearestOther = min(nearestOther, distance)
            }
            let denominator = max(within, nearestOther)
            total += denominator > 0 && nearestOther.isFinite
                ? (nearestOther - within) / denominator
                : 0
        }
        return total / Double(max(1, sampled.count))
    }

    private static func cosineDistance(_ left: [Double], _ right: [Double]) -> Double {
        guard left.count == right.count, !left.isEmpty else { return 1 }
        var dot = 0.0
        for index in left.indices { dot += left[index] * right[index] }
        return 1 - max(-1, min(1, dot))
    }
}
