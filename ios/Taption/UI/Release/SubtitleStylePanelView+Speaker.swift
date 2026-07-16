import SwiftUI

// MARK: - Speaker Tab & Avatar Library Controls
extension SubtitleStylePopupView {
    var speakerControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !isPremiumActive {
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                        Text(uiText(AppUIStrings.subtitleStyleSpeakerCustomizationTitle))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Color.white)
                    }

                    Text(uiText(AppUIStrings.subtitleStyleSpeakerCustomizationDetail))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 10)
                        .fixedSize(horizontal: false, vertical: true)

                    Button(action: {
                        onRequestPremiumFeature(.speakerSettings)
                    }) {
                        Text(uiText(AppUIStrings.premiumFeatureUnlockTitle))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                            .accessibilityIdentifier("button.speaker_custom.purchase")
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                }
                .padding(14)
                .background(Color.white.opacity(0.03))
                .overlay(RoundedRectangle(cornerRadius: 0).stroke(Color.white.opacity(0.12), lineWidth: 1))
                .padding(.top, 4)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    speakerDistinctionStyleSection

                    ForEach(0..<3, id: \.self) { index in
                        let slot = SpeakerPresentation.slots[index]
                        let slotName = "S\(index + 1) (\(slot.name))"

                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(SpeakerPalette.color(hex: draft.speakerColorHex(for: index)))
                                    .frame(width: 8, height: 8)
                                Text(slotName)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(SpeakerPalette.color(hex: draft.speakerColorHex(for: index)))
                            }

                            HStack(spacing: 12) {
                                Text(uiText(AppUIStrings.subtitleStyleSpeakerPrefixTitle))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.62))
                                    .frame(width: 50, alignment: .leading)

                                TextField(uiText(AppUIStrings.subtitleStyleSpeakerPrefixPlaceholder(index + 1)), text: Binding(
                                    get: { draft.speakerPrefix(for: index) },
                                    set: { draft.setSpeakerPrefix($0, for: index) }
                                ))
                                .textFieldStyle(.plain)
                                .font(.system(size: 12))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 10)
                                .frame(height: 30)
                                .background(Color.white.opacity(0.045))
                                .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
                            }

                            HStack(spacing: 12) {
                                Text(uiText(AppUIStrings.subtitleStyleSpeakerEmojiTitle))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.62))
                                    .frame(width: 50, alignment: .leading)

                                speakerEmojiQuickPickRow(for: index)
                            }

                            HStack(spacing: 12) {
                                Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarTitle))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.62))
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
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.62))
                                    .frame(width: 50, alignment: .leading)

                                HStack(spacing: 8) {
                                    Button(uiText(AppUIStrings.subtitleStyleSpeakerAvatarMoreTitle)) {
                                        activeAvatarLibrarySpeakerIndex = index
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Color.white)
                                    .frame(height: 28)
                                    .padding(.horizontal, 10)
                                    .background(Color.white.opacity(0.045))
                                    .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))

                                    Button(uiText(AppUIStrings.subtitleStyleSpeakerAvatarImportTitle)) {
                                        pendingAvatarImportSpeakerIndex = index
                                        isAvatarImporterPresented = true
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Color.black)
                                    .frame(height: 28)
                                    .padding(.horizontal, 10)
                                    .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                                }
                            }

                            HStack(spacing: 12) {
                                Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarCropTitle))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.62))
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
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.62))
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
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.66))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.top, 2)
                            }
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.015))
                        .overlay(Rectangle().stroke(Color.white.opacity(0.06), lineWidth: 1))
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text(uiText(AppUIStrings.subtitleStyleSpeakerColorMappingTitle))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color.white)

                        Text(uiText(AppUIStrings.subtitleStyleSpeakerColorMappingDetail))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.62))
                            .fixedSize(horizontal: false, vertical: true)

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
                        .background(Color.white.opacity(0.02))
                        .overlay(Rectangle().stroke(Color.white.opacity(0.08), lineWidth: 1))
                    }
                }
            }
        }
    }

    func speakerImage(for index: Int) -> String {
        draft.speakerImage(for: index)
    }

    func setSpeakerImage(for index: Int, to preset: String) {
        draft.setSpeakerImage(preset, for: index)
    }

    // MARK: - Speaker Distinction Style (J4) + Emoji Quick-Pick (J5)

    @ViewBuilder
    var speakerDistinctionStyleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(uiText(AppUIStrings.subtitleStyleSpeakerDistinctionTitle))
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color.white)

            HStack(spacing: 6) {
                ForEach(SubtitleSpeakerDistinctionStyle.allCases, id: \.self) { style in
                    speakerDistinctionStyleButton(style)
                }
            }
        }
        .padding(10)
        .background(Color.white.opacity(0.02))
        .overlay(Rectangle().stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    func speakerDistinctionStyleButton(_ style: SubtitleSpeakerDistinctionStyle) -> some View {
        let isSelected = draft.speakerDistinctionStyle == style
        return Button(style.displayName) {
            draft.speakerDistinctionStyle = style
        }
        .buttonStyle(.plain)
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(isSelected ? Color.black : Color.white.opacity(0.78))
        .frame(maxWidth: .infinity)
        .frame(height: 28)
        .background(isSelected ? editorInterfaceSettings.palette.accentPrimaryStrongFill : Color.white.opacity(0.045))
        .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
    }

    func speakerEmojiQuickPickRow(for index: Int) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(SpeakerEmojiCatalog.premadeSet) { option in
                    let isSelected = draft.speakerPrefix(for: index) == option.value
                    Button(option.value) {
                        draft.setSpeakerPrefix(option.value, for: index)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 16))
                    .frame(width: 30, height: 30)
                    .background(isSelected ? editorInterfaceSettings.palette.accentPrimaryStrongFill : Color.white.opacity(0.045))
                    .overlay(Rectangle().stroke(Color.white.opacity(isSelected ? 0.9 : 0.14), lineWidth: 1))
                    .accessibilityLabel(option.label)
                }
            }
            .padding(.vertical, 2)
        }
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
                        accentColor: isSelected ? Color.black : accentColor,
                        size: 26,
                        cropMode: speakerAvatarCropMode(for: speakerIndex),
                        showsBorder: speakerAvatarShowsBorder(for: speakerIndex)
                    )
                } else {
                    Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarNoneTitle))
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(isSelected ? Color.black : Color.white.opacity(0.74))
                        .frame(width: 26, height: 26)
                        .background(isSelected ? editorInterfaceSettings.palette.accentPrimaryStrongFill : Color.white.opacity(0.045))
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(isSelected ? 0.92 : 0.2), lineWidth: 1)
                        )
                }
            }
            .padding(2)
            .frame(minWidth: 30, minHeight: 30)
            .background(isSelected && token != nil ? editorInterfaceSettings.palette.accentPrimaryStrongFill : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(Color.white.opacity(isSelected && token != nil ? 0.92 : 0.14), lineWidth: token == nil ? 0 : 1)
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
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(isSelected ? Color.black : Color.white.opacity(0.78))
        .frame(width: 86, height: 28)
        .background(isSelected ? editorInterfaceSettings.palette.accentPrimaryStrongFill : Color.white.opacity(0.045))
        .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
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
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(isSelected ? Color.black : Color.white.opacity(0.78))
        .frame(width: 86, height: 28)
        .background(isSelected ? editorInterfaceSettings.palette.accentPrimaryStrongFill : Color.white.opacity(0.045))
        .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
    }

    @ViewBuilder
    func speakerAvatarLibraryOverlay(for speakerIndex: Int) -> some View {
        let slot = SpeakerPresentation.slots[speakerIndex]
        let accentColor = SpeakerPalette.color(hex: draft.speakerColorHex(for: speakerIndex))
        let selectedToken = speakerImage(for: speakerIndex)
        let importedAssets = avatarLibrarySnapshot.normalized.importedAssets

        Color.black.opacity(0.52)
            .ignoresSafeArea()
            .onTapGesture {
                activeAvatarLibrarySpeakerIndex = nil
            }

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarLibraryTitle))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color.white)
                    Text(slot.name)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(accentColor)
                }
                Spacer()
                Button(uiText(AppUIStrings.subtitleStyleSpeakerAvatarDoneTitle)) {
                    activeAvatarLibrarySpeakerIndex = nil
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.black)
                .frame(height: 30)
                .padding(.horizontal, 12)
                .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
            }

            Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarLibraryDetail))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.64))

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    avatarLibrarySection(
                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarFavoritesTitle),
                        tokens: avatarLibrarySnapshot.favoriteTokensForPicker(including: selectedToken),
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
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.white.opacity(0.86))

                        if importedAssets.isEmpty {
                            Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarImportedEmptyDetail))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.52))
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

            HStack(spacing: 10) {
                Button(uiText(AppUIStrings.subtitleStyleSpeakerAvatarNoneTitle)) {
                    setSpeakerImage(for: speakerIndex, to: "")
                    activeAvatarLibrarySpeakerIndex = nil
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.82))
                .frame(height: 30)
                .padding(.horizontal, 12)
                .background(Color.white.opacity(0.045))
                .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))

                Button(uiText(AppUIStrings.subtitleStyleSpeakerAvatarImportTitle)) {
                    pendingAvatarImportSpeakerIndex = speakerIndex
                    isAvatarImporterPresented = true
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.black)
                .frame(height: 30)
                .padding(.horizontal, 12)
                .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
            }
        }
        .padding(16)
        .frame(width: horizontalSizeClass == .compact ? 360 : 520, height: horizontalSizeClass == .compact ? 430 : 470, alignment: .topLeading)
        .background(Color(red: 0.05, green: 0.053, blue: 0.058))
        .overlay(Rectangle().stroke(editorInterfaceSettings.palette.accentPrimary.opacity(0.6), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.48), radius: 24, x: 0, y: 16)
        .padding(.horizontal, 18)
    }

    func avatarLibrarySection(
        title: String,
        tokens: [String],
        speakerIndex: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.86))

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
                        accentColor: isSelected ? Color.black : accentColor,
                        size: 34,
                        cropMode: speakerAvatarCropMode(for: speakerIndex),
                        showsBorder: speakerAvatarShowsBorder(for: speakerIndex)
                    )
                    Text(label)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(isSelected ? Color.black : Color.white.opacity(0.78))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 86)
                .background(isSelected ? editorInterfaceSettings.palette.accentPrimaryStrongFill : Color.white.opacity(0.04))
                .overlay(Rectangle().stroke(Color.white.opacity(isSelected ? 0.88 : 0.14), lineWidth: 1))
            }
            .buttonStyle(.plain)

            Button {
                avatarLibrarySnapshot.toggleFavorite(token: token)
                persistAvatarLibrarySnapshot()
            } label: {
                Image(systemName: isFavorite ? "checkmark.square.fill" : "square")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(isFavorite ? Color.yellow.opacity(0.96) : Color.white.opacity(0.72))
                    .frame(width: 22, height: 22)
                    .background(Color.black.opacity(0.58))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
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
        return SpeakerAvatarCatalog.displayName(for: token) ?? token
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
            replacements: ["{reason}": reason]
        )
    }

    func localizedAvatarSaveFailedMessage(_ reason: String) -> String {
        appUILocalization.text(
            AppUIStrings.subtitleStyleSpeakerAvatarSaveFailedTemplate,
            replacements: ["{reason}": reason]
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
            replacements: ["{reason}": reason]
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
