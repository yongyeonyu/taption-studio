import SwiftUI

/// iPhone bottom sheet shared by the editor's phone popups (IPHN019A1).
///
/// A phone popup used to float as a centered card whose footer sat over the
/// scroll content without a backdrop, so the last rows collided with it. The
/// sheet is full width, rises from the bottom edge, sizes to its content up to
/// `maximumHeightFraction` of the container, and keeps any footer on an opaque
/// band with a top hairline so content can never show through it. Dragging the
/// grabber or header down, or tapping the scrim, dismisses it.
///
/// Colors and spacing come from the editor palette and the popup metrics only;
/// the sheet adds no copy of its own.
struct TaptionPhoneSheet<Header: View, Content: View, Footer: View>: View {
    let accessibilityID: String
    var maximumHeightFraction: CGFloat = 0.86
    let onDismiss: () -> Void
    @ViewBuilder let header: () -> Header
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footer: () -> Footer

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var contentHeight: CGFloat = 0
    @State private var dragOffset: CGFloat = 0

    /// How far the sheet must travel down before a release dismisses it.
    static var dismissDragDistance: CGFloat { 80 }

    var body: some View {
        let palette = editorInterfaceSettings.palette
        ZStack(alignment: .bottom) {
            palette.overlayScrim
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            GeometryReader { proxy in
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    sheet(
                        palette: palette,
                        containerHeight: proxy.size.height,
                        bottomSafeInset: proxy.safeAreaInsets.bottom
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(accessibilityID)
    }

    /// The sheet can be hosted edge to edge; `bottomSafeInset` keeps the last
    /// row or the footer clear of the home indicator either way.
    private func sheet(
        palette: EditorChromePalette,
        containerHeight: CGFloat,
        bottomSafeInset: CGFloat
    ) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: TaptionPopupMetrics.rowSpacing) {
                Capsule()
                    .fill(palette.mutedText.opacity(0.45))
                    .frame(width: 36, height: 5)
                    .padding(.top, TaptionPopupMetrics.rowSpacing)
                    .accessibilityHidden(true)
                header()
                    .padding(.horizontal, TaptionPopupMetrics.contentPadding)
            }
            .padding(.bottom, TaptionPopupMetrics.rowSpacing)
            .contentShape(Rectangle())
            .gesture(dismissDrag)

            Divider().overlay(palette.decorativeDivider)

            ScrollView(.vertical, showsIndicators: true) {
                content()
                    .padding(TaptionPopupMetrics.contentPadding)
                    .padding(.bottom, Footer.self == EmptyView.self ? bottomSafeInset : 0)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                        contentHeight = $0
                    }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: scrollHeight(containerHeight: containerHeight))

            if Footer.self != EmptyView.self {
                VStack(spacing: 0) {
                    Divider().overlay(palette.decorativeDivider)
                    footer()
                        .padding(.horizontal, TaptionPopupMetrics.contentPadding)
                        .padding(.vertical, TaptionPopupMetrics.rowSpacing)
                        .padding(.bottom, bottomSafeInset)
                }
                .background(palette.cardBackground)
            }
        }
        .frame(maxWidth: .infinity)
        .background(palette.cardBackground.ignoresSafeArea(edges: .bottom))
        .clipShape(
            UnevenRoundedRectangle(
                topLeadingRadius: TaptionDesignMetrics.cardCornerRadius,
                topTrailingRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
        .overlay(alignment: .top) {
            UnevenRoundedRectangle(
                topLeadingRadius: TaptionDesignMetrics.cardCornerRadius,
                topTrailingRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
            .stroke(palette.cardBorder, lineWidth: TaptionDesignMetrics.popupBorderWidth)
            .allowsHitTesting(false)
        }
        .shadow(
            color: palette.floatingCardShadow,
            radius: TaptionDesignMetrics.cardShadowRadius,
            x: 0,
            y: -TaptionDesignMetrics.cardShadowOffsetY
        )
        .offset(y: dragOffset)
        .transition(.move(edge: .bottom))
    }

    /// Content height up to the share of the container left after the grabber,
    /// header and footer bands; the rest scrolls.
    private func scrollHeight(containerHeight: CGFloat) -> CGFloat {
        let chrome = TaptionPopupMetrics.rowHeight * 2 + TaptionPopupMetrics.contentPadding * 2
        let available = max(TaptionPopupMetrics.rowHeight * 2, containerHeight * maximumHeightFraction - chrome)
        return min(max(contentHeight, TaptionPopupMetrics.rowHeight), available)
    }

    private var dismissDrag: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                dragOffset = max(0, value.translation.height)
            }
            .onEnded { value in
                if value.translation.height > Self.dismissDragDistance {
                    onDismiss()
                }
                withAnimation(.easeOut(duration: 0.18)) { dragOffset = 0 }
            }
    }
}

extension TaptionPhoneSheet where Footer == EmptyView {
    init(
        accessibilityID: String,
        maximumHeightFraction: CGFloat = 0.86,
        onDismiss: @escaping () -> Void,
        @ViewBuilder header: @escaping () -> Header,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(
            accessibilityID: accessibilityID,
            maximumHeightFraction: maximumHeightFraction,
            onDismiss: onDismiss,
            header: header,
            content: content,
            footer: { EmptyView() }
        )
    }
}
