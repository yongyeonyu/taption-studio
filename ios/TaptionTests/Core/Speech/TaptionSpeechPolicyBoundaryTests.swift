import Foundation
import TaptionSpeechPolicy
import Testing
@testable import Taption

/// Mechanical boundary checks for the UI-free Speech policy package. Capture,
/// recognition runtimes, and UI publication intentionally remain in Taption.
struct TaptionSpeechPolicyBoundaryTests {
    private static let forbiddenImportTokens = [
        "import UIKit",
        "import SwiftUI",
        "import AppKit",
        "import AVFoundation",
        "import CoreML",
        "import WhisperKit",
        "import Taption",
        "@testable import Taption",
        "canImport(UIKit)",
        "canImport(SwiftUI)",
        "canImport(AppKit)"
    ]

    @Test func speechPolicyPackageStaysRuntimeAndUIFree() throws {
        let packageSourceRoot = Self.packageRootURL
            .appendingPathComponent("Sources/TaptionSpeechPolicy")
        let sourceFiles = try Self.swiftFiles(under: packageSourceRoot)
        #expect(!sourceFiles.isEmpty, "TaptionSpeechPolicy source is missing or empty")

        var violations: [String] = []
        for file in sourceFiles {
            let source = try String(contentsOf: file, encoding: .utf8)
            for token in Self.forbiddenImportTokens where source.contains(token) {
                violations.append("\(file.lastPathComponent): \(token)")
            }
        }
        #expect(
            violations.isEmpty,
            "TaptionSpeechPolicy must remain policy-only: \(violations.joined(separator: ", "))"
        )
    }

    @Test func appUsesOneSpeechPolicyAdapter() throws {
        let adapter = try String(
            contentsOf: Self.iosRootURL
                .appendingPathComponent("Taption/Core/Release/Speech/VoiceInputRecordingQualityPolicy.swift"),
            encoding: .utf8
        )

        #expect(adapter.contains("import TaptionSpeechPolicy"))
        #expect(adapter.contains("typealias VoiceInputRecordingQuality ="))
        #expect(adapter.contains("typealias VoiceInputRecordingQualityPolicy ="))
        #expect(adapter.contains("typealias VoiceInputRecordingQualityMonitor ="))
    }

    @Test func stt2CompatibilitySeamAliasesPackageTruthWithoutDuplicatingDTOs() throws {
        let adapter = try String(
            contentsOf: Self.iosRootURL.appendingPathComponent(
                "Taption/Core/Release/Speech/Whisper/WhisperRecognitionSTT2SelectionPlanner.swift"
            ),
            encoding: .utf8
        )
        let panel = try String(
            contentsOf: Self.iosRootURL.appendingPathComponent(
                "Taption/UI/Release/VoiceInputPanelComponents.swift"
            ),
            encoding: .utf8
        )

        #expect(adapter.contains("import TaptionSpeechPolicy"))
        #expect(
            adapter.contains(
                "typealias WhisperRecognitionSTT2RegionalCatalog = TaptionSpeechPolicy"
            )
        )
        #expect(
            adapter.contains(
                "typealias Plan = TaptionSpeechPolicy"
            )
        )
        #expect(
            adapter.contains(
                "PackagedWhisperRecognitionSTT2SelectionPlanner.plan("
            )
        )
        #expect(!adapter.contains("struct WhisperRecognitionSTT2RegionalCatalog"))
        #expect(!adapter.contains("enum CodingKeys"))
        #expect(!adapter.contains("decodeIfPresent"))
        #expect(panel.contains("import TaptionSpeechPolicy"))
    }

    @Test func packageManifestAndContractExposeOnlyThePolicyProduct() throws {
        let manifest = try String(
            contentsOf: Self.packageRootURL.appendingPathComponent("Package.swift"),
            encoding: .utf8
        )
        let contract = try String(
            contentsOf: Self.packageRootURL.appendingPathComponent("API_CONTRACT.md"),
            encoding: .utf8
        )

        #expect(manifest.contains("name: \"TaptionSpeechPolicy\""))
        #expect(manifest.contains(".library(name: \"TaptionSpeechPolicy\""))
        #expect(
            !manifest.contains("dependencies: [\"Taption\"]"),
            "The package manifest must not depend on the app target"
        )
        #expect(contract.contains("`\(TaptionSpeechPolicyVersion.current)`"))
        #expect(contract.contains("AVFoundation"))
        #expect(contract.contains("WhisperKit"))
    }

    private static var iosRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static var packageRootURL: URL {
        iosRootURL.appendingPathComponent("Packages/TaptionSpeechPolicy")
    }

    private static func swiftFiles(under root: URL) throws -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey]
        ) else {
            return []
        }

        return enumerator.compactMap { element in
            guard let url = element as? URL,
                  url.pathExtension == "swift",
                  (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
            else {
                return nil
            }
            return url
        }.sorted { $0.path < $1.path }
    }
}
