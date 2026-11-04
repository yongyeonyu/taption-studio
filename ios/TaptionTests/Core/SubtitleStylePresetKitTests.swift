import Foundation
import Testing
@testable import Taption

/// `STYPRS1104`: versioned preset library document, bounded strict import and
/// the on-disk protection for files this build cannot read.
struct SubtitleStylePresetKitTests {
    private func makeDirectory(_ label: String) -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("SubtitleStylePresetKitTests.\(label).\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private var sampleLibrary: SubtitleStylePresetLibrary {
        SubtitleStylePresetLibrary.empty
            .adding(id: "neon", name: "Neon", settings: SubtitleStyleSettings(textColorHex: "#39FF14"))
            .adding(id: "classic", name: "Classic", settings: SubtitleStyleSettings(fontSize: 64))
    }

    // MARK: Store

    @Test func saveWritesVersionedDocumentAndBumpsGenerationPerSave() throws {
        let directory = makeDirectory("versioned")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SubtitleStylePresetStore(baseDirectoryURL: directory)

        let first = try store.save(sampleLibrary)
        #expect(first.generation == 1)
        #expect(first.schemaVersion == SubtitleStylePresetKit.currentSchemaVersion)
        let second = try store.save(sampleLibrary.removing(id: "classic"))
        #expect(second.generation == 2)

        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: store.presetsURL)) as? [String: Any]
        #expect(object?["format"] as? String == SubtitleStylePresetKit.format)
        #expect(object?["schemaVersion"] as? Int == SubtitleStylePresetKit.currentSchemaVersion)
        #expect(object?["generation"] as? Int == 2)

        guard case .readable(let kit) = store.loadState() else {
            Issue.record("Saved kit must load back as readable")
            return
        }
        #expect(kit.library.presets.map(\.id) == ["neon"])
        #expect(kit.library.preset(withID: "neon")?.settings.textColorHex == "#39FF14")
        #expect(store.load() == kit.library)
    }

    @Test func legacyBareArrayFileLoadsAsGenerationZero() throws {
        let directory = makeDirectory("legacy")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SubtitleStylePresetStore(baseDirectoryURL: directory)
        let legacy = try JSONEncoder().encode(sampleLibrary.presets)
        try legacy.write(to: store.presetsURL)

        guard case .readable(let kit) = store.loadState() else {
            Issue.record("Legacy array must still be readable")
            return
        }
        #expect(kit.generation == 0)
        #expect(kit.library.presets.map(\.id) == ["neon", "classic"])
        #expect(try store.save(kit.library).generation == 1)
    }

    @Test func newerSchemaVersionIsLeftIntactAndBlocksSaving() throws {
        let directory = makeDirectory("newer")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SubtitleStylePresetStore(baseDirectoryURL: directory)
        let newer = Data("""
        {"format":"\(SubtitleStylePresetKit.format)","schemaVersion":\(SubtitleStylePresetKit.currentSchemaVersion + 7),"generation":9,"presets":[],"future":{"x":1}}
        """.utf8)
        try newer.write(to: store.presetsURL)

        #expect(store.loadState() == .newerSchemaVersion(SubtitleStylePresetKit.currentSchemaVersion + 7))
        #expect(store.load().isEmpty)
        #expect(throws: SubtitleStylePresetStoreError.newerLibraryOnDisk(
            schemaVersion: SubtitleStylePresetKit.currentSchemaVersion + 7
        )) {
            try store.save(sampleLibrary)
        }
        #expect(try Data(contentsOf: store.presetsURL) == newer)
        let siblings = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(siblings == ["style_presets.json"])
    }

    @Test func unreadableFileIsPreservedAsSidecarBeforeFirstWrite() throws {
        let directory = makeDirectory("unreadable")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SubtitleStylePresetStore(baseDirectoryURL: directory)
        let garbage = Data("not-json".utf8)
        try garbage.write(to: store.presetsURL)

        #expect(store.loadState() == .unreadable)
        #expect(store.load().isEmpty)
        try store.save(sampleLibrary)

        let siblings = try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
        #expect(siblings.count == 2)
        let sidecar = siblings.first { $0.hasPrefix("style_presets.unreadable-") }
        #expect(sidecar != nil)
        if let sidecar {
            #expect(try Data(contentsOf: directory.appendingPathComponent(sidecar)) == garbage)
        }
        #expect(store.load().presets.map(\.id) == ["neon", "classic"])
    }

    @Test func deleteRemovesOnlyThatPresetAcrossReload() throws {
        let directory = makeDirectory("delete")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SubtitleStylePresetStore(baseDirectoryURL: directory)
        try store.save(sampleLibrary)
        try store.save(store.load().removing(id: "neon"))
        #expect(store.load().presets.map(\.id) == ["classic"])
        #expect(store.load().preset(withID: "classic")?.settings.fontSize == 64)
    }

    @Test func resolvedURLReusesAnExistingParentSpelledInAnotherCase() throws {
        let directory = makeDirectory("case")
        defer { try? FileManager.default.removeItem(at: directory) }
        let existing = directory.appendingPathComponent("Finalier", isDirectory: true)
        try FileManager.default.createDirectory(at: existing, withIntermediateDirectories: true)
        let nominal = directory
            .appendingPathComponent("FINALiER", isDirectory: true)
            .appendingPathComponent("SubtitleStyle", isDirectory: true)
            .appendingPathComponent("style_presets.json")

        let resolved = SubtitleStylePresetStore.resolvedURL(nominal)
        #expect(resolved.pathComponents.contains("Finalier"))
        #expect(resolved.lastPathComponent == "style_presets.json")

        let store = SubtitleStylePresetStore(baseDirectoryURL: nominal.deletingLastPathComponent())
        try store.save(sampleLibrary)
        #expect(FileManager.default.fileExists(
            atPath: existing.appendingPathComponent("SubtitleStyle/style_presets.json").path
        ))
        #expect(store.load().presets.map(\.id) == ["neon", "classic"])
    }

    // MARK: Codec

    @Test func exportImportRoundTripKeepsIdsNamesAndSettings() throws {
        let kit = SubtitleStylePresetKit(generation: 3, name: "Studio Kit", presets: sampleLibrary.presets)
        let data = try SubtitleStylePresetKitCodec.encode(kit)
        let decoded = try SubtitleStylePresetKitCodec.decode(data)
        #expect(decoded == kit)
        #expect(decoded.name == "Studio Kit")
        #expect(decoded.generation == 3)
    }

    @Test func malformedAndForeignDocumentsAreRejected() {
        #expect(throws: SubtitleStylePresetKitDecodeError.malformed) {
            try SubtitleStylePresetKitCodec.decode(Data("{not json".utf8))
        }
        #expect(throws: SubtitleStylePresetKitDecodeError.malformed) {
            try SubtitleStylePresetKitCodec.decode(Data("\"a string\"".utf8))
        }
        #expect(throws: SubtitleStylePresetKitDecodeError.unknownFormat) {
            try SubtitleStylePresetKitCodec.decode(Data("{\"schemaVersion\":1,\"presets\":[]}".utf8))
        }
        #expect(throws: SubtitleStylePresetKitDecodeError.unknownFormat) {
            try SubtitleStylePresetKitCodec.decode(
                Data("{\"format\":\"something.else\",\"schemaVersion\":1,\"presets\":[]}".utf8)
            )
        }
        // Right envelope, wrong record shape: strict, no partial import.
        #expect(throws: SubtitleStylePresetKitDecodeError.malformed) {
            try SubtitleStylePresetKitCodec.decode(Data("""
            {"format":"\(SubtitleStylePresetKit.format)","schemaVersion":1,"presets":[{"id":"a"}]}
            """.utf8))
        }
        #expect(throws: SubtitleStylePresetKitDecodeError.newerSchemaVersion(2)) {
            try SubtitleStylePresetKitCodec.decode(Data("""
            {"format":"\(SubtitleStylePresetKit.format)","schemaVersion":2,"presets":[]}
            """.utf8))
        }
    }

    @Test func oversizedDocumentIsRejectedBeforeParsing() {
        var padding = Data(repeating: UInt8(ascii: " "), count: SubtitleStylePresetKit.maximumBytes)
        padding.append(contentsOf: Data("{}".utf8))
        #expect(throws: SubtitleStylePresetKitDecodeError.exceedsMaximumBytes) {
            try SubtitleStylePresetKitCodec.decode(padding)
        }
    }

    @Test func importClampsValuesReplacesBadIdsAndCapsCount() throws {
        var records: [String] = []
        for index in 0..<(SubtitleStylePresetLibrary.maximumPresetCount + 5) {
            records.append("""
            {"id":"p\(index)","name":"P\(index)","settings":{"fontSize":9999,"backgroundOpacityPercent":-40,"textColorHex":"zzz"}}
            """)
        }
        records.append("""
        {"id":"../../evil path","name":"\(String(repeating: "n", count: 200))","settings":{"fontFamily":"file:///etc/passwd"}}
        """)
        let data = Data("""
        {"format":"\(SubtitleStylePresetKit.format)","schemaVersion":1,"name":"  Kit  ","presets":[\(records.joined(separator: ","))]}
        """.utf8)

        var counter = 0
        let kit = try SubtitleStylePresetKitCodec.decode(data) {
            counter += 1
            return "replacement-\(counter)"
        }
        #expect(kit.presets.count == SubtitleStylePresetLibrary.maximumPresetCount)
        #expect(kit.name == "Kit")
        let first = kit.presets[0]
        #expect(first.settings.fontSize == SubtitleStyleSettings.fontSizeControl.range.upperBound)
        #expect(first.settings.backgroundOpacityPercent == SubtitleStyleSettings.backgroundOpacityControl.range.lowerBound)
        #expect(first.settings.textColorHex == "#FFFFFF")

        // The bad record sits past the cap here; decode it alone to prove the id and name rules.
        let lone = Data("""
        {"format":"\(SubtitleStylePresetKit.format)","schemaVersion":1,"presets":[\(records.last!)]}
        """.utf8)
        let loneKit = try SubtitleStylePresetKitCodec.decode(lone) { "fresh-id" }
        #expect(loneKit.presets.first?.id == "fresh-id")
        #expect(loneKit.presets.first?.name.count == SubtitleStylePreset.maximumNameLength)
        #expect(loneKit.presets.first?.settings.fontFamily == SubtitleStyleFontCatalog.defaultFontFamily)
    }

    @Test func mergeUpdatesSameIdAppendsNewAndDropsPastCap() {
        var full = SubtitleStylePresetLibrary.empty
        for index in 0..<SubtitleStylePresetLibrary.maximumPresetCount {
            full = full.adding(id: "p\(index)", name: "P\(index)", settings: SubtitleStyleSettings())
        }
        let incoming = [
            SubtitleStylePreset(id: "p0", name: "Renamed", settings: SubtitleStyleSettings(fontSize: 70)),
            SubtitleStylePreset(id: "extra", name: "Extra", settings: SubtitleStyleSettings())
        ]
        let result = full.merging(incoming)
        #expect(result.updatedCount == 1)
        #expect(result.addedCount == 0)
        #expect(result.droppedCount == 1)
        #expect(result.library.preset(withID: "p0")?.name == "Renamed")
        #expect(result.library.preset(withID: "p0")?.settings.fontSize == 70)

        let roomy = sampleLibrary.merging(incoming)
        #expect(roomy.addedCount == 2)
        #expect(roomy.library.presets.map(\.id) == ["neon", "classic", "p0", "extra"])
    }

    @Test func duplicateInsertsCopyAfterSource() {
        let duplicated = sampleLibrary.duplicating(id: "neon", newID: "neon-2", name: "Neon copy")
        #expect(duplicated.presets.map(\.id) == ["neon", "neon-2", "classic"])
        #expect(duplicated.preset(withID: "neon-2")?.settings == duplicated.preset(withID: "neon")?.settings)
        #expect(duplicated.preset(withID: "neon-2")?.name == "Neon copy")
    }

    // MARK: Coordinator

    @MainActor
    @Test func coordinatorSaveRenameDuplicateDeleteAndImportPersist() throws {
        let directory = makeDirectory("coordinator")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SubtitleStylePresetStore(baseDirectoryURL: directory)
        var counter = 0
        let coordinator = StylePresetLibraryCoordinator(
            store: store,
            makeID: { counter += 1; return "id-\(counter)" },
            exportDirectoryURL: directory
        )
        coordinator.reload()
        #expect(coordinator.library.isEmpty)

        coordinator.nameDraft = "Brand Yellow"
        coordinator.submitNameDraft(settings: SubtitleStyleSettings(textColorHex: "#FFCC00"))
        #expect(coordinator.nameDraft.isEmpty)
        #expect(coordinator.library.preset(withID: "id-1")?.name == "Brand Yellow")
        #expect(coordinator.generation == 1)

        coordinator.beginRename(id: "id-1")
        #expect(coordinator.nameDraft == "Brand Yellow")
        coordinator.nameDraft = "Brand Gold"
        coordinator.submitNameDraft(settings: SubtitleStyleSettings())
        #expect(!coordinator.isRenaming)
        #expect(coordinator.library.preset(withID: "id-1")?.name == "Brand Gold")
        #expect(coordinator.library.preset(withID: "id-1")?.settings.textColorHex == "#FFCC00")

        coordinator.duplicate(id: "id-1", nameTemplate: "{name} copy")
        #expect(coordinator.library.presets.map(\.id) == ["id-1", "id-2"])
        #expect(coordinator.library.preset(withID: "id-2")?.name == "Brand Gold copy")

        coordinator.requestDelete(id: "id-2")
        #expect(coordinator.deleteCandidateID == "id-2")
        coordinator.cancelDelete()
        #expect(coordinator.library.count == 2)
        coordinator.requestDelete(id: "id-2")
        coordinator.confirmDelete()
        #expect(coordinator.library.presets.map(\.id) == ["id-1"])
        #expect(store.load().presets.map(\.id) == ["id-1"])

        guard let exportURL = coordinator.makeExportFile(fileName: "Kit") else {
            Issue.record("Export file missing")
            return
        }
        let exported = try Data(contentsOf: exportURL)
        coordinator.discardExportFile(exportURL)
        #expect(!FileManager.default.fileExists(atPath: exportURL.path))

        let other = SubtitleStylePresetStore(baseDirectoryURL: makeDirectory("coordinator-import"))
        defer { try? FileManager.default.removeItem(at: other.baseDirectoryURL) }
        let importer = StylePresetLibraryCoordinator(store: other, makeID: { "unused" })
        importer.reload()
        importer.importKit(data: exported)
        #expect(importer.library.preset(withID: "id-1")?.name == "Brand Gold")
        #expect(importer.message == .imported(.init(kitName: SubtitleStylePresetKit.defaultName, importedCount: 1, droppedCount: 0)))
        importer.importKit(data: Data("garbage".utf8))
        #expect(importer.message == .importFailed)
        #expect(importer.library.count == 1)
    }
}
