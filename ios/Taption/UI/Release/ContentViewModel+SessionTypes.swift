import AVFoundation
import Foundation
import TaptionCoreEngine
import TaptionCutAnalysisKit

extension ContentViewModel {
    enum SRTSaveAction: String {
        case save
        case saveAs
    }

    enum SRTSavePurpose {
        case regular
        case finalCutProjectSidecar
    }


    enum ImportPickerMode {
        case files
        case project
        case companionFolder
        case lumaProject
    }

    enum SubtitleAutosaveTrigger: String {
        case debounce
        case background
        case exitSession = "exit_session"
        case editModeExit = "edit_mode_exit"
        case explicitSave = "explicit_save"
        case importReplace = "import_replace"
    }

    enum WaveformSpeechRegionReloadReason {
        case mediaOpen
        case settingsChange
        case recognitionPreflight
    }

    struct PendingCompanionFolderImport: Equatable {
        let subtitleURL: URL
        let bridgeURL: URL
    }

    struct CompanionImportSession {
        private(set) var pendingImport: PendingCompanionFolderImport?
        private(set) var pickerRequestID = UUID()

        var companionAccessInitialDirectoryURL: URL? {
            pendingImport?.bridgeURL.deletingLastPathComponent().standardizedFileURL
        }

        mutating func requestFolderAccess(for pendingImport: PendingCompanionFolderImport) {
            self.pendingImport = pendingImport
        }

        mutating func beginPickerRequest(_ requestID: UUID) {
            pickerRequestID = requestID
        }

        mutating func invalidatePickerRequest() {
            pickerRequestID = UUID()
        }

        mutating func clear() {
            pendingImport = nil
            invalidatePickerRequest()
        }
    }

    struct WaveformSpeechRegionLoadSession {
        private(set) var requestID = UUID()
        private(set) var loadTask: Task<WaveformSpeechRegionLoadResult, Never>?
        /// The request-qualified task that includes applying the loader result
        /// to the published speech-region state. Awaiting `loadTask` alone is
        /// too early for a stage handoff because its MainActor apply callback
        /// is scheduled separately.
        private(set) var terminalTask: Task<UUID?, Never>?
        private(set) var deferredStartTask: Task<Void, Never>?
        private(set) var continuedAnalysisLease: ContinuedAnalysisTaskLease?

        mutating func beginRequest() -> UUID {
            cancel(resetRequestID: false)
            let nextRequestID = UUID()
            requestID = nextRequestID
            return nextRequestID
        }

        func matches(_ candidate: UUID) -> Bool {
            requestID == candidate
        }

        mutating func replaceLoadTask(_ task: Task<WaveformSpeechRegionLoadResult, Never>) {
            loadTask = task
        }

        mutating func replaceTerminalTask(_ task: Task<UUID?, Never>?) {
            terminalTask?.cancel()
            terminalTask = task
        }

        mutating func replaceDeferredStartTask(_ task: Task<Void, Never>?) {
            deferredStartTask?.cancel()
            deferredStartTask = task
        }

        mutating func clearDeferredStartTaskReference() {
            deferredStartTask = nil
        }

        mutating func replaceContinuedAnalysisLease(
            _ lease: ContinuedAnalysisTaskLease?
        ) {
            continuedAnalysisLease = lease
        }

        mutating func finishRequest(_ completedRequestID: UUID) -> Bool {
            guard requestID == completedRequestID else { return false }
            loadTask = nil
            terminalTask = nil
            return true
        }

        mutating func cancel(resetRequestID: Bool) {
            deferredStartTask?.cancel()
            deferredStartTask = nil
            loadTask?.cancel()
            loadTask = nil
            terminalTask?.cancel()
            terminalTask = nil
            if resetRequestID {
                requestID = UUID()
            }
        }
    }

    /// Owns one asynchronous project-open generation. Cancellation is only a
    /// resource hint; `requestID` is the authority that prevents a loader which
    /// ignores cancellation from publishing into a newer document.
    struct ProjectOpenLoadSession {
        private(set) var requestID: UUID?
        private(set) var task: Task<Void, Never>?

        mutating func beginRequest() -> UUID {
            cancel()
            let nextRequestID = UUID()
            requestID = nextRequestID
            return nextRequestID
        }

        func matches(_ candidate: UUID) -> Bool {
            requestID == candidate
        }

        mutating func install(_ task: Task<Void, Never>, for requestID: UUID) {
            guard matches(requestID) else {
                task.cancel()
                return
            }
            self.task = task
        }

        /// Claims the accepted completion before applying it on the main actor.
        /// A later request can therefore never be cleared by an older callback.
        mutating func finishRequest(_ completedRequestID: UUID) -> Bool {
            guard matches(completedRequestID) else { return false }
            requestID = nil
            task = nil
            return true
        }

        mutating func cancel() {
            requestID = nil
            task?.cancel()
            task = nil
        }
    }

    struct MediaLoadSessionContext {
        let metadataRequestID: UUID
        let waveformRequestID: UUID
        let speechRegionRequestID: UUID?
    }

    struct LoadedMediaRuntimeOverrides {
        let exportSource: BurnedSubtitleVideoExportSource?
        let waveformSourceID: String?
        let waveformCacheKey: String?

        var prefersPlayerAssetWaveformReload: Bool {
            guard let waveformSourceID else { return false }
            return !waveformSourceID.isEmpty
        }
    }

    struct ProjectOpenTimingTrace {
        let traceID: String
        let entryID: String
        let projectPath: String
        let displayName: String
        let sourceKind: String
        let surface: String
        let createdUptime: TimeInterval
        var didLogBrowserDismissStarted = false
        var didLogShellInteractive = false
        var didLogSubtitlesFirstPainted = false
        var didLogMediaAttachStarted = false
        var didLogMediaAttachReady = false
        var didLogWaveformDeferredStarted = false
        var didLogOpenComplete = false
    }

    struct ProjectOpenTraceContext {
        let traceID: String
        let entryID: String
        let projectPath: String
        let displayName: String
        let sourceKind: String
        let surface: String

        init(trace: ProjectOpenTimingTrace) {
            traceID = trace.traceID
            entryID = trace.entryID
            projectPath = trace.projectPath
            displayName = trace.displayName
            sourceKind = trace.sourceKind
            surface = trace.surface
        }
    }

    enum NLELoadedMediaTimelineSource: Equatable {
        case file(URL)
        case photoLibrary(String)
    }

    struct PendingNLETimelineMediaOpen {
        let requestID: UUID
        let source: NLELoadedMediaTimelineSource
        let sourceName: String
        let runtimeAsset: AVAsset?
    }

    struct NLEMultisourceCompositionInFlightRequest {
        let generation: Int
        let cacheKey: String
        let reason: String
        var targetFrame: Int
        var preservesExistingSpeechRanges: Bool
        var preservesExistingWaveform: Bool
        var defersWaveformUntilPlayerReady: Bool
        var startsPlaybackWhenReady: Bool
        var preservingSelectionForEditingOnPlaybackStart: Bool
        var projectOpenTraceContext: ProjectOpenTraceContext?
    }

    struct NLEBatchMediaOpenDraft {
        let source: NLELoadedMediaTimelineSource
        let displayName: String
        let metadata: VideoFileMetadata
        let runtimeAsset: AVAsset
    }


}
