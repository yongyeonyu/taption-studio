import Foundation
import Testing
@testable import Taption

/// Mechanical enforcement of the C-1 engine boundary.
///
/// `Taption/Core/Engine` is the UI-free timeline core. A UIKit/SwiftUI import
/// anywhere inside it means presentation state leaked back into the engine, so
/// this suite scans the sources directly instead of trusting review.
struct TaptionEngineImportBoundaryTests {
    private static let forbiddenImportTokens = [
        "import UIKit",
        "import SwiftUI",
        "import AppKit",
        "canImport(UIKit)",
        "canImport(SwiftUI)",
        "canImport(AppKit)"
    ]

    @Test func engineLayersExistAndAreNonEmpty() throws {
        for layer in EngineVersion.layers {
            let files = try Self.engineSwiftFiles(inLayer: layer)
            #expect(!files.isEmpty, "Engine layer is missing or empty: \(layer)")
        }
    }

    @Test func engineSourcesNeverImportUIKitOrSwiftUI() throws {
        var scannedFileCount = 0
        var violations: [String] = []

        for url in try Self.allEngineSwiftFiles() {
            scannedFileCount += 1
            let source = try String(contentsOf: url, encoding: .utf8)
            for token in Self.forbiddenImportTokens where source.contains(token) {
                violations.append("\(url.lastPathComponent): \(token)")
            }
        }

        #expect(scannedFileCount > 0, "Engine scan found no Swift files")
        #expect(violations.isEmpty, "Engine imports a UI framework: \(violations.joined(separator: ", "))")
    }

    @Test func localCoreEnginePackageOwnsWaveformAndPlaybackKernels() throws {
        let manifest = try String(
            contentsOf: Self.coreEnginePackageRootURL.appendingPathComponent("Package.swift"),
            encoding: .utf8
        )
        let kernel = try String(
            contentsOf: Self.coreEnginePackageRootURL
                .appendingPathComponent("Sources/TaptionCoreEngine/Waveform/WaveformPeaks.swift"),
            encoding: .utf8
        )
        let persistenceKernel = try String(
            contentsOf: Self.coreEnginePackageRootURL
                .appendingPathComponent(
                    "Sources/TaptionCoreEngine/Waveform/WaveformPeakPersistenceCapPolicy.swift"
                ),
            encoding: .utf8
        )
        let playbackKernel = try String(
            contentsOf: Self.coreEnginePackageRootURL
                .appendingPathComponent(
                    "Sources/TaptionCoreEngine/Playback/PlaybackRefreshRatePolicy.swift"
                ),
            encoding: .utf8
        )
        let bridge = try Self.sourceFile("Taption/Core/Engine/Waveform/WaveformPeaks.swift")
        let persistenceBridge = try Self.sourceFile(
            "Taption/Core/Engine/Waveform/WaveformPeakPersistenceCapPolicy.swift"
        )
        let playbackBridge = try Self.sourceFile(
            "Taption/Core/Engine/Frame/PlaybackRefreshClock.swift"
        )

        #expect(manifest.contains("name: \"TaptionCoreEngine\""))
        #expect(manifest.contains(".library(name: \"TaptionCoreEngine\""))
        for token in Self.forbiddenImportTokens {
            #expect(!kernel.contains(token), "Package kernel imports a UI framework: \(token)")
            #expect(!persistenceKernel.contains(token), "Package kernel imports a UI framework: \(token)")
            #expect(!playbackKernel.contains(token), "Package kernel imports a UI framework: \(token)")
        }
        #expect(bridge.contains("import TaptionCoreEngine"))
        #expect(bridge.contains("TaptionCoreEngine.WaveformPeaks.downsample"))
        #expect(bridge.contains("TaptionCoreEngine.WaveformPeaks.normalize"))
        #expect(bridge.contains("TaptionCoreEngine.WaveformPeaks.displayDownsample"))
        #expect(
            persistenceBridge.contains(
                "TaptionCoreEngine.WaveformPeakPersistenceCapPolicy.persistedPeakBytes"
            )
        )
        #expect(playbackBridge.contains("import TaptionCoreEngine"))
        #expect(playbackBridge.contains("PlaybackRefreshRatePolicy.normalizedDisplayFPS"))
        #expect(playbackBridge.contains("PlaybackRefreshRatePolicy.preferredFrameRateMinimum"))
        #expect(playbackBridge.contains("PlaybackRefreshRatePolicy.observerFPS"))
    }

    @Test func localCoreEnginePackageOwnsFrameIndexBudgetAndCacheKernels() throws {
        let packageSources = [
            "Sources/TaptionCoreEngine/Frame/FrameTimeQuantizer.swift",
            "Sources/TaptionCoreEngine/Frame/PackagedTimelineFrameXTransform.swift",
            "Sources/TaptionCoreEngine/Frame/TimelineIntervalIndex.swift",
            "Sources/TaptionCoreEngine/Performance/InteractionFrameBudgetPolicy.swift",
            "Sources/TaptionCoreEngine/Performance/AdaptiveCacheByteAllocationPolicy.swift"
        ]
        for relativePath in packageSources {
            let source = try String(
                contentsOf: Self.coreEnginePackageRootURL.appendingPathComponent(relativePath),
                encoding: .utf8
            )
            for token in Self.forbiddenImportTokens + [
                "import AVFoundation",
                "import CoreMedia",
                "import Taption"
            ] {
                #expect(!source.contains(token), "Package kernel imports forbidden dependency: \(relativePath): \(token)")
            }
        }

        let frameAdapter = try Self.sourceFile(
            "Taption/Core/Engine/Frame/FrameTimeQuantizer.swift"
        )
        let subtitleTrackView = try Self.sourceFile(
            "Taption/UI/Release/SubtitleFrameTrackView.swift"
        )
        let subtitleTrackSupport = try Self.sourceFile(
            "Taption/UI/Release/SubtitleFrameTrackSupport.swift"
        )
        let subtitleTrackInteraction = try Self.sourceFile(
            "Taption/UI/Release/SubtitleFrameTrackView+Interaction.swift"
        )
        let intervalAdapter = try Self.sourceFile(
            "Taption/Core/Engine/Frame/TimelineIntervalIndex.swift"
        )
        let budgetAdapter = try Self.sourceFile(
            "Taption/Core/Engine/Policy/InteractionFrameBudgetPolicy.swift"
        )
        let cacheAdapter = try Self.sourceFile(
            "Taption/Core/Engine/Policy/AdaptiveCacheByteAllocationPolicy.swift"
        )

        #expect(frameAdapter.contains("TaptionCoreEngine.FrameTimeQuantizer.rate"))
        #expect(frameAdapter.contains("TaptionCoreEngine.FrameTimeQuantizer.frame"))
        #expect(
            subtitleTrackView.contains(
                "TaptionCoreEngine.FrameTimeQuantizer.frame"
            )
        )
        #expect(
            subtitleTrackView.contains(
                "TaptionCoreEngine.PackagedTimelineFrameXTransform"
            )
        )
        #expect(
            subtitleTrackSupport.contains(
                "TaptionCoreEngine.FrameTimeQuantizer.normalizeFPS"
            )
        )
        #expect(
            subtitleTrackSupport.contains(
                "TaptionCoreEngine.PackagedTimelineFrameXTransform"
            )
        )
        #expect(
            subtitleTrackInteraction.contains(
                "TaptionCoreEngine.FrameTimeQuantizer.frame"
            )
        )
        for source in [
            subtitleTrackView,
            subtitleTrackSupport,
            subtitleTrackInteraction
        ] {
            #expect(!source.contains("FrameClockSync."))
        }
        #expect(intervalAdapter.contains("TaptionCoreEngine.TimelineIntervalIndex"))
        #expect(budgetAdapter.contains("TaptionCoreEngine.InteractionFrameBudgetPolicy"))
        #expect(cacheAdapter.contains("TaptionCoreEngine.AdaptiveCacheByteAllocationPolicy"))
        #expect(cacheAdapter.contains("AdaptiveResourceGovernor.shared.currentBudget"))
    }

    @Test func localCoreEnginePackageOwnsNLEIndexAndSingleTrackEdits() throws {
        let packageSources = [
            "Sources/TaptionCoreEngine/NLE/NLETimelineClip.swift",
            "Sources/TaptionCoreEngine/NLE/NLETimelineIndex.swift",
            "Sources/TaptionCoreEngine/NLE/NLESingleVideoTrackEngine.swift"
        ]
        for relativePath in packageSources {
            let source = try String(
                contentsOf: Self.coreEnginePackageRootURL.appendingPathComponent(relativePath),
                encoding: .utf8
            )
            for token in Self.forbiddenImportTokens + [
                "import AVFoundation",
                "import CoreMedia",
                "import Taption",
                "AISSProjectMappedClip",
                "ContentViewModel"
            ] {
                #expect(
                    !source.contains(token),
                    "Package NLE kernel imports an app dependency: \(relativePath): \(token)"
                )
            }
        }

        let adapter = try Self.sourceFile(
            "Taption/Core/Engine/NLE/NLESingleVideoTrackEngineAdapter.swift"
        )
        let compatibilityEditor = try Self.sourceFile(
            "Taption/Core/Common/Project/NLESingleVideoTrackEditor.swift"
        )
        let planner = try Self.sourceFile(
            "Taption/Core/Common/Project/NLEMulticlipTimelinePlanner.swift"
        )

        #expect(adapter.contains("import TaptionCoreEngine"))
        #expect(adapter.contains("NLESingleVideoTrackEngine.apply"))
        #expect(adapter.contains("NLETimelineIndex(clips:"))
        #expect(compatibilityEditor.contains("NLESingleVideoTrackEngineAdapter.apply"))
        #expect(planner.contains("private let packageAdapter: NLETimelineIndexAdapter"))

        let appSources = try Self.swiftFiles(
            under: Self.iosRootURL.appendingPathComponent("Taption")
        )
        var packagedEditCallers: [String] = []
        var packagedIndexCallers: [String] = []
        for file in appSources {
            let source = try String(contentsOf: file, encoding: .utf8)
            // Resolve both sides: a checkout under /tmp enumerates as
            // /private/tmp, which left a "/private" prefix on every path.
            let relativePath = file.resolvingSymlinksInPath().path.replacingOccurrences(
                of: Self.iosRootURL.appendingPathComponent("Taption")
                    .resolvingSymlinksInPath().path + "/",
                with: ""
            )
            if source.contains("NLESingleVideoTrackEngine.apply") {
                packagedEditCallers.append(relativePath)
            }
            if source.contains("NLETimelineIndex(clips:") {
                packagedIndexCallers.append(relativePath)
            }
        }
        #expect(packagedEditCallers == [
            "Core/Engine/NLE/NLESingleVideoTrackEngineAdapter.swift"
        ])
        #expect(packagedIndexCallers == [
            "Core/Engine/NLE/NLESingleVideoTrackEngineAdapter.swift"
        ])
    }

    @Test func localCoreEnginePackageOwnsSubtitleEditingCalculationsBehindRawFrames() throws {
        let packageSources = [
            "Sources/TaptionCoreEngine/SubtitleEditing/SubtitleRippleTimingPolicy.swift",
            "Sources/TaptionCoreEngine/SubtitleEditing/SubtitleDragFrameSmoother.swift",
            "Sources/TaptionCoreEngine/SubtitleEditing/SubtitleFrameSnapping.swift"
        ]
        for relativePath in packageSources {
            let source = try String(
                contentsOf: Self.coreEnginePackageRootURL.appendingPathComponent(relativePath),
                encoding: .utf8
            )
            for token in Self.forbiddenImportTokens + [
                "import AVFoundation",
                "import CoreMedia",
                "import Taption",
                "SubtitleSegment",
                "WaveformSpeechRange",
                "AISSProject"
            ] {
                #expect(
                    !source.contains(token),
                    "Package subtitle kernel imports app dependency: \(relativePath): \(token)"
                )
            }
        }

        let rippleAdapter = try Self.sourceFile(
            "Taption/Core/Engine/Policy/SubtitleRippleTimingPolicy.swift"
        )
        let smootherAdapter = try Self.sourceFile(
            "Taption/Core/Engine/Sync/SubtitleDragFrameSmoothing.swift"
        )
        let snapAdapter = try Self.sourceFile(
            "Taption/Core/Engine/Policy/SubtitleBoundarySnapping.swift"
        )

        #expect(rippleAdapter.contains("TaptionCoreEngine.SubtitleRippleTimingPolicy.move"))
        #expect(smootherAdapter.contains("TaptionCoreEngine.SubtitleDragFrameSmoother"))
        #expect(snapAdapter.contains("SubtitleSnapFrameCandidateProtocol"))
        #expect(snapAdapter.contains("TaptionCoreEngine.SubtitleFrameSnapping.resolve"))
        #expect(snapAdapter.contains(".deduplicatedCandidateOffsets(candidates)"))
    }

    /// The static-raster carry-over decision is package-owned arithmetic; only
    /// the `@MainActor` store that holds the images stays in the app.
    @Test func localCoreEnginePackageOwnsStaticSurfaceCarryOverArithmetic() throws {
        let policySource = try String(
            contentsOf: Self.coreEnginePackageRootURL.appendingPathComponent(
                "Sources/TaptionCoreEngine/Performance/SubtitleTimelineStaticSurfaceCarryOverPolicy.swift"
            ),
            encoding: .utf8
        )
        for token in Self.forbiddenImportTokens + [
            "import AVFoundation",
            "import CoreMedia",
            "import Taption",
            "@MainActor",
            "CGImage",
            "SubtitleSegment"
        ] {
            #expect(
                !policySource.contains(token),
                "Package carry-over kernel imports forbidden dependency: \(token)"
            )
        }

        let carryOverAdapter = try Self.sourceFile(
            "Taption/Core/Engine/Presentation/SubtitleTimelineStaticSurfaceCarryOver.swift"
        )

        #expect(
            carryOverAdapter.contains(
                "TaptionCoreEngine.SubtitleTimelineStaticSurfaceCarryOverPolicy.adopts"
            )
        )
        #expect(
            carryOverAdapter.contains(".carryOverByteBudget(roleByteLimit: roleByteLimit)")
        )
        #expect(
            carryOverAdapter.contains(
                "TaptionCoreEngine.SubtitleTimelineStaticSurfaceCarryOverPolicy.stores"
            )
        )
        // The store, its byte accounting and the Release-only explicit `deinit`
        // stay in the app.
        #expect(carryOverAdapter.contains("@MainActor"))
        #expect(carryOverAdapter.contains("final class SubtitleTimelineStaticSurfaceCarryOverStore"))
        #expect(carryOverAdapter.contains("deinit {"))
    }

    /// Engine contract `01.07.00`: the retained waveform page decision layer
    /// and exact synchronous presentation placement.
    ///
    /// Owner item ("웨이브폼 오류가 계속 발생하는데 별도 함수로 빼서 패키지로 묶고
    /// 호출하는 함수 확인해서 최적화 해줘"). The page placement existed twice —
    /// once for the rasterized pixel window, once for the retained content
    /// layer's clip — and the coverage / reuse / hand-off decisions lived inside
    /// UIKit files. This pins that all four now resolve through ONE package
    /// owner, so the two lanes cannot place the same page differently.
    @Test func localCoreEnginePackageOwnsTheRetainedWaveformPageDecisions() throws {
        let relativePath =
            "Sources/TaptionCoreEngine/Waveform/WaveformRetainedPagePlan.swift"
        let source = try String(
            contentsOf: Self.coreEnginePackageRootURL
                .appendingPathComponent(relativePath),
            encoding: .utf8
        )
        for token in Self.forbiddenImportTokens + [
            "import AVFoundation",
            "import CoreMedia",
            "import QuartzCore",
            "import Metal",
            "import Taption",
            "CAMetalLayer",
            "NSLock",
            ".shared"
        ] {
            #expect(
                !source.contains(token),
                "Package page plan imports forbidden dependency: \(token)"
            )
        }
        for symbol in [
            "public static func residentWindow",
            "public static func canReuseWindow",
            "public static func uncoveredViewportRatio",
            "public static func presentsCurrentGeometry",
            "public static func staleContentTransform",
            "public static func exactPresentation",
            "public static func clampedResidentViewportCount",
            "public static func symmetricTrailingViewportCount"
        ] {
            #expect(source.contains(symbol), "Missing package surface: \(symbol)")
        }

        let pixelWindowAdapter = try Self.sourceFile(
            "Taption/Core/Engine/Waveform/WaveformRetainedRenderWindowPolicy.swift"
        )
        let capacityAdapter = try Self.sourceFile(
            "Taption/Core/Engine/Policy/AdaptiveRetainedPageCapacityPolicy.swift"
        )
        let layerAdapter = try Self.sourceFile(
            "Taption/UI/Release/TimelineRetainedContentHost.swift"
        )
        let sceneAdapter = try Self.sourceFile(
            "Taption/UI/Release/TimelineWaveformGPUScene.swift"
        )

        #expect(pixelWindowAdapter.contains("WaveformRetainedPagePlan.residentWindow"))
        #expect(pixelWindowAdapter.contains("WaveformRetainedPagePlan.canReuseWindow"))
        #expect(
            capacityAdapter.contains(
                "WaveformRetainedPagePlan.clampedResidentViewportCount"
            )
        )
        #expect(
            capacityAdapter.contains(
                "WaveformRetainedPagePlan.symmetricTrailingViewportCount"
            )
        )
        // The retained content layer must resolve the same page as the pixel
        // window instead of keeping its own copy of the placement, and must
        // place a page presented under a newer geometry from the same owner
        // rather than re-deriving a second frame↔X mapping in UIKit.
        #expect(layerAdapter.contains("WaveformRetainedPagePlan.residentWindow"))
        #expect(
            layerAdapter.contains(
                "WaveformRetainedPagePlan.staleContentTransform"
            )
        )
        #expect(
            sceneAdapter.contains("WaveformRetainedPagePlan.uncoveredViewportRatio")
        )
        #expect(
            sceneAdapter.contains("WaveformRetainedPagePlan.presentsCurrentGeometry")
        )
    }

    /// Engine contract `01.04.00`: the build-36 policy wave. Each of these was
    /// a pure `(inputs) -> decision` owner that happened to be declared next to
    /// a UIKit/SwiftUI view, a lock or a singleton. The computation moved into
    /// the package; the app keeps a source-compatible seam that owns only the
    /// impure half (recognizers, stores, palette roles, log encoding).
    @Test func localCoreEnginePackageOwnsTheBuild36PolicyWave() throws {
        let packageSources = [
            "Sources/TaptionCoreEngine/Waveform/WaveformRetainedPageSettleHoldRule.swift",
            "Sources/TaptionCoreEngine/Waveform/WaveformRasterSafeWindowPolicy.swift",
            "Sources/TaptionCoreEngine/Interaction/TrackpadFrameDetentMetrics.swift",
            "Sources/TaptionCoreEngine/Interaction/TouchWidgetTrackpadBehavior.swift",
            "Sources/TaptionCoreEngine/Interaction/TouchWidgetTrackpadGesturePolicy.swift",
            "Sources/TaptionCoreEngine/Interaction/TouchWidgetTrackpadInputPolicies.swift",
            "Sources/TaptionCoreEngine/Interaction/TouchWidgetTrackpadRuntimeState.swift",
            "Sources/TaptionCoreEngine/Interaction/TouchWidgetTrackpadRoutingPolicies.swift",
            "Sources/TaptionCoreEngine/Interaction/VideoSurfaceDragOwnershipGeometry.swift",
            "Sources/TaptionCoreEngine/Presentation/BottomMenuStatusStripPlacementPolicy.swift",
            "Sources/TaptionCoreEngine/Presentation/PencilInkColorMath.swift",
            "Sources/TaptionCoreEngine/Presentation/TimelineTrackpadSurfaceLayout.swift",
            "Sources/TaptionCoreEngine/Diagnostics/UISurfaceVisibilityCheckRule.swift",
            "Sources/TaptionCoreEngine/Speech/SpeakerDiarizationSeparationPolicy.swift"
        ]
        for relativePath in packageSources {
            let source = try String(
                contentsOf: Self.coreEnginePackageRootURL
                    .appendingPathComponent(relativePath),
                encoding: .utf8
            )
            for token in Self.forbiddenImportTokens + [
                "import AVFoundation",
                "import CoreMedia",
                "import QuartzCore",
                "import Taption",
                "UIGestureRecognizer",
                "UIScrollView",
                "UITouch",
                "CADisplayLink",
                "AVPlayer",
                "DispatchWorkItem",
                "Timer(",
                "HapticFeedbackProviding",
                "InteractionDiagnosticsLogger",
                "AutomationLogger",
                "NSLock",
                ".shared"
            ] {
                #expect(
                    !source.contains(token),
                    "Package policy imports forbidden dependency: \(relativePath): \(token)"
                )
            }
        }

        let settleHoldAdapter = try Self.sourceFile(
            "Taption/Core/Engine/Waveform/WaveformRetainedPageRefillDirectionPolicy.swift"
        )
        let rasterAdapter = try Self.sourceFile(
            "Taption/Core/Engine/Waveform/WaveformRetainedRenderWindowPolicy.swift"
        )
        let detentAdapter = try Self.sourceFile(
            "Taption/UX/Release/TrackpadFrameDetentPolicy.swift"
        )
        let splitAdapter = try Self.sourceFile(
            "Taption/UX/Release/SubtitleSplitTrackpadHandleRoutingPolicy.swift"
        )
        let frameJumpAdapter = try Self.sourceFile(
            "Taption/UX/Release/VideoFrameJumpTrackpadRoutingPolicy.swift"
        )
        let presentationAdapter = try Self.sourceFile(
            "Taption/UX/Release/TouchWidgetTrackpadPresentationPolicy.swift"
        )
        let stageAdapter = try Self.sourceFile(
            "Taption/UI/Release/VideoPlayerPanelView.swift"
        )
        let statusAdapter = try Self.sourceFile(
            "Taption/UX/Release/BottomMenuPresentation.swift"
        )
        let inkAdapter = try Self.sourceFile(
            "Taption/UX/Common/EditorChromePalette.swift"
        )
        let visibilityAdapter = try Self.sourceFile(
            "Taption/Core/Common/Diagnostics/UISurfaceVisibilityCheck.swift"
        )
        let diarizationAdapter = try Self.sourceFile(
            "Taption/Core/Release/Speech/SpeakerDiarization.swift"
        )
        let touchSurfaceAdapter = try Self.sourceFile(
            "Taption/UI/Release/TimelineTrackpadTouchSurface.swift"
        )
        let trackpadViewAdapter = try Self.sourceFile(
            "Taption/UI/Release/TimelineTrackpadView.swift"
        )
        let shuttleAdapter = try Self.sourceFile(
            "Taption/UI/Release/TrackpadShuttleController.swift"
        )
        let shuttleAudioAdapter = try Self.sourceFile(
            "Taption/UI/Release/TrackpadShuttleAudioPlayer.swift"
        )
        let dotPatternAdapter = try Self.sourceFile(
            "Taption/UX/Release/TimelineTrackpadDotPattern.swift"
        )
        let specialAreaAdapter = try Self.sourceFile(
            "Taption/UI/Release/TrackpadSpecialTouchAreaView.swift"
        )

        #expect(
            settleHoldAdapter.contains(
                "TaptionCoreEngine.WaveformRetainedPageSettleHoldRule.isHolding"
            )
        )
        #expect(rasterAdapter.contains("WaveformRasterSafeWindowPolicy.rasterSafeWindow"))
        #expect(rasterAdapter.contains("WaveformRasterSafeWindowPolicy.rasterSafeTiles"))
        #expect(detentAdapter.contains("TrackpadFrameDetentMetrics.steppedValue"))
        #expect(
            splitAdapter.contains(
                "TaptionCoreEngine.SubtitleSplitTrackpadHandleRouting.route"
            )
        )
        #expect(
            frameJumpAdapter.contains(
                "TaptionCoreEngine.VideoFrameJumpTrackpadRouting.targetFrame"
            )
        )
        #expect(
            presentationAdapter.contains(
                "TaptionCoreEngine.TouchWidgetTrackpadPresentationPolicy"
            )
        )
        #expect(
            stageAdapter.contains(
                "TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry.claimIndex"
            )
        )
        #expect(
            statusAdapter.contains("BottomMenuStatusStripPlacementPolicy.stripCenterY")
        )
        #expect(inkAdapter.contains("EditorThemeColorMath.contrastRatio"))
        #expect(
            visibilityAdapter.contains(
                "TaptionCoreEngine.UISurfaceVisibilityCheckRule.visibleExpected"
            )
        )
        #expect(
            diarizationAdapter.contains(
                "TaptionCoreEngine.SpeakerDiarizationSeparationPolicy"
            )
        )
        #expect(touchSurfaceAdapter.contains("TouchWidgetTrackpadTapSequenceState"))
        #expect(
            touchSurfaceAdapter.contains(
                "TouchWidgetTrackpadCancelledTapCandidatePolicy"
            )
        )
        #expect(
            touchSurfaceAdapter.contains("TouchWidgetTrackpadSystemDoubleTapPolicy")
        )
        #expect(touchSurfaceAdapter.contains("TouchWidgetTrackpadFastSearchTailState"))
        #expect(shuttleAdapter.contains("TouchWidgetTrackpadShuttleSession"))
        #expect(shuttleAdapter.contains("TouchWidgetTrackpadFrameDetentSession"))
        #expect(shuttleAdapter.contains("TouchWidgetTrackpadBoundarySession"))
        #expect(trackpadViewAdapter.contains("TouchWidgetTrackpadNavigationPolicy"))
        #expect(trackpadViewAdapter.contains("TouchWidgetTrackpadTouchGeometry"))
        #expect(dotPatternAdapter.contains("TouchWidgetTrackpadDotPatternGeometry"))
        #expect(
            specialAreaAdapter.contains(
                "typealias TrackpadScriptAction = TouchWidgetTrackpadControlAction"
            )
        )
        #expect(
            specialAreaAdapter.contains("TouchWidgetTrackpadVoiceSurfaceState.resolve")
        )

        // The impure halves must stay in the app.
        #expect(stageAdapter.contains("static let cancelsTouchesInView"))
        #expect(stageAdapter.contains("static func ownsTouchType("))
        #expect(stageAdapter.contains("static func stagePanMustBeRequiredToFail("))
        #expect(settleHoldAdapter.contains("final class WaveformRetainedPageSettleHold"))
        #expect(visibilityAdapter.contains("final class UISurfaceVisibilityCheckLedger"))
        #expect(inkAdapter.contains("static func components(_ color: Color)"))
        #expect(touchSurfaceAdapter.contains("UIGestureRecognizerDelegate"))
        #expect(touchSurfaceAdapter.contains("[UITouch: CGPoint]"))
        #expect(touchSurfaceAdapter.contains("DispatchWorkItem"))
        #expect(shuttleAdapter.contains("TimelineDragEdgeAutoScrollClock"))
        #expect(shuttleAdapter.contains("TrackpadShuttleAudioDriving"))
        #expect(shuttleAdapter.contains("HapticFeedbackProviding"))
        #expect(shuttleAudioAdapter.contains("import AVFoundation"))
        #expect(shuttleAudioAdapter.contains("AVPlayer"))
        #expect(trackpadViewAdapter.contains("@State"))
        #expect(trackpadViewAdapter.contains("InteractionDiagnosticsLogger.shared"))
        #expect(dotPatternAdapter.contains("CGPath"))
        #expect(dotPatternAdapter.contains("DotPatternCache.shared"))
        #expect(specialAreaAdapter.contains("InteractionDiagnosticsLogger.shared"))
    }

    @Test func engineFolderIsTheOnlyDeclarationSiteForItsAnchorTypes() throws {
        let anchors: [String: [String]] = [
            "Frame": [
                "FrameClockSync.swift",
                "FrameTimeQuantizer.swift",
                "PlaybackRefreshClock.swift",
                "AudioVideoAbsoluteFrameMapper.swift"
            ],
            "Presentation": [
                "TimelineScenePresentation.swift",
                "TimelineSegmentSurfacePlan.swift",
                "TimelineLiveSurfacePresentationPolicy.swift",
                "SegmentTimelineStaticSurfaceRebuildPolicy.swift"
            ],
            "Policy": [
                "FixedCenterPlayheadScrollPolicy.swift",
                "SubtitleBoundarySnapping.swift",
                "TimelineScrubPlayheadRoutePolicy.swift"
            ],
            "Waveform": [
                "WaveformPeaks.swift",
                "NLEWaveformSourcePeakStore.swift",
                "WaveformVisibleRegionLayout.swift"
            ],
            "Sync": [
                "PlaybackSubtitleSync.swift",
                "TimelinePlayerSync.swift",
                "PlaybackSelectionSyncFramePolicy.swift"
            ]
        ]

        for (layer, expectedFiles) in anchors {
            let names = Set(try Self.engineSwiftFiles(inLayer: layer).map(\.lastPathComponent))
            for expected in expectedFiles {
                #expect(names.contains(expected), "Engine layer \(layer) lost anchor file \(expected)")
            }
        }
    }

    /// The C-1 remainder: policy sources that stayed under `Taption/UX` when the
    /// first 61-file move ran because another track owned them. They now live in
    /// `Core/Engine/Policy`, and a file with the same name must not reappear
    /// anywhere else under `Taption/` — a duplicate would silently re-fork the
    /// policy the editor reads.
    @Test func c1RemainderPoliciesLiveOnlyInsideTheEnginePolicyLayer() throws {
        let policyNames = Self.c1RemainderPolicyFileNames
        let engineNames = Set(try Self.engineSwiftFiles(inLayer: "Policy").map(\.lastPathComponent))
        for name in policyNames {
            #expect(engineNames.contains(name), "Engine Policy layer is missing C-1 remainder file \(name)")
        }

        let appRoot = Self.iosRootURL.appendingPathComponent("Taption")
        let engineRootPath = Self.engineRootURL.standardizedFileURL.path
        var strays: [String] = []
        for url in try Self.swiftFiles(under: appRoot)
        where policyNames.contains(url.lastPathComponent)
            && !url.standardizedFileURL.path.hasPrefix(engineRootPath) {
            strays.append(url.path)
        }
        #expect(strays.isEmpty, "C-1 remainder policy declared outside the engine: \(strays.joined(separator: ", "))")
    }

    @Test func platformDisplaySeamKeepsUIKitOutsideTheEngine() throws {
        let engineSource = try Self.sourceFile(
            "Taption/Core/Engine/Frame/PlaybackRefreshClock.swift"
        )
        let platformSource = try Self.sourceFile(
            "Taption/UX/Release/PlaybackRefreshClock+PlatformDisplay.swift"
        )

        #expect(engineSource.contains("protocol PlaybackDisplayRefreshRateSource"))
        // The engine may name `UIScreen` in prose, but must never read it.
        #expect(!engineSource.contains("UIScreen.main"))
        for token in Self.forbiddenImportTokens {
            #expect(!engineSource.contains(token))
        }
        #expect(platformSource.contains("UIScreen.main.maximumFramesPerSecond"))
        #expect(platformSource.contains(": PlaybackDisplayRefreshRateSource"))
    }

    @Test func platformSeamKeepsTheExactPreSplitNormalization() {
        // The seam only supplies the raw device maximum; normalization stays in
        // the engine, so a source value is clamped exactly as the pre-split
        // `displayFPSForDeviceMaximum(UIScreen.main.maximumFramesPerSecond)` was.
        let source = FixedDisplayRefreshRateSource(framesPerSecond: 120)
        #expect(
            PlaybackRefreshClock.displayFPSForDeviceMaximum(source.deviceMaximumFramesPerSecond()) == 120
        )
        #expect(
            PlaybackRefreshClock.displayFPSForDeviceMaximum(
                FixedDisplayRefreshRateSource(framesPerSecond: 0).deviceMaximumFramesPerSecond()
            ) == PlaybackRefreshClock.fallbackDisplayFPS
        )
        #expect(
            PlaybackRefreshClock.supportedDisplayFPS()
                == PlaybackRefreshClock.displayFPSForDeviceMaximum(
                    PlaybackRefreshClock.deviceMaximumFramesPerSecond()
                )
        )
    }

    @Test func engineContractVersionIsASingleDesktopStyleConstant() {
        #expect(EngineVersion.current.range(of: #"^\d{2}\.\d{2}\.\d{2}$"#, options: .regularExpression) != nil)
        #expect(EngineVersion.contractTag == "engine-v\(EngineVersion.current)")
        #expect(EngineVersion.layers == ["Frame", "Presentation", "Policy", "Waveform", "Sync"])
    }

    // MARK: - Helpers

    private struct FixedDisplayRefreshRateSource: PlaybackDisplayRefreshRateSource {
        let framesPerSecond: Int

        func deviceMaximumFramesPerSecond() -> Int {
            framesPerSecond
        }
    }

    private static let c1RemainderPolicyFileNames: Set<String> = [
        "HardwareKeyboardPresumptionPolicy.swift",
        "KeyboardHideContextClassifier.swift",
        "KeyboardNavigationOverlayPolicy.swift",
        "EditorInputScenePolicy.swift",
        "SubtitleEditorRowColorPolicy.swift",
        "SubtitleEditorRowPresentationPolicy.swift",
        "SubtitleEditorScrollFollowPolicy.swift",
        "SubtitleEditorScrollNotificationPhasePolicy.swift",
        "SubtitleEditorScrubSurfacePromotionPolicy.swift",
        "SubtitleEditorSearchPolicy.swift",
        "SubtitleEditorTapGesturePolicy.swift"
    ]

    private static var engineRootURL: URL {
        iosRootURL.appendingPathComponent("Taption/Core/Engine")
    }

    private static var coreEnginePackageRootURL: URL {
        iosRootURL.appendingPathComponent("Packages/TaptionCoreEngine")
    }

    private static var iosRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static func sourceFile(_ relativePath: String) throws -> String {
        try String(contentsOf: iosRootURL.appendingPathComponent(relativePath), encoding: .utf8)
    }

    private static func engineSwiftFiles(inLayer layer: String) throws -> [URL] {
        try swiftFiles(under: engineRootURL.appendingPathComponent(layer))
    }

    private static func allEngineSwiftFiles() throws -> [URL] {
        try swiftFiles(under: engineRootURL)
    }

    private static func swiftFiles(under root: URL) throws -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey]
        ) else {
            return []
        }
        return enumerator
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
            .sorted { $0.path < $1.path }
    }
}
