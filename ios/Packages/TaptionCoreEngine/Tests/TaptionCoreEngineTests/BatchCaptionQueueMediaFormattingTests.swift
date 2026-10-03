import Foundation
import Testing
import TaptionCoreEngine

struct BatchCaptionQueueMediaFormattingTests {
    @Test func durationsPreserveRoundingAndHourLayout() {
        #expect(PackagedBatchCaptionQueueMediaFormatting.duration(0) == "0:00")
        #expect(PackagedBatchCaptionQueueMediaFormatting.duration(-1) == "0:00")
        #expect(PackagedBatchCaptionQueueMediaFormatting.duration(59.6) == "1:00")
        #expect(PackagedBatchCaptionQueueMediaFormatting.duration(3_661) == "1:01:01")
    }

    @Test func invalidDurationsCannotTrapIntegerConversion() {
        for value in [Double.nan, .infinity, -.infinity, Double(Int.max), .greatestFiniteMagnitude] {
            #expect(PackagedBatchCaptionQueueMediaFormatting.duration(value) == "–")
        }
    }

    @Test func fpsPreservesFractionalAndIntegerPresentation() {
        #expect(PackagedBatchCaptionQueueMediaFormatting.fps(30) == "30")
        #expect(PackagedBatchCaptionQueueMediaFormatting.fps(29.97) == "29.97")
        #expect(PackagedBatchCaptionQueueMediaFormatting.fps(59.94) == "59.94")
    }

    @Test func invalidFPSCannotTrapIntegerConversion() {
        for value in [Double.nan, .infinity, -.infinity, -30, 0, Double(Int.max), .greatestFiniteMagnitude] {
            #expect(PackagedBatchCaptionQueueMediaFormatting.fps(value) == "–")
        }
    }
}
