import SwiftUI
import TaptionThemeKit
import PhotosUI

enum SpeakerAvatarBorderStylePopupLayout {
    nonisolated static let preferredWidth: CGFloat = 520
    nonisolated static let preferredHeight: CGFloat = 560
    nonisolated static let horizontalMargin: CGFloat = 18
    nonisolated static let verticalMargin: CGFloat = 12
    nonisolated static let minimumGridCellWidth: CGFloat = 72

    nonisolated static func panelWidth(
        containerWidth: CGFloat,
        safeAreaLeading: CGFloat,
        safeAreaTrailing: CGFloat
    ) -> CGFloat {
        max(
            1,
            min(
                preferredWidth,
                containerWidth
                    - safeAreaLeading
                    - safeAreaTrailing
                    - horizontalMargin * 2
            )
        )
    }

    nonisolated static func panelHeight(
        containerHeight: CGFloat,
        safeAreaTop: CGFloat,
        safeAreaBottom: CGFloat
    ) -> CGFloat {
        max(
            1,
            min(
                preferredHeight,
                containerHeight
                    - safeAreaTop
                    - safeAreaBottom
                    - verticalMargin * 2
            )
        )
    }
}

enum SpeakerAvatarImageSheetIssueText {
    static func validationProblem(
        _ error: SpeakerAvatarPackValidationError,
        localization: AppUILocalization
    ) -> String {
        switch error {
        case .unreadableSheet:
            return localization.text(AppUIStrings.speakerAvatarImageSheetUnreadableReason)
        case .invalidDimensions(_, let width, let height):
            return localization.text(
                AppUIStrings.speakerAvatarImageSheetDimensionsTemplate,
                replacements: [
                    "{width}": String(width),
                    "{height}": String(height)
                ]
            )
        case .missingTransparency:
            return localization.text(AppUIStrings.speakerAvatarImageSheetTransparencyReason)
        case .missingRequiredTile(_, let tile):
            return localization.text(
                AppUIStrings.speakerAvatarImageSheetMissingTileTemplate,
                replacements: ["{tile}": String(tile)]
            )
        case .artworkOutsideSafeArea(_, let tile):
            return localization.text(
                AppUIStrings.speakerAvatarImageSheetSafeAreaTemplate,
                replacements: ["{tile}": String(tile)]
            )
        case .failedToWritePack:
            return localization.text(AppUIStrings.speakerAvatarImageSheetWriteReason)
        }
    }

    static func importFailureReason(
        _ error: Error,
        localization: AppUILocalization
    ) -> String {
        guard let validationError = error as? SpeakerAvatarPackValidationError else {
            return error.localizedDescription
        }
        return validationProblem(validationError, localization: localization)
    }
}

// MARK: - Speaker Tab & Avatar Library Controls
extension SubtitleStylePopupView {
    var speakerControls: some View {
        let _ = logKeyboardLifecycleFunction()
        return VStack(alignment: .leading, spacing: 12) {
            if !isPremiumActive {
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(
                                size: TaptionTypographyMetrics.standardIconSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                        Text(uiText(AppUIStrings.subtitleStyleSpeakerCustomizationTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.panelTitleFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                    }

                    Text(uiText(AppUIStrings.subtitleStyleSpeakerCustomizationDetail))
                        .font(.system(
                            size: TaptionTypographyMetrics.bodyFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                        .fixedSize(horizontal: false, vertical: true)

                    Button(action: {
                        onRequestPremiumFeature(.speakerSettings)
                    }) {
                        Text(uiText(AppUIStrings.premiumFeatureUnlockTitle))
                            .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                            .taptionButtonFamilyBox(.popupPrimary, expandsWidth: true)
                            .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                            .taptionSoftControlChrome(
                                border: editorInterfaceSettings.palette.chromeOutline(0.16)
                            )
                            .accessibilityIdentifier("button.speaker_custom.purchase")
                    }
                    .buttonStyle(.plain)
                    .padding(.top, TaptionDesignMetrics.compactSpacing)
                }
                .padding(TaptionDesignMetrics.standardSpacing)
                .background(editorInterfaceSettings.palette.chromeWash(0.03))
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                        style: .continuous
                    )
                )
                .overlay(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                        style: .continuous
                    )
                    .stroke(
                        editorInterfaceSettings.palette.chromeOutline(0.12),
                        lineWidth: 1
                    )
                )
                .padding(.top, TaptionDesignMetrics.microSpacing)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 12) {
                        speakerSlotCard(for: selectedSpeakerIndex)
                        speakerColorMappingNote
                    }
                    .disabled(!draft.isSpeakerEnabled)
                    .opacity(draft.isSpeakerEnabled ? 1 : 0.4)

                    speakerLearningManagement
                }
            }
        }
    }

    private var speakerLearningManagement: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(uiText(AppUIStrings.subtitleStyleSpeakerLearningTitle))
                .font(.system(
                    size: TaptionTypographyMetrics.panelTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))

            Text(uiText(
                isSpeakerLearningEnabled
                    ? AppUIStrings.subtitleStyleSpeakerLearningDetail
                    : AppUIStrings.subtitleStyleSpeakerLearningRequiresRecognitionDetail
            ))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.64))
                .fixedSize(horizontal: false, vertical: true)

            Button(action: onForgetLearnedSpeakerVoices) {
                Text(uiText(AppUIStrings.subtitleStyleSpeakerLearningForgetTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.buttonFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                    .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
            }
            .buttonStyle(.plain)
            .background(editorInterfaceSettings.palette.panelBackgroundAlt)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                    style: .continuous
                )
                .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
            )
            .accessibilityIdentifier("button.subtitle_style.speaker_learning.forget")
        }
        .padding(TaptionDesignMetrics.standardSpacing)
        .background(editorInterfaceSettings.palette.chromeWash(0.015))
        .taptionSoftCardChrome(
            border: editorInterfaceSettings.palette.chromeOutline(0.06)
        )
        .accessibilityIdentifier("section.subtitle_style.speaker_learning")
    }

    var speakerEnabledToggle: some View {
        Toggle(
            uiText(AppUIStrings.subtitleStyleSpeakerTabTitle),
            isOn: $draft.isSpeakerEnabled
        )
        .toggleStyle(.taptionStandard)
        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
        .accessibilityIdentifier("toggle.subtitle_style.speaker")
    }

    /// The slot picker that replaced four stacked cards.
    ///
    /// Every presentation slot, never a literal count: S4 shipped a color and a
    /// badge-picker row while the old list stopped at three, so S4 could not be
    /// customized at all.
    /// `SpeakerSlotFourParityTests.speakerStyleMenuEnumeratesSlotsInsteadOfALiteralCount`
    /// pins this exact enumeration shape.
    var speakerSlotSelector: some View {
        HStack(spacing: 8) {
            ForEach(Array(SpeakerPresentation.slots.enumerated()), id: \.offset) { index, slot in
                let isSelected = selectedSpeakerIndex == index
                let slotColor = SpeakerPalette.color(hex: draft.speakerColorHex(for: index))
                // Slot id plus the typed or default speaker name (data, not copy).
                let slotAccessibilityName = ["S\(index + 1)", displaySpeakerName(for: index, slot: slot)]
                    .joined(separator: ", ")
                Button {
                    selectedSpeakerIndex = index
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(slotColor)
                            .frame(width: 8, height: 8)
                        Text("S\(index + 1)")
                            .font(.system(
                                size: TaptionTypographyMetrics.buttonFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(
                                isSelected
                                    ? editorInterfaceSettings.palette.accentOnPrimary
                                    : editorInterfaceSettings.palette.chromeInk(0.78)
                            )
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                    .background(
                        isSelected
                            ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                            : editorInterfaceSettings.palette.chromeWash(0.045),
                        in: RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                            style: .continuous
                        )
                    )
                    .overlay(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                            style: .continuous
                        )
                        .stroke(
                            editorInterfaceSettings.palette.chromeOutline(
                                isSelected ? 0.9 : 0.14
                            ),
                            lineWidth: 1
                        )
                    )
                }
                .buttonStyle(.plain)
                .disabled(!draft.isSpeakerEnabled)
                .accessibilityLabel(slotAccessibilityName)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("button.subtitle_style.speaker_slot.\(slot.id)")
            }
        }
        .opacity(draft.isSpeakerEnabled ? 1 : 0.4)
    }

    /// One selected speaker, with prefix (and its style button), avatar, shape,
    /// background and SRT color in a single compact card.
    func speakerSlotCard(for index: Int) -> AnyView {
        let slot = SpeakerPresentation.slots[index]
        let slotColor = SpeakerPalette.color(hex: draft.speakerColorHex(for: index))
        let slotName = "S\(index + 1) (\(displaySpeakerName(for: index, slot: slot)))"
        return AnyView(
            VStack(alignment: .leading, spacing: 8) {
                AnyView(speakerSlotHeader(slotName: slotName, color: slotColor))
                AnyView(speakerSlotInfoSection(for: index, slot: slot))
                AnyView(speakerSlotAvatarSection(for: index))
                AnyView(speakerSlotPlaybackSection(for: index))
                AnyView(speakerSlotAppearanceSection(for: index, slot: slot))
                AnyView(speakerSlotImportStatus)
            }
            .padding(TaptionDesignMetrics.standardSpacing)
            .background(editorInterfaceSettings.palette.chromeWash(0.015))
            .taptionSoftCardChrome(
                border: editorInterfaceSettings.palette.chromeOutline(0.06)
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("card.subtitle_style.speaker.\(slot.id)")
        )
    }

    private func speakerSlotHeader(slotName: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(slotName)
                .font(.system(
                    size: Self.sectionTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(color)
        }
    }

    private func speakerSlotInfoSection(
        for index: Int,
        slot: SpeakerSlot
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            speakerSettingsSectionTitle(
                uiText(AppUIStrings.subtitleStyleSpeakerInfoSectionTitle)
            )

            HStack(spacing: 8) {
                speakerRowLabel(uiText(AppUIStrings.subtitleStyleSpeakerPrefixTitle))

                TextField(
                    uiText(AppUIStrings.subtitleStyleSpeakerPrefixPlaceholder(index + 1)),
                    text: Binding(
                        get: { draft.speakerPrefix(for: index) },
                        set: { draft.setSpeakerPrefix($0, for: index) }
                    )
                )
                .textFieldStyle(.plain)
                .font(.system(
                    size: TaptionTypographyMetrics.bodyFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .background(editorInterfaceSettings.palette.chromeWash(0.045))
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.14)
                )
                .accessibilityLabel(
                    uiText(AppUIStrings.subtitleStyleSpeakerPrefixTitle)
                        + ", S\(index + 1)"
                )
                .accessibilityIdentifier("field.subtitle_style.speaker.prefix.\(slot.id)")

                speakerPrefixStyleButton(for: index, slot: slot)
            }
        }
    }

    private func speakerSlotAvatarSection(for index: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            speakerSettingsSectionTitle(
                uiText(AppUIStrings.subtitleStyleSpeakerAvatarSectionTitle)
            )

            HStack(spacing: 8) {
                speakerRowLabel(uiText(AppUIStrings.subtitleStyleSpeakerAvatarTitle))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        speakerAvatarMainPickerButton(
                            token: nil,
                            speakerIndex: index
                        )
                        ForEach(availableSpeakerAvatarTokens(including: speakerImage(for: index)), id: \.self) { token in
                            speakerAvatarMainPickerButton(
                                token: token,
                                speakerIndex: index
                            )
                        }
                    }
                    .padding(.vertical, TaptionDesignMetrics.hairlineSpacing)
                    .padding(.horizontal, TaptionDesignMetrics.hairlineSpacing)
                }

                Button(uiText(AppUIStrings.subtitleStyleSpeakerAvatarMoreTitle)) {
                    activeAvatarLibrarySpeakerIndex = index
                }
                .buttonStyle(.plain)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
                .background(editorInterfaceSettings.palette.chromeWash(0.045))
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.14)
                )
            }
        }
    }

    private func speakerSlotPlaybackSection(for index: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            speakerSettingsSectionTitle(
                uiText(AppUIStrings.subtitleStyleSpeakerPlaybackSectionTitle)
            )

            HStack(spacing: 8) {
                speakerRowLabel(uiText(AppUIStrings.speakerAvatarDefaultModeTitle))
                speakerAvatarDefaultModeButton(
                    title: uiText(AppUIStrings.speakerAvatarRepresentativeTitle),
                    mode: .representative,
                    speakerIndex: index
                )
                speakerAvatarDefaultModeButton(
                    title: uiText(AppUIStrings.speakerAvatarAutomaticTitle),
                    mode: .automatic,
                    speakerIndex: index
                )
            }
        }
    }

    private func speakerSlotAppearanceSection(
        for index: Int,
        slot: SpeakerSlot
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            speakerSettingsSectionTitle(
                uiText(AppUIStrings.subtitleStyleSpeakerAppearanceSectionTitle)
            )

            VStack(alignment: .leading, spacing: 8) {
                speakerRowLabel(
                    uiText(AppUIStrings.subtitleStyleSpeakerAvatarCropTitle)
                )
                speakerAvatarCropRow(for: index)
            }
            HStack(spacing: 8) {
                speakerRowLabel(
                    uiText(AppUIStrings.subtitleStyleSpeakerAvatarBorderTitle)
                )
                speakerAvatarBorderStyleButton(for: index)
            }
            colorSelector(
                title: uiText(
                    AppUIStrings.subtitleStyleSpeakerAvatarBackgroundColorTitle
                ),
                selection: speakerAvatarBackgroundColorBinding(for: index),
                recommendations: Self.avatarBackgroundColorRecommendations,
                includeTransparent: true
            )

            colorSelector(
                title: uiText(AppUIStrings.subtitleStyleSpeakerColorMappingTitle),
                selection: speakerColorBinding(for: index),
                recommendations: Self.srtColorRecommendations
            )
            .accessibilityIdentifier("row.subtitle_style.speaker_color.\(slot.id)")
        }
    }

    @ViewBuilder
    private var speakerSlotImportStatus: some View {
        if let avatarImportMessage, !avatarImportMessage.isEmpty {
            Text(avatarImportMessage)
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.66))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, TaptionDesignMetrics.hairlineSpacing)
        }
    }

    /// Owner request: the prefix keeps its own font/background, edited next to
    /// the field that produces it.
    func speakerPrefixStyleButton(for index: Int, slot: SpeakerSlot) -> some View {
        let isCustomized = !draft.speakerPrefixStyle(for: index).isInherited
        return Button {
            activePrefixStyleSpeakerIndex = index
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "textformat")
                    .font(.system(
                        size: TaptionTypographyMetrics.standardIconSize,
                        weight: .semibold
                    ))
                Text(uiText(AppUIStrings.subtitleStyleSpeakerPrefixStyleButtonTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.buttonFontSize,
                        weight: .semibold
                    ))
            }
            .foregroundStyle(
                isCustomized
                    ? editorInterfaceSettings.palette.accentOnPrimary
                    : editorInterfaceSettings.palette.chromeInk(0.9)
            )
            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
            .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
            .background(
                isCustomized
                    ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                    : editorInterfaceSettings.palette.chromeWash(0.045)
            )
            .taptionSoftControlChrome(
                border: editorInterfaceSettings.palette.chromeOutline(isCustomized ? 0.9 : 0.14)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            uiText(AppUIStrings.subtitleStyleSpeakerPrefixStyleButtonTitle)
                + ", " + uiText(AppUIStrings.subtitleStyleSpeakerPrefixTitle)
                + ", S\(index + 1)"
        )
        .accessibilityValue(
            isCustomized
                ? uiText(key: "uxd.c3.style.prefix_customized", source: "Customized")
                : ""
        )
        .accessibilityIdentifier("button.subtitle_style.speaker.prefix_style.\(slot.id)")
    }

    func speakerAvatarCropRow(for index: Int) -> some View {
        HStack(spacing: 8) {
            speakerAvatarCropModeButton(
                title: uiText(
                    AppUIStrings.subtitleStyleSpeakerAvatarBorderShapeNoneTitle
                ),
                mode: .none,
                speakerIndex: index
            )
            speakerAvatarCropModeButton(
                title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarCircleTitle),
                mode: .circle,
                speakerIndex: index
            )
            speakerAvatarCropModeButton(
                title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarOriginalTitle),
                mode: .original,
                speakerIndex: index
            )
        }
    }

    func speakerAvatarBorderStyleButton(for index: Int) -> some View {
        let style = draft.speakerAvatarBorderStyle(for: index)
        return Button {
            activeAvatarBorderStyleSpeakerIndex = index
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(
                        SpeakerPalette.color(
                            hex: draft.speakerAvatarBorderColorHex(for: index)
                        )
                    )
                    .frame(width: 12, height: 12)
                Text(avatarBorderLineStyleTitle(style.lineStyle))
                if style.isVisible {
                    Text(
                        appUILocalization.text(
                            AppUIStrings.subtitleStyleAvatarBorderWidthTemplate,
                            replacements: ["{width}": String(style.width)]
                        )
                    )
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.56))
                }
            }
            .font(.system(
                size: TaptionTypographyMetrics.buttonFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
            .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
            .background(editorInterfaceSettings.palette.chromeWash(0.045))
            .taptionSoftControlChrome(
                border: editorInterfaceSettings.palette.chromeOutline(0.14)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("button.subtitle_style.avatar_border_style")
    }

    /// UXD015H S2 "section" step: section titles sit above the 14 pt control labels.
    static var sectionTitleFontSize: CGFloat {
        TaptionTypographyMetrics.sectionTitleFontSize
    }

    func speakerSettingsSectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(
                size: Self.sectionTitleFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, TaptionDesignMetrics.microSpacing)
    }

    func speakerRowLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(
                size: TaptionTypographyMetrics.panelTitleFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
            .fixedSize(horizontal: true, vertical: false)
    }

    /// The SRT color explanation stays, but the four color rows now live inside
    /// each speaker's card, so only the mapping caveat and the collision warning
    /// remain here.
    ///
    /// Opening S4 for customization made a color clash easy to reach (S1 set to
    /// S4's default violet, say). The map stays deterministic, but a plain SRT
    /// still cannot carry both, so say so instead of losing a speaker quietly on
    /// reopen.
    var speakerColorMappingNote: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(uiText(AppUIStrings.subtitleStyleSpeakerColorMappingDetail))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.62))
                .fixedSize(horizontal: false, vertical: true)

            if draft.hasDuplicateSpeakerColors {
                Text(uiText(AppUIStrings.subtitleStyleSpeakerColorMappingDuplicateDetail))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentWarning)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("text.subtitle_style.speaker_color.duplicate_warning")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Owner request (이름·이모지 기억): the card header shows the name the
    /// user actually typed once one exists, falling back to the generic
    /// "Speaker N" label so an untouched slot still reads clearly.
    func displaySpeakerName(for index: Int, slot: SpeakerSlot) -> String {
        let prefix = draft.speakerPrefix(for: index).trimmingCharacters(in: .whitespacesAndNewlines)
        return prefix.isEmpty ? uiText(slot.name) : prefix
    }

    func speakerImage(for index: Int) -> String {
        draft.speakerImage(for: index)
    }

    func setSpeakerImage(for index: Int, to preset: String) {
        draft.setSpeakerImage(preset, for: index)
    }

    func availableSpeakerAvatarTokens(including selectedToken: String?) -> [String] {
        var tokens = SpeakerAvatarBuiltInPacks.all.map {
            SpeakerAvatarFrameToken.make(
                character: $0.character,
                selection: SpeakerAvatarTileSelection(pack: .talking, tile: 1)
            )
        }
        tokens.append(contentsOf: importedAvatarPackManifests.map {
            SpeakerAvatarFrameToken.make(
                character: $0.character,
                selection: SpeakerAvatarTileSelection(pack: .talking, tile: 1)
            )
        })
        if let selectedToken, !selectedToken.isEmpty, !tokens.contains(selectedToken) {
            tokens.insert(selectedToken, at: 0)
        }
        var seen = Set<String>()
        return tokens.filter { seen.insert($0).inserted }
    }

    func speakerAvatarDefaultModeButton(
        title: String,
        mode: SpeakerAvatarPlaybackMode,
        speakerIndex: Int
    ) -> some View {
        let behavior = draft.normalized.speakerAvatarBehavior(for: speakerIndex)
        let supportsAutomatic = behavior.character.map {
                SpeakerAvatarPackCapabilityRegistry.shared
                    .capabilities(for: $0)
                    .supportsAutomaticTalking
            } == true
        let effectiveMode = behavior.mode == .automatic && !supportsAutomatic
            ? SpeakerAvatarPlaybackMode.representative
            : behavior.mode
        let isSelected = effectiveMode == mode
        let isEnabled = mode != .automatic || supportsAutomatic
        return Button(title) {
            draft.setSpeakerAvatarPlaybackMode(mode, for: speakerIndex)
        }
        .buttonStyle(.plain)
        .font(.system(
            size: TaptionTypographyMetrics.buttonFontSize,
            weight: .semibold
        ))
        .foregroundStyle(
            isSelected
                ? editorInterfaceSettings.palette.accentOnPrimary
                : editorInterfaceSettings.palette.chromeInk(0.78)
        )
        .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
        .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
        .background(
            isSelected
                ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                : editorInterfaceSettings.palette.chromeWash(0.045)
        )
        .taptionSoftControlChrome(
            border: editorInterfaceSettings.palette.chromeOutline(0.14)
        )
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.42)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    func speakerColorBinding(for index: Int) -> Binding<String> {
        Binding<String>(
            get: { draft.speakerColorHex(for: index) },
            set: { draft.setSpeakerColorHex($0, for: index) }
        )
    }

    func speakerAvatarCropMode(for index: Int) -> SpeakerAvatarCropMode {
        draft.speakerAvatarCropMode(for: index)
    }

    func setSpeakerAvatarCropMode(_ mode: SpeakerAvatarCropMode, for index: Int) {
        draft.setSpeakerAvatarCropMode(mode, for: index)
    }

    func speakerAvatarBackgroundColorBinding(for index: Int) -> Binding<String> {
        Binding<String>(
            get: { draft.speakerAvatarBackgroundColorHex(for: index) },
            set: { draft.setSpeakerAvatarBackgroundColorHex($0, for: index) }
        )
    }

    func speakerAvatarBackgroundColor(for index: Int) -> Color? {
        let hex = draft.speakerAvatarBackgroundColorHex(for: index)
        return hex.isEmpty ? nil : SpeakerPalette.color(hex: hex)
    }

    func speakerAvatarBorderColor(for index: Int) -> Color {
        SpeakerPalette.color(hex: draft.speakerAvatarBorderColorHex(for: index))
    }

    func speakerAvatarSquareCornerRadius(size: CGFloat) -> CGFloat {
        min(
            size / 2,
            CGFloat(draft.normalized.backgroundCornerRadius) * size / 44
        )
    }

    func speakerAvatarMainPickerButton(
        token: String?,
        speakerIndex: Int
    ) -> some View {
        let selectedToken = speakerImage(for: speakerIndex)
        let accentColor = SpeakerPalette.color(hex: draft.speakerColorHex(for: speakerIndex))
        let isSelected = (token ?? "") == selectedToken
        return Button {
            setSpeakerImage(for: speakerIndex, to: token ?? "")
        } label: {
            Group {
                if let token, !token.isEmpty {
                    SpeakerAvatarBadgeView(
                        token: token,
                        accentColor: isSelected ? editorInterfaceSettings.palette.accentOnPrimary : accentColor,
                        size: 26,
                        cropMode: speakerAvatarCropMode(for: speakerIndex),
                        showsBorder: draft.speakerAvatarShowsBorder(for: speakerIndex),
                        backgroundColor: speakerAvatarBackgroundColor(for: speakerIndex),
                        borderColor: speakerAvatarBorderColor(for: speakerIndex),
                        borderStyle: draft.speakerAvatarBorderStyle(for: speakerIndex),
                        squareCornerRadius: speakerAvatarSquareCornerRadius(size: 26)
                    )
                } else {
                    Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarNoneTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(isSelected ? editorInterfaceSettings.palette.accentOnPrimary : editorInterfaceSettings.palette.chromeInk(0.74))
                        .frame(width: 26, height: 26)
                        .background(isSelected ? editorInterfaceSettings.palette.accentPrimaryStrongFill : editorInterfaceSettings.palette.chromeWash(0.045))
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(editorInterfaceSettings.palette.chromeOutline(isSelected ? 0.92 : 0.2), lineWidth: 1)
                        )
                }
            }
            .padding(TaptionDesignMetrics.hairlineSpacing)
            .frame(minWidth: 30, minHeight: 30)
            .background(isSelected && token != nil ? editorInterfaceSettings.palette.accentPrimaryStrongFill : Color.clear)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.microCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.microCornerRadius,
                    style: .continuous
                )
                    .stroke(editorInterfaceSettings.palette.chromeOutline(isSelected && token != nil ? 0.92 : 0.14), lineWidth: token == nil ? 0 : 1)
            )
        }
        .buttonStyle(.plain)
        .taptionButtonFamilyLayoutNeutralHitTarget(.compactStep, visibleHeight: 30)
        .accessibilityLabel(
            token.flatMap { $0.isEmpty ? nil : avatarLabel(for: $0) }
                ?? uiText(AppUIStrings.subtitleStyleSpeakerAvatarNoneTitle)
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    func speakerAvatarCropModeButton(
        title: String,
        mode: SpeakerAvatarCropMode,
        speakerIndex: Int
    ) -> some View {
        let isSelected = speakerAvatarCropMode(for: speakerIndex) == mode
        return Button(title) {
            setSpeakerAvatarCropMode(mode, for: speakerIndex)
        }
        .buttonStyle(.plain)
        .font(.system(
            size: TaptionTypographyMetrics.buttonFontSize,
            weight: .semibold
        ))
        .foregroundStyle(isSelected ? editorInterfaceSettings.palette.accentOnPrimary : editorInterfaceSettings.palette.chromeInk(0.78))
        .frame(
            maxWidth: .infinity,
            minHeight: TaptionControlMetrics.minimumTouchTargetHeight
        )
        .background(isSelected ? editorInterfaceSettings.palette.accentPrimaryStrongFill : editorInterfaceSettings.palette.chromeWash(0.045))
        .taptionSoftControlChrome(
            border: editorInterfaceSettings.palette.chromeOutline(0.14)
        )
        .accessibilityIdentifier(
            "button.subtitle_style.avatar_border_shape.\(mode.rawValue)"
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    func speakerAvatarBorderStyleOverlay(for speakerIndex: Int) -> some View {
        GeometryReader { proxy in
            let safeArea = proxy.safeAreaInsets
            let panelWidth = SpeakerAvatarBorderStylePopupLayout.panelWidth(
                containerWidth: proxy.size.width,
                safeAreaLeading: safeArea.leading,
                safeAreaTrailing: safeArea.trailing
            )
            let panelHeight = SpeakerAvatarBorderStylePopupLayout.panelHeight(
                containerHeight: proxy.size.height,
                safeAreaTop: safeArea.top,
                safeAreaBottom: safeArea.bottom
            )
            let safeWidth = max(
                0,
                proxy.size.width - safeArea.leading - safeArea.trailing
            )
            let safeHeight = max(
                0,
                proxy.size.height - safeArea.top - safeArea.bottom
            )

            ZStack {
                editorInterfaceSettings.palette.overlayScrim
                    .ignoresSafeArea()
                    .onTapGesture {
                        activeAvatarBorderStyleSpeakerIndex = nil
                    }

                VStack(alignment: .leading, spacing: 12) {
                    Text(
                        uiText(
                            AppUIStrings
                                .subtitleStyleSpeakerAvatarBorderStyleTitle
                        )
                    )
                        .font(.system(
                            size: TaptionTypographyMetrics.screenTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(
                            editorInterfaceSettings.palette.chromeInk(1)
                        )

                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(
                                uiText(
                                    AppUIStrings
                                        .subtitleStyleSpeakerAvatarBorderLineTitle
                                )
                            )
                                .font(.system(
                                    size: TaptionTypographyMetrics.metadataFontSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(
                                    editorInterfaceSettings.palette.chromeInk(0.78)
                                )

                            LazyVGrid(
                                columns: [
                                    GridItem(
                                        .adaptive(
                                            minimum:
                                                SpeakerAvatarBorderStylePopupLayout
                                                .minimumGridCellWidth
                                        ),
                                        spacing: 8
                                    )
                                ],
                                alignment: .leading,
                                spacing: 8
                            ) {
                                avatarBorderLineStylePreview(
                                    for: speakerIndex
                                )
                                ForEach(
                                    SpeakerAvatarBorderLineStyle.allCases,
                                    id: \.rawValue
                                ) { lineStyle in
                                    avatarBorderLineStyleButton(
                                        lineStyle,
                                        speakerIndex: speakerIndex
                                    )
                                }
                            }

                            sliderRow(
                                uiText(
                                    AppUIStrings
                                        .subtitleStyleSpeakerAvatarBorderWidthTitle
                                ),
                                value: avatarBorderWidthBinding(
                                    for: speakerIndex
                                ),
                                range: SpeakerAvatarBorderStyle
                                    .supportedWidthRange,
                                step: 1,
                                valueLabel: {
                                    appUILocalization.text(
                                        AppUIStrings
                                            .subtitleStyleAvatarBorderWidthTemplate,
                                        replacements: [
                                            "{width}": String($0)
                                        ]
                                    )
                                }
                            )
                            .disabled(
                                draft.speakerAvatarBorderStyle(
                                    for: speakerIndex
                                ).lineStyle == .none
                            )

                            colorSelector(
                                title: uiText(
                                    AppUIStrings
                                        .subtitleStyleSpeakerAvatarBorderColorTitle
                                ),
                                selection: avatarBorderColorBinding(
                                    for: speakerIndex
                                ),
                                recommendations: Self.srtColorRecommendations
                            )
                            .disabled(
                                draft.speakerAvatarBorderStyle(
                                    for: speakerIndex
                                ).lineStyle == .none
                            )
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier(
                        "scroll.subtitle_style.avatar_border_style"
                    )

                    HStack {
                        Spacer()
                        Button(
                            uiText(
                                AppUIStrings
                                    .subtitleStyleSpeakerAvatarDoneTitle
                            )
                        ) {
                            activeAvatarBorderStyleSpeakerIndex = nil
                        }
                        .buttonStyle(.plain)
                        .font(.system(
                            size: TaptionTypographyMetrics.buttonFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(
                            editorInterfaceSettings.palette.accentOnPrimary
                        )
                        .frame(
                            minHeight:
                                TaptionControlMetrics.minimumTouchTargetHeight
                        )
                        .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                        .background(
                            editorInterfaceSettings.palette
                                .accentPrimaryStrongFill
                        )
                        .clipShape(
                            RoundedRectangle(
                                cornerRadius:
                                    TaptionDesignMetrics.controlCornerRadius,
                                style: .continuous
                            )
                        )
                        .accessibilityIdentifier(
                            "button.subtitle_style.avatar_border_style.done"
                        )
                    }
                }
                .padding(TaptionDesignMetrics.standardPadding)
                .frame(
                    width: panelWidth,
                    height: panelHeight,
                    alignment: .topLeading
                )
                .taptionMainScreenPopupChrome(
                    palette: editorInterfaceSettings.palette
                )
                .position(
                    x: safeArea.leading + safeWidth / 2,
                    y: safeArea.top + safeHeight / 2
                )
            }
        }
    }

    func avatarBorderLineStylePreview(
        for speakerIndex: Int
    ) -> some View {
        let style = draft.speakerAvatarBorderStyle(
            for: speakerIndex
        ).normalized
        let usesGuide = style.lineStyle == .none
        return Circle()
            .stroke(
                usesGuide
                    ? editorInterfaceSettings.palette.chromeOutline(0.18)
                    : speakerAvatarBorderColor(for: speakerIndex),
                style: usesGuide
                    ? StrokeStyle(lineWidth: 1, dash: [3, 3])
                    : avatarBorderPreviewStrokeStyle(style)
            )
            .frame(width: 36, height: 36)
            .frame(
                maxWidth: .infinity,
                minHeight: TaptionControlMetrics.minimumTouchTargetHeight
            )
            .accessibilityHidden(true)
    }

    func avatarBorderPreviewStrokeStyle(
        _ style: SpeakerAvatarBorderStyle
    ) -> StrokeStyle {
        let lineWidth = CGFloat(style.normalized.width)
        switch style.normalized.lineStyle {
        case .none, .solid:
            return StrokeStyle(lineWidth: lineWidth)
        case .dashed:
            return StrokeStyle(
                lineWidth: lineWidth,
                lineCap: .round,
                dash: [lineWidth * 3, lineWidth * 2]
            )
        case .dotted:
            return StrokeStyle(
                lineWidth: lineWidth,
                lineCap: .round,
                dash: [0, lineWidth * 2.2]
            )
        }
    }

    func avatarBorderLineStyleButton(
        _ lineStyle: SpeakerAvatarBorderLineStyle,
        speakerIndex: Int
    ) -> some View {
        let isSelected = draft.speakerAvatarBorderStyle(for: speakerIndex).lineStyle
            == lineStyle
        return Button {
            var style = draft.speakerAvatarBorderStyle(for: speakerIndex)
            style.lineStyle = lineStyle
            draft.setSpeakerAvatarBorderStyle(style, for: speakerIndex)
        } label: {
            Text(avatarBorderLineStyleTitle(lineStyle))
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(
                    maxWidth: .infinity,
                    minHeight: TaptionControlMetrics.minimumTouchTargetHeight
                )
                .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(
            isSelected
                ? editorInterfaceSettings.palette.accentOnPrimary
                : editorInterfaceSettings.palette.chromeInk(0.78)
        )
        .background(
            isSelected
                ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                : editorInterfaceSettings.palette.chromeWash(0.045)
        )
        .taptionSoftControlChrome(
            border: editorInterfaceSettings.palette.chromeOutline(0.14)
        )
        .accessibilityIdentifier(
            "button.subtitle_style.avatar_border_line.\(lineStyle.rawValue)"
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    func avatarBorderLineStyleTitle(
        _ lineStyle: SpeakerAvatarBorderLineStyle
    ) -> String {
        switch lineStyle {
        case .none:
            return uiText(AppUIStrings.subtitleStyleSpeakerAvatarBorderNoneTitle)
        case .solid:
            return uiText(AppUIStrings.subtitleStyleSpeakerAvatarBorderSolidTitle)
        case .dashed:
            return uiText(AppUIStrings.subtitleStyleSpeakerAvatarBorderDashedTitle)
        case .dotted:
            return uiText(AppUIStrings.subtitleStyleSpeakerAvatarBorderDottedTitle)
        }
    }

    func avatarBorderWidthBinding(for index: Int) -> Binding<Int> {
        Binding<Int>(
            get: { draft.speakerAvatarBorderStyle(for: index).width },
            set: { width in
                var style = draft.speakerAvatarBorderStyle(for: index)
                style.width = width
                draft.setSpeakerAvatarBorderStyle(style, for: index)
            }
        )
    }

    func avatarBorderColorBinding(for index: Int) -> Binding<String> {
        Binding<String>(
            get: { draft.speakerAvatarBorderColorHex(for: index) },
            set: { colorHex in
                var style = draft.speakerAvatarBorderStyle(for: index)
                style.colorHex = colorHex
                draft.setSpeakerAvatarBorderStyle(style, for: index)
            }
        )
    }

    @ViewBuilder
    func speakerAvatarLibraryOverlay(for speakerIndex: Int) -> some View {
        let slot = SpeakerPresentation.slots[speakerIndex]
        let accentColor = SpeakerPalette.color(hex: draft.speakerColorHex(for: speakerIndex))
        let maleTokens = builtInSpeakerAvatarTokens(in: .male)
        let femaleTokens = builtInSpeakerAvatarTokens(in: .female)
        let characterTokens = builtInSpeakerAvatarTokens(in: .character)
        let animalTokens = builtInSpeakerAvatarTokens(in: .animal)

        editorInterfaceSettings.palette.overlayScrim
            .ignoresSafeArea()
            .onTapGesture {
                activeAvatarLibrarySpeakerIndex = nil
            }

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarLibraryTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.screenTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                    Text(displaySpeakerName(for: speakerIndex, slot: slot))
                        .font(.system(
                            size: TaptionTypographyMetrics.bodyFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(accentColor)
                }
                Spacer()
                Button(uiText(AppUIStrings.subtitleStyleSpeakerAvatarDoneTitle)) {
                    activeAvatarLibrarySpeakerIndex = nil
                }
                .buttonStyle(.plain)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
            }

            Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarLibraryDetail))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.64))

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    if !maleTokens.isEmpty {
                        avatarLibrarySection(
                            title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarMenTitle),
                            tokens: maleTokens,
                            speakerIndex: speakerIndex
                        )
                    }
                    if !femaleTokens.isEmpty {
                        avatarLibrarySection(
                            title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarWomenTitle),
                            tokens: femaleTokens,
                            speakerIndex: speakerIndex
                        )
                    }
                    if !characterTokens.isEmpty {
                        avatarLibrarySection(
                            title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarCharactersTitle),
                            tokens: characterTokens,
                            speakerIndex: speakerIndex
                        )
                    }
                    if !animalTokens.isEmpty {
                        avatarLibrarySection(
                            title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarAnimalsTitle),
                            tokens: animalTokens,
                            speakerIndex: speakerIndex
                        )
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarImportedTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.panelTitleFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))

                        if importedAvatarPackManifests.isEmpty {
                            Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarImportedEmptyDetail))
                                .font(.system(
                                    size: TaptionTypographyMetrics.metadataFontSize,
                                    weight: .regular
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.52))
                        } else {
                            LazyVGrid(columns: avatarLibraryColumns, alignment: .leading, spacing: 8) {
                                ForEach(importedAvatarPackManifests, id: \.character.storageToken) { manifest in
                                    avatarLibraryTile(
                                        token: SpeakerAvatarFrameToken.make(
                                            character: manifest.character,
                                            selection: SpeakerAvatarTileSelection(
                                                pack: .talking,
                                                tile: 1
                                            )
                                        ),
                                        label: manifest.displayName,
                                        speakerIndex: speakerIndex
                                    )
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarTemplateTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.panelTitleFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))

                        Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarTemplateDetail))
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .regular
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.58))
                            .fixedSize(horizontal: false, vertical: true)

                        Button(action: prepareAvatarReferenceTemplateExport) {
                            Label(
                                uiText(
                                    AppUIStrings.subtitleStyleSpeakerAvatarTemplateDownloadTitle
                                ),
                                systemImage: "square.and.arrow.down"
                            )
                            .font(.system(
                                size: TaptionTypographyMetrics.buttonFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.88))
                            .frame(maxWidth: .infinity)
                            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                            .background(editorInterfaceSettings.palette.chromeWash(0.045))
                            .taptionSoftControlChrome(
                                border: editorInterfaceSettings.palette.chromeOutline(0.14)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier(
                            "button.subtitle_style.speaker_avatar.download_template"
                        )

                        if let avatarImportMessage, !avatarImportMessage.isEmpty {
                            Text(avatarImportMessage)
                                .font(.system(
                                    size: TaptionTypographyMetrics.metadataFontSize,
                                    weight: .regular
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.66))
                        }
                    }
                    .padding(TaptionDesignMetrics.standardSpacing)
                    .background(editorInterfaceSettings.palette.chromeWash(0.025))
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                            style: .continuous
                        )
                    )
                }
            }
            .background(editorInterfaceSettings.palette.scrollSurface(replacingDark: Color.clear))

            HStack(spacing: 8) {
                Button(uiText(AppUIStrings.subtitleStyleSpeakerAvatarNoneTitle)) {
                    setSpeakerImage(for: speakerIndex, to: "")
                    activeAvatarLibrarySpeakerIndex = nil
                }
                .buttonStyle(.plain)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.82))
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                .background(editorInterfaceSettings.palette.chromeWash(0.045))
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.14)
                )

                Button(uiText(AppUIStrings.subtitleStyleSpeakerAvatarImportTitle)) {
                    requestAvatarPackImport(speakerIndex: speakerIndex)
                }
                .buttonStyle(.plain)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
            }
        }
        .padding(TaptionDesignMetrics.standardPadding)
        .frame(width: horizontalSizeClass == .compact ? 360 : 520, height: horizontalSizeClass == .compact ? 430 : 470, alignment: .topLeading)
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .padding(.horizontal, TaptionDesignMetrics.standardPadding)
    }

    func builtInSpeakerAvatarTokens(
        in category: SpeakerAvatarCategory
    ) -> [String] {
        SpeakerAvatarBuiltInPacks.all
            .filter { $0.category == category }
            .map {
                SpeakerAvatarFrameToken.make(
                    character: $0.character,
                    selection: SpeakerAvatarTileSelection(pack: .talking, tile: 1)
                )
            }
    }

    func avatarLibrarySection(
        title: String,
        tokens: [String],
        speakerIndex: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(
                    size: TaptionTypographyMetrics.panelTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))

            LazyVGrid(columns: avatarLibraryColumns, alignment: .leading, spacing: 8) {
                ForEach(tokens, id: \.self) { token in
                    avatarLibraryTile(
                        token: token,
                        label: avatarLabel(for: token),
                        speakerIndex: speakerIndex
                    )
                }
            }
        }
    }

    func avatarLibraryTile(
        token: String,
        label: String,
        speakerIndex: Int
    ) -> some View {
        let accentColor = SpeakerPalette.color(hex: draft.speakerColorHex(for: speakerIndex))
        let isSelected = speakerImage(for: speakerIndex) == token
        return ZStack {
            Button {
                setSpeakerImage(for: speakerIndex, to: token)
                activeAvatarLibrarySpeakerIndex = nil
            } label: {
                VStack(spacing: 8) {
                    SpeakerAvatarBadgeView(
                        token: token,
                        accentColor: isSelected ? editorInterfaceSettings.palette.accentOnPrimary : accentColor,
                        size: 34,
                        cropMode: speakerAvatarCropMode(for: speakerIndex),
                        showsBorder: draft.speakerAvatarShowsBorder(for: speakerIndex),
                        backgroundColor: speakerAvatarBackgroundColor(for: speakerIndex),
                        borderColor: speakerAvatarBorderColor(for: speakerIndex),
                        borderStyle: draft.speakerAvatarBorderStyle(for: speakerIndex),
                        squareCornerRadius: speakerAvatarSquareCornerRadius(size: 34)
                    )
                    Text(label)
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .medium
                        ))
                        .foregroundStyle(isSelected ? editorInterfaceSettings.palette.accentOnPrimary : editorInterfaceSettings.palette.chromeInk(0.78))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
                .padding(.vertical, TaptionDesignMetrics.compactSpacing)
                .frame(maxWidth: .infinity, minHeight: 86)
                .background(isSelected ? editorInterfaceSettings.palette.accentPrimaryStrongFill : editorInterfaceSettings.palette.chromeWash(0.04))
                .taptionSoftCardChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(
                        isSelected ? 0.88 : 0.14
                    )
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    var avatarLibraryColumns: [GridItem] {
        let count = horizontalSizeClass == .compact ? 4 : 5
        return Array(repeating: GridItem(.flexible(minimum: 0, maximum: .infinity), spacing: 8), count: count)
    }

    func avatarLabel(for token: String) -> String {
        if let frame = SpeakerAvatarFrameToken.parse(token) {
            if let builtIn = SpeakerAvatarBuiltInPacks.descriptor(for: frame.character) {
                return uiText(builtIn.displayName)
            }
            if let imported = importedAvatarPackManifests.first(where: {
                $0.character == frame.character
            }) {
                return imported.displayName
            }
        }
        return SpeakerAvatarCatalog.displayName(for: token)
            .map(uiText)
            ?? token
    }

    func reloadAvatarLibrarySnapshot() {
        importedAvatarPackManifests = SpeakerAvatarPackStore.shared.importedManifests()
        avatarImportMessage = nil
        let preservedCharacters: Set<SpeakerAvatarCharacterReference> = Set(
            draft.normalized.speakerAvatarProjectConfiguration
                .speakerBehaviors.compactMap { behavior in
                    guard let character = behavior.character,
                          character.isImported else { return nil }
                    return character
                }
        )
        Task { @MainActor in
            let result = await Task.detached(priority: .utility) {
                try? SpeakerAvatarImageSheetStore.shared.synchronizeUserPacks(
                    preserving: preservedCharacters
                )
            }.value
            if let result {
                importedAvatarPackManifests = result.manifests
                avatarImportMessage = result.rejectedIssues.first.map(
                    localizedAvatarImageSheetSyncIssue
                )
            }
        }
    }

    func localizedAvatarImageSheetSyncIssue(
        _ issue: SpeakerAvatarImageSheetSyncIssue
    ) -> String {
        let problem: String
        switch issue.problem {
        case .missingTalkingSheet:
            problem = uiText(AppUIStrings.speakerAvatarImageSheetMissingTalkingReason)
        case .validation(let error):
            problem = localizedAvatarImageSheetValidationProblem(error)
        }
        return appUILocalization.text(
            AppUIStrings.speakerAvatarImageSheetIssueTemplate,
            replacements: [
                "{filename}": issue.filename,
                "{problem}": problem
            ]
        )
    }

    func localizedAvatarImageSheetValidationProblem(
        _ error: SpeakerAvatarPackValidationError
    ) -> String {
        SpeakerAvatarImageSheetIssueText.validationProblem(
            error,
            localization: appUILocalization
        )
    }

    func requestAvatarPackImport(speakerIndex: Int) {
        pendingAvatarImportSpeakerIndex = speakerIndex
        isAvatarImportSourceChooserPresented = true
    }

    func handleAvatarPhotoSelection(_ items: [PhotosPickerItem]) {
        guard pendingAvatarImportSpeakerIndex != nil else { return }
        guard (1...2).contains(items.count) else {
            avatarImportMessage = uiText(AppUIStrings.speakerAvatarImportOneOrTwoSheetsReason)
            pendingAvatarImportSpeakerIndex = nil
            selectedAvatarPhotoItems = []
            return
        }

        Task {
            let temporaryDirectory = FileManager.default.temporaryDirectory
                .appendingPathComponent("avatar-photo-import-\(UUID().uuidString)", isDirectory: true)
            do {
                try FileManager.default.createDirectory(
                    at: temporaryDirectory,
                    withIntermediateDirectories: true
                )
                defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

                var urls: [URL] = []
                for (index, item) in items.enumerated() {
                    guard let data = try await item.loadTransferable(type: Data.self),
                          UIImage(data: data) != nil else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                    let url = temporaryDirectory
                        .appendingPathComponent("avatar-sheet-\(index + 1).png")
                    try data.write(to: url, options: .atomic)
                    urls.append(url)
                }

                await MainActor.run {
                    selectedAvatarPhotoItems = []
                    handleAvatarImportResult(.success(urls))
                }
            } catch {
                await MainActor.run {
                    selectedAvatarPhotoItems = []
                    handleAvatarImportResult(.failure(error))
                }
            }
        }
    }

    func handleAvatarImportResult(_ result: Result<[URL], Error>) {
        guard let speakerIndex = pendingAvatarImportSpeakerIndex else { return }
        defer { pendingAvatarImportSpeakerIndex = nil }

        switch result {
        case .success(let urls):
            guard let sheets = orderedAvatarPackURLs(urls) else {
                avatarImportMessage = uiText(AppUIStrings.speakerAvatarImportOneOrTwoSheetsReason)
                return
            }
            do {
                let manifest = try SpeakerAvatarImageSheetStore.shared.importPack(
                    talkingURL: sheets.talking,
                    expressionURL: sheets.expression,
                    displayName: sheets.displayName
                )
                importedAvatarPackManifests = SpeakerAvatarPackStore.shared.importedManifests()
                draft.setSpeakerAvatarCharacter(manifest.character, for: speakerIndex)
                avatarImportMessage = nil
            } catch {
                avatarImportMessage = localizedAvatarImportFailedMessage(
                    SpeakerAvatarImageSheetIssueText.importFailureReason(
                        error,
                        localization: appUILocalization
                    )
                )
            }
        case .failure(let error):
            avatarImportMessage = localizedAvatarImportFailedMessage(
                SpeakerAvatarImageSheetIssueText.importFailureReason(
                    error,
                    localization: appUILocalization
                )
            )
        }
    }

    func orderedAvatarPackURLs(
        _ urls: [URL]
    ) -> (talking: URL, expression: URL?, displayName: String)? {
        guard (1...2).contains(urls.count) else { return nil }
        if let onlyURL = urls.first, urls.count == 1 {
            return (
                talking: onlyURL,
                expression: nil,
                displayName: avatarDisplayName(fromTalkingURL: onlyURL)
            )
        }
        let expressionHints = ["expression", "emotion", "situation", "표정", "상황"]
        let talkingHints = ["talk", "speak", "speech", "말하기", "대화"]
        let lowered = urls.map { $0.deletingPathExtension().lastPathComponent.lowercased() }
        let expressionIndex = lowered.firstIndex { name in
            expressionHints.contains { name.contains($0) }
        }
        let talkingIndex = lowered.firstIndex { name in
            talkingHints.contains { name.contains($0) }
        }
        let talking: URL
        let expression: URL
        if let expressionIndex {
            expression = urls[expressionIndex]
            talking = urls[expressionIndex == 0 ? 1 : 0]
        } else if let talkingIndex {
            talking = urls[talkingIndex]
            expression = urls[talkingIndex == 0 ? 1 : 0]
        } else {
            let sorted = urls.sorted {
                $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending
            }
            talking = sorted[0]
            expression = sorted[1]
        }
        let rawName = talking.deletingPathExtension().lastPathComponent
        let displayName = rawName
            .replacingOccurrences(of: "talking", with: "", options: [.caseInsensitive])
            .replacingOccurrences(of: "speech", with: "", options: [.caseInsensitive])
            .trimmingCharacters(in: CharacterSet(charactersIn: "-_ "))
        return (
            talking: talking,
            expression: expression,
            displayName: displayName.isEmpty ? avatarDisplayName(fromTalkingURL: talking) : displayName
        )
    }

    private func avatarDisplayName(fromTalkingURL url: URL) -> String {
        let rawName = url.deletingPathExtension().lastPathComponent
        let displayName = rawName
            .replacingOccurrences(of: "talking", with: "", options: [.caseInsensitive])
            .replacingOccurrences(of: "speech", with: "", options: [.caseInsensitive])
            .trimmingCharacters(in: CharacterSet(charactersIn: "-_ "))
        return displayName.isEmpty ? rawName : displayName
    }

    func localizedAvatarImportFailedMessage(_ reason: String) -> String {
        appUILocalization.text(
            AppUIStrings.subtitleStyleSpeakerAvatarImportFailedTemplate,
            replacements: ["{reason}": appUILocalization.text(reason)]
        )
    }

    func prepareAvatarReferenceTemplateExport() {
        avatarImportMessage = nil
        guard let pngData = SpeakerAvatarReferenceTemplate.pngData() else {
            avatarImportMessage = uiText(
                AppUIStrings.speakerAvatarReferenceTemplateGenerationFailedReason
            )
            return
        }
        discardAvatarReferenceTemplateExport(
            activeAvatarReferenceTemplateExportRequest
        )
        let exportURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                uiText(AppUIStrings.speakerAvatarReferenceTemplateFilename)
            )
            .appendingPathExtension("png")
        do {
            try pngData.write(to: exportURL, options: .atomic)
            activeAvatarReferenceTemplateExportRequest =
                SubtitleStyleFileExportRequest(fileURL: exportURL)
        } catch {
            avatarImportMessage = appUILocalization.text(
                AppUIStrings.subtitleStyleSpeakerAvatarTemplateExportFailedTemplate,
                replacements: [
                    "{reason}": appUILocalization.text(error.localizedDescription)
                ]
            )
        }
    }

    func discardAvatarReferenceTemplateExport(
        _ request: SubtitleStyleFileExportRequest?
    ) {
        guard let request else { return }
        try? FileManager.default.removeItem(at: request.fileURL)
        if activeAvatarReferenceTemplateExportRequest == request {
            activeAvatarReferenceTemplateExportRequest = nil
        }
    }

    func handleAvatarReferenceTemplateExportResult(_ result: Result<URL, Error>) {
        switch result {
        case .success:
            avatarImportMessage = nil
        case .failure(let error):
            let nsError = error as NSError
            guard nsError.domain != NSCocoaErrorDomain
                    || nsError.code != CocoaError.userCancelled.rawValue else {
                avatarImportMessage = nil
                return
            }
            avatarImportMessage = appUILocalization.text(
                AppUIStrings.subtitleStyleSpeakerAvatarTemplateExportFailedTemplate,
                replacements: ["{reason}": appUILocalization.text(error.localizedDescription)]
            )
        }
    }

    func localizedAvatarSaveFailedMessage(_ reason: String) -> String {
        appUILocalization.text(
            AppUIStrings.subtitleStyleSpeakerAvatarSaveFailedTemplate,
            replacements: ["{reason}": appUILocalization.text(reason)]
        )
    }

    func localizedFontImportSuccessMessage(_ font: String) -> String {
        appUILocalization.text(
            AppUIStrings.subtitleStyleFontImportSuccessTemplate,
            replacements: ["{font}": font]
        )
    }

    func localizedFontImportFailedMessage(_ reason: String) -> String {
        appUILocalization.text(
            AppUIStrings.subtitleStyleFontImportFailedTemplate,
            replacements: ["{reason}": appUILocalization.text(reason)]
        )
    }

    func premiumFeature(for tab: StyleTab) -> PremiumFeature? {
        switch tab {
        case .text, .background, .system, .decor:
            return nil
        case .speaker:
            return .speakerSettings
        }
    }
}
