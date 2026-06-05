import AVFoundation
import CoreGraphics
import Foundation
import UniformTypeIdentifiers
import Testing
@testable import Taption

private final class AutomationEventRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [(String, [String: AutomationLogValue])] = []

    func append(_ event: String, fields: [String: AutomationLogValue]) {
        lock.lock()
        storage.append((event, fields))
        lock.unlock()
    }

    var events: [(String, [String: AutomationLogValue])] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

private final class RemoveAdsEntitlementRestoreProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let result: RemoveAdsStoreKitResult
    private var count = 0

    init(result: RemoveAdsStoreKitResult) {
        self.result = result
    }

    func restoreTask() -> Task<RemoveAdsStoreKitResult, Never> {
        lock.lock()
        count += 1
        let restoreResult = result
        lock.unlock()
        return Task { restoreResult }
    }

    var callCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

private final class RemoveAdsProductLoadProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let result: RemoveAdsStoreKitProductLoadResult
    private var count = 0

    init(result: RemoveAdsStoreKitProductLoadResult) {
        self.result = result
    }

    func loadTask() -> Task<RemoveAdsStoreKitProductLoadResult, Never> {
        lock.lock()
        count += 1
        let loadResult = result
        lock.unlock()
        return Task { loadResult }
    }

    var callCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

private final class RemoveAdsPurchaseProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let result: RemoveAdsStoreKitResult
    private var count = 0

    init(result: RemoveAdsStoreKitResult) {
        self.result = result
    }

    func purchaseTask() -> Task<RemoveAdsStoreKitResult, Never> {
        lock.lock()
        count += 1
        let purchaseResult = result
        lock.unlock()
        return Task { purchaseResult }
    }

    var callCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

private final class RemoveAdsTransactionUpdateProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: AsyncStream<RemoveAdsStoreKitResult>.Continuation?

    func stream() -> AsyncStream<RemoveAdsStoreKitResult> {
        AsyncStream { continuation in
            lock.lock()
            self.continuation = continuation
            lock.unlock()
        }
    }

    func yield(_ result: RemoveAdsStoreKitResult) {
        lock.lock()
        let continuation = continuation
        lock.unlock()
        continuation?.yield(result)
    }
}

private final class SuspendedAdMobAdServingProbe: AdMobAdServing, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<AdMobAdapterResult, Never>?
    private var pendingRequest: AdMobAdapterRequest?
    private var showCount = 0

    nonisolated func prepareAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        PlaceholderAdMobAdapter.immediateShowResult(for: request)
    }

    nonisolated func showAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        await withCheckedContinuation { continuation in
            lock.lock()
            showCount += 1
            pendingRequest = request
            self.continuation = continuation
            lock.unlock()
        }
    }

    nonisolated func completeShow() {
        lock.lock()
        let continuation = continuation
        let request = pendingRequest
        self.continuation = nil
        pendingRequest = nil
        lock.unlock()

        guard let continuation, let request else { return }
        continuation.resume(returning: PlaceholderAdMobAdapter.immediateShowResult(for: request))
    }

    nonisolated var showCallCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return showCount
    }
}

private struct ImmediateAdMobAdServingProbe: AdMobAdServing, Sendable {
    let showStatus: AdMobAdapterResultStatus
    let showMessage: String

    init(
        showStatus: AdMobAdapterResultStatus,
        showMessage: String = "Injected test result."
    ) {
        self.showStatus = showStatus
        self.showMessage = showMessage
    }

    nonisolated func prepareAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        let snapshot = await MainActor.run {
            (
                request.shouldShowAd,
                request.format,
                request.adUnit?.provider ?? .placeholder,
                request.placement,
                request.adUnit?.adUnitID ?? "",
                request.requiredWatchSeconds
            )
        }
        if !snapshot.0 || snapshot.1 == .none {
            return AdMobAdapterResult(
                status: .skipped,
                provider: snapshot.2,
                placement: snapshot.3,
                format: snapshot.1,
                adUnitID: snapshot.4,
                requiredWatchSeconds: snapshot.5,
                message: "Injected skipped result."
            )
        }
        return AdMobAdapterResult(
            status: .ready,
            provider: snapshot.2,
            placement: snapshot.3,
            format: snapshot.1,
            adUnitID: snapshot.4,
            requiredWatchSeconds: snapshot.5,
            message: "Injected ready result."
        )
    }

    nonisolated func showAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        let snapshot = await MainActor.run {
            (
                request.adUnit?.provider ?? .placeholder,
                request.placement,
                request.format,
                request.adUnit?.adUnitID ?? "",
                request.requiredWatchSeconds
            )
        }
        return AdMobAdapterResult(
            status: showStatus,
            provider: snapshot.0,
            placement: snapshot.1,
            format: snapshot.2,
            adUnitID: snapshot.3,
            requiredWatchSeconds: snapshot.4,
            message: showMessage
        )
    }
}

private final class SequencedAdMobAdServingProbe: AdMobAdServing, @unchecked Sendable {
    private let lock = NSLock()
    private var remainingStatuses: [AdMobAdapterResultStatus]
    private(set) var shownRequests: [AdMobAdapterRequest] = []

    init(statuses: [AdMobAdapterResultStatus]) {
        self.remainingStatuses = statuses
    }

    nonisolated func prepareAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        let snapshot = await MainActor.run {
            (
                request.adUnit?.provider ?? .placeholder,
                request.placement,
                request.format,
                request.adUnit?.adUnitID ?? "",
                request.requiredWatchSeconds
            )
        }
        return AdMobAdapterResult(
            status: .ready,
            provider: snapshot.0,
            placement: snapshot.1,
            format: snapshot.2,
            adUnitID: snapshot.3,
            requiredWatchSeconds: snapshot.4,
            message: "Injected ready result."
        )
    }

    nonisolated func showAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        let snapshot = await MainActor.run {
            (
                request.adUnit?.provider ?? .placeholder,
                request.placement,
                request.format,
                request.adUnit?.adUnitID ?? "",
                request.requiredWatchSeconds
            )
        }
        lock.lock()
        shownRequests.append(request)
        let status = remainingStatuses.isEmpty ? .completed : remainingStatuses.removeFirst()
        lock.unlock()
        return AdMobAdapterResult(
            status: status,
            provider: snapshot.0,
            placement: snapshot.1,
            format: snapshot.2,
            adUnitID: snapshot.3,
            requiredWatchSeconds: snapshot.4,
            message: "Injected sequenced result."
        )
    }

    var requests: [AdMobAdapterRequest] {
        lock.lock()
        defer { lock.unlock() }
        return shownRequests
    }
}

@MainActor
private final class VoiceSegmentSpeechTranscriberProbe: VoiceSegmentSpeechTranscribing {
    private(set) var startCallCount = 0
    private(set) var stopCallCount = 0
    private(set) var cancelCallCount = 0
    private(set) var requestedRecordingFormats: [VoiceSegmentSpeechRecordingFormat] = []
    private(set) var requestedRecordingQualities: [VoiceSegmentSpeechRecordingQuality] = []
    private(set) var requestedMicrophoneGainDecibels: [Double] = []
    private(set) var requestedLocaleIdentifiers: [String?] = []
    private var eventHandler: (@MainActor (VoiceSegmentSpeechInputEvent) -> Void)?
    private var latestRecordingFileURL: URL?

    func start(
        localeIdentifier: String?,
        recordingFormat: VoiceSegmentSpeechRecordingFormat,
        recordingQuality: VoiceSegmentSpeechRecordingQuality,
        microphoneGainDecibels: Double,
        eventHandler: @escaping @MainActor (VoiceSegmentSpeechInputEvent) -> Void
    ) {
        startCallCount += 1
        requestedLocaleIdentifiers.append(localeIdentifier)
        requestedRecordingFormats.append(recordingFormat)
        requestedRecordingQualities.append(recordingQuality)
        requestedMicrophoneGainDecibels.append(microphoneGainDecibels)
        let tempURL = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("voice-segment-probe-\(UUID().uuidString).\(recordingFormat.fileExtension)")
        try? Data("probe".utf8).write(to: tempURL)
        latestRecordingFileURL = tempURL
        self.eventHandler = eventHandler
    }

    func stop() {
        stopCallCount += 1
    }

    func cancel() {
        cancelCallCount += 1
        let eventHandler = self.eventHandler
        self.eventHandler = nil
        eventHandler?(.cancelled)
    }

    func emit(_ event: VoiceSegmentSpeechInputEvent) {
        eventHandler?(event)
    }

    func consumeLatestRecordingFileURL() -> URL? {
        defer { latestRecordingFileURL = nil }
        return latestRecordingFileURL
    }
}

@MainActor
private final class VoiceInputLiveVADCapturerProbe: VoiceInputLiveVADCapturing {
    private(set) var startCallCount = 0
    private(set) var stopCallCount = 0
    private(set) var cancelCallCount = 0
    private(set) var requestedLocaleIdentifiers: [String?] = []
    private(set) var requestedMicrophoneGainDecibels: [Double] = []
    private var eventHandler: (@MainActor (VoiceInputLiveVADEvent) -> Void)?

    func start(
        localeIdentifier: String?,
        microphoneGainDecibels: Double,
        eventHandler: @escaping @MainActor (VoiceInputLiveVADEvent) -> Void
    ) {
        startCallCount += 1
        requestedLocaleIdentifiers.append(localeIdentifier)
        requestedMicrophoneGainDecibels.append(microphoneGainDecibels)
        self.eventHandler = eventHandler
    }

    func stop() {
        stopCallCount += 1
    }

    func cancel() {
        cancelCallCount += 1
        let eventHandler = self.eventHandler
        self.eventHandler = nil
        eventHandler?(.cancelled)
    }

    func emit(_ event: VoiceInputLiveVADEvent) {
        eventHandler?(event)
    }
}

@MainActor
private func waitForViewModelTasks() async {
    for _ in 0..<12 {
        await Task.yield()
    }
    try? await Task.sleep(nanoseconds: 120_000_000)
}

@MainActor
private func waitForViewModelTasks(until condition: @MainActor () -> Bool) async {
    for _ in 0..<50 {
        if condition() {
            return
        }
        await Task.yield()
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
}

@MainActor
struct ContentViewModelTests {
    @Test func previewModeUsesPreviewDefaults() {
        let model = ContentViewModel(previewMode: true)

        #expect(model.statusMessage == AppUIStrings.previewStatusMessage)
        #expect(model.displayedSubtitles == SubtitleSegment.examples)
        #expect(model.canvasVideoState == .preview)
        #expect(model.isVideoLoaded == false)
        #expect(model.waveformCache.isEmpty == false)
        #expect(model.waveformCache.descriptor.sourceID == VideoPresentationState.preview.sourceName)
    }

    @Test func emptyLaunchStateDoesNotSynthesizeInitialGapRow() {
        let model = ContentViewModel(previewMode: false)

        #expect(model.subtitles.isEmpty)
        #expect(model.videoState.totalFrames == 0)
        #expect(model.editorSubtitles.isEmpty)
    }

    @Test func defaultModeStartsEmpty() {
        let model = ContentViewModel(previewMode: false)

        #expect(model.statusMessage == AppUIStrings.defaultStatusMessage)
        #expect(model.displayedSubtitles.isEmpty)
        #expect(model.canvasVideoState == .empty)
        #expect(model.isVideoLoaded == false)
        #expect(model.isHomeScreen == true)
        #expect(model.waveformCache.isEmpty == true)
        #expect(model.waveformLoadState == .idle)
        #expect(model.monetizationState == .free)
        #expect(model.purchaseStateLabel == AppUIStrings.purchaseStateFreeTitle)
        #expect(model.srtExportAdDecision.format == .shortInterstitial)
    }

    @Test func loadingPhotoLibraryVideoUsesDirectPhotoSourceWithoutSelectedFileURL() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/photos-source.mov"))
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "photos-local-id",
            displayName: "Camera Roll.mov",
            asset: asset
        )

        model.loadPhotoLibraryVideo(video)

        #expect(model.selectedVideoURL == nil)
        #expect(model.selectedPhotoLibraryVideoIdentifier == "photos-local-id")
        #expect(model.isVideoLoaded == true)
        #expect(model.isHomeScreen == false)
        #expect(model.videoState.sourceName == "Camera Roll.mov")
        #expect(model.statusMessage == AppUIStrings.photoVideoLoadedMessage("Camera Roll.mov"))
        #expect(recorder.events.contains { event, fields in
            event == "photo_video_loaded"
                && fields["source"] == .string("photo_library")
                && fields["filename"] == .string("Camera Roll.mov")
        })
        model.exitEditorSession()
    }

    @Test func missingPhotoLibraryIdentifierReportsOpenFailureWithoutImportingFile() async {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        await model.handlePhotoLibraryVideoSelection(localIdentifier: nil)

        #expect(model.selectedVideoURL == nil)
        #expect(model.selectedPhotoLibraryVideoIdentifier == nil)
        #expect(model.isVideoLoaded == false)
        #expect(model.statusMessage.contains("Photo video open failed"))
        #expect(recorder.events.contains { event, fields in
            event == "photo_video_open_failed"
                && fields["source"] == .string("photo_library")
                && fields["status"] == .string("error")
        })
    }

    @Test func openingHelpLogsHelpScreenEvent() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.openHelp(topicID: "timeline")
        let events = recorder.events

        #expect(model.statusMessage == AppUIStrings.helpOpenedMessage)
        #expect(events.count == 1)
        #expect(events.first?.0 == "help_opened")
        #expect(events.first?.1["screen"] == .string("help"))
        #expect(events.first?.1["topic"] == .string("timeline"))
        #expect(events.first?.1["topic_count"] == .int(HelpContent.topics.count))
        #expect(events.first?.1["status"] == .string("ok"))
    }

    @Test func applyingSubtitleStyleUpdatesPreviewStateAndLogs() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let style = SubtitleStyleSettings(
            fontFamily: "Apple SD Gothic Neo",
            fontSize: 84,
            alignment: .left,
            lineSpacing: 12,
            verticalOffset: 15,
            isBold: false,
            textColorHex: "#00b7ff",
            borderColorHex: "#000000",
            borderWidth: 4,
            isShadowEnabled: true,
            shadowColorHex: "#000000",
            shadowOffsetX: 4,
            shadowOffsetY: 5,
            isBackgroundEnabled: true,
            backgroundColorHex: "#000000",
            backgroundOpacityPercent: 65,
            backgroundCornerRadius: 12,
            backgroundMargin: 20,
            backgroundWidth: 180
        )

        model.applySubtitleStyleSettings(style)
        let events = recorder.events

        #expect(model.statusMessage == AppUIStrings.subtitleStyleAppliedMessage)
        #expect(model.subtitleStyleSettings.fontSize == 84)
        #expect(model.subtitleStyleSettings.alignment == .left)
        #expect(model.subtitleStyleSettings.textColorHex == "#00B7FF")
        #expect(model.subtitleStyleSettings.isBackgroundEnabled == true)
        #expect(events.count == 1)
        #expect(events.first?.0 == "subtitle_style_updated")
        #expect(events.first?.1["font_size"] == .int(84))
        #expect(events.first?.1["alignment"] == .string("left"))
        #expect(events.first?.1["text_color"] == .string("#00B7FF"))
        #expect(events.first?.1["background_enabled"] == .bool(true))
        #expect(events.first?.1["background_radius"] == .int(12))
        #expect(events.first?.1["background_width"] == .int(180))
        #expect(events.first?.1["status"] == .string("ok"))
    }

    @Test func subtitleStyleUserSettingsStoreLoadsBeforeInitialStyleStateAndCanSaveCurrentDraft() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("ContentViewModelTests.subtitle-style.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = SubtitleStyleUserSettingsStore(baseDirectoryURL: directoryURL)
        let saved = SubtitleStyleSettings(
            textColorHex: "#39FF14",
            speakerS1ColorHex: "#ABCDEF"
        )
        try store.save(saved)

        let model = ContentViewModel(
            previewMode: false,
            subtitleStyleSettings: SubtitleStyleSettings(textColorHex: "#FFFFFF"),
            subtitleStyleUserSettingsStore: store
        )
        #expect(model.subtitleStyleSettings.textColorHex == "#39FF14")
        #expect(model.subtitleStyleSettings.speakerS1ColorHex == "#ABCDEF")
        var updated = model.subtitleStyleSettings
        updated.textColorHex = "#00B7FF"
        updated.speakerS1ColorHex = "#123456"
        model.saveSubtitleStyleUserSettings(updated)
        let reloaded = store.load()

        #expect(model.subtitleStyleSettings.textColorHex == "#00B7FF")
        #expect(model.subtitleStyleSettings.speakerS1ColorHex == "#123456")
        #expect(model.statusMessage == AppUIStrings.subtitleStyleSavedMessage)
        #expect(reloaded.textColorHex == "#00B7FF")
        #expect(reloaded.speakerS1ColorHex == "#123456")
    }

    @Test func editorInterfaceUserSettingsStoreLoadsBeforeInitialSettingsAndCanSaveCurrentDraft() throws {
        let suiteName = "ContentViewModelTests.editor-interface-user-settings.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("ContentViewModelTests.editor-interface.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let currentStore = EditorInterfaceSettingsStore(defaults: defaults)
        currentStore.save(EditorInterfaceSettings(waveformResolution: .low, voiceInputLocaleIdentifier: "ja-JP"))
        let userStore = EditorInterfaceUserSettingsStore(baseDirectoryURL: directoryURL)
        try userStore.save(
            EditorInterfaceSettings(
                trackpadHorizontalSensitivityStep: -2,
                waveformResolution: .high,
                voiceInputLocaleIdentifier: "ko-KR"
            )
        )

        let model = ContentViewModel(
            previewMode: false,
            editorInterfaceSettingsStore: currentStore,
            editorInterfaceUserSettingsStore: userStore
        )

        #expect(model.editorInterfaceSettings.trackpadHorizontalSensitivityStep == -2)
        #expect(model.editorInterfaceSettings.waveformResolution == .high)
        #expect(model.editorInterfaceSettings.voiceInputLocaleIdentifier == "ko-KR")
        #expect(currentStore.load().voiceInputLocaleIdentifier == "ko-KR")

        let updated = model.editorInterfaceSettings
            .updatingWaveformResolution(.standard)
            .updatingVoiceInputLocaleIdentifier("en-US")
        model.saveEditorInterfaceUserSettings(updated)
        let reloaded = userStore.load()

        #expect(model.statusMessage == AppUIStrings.settingsSavedMessage)
        #expect(model.editorInterfaceSettings.waveformResolution == .standard)
        #expect(reloaded.waveformResolution == .standard)
        #expect(reloaded.voiceInputLocaleIdentifier == "en-US")
    }

    @Test func openFileTypesIncludeMovieSrtTextAndAISSProject() {
        let model = ContentViewModel(previewMode: false)

        #expect(model.openFileTypes.contains(.movie))
        #expect(model.openFileTypes.contains(.plainText))
        if let srtType = UTType(filenameExtension: "srt") {
            #expect(model.openFileTypes.contains(srtType))
        }
        if let projectType = UTType(filenameExtension: "aissproj") {
            #expect(model.openFileTypes.contains(projectType))
        }
    }

    @Test func importingPlainTextBuildsTwoSecondSubtitleSeedsAndSkipsBlankLines() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makeTextFixture(stem: "script_lines")

        model.handleImportResult(.success([fixture.textURL]))

        #expect(model.selectedSrtURL == nil)
        #expect(model.subtitles.count == 3)
        #expect(model.subtitles.map(\.text) == ["Line one", "Line two", "Line three"])
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 4.0) < 0.0001)
        #expect(abs(model.subtitles[2].start - 4.0) < 0.0001)
        #expect(abs(model.subtitles[2].end - 6.0) < 0.0001)
        #expect(model.statusMessage == AppUIStrings.loadedTextMessage(1))
    }

    @Test func importingSingleSRTLoadsSameNamedVideoCompanion() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "single_srt")

        model.handleImportResult(.success([fixture.srtURL]))

        #expect(model.selectedSrtURL?.standardizedFileURL.path == fixture.srtURL.standardizedFileURL.path)
        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "Hello from SRT")
        #expect(model.statusMessage == AppUIStrings.pairedFilesMessage(1))
    }

    @Test func importingSingleVideoLoadsSameNamedSRTCompanion() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "single_video")

        model.handleImportResult(.success([fixture.videoURL]))

        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL?.standardizedFileURL.path == fixture.srtURL.standardizedFileURL.path)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "Hello from SRT")
        #expect(model.statusMessage == AppUIStrings.pairedFilesMessage(1))
    }

    @Test func importingSingleVideoWithoutSubtitlePermissionOpensCompanionFolderAccess() async throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "single_video_permission_prompt")
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o000))],
            ofItemAtPath: fixture.srtURL.path
        )
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: Int16(0o644))],
                ofItemAtPath: fixture.srtURL.path
            )
        }
        #expect((try? Data(contentsOf: fixture.srtURL)) == nil)

        model.handleImportResult(.success([fixture.videoURL]))
        await waitForViewModelTasks(until: { model.isCompanionFolderPickerPresented })

        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL == nil)
        #expect(model.isCompanionFolderPickerPresented == true)
        #expect(model.companionAccessInitialDirectoryURL?.standardizedFileURL.path == fixture.directory.standardizedFileURL.path)
        #expect(
            model.statusMessage ==
                AppUIStrings.matchingSubtitleFolderAccessMessage(fixture.srtURL.lastPathComponent)
        )
    }

    @Test func generalFilePickerClearsPendingCompanionPrompt() async throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "single_video_prompt_reset")
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o000))],
            ofItemAtPath: fixture.srtURL.path
        )
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: Int16(0o644))],
                ofItemAtPath: fixture.srtURL.path
            )
        }

        model.handleImportResult(.success([fixture.videoURL]))
        await waitForViewModelTasks(until: { model.isCompanionFolderPickerPresented })
        #expect(model.isCompanionFolderPickerPresented == true)

        model.presentFilePicker()
        await waitForViewModelTasks()

        #expect(model.isImportPickerPresented == true)
        #expect(model.isCompanionFolderPickerPresented == false)
        #expect(model.importPickerAllowedContentTypes == model.openFileTypes)
    }

    @Test func companionFolderImportCompletesPendingVideoPairLoad() async throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "single_video_folder_retry")
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o000))],
            ofItemAtPath: fixture.srtURL.path
        )
        #expect((try? Data(contentsOf: fixture.srtURL)) == nil)

        model.handleImportResult(.success([fixture.videoURL]))
        await waitForViewModelTasks(until: { model.isCompanionFolderPickerPresented })
        #expect(model.isCompanionFolderPickerPresented == true)
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o644))],
            ofItemAtPath: fixture.srtURL.path
        )

        model.handleCompanionFolderImportResult(.success([fixture.directory]))

        #expect(model.isCompanionFolderPickerPresented == false)
        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL?.standardizedFileURL.path == fixture.srtURL.standardizedFileURL.path)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "Hello from SRT")
        #expect(model.statusMessage == AppUIStrings.pairedFilesMessage(1))
    }

    @Test func companionSubtitleImportCompletesPendingVideoPairLoad() async throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "single_video_srt_retry")
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o000))],
            ofItemAtPath: fixture.srtURL.path
        )
        #expect((try? Data(contentsOf: fixture.srtURL)) == nil)

        model.handleImportResult(.success([fixture.videoURL]))
        await waitForViewModelTasks(until: { model.isCompanionFolderPickerPresented })
        #expect(model.isCompanionFolderPickerPresented == true)
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o644))],
            ofItemAtPath: fixture.srtURL.path
        )

        model.handleCompanionFolderImportResult(.success([fixture.srtURL]))

        #expect(model.isCompanionFolderPickerPresented == false)
        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL?.standardizedFileURL.path == fixture.srtURL.standardizedFileURL.path)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "Hello from SRT")
        #expect(model.statusMessage == AppUIStrings.pairedFilesMessage(1))
    }

    @Test func exitEditorSessionClearsPendingCompanionPromptState() async throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "single_video_exit_reset")
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o000))],
            ofItemAtPath: fixture.srtURL.path
        )
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: Int16(0o644))],
                ofItemAtPath: fixture.srtURL.path
            )
        }

        model.handleImportResult(.success([fixture.videoURL]))
        await waitForViewModelTasks(until: { model.isCompanionFolderPickerPresented })
        #expect(model.isCompanionFolderPickerPresented == true)

        model.exitEditorSession()
        await waitForViewModelTasks()

        #expect(model.isImportPickerPresented == false)
        #expect(model.isCompanionFolderPickerPresented == false)

        model.presentFilePicker()
        await waitForViewModelTasks()

        #expect(model.isImportPickerPresented == true)
        #expect(model.isCompanionFolderPickerPresented == false)
        #expect(model.importPickerAllowedContentTypes == model.openFileTypes)
    }

    @Test func importingPairedVideoAndSrtTogetherLoadsBoth() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "simultaneous_pair")

        model.handleImportResult(.success([fixture.videoURL, fixture.srtURL]))

        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL?.standardizedFileURL.path == fixture.srtURL.standardizedFileURL.path)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "Hello from SRT")
        #expect(model.statusMessage == AppUIStrings.pairedFilesMessage(1))
    }

    @Test func importingPairedVideoAndUnreadableSrtDoesNotReportPairedSuccess() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "simultaneous_pair_unreadable")
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o000))],
            ofItemAtPath: fixture.srtURL.path
        )
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: Int16(0o644))],
                ofItemAtPath: fixture.srtURL.path
            )
        }

        model.handleImportResult(.success([fixture.videoURL, fixture.srtURL]))

        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL == nil)
        #expect(model.statusMessage == AppUIStrings.loadedVideoMessage(1))
    }

    @Test func importingSingleSRTLoadsSameNamedUppercaseVideoCompanion() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "camera_file", videoExtension: "MP4")

        model.handleImportResult(.success([fixture.srtURL]))

        #expect(model.selectedSrtURL?.standardizedFileURL.path == fixture.srtURL.standardizedFileURL.path)
        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.statusMessage == AppUIStrings.pairedFilesMessage(1))
    }

    @Test func importingDecoratedSRTLoadsCanonicalVideoCompanion() throws {
        let model = ContentViewModel(previewMode: false)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let videoURL = directory.appending(path: "DJI_20260217224203_0075_D.MP4")
        let srtURL = directory.appending(path: "DJI_20260217224203_0075_D_영어_화자.srt")
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())
        try """
        1
        00:00:00,000 --> 00:00:01,000
        Decorated subtitle
        """.write(to: srtURL, atomically: true, encoding: .utf8)

        model.handleImportResult(.success([srtURL]))

        #expect(model.selectedSrtURL?.standardizedFileURL.path == srtURL.standardizedFileURL.path)
        #expect(model.selectedVideoURL?.standardizedFileURL.path == videoURL.standardizedFileURL.path)
        #expect(model.subtitles.first?.text == "Decorated subtitle")
        #expect(model.statusMessage == AppUIStrings.pairedFilesMessage(1))
    }

    @Test func importingCanonicalVideoAndDecoratedSRTTogetherLoadsAsPair() throws {
        let model = ContentViewModel(previewMode: false)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let videoURL = directory.appending(path: "DJI_20260217224203_0075_D.MP4")
        let srtURL = directory.appending(path: "DJI_20260217224203_0075_D_영어_화자.srt")
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())
        try """
        1
        00:00:00,000 --> 00:00:01,000
        Decorated subtitle
        """.write(to: srtURL, atomically: true, encoding: .utf8)

        model.handleImportResult(.success([videoURL, srtURL]))

        #expect(model.selectedVideoURL?.standardizedFileURL.path == videoURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL?.standardizedFileURL.path == srtURL.standardizedFileURL.path)
        #expect(model.subtitles.first?.text == "Decorated subtitle")
        #expect(model.statusMessage == AppUIStrings.pairedFilesMessage(1))
    }

    @Test func launchReacquiresStoredCompanionFolderAccessSilently() async throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let folder = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = CompanionFolderAccessStore(defaults: defaults)
        _ = store.recordFolder(url: folder)
        let model = ContentViewModel(
            previewMode: false,
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            companionFolderAccessStore: store
        )

        model.onAppear()
        await waitForViewModelTasks()

        #expect(model.isHomeScreen == true)
        #expect(store.load().map(\.path) == [folder.standardizedFileURL.path])
    }

    @Test func importingSelectedFileRecordsParentFolderForCompanionReuse() throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = CompanionFolderAccessStore(defaults: defaults)
        let model = ContentViewModel(
            previewMode: false,
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            companionFolderAccessStore: store
        )
        let fixture = try makePairedFixture(stem: "remember_folder")

        model.handleImportResult(.success([fixture.srtURL]))

        #expect(store.load().map(\.path).contains(fixture.directory.standardizedFileURL.path))
    }

    @Test func importingAISSProjectLoadsEditableFinalSRTTrack() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makeAISSProjectFixture()

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.selectedSrtURL?.standardizedFileURL.path == fixture.finalSRTURL.standardizedFileURL.path)
        #expect(model.selectedVideoURL == nil)
        #expect(model.subtitles.map(\.text) == ["Project final one", "Project final two"])
        #expect(model.projectReferenceTracks.map(\.source) == ["STT1", "STT2"])
        #expect(model.projectReferenceTracks.map(\.isReadable) == [true, true])
        #expect(model.projectReferenceTracks.map(\.preservedSegmentCount) == [1, 1])
        #expect(model.projectReferenceTracks.compactMap { $0.subtitles.first?.text } == ["Project STT1 candidate", "Project STT2 candidate"])
        #expect(model.projectReferenceTracks[0].rawContent?.contains("Project STT1 candidate") == true)
        #expect(model.videoState.totalFrames == 60)
        #expect(model.videoState.currentFrame == 15)
        #expect(model.videoState.sourceName == "project_video.mp4")
        #expect(model.statusMessage == AppUIStrings.projectLoadedMessage("Project Fixture", subtitleCount: 2))
    }

    @Test func importingAISSProjectAppliesFinalTrackSpeakerMetadataSidecar() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makeAISSProjectFixture()
        let finalContent = try String(contentsOf: fixture.finalSRTURL, encoding: .utf8)
        var segments = SRTParser.parse(finalContent)
        segments[0] = segments[0].updatingSpeaker("01")
        let style = SubtitleStyleSettings(
            speakerS2Prefix: "[Lead]",
            speakerS2Image: "mic.fill"
        )
        let snapshot = try #require(
            SubtitleMetadataSidecar.snapshot(
                for: segments,
                styleSettings: style
            )
        )
        try SubtitleMetadataSidecar.sync(
            snapshot: snapshot,
            alongside: fixture.finalSRTURL
        )

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.subtitleStyleSettings.speakerS2Prefix == "[Lead]")
        #expect(model.subtitleStyleSettings.speakerS2Image == "mic.fill")
        #expect(model.subtitles.first?.speaker == "01")
    }

    @Test func importingAISSProjectRecordsRecentProjectAndReopensFromHome() throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: RecentProjectStore(defaults: defaults),
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let fixture = try makeAISSProjectFixture()

        model.handleImportResult(.success([fixture.projectURL]))

        let recent = try #require(model.recentProjects.first)
        #expect(recent.displayName == "Project Fixture")
        #expect(recent.path == fixture.projectURL.standardizedFileURL.path)

        model.exitEditorSession()
        #expect(model.isHomeScreen == true)

        model.openRecentProject(recent)

        #expect(model.loadedAISSProjectURL?.standardizedFileURL.path == fixture.projectURL.standardizedFileURL.path)
        #expect(model.subtitles.map(\.text) == ["Project final one", "Project final two"])
        #expect(model.statusMessage == AppUIStrings.projectLoadedMessage("Project Fixture", subtitleCount: 2))
        #expect(recorder.events.contains { $0.0 == "recent_project_recorded" })
        #expect(recorder.events.contains { $0.0 == "recent_project_opened" })
    }

    @Test func missingRecentProjectIsRemovedAndReportsEnglishStatus() throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: store,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let projectURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
            .appending(path: "Missing.aissproj")
        let entry = try #require(store.recordProject(url: projectURL).first)

        model.openRecentProject(entry)

        #expect(model.recentProjects.isEmpty)
        #expect(model.statusMessage == AppUIStrings.recentProjectUnavailableMessage)
        #expect(recorder.events.contains { event, fields in
            event == "recent_project_unavailable" && fields["status"] == .string("missing")
        })
    }

    @Test func openRecentProjectUsesBookmarkResolvedURLWhenStoredPathIsOutdated() throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults)
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: store
        )
        let fixture = try makeAISSProjectFixture()

        let recordedEntry = try #require(store.recordProject(url: fixture.projectURL).first)
        let mismatchedEntry = RecentProjectEntry(
            id: recordedEntry.id,
            displayName: recordedEntry.displayName,
            path: fixture.projectURL.deletingLastPathComponent().appending(path: "Missing.aissproj").path,
            bookmarkData: recordedEntry.bookmarkData,
            lastOpenedAt: recordedEntry.lastOpenedAt
        )

        model.openRecentProject(mismatchedEntry)

        #expect(model.loadedAISSProjectURL?.standardizedFileURL.path == fixture.projectURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL?.lastPathComponent == "final.srt")
        #expect(model.subtitles.map(\.text) == ["Project final one", "Project final two"])
        #expect(model.statusMessage == AppUIStrings.projectLoadedMessage("Project Fixture", subtitleCount: 2))
    }

    @Test func openingSRTAfterAISSProjectClearsReferenceTracks() throws {
        let model = ContentViewModel(previewMode: false)
        let projectFixture = try makeAISSProjectFixture()
        let srtFixture = try makePairedFixture(stem: "replacement_srt")

        model.handleImportResult(.success([projectFixture.projectURL]))
        #expect(model.projectReferenceTracks.count == 2)

        model.handleImportResult(.success([srtFixture.srtURL]))

        #expect(model.projectReferenceTracks.isEmpty)
        #expect(model.selectedSrtURL?.standardizedFileURL.path == srtFixture.srtURL.standardizedFileURL.path)
        #expect(model.subtitles.map(\.text) == ["Hello from SRT"])
    }

    @Test func savingImportedAISSProjectAfterAdGateUpdatesOnlyFinalTrack() async throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let fixture = try makeAISSProjectFixture()
        let beforeSTT1 = try String(contentsOf: fixture.stt1URL, encoding: .utf8)
        let beforeSTT2 = try String(contentsOf: fixture.stt2URL, encoding: .utf8)

        model.handleImportResult(.success([fixture.projectURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Mobile final saved")

        model.requestSRTExport()
        #expect(model.srtExportAdGatePresentation?.placement == .srtExport)
        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks()

        let savedFinal = try String(contentsOf: fixture.finalSRTURL, encoding: .utf8)
        let afterSTT1 = try String(contentsOf: fixture.stt1URL, encoding: .utf8)
        let afterSTT2 = try String(contentsOf: fixture.stt2URL, encoding: .utf8)
        #expect(savedFinal.contains("Mobile final saved"))
        #expect(savedFinal.contains("Project final one") == false)
        #expect(afterSTT1 == beforeSTT1)
        #expect(afterSTT2 == beforeSTT2)
        #expect(model.isSRTExportPresented == false)
        #expect(model.srtExportAdGatePresentation == nil)
        #expect(model.statusMessage == AppUIStrings.projectFinalTrackSavedMessage("final.srt"))
        #expect(model.unsavedSubtitleChanges.isEmpty)
        #expect(model.projectReferenceTracks.map(\.source) == ["STT1", "STT2"])
        let saveEvent = recorder.events.first { $0.0 == "aiss_project_final_srt_saved" }
        #expect(saveEvent?.1["filename"] == .string("final.srt"))
        #expect(saveEvent?.1["subtitle_count"] == .int(2))
        #expect(saveEvent?.1["reference_track_count"] == .int(2))
        #expect(saveEvent?.1["status"] == .string("ok"))
    }

    @Test func updateSubtitleTextReplacesMatchingSegment() {
        let model = ContentViewModel(previewMode: true)
        let segmentID = model.subtitles[1].id

        model.updateSubtitleText(for: segmentID, to: "Updated subtitle text")

        #expect(model.subtitles[1].text == "Updated subtitle text")
        #expect(model.selectedSubtitleID == segmentID)
        #expect(model.subtitles[0].text == SubtitleSegment.examples[0].text)
        #expect(model.statusMessage == AppUIStrings.subtitleTextEditedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        #expect(model.unsavedSubtitleChanges.hasTextChange(for: segmentID))
        #expect(!model.unsavedSubtitleChanges.hasTimingChange(for: segmentID))
    }

    @Test func successfulSRTExportClearsUnsavedSubtitleMarkers() {
        let model = ContentViewModel(previewMode: true)
        let segmentID = model.subtitles[0].id

        model.updateSubtitleText(for: segmentID, to: "Saved clean")
        #expect(model.unsavedSubtitleChanges.hasTextChange(for: segmentID))

        model.handleSRTExportCompletion(.success(URL(fileURLWithPath: "/tmp/Saved clean.srt")))

        #expect(model.unsavedSubtitleChanges.isEmpty)
    }

    @Test func selectingSubtitleOverridesActiveSubtitleWhilePaused() {
        let model = ContentViewModel(previewMode: true)
        let selectedID = model.subtitles[0].id

        model.selectSubtitle(selectedID)

        #expect(model.selectedSubtitleID == selectedID)
        #expect(model.activeSubtitleID == selectedID)
        #expect(model.activeSubtitleText == model.subtitles[0].text)
    }

    @Test func selectingSubtitleWithPlayheadSyncMovesToSegmentStartAndKeepsSelection() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 4.0, end: 5.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "select-sync.mp4"
        )
        model.subtitles = [first, second]

        model.selectSubtitleAndSyncPlayback(second.id)

        #expect(model.selectedSubtitleID == second.id)
        #expect(model.activeSubtitleID == second.id)
        #expect(model.activeSubtitleText == "Second")
        #expect(model.videoState.currentFrame == 120)
        #expect(abs(model.videoState.currentTime - 4.0) < 0.0001)
    }

    @Test func selectingSubtitleWithPreferredFrameUsesTappedTimelineFrame() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 2.0, end: 4.0, text: "Tapped")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "select-sync.mp4"
        )
        model.subtitles = [segment]

        model.selectSubtitleAndSyncPlayback(segment.id, preferredFrame: 75)

        #expect(model.selectedSubtitleID == segment.id)
        #expect(model.activeSubtitleID == segment.id)
        #expect(model.videoState.currentFrame == 75)
        #expect(abs(model.videoState.currentTime - 2.5) < 0.0001)
    }

    @Test func assignNextSpeakerCyclesSpeakerAndRegistersUndo() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Speaker test", speaker: "00")
        model.subtitles = [segment]

        model.assignNextSpeaker(to: segment.id)

        #expect(model.subtitles[0].speaker == "01")
        #expect(model.selectedSubtitleID == segment.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSpeakerAssignedMessage)
        #expect(model.canUndoSubtitleEdit == true)

        model.undoSubtitleEdit()
        #expect(model.subtitles[0].speaker == "00")
    }

    @Test func assignNextSpeakerCyclesSpecificLineAndAllowsNone() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "First line\nSecond line",
            speaker: "00",
            speakerLineAssignments: ["00", "02"]
        )
        model.subtitles = [segment]

        model.assignNextSpeaker(to: segment.id, lineIndex: 1, lineCount: 2)

        #expect(model.subtitles[0].speaker == "00")
        #expect(model.subtitles[0].speakerLineAssignments == ["00"])
        #expect(model.subtitles[0].resolvedSpeakerLineAssignments(lineCount: 2) == ["00", nil])
        #expect(model.selectedSubtitleID == segment.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSpeakerAssignedMessage)
    }

    @Test func seekingClearsManualSubtitleSelection() {
        let model = ContentViewModel(previewMode: true)
        let selectedID = model.subtitles[2].id

        model.selectSubtitle(selectedID)
        model.stepFrame(1)

        #expect(model.selectedSubtitleID == nil)
    }

    @Test func videoFrameJumpSeeksToClampedFrameAndUpdatesStatus() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "jump.mp4"
        )

        model.jumpToFrame(90)

        #expect(model.videoState.currentFrame == 90)
        #expect(abs(model.videoState.currentTime - 3.0) < 0.0001)
        #expect(model.statusMessage == AppUIStrings.videoFrameJumpedMessage(90))

        model.jumpToFrame(999)

        #expect(model.videoState.currentFrame == 300)
        #expect(model.statusMessage == AppUIStrings.videoFrameJumpedMessage(300))
    }

    @Test func videoFrameJumpPreviewSeeksLiveAndCancelRestoresOriginalFrame() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 2,
            duration: 10,
            currentFrame: 60,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "jump.mp4"
        )

        model.previewFrameJump(to: 75)

        #expect(model.videoState.currentFrame == 75)
        #expect(abs(model.videoState.currentTime - 2.5) < 0.0001)
        #expect(recorder.events.last?.0 == "video_frame_jump_previewed")
        #expect(recorder.events.last?.1["target_frame"] == .int(75))

        model.rollbackPreviewedFrameJump(to: 60)

        #expect(model.videoState.currentFrame == 60)
        #expect(abs(model.videoState.currentTime - 2.0) < 0.0001)
        #expect(recorder.events.last?.0 == "video_frame_jump_cancelled")
        #expect(recorder.events.last?.1["restored_frame"] == .int(60))
    }

    @Test func openingVideoInfoLogsCurrentMetadata() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 1,
            duration: 3,
            currentFrame: 30,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720),
            sourceName: "info.mp4",
            details: VideoFileExtendedMetadata(
                container: "MP4",
                codec: "H.264 / AVC",
                bitrate: 9_200_000,
                audioSummary: "1 track | AAC | 2 ch | 48.0 kHz",
                recordedDate: "2026-05-29 00:14:22 +0900",
                cameraSummary: "Apple | iPhone 17 Pro",
                locationSummary: "37.33490, -122.00902 | 12.5m",
                colorPrimaries: "BT.709",
                transferFunction: "BT.709",
                yCbCrMatrix: "BT.709 | Video range",
                chromaSubsampling: "4:2:0",
                pixelFormat: "420V",
                hdrSummary: "SDR"
            )
        )

        model.openVideoInfo()

        #expect(recorder.events.last?.0 == "video_info_opened")
        #expect(recorder.events.last?.1["filename"] == .string("info.mp4"))
        #expect(recorder.events.last?.1["duration"] == .double(3.0))
        #expect(recorder.events.last?.1["fps"] == .double(30.0))
        #expect(recorder.events.last?.1["total_frames"] == .int(90))
        #expect(recorder.events.last?.1["resolution"] == .string("1280x720 | 30fps"))
        #expect(recorder.events.last?.1["recorded"] == .string("2026-05-29 00:14:22 +0900"))
        #expect(recorder.events.last?.1["camera"] == .string("Apple | iPhone 17 Pro"))
        #expect(recorder.events.last?.1["location"] == .string("37.33490, -122.00902 | 12.5m"))
        #expect(recorder.events.last?.1["container"] == .string("MP4"))
        #expect(recorder.events.last?.1["codec"] == .string("H.264 / AVC"))
        #expect(recorder.events.last?.1["bitrate_bps"] == .int(9_200_000))
        #expect(recorder.events.last?.1["audio"] == .string("1 track | AAC | 2 ch | 48.0 kHz"))
        #expect(recorder.events.last?.1["pixel_format"] == .string("420V"))
        #expect(recorder.events.last?.1["chroma"] == .string("4:2:0"))
        #expect(recorder.events.last?.1["color_primaries"] == .string("BT.709"))
        #expect(recorder.events.last?.1["transfer"] == .string("BT.709"))
        #expect(recorder.events.last?.1["ycbcr_matrix"] == .string("BT.709 | Video range"))
        #expect(recorder.events.last?.1["hdr"] == .string("SDR"))
        #expect(recorder.events.last?.1["status"] == .string("ok"))
    }

    @Test func playbackFrameDrivesActiveSubtitleAndSkipsSilenceGaps() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sync.mp4"
        )
        model.subtitles = [first, second]

        model.scrubWaveform(toFrame: 15, finished: false)
        #expect(model.activeSubtitleID == first.id)
        #expect(model.activeSubtitleText == "First")

        model.scrubWaveform(toFrame: 45, finished: false)
        #expect(model.activeSubtitleID == nil)
        #expect(model.activeSubtitleText == "")

        model.scrubWaveform(toFrame: 75, finished: false)
        #expect(model.activeSubtitleID == second.id)
        #expect(model.activeSubtitleText == "Second")
    }

    @Test func globalCanvasTimelineNavigationKeepsSubtitleEditorFocusSynced() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 4, end: 5, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "sync.mp4"
        )
        model.subtitles = [first, second]

        model.scrubTimelineNavigation(toFrame: 135, finished: false)

        #expect(model.videoState.currentFrame == 135)
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.activeSubtitleID == second.id)

        model.scrubTimelineNavigation(toFrame: 45, finished: true)

        #expect(model.videoState.currentFrame == 45)
        #expect(model.selectedSubtitleID == first.id)
    }

    @Test func trackpadViewportFocusMovesEditorSelectionAndSyncsPlayheadToSegmentStart() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 4, end: 5, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "sync.mp4"
        )
        model.subtitles = [first, second]

        model.focusTimelineNavigation(atFrame: 135)

        #expect(model.videoState.currentFrame == 120)
        #expect(model.selectedSubtitleID == second.id)
    }

    @Test func trackpadViewportFocusOnlyUpdatesSelectionAndKeepsPlayhead() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 4, end: 5, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "sync.mp4"
        )
        model.subtitles = [first, second]

        model.focusTimelineNavigationWithSelectionOnly(atFrame: 135)

        #expect(model.videoState.currentFrame == 0)
        #expect(model.selectedSubtitleID == second.id)
    }

    @Test func trackpadViewportFocusDoesNotReseekWhenPlayheadAlreadyMatchesFocusedSegmentStart() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 4, end: 5, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 4,
            duration: 8,
            currentFrame: 120,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "sync.mp4"
        )
        model.subtitles = [first, second]
        model.selectedSubtitleID = second.id

        model.focusTimelineNavigation(atFrame: 145)

        #expect(model.videoState.currentFrame == 120)
        #expect(model.selectedSubtitleID == second.id)
    }

    @Test func scrubTimelineNavigationCanSkipSubtitleSelectionAtFileEdges() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let second = SubtitleSegment(index: 2, start: 4, end: 5, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "sync.mp4"
        )
        model.subtitles = [first, second]

        model.scrubTimelineNavigation(toFrame: 0, finished: true, avoidEdgeSubtitleSelection: true)
        #expect(model.videoState.currentFrame == 0)
        #expect(model.selectedSubtitleID == nil)

        model.scrubTimelineNavigation(toFrame: 45, finished: true, avoidEdgeSubtitleSelection: true)
        #expect(model.videoState.currentFrame == 45)
        #expect(model.selectedSubtitleID == first.id)

        model.scrubTimelineNavigation(toFrame: 239, finished: true, avoidEdgeSubtitleSelection: true)
        #expect(model.videoState.currentFrame == 239)
        #expect(model.selectedSubtitleID == nil)
    }

    @Test func playbackActiveSubtitleWinsOverSelectedRowWhilePlaying() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 2.5,
            duration: 4,
            currentFrame: 75,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sync.mp4"
        )
        model.subtitles = [first, second]
        model.selectSubtitle(first.id)

        #expect(model.activeSubtitleID == first.id)

        model.isPlaying = true

        #expect(model.activeSubtitleID == second.id)
        #expect(model.selectedSubtitleID == first.id)
    }

    @Test func keyboardFreeEditingLoopCoversTouchFirstActions() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 12,
            currentFrame: 0,
            totalFrames: 360,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 2, text: "First", speaker: "00")
        let second = SubtitleSegment(index: 2, start: 3, end: 5, text: "Second", speaker: "01")
        let third = SubtitleSegment(index: 3, start: 7, end: 9, text: "Third", speaker: "02")
        model.subtitles = [first, second, third]

        model.selectSubtitle(first.id)
        #expect(model.activeSubtitleID == first.id)

        model.assignNextSpeaker(to: first.id)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.speaker == "01")

        model.scrubWaveform(toFrame: 45, finished: true)
        #expect(model.videoState.currentFrame == 45)
        #expect(model.selectedSubtitleID == nil)

        model.beginSubtitleSegmentMove(segmentID: second.id)
        model.updateSubtitleSegmentMove(segmentID: second.id, targetStartFrame: 120)
        model.finishSubtitleSegmentMove(segmentID: second.id, targetStartFrame: 120)
        let movedSecond = model.subtitles.first(where: { $0.id == second.id })
        #expect(movedSecond.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30).lowerBound } == 120)
        #expect(movedSecond.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30).upperBound } == 180)

        model.adjustSubtitleBoundary(segmentID: first.id, edge: .end, targetFrame: 75)
        let adjustedFirst = model.subtitles.first(where: { $0.id == first.id })
        #expect(adjustedFirst.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30).upperBound } == 60)

        let subtitleCountBeforeGapAdd = model.subtitles.count
        let gap = model.timelineSubtitles.first { gapCandidate in
            guard gapCandidate.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: gapCandidate, fps: 30)
            return range.lowerBound == 60 && range.upperBound == 120
        }
        #expect(gap != nil)
        if let gap {
            model.addSubtitleFromSilenceSegment(gap)
        }

        #expect(model.subtitles.count == subtitleCountBeforeGapAdd + 1)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func updateSubtitleTimingReplacesMatchingSegmentAndClampsEnd() {
        let model = ContentViewModel(previewMode: true)
        let segmentID = model.subtitles[0].id

        model.updateSubtitleTiming(for: segmentID, startText: "01:02", endText: "01:01")

        #expect(model.subtitles[0].start == 62)
        #expect(model.subtitles[0].end == 62.1)
        #expect(model.selectedSubtitleID == segmentID)
        #expect(model.statusMessage == AppUIStrings.subtitleTimingEditedMessage)
        #expect(model.unsavedSubtitleChanges.hasTimingChange(for: segmentID))
        #expect(!model.unsavedSubtitleChanges.hasTextChange(for: segmentID))
    }

    @Test func updateSubtitleTimingRejectsInvalidInput() {
        let model = ContentViewModel(previewMode: true)
        let segmentID = model.subtitles[0].id

        model.updateSubtitleTiming(for: segmentID, startText: "bad", endText: "01:01")

        #expect(model.subtitles[0].start == SubtitleSegment.examples[0].start)
        #expect(model.statusMessage == AppUIStrings.subtitleTimingUpdateFailedMessage)
    }

    @Test func addSubtitleRowAppendsNewEditableSegment() {
        let model = ContentViewModel(previewMode: true)
        let previousLast = model.subtitles.last

        model.addSubtitleRow()

        #expect(model.subtitles.count == SubtitleSegment.examples.count + 1)
        #expect(model.subtitles.last?.index == SubtitleSegment.examples.count + 1)
        #expect(model.subtitles.last?.start == (previousLast?.end ?? 0) + 0.1)
        #expect(model.subtitles.last?.end == (previousLast?.end ?? 0) + 1.1)
        #expect(model.subtitles.last?.text == AppUIStrings.newSubtitleText)
        #expect(model.subtitles.last?.source == SubtitleSegment.manualAddRowSource)
        #expect(model.selectedSubtitleID == model.subtitles.last?.id)
        #expect(model.statusMessage == AppUIStrings.subtitleRowAddedMessage)
        #expect(model.subtitles.dropLast() == SubtitleSegment.examples)
    }

    @Test func deleteSubtitleRowRemovesMatchingSegmentAndRenumbersRemainingRows() {
        let model = ContentViewModel(previewMode: true)
        let deletedSegment = model.subtitles[1]
        let trailingSegmentID = model.subtitles[2].id

        model.deleteSubtitleRow(for: deletedSegment.id)

        #expect(model.subtitles.count == SubtitleSegment.examples.count - 1)
        #expect(model.subtitles.map(\.index) == Array(1...model.subtitles.count))
        #expect(model.subtitles.first?.id == SubtitleSegment.examples[0].id)
        #expect(model.subtitles[1].id == trailingSegmentID)
        #expect(model.statusMessage == AppUIStrings.subtitleRowDeletedMessage)
    }

    @Test func deleteSubtitleRowClearsSelectionWhenSelectedRowIsDeleted() {
        let model = ContentViewModel(previewMode: true)
        let deletedSegment = model.subtitles[1]

        model.selectSubtitle(deletedSegment.id)
        model.deleteSubtitleRow(for: deletedSegment.id)

        #expect(model.selectedSubtitleID == nil)
    }

    @Test func mergeSubtitleSegmentsCombinesTextTimingAndUndoState() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Hello")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "there\nworld")
        model.subtitles = [left, right]

        model.mergeSubtitleSegments(leftSegmentID: left.id, rightSegmentID: right.id)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == left.id)
        #expect(model.subtitles[0].index == 1)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 2.0)
        #expect(model.subtitles[0].text == "Hello there world")
        #expect(model.selectedSubtitleID == left.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentsMergedMessage)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func mergeSubtitleProposalKeepsDraggedCurrentWhileCombiningPreviousAndCurrentInTimelineOrder() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous", speaker: "S1")
        let current = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Current", speaker: "S2")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, current]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: previous.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [previous.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 60
        )

        model.mergeSubtitleSegments(proposal)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == current.id)
        #expect(model.subtitles[0].index == 1)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 2.0)
        #expect(model.subtitles[0].text == "Previous Current")
        #expect(model.subtitles[0].speaker == "S2")
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentsMergedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        #expect(recorder.events.last?.0 == "subtitle_segments_merged")
        #expect(recorder.events.last?.1["merged_segment_id"] == .string(current.id.uuidString))
        #expect(recorder.events.last?.1["target"] == .string("previous"))
        #expect(recorder.events.last?.1["dragged_segment_id"] == .string(current.id.uuidString))
        #expect(recorder.events.last?.1["covered_segment_id"] == .string(previous.id.uuidString))
        #expect(recorder.events.last?.1["proposed_start_frame"] == .int(0))
        #expect(recorder.events.last?.1["proposed_end_frame"] == .int(60))
        #expect(recorder.events.last?.1["presentation"] == .string("boundary"))
    }

    @Test func mergeSubtitleProposalKeepsDraggedCurrentWhileCombiningCurrentAndNextInTimelineOrder() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current", speaker: "S1")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next", speaker: "S2")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [current, next]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: current.id,
            rightSegmentID: next.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [next.id],
            draggedSegmentID: current.id,
            target: .next,
            proposedStartFrame: 0,
            proposedEndFrame: 60
        )

        model.mergeSubtitleSegments(proposal)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == current.id)
        #expect(model.subtitles[0].index == 1)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 2.0)
        #expect(model.subtitles[0].text == "Current Next")
        #expect(model.subtitles[0].speaker == "S1")
        #expect(model.selectedSubtitleID == current.id)
    }

    @Test func deleteCoveredSubtitleSegmentKeepsDraggedSegmentAndExpandsTiming() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, current]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: previous.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [previous.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 60
        )

        model.deleteCoveredSubtitleSegment(proposal)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == current.id)
        #expect(model.subtitles[0].index == 1)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 2.0)
        #expect(model.subtitles[0].text == "Current")
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentOverwriteAppliedMessage)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func deleteCoveredSubtitleSegmentLogsLongPressPresentation() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [current, next]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: current.id,
            rightSegmentID: next.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [next.id],
            draggedSegmentID: current.id,
            target: .next,
            proposedStartFrame: 0,
            proposedEndFrame: 60,
            presentation: .segmentLongPress
        )

        model.deleteCoveredSubtitleSegment(proposal)

        #expect(recorder.events.last?.0 == "subtitle_segment_overwrite_applied")
        #expect(recorder.events.last?.1["target"] == .string("next"))
        #expect(recorder.events.last?.1["presentation"] == .string("segmentLongPress"))
    }

    @Test func mergeSubtitleProposalUsesPreviewRowsForMultiCoveredGrowthAndKeepsOuterTrim() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let current = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Current", speaker: "S3")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, current]
        let previewRows = [
            SubtitleSegment(
                id: current.id,
                index: 1,
                start: 0.0,
                end: 4.0,
                text: current.text,
                speaker: current.speaker
            )
        ]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: first.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [first.id, second.id],
            selectedSegmentIDs: [first.id, second.id, current.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 120,
            previewSubtitles: previewRows
        )

        model.mergeSubtitleSegments(proposal)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == current.id)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 4.0)
        #expect(model.subtitles[0].text == "First Second Current")
        #expect(model.subtitles[0].speaker == "S3")
    }

    @Test func mergeSubtitleProposalForBlankManualAddRowStillMergesButOverwriteDoesNothing() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let blankAddRow = SubtitleSegment(
            index: 2,
            start: 1.5,
            end: 2.0,
            text: "",
            source: SubtitleSegment.manualAddRowSource
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, blankAddRow]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: previous.id,
            rightSegmentID: blankAddRow.id,
            keepSegmentID: blankAddRow.id,
            coveredSegmentIDs: [previous.id],
            draggedSegmentID: blankAddRow.id,
            isMergeOnly: true,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 60
        )

        model.deleteCoveredSubtitleSegment(proposal)

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles[0].id == previous.id)
        #expect(model.subtitles[1].id == blankAddRow.id)

        model.mergeSubtitleSegments(proposal)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == blankAddRow.id)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 2.0)
        #expect(model.subtitles[0].text == "Previous")
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentsMergedMessage)
    }

    @Test func overwriteSubtitleProposalUsesPreviewRowsForCoveredGrowth() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let outer = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Outer")
        let current = SubtitleSegment(index: 4, start: 4.0, end: 5.0, text: "Current")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, outer, current]
        let previewRows = [
            SubtitleSegment(id: first.id, index: 1, start: 0.0, end: 1.5, text: "First"),
            SubtitleSegment(id: current.id, index: 2, start: 1.5, end: 5.0, text: "Current")
        ]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: second.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [second.id, outer.id],
            selectedSegmentIDs: [second.id, outer.id, current.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 45,
            proposedEndFrame: 150,
            previewSubtitles: previewRows
        )

        model.deleteCoveredSubtitleSegment(proposal)

        #expect(model.subtitles.map(\.text) == ["First", "Current"])
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 1.5)
        #expect(model.subtitles[1].start == 1.5)
        #expect(model.subtitles[1].end == 5.0)
    }

    @Test func deleteSubtitleMergeProposalRemovesOnlyDeleteTargetSegment() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let trailing = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Trailing")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, current, trailing]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: first.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [first.id],
            selectedSegmentIDs: [first.id, current.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 30,
            proposedEndFrame: 120,
            previewSubtitles: []
        )

        model.selectSubtitle(current.id)
        model.deleteSubtitleMergeProposal(proposal)

        #expect(model.subtitles.map(\.text) == ["Current", "Trailing"])
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSelectionDeletedMessage)
    }

    @Test func deleteSubtitleMergeProposalWithMultipleCoveredSegmentsDeletesOnlyPrimaryTarget() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let current = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Current")
        let trailing = SubtitleSegment(index: 4, start: 3.0, end: 4.0, text: "Trailing")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, current, trailing]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: first.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [first.id, second.id],
            selectedSegmentIDs: [first.id, second.id, current.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 120,
            previewSubtitles: []
        )

        model.selectSubtitle(current.id)
        model.deleteSubtitleMergeProposal(proposal)

        #expect(model.subtitles.map(\.text) == ["Second", "Current", "Trailing"])
        #expect(model.selectedSubtitleID == current.id)
    }

    @Test func mergeSubtitleSelectionCombinesSelectedRowsIntoAnchorSegment() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, third]
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: second.id,
            selectedSegmentIDs: [first.id, second.id, third.id],
            targetSegmentID: third.id,
            direction: .next,
            startFrame: 0,
            endFrame: 90
        )

        model.mergeSubtitleSelection(selection)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == second.id)
        #expect(model.subtitles[0].index == 1)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 3.0)
        #expect(model.subtitles[0].text == "First Second Third")
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentsMergedMessage)
        #expect(recorder.events.last?.0 == "subtitle_segments_merged")
        #expect(recorder.events.last?.1["anchor_segment_id"] == .string(second.id.uuidString))
        #expect(recorder.events.last?.1["selection_count"] == .int(3))
        #expect(recorder.events.last?.1["presentation"] == .string("segmentLongPressSelection"))
    }

    @Test func overwriteSubtitleSelectionKeepsAnchorTextAndDeletesTheRest() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, third]
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: second.id,
            selectedSegmentIDs: [first.id, second.id, third.id],
            targetSegmentID: first.id,
            direction: .previous,
            startFrame: 0,
            endFrame: 90
        )

        model.overwriteSubtitleSelection(selection)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == second.id)
        #expect(model.subtitles[0].text == "Second")
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 3.0)
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentOverwriteAppliedMessage)
        #expect(recorder.events.last?.0 == "subtitle_segment_overwrite_applied")
        #expect(recorder.events.last?.1["deleted_segment_count"] == .int(2))
        #expect(recorder.events.last?.1["selection_count"] == .int(3))
        #expect(recorder.events.last?.1["presentation"] == .string("segmentLongPressSelection"))
    }

    @Test func deleteSubtitleSelectionRemovesSelectedRowsAndLogsDeletion() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        model.subtitles = [first, second, third]
        model.selectedSubtitleID = second.id
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: second.id,
            selectedSegmentIDs: [second.id, third.id],
            targetSegmentID: third.id,
            direction: .next,
            startFrame: 30,
            endFrame: 90
        )

        model.deleteSubtitleSelection(selection)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == first.id)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.statusMessage == AppUIStrings.subtitleSelectionDeletedMessage)
        #expect(recorder.events.last?.0 == "subtitle_selection_deleted")
        #expect(recorder.events.last?.1["selection_count"] == .int(2))
    }

    @Test func deleteSubtitleSelectionAlsoRemovesAnchorOnlySelectionWithoutException() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        model.subtitles = [first, second]
        model.selectedSubtitleID = first.id
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: first.id,
            selectedSegmentIDs: [first.id],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 0,
            endFrame: 30
        )

        model.deleteSubtitleSelection(selection)

        #expect(model.subtitles.map(\.id) == [second.id])
        #expect(model.selectedSubtitleID == nil)
        #expect(model.statusMessage == AppUIStrings.subtitleSelectionDeletedMessage)
    }

    @Test func undoSubtitleEditRestoresPreviousSubtitleState() {
        let model = ContentViewModel(previewMode: true)
        let originalSubtitles = model.subtitles
        let segmentID = model.subtitles[0].id

        model.updateSubtitleText(for: segmentID, to: "Undo target")
        model.undoSubtitleEdit()

        #expect(model.subtitles == originalSubtitles)
        #expect(model.canUndoSubtitleEdit == false)
        #expect(model.canRedoSubtitleEdit == true)
        #expect(model.statusMessage == AppUIStrings.subtitleUndoAppliedMessage)
        #expect(model.unsavedSubtitleChanges.isEmpty)
    }

    @Test func undoSubtitleEditPublishesFocusTargetForChangedSegment() {
        let model = ContentViewModel(previewMode: true)
        let changedSegment = model.subtitles[0]
        model.selectedSubtitleID = model.subtitles.last?.id

        model.updateSubtitleText(for: changedSegment.id, to: "Undo target")
        model.undoSubtitleEdit()

        let expectedRange = FrameClockSync.segmentFrameRange(for: changedSegment, fps: model.videoState.normalizedFPS)
        #expect(model.selectedSubtitleID == changedSegment.id)
        #expect(model.subtitleEditHistoryFocusTarget?.selectedSubtitleID == changedSegment.id)
        #expect(model.subtitleEditHistoryFocusTarget.map { expectedRange.contains($0.frame) } == true)
    }

    @Test func redoSubtitleEditRestoresUndoneSubtitleState() {
        let model = ContentViewModel(previewMode: true)
        let segmentID = model.subtitles[0].id

        model.updateSubtitleText(for: segmentID, to: "Redo target")
        model.undoSubtitleEdit()
        model.redoSubtitleEdit()

        #expect(model.subtitles[0].text == "Redo target")
        #expect(model.canUndoSubtitleEdit == true)
        #expect(model.canRedoSubtitleEdit == false)
        #expect(model.statusMessage == AppUIStrings.subtitleRedoAppliedMessage)
        #expect(model.unsavedSubtitleChanges.hasTextChange(for: segmentID))
    }

    @Test func redoSubtitleEditPublishesFocusTargetForChangedSegment() {
        let model = ContentViewModel(previewMode: true)
        let changedSegment = model.subtitles[0]
        model.selectedSubtitleID = model.subtitles.last?.id

        model.updateSubtitleText(for: changedSegment.id, to: "Redo target")
        model.undoSubtitleEdit()
        model.redoSubtitleEdit()

        let expectedRange = FrameClockSync.segmentFrameRange(for: model.subtitles[0], fps: model.videoState.normalizedFPS)
        #expect(model.selectedSubtitleID == changedSegment.id)
        #expect(model.subtitleEditHistoryFocusTarget?.selectedSubtitleID == changedSegment.id)
        #expect(model.subtitleEditHistoryFocusTarget.map { expectedRange.contains($0.frame) } == true)
    }

    @Test func undoSubtitleEditRestoresAddedAndDeletedRowsInOrder() {
        let model = ContentViewModel(previewMode: true)
        let originalSubtitles = model.subtitles
        let deletedID = model.subtitles[1].id

        model.addSubtitleRow()
        model.deleteSubtitleRow(for: deletedID)
        model.undoSubtitleEdit()
        #expect(model.subtitles.count == originalSubtitles.count + 1)
        #expect(model.subtitles.map(\.index) == Array(1...model.subtitles.count))

        model.undoSubtitleEdit()
        #expect(model.subtitles == originalSubtitles)
        #expect(model.canUndoSubtitleEdit == false)
        #expect(model.canRedoSubtitleEdit == true)
    }

    @Test func undoSubtitleEditReportsEmptyHistory() {
        let model = ContentViewModel(previewMode: true)

        model.undoSubtitleEdit()

        #expect(model.subtitles == SubtitleSegment.examples)
        #expect(model.canUndoSubtitleEdit == false)
        #expect(model.statusMessage == AppUIStrings.subtitleUndoUnavailableMessage)
    }

    @Test func redoSubtitleEditReportsEmptyHistory() {
        let model = ContentViewModel(previewMode: true)

        model.redoSubtitleEdit()

        #expect(model.subtitles == SubtitleSegment.examples)
        #expect(model.canRedoSubtitleEdit == false)
        #expect(model.statusMessage == AppUIStrings.subtitleRedoUnavailableMessage)
    }

    @Test func requestSRTExportShowsFreeAdGateBeforeExportSheet() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: true)
        let loggedModel = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let configuration = AdMobRuntimeConfiguration.current()

        model.requestSRTExport()
        loggedModel.requestSRTExport()
        let events = recorder.events

        #expect(model.isSRTExportPresented == false)
        #expect(model.srtExportAdGatePresentation?.placement == .srtExport)
        #expect(model.srtExportAdGatePresentation?.format == .shortInterstitial)
        #expect(model.srtExportAdGatePresentation?.adUnitID == configuration.saveInterstitialAdUnitID)
        #expect(model.srtExportAdGatePresentation?.changedSubtitleCount == 0)
        #expect(model.srtExportAdGatePresentation?.currentFilename == AppUIStrings.exportAdGateCurrentFileFallback)
        #expect(model.srtExportAdGatePresentation?.saveAsFilename == "edited_subtitles_00.srt")
        #expect(model.statusMessage == AppUIStrings.srtExportAdGateReadyMessage)
        #expect(model.srtExportDocument.content == SRTExport.contents(for: SubtitleSegment.examples))
        #expect(events.first?.0 == "srt_export_requested")
        #expect(events.first?.1["ad_placement"] == .string("srt_export"))
        #expect(events.first?.1["purchase_state"] == .string("free"))
        #expect(events.first?.1["ad_required"] == .bool(true))
        #expect(events.first?.1["ad_format"] == .string(MonetizationAdFormat.shortInterstitial.rawValue))
        #expect(events.first?.1["required_watch_seconds"] == .int(0))
        #expect(events.first?.1["voice_script_recording_count"] == .int(0))
    }

    @Test func continuingSRTExportAdGateCompletesPlaceholderAndOpensExporter() async {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let configuration = AdMobRuntimeConfiguration.current()
        model.subtitles = SubtitleSegment.examples

        model.requestSRTExport()
        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks()
        let events = recorder.events

        #expect(model.srtExportAdGatePresentation == nil)
        #expect(model.isSRTExportPresented == true)
        #expect(model.srtExportFilename == "edited_subtitles.srt")
        #expect(model.statusMessage == AppUIStrings.srtExportRequestedMessage)
        let adEvent = events.first { $0.0 == "ad_adapter_result" }
        #expect(adEvent?.1["provider"] == .string(AdMobAdapterProvider.admob.rawValue))
        #expect(adEvent?.1["placement"] == .string(MonetizationAdPlacement.srtExport.rawValue))
        #expect(adEvent?.1["ad_format"] == .string(MonetizationAdFormat.shortInterstitial.rawValue))
        #expect(adEvent?.1["ad_unit_id"] == .string(configuration.saveInterstitialAdUnitID))
        #expect(adEvent?.1["status"] == .string(AdMobAdapterResultStatus.completed.rawValue))
        #expect(adEvent?.1["purchase_state"] == .string("free"))
        #expect(adEvent?.1["context"] == .string("srt_export"))
    }

    @Test func unavailableSRTExportAdFallsBackToExporter() async {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            adMobAdServing: ImmediateAdMobAdServingProbe(showStatus: .unavailable, showMessage: "No ad to show."),
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.requestSRTExport()
        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks()

        #expect(model.srtExportAdGatePresentation == nil)
        #expect(model.isSRTExportPresented == true)
        #expect(model.statusMessage == AppUIStrings.srtExportRequestedMessage)
        #expect(recorder.events.contains { entry in
            entry.0 == "export_ad_gate_fallback_used"
                && entry.1["placement"] == .string(MonetizationAdPlacement.srtExport.rawValue)
                && entry.1["status"] == .string(AdMobAdapterResultStatus.unavailable.rawValue)
        })
    }

    @Test func internalBuildUnavailableSRTExportAdRetriesWithSampleInterstitial() async {
        let recorder = AutomationEventRecorder()
        let adProbe = SequencedAdMobAdServingProbe(statuses: [.unavailable, .completed])
        let model = ContentViewModel(
            previewMode: false,
            appEnvironment: AppEnvironment(
                environment: [
                    "AISS_APP_CHANNEL": "internal",
                    "AISS_ACCESS_MODE": "free"
                ]
            ),
            adMobAdServing: adProbe,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.requestSRTExport()
        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks(until: { model.isSRTExportPresented })

        let requests = adProbe.requests
        #expect(requests.count == 2)
        #expect(requests[0].adUnit?.adUnitID == AdMobRuntimeConfiguration.current().saveInterstitialAdUnitID)
        #expect(requests[0].adUnit?.isTestUnit == false)
        #expect(requests[1].adUnit?.adUnitID == AdMobRuntimeConfiguration.sampleInterstitialAdUnitID)
        #expect(requests[1].adUnit?.isTestUnit == true)
        #expect(model.isSRTExportPresented == true)
        #expect(recorder.events.contains { entry in
            entry.0 == "export_ad_gate_internal_sample_fallback_requested"
                && entry.1["placement"] == .string(MonetizationAdPlacement.srtExport.rawValue)
                && entry.1["sample_ad_unit_id"] == .string(AdMobRuntimeConfiguration.sampleInterstitialAdUnitID)
        })
    }

    @Test func unavailableSubtitleVideoExportAdFallsBackToExportPicker() async {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: true,
            adMobAdServing: ImmediateAdMobAdServingProbe(showStatus: .unavailable, showMessage: "No ad to show."),
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")]
        model.requestSubtitleVideoExport(
            styleSettings: model.subtitleStyleSettings,
            widthMode: .matchLoadedVideo,
            customWidth: nil
        )
        model.continueSubtitleVideoExportAfterAdGate()
        await waitForViewModelTasks(until: {
            model.subtitleVideoExportAdGatePresentation == nil || model.isSubtitleVideoExportPickerPresented
        })

        #expect(model.subtitleVideoExportAdGatePresentation == nil)
        #expect(model.isSubtitleVideoExportPickerPresented == true)
        #expect(recorder.events.contains { entry in
            entry.0 == "export_ad_gate_fallback_used"
                && entry.1["placement"] == .string(MonetizationAdPlacement.subtitleVideoExport.rawValue)
                && entry.1["status"] == .string(AdMobAdapterResultStatus.unavailable.rawValue)
        })
    }

    @Test func internalBuildUnavailableSubtitleVideoExportAdRetriesWithSampleRewardedAd() async {
        let recorder = AutomationEventRecorder()
        let adProbe = SequencedAdMobAdServingProbe(statuses: [.unavailable, .completed])
        let model = ContentViewModel(
            previewMode: true,
            appEnvironment: AppEnvironment(
                environment: [
                    "AISS_APP_CHANNEL": "internal",
                    "AISS_ACCESS_MODE": "free"
                ]
            ),
            adMobAdServing: adProbe,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")]
        model.requestSubtitleVideoExport(
            styleSettings: model.subtitleStyleSettings,
            widthMode: .matchLoadedVideo,
            customWidth: nil
        )
        model.continueSubtitleVideoExportAfterAdGate()
        await waitForViewModelTasks(until: {
            model.subtitleVideoExportAdGatePresentation == nil || model.isSubtitleVideoExportPickerPresented
        })

        let requests = adProbe.requests
        #expect(requests.count == 2)
        #expect(requests[0].adUnit?.adUnitID == AdMobRuntimeConfiguration.current().rewardedExportAdUnitID)
        #expect(requests[0].adUnit?.isTestUnit == false)
        #expect(requests[1].adUnit?.adUnitID == AdMobRuntimeConfiguration.sampleRewardedExportAdUnitID)
        #expect(requests[1].adUnit?.isTestUnit == true)
        #expect(model.isSubtitleVideoExportPickerPresented == true)
        #expect(recorder.events.contains { entry in
            entry.0 == "export_ad_gate_internal_sample_fallback_requested"
                && entry.1["placement"] == .string(MonetizationAdPlacement.subtitleVideoExport.rawValue)
                && entry.1["sample_ad_unit_id"] == .string(AdMobRuntimeConfiguration.sampleRewardedExportAdUnitID)
        })
    }

    @Test func premiumSRTExportPromptsForSpeakerColorSaveWhenSpeakerAssignmentsExist() async {
        let model = ContentViewModel(
            previewMode: false,
            monetizationState: .removeAdsActive,
            editorInterfaceSettings: EditorInterfaceSettings(subtitleSaveFormat: .speakerColorTags)
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello", speaker: "00")
        ]

        model.requestSRTExport()
        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks()

        #expect(model.subtitleSpeakerSavePrompt?.suggestedMode == .speakerColorTags)
        #expect(model.isSRTExportPresented == false)

        model.confirmSpeakerTaggedSRTSave(useSpeakerColors: true)

        #expect(model.subtitleSpeakerSavePrompt == nil)
        #expect(model.isSRTExportPresented == true)
        #expect(model.srtExportDocument.content.contains("<font color=\"#579DFF\">Hello</font>"))
    }

    @Test func freeFCPXMLExportStopsAtPremiumRequirement() {
        let model = ContentViewModel(previewMode: true)

        model.requestFCPXMLExport()

        #expect(model.isSRTExportPresented == false)
        #expect(model.isFCPXMLExportPickerPresented == false)
        #expect(model.statusMessage == AppUIStrings.fcpxmlExportPremiumRequiredMessage)
    }

    @Test func premiumFCPXMLExportAutoSavesSRTSidecarBeforeProjectExport() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let videoURL = directory.appendingPathComponent("Clip One.mov")
        try Data([0x00, 0x01]).write(to: videoURL)
        let model = ContentViewModel(previewMode: true, monetizationState: .removeAdsActive)
        model.selectedVideoURL = videoURL
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")]

        model.requestFCPXMLExport()

        let preparedURL = try #require(model.fcpxmlExportPreparedURL)
        let exportURLs = model.fcpxmlExportPreparedExportURLs
        let sidecarURL = try #require(exportURLs.first { $0.pathExtension.lowercased() == "srt" })
        let copiedVideoURL = try #require(exportURLs.first { $0.pathExtension.lowercased() == "mov" })
        let sidecar = try String(contentsOf: sidecarURL, encoding: .utf8)
        let xml = try String(contentsOf: preparedURL, encoding: .utf8)

        #expect(model.isSRTExportPresented == false)
        #expect(model.isFCPXMLExportPickerPresented == true)
        #expect(preparedURL.pathExtension == "fcpxml")
        #expect(exportURLs == [preparedURL, sidecarURL, copiedVideoURL])
        #expect(preparedURL.deletingLastPathComponent() == sidecarURL.deletingLastPathComponent())
        #expect(preparedURL.deletingLastPathComponent() == copiedVideoURL.deletingLastPathComponent())
        #expect(copiedVideoURL != videoURL)
        #expect(try Data(contentsOf: copiedVideoURL) == Data([0x00, 0x01]))
        #expect(sidecar.contains("Hello"))
        #expect(xml.contains(sidecarURL.absoluteString.replacingOccurrences(of: "&", with: "&amp;")))
        #expect(xml.contains(#"<media-rep kind="original-media" src="Clip%20One.mov"/>"#))
        #expect(!xml.contains(videoURL.absoluteString.replacingOccurrences(of: "&", with: "&amp;")))

        model.handleFCPXMLExportPickerCompletion(.success(exportURLs))
        #expect(FileManager.default.fileExists(atPath: sidecarURL.path) == false)
        #expect(FileManager.default.fileExists(atPath: copiedVideoURL.path) == false)
        #expect(FileManager.default.fileExists(atPath: videoURL.path) == true)
    }

    @Test func premiumFCPXMLIncludeVideoReportsInProgressStateBeforePickerPresentation() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let videoURL = directory.appendingPathComponent("Clip Large.mov")
        try Data(repeating: 0x5A, count: 96_000_000).write(to: videoURL)

        let model = ContentViewModel(previewMode: true, monetizationState: .removeAdsActive)
        model.selectedVideoURL = videoURL
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")]

        model.requestFCPXMLExport()

        var observedInProgressState = false
        for _ in 0..<120 {
            if model.isSubtitleVideoExportInProgress,
               model.subtitleVideoExportOperation == .fcpxmlIncludeVideo,
               model.subtitleVideoExportProgress > 0,
               model.isFCPXMLExportPickerPresented == false {
                observedInProgressState = true
                break
            }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }

        #expect(observedInProgressState)

        for _ in 0..<240 where model.isFCPXMLExportPickerPresented == false {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }

        let preparedURL = try #require(model.fcpxmlExportPreparedURL)
        let exportURLs = model.fcpxmlExportPreparedExportURLs
        #expect(model.isSubtitleVideoExportInProgress == false)
        #expect(model.subtitleVideoExportOperation == nil)
        #expect(model.subtitleVideoExportProgress == 0)
        #expect(model.isFCPXMLExportPickerPresented == true)
        #expect(preparedURL.pathExtension == "fcpxml")
        #expect(exportURLs.count == 3)
    }

    @Test func premiumFCPXMLExportExcludeVideoPreparesSubtitleOnlyProjectAutomatically() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let videoURL = directory.appendingPathComponent("clip.mov")
        try Data([0x00, 0x01]).write(to: videoURL)
        let model = ContentViewModel(previewMode: true, monetizationState: .removeAdsActive)
        model.selectedVideoURL = videoURL
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Caption")]

        model.requestFCPXMLExport(videoMode: .excludeVideo)

        let preparedURL = try #require(model.fcpxmlExportPreparedURL)
        let exportURLs = model.fcpxmlExportPreparedExportURLs
        let sidecarURL = try #require(exportURLs.first { $0.pathExtension.lowercased() == "srt" })
        let xml = try String(contentsOf: preparedURL, encoding: .utf8)
        #expect(model.isFCPXMLExportPickerPresented == true)
        #expect(preparedURL.pathExtension == "fcpxml")
        #expect(exportURLs == [preparedURL, sidecarURL])
        #expect(xml.contains(#"<fcpxml version="1.10">"#))
        #expect(!xml.contains(videoURL.absoluteString.replacingOccurrences(of: "&", with: "&amp;")))
        #expect(!xml.contains("<media-rep "))
        #expect(xml.contains("<gap "))
        #expect(xml.contains("<caption lane=\"1\""))

        model.handleFCPXMLExportPickerCompletion(.success(exportURLs))
    }

    @Test func freeSRTExportSkipsSpeakerColorSavePromptAndExportsPlainSRT() async {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello", speaker: "00")
        ]

        model.requestSRTExport()
        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks()

        #expect(model.subtitleSpeakerSavePrompt == nil)
        #expect(model.isSRTExportPresented == true)
        #expect(!model.srtExportDocument.content.contains("<font color="))
    }

    @Test func continuingSRTExportDirectlySavesLoadedSRTFile() async throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let fixture = try makePairedFixture(stem: "direct_save")

        model.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Saved over current file")

        model.requestSRTExport()
        #expect(model.srtExportAdGatePresentation?.currentFilename == "direct_save.srt")
        #expect(model.srtExportAdGatePresentation?.saveAsFilename == "direct_save_00.srt")

        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks()

        let saved = try String(contentsOf: fixture.srtURL, encoding: .utf8)
        #expect(saved.contains("Saved over current file"))
        #expect(model.isSRTExportPresented == false)
        #expect(model.srtExportAdGatePresentation == nil)
        #expect(model.statusMessage == AppUIStrings.srtExportCompletedMessage("direct_save.srt"))
        #expect(model.unsavedSubtitleChanges.isEmpty)
        let saveEvent = recorder.events.first { $0.0 == "srt_export_completed" }
        #expect(saveEvent?.1["filename"] == .string("direct_save.srt"))
        #expect(saveEvent?.1["save_action"] == .string("save"))
        #expect(saveEvent?.1["save_mode"] == .string("direct"))
    }

    @Test func directSaveWritesSubtitleMetadataSidecarAndReloadRestoresSpeakerAvatarState() async throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "direct_save_metadata")
        let avatarToken = SpeakerAvatarCatalog.assetToken(for: "imported-demo")

        model.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Line 1\nLine 2")
        model.assignNextSpeaker(to: firstID, lineIndex: 0, lineCount: 2)
        model.assignNextSpeaker(to: firstID, lineIndex: 1, lineCount: 2)
        model.assignNextSpeaker(to: firstID, lineIndex: 1, lineCount: 2)

        var style = model.subtitleStyleSettings
        style.speakerS1Prefix = "[A]"
        style.speakerS2Prefix = "[B]"
        style.speakerS1Image = avatarToken
        style.speakerS2Image = "mic.fill"
        style.speakerS1AvatarCropMode = .original
        model.applySubtitleStyleSettings(style)

        model.requestSRTExport()
        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks()

        let sidecarURL = SubtitleMetadataSidecar.sidecarURL(forSRTURL: fixture.srtURL)
        let sidecar = try #require(try SubtitleMetadataSidecar.loadIfPresent(alongside: fixture.srtURL))
        #expect(FileManager.default.fileExists(atPath: sidecarURL.path))
        #expect(sidecar.styleSettings.speakerS1Prefix == "[A]")
        #expect(sidecar.styleSettings.speakerS1Image == avatarToken)

        let reopened = ContentViewModel(previewMode: false)
        reopened.handleImportResult(.success([fixture.srtURL]))

        #expect(reopened.subtitleStyleSettings.speakerS1Prefix == "[A]")
        #expect(reopened.subtitleStyleSettings.speakerS2Prefix == "[B]")
        #expect(reopened.subtitleStyleSettings.speakerS1Image == avatarToken)
        #expect(reopened.subtitles.first?.resolvedSpeakerLineAssignments(lineCount: 2) == ["00", "01"])
    }

    @Test func premiumDirectSaveCanWriteSpeakerColorTaggedSRT() async throws {
        let model = ContentViewModel(
            previewMode: false,
            monetizationState: .removeAdsActive,
            editorInterfaceSettings: EditorInterfaceSettings(subtitleSaveFormat: .speakerColorTags)
        )
        let fixture = try makePairedFixture(stem: "speaker_color_direct_save")

        model.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Line 1\nLine 2")
        model.assignNextSpeaker(to: firstID, lineIndex: 0, lineCount: 2)
        model.assignNextSpeaker(to: firstID, lineIndex: 1, lineCount: 2)
        model.assignNextSpeaker(to: firstID, lineIndex: 1, lineCount: 2)

        model.requestSRTExport()
        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks()
        model.confirmSpeakerTaggedSRTSave(useSpeakerColors: true)
        await waitForViewModelTasks()

        let saved = try String(contentsOf: fixture.srtURL, encoding: .utf8)
        #expect(saved.contains("<font color=\"#579DFF\">Line 1</font>"))
        #expect(saved.contains("<font color=\"#75C76B\">Line 2</font>"))
    }

    @Test func dirtySubtitleChangesWriteAutosaveBackupAfterDebounce() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let model = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory),
            subtitleAutosaveDebounceInterval: 0
        )
        let fixture = try makePairedFixture(stem: "autosave_debounce")

        model.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Autosave debounce text")
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        let files = autosaveFiles(in: backupDirectory)
        let srtURL = try #require(files.srtURL)
        let metadataURL = try #require(files.metadataURL)
        let savedContent = try String(contentsOf: srtURL, encoding: .utf8)
        let metadata = try loadAutosaveMetadata(from: metadataURL)

        #expect(savedContent.contains("Autosave debounce text"))
        #expect(metadata.trigger == "debounce")
        #expect(metadata.sourceDisplayName == "autosave_debounce.srt")
        #expect(metadata.subtitleCount == 1)
        #expect(metadata.changedSegmentCount == 1)
    }

    @Test func styleOnlyChangesWriteAutosaveBackupWithSubtitleMetadataSnapshot() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let model = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory),
            subtitleAutosaveDebounceInterval: 0
        )
        let fixture = try makePairedFixture(stem: "autosave_style_only")
        let avatarToken = SpeakerAvatarCatalog.assetToken(for: "autosave-avatar")

        model.handleImportResult(.success([fixture.srtURL]))
        var style = model.subtitleStyleSettings
        style.speakerS1Prefix = "[Voice]"
        style.speakerS1Image = avatarToken
        model.applySubtitleStyleSettings(style)
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        let metadataURL = try #require(autosaveFiles(in: backupDirectory).metadataURL)
        let metadata = try loadAutosaveMetadata(from: metadataURL)

        #expect(metadata.trigger == "debounce")
        #expect(metadata.subtitleMetadata?.styleSettings.speakerS1Prefix == "[Voice]")
        #expect(metadata.subtitleMetadata?.styleSettings.speakerS1Image == avatarToken)
    }

    @Test func backgroundFlushWritesAutosaveBackupBeforeDebounce() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let model = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory),
            subtitleAutosaveDebounceInterval: 300
        )
        let fixture = try makePairedFixture(stem: "autosave_background")

        model.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Background flush text")
        model.flushAutosaveBackupIfNeeded()
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        let files = autosaveFiles(in: backupDirectory)
        let srtURL = try #require(files.srtURL)
        let metadataURL = try #require(files.metadataURL)
        let savedContent = try String(contentsOf: srtURL, encoding: .utf8)
        let metadata = try loadAutosaveMetadata(from: metadataURL)

        #expect(savedContent.contains("Background flush text"))
        #expect(metadata.trigger == "background")
        #expect(metadata.sourceDisplayName == "autosave_background.srt")
    }

    @Test func directSaveRemovesAutosaveBackupFiles() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let model = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory),
            subtitleAutosaveDebounceInterval: 0
        )
        let fixture = try makePairedFixture(stem: "autosave_cleanup")

        model.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Cleanup after save")
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        model.requestSRTExport()
        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks()

        let files = autosaveFiles(in: backupDirectory)
        #expect(files.srtURL == nil)
        #expect(files.metadataURL == nil)
    }

    @Test func loadingReplacementSRTFlushesAutosaveBackupForPreviousSession() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let model = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory),
            subtitleAutosaveDebounceInterval: 300
        )
        let originalFixture = try makePairedFixture(stem: "autosave_original")
        let replacementFixture = try makePairedFixture(stem: "autosave_replacement")

        model.handleImportResult(.success([originalFixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Original session backup text")
        #expect(model.loadSrt(from: replacementFixture.srtURL))
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        let files = autosaveFiles(in: backupDirectory)
        let srtURL = try #require(files.srtURL)
        let metadataURL = try #require(files.metadataURL)
        let savedContent = try String(contentsOf: srtURL, encoding: .utf8)
        let metadata = try loadAutosaveMetadata(from: metadataURL)

        #expect(savedContent.contains("Original session backup text"))
        #expect(metadata.trigger == "import_replace")
        #expect(metadata.sourceDisplayName == "autosave_original.srt")
        #expect(model.selectedSrtURL?.lastPathComponent == "autosave_replacement.srt")
    }

    @Test func nextLaunchShowsAutosaveRecoveryPrompt() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory)
        let firstLaunch = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveDebounceInterval: 0
        )
        let fixture = try makePairedFixture(stem: "autosave_recovery_prompt")

        firstLaunch.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(firstLaunch.subtitles.first?.id)
        firstLaunch.updateSubtitleText(for: firstID, to: "Recovered prompt text")
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        let secondLaunch = ContentViewModel(
            previewMode: false,
            removeAdsEntitlementRestorer: { Task { RemoveAdsStoreKitResult(status: .notPurchased) } },
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveRecoveryEnabled: true
        )
        secondLaunch.onAppear()
        await waitForViewModelTasks(until: {
            secondLaunch.subtitleAutosaveRecoveryPrompt != nil
        })

        let prompt = try #require(secondLaunch.subtitleAutosaveRecoveryPrompt)
        #expect(prompt.sourceDisplayName == "autosave_recovery_prompt.srt")
        #expect(prompt.subtitleCount == 1)
        #expect(prompt.changedSegmentCount == 1)
    }

    @Test func launchInterstitialFinishesBeforeAutosaveRecoveryPromptAppears() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory)
        let firstLaunch = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveDebounceInterval: 0
        )
        let fixture = try makePairedFixture(stem: "autosave_after_launch_ad")

        firstLaunch.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(firstLaunch.subtitles.first?.id)
        firstLaunch.updateSubtitleText(for: firstID, to: "Recovered after launch ad")
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        let adProbe = SuspendedAdMobAdServingProbe()
        let secondLaunch = ContentViewModel(
            previewMode: false,
            removeAdsEntitlementRestorer: { Task { RemoveAdsStoreKitResult(status: .notPurchased) } },
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            adMobAdServing: adProbe,
            launchInterstitialPresentationOverride: true,
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveRecoveryEnabled: true
        )

        secondLaunch.onAppear()
        await waitForViewModelTasks(until: {
            secondLaunch.isLaunchInterstitialBlocking && adProbe.showCallCount == 1
        })

        #expect(secondLaunch.isLaunchInterstitialBlocking)
        #expect(secondLaunch.subtitleAutosaveRecoveryPrompt == nil)

        adProbe.completeShow()
        await waitForViewModelTasks(until: {
            secondLaunch.subtitleAutosaveRecoveryPrompt != nil
        })

        let prompt = try #require(secondLaunch.subtitleAutosaveRecoveryPrompt)
        #expect(secondLaunch.isLaunchInterstitialBlocking == false)
        #expect(prompt.sourceDisplayName == "autosave_after_launch_ad.srt")
    }

    @Test func restoringAutosaveRecoveryLoadsBackupAndKeepsUnsavedState() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory)
        let firstLaunch = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveDebounceInterval: 0
        )
        let fixture = try makePairedFixture(stem: "autosave_recovery_restore")

        firstLaunch.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(firstLaunch.subtitles.first?.id)
        firstLaunch.updateSubtitleText(for: firstID, to: "Recovered restore text")
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        let secondLaunch = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveRecoveryEnabled: true
        )
        secondLaunch.onAppear()
        secondLaunch.restoreSubtitleAutosaveRecovery()
        await waitForViewModelTasks()

        #expect(secondLaunch.subtitleAutosaveRecoveryPrompt == nil)
        #expect(secondLaunch.subtitles.first?.text == "Recovered restore text")
        #expect(secondLaunch.selectedSrtURL?.lastPathComponent == "autosave_recovery_restore.srt")
        #expect(secondLaunch.unsavedSubtitleChanges.isEmpty == false)
        #expect(secondLaunch.statusMessage == AppUIStrings.subtitleAutosaveRecoveryAppliedMessage)
    }

    @Test func restoringAutosaveRecoveryAlsoRestoresSpeakerAvatarMetadata() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory)
        let firstLaunch = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveDebounceInterval: 0
        )
        let fixture = try makePairedFixture(stem: "autosave_recovery_metadata")
        let avatarToken = SpeakerAvatarCatalog.assetToken(for: "restore-avatar")

        firstLaunch.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(firstLaunch.subtitles.first?.id)
        firstLaunch.updateSubtitleText(for: firstID, to: "Speaker one\nSpeaker two")
        firstLaunch.assignNextSpeaker(to: firstID, lineIndex: 0, lineCount: 2)
        firstLaunch.assignNextSpeaker(to: firstID, lineIndex: 1, lineCount: 2)
        firstLaunch.assignNextSpeaker(to: firstID, lineIndex: 1, lineCount: 2)
        var style = firstLaunch.subtitleStyleSettings
        style.speakerS1Prefix = "[S1]"
        style.speakerS2Prefix = "[S2]"
        style.speakerS1Image = avatarToken
        firstLaunch.applySubtitleStyleSettings(style)
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        let secondLaunch = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveRecoveryEnabled: true
        )
        secondLaunch.onAppear()
        secondLaunch.restoreSubtitleAutosaveRecovery()
        await waitForViewModelTasks()

        #expect(secondLaunch.subtitleStyleSettings.speakerS1Prefix == "[S1]")
        #expect(secondLaunch.subtitleStyleSettings.speakerS2Prefix == "[S2]")
        #expect(secondLaunch.subtitleStyleSettings.speakerS1Image == avatarToken)
        #expect(secondLaunch.subtitles.first?.resolvedSpeakerLineAssignments(lineCount: 2) == ["00", "01"])
    }

    @Test func savingRestoredAutosaveRecoveryRemovesBackupFiles() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory)
        let firstLaunch = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveDebounceInterval: 0
        )
        let fixture = try makePairedFixture(stem: "autosave_recovery_cleanup")

        firstLaunch.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(firstLaunch.subtitles.first?.id)
        firstLaunch.updateSubtitleText(for: firstID, to: "Recovered cleanup text")
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        let secondLaunch = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveRecoveryEnabled: true
        )
        secondLaunch.onAppear()
        secondLaunch.restoreSubtitleAutosaveRecovery()
        secondLaunch.requestSRTExport()
        secondLaunch.continueSRTExportAfterAdGate()
        await waitForViewModelTasks()

        let saved = try String(contentsOf: fixture.srtURL, encoding: .utf8)
        let files = autosaveFiles(in: backupDirectory)
        #expect(saved.contains("Recovered cleanup text"))
        #expect(files.srtURL == nil)
        #expect(files.metadataURL == nil)
    }

    @Test func continuingSRTExportDirectSaveAlsoExportsVoiceScriptRecordingsToSiblingFolder() async throws {
        let recorder = AutomationEventRecorder()
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let fixture = try makePairedFixture(stem: "voice_export")
        model.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)

        model.startVoiceScriptAuthoring(preferredSegmentID: firstID)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 220_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("Recorded line", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()

        model.requestSRTExport()
        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks()

        let outputDirectory = fixture.directory.appending(path: "voice_export", directoryHint: .isDirectory)
        let exportedFile = outputDirectory.appending(path: "voice_export_00.m4a")
        #expect(FileManager.default.fileExists(atPath: outputDirectory.path()))
        #expect(FileManager.default.fileExists(atPath: exportedFile.path()))

        let exportEvent = recorder.events.first { $0.0 == "voice_script_recordings_exported" }
        #expect(exportEvent?.1["save_action"] == .string("save"))
        #expect(exportEvent?.1["save_mode"] == .string("direct"))
        #expect(exportEvent?.1["recording_count"] == .int(1))
        #expect(exportEvent?.1["status"] == .string("ok"))
    }

    @Test func saveAsUsesNextNumberedFilenameAndOpensExporter() async throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "save_as")
        let numberedCopyURL = fixture.directory.appending(path: "save_as_00.srt")
        try "existing".write(to: numberedCopyURL, atomically: true, encoding: .utf8)

        model.handleImportResult(.success([fixture.srtURL]))

        model.requestSRTExport()
        #expect(model.srtExportAdGatePresentation?.currentFilename == "save_as.srt")
        #expect(model.srtExportAdGatePresentation?.saveAsFilename == "save_as_01.srt")

        model.continueSRTSaveAsAfterAdGate()
        await waitForViewModelTasks()

        #expect(model.srtExportAdGatePresentation == nil)
        #expect(model.isSRTExportPresented == true)
        #expect(model.srtExportFilename == "save_as_01.srt")
        #expect(model.statusMessage == AppUIStrings.srtExportRequestedMessage)
    }

    @Test func cancellingSRTExportAdGateRestoresPreviousStatus() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.statusMessage = "Editing"

        model.requestSRTExport()
        model.cancelSRTExportAdGate()
        let events = recorder.events

        #expect(model.srtExportAdGatePresentation == nil)
        #expect(model.isSRTExportPresented == false)
        #expect(model.statusMessage == "Editing")
        #expect(events.last?.0 == "srt_export_ad_gate_cancelled")
        #expect(events.last?.1["status"] == .string("cancelled"))
    }

    @Test func removeAdsStateUpdatesPurchaseLabelAndKeepsSaveSummaryWithoutAds() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.updateMonetizationState(.removeAdsActive)
        let events = recorder.events

        #expect(model.monetizationState == .removeAdsActive)
        #expect(model.purchaseStateLabel == AppUIStrings.purchaseStateRemoveAdsTitle)
        #expect(model.srtExportAdDecision.shouldShowAd == false)
        #expect(model.srtExportAdDecision.format == .none)
        model.requestSRTExport()
        #expect(model.srtExportAdGatePresentation == nil)
        #expect(model.isSRTExportPresented == true)
        #expect(model.statusMessage == AppUIStrings.srtExportRequestedMessage)
        #expect(events.first?.0 == "purchase_state_changed")
        #expect(events.first?.1["entitlement"] == .string("remove_ads"))
        #expect(events.first?.1["state"] == .string("active"))
        #expect(events.first?.1["purchase_state"] == .string("remove_ads"))
        #expect(events.first?.1["ads_removed"] == .bool(true))
        #expect(events.first?.1["srt_export_ad_required"] == .bool(false))
        #expect(events.first?.1["srt_export_ad_format"] == .string(MonetizationAdFormat.none.rawValue))
    }

    @Test func storeKitRemoveAdsResultUpdatesStateAndLogsAdSuppression() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.applyRemoveAdsStoreKitResult(.init(status: .purchased))
        let events = recorder.events

        #expect(model.monetizationState == .removeAdsActive)
        #expect(model.statusMessage == AppUIStrings.removeAdsPurchaseActiveMessage)
        #expect(model.srtExportAdDecision.shouldShowAd == false)
        #expect(events.map(\.0).contains("purchase_state_changed"))
        #expect(events.map(\.0).contains("remove_ads_storekit_result"))
        let resultEvent = events.first { $0.0 == "remove_ads_storekit_result" }
        #expect(resultEvent?.1["product_id"] == .string(RemoveAdsStoreKitProduct.productID))
        #expect(resultEvent?.1["status"] == .string(RemoveAdsStoreKitStatus.purchased.rawValue))
        #expect(resultEvent?.1["entitlement_state"] == .string(MonetizationEntitlementStatus.active.rawValue))
        #expect(resultEvent?.1["purchase_state"] == .string("remove_ads"))
        #expect(resultEvent?.1["ads_removed"] == .bool(true))
        #expect(resultEvent?.1["srt_export_ad_required"] == .bool(false))
    }

    @Test func removeAdsStateHidesTopBannerAndSkipsTopBannerAds() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        #expect(model.homeBannerAdPresentation.isVisible == true)

        model.updateMonetizationState(.removeAdsActive)

        #expect(model.homeBannerAdPresentation.isVisible == false)
        #expect(model.homeBannerAdPresentation.purchaseState == "remove_ads")
        #expect(model.homeBannerAdPresentation.format == .none)
        #expect(model.homeBannerAdPresentation.provider == .placeholder)
        #expect(model.homeBannerAdPresentation.adUnitID.isEmpty)

        model.requestSRTExport()

        #expect(model.srtExportAdGatePresentation == nil)
        #expect(model.isSRTExportPresented == true)
        #expect(recorder.events.contains { entry in
            entry.0 == "srt_export_requested"
                && entry.1["purchase_state"] == .string("remove_ads")
                && entry.1["ad_required"] == .bool(false)
                && entry.1["ad_format"] == .string(MonetizationAdFormat.none.rawValue)
        })
    }

    @Test func storeKitPendingOrCancelledRemoveAdsDoesNotRemoveAds() {
        let pendingModel = ContentViewModel(previewMode: false)
        pendingModel.applyRemoveAdsStoreKitResult(.init(status: .pending))

        #expect(pendingModel.monetizationState.removeAdsStatus == .pending)
        #expect(pendingModel.monetizationState.removesAds == false)
        #expect(pendingModel.statusMessage == AppUIStrings.removeAdsPurchasePendingMessage)
        #expect(pendingModel.srtExportAdDecision.shouldShowAd == true)

        let cancelledModel = ContentViewModel(previewMode: false)
        cancelledModel.applyRemoveAdsStoreKitResult(.init(status: .userCancelled))

        #expect(cancelledModel.monetizationState == .free)
        #expect(cancelledModel.statusMessage == AppUIStrings.removeAdsPurchaseCancelledMessage)
        #expect(cancelledModel.srtExportAdDecision.shouldShowAd == true)
    }

    @Test func onAppearLoadsPremiumProductPresentationOnce() async {
        let productProbe = RemoveAdsProductLoadProbe(
            result: RemoveAdsStoreKitProductLoadResult(
                status: .productLoaded,
                product: RemoveAdsProductPresentation(
                    productID: RemoveAdsStoreKitProduct.productID,
                    displayName: "Premium",
                    description: "Unlock everything in this build.",
                    displayPrice: "9.99"
                )
            )
        )
        let restoreProbe = RemoveAdsEntitlementRestoreProbe(result: .init(status: .notPurchased))
        let model = ContentViewModel(
            previewMode: false,
            removeAdsProductLoader: { productProbe.loadTask() },
            removeAdsEntitlementRestorer: { restoreProbe.restoreTask() },
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } }
        )

        model.onAppear()
        await waitForViewModelTasks()
        model.onAppear()
        await waitForViewModelTasks()

        #expect(productProbe.callCount == 1)
        #expect(model.premiumProductPresentation.displayName == "Premium")
        #expect(model.premiumProductPresentation.description == "Unlock everything in this build.")
        #expect(model.premiumProductPresentation.displayPrice == "9.99")
    }

    @Test func manualPremiumPurchaseUnlocksImmediatelyFromPopupPath() async {
        let purchaseProbe = RemoveAdsPurchaseProbe(result: .init(status: .purchased))
        let model = ContentViewModel(
            previewMode: false,
            removeAdsEntitlementPurchaser: { purchaseProbe.purchaseTask() },
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } }
        )

        model.purchaseRemoveAdsEntitlement()

        #expect(model.isPremiumPurchaseInProgress == true)
        await waitForViewModelTasks()

        #expect(purchaseProbe.callCount == 1)
        #expect(model.isPremiumPurchaseInProgress == false)
        #expect(model.monetizationState == .removeAdsActive)
        #expect(model.statusMessage == AppUIStrings.removeAdsPurchaseActiveMessage)
    }

    @Test func onAppearRestoresRemoveAdsEntitlementOnceAndSuppressesAds() async {
        let recorder = AutomationEventRecorder()
        let restoreProbe = RemoveAdsEntitlementRestoreProbe(result: .init(status: .restored))
        let updateProbe = RemoveAdsTransactionUpdateProbe()
        let model = ContentViewModel(
            previewMode: false,
            removeAdsEntitlementRestorer: { restoreProbe.restoreTask() },
            removeAdsTransactionUpdates: { updateProbe.stream() },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.onAppear()
        await waitForViewModelTasks()
        model.onAppear()
        await waitForViewModelTasks()
        let events = recorder.events

        #expect(restoreProbe.callCount == 1)
        #expect(model.monetizationState.removeAdsStatus == .active)
        #expect(model.monetizationState.source == .restoredPurchase)
        #expect(model.srtExportAdDecision.shouldShowAd == false)
        #expect(events.filter { $0.0 == "remove_ads_entitlement_restore_started" }.count == 1)
        #expect(events.filter { $0.0 == "remove_ads_transaction_updates_started" }.count == 1)

        let resultEvent = events.last { $0.0 == "remove_ads_storekit_result" }
        #expect(resultEvent?.1["status"] == .string(RemoveAdsStoreKitStatus.restored.rawValue))
        #expect(resultEvent?.1["context"] == .string("launch"))
        #expect(resultEvent?.1["ads_removed"] == .bool(true))
        #expect(resultEvent?.1["srt_export_ad_required"] == .bool(false))
    }

    @Test func launchEntitlementRestoreDoesNotReplaceDefaultStatusWhenNoPurchaseFound() async {
        let recorder = AutomationEventRecorder()
        let restoreProbe = RemoveAdsEntitlementRestoreProbe(result: .init(status: .notPurchased))
        let model = ContentViewModel(
            previewMode: false,
            removeAdsEntitlementRestorer: { restoreProbe.restoreTask() },
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.onAppear()
        await waitForViewModelTasks()
        let events = recorder.events

        #expect(model.monetizationState == .free)
        #expect(model.statusMessage == AppUIStrings.defaultStatusMessage)
        #expect(events.contains { $0.0 == "remove_ads_storekit_result" })
        #expect(!events.contains { $0.0 == "purchase_state_changed" })
        let resultEvent = events.last { $0.0 == "remove_ads_storekit_result" }
        #expect(resultEvent?.1["status"] == .string(RemoveAdsStoreKitStatus.notPurchased.rawValue))
        #expect(resultEvent?.1["context"] == .string("launch"))
    }

    @Test func transactionUpdateRefreshesRemoveAdsAfterLaunch() async {
        let recorder = AutomationEventRecorder()
        let restoreProbe = RemoveAdsEntitlementRestoreProbe(result: .init(status: .notPurchased))
        let updateProbe = RemoveAdsTransactionUpdateProbe()
        let model = ContentViewModel(
            previewMode: false,
            removeAdsEntitlementRestorer: { restoreProbe.restoreTask() },
            removeAdsTransactionUpdates: { updateProbe.stream() },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.onAppear()
        await waitForViewModelTasks()
        updateProbe.yield(.init(status: .purchased))
        await waitForViewModelTasks()
        let events = recorder.events

        #expect(model.monetizationState == .removeAdsActive)
        #expect(model.statusMessage == AppUIStrings.removeAdsPurchaseActiveMessage)
        #expect(model.srtExportAdDecision.shouldShowAd == false)
        let resultEvent = events.last { $0.0 == "remove_ads_storekit_result" }
        #expect(resultEvent?.1["status"] == .string(RemoveAdsStoreKitStatus.purchased.rawValue))
        #expect(resultEvent?.1["context"] == .string("transaction_update"))
    }

    @Test func exitEditorSessionClearsLoadedWorkspaceState() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = SubtitleSegment.examples
        model.selectedSrtURL = URL(fileURLWithPath: "/tmp/sample.srt")
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/sample.mp4")
        model.waveformPeaks = [0.2, 0.7, 0.1]
        model.loadVideo(from: URL(fileURLWithPath: "/tmp/sample.mp4"))
        model.waveformCache = WaveformLowResolutionCache.build(
            peaks: model.waveformPeaks,
            duration: 1,
            fps: 30,
            sourceID: "sample.mp4"
        )
        model.videoState = .preview
        model.isPlaying = true
        model.isSRTExportPresented = true
        model.updateSubtitleText(for: SubtitleSegment.examples[0].id, to: "Exit undo source")
        model.undoSubtitleEdit()

        model.exitEditorSession()

        #expect(model.subtitles.isEmpty)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.selectedSrtURL == nil)
        #expect(model.selectedVideoURL == nil)
        #expect(model.waveformPeaks.isEmpty)
        #expect(model.waveformCache.isEmpty)
        #expect(model.waveformLoadState == .idle)
        #expect(model.waveformSpeechRanges.isEmpty)
        #expect(model.waveformSpeechRegionLoadState == .idle)
        #expect(model.videoState == .empty)
        #expect(model.isPlaying == false)
        #expect(model.isSRTExportPresented == false)
        #expect(model.canUndoSubtitleEdit == false)
        #expect(model.canRedoSubtitleEdit == false)
        #expect(model.statusMessage == AppUIStrings.editorExitedMessage)
        #expect(model.isHomeScreen == true)
    }

    @Test func waveformLoadingStateCommitsAsyncCacheWithoutBlockingEditor() async {
        let model = ContentViewModel(previewMode: false, waveformLoader: { request in
            Task.detached(priority: .utility) {
                try? await Task.sleep(nanoseconds: 10_000_000)
                return WaveformAsyncLoader.makeResult(
                    for: request,
                    waveform: WaveformPeakResult(waveform: [0, 1, 0.5], duration: 3),
                    elapsedMilliseconds: 10
                )
            }
        })

        model.loadVideo(from: URL(fileURLWithPath: "/tmp/async_waveform.mp4"))

        #expect(model.waveformLoadState.isLoading)
        #expect(model.waveformCache.isEmpty)
        #expect(model.statusMessage == AppUIStrings.videoLoadedMessage("async_waveform.mp4"))

        await waitForViewModelTasks {
            model.waveformPeaks == [0, 1, 0.5]
        }

        #expect(model.waveformPeaks == [0, 1, 0.5])
        #expect(model.waveformCache.isEmpty == false)
        #expect(model.waveformLoadState == .loaded(
            requestID: model.waveformRequestID,
            peakCount: 3,
            cacheLevelCount: model.waveformCache.levels.count
        ))
    }

    @Test func waveformSpeechRegionLoadingStateCommitsAsyncResultWithoutBlockingEditor() async {
        let speechRanges = [
            WaveformSpeechRange(start: 0.3, end: 0.8),
            WaveformSpeechRange(start: 1.1, end: 1.6),
        ]
        let model = ContentViewModel(
            previewMode: false,
            waveformLoader: { request in
                Task.detached(priority: .utility) {
                    WaveformAsyncLoader.makeResult(
                        for: request,
                        waveform: WaveformPeakResult(waveform: [0.1, 0.4], duration: 2),
                        elapsedMilliseconds: 2
                    )
                }
            },
            speechRegionLoader: { request in
                let requestID = request.requestID
                return Task.detached(priority: .utility) {
                    try? await Task.sleep(nanoseconds: 10_000_000)
                    return WaveformSpeechRegionLoadResult(
                        requestID: requestID,
                        extraction: AudioSpeechRegionExtractionResult(
                            speechRanges: speechRanges,
                            duration: 2,
                            detectorLabel: "WebRTC VAD (BSD)",
                            detectorSource: "webrtc_vad_bsd"
                        ),
                        elapsedMilliseconds: 10,
                        isCancelled: false
                    )
                }
            }
        )

        model.loadVideo(from: URL(fileURLWithPath: "/tmp/async_speech_regions.mp4"))

        guard case .loading = model.waveformSpeechRegionLoadState else {
            Issue.record("Expected waveform speech-region state to enter loading immediately.")
            return
        }
        #expect(model.waveformSpeechRanges.isEmpty)
        #expect(model.statusMessage == AppUIStrings.videoLoadedMessage("async_speech_regions.mp4"))

        await waitForViewModelTasks {
            model.waveformSpeechRanges == speechRanges
        }

        #expect(model.waveformSpeechRanges == speechRanges)
        if case .loaded(_, let rangeCount, let detectorLabel) = model.waveformSpeechRegionLoadState {
            #expect(rangeCount == speechRanges.count)
            #expect(detectorLabel == "WebRTC VAD (BSD)")
        } else {
            Issue.record("Expected waveform speech-region state to finish in loaded state.")
        }
    }

    @Test func emptyWaveformResultEnablesFallbackTimelineAndKeepsScrubAvailable() async {
        let model = ContentViewModel(previewMode: false, waveformLoader: { request in
            Task.detached(priority: .utility) {
                WaveformAsyncLoader.makeResult(
                    for: request,
                    waveform: WaveformPeakResult(waveform: [], duration: 12),
                    elapsedMilliseconds: 2
                )
            }
        })

        model.loadVideo(from: URL(fileURLWithPath: "/tmp/no_audio.mp4"))
        await waitForViewModelTasks {
            model.waveformLoadState.usesFallbackTimeline
        }

        #expect(model.waveformPeaks.isEmpty)
        #expect(model.waveformCache.isEmpty)
        #expect(model.waveformCache.descriptor.duration == 12)
        #expect(model.waveformLoadState.usesFallbackTimeline)
        #expect(model.waveformLoadState.accessibilityValue == "fallback no waveform")

        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 12,
            currentFrame: 0,
            totalFrames: 288,
            fps: 24,
            resolution: .zero,
            sourceName: "no_audio.mp4"
        )
        model.scrubWaveform(toFrame: 96, finished: true)

        #expect(model.videoState.currentFrame == 96)
        #expect(abs(model.videoState.currentTime - 4.0) < 0.0001)
    }

    @Test func loadedExitClosesSessionWithoutRequestingAppTermination() {
        let model = ContentViewModel(previewMode: false)
        let appExitRequester = RecordingAppExitRequester()
        model.subtitles = SubtitleSegment.examples

        model.handleExitRequest(appExitRequester: appExitRequester)

        #expect(appExitRequester.didRequestExit == false)
        #expect(model.subtitles.isEmpty)
        #expect(model.statusMessage == AppUIStrings.editorExitedMessage)
    }

    @Test func homeExitRequestsAppTermination() {
        let model = ContentViewModel(previewMode: false)
        let appExitRequester = RecordingAppExitRequester()

        model.handleExitRequest(appExitRequester: appExitRequester)

        #expect(appExitRequester.didRequestExit == true)
        #expect(model.isHomeScreen == true)
    }

    @Test func timelineInteractionPausesPlayback() {
        let model = ContentViewModel(previewMode: true)
        model.isPlaying = true

        model.pausePlaybackForTimelineInteraction()

        #expect(model.isPlaying == false)
    }

    @Test func backgroundEnergySavingPausesPlaybackState() {
        var events: [String] = []
        let model = ContentViewModel(previewMode: true, automationLogger: { event, _ in
            events.append(event)
        })
        model.isPlaying = true

        model.prepareForBackgroundEnergySaving()

        #expect(model.isPlaying == false)
        #expect(events.contains("video_playback_paused_for_energy_saving"))
    }

    @Test func selectedSubtitleLoopPlaybackTogglesFromTrackpadSpecialButton() {
        let model = ContentViewModel(previewMode: false)
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/loop-source.mov"))
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "loop-video",
            displayName: "Loop Source.mov",
            asset: asset
        )
        model.loadPhotoLibraryVideo(video)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.4, text: "Loop me")
        ]
        let segmentID = model.subtitles[0].id
        model.selectSubtitle(segmentID)

        model.toggleSelectedSubtitleLoopPlayback()

        #expect(model.isSelectedSubtitleLoopPlaybackActive)
        #expect(model.statusMessage == AppUIStrings.timelineTrackpadSegmentLoopStartedMessage)

        model.toggleSelectedSubtitleLoopPlayback()

        #expect(!model.isSelectedSubtitleLoopPlaybackActive)
        #expect(model.statusMessage == AppUIStrings.timelineTrackpadSegmentLoopStoppedMessage)
    }

    @Test func selectedSubtitleLoopPlaybackRequiresSelectedSubtitleSegment() {
        let model = ContentViewModel(previewMode: false)
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/loop-source-empty.mov"))
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "loop-video-empty",
            displayName: "Loop Source Empty.mov",
            asset: asset
        )
        model.loadPhotoLibraryVideo(video)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 1.2, text: "A")
        ]
        model.selectedSubtitleID = nil

        model.toggleSelectedSubtitleLoopPlayback()

        #expect(!model.isSelectedSubtitleLoopPlaybackActive)
        #expect(model.statusMessage == AppUIStrings.timelineTrackpadSegmentLoopUnavailableMessage)
    }

    @Test func waveformScrubMovesPlayheadByFrameAndPausesPlayback() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.isPlaying = true

        model.scrubWaveform(toFrame: 90, finished: true)

        #expect(model.videoState.currentFrame == 90)
        #expect(abs(model.videoState.currentTime - 3.0) < 0.0001)
        #expect(model.isPlaying == false)
    }

    @Test func editorSubtitlesShowSilenceRowsBetweenSubtitleRows() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "One"),
            SubtitleSegment(index: 2, start: 4.0, end: 5.0, text: "Two")
        ]

        let rows = model.editorSubtitles

        #expect(rows.count == 4)
        #expect(rows[0].isGap)
        #expect(rows[2].isGap)
        #expect(rows[2].start == 2.0)
        #expect(rows[2].end == 4.0)
        #expect(rows.filter { !$0.isGap }.map(\.index) == [1, 2])
    }

    @Test func editorSubtitlesAppendTrailingSilenceWhenVideoIsLongerThanLastSubtitle() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 3.0, text: "Only")
        ]

        let rows = model.editorSubtitles

        #expect(model.timelineTotalFrames == 300)
        #expect(model.timelineDurationFrameTime == 10.0)
        #expect(rows.count == 2)
        #expect(rows.last?.isGap == true)
        #expect(rows.last?.start == 3.0)
        #expect(rows.last?.end == 10.0)
    }

    @Test func timelineDurationExtendsWhenSubtitleRunsLongerThanVideo() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        let longSubtitle = SubtitleSegment(index: 1, start: 0.0, end: 6.0, text: "Long tail")
        model.subtitles = [longSubtitle]

        #expect(model.timelineTotalFrames == 180)
        #expect(model.timelineDurationFrameTime == 6.0)
        #expect(model.timelineSubtitles == [longSubtitle])
        #expect(model.editorSubtitles == [longSubtitle])
    }

    @Test func subtitleBoundaryDragCanExtendPastVideoEndWhenSubtitleTailIsLonger() {
        let model = ContentViewModel(previewMode: false)
        let longSubtitle = SubtitleSegment(index: 1, start: 0.0, end: 6.0, text: "Long tail")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [longSubtitle]

        model.beginSubtitleBoundaryDrag(
            segmentID: longSubtitle.id,
            edge: .end,
            behavior: .singleEdge
        )
        model.updateSubtitleBoundaryDrag(
            segmentID: longSubtitle.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 170
        )

        let adjusted = try! #require(model.subtitles.first)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted, fps: 30).upperBound == 170)
    }

    @Test func previewFrameJumpPastVideoEndKeepsLastVideoFrameWhilePlayheadContinues() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 6.0, text: "Long tail")
        ]

        model.previewFrameJump(to: 150)

        #expect(model.videoState.currentFrame == 150)
        #expect(model.videoState.currentTime == 4)
    }

    @Test func overlappingSubtitleIDsExposeInvalidTimingRowsForEditorHighlight() {
        let model = ContentViewModel(previewMode: false)
        let long = SubtitleSegment(index: 1, start: 1.0, end: 10.0, text: "Long")
        let nested = SubtitleSegment(index: 2, start: 2.0, end: 5.0, text: "Nested")
        let clean = SubtitleSegment(index: 3, start: 10.0, end: 11.0, text: "Clean")
        model.subtitles = [long, nested, clean]

        #expect(model.overlappingSubtitleIDs == Set([long.id, nested.id]))
    }

    @Test func overlappingSubtitleIDsDoNotPaintRowsCoveredBySameStartLongError() {
        let model = ContentViewModel(previewMode: false)
        let shortError = SubtitleSegment(index: 1, start: 73.0, end: 75.0, text: "Ah")
        let longError = SubtitleSegment(index: 2, start: 73.0, end: 104.0, text: "Menu")
        let coveredClean = SubtitleSegment(index: 3, start: 75.0, end: 77.0, text: "Put it in the kickboard")
        let laterClean = SubtitleSegment(index: 4, start: 77.0, end: 79.0, text: "This is 100 won")
        model.subtitles = [shortError, longError, coveredClean, laterClean]

        #expect(model.overlappingSubtitleIDs == Set([shortError.id, longError.id]))
    }

    @Test func editorPanelSubtitlesKeepTemporalOrderEvenWhenRowsHaveErrors() {
        let model = ContentViewModel(previewMode: false)
        let clean = SubtitleSegment(index: 10, start: 12.0, end: 14.0, text: "Clean")
        let errorA = SubtitleSegment(index: 2, start: 1.0, end: 5.0, text: "Error A")
        let errorB = SubtitleSegment(index: 1, start: 3.0, end: 4.0, text: "Error B")
        let nonError = SubtitleSegment(index: 11, start: 10.0, end: 11.0, text: "Non-error")
        model.subtitles = [clean, errorA, errorB, nonError]

        let displayedSubtitles = model.editorPanelSubtitles
        #expect(model.overlappingSubtitleIDs == Set([errorA.id, errorB.id]))

        let orderedNonGapSubtitles = displayedSubtitles.filter { !$0.isGap }
        #expect(orderedNonGapSubtitles.map(\.id) == [errorA.id, errorB.id, nonError.id, clean.id])
    }

    @Test func loadingSRTAutomaticallyCorrectsSubFrameQuantizationOverlaps() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "fixture.mp4"
        )
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let srtURL = directory.appending(path: "quantized.srt")
        try """
        1
        00:00:00,000 --> 00:00:01,020
        First

        2
        00:00:01,000 --> 00:00:02,000
        Second

        """.write(to: srtURL, atomically: true, encoding: .utf8)

        model.loadSrt(from: srtURL)

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles[0].end == 1.0)
        #expect(model.overlappingSubtitleIDs.isEmpty)
        #expect(recorder.events.contains { event, fields in
            event == "subtitle_quantization_overlap_corrected"
                && fields["context"] == .string("srt_load")
                && fields["corrected_count"] == .int(1)
        })
    }

    @Test func loadingSRTWithLegacyEncodingStillLoads() throws {
        let model = ContentViewModel(previewMode: false)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let srtURL = directory.appending(path: "legacy.srt")
        let legacyContent = """
        1
        00:00:00,000 --> 00:00:01,000
        Héllo from legacy encoding

        """
        let legacyData = try #require(legacyContent.data(using: .windowsCP1252))
        try legacyData.write(to: srtURL)

        model.loadSrt(from: srtURL)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "Héllo from legacy encoding")
    }

    @Test func loadingSpeakerColoredSRTMapsSpeakerAssignmentsForPremium() throws {
        let model = ContentViewModel(previewMode: false, monetizationState: .removeAdsActive)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let srtURL = directory.appending(path: "speaker_colors.srt")
        try """
        1
        00:00:00,000 --> 00:00:01,000
        <font color="#579DFF">Alpha</font>
        <font color="#75C76B">Beta</font>

        """.write(to: srtURL, atomically: true, encoding: .utf8)

        model.loadSrt(from: srtURL)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "Alpha\nBeta")
        #expect(model.subtitles.first?.resolvedSpeakerLineAssignments(lineCount: 2) == ["00", "01"])
    }

    @Test func loadingSpeakerColoredSRTStripsTagsButKeepsNoAssignmentsForFree() throws {
        let model = ContentViewModel(previewMode: false)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let srtURL = directory.appending(path: "speaker_colors_free.srt")
        try """
        1
        00:00:00,000 --> 00:00:01,000
        <font color="#579DFF">Alpha</font>

        """.write(to: srtURL, atomically: true, encoding: .utf8)

        model.loadSrt(from: srtURL)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "Alpha")
        #expect(model.subtitles.first?.speakerLineAssignments == nil)
    }

    @Test func loadingSRTWithoutVideoDefersQuantizationCorrectionUntilTimelineFPSResolved() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let srtURL = directory.appending(path: "quantized_without_video.srt")
        try """
        1
        00:00:00,000 --> 00:00:01,020
        First

        2
        00:00:01,000 --> 00:00:02,000
        Second

        """.write(to: srtURL, atomically: true, encoding: .utf8)

        model.loadSrt(from: srtURL)

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles[0].end == 1.02)
        let importedFirstSubtitleID = model.subtitles[0].id
        let displayedSegment = model.editorSubtitles.first(where: { $0.id == importedFirstSubtitleID })
        #expect(displayedSegment?.end == 1.02)
        #expect(!recorder.events.contains { event, fields in
            event == "subtitle_quantization_overlap_corrected"
                && fields["context"] == .string("srt_load")
        })
    }

    @Test func loadingSRTAbsorbsImportedThreeFrameSilenceGapIntoPreviousSubtitle() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "fixture.mp4"
        )
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let srtURL = directory.appending(path: "three_frame_gap.srt")
        try """
        1
        00:00:00,000 --> 00:00:01,000
        First

        2
        00:00:01,100 --> 00:00:02,000
        Second

        """.write(to: srtURL, atomically: true, encoding: .utf8)

        model.loadSrt(from: srtURL)

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles[0].end == 1.1)
        #expect(model.subtitles[0].end == model.subtitles[1].start)
        #expect(model.overlappingSubtitleIDs.isEmpty)
        #expect(model.subtitleImportRepairPrompt == nil)
        #expect(recorder.events.contains { event, fields in
            event == "subtitle_import_short_silence_absorbed"
                && fields["gap_count"] == .int(1)
                && fields["threshold_frames"] == .int(3)
        })
    }

    @Test func loadingSRTWithFrameAlignedOneFrameOverlapAutoFixesAndShowsInfoPrompt() throws {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "fixture.mp4"
        )
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let srtURL = directory.appending(path: "frame_aligned_overlap_prompt.srt")
        try """
        1
        00:00:00,000 --> 00:00:01,040
        First

        2
        00:00:01,000 --> 00:00:02,000
        Second

        """.write(to: srtURL, atomically: true, encoding: .utf8)

        model.loadSrt(from: srtURL)

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles[0].end == FrameClockSync.time(for: 30, fps: 30))
        #expect(model.subtitles[1].start == FrameClockSync.time(for: 30, fps: 30))
        #expect(model.subtitleImportRepairPrompt?.overlappingSegmentCount == 2)
        #expect(model.overlappingSubtitleIDs.isEmpty)
    }

    @Test func loadingSRTWithOverlapAutoFixesAndInfoPromptDismissesWithoutMutatingAgain() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "fixture.mp4"
        )
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let srtURL = directory.appending(path: "overlap_prompt.srt")
        try """
        2
        00:00:01,000 --> 00:00:02,000
        Second

        1
        00:00:00,000 --> 00:00:01,200
        First

        """.write(to: srtURL, atomically: true, encoding: .utf8)

        model.loadSrt(from: srtURL)

        #expect(model.subtitles.map(\.text) == ["First", "Second"])
        #expect(model.subtitleImportRepairPrompt?.overlappingSegmentCount == 2)
        #expect(model.subtitles[0].end == 1.0)
        #expect(model.overlappingSubtitleIDs.isEmpty)
        #expect(recorder.events.contains { event, fields in
            event == "subtitle_import_errors_auto_fixed"
                && fields["context"] == .string("srt_load")
                && fields["overlap_count_before"] == .int(2)
                && fields["overlap_count_after"] == .int(0)
        })

        let repairedSubtitles = model.subtitles
        model.dismissSubtitleImportRepairInfo()

        #expect(model.subtitleImportRepairPrompt == nil)
        #expect(model.subtitles == repairedSubtitles)
    }

    @Test func loadingSRTWithSameStartErrorsBubblesLongSubtitleAfterShorterRows() throws {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "fixture.mp4"
        )
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let srtURL = directory.appending(path: "same_start_overlap_prompt.srt")
        try """
        1
        00:01:13,110 --> 00:01:13,140
        Ah

        2
        00:01:13,110 --> 00:01:15,110
        Menu

        3
        00:01:13,140 --> 00:01:13,500
        Here

        """.write(to: srtURL, atomically: true, encoding: .utf8)

        model.loadSrt(from: srtURL)

        #expect(model.subtitles.map(\.text) == ["Ah", "Here", "Menu"])
        #expect(model.subtitles[1].start == model.subtitles[0].end)
        #expect(model.subtitles[2].start == model.subtitles[1].end)
        #expect(model.overlappingSubtitleIDs.isEmpty)
    }

    @Test func loadingSRTWithCoveredSameStartErrorsPlacesLongCarryoverAfterShortRows() throws {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 90,
            currentFrame: 0,
            totalFrames: 2700,
            fps: 30,
            resolution: .zero,
            sourceName: "fixture.mp4"
        )
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let srtURL = directory.appending(path: "covered_same_start_overlap_prompt.srt")
        try """
        1
        00:01:13,110 --> 00:01:13,140
        Ah

        2
        00:01:13,110 --> 00:01:15,110
        Menu

        3
        00:01:13,140 --> 00:01:13,500
        Here

        """.write(to: srtURL, atomically: true, encoding: .utf8)

        model.loadSrt(from: srtURL)

        #expect(model.subtitles.map(\.text) == ["Ah", "Here", "Menu"])
        #expect(model.subtitles[1].start == model.subtitles[0].end)
        #expect(model.subtitles[2].start == model.subtitles[1].end)
        #expect(model.overlappingSubtitleIDs.isEmpty)
    }

    @Test func autoCaptionSegmentsReplaceFileBackedSubtitleStateButKeepCurrentVideo() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let fixture = try makePairedFixture(stem: "speech_auto_caption")
        let generated = SpeechAutoCaptionSegmentMapper.subtitleSegments(
            from: [
                AppleSpeechTranscriptionChunk(
                    startTime: 0.0,
                    endTime: 1.0,
                    text: "First generated row",
                    backend: .speechTranscriber,
                    localeIdentifier: "ko-KR"
                ),
                AppleSpeechTranscriptionChunk(
                    startTime: 1.0,
                    endTime: 2.2,
                    text: "Second generated row",
                    backend: .speechTranscriber,
                    localeIdentifier: "ko-KR"
                )
            ]
        )

        model.loadVideo(from: fixture.videoURL)
        model.loadSrt(from: fixture.srtURL)
        model.applySpeechAutoCaptionSegments(generated, sourceLabel: AppleSpeechAutoCaptionBackend.speechTranscriber.sourceLabel)

        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL == nil)
        #expect(model.subtitles.count == 2)
        #expect(model.subtitles[0].text == "First generated row")
        #expect(model.subtitles[0].source == "Apple Speech (ko-KR)")
        #expect(model.statusMessage == AppUIStrings.autoCaptionImportedMessage(2))
        #expect(recorder.events.contains { event, fields in
            event == "speech_auto_caption_applied"
                && fields["source"] == .string("Apple Speech")
                && fields["segment_count"] == .int(2)
                && fields["status"] == .string("ok")
        })
    }

    @Test func emptyAutoCaptionImportLeavesExistingSubtitlesUntouched() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let existing = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Keep me")
        model.subtitles = [existing]

        model.applySpeechAutoCaptionSegments([], sourceLabel: AppleSpeechAutoCaptionBackend.speechTranscriber.sourceLabel)

        #expect(model.subtitles == [existing])
        #expect(model.statusMessage == AppUIStrings.autoCaptionImportFailedMessage)
        #expect(recorder.events.contains { event, fields in
            event == "speech_auto_caption_applied"
                && fields["segment_count"] == .int(0)
                && fields["status"] == .string("ignored_empty")
        })
    }

    @Test func splitSilenceSegmentPersistsTwoGapRows() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "One"),
            SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Two")
        ]
        let gap = model.editorSubtitles.first { $0.isGap && $0.start == 1.0 }!

        model.splitSilenceSegment(gap)

        let gaps = model.subtitles.filter(\.isGap)
        #expect(gaps.count == 2)
        #expect(gaps[0].start == 1.0)
        #expect(gaps[0].end == 2.0)
        #expect(gaps[1].start == 2.0)
        #expect(gaps[1].end == 3.0)
        #expect(model.statusMessage == AppUIStrings.silenceSegmentSplitMessage)
    }

    @Test func deleteSyntheticSilenceSegmentRippleClosesThatGap() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "One"),
            SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Two"),
            SubtitleSegment(index: 3, start: 6.0, end: 7.0, text: "Three")
        ]
        let gap = model.editorSubtitles.first { $0.isGap && $0.start == 1.0 && $0.end == 3.0 }!

        model.deleteSilenceSegment(gap)

        #expect(model.subtitles.count == 3)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 2.0)
        #expect(model.subtitles[1].start == 2.0)
        #expect(model.subtitles[1].end == 4.0)
        #expect(model.subtitles[2].start == 6.0)
        #expect(model.subtitles[2].end == 7.0)
        #expect(model.statusMessage == AppUIStrings.silenceSegmentDeletedMessage)
    }

    @Test func deletePersistedSplitSilenceSegmentRemovesOnlyThatSliceAndShiftsLaterRows() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "One"),
            SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Two")
        ]
        let gap = model.editorSubtitles.first { $0.isGap && $0.start == 1.0 && $0.end == 3.0 }!
        model.splitSilenceSegment(gap)

        let firstGap = model.editorSubtitles.first { $0.isGap && $0.start == 1.0 && $0.end == 2.0 }!
        model.deleteSilenceSegment(firstGap)

        let resultingGaps = model.editorSubtitles.filter(\.isGap)
        #expect(resultingGaps.count == 0)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 1.5)
        #expect(model.subtitles[1].start == 1.5)
        #expect(model.subtitles[1].end == 4.0)
        #expect(model.statusMessage == AppUIStrings.silenceSegmentDeletedMessage)
    }

    @Test func addSubtitleFromSilenceSegmentConvertsGapToEditableSubtitle() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "One"),
            SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Two")
        ]
        let gap = model.editorSubtitles.first { $0.isGap && $0.start == 1.0 }!

        model.addSubtitleFromSilenceSegment(gap)

        let inserted = model.subtitles.first { $0.start == 1.0 && $0.end == 3.0 }
        #expect(inserted?.text == AppUIStrings.newSubtitleText)
        #expect(inserted?.isGap == false)
        #expect(model.statusMessage == AppUIStrings.silenceSegmentAddedMessage)
    }

    @Test func temporaryVoiceInputSegmentCreatesPlaceholderSubtitleAndLogs() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "One"),
            SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Two")
        ]

        let didCreate = model.createTemporaryVoiceInputSegment(startFrame: 30, endFrame: 60)

        #expect(didCreate)
        #expect(model.subtitles.count == 3)
        let inserted = try #require(model.subtitles.first { $0.start == 1.0 && $0.end == 2.0 })
        #expect(inserted.text == AppUIStrings.voiceInputPendingText)
        #expect(model.selectedSubtitleID == inserted.id)
        #expect(model.statusMessage == AppUIStrings.voiceSegmentCreatedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_segment_created"
                && fields["start_frame"] == .int(30)
                && fields["end_frame"] == .int(60)
                && fields["status"] == .string("ok")
        })
    }

    @Test func temporaryVoiceInputSegmentRejectsOverlapWithExistingSubtitle() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Existing")
        ]

        let didCreate = model.createTemporaryVoiceInputSegment(startFrame: 35, endFrame: 55)

        #expect(didCreate == false)
        #expect(model.subtitles.count == 1)
        #expect(model.statusMessage == AppUIStrings.voiceSegmentUnavailableMessage)
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_segment_creation_failed"
                && fields["reason"] == .string("overlap")
                && fields["status"] == .string("rejected")
        })
    }

    @Test func temporaryVoiceInputSegmentRejectsMinimumSpan() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 3.0, end: 4.0, text: "Existing")
        ]

        let didCreate = model.createTemporaryVoiceInputSegment(startFrame: 30, endFrame: 31)

        #expect(didCreate == false)
        #expect(model.subtitles.count == 1)
        #expect(model.statusMessage == AppUIStrings.voiceSegmentUnavailableMessage)
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_segment_creation_failed"
                && fields["reason"] == .string("minimum_span")
                && fields["status"] == .string("invalid_range")
        })
    }

    @Test func startingVoiceScriptAuthoringWithoutSubtitleRowsReportsUnavailable() {
        let model = ContentViewModel(previewMode: false)

        model.startVoiceScriptAuthoring()

        #expect(model.voiceScriptState.isActive == false)
        #expect(model.statusMessage == AppUIStrings.voiceScriptAuthoringUnavailableMessage)
    }

    @Test func voiceScriptRecordingKeepsSubtitleTimingFixedWhileSavingMeasuredDuration() async throws {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(
            index: 1,
            start: 0,
            end: 0.2,
            text: "One"
        )
        let second = SubtitleSegment(
            index: 2,
            start: 0.2,
            end: 0.4,
            text: "Two"
        )
        model.subtitles = [first, second]
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        #expect(model.voiceScriptState.isActive)
        #expect(model.selectedSubtitleID == first.id)

        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 300_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("Recorded line", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()

        let updatedFirst = try #require(model.subtitles.first(where: { $0.id == first.id }))
        let updatedSecond = try #require(model.subtitles.first(where: { $0.id == second.id }))
        #expect(updatedFirst.text == "Recorded line")
        #expect(abs(updatedFirst.start - first.start) < 0.0001)
        #expect(abs(updatedFirst.end - first.end) < 0.0001)
        #expect(abs(updatedSecond.start - second.start) < 0.0001)
        #expect(abs(updatedSecond.end - second.end) < 0.0001)
        #expect(model.voiceScriptState.recordedSegmentIDs.contains(first.id))
        #expect(model.voiceScriptState.recordingSegmentID == nil)
        #expect(transcriber.requestedRecordingFormats.last == .m4a)
        #expect(transcriber.requestedRecordingQualities.last == .standard)
        #expect(model.voiceScriptState.recordingArtifactsBySegmentID[first.id]?.formatRawValue == EditorInterfaceSettings.RecordingFormat.m4a.rawValue)
        #expect(model.voiceScriptState.recordingArtifactsBySegmentID[first.id]?.temporaryFileURL?.pathExtension == "m4a")
        #expect((model.voiceScriptState.recordingArtifactsBySegmentID[first.id]?.recordedDuration ?? 0) > 0.2)
        #expect(model.statusMessage == AppUIStrings.voiceInputSpeechAppliedMessage)
    }

    @Test func voiceScriptNextAppliesReviewTranscriptAndKeepsSpeechInputOpen() {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        let second = SubtitleSegment(index: 2, start: 0.2, end: 0.4, text: "Two")
        model.subtitles = [first, second]
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        transcriber.emit(.finalTranscript("First take", sourceLabel: "Apple Speech Legacy (ko-KR)"))

        model.selectAdjacentVoiceScriptSegment(direction: 1)

        #expect(model.subtitles.first(where: { $0.id == first.id })?.text == "First take")
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.voiceScriptState.isActive)
        #expect(model.voiceScriptState.selectedSegmentID == second.id)
        #expect(model.voiceScriptState.recordedSegmentIDs.contains(first.id))
        #expect(model.voiceInputSpeechSessionState?.segmentID == second.id)
        #expect(model.voiceInputSpeechSessionState?.currentSubtitleText == "Two")
        #expect(model.voiceInputSpeechSessionState?.phase == .requestingPermissions)
    }

    @Test func voiceScriptNextAppliesLiveTranscriptAndDetachesCurrentRecorder() {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        let second = SubtitleSegment(index: 2, start: 0.2, end: 0.4, text: "Two")
        model.subtitles = [first, second]
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        transcriber.emit(.transcript("Partial take"))

        model.selectAdjacentVoiceScriptSegment(direction: 1)

        #expect(model.subtitles.first(where: { $0.id == first.id })?.text == "Partial take")
        #expect(transcriber.cancelCallCount == 1)
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.voiceScriptState.isActive)
        #expect(model.voiceScriptState.selectedSegmentID == second.id)
        #expect(model.voiceInputSpeechSessionState?.segmentID == second.id)
        #expect(model.voiceInputSpeechSessionState?.currentSubtitleText == "Two")
        #expect(model.voiceInputSpeechSessionState?.phase == .requestingPermissions)
    }

    @Test func voiceScriptNavigationAutomaticallyStartsNewSpeechSession() async throws {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        let second = SubtitleSegment(index: 2, start: 0.2, end: 0.4, text: "Two")
        model.subtitles = [first, second]

        // 1. Start authoring and transcribe "First speech" on the first segment
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 100_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("First speech", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()

        #expect(model.subtitles[0].text == "First speech")
        #expect(model.subtitles[1].text == "Two")

        // 2. Navigate next (direction: 1) -> second segment should NOT be copy-pasted, but a new speech session should start listening automatically!
        model.selectAdjacentVoiceScriptSegment(direction: 1)
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.subtitles[0].text == "First speech")
        #expect(model.subtitles[1].text == "Two") // Stays "Two" (no copy-paste!)
        #expect(model.voiceInputSpeechSessionState?.segmentID == second.id)
        #expect(model.voiceInputSpeechSessionState?.currentSubtitleText == "Two")
        #expect(model.voiceInputSpeechSessionState?.phase == .requestingPermissions) // Auto started!

        // 3. Emit a new transcript for the second segment and confirm it overwrites it
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 100_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("Second speech", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()

        #expect(model.subtitles[1].text == "Second speech") // Overwritten by the new speech!
    }

    @Test func voiceScriptRecordingLeavesFollowingSegmentsInPlace() async throws {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        let second = SubtitleSegment(index: 2, start: 0.2, end: 0.4, text: "Two")
        let third = SubtitleSegment(index: 3, start: 0.4, end: 0.6, text: "Three")
        model.subtitles = [first, second, third]

        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 320_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("Recorded line", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()

        let updatedFirst = try #require(model.subtitles.first(where: { $0.id == first.id }))
        let updatedSecond = try #require(model.subtitles.first(where: { $0.id == second.id }))
        let updatedThird = try #require(model.subtitles.first(where: { $0.id == third.id }))
        let delta = updatedFirst.end - first.end

        #expect(abs(delta) < 0.0001)
        #expect(abs(updatedSecond.start - second.start) < 0.0001)
        #expect(abs(updatedSecond.end - second.end) < 0.0001)
        #expect(abs(updatedThird.start - third.start) < 0.0001)
        #expect(abs(updatedThird.end - third.end) < 0.0001)
    }

    @Test func voiceScriptRecordingUsesSelectedWAVFormatInArtifactMetadata() async throws {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        model.subtitles = [first]
        model.applyEditorInterfaceSettings(
            model.editorInterfaceSettings.updatingRecordingFormat(.wav)
        )
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 220_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("Recorded line", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()

        #expect(
            model.voiceScriptState.recordingArtifactsBySegmentID[first.id]?.formatRawValue
                == EditorInterfaceSettings.RecordingFormat.wav.rawValue
        )
        #expect(transcriber.requestedRecordingFormats.last == .wav)
        #expect(transcriber.requestedRecordingQualities.last == .standard)
        #expect(model.voiceScriptState.recordingArtifactsBySegmentID[first.id]?.temporaryFileURL?.pathExtension == "wav")
    }

    @Test func voiceScriptRecordingUsesSelectedHighQualityProfile() async throws {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        model.subtitles = [first]
        model.applyEditorInterfaceSettings(
            model.editorInterfaceSettings.updatingRecordingQuality(.high)
        )
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 220_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("Recorded line", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()

        #expect(transcriber.requestedRecordingFormats.last == .m4a)
        #expect(transcriber.requestedRecordingQualities.last == .high)
    }

    @Test func voiceInputSpeechSessionStartsWithConfiguredLocale() {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        model.subtitles = [first]
        model.applyEditorInterfaceSettings(
            EditorInterfaceSettings(
                voiceInputMicrophoneGainDecibels: 5,
                voiceInputLocaleIdentifier: "en-US"
            )
        )
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.presentVoiceInputSpeechSession(for: first.id)
        model.startVoiceInputSpeechSession()

        #expect(transcriber.requestedLocaleIdentifiers.last == "en-US")
        #expect(transcriber.requestedMicrophoneGainDecibels.last == 5)
    }

    @Test func liveVoiceVADSessionStartsWithConfiguredLocale() {
        let capturer = VoiceInputLiveVADCapturerProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceInputLiveVADCapturer: capturer
        )
        model.applyEditorInterfaceSettings(
            EditorInterfaceSettings(
                voiceInputMicrophoneGainDecibels: -3,
                voiceInputLocaleIdentifier: "ko-KR"
            )
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/sample.mp4")
        model.presentVoiceInputLiveVADSession()
        model.startVoiceInputLiveVADSession()

        #expect(capturer.requestedLocaleIdentifiers.last == "ko-KR")
        #expect(capturer.requestedMicrophoneGainDecibels.last == -3)
    }

    @Test func applyingWaveformInterfaceSettingsPersistsThemAndLogsTheDisplayContract() throws {
        let suiteName = "ContentViewModelTests.waveformSettings.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let recorder = AutomationEventRecorder()
        let store = EditorInterfaceSettingsStore(defaults: defaults)
        let model = ContentViewModel(
            previewMode: false,
            editorInterfaceSettingsStore: store,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let updated = model.editorInterfaceSettings
            .steppingWaveformFloor(0.3)
            .steppingWaveformHeightScale(0.4)
            .updatingWaveformResolution(.high)

        model.applyEditorInterfaceSettings(updated)

        let reloaded = ContentViewModel(
            previewMode: false,
            editorInterfaceSettings: store.load(),
            editorInterfaceSettingsStore: store
        )
        let event = try #require(recorder.events.last(where: { $0.0 == "editor_settings_updated" }))

        #expect(abs(model.editorInterfaceSettings.waveformFloor - updated.waveformFloor) < 0.0001)
        #expect(abs(model.editorInterfaceSettings.waveformHeightScale - 1.4) < 0.0001)
        #expect(model.editorInterfaceSettings.waveformResolution == .high)
        #expect(abs(reloaded.editorInterfaceSettings.waveformFloor - updated.waveformFloor) < 0.0001)
        #expect(abs(reloaded.editorInterfaceSettings.waveformHeightScale - 1.4) < 0.0001)
        #expect(reloaded.editorInterfaceSettings.waveformResolution == .high)
        #expect(event.1["waveform_floor_percent"] == .int(updated.waveformFloorPercent))
        #expect(event.1["waveform_height_percent"] == .int(140))
        #expect(event.1["waveform_resolution"] == .string("high"))
        #expect(model.statusMessage == AppUIStrings.settingsAppliedMessage)
    }

    @Test func voiceScriptRestartArchivesPreviousRecordingArtifact() async throws {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        model.subtitles = [first]
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 250_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("Recorded line", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()
        #expect(model.voiceScriptState.recordingArtifactsBySegmentID[first.id] != nil)

        model.restartVoiceScriptRecording()

        #expect(model.voiceScriptState.recordingArtifactsBySegmentID[first.id] == nil)
        #expect(model.voiceScriptState.archivedRecordingArtifactsBySegmentID[first.id]?.count == 1)
    }

    @Test func voiceScriptRecordingDoesNotAutoStopAfterTwoSecondsWithoutSpeech() async throws {
        let recorder = AutomationEventRecorder()
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 2.0, text: "One")
        model.subtitles = [first]
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))

        try await Task.sleep(nanoseconds: 2_250_000_000)

        #expect(transcriber.stopCallCount == 0)
        #expect(recorder.events.contains { event, _ in
            event == "voice_script_recording_auto_stopped"
        } == false)
    }

    @Test func requestSRTExportLogsVoiceScriptRecordingPlanWhenArtifactsExist() async throws {
        let recorder = AutomationEventRecorder()
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        model.subtitles = [first]
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 220_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("Recorded line", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()

        model.requestSRTExport()

        let requestEvent = recorder.events.first { $0.0 == "srt_export_requested" }
        #expect(requestEvent?.1["voice_script_recording_count"] == .int(1))
        let planEvent = recorder.events.first { $0.0 == "voice_script_export_plan_ready" }
        #expect(planEvent?.1["recording_count"] == .int(1))
        #expect(planEvent?.1["base_name"] == .string("voice"))
        #expect(planEvent?.1["status"] == .string("ok"))
    }

    @Test func voiceInputSpeechSessionAppliesTranscriptToSelectedPlaceholderAndLogs() throws {
        let recorder = AutomationEventRecorder()
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        let placeholder = SubtitleSegment(
            index: 1,
            start: 1.0,
            end: 2.0,
            text: AppUIStrings.voiceInputPendingText,
            source: VoiceInputPlaceholderPolicy.placeholderSource
        )
        model.subtitles = [placeholder]
        model.selectedSubtitleID = placeholder.id

        model.presentVoiceInputSpeechSession(for: placeholder.id)

        #expect(model.voiceInputSpeechSessionState?.phase == .ready)
        #expect(model.voiceInputSpeechSessionState?.segmentID == placeholder.id)
        #expect(model.voiceInputSpeechSessionState?.currentSubtitleText == AppUIStrings.voiceInputPendingText)

        model.startVoiceInputSpeechSession()

        #expect(transcriber.startCallCount == 1)
        #expect(model.voiceInputSpeechSessionState?.phase == .requestingPermissions)
        #expect(model.voiceInputSpeechSessionState?.recordingStartedUptime != nil)
        #expect(model.voiceInputSpeechSessionState?.microphoneWaveformLevels.isEmpty == true)
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        transcriber.emit(.microphoneLevel(0.42))
        transcriber.emit(.transcript("Mock voice line"))

        #expect(model.voiceInputSpeechSessionState?.phase == .listening)
        #expect(model.voiceInputSpeechSessionState?.transcript == "Mock voice line")
        #expect(model.voiceInputSpeechSessionState?.microphoneWaveformLevels.count == 1)
        #expect(abs(Double((model.voiceInputSpeechSessionState?.microphoneWaveformLevels.first ?? 0) - 0.42)) < 0.0001)
        #expect(
            VoiceInputMicrophoneWaveformPolicy.elapsedText(startedUptime: 10, currentUptime: 75) == "01:05"
        )

        model.stopVoiceInputSpeechSession()

        #expect(transcriber.stopCallCount == 1)
        #expect(model.voiceInputSpeechSessionState?.phase == .review)
        transcriber.emit(.finalTranscript("Mock voice line", sourceLabel: "Apple Speech Legacy (ko-KR)"))

        #expect(model.voiceInputSpeechSessionState?.phase == .review)
        #expect(model.voiceInputSpeechSessionState?.transcript == "Mock voice line")
        #expect(model.voiceInputSpeechSessionState?.recordingStartedUptime == nil)

        model.confirmVoiceInputSpeechSession()

        #expect(model.voiceInputSpeechSessionState == nil)
        #expect(model.subtitles[0].text == "Mock voice line")
        #expect(model.subtitles[0].source == VoiceInputPlaceholderPolicy.recognizedTranscriptSource)
        #expect(model.statusMessage == AppUIStrings.voiceInputSpeechAppliedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_transcription_started"
                && fields["segment_id"] == .string(placeholder.id.uuidString)
                && fields["status"] == .string("started")
        })
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_transcription_stopped"
                && fields["segment_id"] == .string(placeholder.id.uuidString)
                && fields["status"] == .string("stopping")
        })
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_transcription_applied"
                && fields["segment_id"] == .string(placeholder.id.uuidString)
                && fields["text_length"] == .int("Mock voice line".count)
                && fields["source"] == .string("Apple Speech Legacy (ko-KR)")
                && fields["status"] == .string("ok")
        })
    }

    @Test func voiceInputSpeechFailureKeepsPlaceholderAndLogs() {
        let recorder = AutomationEventRecorder()
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        let placeholder = SubtitleSegment(
            index: 1,
            start: 1.0,
            end: 2.0,
            text: AppUIStrings.voiceInputPendingText,
            source: VoiceInputPlaceholderPolicy.placeholderSource
        )
        model.subtitles = [placeholder]
        model.selectedSubtitleID = placeholder.id

        model.presentVoiceInputSpeechSession(for: placeholder.id)
        model.startVoiceInputSpeechSession()
        transcriber.emit(.failed(.microphonePermissionDenied))

        #expect(model.voiceInputSpeechSessionState?.phase == .failed)
        #expect(model.voiceInputSpeechSessionState?.failure == .microphonePermissionDenied)
        #expect(model.subtitles[0].text == AppUIStrings.voiceInputPendingText)
        #expect(model.statusMessage == AppUIStrings.voiceInputSpeechFailureMessage(.microphonePermissionDenied))
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_transcription_failed"
                && fields["segment_id"] == .string(placeholder.id.uuidString)
                && fields["reason"] == .string("microphonePermissionDenied")
                && fields["status"] == .string("error")
        })
    }

    @Test func voiceInputSpeechReviewRestartUsesTheSameStartActionWithoutSeparateRetryCTA() {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        let placeholder = SubtitleSegment(
            index: 1,
            start: 1.0,
            end: 2.0,
            text: AppUIStrings.voiceInputPendingText,
            source: VoiceInputPlaceholderPolicy.placeholderSource
        )
        model.subtitles = [placeholder]
        model.selectedSubtitleID = placeholder.id

        model.presentVoiceInputSpeechSession(for: placeholder.id)
        model.startVoiceInputSpeechSession()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        transcriber.emit(.finalTranscript("First take", sourceLabel: "Apple Speech Legacy (ko-KR)"))

        #expect(model.voiceInputSpeechSessionState?.phase == .review)
        #expect(model.voiceInputSpeechSessionState?.transcript == "First take")

        model.startVoiceInputSpeechSession()

        #expect(transcriber.startCallCount == 2)
        #expect(model.voiceInputSpeechSessionState?.phase == .requestingPermissions)
        #expect(model.voiceInputSpeechSessionState?.transcript == "")
    }

    @Test func voiceInputSpeechLateFailureDoesNotOverrideRecognizedTranscript() {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        let placeholder = SubtitleSegment(
            index: 1,
            start: 1.0,
            end: 2.0,
            text: AppUIStrings.voiceInputPendingText,
            source: VoiceInputPlaceholderPolicy.placeholderSource
        )
        model.subtitles = [placeholder]
        model.selectedSubtitleID = placeholder.id

        model.presentVoiceInputSpeechSession(for: placeholder.id)
        model.startVoiceInputSpeechSession()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        transcriber.emit(.transcript("Recognized line"))

        model.stopVoiceInputSpeechSession()
        #expect(model.voiceInputSpeechSessionState?.phase == .review)
        #expect(model.voiceInputSpeechSessionState?.transcript == "Recognized line")

        transcriber.emit(.failed(.noSpeechDetected))

        #expect(model.voiceInputSpeechSessionState?.phase == .review)
        #expect(model.voiceInputSpeechSessionState?.transcript == "Recognized line")
        #expect(model.voiceInputSpeechSessionState?.failure == nil)
    }

    @Test func stopVoiceScriptAuthoringClearsSpeechSessionAndStopsVoiceModeImmediately() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        model.subtitles = [first]

        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.presentVoiceInputSpeechSession(for: first.id)

        #expect(model.voiceScriptState.isActive)
        #expect(model.voiceInputSpeechSessionState != nil)

        model.stopVoiceScriptAuthoring()

        #expect(!model.voiceScriptState.isActive)
        #expect(model.voiceScriptState.selectedSegmentID == nil)
        #expect(model.voiceScriptState.recordingSegmentID == nil)
        #expect(model.voiceInputSpeechSessionState == nil)
        #expect(model.statusMessage == AppUIStrings.voiceScriptAuthoringStoppedMessage)
    }

    @Test func voiceInputVADTranscriptionsAppendGapOnlySubtitleSegmentsAndLog() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 0.8, text: "Existing")
        ]

        let insertedCount = model.applyVoiceInputVADTranscriptions(
            [
                VoiceInputVADTranscription(
                    segment: VoiceInputVADSegment(startTime: 1.0, endTime: 2.0, detectorSource: "webrtc_vad"),
                    chunks: [
                        AppleSpeechTranscriptionChunk(
                            startTime: 1.1,
                            endTime: 1.9,
                            text: "Added by voice",
                            backend: .sfSpeechRecognizerOnDevice,
                            localeIdentifier: "ko-KR"
                        )
                    ]
                )
            ]
        )

        #expect(insertedCount == 1)
        #expect(model.subtitles.count == 2)
        #expect(model.subtitles[1].text == "Added by voice")
        #expect(model.subtitles[1].source == "Apple Speech Legacy (ko-KR)")
        #expect(model.selectedSubtitleID == model.subtitles[1].id)
        #expect(model.statusMessage == AppUIStrings.voiceInputVADSegmentsAppliedMessage(1))
        #expect(model.canUndoSubtitleEdit == true)
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_vad_segments_applied"
                && fields["requested_segment_count"] == .int(1)
                && fields["mapped_segment_count"] == .int(1)
                && fields["inserted_segment_count"] == .int(1)
                && fields["rejected_overlap_count"] == .int(0)
                && fields["status"] == .string("ok")
        })
    }

    @Test func voiceInputVADTranscriptionsRejectOverlapsAndReportPartialInsert() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Existing")
        ]

        let insertedCount = model.applyVoiceInputVADTranscriptions(
            [
                VoiceInputVADTranscription(
                    segment: VoiceInputVADSegment(startTime: 0.0, endTime: 0.8),
                    chunks: [
                        AppleSpeechTranscriptionChunk(
                            startTime: 0.0,
                            endTime: 0.7,
                            text: "Before",
                            backend: .speechTranscriber
                        )
                    ]
                ),
                VoiceInputVADTranscription(
                    segment: VoiceInputVADSegment(startTime: 1.4, endTime: 2.4),
                    chunks: [
                        AppleSpeechTranscriptionChunk(
                            startTime: 1.4,
                            endTime: 2.3,
                            text: "Overlap",
                            backend: .speechTranscriber
                        )
                    ]
                )
            ]
        )

        #expect(insertedCount == 1)
        #expect(model.subtitles.count == 2)
        #expect(model.subtitles[0].text == "Before")
        #expect(model.subtitles[1].text == "Existing")
        #expect(model.statusMessage == AppUIStrings.voiceInputVADSegmentsAppliedMessage(1))
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_vad_segments_applied"
                && fields["requested_segment_count"] == .int(2)
                && fields["mapped_segment_count"] == .int(2)
                && fields["inserted_segment_count"] == .int(1)
                && fields["rejected_overlap_count"] == .int(1)
                && fields["status"] == .string("partial")
        })
    }

    @Test func voiceInputVADTranscriptionsFailWhenOnlyOverlapsRemain() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Existing")
        ]

        let insertedCount = model.applyVoiceInputVADTranscriptions(
            [
                VoiceInputVADTranscription(
                    segment: VoiceInputVADSegment(startTime: 1.2, endTime: 2.2),
                    chunks: [
                        AppleSpeechTranscriptionChunk(
                            startTime: 1.2,
                            endTime: 2.1,
                            text: "Blocked",
                            backend: .speechTranscriber
                        )
                    ]
                )
            ]
        )

        #expect(insertedCount == 0)
        #expect(model.subtitles.count == 1)
        #expect(model.statusMessage == AppUIStrings.voiceInputVADSegmentsUnavailableMessage)
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_vad_segments_failed"
                && fields["requested_segment_count"] == .int(1)
                && fields["mapped_segment_count"] == .int(1)
                && fields["rejected_overlap_count"] == .int(1)
                && fields["reason"] == .string("overlap")
                && fields["status"] == .string("rejected")
        })
    }

    @Test func liveVoiceVADSessionAppliesDetectedSubtitlesAndLogs() {
        let recorder = AutomationEventRecorder()
        let capturer = VoiceInputLiveVADCapturerProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceInputLiveVADCapturer: capturer,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/sample.mp4")
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 0.8, text: "Existing")
        ]

        model.presentVoiceInputLiveVADSession()
        #expect(model.voiceInputLiveVADSessionState?.phase == .ready)

        model.startVoiceInputLiveVADSession()
        #expect(capturer.startCallCount == 1)
        #expect(model.voiceInputLiveVADSessionState?.phase == .requestingPermissions)

        capturer.emit(.listening(detectorLabel: "Mock VAD", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        capturer.emit(.progress(detectedSegmentCount: 2, elapsedTime: 3.4))
        capturer.emit(
            .completed(
                [
                    VoiceInputVADTranscription(
                        segment: VoiceInputVADSegment(startTime: 1.0, endTime: 1.9, detectorSource: "mock_vad"),
                        chunks: [
                            AppleSpeechTranscriptionChunk(
                                startTime: 1.0,
                                endTime: 1.9,
                                text: "First live voice line",
                                backend: .sfSpeechRecognizerOnDevice,
                                localeIdentifier: "ko-KR"
                            )
                        ]
                    ),
                    VoiceInputVADTranscription(
                        segment: VoiceInputVADSegment(startTime: 2.3, endTime: 3.1, detectorSource: "mock_vad"),
                        chunks: [
                            AppleSpeechTranscriptionChunk(
                                startTime: 2.3,
                                endTime: 3.1,
                                text: "Second live voice line",
                                backend: .sfSpeechRecognizerOnDevice,
                                localeIdentifier: "ko-KR"
                            )
                        ]
                    )
                ],
                detectorLabel: "Mock VAD",
                sourceLabel: "Apple Speech Legacy (ko-KR)"
            )
        )

        #expect(model.voiceInputLiveVADSessionState == nil)
        #expect(model.subtitles.count == 3)
        #expect(model.subtitles[1].text == "First live voice line")
        #expect(model.subtitles[2].text == "Second live voice line")
        #expect(model.statusMessage == AppUIStrings.voiceInputVADSegmentsAppliedMessage(2))
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_live_vad_started"
                && fields["status"] == .string("started")
        })
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_live_vad_applied"
                && fields["detector"] == .string("Mock VAD")
                && fields["detected_segment_count"] == .int(2)
                && fields["inserted_segment_count"] == .int(2)
                && fields["status"] == .string("ok")
        })
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_vad_segments_applied"
                && fields["inserted_segment_count"] == .int(2)
                && fields["status"] == .string("ok")
        })
    }

    @Test func liveVoiceVADFailureKeepsPanelAndLogs() {
        let recorder = AutomationEventRecorder()
        let capturer = VoiceInputLiveVADCapturerProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceInputLiveVADCapturer: capturer,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/sample.mp4")

        model.presentVoiceInputLiveVADSession()
        model.startVoiceInputLiveVADSession()
        capturer.emit(.listening(detectorLabel: "Mock VAD", sourceLabel: "Apple Speech Legacy"))
        capturer.emit(.progress(detectedSegmentCount: 1, elapsedTime: 1.2))
        capturer.emit(.failed(.microphonePermissionDenied))

        #expect(model.voiceInputLiveVADSessionState?.phase == .failed)
        #expect(model.voiceInputLiveVADSessionState?.failure == .microphonePermissionDenied)
        #expect(model.voiceInputLiveVADSessionState?.detectedSegmentCount == 1)
        #expect(model.statusMessage == AppUIStrings.voiceInputLiveVADFailureMessage(.microphonePermissionDenied))
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_live_vad_failed"
                && fields["reason"] == .string("microphonePermissionDenied")
                && fields["status"] == .string("error")
        })
    }

    @Test func cancelLiveVoiceVADReadyPanelDismissesWithoutCancelledStatus() {
        let recorder = AutomationEventRecorder()
        let capturer = VoiceInputLiveVADCapturerProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceInputLiveVADCapturer: capturer,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/sample.mp4")
        model.statusMessage = "Existing status"

        model.presentVoiceInputLiveVADSession()
        model.cancelVoiceInputLiveVADSession()

        #expect(capturer.cancelCallCount == 1)
        #expect(model.voiceInputLiveVADSessionState == nil)
        #expect(model.statusMessage == "Existing status")
        #expect(recorder.events.isEmpty)
    }

    @Test func cancelLiveVoiceVADListeningSessionClearsStateAndLogsCancellation() {
        let recorder = AutomationEventRecorder()
        let capturer = VoiceInputLiveVADCapturerProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceInputLiveVADCapturer: capturer,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/sample.mp4")

        model.presentVoiceInputLiveVADSession()
        model.startVoiceInputLiveVADSession()
        capturer.emit(.listening(detectorLabel: "Mock VAD", sourceLabel: "Apple Speech Legacy"))
        capturer.emit(.progress(detectedSegmentCount: 2, elapsedTime: 1.6))

        model.cancelVoiceInputLiveVADSession()

        #expect(capturer.cancelCallCount == 1)
        #expect(model.voiceInputLiveVADSessionState == nil)
        #expect(model.statusMessage == AppUIStrings.voiceInputLiveVADCancelledMessage)
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_live_vad_cancelled"
                && fields["detected_segment_count"] == .int(2)
                && fields["status"] == .string("cancelled")
        })
    }

    @Test func splitSubtitleSegmentCutsTimingAndTextAtFrame() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 3.0, text: "Hello there world")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [segment]

        model.splitSubtitleSegment(
            segmentID: segment.id,
            splitFrame: 60,
            leftText: "Hello there",
            rightText: "world"
        )

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles.map(\.index) == [1, 2])
        #expect(model.subtitles[0].id == segment.id)
        #expect(abs(model.subtitles[0].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)
        #expect(model.subtitles[0].text == "Hello there")
        #expect(model.subtitles[1].text == "world")
        #expect(model.selectedSubtitleID == model.subtitles[1].id)
        #expect(model.statusMessage == AppUIStrings.subtitleSplitMessage)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func splitSubtitleSegmentClampsToMinimumFrameSpan() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "- Left\n- Right")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [segment]

        model.splitSubtitleSegment(
            segmentID: segment.id,
            splitFrame: 1,
            leftText: "- Left",
            rightText: "- Right"
        )

        #expect(model.subtitles.count == 2)
        #expect(abs(model.subtitles[0].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.1) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.1) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.0) < 0.0001)
        #expect(model.subtitles[0].text == "Left")
        #expect(model.subtitles[1].text == "Right")
    }

    @Test func diamondBoundaryAdjustmentMovesAttachedNeighborEdges() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Right")
        model.subtitles = [left, right]

        model.adjustSubtitleBoundary(segmentID: right.id, edge: .start, targetFrame: 45)

        #expect(abs((model.subtitles[0].end) - 1.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 1.5) < 0.0001)
        #expect(model.statusMessage == AppUIStrings.segmentBoundaryAdjustedMessage)
    }

    @Test func diamondBoundaryAdjustmentDoesNothingAcrossDetachedGap() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next")
        model.subtitles = [current, next]

        model.adjustSubtitleBoundary(segmentID: current.id, edge: .end, targetFrame: 60)

        #expect(model.subtitles == [current, next])
        #expect(model.statusMessage != AppUIStrings.segmentBoundaryAdjustedMessage)
    }

    @Test func liveDiamondBoundaryDragCommitsSingleUndoStepOnRelease() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Right")
        model.subtitles = [left, right]

        model.beginSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(abs((model.subtitles[0].end) - 1.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 1.5) < 0.0001)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [left, right])
    }

    @Test func liveDetachedDiamondBoundaryDragDoesNotCreateUndoOrMoveSubtitles() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, targetFrame: 60)

        #expect(model.subtitles == [current, next])
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, targetFrame: 60)

        #expect(model.subtitles == [current, next])
        #expect(model.canUndoSubtitleEdit == false)
    }

    @Test func liveSubtitleSegmentMoveCommitsSingleUndoStepOnRelease() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, current, next]

        model.beginSubtitleSegmentMove(segmentID: current.id)
        model.updateSubtitleSegmentMove(segmentID: current.id, targetStartFrame: 31)

        #expect(abs((model.subtitles[1].start) - 1.0) < 0.0001)
        #expect(abs((model.subtitles[1].end) - 2.0) < 0.0001)
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleSegmentMove(segmentID: current.id, targetStartFrame: 31)

        #expect(model.statusMessage == AppUIStrings.subtitleSegmentMovedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [previous, current, next])
    }

    @Test func liveSubtitleSelectionMoveReflowsAndCommitsSingleUndoStep() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 5.0, end: 6.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, current, next]
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: current.id,
            selectedSegmentIDs: [current.id, next.id],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 90,
            endFrame: 180
        )

        model.beginSubtitleSelectionMove(selection)
        model.updateSubtitleSelectionMove(selection, targetStartFrame: 40)

        let previewCurrent = model.subtitles.first { $0.id == current.id }
        let previewNext = model.subtitles.first { $0.id == next.id }
        #expect(FrameClockSync.segmentFrameRange(for: previewCurrent!, fps: 30).lowerBound == 40)
        #expect(FrameClockSync.segmentFrameRange(for: previewNext!, fps: 30).lowerBound == 100)
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleSelectionMove(selection, targetStartFrame: 40)

        #expect(model.statusMessage == AppUIStrings.subtitleSegmentMovedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [previous, current, next])
    }

    @Test func liveSegmentArrowDragMovesOnlyDetachedEdgeUntilRelease() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Right")
        model.subtitles = [left, right]

        model.beginSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(abs((model.subtitles[0].start) - 0.0) < 0.0001)
        #expect(abs((model.subtitles[0].end) - 1.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 3.0) < 0.0001)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [left, right])
    }

    @Test func segmentArrowDragPullsAwayFromAttachedNeighborAndLeavesGap() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Right")
        model.subtitles = [left, right]

        model.beginSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 15)

        #expect(abs((model.subtitles[0].end) - 0.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 1.0) < 0.0001)
        #expect(model.timelineSubtitles.contains { segment in
            segment.isGap && abs(segment.start - 0.5) < 0.0001 && abs(segment.end - 1.0) < 0.0001
        })

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 15)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragClosesGapToPreviousByStretchingCurrentSegment() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        model.subtitles = [previous, current]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdge, targetFrame: 31)

        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdge, targetFrame: 31)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragClosesGapToNextByStretchingCurrentSegment() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 59)

        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 59)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragPushesAttachedNextSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(model.subtitles.map(\.id) == [current.id, next.id])
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.0) < 0.0001)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [current, next])
    }

    @Test func segmentArrowDragOverwritesDetachedCoveredNextSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 75)

        #expect(model.subtitles.map(\.id) == [current.id])
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.5) < 0.0001)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 75)

        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [current, next])
    }

    @Test func diamondBoundaryDragKeepsDesktopMinimumSpan() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Right")
        model.subtitles = [left, right]

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, targetFrame: 1)

        #expect(abs((model.subtitles[0].end) - 0.1) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 0.1) < 0.0001)
    }

    @Test func applySubtitleDurationWithRippleShiftsFollowingSegmentsForward() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        model.subtitles = [first, second, third]

        let didApply = model.applySubtitleDurationWithRipple(for: first.id, newDuration: 1.5)

        #expect(didApply)
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.5) < 0.0001)
        #expect(abs(model.subtitles[2].start - 2.5) < 0.0001)
        #expect(abs(model.subtitles[2].end - 3.5) < 0.0001)
        #expect(model.selectedSubtitleID == first.id)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func applySubtitleDurationWithRippleShiftsFollowingSegmentsEvenWhenTheyOverlapAnchorEnd() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 0.8, end: 1.6, text: "Second")
        let third = SubtitleSegment(index: 3, start: 1.6, end: 2.4, text: "Third")
        model.subtitles = [first, second, third]

        let didApply = model.applySubtitleDurationWithRipple(for: first.id, newDuration: 1.3)

        #expect(didApply)
        #expect(abs(model.subtitles[0].end - 1.3) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.1) < 0.0001)
        #expect(abs(model.subtitles[1].end - 1.9) < 0.0001)
        #expect(abs(model.subtitles[2].start - 1.9) < 0.0001)
        #expect(abs(model.subtitles[2].end - 2.7) < 0.0001)
        #expect(model.selectedSubtitleID == first.id)
    }

    @Test func applySubtitleDurationWithRippleReturnsFalseWhenDurationUnchanged() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        model.subtitles = [first]

        let didApply = model.applySubtitleDurationWithRipple(for: first.id, newDuration: 1.0)

        #expect(didApply == false)
        #expect(model.subtitles == [first])
    }

    private func makePairedFixture(
        stem: String,
        videoExtension: String = "mp4"
    ) throws -> (directory: URL, videoURL: URL, srtURL: URL) {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let videoURL = directory.appending(path: "\(stem).\(videoExtension)")
        let srtURL = directory.appending(path: "\(stem).srt")
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())
        try """
        1
        00:00:00,000 --> 00:00:01,000
        Hello from SRT

        """.write(to: srtURL, atomically: true, encoding: .utf8)
        return (directory, videoURL, srtURL)
    }

    private func makeTextFixture(stem: String) throws -> (directory: URL, textURL: URL) {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let textURL = directory.appending(path: "\(stem).txt")
        try """
        Line one

          Line two
        
        Line three
        """.write(to: textURL, atomically: true, encoding: .utf8)
        return (directory, textURL)
    }

    private func makeAISSProjectFixture() throws -> (projectURL: URL, finalSRTURL: URL, stt1URL: URL, stt2URL: URL) {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let subtitlesDirectory = directory
            .appending(path: "Project Fixture.assets", directoryHint: .isDirectory)
            .appending(path: "subtitles", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: subtitlesDirectory, withIntermediateDirectories: true)

        let projectURL = directory.appending(path: "Project Fixture.aissproj")
        let finalSRTURL = subtitlesDirectory.appending(path: "final.srt")
        let stt1URL = subtitlesDirectory.appending(path: "stt1.srt")
        let stt2URL = subtitlesDirectory.appending(path: "stt2.srt")

        try """
        {
          "project_name": "Project Fixture",
          "mode": "single",
          "video": {
            "primary_path": "project_video.mp4",
            "media_kind": "video",
            "duration_sec": 2,
            "primary_fps": 30,
            "total_frames": 60,
            "width": 640,
            "height": 360
          },
          "timeline": {
            "total_duration": 2,
            "timebase": {
              "primary_fps": 30,
              "total_frames": 60
            },
            "tracks": []
          },
          "subtitles": {
            "srt_path": "Project Fixture.assets/subtitles/final.srt",
            "storage": "external_srt",
            "segment_count": 2,
            "external_tracks": {
              "final": {
                "key": "final",
                "path": "Project Fixture.assets/subtitles/final.srt",
                "format": "srt",
                "source": "FINAL",
                "segment_count": 2
              }
            }
          },
          "asset_storage": {
            "mode": "external_srt",
            "base_dir": "Project Fixture.assets",
            "timebase": {
              "unit": "frame",
              "primary_fps": 30
            },
            "tracks": {
              "final": {
                "key": "final",
                "path": "Project Fixture.assets/subtitles/final.srt",
                "format": "srt",
                "source": "FINAL",
                "segment_count": 2
              },
              "stt_stt1": {
                "key": "stt_stt1",
                "path": "Project Fixture.assets/subtitles/stt1.srt",
                "format": "srt",
                "source": "STT1",
                "segment_count": 1
              },
              "stt_stt2": {
                "key": "stt_stt2",
                "path": "Project Fixture.assets/subtitles/stt2.srt",
                "format": "srt",
                "source": "STT2",
                "segment_count": 1
              }
            }
          },
          "editor_state": {
            "media_files": ["project_video.mp4"],
            "stt": {
              "external_tracks": {
                "STT1": {
                  "key": "stt_stt1",
                  "path": "Project Fixture.assets/subtitles/stt1.srt",
                  "format": "srt",
                  "source": "STT1",
                  "segment_count": 1
                },
                "STT2": {
                  "key": "stt_stt2",
                  "path": "Project Fixture.assets/subtitles/stt2.srt",
                  "format": "srt",
                  "source": "STT2",
                  "segment_count": 1
                }
              }
            },
            "workspace": {
              "last_playhead": 0.5
            }
          }
        }
        """.write(to: projectURL, atomically: true, encoding: .utf8)

        try """
        1
        00:00:00,000 --> 00:00:01,000
        Project final one

        2
        00:00:01,000 --> 00:00:02,000
        Project final two

        """.write(to: finalSRTURL, atomically: true, encoding: .utf8)
        try """
        1
        00:00:00,000 --> 00:00:01,000
        Project STT1 candidate

        """.write(to: stt1URL, atomically: true, encoding: .utf8)
        try """
        1
        00:00:00,500 --> 00:00:01,500
        Project STT2 candidate

        """.write(to: stt2URL, atomically: true, encoding: .utf8)

        return (projectURL, finalSRTURL, stt1URL, stt2URL)
    }

    private func makeAutosaveDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    }

    private func autosaveFiles(in directory: URL) -> (srtURL: URL?, metadataURL: URL?) {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )) ?? []
        let srtURL = urls.first(where: { $0.pathExtension == "srt" })
        let metadataURL = urls.first(where: { $0.pathExtension == "json" })
        return (srtURL, metadataURL)
    }

    private func loadAutosaveMetadata(from url: URL) throws -> SubtitleAutosaveBackupMetadata {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(SubtitleAutosaveBackupMetadata.self, from: data)
    }
}

@MainActor
private final class RecordingAppExitRequester: AppExitRequesting {
    private(set) var didRequestExit = false

    func requestAppExit() {
        didRequestExit = true
    }
}
