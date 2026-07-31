import SwiftUI

// MARK: - Speaker Tab & Avatar Library Controls
extension SubtitleStylePopupView {
    var speakerControls: some View {
        let _ = logKeyboardLifecycleFunction()
        return VStack(alignment: .leading, spacing: 14) {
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
                        .padding(.horizontal, 10)
                        .fixedSize(horizontal: false, vertical: true)

                    Button(action: {
                        onRequestPremiumFeature(.speakerSettings)
                    }) {
                        Text(uiText(AppUIStrings.premiumFeatureUnlockTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.buttonFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                            .accessibilityIdentifier("button.speaker_custom.purchase")
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                }
                .padding(14)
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
                .padding(.top, 4)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    // Every presentation slot, never a literal count: S4 shipped a
                    // color and a badge-picker row while this list still stopped
                    // at three, so S4 could not be customized at all.
                    // `SpeakerSlotFourParityTests.speakerStyleMenuEnumeratesSlotsInsteadOfALiteralCount`
                    // pins this exact enumeration shape.
                    ForEach(Array(SpeakerPresentation.slots.enumerated()), id: \.offset) { index, slot in
                        let slotName = "S\(index + 1) (\(displaySpeakerName(for: index, slot: slot)))"

                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(SpeakerPalette.color(hex: draft.speakerColorHex(for: index)))
                                    .frame(width: 8, height: 8)
                                Text(slotName)
                                    .font(.system(
                                        size: TaptionTypographyMetrics.panelTitleFontSize,
                                        weight: .semibold
                                    ))
                                    .foregroundStyle(SpeakerPalette.color(hex: draft.speakerColorHex(for: index)))
                            }

                            HStack(spacing: 12) {
                                Text(uiText(AppUIStrings.subtitleStyleSpeakerPrefixTitle))
                                    .font(.system(
                                        size: TaptionTypographyMetrics.metadataFontSize,
                                        weight: .regular
                                    ))
                                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.62))
                                    .frame(width: 50, alignment: .leading)

                                TextField(uiText(AppUIStrings.subtitleStyleSpeakerPrefixPlaceholder(index + 1)), text: Binding(
                                    get: { draft.speakerPrefix(for: index) },
                                    set: { draft.setSpeakerPrefix($0, for: index) }
                                ))
                                .textFieldStyle(.plain)
                                .font(.system(
                                    size: TaptionTypographyMetrics.bodyFontSize,
                                    weight: .regular
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                                .padding(.horizontal, 10)
                                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                                .background(editorInterfaceSettings.palette.chromeWash(0.045))
                                .taptionSoftControlChrome(
                                    border: editorInterfaceSettings.palette.chromeOutline(0.14)
                                )
                            }

                            HStack(spacing: 12) {
                                Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarTitle))
                                    .font(.system(
                                        size: TaptionTypographyMetrics.metadataFontSize,
                                        weight: .regular
                                    ))
                                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.62))
                                    .frame(width: 50, alignment: .leading)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        speakerAvatarMainPickerButton(
                                            token: nil,
                                            speakerIndex: index
                                        )
                                        ForEach(avatarLibrarySnapshot.favoriteTokensForPicker(including: speakerImage(for: index)), id: \.self) { token in
                                            speakerAvatarMainPickerButton(
                                                token: token,
                                                speakerIndex: index
                                            )
                                        }
                                    }
                                    .padding(.vertical, 2)
                                    .padding(.horizontal, 2)
                                }
                            }

                            HStack(spacing: 8) {
                                Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarFavoritesTitle))
                                    .font(.system(
                                        size: TaptionTypographyMetrics.metadataFontSize,
                                        weight: .regular
                                    ))
                                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.62))
                                    .frame(width: 50, alignment: .leading)

                                HStack(spacing: 8) {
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
                                    .padding(.horizontal, 10)
                                    .background(editorInterfaceSettings.palette.chromeWash(0.045))
                                    .taptionSoftControlChrome(
                                        border: editorInterfaceSettings.palette.chromeOutline(0.14)
                                    )

                                    Button(uiText(AppUIStrings.subtitleStyleSpeakerAvatarImportTitle)) {
                                        pendingAvatarImportSpeakerIndex = index
                                        isAvatarImporterPresented = true
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(
                                        size: TaptionTypographyMetrics.buttonFontSize,
                                        weight: .semibold
                                    ))
                                    .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                                    .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                                    .padding(.horizontal, 10)
                                    .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                                    .taptionSoftControlChrome(
                                        border: editorInterfaceSettings.palette.accentPrimary.opacity(0.32)
                                    )
                                }
                            }

                            HStack(spacing: 12) {
                                Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarCropTitle))
                                    .font(.system(
                                        size: TaptionTypographyMetrics.metadataFontSize,
                                        weight: .regular
                                    ))
                                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.62))
                                    .frame(width: 50, alignment: .leading)

                                HStack(spacing: 6) {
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

                            HStack(spacing: 12) {
                                Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarBorderTitle))
                                    .font(.system(
                                        size: TaptionTypographyMetrics.metadataFontSize,
                                        weight: .regular
                                    ))
                                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.62))
                                    .frame(width: 50, alignment: .leading)

                                HStack(spacing: 6) {
                                    speakerAvatarBorderButton(
                                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarBorderOnTitle),
                                        showsBorder: true,
                                        speakerIndex: index
                                    )
                                    speakerAvatarBorderButton(
                                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarBorderOffTitle),
                                        showsBorder: false,
                                        speakerIndex: index
                                    )
                                }
                            }

                            if let avatarImportMessage, !avatarImportMessage.isEmpty {
                                Text(avatarImportMessage)
                                    .font(.system(
                                        size: TaptionTypographyMetrics.metadataFontSize,
                                        weight: .regular
                                    ))
                                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.66))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.top, 2)
                            }
                        }
                        .padding(10)
                        .background(editorInterfaceSettings.palette.chromeWash(0.015))
                        .taptionSoftCardChrome(
                            border: editorInterfaceSettings.palette.chromeOutline(0.06)
                        )
                        .accessibilityIdentifier("card.subtitle_style.speaker.\(slot.id)")
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text(uiText(AppUIStrings.subtitleStyleSpeakerColorMappingTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.panelTitleFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))

                        Text(uiText(AppUIStrings.subtitleStyleSpeakerColorMappingDetail))
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .regular
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.62))
                            .fixedSize(horizontal: false, vertical: true)

                        // Opening S4 for customization made a color clash easy to
                        // reach (S1 set to S4's default violet, say). The map stays
                        // deterministic, but a plain SRT still cannot carry both, so
                        // say so instead of losing a speaker quietly on reopen.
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

                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(SpeakerPresentation.directAssignmentSlots.enumerated()), id: \.offset) { offset, slot in
                                colorSelector(
                                    title: "S\(offset + 1)",
                                    selection: speakerColorBinding(for: offset),
                                    recommendations: Self.srtColorRecommendations
                                )
                                .accessibilityIdentifier("row.subtitle_style.speaker_color.\(slot.id)")
                            }
                        }
                        .padding(10)
                        .background(editorInterfaceSettings.palette.chromeWash(0.02))
                        .taptionSoftCardChrome(
                            border: editorInterfaceSettings.palette.chromeOutline(0.08)
                        )
                    }

                    speakerVoiceLearningSection
                }
            }
        }
    }

    /// 화자 목소리 학습, mirrored into 자막 > 화자 on owner request (2026-07-29).
    ///
    /// This is the existing on-device remembered-voice feature
    /// (`SpeakerVoiceProfileLibrary` written by a `영상 분석` speaker pass and
    /// stored in the project bundle), not a new model and not voice cloning. The
    /// section only reads and writes the gate that already governs it, so turning
    /// it off here is the same off as in 설정 > 음성. Forget stays next to the
    /// switch because a feature that stores voice data needs a visible delete.
    var speakerVoiceLearningSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(uiText(AppUIStrings.subtitleStyleSpeakerLearningTitle))
                .font(.system(
                    size: TaptionTypographyMetrics.panelTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))

            Text(uiText(AppUIStrings.subtitleStyleSpeakerLearningDetail))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.62))
                .fixedSize(horizontal: false, vertical: true)

            if !isSpeakerRecognitionEnabled {
                Text(uiText(AppUIStrings.subtitleStyleSpeakerLearningRequiresRecognitionDetail))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentWarning)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("text.subtitle_style.speaker_learning.requires_recognition")
            }

            HStack(spacing: 6) {
                speakerLearningModeButton(
                    title: uiText(AppUIStrings.subtitleStyleSpeakerLearningOnTitle),
                    enabled: true
                )
                speakerLearningModeButton(
                    title: uiText(AppUIStrings.subtitleStyleSpeakerLearningOffTitle),
                    enabled: false
                )

                Spacer(minLength: 8)

                Button(uiText(AppUIStrings.subtitleStyleSpeakerLearningForgetTitle)) {
                    onForgetLearnedSpeakerVoices()
                }
                .buttonStyle(.plain)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .padding(.horizontal, 10)
                .background(editorInterfaceSettings.palette.chromeWash(0.045))
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.14)
                )
                .accessibilityIdentifier("button.subtitle_style.speaker_learning.forget")
            }
        }
        .padding(10)
        .background(editorInterfaceSettings.palette.chromeWash(0.02))
        .taptionSoftCardChrome(
            border: editorInterfaceSettings.palette.chromeOutline(0.08)
        )
        .accessibilityIdentifier("section.subtitle_style.speaker_learning")
    }

    func speakerLearningModeButton(title: String, enabled: Bool) -> some View {
        let isSelected = isSpeakerLearningEnabled == enabled
        return Button(title) {
            onSetSpeakerLearningEnabled(enabled)
        }
        .buttonStyle(.plain)
        .font(.system(
            size: TaptionTypographyMetrics.buttonFontSize,
            weight: .semibold
        ))
        .foregroundStyle(isSelected ? editorInterfaceSettings.palette.accentOnPrimary : editorInterfaceSettings.palette.chromeInk(0.78))
        .frame(
            width: 72,
            height: TaptionControlMetrics.minimumTouchTargetHeight
        )
        .background(isSelected ? editorInterfaceSettings.palette.accentPrimaryStrongFill : editorInterfaceSettings.palette.chromeWash(0.045))
        .taptionSoftControlChrome(
            border: editorInterfaceSettings.palette.chromeOutline(0.14)
        )
        .disabled(!isSpeakerRecognitionEnabled)
        .opacity(isSpeakerRecognitionEnabled ? 1 : 0.4)
        .accessibilityIdentifier("button.subtitle_style.speaker_learning.\(enabled ? "on" : "off")")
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

    func speakerAvatarShowsBorder(for index: Int) -> Bool {
        draft.speakerAvatarShowsBorder(for: index)
    }

    func setSpeakerAvatarShowsBorder(_ showsBorder: Bool, for index: Int) {
        draft.setSpeakerAvatarShowsBorder(showsBorder, for: index)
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
                        showsBorder: speakerAvatarShowsBorder(for: speakerIndex)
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
            .padding(2)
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
            width: 92,
            height: TaptionControlMetrics.minimumTouchTargetHeight
        )
        .background(isSelected ? editorInterfaceSettings.palette.accentPrimaryStrongFill : editorInterfaceSettings.palette.chromeWash(0.045))
        .taptionSoftControlChrome(
            border: editorInterfaceSettings.palette.chromeOutline(0.14)
        )
    }

    func speakerAvatarBorderButton(
        title: String,
        showsBorder: Bool,
        speakerIndex: Int
    ) -> some View {
        let isSelected = speakerAvatarShowsBorder(for: speakerIndex) == showsBorder
        return Button(title) {
            setSpeakerAvatarShowsBorder(showsBorder, for: speakerIndex)
        }
        .buttonStyle(.plain)
        .font(.system(
            size: TaptionTypographyMetrics.buttonFontSize,
            weight: .semibold
        ))
        .foregroundStyle(isSelected ? editorInterfaceSettings.palette.accentOnPrimary : editorInterfaceSettings.palette.chromeInk(0.78))
        .frame(
            width: 92,
            height: TaptionControlMetrics.minimumTouchTargetHeight
        )
        .background(isSelected ? editorInterfaceSettings.palette.accentPrimaryStrongFill : editorInterfaceSettings.palette.chromeWash(0.045))
        .taptionSoftControlChrome(
            border: editorInterfaceSettings.palette.chromeOutline(0.14)
        )
    }

    @ViewBuilder
    func speakerAvatarLibraryOverlay(for speakerIndex: Int) -> some View {
        let slot = SpeakerPresentation.slots[speakerIndex]
        let accentColor = SpeakerPalette.color(hex: draft.speakerColorHex(for: speakerIndex))
        let selectedToken = speakerImage(for: speakerIndex)
        let importedAssets = avatarLibrarySnapshot.normalized.importedAssets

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
                .padding(.horizontal, 12)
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
                VStack(alignment: .leading, spacing: 14) {
                    avatarLibrarySection(
                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarFavoritesTitle),
                        tokens: avatarLibrarySnapshot.favoriteTokensForPicker(including: selectedToken),
                        speakerIndex: speakerIndex
                    )

                    // Owner instruction 6: emoji badges were renderable and
                    // storable all along but had no selection path. They lead the
                    // library because they need no import and no crop choice.
                    avatarLibrarySection(
                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarEmojiTitle),
                        tokens: SpeakerAvatarCatalog.emojiTokens,
                        speakerIndex: speakerIndex
                    )

                    avatarLibrarySection(
                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarMenTitle),
                        tokens: SpeakerAvatarCatalog.builtInAvatars(in: .male).map(\.token),
                        speakerIndex: speakerIndex
                    )

                    avatarLibrarySection(
                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarWomenTitle),
                        tokens: SpeakerAvatarCatalog.builtInAvatars(in: .female).map(\.token),
                        speakerIndex: speakerIndex
                    )

                    avatarLibrarySection(
                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarCharactersTitle),
                        tokens: SpeakerAvatarCatalog.builtInAvatars(in: .character).map(\.token),
                        speakerIndex: speakerIndex
                    )

                    avatarLibrarySection(
                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarAnimalsTitle),
                        tokens: SpeakerAvatarCatalog.builtInAvatars(in: .animal).map(\.token),
                        speakerIndex: speakerIndex
                    )

                    VStack(alignment: .leading, spacing: 8) {
                        Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarImportedTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.panelTitleFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))

                        if importedAssets.isEmpty {
                            Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarImportedEmptyDetail))
                                .font(.system(
                                    size: TaptionTypographyMetrics.metadataFontSize,
                                    weight: .regular
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.52))
                        } else {
                            LazyVGrid(columns: avatarLibraryColumns, alignment: .leading, spacing: 10) {
                                ForEach(importedAssets) { asset in
                                    avatarLibraryTile(
                                        token: asset.token,
                                        label: asset.displayName,
                                        speakerIndex: speakerIndex
                                    )
                                }
                            }
                        }
                    }
                }
            }
            .background(editorInterfaceSettings.palette.scrollSurface(replacingDark: Color.clear))

            HStack(spacing: 10) {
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
                .padding(.horizontal, 12)
                .background(editorInterfaceSettings.palette.chromeWash(0.045))
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.14)
                )

                Button(uiText(AppUIStrings.subtitleStyleSpeakerAvatarImportTitle)) {
                    pendingAvatarImportSpeakerIndex = speakerIndex
                    isAvatarImporterPresented = true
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
            }
        }
        .padding(16)
        .frame(width: horizontalSizeClass == .compact ? 360 : 520, height: horizontalSizeClass == .compact ? 430 : 470, alignment: .topLeading)
        // The scroll body inside now carries the light owner-667 surface, so
        // this card can no longer stay a near-black literal in white mode.
        .background(
            editorInterfaceSettings.palette.floatingPopupSurface(
                replacingDark: Color(red: 0.05, green: 0.053, blue: 0.058)
            )
        )
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                style: .continuous
            )
            .stroke(
                editorInterfaceSettings.palette.accentPrimary.opacity(0.6),
                lineWidth: 1
            )
        )
        .shadow(
            color: editorInterfaceSettings.palette.badgeShadow,
            radius: TaptionDesignMetrics.popupShadowRadius,
            x: 0,
            y: TaptionDesignMetrics.popupShadowOffsetY
        )
        .padding(.horizontal, 18)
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

            LazyVGrid(columns: avatarLibraryColumns, alignment: .leading, spacing: 10) {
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
        let isFavorite = avatarLibrarySnapshot.normalized.favoriteTokens.contains(token)
        return ZStack(alignment: .topLeading) {
            Button {
                setSpeakerImage(for: speakerIndex, to: token)
                activeAvatarLibrarySpeakerIndex = nil
            } label: {
                VStack(spacing: 6) {
                    SpeakerAvatarBadgeView(
                        token: token,
                        accentColor: isSelected ? editorInterfaceSettings.palette.accentOnPrimary : accentColor,
                        size: 34,
                        cropMode: speakerAvatarCropMode(for: speakerIndex),
                        showsBorder: speakerAvatarShowsBorder(for: speakerIndex)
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
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 86)
                .background(isSelected ? editorInterfaceSettings.palette.accentPrimaryStrongFill : editorInterfaceSettings.palette.chromeWash(0.04))
                .taptionSoftCardChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(
                        isSelected ? 0.88 : 0.14
                    )
                )
            }
            .buttonStyle(.plain)

            Button {
                avatarLibrarySnapshot.toggleFavorite(token: token)
                persistAvatarLibrarySnapshot()
            } label: {
                Image(systemName: isFavorite ? "checkmark.square.fill" : "square")
                    .font(.system(
                        size: TaptionTypographyMetrics.standardIconSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(
                        isFavorite
                            ? editorInterfaceSettings.palette.accentWarning.opacity(0.96)
                            : editorInterfaceSettings.palette.chromeInk(0.72)
                    )
                    .frame(width: 22, height: 22)
                    .background(editorInterfaceSettings.palette.chromeChipSurface(darkBlackWash: 0.58))
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.microCornerRadius,
                            style: .continuous
                        )
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                isFavorite
                    ? uiText(AppUIStrings.subtitleStyleSpeakerAvatarUnfavoriteTitle)
                    : uiText(AppUIStrings.subtitleStyleSpeakerAvatarFavoriteTitle)
            )
            .padding(5)
        }
    }

    var avatarLibraryColumns: [GridItem] {
        let count = horizontalSizeClass == .compact ? 4 : 5
        return Array(repeating: GridItem(.flexible(minimum: 0, maximum: .infinity), spacing: 10), count: count)
    }

    func avatarLabel(for token: String) -> String {
        if let assetID = SpeakerAvatarCatalog.assetID(for: token),
           let asset = avatarLibrarySnapshot.importedAssets.first(where: { $0.id == assetID }) {
            return asset.displayName
        }
        return SpeakerAvatarCatalog.displayName(for: token)
            .map(uiText)
            ?? token
    }

    func reloadAvatarLibrarySnapshot() {
        do {
            avatarLibrarySnapshot = try SpeakerAvatarCatalog.sharedStore.loadSnapshot()
            avatarImportMessage = nil
        } catch {
            avatarLibrarySnapshot = SpeakerAvatarLibrarySnapshot()
            avatarImportMessage = localizedAvatarSaveFailedMessage(error.localizedDescription)
        }
    }

    func persistAvatarLibrarySnapshot() {
        do {
            try SpeakerAvatarCatalog.sharedStore.saveSnapshot(avatarLibrarySnapshot)
        } catch {
            avatarImportMessage = localizedAvatarSaveFailedMessage(error.localizedDescription)
        }
    }

    func handleAvatarImportResult(_ result: Result<[URL], Error>) {
        guard let speakerIndex = pendingAvatarImportSpeakerIndex else { return }
        defer { pendingAvatarImportSpeakerIndex = nil }

        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                let asset = try SpeakerAvatarCatalog.sharedStore.importImage(from: url)
                avatarLibrarySnapshot.upsertImportedAsset(asset)
                avatarLibrarySnapshot.toggleFavorite(token: asset.token)
                try SpeakerAvatarCatalog.sharedStore.saveSnapshot(avatarLibrarySnapshot)
                setSpeakerImage(for: speakerIndex, to: asset.token)
                avatarImportMessage = nil
            } catch {
                avatarImportMessage = localizedAvatarImportFailedMessage(error.localizedDescription)
            }
        case .failure(let error):
            avatarImportMessage = localizedAvatarImportFailedMessage(error.localizedDescription)
        }
    }

    func localizedAvatarImportFailedMessage(_ reason: String) -> String {
        appUILocalization.text(
            AppUIStrings.subtitleStyleSpeakerAvatarImportFailedTemplate,
            replacements: ["{reason}": appUILocalization.text(reason)]
        )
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
        case .text, .effect, .background, .export:
            return nil
        case .speaker:
            return .speakerSettings
        }
    }
}
