import Testing
@testable import TaptionVADRuntime

@Test func versionAndContractRemainStable() {
    #expect(TaptionVADRuntimeVersion.current == "01.00.00")
    #expect(TaptionVADRuntimeContract.supportedSampleRates == [8_000, 16_000, 32_000, 48_000])
    #expect(TaptionVADRuntimeContract.supportedFrameDurationsMilliseconds == [10, 20, 30])
    #expect(TaptionVADRuntimeContract.supportedModes == 0...3)
}

@Test func createsEverySupportedRateAndMode() throws {
    for sampleRate in TaptionVADRuntimeContract.supportedSampleRates {
        for mode in TaptionVADRuntimeContract.supportedModes {
            _ = try TaptionVADDetector(sampleRate: sampleRate, mode: mode)
        }
    }
}

@Test func rejectsUnsupportedRateAndMode() {
    #expect(throws: TaptionVADRuntimeError.detectorCreateFailed) {
        _ = try TaptionVADDetector(sampleRate: 44_100, mode: 2)
    }
    #expect(throws: TaptionVADRuntimeError.detectorCreateFailed) {
        _ = try TaptionVADDetector(sampleRate: 48_000, mode: 4)
    }
}

@Test(arguments: TaptionVADRuntimeContract.supportedFrameDurationsMilliseconds)
func classifiesEachSupportedSilenceFrame(durationMilliseconds: Int) throws {
    let detector = try TaptionVADDetector(sampleRate: 16_000, mode: 2)
    let frame = [Int16](
        repeating: 0,
        count: 16_000 * durationMilliseconds / 1_000
    )
    #expect(try detector.process(frame) == false)
}

@Test func rejectsInvalidFrameLength() throws {
    let detector = try TaptionVADDetector(sampleRate: 16_000, mode: 2)
    #expect(throws: TaptionVADRuntimeError.invalidFrame) {
        _ = try detector.process([])
    }
    #expect(throws: TaptionVADRuntimeError.invalidFrame) {
        _ = try detector.process([0])
    }
}
