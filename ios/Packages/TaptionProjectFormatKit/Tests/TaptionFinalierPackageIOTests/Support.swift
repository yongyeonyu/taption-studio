import Foundation
import Synchronization
import TaptionFinalierPackageIO
import TaptionProjectFormatKit

final class TestClock: @unchecked Sendable {
    private let value: Mutex<Date>
    init(_ start: Date = Date()) { value = Mutex(start) }
    var now: Date { value.withLock { $0 } }
    func advance(by seconds: TimeInterval) { value.withLock { $0 = $0.addingTimeInterval(seconds) } }
    func set(_ date: Date) { value.withLock { $0 = date } }
}

/// Fresh scratch directory removed by `cleanup()` (call via `defer`).
struct Scratch {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("finalier-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func cleanup() { try? FileManager.default.removeItem(at: root) }
    func url(_ name: String) -> URL { root.appendingPathComponent(name, isDirectory: true) }
}

func makeDocument(_ tag: String, media: [TaptionFinalierMediaRecord] = []) -> TaptionFinalierDocument {
    TaptionFinalierDocument(
        timeline: .object(["tag": .string(tag), "fps": .array([.int(30000), .int(1001)]), "totalFrames": .int(1440)]),
        subtitles: .object(["cues": .array([.object(["id": .string("c-\(tag)"), "start": .int(0), "end": .int(48)])])]),
        settings: .object(["tag": .string(tag)]),
        translations: .object([:]),
        media: TaptionFinalierMediaCatalog(records: media)
    )
}

func makeInput(
    _ tag: String, blobs: [FinalierBlobInput] = [], media: [TaptionFinalierMediaRecord] = []
) -> FinalierGenerationInput {
    FinalierGenerationInput(document: makeDocument(tag, media: media), blobs: blobs, appBuild: "339")
}

func dataBlob(_ role: String, _ text: String) -> FinalierBlobInput {
    FinalierBlobInput(role: role, source: .data(Data(text.utf8)))
}

func makeEnvironment(
    _ fileSystem: any FinalierPackageFileSystem = FinalierLocalFileSystem(),
    clock: TestClock = TestClock()
) -> FinalierPackageEnvironment {
    FinalierPackageEnvironment(fileSystem: fileSystem, now: { clock.now })
}

/// Relative path -> file bytes (or nil for directories); detects any modification.
func snapshot(_ root: URL) throws -> [String: Data?] {
    var result: [String: Data?] = [:]
    let keys: [URLResourceKey] = [.isDirectoryKey]
    guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys) else {
        return result
    }
    let rootPath = root.resolvingSymlinksInPath().path
    for case let url as URL in enumerator {
        let relative = String(url.resolvingSymlinksInPath().path.dropFirst(rootPath.count))
        if try url.resourceValues(forKeys: Set(keys)).isDirectory == true {
            result[relative] = .some(nil)
        } else {
            result[relative] = .some(try Data(contentsOf: url))
        }
    }
    return result
}

func generationNames(_ package: FinalierPackage) throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: package.url.appendingPathComponent("Generations").path).sorted()
}

func entries(_ url: URL) -> [String] {
    ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).sorted()
}

func blobFiles(_ package: FinalierPackage) -> [String] {
    let root = package.url.appendingPathComponent("Blobs/sha256")
    return entries(root).flatMap { entries(root.appendingPathComponent($0)) }.sorted()
}

func sha(_ text: String) -> String {
    TaptionFinalierPackageLayout.sha256Hex(Data(text.utf8))
}
