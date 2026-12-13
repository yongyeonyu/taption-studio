import Foundation
import SwiftUI
import TaptionSpeechPolicy

/// Which user action started the run. Diagnostics only.
nonisolated enum STTEngineRunOrigin: String, Sendable {
    case manualStart = "manual_start"
    case combinedRun = "combined_run"
    case automaticFallback = "automatic_fallback"
}

/// A visible one-line notice (an automatic fallback, or a pinned engine this
/// build cannot run). The strings are localization sources; the presenting
/// view resolves them, so the model never holds display copy of its own.
nonisolated struct STTEngineNotice: Identifiable, Equatable, Sendable {
    let id = UUID()
    let titleSource: String
    let messageSource: String
    var replacements: [String: String] = [:]
}

/// The per-send summary the external AI policy requires before extracted
/// audio leaves the device. Values describe this send exactly: its duration,
/// its byte count and the file the user's audio was taken from.
nonisolated struct STTEngineConsentRequest: Identifiable, Equatable, Sendable {
    let id = UUID()
    let durationSeconds: TimeInterval
    let byteCount: Int
    let audioFileDescription: String
}

extension ContentViewModel {
    // MARK: Plan

    /// STTUNI1213: the Auto Caption tab's own start. The engine gates in
    /// `Features/CloudRecognition/CartesiaInkRunGate.swift` arm a Cohere or
    /// cloud STT1 pick first; every other pick starts exactly as before.
    func startTabOnlyAutoCaptionRecognition(
        powerAuthorization: AutoCaptionPowerRunAuthorization?
    ) {
        startTabOnlyAutoCaptionRecognition(begin: { [weak self] in
            _ = self?.startSelectedSTTEngineRecognition(
                powerAuthorization: powerAuthorization,
                origin: .manualStart
            )
        })
    }

    /// The plan a start would use right now. Reads the persisted engine choice
    /// and whether this build carries a relay URL.
    ///
    /// STTUNI1213 (owner 2026-12-13): Settings stays the choice while STT1 is
    /// Apple Speech or a Whisper model. A Cohere or cloud model in STT1
    /// decides the engine for that run.
    func currentSTTEngineRunPlan() -> STTEngineRunPlan {
        STTEngineRoutingPolicy.plan(
            preference: SpeechRecognitionSTT1EngineRoute
                .route(forSTT1: whisperRecognitionMenuState.stt1ModelID)
                .effectivePreference(settings: editorInterfaceSettings.speechRecognitionEngine),
            deepgramAvailable: STTEngineRelayConfiguration.isDeepgramAvailable
        )
    }

    // MARK: Start

    /// Owner 2026-11-30 20:02: one entry point for every Auto Caption start.
    ///
    /// It runs the engine the Settings choice names, keeps the on-device engine
    /// when the server engine cannot run, and returns a task that completes
    /// only after the whole plan (primary plus an automatic fallback) is done,
    /// so the combined 자동 자막 stage waits for the real terminal state.
    @discardableResult
    func startSelectedSTTEngineRecognition(
        powerAuthorization: AutoCaptionPowerRunAuthorization? = nil,
        origin: STTEngineRunOrigin = .manualStart
    ) -> STTEngineStartOutcome {
        let plan = currentSTTEngineRunPlan()
        sttEngineRunPlan = plan
        sttEngineFallbackStarted = false
        let deepgramAvailable = STTEngineRelayConfiguration.isDeepgramAvailable
        let pinnedUnavailable = STTEngineRoutingPolicy.pinnedEngineUnavailable(
            preference: plan.preference,
            deepgramAvailable: deepgramAvailable
        )
        if pinnedUnavailable {
            // The user asked for Deepgram and this build has no relay. Say so
            // and run the on-device engine: never leave them without captions,
            // and never pretend Deepgram ran.
            presentSTTEngineNotice(
                STTEngineNotice(
                    titleSource: AppUIStrings.sttEngineUnavailableTitle,
                    messageSource: AppUIStrings.sttEngineUnavailableMessage
                )
            )
        }
        logAutomation(
            "stt_engine_route_selected",
            fields: [
                "preference": .string(plan.preference.rawValue),
                "route_order": .string(plan.routeOrderLabel),
                "availability": .string(plan.availability.rawValue),
                "origin": .string(origin.rawValue),
                "pinned_unavailable": .bool(pinnedUnavailable),
                "status": .string("selected")
            ]
        )
        switch plan.primary {
        case .whisper:
            startWhisperRecognition(powerAuthorization: powerAuthorization)
            let primaryTask = whisperUserRecognitionTask
            guard plan.hasFallback else {
                return primaryTask.map { STTEngineStartOutcome.started($0) }
                    ?? .rejected(whisperRecognitionMenuState.detailText)
            }
            return .started(chainedEngineTask(after: primaryTask))
        case .deepgram:
            startDeepgramRecognition(powerAuthorization: powerAuthorization)
            let primaryTask = whisperUserRecognitionTask
            guard plan.hasFallback else {
                return primaryTask.map { STTEngineStartOutcome.started($0) }
                    ?? .rejected(whisperRecognitionMenuState.detailText)
            }
            return .started(chainedEngineTask(after: primaryTask))
        }
    }

    /// A task that finishes when the primary run and the automatic fallback it
    /// started are both finished.
    private func chainedEngineTask(
        after primaryTask: Task<Void, Never>?
    ) -> Task<Void, Never> {
        Task { @MainActor [weak self] in
            await primaryTask?.value
            // The fallback begins inside `finishWhisperRecognitionRequest`,
            // while the failing run is still current, so a fallback task has
            // replaced `whisperUserRecognitionTask` before the primary task's
            // value returns.
            guard let self,
                  self.sttEngineFallbackStarted,
                  let fallbackTask = self.whisperUserRecognitionTask
            else { return }
            await fallbackTask.value
        }
    }

    // MARK: Automatic fallback

    /// Called once per failed run, from `finishWhisperRecognitionRequest`,
    /// before the request is cleared. Returning `true` means a fallback owns the
    /// run now, so the caller must keep the request alive and must not signal a
    /// nil canonical terminal.
    @discardableResult
    func applySTTEngineFallbackIfNeeded(failedRequestID: UUID) -> Bool {
        guard whisperRecognitionMenuState.phase == .failed,
              let plan = sttEngineRunPlan,
              !sttEngineFallbackStarted,
              let failedEngine = sttEngineFailedEngine
        else { return false }
        guard case .switchEngine(let engine, let announcesFirst)
            = STTEngineRoutingPolicy.fallback(after: failedEngine, plan: plan)
        else { return false }
        sttEngineFallbackStarted = true
        let failedDetail = whisperRecognitionMenuState.detailText
        if announcesFirst {
            presentSTTEngineNotice(
                STTEngineNotice(
                    titleSource: AppUIStrings.sttEngineFallbackTitle,
                    messageSource: AppUIStrings.sttEngineFallbackMessage,
                    replacements: [
                        "{failed}": failedEngine.displayName,
                        "{engine}": engine.displayName
                    ]
                )
            )
        }
        logAutomation(
            "stt_engine_automatic_fallback",
            fields: [
                "preference": .string(plan.preference.rawValue),
                "failed_engine": .string(failedEngine.rawValue),
                "next_engine": .string(engine.rawValue),
                "announced": .bool(announcesFirst),
                "failed_detail": .string(failedDetail),
                "failed_request": .string(failedRequestID.uuidString),
                "status": .string("switching")
            ]
        )
        switch engine {
        case .whisper:
            startWhisperRecognition()
        case .deepgram:
            startDeepgramRecognition()
        }
        // A fallback that could not even start must not leave the combined run
        // waiting on a canonical terminal that will never arrive.
        guard let nextRequestID = whisperRecognitionRequestID,
              nextRequestID != failedRequestID else {
            finishSTTEngineRunWithoutContinuation(reason: "fallback_start_rejected")
            return true
        }
        return true
    }

    /// The engine whose failure just ended the current run.
    var sttEngineFailedEngine: STTEngineRoute? {
        guard let plan = sttEngineRunPlan else { return nil }
        return sttEngineFallbackStarted ? plan.fallback : plan.primary
    }

    /// Ends a run that has no usable continuation (the send confirmation was
    /// declined, or the fallback could not start) so the combined stage sees a
    /// real terminal state instead of waiting forever.
    func finishSTTEngineRunWithoutContinuation(reason: String) {
        let requestID = whisperRecognitionRequestID
        signalCombinedAutoCaptionMenuCanonicalTerminal(requestID: nil)
        whisperRecognitionRequestID = nil
        whisperUserRecognitionTask = nil
        sttEngineFallbackStarted = false
        sttEngineRunPlan = nil
        logAutomation(
            "stt_engine_run_ended",
            fields: [
                "reason": .string(reason),
                "request_present": .bool(requestID != nil),
                "status": .string("failed")
            ]
        )
    }

    // MARK: Send confirmation

    /// Asks for the per-send confirmation and waits for the answer. The caller
    /// runs on the main actor; ContentView presents the dialog.
    func requestSTTEngineSendConsent(
        _ request: STTEngineConsentRequest
    ) async -> Bool {
        await withCheckedContinuation { continuation in
            sttEngineConsentContinuation = continuation
            sttEngineConsentRequest = request
        }
    }

    func resolveSTTEngineSendConsent(_ approved: Bool) {
        sttEngineConsentRequest = nil
        let continuation = sttEngineConsentContinuation
        sttEngineConsentContinuation = nil
        continuation?.resume(returning: approved)
    }

    // MARK: Notices

    func presentSTTEngineNotice(_ notice: STTEngineNotice) {
        // The alert is the announcement; the footer stays free for the run's own
        // progress copy (the notice template carries {placeholders}).
        sttEngineNotice = notice
    }

    func dismissSTTEngineNotice() {
        sttEngineNotice = nil
    }
}

/// Result of asking the router to start a run, as the combined stage sees it.
nonisolated enum STTEngineStartOutcome: Sendable {
    case started(Task<Void, Never>?)
    case rejected(String)
}
