import SwiftUI

struct SubtitleTextSliceControlView: View {
    let originalText: String
    let controlHeight: CGFloat
    let textFontSize: CGFloat
    let textTracking: CGFloat
    @Binding var cursor: Int

    init(
        originalText: String,
        cursor: Binding<Int>,
        controlHeight: CGFloat = 76,
        textFontSize: CGFloat = 14,
        textTracking: CGFloat = 0
    ) {
        self.originalText = originalText
        self.controlHeight = controlHeight
        self.textFontSize = textFontSize
        self.textTracking = textTracking
        _cursor = cursor
    }

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let height = max(proxy.size.height, 1)
            let horizontalInset: CGFloat = 12
            let contentWidth = max(1, width - (horizontalInset * 2))
            let separatorInset = min(22, max(2, contentWidth / 2))
            let parts = SubtitleTextSlice.parts(in: originalText, at: cursor)
            let ratio = SubtitleTextSlice.separatorRatio(cursor: cursor, textLength: originalText.count)
            let separatorLocalX = max(
                separatorInset,
                min(contentWidth - separatorInset, contentWidth * ratio)
            )
            let separatorX = horizontalInset + separatorLocalX

            ZStack(alignment: .leading) {
                let halfWidth = max(0, (contentWidth - 20) / 2)
                HStack(spacing: 0) {
                    sliceText(parts.left, frameAlignment: .trailing, textAlignment: .trailing)
                        .frame(width: halfWidth, alignment: .trailing)
                        .clipped()
                        .allowsHitTesting(false)

                    Color.clear
                        .frame(width: 20)

                    sliceText(parts.right, frameAlignment: .leading, textAlignment: .leading)
                        .frame(width: halfWidth, alignment: .leading)
                        .clipped()
                        .allowsHitTesting(false)
                }
                .frame(width: contentWidth, height: height, alignment: .leading)
                .padding(.horizontal, horizontalInset)

                Rectangle()
                    .fill(Color.cyan.opacity(0.88))
                    .frame(width: 1, height: height - 4)
                    .position(x: separatorX, y: height / 2)

                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.cyan.opacity(0.96))
                    .frame(width: 12, height: 12)
                    .rotationEffect(.degrees(45))
                    .overlay(
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(Color.white.opacity(0.58), lineWidth: 1)
                            .rotationEffect(.degrees(45))
                    )
                    .position(x: separatorX, y: 7)
            }
            .frame(width: width, height: height)
            .background(Color.white.opacity(0.035))
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(Color.white.opacity(0.16), lineWidth: 1))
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
            .accessibilityLabel("Original subtitle text slice")
            .accessibilityValue("\(parts.left) | \(parts.right)")
            .accessibilityIdentifier("control.subtitle_text_slice")
        }
        .frame(height: controlHeight)
    }

    private func sliceText(
        _ text: String,
        frameAlignment: Alignment,
        textAlignment: TextAlignment
    ) -> some View {
        Text(text.isEmpty ? " " : text)
            .font(.system(size: textFontSize, weight: .medium))
            .tracking(textTracking)
            .foregroundStyle(Color.white.opacity(0.9))
            .lineLimit(2)
            .multilineTextAlignment(textAlignment)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: frameAlignment)
            .padding(.vertical, 10)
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
}
