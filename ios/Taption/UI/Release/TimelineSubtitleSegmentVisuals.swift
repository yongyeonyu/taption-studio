import SwiftUI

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
        let lineAdvance = max(1, fontSize + 3)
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
        .padding(.top, 3)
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
