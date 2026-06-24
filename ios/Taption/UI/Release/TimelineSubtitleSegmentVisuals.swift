import SwiftUI

struct TimelineSubtitleSegmentTextContentView: View {
    let text: String
    let hasUnsavedTextChange: Bool
    let hasRecognizedVoiceInputText: Bool
    let edgeInset: CGFloat
    var softWrapLineLimit: Int? = nil

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let displayLines = SubtitleLineDisplayPolicy.displayLines(for: text)
        VStack(alignment: .leading, spacing: 1) {
            if let softWrapLineLimit {
                Text(displayLines.joined(separator: "\n"))
                    .lineLimit(max(1, softWrapLineLimit))
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(Array(displayLines.enumerated()), id: \.offset) { _, line in
                    Text(line.isEmpty ? " " : line)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .font(.system(size: EditorTextScaleMetrics.timelineFontSize(for: editorInterfaceSettings), weight: .medium))
        .foregroundStyle(timelineTextColor)
        .multilineTextAlignment(.leading)
        .padding(.leading, edgeInset)
        .padding(.trailing, edgeInset)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var timelineTextColor: Color {
        hasUnsavedTextChange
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
            hasUnsavedTextChange: hasUnsavedTextChange,
            hasRecognizedVoiceInputText: false,
            edgeInset: edgeInset,
            softWrapLineLimit: softWrapLineLimit
        )
        .background(style.fill)
        .overlay {
            if style.usesDashedStroke {
                RoundedRectangle(cornerRadius: 0)
                    .stroke(
                        style.stroke,
                        style: StrokeStyle(
                            lineWidth: style.lineWidth,
                            lineCap: .round,
                            lineJoin: .round,
                            dash: [1, 5],
                            dashPhase: 0
                        )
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
