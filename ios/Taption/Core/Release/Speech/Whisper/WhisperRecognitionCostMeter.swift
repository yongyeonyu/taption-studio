import Foundation

/// One meter per progressive runtime job, independent of replayed UI snapshots.
/// Transcription wall time includes synchronous segment callbacks; packaging is
/// reported separately for attribution and must not be added to it.
nonisolated final class WhisperRecognitionCostMeter: @unchecked Sendable {
    enum Phase: String, CaseIterable, Sendable {
        case clipAudioPreparation = "clip_audio_preparation_sec"
        case languageDetection = "language_detection_sec"
        case windowExtraction = "window_extraction_sec"
        case transcription = "transcription_call_sec"
        case packaging = "packaging_sec"
        case checkpointWait = "checkpoint_wait_sec"
    }

    struct Snapshot: Equatable, Sendable {
        let wallSeconds: TimeInterval
        let phaseSeconds: [Phase: TimeInterval]
        let transcriptionCalls: Int
        let submittedAudioSeconds: TimeInterval
        let completedWindowCount: Int
    }

    private let lock = NSLock()
    private let jobID: UUID
    private let sourceDuration: TimeInterval
    private let startedAt: TimeInterval
    private var phaseSeconds: [Phase: TimeInterval] = [:]
    private var transcriptionCalls = 0
    private var submittedAudioSeconds: TimeInterval = 0
    private var completedWindowIDs: Set<UUID> = []
    private var didFinish = false

    init(jobID: UUID, sourceDuration: TimeInterval,
         startedAt: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        self.jobID = jobID
        self.sourceDuration = Self.validDuration(sourceDuration)
        self.startedAt = startedAt
    }

    func record(_ phase: Phase, elapsed: TimeInterval, inputAudioSeconds: TimeInterval = 0) {
        lock.lock()
        defer { lock.unlock() }
        guard !didFinish else { return }
        phaseSeconds[phase, default: 0] += Self.validDuration(elapsed)
        if phase == .transcription {
            transcriptionCalls += 1
            submittedAudioSeconds += Self.validDuration(inputAudioSeconds)
        }
    }

    func completeWindow(_ id: UUID) {
        lock.lock()
        defer { lock.unlock() }
        guard !didFinish else { return }
        completedWindowIDs.insert(id)
    }

    func checkpoint() async throws {
        let started = ProcessInfo.processInfo.systemUptime
        defer { record(.checkpointWait, elapsed: ProcessInfo.processInfo.systemUptime - started) }
        try await BackgroundAnalysisCheckpointPolicy.checkpoint()
    }

    func snapshot(at uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Snapshot {
        lock.lock()
        defer { lock.unlock() }
        return snapshotLocked(at: uptime)
    }

    func finish(status: String) {
        lock.lock()
        guard !didFinish else { lock.unlock(); return }
        didFinish = true
        let snapshot = snapshotLocked(at: ProcessInfo.processInfo.systemUptime)
        lock.unlock()
        var fields: [String: AutomationLogValue] = [
            "job_id": .string(jobID.uuidString),
            "status": .string(status),
            "cost_scope": .string("progressive_runtime_after_model_prepare"),
            "phase_times_additive": .bool(false),
            "runtime_wall_sec": .double(snapshot.wallSeconds),
            "source_duration_sec": .double(sourceDuration),
            "transcription_call_count": .int(snapshot.transcriptionCalls),
            "submitted_audio_sec_including_retries": .double(snapshot.submittedAudioSeconds),
            "completed_publish_window_count": .int(snapshot.completedWindowCount)
        ]
        for phase in Phase.allCases {
            fields[phase.rawValue] = .double(snapshot.phaseSeconds[phase, default: 0])
        }
        if sourceDuration > 0 {
            fields["runtime_wall_real_time_factor"] = .double(snapshot.wallSeconds / sourceDuration)
        }
        AutomationLogger.shared.log("whisper_runtime_cost_summary", fields: fields)
    }

    private func snapshotLocked(at uptime: TimeInterval) -> Snapshot {
        Snapshot(wallSeconds: Self.validDuration(uptime - startedAt),
                 phaseSeconds: phaseSeconds, transcriptionCalls: transcriptionCalls,
                 submittedAudioSeconds: submittedAudioSeconds,
                 completedWindowCount: completedWindowIDs.count)
    }

    private static func validDuration(_ value: TimeInterval) -> TimeInterval {
        value.isFinite && value > 0 ? value : 0
    }
}
