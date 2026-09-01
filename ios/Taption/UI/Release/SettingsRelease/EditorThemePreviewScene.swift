import SwiftUI

/// A read-only, representative editor surface for the custom-theme draft.
/// It intentionally resolves every color through the regular app palette
/// adapter, so the preview cannot become a second theme system.
struct EditorThemePreviewScene: View {
    let palette: EditorChromePalette
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var scale: CGFloat = 1
    @State private var committedScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var committedOffset: CGSize = .zero

    private var percent: Int { Int((scale * 100).rounded()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(previewText(AppUIStrings.settingsAccentThemePreviewTitle))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                Spacer(minLength: 2)
                Button(previewText(AppUIStrings.settingsAccentThemePreviewFitTitle), action: fit)
                Button(previewText(AppUIStrings.settingsAccentThemePreviewResetTitle), action: reset)
                Button(action: zoomIn) {
                    Image(systemName: "plus")
                }
                    .accessibilityLabel(previewText(AppUIStrings.settingsAccentThemePreviewZoomInTitle))
                Button(action: zoomOut) {
                    Image(systemName: "minus")
                }
                    .accessibilityLabel(previewText(AppUIStrings.settingsAccentThemePreviewZoomOutTitle))
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(palette.primaryText)

            ZStack {
                previewContent
                    .scaleEffect(scale)
                    .offset(offset)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { value in
                                scale = boundedScale(committedScale * value)
                            }
                            .onEnded { _ in committedScale = scale }
                    )
                    .simultaneousGesture(
                        DragGesture()
                            .onChanged { value in
                                offset = boundedOffset(
                                    CGSize(
                                        width: committedOffset.width + value.translation.width,
                                        height: committedOffset.height + value.translation.height
                                    )
                                )
                            }
                            .onEnded { _ in committedOffset = offset }
                    )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .background(palette.surfaceRecessed)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(previewText(AppUIStrings.settingsAccentThemePreviewAccessibilityLabel))
            .accessibilityValue(
                appUILocalization.text(
                    AppUIStrings.settingsAccentThemePreviewZoomValueTemplate,
                    replacements: ["{percent}": String(percent)]
                )
            )
        }
        .padding(10)
        .background(palette.panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    private var previewContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                Circle().fill(palette.destructiveAccent).frame(width: 7, height: 7)
                Text("Taption Studio")
                    .font(.system(size: 9, weight: .semibold))
                Spacer()
                Image(systemName: "ellipsis")
            }
            .foregroundStyle(palette.primaryText)
            .padding(8)
            .background(palette.topMenuBarBackground)

            VStack(alignment: .leading, spacing: 7) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(palette.surfaceRecessed)
                    .frame(height: 66)
                    .overlay {
                        Image(systemName: "play.fill")
                            .foregroundStyle(palette.accentOnPrimary)
                            .padding(9)
                            .background(palette.accentPrimaryStrongFill)
                            .clipShape(Circle())
                    }

                Text(previewText(AppUIStrings.settingsAccentThemePreviewSubtitle))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.selectedControlFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(palette.accentPrimaryBorder, lineWidth: 1)
                    )

                HStack(spacing: 2) {
                    ForEach(0..<22, id: \.self) { index in
                        Capsule()
                            .fill(index % 4 == 0 ? palette.waveformAccent : palette.inactiveWaveformAccent)
                            .frame(width: 2, height: CGFloat(8 + (index * 7) % 19))
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 28)
                .background(palette.toolbarBackground)

                HStack(spacing: 5) {
                    ForEach(Array([
                        palette.accentPrimary,
                        palette.accentWarning,
                        palette.destructiveAccent
                    ].enumerated()), id: \.offset) { _, color in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(color)
                            .frame(height: 9)
                    }
                }
                .padding(.vertical, 7)
                .padding(.horizontal, 6)
                .background(palette.touchWidgetBase)

                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(previewText(AppUIStrings.settingsAccentThemePreviewPopup))
                    Spacer()
                    Image(systemName: "checkmark.circle.fill")
                }
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(palette.controlIslandPrimaryText)
                .padding(7)
                .background(palette.controlIslandBackground)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
            .padding(9)
            .background(palette.appBackground)
        }
        .frame(width: 250)
    }

    private func boundedScale(_ value: CGFloat) -> CGFloat {
        min(2.5, max(0.65, value))
    }

    private func previewText(_ source: String) -> String {
        appUILocalization.text(source)
    }

    private func boundedOffset(_ value: CGSize) -> CGSize {
        CGSize(width: min(90, max(-90, value.width)), height: min(140, max(-140, value.height)))
    }

    private func fit() {
        scale = 1
        committedScale = 1
        offset = .zero
        committedOffset = .zero
    }

    private func reset() {
        scale = 1
        committedScale = 1
        offset = .zero
        committedOffset = .zero
    }

    private func zoomIn() {
        scale = boundedScale(scale + 0.1)
        committedScale = scale
    }

    private func zoomOut() {
        scale = boundedScale(scale - 0.1)
        committedScale = scale
    }
}
