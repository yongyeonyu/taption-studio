import SwiftUI
import FinalierProjectFormatKit

/// Host overlay for the Media Manager (`MEDMGR1104`). It observes the feature
/// coordinator directly so `ContentView` only mounts it once; it renders nothing
/// while no popup is requested and listens for the Project menu intent.
struct FinalierMediaManagerOverlayView: View {
    @ObservedObject var coordinator: FinalierMediaManagerCoordinator
    let isEnabled: Bool
    let cacheUsage: TaptionTemporaryWorkspaceUsage
    let onPresent: () -> Void
    let onClearCache: () -> Void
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
                FinalierMediaManagerView(
                    coordinator: coordinator,
                    state: state,
                    cacheUsage: cacheUsage,
                    onClearCache: onClearCache
                )
                .shadow(color: Color.black.opacity(0.7), radius: 18, x: 0, y: 10)
            }
        }
        // The video stage owns window-level pan/tap recognizers by geometry;
        // while the popup is open its whole surface opts out, so a tap on the
        // card or the scrim reaches the popup instead of the video underneath.
        .background {
            if isEnabled, coordinator.state != nil {
                VideoSurfaceControlExclusion().ignoresSafeArea()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .taptionPresentFinalierMediaManager)) { _ in
            guard isEnabled else { return }
            onPresent()
        }
    }
}

/// The popup card. Renders `FinalierMediaManagerState` only; every mutation
/// goes through the coordinator.
struct FinalierMediaManagerView: View {
    @ObservedObject var coordinator: FinalierMediaManagerCoordinator
    let state: FinalierMediaManagerState
    let cacheUsage: TaptionTemporaryWorkspaceUsage
    let onClearCache: () -> Void

    @Environment(\.appUILocalization) private var localization
    @Environment(\.editorInterfaceSettings) private var settings
    @State private var locatingMediaID: UUID?

    private enum Layout {
        static let cardWidth: CGFloat = 680
        static let screenMargin: CGFloat = 16
        static let listMaxHeight: CGFloat = 360
        static let columnWidth: CGFloat = 150
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
            header
            Divider().overlay(settings.palette.decorativeDivider)
            if let pending = state.pendingRelink {
                comparisonSection(pending)
            } else if let item = state.pendingRemovalItem {
                removalSection(item)
            } else {
                listSection
            }
            statusLine
            Divider().overlay(settings.palette.decorativeDivider)
            cacheRow
            footer
        }
        .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
        .foregroundStyle(settings.palette.primaryText)
        .padding(TaptionPopupMetrics.contentPadding)
        // IPHNUX1107: a full-width bottom sheet on iPhone.
        .frame(maxWidth: UIDevice.current.userInterfaceIdiom == .phone ? .infinity : Layout.cardWidth, alignment: .topLeading)
        .taptionMainScreenPopupChrome(palette: settings.palette)
        .padding(.horizontal, UIDevice.current.userInterfaceIdiom == .phone ? 0 : Layout.screenMargin)
        .taptionPhoneSheetPlacement(
            isActive: UIDevice.current.userInterfaceIdiom == .phone,
            palette: settings.palette,
            onDismiss: { coordinator.dismiss() }
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.finalier_media_manager")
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
            coordinator.beginRelink(mediaID: mediaID, candidate: url)
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack(spacing: TaptionPopupMetrics.sectionSpacing) {
            Image(systemName: "film.stack")
                .font(.system(size: TaptionPopupMetrics.iconSlotWidth, weight: .semibold))
                .foregroundStyle(settings.palette.accentPrimary)
            Text(localization.text(AppUIStrings.finalierMediaManagerTitle))
                .taptionPopupTextStyle(.title, palette: settings.palette)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("label.finalier_media_manager.title")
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
            .accessibilityLabel(localization.text(AppUIStrings.finalierMediaManagerCloseButton))
            .accessibilityIdentifier("button.finalier_media_manager.close")
        }
    }

    @ViewBuilder
    private var listSection: some View {
        if state.packageURL == nil {
            Text(localization.text(AppUIStrings.finalierMediaManagerNoProjectMessage))
                .foregroundStyle(settings.palette.secondaryText)
                .accessibilityIdentifier("label.finalier_media_manager.empty")
        } else if state.isLoading && state.items.isEmpty {
            HStack {
                ProgressView().controlSize(.small)
                Text(localization.text(AppUIStrings.finalierMediaManagerLoadingMessage))
                    .foregroundStyle(settings.palette.secondaryText)
            }
        } else if state.items.isEmpty {
            Text(localization.text(AppUIStrings.finalierMediaManagerEmptyMessage))
                .foregroundStyle(settings.palette.secondaryText)
                .accessibilityIdentifier("label.finalier_media_manager.empty")
        } else {
            Text(localization.text(AppUIStrings.finalierMediaManagerMessage))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(settings.palette.secondaryText)
            ScrollView {
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                    ForEach(state.items.filter(\.isReferenced)) { item in
                        row(item)
                    }
                    if !state.unusedItems.isEmpty {
                        Text(localization.text(AppUIStrings.finalierMediaManagerUnusedSectionTitle))
                            .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                            .foregroundStyle(settings.palette.accentWarning)
                            .padding(.top, TaptionPopupMetrics.rowSpacing)
                            .accessibilityIdentifier("label.finalier_media_manager.unused_title")
                        ForEach(state.unusedItems) { item in
                            row(item)
                        }
                        if state.unusedItems.contains(where: { $0.mode == .managed }) {
                            Text(localization.text(AppUIStrings.finalierMediaManagerUnusedManagedNote))
                                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                                .foregroundStyle(settings.palette.secondaryText)
                        }
                    }
                }
            }
            .frame(maxHeight: Layout.listMaxHeight)
        }
    }

    private func row(_ item: FinalierMediaManagerItem) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: TaptionPopupMetrics.actionSpacing) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                    Text(item.fileName).lineLimit(1).truncationMode(.middle)
                    Text(localization.text(item.isResolved
                        ? AppUIStrings.finalierMediaManagerStatusLinked
                        : AppUIStrings.finalierMediaManagerStatusMissing))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                        .foregroundStyle(item.isResolved ? settings.palette.secondaryText : settings.palette.accentWarning)
                        .accessibilityIdentifier("label.finalier_media_manager.status.\(item.mediaID.uuidString.lowercased())")
                }
                Text(metadataLine(item))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                    .foregroundStyle(settings.palette.secondaryText)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            if item.canRemoveReference {
                Button(localization.text(AppUIStrings.finalierMediaManagerRemoveButton)) {
                    coordinator.requestRemoval(mediaID: item.mediaID)
                }
                .foregroundStyle(settings.palette.destructiveAccent)
                .disabled(state.isBusy)
                .accessibilityIdentifier("button.finalier_media_manager.remove.\(item.mediaID.uuidString.lowercased())")
            }
            if item.canRelink {
                Button(localization.text(AppUIStrings.finalierMediaRelinkLocateButton)) {
                    locatingMediaID = item.mediaID
                }
                .disabled(state.isBusy)
                .accessibilityIdentifier("button.finalier_media_manager.locate.\(item.mediaID.uuidString.lowercased())")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("row.finalier_media_manager.\(item.mediaID.uuidString.lowercased())")
    }

    private func metadataLine(_ item: FinalierMediaManagerItem) -> String {
        var parts: [String] = [
            localization.text(item.mode == .managed
                ? AppUIStrings.finalierMediaManagerModeManaged
                : AppUIStrings.finalierMediaManagerModeExternal),
            ByteCountFormatter.string(fromByteCount: item.byteSize, countStyle: .file)
        ]
        if let frames = item.durationFrames, frames > 0, let fps = item.fpsText {
            parts.append(localization.text(
                AppUIStrings.finalierMediaManagerDurationTemplate,
                replacements: ["{frames}": String(frames), "{fps}": fps]
            ))
        } else {
            parts.append(localization.text(AppUIStrings.finalierMediaManagerDurationUnknown))
        }
        if let geometry = item.geometryText { parts.append(geometry) }
        parts.append(localization.text(item.isReferenced
            ? AppUIStrings.finalierMediaManagerReferenced
            : AppUIStrings.finalierMediaManagerUnused))
        return parts.joined(separator: " · ")
    }

    private func comparisonSection(_ pending: FinalierMediaManagerPendingRelink) -> some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            Text(localization.text(AppUIStrings.finalierMediaManagerCompareTitle))
                .font(.system(size: TaptionTypographyMetrics.panelTitleFontSize, weight: .semibold))
                .accessibilityIdentifier("label.finalier_media_manager.compare_title")
            Text(localization.text(AppUIStrings.finalierMediaManagerCompareMessage))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(settings.palette.secondaryText)
            Grid(alignment: .leading, horizontalSpacing: TaptionPopupMetrics.sectionSpacing,
                 verticalSpacing: TaptionPopupMetrics.rowSpacing) {
                GridRow {
                    Text("")
                    Text(localization.text(AppUIStrings.finalierMediaManagerCompareRecordedColumn))
                    Text(localization.text(AppUIStrings.finalierMediaManagerCompareCandidateColumn))
                }
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                .foregroundStyle(settings.palette.secondaryText)
                ForEach(pending.comparison.fields) { field in
                    GridRow {
                        Text(fieldTitle(field.name))
                            .foregroundStyle(settings.palette.secondaryText)
                        Text(field.recorded ?? localization.text(AppUIStrings.finalierMediaManagerFieldUnknown))
                            .lineLimit(1).truncationMode(.middle)
                        HStack(spacing: 4) {
                            Text(field.candidate ?? localization.text(AppUIStrings.finalierMediaManagerFieldUnknown))
                                .lineLimit(1).truncationMode(.middle)
                            if let matches = field.matches {
                                Image(systemName: matches ? "checkmark.circle" : "exclamationmark.triangle")
                                    .foregroundStyle(matches ? settings.palette.secondaryText : settings.palette.accentWarning)
                                    .accessibilityHidden(true)
                            }
                        }
                        .foregroundStyle(field.matches == false ? settings.palette.accentWarning : settings.palette.primaryText)
                    }
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                }
            }
            if pending.comparison.warnings.contains(.probeUnavailable) {
                Text(localization.text(AppUIStrings.finalierMediaManagerProbeUnavailableWarning))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                    .foregroundStyle(settings.palette.accentWarning)
            }
            HStack {
                Spacer(minLength: 0)
                SettingsPopupFooterActionButton(
                    title: localization.text(AppUIStrings.finalierMediaManagerCancelRelinkButton),
                    accessibilityID: "button.finalier_media_manager.cancel_relink",
                    isProminent: true
                ) { coordinator.cancelPendingRelink() }
                SettingsPopupFooterActionButton(
                    title: localization.text(AppUIStrings.finalierMediaManagerConfirmRelinkButton),
                    accessibilityID: "button.finalier_media_manager.confirm_relink",
                    isProminent: false
                ) { coordinator.confirmPendingRelink() }
            }
        }
    }

    private func fieldTitle(_ name: FinalierMediaRelinkComparison.FieldName) -> String {
        switch name {
        case .fileName: return localization.text(AppUIStrings.finalierMediaManagerFieldFileName)
        case .duration: return localization.text(AppUIStrings.finalierMediaManagerFieldDuration)
        case .frameRate: return localization.text(AppUIStrings.finalierMediaManagerFieldFrameRate)
        case .geometry: return localization.text(AppUIStrings.finalierMediaManagerFieldGeometry)
        case .fingerprint: return localization.text(AppUIStrings.finalierMediaManagerFieldFingerprint)
        }
    }

    private func removalSection(_ item: FinalierMediaManagerItem) -> some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            Text(localization.text(
                AppUIStrings.finalierMediaManagerRemoveConfirmMessage,
                replacements: ["{name}": item.fileName]
            ))
            .accessibilityIdentifier("label.finalier_media_manager.remove_confirm")
            if let path = item.resolvedPath {
                Text(localization.text(AppUIStrings.finalierMediaLastKnownPathLabel, replacements: ["{path}": path]))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                    .foregroundStyle(settings.palette.secondaryText)
                    .lineLimit(2)
                    .truncationMode(.middle)
            }
            HStack {
                Spacer(minLength: 0)
                SettingsPopupFooterActionButton(
                    title: localization.text(AppUIStrings.finalierMediaManagerKeepButton),
                    accessibilityID: "button.finalier_media_manager.cancel_remove",
                    isProminent: true
                ) { coordinator.cancelRemoval() }
                SettingsPopupFooterActionButton(
                    title: localization.text(AppUIStrings.finalierMediaManagerRemoveConfirmButton),
                    accessibilityID: "button.finalier_media_manager.confirm_remove",
                    isProminent: false
                ) { coordinator.confirmRemoval() }
            }
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        if state.isWorking {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                if state.canCancelWork, state.progressTotal > 0 {
                    ProgressView(value: Double(state.progressCompleted), total: Double(state.progressTotal))
                        .frame(maxWidth: Layout.columnWidth)
                } else {
                    ProgressView().controlSize(.small)
                }
                Text(localization.text(
                    state.workingMessage ?? "",
                    replacements: [
                        "{current}": String(state.progressCompleted),
                        "{total}": String(state.progressTotal)
                    ]
                ))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                if state.canCancelWork {
                    Button(localization.text(AppUIStrings.finalierMediaManagerCancelCopyButton)) {
                        coordinator.cancelCopy()
                    }
                    .accessibilityIdentifier("button.finalier_media_manager.cancel_copy")
                }
            }
            .accessibilityIdentifier("label.finalier_media_manager.working")
        } else if let message = state.message, state.packageURL != nil {
            Text(localization.text(message, replacements: state.messageReplacements))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(settings.palette.accentWarning)
                .accessibilityIdentifier("label.finalier_media_manager.message")
        }
    }

    private var cacheRow: some View {
        HStack(spacing: TaptionPopupMetrics.actionSpacing) {
            Text(localization.text(
                AppUIStrings.finalierMediaManagerCacheTemplate,
                replacements: [
                    "{bytes}": ByteCountFormatter.string(fromByteCount: cacheUsage.reclaimableByteCount, countStyle: .file),
                    "{count}": String(cacheUsage.fileCount)
                ]
            ))
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
            .foregroundStyle(settings.palette.secondaryText)
            .accessibilityIdentifier("label.finalier_media_manager.cache_usage")
            Spacer(minLength: 0)
            SettingsPopupFooterActionButton(
                title: localization.text(AppUIStrings.finalierMediaManagerClearCacheButton),
                accessibilityID: "button.finalier_media_manager.clear_cache",
                isProminent: false,
                action: onClearCache
            )
            .disabled(state.isWorking)
        }
    }

    private var footer: some View {
        HStack {
            Spacer(minLength: 0)
            SettingsPopupFooterActionButton(
                title: localization.text(AppUIStrings.finalierMediaManagerCopyButton),
                accessibilityID: "button.finalier_media_manager.copy",
                isProminent: false
            ) { coordinator.copyIntoProject() }
            .disabled(state.isBusy || !state.hasCopyableMedia || state.pendingRelink != nil || state.pendingRemovalMediaID != nil)
            SettingsPopupFooterActionButton(
                title: localization.text(AppUIStrings.finalierMediaManagerCloseButton),
                accessibilityID: "button.finalier_media_manager.done",
                isProminent: true
            ) { coordinator.dismiss() }
            .disabled(state.isWorking)
        }
    }
}
