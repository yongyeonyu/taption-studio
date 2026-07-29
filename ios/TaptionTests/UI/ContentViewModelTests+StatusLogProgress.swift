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
}
