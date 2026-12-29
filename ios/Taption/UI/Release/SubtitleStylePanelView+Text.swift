import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Text Tab Controls
extension SubtitleStylePopupView {
    var textControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            fontRow
            alignmentRow
            sliderRow(
                uiText(AppUIStrings.subtitleStyleFontSizeTitle),
                value: $draft.fontSize,
                range: SubtitleStyleSettings.fontSizeControl.range,
                step: SubtitleStyleSettings.fontSizeControl.step
            )
            sliderRow(
                uiText(AppUIStrings.subtitleStyleLineSpacingTitle),
                value: $draft.lineSpacing,
                range: SubtitleStyleSettings.lineSpacingControl.range,
                step: SubtitleStyleSettings.lineSpacingControl.step
            )
            sliderRow(
                uiText(AppUIStrings.subtitleStyleVerticalPositionTitle),
                value: verticalPositionControlBinding,
                range: SubtitleStyleSettings.verticalOffsetControl.range,
                step: SubtitleStyleSettings.verticalOffsetControl.step
            )
            Toggle(uiText(AppUIStrings.subtitleStyleBoldTitle), isOn: $draft.isBold)
                .toggleStyle(.taptionStandard)
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
                // The iPhone panel has only a hairline inset at its edge.
                .padding(.trailing, horizontalSizeClass == .compact ? 8 : 0)
            colorSelector(
                title: uiText(AppUIStrings.subtitleStyleTextColorTitle),
                selection: $draft.textColorHex,
                recommendations: Self.textColorRecommendations
            )
        }
    }

    private var verticalPositionControlBinding: Binding<Int> {
        Binding(
            get: {
                SubtitleStyleVerticalPositionControlPolicy.displayedValue(
                    storedOffset: draft.verticalOffset
                )
            },
            set: { displayedValue in
                draft.verticalOffset = SubtitleStyleVerticalPositionControlPolicy.storedOffset(
                    displayedValue: displayedValue
                )
            }
        )
    }

    var fontRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            controlRow(title: uiText(AppUIStrings.subtitleStyleFontTitle)) {
                HStack(spacing: 8) {
                    fontSelectorButton(
                        target: .main,
                        selectedFamily: draft.fontFamily,
                        accessibilityID: "button.subtitle_style.font_menu",
                        width: horizontalSizeClass == .compact ? 112 : 168
                    )

                    if showsCustomFontImport {
                        Button {
                            customFontImportMessage = nil
                            presentFileImporter(.customFont)
                        } label: {
                            Text(uiText(AppUIStrings.subtitleStyleFontAddTitle))
                                .font(.system(
                                    size: TaptionTypographyMetrics.buttonFontSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                                .frame(
                                    width: 64,
                                    height: TaptionControlMetrics.minimumTouchTargetHeight
                                )
                                .background(editorInterfaceSettings.palette.subtleControlFill)
                                .taptionSoftControlChrome(
                                    border: editorInterfaceSettings.palette.chromeOutline(0.14)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("button.subtitle_style.font_add")
                    }
                }
            }

            if showsCustomFontImport,
               let customFontImportMessage,
               !customFontImportMessage.isEmpty {
                Text(customFontImportMessage)
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.66))
                    .padding(.leading, horizontalSizeClass == .compact ? 124 : 182)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    var alignmentRow: some View {
        controlRow(title: uiText(AppUIStrings.subtitleStyleAlignmentTitle)) {
            HStack(spacing: 6) {
                ForEach(SubtitleStyleAlignment.allCases, id: \.self) { alignment in
                    Button(uiText(alignment.displayName)) {
                        draft.alignment = alignment
                    }
                    .buttonStyle(.plain)
                    .font(.system(
                        size: TaptionTypographyMetrics.buttonFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(draft.alignment == alignment
                        ? editorInterfaceSettings.palette.primaryText
                        : editorInterfaceSettings.palette.secondaryText)
                    // 112 label + three buttons must fit a 375 pt iPhone panel.
                    .frame(
                        width: horizontalSizeClass == .compact ? 64 : 76,
                        height: TaptionControlMetrics.minimumTouchTargetHeight
                    )
                    .background(draft.alignment == alignment
                        ? editorInterfaceSettings.palette.accentPrimarySoftFill
                        : editorInterfaceSettings.palette.chromeWash(0.045))
                    .taptionSoftControlChrome(
                        border: draft.alignment == alignment
                            ? editorInterfaceSettings.palette.accentPrimary
                            : editorInterfaceSettings.palette.chromeOutline(0.14)
                    )
                    .accessibilityIdentifier("button.subtitle_style.align.\(alignment.rawValue)")
                }
            }
        }
    }

    func fontIdentifier(for family: String) -> String {
        family
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "-", with: "_")
    }

    var customFontImportContentTypes: [UTType] {
        let fontTypes = [
            UTType(filenameExtension: "ttf"),
            UTType(filenameExtension: "otf")
        ].compactMap { $0 }
        return fontTypes.isEmpty ? [.data] : fontTypes
    }

    func fileImportContentTypes(for route: SubtitleStyleFileImportRoute) -> [UTType] {
        switch route {
        case .avatar:
            return [.png]
        case .customFont:
            return customFontImportContentTypes
        case .brandKit:
            return [.json]
        }
    }

    func presentFileImporter(_ route: SubtitleStyleFileImportRoute) {
        activeFileImportRoute = route
    }

    func handleFileImportResult(
        route: SubtitleStyleFileImportRoute,
        _ result: Result<[URL], Error>
    ) {
        activeFileImportRoute = nil
        switch route {
        case .avatar:
            handleAvatarImportResult(result)
        case .customFont:
            handleCustomFontImportResult(result)
        case .brandKit:
            handleBrandKitImportResult(result)
        }
    }

    func fontDisplayTitle(for family: String) -> String {
        if let asset = customFontLibrarySnapshot.importedFont(named: family) {
            return asset.displayName
        }
        return family
    }

    func handleCustomFontImportResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                let importResult = try CustomFontLibraryCatalog.sharedStore.importAndSaveFont(
                    from: url
                )
                customFontLibrarySnapshot = CustomFontLibraryCatalog.registeredSnapshot(
                    forceReload: true
                )
                draft.fontFamily = importResult.font.fontName
                customFontImportMessage = localizedFontImportSuccessMessage(
                    importResult.font.displayName
                )
            } catch {
                customFontImportMessage = localizedFontImportFailedMessage(
                    localizedCustomFontError(error)
                )
            }
        case .failure(let error):
            let nsError = error as NSError
            guard nsError.code != NSUserCancelledError else { return }
            customFontImportMessage = localizedFontImportFailedMessage(
                uiText(AppUIStrings.subtitleStyleFontPickerFailedMessage)
            )
        }
    }

    func fontSelectorButton(
        target: SubtitleStyleFontSelectionTarget,
        selectedFamily: String,
        accessibilityID: String,
        width: CGFloat
    ) -> some View {
        Button {
            activeFontSelectionTarget = target
        } label: {
            HStack(spacing: 6) {
                fontNameText(
                    fontDisplayTitle(for: selectedFamily),
                    family: selectedFamily,
                    size: TaptionTypographyMetrics.bodyFontSize,
                    weight: .medium
                )
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                Image(systemName: "chevron.down")
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
            }
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
            .frame(width: width, height: TaptionControlMetrics.minimumTouchTargetHeight)
            .background(editorInterfaceSettings.palette.chromeWash(0.045))
            .taptionSoftControlChrome(
                border: editorInterfaceSettings.palette.chromeOutline(0.14)
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(uiText(AppUIStrings.subtitleStyleFontTitle))
        .accessibilityValue(fontDisplayTitle(for: selectedFamily))
        .accessibilityIdentifier(accessibilityID)
    }

    func fontSelectionOverlay(target: SubtitleStyleFontSelectionTarget) -> some View {
        ZStack {
            editorInterfaceSettings.palette.overlayScrim
                .ignoresSafeArea()
                .onTapGesture { activeFontSelectionTarget = nil }

            VStack(alignment: .leading, spacing: 12) {
                Text(uiText(AppUIStrings.subtitleStyleFontTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.screenTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))

                ScrollView(.vertical) {
                    LazyVStack(spacing: 6) {
                        ForEach(
                            SubtitleStyleFontCatalog.families(in: customFontLibrarySnapshot),
                            id: \.self
                        ) { family in
                            fontSelectionRow(
                                family: family,
                                importedFont: customFontLibrarySnapshot.importedFont(named: family),
                                isSelected: selectedFontFamily(for: target) == family
                            ) {
                                applyFontSelection(family, to: target)
                                activeFontSelectionTarget = nil
                            }
                        }
                    }
                    .padding(.vertical, TaptionDesignMetrics.hairlineSpacing)
                }

                if let customFontImportMessage, !customFontImportMessage.isEmpty {
                    Text(customFontImportMessage)
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.66))
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack {
                    Spacer(minLength: 0)
                    PrimaryEditorFooterActionButton(
                        title: uiText(AppUIStrings.subtitleStyleCancelTitle),
                        isProminent: false
                    ) {
                        activeFontSelectionTarget = nil
                    }
                    .accessibilityIdentifier("button.subtitle_style.font_list.cancel")
                }
            }
            .padding(16)
            .frame(
                width: horizontalSizeClass == .compact ? 320 : 380,
                height: horizontalSizeClass == .compact ? 360 : 420,
                alignment: .topLeading
            )
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .padding(.horizontal, TaptionDesignMetrics.roomySpacing)
            .contentShape(Rectangle())
            .onTapGesture {}
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.subtitle_style.font_list")
    }

    func fontSelectionRow(
        family: String,
        importedFont: CustomFontAsset?,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 6) {
            Button(action: action) {
                HStack(spacing: 10) {
                    fontNameText(
                        fontDisplayTitle(for: family),
                        family: family,
                        size: TaptionTypographyMetrics.bodyFontSize,
                        weight: .regular
                    )
                    .lineLimit(1)
                    Spacer(minLength: 8)
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(
                                size: TaptionTypographyMetrics.buttonFontSize,
                                weight: .bold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                    }
                }
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.9))
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                .background(
                    isSelected
                        ? editorInterfaceSettings.palette.selectedControlFill
                        : editorInterfaceSettings.palette.chromeWash(0.035)
                )
                .taptionSoftControlChrome(
                    border: isSelected
                        ? editorInterfaceSettings.palette.accentPrimaryBorder
                        : editorInterfaceSettings.palette.chromeOutline(0.12)
                )
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(fontDisplayTitle(for: family))
            .accessibilityValue(
                isSelected ? uiText(AppUIStrings.subtitleStyleFontSelectedAccessibilityValue) : ""
            )
            .accessibilityIdentifier("button.subtitle_style.font.\(fontIdentifier(for: family))")

            if let importedFont {
                Button {
                    deleteImportedFont(importedFont)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(
                            size: TaptionTypographyMetrics.standardIconSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
                        .frame(
                            width: TaptionControlMetrics.minimumTouchTargetHeight,
                            height: TaptionControlMetrics.minimumTouchTargetHeight
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(appUILocalization.text(
                    AppUIStrings.subtitleStyleFontDeleteAccessibilityTemplate,
                    replacements: ["{font}": importedFont.displayName]
                ))
                .accessibilityIdentifier(
                    "button.subtitle_style.font.delete.\(fontIdentifier(for: family))"
                )
            }
        }
    }

    @ViewBuilder
    func fontNameText(
        _ title: String,
        family: String,
        size: CGFloat,
        weight: Font.Weight
    ) -> some View {
        if family == "System" {
            Text(title).font(.system(size: size, weight: weight))
        } else {
            Text(title).font(.custom(
                SubtitleStyleFontCatalog.presentationFontName(
                    for: family,
                    isBold: weight == .bold || weight == .semibold
                ),
                size: size
            ))
        }
    }

    func selectedFontFamily(for target: SubtitleStyleFontSelectionTarget) -> String {
        switch target {
        case .main:
            return draft.fontFamily
        case .speakerPrefix(let index):
            return draft.speakerPrefixStyle(for: index).fontFamily
        }
    }

    func applyFontSelection(
        _ family: String,
        to target: SubtitleStyleFontSelectionTarget
    ) {
        switch target {
        case .main:
            draft.fontFamily = family
        case .speakerPrefix(let index):
            var style = draft.speakerPrefixStyle(for: index)
            style.fontFamily = family
            draft.setSpeakerPrefixStyle(style, for: index)
        }
    }

    func deleteImportedFont(_ font: CustomFontAsset) {
        do {
            _ = try CustomFontLibraryCatalog.sharedStore.deleteImportedFont(font)
            replaceDeletedFontReferences(font)
            customFontImportMessage = nil
            reloadCustomFontLibrarySnapshot()
        } catch {
            customFontImportMessage = appUILocalization.text(
                AppUIStrings.subtitleStyleFontDeleteFailedTemplate,
                replacements: [
                    "{font}": font.displayName,
                    "{reason}": localizedCustomFontError(error)
                ]
            )
        }
    }

    func replaceDeletedFontReferences(_ font: CustomFontAsset) {
        let deletedNames = Set([font.postScriptName, font.familyName, font.displayName])
        if deletedNames.contains(draft.fontFamily) {
            draft.fontFamily = SubtitleStyleFontCatalog.defaultFontFamily
        }
        for index in SpeakerPresentation.slots.indices {
            var style = draft.speakerPrefixStyle(for: index)
            guard deletedNames.contains(style.fontFamily) else { continue }
            style.fontFamily = SubtitleStyleFontCatalog.defaultFontFamily
            draft.setSpeakerPrefixStyle(style, for: index)
        }
    }

    func reloadCustomFontLibrarySnapshot() {
        customFontLibrarySnapshot = CustomFontLibraryCatalog.registeredSnapshot(forceReload: true)
        if !customFontLibrarySnapshot.containsFontName(draft.fontFamily),
           !SubtitleStyleFontCatalog.families.contains(draft.fontFamily) {
            let unavailableFont = draft.fontFamily
            draft.fontFamily = SubtitleStyleFontCatalog.defaultFontFamily
            if let registrationFailure = CustomFontLibraryCatalog.registrationFailure(
                forFontName: unavailableFont
            ) {
                customFontImportMessage = localizedFontImportFailedMessage(
                    localizedCustomFontError(registrationFailure)
                )
            } else if let libraryFailure = CustomFontLibraryCatalog.libraryFailure() {
                customFontImportMessage = localizedFontImportFailedMessage(
                    localizedCustomFontError(libraryFailure)
                )
            } else {
                customFontImportMessage = appUILocalization.text(
                    AppUIStrings.subtitleStyleFontUnavailableTemplate,
                    replacements: ["{font}": unavailableFont]
                )
            }
        } else if let libraryFailure = CustomFontLibraryCatalog.libraryFailure() {
            customFontImportMessage = localizedFontImportFailedMessage(
                localizedCustomFontError(libraryFailure)
            )
        }
    }

    func localizedCustomFontError(_ error: Error) -> String {
        guard let error = error as? CustomFontLibraryStoreError else {
            return error.localizedDescription
        }
        switch error {
        case .unsupportedFileType:
            return uiText(AppUIStrings.subtitleStyleFontUnsupportedFileMessage)
        case .sourceReadFailed:
            return uiText(AppUIStrings.subtitleStyleFontSourceReadFailedMessage)
        case .invalidFontFile:
            return uiText(AppUIStrings.subtitleStyleFontInvalidFileMessage)
        case .missingFontName:
            return uiText(AppUIStrings.subtitleStyleFontMissingNameMessage)
        case .ownedCopyFailed:
            return uiText(AppUIStrings.subtitleStyleFontCopyFailedMessage)
        case .registrationFailed(_, let domain, let code):
            guard let domain, !domain.isEmpty, let code else {
                return uiText(AppUIStrings.subtitleStyleFontRegistrationFailedMessage)
            }
            return appUILocalization.text(
                AppUIStrings.subtitleStyleFontRegistrationDiagnosticTemplate,
                replacements: [
                    "{domain}": domain,
                    "{code}": String(code)
                ]
            )
        case .libraryLoadFailed:
            return uiText(AppUIStrings.subtitleStyleFontLibraryLoadFailedMessage)
        case .librarySaveFailed:
            return uiText(AppUIStrings.subtitleStyleFontLibrarySaveFailedMessage)
        case .deletionFailed:
            return uiText(AppUIStrings.subtitleStyleFontDeleteFailedMessage)
        }
    }
}
