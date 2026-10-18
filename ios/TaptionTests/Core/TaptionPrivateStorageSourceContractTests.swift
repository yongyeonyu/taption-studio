import Foundation
import Testing
import TaptionSpeechRuntimeKit
@testable import Taption

/// HIDE019 (owner 2026-10-19): `Avatars` and `huggingface` are app-internal data
/// and must not appear under Documents in the Files app. Production code composes
/// both roots only through `TaptionFileStorageLayout`; the launch migration is the
/// one place allowed to name the old Documents location.
struct TaptionPrivateStorageSourceContractTests {
    private static let repositoryRoot: URL = {
        var url = URL(fileURLWithPath: #filePath)
        while url.lastPathComponent != "ios", url.pathComponents.count > 1 { url.deleteLastPathComponent() }
        return url
    }()

    private static func productionSwiftFiles() throws -> [URL] {
        let roots = ["Taption", "Packages/TaptionSpeechRuntimeKit/Sources"].map {
            repositoryRoot.appendingPathComponent($0, isDirectory: true)
        }
        var files: [URL] = []
        for root in roots {
            let enumerator = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
            for case let url as URL in enumerator where url.pathExtension == "swift" {
                // `Taption/test` is the device test console, not shipping storage code.
                if url.path.hasPrefix(repositoryRoot.appendingPathComponent("Taption/test").path + "/") { continue }
                files.append(url)
            }
        }
        #expect(files.count > 100)
        return files
    }

    private func relative(_ url: URL) -> String {
        url.path.replacingOccurrences(of: Self.repositoryRoot.path + "/", with: "")
    }

    @Test func onlyTheStorageLayoutAndHubBaseOwnersNameTheHuggingFaceDirectory() throws {
        // `.cache/huggingface/download` is Hub staging under the private model base;
        // the decoder resolves the Hub download base it hands to WhisperKit.
        let allowed: Set<String> = [
            "Taption/Core/Common/Utilities/TaptionFileStorageLayout.swift",
            "Taption/Core/Common/Diagnostics/TaptionGeneratedDocumentStore.swift",
            "Taption/UI/Release/ContentViewModel+WhisperMenuModelStorage.swift",
            "Packages/TaptionSpeechRuntimeKit/Sources/TaptionSpeechRuntimeKit/Decoder/SpeechRuntimeDecoder.swift"
        ]
        var offenders: [String] = []
        for file in try Self.productionSwiftFiles() {
            let source = try String(contentsOf: file, encoding: .utf8)
            guard source.contains("\"huggingface\"") else { continue }
            if !allowed.contains(relative(file)) { offenders.append(relative(file)) }
            #expect(!source.contains("appending(component: \"huggingface\")"), Comment(rawValue: relative(file)))
        }
        #expect(offenders.isEmpty, "\(offenders)")
    }

    @Test func avatarSheetRootNeverDerivesFromDocuments() throws {
        let file = Self.repositoryRoot.appendingPathComponent("Taption/Core/Common/Utilities/SpeakerAvatarPackStore.swift")
        let source = try String(contentsOf: file, encoding: .utf8)
        let start = try #require(source.range(of: "static func defaultRootDirectoryURL() -> URL {"))
        let end = try #require(source.range(of: "\n    }\n", range: start.upperBound..<source.endIndex))
        let body = String(source[start.upperBound..<end.lowerBound])
        #expect(body.contains("TaptionFileStorageLayout.avatarsRootURL("))
        #expect(!body.contains("documentDirectory"))
        for file in try Self.productionSwiftFiles() where relative(file) != "Taption/Core/Common/Utilities/TaptionFileStorageLayout.swift" {
            let source = try String(contentsOf: file, encoding: .utf8)
            #expect(!source.contains("Documents/Avatars"), Comment(rawValue: relative(file)))
            #expect(!source.contains("Documents/huggingface"), Comment(rawValue: relative(file)))
        }
    }

    @Test func whisperKitAlwaysReceivesThePrivateTokenizerFolder() throws {
        let file = Self.repositoryRoot.appendingPathComponent(
            "Packages/TaptionSpeechRuntimeKit/Sources/TaptionSpeechRuntimeKit/Decoder/SpeechRuntimeDecoder.swift")
        let source = try String(contentsOf: file, encoding: .utf8)
        let configStart = try #require(source.range(of: "WhisperKitConfig("))
        let configEnd = try #require(source.range(of: "\n            )", range: configStart.upperBound..<source.endIndex))
        let config = String(source[configStart.upperBound..<configEnd.lowerBound])
        #expect(config.contains("tokenizerFolder: tokenizerFolder"))
        #expect(!source.contains("documentDirectory"))
    }

    @Test func runtimeRootsAgreeAndLiveOutsideDocuments() throws {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].resolvingSymlinksInPath()
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].resolvingSymlinksInPath()
        let avatars = TaptionFileStorageLayout.avatarsRootURL()
        let hub = TaptionFileStorageLayout.huggingFaceRootURL()
        #expect(SpeakerAvatarImageSheetStore.defaultRootDirectoryURL().standardizedFileURL == avatars.standardizedFileURL)
        #expect(SpeechRuntimeDecoder.defaultTokenizerFolderURL().standardizedFileURL == hub.standardizedFileURL)
        for url in [avatars, hub, SpeakerAvatarImageSheetStore.shared.rootDirectoryURL] {
            #expect(url.standardizedFileURL.path.hasPrefix(support.path + "/"), Comment(rawValue: url.path))
            #expect(!url.standardizedFileURL.path.hasPrefix(documents.path + "/"), Comment(rawValue: url.path))
        }
    }
}
