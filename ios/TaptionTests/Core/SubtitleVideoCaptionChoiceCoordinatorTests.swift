import Foundation
import Testing
@testable import Taption

@MainActor
@Suite(.serialized)
struct SubtitleVideoCaptionChoiceCoordinatorTests {
    @Test func reuseAndCancelNeverInvokeRecognition() {
        let c = SubtitleVideoCaptionChoiceCoordinator()
        var recognition = 0, output = 0
        func request(_ exists: Bool = true) {
            c.request(hasSubtitles: exists, isCurrent: { true }, regenerate: { recognition += 1 },
                export: { output += 1 }, failure: { _ in Issue.record("Unexpected failure") })
        }
        request(); #expect(c.isPresented && output == 0)
        c.cancel(); c.choose(.regenerate)
        #expect(recognition == 0 && output == 0 && !c.isActive)
        request(); c.choose(.reuse)
        #expect(recognition == 0 && output == 1 && !c.isActive)
        request(false)
        #expect(output == 2 && !c.isPresented && recognition == 0)
    }

    @Test func regenerationWaitsForCompletionAndRejectsDuplicateClicks() async throws {
        let c = SubtitleVideoCaptionChoiceCoordinator()
        var gate: CheckedContinuation<Void, Never>?
        var recognition = 0, outputs = 0
        c.request(hasSubtitles: true, isCurrent: { true }, regenerate: {
            recognition += 1
            await withCheckedContinuation { gate = $0 }
        }, export: { outputs += 1 }, failure: { _ in Issue.record("Unexpected failure") })
        c.choose(.regenerate); c.choose(.regenerate)
        try await wait { gate != nil }
        #expect(recognition == 1 && outputs == 0 && c.isRegenerating)
        gate?.resume()
        try await wait { !c.isActive }
        #expect(outputs == 1 && recognition == 1)
    }

    @Test func failureCancellationAndChangedDocumentBlockVideoOutput() async throws {
        enum Failure: Error { case expected }
        let c = SubtitleVideoCaptionChoiceCoordinator()
        var outputs = 0, failures = 0, current = true
        c.request(hasSubtitles: true, isCurrent: { current }, regenerate: { throw Failure.expected },
            export: { outputs += 1 }, failure: { _ in failures += 1 })
        c.choose(.regenerate)
        try await wait { !c.isActive }
        #expect(outputs == 0 && failures == 1)
        var gate: CheckedContinuation<Void, Never>?
        func pending() {
            c.request(hasSubtitles: true, isCurrent: { current },
                regenerate: { await withCheckedContinuation { gate = $0 } },
                export: { outputs += 1 }, failure: { _ in failures += 1 })
            c.choose(.regenerate)
        }
        pending(); try await wait { gate != nil }
        c.cancel(); gate?.resume(); gate = nil
        await Task.yield()
        #expect(outputs == 0 && failures == 1 && !c.isActive)
        pending(); try await wait { gate != nil }
        current = false; gate?.resume()
        try await wait { !c.isActive }
        #expect(outputs == 0 && failures == 1)
    }

    private func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<200 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("Caption output intent did not settle")
        throw CancellationError()
    }
}
