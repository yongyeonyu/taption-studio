import Foundation
import Testing
@testable import Taption

struct AppStorageBreakdownTests {
    private nonisolated struct Container {
        let root: URL
        var bundle: URL { root.appendingPathComponent("Bundle/App.app", isDirectory: true) }
        var documents: URL { root.appendingPathComponent("Data/Documents", isDirectory: true) }
        var library: URL { root.appendingPathComponent("Data/Library", isDirectory: true) }
        var caches: URL { library.appendingPathComponent("Caches", isDirectory: true) }
        var temporary: URL { root.appendingPathComponent("Data/tmp", isDirectory: true) }
        var coreML: URL { caches.appendingPathComponent("app/e5rt", isDirectory: true) }
        var support: URL { library.appendingPathComponent("Application Support", isDirectory: true) }
        var whisperRoot: URL { support.appendingPathComponent("WhisperModels", isDirectory: true) }
        var llmRoot: URL { support.appendingPathComponent("AIModels", isDirectory: true) }

        func request(models: [AppStorageBreakdownRequest.ModelDirectory]) -> AppStorageBreakdownRequest {
            AppStorageBreakdownRequest(
                bundleURL: bundle,
                documentsURL: documents,
                libraryURL: library,
                cachesURL: caches,
                temporaryURL: temporary,
                coreMLCacheURL: coreML,
                modelDirectories: models,
                modelRootURLs: [whisperRoot, llmRoot]
            )
        }
    }

    private func makeContainer() throws -> Container {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("AppStorageBreakdownTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return Container(root: root)
    }

    @discardableResult
    private func write(_ byteCount: Int, to url: URL) throws -> Int64 {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(repeating: 0x5A, count: byteCount).write(to: url)
        let values = try url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey])
        return Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
    }

    private func bytes(_ id: String, in breakdown: AppStorageBreakdown) -> Int64? {
        breakdown.entries.first { $0.id == id }?.byteCount
    }

    @Test func everyFileIsCountedOnceUnderItsMostSpecificLine() throws {
        let container = try makeContainer()
        defer { try? FileManager.default.removeItem(at: container.root) }

        let whisperCurrent = container.whisperRoot.appendingPathComponent("Menu/models/large", isDirectory: true)
        let whisperLegacy = container.documents.appendingPathComponent("WhisperModels/Menu/models/large", isDirectory: true)
        let llm = container.llmRoot.appendingPathComponent("qwen", isDirectory: true)
        let notInstalled = container.llmRoot.appendingPathComponent("qwen-big", isDirectory: true)

        let app = try write(9_000, to: container.bundle.appendingPathComponent("App"))
        let whisperA = try write(50_000, to: whisperCurrent.appendingPathComponent("weights/weight.bin"))
        let whisperB = try write(7_000, to: whisperLegacy.appendingPathComponent("config.json"))
        let llmBytes = try write(80_000, to: llm.appendingPathComponent("model.safetensors"))
        let staging = try write(6_000, to: container.whisperRoot.appendingPathComponent("Menu/.cache/part"))
        let coreML = try write(40_000, to: container.coreML.appendingPathComponent("bundle/model.bin"))
        let cache = try write(11_000, to: container.caches.appendingPathComponent("Waveform/peaks"))
        let temporary = try write(12_000, to: container.temporary.appendingPathComponent("export/out.mov"))
        let project = try write(30_000, to: container.documents.appendingPathComponent("project/a.finalier/index"))
        let other = try write(5_000, to: container.support.appendingPathComponent("Avatars/sheet.png"))
            + (try write(3_000, to: container.library.appendingPathComponent("Preferences/app.plist")))

        let breakdown = AppStorageBreakdownScanner.scan(
            container.request(models: [
                .init(id: "whisper.large", name: "Large", url: whisperCurrent),
                .init(id: "whisper.large", name: "Large", url: whisperLegacy),
                .init(id: "llm.qwen", name: "Qwen", url: llm),
                .init(id: "llm.qwen-big", name: "Qwen Big", url: notInstalled)
            ]),
            isCancelled: { false }
        )

        #expect(breakdown.entries.map(\.id) == [
            "appBundle", "model.whisper.large", "model.llm.qwen", "modelSupport",
            "coreMLCache", "caches", "temporaryFiles", "documents", "otherData"
        ])
        #expect(bytes("appBundle", in: breakdown) == app)
        // The legacy copy in Documents belongs to the model, not to projects.
        #expect(bytes("model.whisper.large", in: breakdown) == whisperA + whisperB)
        #expect(bytes("model.llm.qwen", in: breakdown) == llmBytes)
        #expect(bytes("modelSupport", in: breakdown) == staging)
        // The compile cache is inside Caches and must not be counted twice.
        #expect(bytes("coreMLCache", in: breakdown) == coreML)
        #expect(bytes("caches", in: breakdown) == cache)
        #expect(bytes("temporaryFiles", in: breakdown) == temporary)
        #expect(bytes("documents", in: breakdown) == project)
        #expect(bytes("otherData", in: breakdown) == other)
        #expect(breakdown.entries.first { $0.id == "model.llm.qwen" }?.modelName == "Qwen")
        #expect(breakdown.totalByteCount
            == app + whisperA + whisperB + llmBytes + staging + coreML + cache
                + temporary + project + other)
    }

    @Test func emptyContainerKeepsFixedLinesAndOmitsModels() throws {
        let container = try makeContainer()
        defer { try? FileManager.default.removeItem(at: container.root) }
        try FileManager.default.createDirectory(at: container.library, withIntermediateDirectories: true)

        let breakdown = AppStorageBreakdownScanner.scan(
            container.request(models: [
                .init(id: "llm.qwen", name: "Qwen", url: container.llmRoot.appendingPathComponent("qwen"))
            ]),
            isCancelled: { false }
        )

        #expect(breakdown.entries.map(\.kind) == [
            .appBundle, .coreMLCache, .caches, .temporaryFiles, .documents, .otherData
        ])
        #expect(breakdown.totalByteCount == 0)
    }

    @Test func cancelledScanReportsNothing() throws {
        let container = try makeContainer()
        defer { try? FileManager.default.removeItem(at: container.root) }
        try write(1_000, to: container.documents.appendingPathComponent("a"))

        let breakdown = AppStorageBreakdownScanner.scan(
            container.request(models: []),
            isCancelled: { true }
        )

        #expect(breakdown == .empty)
    }

    @Test func modelLinesUseTheCatalogNameAndFixedLinesUseLocalizableTitles() {
        let model = AppStorageBreakdownEntry(id: "model.x", kind: .model, modelName: "Large V3 Turbo", byteCount: 1)
        #expect(StorageBreakdownPresentation.titleSource(for: model) == "Large V3 Turbo")
        let fixedKinds = AppStorageBreakdownEntry.Kind.allCases.filter { $0 != .model }
        let titles = fixedKinds.map {
            StorageBreakdownPresentation.titleSource(
                for: AppStorageBreakdownEntry(id: $0.rawValue, kind: $0, modelName: nil, byteCount: 0)
            )
        }
        #expect(Set(titles).count == fixedKinds.count)
    }

    @MainActor
    @Test func coordinatorPublishesTheMeasuredBreakdown() async throws {
        let container = try makeContainer()
        defer { try? FileManager.default.removeItem(at: container.root) }
        let project = try write(20_000, to: container.documents.appendingPathComponent("p/index"))
        let request = container.request(models: [])
        let coordinator = StorageBreakdownCoordinator(makeRequest: { request })

        coordinator.refresh()
        #expect(coordinator.isMeasuring)
        await coordinator.waitUntilMeasured()

        #expect(!coordinator.isMeasuring)
        #expect(coordinator.breakdown.entries.first { $0.kind == .documents }?.byteCount == project)
    }

    @Test func appRequestListsEveryDownloadableModelUnderAModelRoot() {
        let request = StorageBreakdownCoordinator.appRequest()
        let ids = Set(request.modelDirectories.map(\.id))
        for descriptor in WhisperRecognitionModelCatalog.descriptors {
            #expect(ids.contains("whisper.\(descriptor.id.rawValue)"))
        }
        #expect(ids.contains { $0.hasPrefix("llm.") })
        #expect(ids.contains { $0.hasPrefix("speaker.") })
        let roots = request.modelRootURLs.map { $0.standardizedFileURL.path }
        for model in request.modelDirectories {
            let path = model.url.standardizedFileURL.path
            #expect(roots.contains { path.hasPrefix($0 + "/") }, "\(model.id) is outside every model root")
        }
    }
}
