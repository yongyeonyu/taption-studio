import Foundation

nonisolated enum ExportRunState: String, Codable, CaseIterable, Sendable {
    case idle
    case preparing
    case adGate = "ad_gate"
    case exporting
    case cancelling
    case completed
    case failed
    case retryReady = "retry_ready"
}

nonisolated enum ExportFailureCategory: String, Codable, CaseIterable, Sendable {
    case validation
    case adUnavailable = "ad_unavailable"
    case rendererUnavailable = "renderer_unavailable"
    case renderingFailed = "rendering_failed"
    case outputValidationFailed = "output_validation_failed"
    case cancelled
}

nonisolated struct ExportFailure: Equatable, Codable, Sendable {
    let category: ExportFailureCategory
    let message: String
    let isRetryable: Bool
}

nonisolated struct ExportProgress: Equatable, Codable, Sendable {
    let currentFrame: Int
    let totalFrames: Int

    nonisolated init(currentFrame: Int = 0, totalFrames: Int) {
        let normalizedTotal = max(0, totalFrames)
        self.totalFrames = normalizedTotal
        self.currentFrame = min(max(0, currentFrame), normalizedTotal)
    }

    nonisolated var fraction: Double {
        guard totalFrames > 0 else { return 0 }
        return min(1, max(0, Double(currentFrame) / Double(totalFrames)))
    }

    nonisolated var isComplete: Bool {
        totalFrames > 0 && currentFrame >= totalFrames
    }

    nonisolated func updating(currentFrame newFrame: Int) -> ExportProgress {
        ExportProgress(currentFrame: newFrame, totalFrames: totalFrames)
    }
}

nonisolated struct ExportSessionRequest: Equatable, Codable, Sendable {
    let id: UUID
    let output: ExportOutputKind
    let totalFrames: Int
    let sourceFilenameTail: String?
    let outputFilenameTail: String?

    nonisolated init(
        id: UUID = UUID(),
        output: ExportOutputKind,
        totalFrames: Int,
        sourceURL: URL? = nil,
        outputURL: URL? = nil
    ) {
        self.id = id
        self.output = output
        self.totalFrames = max(0, totalFrames)
        self.sourceFilenameTail = sourceURL?.lastPathComponent
        self.outputFilenameTail = outputURL?.lastPathComponent
    }
}

nonisolated struct ExportAutomationEvent: Equatable, Sendable {
    let name: String
    let fields: [String: AutomationLogValue]
}

nonisolated struct ExportStateSnapshot: Equatable, Sendable {
    let request: ExportSessionRequest?
    let state: ExportRunState
    let attempt: Int
    let progress: ExportProgress
    let adRequest: AdMobAdapterRequest?
    let failure: ExportFailure?
    let completedOutputFilenameTail: String?

    nonisolated var canCancel: Bool {
        switch state {
        case .preparing, .adGate, .exporting:
            return true
        case .idle, .cancelling, .completed, .failed, .retryReady:
            return false
        }
    }

    nonisolated var canRetry: Bool {
        state == .retryReady && failure?.isRetryable == true && request != nil
    }

    nonisolated var canAdvertiseOutput: Bool {
        state == .completed && completedOutputFilenameTail?.isEmpty == false
    }
}

struct ExportStateModel: Equatable, Sendable {
    private(set) var snapshot: ExportStateSnapshot

    nonisolated init() {
        self.snapshot = ExportStateSnapshot(
            request: nil,
            state: .idle,
            attempt: 0,
            progress: ExportProgress(totalFrames: 0),
            adRequest: nil,
            failure: nil,
            completedOutputFilenameTail: nil
        )
    }

    nonisolated mutating func prepare(
        request: ExportSessionRequest,
        monetizationState: MonetizationState
    ) -> ExportAutomationEvent {
        let adRequest = ExportMonetizationPolicy.request(for: request.output, state: monetizationState)
        snapshot = ExportStateSnapshot(
            request: request,
            state: .preparing,
            attempt: max(1, snapshot.attempt + 1),
            progress: ExportProgress(totalFrames: request.totalFrames),
            adRequest: adRequest,
            failure: nil,
            completedOutputFilenameTail: nil
        )
        return stateChangedEvent(status: "preparing")
    }

    nonisolated mutating func finishPreparation() -> ExportAutomationEvent {
        guard let request = snapshot.request else {
            return fail(
                category: .validation,
                message: "Export request is missing.",
                retryable: false
            )
        }

        let nextState: ExportRunState = snapshot.adRequest?.shouldShowAd == true ? .adGate : .exporting
        snapshot = snapshot.replacing(state: nextState, progress: ExportProgress(totalFrames: request.totalFrames))
        return stateChangedEvent(status: nextState == .adGate ? "ad_gate_ready" : "exporting")
    }

    nonisolated mutating func completeAdGate(_ result: AdMobAdapterResult) -> ExportAutomationEvent {
        guard snapshot.state == .adGate else {
            return stateChangedEvent(status: "ignored")
        }
        guard result.adAllowedToContinue else {
            return fail(
                category: .adUnavailable,
                message: result.message,
                retryable: true
            )
        }

        snapshot = snapshot.replacing(state: .exporting)
        return stateChangedEvent(status: "exporting")
    }

    nonisolated mutating func updateProgress(currentFrame: Int) -> ExportAutomationEvent {
        guard snapshot.state == .exporting || snapshot.state == .cancelling else {
            return progressEvent(status: "ignored")
        }
        snapshot = snapshot.replacing(progress: snapshot.progress.updating(currentFrame: currentFrame))
        return progressEvent(status: "ok")
    }

    nonisolated mutating func requestCancel() -> ExportAutomationEvent {
        guard snapshot.canCancel else {
            return stateChangedEvent(status: "ignored")
        }
        snapshot = snapshot.replacing(state: .cancelling)
        return stateChangedEvent(status: "cancelling")
    }

    nonisolated mutating func finishCancelled() -> ExportAutomationEvent {
        let failure = ExportFailure(
            category: .cancelled,
            message: "Export cancelled.",
            isRetryable: true
        )
        snapshot = snapshot.replacing(
            state: .retryReady,
            failure: failure,
            clearCompletedOutputFilename: true,
            completedOutputFilenameTail: nil
        )
        return automationEvent(name: "export_cancelled", status: "cancelled")
    }

    nonisolated mutating func fail(
        category: ExportFailureCategory,
        message: String,
        retryable: Bool
    ) -> ExportAutomationEvent {
        let failure = ExportFailure(category: category, message: message, isRetryable: retryable)
        snapshot = snapshot.replacing(
            state: .failed,
            failure: failure,
            clearCompletedOutputFilename: true,
            completedOutputFilenameTail: nil
        )
        return automationEvent(name: "export_failed", status: "failed")
    }

    nonisolated mutating func markRetryReady() -> ExportAutomationEvent {
        guard snapshot.state == .failed, snapshot.failure?.isRetryable == true else {
            return stateChangedEvent(status: "ignored")
        }
        snapshot = snapshot.replacing(state: .retryReady)
        return stateChangedEvent(status: "retry_ready")
    }

    nonisolated mutating func retry(monetizationState: MonetizationState) -> ExportAutomationEvent {
        guard snapshot.canRetry, let request = snapshot.request else {
            return stateChangedEvent(status: "ignored")
        }
        return prepare(request: request, monetizationState: monetizationState)
    }

    nonisolated mutating func complete(outputURL: URL? = nil) -> ExportAutomationEvent {
        let completedTail = outputURL?.lastPathComponent ?? snapshot.request?.outputFilenameTail
        snapshot = snapshot.replacing(
            state: .completed,
            progress: ExportProgress(
                currentFrame: snapshot.progress.totalFrames,
                totalFrames: snapshot.progress.totalFrames
            ),
            clearFailure: true,
            completedOutputFilenameTail: completedTail
        )
        return automationEvent(name: "export_completed", status: "ok")
    }

    nonisolated mutating func reset() -> ExportAutomationEvent {
        snapshot = ExportStateModel().snapshot
        return stateChangedEvent(status: "idle")
    }

    nonisolated func stateChangedEvent(status: String = "ok") -> ExportAutomationEvent {
        automationEvent(name: "export_state_changed", status: status)
    }

    nonisolated func progressEvent(status: String = "ok") -> ExportAutomationEvent {
        automationEvent(name: "export_progress_updated", status: status)
    }

    private nonisolated func automationEvent(name: String, status: String) -> ExportAutomationEvent {
        var fields = baseFields(status: status)
        if let failure = snapshot.failure {
            fields["failure_category"] = .string(failure.category.rawValue)
            fields["retryable"] = .bool(failure.isRetryable)
        }
        if let output = snapshot.completedOutputFilenameTail, snapshot.canAdvertiseOutput {
            fields["output_filename"] = .string(output)
        }
        return ExportAutomationEvent(name: name, fields: fields)
    }

    private nonisolated func baseFields(status: String) -> [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [
            "state": .string(snapshot.state.rawValue),
            "attempt": .int(snapshot.attempt),
            "current_frame": .int(snapshot.progress.currentFrame),
            "total_frames": .int(snapshot.progress.totalFrames),
            "progress": .double(snapshot.progress.fraction),
            "status": .string(status)
        ]

        if let request = snapshot.request {
            fields["mode"] = .string(request.output.loggingMode)
            fields["output_kind"] = .string(request.output.rawValue)
            if let source = request.sourceFilenameTail {
                fields["source_filename"] = .string(source)
            }
        }
        if let adRequest = snapshot.adRequest {
            fields["ad_placement"] = .string(adRequest.placement.rawValue)
            fields["purchase_state"] = .string(adRequest.purchaseState)
            fields["ad_required"] = .bool(adRequest.shouldShowAd)
            fields["ad_format"] = .string(adRequest.format.rawValue)
            fields["required_watch_seconds"] = .int(adRequest.requiredWatchSeconds ?? 0)
        }

        return fields
    }
}

private extension ExportStateSnapshot {
    nonisolated func replacing(
        state: ExportRunState? = nil,
        progress: ExportProgress? = nil,
        failure: ExportFailure? = nil,
        clearFailure: Bool = false,
        clearCompletedOutputFilename: Bool = false,
        completedOutputFilenameTail: String? = nil
    ) -> ExportStateSnapshot {
        ExportStateSnapshot(
            request: request,
            state: state ?? self.state,
            attempt: attempt,
            progress: progress ?? self.progress,
            adRequest: adRequest,
            failure: clearFailure ? nil : (failure ?? self.failure),
            completedOutputFilenameTail: clearCompletedOutputFilename
                ? nil
                : (completedOutputFilenameTail ?? self.completedOutputFilenameTail)
        )
    }
}
