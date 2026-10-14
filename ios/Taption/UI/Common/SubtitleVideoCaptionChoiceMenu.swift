import SwiftUI

nonisolated enum SubtitleVideoCaptionChoice: String, Sendable {
    case reuse, regenerate
}

struct SubtitleVideoCaptionChoiceMenu: View {
    let isQueue: Bool
    let choose: (SubtitleVideoCaptionChoice) -> Void
    let cancel: () -> Void
    @Environment(\.appUILocalization) private var localization
    @Environment(\.editorInterfaceSettings) private var settings

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.actionSpacing) {
            Text(localization.text(isQueue ? BatchCaptionQueueStrings.captionChoiceQueueMessage
                : BatchCaptionQueueStrings.captionChoiceEditorMessage))
                .font(.system(size: TaptionPopupMetrics.metadataFontSize))
                .foregroundStyle(settings.palette.controlIslandPrimaryText.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
            TaptionPopupCommandRow(title: localization.text(BatchCaptionQueueStrings.reuseCaptions),
                systemImage: "captions.bubble") { choose(.reuse) }
                .accessibilityIdentifier("button.caption_output.reuse")
            TaptionPopupCommandRow(title: localization.text(BatchCaptionQueueStrings.regenerateCaptions),
                systemImage: "arrow.clockwise") { choose(.regenerate) }
                .accessibilityIdentifier("button.caption_output.regenerate")
            TaptionPopupCommandRow(title: localization.text(AppUIStrings.commonCancelTitle),
                systemImage: "xmark", action: cancel)
                .accessibilityIdentifier("button.caption_output.cancel")
        }
    }
}
