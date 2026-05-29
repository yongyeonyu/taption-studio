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
            let parts = SubtitleTextSlice.parts(in: originalText, at: cursor)
            let ratio = SubtitleTextSlice.separatorRatio(cursor: cursor, textLength: originalText.count)
            let separatorX = max(22, min(width - 22, width * ratio))

            ZStack(alignment: .leading) {
                let halfWidth = max(0, (width - 20) / 2)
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
                .padding(.horizontal, 0)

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
            .padding(.horizontal, 12)
            .background(Color.white.opacity(0.035))
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(Color.white.opacity(0.16), lineWidth: 1))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        updateCursor(at: value.location.x, width: width)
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
        let nextCursor = SubtitleTextSlice.cursor(
            in: originalText,
            locationX: locationX,
            width: width
        )
        if nextCursor != cursor {
            cursor = nextCursor
        }
    }
}
