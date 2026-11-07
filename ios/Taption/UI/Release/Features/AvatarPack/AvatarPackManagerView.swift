import SwiftUI
import TaptionAvatarPolicy
import UniformTypeIdentifiers

/// Host overlay for the Avatar Packs popup (`AVTPCK1104`). Observes the feature
/// coordinator directly so `ContentView` mounts it once; renders nothing while
/// no popup is requested and listens for the menu intent.
struct AvatarPackManagerOverlayView: View {
    @ObservedObject var coordinator: AvatarPackManagerCoordinator
    let isEnabled: Bool
    let onPresent: () -> Void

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
                AvatarPackManagerView(coordinator: coordinator, state: state)
                    .shadow(color: Color.black.opacity(0.7), radius: 18, x: 0, y: 10)
            }
        }
        .background {
            if isEnabled, coordinator.state != nil {
                VideoSurfaceControlExclusion().ignoresSafeArea()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .taptionPresentAvatarPackManager)) { _ in
            guard isEnabled else { return }
            onPresent()
        }
    }
}

/// The popup card. Renders `AvatarPackManagerState` only; every mutation goes
/// through the coordinator. Sized to the viewport, never a fixed width.
struct AvatarPackManagerView: View {
    @ObservedObject var coordinator: AvatarPackManagerCoordinator
    let state: AvatarPackManagerState

    @Environment(\.appUILocalization) private var localization
    @Environment(\.editorInterfaceSettings) private var settings
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private enum Layout {
        static let cardMaxWidth: CGFloat = 680
        static let screenMargin: CGFloat = 16
        static let thumbnailSize: CGFloat = 40
        static let previewSideRegular: CGFloat = 320
        static let previewSideCompact: CGFloat = 240
    }

    private var contentMaxHeight: CGFloat { verticalSizeClass == .compact ? 230 : 460 }
    private var previewSide: CGFloat {
        horizontalSizeClass == .compact || verticalSizeClass == .compact
            ? Layout.previewSideCompact
            : Layout.previewSideRegular
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
            header
            Divider().overlay(settings.palette.decorativeDivider)
            ScrollView {
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                    if let draft = state.draft {
                        draftSection(draft)
                    } else if let item = state.pendingDeletionItem {
                        deletionSection(item)
                    } else if let item = state.editingItem {
                        nameSection(item)
                    } else {
                        listSection
                    }
                }
            }
            .frame(maxHeight: contentMaxHeight)
            statusLine
            Divider().overlay(settings.palette.decorativeDivider)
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
        .accessibilityIdentifier("popup.avatar_pack_manager")
        .fileImporter(
            isPresented: Binding(
                get: { state.picker != nil },
                set: { if !$0 { coordinator.pickerDismissed() } }
            ),
            allowedContentTypes: pickerContentTypes,
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else {
                coordinator.pickerDismissed()
                return
            }
            coordinator.pickerChose(url)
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

    private var pickerContentTypes: [UTType] {
        if case .packFile = state.picker {
            return [UTType(filenameExtension: SpeakerAvatarPackFile.fileExtension) ?? .data, .data]
        }
        return [.png, .jpeg, .heic, .image]
    }

    // MARK: Header / footer / status

    private var header: some View {
        HStack(spacing: TaptionPopupMetrics.sectionSpacing) {
            Image(systemName: "person.crop.square.on.square.angled")
                .font(.system(size: TaptionPopupMetrics.iconSlotWidth, weight: .semibold))
                .foregroundStyle(settings.palette.accentPrimary)
            Text(localization.text(state.draft == nil ? AppUIStrings.avatarPackManagerTitle : AppUIStrings.avatarPackDraftTitle))
                .taptionPopupTextStyle(.title, palette: settings.palette)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("label.avatar_pack_manager.title")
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
            .accessibilityLabel(localization.text(AppUIStrings.avatarPackManagerCloseButton))
            .accessibilityIdentifier("button.avatar_pack_manager.close")
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        if state.isWorking || state.draft?.isRendering == true {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                ProgressView().controlSize(.small)
                Text(localization.text(
                    state.workingMessage ?? AppUIStrings.avatarPackManagerRenderingMessage
                ))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
            }
            .accessibilityIdentifier("label.avatar_pack_manager.working")
        } else if let message = state.message {
            Text(localizedMessage(message, state.messageReplacements))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(settings.palette.accentWarning)
                .accessibilityIdentifier("label.avatar_pack_manager.message")
        }
    }

    private func localizedMessage(_ message: String, _ replacements: [String: String]) -> String {
        var localized = replacements
        if let reason = replacements["{reason}"] {
            localized["{reason}"] = localization.text(reason, replacements: replacements)
        }
        return localization.text(message, replacements: localized)
    }

    @ViewBuilder
    private var footer: some View {
        if let draft = state.draft {
            HStack {
                Spacer(minLength: 0)
                SettingsPopupFooterActionButton(
                    title: localization.text(AppUIStrings.avatarPackDraftCancelButton),
                    accessibilityID: "button.avatar_pack.draft.discard",
                    isProminent: false
                ) { coordinator.cancelDraft() }
                .disabled(state.isWorking)
                SettingsPopupFooterActionButton(
                    title: localization.text(AppUIStrings.avatarPackDraftSaveButton),
                    accessibilityID: "button.avatar_pack.draft.save",
                    isProminent: true
                ) { coordinator.saveDraft() }
                .disabled(state.isBusy || !draft.canSave)
            }
        } else {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                SettingsPopupFooterActionButton(
                    title: localization.text(AppUIStrings.avatarPackManagerImportFileButton),
                    accessibilityID: "button.avatar_pack_manager.import_file",
                    isProminent: false
                ) { coordinator.beginPackFileImport() }
                .disabled(state.isBusy || state.pendingDeletion != nil || state.editingItem != nil)
                Spacer(minLength: 0)
                SettingsPopupFooterActionButton(
                    title: localization.text(AppUIStrings.avatarPackManagerImportSheetButton),
                    accessibilityID: "button.avatar_pack_manager.import_sheet",
                    isProminent: true
                ) { coordinator.beginSheetImport(kind: .talking) }
                .disabled(state.isBusy || state.pendingDeletion != nil || state.editingItem != nil)
            }
        }
    }

    // MARK: Library list

    @ViewBuilder
    private var listSection: some View {
        Text(localization.text(AppUIStrings.avatarPackManagerIntro))
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
            .foregroundStyle(settings.palette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        if state.isLoading && state.items.isEmpty {
            HStack {
                ProgressView().controlSize(.small)
                Text(localization.text(AppUIStrings.avatarPackManagerLoadingMessage))
                    .foregroundStyle(settings.palette.secondaryText)
            }
        } else if state.items.isEmpty {
            Text(localization.text(AppUIStrings.avatarPackManagerEmptyMessage))
                .foregroundStyle(settings.palette.secondaryText)
                .accessibilityIdentifier("label.avatar_pack_manager.empty")
        } else {
            VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                ForEach(state.items) { item in
                    row(item)
                }
            }
        }
    }

    private func row(_ item: AvatarPackManagerItem) -> some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            HStack(alignment: .center, spacing: TaptionPopupMetrics.actionSpacing) {
                SpeakerAvatarBadgeView(
                    token: SpeakerAvatarFrameToken.make(
                        character: item.character,
                        selection: SpeakerAvatarTileSelection(pack: .talking, tile: 1)
                    ),
                    accentColor: settings.palette.accentPrimary,
                    size: Layout.thumbnailSize,
                    cropMode: .circle,
                    showsBorder: false
                )
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                        Text(item.displayName)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .accessibilityIdentifier("label.avatar_pack_manager.name.\(item.rowKey)")
                        if item.isUsedByOpenProject {
                            Text(localization.text(AppUIStrings.avatarPackManagerUsedInProject))
                                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                                .foregroundStyle(settings.palette.accentPrimary)
                                .accessibilityIdentifier("label.avatar_pack_manager.used.\(item.rowKey)")
                        }
                    }
                    Text(metadataLine(item))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                        .foregroundStyle(settings.palette.secondaryText)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                rowAction(AppUIStrings.avatarPackManagerRenameButton, "rename", item) { coordinator.beginRename(item.character) }
                rowAction(AppUIStrings.avatarPackManagerDuplicateButton, "duplicate", item) { coordinator.beginDuplicate(item.character) }
                rowAction(AppUIStrings.avatarPackManagerExportButton, "export", item) { coordinator.export(item.character) }
                Spacer(minLength: 0)
                Button(localization.text(AppUIStrings.avatarPackManagerDeleteButton)) {
                    coordinator.requestDeletion(item.character)
                }
                .foregroundStyle(settings.palette.destructiveAccent)
                .disabled(state.isBusy)
                .accessibilityIdentifier("button.avatar_pack_manager.delete.\(item.rowKey)")
            }
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
        }
        .padding(TaptionDesignMetrics.compactSpacing)
        .background(
            RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous)
                .fill(settings.palette.subtleControlFill)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("row.avatar_pack_manager.\(item.rowKey)")
    }

    private func rowAction(
        _ title: String,
        _ key: String,
        _ item: AvatarPackManagerItem,
        action: @escaping () -> Void
    ) -> some View {
        Button(localization.text(title), action: action)
            .disabled(state.isBusy || state.shareItem != nil)
            .accessibilityIdentifier("button.avatar_pack_manager.\(key).\(item.rowKey)")
    }

    private func metadataLine(_ item: AvatarPackManagerItem) -> String {
        var parts = [
            localization.text(
                AppUIStrings.avatarPackManagerTilesTemplate,
                replacements: [
                    "{talking}": String(item.talkingTileCount),
                    "{expression}": String(item.expressionTileCount)
                ]
            )
        ]
        if !item.supportsTalking {
            parts.append(localization.text(AppUIStrings.avatarPackManagerStaticPack))
        }
        return parts.joined(separator: " · ")
    }

    // MARK: Name edit / deletion

    private func nameSection(_ item: AvatarPackManagerItem) -> some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            Text(localization.text(AppUIStrings.avatarPackManagerNameFieldTitle))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                .foregroundStyle(settings.palette.secondaryText)
            nameField(
                text: Binding(get: { state.nameField }, set: { coordinator.setNameField($0) }),
                accessibilityID: "field.avatar_pack_manager.name"
            )
            HStack {
                Spacer(minLength: 0)
                SettingsPopupFooterActionButton(
                    title: localization.text(AppUIStrings.avatarPackManagerCancelButton),
                    accessibilityID: "button.avatar_pack_manager.cancel_name",
                    isProminent: false
                ) { coordinator.cancelNameEdit() }
                SettingsPopupFooterActionButton(
                    title: localization.text(state.renaming != nil
                        ? AppUIStrings.avatarPackManagerSaveNameButton
                        : AppUIStrings.avatarPackManagerCreateCopyButton),
                    accessibilityID: "button.avatar_pack_manager.confirm_name",
                    isProminent: true
                ) { coordinator.confirmNameEdit() }
                .disabled(state.isBusy || state.nameField.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func nameField(text: Binding<String>, accessibilityID: String) -> some View {
        TextField(
            "",
            text: text,
            prompt: Text(localization.text(AppUIStrings.avatarPackManagerNamePlaceholder))
                .foregroundStyle(settings.palette.secondaryText)
        )
        .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
        .foregroundStyle(settings.palette.primaryText)
        .autocorrectionDisabled()
        .submitLabel(.done)
        .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
        .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
        .background(settings.palette.subtleControlFill)
        .overlay(
            RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous)
                .stroke(settings.palette.cardBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous))
        .accessibilityLabel(localization.text(AppUIStrings.avatarPackManagerNameFieldTitle))
        .accessibilityIdentifier(accessibilityID)
    }

    private func deletionSection(_ item: AvatarPackManagerItem) -> some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            Text(localization.text(
                AppUIStrings.avatarPackManagerDeleteConfirmMessage,
                replacements: ["{name}": item.displayName]
            ))
            .accessibilityIdentifier("label.avatar_pack_manager.delete_confirm")
            if item.isUsedByOpenProject {
                Text(localization.text(AppUIStrings.avatarPackManagerUsedInProject))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                    .foregroundStyle(settings.palette.accentPrimary)
            }
            HStack {
                Spacer(minLength: 0)
                SettingsPopupFooterActionButton(
                    title: localization.text(AppUIStrings.avatarPackManagerKeepButton),
                    accessibilityID: "button.avatar_pack_manager.cancel_delete",
                    isProminent: true
                ) { coordinator.cancelDeletion() }
                SettingsPopupFooterActionButton(
                    title: localization.text(AppUIStrings.avatarPackManagerDeleteConfirmButton),
                    accessibilityID: "button.avatar_pack_manager.confirm_delete",
                    isProminent: false
                ) { coordinator.confirmDeletion() }
                .disabled(state.isBusy)
            }
        }
    }

    // MARK: Import draft

    @ViewBuilder
    private func draftSection(_ draft: AvatarPackImportDraft) -> some View {
        Text(localization.text(AppUIStrings.avatarPackDraftIntro))
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
            .foregroundStyle(settings.palette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        Text(localization.text(AppUIStrings.avatarPackManagerNameFieldTitle))
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
            .foregroundStyle(settings.palette.secondaryText)
        nameField(
            text: Binding(get: { draft.displayName }, set: { coordinator.setDraftName($0) }),
            accessibilityID: "field.avatar_pack.draft.name"
        )
        sheetChooser(draft)
        if let sheet = draft.selectedSheet {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: TaptionPopupMetrics.sectionSpacing) {
                    sheetPreview(sheet)
                    sheetControls(sheet)
                }
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                    sheetPreview(sheet)
                    sheetControls(sheet)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("panel.avatar_pack.draft")
        }
    }

    private func sheetChooser(_ draft: AvatarPackImportDraft) -> some View {
        HStack(spacing: TaptionPopupMetrics.actionSpacing) {
            ForEach([SpeakerAvatarPackKind.talking, .expression], id: \.self) { kind in
                if draft.sheets[kind] != nil {
                    Button(localization.text(kind == .talking
                        ? AppUIStrings.avatarPackDraftTalkingSheet
                        : AppUIStrings.avatarPackDraftExpressionSheet)) {
                        coordinator.selectDraftSheet(kind)
                    }
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                    .foregroundStyle(draft.selectedKind == kind ? settings.palette.accentPrimary : settings.palette.secondaryText)
                    .accessibilityAddTraits(draft.selectedKind == kind ? .isSelected : [])
                    .accessibilityIdentifier("button.avatar_pack.draft.sheet.\(kind.rawValue)")
                }
            }
            Spacer(minLength: 0)
            if draft.sheets[.expression] == nil {
                Button(localization.text(AppUIStrings.avatarPackDraftAddExpressionButton)) {
                    coordinator.beginSheetImport(kind: .expression)
                }
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                .disabled(state.isBusy)
                .accessibilityIdentifier("button.avatar_pack.draft.add_expression")
            } else {
                Button(localization.text(AppUIStrings.avatarPackDraftRemoveExpressionButton)) {
                    coordinator.removeExpressionSheet()
                }
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                .foregroundStyle(settings.palette.destructiveAccent)
                .disabled(state.isBusy)
                .accessibilityIdentifier("button.avatar_pack.draft.remove_expression")
            }
        }
    }

    private func sheetPreview(_ sheet: AvatarPackDraftSheet) -> some View {
        let grid = SpeakerAvatarSheetNormalizer.gridDimension
        return ZStack {
            Rectangle()
                .fill(settings.palette.subtleControlFill)
            if let preview = sheet.preview {
                Image(decorative: preview, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(1, contentMode: .fit)
            }
            Canvas { context, size in
                let cell = size.width / CGFloat(grid)
                var lines = Path()
                for index in 0...grid {
                    let position = CGFloat(index) * cell
                    lines.move(to: CGPoint(x: position, y: 0))
                    lines.addLine(to: CGPoint(x: position, y: size.height))
                    lines.move(to: CGPoint(x: 0, y: position))
                    lines.addLine(to: CGPoint(x: size.width, y: position))
                }
                context.stroke(lines, with: .color(.white.opacity(0.45)), lineWidth: 1)
                let radius = cell * CGFloat(SpeakerAvatarSheetPolicy.safeRadius) / CGFloat(SpeakerAvatarSheetNormalizer.tilePixelSize)
                for tile in SpeakerAvatarTileSelection.validTileRange {
                    let column = (tile - 1) % grid
                    let row = (tile - 1) / grid
                    let center = CGPoint(x: (CGFloat(column) + 0.5) * cell, y: (CGFloat(row) + 0.5) * cell)
                    let circle = Path(ellipseIn: CGRect(
                        x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2
                    ))
                    let diagnostic = sheet.diagnostics?.tiles[tile - 1]
                    let color: Color = diagnostic?.hasIssue == true
                        ? settings.palette.accentWarning
                        : (sheet.focusedTile == tile ? settings.palette.accentPrimary : .white.opacity(0.35))
                    context.stroke(circle, with: .color(color), lineWidth: diagnostic?.hasIssue == true || sheet.focusedTile == tile ? 2 : 1)
                }
            }
            .allowsHitTesting(false)
            // Transparent tile buttons: tap a tile to inspect or replace it.
            VStack(spacing: 0) {
                ForEach(0..<grid, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<grid, id: \.self) { column in
                            let tile = row * grid + column + 1
                            Button {
                                coordinator.focusTile(sheet.focusedTile == tile ? nil : tile, kind: sheet.kind)
                            } label: {
                                Color.clear.contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(localization.text(
                                AppUIStrings.avatarPackDraftTileTemplate, replacements: ["{number}": String(tile)]
                            ))
                            .accessibilityValue(tileStatus(sheet, tile))
                            .accessibilityIdentifier("button.avatar_pack.draft.tile.\(tile)")
                        }
                    }
                }
            }
        }
        .frame(width: previewSide, height: previewSide)
        .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("preview.avatar_pack.draft")
    }

    private func sheetControls(_ sheet: AvatarPackDraftSheet) -> some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            Text(sourceLine(sheet))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(settings.palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("label.avatar_pack.draft.source")
            Text(summaryLine(sheet))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                .foregroundStyle(sheet.diagnostics?.passesContract == true ? settings.palette.primaryText : settings.palette.accentWarning)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("label.avatar_pack.draft.summary")
            adjustmentSlider(
                title: AppUIStrings.avatarPackDraftScaleLabel,
                value: sheet.adjustment.scale,
                range: SpeakerAvatarSheetAdjustment.scaleRange,
                step: 0.01,
                format: { String(format: "%.0f%%", $0 * 100) },
                accessibilityID: "slider.avatar_pack.draft.scale"
            ) { value in
                var adjustment = sheet.adjustment
                adjustment.scale = value
                coordinator.setAdjustment(adjustment, kind: sheet.kind)
            }
            adjustmentSlider(
                title: AppUIStrings.avatarPackDraftOffsetXLabel,
                value: sheet.adjustment.offsetX,
                range: SpeakerAvatarSheetAdjustment.offsetRange,
                step: 1,
                format: { String(Int($0.rounded())) },
                accessibilityID: "slider.avatar_pack.draft.offset_x"
            ) { value in
                var adjustment = sheet.adjustment
                adjustment.offsetX = value
                coordinator.setAdjustment(adjustment, kind: sheet.kind)
            }
            adjustmentSlider(
                title: AppUIStrings.avatarPackDraftOffsetYLabel,
                value: sheet.adjustment.offsetY,
                range: SpeakerAvatarSheetAdjustment.offsetRange,
                step: 1,
                format: { String(Int($0.rounded())) },
                accessibilityID: "slider.avatar_pack.draft.offset_y"
            ) { value in
                var adjustment = sheet.adjustment
                adjustment.offsetY = value
                coordinator.setAdjustment(adjustment, kind: sheet.kind)
            }
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Button(localization.text(AppUIStrings.avatarPackDraftResetButton)) {
                    coordinator.resetAdjustment(kind: sheet.kind)
                }
                .disabled(!sheet.hasAdjustment || state.isBusy)
                .accessibilityIdentifier("button.avatar_pack.draft.reset")
                Spacer(minLength: 0)
            }
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
            if let tile = sheet.focusedTile {
                focusedTileSection(sheet, tile: tile)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func adjustmentSlider(
        title: String,
        value: Double,
        range: ClosedRange<Double>,
        step: Double,
        format: @escaping (Double) -> String,
        accessibilityID: String,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(localization.text(title))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                    .foregroundStyle(settings.palette.secondaryText)
                Spacer(minLength: 0)
                Text(format(value))
                    .font(TaptionTypographyMetrics.timecodeFont(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                    .foregroundStyle(settings.palette.primaryText)
            }
            Slider(value: Binding(get: { value }, set: onChange), in: range, step: step)
                .tint(settings.palette.accentPrimary)
                .accessibilityLabel(localization.text(title))
                .accessibilityValue(format(value))
                .accessibilityIdentifier(accessibilityID)
        }
    }

    private func focusedTileSection(_ sheet: AvatarPackDraftSheet, tile: Int) -> some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            Text(localization.text(AppUIStrings.avatarPackDraftTileTemplate, replacements: ["{number}": String(tile)])
                + ": " + tileStatus(sheet, tile))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                .foregroundStyle(sheet.diagnostics?.tiles[tile - 1].hasIssue == true ? settings.palette.accentWarning : settings.palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("label.avatar_pack.draft.tile_status")
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Button(localization.text(AppUIStrings.avatarPackDraftReplaceTileButton, replacements: ["{number}": String(tile)])) {
                    coordinator.beginTileReplacement(kind: sheet.kind, tile: tile)
                }
                .disabled(state.isBusy)
                .accessibilityIdentifier("button.avatar_pack.draft.replace_tile")
                if sheet.replacements[tile] != nil {
                    Button(localization.text(AppUIStrings.avatarPackDraftClearTileButton, replacements: ["{number}": String(tile)])) {
                        coordinator.clearTileReplacement(kind: sheet.kind, tile: tile)
                    }
                    .disabled(state.isBusy)
                    .accessibilityIdentifier("button.avatar_pack.draft.clear_tile")
                }
                Button(localization.text(AppUIStrings.avatarPackDraftShowSheetButton)) {
                    coordinator.focusTile(nil, kind: sheet.kind)
                }
                .accessibilityIdentifier("button.avatar_pack.draft.show_sheet")
            }
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
        }
        .padding(TaptionDesignMetrics.compactSpacing)
        .background(
            RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous)
                .fill(settings.palette.subtleControlFill)
        )
    }

    private func tileStatus(_ sheet: AvatarPackDraftSheet, _ tile: Int) -> String {
        if sheet.replacements[tile] != nil, sheet.diagnostics?.tiles[tile - 1].hasIssue != true {
            return localization.text(AppUIStrings.avatarPackDraftTileReplaced)
        }
        guard let diagnostic = sheet.diagnostics?.tiles[tile - 1] else { return "" }
        if !diagnostic.isPopulated { return localization.text(AppUIStrings.avatarPackDraftTileEmpty) }
        if diagnostic.touchesCellEdge { return localization.text(AppUIStrings.avatarPackDraftTileEdge) }
        if diagnostic.exceedsSafeCircle { return localization.text(AppUIStrings.avatarPackDraftTileCircle) }
        return localization.text(AppUIStrings.avatarPackDraftTileOK)
    }

    private func sourceLine(_ sheet: AvatarPackDraftSheet) -> String {
        var parts = [
            localization.text(
                AppUIStrings.avatarPackDraftSourceTemplate,
                replacements: [
                    "{width}": String(sheet.source.declaredPixelWidth),
                    "{height}": String(sheet.source.declaredPixelHeight)
                ]
            )
        ]
        if sheet.source.wasDownsampled { parts.append(localization.text(AppUIStrings.avatarPackDraftSourceDownsampled)) }
        if sheet.source.orientation != .up { parts.append(localization.text(AppUIStrings.avatarPackDraftSourceRotated)) }
        if sheet.source.wasCropped { parts.append(localization.text(AppUIStrings.avatarPackDraftSourceCropped)) }
        return parts.joined(separator: " · ")
    }

    private func summaryLine(_ sheet: AvatarPackDraftSheet) -> String {
        guard let diagnostics = sheet.diagnostics else {
            return localization.text(AppUIStrings.avatarPackManagerRenderingMessage)
        }
        if !diagnostics.hasTransparentBackground {
            return localization.text(AppUIStrings.avatarPackDraftOpaqueBackground)
        }
        if sheet.kind == .talking, !diagnostics.isTalkingTileOnePopulated {
            return localization.text(AppUIStrings.avatarPackDraftTalkingTileOneEmpty)
        }
        let count = String(diagnostics.populatedTiles.count)
        if diagnostics.issueTiles.isEmpty {
            return localization.text(AppUIStrings.avatarPackDraftTilesOKTemplate, replacements: ["{count}": count])
        }
        return localization.text(
            AppUIStrings.avatarPackDraftTilesIssueTemplate,
            replacements: [
                "{count}": count,
                "{issues}": String(diagnostics.issueTiles.count),
                "{tiles}": diagnostics.issueTiles.map(String.init).joined(separator: ", ")
            ]
        )
    }
}
