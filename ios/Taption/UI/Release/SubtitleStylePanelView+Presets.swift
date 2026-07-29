import SwiftUI

extension SubtitleStylePopupView {
    /// Named style-preset manager. Presets bank a full `SubtitleStyleSettings`
    /// snapshot; tapping one applies it in a single tap (commits via the panel's
    /// `onApply`, the same path the footer Apply button uses). Rendered as a
    /// floating overlay so the tightly-tuned panel layout is untouched.
    var presetLibraryOverlay: some View {
        let presets = presetLibrary.presets

        return ZStack {
            Color.black.opacity(0.52)
                .ignoresSafeArea()
                .onTapGesture {
                    isPresetOverlayPresented = false
                }

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(uiText("Style Presets"))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                    Spacer()
                    Button(uiText("Done")) {
                        isPresetOverlayPresented = false
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                    .frame(height: 30)
                    .padding(.horizontal, 12)
                    .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                    .accessibilityIdentifier("button.subtitle_style.presets.done")
                }

                presetSaveRow

                if let presetErrorMessage {
                    Text(uiText(presetErrorMessage))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
                }

                if presets.isEmpty {
                    Text(uiText("Save the current style as a preset to reuse it later. Tap a preset to apply it."))
                        .font(.system(size: 11, weight: .medium))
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
            // Same as the avatar library: the scroll body inside is now a
            // light owner-667 surface in white mode, so the card cannot stay a
            // near-black literal behind it.
            .background(
                editorInterfaceSettings.palette.floatingPopupSurface(
                    replacingDark: Color(red: 0.05, green: 0.053, blue: 0.058)
                )
            )
            .overlay(Rectangle().stroke(editorInterfaceSettings.palette.accentPrimary.opacity(0.6), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.48), radius: 24, x: 0, y: 16)
            .padding(.horizontal, 18)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overlay.subtitle_style.presets")
    }

    private var presetSaveRow: some View {
        let _ = logKeyboardLifecycleFunction()
        return HStack(spacing: 8) {
            TextField(uiText("Preset name"), text: $presetNameDraft)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(editorInterfaceSettings.palette.chromeWash(0.05))
                .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.16), lineWidth: 1))
                .submitLabel(.done)
                .onSubmit { saveCurrentStyleAsPreset() }
                .accessibilityIdentifier("field.subtitle_style.presets.name")

            Button(uiText("Save")) {
                saveCurrentStyleAsPreset()
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
            .frame(height: 32)
            .padding(.horizontal, 14)
            .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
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
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(uiText("Apply"))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.9))
                }
                .padding(.horizontal, 12)
                .frame(height: 34)
                .frame(maxWidth: .infinity)
                .background(editorInterfaceSettings.palette.chromeWash(0.045))
                .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.14), lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("button.subtitle_style.presets.apply")

            Button {
                deletePreset(id: preset.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.72))
                    .frame(width: 34, height: 34)
                    .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.14), lineWidth: 1))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(uiText("Delete preset"))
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
        }
    }
}
