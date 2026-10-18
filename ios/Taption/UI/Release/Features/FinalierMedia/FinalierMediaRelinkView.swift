import SwiftUI

/// Missing-media sheet for the open `.finalier` project: one "Locate…" per
/// unresolved record plus Consolidate Media. Renders `finalierMediaRelinkRequest`
/// only; every mutation goes through the model. Mounted by the editor host.
struct FinalierMediaRelinkView: View {
    @ObservedObject var model: ContentViewModel
    @Environment(\.appUILocalization) private var localization
    @Environment(\.editorInterfaceSettings) private var settings
    @State private var locatingMediaID: UUID?

    var body: some View {
        if let request = model.finalierMediaRelinkRequest {
            VStack(alignment: .leading, spacing: TaptionPopupMetrics.actionSpacing) {
                Text(localization.text(AppUIStrings.finalierMediaRelinkTitle))
                    .font(.system(size: TaptionTypographyMetrics.panelTitleFontSize, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(localization.text(AppUIStrings.finalierMediaRelinkMessage))
                    .foregroundStyle(settings.palette.secondaryText)
                ForEach(request.items) { item in
                    HStack(alignment: .firstTextBaseline, spacing: TaptionPopupMetrics.actionSpacing) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.fileName).lineLimit(1).truncationMode(.middle)
                            if let path = item.lastKnownPath {
                                Text(localization.text(AppUIStrings.finalierMediaLastKnownPathLabel,
                                    replacements: ["{path}": path]))
                                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                                .foregroundStyle(settings.palette.secondaryText)
                                .lineLimit(2)
                                .truncationMode(.middle)
                            }
                        }
                        Spacer(minLength: 0)
                        Button(localization.text(AppUIStrings.finalierMediaRelinkLocateButton)) {
                            locatingMediaID = item.mediaID
                        }
                        .disabled(request.isWorking)
                        .accessibilityIdentifier("button.finalier_media.locate.\(item.mediaID.uuidString.lowercased())")
                    }
                }
                if request.isWorking {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text(localization.text(request.workingMessage ?? "", replacements: request.messageReplacements))
                    }
                    .accessibilityIdentifier("label.finalier_media.working")
                } else if let message = request.message {
                    Text(localization.text(message, replacements: request.messageReplacements))
                        .foregroundStyle(settings.palette.accentWarning)
                        .accessibilityIdentifier("label.finalier_media.message")
                }
                Text(localization.text(AppUIStrings.finalierMediaConsolidateMessage))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                    .foregroundStyle(settings.palette.secondaryText)
                HStack {
                    SettingsPopupFooterActionButton(
                        title: localization.text(AppUIStrings.finalierMediaConsolidateButton),
                        accessibilityID: "button.finalier_media.consolidate",
                        isProminent: false
                    ) { Task { await model.consolidateFinalierMedia() } }
                    .disabled(request.isWorking)
                    SettingsPopupFooterActionButton(
                        title: localization.text(AppUIStrings.finalierMediaRelinkLaterButton),
                        accessibilityID: "button.finalier_media.later",
                        isProminent: true
                    ) { model.dismissFinalierMediaRelink() }
                    .disabled(request.isWorking)
                }
            }
            .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
            .foregroundStyle(settings.palette.primaryText)
            .padding(TaptionPopupMetrics.contentPadding)
            .fileImporter(
                isPresented: Binding(
                    get: { locatingMediaID != nil },
                    set: { if !$0 { locatingMediaID = nil } }
                ),
                allowedContentTypes: [.movie, .audiovisualContent, .audio],
                allowsMultipleSelection: false
            ) { result in
                guard let mediaID = locatingMediaID else { return }
                locatingMediaID = nil
                guard case .success(let urls) = result, let url = urls.first else { return }
                Task { await model.relinkFinalierMedia(mediaID: mediaID, to: url) }
            }
        }
    }
}
