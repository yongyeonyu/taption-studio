import SwiftUI

struct PremiumFeaturePopupView: View {
    let feature: PremiumFeature
    let product: RemoveAdsProductPresentation
    let isPurchasing: Bool
    let isRestoring: Bool
    let onPurchase: () -> Void
    let onRestore: () -> Void
    let onDismiss: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        let chromeStyle = editorInterfaceSettings.palette

        ZStack {
            Color.black.opacity(0.58)
                .ignoresSafeArea()
                .onTapGesture {
                    guard !isBusy else { return }
                    onDismiss()
                }

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: feature.symbolName)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(chromeStyle.accentPrimaryStroke)
                        .frame(width: 28, height: 28)

                    Text(uiText(AppUIStrings.premiumFeatureBadgeTitle))
                        .font(.system(size: 13, weight: .black, design: .monospaced))
                        .foregroundStyle(chromeStyle.accentPrimaryStroke)

                    Spacer()
                }

                Text(featureTitle)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Color.white)

                Text(featureDetail)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.76))
                    .fixedSize(horizontal: false, vertical: true)

                if !product.description.isEmpty {
                    Text(product.description)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(chromeStyle.accentPrimary.opacity(0.86))
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !product.displayPrice.isEmpty {
                    Text("\(product.displayName)  \(product.displayPrice)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.86))
                }

                Text(uiText(AppUIStrings.premiumFeatureFooter))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.54))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)

                if isBusy {
                    HStack(spacing: 8) {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(chromeStyle.accentPrimaryStroke)

                        Text(
                            uiText(
                                isPurchasing
                                    ? AppUIStrings.premiumFeatureProcessingPurchaseTitle
                                    : AppUIStrings.premiumFeatureRestoringTitle
                            )
                        )
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.white.opacity(0.84))
                    }
                }

                HStack(spacing: 10) {
                    Button(uiText(AppUIStrings.premiumFeatureDismissTitle), action: onDismiss)
                        .buttonStyle(.plain)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.82))
                        .frame(height: 36)
                        .padding(.horizontal, 14)
                        .overlay(Rectangle().stroke(Color.white.opacity(0.16), lineWidth: 1))
                        .disabled(isBusy)

                    Spacer(minLength: 0)

                    Button(uiText(AppUIStrings.premiumFeatureRestoreTitle), action: onRestore)
                        .buttonStyle(.plain)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.78))
                        .frame(height: 36)
                        .padding(.horizontal, 14)
                        .overlay(Rectangle().stroke(Color.white.opacity(0.16), lineWidth: 1))
                        .disabled(isBusy)

                    Button(unlockButtonTitle, action: onPurchase)
                        .buttonStyle(.plain)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(chromeStyle.accentOnPrimary)
                        .frame(height: 38)
                        .padding(.horizontal, 18)
                        .background(chromeStyle.accentPrimaryStrongFill)
                        .disabled(isBusy)
                }
            }
            .padding(18)
            .frame(maxWidth: 420, alignment: .leading)
            .background(Color(red: 0.035, green: 0.038, blue: 0.042))
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(chromeStyle.popupBorder, lineWidth: 1))
            .shadow(color: Color.black.opacity(0.55), radius: 28, x: 0, y: 18)
            .padding(.horizontal, 18)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(feature.accessibilityIdentifier)
    }

    private var featureTitle: String {
        switch feature {
        case .speakerSettings:
            return uiText(AppUIStrings.premiumFeatureSpeakerTitle)
        case .speechRecognition:
            return uiText(AppUIStrings.premiumFeatureSpeechTitle)
        case .subtitleVideoExport:
            return uiText(AppUIStrings.premiumFeatureSubtitleVideoExportTitle)
        case .videoWithSubtitlesExport:
            return uiText(AppUIStrings.premiumFeatureVideoWithSubtitlesExportTitle)
        case .finalCutProjectExport:
            return uiText(AppUIStrings.premiumFeatureFCPXMLExportTitle)
        case .lumaTools:
            return uiText(AppUIStrings.premiumFeatureLumaToolsTitle)
        case .customFontImport:
            return uiText(AppUIStrings.premiumFeatureCustomFontImportTitle)
        default:
            return ""
        }
    }

    private var featureDetail: String {
        switch feature {
        case .speakerSettings:
            return uiText(AppUIStrings.premiumFeatureSpeakerDetail)
        case .speechRecognition:
            return uiText(AppUIStrings.premiumFeatureSpeechDetail)
        case .subtitleVideoExport:
            return uiText(AppUIStrings.premiumFeatureSubtitleVideoExportDetail)
        case .videoWithSubtitlesExport:
            return uiText(AppUIStrings.premiumFeatureVideoWithSubtitlesExportDetail)
        case .finalCutProjectExport:
            return uiText(AppUIStrings.premiumFeatureFCPXMLExportDetail)
        case .lumaTools:
            return uiText(AppUIStrings.premiumFeatureLumaToolsDetail)
        case .customFontImport:
            return uiText(AppUIStrings.premiumFeatureCustomFontImportDetail)
        default:
            return ""
        }
    }

    private var isBusy: Bool {
        isPurchasing || isRestoring
    }

    private var unlockButtonTitle: String {
        guard !product.displayPrice.isEmpty else {
            return uiText(AppUIStrings.premiumFeatureUnlockTitle)
        }
        return "\(uiText(AppUIStrings.premiumFeatureUnlockTitle)) \(product.displayPrice)"
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}
