import Foundation

nonisolated struct SpeakerDiarizationAudio: Sendable {
    let samples: [Int16]
    let sampleRate: Int
    let duration: TimeInterval
}

nonisolated struct SpeakerDiarizationAssignment: Equatable, Sendable {
    let segmentID: UUID
    let speakerID: String
}

nonisolated struct SpeakerDiarizationAnalysisResult: Equatable, Sendable {
    let assignments: [SpeakerDiarizationAssignment]
    let speakerCount: Int
    let clusterScore: Double
    let analyzedSegmentCount: Int
}

nonisolated struct SpeakerDiarizationSubtitleAssemblyResult: Equatable, Sendable {
    let subtitles: [SubtitleSegment]
    let removedSegmentToKeptSegment: [UUID: UUID]
    let twoLineDialogueCount: Int
}

nonisolated enum SpeakerDiarizationError: LocalizedError, Equatable, Sendable {
    case noAudioTrack
    case audioReaderUnavailable
    case audioReaderFailed(String)
    case noAnalyzableSubtitles
    case cancelled

    var errorDescription: String? {
        switch self {
        case .noAudioTrack:
            return "The video does not contain an audio track."
        case .audioReaderUnavailable:
            return "The audio track could not be prepared for speaker recognition."
        case let .audioReaderFailed(reason):
            return reason.isEmpty ? "Speaker recognition could not read the audio track." : reason
        case .noAnalyzableSubtitles:
            return "Create or load subtitles before starting speaker recognition."
        case .cancelled:
            return "Speaker recognition was cancelled."
        }
    }
}

/// Deterministic acoustic feature extraction and clustering.
///
/// The 100 ms frame signature combines energy-independent waveform shape,
/// spectral-slope proxies and normalized autocorrelation at human pitch lags.
/// AISS-compatible 1.5 second windows reuse those frames at a 0.5 second hop,
/// so a long video's PCM is scanned once. Subtitle assignment then uses the
/// largest accumulated overlap instead of averaging a whole subtitle across a
/// possible speaker change.
nonisolated enum OnDeviceSpeakerDiarizer {
    static let maximumSpeakerCount = 3
    static let frameHopSeconds: TimeInterval = 0.1
    static let analysisWindowSeconds: TimeInterval = 1.5
    static let analysisWindowHopSeconds: TimeInterval = 0.5
    static let minimumAcceptedClusterScore = 0.18

    private struct TimedFeatureVector {
        let start: TimeInterval
        let end: TimeInterval
        let vector: [Double]
    }

    static func analyze(
        audio: SpeakerDiarizationAudio,
        subtitles: [SubtitleSegment],
        maximumSpeakers: Int = maximumSpeakerCount,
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

        let frameFeatures = try await timelineFrameFeatures(
            samples: audio.samples,
            sampleRate: audio.sampleRate,
            onProgress: { fraction in
                onProgress?(fraction * 0.7)
            }
        )
        guard !frameFeatures.isEmpty else {
            return singleSpeakerResult(for: candidates)
        }

        let windows = try await timedFeatureWindows(
            frameFeatures: frameFeatures,
            audioDuration: audio.duration,
            onProgress: { fraction in
                onProgress?(0.7 + (fraction * 0.15))
            }
        )
        guard !windows.isEmpty else {
            return singleSpeakerResult(for: candidates)
        }

        let normalized = standardizedUnitVectors(windows.map(\.vector))
        let cluster = bestCluster(
            vectors: normalized,
            maximumSpeakers: min(maximumSpeakerCount, max(1, maximumSpeakers))
        )
        var labels = smooth(labels: cluster.labels)
        labels = stableFirstAppearanceLabels(labels)
        let speakerIDByLabel = anchoredSpeakerIDMapping(
            windows: windows,
            labels: labels,
            subtitles: candidates
        )
        let assignments = candidates.map { segment in
            let label = speakerLabel(
                start: segment.start,
                end: segment.end,
                windows: windows,
                labels: labels
            )
            let speakerID = speakerIDByLabel[label] ?? label
            return SpeakerDiarizationAssignment(
                segmentID: segment.id,
                speakerID: String(format: "%02d", speakerID)
            )
        }
        let speakerCount = max(1, Set(assignments.map(\.speakerID)).count)
        onProgress?(1)
        return SpeakerDiarizationAnalysisResult(
            assignments: assignments,
            speakerCount: speakerCount,
            clusterScore: cluster.score,
            analyzedSegmentCount: assignments.count
        )
    }

    static func frameFeatureVector(_ samples: ArraySlice<Int16>) -> [Double]? {
        guard samples.count >= 64 else { return nil }
        let stride = max(1, samples.count / 400)
        var values: [Double] = []
        values.reserveCapacity((samples.count + stride - 1) / stride)
        var index = samples.startIndex
        while index < samples.endIndex {
            values.append(Double(samples[index]) / Double(Int16.max))
            index += stride
        }
        guard values.count >= 48 else { return nil }

        var energy = 0.0
        var absolute = 0.0
        var peak = 0.0
        var zeroCrossings = 0
        for sampleIndex in values.indices {
            let value = values[sampleIndex]
            energy += value * value
            absolute += abs(value)
            peak = max(peak, abs(value))
            if sampleIndex > 0,
               (value >= 0) != (values[sampleIndex - 1] >= 0) {
                zeroCrossings += 1
            }
        }
        let rms = sqrt(energy / Double(values.count))
        guard rms > 0.000_01 else { return nil }
        let meanAbsolute = absolute / Double(values.count)
        var features: [Double] = [
            log(max(rms, 0.000_01)),
            meanAbsolute / rms,
            peak / rms,
            Double(zeroCrossings) / Double(max(1, values.count - 1))
        ]

        for lag in [1, 2, 4, 8] {
            var differenceEnergy = 0.0
            for sampleIndex in lag..<values.count {
                let delta = values[sampleIndex] - values[sampleIndex - lag]
                differenceEnergy += delta * delta
            }
            features.append(
                sqrt(differenceEnergy / Double(max(1, values.count - lag))) / rms
            )
        }

        // The downsampled vector spans roughly 4 kHz. These lags cover the
        // principal adult/child voice pitch range without identifying a person.
        for lag in [8, 10, 13, 16, 20, 25, 32, 40, 50] where lag < values.count / 2 {
            var numerator = 0.0
            var leftEnergy = 0.0
            var rightEnergy = 0.0
            for sampleIndex in lag..<values.count {
                let left = values[sampleIndex]
                let right = values[sampleIndex - lag]
                numerator += left * right
                leftEnergy += left * left
                rightEnergy += right * right
            }
            let denominator = sqrt(leftEnergy * rightEnergy)
            features.append(denominator > 0.000_000_1 ? numerator / denominator : 0)
        }
        return features
    }

    static func clusterForTesting(
        vectors: [[Double]],
        maximumSpeakers: Int = maximumSpeakerCount
    ) -> (labels: [Int], score: Double) {
        let cluster = bestCluster(
            vectors: standardizedUnitVectors(vectors),
            maximumSpeakers: maximumSpeakers
        )
        return (stableFirstAppearanceLabels(smooth(labels: cluster.labels)), cluster.score)
    }

    static func speakerLabelForTesting(
        start: TimeInterval,
        end: TimeInterval,
        windows: [(start: TimeInterval, end: TimeInterval, label: Int)]
    ) -> Int {
        let timed = windows.map {
            TimedFeatureVector(start: $0.start, end: $0.end, vector: [Double($0.label)])
        }
        return speakerLabel(
            start: start,
            end: end,
            windows: timed,
            labels: windows.map(\.label)
        )
    }

    static func anchoredSpeakerIDMappingForTesting(
        windows: [(start: TimeInterval, end: TimeInterval, label: Int)],
        subtitles: [SubtitleSegment]
    ) -> [Int: Int] {
        let timed = windows.map {
            TimedFeatureVector(start: $0.start, end: $0.end, vector: [Double($0.label)])
        }
        return anchoredSpeakerIDMapping(
            windows: timed,
            labels: windows.map(\.label),
            subtitles: subtitles
        )
    }

    private static func timelineFrameFeatures(
        samples: [Int16],
        sampleRate: Int,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> [[Double]?] {
        let hop = max(1, Int((Double(sampleRate) * frameHopSeconds).rounded()))
        let window = max(hop, Int((Double(sampleRate) * 0.08).rounded()))
        let frameCount = max(1, ((samples.count - 1) / hop) + 1)
        var features: [[Double]?] = []
        features.reserveCapacity(frameCount)
        for frameIndex in 0..<frameCount {
            if Task.isCancelled { throw SpeakerDiarizationError.cancelled }
            let start = frameIndex * hop
            let end = min(samples.count, start + window)
            features.append(start < end ? frameFeatureVector(samples[start..<end]) : nil)
            if frameIndex.isMultiple(of: 128) {
                onProgress?(Double(frameIndex + 1) / Double(frameCount))
                await Task.yield()
            }
        }
        onProgress?(1)
        return features
    }

    private static func timedFeatureWindows(
        frameFeatures: [[Double]?],
        audioDuration: TimeInterval,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> [TimedFeatureVector] {
        let availableDuration = min(
            max(0, audioDuration),
            Double(frameFeatures.count) * frameHopSeconds
        )
        guard availableDuration > 0 else { return [] }
        let windowCount = max(
            1,
            Int(ceil(max(0, availableDuration - analysisWindowSeconds)
                / analysisWindowHopSeconds)) + 1
        )
        var windows: [TimedFeatureVector] = []
        windows.reserveCapacity(windowCount)
        for index in 0..<windowCount {
            if Task.isCancelled { throw SpeakerDiarizationError.cancelled }
            let start = Double(index) * analysisWindowHopSeconds
            let end = min(availableDuration, start + analysisWindowSeconds)
            if let vector = pooledFeatureVector(
                start: start,
                end: end,
                frameFeatures: frameFeatures
            ) {
                windows.append(
                    TimedFeatureVector(start: start, end: end, vector: vector)
                )
            }
            if index.isMultiple(of: 64) {
                onProgress?(Double(index + 1) / Double(windowCount))
                await Task.yield()
            }
        }
        onProgress?(1)
        return windows
    }

    private static func pooledFeatureVector(
        start: TimeInterval,
        end: TimeInterval,
        frameFeatures: [[Double]?]
    ) -> [Double]? {
        guard end > start, !frameFeatures.isEmpty else { return nil }
        let firstFrame = max(0, Int((start / frameHopSeconds).rounded(.down)))
        let lastFrame = min(
            frameFeatures.count - 1,
            Int((end / frameHopSeconds).rounded(.up))
        )
        guard firstFrame <= lastFrame else { return nil }
        let selected = frameFeatures[firstFrame...lastFrame].compactMap { $0 }
        guard let first = selected.first, !first.isEmpty else { return nil }
        let dimension = first.count
        var means = Array(repeating: 0.0, count: dimension)
        var squares = Array(repeating: 0.0, count: dimension)
        var count = 0
        for vector in selected where vector.count == dimension {
            count += 1
            for index in 0..<dimension {
                means[index] += vector[index]
                squares[index] += vector[index] * vector[index]
            }
        }
        guard count > 0 else { return nil }
        let divisor = Double(count)
        for index in 0..<dimension {
            means[index] /= divisor
            squares[index] = sqrt(max(0, (squares[index] / divisor) - means[index] * means[index]))
        }
        return means + squares
    }

    private static func speakerLabel(
        start: TimeInterval,
        end: TimeInterval,
        windows: [TimedFeatureVector],
        labels: [Int]
    ) -> Int {
        guard !windows.isEmpty, windows.count == labels.count else { return 0 }
        let rangeEnd = max(start, end)
        var overlapByLabel: [Int: TimeInterval] = [:]
        for (index, window) in windows.enumerated() {
            let overlap = min(rangeEnd, window.end) - max(start, window.start)
            if overlap > 0 {
                overlapByLabel[labels[index], default: 0] += overlap
            }
        }
        if let best = overlapByLabel.max(by: { left, right in
            if left.value != right.value { return left.value < right.value }
            return left.key > right.key
        }) {
            return best.key
        }

        let midpoint = start + ((rangeEnd - start) * 0.5)
        return windows.indices.min(by: { left, right in
            let leftMidpoint = windows[left].start
                + ((windows[left].end - windows[left].start) * 0.5)
            let rightMidpoint = windows[right].start
                + ((windows[right].end - windows[right].start) * 0.5)
            return abs(midpoint - leftMidpoint) < abs(midpoint - rightMidpoint)
        }).map { labels[$0] } ?? 0
    }

    private static func anchoredSpeakerIDMapping(
        windows: [TimedFeatureVector],
        labels: [Int],
        subtitles: [SubtitleSegment]
    ) -> [Int: Int] {
        guard windows.count == labels.count else { return [:] }
        var overlapByPair: [LabelSpeakerPair: TimeInterval] = [:]
        for subtitle in subtitles {
            guard let normalized = SpeakerPresentation.normalizedID(subtitle.speaker),
                  let speakerID = Int(normalized),
                  (0..<maximumSpeakerCount).contains(speakerID) else {
                continue
            }
            for (index, window) in windows.enumerated() {
                let overlap = min(subtitle.end, window.end)
                    - max(subtitle.start, window.start)
                if overlap > 0 {
                    let pair = LabelSpeakerPair(label: labels[index], speakerID: speakerID)
                    overlapByPair[pair, default: 0] += overlap
                }
            }
        }

        var mapping: [Int: Int] = [:]
        var usedSpeakerIDs: Set<Int> = []
        let rankedPairs = overlapByPair.sorted {
            if $0.value != $1.value { return $0.value > $1.value }
            if $0.key.label != $1.key.label { return $0.key.label < $1.key.label }
            return $0.key.speakerID < $1.key.speakerID
        }
        for (pair, _) in rankedPairs
        where mapping[pair.label] == nil && !usedSpeakerIDs.contains(pair.speakerID) {
            mapping[pair.label] = pair.speakerID
            usedSpeakerIDs.insert(pair.speakerID)
        }

        var remainingSpeakerIDs = (0..<maximumSpeakerCount).filter {
            !usedSpeakerIDs.contains($0)
        }
        for label in labels where mapping[label] == nil {
            let next = remainingSpeakerIDs.isEmpty
                ? (usedSpeakerIDs.max() ?? -1) + 1
                : remainingSpeakerIDs.removeFirst()
            mapping[label] = next
            usedSpeakerIDs.insert(next)
        }
        return mapping
    }

    private struct LabelSpeakerPair: Hashable {
        let label: Int
        let speakerID: Int
    }

    private static func standardizedUnitVectors(_ vectors: [[Double]]) -> [[Double]] {
        guard let first = vectors.first, !first.isEmpty else { return vectors }
        let dimension = first.count
        let compatible = vectors.filter { $0.count == dimension }
        guard !compatible.isEmpty else { return [] }
        var means = Array(repeating: 0.0, count: dimension)
        for vector in compatible {
            for index in 0..<dimension { means[index] += vector[index] }
        }
        for index in 0..<dimension { means[index] /= Double(compatible.count) }
        var deviations = Array(repeating: 0.0, count: dimension)
        for vector in compatible {
            for index in 0..<dimension {
                let delta = vector[index] - means[index]
                deviations[index] += delta * delta
            }
        }
        for index in 0..<dimension {
            deviations[index] = max(0.000_1, sqrt(deviations[index] / Double(compatible.count)))
        }
        return compatible.map { vector in
            var normalized = (0..<dimension).map {
                (vector[$0] - means[$0]) / deviations[$0]
            }
            let norm = sqrt(normalized.reduce(0) { $0 + $1 * $1 })
            if norm > 0.000_001 {
                for index in normalized.indices { normalized[index] /= norm }
            }
            return normalized
        }
    }

    private struct ClusterResult {
        let labels: [Int]
        let score: Double
    }

    private static func bestCluster(
        vectors: [[Double]],
        maximumSpeakers: Int
    ) -> ClusterResult {
        guard vectors.count >= 4,
              maximumSpeakers >= 2 else {
            return ClusterResult(labels: Array(repeating: 0, count: vectors.count), score: 0)
        }
        let maximum = min(maximumSpeakers, 3, max(1, vectors.count / 2))
        var best: ClusterResult?
        for count in 2...maximum {
            let labels = kMeans(vectors: vectors, clusterCount: count)
            guard Set(labels).count == count else { continue }
            let score = silhouetteScore(vectors: vectors, labels: labels)
            if best == nil || score > (best?.score ?? -.infinity) {
                best = ClusterResult(labels: labels, score: score)
            }
        }
        guard let best, best.score >= minimumAcceptedClusterScore else {
            return ClusterResult(labels: Array(repeating: 0, count: vectors.count), score: best?.score ?? 0)
        }
        return best
    }

    private static func kMeans(vectors: [[Double]], clusterCount: Int) -> [Int] {
        guard let first = vectors.first else { return [] }
        var centroids: [[Double]] = [first]
        while centroids.count < clusterCount {
            let next = vectors.max { left, right in
                minimumSquaredDistance(left, centroids) < minimumSquaredDistance(right, centroids)
            } ?? first
            centroids.append(next)
        }
        var labels = Array(repeating: 0, count: vectors.count)
        for _ in 0..<30 {
            let nextLabels = vectors.map { vector in
                centroids.indices.min {
                    squaredDistance(vector, centroids[$0]) < squaredDistance(vector, centroids[$1])
                } ?? 0
            }
            if nextLabels == labels, !Set(labels).isEmpty { break }
            labels = nextLabels
            for cluster in 0..<clusterCount {
                let members = vectors.enumerated().compactMap { index, vector in
                    labels[index] == cluster ? vector : nil
                }
                if !members.isEmpty {
                    centroids[cluster] = meanVector(members)
                }
            }
        }
        return labels
    }

    private static func silhouetteScore(vectors: [[Double]], labels: [Int]) -> Double {
        guard vectors.count == labels.count, vectors.count > 2 else { return 0 }
        let clusters = Dictionary(grouping: vectors.indices, by: { labels[$0] })
        guard clusters.count > 1 else { return 0 }
        let sampledIndices: [Int]
        if vectors.count <= 320 {
            sampledIndices = Array(vectors.indices)
        } else {
            let step = Double(vectors.count - 1) / 319.0
            sampledIndices = (0..<320).map { Int((Double($0) * step).rounded()) }
        }
        var total = 0.0
        for index in sampledIndices {
            let ownLabel = labels[index]
            let ownMembers = (clusters[ownLabel] ?? []).filter { $0 != index }
            let within = ownMembers.isEmpty
                ? 0
                : ownMembers.reduce(0) { $0 + sqrt(squaredDistance(vectors[index], vectors[$1])) }
                    / Double(ownMembers.count)
            var nearestOther = Double.infinity
            for (label, members) in clusters where label != ownLabel && !members.isEmpty {
                let distance = members.reduce(0) {
                    $0 + sqrt(squaredDistance(vectors[index], vectors[$1]))
                } / Double(members.count)
                nearestOther = min(nearestOther, distance)
            }
            let denominator = max(within, nearestOther)
            total += denominator > 0 && nearestOther.isFinite
                ? (nearestOther - within) / denominator
                : 0
        }
        return total / Double(max(1, sampledIndices.count))
    }

    private static func smooth(labels: [Int]) -> [Int] {
        guard labels.count >= 3 else { return labels }
        var smoothed = labels
        for index in 1..<(labels.count - 1) where labels[index - 1] == labels[index + 1] {
            smoothed[index] = labels[index - 1]
        }
        return smoothed
    }

    private static func stableFirstAppearanceLabels(_ labels: [Int]) -> [Int] {
        var mapping: [Int: Int] = [:]
        var next = 0
        return labels.map { label in
            if let mapped = mapping[label] { return mapped }
            defer { next += 1 }
            mapping[label] = next
            return next
        }
    }

    private static func singleSpeakerResult(
        for subtitles: [SubtitleSegment]
    ) -> SpeakerDiarizationAnalysisResult {
        SpeakerDiarizationAnalysisResult(
            assignments: subtitles.map {
                SpeakerDiarizationAssignment(segmentID: $0.id, speakerID: "00")
            },
            speakerCount: subtitles.isEmpty ? 0 : 1,
            clusterScore: 0,
            analyzedSegmentCount: subtitles.count
        )
    }

    private static func meanVector(_ vectors: [[Double]]) -> [Double] {
        guard let first = vectors.first else { return [] }
        var result = Array(repeating: 0.0, count: first.count)
        for vector in vectors where vector.count == result.count {
            for index in result.indices { result[index] += vector[index] }
        }
        for index in result.indices { result[index] /= Double(vectors.count) }
        return result
    }

    private static func minimumSquaredDistance(
        _ vector: [Double],
        _ centroids: [[Double]]
    ) -> Double {
        centroids.map { squaredDistance(vector, $0) }.min() ?? .infinity
    }

    private static func squaredDistance(_ left: [Double], _ right: [Double]) -> Double {
        guard left.count == right.count else { return .infinity }
        return zip(left, right).reduce(0) { partial, pair in
            let delta = pair.0 - pair.1
            return partial + delta * delta
        }
    }
}
