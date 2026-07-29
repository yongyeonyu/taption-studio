import CoreGraphics
import Foundation
import Testing

@testable import Taption

/// 664 regression: the subtitle lane went blank outside pinch.
///
/// Device evidence (`handoff/01.06.32-664-.../screenshots/visual/normal-timeline.png`,
/// 648-subtitle project at 50% zoom showing 13:44–14:04): only the selected
/// subtitle was drawn — with its border and boundary arrows — while every
/// neighbouring block was invisible. The same session logged **zero**
/// `subtitle_segment_vector_geometry` rows, i.e. the retained vector scene never
/// presented, and the SwiftUI page had been made to stand its base fill and
/// static text layers down whenever that scene merely *existed*.
///
/// These tests pin the invariant that closes the hole: exactly one surface is
/// the visible base owner at every moment — never two, never zero.
struct SubtitleLaneBasePresentationOwnerPolicyTests {

    // MARK: - 1. Exactly one owner, always

    @Test func exactlyOneSurfaceOwnsTheLaneInEveryState() {
        for isPinchActive in [false, true] {
            for isCommitPending in [false, true] {
                let count = SubtitleLaneBasePresentationOwnerPolicy
                    .visibleBaseOwnerCount(
                        isPinchActive: isPinchActive,
                        isCommitMaterializationPending: isCommitPending
                    )
                #expect(
                    count == 1,
                    """
                    pinch=\(isPinchActive) commitPending=\(isCommitPending) \
                    produced \(count) visible base owners; 0 is the 664 blank \
                    lane and 2 is the doubled-arrow ghost
                    """
                )
            }
        }
    }

    @Test func theVectorSceneOwnsOnlyItsPinchAndCommitWindow() {
        #expect(
            SubtitleLaneBasePresentationOwnerPolicy.visibleOwner(
                isPinchActive: false,
                isCommitMaterializationPending: false
            ) == .swiftUIPage
        )
        #expect(
            SubtitleLaneBasePresentationOwnerPolicy.visibleOwner(
                isPinchActive: true,
                isCommitMaterializationPending: false
            ) == .retainedVectorScene
        )
        #expect(
            SubtitleLaneBasePresentationOwnerPolicy.visibleOwner(
                isPinchActive: false,
                isCommitMaterializationPending: true
            ) == .retainedVectorScene
        )
    }

    /// The hidden-page predicate and the presents predicate must be the same
    /// question. If they ever diverge the lane is blank or doubled again.
    @Test func hiddenPageAndPresentingSceneAreOneQuestion() {
        for isPinchActive in [false, true] {
            for isCommitPending in [false, true] {
                #expect(
                    SubtitleLaneBasePresentationOwnerPolicy
                        .swiftUIPageIsHiddenForVectorScene(
                            isPinchActive: isPinchActive,
                            isCommitMaterializationPending: isCommitPending
                        )
                        == SubtitleLaneBasePresentationOwnerPolicy
                        .vectorScenePresents(
                            isPinchActive: isPinchActive,
                            isCommitMaterializationPending: isCommitPending
                        )
                )
            }
        }
    }

    // MARK: - 2. Non-pinch, any zoom: visible subtitles are drawn

    /// The owner-facing statement of the regression: at any zoom, while not
    /// pinching, a non-empty visible subtitle set must produce drawn blocks.
    @Test func nonPinchStatesAlwaysDrawVisibleSubtitleBlocks() {
        // Zoom is represented by how many subtitles land in the viewport; the
        // 664 screenshot is the ~7-block case, the density case is ~648.
        for visibleSubtitleCount in [1, 2, 7, 32, 224, 648] {
            #expect(
                SubtitleLaneBasePresentationOwnerPolicy
                    .drawsVisibleSubtitleBlocks(
                        visibleSubtitleCount: visibleSubtitleCount,
                        isPinchActive: false,
                        isCommitMaterializationPending: false
                    ),
                "non-pinch lane drew nothing for \(visibleSubtitleCount) visible subtitles"
            )
        }
        // An empty lane legitimately draws nothing.
        #expect(
            !SubtitleLaneBasePresentationOwnerPolicy.drawsVisibleSubtitleBlocks(
                visibleSubtitleCount: 0,
                isPinchActive: false,
                isCommitMaterializationPending: false
            )
        )
    }

    /// The density strip may never be the reason a non-pinch lane is empty: it
    /// lives inside the vector scene, which does not present outside pinch.
    @Test func densityStripCannotBlankTheNonPinchLane() {
        #expect(
            !SubtitleLaneBasePresentationOwnerPolicy.vectorScenePresents(
                isPinchActive: false,
                isCommitMaterializationPending: false
            )
        )
        // Even at a density where the strip would activate, the visible owner
        // outside pinch is still the SwiftUI page.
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
                isPinchActive: false,
                isCommitMaterializationPending: false
            ) == .swiftUIPage
        )
    }

    // MARK: - 3. Shipping-source pins

    /// The SwiftUI page's base layers must not be gated on the vector-surface
    /// feature flag. That gate is the 664 regression itself.
    @Test func swiftUIPageBaseLayersAreNotGatedOnTheVectorSurfaceFlag() throws {
        let track = try sourceText("Taption/UI/Release/SubtitleFrameTrackView.swift")

        #expect(
            !track.contains("if !TimelineSegmentSurfaceLayerPolicy.isEnabled {"),
            "the base fill/text layers must not stand down because a vector scene exists"
        )
        #expect(
            track.contains(
                "if SubtitleLaneBasePresentationOwnerPolicy.swiftUIPageBuildsBaseArtwork {"
            )
        )
        // Both base layers are behind the shared predicate.
        #expect(
            track.components(
                separatedBy:
                    "if SubtitleLaneBasePresentationOwnerPolicy.swiftUIPageBuildsBaseArtwork {"
            ).count - 1 == 2
        )
        // A block defers its text only when a retained tile for that exact
        // segment exists.
        #expect(
            !track.contains(
                "usesRetainedStaticTextLayer:\n"
                    + "                            TimelineSegmentSurfaceLayerPolicy.isEnabled"
            )
        )
        #expect(
            track.contains(
                "usesRetainedStaticTextLayer:\n"
                    + "                            c116StaticTextLayerSegmentIDs\n"
                    + "                                .contains(segmentID),"
            )
        )
    }

    /// The vector scene keeps its ownership window, and reads it from the shared
    /// policy rather than restating the predicate.
    @Test func vectorSceneKeepsItsOwnershipWindowThroughTheSharedPolicy() throws {
        let host = try sourceText("Taption/UI/Release/TimelineTrackHostView.swift")

        #expect(
            host.contains(
                "return SubtitleLaneBasePresentationOwnerPolicy.vectorScenePresents("
            )
        )
        // The window itself is unchanged: still pinch + commit settle only.
        #expect(host.contains("guard ownsPresentation else {"))
        let policy = try sourceText(
            "Taption/Core/Engine/Presentation/SubtitleLaneBasePresentationOwnerPolicy.swift"
        )
        #expect(policy.contains("isPinchActive || isCommitMaterializationPending"))
    }

    /// Strip activation, and non-activation, must both be readable in a device
    /// log. The 664 A/B produced zero rows of any kind, so "never activated" and
    /// "surface never ran" were indistinguishable.
    @Test func stripDecisionIsObservableIncludingTheNotOwnedCase() throws {
        let host = try sourceText("Taption/UI/Release/TimelineTrackHostView.swift")
        #expect(host.contains("emitDensityStripDecisionIfNeeded("))
        #expect(host.contains("emitDensityStripOwnershipSuppressionIfNeeded("))
        #expect(host.contains("densityStripOwnershipSuppressedCount &+= 1"))

        let fields = SubtitleDensityStripDiagnostics.fields(
            decision: SubtitleDensityStripActivationPolicy.resolve(
                visibleNodeCount: 648,
                viewportWidth: 1_366,
                contentWidth: 2_732,
                legibleBlockWidth: 44,
                wasActive: false
            ),
            ownership: .notOwned,
            viewportWidth: 1_366,
            contentWidth: 2_732,
            legibleBlockWidth: 44,
            bandCount: 0,
            bandFrameSpan: 0,
            documentSegmentCount: 648,
            textureRebuildCount: 0,
            suppressedByOwnershipWindowCount: 240,
            evaluationCount: 0
        )
        #expect(fields["presentation_ownership"] == .string("not_owned"))
        #expect(fields["presentation"] == .string("density_strip"))
        #expect(fields["reason"] == .string("over_node_budget"))
        #expect(fields["suppressed_by_ownership_window_count"] == .int(240))
        #expect(fields["visible_node_count"] == .int(648))
        // Every ownership value is representable.
        #expect(SubtitleDensityStripPresentationOwnership.notOwned.rawValue == "not_owned")
        #expect(SubtitleDensityStripPresentationOwnership.pinch.rawValue == "pinch")
        #expect(
            SubtitleDensityStripPresentationOwnership.commitSettle.rawValue
                == "commit_settle"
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
