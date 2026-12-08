import Foundation
import CoreML
import FluidAudio
import TaptionCoreEngine

/// Second 화자 인식 engine: FluidAudio's offline (VBx) CoreML pipeline.
///
/// License record (paid, closed-source App Store product):
///  - SDK  — FluidAudio, Apache-2.0, pinned to v0.18.6
///    (commit c95fd7a2b744a70d6c58631093d5b6f8eabc81cd).
///    The package reference enables only the `Diarizer` trait. The default
///    `TTS` trait bundles LuxTTS G2P data derived from espeak-ng
///    (GPL-3.0-or-later), and `NemoTextProcessing` links a prebuilt binary the
///    app never calls; neither may ship in this product.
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
    /// One reconstructed speaker span, in Taption's vocabulary. The SDK's
    /// `TimedSpeakerSegment` stops at `analyze`, so the mapping below — and its
    /// tests — never depend on the package.
    struct SpeakerSpan: Equatable, Sendable {
        let engineSpeakerID: String
        let start: TimeInterval
        let end: TimeInterval
    }

    /// One analysis window the clusterer actually consumed, with the embedding
    /// it consumed. This is the only per-observation vector the pipeline
    /// produces; a span carries its cluster centroid instead.
    struct SpeakerWindow: Equatable, Sendable {
        let engineSpeakerID: String
        let embedding: [Float]
    }

    /// What Taption demands of the SDK pipeline, separated from the SDK type so
    /// the demand itself is assertable.
    struct PipelineContract: Equatable, Sendable {
        let minimumSpeakers: Int
        let maximumSpeakers: Int
        let preservesOverlappingSpans: Bool
        let exposesWindowEmbeddings: Bool
    }

    /// Three deliberate departures from `OfflineDiarizerConfig.default`, each
    /// one a field failure:
    ///
    ///  1. **Speaker-count bounds.** The default leaves `minSpeakers` and
    ///     `maxSpeakers` nil, so `OfflineDiarizerManager` never builds a
    ///     `SpeakerCountConstraints` at all and VBx is free to converge to a
    ///     single cluster. Field session 0C6F871B (2026-08-05, 1,692.58 s of two
    ///     voices, 643 subtitles) did exactly that: every one of the 208
    ///     reconstructed spans came back `S1`, so Taption saw one speaker,
    ///     graded it `indeterminate` and assigned nothing at all. The
    ///     first-party clusterer never had this failure mode because it always
    ///     evaluates k = 2…max and lets `SpeakerDiarizationSeparationPolicy`
    ///     decide. Asking the SDK for the same bounds restores that contract; a
    ///     genuinely single-voice file still fails closed, now through the
    ///     shared confidence gate instead of through a silent k = 1.
    ///  2. **Overlap survives.** `exclusiveSegments` (SDK default `true`) trims
    ///     every concurrent span away, so simultaneous speech was unrecoverable
    ///     downstream. Off, reconstruction keeps both spans and
    ///     `OnDeviceSpeakerDiarizer.coSpeakerLabels` can measure it.
    ///  3. **Real embeddings.** `exposeChunkEmbeddings` returns the per-window
    ///     speaker embeddings, which is what a silhouette needs. See
    ///     `embeddingSilhouette`.
    static func pipelineContract(maximumSpeakers: Int) -> PipelineContract {
        PipelineContract(
            minimumSpeakers: 2,
            maximumSpeakers: max(
                2,
                min(maximumSpeakers, OnDeviceSpeakerDiarizer.maximumSpeakerCount)
            ),
            preservesOverlappingSpans: true,
            exposesWindowEmbeddings: true
        )
    }

    static func configuration(maximumSpeakers: Int) -> OfflineDiarizerConfig {
        let contract = pipelineContract(maximumSpeakers: maximumSpeakers)
        return OfflineDiarizerConfig(
            clustering: OfflineDiarizerConfig.Clustering(
                threshold: OfflineDiarizerConfig.Clustering.community.threshold,
                warmStartFa: OfflineDiarizerConfig.Clustering.community.warmStartFa,
                warmStartFb: OfflineDiarizerConfig.Clustering.community.warmStartFb,
                minSpeakers: contract.minimumSpeakers,
                maxSpeakers: contract.maximumSpeakers
            ),
            postProcessing: OfflineDiarizerConfig.PostProcessing(
                minGapDurationSeconds:
                    OfflineDiarizerConfig.PostProcessing.community.minGapDurationSeconds,
                exclusiveSegments: !contract.preservesOverlappingSpans
            ),
            exposeChunkEmbeddings: contract.exposesWindowEmbeddings
        )
    }

    static func modelConfiguration() -> MLModelConfiguration {
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuAndNeuralEngine
        return configuration
    }

    static func analyze(
        audio: SpeakerDiarizationAudio,
        subtitles: [SubtitleSegment],
        maximumSpeakers: Int = OnDeviceSpeakerDiarizer.maximumSpeakerCount,
        modelDirectory: URL,
        previousRunSubtitleIDs: Set<UUID> = [],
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
        let resolvedMaximumSpeakerCount = min(
            OnDeviceSpeakerDiarizer.maximumSpeakerCount,
            max(1, maximumSpeakers)
        )
        if resolvedMaximumSpeakerCount == 1 {
            onProgress?(1)
            return OnDeviceSpeakerDiarizer.singleSpeakerResult(
                for: candidates,
                separationConfidence: .confident
            )
        }

        let manager = OfflineDiarizerManager(
            config: configuration(maximumSpeakers: resolvedMaximumSpeakerCount)
        )
        // Load ONLY from the verified directory. No `prepareModels()`, so no
        // unpinned download can happen behind the owner's back.
        let models = try await OfflineDiarizerModels.load(
            from: modelDirectory,
            configuration: modelConfiguration()
        )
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
            spans: result.segments.map {
                SpeakerSpan(
                    engineSpeakerID: $0.speakerId,
                    start: TimeInterval($0.startTimeSeconds),
                    end: TimeInterval($0.endTimeSeconds)
                )
            },
            windows: (result.chunkEmbeddings ?? []).map {
                SpeakerWindow(engineSpeakerID: $0.speakerId, embedding: $0.embedding256)
            },
            candidates: candidates,
            maximumSpeakers: resolvedMaximumSpeakerCount,
            previousRunSubtitleIDs: previousRunSubtitleIDs,
            onProgress: onProgress
        )
    }

    /// Pure conversion, exposed so the mapping can be tested without CoreML.
    static func assemble(
        spans: [SpeakerSpan],
        windows: [SpeakerWindow] = [],
        candidates: [SubtitleSegment],
        maximumSpeakers: Int = OnDeviceSpeakerDiarizer.maximumSpeakerCount,
        previousRunSubtitleIDs: Set<UUID> = [],
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) -> SpeakerDiarizationAnalysisResult {
        // Window accounting used to report the span count under all three window
        // fields, which is why field session 0C6F871B read as "208 windows"
        // against the first-party engine's 3,384 and looked like a truncated
        // decode. They are different quantities: 208 was the number of
        // reconstructed speaker *spans*. The engine's real analysis windows are
        // its per-window speaker embeddings.
        let analyzedWindowCount = windows.isEmpty ? spans.count : windows.count
        let resolvedMaximumSpeakerCount = min(
            OnDeviceSpeakerDiarizer.maximumSpeakerCount,
            max(1, maximumSpeakers)
        )
        if resolvedMaximumSpeakerCount == 1 {
            onProgress?(1)
            return OnDeviceSpeakerDiarizer.singleSpeakerResult(
                for: candidates,
                separationConfidence: .confident,
                analyzedWindowCount: analyzedWindowCount,
                subtitleWindowCount: candidates.count,
                speechWindowCount: spans.count
            )
        }
        let ordered = spans
            .filter { $0.end > $0.start }
            .sorted { $0.start < $1.start }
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
        for span in ordered {
            let label: Int
            if let existing = labelByFluidID[span.engineSpeakerID] {
                label = existing
            } else if nextLabel < resolvedMaximumSpeakerCount {
                label = nextLabel
                labelByFluidID[span.engineSpeakerID] = nextLabel
                nextLabel += 1
            } else {
                // Unreachable while `pipelineContract` caps the SDK itself; kept
                // as a defensive fold so an id no badge or SRT color can render
                // can never escape.
                label = 0
                labelByFluidID[span.engineSpeakerID] = 0
            }
            labeledWindows.append((span.start, span.end, label))
        }

        // Keep the symmetric parameter for rerun provenance, but automatic
        // visible numbering no longer accepts prior subtitle anchors.
        _ = previousRunSubtitleIDs
        let speakerIDByLabel = OnDeviceSpeakerDiarizer.anchoredSpeakerIDMapping(
            labeledWindows: labeledWindows,
            subtitles: []
        )
        let speakerID: (Int) -> String = { label in
            String(format: "%02d", speakerIDByLabel[label] ?? label)
        }
        // Same meaning as the first-party engine's field: analysis windows that
        // intersect a non-empty subtitle.
        let subtitleWindowCount = labeledWindows.filter { window in
            candidates.contains { $0.start < window.end && window.start < $0.end }
        }.count
        let assignments = candidates.map { segment in
            let label = OnDeviceSpeakerDiarizer.speakerLabel(
                start: segment.start,
                end: segment.end,
                labeledWindows: labeledWindows
            )
            // Overlap survives reconstruction now (`exclusiveSegments == false`),
            // so a caption that covers two people talking over each other is
            // attributed to both instead of silently losing one of them.
            let coLabels = OnDeviceSpeakerDiarizer.coSpeakerLabels(
                start: segment.start,
                end: segment.end,
                primaryLabel: label,
                overlappingWindows: labeledWindows
            )
            return SpeakerDiarizationAssignment(
                segmentID: segment.id,
                speakerID: speakerID(label),
                coSpeakerIDs: coLabels.map(speakerID)
            )
        }
        let speakerCount = max(
            1,
            Set(assignments.flatMap { [$0.speakerID] + $0.coSpeakerIDs }).count
        )

        // Separation score.
        //
        // Measured on the simulator 2026-08-05: the offline VBx pipeline returns
        // `qualityScore` = 1.0 for every segment, so a duration-weighted mean of
        // it is a constant and would make this engine permanently "confident" —
        // a fake signal, which is worse than none.
        //
        // The silhouette below used to be fed `TimedSpeakerSegment.embedding`,
        // which `OfflineReconstruction.appendSegment` fills with the *cluster
        // centroid*, not a per-span embedding. Every span of a cluster therefore
        // carried a byte-identical vector, making the statistic degenerate: 0
        // with one cluster and ~1 with two, never a value the provisional band
        // could ever see. `exposeChunkEmbeddings` returns the real per-window
        // embeddings the clusterer actually consumed, which is the comparable
        // statistic the first-party engine produces.
        let labelByEngineSpeakerID = labelByFluidID
        let scored: [(embedding: [Float], label: Int)] = windows.compactMap {
            guard let label = labelByEngineSpeakerID[$0.engineSpeakerID] else { return nil }
            return ($0.embedding, label)
        }
        let quality = embeddingSilhouette(
            embeddings: scored.map(\.embedding),
            labels: scored.map(\.label)
        )
        let distinctLabels = Set(labeledWindows.map(\.label))
        let minorityShare = SpeakerDiarizationSeparationPolicy.minorityWindowShare(
            labels: scored.isEmpty ? labeledWindows.map(\.label) : scored.map(\.label)
        )
        let confidence: SpeakerDiarizationSeparationConfidence
        if speakerCount <= 1 {
            confidence = .indeterminate
        } else if scored.count > 2 {
            confidence = SpeakerDiarizationSeparationPolicy.confidence(
                clusterScore: quality,
                clusterCount: distinctLabels.count,
                minorityWindowShare: minorityShare
            )
        } else {
            // No per-window embeddings came back, so there is no honest score to
            // grade. A multi-speaker split is still evidence; report it as the
            // starting point it is rather than inventing a number or throwing a
            // usable result away.
            confidence = .provisional
        }

        onProgress?(1)
        return SpeakerDiarizationAnalysisResult(
            assignments: assignments,
            speakerCount: speakerCount,
            clusterScore: quality,
            analyzedSegmentCount: assignments.count,
            clusterScoreByCount: [distinctLabels.count: quality],
            analyzedWindowCount: analyzedWindowCount,
            subtitleWindowCount: subtitleWindowCount,
            speechWindowCount: labeledWindows.count,
            separationConfidence: confidence,
            selectedClusterCount: distinctLabels.count,
            minorityWindowShare: minorityShare
        )
    }

    /// Mean silhouette of the per-window speaker embeddings under cosine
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
