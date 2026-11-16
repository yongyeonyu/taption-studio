import Foundation
import Testing
@testable import Taption

/// Mechanical checks for the Phase 1 architecture boundary.
///
/// The Core Engine library is intentionally UI-free, and app/UI code must reach it through
/// the Core/Engine adapters. Keeping this as a source check makes an accidental
/// direct import fail before a feature store grows a presentation dependency.
struct TaptionArchitectureBoundaryTests {
    private static let packageForbiddenImportDirectives = Set([
        "import UIKit",
        "import SwiftUI",
        "import AppKit",
        "import AVFoundation",
        "import CoreMedia",
        "import Taption",
        "@testable import Taption"
    ])

    /// Explicit app seams approved by CODEMAP to consume packaged interaction,
    /// presentation, diagnostics and speech policies directly. New paths must
    /// still enter through Core/Engine or be added deliberately to this list.
    private static let approvedDirectEngineSeams = Set([
        "Core/Common/Diagnostics/UISurfaceVisibilityCheck.swift",
        "Core/Common/Help/HelpContent.swift",
        "Core/Release/Speech/FluidAudioSpeakerDiarizer.swift",
        "Core/Release/Speech/SpeakerDiarization.swift",
        "Core/Release/Export/NLEClipTransitionFCPXMLCodec.swift",
        "Core/Release/Media/NLEMultisourceTransitionRenderPlan.swift",
        // These are documented app conversion/materialization seams for the
        // immutable NLE render and project-cache products.
        "Core/Release/Media/NLETransitionVideoCompositor.swift",
        "UI/Release/ContentViewModel+CloseRestore.swift",
        "UI/Release/ContentViewModel+ExportThirdParty.swift",
        "UI/Release/ContentViewModel+NLEClipEditProjectCache.swift",
        "UI/Release/ContentViewModel+NLECommandPlanner.swift",
        "UI/Common/SharedEditorBottomMenuViews.swift",
        "UI/Common/SharedEditorBottomMenuSTTViews.swift",
        "UI/Common/SharedEditorBottomMenuTransportViews.swift",
        "UI/Release/Features/ClipTransition/NLEClipTransitionCoordinator.swift",
        "UI/Release/ContentViewModel+SpeakerDiarization.swift",
        "UI/Release/EditorCanvasView+Popups.swift",
        "UI/Release/TimelineTrackpadTouchPolicies.swift",
        "UI/Release/TimelineTrackpadTouchSurface.swift",
        "UI/Release/TimelineTrackpadView.swift",
        "UI/Release/TimelineTrackHostView.swift",
        "UI/Release/TimelineClipSurfaceHostView.swift",
        "UI/Release/TimelinePinchSurfaceCoordinator.swift",
        "UI/Release/TimelineRetainedContentHost.swift",
        "UI/Release/TimelineRetainedLaneFrameSyncLedger.swift",
        "UI/Release/TimelineSegmentSurfaceHostView.swift",
        "UI/Release/TimelineSegmentSurfaceHostUIView+SegmentNode.swift",
        "UI/Release/TimelineSegmentSurfaceHostUIView+DensityStripNode.swift",
        "UI/Release/TimelineWaveformGPUScene.swift",
        "UI/Release/TimelineWaveformGPUScene+PresentedFrameTelemetry.swift",
        "UI/Release/TimelineWaveformGPUScene+SurfaceState.swift",
        "UI/Release/TimelineWaveformGPUScene+HostView.swift",
        "UI/Release/TrackpadSpecialTouchAreaView.swift",
        "UI/Release/TrackpadShuttleController.swift",
        "UI/Release/VideoPlayerPanelView.swift",
        "UI/Release/VideoTimelinePopupViews.swift",
        "UX/Common/EditorChromePalette.swift",
        "UX/Release/BottomMenuPresentation.swift",
        "UX/Release/HomeRecentProjectTrackpadRoutingPolicy.swift",
        "UX/Release/SubtitleSegmentInteraction/SubtitleOverwriteSweepResolver.swift",
        "UX/Release/SubtitleSegmentInteraction/SubtitleSegmentUXController.swift",
        "UX/Release/SubtitleSegmentInteraction/SubtitleSegmentUXPresentationDelta.swift",
        "UX/Release/SubtitleSegmentInteraction/SubtitleSegmentUXSession.swift",
        "UX/Release/SubtitleSplitTrackpadHandleRoutingPolicy.swift",
        "UX/Release/TimelineTrackpadDotPattern.swift",
        "UX/Release/TimelineTrackpadGesturePolicy.swift",
        "UX/Release/TimelineTrackpadSurfaceLayout.swift",
        "UX/Release/TouchWidgetPopupRouting.swift",
        "UX/Release/TouchWidgetTrackpadPresentationPolicy.swift",
        "UX/Release/TrackpadFrameDetentPolicy.swift",
        "UX/Release/TrackpadShuttleAudioPolicy.swift",
        "UX/Release/TrackpadShuttleGesturePolicy.swift",
        "UX/Release/VideoFrameJumpTrackpadRoutingPolicy.swift"
    ])

    /// Existing direct consumers that predate the packaged touch-widget seam.
    /// Keeping them separate freezes that debt without describing it as an
    /// approved boundary or allowing any new path to appear unnoticed.
    private static let legacyDirectEngineConsumers = Set([
        "ContentView.swift",
        "Core/Common/Help/HelpGesturePracticeClassifier.swift",
        "Core/Common/Help/HelpGestureSpecCatalog.swift",
        "Core/Release/BatchCaptionQueue/BatchCaptionQueueExecutionPolicy.swift",
        "Core/Release/BatchCaptionQueue/BatchCaptionQueueFailureDetail.swift",
        "Core/Release/BatchCaptionQueue/BatchCaptionQueueJob.swift",
        "Core/Release/BatchCaptionQueue/BatchCaptionQueueSnapshotPolicy.swift",
        "Core/Release/BatchCaptionQueue/BatchCaptionQueueSubtitleRegeneration.swift",
        "Core/Release/Export/BackgroundBurnedExportJobStore.swift",
        "UI/Release/ContentViewModel+BackgroundBurnedExport.swift",
        // PKG015F504 B2a: the .finalier save path encodes NLEClipID /
        // NLEClipReorder / NLETimelineUnsavedChanges package values directly.
        "UI/Release/ContentViewModel+FCPXMLSave.swift",
        "UI/Release/ContentViewModel+FinalierMediaRelink.swift",
        "UI/Release/Features/BackgroundBurnedExport/BackgroundBurnedExportRuntime.swift",
        "UI/Release/Features/BatchCaptionQueue/BatchCaptionQueueCoordinator.swift",
        "UI/Release/Features/BatchCaptionQueue/BatchCaptionQueuePanelLayout.swift",
        "UI/Release/Features/BatchCaptionQueue/BatchCaptionQueuePanelView.swift",
        "UI/Release/Features/BatchCaptionQueue/BatchCaptionQueueProcessingAdapter.swift",
        "UI/Release/Features/BatchCaptionQueue/BatchCaptionQueueRunCoordinator.swift",
        "UI/Release/Features/BatchCaptionQueue/BatchCaptionQueueStatusLogView.swift",
        "UI/Release/Features/BatchCaptionQueue/CollectionCutExportCoordinator.swift",
        "UI/Release/Features/BatchCaptionQueue/CollectionQueueOutputCoordinator.swift",
        "UI/Release/VideoTimelinePanels.swift",
        "UX/Release/HelpStartStateBuilder.swift",
        "Core/Common/Project/SubtitleAutosaveBackupStore.swift",
        "Core/Common/Project/FinalierProjectDocuments.swift",
        "Core/Common/Project/TaptionFinalierProjectState.swift",
        "Core/Release/Export/FinalCutProjectExport.swift",
        "Core/Release/Export/FinalCutProjectImport+AppModel.swift",
        "Core/Release/Export/FinalCutProjectImport.swift",
        "Core/Release/Media/NLEMultisourceCompositionBuilder.swift",
        "UI/Release/ContentViewModel+FCPXMLProjectApply.swift",
        "UI/Release/ContentViewModel+FCPXMLProjectOpen.swift",
        "UI/Release/ContentViewModel+FinalCutBundleExport.swift",
        "UI/Release/ContentViewModel+LumaFusionProjectOpen.swift",
        "UI/Release/ContentViewModel+NLEClipReorderMode.swift",
        "UI/Release/ContentViewModel+NLEClipSplitting.swift",
        "UI/Release/ContentViewModel+NLEClipTransition.swift",
        "UI/Release/ContentViewModel+NLECompositionRebuild.swift",
        "UI/Release/ContentViewModel+NLEMediaIdentity.swift",
        "UI/Release/ContentViewModel+NLEMulticlip.swift",
        "UI/Release/ContentViewModel+NLERuntimeMedia.swift",
        "UI/Release/ContentViewModel+NLETimelineEditing.swift",
        "UI/Release/ContentViewModel+PlaybackTimeline.swift",
        "UI/Release/ContentViewModel.swift",
        "UI/Release/ContentViewModel+SessionTypes.swift",
        "UI/Release/ContentViewModelSupport.swift",
        "UI/Release/EditorCanvasView.swift",
        "UI/Release/EditorCanvasView+PlayheadEditCommands.swift",
        "UI/Release/EditorCanvasView+TimelineContextFactory.swift",
        "UI/Release/EditorCloseRestorePoint.swift",
        "UI/Release/Features/ClipTransition/ClipTransitionEditor.swift",
        "UI/Release/NLEClipStripView.swift",
        "UI/Release/SegmentTimelineDenseRenderingPolicy.swift",
        "UI/Release/SubtitleGlobalCanvasView.swift",
        "UI/Release/SubtitleFrameTrackView.swift",
        "UI/Release/SubtitleFrameTrackSupport.swift",
        "UI/Release/SubtitleFrameTrackView+Interaction.swift",
        "UI/Release/TimelineContexts.swift",
        "UI/Release/TimelineViewportCanvas.swift",
        "UI/Release/WaveformPanelView.swift",
        "UX/Release/SubtitleEditHistory.swift",
        "UX/Release/SubtitleGlobalCanvasSnapshot.swift",
        "UX/Release/VideoCanvasCenterSnapPolicy.swift",
        "test/BetaDeviceTestRunner+NLEAssertions.swift",
        "test/BetaDeviceTestRunner+SpeakerDiarization.swift"
    ])

    @Test("TaptionCoreEngine library stays UI and app free")
    func packageSourcesHaveNoPresentationOrAppImports() throws {
        let packageRoot = Self.iosRootURL
            .appendingPathComponent("Packages/TaptionCoreEngine/Sources/TaptionCoreEngine")
        let files = try Self.swiftFiles(under: packageRoot)

        #expect(!files.isEmpty, "TaptionCoreEngine library source is missing or empty")

        var violations: [String] = []
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            let imports = source.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter(Self.packageForbiddenImportDirectives.contains)
            for importDirective in imports {
                violations.append("\(file.lastPathComponent): \(importDirective)")
            }
        }

        #expect(
            violations.isEmpty,
            "TaptionCoreEngine must remain UI/app free: \(violations.joined(separator: ", "))"
        )
    }

    @Test("app reaches TaptionCoreEngine through Core/Engine adapters")
    func appSourcesDoNotBypassEngineAdapters() throws {
        let appRoot = Self.iosRootURL.appendingPathComponent("Taption")
        let engineRoot = appRoot.appendingPathComponent("Core/Engine")
            .standardizedFileURL.path + "/"
        let sourceFiles = try Self.swiftFiles(under: appRoot)

        var bypasses: [String] = []
        for file in sourceFiles
        where !file.standardizedFileURL.path.hasPrefix(engineRoot) {
            let source = try String(contentsOf: file, encoding: .utf8)
            let relativePath = file.standardizedFileURL.path
                .replacingOccurrences(
                    of: appRoot.standardizedFileURL.path + "/",
                    with: ""
            )
            if (source.contains("import TaptionCoreEngine") || source.contains("TaptionCoreEngine."))
                && !Self.approvedDirectEngineSeams.contains(relativePath)
                && !Self.legacyDirectEngineConsumers.contains(relativePath) {
                bypasses.append(relativePath)
            }
        }

        #expect(
            bypasses.isEmpty,
            "Only Core/Engine adapters or approved app seams may reference TaptionCoreEngine: \(bypasses.joined(separator: ", "))"
        )
    }

    @Test("local package target has no hidden source dependency")
    func packageManifestKeepsEngineTargetDependencyFree() throws {
        let manifestURL = Self.iosRootURL
            .appendingPathComponent("Packages/TaptionCoreEngine/Package.swift")
        let manifest = try String(contentsOf: manifestURL, encoding: .utf8)

        #expect(manifest.contains("name: \"TaptionCoreEngine\""))
        #expect(manifest.contains(".library(name: \"TaptionCoreEngine\""))
        #expect(
            !manifest.contains("dependencies: [\"Taption\"]"),
            "The engine package must not depend on the app target"
        )
        #expect(
            !manifest.contains("dependencies: [\"SwiftUI\"]"),
            "The engine package must not depend on a UI target"
        )
    }

    @Test("clip edit reaches its package policy through the NLE adapter")
    func clipReorderUsesTheEngineAdapter() throws {
        let adapter = try String(
            contentsOf: Self.iosRootURL.appendingPathComponent(
                "Taption/Core/Engine/NLE/NLEClipReorderModeEngineAdapter.swift"
            ),
            encoding: .utf8
        )
        let coordinator = try String(
            contentsOf: Self.iosRootURL.appendingPathComponent(
                "Taption/UI/Release/Features/ClipReorderMode/ClipReorderModeCoordinator.swift"
            ),
            encoding: .utf8
        )

        #expect(adapter.contains("import TaptionCoreEngine"))
        #expect(adapter.contains("NLEClipEditSessionPolicy.begin("))
        #expect(adapter.contains("NLEClipEditSessionPolicy.select("))
        #expect(adapter.contains("NLEClipEditSessionPolicy.stageDelete("))
        #expect(!coordinator.contains("import TaptionCoreEngine"))
        #expect(coordinator.contains("NLEClipEditSessionEngineAdapter"))
    }

    @Test("full engine binary distribution stays separate from app integration")
    func binaryDistributionBuildsFrozenPublicContractWithoutRewiringApp() throws {
        let distributionScriptURL = Self.iosRootURL
            .appendingPathComponent("Scripts/build_taption_core_engine_xcframework.sh")
        let binaryConsumerURL = Self.iosRootURL
            .appendingPathComponent(
                "Packages/TaptionCoreEngine/Tests/TaptionCoreEngineBinaryConsumer/TaptionCoreEngineBinaryConsumer.swift"
            )
        let projectURL = Self.iosRootURL.appendingPathComponent("taption.xcodeproj/project.pbxproj")

        let distributionScript = try String(contentsOf: distributionScriptURL, encoding: .utf8)
        let binaryConsumer = try String(contentsOf: binaryConsumerURL, encoding: .utf8)
        let project = try String(contentsOf: projectURL, encoding: .utf8)

        #expect(distributionScript.contains("xcodebuild -create-xcframework"))
        #expect(distributionScript.contains("arm64-apple-ios18.0"))
        #expect(distributionScript.contains("arm64-apple-ios18.0-simulator"))
        #expect(distributionScript.contains("-enable-library-evolution"))
        #expect(distributionScript.contains("TaptionCoreEngineBinaryConsumer.swift"))
        #expect(
            distributionScript.contains(
                "diff --quiet \"$CONTRACT_TAG\""
            ),
            "a frozen contract tag must not label different engine source"
        )
        #expect(
            distributionScript.contains(
                "ls-files --others -- \"$SOURCE_ROOT_RELATIVE\""
            ),
            "ignored or untracked engine source must not enter a frozen binary"
        )
        #expect(
            distributionScript.contains(
                "TaptionWaveformRuntimeCompatibility.swift"
            ),
            "the monolithic full-engine binary must omit package-only aliases"
        )
        #expect(binaryConsumer.contains("import TaptionCoreEngine"))
        #expect(!binaryConsumer.contains("@testable import TaptionCoreEngine"))
        #expect(project.contains("relativePath = Packages/TaptionCoreEngine;"))
        #expect(!project.contains("TaptionCoreEngine.xcframework"))
    }

    private static var iosRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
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
