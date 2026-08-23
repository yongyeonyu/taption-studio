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

        // The fallback gate now feeds the readiness-aware signal
        // (`retainedVectorGeometryIsReady`) through the same shared policy, so
        // the page can only build raster base artwork while the vector base is
        // genuinely not ready — never in parallel with a presenting vector
        // scene.
        #expect(
            track.contains(
                ".swiftUIPageBuildsBaseArtwork(\n"
                    + "                        vectorSceneEnabled:\n"
                    + "                            retainedVectorGeometryIsReady"
            )
        )
        // Exactly two raster base build branches (fills + density strip).
        // The third textual occurrence is the mode-transition diagnostics
        // owner classifier (`} else if`), which observes ownership but never
        // builds artwork — pin it separately so a new build branch cannot
        // hide inside the diagnostics count.
        #expect(
            track.components(
                separatedBy: "\n                if swiftUIPageBuildsBaseArtwork {"
            ).count - 1 == 2
        )
        #expect(
            track.components(
                separatedBy: "} else if swiftUIPageBuildsBaseArtwork {"
            ).count - 1 == 1
        )
        #expect(
            track.components(
                separatedBy: "if swiftUIPageBuildsBaseArtwork {"
            ).count - 1 == 3
        )
        #expect(
            track.contains(
                "usesRetainedStaticTextLayer:\n"
                    + "                            retainedVectorGeometryIsReady\n"
                    + "                                || c116StaticTextLayerSegmentIDs.contains(segmentID)"
            )
        )
        #expect(
            track.components(
                separatedBy: "drawsFills: swiftUIPageBuildsBaseArtwork"
            ).count - 1 == 2
        )
        // All six handle mounts still key their visual off the base-artwork
        // owner; the edit-mode inline editing overlay is the one sanctioned
        // additional owner (an opaque text editor must not cover the handles).
        // The four diamond mounts reach that owner through the shared
        // `swiftUIPageOwnsDiamondPixels` decision, which adds exactly one more
        // sanctioned owner: a segment this page itself strokes, whose stroke
        // would otherwise land on top of the retained diamonds below it
        // (owner 2026-08-05, "드래그할 때 하이라이트 테두리보다 앞에 나오게").
        #expect(
            track.components(
                separatedBy: "showsVisual: swiftUIPageOwnsDiamondPixels,"
            ).count - 1 == 4
        )
        #expect(
            track.contains(
                "let swiftUIPageOwnsDiamondPixels = SubtitleSegmentVisualContract\n"
                    + "                        .swiftUIPageOwnsDiamondPixels("
            )
        )
        #expect(
            track.contains(
                "swiftUIPageBuildsBaseArtwork: swiftUIPageBuildsBaseArtwork,\n"
                    + "                            ownsInlineEditingOverlay: ownsInlineEditingOverlay,"
            )
        )
        #expect(
            track.contains(
                "SubtitleLaneBasePresentationOwnerPolicy\n"
                    + "                                    .swiftUIPageDrawsSegmentOutline("
            )
        )
        #expect(
            track.components(
                separatedBy: "showsVisual:\n"
                    + "                            swiftUIPageBuildsBaseArtwork\n"
                    + "                            || ownsInlineEditingOverlay"
            ).count - 1 == 2
        )
        let handle = try sourceText(
            "Taption/UI/Release/TimelineDiamondHandleView.swift"
        )
        #expect(
            handle.components(separatedBy: "var showsVisual: Bool = true")
                .count - 1 == 2
        )
        // Diamond glyph: plain ownership gate. Arrow glyph: same ownership
        // gate widened for exterior placement and live press feedback — both
        // mounts still consult `showsVisual`, so neither can double the
        // vector text/glyphs at rest.
        #expect(
            handle.components(separatedBy: "if showsVisual {").count - 1 == 1
        )
        #expect(
            handle.contains(
                "if longPressRouting.route != .reorder\n                && (showsVisual || isExteriorPlacement || isInteractionActive) {"
            )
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
        // Whole-move body reorder: only the subtitle under the finger hides
        // its source arrows; crossed subtitles retain their existing chrome.
        #expect(
            host.contains(
                "showsBoundaryArrows:\n"
                    + "                        !usesDirectMovingStyle\n"
                    + "                        && !(usesDensityStrip\n"
                    + "                            && segment.id == effectiveSelectedSegmentID),"
            )
        )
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

    // MARK: - Whole-move canonical outline ownership (owner P0-2)

    /// Builds 27, 28 and 29 logged 30 `subtitle_whole_move_packet_fanout`
    /// records and zero `subtitle_whole_move_swiftui_suppression_reconciled`
    /// records: the lane's body never re-evaluated during a live whole move, so
    /// every body-derived suppression gate was structurally dead and the page's
    /// duplicate of the retained node's selected outline stayed at the source
    /// frame range as an empty blue box.
    ///
    /// Under vector ownership the page therefore stops drawing the plain body
    /// outline entirely. It cannot go stale if it is never drawn, and the
    /// retained node already strokes the identical colour and width.
    @Test func vectorOwnedLaneDropsTheDuplicateCanonicalSegmentOutline() {
        #expect(
            !SubtitleLaneBasePresentationOwnerPolicy
                .swiftUIPageDrawsSegmentOutline(
                    vectorSceneEnabled: true,
                    isGap: false,
                    isOverlappingSegment: false,
                    isBoundaryDragAdjustedSegment: false,
                    isMergePreviewSegment: false
                )
        )
    }

    /// Fail-closed: with the vector scene disabled the page is the only base
    /// owner, so it must keep every outline it draws today.
    @Test func fallbackLaneKeepsEverySegmentOutline() {
        for isGap in [false, true] {
            for isOverlap in [false, true] {
                for isBoundaryAdjusted in [false, true] {
                    for isMergePreview in [false, true] {
                        #expect(
                            SubtitleLaneBasePresentationOwnerPolicy
                                .swiftUIPageDrawsSegmentOutline(
                                    vectorSceneEnabled: false,
                                    isGap: isGap,
                                    isOverlappingSegment: isOverlap,
                                    isBoundaryDragAdjustedSegment:
                                        isBoundaryAdjusted,
                                    isMergePreviewSegment: isMergePreview
                                )
                        )
                    }
                }
            }
        }
    }

    /// The retained node owns plain subtitle and silence outlines. Overlap red,
    /// boundary-drag dashes and merge-preview accent have no vector equivalent
    /// and stay page-owned.
    @Test func vectorOwnedLaneKeepsTheStateOutlinesTheVectorNodeNeverDraws() {
        let stateCases: [(String, Bool, Bool, Bool, Bool)] = [
            ("overlap", false, true, false, false),
            ("boundary_adjusted", false, false, true, false),
            ("merge_preview", false, false, false, true)
        ]
        for (name, isGap, isOverlap, isAdjusted, isMerge) in stateCases {
            #expect(
                SubtitleLaneBasePresentationOwnerPolicy
                    .swiftUIPageDrawsSegmentOutline(
                        vectorSceneEnabled: true,
                        isGap: isGap,
                        isOverlappingSegment: isOverlap,
                        isBoundaryDragAdjustedSegment: isAdjusted,
                        isMergePreviewSegment: isMerge
                    ),
                "\(name) outline must survive vector base ownership"
            )
        }
    }

    @Test func vectorOwnedLaneDropsTheDuplicateSilenceOutline() {
        #expect(
            !SubtitleLaneBasePresentationOwnerPolicy
                .swiftUIPageDrawsSegmentOutline(
                    vectorSceneEnabled: true,
                    isGap: true,
                    isOverlappingSegment: false,
                    isBoundaryDragAdjustedSegment: false,
                    isMergePreviewSegment: false
                )
        )
    }

    /// Both shipping chrome-overlay mounts must carry the ownership flag, or
    /// the surviving one reproduces the owner's blue afterimage.
    @Test func everyChromeOverlayMountDeclaresVectorBaseOwnership() throws {
        let source = try sourceText(
            "Taption/UI/Release/SubtitleFrameTrackView.swift"
        )
        let mountCount = source.components(
            separatedBy: "SegmentTimelineChromeOverlayView("
        ).count - 1
        let flagCount = source.components(
            separatedBy: "vectorSceneOwnsBaseArtwork:"
        ).count - 1
        #expect(mountCount == 2)
        #expect(flagCount >= mountCount)
    }

    /// The chrome overlay is not the only page surface that strokes a segment
    /// body. The localized playback/scrub highlight layer paints the active and
    /// selected rows from retained Core Animation layers on the same page, and
    /// it gated only its FILL on lane ownership — so under vector ownership it
    /// re-drew the emphasized selected border the retained node already owns,
    /// on top of the retained boundary diamonds hosted below the page
    /// (owner build 39, "다이아몬드 - 여전히 안됨").
    @Test func localizedPlaybackHighlightObeysTheSameOutlineOwnership() throws {
        let source = try sourceText(
            "Taption/UI/Release/SubtitleFrameTrackView.swift"
        )
        // Every page owner of a body outline resolves the shared predicate:
        // the diamond-ownership decision and the localized highlight layer.
        #expect(
            source.components(
                separatedBy: ".swiftUIPageDrawsSegmentOutline("
            ).count - 1 == 2
        )
        #expect(source.contains("let drawsStroke: Bool"))
        #expect(source.contains("let drawsOutline = SubtitleLaneBasePresentationOwnerPolicy"))
        // Fill and stroke are now gated as one decision per segment.
        #expect(
            source.components(separatedBy: "drawsStroke: drawsOutline").count
                - 1 == 2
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
