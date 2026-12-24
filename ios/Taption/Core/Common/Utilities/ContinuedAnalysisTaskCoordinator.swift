import Foundation
import BackgroundTasks
#if os(iOS)
import UIKit
#endif

nonisolated enum ContinuedAnalysisComponent: String, CaseIterable, Hashable, Sendable {
    case captionQueue = "caption_queue"
    case autoCaption = "auto_caption"
    case vad = "vad"
    case videoCutAnalysis = "video_cut_analysis"
    case speakerDiarization = "speaker_diarization"
    case translation = "translation"
    case videoExport = "video_export"

    var displayTitle: String {
        displayTitle(using: .english)
    }

    func displayTitle(using localization: AppUILocalization) -> String {
        switch self {
        case .captionQueue:
            return localization.text(BatchCaptionQueueStrings.title)
        case .vad:
            return "VAD"
        case .videoCutAnalysis:
            return "Clip Analysis"
        case .autoCaption:
            return "Auto Caption"
        case .speakerDiarization:
            return "Speaker Recognition"
        case .translation:
            return localization.text(AppUIStrings.autoTranslationTitle)
        case .videoExport:
            return localization.text(AppUIStrings.videoExportContinuedTaskTitle)
        }
    }

    private var displayOrder: Int {
        switch self {
        case .captionQueue:
            return -1
        case .vad:
            return 0
        case .videoCutAnalysis:
            return 1
        case .autoCaption:
            return 2
        case .speakerDiarization:
            return 3
        case .translation:
            return 4
        case .videoExport:
            return 5
        }
    }

    static func joinedDisplayTitle(
        for components: Set<Self>,
        localization: AppUILocalization = .english
    ) -> String {
        components
            .sorted { $0.displayOrder < $1.displayOrder }
            .map { $0.displayTitle(using: localization) }
            .joined(separator: " + ")
    }
}

nonisolated enum ContinuedAnalysisExpirationDisposition: Equatable, Sendable {
    case preserveForegroundRuntime
    case cancelBackgroundRuntime

    static func resolve(applicationIsBackgrounded: Bool) -> Self {
        applicationIsBackgrounded ? .cancelBackgroundRuntime : .preserveForegroundRuntime
    }
}

/// Clip analysis keeps its progress across an expired legacy finite
/// background assertion: the app is about to be suspended, not killed, so the
/// run pauses and resumes on foreground. Other expirations still cancel.
nonisolated enum VideoCutAnalysisExpirationResponse: Equatable, Sendable {
    case pauseUntilForeground
    case cancel

    static func resolve(legacyBackgroundTimeExpired: Bool) -> Self {
        legacyBackgroundTimeExpired ? .pauseUntilForeground : .cancel
    }
}

nonisolated struct ContinuedAnalysisTaskLease: Hashable, Sendable {
    fileprivate let ownerID: UUID
    let components: Set<ContinuedAnalysisComponent>
}

nonisolated enum ContinuedAnalysisTaskTerminalOutcome: Equatable, Sendable {
    case succeeded
    case failed
    case unknown

    var reportsSuccess: Bool {
        self != .failed
    }

    var shouldPublishCompletedProgress: Bool {
        self == .succeeded
    }

    static func resolve(knownSuccess: Bool?) -> Self {
        guard let knownSuccess else { return .unknown }
        return knownSuccess ? .succeeded : .failed
    }
}

private struct ContinuedAnalysisTaskTerminalRecord {
    let outcome: ContinuedAnalysisTaskTerminalOutcome
    let displayTitle: String
}

@MainActor
final class ContinuedAnalysisTaskCoordinator {
    static let shared = ContinuedAnalysisTaskCoordinator()
    static let permittedIdentifier = "com.taption.studio.combined-analysis.*"
    private static let submittedIdentifierPrefix = "com.taption.studio.combined-analysis"

    private var sessionIdentifier: String?
    private var pendingComponents: Set<ContinuedAnalysisComponent> = []
    private var progressByOwnerByComponent:
        [ContinuedAnalysisComponent: [UUID: Double]] = [:]
    private var componentFailures: Set<ContinuedAnalysisComponent> = []
    private var terminalRecordsByIdentifier: [String: ContinuedAnalysisTaskTerminalRecord] = [:]
    private var terminalRecordOrder: [String] = []
    private var localization = AppUILocalization.english
    private(set) var hasExpiredBackgroundContinuation = false
    /// Set when the legacy `beginBackgroundTask` assertion expired. Unlike a
    /// continued-processing expiration, clip analysis then pauses (keeps its
    /// progress, resumes on foreground) instead of being cancelled. Survives
    /// the session teardown so the observer can read it; a new session resets.
    private(set) var hasExpiredLegacyBackgroundTime = false
    /// Set when a continued-processing task expired while the app was still
    /// foreground/inactive (`preserveForegroundRuntime`). Never poisons
    /// `hasExpiredBackgroundContinuation`; instead triggers renewal on active
    /// return and ensures a fallback background assertion covers transition.
    private(set) var needsContinuationRenewal = false
    private var requestedGPU = false

    var allowsBackgroundGPU: Bool {
        #if os(iOS)
        if #available(iOS 26.0, *) { return requestedGPU && continuedTask != nil }
        #endif
        return false
    }

    #if os(iOS)
    /// Stored type stays deployment-target-safe; every downcast is guarded by
    /// the iOS 26 availability check that owns the continued-processing API.
    private var continuedTask: AnyObject?
    private var fallbackTaskIdentifier: UIBackgroundTaskIdentifier = .invalid
    #endif

    var isActive: Bool {
        sessionIdentifier != nil && !pendingComponents.isEmpty
    }

    /// Capture capability, request and attached-task state together at the
    /// decision point. A successful submit alone does not prove GPU admission.
    func logBackgroundGPUState(
        context: String,
        fields additionalFields: [String: AutomationLogValue] = [:]
    ) {
        var fields: [String: AutomationLogValue] = [
            "context": .string(context),
            "session_identifier": .string(sessionIdentifier ?? ""),
            "pending_components": .string(componentList(pendingComponents)),
            "owner_count": .string(String(Set(progressByOwnerByComponent.values.flatMap(\.keys)).count)),
            "session_active": .bool(isActive),
            "gpu_requested": .bool(requestedGPU),
            "background_gpu_allowed": .bool(allowsBackgroundGPU),
            "continuation_expired": .bool(hasExpiredBackgroundContinuation)
        ]
        #if os(iOS)
        fields["application_state"] = .string(String(describing: UIApplication.shared.applicationState))
        fields["fallback_active"] = .bool(fallbackTaskIdentifier != .invalid)
        #if !targetEnvironment(macCatalyst)
        if #available(iOS 26.0, *) {
            let resources = BGTaskScheduler.supportedResources
            let task = continuedTask as? BGContinuedProcessingTask
            fields["supported_resources_raw"] = .string(String(resources.rawValue))
            fields["gpu_supported"] = .bool(resources.contains(.gpu))
            fields["required_resources_raw"] = .string(String(
                requestedGPU ? BGContinuedProcessingTaskRequest.Resources.gpu.rawValue : 0
            ))
            fields["handler_attached"] = .bool(task != nil)
            fields["handler_identifier"] = .string(task?.identifier ?? "")
        }
        #endif
        #endif
        fields.merge(additionalFields, uniquingKeysWith: { current, _ in current })
        AutomationLogger.shared.log("continued_analysis_gpu_state", fields: fields)
    }

    @discardableResult
    func begin(
        components: Set<ContinuedAnalysisComponent>,
        requiresGPU: Bool = false
    ) -> ContinuedAnalysisTaskLease {
        let normalized = components.isEmpty ? Set([ContinuedAnalysisComponent.autoCaption]) : components
        let lease = ContinuedAnalysisTaskLease(ownerID: UUID(), components: normalized)
        if isActive {
            componentFailures.subtract(normalized.filter { !pendingComponents.contains($0) })
            pendingComponents.formUnion(normalized)
            for component in normalized {
                progressByOwnerByComponent[component, default: [:]][lease.ownerID] = 0
            }
            if requiresGPU && !requestedGPU {
                #if os(iOS) && !targetEnvironment(macCatalyst)
                if #available(iOS 26.0, *),
                   UIApplication.shared.applicationState != .background,
                   BGTaskScheduler.supportedResources.contains(.gpu) {
                    needsContinuationRenewal = true
                    renewContinuedProcessingTaskIfNeeded(upgradeToGPU: true)
                }
                #endif
            }
            logBackgroundGPUState(context: "session_reused", fields: [
                "operation_requires_gpu": .bool(requiresGPU)
            ])
            publishProgress()
            return lease
        }

        pendingComponents = normalized
        progressByOwnerByComponent = Dictionary(
            uniqueKeysWithValues: normalized.map { ($0, [lease.ownerID: 0]) }
        )
        componentFailures = []
        hasExpiredBackgroundContinuation = false
        hasExpiredLegacyBackgroundTime = false
        needsContinuationRenewal = false
        let identifier = "\(Self.submittedIdentifierPrefix).\(UUID().uuidString.lowercased())"
        sessionIdentifier = identifier
        AdaptiveResourceGovernor.shared.noteContinuedProcessingActive(true)
        let displayTitle = ContinuedAnalysisComponent.joinedDisplayTitle(
            for: normalized,
            localization: localization
        )

        #if os(iOS)
        // Mac Catalyst has no continued processing task: it uses the plain
        // background task below, and a Mac app keeps running in the background.
        #if !targetEnvironment(macCatalyst)
        if #available(iOS 26.0, *) {
            // The plist permits the wildcard prefix, while BackgroundTasks
            // requires the handler and request to share this job's unique
            // concrete identifier. Continued-processing handlers are allowed
            // to register after application launch.
            let didRegister = BGTaskScheduler.shared.register(
                forTaskWithIdentifier: identifier,
                using: nil
            ) { task in
                Task { @MainActor in
                    ContinuedAnalysisTaskCoordinator.shared.attach(task)
                }
            }
            AutomationLogger.shared.log(
                "continued_analysis_handler_registered",
                fields: [
                    "identifier": .string(identifier),
                    "permitted_identifier": .string(Self.permittedIdentifier),
                    "registered": .bool(didRegister),
                    "status": .string(didRegister ? "ok" : "failed")
                ]
            )
            guard didRegister else {
                beginFallbackBackgroundTask(identifier: identifier)
                return lease
            }
            let request = BGContinuedProcessingTaskRequest(
                identifier: identifier,
                title: displayTitle,
                subtitle: "Preparing analysis"
            )
            // App work starts immediately. Never leave a detached queued
            // system task that can outlive a successful foreground run and
            // later report that completed work as failed.
            request.strategy = .fail
            let supportedResources = BGTaskScheduler.supportedResources
            requestedGPU = requiresGPU && supportedResources.contains(.gpu)
            request.requiredResources = requestedGPU ? .gpu : []
            logBackgroundGPUState(context: "request_prepared", fields: [
                "operation_requires_gpu": .bool(requiresGPU),
                "request_supported_resources_raw": .string(String(supportedResources.rawValue))
            ])
            do {
                try BGTaskScheduler.shared.submit(request)
                logSubmission(
                    identifier: identifier,
                    route: "continued_processing",
                    status: "submitted"
                )
                return lease
            } catch {
                logSubmission(
                    identifier: identifier,
                    route: "continued_processing",
                    status: "fallback",
                    error: error
                )
            }
        }
        #endif
        beginFallbackBackgroundTask(identifier: identifier)
        #endif
        return lease
    }

    func updateLocalization(_ localization: AppUILocalization) {
        self.localization = localization
        if isActive {
            publishProgress()
        }
    }

    func update(
        _ component: ContinuedAnalysisComponent,
        progress: Double,
        lease: ContinuedAnalysisTaskLease
    ) {
        guard lease.components.contains(component),
              let current = progressByOwnerByComponent[component]?[lease.ownerID] else {
            return
        }
        progressByOwnerByComponent[component]?[lease.ownerID] = min(
            1,
            max(current, progress)
        )
        publishProgress()
    }

    func finish(
        _ component: ContinuedAnalysisComponent,
        success: Bool,
        lease: ContinuedAnalysisTaskLease
    ) {
        guard lease.components.contains(component),
              progressByOwnerByComponent[component]?[lease.ownerID] != nil else {
            return
        }
        let terminalDisplayTitle = activeDisplayTitle
        progressByOwnerByComponent[component]?[lease.ownerID] = nil
        if !success {
            componentFailures.insert(component)
        }
        if progressByOwnerByComponent[component]?.isEmpty != false {
            progressByOwnerByComponent[component] = nil
            pendingComponents.remove(component)
        }
        if pendingComponents.isEmpty {
            completeSession(
                success: componentFailures.isEmpty,
                displayTitle: terminalDisplayTitle
            )
        } else {
            publishProgress()
        }
    }

    #if os(iOS)
    #if !targetEnvironment(macCatalyst)
    @available(iOS 26.0, *)
    private func attach(_ task: BGTask) {
        guard let task = task as? BGContinuedProcessingTask else {
            task.setTaskCompleted(success: false)
            return
        }
        guard sessionIdentifier == task.identifier, isActive else {
            let terminalRecord = terminalRecordsByIdentifier[task.identifier]
            let outcome = terminalRecord?.outcome ?? .unknown
            AutomationLogger.shared.log(
                "continued_analysis_stale_task_ignored",
                fields: [
                    "identifier": .string(task.identifier),
                    "active_identifier": .string(sessionIdentifier ?? ""),
                    "status": .string("completed_without_attachment"),
                    "terminal_outcome": .string(String(describing: outcome))
                ]
            )
            if outcome.shouldPublishCompletedProgress {
                task.progress.totalUnitCount = 1_000
                task.progress.completedUnitCount = task.progress.totalUnitCount
                task.updateTitle(
                    terminalRecord?.displayTitle ?? "Analysis",
                    subtitle: "100% complete"
                )
            }
            task.setTaskCompleted(success: outcome.reportsSuccess)
            return
        }
        continuedTask = task
        task.progress.totalUnitCount = 1_000
        task.expirationHandler = {
            Task { @MainActor in
                let coordinator = ContinuedAnalysisTaskCoordinator.shared
                guard coordinator.sessionIdentifier == task.identifier,
                      coordinator.continuedTask === task else {
                    AutomationLogger.shared.log(
                        "continued_analysis_stale_expiration_ignored",
                        fields: [
                            "identifier": .string(task.identifier),
                            "active_identifier": .string(coordinator.sessionIdentifier ?? ""),
                            "status": .string("ignored")
                        ]
                    )
                    task.setTaskCompleted(success: true)
                    return
                }
                let applicationState = UIApplication.shared.applicationState
                let disposition = ContinuedAnalysisExpirationDisposition.resolve(
                    applicationIsBackgrounded: applicationState == .background
                )
                let expiredDuringForeground = disposition == .preserveForegroundRuntime
                let hasActiveFallback = coordinator.fallbackTaskIdentifier != .invalid
                AutomationLogger.shared.log(
                    "continued_analysis_expired",
                    fields: [
                        "identifier": .string(task.identifier),
                        "pending_components": .string(
                            coordinator.componentList(coordinator.pendingComponents)
                        ),
                        "application_state": .string(String(describing: applicationState)),
                        "runtime_disposition": .string(
                            expiredDuringForeground
                                ? "preserve_foreground_runtime"
                                : (hasActiveFallback
                                    ? "fallback_assertion_covering"
                                    : "cancel_background_runtime")
                        ),
                        "status": .string("expired")
                    ]
                )
                coordinator.continuedTask = nil
                guard !expiredDuringForeground else {
                    // Never poison `hasExpiredBackgroundContinuation` when the
                    // OS expires a task while the app is active/inactive.
                    coordinator.needsContinuationRenewal = true
                    task.setTaskCompleted(success: false)
                    if applicationState == .active {
                        coordinator.renewContinuedProcessingTaskIfNeeded()
                    } else {
                        coordinator.beginFallbackBackgroundTask(identifier: task.identifier)
                    }
                    return
                }
                // In background, let a live or freshly acquired finite assertion
                // finish the current work before signalling terminal expiration.
                if !hasActiveFallback {
                    coordinator.beginFallbackBackgroundTask(identifier: task.identifier)
                }
                if coordinator.fallbackTaskIdentifier != .invalid {
                    coordinator.needsContinuationRenewal = true
                    task.setTaskCompleted(success: false)
                    return
                }
                coordinator.hasExpiredBackgroundContinuation = true
                task.setTaskCompleted(success: false)
                NotificationCenter.default.post(name: .taptionContinuedAnalysisExpired, object: self)
                coordinator.completeSession(success: false)
            }
        }
        publishProgress()
        AutomationLogger.shared.log(
            "continued_analysis_started",
            fields: [
                "identifier": .string(task.identifier),
                "components": .string(componentList(pendingComponents)),
                "route": .string("continued_processing"),
                "status": .string("running")
            ]
        )
        logBackgroundGPUState(context: "handler_attached")
    }
    #endif

    private func beginFallbackBackgroundTask(identifier: String) {
        guard fallbackTaskIdentifier == .invalid else { return }
        fallbackTaskIdentifier = UIApplication.shared.beginBackgroundTask(
            withName: "FINALiER \(activeDisplayTitle)"
        ) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                let applicationState = UIApplication.shared.applicationState
                let disposition = ContinuedAnalysisExpirationDisposition.resolve(
                    applicationIsBackgrounded: applicationState == .background
                )
                self.hasExpiredLegacyBackgroundTime = true
                let hasContinuedTask = self.continuedTask != nil
                AutomationLogger.shared.log(
                    "continued_analysis_expired",
                    fields: [
                        "identifier": .string(identifier),
                        "pending_components": .string(self.componentList(self.pendingComponents)),
                        "route": .string("legacy_finite_background_time"),
                        "application_state": .string(String(describing: applicationState)),
                        "runtime_disposition": .string(
                            disposition == .cancelBackgroundRuntime
                                ? (hasContinuedTask
                                    ? "continued_task_covering"
                                    : "cancel_background_runtime")
                                : "preserve_foreground_runtime"
                        ),
                        "status": .string("expired")
                    ]
                )
                if self.fallbackTaskIdentifier != .invalid {
                    UIApplication.shared.endBackgroundTask(self.fallbackTaskIdentifier)
                    self.fallbackTaskIdentifier = .invalid
                }
                guard disposition == .cancelBackgroundRuntime else {
                    self.needsContinuationRenewal = true
                    return
                }
                guard !hasContinuedTask else {
                    return
                }
                self.hasExpiredBackgroundContinuation = true
                NotificationCenter.default.post(name: .taptionContinuedAnalysisExpired, object: self)
                self.completeSession(success: false)
            }
        }
        logSubmission(
            identifier: identifier,
            route: "legacy_finite_background_time",
            status: fallbackTaskIdentifier == .invalid ? "unavailable" : "submitted"
        )
    }
    #endif

    func cancelSessionAfterExpiredBackgroundContinuation() {
        guard hasExpiredBackgroundContinuation, sessionIdentifier != nil else { return }
        completeSession(success: false)
    }

    /// Pure decision helper so unit tests can reproduce the exact iPad sequence
    /// (`inactive` -> task expired -> `active` -> `background`) without needing
    /// UIKit's real `BGTaskScheduler`.
    nonisolated static func shouldPoisonExpirationFlag(
        applicationIsBackgrounded: Bool,
        hasAlternativeProtection: Bool
    ) -> Bool {
        applicationIsBackgrounded && !hasAlternativeProtection
    }

    func handleScenePhaseChanged(isActive: Bool, isBackground: Bool) {
        if isActive {
            hasExpiredBackgroundContinuation = false
            #if os(iOS)
            if isActiveSessionNeedingRenewal {
                renewContinuedProcessingTaskIfNeeded()
            }
            #endif
            return
        }
        guard self.isActive else { return }
        #if os(iOS)
        // Synchronously acquire finite background assertion during inactive/
        // background transitions so iOS cannot suspend the process before a
        // continued-processing handler attaches or after an earlier expiry.
        if let identifier = sessionIdentifier {
            beginFallbackBackgroundTask(identifier: identifier)
        }
        #if !targetEnvironment(macCatalyst)
        if !isBackground && isActiveSessionNeedingRenewal {
            renewContinuedProcessingTaskIfNeeded()
        }
        #endif
        #endif
    }

    #if os(iOS)
    private var isActiveSessionNeedingRenewal: Bool {
        guard isActive else { return false }
        if needsContinuationRenewal { return true }
        #if !targetEnvironment(macCatalyst)
        if #available(iOS 26.0, *) {
            return continuedTask == nil
        }
        #endif
        return false
    }

    private func renewContinuedProcessingTaskIfNeeded(upgradeToGPU: Bool = false) {
        guard isActive else { return }
        #if !targetEnvironment(macCatalyst)
        if #available(iOS 26.0, *) {
            let newIdentifier = "\(Self.submittedIdentifierPrefix).\(UUID().uuidString.lowercased())"
            let displayTitle = activeDisplayTitle
            let wantsGPU = (requestedGPU || upgradeToGPU)
                && BGTaskScheduler.supportedResources.contains(.gpu)
            let didRegister = BGTaskScheduler.shared.register(
                forTaskWithIdentifier: newIdentifier,
                using: nil
            ) { task in
                Task { @MainActor in
                    ContinuedAnalysisTaskCoordinator.shared.attach(task)
                }
            }
            guard didRegister else {
                beginFallbackBackgroundTask(identifier: newIdentifier)
                return
            }
            if let oldTask = continuedTask as? BGContinuedProcessingTask {
                oldTask.setTaskCompleted(success: true)
                continuedTask = nil
            }
            let previousIdentifier = sessionIdentifier
            sessionIdentifier = newIdentifier
            let renewalRequest = BGContinuedProcessingTaskRequest(
                identifier: newIdentifier,
                title: displayTitle,
                subtitle: "Resuming protection"
            )
            renewalRequest.strategy = .fail
            requestedGPU = wantsGPU
            renewalRequest.requiredResources = wantsGPU ? .gpu : []
            do {
                try BGTaskScheduler.shared.submit(renewalRequest)
                needsContinuationRenewal = false
                logSubmission(
                    identifier: newIdentifier,
                    route: "continued_processing_renewed",
                    status: "submitted"
                )
            } catch {
                if let previousIdentifier {
                    sessionIdentifier = previousIdentifier
                }
                beginFallbackBackgroundTask(identifier: newIdentifier)
                logSubmission(
                    identifier: newIdentifier,
                    route: "continued_processing_renewed",
                    status: "fallback",
                    error: error
                )
            }
        }
        #endif
    }
    #endif

    private func publishProgress() {
        let componentProgress: [Double] = progressByOwnerByComponent.values.compactMap {
            (ownerProgress: [UUID: Double]) -> Double? in
            guard !ownerProgress.isEmpty else { return nil }
            return ownerProgress.values.reduce(0, +) / Double(ownerProgress.count)
        }
        let fraction = componentProgress.isEmpty
            ? 1
            : componentProgress.reduce(0, +) / Double(componentProgress.count)
        #if os(iOS) && !targetEnvironment(macCatalyst)
        if #available(iOS 26.0, *),
           let continuedTask = continuedTask as? BGContinuedProcessingTask {
            continuedTask.progress.completedUnitCount = Int64((fraction * 1_000).rounded())
            continuedTask.updateTitle(
                activeDisplayTitle,
                subtitle: pendingComponents.isEmpty
                    ? "Finishing"
                    : "\(Int((fraction * 100).rounded()))% complete"
            )
        }
        #endif
        AutomationLogger.shared.log(
            "continued_analysis_progress",
            fields: [
                "progress_fraction": .double(fraction),
                "pending_components": .string(componentList(pendingComponents)),
                "display_title": .string(DiagnosticsUserContentMask.displayName(activeDisplayTitle)),
                "status": .string("running")
            ]
        )
    }

    private func completeSession(success: Bool, displayTitle: String? = nil) {
        guard sessionIdentifier != nil else { return }
        let identifier = sessionIdentifier ?? ""
        let terminalTitle = displayTitle ?? activeDisplayTitle
        let outcome = ContinuedAnalysisTaskTerminalOutcome.resolve(knownSuccess: success)
        rememberTerminalRecord(
            identifier: identifier,
            record: ContinuedAnalysisTaskTerminalRecord(
                outcome: outcome,
                displayTitle: terminalTitle
            )
        )
        #if os(iOS)
        #if !targetEnvironment(macCatalyst)
        if #available(iOS 26.0, *),
           let continuedTask = continuedTask as? BGContinuedProcessingTask {
            if outcome.shouldPublishCompletedProgress {
                continuedTask.progress.totalUnitCount = 1_000
                continuedTask.progress.completedUnitCount = continuedTask.progress.totalUnitCount
                continuedTask.updateTitle(terminalTitle, subtitle: "100% complete")
            }
            continuedTask.setTaskCompleted(success: outcome.reportsSuccess)
            self.continuedTask = nil
        }
        #endif
        if fallbackTaskIdentifier != .invalid {
            UIApplication.shared.endBackgroundTask(fallbackTaskIdentifier)
            fallbackTaskIdentifier = .invalid
        }
        #endif
        AutomationLogger.shared.log(
            "continued_analysis_completed",
            fields: [
                "identifier": .string(identifier),
                "failed_components": .string(componentList(componentFailures)),
                "status": .string(success ? "ok" : "failed")
            ]
        )
        sessionIdentifier = nil
        requestedGPU = false
        pendingComponents = []
        progressByOwnerByComponent = [:]
        componentFailures = []
        hasExpiredBackgroundContinuation = false
        needsContinuationRenewal = false
        AdaptiveResourceGovernor.shared.noteContinuedProcessingActive(false)
    }

    private func rememberTerminalRecord(
        identifier: String,
        record: ContinuedAnalysisTaskTerminalRecord
    ) {
        terminalRecordsByIdentifier[identifier] = record
        terminalRecordOrder.removeAll { $0 == identifier }
        terminalRecordOrder.append(identifier)
        while terminalRecordOrder.count > 8 {
            terminalRecordsByIdentifier[terminalRecordOrder.removeFirst()] = nil
        }
    }

    private func logSubmission(
        identifier: String,
        route: String,
        status: String,
        error: Error? = nil
    ) {
        var fields: [String: AutomationLogValue] = [
            "identifier": .string(identifier),
            "components": .string(componentList(pendingComponents)),
            "display_title": .string(DiagnosticsUserContentMask.displayName(activeDisplayTitle)),
            "route": .string(route),
            "status": .string(status)
        ]
        if let error {
            fields["error"] = .string(String(describing: error))
        }
        AutomationLogger.shared.log("continued_analysis_submitted", fields: fields)
        logBackgroundGPUState(context: "request_submission", fields: [
            "submission_route": .string(route),
            "submission_status": .string(status)
        ])
    }

    private func componentList(_ components: Set<ContinuedAnalysisComponent>) -> String {
        components.map(\.rawValue).sorted().joined(separator: ",")
    }

    private var activeDisplayTitle: String {
        let title = ContinuedAnalysisComponent.joinedDisplayTitle(
            for: pendingComponents,
            localization: localization
        )
        return title.isEmpty ? "Analysis" : title
    }
}

extension Notification.Name {
    static let taptionContinuedAnalysisExpired = Notification.Name("TaptionContinuedAnalysisExpired")
}
