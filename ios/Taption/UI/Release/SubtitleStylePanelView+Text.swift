import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Text Tab Controls
extension SubtitleStylePopupView {
    var textControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            fontRow
            sliderRow(uiText(AppUIStrings.subtitleStyleFontSizeTitle), value: $draft.fontSize, range: 10...100, step: 1)
            alignmentRow
            stepperRow(uiText(AppUIStrings.subtitleStyleLineSpacingTitle), value: $draft.lineSpacing, range: 0...50, step: 1)
            stepperRow(
                uiText(AppUIStrings.subtitleStyleVerticalPositionTitle),
                value: verticalPositionControlBinding,
                range: SubtitleStyleVerticalPositionControlPolicy.displayedRange,
                step: 5
            )
            Toggle(uiText(AppUIStrings.subtitleStyleBoldTitle), isOn: $draft.isBold)
                .toggleStyle(.taptionStandard)
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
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
                    Menu {
                        ForEach(SubtitleStyleFontCatalog.families(in: customFontLibrarySnapshot), id: \.self) { family in
                            Button(fontDisplayTitle(for: family)) {
                                draft.fontFamily = family
                            }
                            .accessibilityIdentifier("button.subtitle_style.font.\(fontIdentifier(for: family))")
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(fontDisplayTitle(for: draft.fontFamily))
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                            Image(systemName: "chevron.down")
                                .font(.system(
                                    size: TaptionTypographyMetrics.metadataFontSize,
                                    weight: .semibold
                                ))
                        }
                        .font(.system(
                            size: TaptionTypographyMetrics.bodyFontSize,
                            weight: .medium
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
                        .frame(
                            width: horizontalSizeClass == .compact ? 112 : 168,
                            height: TaptionControlMetrics.minimumTouchTargetHeight
                        )
                        .background(editorInterfaceSettings.palette.chromeWash(0.045))
                        .taptionSoftControlChrome(
                            border: editorInterfaceSettings.palette.chromeOutline(0.14)
                        )
                    }
                    .accessibilityIdentifier("button.subtitle_style.font_menu")

                    if showsCustomFontImport {
                        Button {
                            guard isPremiumActive else {
                                onRequestPremiumFeature(.customFontImport)
                                return
                            }
                            customFontImportMessage = nil
                            isCustomFontImporterPresented = true
                        } label: {
                            Text(uiText(AppUIStrings.subtitleStyleFontAddTitle))
                                .font(.system(
                                    size: TaptionTypographyMetrics.buttonFontSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(isPremiumActive ? editorInterfaceSettings.palette.accentOnPrimary : editorInterfaceSettings.palette.chromeInk(0.86))
                                .frame(
                                    width: 64,
                                    height: TaptionControlMetrics.minimumTouchTargetHeight
                                )
                                .background(isPremiumActive ? editorInterfaceSettings.palette.accentPrimaryStrongFill : editorInterfaceSettings.palette.chromeWash(0.045))
                                .taptionSoftControlChrome(
                                    border: editorInterfaceSettings.palette.chromeOutline(0.14)
                                )
                                .overlay(alignment: .topTrailing) {
                                    if !isPremiumActive {
                                        PremiumCrownBadgeView(compact: true)
                                            .offset(x: 4, y: -6)
                                    }
                                }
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
                    .foregroundStyle(draft.alignment == alignment ? editorInterfaceSettings.palette.accentOnPrimary : editorInterfaceSettings.palette.chromeInk(0.78))
                    .frame(
                        width: 76,
                        height: TaptionControlMetrics.minimumTouchTargetHeight
                    )
                    .background(draft.alignment == alignment ? editorInterfaceSettings.palette.accentPrimaryStrongFill : editorInterfaceSettings.palette.chromeWash(0.045))
                    .taptionSoftControlChrome(
                        border: editorInterfaceSettings.palette.chromeOutline(0.14)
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

    func fontDisplayTitle(for family: String) -> String {
        if let asset = customFontLibrarySnapshot.normalized.importedFonts.first(where: { font in
            font.postScriptName == family || font.familyName == family
        }) {
            return asset.displayName
        }
        return family
    }

    func handleCustomFontImportResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                var snapshot = CustomFontLibraryCatalog.registeredSnapshot()
                let font = try CustomFontLibraryCatalog.sharedStore.importFont(from: url)
                snapshot.upsertImportedFont(font)
                try CustomFontLibraryCatalog.sharedStore.saveSnapshot(snapshot)
                customFontLibrarySnapshot = snapshot.normalized
                CustomFontLibraryCatalog.updateCachedSnapshot(customFontLibrarySnapshot)
                draft.fontFamily = font.fontName
                customFontImportMessage = localizedFontImportSuccessMessage(font.displayName)
            } catch {
                customFontImportMessage = localizedFontImportFailedMessage(error.localizedDescription)
            }
        case .failure(let error):
            customFontImportMessage = localizedFontImportFailedMessage(error.localizedDescription)
        }
    }
    func reloadCustomFontLibrarySnapshot() {
        customFontLibrarySnapshot = CustomFontLibraryCatalog.registeredSnapshot(forceReload: true)
        if !customFontLibrarySnapshot.containsFontName(draft.fontFamily),
           !SubtitleStyleFontCatalog.families.contains(draft.fontFamily) {
            draft.fontFamily = SubtitleStyleFontCatalog.defaultFontFamily
        }
    }
}
