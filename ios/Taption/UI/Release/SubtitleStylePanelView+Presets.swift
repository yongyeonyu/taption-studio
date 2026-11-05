import SwiftUI
import UIKit

extension SubtitleStylePopupView {
    /// Style Presets and Brand Kit overlay (`STYPRS1104`). Presets bank a full
    /// `SubtitleStyleSettings` snapshot in app storage, independent of any
    /// project. Tapping one applies it through `onApplyPreset` (undoable model
    /// path) or, when absent, the panel's `onApply`. State and persistence live
    /// in `StylePresetLibraryCoordinator`; this file only renders it. The card
    /// sizes to the viewport instead of a fixed width so iPhone never clips it.
    var presetLibraryOverlay: some View {
        let isCompact = horizontalSizeClass == .compact
        let presets = presetCoordinator.library.presets

        // The panel host already ignores the safe area (a GeometryReader here
        // reports zero insets), so read the window's insets to keep the card
        // clear of the status bar / Dynamic Island and the home indicator.
        let safeArea = Self.windowSafeAreaInsets()
        let verticalInset: CGFloat = isCompact ? 12 : 40

        return ZStack {
            editorInterfaceSettings.palette.overlayScrim
                .ignoresSafeArea()
                .onTapGesture {
                    closePresetLibrary()
                }
                // CMP015C-D A11Y-19: decorative; the Done button closes.
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 12) {
                presetHeader
                    // CMP015C-D A11Y-19: the message line appears without focus
                    // moving. The header stays mounted, unlike that line.
                    .onChange(of: presetCoordinator.message) { _, _ in
                        guard let presetMessageText else { return }
                        AccessibilityNotification.Announcement(presetMessageText).post()
                    }

                presetNameRow

                if let messageText = presetMessageText {
                    Text(messageText)
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(
                            presetMessageIsError
                                ? editorInterfaceSettings.palette.destructiveAccent
                                : editorInterfaceSettings.palette.chromeInk(0.72)
                        )
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("label.subtitle_style.presets.message")
                }

                if presets.isEmpty {
                    Text(uiText(AppUIStrings.subtitleStylePresetsEmptyMessage))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                        .accessibilityIdentifier("label.subtitle_style.presets.empty")
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 8) {
                            ForEach(presets) { preset in
                                if presetCoordinator.deleteCandidateID == preset.id {
                                    presetDeleteConfirmRow(preset)
                                } else {
                                    presetRow(preset)
                                }
                            }
                        }
                    }
                    .background(
                        editorInterfaceSettings.palette.scrollSurface(replacingDark: Color.clear)
                    )
                }

                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(
                maxWidth: isCompact ? .infinity : 480,
                maxHeight: isCompact ? .infinity : 520,
                alignment: .topLeading
            )
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .padding(.leading, 16 + safeArea.left)
            .padding(.trailing, 16 + safeArea.right)
            .padding(.top, verticalInset + safeArea.top)
            .padding(.bottom, verticalInset + safeArea.bottom)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        // On phone portrait this overlay sits over the video stage, whose
        // window-level tap owner would otherwise take the name field's tap.
        .background(VideoSurfaceControlExclusion())
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) {
            closePresetLibrary()
        }
        .accessibilityIdentifier("overlay.subtitle_style.presets")
    }

    private static func windowSafeAreaInsets() -> UIEdgeInsets {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?
            .keyWindow?.safeAreaInsets ?? .zero
    }

    // MARK: - Header

    private var presetHeader: some View {
        HStack(spacing: 8) {
            Text(uiText(AppUIStrings.subtitleStylePresetsOverlayTitle))
                .font(.system(
                    size: TaptionTypographyMetrics.screenTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)

            presetIconButton(
                systemName: "square.and.arrow.down",
                label: uiText(AppUIStrings.subtitleStylePresetImportLabel),
                identifier: "button.subtitle_style.presets.import",
                isEnabled: !presetCoordinator.isLibraryLocked
            ) {
                presetCoordinator.dismissMessage()
                presentFileImporter(.brandKit)
            }

            presetIconButton(
                systemName: "square.and.arrow.up",
                label: uiText(AppUIStrings.subtitleStylePresetExportLabel),
                identifier: "button.subtitle_style.presets.export",
                isEnabled: !presetCoordinator.library.isEmpty
            ) {
                exportBrandKit()
            }

            Button(uiText(AppUIStrings.subtitleStylePresetsDoneTitle)) {
                closePresetLibrary()
            }
            .buttonStyle(.plain)
            .font(.system(
                size: TaptionTypographyMetrics.buttonFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
            .padding(.horizontal, 12)
            .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
            )
            .accessibilityIdentifier("button.subtitle_style.presets.done")
        }
    }

    private func presetIconButton(
        systemName: String,
        label: String,
        identifier: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(
                    size: TaptionTypographyMetrics.standardIconSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(isEnabled ? 0.8 : 0.3))
                .frame(
                    width: TaptionControlMetrics.minimumTouchTargetHeight,
                    height: TaptionControlMetrics.minimumTouchTargetHeight
                )
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.14)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Name row (save or rename)

    private var presetNameRow: some View {
        let _ = logKeyboardLifecycleFunction()
        let isRenaming = presetCoordinator.isRenaming
        return HStack(spacing: 8) {
            TextField(
                uiText(AppUIStrings.subtitleStylePresetNamePlaceholder),
                text: $presetCoordinator.nameDraft,
                prompt: Text(uiText(AppUIStrings.subtitleStylePresetNamePlaceholder))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.55))
            )
                .textFieldStyle(.plain)
                .font(.system(
                    size: TaptionTypographyMetrics.bodyFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                .padding(.horizontal, 12)
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .background(editorInterfaceSettings.palette.chromeWash(0.05))
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.16)
                )
                .submitLabel(.done)
                .onSubmit { submitPresetName() }
                .disabled(presetCoordinator.isLibraryLocked)
                .accessibilityIdentifier("field.subtitle_style.presets.name")

            if isRenaming {
                presetIconButton(
                    systemName: "xmark",
                    label: uiText(AppUIStrings.subtitleStylePresetRenameCancelLabel),
                    identifier: "button.subtitle_style.presets.rename_cancel",
                    isEnabled: true
                ) {
                    presetCoordinator.cancelRename()
                }
            }

            Button(uiText(
                isRenaming
                    ? AppUIStrings.subtitleStylePresetRenameTitle
                    : AppUIStrings.subtitleStyleSaveTitle
            )) {
                submitPresetName()
            }
            .buttonStyle(.plain)
            .font(.system(
                size: TaptionTypographyMetrics.buttonFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
            .padding(.horizontal, 16)
            .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
            .taptionSoftControlChrome(
                border: editorInterfaceSettings.palette.accentPrimary.opacity(0.32)
            )
            .disabled(presetCoordinator.isLibraryLocked)
            .accessibilityIdentifier("button.subtitle_style.presets.save")
        }
    }

    // MARK: - Rows

    private func presetRow(_ preset: SubtitleStylePreset) -> some View {
        HStack(spacing: 8) {
            Button {
                applyPreset(preset)
            } label: {
                HStack(spacing: 8) {
                    Text(preset.name)
                        .font(.system(
                            size: TaptionTypographyMetrics.bodyFontSize,
                            weight: .medium
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(uiText(AppUIStrings.subtitleStylePresetApplyTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.buttonFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.9))
                }
                .padding(.horizontal, 12)
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .frame(maxWidth: .infinity)
                .background(editorInterfaceSettings.palette.chromeWash(0.045))
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.14)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                appUILocalization.subtitleEditorA11yText(
                    .presetApplyLabel,
                    ["name": preset.name]
                )
            )
            .accessibilityIdentifier("button.subtitle_style.presets.apply")

            TaptionPopupMenu(
                title: preset.name,
                systemImage: "paintpalette"
            ) {
                Button(uiText(AppUIStrings.subtitleStylePresetRenameTitle)) {
                    presetCoordinator.beginRename(id: preset.id)
                }
                .accessibilityIdentifier("button.subtitle_style.presets.rename")
                Button(uiText(AppUIStrings.subtitleStylePresetDuplicateTitle)) {
                    presetCoordinator.duplicate(
                        id: preset.id,
                        nameTemplate: uiText(AppUIStrings.subtitleStylePresetDuplicateNameTemplate)
                    )
                }
                .accessibilityIdentifier("button.subtitle_style.presets.duplicate")
                Button(role: .destructive) {
                    presetCoordinator.requestDelete(id: preset.id)
                } label: {
                    Text(uiText(AppUIStrings.subtitleStylePresetDeleteTitle))
                }
                .accessibilityIdentifier("button.subtitle_style.presets.delete")
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(
                        size: TaptionTypographyMetrics.standardIconSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.72))
                    .frame(
                        width: TaptionControlMetrics.minimumTouchTargetHeight,
                        height: TaptionControlMetrics.minimumTouchTargetHeight
                    )
                    .taptionSoftControlChrome(
                        border: editorInterfaceSettings.palette.chromeOutline(0.14)
                    )
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(
                uiText(AppUIStrings.subtitleStylePresetOptionsLabelTemplate)
                    .replacingOccurrences(of: "{name}", with: preset.name)
            )
            .accessibilityIdentifier("button.subtitle_style.presets.options")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("row.subtitle_style.presets.\(preset.id)")
    }

    private func presetDeleteConfirmRow(_ preset: SubtitleStylePreset) -> some View {
        HStack(spacing: 8) {
            Text(
                uiText(AppUIStrings.subtitleStylePresetDeleteConfirmTemplate)
                    .replacingOccurrences(of: "{name}", with: preset.name)
            )
                .font(.system(
                    size: TaptionTypographyMetrics.bodyFontSize,
                    weight: .medium
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(uiText(AppUIStrings.subtitleStylePresetKeepTitle)) {
                presetCoordinator.cancelDelete()
            }
            .buttonStyle(.plain)
            .font(.system(
                size: TaptionTypographyMetrics.buttonFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.8))
            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
            .padding(.horizontal, 12)
            .taptionSoftControlChrome(
                border: editorInterfaceSettings.palette.chromeOutline(0.14)
            )
            .accessibilityIdentifier("button.subtitle_style.presets.delete_keep")

            Button(uiText(AppUIStrings.subtitleStylePresetDeleteTitle)) {
                presetCoordinator.confirmDelete()
            }
            .buttonStyle(.plain)
            .font(.system(
                size: TaptionTypographyMetrics.buttonFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
            .padding(.horizontal, 12)
            .background(editorInterfaceSettings.palette.destructiveAccent)
            .taptionSoftControlChrome(
                border: editorInterfaceSettings.palette.chromeOutline(0.14)
            )
            .accessibilityLabel(
                appUILocalization.subtitleEditorA11yText(
                    .presetDeleteLabel,
                    ["name": preset.name]
                )
            )
            .accessibilityIdentifier("button.subtitle_style.presets.delete_confirm")
        }
        .padding(.horizontal, 12)
        .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
        .background(editorInterfaceSettings.palette.chromeWash(0.045))
        .taptionSoftControlChrome(
            border: editorInterfaceSettings.palette.destructiveAccent.opacity(0.4)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("row.subtitle_style.presets.delete_confirm")
    }

    // MARK: - Messages

    private var presetMessageText: String? {
        guard let message = presetCoordinator.message else { return nil }
        switch message {
        case .saveFailed:
            return uiText(AppUIStrings.subtitleStylePresetSaveFailedMessage)
        case .libraryNewer:
            return uiText(AppUIStrings.subtitleStylePresetLibraryNewerMessage)
        case .exportFailed:
            return uiText(AppUIStrings.subtitleStylePresetExportFailedMessage)
        case .importFailed:
            return uiText(AppUIStrings.subtitleStylePresetImportFailedMessage)
        case .importTooLarge:
            return uiText(AppUIStrings.subtitleStylePresetImportTooLargeMessage)
        case .importNewer:
            return uiText(AppUIStrings.subtitleStylePresetImportNewerMessage)
        case .imported(let summary):
            let template = summary.droppedCount > 0
                ? AppUIStrings.subtitleStylePresetImportDroppedTemplate
                : AppUIStrings.subtitleStylePresetImportedTemplate
            return uiText(template)
                .replacingOccurrences(of: "{count}", with: String(summary.importedCount))
                .replacingOccurrences(of: "{dropped}", with: String(summary.droppedCount))
                .replacingOccurrences(of: "{name}", with: summary.kitName)
        }
    }

    private var presetMessageIsError: Bool {
        guard let message = presetCoordinator.message else { return false }
        if case .imported = message { return false }
        return true
    }

    // MARK: - Actions

    func openPresetLibrary() {
        presetCoordinator.reload()
        isPresetOverlayPresented = true
    }

    func closePresetLibrary() {
        presetCoordinator.cancelDelete()
        presetCoordinator.cancelRename()
        presetCoordinator.dismissMessage()
        isPresetOverlayPresented = false
    }

    func reloadPresetLibrary() {
        presetCoordinator.reload()
    }

    func applyPreset(_ preset: SubtitleStylePreset) {
        let resolved = preset.settings.normalized
        draft = resolved
        closePresetLibrary()
        if let onApplyPreset {
            onApplyPreset(preset)
        } else {
            onApply(resolved)
        }
    }

    func submitPresetName() {
        let _ = logKeyboardLifecycleFunction()
        presetCoordinator.submitNameDraft(settings: draft)
    }

    func exportBrandKit() {
        guard let url = presetCoordinator.makeExportFile(
            fileName: uiText(AppUIStrings.subtitleStyleBrandKitFileName)
        ) else { return }
        activeBrandKitExportRequest = SubtitleStyleFileExportRequest(fileURL: url)
    }

    func handleBrandKitImportResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            presetCoordinator.importKit(from: url)
        case .failure:
            break
        }
    }
}
