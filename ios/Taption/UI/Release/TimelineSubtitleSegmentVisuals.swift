import SwiftUI

/// Vertical geometry shared by the two surfaces that can draw the same
/// subtitle segment text:
///
/// 1. the retained rasterized surface (`SubtitleTimelineStaticTextRasterCache`),
///    which every resting segment shows, and
/// 2. the SwiftUI text surface that covers it while a segment owns the edit
///    session (`SegmentTimelineStaticTextBody`).
///
/// The edit target's surface is drawn *on top of* the retained raster rather
/// than replacing it, so any disagreement here is visible as the text jumping
/// the instant a segment is selected. Owner directive 2026-07-28: selection
/// must add a border highlight and an edit caret and change nothing else.
/// Keep both surfaces reading these constants.
nonisolated enum SegmentTimelineStaticTextGeometry {
    /// Distance from the block's top edge to the top of the first line.
    static let topInset: CGFloat = 6

    /// Line-to-line advance used by both surfaces.
    static func lineAdvance(fontSize: CGFloat) -> CGFloat {
        fontSize + 3
    }

    /// Top edge of line `index` measured from the block's top edge. Line 0
    /// resolves to `topInset`, which is the same value the SwiftUI covering
    /// surface applies as its top padding.
    static func lineTopY(index: Int, fontSize: CGFloat) -> CGFloat {
        topInset + CGFloat(index) * lineAdvance(fontSize: fontSize)
    }
}

nonisolated enum TimelineSubtitleSegmentTextPresentationPolicy {
    static func isEditingSessionTarget(
        activeEditingSegmentID: UUID?,
        segmentID: UUID
    ) -> Bool {
        activeEditingSegmentID == segmentID
    }

    static func usesRetainedStaticTextLayer(
        requested: Bool,
        isEditingSessionTarget: Bool
    ) -> Bool {
        requested && !isEditingSessionTarget
    }

    static func renderedText(from displayLines: [String]) -> String {
        displayLines.joined(separator: "\n")
    }

    static func lineLimit(
        for displayLines: [String],
        softWrapLineLimit: Int?
    ) -> Int {
        max(1, softWrapLineLimit ?? displayLines.count)
    }

    static func retainedStaticDisplayLines(_ displayLines: [String]) -> [String] {
        displayLines
    }

    static func maximumVisibleLineCount(
        blockHeight: CGFloat,
        fontSize: CGFloat
    ) -> Int {
        let usableHeight = max(1, blockHeight - 12)
        let lineAdvance = max(
            1,
            SegmentTimelineStaticTextGeometry.lineAdvance(fontSize: fontSize)
        )
        return max(1, Int(floor(usableHeight / lineAdvance)))
    }
}

struct TimelineSubtitleSegmentTextContentView: View {
    let text: String
    let displayLines: [String]?
    let hasUnsavedTextChange: Bool
    let hasRecognizedVoiceInputText: Bool
    let edgeInset: CGFloat
    var softWrapLineLimit: Int? = nil
    var textColorOverride: Color? = nil
    var isTopAligned = false
    /// Distance from this view's top edge to the first line. Surfaces that
    /// overlay the retained raster must pass
    /// `SegmentTimelineStaticTextGeometry.topInset`; the default only serves
    /// standalone tiles that have no retained surface underneath them.
    var topInset: CGFloat = 3

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let displayLines = displayLines ?? SubtitleLineDisplayPolicy.displayLines(for: text)
        Text(TimelineSubtitleSegmentTextPresentationPolicy.renderedText(from: displayLines))
            .lineLimit(
                TimelineSubtitleSegmentTextPresentationPolicy.lineLimit(
                    for: displayLines,
                    softWrapLineLimit: softWrapLineLimit
                )
            )
            .truncationMode(.tail)
            .minimumScaleFactor(0.65)
        .font(.system(size: EditorTextScaleMetrics.timelineFontSize(for: editorInterfaceSettings), weight: .medium))
        .foregroundStyle(timelineTextColor)
        .multilineTextAlignment(.leading)
        .padding(.leading, edgeInset)
        .padding(.trailing, edgeInset)
        .padding(.top, topInset)
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity,
            alignment: isTopAligned ? .topLeading : .leading
        )
    }

    private var timelineTextColor: Color {
        if let textColorOverride {
            return textColorOverride
        }
        return hasUnsavedTextChange
            ? (hasRecognizedVoiceInputText
                ? editorInterfaceSettings.palette.recognizedVoiceInputTextAccent
                : editorInterfaceSettings.palette.accentWarning)
            : editorInterfaceSettings.palette.primaryText
    }
}

struct TimelineSubtitleSegmentStaticTileView: View {
    let text: String
    let isActive: Bool
    let hasUnsavedTextChange: Bool
    let edgeInset: CGFloat
    var softWrapLineLimit: Int? = nil
    var textColorOverride: Color? = nil

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: text)
        let style = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: isActive ? segment.id : nil,
            selectedSubtitleID: isActive ? segment.id : nil,
            editingSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: editorInterfaceSettings.palette
        )

        TimelineSubtitleSegmentTextContentView(
            text: text,
            displayLines: nil,
            hasUnsavedTextChange: hasUnsavedTextChange,
            hasRecognizedVoiceInputText: false,
            edgeInset: edgeInset,
            softWrapLineLimit: softWrapLineLimit,
            textColorOverride: textColorOverride
        )
        .background(style.fill)
        .overlay {
            if style.usesDashedStroke {
                RoundedRectangle(cornerRadius: 0)
                    .stroke(
                        style.stroke,
                        style: StrokeStyle(lineWidth: style.lineWidth, dash: [4, 3], dashPhase: 0)
                    )
            } else {
                RoundedRectangle(cornerRadius: 0)
                    .stroke(style.stroke, lineWidth: style.lineWidth)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
