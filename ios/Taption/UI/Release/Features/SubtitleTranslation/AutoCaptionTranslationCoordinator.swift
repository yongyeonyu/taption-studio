import Combine
import Foundation
import Translation

nonisolated struct SubtitleTranslationRunRequest: Equatable, Sendable {
    let sourceSegments: [SubtitleSegment]
    let sourceRevision: Int
    let sourceLanguage: SubtitleSourceLanguageProvenance
    let targetLanguageTags: [String]
    let outputStyle: SubtitleTranslationOutputStyle
    let providerID: SubtitleTranslationProviderID

    var normalizedSourceSegments: [SubtitleSegment] {
        sourceSegments.filter {
            !$0.isGap
                && !$0.text.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty
        }
    }

    func validationError() -> AutoCaptionTranslationError? {
        let source = normalizedSourceSegments
        guard !source.isEmpty else { return .noSourceSubtitles }
        let normalizedTargets = targetLanguageTags.map {
            SubtitleSourceLanguageProvenance.normalizedLanguageTag($0)
        }
        guard !normalizedTargets.isEmpty,
              !normalizedTargets.contains(where: \.isEmpty),
              normalizedTargets.count <= outputStyle.maximumTargetCount,
              Set(normalizedTargets.map { $0.lowercased() }).count
                == normalizedTargets.count else { return .invalidTargets }
        guard !normalizedTargets.contains(where: {
            $0.caseInsensitiveCompare(sourceLanguage.languageTag)
                == .orderedSame
        }) else { return .sourceTargetMatch }
        guard providerID.isShippingEnabled else { return .providerUnavailable }
        return nil
    }
}

nonisolated struct SubtitleTranslationTargetProgress: Equatable, Identifiable, Sendable {
    let languageTag: String
    var completedCaptionCount: Int
    let totalCaptionCount: Int
    var failure: AutoCaptionTranslationError?
    var isComplete: Bool

    var id: String { languageTag }
    var fraction: Double {
        guard totalCaptionCount > 0 else { return 0 }
        return min(
            1,
            max(0, Double(completedCaptionCount) / Double(totalCaptionCount))
        )
    }
}

nonisolated enum AutoCaptionTranslationPhase: Equatable, Sendable {
    case idle
    case loadingLanguages
    case translating
    case completed
    case cancelled
    case failed(AutoCaptionTranslationError)
}

nonisolated struct AutoCaptionTranslationPresentation: Equatable, Sendable {
    var generationID: UUID?
    var phase: AutoCaptionTranslationPhase
    var targetProgress: [SubtitleTranslationTargetProgress]
    var startedAt: TimeInterval?
    var terminalAt: TimeInterval?

    static let idle = AutoCaptionTranslationPresentation(
        generationID: nil,
        phase: .idle,
        targetProgress: [],
        startedAt: nil,
        terminalAt: nil
    )

    var isRunning: Bool {
        phase == .loadingLanguages || phase == .translating
    }

    var overallProgress: Double {
        guard !targetProgress.isEmpty else { return 0 }
        return targetProgress.map(\.fraction).reduce(0, +)
            / Double(targetProgress.count)
    }
}

nonisolated struct SubtitleTranslationRunResult: Equatable, Sendable {
    let generationID: UUID
    let sourceRevision: Int
    let tracks: [SubtitleTranslationTrack]
    let failures: [String: AutoCaptionTranslationError]

    var succeeded: Bool { !tracks.isEmpty && failures.isEmpty }
}

@MainActor
final class AutoCaptionTranslationCoordinator: ObservableObject {
    @Published private(set) var presentation = AutoCaptionTranslationPresentation.idle
    @Published private(set) var languageCandidates: [SubtitleTranslationLanguageCandidate] = []
    @Published private(set) var languageSearchText = ""
    @Published var translationConfiguration: TranslationSession.Configuration?

    private struct PendingTarget {
        let generationID: UUID
        let request: SubtitleTranslationRunRequest
        let languageTag: String
    }

    private struct ContinuedAnalysisRun {
        let generationID: UUID
        let lease: ContinuedAnalysisTaskLease
    }

    private var pendingTarget: PendingTarget?
    private var targetResultContinuation:
        AsyncStream<Result<[AppleSubtitleTranslationBatchItem], AutoCaptionTranslationError>>
            .Continuation?
    private var interruptedGenerationID: UUID?
    private var interruptionReason: AutoCaptionTranslationError?
    private let continuedAnalysisCoordinator: ContinuedAnalysisTaskCoordinator
    private var continuedAnalysisRun: ContinuedAnalysisRun?

    init(
        continuedAnalysisCoordinator: ContinuedAnalysisTaskCoordinator = .shared
    ) {
        self.continuedAnalysisCoordinator = continuedAnalysisCoordinator
    }

    var filteredLanguageCandidates: [SubtitleTranslationLanguageCandidate] {
        let query = languageSearchText.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard !query.isEmpty else { return languageCandidates }
        return languageCandidates.filter {
            $0.displayName.localizedCaseInsensitiveContains(query)
                || $0.languageTag.localizedCaseInsensitiveContains(query)
        }
    }

    func updateLanguageSearchText(_ value: String) {
        languageSearchText = value
    }

    func refreshLanguageCandidates(
        sourceLanguageTag: String,
        displayLocaleIdentifier: String
    ) async {
        guard !presentation.isRunning else { return }
        presentation.phase = .loadingLanguages
        languageCandidates = await AppleSubtitleTranslationProvider
            .languageCandidates(
                sourceLanguageTag: sourceLanguageTag,
                displayLocaleIdentifier: displayLocaleIdentifier
            )
        if presentation.phase == .loadingLanguages {
            presentation.phase = .idle
        }
    }

    func run(_ request: SubtitleTranslationRunRequest) async -> SubtitleTranslationRunResult {
        cancel(reason: .cancelled)
        interruptedGenerationID = nil
        interruptionReason = nil
        let generationID = UUID()
        if let error = request.validationError() {
            presentation = AutoCaptionTranslationPresentation(
                generationID: generationID,
                phase: .failed(error),
                targetProgress: [],
                startedAt: ProcessInfo.processInfo.systemUptime,
                terminalAt: ProcessInfo.processInfo.systemUptime
            )
            AutomationLogger.shared.log(
                "subtitle_translation_failed",
                fields: [
                    "generation_id": .string(generationID.uuidString),
                    "failure_code": .string(Self.failureCode(error)),
                    "status": .string("failed_validation")
                ]
            )
            return SubtitleTranslationRunResult(
                generationID: generationID,
                sourceRevision: request.sourceRevision,
                tracks: [],
                failures: ["request": error]
            )
        }

        let source = request.normalizedSourceSegments
        let startedAt = ProcessInfo.processInfo.systemUptime
        presentation = AutoCaptionTranslationPresentation(
            generationID: generationID,
            phase: .translating,
            targetProgress: request.targetLanguageTags.map {
                SubtitleTranslationTargetProgress(
                    languageTag: $0,
                    completedCaptionCount: 0,
                    totalCaptionCount: source.count,
                    failure: nil,
                    isComplete: false
                )
            },
            startedAt: startedAt,
            terminalAt: nil
        )
        continuedAnalysisRun = ContinuedAnalysisRun(
            generationID: generationID,
            lease: continuedAnalysisCoordinator.begin(components: [.translation])
        )
        AutomationLogger.shared.log(
            "subtitle_translation_started",
            fields: [
                "generation_id": .string(generationID.uuidString),
                "source_revision": .int(request.sourceRevision),
                "source_caption_count": .int(source.count),
                "target_count": .int(request.targetLanguageTags.count),
                "provider": .string(request.providerID.rawValue),
                "status": .string("started")
            ]
        )

        var tracks: [SubtitleTranslationTrack] = []
        var failures: [String: AutoCaptionTranslationError] = [:]
        for target in request.targetLanguageTags {
            guard !Task.isCancelled,
                  presentation.generationID == generationID else {
                failures[target] = interruptionError(for: generationID)
                break
            }
            let result = await translateTarget(
                request: request,
                targetLanguageTag: target,
                generationID: generationID
            )
            guard presentation.generationID == generationID else {
                failures[target] = interruptionError(for: generationID)
                break
            }
            switch result {
            case .success(let items):
                if let track = SubtitleTranslationTrackBuilder.build(
                    sourceSegments: source,
                    sourceRevision: request.sourceRevision,
                    sourceLanguage: request.sourceLanguage,
                    targetLanguageTag: target,
                    providerID: request.providerID,
                    outputStyle: request.outputStyle,
                    responses: items
                ) {
                    tracks.append(track)
                    finishProgress(
                        targetLanguageTag: target,
                        failure: nil,
                        generationID: generationID
                    )
                } else {
                    failures[target] = .incompleteResponses
                    finishProgress(
                        targetLanguageTag: target,
                        failure: .incompleteResponses,
                        generationID: generationID
                    )
                }
            case .failure(let error):
                failures[target] = error
                finishProgress(
                    targetLanguageTag: target,
                    failure: error,
                    generationID: generationID
                )
            }
        }

        let terminalAt = ProcessInfo.processInfo.systemUptime
        if presentation.generationID == generationID {
            presentation.terminalAt = terminalAt
            if Task.isCancelled || failures.values.contains(.cancelled) {
                presentation.phase = .cancelled
            } else if tracks.isEmpty, let failure = failures.values.first {
                presentation.phase = .failed(failure)
            } else {
                presentation.phase = .completed
            }
        }
        finishContinuedAnalysis(
            generationID: generationID,
            success: !Task.isCancelled
                && failures.isEmpty
                && tracks.count == request.targetLanguageTags.count
        )
        let terminalEvent: String
        let terminalStatus: String
        if Task.isCancelled || failures.values.contains(.cancelled) {
            terminalEvent = "subtitle_translation_cancelled"
            terminalStatus = "cancelled"
        } else if failures.isEmpty,
                  tracks.count == request.targetLanguageTags.count {
            terminalEvent = "subtitle_translation_completed"
            terminalStatus = "ok"
        } else {
            terminalEvent = "subtitle_translation_failed"
            terminalStatus = "failed"
        }
        AutomationLogger.shared.log(
            terminalEvent,
            fields: [
                "generation_id": .string(generationID.uuidString),
                "completed_target_count": .int(tracks.count),
                "failed_target_count": .int(failures.count),
                "status": .string(terminalStatus)
            ]
        )
        return SubtitleTranslationRunResult(
            generationID: generationID,
            sourceRevision: request.sourceRevision,
            tracks: tracks,
            failures: failures
        )
    }

    func consumeTranslationSession(_ session: TranslationSession) async {
        guard let pendingTarget,
              presentation.generationID == pendingTarget.generationID else {
            return
        }
        do {
            let items = try await AppleSubtitleTranslationProvider.translate(
                session: session,
                sourceSegments: pendingTarget.request.normalizedSourceSegments
            ) { [weak self] completed, total in
                self?.updateProgress(
                    targetLanguageTag: pendingTarget.languageTag,
                    completed: completed,
                    total: total,
                    generationID: pendingTarget.generationID
                )
            }
            finishPendingTarget(.success(items), generationID: pendingTarget.generationID)
        } catch is CancellationError {
            finishPendingTarget(.failure(.cancelled), generationID: pendingTarget.generationID)
        } catch let error as AutoCaptionTranslationError {
            finishPendingTarget(.failure(error), generationID: pendingTarget.generationID)
        } catch {
            finishPendingTarget(
                .failure(.providerFailure(error.localizedDescription)),
                generationID: pendingTarget.generationID
            )
        }
    }

    func cancel(reason: AutoCaptionTranslationError = .cancelled) {
        let wasRunning = presentation.isRunning
        let generationID = presentation.generationID
        if wasRunning, let generationID = presentation.generationID {
            interruptedGenerationID = generationID
            interruptionReason = reason
        }
        presentation.generationID = nil
        translationConfiguration?.invalidate()
        translationConfiguration = nil
        if targetResultContinuation != nil {
            targetResultContinuation?.yield(.failure(reason))
            targetResultContinuation?.finish()
        }
        targetResultContinuation = nil
        pendingTarget = nil
        finishContinuedAnalysis(generationID: generationID, success: false)
        if wasRunning {
            presentation.phase = reason == .cancelled
                ? .cancelled
                : .failed(reason)
            presentation.terminalAt = ProcessInfo.processInfo.systemUptime
            if let generationID {
                AutomationLogger.shared.log(
                    "subtitle_translation_cancellation_requested",
                    fields: [
                        "generation_id": .string(generationID.uuidString),
                        "failure_code": .string(Self.failureCode(reason)),
                        "status": .string("requested")
                    ]
                )
            }
        }
    }

    private func interruptionError(
        for generationID: UUID
    ) -> AutoCaptionTranslationError {
        guard interruptedGenerationID == generationID else { return .cancelled }
        return interruptionReason ?? .cancelled
    }

    private func translateTarget(
        request: SubtitleTranslationRunRequest,
        targetLanguageTag: String,
        generationID: UUID
    ) async -> Result<[AppleSubtitleTranslationBatchItem], AutoCaptionTranslationError> {
        translationConfiguration?.invalidate()
        translationConfiguration = nil
        await Task.yield()
        var continuation:
            AsyncStream<Result<[AppleSubtitleTranslationBatchItem], AutoCaptionTranslationError>>
                .Continuation!
        let stream = AsyncStream<
            Result<[AppleSubtitleTranslationBatchItem], AutoCaptionTranslationError>
        > { continuation = $0 }
        pendingTarget = PendingTarget(
            generationID: generationID,
            request: request,
            languageTag: targetLanguageTag
        )
        targetResultContinuation = continuation
        translationConfiguration = TranslationSession.Configuration(
            source: Locale.Language(identifier: request.sourceLanguage.languageTag),
            target: Locale.Language(identifier: targetLanguageTag)
        )
        var iterator = stream.makeAsyncIterator()
        return await iterator.next() ?? .failure(.cancelled)
    }

    private func finishPendingTarget(
        _ result: Result<[AppleSubtitleTranslationBatchItem], AutoCaptionTranslationError>,
        generationID: UUID
    ) {
        guard pendingTarget?.generationID == generationID else { return }
        targetResultContinuation?.yield(result)
        targetResultContinuation?.finish()
        targetResultContinuation = nil
        pendingTarget = nil
        translationConfiguration = nil
    }

    private func updateProgress(
        targetLanguageTag: String,
        completed: Int,
        total: Int,
        generationID: UUID
    ) {
        guard presentation.generationID == generationID,
              let index = presentation.targetProgress.firstIndex(where: {
                  $0.languageTag == targetLanguageTag
              }) else { return }
        presentation.targetProgress[index].completedCaptionCount = min(
            max(0, completed),
            max(0, total)
        )
        updateContinuedAnalysisProgress(generationID: generationID)
    }

    private func finishProgress(
        targetLanguageTag: String,
        failure: AutoCaptionTranslationError?,
        generationID: UUID
    ) {
        guard presentation.generationID == generationID,
              let index = presentation.targetProgress.firstIndex(where: {
                  $0.languageTag == targetLanguageTag
              }) else { return }
        presentation.targetProgress[index].failure = failure
        presentation.targetProgress[index].isComplete = failure == nil
        if failure == nil {
            presentation.targetProgress[index].completedCaptionCount =
                presentation.targetProgress[index].totalCaptionCount
        }
        updateContinuedAnalysisProgress(generationID: generationID)
    }

    private func updateContinuedAnalysisProgress(generationID: UUID) {
        guard let continuedAnalysisRun,
              continuedAnalysisRun.generationID == generationID else { return }
        continuedAnalysisCoordinator.update(
            .translation,
            progress: presentation.overallProgress,
            lease: continuedAnalysisRun.lease
        )
    }

    private func finishContinuedAnalysis(
        generationID: UUID?,
        success: Bool
    ) {
        guard let generationID,
              let continuedAnalysisRun,
              continuedAnalysisRun.generationID == generationID else { return }
        continuedAnalysisCoordinator.finish(
            .translation,
            success: success,
            lease: continuedAnalysisRun.lease
        )
        self.continuedAnalysisRun = nil
    }

    private static func failureCode(
        _ error: AutoCaptionTranslationError
    ) -> String {
        switch error {
        case .noSourceSubtitles: "no_source_subtitles"
        case .invalidTargets: "invalid_targets"
        case .sourceTargetMatch: "source_target_match"
        case .providerUnavailable: "provider_unavailable"
        case .cancelled: "cancelled"
        case .incompleteResponses: "incomplete_responses"
        case .staleSource: "stale_source"
        case .providerFailure: "provider_failure"
        }
    }
}

extension AutoCaptionTranslationCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \AutoCaptionTranslationCoordinator.presentation,
            \AutoCaptionTranslationCoordinator._presentation,
            \AutoCaptionTranslationCoordinator.languageCandidates,
            \AutoCaptionTranslationCoordinator._languageCandidates,
            \AutoCaptionTranslationCoordinator.languageSearchText,
            \AutoCaptionTranslationCoordinator._languageSearchText,
            \AutoCaptionTranslationCoordinator.translationConfiguration,
            \AutoCaptionTranslationCoordinator._translationConfiguration
        ]
    }
}
