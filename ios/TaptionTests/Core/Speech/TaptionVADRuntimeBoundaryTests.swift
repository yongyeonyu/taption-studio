import Foundation
import TaptionVADRuntime
import Testing
@testable import Taption

struct TaptionVADRuntimeBoundaryTests {
    @Test func packageOwnsOnlyTheNativeDetectorBoundary() throws {
        let packageSource = Self.packageRootURL.appendingPathComponent("Sources")
        let swiftFiles = try Self.files(withExtension: "swift", under: packageSource)
        let cFiles = try Self.files(withExtension: "c", under: packageSource)
        #expect(!swiftFiles.isEmpty)
        #expect(cFiles.count == 13)

        let forbiddenSwiftImports = [
            "import AVFoundation", "import SwiftUI", "import UIKit",
            "import Taption",
        ]
        let forbiddenSymbols = [
            "ContentViewModel", "AVAudioConverter", "SubtitleSegment",
            "FileManager", "securityScoped",
        ]
        var violations: [String] = []
        for file in swiftFiles {
            let source = try String(contentsOf: file, encoding: .utf8)
            for token in forbiddenSwiftImports where source.contains(token) {
                violations.append("\(file.lastPathComponent): \(token)")
            }
            for token in forbiddenSymbols where source.contains(token) {
                violations.append("\(file.lastPathComponent): \(token)")
            }
        }
        #expect(violations.isEmpty, "VAD runtime boundary violations: \(violations)")
    }

    @Test func appUsesThePackageFacadeWithoutTheLegacyBridge() throws {
        let adapter = try Self.appSource(
            "Core/Release/Speech/VoiceInputWebRTCVAD.swift"
        )
        let diarizer = try Self.appSource(
            "Core/Release/Speech/SpeakerDiarization.swift"
        )
        let bridgingHeader = try Self.appSource("Taption-Bridging-Header.h")

        #expect(adapter.contains("import TaptionVADRuntime"))
        #expect(adapter.contains("TaptionVADDetector("))
        #expect(!adapter.contains("AISSVoiceInputWebRTCVAD"))
        #expect(diarizer.contains("import TaptionVADRuntime"))
        #expect(diarizer.contains("TaptionVADDetector("))
        #expect(!diarizer.contains("AISSVoiceInputWebRTCVAD"))
        #expect(!bridgingHeader.contains("VoiceInputWebRTCVADBridge"))
        #expect(
            !FileManager.default.fileExists(
                atPath: Self.iosRootURL.appendingPathComponent(
                    "Taption/Core/Release/Speech/ThirdParty/libfvad"
                ).path
            )
        )
    }

    @Test func packageLinkCatalogPinAndNoticesRemainReconciled() throws {
        let project = try String(
            contentsOf: Self.iosRootURL.appendingPathComponent(
                "taption.xcodeproj/project.pbxproj"
            ),
            encoding: .utf8
        )
        let catalogData = try Data(
            contentsOf: Self.iosRootURL.appendingPathComponent(
                "Taption/Resources/DependencyVersions.json"
            )
        )
        let catalog = try #require(
            JSONSerialization.jsonObject(with: catalogData) as? [String: Any]
        )
        let entries = try #require(catalog["entries"] as? [[String: Any]])
        let packageRows = entries.filter { $0["name"] as? String == "TaptionVADRuntime" }
        let libfvadRows = entries.filter { $0["name"] as? String == "libfvad" }
        let sourcePin = try String(
            contentsOf: Self.packageRootURL.appendingPathComponent(
                "Sources/CTaptionVADRuntime/libfvad/SOURCE.md"
            ),
            encoding: .utf8
        )

        #expect(project.contains("relativePath = Packages/TaptionVADRuntime;"))
        #expect(project.contains("productName = TaptionVADRuntime;"))
        #expect(entries.count == 31)
        #expect(packageRows.count == 1)
        #expect(packageRows.first?["version"] as? String == TaptionVADRuntimeVersion.current)
        #expect(packageRows.first?["scope"] as? String == "shipping")
        #expect(libfvadRows.count == 1)
        #expect(
            libfvadRows.first?["sourceOwner"] as? String
                == "ios/Packages/TaptionVADRuntime/Sources/CTaptionVADRuntime/libfvad/SOURCE.md"
        )
        #expect(sourcePin.contains("532ab666c20d3cfda38bca63abbb0f152706c369"))
        #expect(sourcePin.contains("00e01b74b025fbbd6f63023df415cae663d0f9f6fdf478e2954fd6c739dbcf24"))
        for notice in ["libfvad-BSD-3-Clause.txt", "libfvad-PATENTS.txt"] {
            #expect(
                FileManager.default.fileExists(
                    atPath: Self.iosRootURL.appendingPathComponent(
                        "Taption/Resources/ThirdPartyNotices/\(notice)"
                    ).path
                )
            )
        }
    }

    private static var iosRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static var packageRootURL: URL {
        iosRootURL.appendingPathComponent("Packages/TaptionVADRuntime")
    }

    private static func appSource(_ path: String) throws -> String {
        try String(
            contentsOf: iosRootURL.appendingPathComponent("Taption/\(path)"),
            encoding: .utf8
        )
    }

    private static func files(withExtension pathExtension: String, under root: URL) throws -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey]
        ) else { return [] }
        return enumerator.compactMap { element in
            guard let url = element as? URL,
                  url.pathExtension == pathExtension,
                  (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile)
                    == true
            else { return nil }
            return url
        }.sorted { $0.path < $1.path }
    }
}
