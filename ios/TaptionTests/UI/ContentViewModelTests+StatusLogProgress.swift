import Foundation
import Testing
@testable import Taption

/// Owner directive L-1/L-3: long operations that reported nothing (waveform
/// extraction) or only start/end (burn-in export, diarization) now report a
/// percentage into the bottom status log.
///
/// The bucketing here is what makes that safe: the waveform decode publishes a
/// fraction roughly four times a second, and a measured cold extraction runs
/// ~24.7s, so an unbucketed forward would be ~100 log posts for one operation.
@Suite(.serialized)
@MainActor
struct ContentViewModelStatusLogProgressTests {
    init() {
        if let bundleID = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundleID)
        }
    }

    @Test func progressIsForwardedOncePerWholeStepNotOncePerTick() {
        let model = ContentViewModel(previewMode: false)
        let requestID = UUID()
        var reported: [Int] = []

        // 100 ticks, the shape a ~25s decode actually produces.
        for tick in 0...100 {
            if let percent = model.statusLogProgressPercentToReport(
                operation: .waveformExtraction,
                fraction: Double(tick) / 100,
                requestID: requestID
            ) {
                reported.append(percent)
            }
        }

        #expect(reported == [0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100])
        #expect(reported.count == 11)
    }

    @Test func aNewRequestRestartsTheProgressBuckets() {
        let model = ContentViewModel(previewMode: false)
        let first = UUID()
        let second = UUID()

        #expect(model.statusLogProgressPercentToReport(
            operation: .waveformExtraction, fraction: 0.5, requestID: first
        ) == 50)
        #expect(model.statusLogProgressPercentToReport(
            operation: .waveformExtraction, fraction: 0.55, requestID: first
        ) == nil)
        // Reopening the media restarts the run, so 50% must report again.
        #expect(model.statusLogProgressPercentToReport(
            operation: .waveformExtraction, fraction: 0.5, requestID: second
        ) == 50)
    }

    @Test func operationsBucketIndependently() {
        let model = ContentViewModel(previewMode: false)

        #expect(model.statusLogProgressPercentToReport(
            operation: .waveformExtraction, fraction: 0.3, requestID: nil
        ) == 30)
        // An export at the same percentage is a different operation and must
        // not be swallowed by the waveform bucket.
        #expect(model.statusLogProgressPercentToReport(
            operation: .burnedVideoExport, fraction: 0.3, requestID: nil
        ) == 30)
        #expect(model.statusLogProgressPercentToReport(
            operation: .speakerDiarization, fraction: 0.3, requestID: nil
        ) == 30)
    }

    @Test func nonFiniteProgressIsIgnored() {
        let model = ContentViewModel(previewMode: false)
        #expect(model.statusLogProgressPercentToReport(
            operation: .burnedVideoExport, fraction: .nan, requestID: nil
        ) == nil)
        #expect(model.statusLogProgressPercentToReport(
            operation: .burnedVideoExport, fraction: .infinity, requestID: nil
        ) == nil)
    }

    /// Stale ticks from a cancelled decode must not resurrect the row.
    @Test func waveformProgressIsIgnoredWhenItIsNotTheLoadWeAreWaitingOn() {
        let model = ContentViewModel(previewMode: false)
        let liveRequestID = UUID()
        model.waveformLoadState = .loading(requestID: liveRequestID)

        var posted: [String] = []
        let token = NotificationCenter.default.addObserver(
            forName: .taptionEditorStatusEvent,
            object: nil,
            queue: .main
        ) { notification in
            if let message = notification.userInfo?[
                EditorStatusEventCenter.messageKey
            ] as? String {
                posted.append(message)
            }
        }
        defer { NotificationCenter.default.removeObserver(token) }

        model.reportWaveformExtractionProgress(requestID: UUID(), fraction: 0.5)
        #expect(posted.isEmpty)

        model.reportWaveformExtractionProgress(requestID: liveRequestID, fraction: 0.5)
        #expect(posted == [AppUIStrings.loadingWaveformProgressMessage])
    }

    @Test func cutAnalysisAutoCaptionVADAndCloudStagesPostLocalizedStatusEvents() {
        let model = ContentViewModel(previewMode: false)
        var events: [(String, [String: String])] = []
        let token = NotificationCenter.default.addObserver(
            forName: .taptionEditorStatusEvent,
            object: nil,
            queue: .main
        ) { notification in
            guard let message = notification.userInfo?[EditorStatusEventCenter.messageKey] as? String else {
                return
            }
            let replacements = notification.userInfo?[EditorStatusEventCenter.replacementsKey] as? [String: String] ?? [:]
            events.append((message, replacements))
        }
        defer { NotificationCenter.default.removeObserver(token) }

        let cutID = UUID()
        model.reportCutAnalysisStarted(requestID: cutID)
        model.reportCutAnalysisProgress(requestID: cutID, fraction: 0.12, detectedCutCount: 0, now: 100)
        // Same 5% bucket and <5s elapsed -> throttled.
        model.reportCutAnalysisProgress(requestID: cutID, fraction: 0.13, detectedCutCount: 0, now: 102)
        // Heartbeat at >=5s refreshes status log so the 8s dwell never blanks out.
        model.reportCutAnalysisProgress(requestID: cutID, fraction: 0.14, detectedCutCount: 3, now: 106)
        // Distinct stage change immediately posts.
        let sttID = UUID()
        model.reportAutoCaptionStarted(requestID: sttID)
        model.reportAutoCaptionModelLoading(requestID: sttID)
        model.reportAutoCaptionProgress(
            requestID: sttID,
            fraction: 0.25,
            stageTemplate: AppUIStrings.autoCaptionPreparingAudioProgressTemplate,
            now: 200
        )
        model.reportAutoCaptionProgress(
            requestID: sttID,
            fraction: 0.26,
            stageTemplate: AppUIStrings.autoCaptionUploadingProgressTemplate,
            now: 201
        )
        model.reportAutoCaptionProgress(
            requestID: sttID,
            fraction: 0.27,
            stageTemplate: AppUIStrings.autoCaptionWaitingServerProgressTemplate,
            now: 202
        )
        let vadID = UUID()
        model.reportVADStarted(requestID: vadID)
        model.reportVADProgress(requestID: vadID, fraction: 0.50, now: 300)
        model.reportVADCompleted(speechRangeCount: 7)
        model.reportVADCompleted(speechRangeCount: 0)
        model.reportVADFailed()

        #expect(events.map(\.0) == [
            AppUIStrings.cutAnalysisStartingStatusMessage,
            AppUIStrings.cutAnalysisProgressTemplate,
            AppUIStrings.cutAnalysisProgressWithCountTemplate,
            AppUIStrings.autoCaptionStartingStatusMessage,
            AppUIStrings.autoCaptionModelLoadingStatusMessage,
            AppUIStrings.autoCaptionPreparingAudioProgressTemplate,
            AppUIStrings.autoCaptionUploadingProgressTemplate,
            AppUIStrings.autoCaptionWaitingServerProgressTemplate,
            AppUIStrings.vadStartingStatusMessage,
            AppUIStrings.vadProgressTemplate,
            AppUIStrings.vadCompletedStatusTemplate,
            AppUIStrings.vadCompletedEmptyStatusMessage,
            AppUIStrings.vadFailedStatusMessage
        ])
        #expect(events[1].1["{percent}"] == "12")
        #expect(events[2].1["{percent}"] == "14")
        #expect(events[2].1["{count}"] == "3")
        #expect(events[10].1["{count}"] == "7")

        let korean = AppUILocalization(language: .korean)
        let templates = [
            AppUIStrings.cutAnalysisContinuingOnBatteryMessage,
            AppUIStrings.cutAnalysisStartingStatusMessage,
            AppUIStrings.cutAnalysisProgressTemplate,
            AppUIStrings.cutAnalysisProgressWithCountTemplate,
            AppUIStrings.vadStartingStatusMessage,
            AppUIStrings.vadProgressTemplate,
            AppUIStrings.vadCompletedStatusTemplate,
            AppUIStrings.vadCompletedEmptyStatusMessage,
            AppUIStrings.vadFailedStatusMessage,
            AppUIStrings.autoCaptionStatusProgressTemplate,
            AppUIStrings.autoCaptionPreparingAudioProgressTemplate,
            AppUIStrings.autoCaptionUploadingProgressTemplate,
            AppUIStrings.autoCaptionWaitingServerProgressTemplate,
            AppUIStrings.autoCaptionModelLoadingStatusMessage,
            AppUIStrings.translationStartingStatusMessage,
            AppUIStrings.translationProgressTemplate,
            AppUIStrings.translationCompletedStatusTemplate,
            AppUIStrings.translationFailedStatusMessage
        ]
        for template in templates {
            let localized = korean.text(template, replacements: ["{percent}": "40", "{count}": "5"])
            #expect(!localized.isEmpty)
            #expect(localized != "N/A")
            #expect(localized != template)
            #expect(!localized.contains("{percent}"))
            #expect(!localized.contains("{count}"))
        }
        #expect(BottomMenuStatusPresentation.severity(for: AppUIStrings.cutAnalysisProgressTemplate) == .progress)
        #expect(BottomMenuStatusPresentation.severity(for: AppUIStrings.vadFailedStatusMessage) == .failure)
        #expect(BottomMenuStatusPresentation.severity(for: AppUIStrings.translationFailedStatusMessage) == .failure)
    }

    @Test func batchCaptionQueueWorkerSuppressesForegroundEditorStatusLogEvents() {
        let worker = ContentViewModel(previewMode: false, batchCaptionQueueWorker: true)
        var events: [String] = []
        let token = NotificationCenter.default.addObserver(
            forName: .taptionEditorStatusEvent,
            object: nil,
            queue: .main
        ) { notification in
            if let message = notification.userInfo?[EditorStatusEventCenter.messageKey] as? String {
                events.append(message)
            }
        }
        defer { NotificationCenter.default.removeObserver(token) }

        let id = UUID()
        worker.reportCutAnalysisStarted(requestID: id)
        worker.reportCutAnalysisProgress(requestID: id, fraction: 0.2, detectedCutCount: 2, now: 10)
        worker.reportAutoCaptionModelLoading(requestID: id)
        worker.reportAutoCaptionProgress(requestID: id, fraction: 0.3, now: 10)
        worker.reportVADStarted(requestID: id)
        worker.reportVADProgress(requestID: id, fraction: 0.4, now: 10)
        worker.reportVADCompleted(speechRangeCount: 3)
        worker.reportVADFailed()
        #expect(events.isEmpty)
    }
}
