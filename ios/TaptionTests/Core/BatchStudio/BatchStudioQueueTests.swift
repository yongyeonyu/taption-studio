import Foundation
import Testing
@testable import Taption

// MARK: - Fakes

/// Deterministic power source. `powerSnapshot()` is called once at start then
/// once per item boundary; supplying a sequence lets a test simulate the
/// charger being pulled mid-run. The last element repeats if the run asks for
/// more readings than were provided.
private actor FakeBatchEnvironment: BatchStudioSystemEnvironment {
    private let snapshots: [BatchStudioPowerSnapshot]
    private var index = 0
    private(set) var keepAwakeHistory: [Bool] = []

    init(_ snapshots: [BatchStudioPowerSnapshot]) {
        self.snapshots = snapshots.isEmpty ? [.unknown] : snapshots
    }

    func powerSnapshot() -> BatchStudioPowerSnapshot {
        let snapshot = snapshots[min(index, snapshots.count - 1)]
        index += 1
        return snapshot
    }

    func setKeepAwake(_ enabled: Bool) {
        keepAwakeHistory.append(enabled)
    }
}

private struct FakePipelineError: LocalizedError {
    let errorDescription: String?
}

/// Late-binding holder so a pipeline hook can reference the queue it drives,
/// even though the pipeline is constructed before the queue.
private final class QueueBox: @unchecked Sendable {
    var queue: BatchStudioQueue?
}

/// Records processed URLs and can be told to fail specific filenames. `onProcess`
/// is an async hook run inside `process` (before it returns) so a test can drive
/// the queue reentrantly — e.g. request a background pause exactly while item A
/// is in flight, making the pause boundary deterministic instead of racy.
private final class FakeBatchPipeline: BatchStudioPipeline, @unchecked Sendable {
    private let failFilenames: Set<String>
    private let onProcess: (@Sendable (String) async -> Void)?
    private let lock = NSLock()
    private var _processed: [String] = []

    init(
        failFilenames: Set<String> = [],
        onProcess: (@Sendable (String) async -> Void)? = nil
    ) {
        self.failFilenames = failFilenames
        self.onProcess = onProcess
    }

    var processed: [String] {
        lock.lock(); defer { lock.unlock() }
        return _processed
    }

    func process(
        _ sourceURL: URL,
        options: BatchStudioProcessingOptions,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> BatchStudioItemOutcome {
        lock.lock(); _processed.append(sourceURL.lastPathComponent); lock.unlock()
        onProgress(0.5)
        await onProcess?(sourceURL.lastPathComponent)
        if failFilenames.contains(sourceURL.lastPathComponent) {
            throw FakePipelineError(errorDescription: "boom \(sourceURL.lastPathComponent)")
        }
        onProgress(1.0)
        return BatchStudioItemOutcome(
            srtURL: BatchStudioMediaScanner.siblingSRTURL(for: sourceURL)
        )
    }
}

private let charging = BatchStudioPowerSnapshot(isPowerConnected: true, batteryLevel: 0.8)
private let lowOnBattery = BatchStudioPowerSnapshot(isPowerConnected: false, batteryLevel: 0.2)

private func pendingItem(_ name: String) -> BatchStudioItem {
    BatchStudioItem(
        sourceURL: URL(fileURLWithPath: "/tmp/batch/\(name)"),
        isSelected: true,
        state: .pending
    )
}

private let defaultOptions = BatchStudioProcessingOptions(exportsSubtitleVideo: false)

// MARK: - Tests

struct BatchStudioQueueTests {
    @Test func startRefusedWhenNotCharging() async {
        let queue = BatchStudioQueue(
            pipeline: FakeBatchPipeline(),
            environment: FakeBatchEnvironment([lowOnBattery])
        )
        await queue.setItems([pendingItem("a.mp4")], folderName: "batch")
        let block = await queue.startAll(options: defaultOptions)
        #expect(block == .powerNotConnected)
        let snapshot = await queue.snapshot()
        #expect(!snapshot.isRunning)
        #expect(snapshot.items[0].state == .pending)
    }

    @Test func startRefusedWhenNothingRunnable() async {
        let queue = BatchStudioQueue(
            pipeline: FakeBatchPipeline(),
            environment: FakeBatchEnvironment([charging])
        )
        // Only a skipped-SRT (unchecked) item present.
        await queue.setItems(
            [BatchStudioItem(
                sourceURL: URL(fileURLWithPath: "/tmp/batch/done.mp4"),
                isSelected: false,
                state: .skippedExistingSRT
            )],
            folderName: "batch"
        )
        let block = await queue.startAll(options: defaultOptions)
        #expect(block == .noRunnableItems)
    }

    @Test func runsAllRunnableItemsToCompletion() async {
        let pipeline = FakeBatchPipeline()
        let environment = FakeBatchEnvironment([charging])
        let queue = BatchStudioQueue(pipeline: pipeline, environment: environment)
        await queue.setItems(
            [pendingItem("a.mp4"), pendingItem("b.mp4"), pendingItem("c.mp4")],
            folderName: "batch"
        )
        let block = await queue.startAll(options: defaultOptions)
        #expect(block == nil)
        let snapshot = await queue.snapshot()
        #expect(!snapshot.isRunning)
        #expect(snapshot.lastStopReason == .completedAll)
        #expect(snapshot.items.allSatisfy { $0.state == .completed })
        #expect(pipeline.processed == ["a.mp4", "b.mp4", "c.mp4"])
        // keep-awake acquired then released around the run.
        let keepAwake = await environment.keepAwakeHistory
        #expect(keepAwake == [true, false])
    }

    @Test func skippedExistingSRTItemsAreNotProcessed() async {
        let pipeline = FakeBatchPipeline()
        let queue = BatchStudioQueue(
            pipeline: pipeline,
            environment: FakeBatchEnvironment([charging])
        )
        await queue.setItems(
            [
                pendingItem("todo.mp4"),
                BatchStudioItem(
                    sourceURL: URL(fileURLWithPath: "/tmp/batch/done.mp4"),
                    isSelected: false,
                    state: .skippedExistingSRT
                )
            ],
            folderName: "batch"
        )
        _ = await queue.startAll(options: defaultOptions)
        #expect(pipeline.processed == ["todo.mp4"])
        let snapshot = await queue.snapshot()
        #expect(snapshot.items.first { $0.displayName == "done.mp4" }?.state == .skippedExistingSRT)
    }

    @Test func failedItemIsMarkedFailedAndRunContinues() async {
        let pipeline = FakeBatchPipeline(failFilenames: ["b.mp4"])
        let queue = BatchStudioQueue(
            pipeline: pipeline,
            environment: FakeBatchEnvironment([charging])
        )
        await queue.setItems(
            [pendingItem("a.mp4"), pendingItem("b.mp4"), pendingItem("c.mp4")],
            folderName: "batch"
        )
        _ = await queue.startAll(options: defaultOptions)
        let snapshot = await queue.snapshot()
        #expect(snapshot.items[0].state == .completed)
        if case .failed = snapshot.items[1].state {} else {
            Issue.record("expected b.mp4 to be failed, got \(snapshot.items[1].state)")
        }
        #expect(snapshot.items[2].state == .completed)
        #expect(pipeline.processed == ["a.mp4", "b.mp4", "c.mp4"])
    }

    @Test func lowBatteryStopsAfterCurrentItem() async {
        let pipeline = FakeBatchPipeline()
        // start=charging, boundary1=charging (item a runs), boundary2=low/off
        // (stop before item b).
        let environment = FakeBatchEnvironment([charging, charging, lowOnBattery])
        let queue = BatchStudioQueue(pipeline: pipeline, environment: environment)
        await queue.setItems(
            [pendingItem("a.mp4"), pendingItem("b.mp4")],
            folderName: "batch"
        )
        _ = await queue.startAll(options: defaultOptions)
        let snapshot = await queue.snapshot()
        #expect(pipeline.processed == ["a.mp4"])
        #expect(snapshot.items[0].state == .completed)
        #expect(snapshot.items[1].state == .pending)
        #expect(snapshot.lastStopReason == .lowBattery)
        #expect(!snapshot.isRunning)
    }

    @Test func backgroundPauseIsResumableAndContinuesWhereItLeftOff() async {
        // Deterministic pause: while item a is in flight the pipeline hook
        // reentrantly requests a background pause, so the boundary before item b
        // observes the flag and pauses. Actor reentrancy lets the request run
        // while `startAll` is suspended at `await pipeline.process`.
        let box = QueueBox()
        let pipeline = FakeBatchPipeline(onProcess: { name in
            if name == "a.mp4" {
                await box.queue?.requestBackgroundPauseAfterCurrentItem()
            }
        })
        let queue = BatchStudioQueue(
            pipeline: pipeline,
            environment: FakeBatchEnvironment([charging])
        )
        box.queue = queue
        await queue.setItems(
            [pendingItem("a.mp4"), pendingItem("b.mp4")],
            folderName: "batch"
        )

        _ = await queue.startAll(options: defaultOptions)
        let paused = await queue.snapshot()
        #expect(paused.lastStopReason == .enteredBackground)
        #expect(paused.lastStopReason?.isResumablePause == true)
        #expect(paused.items[0].state == .completed)
        #expect(paused.items[1].state == .pending)
        #expect(pipeline.processed == ["a.mp4"])
        #expect(!paused.isRunning)

        // Resume: only the not-yet-done item runs; nothing is processed twice.
        _ = await queue.startAll(options: defaultOptions)
        let resumed = await queue.snapshot()
        #expect(resumed.items.allSatisfy { $0.state == .completed })
        #expect(resumed.lastStopReason == .completedAll)
        #expect(pipeline.processed == ["a.mp4", "b.mp4"])
    }

    @Test func selectionCanBeToggledWhileIdle() async {
        let queue = BatchStudioQueue(
            pipeline: FakeBatchPipeline(),
            environment: FakeBatchEnvironment([charging])
        )
        let item = pendingItem("a.mp4")
        await queue.setItems([item], folderName: "batch")
        var snapshot = await queue.setSelection(id: item.id, isSelected: false)
        #expect(snapshot.items[0].isSelected == false)
        #expect(snapshot.runnableCount == 0)
        snapshot = await queue.setAllSelected(true)
        #expect(snapshot.items[0].isSelected == true)
        #expect(snapshot.runnableCount == 1)
    }

    @Test func snapshotOverallProgressReflectsCompletion() async {
        let pipeline = FakeBatchPipeline()
        let queue = BatchStudioQueue(
            pipeline: pipeline,
            environment: FakeBatchEnvironment([charging])
        )
        await queue.setItems(
            [pendingItem("a.mp4"), pendingItem("b.mp4")],
            folderName: "batch"
        )
        _ = await queue.startAll(options: defaultOptions)
        let snapshot = await queue.snapshot()
        #expect(snapshot.completedCount == 2)
        #expect(snapshot.overallProgress == 1.0)
    }
}
