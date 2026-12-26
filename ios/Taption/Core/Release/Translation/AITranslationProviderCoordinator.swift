import Combine
import Foundation
import TaptionSpeechRuntimeKit
import UIKit

@MainActor
final class AITranslationProviderCoordinator: ObservableObject {
    @Published private(set) var presentation: SubtitleTranslationProviderPresentation
    private var selectedModelID: AIModelID
    private var installTask: Task<Void, Never>?
    // REL1116ALL: the local run is retained here so Cancel can reach it and
    // the multi-gigabyte model is unloaded when the run ends.
    private var localRunTask: Task<SubtitleTranslationRunResult, Never>?
    private var localRunID: UUID?
    private var memoryWarningObserver: AnyCancellable?
    private var externalRequest: SubtitleTranslationRequest?
    private var externalRequestText: String?
    private var externalProposal: SubtitleTranslationProposal?
    private let preferences: UserDefaults?
    private static let selectionKey = AutoCaptionSettingsStore.translationProviderSelectionKey
    private struct SavedSelection: Codable {
        let provider: String
        let modelID: String
    }

    init(selectedModelID: AIModelID = .recommended, preferences: UserDefaults? = nil) {
        self.preferences = preferences
        let saved = preferences?.data(forKey: Self.selectionKey).flatMap {
            try? JSONDecoder().decode(SavedSelection.self, from: $0)
        }
        self.selectedModelID = saved.flatMap { AIModelID(rawValue: $0.modelID) } ?? selectedModelID
        presentation = SubtitleTranslationProviderPresentation(selectedProvider:
            saved.flatMap { SubtitleTranslationPresentationProvider(rawValue: $0.provider) } ?? .apple)
        refreshModelPresentation()
        memoryWarningObserver = NotificationCenter.default
            .publisher(for: UIApplication.didReceiveMemoryWarningNotification)
            .sink { _ in
                Task { await LocalLLMRuntimePool.shared.unload() }
            }
    }

    /// Save selection only after the owning menu's primary settings write
    /// succeeds. External requests, responses and proposals stay transient.
    func saveSelection() {
        let selection = SavedSelection(provider: presentation.selectedProvider.rawValue,
            modelID: selectedModelID.rawValue)
        if let data = try? JSONEncoder().encode(selection) {
            preferences?.set(data, forKey: Self.selectionKey)
        }
    }

    func selectProvider(_ provider: SubtitleTranslationPresentationProvider) {
        publish(selectedProvider: provider)
    }

    func selectModel(_ rawID: String) {
        guard let id = AIModelID(rawValue: rawID) else { return }
        selectedModelID = id
        refreshModelPresentation()
    }

    func installSelectedModel() {
        guard installTask == nil else { return }
        updateModelState(.downloading(progress: 0))
        let id = selectedModelID
        installTask = Task { [weak self] in
            do {
                _ = try await AIModelInstaller.install(id) { progress in
                    Task { @MainActor [weak self] in self?.updateModelState(.downloading(progress: progress)) }
                }
                guard !Task.isCancelled else { return }
                self?.installTask = nil
                self?.refreshModelPresentation()
            } catch {
                // A cancelled install must not clear or fail a newer install.
                guard let self, !Task.isCancelled else { return }
                self.installTask = nil
                self.updateModelState(.failed, errorMessage: String(describing: error))
            }
        }
    }

    func cancelModelDownload() {
        installTask?.cancel()
        installTask = nil
        refreshModelPresentation()
    }

    func deleteSelectedModel() {
        _ = AIModelInstaller.delete(selectedModelID)
        refreshModelPresentation()
    }

    func runLocal(_ run: SubtitleTranslationRunRequest) async -> SubtitleTranslationRunResult {
        // A superseded run is cancelled and drained (including its unload)
        // before the new one touches the shared runtime.
        let predecessor = localRunTask
        predecessor?.cancel()
        let runID = UUID()
        let task: Task<SubtitleTranslationRunResult, Never> = Task { @MainActor in
            _ = await predecessor?.value
            let result = await self.performLocalRun(run)
            await LocalLLMRuntimePool.shared.unload()
            return result
        }
        localRunTask = task
        localRunID = runID
        let result = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        if localRunID == runID {
            localRunTask = nil
            localRunID = nil
        }
        return result
    }

    func cancelLocalRun() {
        localRunTask?.cancel()
    }

    private func performLocalRun(_ run: SubtitleTranslationRunRequest) async -> SubtitleTranslationRunResult {
        let generationID = UUID()
        var tracks: [SubtitleTranslationTrack] = []
        var failures: [String: AutoCaptionTranslationError] = [:]
        EditorStatusEventCenter.post(AppUIStrings.translationStartingStatusMessage)
        let total = max(1, run.targetLanguageTags.count)
        for (index, target) in run.targetLanguageTags.enumerated() {
            guard !Task.isCancelled else {
                failures[target] = .cancelled
                break
            }
            let percent = Int((Double(index) / Double(total) * 100).rounded(.down))
            EditorStatusEventCenter.post(
                AppUIStrings.translationProgressTemplate,
                replacements: ["{percent}": String(percent)]
            )
            do {
                let request = makeRequest(from: run, target: target)
                let adapter = LocalQwenSubtitleTranslationAdapter<LocalLLMTranslationRuntime>(modelID: selectedModelID)
                let proposal = try await adapter.translate(request: request)
                guard let track = SubtitleTranslationTrackBuilder.build(request: request, proposal: proposal) else {
                    failures[target] = .incompleteResponses
                    continue
                }
                tracks.append(track)
                let donePercent = Int((Double(index + 1) / Double(total) * 100).rounded(.down))
                EditorStatusEventCenter.post(
                    AppUIStrings.translationProgressTemplate,
                    replacements: ["{percent}": String(donePercent)]
                )
            } catch is CancellationError {
                failures[target] = .cancelled
                break
            } catch LocalQwenSubtitleTranslationAdapterError.cancelled {
                // The adapter maps task cancellation to its own error.
                failures[target] = .cancelled
                break
            } catch {
                failures[target] = .providerFailure(String(describing: error))
            }
        }
        if !tracks.isEmpty && failures.isEmpty {
            EditorStatusEventCenter.post(
                AppUIStrings.translationCompletedStatusTemplate,
                replacements: ["{count}": String(tracks.count)]
            )
        } else if tracks.isEmpty && !failures.values.contains(.cancelled) {
            EditorStatusEventCenter.post(AppUIStrings.translationFailedStatusMessage)
        }
        return SubtitleTranslationRunResult(generationID: generationID, sourceRevision: run.sourceRevision, tracks: tracks, failures: failures)
    }

    func prepareExternalRequest(_ run: SubtitleTranslationRunRequest) {
        guard let target = run.targetLanguageTags.first else { return }
        do {
            let request = makeRequest(from: run, target: target)
            externalRequestText = try SubtitleTranslationExternalAIInterchange.exportRequestText(for: request)
            externalRequest = request
            externalProposal = nil
            updateExchange(.requestPrepared, request: request)
        } catch { updateExchange(.failed, errorMessage: String(describing: error)) }
    }

    func copyableExternalRequest() -> String? {
        guard let text = externalRequestText else { return nil }
        updateExchange(.requestCopied, request: externalRequest)
        return text
    }

    func importExternalResult(_ text: String, currentSegments: [SubtitleSegment], sourceRevision: Int) {
        guard let request = externalRequest else { return }
        do {
            guard let data = text.data(using: .utf8) else {
                throw SubtitleTranslationExternalAIInterchangeError.invalidJSON
            }
            externalProposal = try SubtitleTranslationExternalAIInterchange.importProposal(
                data, for: request, currentSourceSegments: currentSegments, currentSourceRevision: sourceRevision
            )
            updateExchange(.proposalReady, request: request, translatedCueCount: externalProposal?.cues.count)
        } catch {
            externalProposal = nil
            updateExchange(.failed, request: request, errorMessage: String(describing: error))
        }
    }

    func applyExternalProposal(currentSegments: [SubtitleSegment], sourceRevision: Int) -> SubtitleTranslationRunResult? {
        guard let request = externalRequest, let proposal = externalProposal,
              (try? SubtitleTranslationProposalValidator.validate(request: request, proposal: proposal, currentSourceSegments: currentSegments, currentSourceRevision: sourceRevision)) != nil,
              let track = SubtitleTranslationTrackBuilder.build(request: request, proposal: proposal) else { return nil }
        return SubtitleTranslationRunResult(generationID: UUID(), sourceRevision: sourceRevision, tracks: [track], failures: [:])
    }

    func clearExternalExchange() {
        externalRequest = nil
        externalRequestText = nil
        externalProposal = nil
        updateExchange(.idle)
    }

    private func makeRequest(from run: SubtitleTranslationRunRequest, target: String) -> SubtitleTranslationRequest {
        SubtitleTranslationRequest(sourceRevision: run.sourceRevision, sourceLanguage: run.sourceLanguage, targetLanguageTag: target, providerID: run.providerID, outputStyle: run.outputStyle, sourceSegments: run.normalizedSourceSegments)
    }

    private func refreshModelPresentation() {
        updateModelState(AIModelInstaller.installState(for: selectedModelID) == .installed ? .installed : .notInstalled)
    }

    private func updateModelState(_ state: AISettingsModelInstallState, errorMessage: String? = nil) {
        let models = AIModelCatalogStore.selectableDescriptors.map {
            AISettingsModelOption(id: $0.id.rawValue, title: $0.displayName, detail: $0.modelLicense, sizeBytes: $0.expectedByteCount)
        }
        publish(localModel: AISettingsLocalModelPresentation(installState: state, models: models, selectedModelID: selectedModelID.rawValue, errorMessage: errorMessage, canManage: true))
    }

    private func updateExchange(_ phase: SubtitleTranslationExternalAIPhase, request: SubtitleTranslationRequest? = nil, translatedCueCount: Int? = nil, errorMessage: String? = nil) {
        publish(externalExchange: SubtitleTranslationExternalAIExchangePresentation(
            phase: phase, requestID: request?.requestID, translatedCueCount: translatedCueCount,
            totalCueCount: request?.sourceSegments.count, errorMessage: errorMessage,
            canPrepareRequest: true, canCopyRequest: externalRequestText != nil,
            canImportResult: externalRequest != nil, canApplyProposal: externalProposal != nil
        ))
    }

    private func publish(selectedProvider: SubtitleTranslationPresentationProvider? = nil, localModel: AISettingsLocalModelPresentation? = nil, externalExchange: SubtitleTranslationExternalAIExchangePresentation? = nil) {
        presentation = SubtitleTranslationProviderPresentation(
            selectedProvider: selectedProvider ?? presentation.selectedProvider,
            localModel: localModel ?? presentation.localModel,
            externalExchange: externalExchange ?? presentation.externalExchange
        )
    }
}

extension AITranslationProviderCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \AITranslationProviderCoordinator.presentation,
            \AITranslationProviderCoordinator._presentation
        ]
    }
}
