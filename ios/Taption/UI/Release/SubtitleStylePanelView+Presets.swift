import SwiftUI

extension SubtitleStylePopupView {
    /// Named style-preset manager. Presets bank a full `SubtitleStyleSettings`
    /// snapshot; tapping one applies it in a single tap (commits via the panel's
    /// `onApply`, the same path the footer Apply button uses). Rendered as a
    /// floating overlay so the tightly-tuned panel layout is untouched.
    var presetLibraryOverlay: some View {
        let presets = presetLibrary.presets

        return ZStack {
            editorInterfaceSettings.palette.overlayScrim
                .ignoresSafeArea()
                .onTapGesture {
                    isPresetOverlayPresented = false
                }
                // CMP015C-D A11Y-19: decorative; the Done button closes.
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(uiText("Style Presets"))
                        .font(.system(
                            size: TaptionTypographyMetrics.screenTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button(uiText("Done")) {
                        isPresetOverlayPresented = false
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

                presetSaveRow

                if let presetErrorMessage {
                    Text(uiText(presetErrorMessage))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
                }

                if presets.isEmpty {
                    Text(uiText("Save the current style as a preset to reuse it later. Tap a preset to apply it."))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.6))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 8) {
                            ForEach(presets) { preset in
                                presetRow(preset)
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
                width: horizontalSizeClass == .compact ? 360 : 460,
                height: horizontalSizeClass == .compact ? 420 : 460,
                alignment: .topLeading
            )
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .padding(.horizontal, 16)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) {
            isPresetOverlayPresented = false
        }
        .accessibilityIdentifier("overlay.subtitle_style.presets")
    }

    private var presetSaveRow: some View {
        let _ = logKeyboardLifecycleFunction()
        return HStack(spacing: 8) {
            TextField(uiText("Preset name"), text: $presetNameDraft)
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
                .onSubmit { saveCurrentStyleAsPreset() }
                .accessibilityIdentifier("field.subtitle_style.presets.name")

            Button(uiText("Save")) {
                saveCurrentStyleAsPreset()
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
            .accessibilityIdentifier("button.subtitle_style.presets.save")
        }
    }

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
                    Text(uiText("Apply"))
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

            Button {
                deletePreset(id: preset.id)
            } label: {
                Image(systemName: "trash")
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
            .buttonStyle(.plain)
            .accessibilityLabel(
                appUILocalization.subtitleEditorA11yText(
                    .presetDeleteLabel,
                    ["name": preset.name]
                )
            )
            .accessibilityIdentifier("button.subtitle_style.presets.delete")
        }
    }

    // MARK: - Actions

    func reloadPresetLibrary() {
        presetLibrary = SubtitleStylePresetStore.shared.load()
    }

    func applyPreset(_ preset: SubtitleStylePreset) {
        let resolved = preset.settings.normalized
        draft = resolved
        isPresetOverlayPresented = false
        onApply(resolved)
    }

    func saveCurrentStyleAsPreset() {
        let _ = logKeyboardLifecycleFunction()
        let name = SubtitleStylePreset.normalizedName(presetNameDraft)
        let updated = presetLibrary.adding(
            id: "preset-\(UUID().uuidString.lowercased())",
            name: name,
            settings: draft.normalized
        )
        persistPresetLibrary(updated)
        if presetErrorMessage == nil {
            presetNameDraft = ""
        }
    }

    func deletePreset(id: String) {
        persistPresetLibrary(presetLibrary.removing(id: id))
    }

    private func persistPresetLibrary(_ updated: SubtitleStylePresetLibrary) {
        do {
            try SubtitleStylePresetStore.shared.save(updated)
            presetLibrary = updated
            presetErrorMessage = nil
        } catch {
            presetErrorMessage =
                AppUIStrings.subtitleStylePresetSaveFailedMessage
            // CMP015C-D A11Y-19: the red line appears without focus moving.
            AccessibilityNotification.Announcement(
                uiText(AppUIStrings.subtitleStylePresetSaveFailedMessage)
            ).post()
        }
    }
}
