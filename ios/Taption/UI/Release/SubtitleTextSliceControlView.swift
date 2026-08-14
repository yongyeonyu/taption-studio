import SwiftUI

struct SubtitleTextSliceControlView: View {
    let originalText: String
    let controlHeight: CGFloat
    @Binding var cursor: Int
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    init(
        originalText: String,
        cursor: Binding<Int>,
        controlHeight: CGFloat = 76
    ) {
        self.originalText = originalText
        self.controlHeight = controlHeight
        _cursor = cursor
    }

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let height = max(proxy.size.height, 1)
            let horizontalInset: CGFloat = 12
            let contentWidth = max(1, width - (horizontalInset * 2))
            let separatorInset = min(44, max(30, contentWidth * 0.18))
            let parts = SubtitleTextSlice.parts(in: originalText, at: cursor)
            let ratio = SubtitleTextSlice.separatorRatio(cursor: cursor, textLength: originalText.count)
            let separatorLocalX = max(
                separatorInset,
                min(contentWidth - separatorInset, contentWidth * ratio)
            )
            let separatorX = horizontalInset + separatorLocalX
            let tileGap: CGFloat = 8
            let tileHeight = max(52, height - 12)
            let leftTileWidth = max(0, separatorLocalX - tileGap / 2)
            let rightTileWidth = max(0, contentWidth - separatorLocalX - tileGap / 2)

            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    TimelineSubtitleSegmentStaticTileView(
                        text: parts.left,
                        isActive: true,
                        hasUnsavedTextChange: false,
                        edgeInset: segmentEdgeInset(for: leftTileWidth),
                        softWrapLineLimit: 3,
                        textColorOverride: editorInterfaceSettings.palette.primaryText
                    )
                    .frame(width: leftTileWidth, height: tileHeight, alignment: .leading)

                    Color.clear
                        .frame(width: tileGap)

                    TimelineSubtitleSegmentStaticTileView(
                        text: parts.right,
                        isActive: false,
                        hasUnsavedTextChange: false,
                        edgeInset: segmentEdgeInset(for: rightTileWidth),
                        softWrapLineLimit: 3,
                        textColorOverride: editorInterfaceSettings.palette.primaryText
                    )
                    .frame(width: rightTileWidth, height: tileHeight, alignment: .leading)
                }
                .frame(width: contentWidth, height: tileHeight, alignment: .leading)
                .padding(.horizontal, horizontalInset)
                .position(x: width / 2, y: height / 2)

                Rectangle()
                    .fill(editorInterfaceSettings.palette.accentPrimary.opacity(0.88))
                    .frame(width: 1, height: height - 4)
                    .position(x: separatorX, y: height / 2)

                RoundedRectangle(cornerRadius: 2)
                    .fill(editorInterfaceSettings.palette.accentPrimary.opacity(0.96))
                    .frame(width: 12, height: 12)
                    .rotationEffect(.degrees(45))
                    .overlay(
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(editorInterfaceSettings.palette.chromeOutline(0.58), lineWidth: 1)
                            .rotationEffect(.degrees(45))
                    )
                    .position(x: separatorX, y: 7)
            }
            .frame(width: width, height: height)
            .background(editorInterfaceSettings.palette.chromeWash(0.035))
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
                .stroke(editorInterfaceSettings.palette.cardBorder, lineWidth: 1)
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        updateCursor(
                            at: value.location.x - horizontalInset,
                            width: contentWidth
                        )
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                appUILocalization.text("Original subtitle text slice")
            )
            .accessibilityValue("\(parts.left) | \(parts.right)")
            .accessibilityIdentifier("control.subtitle_text_slice")
        }
        .frame(height: controlHeight)
    }

    private func updateCursor(at locationX: CGFloat, width: CGFloat) {
        let clampedLocationX = max(0, min(width, locationX))
        let nextCursor = SubtitleTextSlice.cursor(
            in: originalText,
            locationX: clampedLocationX,
            width: width
        )
        if nextCursor != cursor {
            cursor = nextCursor
        }
    }

    private func segmentEdgeInset(for tileWidth: CGFloat) -> CGFloat {
        let maxInset = tileWidth * 0.4
        return min(maxInset, min(32, max(14, tileWidth * 0.18)))
    }
}
