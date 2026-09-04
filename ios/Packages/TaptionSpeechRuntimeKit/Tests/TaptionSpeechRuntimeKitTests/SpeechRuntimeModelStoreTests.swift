import Foundation
import Testing
@testable import TaptionSpeechRuntimeKit

@Suite("Speech runtime model store")
struct SpeechRuntimeModelStoreTests {
    @Test("Lifecycle and download plan remain deterministic")
    func lifecycle() async {
        let date = Date(timeIntervalSince1970: 10)
        let store = SpeechRuntimeModelStore(clock: { date })
        #expect(await store.record(for: .smallMultilingual).state == .missing)
        await store.markDownloading(.smallMultilingual)
        #expect(await store.record(for: .smallMultilingual).state == .downloading)
        let url = URL(fileURLWithPath: "/tmp/speech-model")
        await store.markInstalled(.smallMultilingual, localURL: url, checksum: "abc")
        let installed = await store.record(for: .smallMultilingual)
        #expect(installed.localURL == url)
        #expect(installed.updatedAt == date)
        #expect(await store.downloadPlan(for: .smallMultilingual).runtimeVariant == "openai_whisper-small")
        await store.delete(.smallMultilingual)
        #expect(await store.record(for: .smallMultilingual).state == .missing)
    }

    @Test("Directory digest binds sorted relative paths and bytes")
    func directoryDigest() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("a".utf8).write(to: root.appendingPathComponent("a.bin"))
        try Data("b".utf8).write(to: root.appendingPathComponent("b.bin"))
        let digest = try SpeechRuntimeModelChecksum.digest(for: root)
        #expect(digest.count == 64)
        #expect(try SpeechRuntimeModelChecksum.byteCount(for: root) == 2)
        #expect(try SpeechRuntimeModelChecksum.digest(for: root, excludingRelativePaths: ["b.bin"]) != digest)
    }
}
