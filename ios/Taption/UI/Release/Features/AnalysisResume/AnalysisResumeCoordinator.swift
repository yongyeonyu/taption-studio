import Combine
import Foundation

/// Owns cold-relaunch recovery banner presentation and in-process background
/// pause/auto-resume state outside `ContentViewModel` (`BGRESM1224`, `A1`).
@MainActor
final class AnalysisResumeCoordinator: ObservableObject {
    @Published private(set) var pendingRecoveryCheckpoint: AnalysisResumeCheckpoint?
    @Published private(set) var isAutoResumePendingOnForeground = false

    /// In-process pause snapshot preserved across `background -> active` so
    /// returning to the app resumes immediately from `-5 segments` without
    /// showing a confirmation banner.
    private(set) var inProcessPausedCheckpoint: AnalysisResumeCheckpoint?
    private(set) var activeResumeSubtitleStartTime: TimeInterval?
    private(set) var activeResumeCutStartFrame: Int?
    private(set) var activeResumeVADStartTime: TimeInterval?
    private(set) var activeResumeSpeakerStartTime: TimeInterval?
    private(set) var activeResumeCloudConsentFingerprint: String?
    private(set) var pendingDeferredCutSubtitleAlignment = false
    /// Records concurrent cut completion even while `.autoCaption` is still
    /// running so an interruption in `.autoCaption` never loses completed cuts.
    private(set) var concurrentCutAnalysisCompletedInRun = false

    private let store: AnalysisResumeCheckpointStore

    init(store: AnalysisResumeCheckpointStore = .shared) {
        self.store = store
    }

    func markConcurrentCutAnalysisCompleted() {
        concurrentCutAnalysisCompletedInRun = true
        pendingDeferredCutSubtitleAlignment = true
    }

    func clearDeferredCutSubtitleAlignment() {
        pendingDeferredCutSubtitleAlignment = false
    }

    func resetRunTracking() {
        concurrentCutAnalysisCompletedInRun = false
        pendingDeferredCutSubtitleAlignment = false
        activeResumeSubtitleStartTime = nil
        activeResumeCutStartFrame = nil
        activeResumeVADStartTime = nil
        activeResumeSpeakerStartTime = nil
        activeResumeCloudConsentFingerprint = nil
    }

    func stageInProcessPause(checkpoint: AnalysisResumeCheckpoint) {
        inProcessPausedCheckpoint = checkpoint
        isAutoResumePendingOnForeground = true
        // Persist atomically too so if iOS Jetsams the suspended process, the
        // next cold launch still offers the 1-tap recovery banner.
        store.save(checkpoint)
        pendingRecoveryCheckpoint = nil
    }

    func savePeriodicCheckpoint(_ checkpoint: AnalysisResumeCheckpoint) {
        store.save(checkpoint)
    }

    func takeInProcessPausedCheckpoint() -> AnalysisResumeCheckpoint? {
        guard let checkpoint = inProcessPausedCheckpoint else { return nil }
        inProcessPausedCheckpoint = nil
        isAutoResumePendingOnForeground = false
        return checkpoint
    }

    func prepareResumeAnchors(from checkpoint: AnalysisResumeCheckpoint) {
        activeResumeSubtitleStartTime = checkpoint.subtitleRollbackTime > 0
            ? checkpoint.subtitleRollbackTime
            : nil
        activeResumeCutStartFrame = checkpoint.cutAnalysisRollbackAlignedFrame > 0
            ? checkpoint.cutAnalysisRollbackAlignedFrame
            : nil
        activeResumeVADStartTime = checkpoint.vadRollbackTime > 0
            ? checkpoint.vadRollbackTime
            : nil
        activeResumeSpeakerStartTime = checkpoint.speakerRollbackTime > 0
            ? checkpoint.speakerRollbackTime
            : nil
        if checkpoint.cloudConsentConfirmedForMedia {
            activeResumeCloudConsentFingerprint = checkpoint.mediaFingerprint
        }
        pendingDeferredCutSubtitleAlignment = checkpoint.pendingDeferredCutSubtitleAlignment
        if checkpoint.completedStages.contains(.cutAnalysis) {
            concurrentCutAnalysisCompletedInRun = true
        }
    }

    func consumeSubtitleResumeStartTime() -> TimeInterval? {
        defer { activeResumeSubtitleStartTime = nil }
        return activeResumeSubtitleStartTime
    }

    func consumeCutResumeStartFrame() -> Int? {
        defer { activeResumeCutStartFrame = nil }
        return activeResumeCutStartFrame
    }

    func consumeVADResumeStartTime() -> TimeInterval? {
        defer { activeResumeVADStartTime = nil }
        return activeResumeVADStartTime
    }

    func consumeSpeakerResumeStartTime() -> TimeInterval? {
        defer { activeResumeSpeakerStartTime = nil }
        return activeResumeSpeakerStartTime
    }

    func allowsAutoResumeCloudConsent(for fingerprint: String) -> Bool {
        activeResumeCloudConsentFingerprint == fingerprint
    }

    func recordConfirmedCloudConsent(for fingerprint: String) {
        activeResumeCloudConsentFingerprint = fingerprint
    }

    /// Cold-relaunch check when a project or direct video is opened.
    func inspectDiskCheckpoint(for fingerprint: String) {
        guard inProcessPausedCheckpoint == nil else {
            pendingRecoveryCheckpoint = nil
            return
        }
        pendingRecoveryCheckpoint = store.load(for: fingerprint)
    }

    func dismissRecoveryBanner(clearingCheckpoint: Bool = true) {
        if clearingCheckpoint, let pending = pendingRecoveryCheckpoint {
            store.clear(for: pending.mediaFingerprint)
        }
        pendingRecoveryCheckpoint = nil
    }

    func clearCheckpoint(for fingerprint: String) {
        inProcessPausedCheckpoint = nil
        isAutoResumePendingOnForeground = false
        if pendingRecoveryCheckpoint?.mediaFingerprint == fingerprint {
            pendingRecoveryCheckpoint = nil
        }
        store.clear(for: fingerprint)
    }

    func takeColdRecoveryCheckpoint() -> AnalysisResumeCheckpoint? {
        guard let checkpoint = pendingRecoveryCheckpoint else { return nil }
        pendingRecoveryCheckpoint = nil
        return checkpoint
    }
}

extension AnalysisResumeCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \AnalysisResumeCoordinator.pendingRecoveryCheckpoint,
            \AnalysisResumeCoordinator._pendingRecoveryCheckpoint,
            \AnalysisResumeCoordinator.isAutoResumePendingOnForeground,
            \AnalysisResumeCoordinator._isAutoResumePendingOnForeground
        ]
    }
}
