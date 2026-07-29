import SwiftUI
import UIKit

/// Identifiable wrapper so the YouTube-chapters text can drive a popup
/// presentation. Distinct per export so re-exporting re-presents it.
struct ChapterExportShareItem: Identifiable, Equatable {
    let id = UUID()
    let text: String
}

/// Owner (07-18): the chapter block appears in an in-app popup with a
/// copy-pasteable text box — not a system share sheet — so it can be pasted
/// straight into a YouTube description. Dismisses on any outside tap, like
/// every other editor popup.
struct ChapterExportPopupView: View {
    let text: String
    let onCopy: () -> Void
    let onClose: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        ZStack {
            Color.black.opacity(0.58)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onClose)

            VStack(alignment: .leading, spacing: 12) {
                Text(appUILocalization.text(AppUIStrings.youTubeChaptersTitle))
                    .font(.system(size: TaptionControlMetrics.popupTitleFontSize, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))

                ScrollView {
                    Text(text)
                        .textSelection(.enabled)
                        .font(.system(size: 13, weight: .regular, design: .monospaced))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .frame(minHeight: 140, maxHeight: 260)
                .background(
                    editorInterfaceSettings.palette.scrollSurface(
                        replacingDark: editorInterfaceSettings.palette.chromeWash(0.055)
                    )
                )
                .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.16), lineWidth: 1))

                HStack(spacing: 10) {
                    Spacer(minLength: 0)
                    Button(appUILocalization.text(AppUIStrings.chapterExportCloseTitle), action: onClose)
                        .buttonStyle(.plain)
                        .font(.system(size: TaptionControlMetrics.textButtonFontSize, weight: .semibold))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
                        .frame(minWidth: 82, minHeight: TaptionControlMetrics.textButtonVisibleHeight)
                        .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.20), lineWidth: 1))
                        .accessibilityIdentifier("button.chapter_export.close")

                    Button {
                        onCopy()
                    } label: {
                        Text(appUILocalization.text(AppUIStrings.chapterExportCopyTitle))
                            .font(.system(size: TaptionControlMetrics.textButtonFontSize, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                            .frame(minWidth: 82, minHeight: TaptionControlMetrics.textButtonVisibleHeight)
                            .background(editorInterfaceSettings.palette.clipEmphasisAccent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.chapter_export.copy")
                }
            }
            .padding(16)
            .frame(maxWidth: 460)
            .background(editorInterfaceSettings.palette.floatingPopupSurface)
            .overlay(
                Rectangle().stroke(
                    editorInterfaceSettings.palette.clipEmphasisAccent.opacity(0.72),
                    lineWidth: 1
                )
            )
            .shadow(color: Color.black.opacity(0.52), radius: 26, x: 0, y: 16)
            .padding(.horizontal, 20)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.chapter_export")
    }
}

private struct ChapterExportPopupPresentationModifier: ViewModifier {
    @Binding var shareItem: ChapterExportShareItem?
    let onCopy: (String) -> Void

    func body(content: Content) -> some View {
        content.overlay {
            if let item = shareItem {
                ChapterExportPopupView(
                    text: item.text,
                    onCopy: { onCopy(item.text) },
                    onClose: { shareItem = nil }
                )
                .transition(.opacity)
            }
        }
    }
}

extension View {
    func chapterExportSharePresentation(
        shareItem: Binding<ChapterExportShareItem?>,
        onCopy: @escaping (String) -> Void
    ) -> some View {
        modifier(ChapterExportPopupPresentationModifier(shareItem: shareItem, onCopy: onCopy))
    }
}
