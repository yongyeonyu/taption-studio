import Foundation
import Testing
@testable import Taption

struct PlaybackSyncDiagnosticsTests {
    @Test func frameIntervalSamplesKeepTheNewestWindowAsARingBuffer() {
        var diagnostics = PlaybackSyncDiagnostics()
        let limit = PlaybackSyncDiagnostics.frameIntervalSampleLimit

        for index in 0..<limit {
            diagnostics.appendFrameIntervalSample(Double(index))
        }
        #expect(diagnostics.frameIntervalSamplesMS.count == limit)
        #expect(diagnostics.frameIntervalSampleWriteIndex == 0)

        diagnostics.appendFrameIntervalSample(1_000)
        diagnostics.appendFrameIntervalSample(2_000)

        #expect(diagnostics.frameIntervalSamplesMS.count == limit)
        #expect(diagnostics.frameIntervalSamplesMS[0] == 1_000)
        #expect(diagnostics.frameIntervalSamplesMS[1] == 2_000)
        #expect(diagnostics.frameIntervalSamplesMS[2] == 2)
        #expect(diagnostics.frameIntervalSampleWriteIndex == 2)
    }

    @Test func percentileAndMaximumRoundToTwoDecimalsAndSkipInvalidSamples() {
        var diagnostics = PlaybackSyncDiagnostics()
        #expect(diagnostics.frameIntervalP95Milliseconds() == 0)
        #expect(diagnostics.frameIntervalMaxMilliseconds() == 0)

        for value in 1...20 {
            diagnostics.appendFrameIntervalSample(Double(value) + 0.004)
        }
        diagnostics.frameIntervalSamplesMS.append(.nan)
        diagnostics.frameIntervalSamplesMS.append(-5)

        #expect(diagnostics.frameIntervalP95Milliseconds() == 19)
        #expect(diagnostics.frameIntervalMaxMilliseconds() == 20)
    }

    @Test func clearingTheSamplesStartsANewWindow() {
        var diagnostics = PlaybackSyncDiagnostics()
        diagnostics.appendFrameIntervalSample(16.7)
        diagnostics.lastFrameIntervalSampleUptime = 42
        diagnostics.frameIntervalSampleWriteIndex = 7
        diagnostics.positionPublishCount = 3

        diagnostics.clearFrameIntervalSamples()

        #expect(diagnostics.frameIntervalSamplesMS.isEmpty)
        #expect(diagnostics.frameIntervalSampleWriteIndex == 0)
        #expect(diagnostics.lastFrameIntervalSampleUptime == nil)
        #expect(diagnostics.positionPublishCount == 3)
    }
}
