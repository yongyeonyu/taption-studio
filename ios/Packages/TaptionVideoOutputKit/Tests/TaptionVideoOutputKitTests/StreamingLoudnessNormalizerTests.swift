import Foundation
import Testing
import TaptionVideoOutputKit

struct StreamingLoudnessNormalizerTests {
    // Direct convolution oracle, independent of the analyzer's ring indexing.
    private func referencePeak(_ channels: [[Int16]]) -> Double {
        let phases: [[Double]] = [
            [0.001708984375, 0.010986328125, -0.0196533203125, 0.033203125, -0.0594482421875, 0.1373291015625, 0.97216796875, -0.102294921875, 0.047607421875, -0.026611328125, 0.014892578125, -0.00830078125],
            [-0.0291748046875, 0.029296875, -0.0517578125, 0.089111328125, -0.16650390625, 0.465087890625, 0.77978515625, -0.2003173828125, 0.1015625, -0.0582275390625, 0.0330810546875, -0.0189208984375],
            [-0.0189208984375, 0.0330810546875, -0.0582275390625, 0.1015625, -0.2003173828125, 0.77978515625, 0.465087890625, -0.16650390625, 0.089111328125, -0.0517578125, 0.029296875, -0.0291748046875],
            [-0.00830078125, 0.014892578125, -0.026611328125, 0.047607421875, -0.102294921875, 0.97216796875, 0.1373291015625, -0.0594482421875, 0.033203125, -0.0196533203125, 0.010986328125, 0.001708984375]
        ]
        var peak = 0.0
        for channel in channels {
            let samples = channel.map { Double($0) / 32_768 }
            for sample in samples { peak = max(peak, abs(sample)) }
            for frame in 0..<(samples.count + 11) {
                for phase in phases {
                    var value = 0.0
                    for tap in 0..<12 where frame >= tap && frame - tap < samples.count {
                        value += samples[frame - tap] * phase[tap]
                    }
                    peak = max(peak, abs(value))
                }
            }
        }
        return 20 * log10(peak)
    }

    @Test func truePeakMatchesConvolutionAcrossRingWrapsAndChunks() throws {
        for count in [1, 7, 12, 13, 35, 129] {
            let channels: [[Int16]] = (0..<2).map { channel in
                (0..<count).map { frame in
                    Int16(((frame * 7_919 + channel * 10_127 + 16_001) % 40_001) - 20_000)
                }
            }
            var pcm = Data()
            for frame in 0..<count {
                for channel in channels {
                    var sample = channel[frame].littleEndian
                    withUnsafeBytes(of: &sample) { pcm.append(contentsOf: $0) }
                }
            }
            var analyzer = try #require(StreamingLoudnessAnalyzer(sampleRate: 48_000, channelCount: 2))
            for start in stride(from: 0, to: pcm.count, by: 20) {
                try analyzer.append(interleavedS16LE: pcm.subdata(in: start..<min(start + 20, pcm.count)))
            }
            let finished = analyzer.finish()
            let result = try #require(finished)
            #expect(abs(result.truePeakDBTP - referencePeak(channels)) < 1e-10)
            #expect(result.frameCount == Int64(count))
        }
    }
}
