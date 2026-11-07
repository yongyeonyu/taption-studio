import SwiftUI

/// Host overlay for the Review Package popup (`REVPKG1104`). Observes the
/// feature coordinator directly so `ContentView` mounts it once; renders
/// nothing while no popup is requested and listens for the menu intent.
struct ReviewPackageOverlayView: View {
    @ObservedObject var coordinator: ReviewPackageCoordinator
    let isEnabled: Bool
    let onPresent: () -> Void
    @Environment(\.editorInterfaceSettings) private var settings

    var body: some View {
        ZStack {
            Color.clear
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)
            if isEnabled, let state = coordinator.state {
                Color.black.opacity(TaptionDesignMetrics.modalScrimOpacity)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
                    .onTapGesture { coordinator.dismiss() }
                ReviewPackageView(coordinator: coordinator, state: state)
                    .shadow(color: Color.black.opacity(0.7), radius: 18, x: 0, y: 10)
            }
        }
        .background {
            if isEnabled, coordinator.state != nil {
                VideoSurfaceControlExclusion().ignoresSafeArea()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .taptionPresentReviewPackage)) { _ in
            guard isEnabled else { return }
            onPresent()
        }
    }
}

/// The popup card. Renders `ReviewPackageState` only; every mutation goes
/// through the coordinator. Sized to the viewport, never a fixed width.
struct ReviewPackageView: View {
    @ObservedObject var coordinator: ReviewPackageCoordinator
    let state: ReviewPackageState

    @Environment(\.appUILocalization) private var localization
    @Environment(\.editorInterfaceSettings) private var settings

    private enum Layout {
        static let cardMaxWidth: CGFloat = 620
        static let screenMargin: CGFloat = 16
        static let commentsMaxHeight: CGFloat = 240
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
            header
            Divider().overlay(settings.palette.decorativeDivider)
            if state.hasProject {
                exportSection
                Divider().overlay(settings.palette.decorativeDivider)
                commentsSection
            } else {
                Text(localization.text(state.message ?? AppUIStrings.reviewPackageNoProjectMessage))
                    .foregroundStyle(settings.palette.secondaryText)
                    .accessibilityIdentifier("label.review_package.empty")
            }
            if state.hasProject { statusLine }
            footer
        }
        .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
        .foregroundStyle(settings.palette.primaryText)
        .padding(TaptionPopupMetrics.contentPadding)
        // IPHNUX1107: a full-width bottom sheet on iPhone.
        .frame(maxWidth: UIDevice.current.userInterfaceIdiom == .phone ? .infinity : Layout.cardMaxWidth, alignment: .topLeading)
        .taptionMainScreenPopupChrome(palette: settings.palette)
        .padding(.horizontal, UIDevice.current.userInterfaceIdiom == .phone ? 0 : Layout.screenMargin)
        .taptionPhoneSheetPlacement(
            isActive: UIDevice.current.userInterfaceIdiom == .phone,
            palette: settings.palette,
            onDismiss: { coordinator.dismiss() }
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.review_package")
        .fileImporter(
            isPresented: Binding(
                get: { state.isImportPickerPresented },
                set: { if !$0 { coordinator.importPickerDismissed() } }
            ),
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else {
                coordinator.importPickerDismissed()
                return
            }
            coordinator.importComments(from: url)
        }
        .sheet(
            item: Binding(
                get: { state.shareItem },
                set: { if $0 == nil { coordinator.shareFinished() } }
            )
        ) { item in
            DiagnosticsLogShareSheet(fileURL: item.fileURL)
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack(spacing: TaptionPopupMetrics.sectionSpacing) {
            Image(systemName: "text.bubble")
                .font(.system(size: TaptionPopupMetrics.iconSlotWidth, weight: .semibold))
                .foregroundStyle(settings.palette.accentPrimary)
            Text(localization.text(AppUIStrings.reviewPackageTitle))
                .taptionPopupTextStyle(.title, palette: settings.palette)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("label.review_package.title")
            Spacer(minLength: 4)
            Button(action: { coordinator.dismiss() }) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(settings.palette.secondaryText)
                    .frame(
                        width: TaptionControlMetrics.minimumTouchTargetHeight,
                        height: TaptionControlMetrics.minimumTouchTargetHeight
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(state.isWorking)
            .accessibilityLabel(localization.text(AppUIStrings.reviewPackageCloseButton))
            .accessibilityIdentifier("button.review_package.close")
        }
    }

    private var exportSection: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            Text(localization.text(AppUIStrings.reviewPackageIntro))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(settings.palette.secondaryText)
            Text(localization.text(AppUIStrings.reviewPackageContentsTitle))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                .accessibilityIdentifier("label.review_package.contents_title")
            Toggle(
                localization.text(AppUIStrings.reviewPackageIncludeCaptionsToggle),
                isOn: Binding(
                    get: { state.options.includesCaptions },
                    set: { coordinator.setIncludesCaptions($0) }
                )
            )
            .disabled(state.isWorking)
            .accessibilityIdentifier("toggle.review_package.captions")
            Toggle(
                localization.text(AppUIStrings.reviewPackageIncludeMediaToggle),
                isOn: Binding(
                    get: { state.options.includesMedia },
                    set: { coordinator.setIncludesMedia($0) }
                )
            )
            .disabled(state.isWorking || state.media.isEmpty)
            .accessibilityIdentifier("toggle.review_package.media")
            Text(contentsStatement)
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(settings.palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("label.review_package.contents")
            HStack {
                Spacer(minLength: 0)
                SettingsPopupFooterActionButton(
                    title: localization.text(AppUIStrings.reviewPackageExportButton),
                    accessibilityID: "button.review_package.export",
                    isProminent: true
                ) { coordinator.export(copy: ReviewPackageCopy.resolved(localization)) }
                .disabled(state.isWorking || state.shareItem != nil)
            }
        }
    }

    private var contentsStatement: String {
        var parts = [localization.text(AppUIStrings.reviewPackageContentsBase)]
        parts.append(localization.text(state.options.includesCaptions
            ? AppUIStrings.reviewPackageContentsCaptions
            : AppUIStrings.reviewPackageContentsNoCaptions))
        if state.options.includesMedia, !state.media.isEmpty {
            parts.append(localization.text(
                AppUIStrings.reviewPackageContentsMediaTemplate,
                replacements: [
                    "{count}": String(state.media.count),
                    "{bytes}": ByteCountFormatter.string(fromByteCount: state.mediaByteCount, countStyle: .file)
                ]
            ))
        } else if state.media.isEmpty, !state.isLoadingMedia {
            parts.append(localization.text(AppUIStrings.reviewPackageContentsMediaUnavailable))
        } else {
            parts.append(localization.text(AppUIStrings.reviewPackageContentsNoMedia))
        }
        return parts.joined(separator: " ")
    }

    private var commentsSection: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Text(localization.text(AppUIStrings.reviewPackageCommentsTitle))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                    .accessibilityIdentifier("label.review_package.comments_title")
                Spacer(minLength: 0)
                if !state.comments.isEmpty {
                    Button(localization.text(AppUIStrings.reviewPackageClearButton)) {
                        coordinator.removeAllComments()
                    }
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                    .foregroundStyle(settings.palette.destructiveAccent)
                    .disabled(state.isWorking)
                    .accessibilityIdentifier("button.review_package.clear_comments")
                }
                SettingsPopupFooterActionButton(
                    title: localization.text(AppUIStrings.reviewPackageImportButton),
                    accessibilityID: "button.review_package.import",
                    isProminent: false
                ) { coordinator.requestImport() }
                .disabled(state.isWorking)
            }
            if state.comments.isEmpty {
                Text(localization.text(AppUIStrings.reviewPackageCommentsEmpty))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                    .foregroundStyle(settings.palette.secondaryText)
                    .accessibilityIdentifier("label.review_package.comments_empty")
            } else {
                if state.conflictCount > 0 {
                    Text(localization.text(AppUIStrings.reviewPackageConflictNote))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                        .foregroundStyle(settings.palette.accentWarning)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("label.review_package.conflict_note")
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                        ForEach(state.comments) { record in
                            commentRow(record)
                        }
                    }
                }
                .frame(maxHeight: Layout.commentsMaxHeight)
            }
        }
    }

    private func commentRow(_ record: ReviewCommentRecord) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Text(anchorText(record))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                    .lineLimit(1)
                Text(localization.text(statusSource(record.status)))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                    .foregroundStyle(record.status == .current || record.status == .general
                        ? settings.palette.secondaryText
                        : settings.palette.accentWarning)
                    .lineLimit(1)
                    .accessibilityIdentifier("label.review_package.comment_status.\(record.id.uuidString.lowercased())")
            }
            Text(record.comment.text)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
            Text(record.reviewer.isEmpty ? localization.text(AppUIStrings.reviewPackageReviewerUnknown) : record.reviewer)
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(settings.palette.secondaryText)
                .lineLimit(1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("row.review_package.comment.\(record.id.uuidString.lowercased())")
    }

    private func anchorText(_ record: ReviewCommentRecord) -> String {
        var parts: [String] = []
        if let cue = record.cue {
            parts.append(localization.text(AppUIStrings.reviewPackageCueTemplate, replacements: ["{cue}": String(cue)]))
        }
        if let start = record.displayStartFrame, let end = record.displayEndFrame {
            parts.append(localization.text(
                AppUIStrings.reviewPackageFramesTemplate,
                replacements: ["{start}": String(start), "{end}": String(end)]
            ))
        }
        return parts.joined(separator: " · ")
    }

    private func statusSource(_ status: ReviewCommentStatus) -> String {
        switch status {
        case .current: return AppUIStrings.reviewPackageStatusCurrent
        case .changed: return AppUIStrings.reviewPackageStatusChanged
        case .vanished: return AppUIStrings.reviewPackageStatusVanished
        case .general: return AppUIStrings.reviewPackageStatusGeneral
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        if state.isWorking {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                ProgressView().controlSize(.small)
                Text(localization.text(state.workingMessage ?? ""))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
            }
            .accessibilityIdentifier("label.review_package.working")
        } else if let message = state.message {
            Text(localization.text(message, replacements: state.messageReplacements))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(settings.palette.accentWarning)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("label.review_package.message")
        }
    }

    private var footer: some View {
        HStack {
            Spacer(minLength: 0)
            SettingsPopupFooterActionButton(
                title: localization.text(AppUIStrings.reviewPackageCloseButton),
                accessibilityID: "button.review_package.done",
                isProminent: true
            ) { coordinator.dismiss() }
            .disabled(state.isWorking)
        }
    }
}
