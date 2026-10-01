import SwiftUI

struct BatchCaptionQueueImportMenuView: View {
    enum Mode {
        case open
        case source
    }

    enum Source {
        case photos
        case files
        case folder
    }

    let mode: Mode
    let onOpenFiles: () -> Void
    let onOpenSource: (Source) -> Void
    let onChooseQueue: () -> Void
    let onCancel: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    init(
        mode: Mode,
        onOpenFiles: @escaping () -> Void,
        onOpenSource: @escaping (Source) -> Void,
        onChooseQueue: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.mode = mode
        self.onOpenFiles = onOpenFiles
        self.onOpenSource = onOpenSource
        self.onChooseQueue = onChooseQueue
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
            Text(appUILocalization.text(title))
                .taptionPopupTextStyle(.title, palette: editorInterfaceSettings.palette)

            VStack(spacing: TaptionPopupMetrics.rowSpacing) {
                switch mode {
                case .open:
                    commandRow(
                        BatchCaptionQueueStrings.normalOpenTitle,
                        symbol: "doc",
                        id: "open_files",
                        action: onOpenFiles
                    )
                    commandRow(
                        BatchCaptionQueueStrings.openTitle,
                        symbol: "list.bullet",
                        id: "open_queue",
                        action: onChooseQueue
                    )
                case .source:
                    commandRow(BatchCaptionQueueStrings.fromPhotos, symbol: "photo.on.rectangle", id: "photos") {
                        onOpenSource(.photos)
                    }
                    commandRow(BatchCaptionQueueStrings.fromFiles, symbol: "doc", id: "files") {
                        onOpenSource(.files)
                    }
                    commandRow(BatchCaptionQueueStrings.fromFolder, symbol: "folder", id: "folder") {
                        onOpenSource(.folder)
                    }
                }
            }
            .padding(TaptionPopupMetrics.contentPadding)
            .taptionMainScreenPopupSectionChrome(palette: editorInterfaceSettings.palette)

            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Spacer(minLength: 0)
                Button(appUILocalization.text(AppUIStrings.commonCancelTitle), action: onCancel)
                    .buttonStyle(.plain)
                    .foregroundStyle(TaptionPopupTextRole.action.color(palette: editorInterfaceSettings.palette))
                    .taptionButtonFamilyBox(.popupSecondary)
                    .background(editorInterfaceSettings.palette.subtleControlFill)
                    .taptionSoftControlChrome(border: editorInterfaceSettings.palette.chromeOutline(0.22))
                    .taptionButtonFamilyHitTarget(.popupSecondary)
                    .accessibilityIdentifier("button.batch_caption_queue.import.cancel")
            }
        }
        .padding(TaptionPopupMetrics.contentPadding)
        .frame(maxWidth: TaptionPopupMetrics.menuWidth)
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.batch_caption_queue.import")
    }

    private var title: String {
        switch mode {
        case .open: return BatchCaptionQueueStrings.normalOpenTitle
        case .source: return BatchCaptionQueueStrings.openTitle
        }
    }

    private func commandRow(
        _ source: String,
        symbol: String,
        id: String,
        action: @escaping () -> Void
    ) -> some View {
        TaptionPopupCommandRow(
            title: appUILocalization.text(source),
            systemImage: symbol,
            action: action
        )
        .taptionButtonFamilyHitTarget(.listRowAction)
        .accessibilityIdentifier("button.batch_caption_queue.import.\(id)")
    }
}
