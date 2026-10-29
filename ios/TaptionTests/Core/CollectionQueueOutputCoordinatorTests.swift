import AVFoundation
import TaptionCoreEngine
import TaptionFileSupportKit
import Combine
import SwiftUI
import UIKit
import Foundation
import Photos
import Testing
@testable import Taption

@MainActor
struct CollectionQueueOutputCoordinatorTests {
    @Test(.tags(.timingSensitive)) func individualOutputDeliversFirstFileBeforePreparingSecond() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QueueStreaming-\(UUID())")
        let output = root.appendingPathComponent("output")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue"))
        var job = BatchCaptionQueueJob()
        job.items = ["1.mov", "2.mov"].map { name in
            var item = BatchCaptionQueueItem(source: .file(.init(url: root.appendingPathComponent(name))), displayName: name)
            item.phase = .completed; item.hasProjectSnapshot = true; return item
        }
        job.phase = .completed
        try await store.save(job)
        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false)
        await queue.restoreIfNeeded()
        let exporter = CollectionQueueOutputCoordinator()
        var prepared = 0
        var prefetched: UUID?
        var values: [Double] = []
        let observer = exporter.$progress.sink { values.append($0) }
        defer { observer.cancel() }
        exporter.pendingRequest = .init(scope: .individual, kind: .srt, destination: .files)
        let accepted = exporter.start(queue: queue, directory: output, prepare: { _, item in
            prepared += 1
            if prepared == 2 {
                let saved = try String(contentsOf: output.appendingPathComponent("1.srt"), encoding: .utf8)
                #expect(saved.contains("shared"))
                #expect(exporter.progress == 0.5)
                #expect(prefetched == item.id)
            }
            let child = Self.identityFixture(childID: item.id, cueID: UUID())
            return .init(id: child.id, name: item.displayName, clips: child.clips, assets: child.assets,
                cues: child.cues, subtitles: child.subtitles, fps: child.fps, outputFPS: child.outputFPS,
                sourceSize: child.sourceSize, accessURLs: [])
        }, prefetch: { _, item in
            #expect(prepared == 1)
            #expect(!FileManager.default.fileExists(atPath: output.appendingPathComponent("1.srt").path))
            prefetched = item.id
        }, protectEditor: {}, style: .init(), canvas: .default)
        #expect(accepted)
        // Two SRT deliveries finish in well under a second alone, but a full
        // parallel suite run can starve this lane; the deadline measures
        // completion, not speed, so give it the time and expose the stage on failure.
        let deadline = Date().addingTimeInterval(120)
        while exporter.isRunning, Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!exporter.isRunning && prepared == 2 && exporter.progress == 1,
                "running=\(exporter.isRunning) prepared=\(prepared) progress=\(exporter.progress) stage=\(String(describing: exporter.activity?.stage)) message=\(queue.message ?? "")")
        #expect(zip(values, values.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(try String(contentsOf: output.appendingPathComponent("2.srt"), encoding: .utf8).contains("shared"))
    }

    @Test(.tags(.timingSensitive)) func outputPreparationProgressAndCenteredLogStayLiveUntilDelivery() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QueueProgress-\(UUID())")
        let output = root.appendingPathComponent("output")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue"))
        var job = BatchCaptionQueueJob()
        job.items = (1...2).map { index in
            var item = BatchCaptionQueueItem(source: .file(.init(url: root.appendingPathComponent("\(index).mov"))),
                displayName: "\(index)-DJI_20260619150746_0075_D.MP4")
            item.phase = .completed
            item.hasProjectSnapshot = true
            return item
        }
        job.phase = .completed
        try await store.save(job)
        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false)
        await queue.restoreIfNeeded()
        let exporter = CollectionQueueOutputCoordinator()
        var progressValues = [Double]()
        var stages = [CollectionQueueOutputActivity.Stage]()
        let progressObserver = exporter.$progress.sink { progressValues.append($0) }
        let activityObserver = exporter.$activity.sink { if let stage = $0?.stage { stages.append(stage) } }
        defer { progressObserver.cancel(); activityObserver.cancel() }
        exporter.pendingRequest = .init(scope: .combined, kind: .srt, destination: .files)
        var prepared = 0
        exporter.start(queue: queue, directory: output, prepare: { _, item in
            prepared += 1
            #expect(exporter.activity?.stage == .preparing)
            #expect(exporter.activity?.filename == item.displayName)
            #expect(exporter.activity?.position == prepared)
            if prepared == 2 {
                #expect(abs(exporter.progress - 0.1) < 0.00001)
                for width in [320.0, 600.0] {
                    let view = CollectionQueueOutputStatusView(output: exporter)
                        .environment(\.appUILocalization, AppUILocalization(language: .korean))
                        .frame(width: width, height: 340)
                    let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
                    let previousKey = scene.windows.first(where: \.isKeyWindow)
                    let window = UIWindow(windowScene: scene)
                    let container = UIViewController()
                    let host = UIHostingController(rootView: view)
                    window.rootViewController = container
                    window.makeKeyAndVisible()
                    defer { window.isHidden = true; previousKey?.makeKey() }
                    container.addChild(host)
                    container.view.addSubview(host.view)
                    host.didMove(toParent: container)
                    host.view.frame = CGRect(x: 0, y: 0, width: width, height: 340)
                    host.view.setNeedsLayout()
                    host.view.layoutIfNeeded()
                    try await Task.sleep(for: .milliseconds(100))
                    let image = UIGraphicsImageRenderer(size: host.view.bounds.size).image { _ in
                        host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
                    }
                    let directory = ProcessInfo.processInfo.environment["QEP014R459_SNAPSHOT_ROOT"]
                        .map { URL(fileURLWithPath: $0) }
                        ?? FileManager.default.temporaryDirectory.appendingPathComponent("QEP014R459")
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    try image.pngData()?.write(to: directory.appendingPathComponent("center-\(Int(width)).png"))
                    #expect(abs(Double(image.size.width) - width) < 0.5)
                }
            }
            return Self.identityFixture(childID: item.id, cueID: UUID())
        }, protectEditor: {}, style: .init(), canvas: .default)
        let deadline = Date().addingTimeInterval(10)
        while exporter.isRunning, Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!exporter.isRunning && !queue.isForegroundDocumentLocked)
        #expect(prepared == 2)
        #expect(stages.contains(.preparing) && stages.contains(.verifying) && stages.contains(.delivering))
        #expect(progressValues.contains(0.1) && progressValues.contains(0.2))
        #expect(zip(progressValues, progressValues.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(exporter.progress == 1 && exporter.activity?.stage == .completed)
        #expect(try String(contentsOf: output.appendingPathComponent("TaptionCollection.srt"), encoding: .utf8)
            .components(separatedBy: "shared").count == 3)
    }

    @Test func combinedSubtitleVideoReachesEncoderAfterNoSpeechAndCaptionItems() async throws {
        let source = try #require(Bundle.main.url(forResource: "taption_test_sample", withExtension: "mp4"))
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QueueSubtitleVideo-\(UUID().uuidString)", isDirectory: true)
        let output = root.appendingPathComponent("output", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue"))
        func item(_ name: String, phase: BatchCaptionQueueItemPhase) -> BatchCaptionQueueItem {
            var value = BatchCaptionQueueItem(source: .file(.init(url: source)), displayName: name)
            value.hasProjectSnapshot = true
            value.phase = phase
            return value
        }
        var job = BatchCaptionQueueJob()
        job.items = [item("2-caption.mp4", phase: .completed), item("1-silent.mp4", phase: .noSpeech)]
        job.phase = .completed
        try await store.save(job)
        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false)
        await queue.restoreIfNeeded()
        let originalCards = queue.job.items
        var prepared: [String] = []
        let exporter = CollectionQueueOutputCoordinator()
        exporter.pendingRequest = .init(scope: .combined, kind: .subtitleVideo, destination: .files)
        exporter.start(queue: queue, directory: output, prepare: { _, item in
            prepared.append(item.displayName)
            let clip = makeNLESaveClip(id: item.displayName, order: 0, sourcePath: source.path,
                startFrame: 0, endFrame: 1, sourceStartFrame: 0, sourceEndFrame: 1,
                sourceMediaFrameCount: 236)
            let subtitles: [SubtitleSegment] = item.phase == .noSpeech ? []
                : [.init(index: 1, start: 0, end: 1.0 / 30, text: "통합 자막")]
            return .init(id: item.id, name: item.displayName, clips: [clip], assets: [AVURLAsset(url: source)],
                cues: SmartCutTimelineRequestBuilder.cues(subtitles: subtitles, fps: 30), subtitles: subtitles,
                fps: 30, outputFPS: 30, sourceSize: CGSize(width: 320, height: 180), accessURLs: [])
        }, protectEditor: {}, style: .init(), canvas: .default)
        let deadline = Date().addingTimeInterval(30)
        while exporter.isRunning, Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
        #expect(!exporter.isRunning && !queue.isForegroundDocumentLocked)
        #expect(prepared == ["1-silent.mp4", "2-caption.mp4"])
        #expect(queue.job.items == originalCards)
        let movies = try FileManager.default.contentsOfDirectory(at: output, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "mov" }
        #if targetEnvironment(simulator)
        // The simulator must reach the real encoder admission, whose hardware
        // prerequisite is unavailable. This is not physical MOV output proof.
        #expect(movies.isEmpty)
        #expect(queue.message == AppUIStrings.videoHardwareEncoderUnavailableMessage)
        #else
        let movie = try #require(movies.first)
        #expect(movies.count == 1)
        let asset = AVURLAsset(url: movie)
        let duration = CMTimeGetSeconds(try await asset.load(.duration))
        #expect(abs(duration - 2.0 / 30) < 0.001)
        #expect(queue.message == BatchCaptionQueueStrings.completed)
        #endif
    }

    @Test func failedItemPreparationUnlocksOutputAndReportsTheFilename() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QueueOutputFailure-\(UUID().uuidString)", isDirectory: true)
        let output = root.appendingPathComponent("output", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue"))
        var first = BatchCaptionQueueItem(source: .file(.init(url: root.appendingPathComponent("1.mov"))),
            displayName: "1.mov")
        first.phase = .completed
        first.hasProjectSnapshot = true
        var second = BatchCaptionQueueItem(source: .file(.init(url: root.appendingPathComponent("2.mov"))),
            displayName: "2.mov")
        second.phase = .completed
        second.hasProjectSnapshot = true
        var job = BatchCaptionQueueJob()
        job.items = [second, first]
        job.phase = .completed
        try await store.save(job)
        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false)
        await queue.restoreIfNeeded()
        let exporter = CollectionQueueOutputCoordinator()
        exporter.pendingRequest = .init(scope: .combined, kind: .subtitleVideo, destination: .files)
        var prepared: [UUID] = []
        let failure = CocoaError(.fileReadNoSuchFile)
        exporter.start(queue: queue, directory: output, prepare: { _, item in
            prepared.append(item.id)
            throw failure
        }, protectEditor: {}, style: .init(), canvas: .default)
        let deadline = Date().addingTimeInterval(3)
        while exporter.isRunning, Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!exporter.isRunning && !queue.isForegroundDocumentLocked)
        #expect(queue.canEditQueue)
        #expect(prepared == [first.id])
        #expect(queue.message == "1.mov\n\(failure.localizedDescription)")
        #expect(try FileManager.default.contentsOfDirectory(atPath: output.path).isEmpty)
        #expect(queue.job.items.map(\.phase) == [.completed, .completed])
    }

    @Test func clonedCueIdentitiesAreStableAndIndependentInCombinedOutput() throws {
        let sharedID = UUID()
        let first = Self.identityFixture(childID: UUID(), cueID: sharedID)
        let second = Self.identityFixture(childID: UUID(), cueID: sharedID)
        let plan = try CollectionQueueOutputCoordinator.plan(for: [first, second])
        #expect(plan.subtitles.map(\.text) == ["shared", "shared"])
        #expect(Set(plan.subtitles.map(\.id)).count == 2)
        #expect(plan.subtitles.map(\.start) == [0, 1])
        #expect(first.subtitles[0].id == sharedID && second.subtitles[0].id == sharedID)
        #expect(try CollectionQueueOutputCoordinator.plan(for: [first, second]).subtitles.map(\.id)
            == plan.subtitles.map(\.id))
    }

    @Test func duplicateChildIdentityFailsBeforeExportProjection() throws {
        let child = Self.identityFixture(childID: UUID(), cueID: UUID())
        #expect(throws: BatchCaptionQueueError.invalidSnapshot) {
            try CollectionQueueOutputCoordinator.plan(for: [child, child])
        }
    }

    private static func identityFixture(childID: UUID, cueID: UUID) -> CollectionCutExportCoordinator.PreparedChild {
        let source = URL(fileURLWithPath: "/tmp/shared.mov")
        let clip = makeNLESaveClip(id: "shared", order: 0, sourcePath: source.path,
            startFrame: 0, endFrame: 30, sourceStartFrame: 0, sourceEndFrame: 30, sourceMediaFrameCount: 30)
        return .init(id: childID, name: "shared.mov", clips: [clip], assets: [AVURLAsset(url: source)],
            cues: [.init(start: .zero, end: CMTime(value: 1, timescale: 1), text: "shared")],
            subtitles: [.init(id: cueID, index: 1, start: 0, end: 1, text: "shared")],
            fps: 30, outputFPS: 30, sourceSize: CGSize(width: 320, height: 180), accessURLs: [])
    }

    @Test func filenameOrderIsNaturalAndDoesNotDependOnQueuePosition() {
        func item(_ name: String) -> BatchCaptionQueueItem {
            .init(id: UUID(), source: .file(.init(url: URL(fileURLWithPath: "/tmp/\(name)"))),
                displayName: name)
        }
        let ordered = CollectionQueueOutputCoordinator.orderedItems([
            item("scene10.mp4"), item("scene2.mp4"), item("scene1.mp4")
        ])
        #expect(ordered.map(\.displayName) == ["scene1.mp4", "scene2.mp4", "scene10.mp4"])
    }

    @Test func photosOutputRequiresReadableAccessBeforeAnyAssetIsCreated() async throws {
        var requestCount = 0
        do {
            try await BatchCaptionQueuePhotosDelivery.ensureReadWriteAccess(
                authorizationStatus: { .denied },
                requestAuthorization: {
                    requestCount += 1
                    return .authorized
                }
            )
            Issue.record("Add-only export could save before its readback is authorized")
        } catch BatchCaptionQueueError.accessExpired {
            #expect(requestCount == 0)
        }

        try await BatchCaptionQueuePhotosDelivery.ensureReadWriteAccess(
            authorizationStatus: { .notDetermined },
            requestAuthorization: {
                requestCount += 1
                return .limited
            }
        )
        #expect(requestCount == 1)
    }

    @Test func combinedSRTUsesEditedChildCutsAndCumulativeTimelineOffsets() throws {
        func child(name: String, frames: Int, captionStart: Int, captionEnd: Int, text: String)
            -> CollectionCutExportCoordinator.PreparedChild {
            let id = UUID()
            let source = URL(fileURLWithPath: "/tmp/\(name).mp4")
            let clip = makeNLESaveClip(id: name, order: 0, sourcePath: source.path,
                startFrame: 0, endFrame: frames,
                sourceStartFrame: 10, sourceEndFrame: 10 + frames,
                sourceMediaFrameCount: 120)
            let cue = SmartCutSubtitleCue(
                start: CMTime(value: Int64(captionStart), timescale: 30),
                end: CMTime(value: Int64(captionEnd), timescale: 30), text: text)
            let subtitle = SubtitleSegment(index: 1, start: Double(captionStart) / 30,
                end: Double(captionEnd) / 30, text: text, speaker: "Speaker")
            return .init(id: id, name: name, clips: [clip], assets: [AVURLAsset(url: source)],
                cues: [cue], subtitles: [subtitle], fps: 30, outputFPS: 30,
                sourceSize: CGSize(width: 320, height: 180), accessURLs: [])
        }
        let first = child(name: "scene2", frames: 30, captionStart: 15, captionEnd: 30, text: "첫째")
        let second = child(name: "scene10", frames: 60, captionStart: 15, captionEnd: 45, text: "둘째")
        let planned = try CollectionQueueOutputCoordinator.plan(for: [first, second])
        #expect(CMTimeGetSeconds(planned.duration) == 3)
        #expect(planned.segments.count == 2)
        #expect(planned.segments[0].sourceStart == CMTime(value: 10, timescale: 30))
        #expect(planned.segments[1].outputStart == CMTime(value: 1, timescale: 1))
        #expect(planned.subtitles.map(\.text) == ["첫째", "둘째"])
        #expect(planned.subtitles[1].start == 1.5)
        #expect(CollectionCutExportCoordinator.srt(planned.cues) ==
            "1\n00:00:00,500 --> 00:00:01,000\n첫째\n\n2\n00:00:01,500 --> 00:00:02,500\n둘째\n")
    }

    @Test func noSpeechProducesEmptySRTWithoutAddingFalseCaptions() throws {
        let source = URL(fileURLWithPath: "/tmp/silent.mp4")
        let clip = makeNLESaveClip(id: "silent", order: 0, sourcePath: source.path,
            startFrame: 0, endFrame: 30, sourceStartFrame: 0, sourceEndFrame: 30,
            sourceMediaFrameCount: 30)
        let child = CollectionCutExportCoordinator.PreparedChild(id: UUID(), name: "silent.mp4",
            clips: [clip], assets: [AVURLAsset(url: source)], cues: [], subtitles: [],
            fps: 30, outputFPS: 30, sourceSize: CGSize(width: 320, height: 180), accessURLs: [])
        let planned = try CollectionQueueOutputCoordinator.plan(for: [child])
        #expect(planned.segments.count == 1)
        #expect(planned.subtitles.isEmpty)
        #expect(CollectionCutExportCoordinator.srt(planned.cues).isEmpty)
    }

    @Test func existingFileIsPreservedWhenNewExportNameIsReserved() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("QueueOutputNames-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let old = directory.appendingPathComponent("scene_자막.mov")
        try Data("old".utf8).write(to: old)
        let new = CollectionQueueOutputCoordinator.availableURL(for: old.lastPathComponent, in: directory)
        #expect(new.lastPathComponent == "scene_자막_2.mov")
        #expect(try Data(contentsOf: old) == Data("old".utf8))
    }

    // The staging-directory assertion reads the process-wide export workspace,
    // so the two argument cases must not run concurrently with each other.
    @Test(.serialized, .tags(.timingSensitive), arguments: [CollectionQueueOutputCoordinator.Kind.srt, .webVTT])
    func combinedSRTFilesExportUsesNameOrderAndLeavesQueueCardsUntouched(_ kind: CollectionQueueOutputCoordinator.Kind) async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QueueSRTDelivery-\(UUID().uuidString)", isDirectory: true)
        let output = root.appendingPathComponent("output", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue"))
        func item(_ name: String) -> BatchCaptionQueueItem {
            var value = BatchCaptionQueueItem(id: UUID(),
                source: .file(.init(url: root.appendingPathComponent(name))), displayName: name)
            value.hasProjectSnapshot = true
            value.phase = .completed
            return value
        }
        var job = BatchCaptionQueueJob()
        job.items = [item("scene10.mp4"), item("scene2.mp4")]
        job.phase = .completed
        try await store.save(job)
        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false)
        await queue.restoreIfNeeded()
        let originalCards = queue.job.items
        let exporter = CollectionQueueOutputCoordinator()
        let stagingRoot = TaptionTemporaryWorkspace.exportDirectory()
        let stagingBefore = (try? FileManager.default.contentsOfDirectory(at: stagingRoot,
            includingPropertiesForKeys: nil))?.filter { $0.lastPathComponent.hasPrefix("queue-srt-") } ?? []
        exporter.pendingRequest = .init(scope: .combined, kind: kind, destination: .files)
        exporter.start(queue: queue, directory: output, prepare: { _, item in
            let source = root.appendingPathComponent(item.displayName)
            let clip = makeNLESaveClip(id: item.displayName, order: 0, sourcePath: source.path,
                startFrame: 0, endFrame: 30, sourceStartFrame: 0, sourceEndFrame: 30,
                sourceMediaFrameCount: 30)
            let cue = SmartCutSubtitleCue(start: .zero,
                end: CMTime(value: 15, timescale: 30), text: item.displayName)
            return .init(id: item.id, name: item.displayName, clips: [clip],
                assets: [AVURLAsset(url: source)], cues: [cue],
                subtitles: [SubtitleSegment(index: 1, start: 0, end: 0.5, text: item.displayName, speaker: "")],
                fps: 30, outputFPS: 30, sourceSize: CGSize(width: 320, height: 180),
                accessURLs: [])
        }, protectEditor: {}, style: .init(), canvas: .default)
        for _ in 0..<300 where exporter.isRunning {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(!exporter.isRunning)
        #expect(queue.job.items == originalCards)
        #expect(!queue.isForegroundDocumentLocked)
        // A fresh container has no Exports/ root until the first export creates
        // it, and sibling tests in this suite stage their own `queue-srt-*`
        // directories concurrently. Only this export's staging may not leak:
        // the product removes its directory right after delivery.
        let stagingAfter = (try? FileManager.default.contentsOfDirectory(at: stagingRoot,
            includingPropertiesForKeys: nil))?.filter { $0.lastPathComponent.hasPrefix("queue-srt-") } ?? []
        let leaked = stagingAfter.filter { directory in
            !stagingBefore.contains(directory) && ((try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: nil)) ?? [])
                .contains { $0.lastPathComponent == "TaptionCollection.\(kind.subtitleExtension ?? "")" }
        }
        #expect(leaked.isEmpty, "staging left behind: \(leaked)")
        let files = try FileManager.default.contentsOfDirectory(at: output, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == kind.subtitleExtension }
        #expect(files.count == 1)
        let text = try String(contentsOf: #require(files.first), encoding: .utf8)
        let srt = "1\n00:00:00,000 --> 00:00:00,500\nscene2.mp4\n\n" +
            "2\n00:00:01,000 --> 00:00:01,500\nscene10.mp4\n"
        #expect(text == (kind == .srt ? srt : "WEBVTT\n\n" + srt.replacingOccurrences(of: ",", with: ".")))
    }

    @Test(.tags(.timingSensitive), arguments: [CollectionQueueOutputCoordinator.Kind.srt, .webVTT])
    func individualSRTFilesExportIncludesEmptyNoSpeechResult(_ kind: CollectionQueueOutputCoordinator.Kind) async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QueueIndividualSRT-\(UUID().uuidString)", isDirectory: true)
        let output = root.appendingPathComponent("output", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue"))
        func item(_ name: String, phase: BatchCaptionQueueItemPhase) -> BatchCaptionQueueItem {
            var value = BatchCaptionQueueItem(id: UUID(),
                source: .file(.init(url: root.appendingPathComponent(name))), displayName: name)
            value.hasProjectSnapshot = true
            value.phase = phase
            return value
        }
        var job = BatchCaptionQueueJob()
        job.items = [item("scene10.mp4", phase: .noSpeech), item("scene2.mp4", phase: .completed)]
        job.phase = .completed
        try await store.save(job)
        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false)
        await queue.restoreIfNeeded()
        let originalCards = queue.job.items
        let exporter = CollectionQueueOutputCoordinator()
        exporter.pendingRequest = .init(scope: .individual, kind: kind, destination: .files)
        exporter.start(queue: queue, directory: output, prepare: { _, item in
            let source = root.appendingPathComponent(item.displayName)
            let clip = makeNLESaveClip(id: item.displayName, order: 0, sourcePath: source.path,
                startFrame: 0, endFrame: 30, sourceStartFrame: 0, sourceEndFrame: 30,
                sourceMediaFrameCount: 30)
            let hasSpeech = item.phase == .completed
            let cues = hasSpeech
                ? [SmartCutSubtitleCue(start: .zero, end: CMTime(value: 1, timescale: 30), text: "자막")]
                : []
            return .init(id: item.id, name: item.displayName, clips: [clip],
                assets: [AVURLAsset(url: source)], cues: cues,
                subtitles: hasSpeech ? [SubtitleSegment(index: 1, start: 0, end: 1.0 / 30, text: "자막", speaker: "")] : [],
                fps: 30, outputFPS: 30, sourceSize: CGSize(width: 320, height: 180), accessURLs: [])
        }, protectEditor: {}, style: .init(), canvas: .default)
        for _ in 0..<300 where exporter.isRunning {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(!exporter.isRunning && !queue.isForegroundDocumentLocked)
        #expect(queue.job.items == originalCards)
        let files = try FileManager.default.contentsOfDirectory(at: output, includingPropertiesForKeys: nil)
        let ext = try #require(kind.subtitleExtension)
        #expect(Set(files.map(\.lastPathComponent)) == Set(["scene2.\(ext)", "scene10.\(ext)"]))
        let spoken = try String(contentsOf: output.appendingPathComponent("scene2.\(ext)"), encoding: .utf8)
        let silent = try String(contentsOf: output.appendingPathComponent("scene10.\(ext)"), encoding: .utf8)
        let srt = "1\n00:00:00,000 --> 00:00:00,033\n자막\n"
        #expect(spoken == (kind == .srt ? srt : "WEBVTT\n\n" + srt.replacingOccurrences(of: ",", with: ".")))
        #expect(silent == (kind == .srt ? "" : "WEBVTT\n\n"))
    }

    @Test func cancellationDuringPreparationLeavesQueueAndDestinationUntouched() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QueueOutputCancel-\(UUID().uuidString)", isDirectory: true)
        let output = root.appendingPathComponent("output", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue"))
        var item = BatchCaptionQueueItem(id: UUID(),
            source: .file(.init(url: root.appendingPathComponent("source.mp4"))),
            displayName: "source.mp4")
        item.phase = .completed
        item.hasProjectSnapshot = true
        var job = BatchCaptionQueueJob()
        job.items = [item]
        job.phase = .completed
        try await store.save(job)
        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false)
        await queue.restoreIfNeeded()
        let originalCards = queue.job.items
        let exporter = CollectionQueueOutputCoordinator()
        exporter.pendingRequest = .init(scope: .individual, kind: .srt, destination: .files)
        var preparing = false
        exporter.start(queue: queue, directory: output, prepare: { _, _ in
            preparing = true
            while true { try await Task.sleep(nanoseconds: 10_000_000) }
        }, protectEditor: {}, style: .init(), canvas: .default)
        for _ in 0..<200 where !preparing { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(preparing && exporter.isRunning && queue.isForegroundDocumentLocked)
        exporter.cancel()
        for _ in 0..<200 where exporter.isRunning { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(!exporter.isRunning && !queue.isForegroundDocumentLocked)
        #expect(queue.job.items == originalCards)
        #expect(try FileManager.default.contentsOfDirectory(at: output, includingPropertiesForKeys: nil).isEmpty)
    }

    @Test func cancellationWhileProofRunsRejectsItsResultBeforeDelivery() async throws {
        let proof = BatchCaptionQueueFileProof(byteCount: 3, sha256: "digest")
        let accepted = try await CollectionQueueOutputCoordinator.cancellableProof { proof }
        #expect(accepted == proof)

        let started = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        let verifying = Task {
            try await CollectionQueueOutputCoordinator.cancellableProof {
                started.signal()
                // Released only after cancel(); a timed wait could expire first
                // under load and let the digest return before cancellation.
                release.wait()
                return proof
            }
        }
        var didStart = false
        for _ in 0..<500 {
            if started.wait(timeout: .now()) == .success {
                didStart = true
                break
            }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        verifying.cancel()
        release.signal()
        #expect(didStart)
        do {
            _ = try await verifying.value
            Issue.record("A cancelled digest authorized delivery")
        } catch is CancellationError {
            // Expected even if a noncooperative digest returned valid bytes.
        } catch {
            Issue.record("Unexpected proof error: \(error)")
        }
    }

    @Test func cancellationDuringStagedCopyLeavesDestinationUntouched() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QueueCancelCopy-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("source.srt")
        let destination = root.appendingPathComponent("destination.srt")
        try Data("generated subtitle".utf8).write(to: source)
        let proof = try BatchCaptionQueueStore.proof(at: source)

        let delivery = Task.detached {
            try BatchCaptionQueueArtifactFiles.deliverFile(
                from: source, to: destination, proof: proof,
                fileManager: CancelAfterCopyFileManager()
            )
        }
        do {
            try await delivery.value
            Issue.record("Cancelled staged copy published a destination file")
        } catch is CancellationError {
            // The staged bytes must be removed without replacing user bytes.
        } catch {
            Issue.record("Unexpected delivery error: \(error)")
        }
        #expect(!FileManager.default.fileExists(atPath: destination.path))
        let remaining = try FileManager.default.contentsOfDirectory(atPath: root.path)
        #expect(remaining == ["source.srt"])
    }

    @Test func editedCutBurnedOutputPreservesDurationAndAudioOrReportsHardwareGate() async throws {
        let source = try #require(Bundle.main.url(forResource: "taption_test_sample", withExtension: "mp4"))
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QueueBurnedOutput-\(UUID().uuidString)", isDirectory: true)
        let output = root.appendingPathComponent("output", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue"))
        var item = BatchCaptionQueueItem(id: UUID(), source: .file(.init(url: source)),
            displayName: "edited-cut.mp4")
        item.phase = .completed
        item.hasProjectSnapshot = true
        var job = BatchCaptionQueueJob()
        job.items = [item]
        job.phase = .completed
        try await store.save(job)
        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false)
        await queue.restoreIfNeeded()
        let exporter = CollectionQueueOutputCoordinator()
        exporter.pendingRequest = .init(scope: .individual, kind: .burnedVideo, destination: .files)
        exporter.start(queue: queue, directory: output, prepare: { _, item in
            let first = makeNLESaveClip(id: "first", order: 0, sourcePath: source.path,
                startFrame: 0, endFrame: 30, sourceStartFrame: 0, sourceEndFrame: 30,
                sourceMediaFrameCount: 236)
            let second = makeNLESaveClip(id: "second", order: 1, sourcePath: source.path,
                startFrame: 30, endFrame: 60, sourceStartFrame: 90, sourceEndFrame: 120,
                sourceMediaFrameCount: 236)
            let subtitles = [SubtitleSegment(index: 1, start: 0.1, end: 0.8, text: "컷 자막")]
            let cues = SmartCutTimelineRequestBuilder.cues(subtitles: subtitles, fps: 30)
            let asset = AVURLAsset(url: source)
            return .init(id: item.id, name: item.displayName, clips: [first, second],
                assets: [asset, asset], cues: cues, subtitles: subtitles, fps: 30,
                outputFPS: 30, sourceSize: CGSize(width: 320, height: 180), accessURLs: [])
        }, protectEditor: {}, style: .init(), canvas: .default)
        for _ in 0..<1_200 where exporter.isRunning {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        #expect(!exporter.isRunning && !queue.isForegroundDocumentLocked)
        let movies = try FileManager.default.contentsOfDirectory(at: output, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "mov" }
        #if targetEnvironment(simulator)
        #expect(movies.isEmpty)
        #expect(queue.message == AppUIStrings.videoHardwareEncoderUnavailableMessage)
        #else
        let movie = try #require(movies.first)
        #expect(movies.count == 1)
        let asset = AVURLAsset(url: movie)
        let duration = CMTimeGetSeconds(try await asset.load(.duration))
        let tracks = try await asset.load(.tracks)
        #expect(abs(duration - 2) < 1.0 / 30.0)
        #expect(tracks.contains { $0.mediaType == .video })
        #expect(tracks.contains { $0.mediaType == .audio })
        #endif
    }
}

private final class CancelAfterCopyFileManager: FileManager {
    override func copyItem(at srcURL: URL, to dstURL: URL) throws {
        try super.copyItem(at: srcURL, to: dstURL)
        withUnsafeCurrentTask { $0?.cancel() }
    }
}
