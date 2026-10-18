import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// A11YT019: finger regions of the small subtitle-editor controls grow toward
/// 44pt without changing layout, and neighbours never claim the same point.
/// Geometry is proven through the pure policy; the view wiring through source
/// contracts. A real finger on a physical device is NOT proven here.
@MainActor
struct SubtitleEditorTouchTargetPolicyTests {
    private typealias Policy = SubtitleEditorTouchTargetPolicy

    // MARK: Helpers

    /// Absolute expanded rect of a control from its layout frame and region.
    private func expandedRect(
        _ frame: CGRect,
        _ region: Policy.HitRegion
    ) -> CGRect {
        let width = region.size.width > 0 ? region.size.width : frame.width
        let height = region.size.height > 0 ? region.size.height : frame.height
        return CGRect(
            x: frame.midX + region.centerOffset.width - width / 2,
            y: frame.midY + region.centerOffset.height - height / 2,
            width: width,
            height: height
        )
    }

    /// Strict overlap: touching edges do not count.
    private func overlaps(_ a: CGRect, _ b: CGRect) -> Bool {
        let tolerance: CGFloat = 0.0001
        return a.minX < b.maxX - tolerance && b.minX < a.maxX - tolerance
            && a.minY < b.maxY - tolerance && b.minY < a.maxY - tolerance
    }

    private func contains(_ outer: CGRect, _ inner: CGRect) -> Bool {
        outer.insetBy(dx: -0.0001, dy: -0.0001).contains(inner)
    }

    private func clusterRects(
        rowHeight: CGFloat,
        hasMarker: Bool,
        hasWarning: Bool,
        isSilence: Bool,
        metrics: Policy.TrailingClusterMetrics = Policy.TrailingClusterMetrics()
    ) -> (layout: Policy.TrailingClusterLayout, expanded: [Policy.TrailingControl: CGRect]) {
        let layout = Policy.trailingClusterLayout(
            rowHeight: rowHeight,
            hasMarker: hasMarker,
            hasWarning: hasWarning,
            isSilence: isSilence,
            metrics: metrics
        )
        let regions = Policy.trailingClusterHitRegions(
            rowHeight: rowHeight,
            hasMarker: hasMarker,
            hasWarning: hasWarning,
            isSilence: isSilence,
            metrics: metrics
        )
        var expanded: [Policy.TrailingControl: CGRect] = [:]
        for (control, frame) in layout.frames {
            expanded[control] = expandedRect(frame, regions[control] ?? .unexpanded)
        }
        return (layout, expanded)
    }

    private func assertClusterInvariants(
        _ layout: Policy.TrailingClusterLayout,
        _ expanded: [Policy.TrailingControl: CGRect]
    ) {
        let controls = Array(expanded.keys)
        for control in controls {
            let rect = expanded[control]!
            #expect(contains(rect, layout.frames[control]!), "\(control) lost its own frame")
            #expect(contains(layout.bounds, rect), "\(control) left the row cluster")
        }
        for i in controls.indices {
            for j in controls.indices where j > i {
                #expect(
                    !overlaps(expanded[controls[i]]!, expanded[controls[j]]!),
                    "\(controls[i]) and \(controls[j]) overlap"
                )
            }
        }
    }

    // MARK: Floors and visual pins

    @Test func floorMatchesTheSharedMinimumTouchTarget() throws {
        #expect(Policy.minimumTargetSize == TaptionControlMetrics.minimumTouchTargetHeight)
        #expect(Policy.minimumTargetSize == 44)
    }

    @Test func visualAndLayoutSizesAreUnchanged() throws {
        #expect(SubtitleEditorDeleteControlVisualContract.hitTargetSize == 28)
        #expect(SubtitleEditorSilenceAddControlSlot.hitTargetSize == 28)
        #expect(SubtitleEditorSilenceAddControlSlot.columnWidth == 14)
        #expect(SubtitleEditorRowWarningPresentation.reservedWidth == 14)
        #expect(SubtitleEditorRowTrailingLanePolicy.elementSpacing == 8)
        #expect(EditorCloseIndicatorVisualContract.hitTargetSize == 28)
        #expect(EditorTopChromePresentation.controlVisualHeight == 22)
        #expect(
            Policy.TrailingClusterMetrics().trailingClearance
                == SubtitleEditorPanelLayoutMetrics.rowContentTrailingPadding + 2
        )
    }

    // MARK: Axis growth

    @Test func loneSpanGrowsSymmetricallyToTheFloor() throws {
        let span = Policy.expand(
            lower: 100, upper: 128, lowerLimit: 0, upperLimit: 300, minimumLength: 44
        )
        #expect(span.lower == 92)
        #expect(span.upper == 136)
    }

    @Test func blockedSideHandsItsShareToTheOpenSide() throws {
        let span = Policy.expand(
            lower: 100, upper: 128, lowerLimit: 0, upperLimit: 131, minimumLength: 44
        )
        #expect(span.upper == 131)
        #expect(span.upper - span.lower == 44)
    }

    @Test func spanNeverShrinksAndNeverPassesBothLimits() throws {
        let wide = Policy.expand(
            lower: 0, upper: 60, lowerLimit: 10, upperLimit: 50, minimumLength: 44
        )
        #expect(wide.lower == 0 && wide.upper == 60)
        let boxed = Policy.expand(
            lower: 20, upper: 34, lowerLimit: 18, upperLimit: 37, minimumLength: 44
        )
        #expect(boxed.lower == 18 && boxed.upper == 37)
    }

    // MARK: Row trailing cluster (marker flag, warning triangle, delete)

    @Test func markerWarningAndDeleteShareTheEightPointGapsAtTheirMidpoints() throws {
        let (layout, expanded) = clusterRects(
            rowHeight: 60, hasMarker: true, hasWarning: true, isSilence: false
        )
        assertClusterInvariants(layout, expanded)
        let marker = try #require(expanded[.markerFlag])
        let warning = try #require(expanded[.warningIcon])
        let delete = try #require(expanded[.deleteControl])
        // Gap midpoints: marker|warning at 14 + 4, warning|delete at 36 + 4.
        #expect(marker.maxX == 18)
        #expect(warning.minX == 18)
        #expect(warning.maxX == 40)
        #expect(delete.minX == 40)
        // Delete: 4pt from the gap + 28pt + 3pt trailing clearance.
        #expect(delete.width == 35)
        // Marker borrows the 8pt text-lane clearance on its leading side.
        #expect(marker.minX == -8)
        // Vertical floor is reached when the row is tall enough.
        #expect(marker.height == 44 && warning.height == 44 && delete.height == 44)
        // Every control grew beyond its drawn size.
        #expect(warning.width > 14 && delete.width > 28)
    }

    @Test func loneDeleteReachesTheFullFloor() throws {
        let (layout, expanded) = clusterRects(
            rowHeight: 60, hasMarker: false, hasWarning: false, isSilence: false
        )
        assertClusterInvariants(layout, expanded)
        let delete = try #require(expanded[.deleteControl])
        #expect(delete.width == 44 && delete.height == 44)
        #expect(delete.maxX == layout.bounds.maxX)
        #expect(expanded.count == 1)
    }

    @Test func loneMarkerOrWarningTakesTheSecondSlotWithoutOverlap() throws {
        for (marker, warning) in [(true, false), (false, true)] {
            let (layout, expanded) = clusterRects(
                rowHeight: 60, hasMarker: marker, hasWarning: warning, isSilence: false
            )
            assertClusterInvariants(layout, expanded)
            let glyph = try #require(expanded[marker ? .markerFlag : .warningIcon])
            // Free leading side: the empty marker slot and lane clearance.
            #expect(glyph.maxX == 40)
            #expect(glyph.width == 44)
        }
    }

    @Test func singleLineRowNeverReachesIntoTheNeighbourRow() throws {
        let rowHeight = SubtitleEditorPanelLayoutMetrics.singleLineRowHeight
        let (layout, expanded) = clusterRects(
            rowHeight: rowHeight, hasMarker: true, hasWarning: true, isSilence: false
        )
        assertClusterInvariants(layout, expanded)
        for rect in expanded.values {
            #expect(rect.minY >= 0 && rect.maxY <= rowHeight)
        }
        // Two stacked rows: same control, no shared point.
        let delete = try #require(expanded[.deleteControl])
        let below = delete.offsetBy(dx: 0, dy: rowHeight)
        #expect(!overlaps(delete, below))
    }

    // MARK: Silence row (add "+", delete)

    @Test func silenceAddAndDeleteSplitTheirOnePointGap() throws {
        let (layout, expanded) = clusterRects(
            rowHeight: 60, hasMarker: false, hasWarning: false, isSilence: true
        )
        assertClusterInvariants(layout, expanded)
        let add = try #require(expanded[.silenceAdd])
        let delete = try #require(expanded[.deleteControl])
        #expect(add.maxX == delete.minX)
        // "+" grows into the empty marker slot and the lane clearance.
        #expect(add.width == 44 && add.height == 44)
        // Delete is boxed by "+" and the row edge: 0.5 + 28 + 3.
        #expect(delete.width == 31.5)
        #expect(expanded[.markerFlag] == nil && expanded[.warningIcon] == nil)
    }

    // MARK: Negative control

    @Test func naiveCenteredFloorWouldOverlapSoThePolicyIsMeasuringSomething() throws {
        let layout = Policy.trailingClusterLayout(
            rowHeight: 60, hasMarker: true, hasWarning: true, isSilence: false
        )
        let naive = layout.frames.mapValues {
            $0.insetBy(dx: ($0.width - 44) / 2, dy: ($0.height - 44) / 2)
        }
        #expect(overlaps(naive[.markerFlag]!, naive[.warningIcon]!))
        #expect(overlaps(naive[.warningIcon]!, naive[.deleteControl]!))

        // With generous spacing the same policy reaches the full floor.
        var roomy = Policy.TrailingClusterMetrics()
        roomy.elementSpacing = 40
        roomy.leadingClearance = 40
        roomy.trailingClearance = 40
        let (roomyLayout, expanded) = clusterRects(
            rowHeight: 60, hasMarker: true, hasWarning: true, isSilence: false, metrics: roomy
        )
        assertClusterInvariants(roomyLayout, expanded)
        for rect in expanded.values {
            #expect(rect.width == 44 && rect.height == 44)
        }
    }

    // MARK: Speaker badge (existing inset policy, leading lane)

    @Test func stackedSpeakerBadgesNeverShareAPoint() throws {
        let lineSpacing = SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing
        let inset = SubtitleEditorSpeakerPickerHitTargetMetrics.badgeVerticalHitInset(
            lineCount: 2,
            lineSpacing: lineSpacing
        )
        let lineHeight: CGFloat = 20
        let upper = CGRect(x: 0, y: 0, width: 24, height: lineHeight)
            .insetBy(dx: -6, dy: -inset)
        let lower = CGRect(x: 0, y: lineHeight + lineSpacing, width: 24, height: lineHeight)
            .insetBy(dx: -6, dy: -inset)
        #expect(!overlaps(upper, lower))
        #expect(
            SubtitleEditorSpeakerPickerHitTargetMetrics.badgeVerticalHitInset(
                lineCount: 1, lineSpacing: lineSpacing
            ) == SubtitleEditorSpeakerPickerHitTargetMetrics.badgeHitInset
        )
    }

    // MARK: Top rail (speaker filter, search, close)

    @Test func railControlsGrowWithoutOverlapInsideTheRail() throws {
        let metrics = Policy.RailMetrics()
        let regions = Policy.railHitRegions(metrics: metrics)
        let round = metrics.roundControlSize
        let closeFrame = CGRect(
            x: -metrics.trailingInset - round,
            y: (metrics.railHeight - round) / 2,
            width: round,
            height: round
        )
        let searchFrame = closeFrame.offsetBy(dx: -metrics.frameSpacing - round, dy: 0)
        let filterFrame = CGRect(
            x: searchFrame.minX - metrics.searchLeadingPadding - metrics.frameSpacing
                - metrics.filterWidth,
            y: (metrics.railHeight - metrics.filterHeight) / 2,
            width: metrics.filterWidth,
            height: metrics.filterHeight
        )
        let close = expandedRect(closeFrame, regions[.close]!)
        let search = expandedRect(searchFrame, regions[.search]!)
        let filter = expandedRect(filterFrame, regions[.speakerFilter]!)

        #expect(!overlaps(close, search))
        #expect(!overlaps(search, filter))
        #expect(contains(close, closeFrame) && contains(search, searchFrame))
        #expect(close.maxX <= 0)
        for rect in [close, search, filter] {
            #expect(rect.minY >= 0 && rect.maxY <= metrics.railHeight)
        }
        // Close: 2pt (half the 4pt gap) + 28 + 7pt trailing inset.
        #expect(close.width == 37)
        // Search: 3.5pt + 28 + 2pt.
        #expect(search.width == 33.5)
        // Filter pill: vertical growth only, to the rail band.
        #expect(regions[.speakerFilter]!.size.width == 0)
        #expect(filter.height == metrics.railHeight)
        #expect(filter.height > metrics.filterHeight)
    }

    // MARK: Search clear glyph

    @Test func searchClearTakesHalfOfEachGapAndTheRowHeight() throws {
        let region = Policy.searchClearHitRegion()
        #expect(region.size.width == 22)
        #expect(region.size.height == 40)
        #expect(region.centerOffset == .zero)
    }

    // MARK: View wiring (source contracts)

    @Test func viewsApplyTheLayoutNeutralOverlayToEveryTarget() throws {
        let row = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let panel = try sourceText("Taption/UI/Release/SubtitleEditorPanelView.swift")

        let modifier = try #require(
            row.components(separatedBy: "struct SubtitleEditorExpandedHitTargetModifier")
                .last?.components(separatedBy: "struct SubtitleEditorTextTapRecognizerOverlay")
                .first
        )
        #expect(modifier.contains("content.overlay"))
        #expect(modifier.contains(".contentShape(Rectangle())"))
        #expect(!modifier.contains(".padding("))

        for key in [".deleteControl]", ".silenceAdd]", ".markerFlag]", ".warningIcon]"] {
            #expect(row.contains("trailingClusterHitRegions[\(key)"), "missing \(key)")
        }
        #expect(row.components(separatedBy: ".subtitleEditorExpandedHitTarget(hitRegion)").count == 3)
        for key in [".speakerFilter]", ".search]", ".close]"] {
            #expect(panel.contains("railHitRegions[\(key)"), "missing \(key)")
        }
        #expect(panel.contains("SubtitleEditorTouchTargetPolicy.searchClearHitRegion()"))

        // The close Button must not clip its label's expanded overlay.
        let close = try #require(
            panel.components(separatedBy: "private var closeSubtitlesButton")
                .last?.components(separatedBy: ".accessibilityLabel").first
        )
        let afterStyle = try #require(close.components(separatedBy: ".buttonStyle(.plain)").last)
        #expect(!afterStyle.contains(".contentShape("))
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
    }
}
