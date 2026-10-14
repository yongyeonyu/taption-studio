import Foundation
import Testing
@testable import Taption

@MainActor
struct ProjectOperationTraceTests {
    @Test func queueAndGroupCreationShareStageIDsAndKeepSteadySavesQuiet() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let c = fixture.coordinator
        await c.offerImportedItems([.init(source: .photos("trace-source"), displayName: "Trace.mov")], jobID: c.job.id)
        let persisted = try #require(try await fixture.store.restore())
        #expect(persisted.items == c.job.items)
        var registered: [RecentProjectEntry] = []
        c.onCollectionProjectsChanged = { registered = $0 }
        await c.setCollectionFolder(fixture.root.appendingPathComponent("output"))
        #expect(registered.contains { $0.isGroupProject })
        let reference = try #require(c.job.collectionFolder)
        let folder = try reference.resolve()
        #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("collection.json").path))
        let records = try fixture.records()
        let imported = records.filter { $0["operation"] as? String == "queue_import" }
        #expect(Set(imported.compactMap { $0["operation_id"] as? String }).count == 1)
        #expect(imported.contains { $0["stage"] as? String == "save_queue" && $0["status"] as? String == "ok" })
        let created = records.filter { $0["operation"] as? String == "group_create" }
        #expect(Set(created.compactMap { $0["operation_id"] as? String }).count == 1)
        #expect(created.allSatisfy { $0["job_id"] as? String == c.job.id.uuidString })
        #expect(created.contains { $0["stage"] as? String == "publish_group" && $0["status"] as? String == "ok" })
        #expect(created.contains { $0["stage"] as? String == "catalog_publish" && $0["status"] as? String == "ok" })
        // An explicit trace exercises the persisted path; ordinary progress
        // checkpoints must not emit the same successful creation steps again.
        let quiet = ProjectOperationTrace("quiet_save", logger: fixture.logger)
        try BatchCaptionCollectionStore.publish(c.job, queueRoot: fixture.root.appendingPathComponent("store"),
                                               trace: quiet, reportProgress: false)
        #expect(try fixture.records().count == records.count)
    }

    @Test func choiceWaitCancelAndStaleImportHaveDistinctOutcomes() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let c = fixture.coordinator
        let items: [BatchCaptionQueueItem] = [
            .init(source: .photos("trace-a"), displayName: "Clip.mov"),
            .init(source: .photos("trace-b"), displayName: "Clip.mp4")
        ]
        await c.offerImportedItems(items, jobID: c.job.id)
        let choice = try #require(c.pendingExtensionSelection)
        #expect(c.job.items.isEmpty)
        c.selectExtensions(choice.id, choices: [choice.conflicts[0].id: "mov"])
        await c.finishExtensionSelection(choice.id)
        #expect(c.job.items.map(\.displayName) == ["Clip.mov"])
        let beforeDuplicate = c.job
        await c.offerImportedItems(c.job.items, jobID: c.job.id)
        let duplicate = try #require(c.pendingDuplicateAddition)
        c.cancelDuplicateAddition()
        #expect(c.job == beforeDuplicate)
        await c.offerImportedItems(items, jobID: UUID())
        #expect(c.job == beforeDuplicate)
        let records = try fixture.records()
        let selected = records.filter { $0["operation_id"] as? String == choice.trace.id.uuidString }
        #expect(selected.contains { $0["stage"] as? String == "extension_selection" && $0["status"] as? String == "waiting" })
        #expect(selected.contains { $0["stage"] as? String == "completed" && $0["status"] as? String == "ok" })
        #expect(!selected.contains { $0["status"] as? String == "cancelled" })
        let cancelled = records.filter { $0["operation_id"] as? String == duplicate.trace.id.uuidString }
        #expect(cancelled.contains { $0["status"] as? String == "cancelled" })
        #expect(!cancelled.contains { $0["stage"] as? String == "save_queue" })
        #expect(records.contains { $0["status"] as? String == "discarded" })
    }

    @Test func creationFailureNamesTheFilesystemStageAndPreservesQueue() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let c = fixture.coordinator
        await c.offerImportedItems([.init(source: .photos("trace-source"), displayName: "Clip.mov")], jobID: c.job.id)
        let before = c.job
        let blocked = fixture.root.appendingPathComponent("file-instead-of-folder")
        let bytes = Data("preserved".utf8)
        try bytes.write(to: blocked)
        await c.setCollectionFolder(blocked)
        #expect(c.job == before)
        #expect(try Data(contentsOf: blocked) == bytes)
        let failure = try #require(try fixture.records().last { $0["status"] as? String == "failed" })
        #expect(failure["stage"] as? String == "create_group_folder")
        #expect(failure["error_domain"] as? String == NSCocoaErrorDomain)
        #expect(failure["error_code"] as? Int != nil)
        #expect(failure["job_id"] as? String == before.id.uuidString)
    }

    @Test func deletionTraceDistinguishesPreflightFailureFromCompletedRemoval() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        var job = BatchCaptionQueueJob()
        job.items = [.init(source: .photos("trace-source"), displayName: "Clip.mov")]
        let folder = fixture.root.appendingPathComponent("group")
        job.collectionFolder = .init(url: folder)
        try await fixture.store.save(job)
        let manifest = folder.appendingPathComponent("collection.json")
        let originalManifest = try Data(contentsOf: manifest)
        let output = folder.appendingPathComponent("retained.srt")
        let bytes = Data("retained output".utf8)
        try bytes.write(to: output)
        let failed = ProjectOperationTrace("project_delete", logger: fixture.logger)
        await #expect(throws: (any Error).self) {
            try await fixture.store.deleteCollectionProject(at: manifest, expectedID: UUID(), childID: nil, trace: failed)
        }
        #expect(try Data(contentsOf: manifest) == originalManifest)
        let failure = try #require(try fixture.records().last { $0["operation_id"] as? String == failed.id.uuidString })
        #expect(failure["stage"] as? String == "read_delete_manifest")
        #expect(failure["status"] as? String == "failed")
        let removed = ProjectOperationTrace("project_delete", logger: fixture.logger)
        let result = try await fixture.store.deleteCollectionProject(at: manifest, expectedID: job.id, childID: nil, trace: removed)
        #expect(result == nil)
        #expect(!FileManager.default.fileExists(atPath: manifest.path))
        #expect(try Data(contentsOf: output) == bytes)
        let events = try fixture.records().filter { $0["operation_id"] as? String == removed.id.uuidString }
        #expect(events.contains { $0["stage"] as? String == "record_delete_intent" })
        #expect(events.last?["status"] as? String == "ok")
        #expect(events.allSatisfy { $0["job_id"] as? String == job.id.uuidString })
    }

    @Test func traceRetainsCorrelationAndBoundedUnderlyingErrors() throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let trace = ProjectOperationTrace("failure", fields: ["job_id": .string("group")], logger: fixture.logger)
        let inner = NSError(domain: NSPOSIXErrorDomain, code: 13, userInfo: [NSFilePathErrorKey: "/private/fixture"])
        let outer = NSError(domain: NSCocoaErrorDomain, code: 513, userInfo: [NSUnderlyingErrorKey: inner])
        trace.adding(["child_id": .string("child")]).log("write", "failed", fields: ["operation_id": .string("wrong")], error: outer)
        let event = try #require(try fixture.records().first)
        #expect(event["operation_id"] as? String == trace.id.uuidString)
        #expect(event["job_id"] as? String == "group")
        #expect(event["child_id"] as? String == "child")
        #expect(event["error_code"] as? Int == 513)
        #expect(event["underlying_1_error_domain"] as? String == NSPOSIXErrorDomain)
        #expect(event["underlying_1_error_code"] as? Int == 13)
        #expect(event["underlying_2_error_domain"] == nil)
        #expect((event["elapsed_ms"] as? Double ?? -1) >= 0)
    }

    @MainActor
    private struct Fixture {
        let root: URL
        let logger: AutomationLogger
        let store: BatchCaptionQueueStore
        let coordinator: BatchCaptionQueueCoordinator

        init() throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("project-operation-" + UUID().uuidString)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            logger = AutomationLogger(outputURL: root.appendingPathComponent("trace.jsonl"))
            store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("store"))
            coordinator = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false,
                subtitleProjectDirectoryURL: root.appendingPathComponent("projects"), operationLogger: logger)
        }

        func records() throws -> [[String: Any]] {
            logger.flush()
            return try String(contentsOf: logger.logURL, encoding: .utf8).split(separator: "\n").map {
                try #require(JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any])
            }
        }

        func cleanup() {
            logger.flush()
            try? FileManager.default.removeItem(at: root)
        }
    }
}
