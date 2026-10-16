import SwiftUI

struct SRTDocumentPreviewView: View {
    @ObservedObject var coordinator: SRTDocumentPreviewCoordinator
    let palette: EditorChromePalette
    @Environment(\.appUILocalization) private var localization

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(localization.text(AppUIStrings.srtDocumentPreviewTitle))
                        .font(.system(size: TaptionTypographyMetrics.panelTitleFontSize, weight: .semibold))
                    Text(coordinator.session?.filename ?? "")
                        .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                        .lineLimit(2)
                }
                Spacer()
                Button { coordinator.close() } label: {
                    Text(localization.text(AppUIStrings.srtDocumentPreviewClose))
                        .font(.system(size: TaptionTypographyMetrics.buttonFontSize, weight: .semibold))
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.accentPrimary)
                .accessibilityIdentifier("button.srt_preview.close")
            }
            .padding()
            Divider().overlay(palette.border)
            if let session = coordinator.session {
                switch session.state {
                case .loading:
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                case let .failed(error):
                    Text(localization.text(error == .tooLarge
                        ? AppUIStrings.srtDocumentPreviewTooLarge : AppUIStrings.srtDocumentPreviewFailed))
                        .padding().frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityIdentifier("label.srt_preview.error")
                case let .loaded(document):
                    Text(localization.text(AppUIStrings.srtDocumentPreviewReadOnly))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                        .foregroundStyle(palette.secondaryText).padding(12)
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 16) {
                            ForEach(document.cues) { cue in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(verbatim: "\(cue.number) · \(timestamp(cue.start)) → \(timestamp(cue.end))")
                                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize).monospacedDigit())
                                        .foregroundStyle(palette.secondaryText)
                                    Text(cue.text)
                                        .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                                        .textSelection(.enabled)
                                        .accessibilityIdentifier("label.srt_preview.cue.\(cue.id)")
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }.padding()
                    }
                    .accessibilityIdentifier("list.srt_preview.cues")
                }
            }
        }
        .foregroundStyle(palette.primaryText)
        .background(palette.panelBackground)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.srt_preview")
    }

    private func timestamp(_ value: TimeInterval) -> String {
        let milliseconds = Int((value * 1_000).rounded())
        return String(format: "%02d:%02d:%02d,%03d", milliseconds / 3_600_000,
            milliseconds / 60_000 % 60, milliseconds / 1_000 % 60, milliseconds % 1_000)
    }
}
