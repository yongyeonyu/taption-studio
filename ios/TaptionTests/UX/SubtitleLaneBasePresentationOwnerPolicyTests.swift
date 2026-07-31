import CoreGraphics
import Foundation
import Testing

@testable import Taption

/// Subtitle-lane base ownership regression coverage.
///
/// Build 664 proved that enabling a vector scene while neither surface
/// presented outside pinch can leave the lane blank. Build 673 then proved
/// that returning settled text to the c116 -> c119 -> Canvas raster chain
/// leaves glyphs visibly blurred even after a fresh quality rebuild.
///
/// Shipping therefore keeps exactly one persistent vector base owner. The
/// SwiftUI page remains mounted above it for interaction, selection and
/// editing, and builds raster base artwork only when the vector feature is
/// disabled.
struct SubtitleLaneBasePresentationOwnerPolicyTests {

    // MARK: - 1. Exactly one base owner, always

    @Test func exactlyOneSurfaceOwnsTheLaneInEveryState() {
        for vectorSceneEnabled in [false, true] {
            for isPinchActive in [false, true] {
                for isCommitPending in [false, true] {
                    let count = SubtitleLaneBasePresentationOwnerPolicy
                        .visibleBaseOwnerCount(
                            vectorSceneEnabled: vectorSceneEnabled,
                            isPinchActive: isPinchActive,
                            isCommitMaterializationPending: isCommitPending
                        )
                    #expect(
                        count == 1,
                        """
                        vector=\(vectorSceneEnabled) pinch=\(isPinchActive) \
                        commitPending=\(isCommitPending) produced \(count) \
                        visible base owners
                        """
                    )
                }
            }
        }
    }

    @Test func enabledVectorSceneOwnsTheBasePersistently() {
        for isPinchActive in [false, true] {
            for isCommitPending in [false, true] {
                #expect(
                    SubtitleLaneBasePresentationOwnerPolicy.visibleOwner(
                        vectorSceneEnabled: true,
                        isPinchActive: isPinchActive,
                        isCommitMaterializationPending: isCommitPending
                    ) == .retainedVectorScene
                )
                #expect(
                    SubtitleLaneBasePresentationOwnerPolicy
                        .vectorScenePresents(
                            vectorSceneEnabled: true,
                            isPinchActive: isPinchActive,
                            isCommitMaterializationPending: isCommitPending
                        )
                )
                #expect(
                    !SubtitleLaneBasePresentationOwnerPolicy
                        .swiftUIPageBuildsBaseArtwork(
                            vectorSceneEnabled: true
                        )
                )
            }
        }
    }

    @Test func disabledVectorSceneUsesTheCompleteSwiftUIFallback() {
        for isPinchActive in [false, true] {
            for isCommitPending in [false, true] {
                #expect(
                    SubtitleLaneBasePresentationOwnerPolicy.visibleOwner(
                        vectorSceneEnabled: false,
                        isPinchActive: isPinchActive,
                        isCommitMaterializationPending: isCommitPending
                    ) == .swiftUIPage
                )
                #expect(
                    !SubtitleLaneBasePresentationOwnerPolicy
                        .vectorScenePresents(
                            vectorSceneEnabled: false,
                            isPinchActive: isPinchActive,
                            isCommitMaterializationPending: isCommitPending
                        )
                )
                #expect(
                    SubtitleLaneBasePresentationOwnerPolicy
                        .swiftUIPageBuildsBaseArtwork(
                            vectorSceneEnabled: false
                        )
                )
            }
        }
    }

    /// Persistent base ownership must not hide the interaction page at rest.
    /// The complete SwiftUI page is hidden only while its vector replacements
    /// own pinch/commit presentation.
    @Test func swiftUIPageIsHiddenOnlyDuringTheVectorPinchWindow() {
        #expect(
            !SubtitleLaneBasePresentationOwnerPolicy
                .swiftUIPageIsHiddenForVectorScene(
                    vectorSceneEnabled: true,
                    isPinchActive: false,
                    isCommitMaterializationPending: false
                )
        )
        #expect(
            SubtitleLaneBasePresentationOwnerPolicy
                .swiftUIPageIsHiddenForVectorScene(
                    vectorSceneEnabled: true,
                    isPinchActive: true,
                    isCommitMaterializationPending: false
                )
        )
        #expect(
            SubtitleLaneBasePresentationOwnerPolicy
                .swiftUIPageIsHiddenForVectorScene(
                    vectorSceneEnabled: true,
                    isPinchActive: false,
                    isCommitMaterializationPending: true
                )
        )
        #expect(
            !SubtitleLaneBasePresentationOwnerPolicy
                .swiftUIPageIsHiddenForVectorScene(
                    vectorSceneEnabled: false,
                    isPinchActive: true,
                    isCommitMaterializationPending: true
                )
        )
    }

    // MARK: - 2. Non-pinch, any zoom: visible subtitles are drawn

    @Test func nonPinchStatesAlwaysDrawVisibleSubtitleBlocks() {
        for vectorSceneEnabled in [false, true] {
            for visibleSubtitleCount in [1, 2, 7, 32, 224, 648] {
                #expect(
                    SubtitleLaneBasePresentationOwnerPolicy
                        .drawsVisibleSubtitleBlocks(
                            visibleSubtitleCount: visibleSubtitleCount,
                            vectorSceneEnabled: vectorSceneEnabled,
                            isPinchActive: false,
                            isCommitMaterializationPending: false
                        ),
                    """
                    vector=\(vectorSceneEnabled) non-pinch lane drew nothing \
                    for \(visibleSubtitleCount) visible subtitles
                    """
                )
            }
        }
        #expect(
            !SubtitleLaneBasePresentationOwnerPolicy
                .drawsVisibleSubtitleBlocks(
                    visibleSubtitleCount: 0,
                    vectorSceneEnabled: true,
                    isPinchActive: false,
                    isCommitMaterializationPending: false
                )
        )
    }

    @Test func densityStripCanPresentFromTheSettledVectorBase() {
        let dense = SubtitleDensityStripActivationPolicy.resolve(
            visibleNodeCount: 648,
            viewportWidth: 1_366,
            contentWidth: 2_732,
            legibleBlockWidth: 44,
            wasActive: false
        )
        #expect(dense.usesDensityStrip)
        #expect(
            SubtitleLaneBasePresentationOwnerPolicy.visibleOwner(
                vectorSceneEnabled: true,
                isPinchActive: false,
                isCommitMaterializationPending: false
            ) == .retainedVectorScene
        )
    }

    // MARK: - 3. Shipping-source pins

    @Test func swiftUIRasterBaseIsFallbackOnlyAndVectorTextDoesNotDouble() throws {
        let track = try sourceText(
            "Taption/UI/Release/SubtitleFrameTrackView.swift"
        )

        #expect(
            track.contains(
                ".swiftUIPageBuildsBaseArtwork(\n"
                    + "                        vectorSceneEnabled:\n"
                    + "                            TimelineSegmentSurfaceLayerPolicy.isEnabled"
            )
        )
        #expect(
            track.components(
                separatedBy: "if swiftUIPageBuildsBaseArtwork {"
            ).count - 1 == 2
        )
        #expect(
            track.contains(
                "usesRetainedStaticTextLayer:\n"
                    + "                            TimelineSegmentSurfaceLayerPolicy.isEnabled\n"
                    + "                            || c116StaticTextLayerSegmentIDs"
            )
        )
        #expect(
            track.components(
                separatedBy: "drawsFills: swiftUIPageBuildsBaseArtwork"
            ).count - 1 == 2
        )
        #expect(
            track.components(
                separatedBy: "showsVisual: swiftUIPageBuildsBaseArtwork"
            ).count - 1 == 6
        )
        let handle = try sourceText(
            "Taption/UI/Release/TimelineDiamondHandleView.swift"
        )
        #expect(
            handle.components(separatedBy: "var showsVisual: Bool = true")
                .count - 1 == 2
        )
        #expect(
            handle.components(separatedBy: "if showsVisual {").count - 1 == 2
        )
    }

    @Test func vectorSceneKeepsPersistentOwnershipThroughTheSharedPolicy() throws {
        let host = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        #expect(
            host.contains(
                "return SubtitleLaneBasePresentationOwnerPolicy.vectorScenePresents("
            )
        )
        #expect(
            host.contains(
                "vectorSceneEnabled:\n"
                    + "                TimelineSegmentSurfaceLayerPolicy.isEnabled"
            )
        )
        #expect(host.contains("guard ownsPresentation else {"))
        #expect(host.contains("showsBoundaryArrows: true"))
        #expect(
            !host.contains(
                "isPinchActive\n"
                    + "                    && !flatGeometry.isGap(at: index)"
            )
        )
        #expect(
            host.contains(
                "isPinchActive ? nil : frameInput.contentOffsetX"
            )
        )
        #expect(
            host.contains(
                "if surfaceRole == \"subtitle_frame_track\" {\n"
                    + "            return TimelineSegmentSurfaceLayerPolicy.isEnabled"
            )
        )

        let policy = try sourceText(
            "Taption/Core/Engine/Presentation/SubtitleLaneBasePresentationOwnerPolicy.swift"
        )
        #expect(policy.contains("return vectorSceneEnabled"))
    }

    /// Strip activation, and non-activation, must remain readable in device
    /// logs. `settled` distinguishes the new persistent normal presentation.
    @Test func stripDecisionIsObservableInEveryOwnershipState() throws {
        let host = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        #expect(host.contains("emitDensityStripDecisionIfNeeded("))
        #expect(host.contains("emitDensityStripOwnershipSuppressionIfNeeded("))
        #expect(host.contains("densityStripOwnershipSuppressedCount &+= 1"))
        #expect(host.contains("ownership = .settled"))

        let fields = SubtitleDensityStripDiagnostics.fields(
            decision: SubtitleDensityStripActivationPolicy.resolve(
                visibleNodeCount: 648,
                viewportWidth: 1_366,
                contentWidth: 2_732,
                legibleBlockWidth: 44,
                wasActive: false
            ),
            ownership: .settled,
            viewportWidth: 1_366,
            contentWidth: 2_732,
            legibleBlockWidth: 44,
            bandCount: 0,
            bandFrameSpan: 0,
            documentSegmentCount: 648,
            textureRebuildCount: 0,
            suppressedByOwnershipWindowCount: 0,
            evaluationCount: 1
        )
        #expect(fields["presentation_ownership"] == .string("settled"))
        #expect(fields["presentation"] == .string("density_strip"))
        #expect(fields["reason"] == .string("over_node_budget"))
        #expect(fields["visible_node_count"] == .int(648))
        #expect(
            SubtitleDensityStripPresentationOwnership.notOwned.rawValue
                == "not_owned"
        )
        #expect(
            SubtitleDensityStripPresentationOwnership.pinch.rawValue
                == "pinch"
        )
        #expect(
            SubtitleDensityStripPresentationOwnership.commitSettle.rawValue
                == "commit_settle"
        )
        #expect(
            SubtitleDensityStripPresentationOwnership.settled.rawValue
                == "settled"
        )
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
