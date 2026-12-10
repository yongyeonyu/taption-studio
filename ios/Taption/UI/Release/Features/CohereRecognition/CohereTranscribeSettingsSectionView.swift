import Combine
import SwiftUI

/// Download state of the Cohere checkpoints. One shared owner, so a download
/// keeps going when the settings popup closes (CTR1208A03).
@MainActor
final class CohereTranscribeDownloadCenter: ObservableObject {
    static let shared = CohereTranscribeDownloadCenter()

    @Published private(set) var progress: [CohereTranscribeModelID: Double] = [:]
    @Published private(set) var failureMessage: [CohereTranscribeModelID: String] = [:]
    /// Bumped whenever a set was installed or deleted.
    @Published private(set) var installRevision = 0

    private var tasks: [CohereTranscribeModelID: Task<Void, Never>] = [:]

    func isDownloading(_ id: CohereTranscribeModelID) -> Bool { tasks[id] != nil }

    func download(_ id: CohereTranscribeModelID) {
        guard tasks[id] == nil else { return }
        failureMessage[id] = nil
        progress[id] = 0
        tasks[id] = Task { [weak self] in
            var failure: CohereTranscribeModelInstaller.InstallError?
            do {
                _ = try await CohereTranscribeModelInstaller.download(id) { fraction in
                    Task { @MainActor [weak self] in
                        guard let self, self.tasks[id] != nil else { return }
                        self.progress[id] = max(self.progress[id] ?? 0, fraction)
                    }
                }
            } catch let error as CohereTranscribeModelInstaller.InstallError {
                failure = error
            } catch {
                failure = .downloadFailed(path: "")
            }
            guard let self else { return }
            self.tasks[id] = nil
            self.progress[id] = nil
            self.failureMessage[id] = failure?.errorDescription
            self.installRevision += 1
            AutomationLogger.shared.log("cohere_transcribe_model_download", fields: [
                "model_id": .string(id.rawValue),
                "status": .string(failure == nil ? "installed" : "failed"),
                "failure_category": .string(failure?.logCategory ?? "")
            ])
        }
    }

    func cancelDownload(_ id: CohereTranscribeModelID) {
        tasks[id]?.cancel()
    }

    func delete(_ id: CohereTranscribeModelID) {
        guard tasks[id] == nil else { return }
        CohereTranscribeModelInstaller.delete(id)
        failureMessage[id] = nil
        installRevision += 1
    }
}

/// Auto Caption menu > Auto Caption tab, under the speech recognition models:
/// the Cohere Transcribe engine (CTR1208A03, beta; owner 2026-12-09 moved it
/// out of the closed AI settings category so Release builds show it).
/// WhisperKit stays the default; this section is the only place the Cohere
/// engine can be chosen. It states the engine's limit where the choice is
/// made: subtitle times follow speech sections and word-level precision
/// features are not available.
struct CohereTranscribeSettingsSectionView: View {
    var selection = CohereTranscribeSelectionStore()
    @ObservedObject var downloads = CohereTranscribeDownloadCenter.shared

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    @State private var selectedModelID: CohereTranscribeModelID?

    var body: some View {
        VStack(alignment: .leading, spacing: EditorSettingsPopupView.Metrics.rowSpacing) {
            SettingsPopupSectionLabel(title: text(AppUIStrings.cohereSettingsSectionTitle))

            SettingsPopupCard {
                detailText(text(AppUIStrings.cohereSettingsSectionDetail))
                    .accessibilityIdentifier("label.settings.cohere_recognition.limits")
            }

            ForEach(CohereTranscribeEngineCatalog.descriptors, id: \.id) { descriptor in
                modelCard(descriptor)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.settings.cohere_recognition")
        .onAppear(perform: refresh)
        .onChange(of: downloads.installRevision) { _, _ in refresh() }
    }

    private func modelCard(_ descriptor: CohereTranscribeModelDescriptor) -> some View {
        let id = descriptor.id
        let availability = CohereTranscribeDevicePolicy.currentAvailability(for: id)
        let installState = CohereTranscribeModelInstaller.installState(for: id)
        let isDownloading = downloads.isDownloading(id)
        let isInstalled = installState == .installed && !isDownloading
        let isSelected = selectedModelID == id && isInstalled && availability.isAvailable
        let useTitle = text(AppUIStrings.cohereUseTitle, ["{model}": text(descriptor.displayName)])

        return SettingsPopupCard {
            VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                HStack(alignment: .firstTextBaseline, spacing: TaptionPopupMetrics.rowSpacing) {
                    Text(text(descriptor.displayName))
                        .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Spacer(minLength: TaptionPopupMetrics.rowSpacing)
                    Text(statusText(
                        availability: availability,
                        isInstalled: isInstalled,
                        progress: isDownloading ? downloads.progress[id] ?? 0 : nil
                    ))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                    .foregroundStyle(isInstalled
                        ? editorInterfaceSettings.palette.accentPrimary
                        : editorInterfaceSettings.palette.mutedText)
                    .accessibilityIdentifier("label.settings.cohere_recognition.status.\(id.rawValue)")
                }
                .accessibilityElement(children: .combine)

                detailText(text(
                    AppUIStrings.cohereModelDownloadSize,
                    ["{size}": Self.sizeText(byteCount: descriptor.expectedByteCount)]
                ))

                if !availability.isAvailable {
                    detailText(unavailableText(availability))
                        .accessibilityIdentifier("label.settings.cohere_recognition.unavailable.\(id.rawValue)")
                } else {
                    HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                        if isDownloading {
                            actionButton(
                                title: AppUIStrings.cohereCancelDownloadTitle,
                                identifier: "button.settings.cohere_recognition.cancel.\(id.rawValue)",
                                isProminent: false
                            ) { downloads.cancelDownload(id) }
                        } else if isInstalled {
                            actionButton(
                                title: AppUIStrings.speakerEngineDeleteTitle,
                                identifier: "button.settings.cohere_recognition.delete.\(id.rawValue)",
                                isProminent: false
                            ) {
                                if selection.selectedModelID == id { selection.selectedModelID = nil }
                                downloads.delete(id)
                            }
                        } else {
                            actionButton(
                                title: AppUIStrings.speakerEngineDownloadTitle,
                                identifier: "button.settings.cohere_recognition.download.\(id.rawValue)",
                                isProminent: true
                            ) { downloads.download(id) }
                        }
                        Spacer(minLength: 0)
                    }

                    if let failure = downloads.failureMessage[id] {
                        detailText(text(failure))
                    }

                    HStack(alignment: .center, spacing: TaptionPopupMetrics.rowSpacing) {
                        VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                            Text(useTitle)
                                .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .medium))
                                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            detailText(text(AppUIStrings.cohereUseDetail))
                        }
                        Spacer(minLength: TaptionPopupMetrics.rowSpacing)
                        SettingsPopupToggleControl(
                            title: useTitle,
                            detail: text(AppUIStrings.cohereUseDetail),
                            isOn: isSelected,
                            isEnabled: isInstalled || isSelected,
                            accessibilityID: "toggle.settings.cohere_recognition.use.\(id.rawValue)",
                            action: {
                                selection.selectedModelID = isSelected ? nil : id
                                refresh()
                            }
                        )
                    }
                }
            }
        }
    }

    private func refresh() {
        // A choice whose model is gone cannot run: show it as off.
        let stored = selection.selectedModelID
        if let stored,
           CohereTranscribeModelInstaller.installState(for: stored) == .installed,
           CohereTranscribeDevicePolicy.currentAvailability(for: stored).isAvailable {
            selectedModelID = stored
        } else {
            selectedModelID = nil
        }
    }

    private func statusText(
        availability: CohereTranscribeDeviceAvailability,
        isInstalled: Bool,
        progress: Double?
    ) -> String {
        if let progress {
            return text(
                AppUIStrings.cohereStatusDownloading,
                ["{percent}": String(Int((progress * 100).rounded(.down)))]
            )
        }
        guard availability.isAvailable else { return text(AppUIStrings.cohereStatusUnavailable) }
        return text(isInstalled ? AppUIStrings.cohereStatusReady : AppUIStrings.cohereStatusNotDownloaded)
    }

    private func unavailableText(_ availability: CohereTranscribeDeviceAvailability) -> String {
        switch availability {
        case let .insufficientMemory(nominalGigabytes):
            return text(AppUIStrings.cohereUnavailableMemory, ["{memory}": String(nominalGigabytes)])
        case let .requiresNewerOS(minimumMajorVersion):
            return text(AppUIStrings.cohereUnavailableOS, ["{version}": String(minimumMajorVersion)])
        case .artifactsNotPinned, .available:
            return text(AppUIStrings.cohereUnavailableGeneric)
        }
    }

    static func sizeText(byteCount: Int) -> String {
        let megabytes = Double(byteCount) / 1_000_000
        if megabytes >= 1_000 {
            return String(format: "%.1f GB", megabytes / 1_000)
        }
        return String(format: "%.0f MB", megabytes)
    }

    private func text(_ source: String, _ replacements: [String: String] = [:]) -> String {
        replacements.isEmpty
            ? appUILocalization.text(source)
            : appUILocalization.text(source, replacements: replacements)
    }

    private func detailText(_ string: String) -> some View {
        Text(string)
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
            .foregroundStyle(editorInterfaceSettings.palette.mutedText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func actionButton(
        title: String,
        identifier: String,
        isProminent: Bool,
        action: @escaping () -> Void
    ) -> some View {
        SettingsPopupFooterActionButton(
            title: text(title),
            accessibilityID: identifier,
            isProminent: isProminent,
            action: action
        )
    }
}
