import Foundation
import SwiftUI
import Testing
@testable import Taption

@MainActor
struct BatchCaptionQueueActivityTests {
    @Test func localizedFooterNamesFileOperationAndRangeWithoutTemplateTokens() {
        let context = BatchCaptionQueueActivity.Context(jobID: UUID(), itemID: UUID(), executionID: UUID(), attemptID: UUID())
        let activity = BatchCaptionQueueActivity(context: context, filename: "DJI_0075.MP4", position: 2,
            total: 20, operation: .recognizing, range: .init(start: 30, end: 60), percent: nil)
        let source = BatchCaptionQueueStrings.activityCompact
        let korean = BatchCaptionQueueStatusLogView<EmptyView>.text(source, activity: activity,
            localization: .init(language: .korean))
        let english = BatchCaptionQueueStatusLogView<EmptyView>.text(source, activity: activity,
            localization: .english)
        #expect(korean == "2/20 · DJI_0075.MP4 · 음성 인식 · 00:30–01:00")
        #expect(english == "2/20 · DJI_0075.MP4 · Recognizing speech · 00:30–01:00")
        #expect(!korean.contains("{") && !english.contains("{"))
    }
    @Test func measuredProgressBucketsAndInvalidMeasurements() {
        #expect(BatchCaptionQueueActivity.progressPercent(0.419) == 40)
        #expect(BatchCaptionQueueActivity.progressPercent(0.45) == 45)
        #expect(BatchCaptionQueueActivity.progressPercent(-0.2) == 0)
        #expect(BatchCaptionQueueActivity.progressPercent(2) == 100)
        #expect(BatchCaptionQueueActivity.progressPercent(.nan) == nil)
        #expect(BatchCaptionQueueActivity.progressPercent(.infinity) == nil)
    }

    @Test func enteredRangeKeepsItsActualOffsetsAndClearsForPreparation() {
        let context = BatchCaptionQueueActivity.Context(jobID: UUID(), itemID: UUID(), executionID: UUID(), attemptID: UUID())
        var activity = BatchCaptionQueueActivity(context: context, filename: "DJI_0075.MP4", position: 2,
            total: 20, operation: .recognizing, range: .init(start: 3661.25, end: 3689.75), percent: nil)
        #expect(activity.rangeLabel == " · 01:01:01–01:01:29")
        #expect(activity.range?.start == 3661.25 && activity.range?.end == 3689.75)
        #expect(activity.percentLabel.isEmpty)
        activity.range = nil
        #expect(activity.rangeLabel.isEmpty)
        #expect(BatchCaptionQueueActivity.validRange(.init(start: 4, end: 4)) == nil)
    }
}
