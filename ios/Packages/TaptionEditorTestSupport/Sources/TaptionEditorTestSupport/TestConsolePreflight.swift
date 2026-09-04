import Foundation

#if DEBUG

/// Permission / capacity preflight decisions for the Taption Tests console
/// (KPD-151 slice ⑧ + the owner goal "권한 이슈가 없도록" — no permission issues).
///
/// The console runs unattended: it must NEVER hang on a system prompt and must
/// NEVER report a run it could not honestly execute as green. This type is the
/// pure decision core — it takes already-sampled inputs (a Photos status enum,
/// free/required byte counts) and returns machine-readable rows the console
/// surfaces and the runner logs. All impure sampling (`PHPhotoLibrary`,
/// volume capacity) lives in `BetaDeviceTestConsoleRunner`; this stays
/// unit-testable in `TaptionTests`.
public nonisolated enum TestConsolePreflight {
    /// Photos authorization, mirrored from `PhotoLibraryAccessOutcome` so the
    /// decision core never imports Photos. `authorizationStatus` — not
    /// `requestAuthorization` — feeds this, so `.notDetermined` means "a prompt
    /// WOULD appear", which we skip rather than trigger.
    public enum PhotoAuthorization: String, Equatable, Sendable {
        case authorized
        case limited
        case denied
        case restricted
        case notDetermined
    }

    /// Outcome of a single preflight check. `.ready` lets the run start; every
    /// other case is a row the console shows verbatim and the runner records —
    /// never a silent hang or a silent skip.
    public enum Decision: Equatable, Sendable {
        case ready(reason: String)
        /// A prompt would appear; skip instead of hanging the unattended run.
        case wouldPromptSkipped(reason: String)
        /// A standing denial or a hard blocker (low storage); do not run.
        case blocked(reason: String)
        /// Informational only; does not stop the run.
        case note(reason: String)

        public var allowsRun: Bool {
            switch self {
            case .ready, .note:
                return true
            case .wouldPromptSkipped, .blocked:
                return false
            }
        }

        public var token: String {
            switch self {
            case .ready: return "ready"
            case .wouldPromptSkipped: return "would_prompt_skipped"
            case .blocked: return "blocked"
            case .note: return "note"
            }
        }

        public var reason: String {
            switch self {
            case .ready(let reason),
                 .wouldPromptSkipped(let reason),
                 .blocked(let reason),
                 .note(let reason):
                return reason
            }
        }
    }

    // MARK: - Photos

    /// Photos preflight. Only plans that actually reach the Photos library are
    /// guarded (none of the 15 current plans do — see `TestConsoleCatalog`).
    /// When a guarded plan meets `.notDetermined`, we record
    /// `would_prompt_skipped` instead of calling `requestAuthorization`, so an
    /// unattended run can never hang on the system dialog.
    public static func photosDecision(
        planUsesPhotos: Bool,
        status: PhotoAuthorization
    ) -> Decision {
        guard planUsesPhotos else {
            return .ready(reason: "photos_not_required")
        }
        switch status {
        case .authorized:
            return .ready(reason: "photos_authorized")
        case .limited:
            return .ready(reason: "photos_limited_sufficient")
        case .notDetermined:
            return .wouldPromptSkipped(reason: "photos_would_prompt_skipped")
        case .denied:
            return .blocked(reason: "photos_denied")
        case .restricted:
            return .blocked(reason: "photos_restricted")
        }
    }

    // MARK: - Storage

    /// Default free-space floor a run must clear before starting. The iPad
    /// rejected three installs in a row when the volume was near-full; a run
    /// that stages media / transcodes AV1 needs headroom, so the console
    /// blocks — with a row — rather than starting a run that dies on a write.
    public static let defaultRequiredFreeBytes: Int64 = 300 * 1024 * 1024

    /// Storage preflight. `availableBytes` comes from
    /// `volumeAvailableCapacityForImportantUsage`; a `nil` sample fails closed
    /// (blocked), because a run we cannot prove has room must not silently start.
    public static func storageDecision(
        availableBytes: Int64?,
        requiredBytes: Int64 = defaultRequiredFreeBytes
    ) -> Decision {
        guard let availableBytes else {
            return .blocked(reason: "storage_capacity_unknown")
        }
        if availableBytes >= requiredBytes {
            return .ready(reason: "storage_ok_\(availableBytes)_ge_\(requiredBytes)")
        }
        return .blocked(reason: "storage_low_\(availableBytes)_lt_\(requiredBytes)")
    }

    // MARK: - Device lock

    /// Device-lock preflight. A foregrounded app is by definition running on an
    /// unlocked device, so this is always a `.note`: the real lock handling
    /// lives in `Scripts/pull_taption_tests_runs.sh` (exit code 3), which
    /// refuses to pull from a locked iPad. Surfaced so the console shows the
    /// full permission picture rather than hiding it.
    public static func deviceLockNote(appIsForeground: Bool) -> Decision {
        appIsForeground
            ? .note(reason: "device_unlocked_app_foreground")
            : .note(reason: "app_backgrounded_lock_state_unknown")
    }

    // MARK: - Aggregate

    /// A named preflight row for the console/log.
    public struct Row: Equatable, Sendable, Identifiable {
        public let check: String
        public let decision: Decision
        public var id: String { check }

        public init(check: String, decision: Decision) {
            self.check = check
            self.decision = decision
        }
    }

    /// Full preflight report for one run. `allowsRun` is false as soon as any
    /// check blocks or would prompt, so the console shows the exact blocking
    /// row and records the run as not-started instead of hanging.
    public struct Report: Equatable, Sendable {
        public let rows: [Row]

        public var allowsRun: Bool { rows.allSatisfy { $0.decision.allowsRun } }

        /// The first non-passing row, for the console's headline reason.
        public var blockingRow: Row? {
            rows.first { !$0.decision.allowsRun }
        }

        public init(rows: [Row]) {
            self.rows = rows
        }
    }

    /// Builds the standard three-check report (Photos, storage, lock) for a run.
    public static func report(
        planUsesPhotos: Bool,
        photoStatus: PhotoAuthorization,
        availableBytes: Int64?,
        requiredBytes: Int64 = defaultRequiredFreeBytes,
        appIsForeground: Bool
    ) -> Report {
        Report(rows: [
            Row(check: "photos", decision: photosDecision(
                planUsesPhotos: planUsesPhotos,
                status: photoStatus
            )),
            Row(check: "storage", decision: storageDecision(
                availableBytes: availableBytes,
                requiredBytes: requiredBytes
            )),
            Row(check: "device_lock", decision: deviceLockNote(
                appIsForeground: appIsForeground
            ))
        ])
    }
}
#endif
