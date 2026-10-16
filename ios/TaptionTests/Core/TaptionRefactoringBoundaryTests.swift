import Foundation
import Testing
@testable import Taption

struct TaptionRefactoringBoundaryTests {
    @Test func speechAndLocalLLMRuntimesStayBehindOnePackage() throws {
        let packageRoot = Self.iosRoot
            .appendingPathComponent("Packages/TaptionSpeechRuntimeKit/Sources")
        let packageSource = try Self.combinedSwiftSource(under: packageRoot)
        #expect(packageSource.contains("import WhisperKit"))
        #expect(packageSource.contains("import MLXLLM"))
        #expect(packageSource.contains("public actor LocalLLMRuntime"))
        #expect(packageSource.contains("public actor SpeechRuntimeWhisperModelLifecycle"))

        let appRoot = Self.iosRoot.appendingPathComponent("Taption")
        let forbiddenImports = [
            "import WhisperKit",
            "import MLX",
            "import MLXLLM",
            "import MLXLMCommon",
            "import MLXHuggingFace",
            "import Tokenizers"
        ]
        var violations: [String] = []
        for file in try Self.swiftFiles(under: appRoot) {
            let source = try String(contentsOf: file, encoding: .utf8)
            for directive in forbiddenImports where source.contains(directive) {
                violations.append("\(file.lastPathComponent): \(directive)")
            }
        }
        #expect(violations.isEmpty)

        let adapter = try Self.source(
            "Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift"
        )
        #expect(adapter.contains("modelLifecycle.downloadAndVerify("))
        #expect(adapter.contains("modelLifecycle.deleteArtifact("))
        #expect(adapter.contains("decoder.transcribe("))
        #expect(
            !Self.exists("Taption/Core/Release/AI/AIModelCatalogStore.swift")
        )
        #expect(!Self.exists("Taption/Core/Release/AI/AIModelInstaller.swift"))
        #expect(!Self.exists("Taption/Core/Release/AI/AIResourcePolicy.swift"))
    }

    @Test func projectAndOutputForwardersAreRemoved() throws {
        for path in [
            "Taption/Core/Common/Project/TaptionProjectFormatAliases.swift",
            "Taption/Core/Release/Export/ExportThermalThrottlePolicy.swift",
            "Taption/Core/Release/Export/HEVCExportBitratePolicy.swift",
            "Taption/Core/Release/Export/HEVCExportSettingsBuilder.swift",
            "Taption/Core/Release/Export/SubtitleVideoExportFrameAppendPlan.swift",
            "Taption/Core/Release/Export/SubtitleVideoExportRenderBuffers.swift"
        ] {
            #expect(!Self.exists(path), "Forwarding-only app file remains: \(path)")
        }

        let projectPackage = try Self.combinedSwiftSource(
            under: Self.iosRoot.appendingPathComponent(
                "Packages/TaptionProjectFormatKit/Sources"
            )
        )
        #expect(projectPackage.contains("TaptionProjectAssetManifest"))
        #expect(projectPackage.contains("TaptionProjectEditEnvironment"))
        #expect(projectPackage.contains("TaptionProjectMarkerRecord"))
        #expect(projectPackage.contains("TaptionProjectAssetIntegrity"))
        #expect(projectPackage.contains("TaptionFCPXMLRationalTimeCodec"))
        #expect(projectPackage.contains("TaptionSRTTimestampCodec"))

        // The `.finalier` seam consumes the package value layer and its I/O
        // target; the pre-package FCPXML writer is gone.
        #expect(!Self.exists("Taption/Core/Common/Project/TaptionFCPXMLProjectWriter.swift"))
        #expect(!Self.exists("Taption/Core/Common/Project/TaptionFCPXMLProjectSaveJournal.swift"))
        let store = try Self.source("Taption/Core/Common/Project/FinalierProjectStore.swift")
        #expect(store.contains("import TaptionFinalierPackageIO"))
        #expect(store.contains("import TaptionProjectFormatKit"))
        #expect(store.contains("FinalierPackage.create("))
    }

    @Test func editorHarnessIsAbsentFromTheShippingTarget() throws {
        let project = try Self.source("taption.xcodeproj/project.pbxproj")
        let appStart = try #require(
            project.range(of: "354C38752FB99B0D0027A7DE /* Taption */ = {")
        )
        let appEnd = try #require(
            project.range(
                of: "354C38822FB99B0E0027A7DE /* TaptionTests */ = {",
                range: appStart.upperBound..<project.endIndex
            )
        )
        let appTarget = String(project[appStart.lowerBound..<appEnd.lowerBound])
        #expect(!appTarget.contains("TaptionEditorTestSupport"))

        let testFiles = try Self.swiftFiles(
            under: Self.iosRoot.appendingPathComponent("Taption/test")
        )
        #expect(!testFiles.isEmpty)
        for file in testFiles {
            #expect(
                project.contains("\"test/\(file.lastPathComponent)\""),
                "Shipping target does not exclude \(file.lastPathComponent)"
            )
        }

        let testSupportSource = try Self.combinedSwiftSource(
            under: Self.iosRoot.appendingPathComponent(
                "Packages/TaptionEditorTestSupport/Sources"
            )
        )
        for forbidden in ["import SwiftUI", "import UIKit", "import AVFoundation"] {
            #expect(!testSupportSource.contains(forbidden))
        }
    }

    @Test func largeAppOwnersAreSplitWithoutNewUIPackages() throws {
        for path in [
            "Taption/UI/Release/TimelineTrackHostLayout.swift",
            "Taption/UI/Release/TimelineTrackHostInputRouting.swift",
            "Taption/UI/Release/TimelineTrackHostDisplayProjection.swift",
            "Taption/UI/Release/TimelineTrackHostAccessibility.swift",
            "Taption/UI/Release/SubtitleFrameTrackSupport.swift",
            "Taption/UI/Release/SubtitleFrameTrackView+Interaction.swift",
            "Taption/UI/Release/Features/AudioEnhancement/AudioEnhancementSessionOwner.swift"
        ] {
            #expect(Self.exists(path), "Missing split owner: \(path)")
        }

        let timelineHost = try Self.source(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        #expect(timelineHost.components(separatedBy: .newlines).count < 500)
        #expect(timelineHost.contains("TimelineTrackHostLayout"))
        #expect(timelineHost.contains("TimelineTrackHostInputRouting"))
        #expect(timelineHost.contains("TimelineTrackHostDisplayProjection"))
        #expect(timelineHost.contains("TimelineTrackHostAccessibility"))

        let subtitleFrameSupport = try Self.source(
            "Taption/UI/Release/SubtitleFrameTrackSupport.swift"
        )
        #expect(subtitleFrameSupport.contains("PackagedTimelineFrameXTransform"))
        let model = try Self.source("Taption/UI/Release/ContentViewModel.swift")
        #expect(model.contains("AudioEnhancementSessionOwner()"))
        #expect(model.contains("NLEClipTransitionFeatureOwner()"))

        #expect(!Self.exists("Packages/TaptionMediaFoundationKit"))
        #expect(!Self.exists("Packages/TaptionDependencyCatalogKit"))
        #expect(!Self.exists("Packages/TaptionUIComponentsKit"))
    }

    private static let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private static func exists(_ relativePath: String) -> Bool {
        FileManager.default.fileExists(
            atPath: iosRoot.appendingPathComponent(relativePath).path
        )
    }

    private static func source(_ relativePath: String) throws -> String {
        try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private static func combinedSwiftSource(under root: URL) throws -> String {
        try swiftFiles(under: root)
            .map { try String(contentsOf: $0, encoding: .utf8) }
            .joined(separator: "\n")
    }

    private static func swiftFiles(under root: URL) throws -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey]
        ) else {
            return []
        }
        return enumerator.compactMap { item in
            guard let url = item as? URL,
                  url.pathExtension == "swift",
                  (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile)
                    == true else {
                return nil
            }
            return url
        }
        .sorted { $0.path < $1.path }
    }
}
