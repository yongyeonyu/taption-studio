import Foundation

extension ContentViewModel {

        func snapAndMergeSpeechRanges(from rawRanges: [WaveformSpeechRange], fps: Double) -> [WaveformSpeechRange] {
            let normalizedFPS = FrameClockSync.normalizeFPS(fps)
            let snapped = rawRanges.map { range -> WaveformSpeechRange in
                let startFrame = FrameClockSync.frame(for: range.start, fps: normalizedFPS, mode: .nearest)
                let endFrame = max(startFrame + 1, FrameClockSync.frame(for: range.end, fps: normalizedFPS, mode: .nearest))
                return WaveformSpeechRange(
                    start: FrameClockSync.time(for: startFrame, fps: normalizedFPS),
                    end: FrameClockSync.time(for: endFrame, fps: normalizedFPS)
                )
            }

            let sorted = snapped.sorted { $0.start < $1.start }
            guard var current = sorted.first else {
                return []
            }

            var merged: [WaveformSpeechRange] = []
            merged.reserveCapacity(sorted.count)

            for range in sorted.dropFirst() {
                if range.start <= current.end {
                    current = WaveformSpeechRange(start: current.start, end: max(current.end, range.end))
                } else {
                    merged.append(current)
                    current = range
                }
            }
            merged.append(current)
            return merged
        }

        func snapSpeechRangesToFPS(_ fps: Double) {
            waveformSpeechRanges = snapAndMergeSpeechRanges(from: waveformSpeechRanges, fps: fps)
        }
}
