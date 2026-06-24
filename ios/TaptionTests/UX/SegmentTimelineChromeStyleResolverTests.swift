import SwiftUI
import Testing
import UIKit

@testable import Taption

struct SegmentTimelineChromeStyleResolverTests {
    @Test func selectedSegmentUsesHighContrastSelectedFill() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        let palette = EditorInterfaceSettings().palette
        let style = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: nil,
            selectedSubtitleID: segment.id,
            editingSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: palette
        )

        #expect(rgba(style.fill) == rgba(palette.selectedSubtitleSegmentFill))
        #expect(rgba(style.fill) != rgba(palette.accentPrimarySoftFill))
    }

    @Test func longPressSelectionNoLongerChangesSegmentChrome() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        let palette = EditorInterfaceSettings().palette
        let style = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [segment.id],
            mergePreviewCandidateSegmentIDs: [],
            palette: palette
        )

        #expect(style.lineWidth == 1)
        #expect(style.usesDashedStroke == false)
        #expect(rgba(style.fill) == rgba(palette.inactiveSegmentFill))
        #expect(rgba(style.stroke) == rgba(palette.inactiveSegmentStroke))
    }

    @Test func selectedGapUsesYellowFillAndStroke() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "", isGap: true)
        let palette = EditorInterfaceSettings().palette
        let style = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: nil,
            selectedSubtitleID: segment.id,
            editingSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: palette
        )

        #expect(rgba(style.fill) == rgba(palette.selectedGapFill))
        #expect(rgba(style.stroke) == rgba(palette.selectedGapStroke))
        #expect(style.lineWidth == 2)
    }

    @Test func restoredLastEditedSegmentUsesRedMarkerStrokeWithoutSelectedFill() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        let palette = EditorInterfaceSettings().palette
        let style = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: segment.id,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: palette
        )

        #expect(rgba(style.fill) == rgba(palette.inactiveSegmentFill))
        #expect(rgba(style.stroke).0 > 0.9)
        #expect(style.lineWidth == CGFloat(2.6))
        #expect(style.usesDashedStroke == false)
    }

    @Test func boundaryAdjustedDashPatternStaysDenseAndSharp() {
        #expect(SegmentTimelineChromeStyle.boundaryAdjustedDashPattern == [4, 3])
    }

    private func rgba(_ color: Color) -> (CGFloat, CGFloat, CGFloat, CGFloat) {
        let uiColor = UIColor(color)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (red, green, blue, alpha)
    }
}
