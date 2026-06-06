import Foundation
import SwiftUI

struct SettingsInfoPopupContent: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
}

struct EditorSettingsPopupView: View {
    enum Metrics {
        static let panelPadding: CGFloat = 8
        static let rowSpacing: CGFloat = 8
        static let titleFontSize: CGFloat = 13
        static let detailButtonSize: CGFloat = 20
        static let stepButtonWidth: CGFloat = 32
        static let stepButtonHeight: CGFloat = 30
        static let valueBadgeHeight: CGFloat = 30
        static let footerButtonHeight: CGFloat = 30
    }

    let settings: EditorInterfaceSettings
    let isPremiumActive: Bool
    let showsVoiceSettings: Bool
    let showsSpeakerSettings: Bool
    let internalBuildConfiguration: InternalBuildConfiguration?
    let showsAdPrivacyOptions: Bool
    let temporaryWorkspaceUsage: TaptionTemporaryWorkspaceUsage
    let waveformSpeechRegionLoadState: WaveformSpeechRegionLoadState
    let onChange: (EditorInterfaceSettings) -> Void
    let onRefreshUserDefault: () -> Void
    let onLoadUserDefault: () -> Void
    let onSaveUserDefault: (EditorInterfaceSettings) -> Void
    let onUpdateInternalProductSurfaceMode: (ProductSurfaceMode) -> Void
    let onUpdateInternalAccessMode: (InternalAccessMode) -> Void
    let onResetInternalBuildConfiguration: () -> Void
    let onRequestPremiumFeature: (PremiumFeature) -> Void
    let onRefreshTemporaryWorkspaceUsage: () -> Void
    let onClearTemporaryWorkspace: () -> Void
    let onOpenAdPrivacyOptions: () -> Void
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) var editorInterfaceSettings
    @Environment(\.appUILocalization) var appUILocalization
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @State var activeInfoPopup: SettingsInfoPopupContent?
    @State var isInternalSettingsPresented = false
    @State var isWaveformVADAdvancedPresented = false
    @State var originalSettingsSnapshot: EditorInterfaceSettings?
    @State var isSaveConfirmationPresented = false
    @State var shouldResyncWaveformVADDraftFromSettings = false
    @State var waveformVADDraftEnabled = EditorInterfaceSettings.defaultWaveformVADEnabled
    @State var waveformVADDraftSelectionMode = EditorInterfaceSettings.defaultWaveformVADSelectionMode
    @State var waveformVADDraftPresetLevel = EditorInterfaceSettings.defaultWaveformVADPresetLevel
    @State var waveformVADDraftSettings = WaveformVADSensitivitySettings.default

    var body: some View {
        let chromeStyle = editorInterfaceSettings.palette

        ZStack {
            chromeStyle.overlayScrim
                .ignoresSafeArea()
                .onTapGesture {
                    let changed = effectiveSettingsForSave.normalized != originalSettingsSnapshot?.normalized
                    if changed {
                        isSaveConfirmationPresented = true
                    } else {
                        onDismiss()
                    }
                }

            VStack(alignment: .leading, spacing: 8) {
                header
                if horizontalSizeClass == .compact {
                    VStack(alignment: .leading, spacing: 8) {
                        trackpadDirectionToggle
                        trackpadHorizontalSensitivityRow
                        trackpadToolColumnSideRow
                        playbackWidgetPositionRow
                        timeFrameWidgetToggle
                        subtitlePreviewWidgetToggle
                        textSizeRow
                        diamondHandlePositionRow
                        waveformControlsRow
                        
                        // Extension slots for additional settings sections (VStack)
                        voiceSettingsCompactSection
                        videoExportSettingsSection
                        speakerSettingsSection
                        
                        voiceInputLocaleRow
                        adPrivacyOptionsRow
                        temporaryStorageRow
                    }
                } else {
                    HStack(alignment: .top, spacing: 5) {
                        VStack(alignment: .leading, spacing: 5) {
                            trackpadDirectionToggle
                            trackpadToolColumnSideRow
                            timeFrameWidgetToggle
                            textSizeRow
                            waveformControlsRow
                            
                            // Extension slots for additional settings sections (Left Column)
                            voiceSettingsLeftSection
                            speakerSettingsSection
                            
                            voiceInputLocaleRow
                            adPrivacyOptionsRow
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)

                        VStack(alignment: .leading, spacing: 5) {
                            trackpadHorizontalSensitivityRow
                            playbackWidgetPositionRow
                            subtitlePreviewWidgetToggle
                            diamondHandlePositionRow
                            
                            // Extension slots for additional settings sections (Right Column)
                            videoExportSettingsSection
                            voiceSettingsRightSection
                            
                            temporaryStorageRow
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }

                /*
                 CORE UX HOLD: Silence Removal is intentionally disabled for now.
                 삭제 금지: keep the full settings row commented so the feature can return intact later.
                 silenceRemovalRow
                 */
                footer
            }
            .padding(5)
            .frame(maxWidth: horizontalSizeClass == .compact ? 390 : 780)
            .background(chromeStyle.popupBackground)
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(chromeStyle.popupBorder, lineWidth: 1))
            .shadow(color: chromeStyle.badgeShadow, radius: 22, x: 0, y: 12)

            if let activeInfoPopup {
                infoPopupOverlay(activeInfoPopup)
            }
            if isInternalSettingsPresented, let internalBuildConfiguration {
                internalSettingsOverlay(internalBuildConfiguration)
            }
            if isWaveformVADAdvancedPresented {
                waveformVADAdvancedOverlay
            }

            if isSaveConfirmationPresented {
                ZStack {
                    Color.black.opacity(0.4)
                        .ignoresSafeArea()
                        .onTapGesture {
                            cancelAndDismiss()
                        }

                    VStack(spacing: 20) {
                        Text("Save changes?")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Color.white)

                        Button(action: {
                            applyDraftSettingsAndDismiss()
                            isSaveConfirmationPresented = false
                        }) {
                            Text("Save")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Color.black)
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                                .background(Color.cyan)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(20)
                    .frame(width: 240)
                    .background(Color(red: 0.08, green: 0.09, blue: 0.11))
                    .border(Color.white.opacity(0.12), width: 1)
                    .shadow(color: Color.black.opacity(0.5), radius: 12, x: 0, y: 6)
                }
                .zIndex(100)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.settings")
        .onAppear {
            onRefreshTemporaryWorkspaceUsage()
            onRefreshUserDefault()
            if originalSettingsSnapshot == nil {
                originalSettingsSnapshot = settings.normalized
            }
            restoreWaveformVADDraft(from: settings)
        }
        .onChange(of: settings.normalized) { _, newValue in
            guard shouldResyncWaveformVADDraftFromSettings else { return }
            restoreWaveformVADDraft(from: newValue)
            shouldResyncWaveformVADDraftFromSettings = false
        }
    }

    var header: some View {
        HStack {
            Text(uiText(AppUIStrings.settingsPanelTitle))
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Spacer()
        }
    }

    var footer: some View {
        HStack(spacing: 8) {
            settingsFooterButton(
                title: uiText(AppUIStrings.settingsDefaultTitle),
                accessibilityID: "button.settings.default",
                isProminent: false,
                action: {
                    shouldResyncWaveformVADDraftFromSettings = true
                    onLoadUserDefault()
                }
            )

            settingsFooterButton(
                title: uiText(AppUIStrings.settingsSaveTitle),
                accessibilityID: "button.settings.save_user_default",
                isProminent: true
            ) {
                saveDraftSettingsAsUserDefault()
            }

            if internalBuildConfiguration != nil {
                settingsFooterButton(
                    title: uiText(AppUIStrings.internalSettingsMenuTitle),
                    accessibilityID: "button.settings.internal",
                    isProminent: false
                ) {
                    isInternalSettingsPresented = true
                }
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    func cancelAndDismiss() {
        if let original = originalSettingsSnapshot {
            onChange(original)
        }
        onDismiss()
    }

    var effectiveSettingsForSave: EditorInterfaceSettings {
        settingsApplyingWaveformVADDraft(to: settings)
    }

    func applyDraftSettingsAndDismiss() {
        let applied = effectiveSettingsForSave.normalized
        if applied != settings.normalized {
            onChange(applied)
        }
        originalSettingsSnapshot = applied
        onDismiss()
    }

    func saveDraftSettingsAsUserDefault() {
        let applied = effectiveSettingsForSave.normalized
        if applied != settings.normalized {
            onChange(applied)
        }
        onSaveUserDefault(applied)
        originalSettingsSnapshot = applied
    }
}
