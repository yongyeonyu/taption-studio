import AVFoundation
import CoreGraphics
import Foundation
import UniformTypeIdentifiers
import Testing
@testable import Taption

extension ContentViewModelTests {
    @Test func appLaunchAlwaysStartsWithAdminModeDisabledWithoutDroppingInternalChannel() {
        defer {
            AppEnvironment.adminModeOverride = nil
            ContentViewModel.adminModeOverrideResetEnabledInTests = false
        }
        ContentViewModel.adminModeOverrideResetEnabledInTests = true
        AppEnvironment.adminModeOverride = true

        let model = ContentViewModel(
            previewMode: false,
            appEnvironment: AppEnvironment(environment: ["AISS_APP_CHANNEL": "internal"])
        )

        #expect(AppEnvironment.adminModeOverride == nil)
        #expect(!model.appEnvironment.isInternalBuild)
        #expect(model.appEnvironment.supportsInternalBuildControls)
        #expect(model.internalBuildConfiguration == nil)

        model.toggleAdminMode()
        #expect(AppEnvironment.adminModeOverride == true)
        #expect(model.appEnvironment.isInternalBuild)
        #expect(model.internalBuildConfiguration != nil)
    }

    @Test func releaseChannelNeverEnablesAdminModeSurface() {
        defer { AppEnvironment.adminModeOverride = nil }
        AppEnvironment.adminModeOverride = true
        let releaseEnvironment = AppEnvironment(environment: ["AISS_APP_CHANNEL": "release"])

        #expect(!releaseEnvironment.isInternalBuild)
        #expect(!releaseEnvironment.supportsInternalBuildControls)

        let model = ContentViewModel(
            previewMode: false,
            appEnvironment: releaseEnvironment
        )

        model.toggleAdminMode()
        #expect(!model.appEnvironment.isInternalBuild)
        #expect(model.internalBuildConfiguration == nil)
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
        #expect(events.first?.1["decision_reason"] == .string("save_probability_test_default"))
        #expect(events.first?.1["required_watch_seconds"] == .int(0))
        #expect(events.first?.1["voice_script_recording_count"] == .int(0))
    }

    @Test func requestSRTExportShowsAdGateWhenSaveAdOverrideForcesAd() {
        let model = ContentViewModel(previewMode: false, srtSaveAdGateOverride: true)
        let configuration = AdMobRuntimeConfiguration.current()
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")]

        model.requestSRTExport()

        #expect(model.isSRTExportPresented == false)
        #expect(model.srtExportAdGatePresentation?.placement == .srtExport)
        #expect(model.srtExportAdGatePresentation?.format == .shortInterstitial)
        #expect(model.srtExportAdGatePresentation?.adUnitID == configuration.saveInterstitialAdUnitID)
        #expect(model.pendingSRTExportAdRequest?.shouldShowAd == true)
    }

    @Test func requestSRTExportUses20PercentProbabilityHitWithoutOverride() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            srtSaveAdRandomValueProvider: { 0.19 },
            srtSaveAdIgnoreTestDefault: true,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let configuration = AdMobRuntimeConfiguration.current()
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")]

        model.requestSRTExport()

        #expect(model.isSRTExportPresented == false)
        #expect(model.srtExportAdGatePresentation?.placement == .srtExport)
        #expect(model.srtExportAdGatePresentation?.adUnitID == configuration.saveInterstitialAdUnitID)
        #expect(model.pendingSRTExportAdRequest?.shouldShowAd == true)
        #expect(model.pendingSRTExportAdRequest?.format == .shortInterstitial)
        #expect(recorder.events.first?.1["decision_reason"] == .string("save_probability_hit_20_percent"))
    }

    @Test func requestSRTExportUses20PercentProbabilitySkipWithoutOverride() throws {
        let recorder = AutomationEventRecorder()
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            srtSaveAdRandomValueProvider: { 0.20 },
            srtSaveAdIgnoreTestDefault: true,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")]

        model.requestSRTExport()

        let localProjectURL = try #require(model.loadedAISSProjectURL)
        #expect(model.srtExportAdGatePresentation == nil)
        #expect(model.isSRTExportPresented == false)
        #expect(localProjectURL.deletingLastPathComponent().standardizedFileURL.path == localProject.directory.standardizedFileURL.path)
        #expect(model.statusMessage == AppUIStrings.localProjectSavedMessage(localProjectURL.lastPathComponent))
        #expect(model.pendingSRTExportAdRequest?.shouldShowAd == false)
        #expect(model.pendingSRTExportAdRequest?.format == MonetizationAdFormat.none)
        #expect(recorder.events.first?.1["decision_reason"] == .string("save_probability_skip_20_percent"))
    }

    @Test func requestSRTExportSkipsAdGateWhenSaveAdOverrideDisablesAd() throws {
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            srtSaveAdGateOverride: false
        )
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")]

        model.requestSRTExport()

        let localProjectURL = try #require(model.loadedAISSProjectURL)
        #expect(model.srtExportAdGatePresentation == nil)
        #expect(model.isSRTExportPresented == false)
        #expect(localProjectURL.deletingLastPathComponent().standardizedFileURL.path == localProject.directory.standardizedFileURL.path)
        #expect(model.statusMessage == AppUIStrings.localProjectSavedMessage(localProjectURL.lastPathComponent))
        #expect(model.pendingSRTExportAdRequest?.shouldShowAd == false)
        #expect(model.pendingSRTExportAdRequest?.format == MonetizationAdFormat.none)
    }

    @Test func continuingSRTExportAdGateCompletesPlaceholderAndSavesManagedProject() async throws {
        let recorder = AutomationEventRecorder()
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let configuration = AdMobRuntimeConfiguration.current()
        model.subtitles = SubtitleSegment.examples

        model.requestSRTExport()
        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks()
        let events = recorder.events

        let localProjectURL = try #require(model.loadedAISSProjectURL)
        let localFinalURL = try #require(model.projectEditableFinalTrackURL)
        #expect(model.srtExportAdGatePresentation == nil)
        #expect(model.isSRTExportPresented == false)
        #expect(localProjectURL.deletingLastPathComponent().standardizedFileURL.path == localProject.directory.standardizedFileURL.path)
        #expect(FileManager.default.fileExists(atPath: localFinalURL.path))
        #expect(model.statusMessage == AppUIStrings.localProjectSavedMessage(localProjectURL.lastPathComponent))
        let adEvent = events.first { $0.0 == "ad_adapter_result" }
        #expect(adEvent?.1["provider"] == .string(AdMobAdapterProvider.admob.rawValue))
        #expect(adEvent?.1["placement"] == .string(MonetizationAdPlacement.srtExport.rawValue))
        #expect(adEvent?.1["ad_format"] == .string(MonetizationAdFormat.shortInterstitial.rawValue))
        #expect(adEvent?.1["ad_unit_id"] == .string(configuration.saveInterstitialAdUnitID))
        #expect(adEvent?.1["status"] == .string(AdMobAdapterResultStatus.completed.rawValue))
        #expect(adEvent?.1["purchase_state"] == .string("free"))
        #expect(adEvent?.1["context"] == .string("srt_export"))
        let localSaveEvent = events.first { $0.0 == "local_project_saved" }
        #expect(localSaveEvent?.1["reason"] == .string("save_action"))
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

    @Test func continuingSRTExportAdGateRetriesDuplicateFullScreenAdBeforeSaving() async {
        let recorder = AutomationEventRecorder()
        let adProbe = ScriptedAdMobAdServingProbe(results: [
            .init(
                status: .failed,
                message: AdMobAdapterResult.duplicateFullScreenAdMessage
            ),
            .init(
                status: .completed,
                message: "Injected completed result."
            )
        ])
        let model = ContentViewModel(
            previewMode: false,
            adMobAdServing: adProbe,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.requestSRTExport()
        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks(until: {
            adProbe.requests.count == 2 && model.isSRTExportPresented
        })

        #expect(adProbe.requests.count == 2)
        #expect(model.srtExportAdGatePresentation == nil)
        #expect(model.isSRTExportPresented == true)
        #expect(recorder.events.contains { entry in
            entry.0 == "export_ad_gate_duplicate_retry_requested"
                && entry.1["placement"] == .string(MonetizationAdPlacement.srtExport.rawValue)
        })
    }

    @Test func continuingSRTExportAdGateDoesNotBypassDuplicateFullScreenAdFailure() async {
        let recorder = AutomationEventRecorder()
        let adProbe = ScriptedAdMobAdServingProbe(results: [
            .init(
                status: .failed,
                message: AdMobAdapterResult.duplicateFullScreenAdMessage
            ),
            .init(
                status: .failed,
                message: AdMobAdapterResult.duplicateFullScreenAdMessage
            )
        ])
        let model = ContentViewModel(
            previewMode: false,
            adMobAdServing: adProbe,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.requestSRTExport()
        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks(until: {
            adProbe.requests.count == 2 && model.srtExportAdGatePresentation == nil
        })

        #expect(adProbe.requests.count == 2)
        #expect(model.isSRTExportPresented == false)
        #expect(model.statusMessage == AppUIStrings.srtExportAdGateUnavailableMessage)
        #expect(recorder.events.contains { entry in
            entry.0 == "export_ad_gate_duplicate_not_bypassed"
                && entry.1["placement"] == .string(MonetizationAdPlacement.srtExport.rawValue)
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
            model.isSubtitleVideoExportPickerPresented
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
            model.isSubtitleVideoExportPickerPresented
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

    @Test func premiumSRTExportPromptsForSpeakerColorSaveWhenSpeakerAssignmentsExist() async throws {
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let model = ContentViewModel(
            previewMode: false,
            monetizationState: .removeAdsActive,
            editorInterfaceSettings: EditorInterfaceSettings(subtitleSaveFormat: .speakerColorTags),
            localProjectStore: localProject.store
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

        let localProjectURL = try #require(model.loadedAISSProjectURL)
        let localFinalURL = try #require(model.projectEditableFinalTrackURL)
        let savedLocalFinal = try String(contentsOf: localFinalURL, encoding: .utf8)
        #expect(model.subtitleSpeakerSavePrompt == nil)
        #expect(model.isSRTExportPresented == false)
        #expect(localProjectURL.deletingLastPathComponent().standardizedFileURL.path == localProject.directory.standardizedFileURL.path)
        #expect(savedLocalFinal.contains("<font color=\"#579DFF\">Hello</font>"))
    }

    @Test func freeFCPXMLExportStopsAtPremiumRequirement() {
        defer { AppEnvironment.adminModeOverride = nil }
        AppEnvironment.adminModeOverride = true
        let model = ContentViewModel(previewMode: true)

        model.requestFCPXMLExport()

        #expect(model.isSRTExportPresented == false)
        #expect(model.isFCPXMLExportPickerPresented == false)
        #expect(model.statusMessage == AppUIStrings.fcpxmlExportPremiumRequiredMessage)
    }

    @Test func premiumFCPXMLExportAutoSavesSRTSidecarBeforeProjectExport() async throws {
        defer { AppEnvironment.adminModeOverride = nil }
        AppEnvironment.adminModeOverride = true
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let videoURL = directory.appendingPathComponent("Clip One.mov")
        try Data([0x00, 0x01]).write(to: videoURL)
        let model = ContentViewModel(previewMode: true, monetizationState: .removeAdsActive)
        model.selectedVideoURL = videoURL
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")]

        model.requestFCPXMLExport()
        await waitForViewModelTasks(until: { model.fcpxmlExportPreparedURL != nil })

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
        defer { AppEnvironment.adminModeOverride = nil }
        AppEnvironment.adminModeOverride = true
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

    @Test func premiumFCPXMLExportExcludeVideoPreparesSubtitleOnlyProjectAutomatically() async throws {
        defer { AppEnvironment.adminModeOverride = nil }
        AppEnvironment.adminModeOverride = true
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let videoURL = directory.appendingPathComponent("clip.mov")
        try Data([0x00, 0x01]).write(to: videoURL)
        let model = ContentViewModel(previewMode: true, monetizationState: .removeAdsActive)
        model.selectedVideoURL = videoURL
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Caption")]

        model.requestFCPXMLExport(videoMode: .excludeVideo)
        await waitForViewModelTasks(until: { model.fcpxmlExportPreparedURL != nil })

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
        #expect(xml.contains("<title ref=\"r3\" lane=\"1\""))

        model.handleFCPXMLExportPickerCompletion(.success(exportURLs))
    }

    @Test func premiumLumaNewProjectPreparesPackageAutomatically() async throws {
        defer { AppEnvironment.adminModeOverride = nil }
        AppEnvironment.adminModeOverride = true
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let videoURL = directory.appendingPathComponent("Luma Clip.mov")
        try Data((0..<8192).map { UInt8($0 % 251) }).write(to: videoURL)
        let model = ContentViewModel(previewMode: true, monetizationState: .removeAdsActive)
        model.selectedVideoURL = videoURL
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello Luma"),
            SubtitleSegment(index: 2, start: 1.2, end: 2, text: "Second")
        ]

        model.requestLumaExport(action: .newProject)
        await waitForViewModelTasks(until: { model.lumaPreparedPrimaryURL != nil })

        let packageURL = try #require(model.lumaPreparedPrimaryURL)
        let exportURLs = model.lumaPreparedExportURLs
        let preparedDirectoryURL = try #require(model.lumaPreparedDirectoryURL)
        #expect(model.isLumaExportPickerPresented == true)
        #expect(model.statusMessage == AppUIStrings.lumaProjectReadyMessage)
        #expect(packageURL.pathExtension == "lfpackage")
        #expect(exportURLs == [packageURL])
        #expect(packageURL.deletingLastPathComponent() == preparedDirectoryURL)
        #expect(FileManager.default.fileExists(atPath: packageURL.path))

        model.handleLumaExportPickerCompletion(.success(exportURLs))
        #expect(FileManager.default.fileExists(atPath: packageURL.path) == false)
    }

    @Test func freeSRTExportSkipsSpeakerColorSavePromptAndExportsPlainSRT() async throws {
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello", speaker: "00")
        ]

        model.requestSRTExport()
        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks()

        let localFinalURL = try #require(model.projectEditableFinalTrackURL)
        let savedLocalFinal = try String(contentsOf: localFinalURL, encoding: .utf8)
        #expect(model.subtitleSpeakerSavePrompt == nil)
        #expect(model.isSRTExportPresented == false)
        #expect(!savedLocalFinal.contains("<font color="))
    }

    @Test func continuingSRTExportDirectlySavesLoadedSRTFile() async throws {
        let recorder = AutomationEventRecorder()
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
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
        let localProjectURL = try #require(model.loadedAISSProjectURL)
        let localFinalURL = try #require(model.projectEditableFinalTrackURL)
        #expect(localProjectURL.deletingLastPathComponent().standardizedFileURL.path == localProject.directory.standardizedFileURL.path)
        #expect(localProjectURL.pathExtension == "aissproj")
        #expect(localFinalURL.lastPathComponent == "final.srt")
        #expect(model.selectedSrtURL?.standardizedFileURL.path == localFinalURL.standardizedFileURL.path)
        #expect(model.recentProjects.first?.path == localProjectURL.standardizedFileURL.path)
        #expect(model.statusMessage == AppUIStrings.localProjectSavedMessage(localProjectURL.lastPathComponent))
        let savedLocalFinal = try String(contentsOf: localFinalURL, encoding: .utf8)
        #expect(savedLocalFinal.contains("Saved over current file"))
        let loadedLocalProject = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: localProjectURL)
        #expect(loadedLocalProject.subtitles.map(\.text) == ["Saved over current file"])
        #expect(model.unsavedSubtitleChanges.isEmpty)
        let saveEvent = recorder.events.first { $0.0 == "srt_export_completed" }
        #expect(saveEvent?.1["filename"] == .string("direct_save.srt"))
        #expect(saveEvent?.1["save_action"] == .string("save"))
        #expect(saveEvent?.1["save_mode"] == .string("direct"))
        let localSaveEvent = recorder.events.first { $0.0 == "local_project_saved" }
        #expect(localSaveEvent?.1["reason"] == .string("srt_save_success"))
        #expect(localSaveEvent?.1["project_folder"] == .string("project"))
    }

    @Test func saveWithoutLoadedSRTCreatesManagedProjectFile() async throws {
        let recorder = AutomationEventRecorder()
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            srtSaveAdGateOverride: false,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Album Video.mov"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1.2, text: "New project line")
        ]

        model.requestSRTExport()
        await waitForViewModelTasks()

        let localProjectURL = try #require(model.loadedAISSProjectURL)
        let localFinalURL = try #require(model.projectEditableFinalTrackURL)
        #expect(model.isSRTExportPresented == false)
        #expect(model.srtExportAdGatePresentation == nil)
        #expect(localProjectURL.deletingLastPathComponent().standardizedFileURL.path == localProject.directory.standardizedFileURL.path)
        #expect(localProjectURL.lastPathComponent == "Album Video.aissproj")
        #expect(FileManager.default.fileExists(atPath: localProjectURL.path))
        #expect(FileManager.default.fileExists(atPath: localFinalURL.path))
        #expect(model.selectedSrtURL?.standardizedFileURL.path == localFinalURL.standardizedFileURL.path)
        #expect(model.recentProjects.first?.path == localProjectURL.standardizedFileURL.path)
        #expect(model.statusMessage == AppUIStrings.localProjectSavedMessage("Album Video.aissproj"))
        let loadedLocalProject = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: localProjectURL)
        #expect(loadedLocalProject.document.video.displayName == "Album Video.mov")
        #expect(loadedLocalProject.subtitles.map(\.text) == ["New project line"])
        let localSaveEvent = recorder.events.first { $0.0 == "local_project_saved" }
        #expect(localSaveEvent?.1["reason"] == .string("save_action"))
    }

    @Test func localProjectRestoresLastEditedSubtitleMarkerAndClearsDisplayAfterSave() throws {
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "Intro")
        let second = SubtitleSegment(index: 2, start: 1.2, end: 2.4, text: "Last edited line")
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            srtSaveAdGateOverride: false
        )
        model.videoState = VideoPresentationState(
            currentTime: 1.4,
            duration: 3,
            currentFrame: 42,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Marker Test.mov"
        )
        model.subtitles = [first, second]
        model.selectedSubtitleID = second.id

        #expect(model.saveCurrentLocalProjectForSaveAction(reason: "test_last_edited_marker"))
        #expect(model.restoredLastEditedSubtitleID == nil)
        let projectURL = try #require(model.loadedAISSProjectURL)
        let document = try AISSProjectReader.load(from: projectURL)
        #expect(document.editorState.lastEditedSegment?.segmentID == second.id.uuidString)
        #expect(document.editorState.lastEditedSegment?.cueIndex == 2)
        #expect(document.editorState.lastEditedSegment?.startFrame == 36)
        #expect(document.editorState.lastEditedSegment?.endFrame == 72)

        let reopened = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            srtSaveAdGateOverride: false
        )
        reopened.loadAISSProject(from: projectURL)

        let restoredID = try #require(reopened.restoredLastEditedSubtitleID)
        #expect(reopened.selectedSubtitleID == nil)
        #expect(reopened.subtitles.first { $0.id == restoredID }?.text == "Last edited line")

        #expect(reopened.saveCurrentLocalProjectForSaveAction(reason: "test_last_edited_marker_clear"))
        #expect(reopened.restoredLastEditedSubtitleID == nil)
    }

    @Test func directSaveAfterAdRefreshesPlaybackObservationBeforeNextPlay() async throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let fixture = try makePairedFixture(stem: "direct_save_playback_recovery")
        model.handleImportResult(.success([fixture.srtURL]))
        let player = model.playbackController.preparePlayer(
            for: URL(fileURLWithPath: "/tmp/missing-playback-fixture.mp4"),
            disablePlayer: false,
            onTimeUpdate: { _, _ in },
            onPlaybackEnded: {}
        )
        model.player = player
        model.playbackController.syncPlaybackActive(true)
        model.setPlaybackActive(true)

        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Saved with playback recovery")

        model.requestSRTExport()
        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks()

        #expect(model.isPlaying == false)
        #expect(model.playbackController.isPlaying == false)
        #expect(recorder.events.contains { entry in
            entry.0 == "playback_external_presentation_recovered"
                && entry.1["reason"] == .string("srt_export_ad_gate_completed")
        })
        #expect(recorder.events.contains { entry in
            entry.0 == "playback_external_presentation_recovered"
                && entry.1["reason"] == .string("srt_save_success")
        })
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

    @Test func timingChangesFromTimelineWriteAutosaveBackupThroughSharedEditPath() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let model = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory),
            subtitleAutosaveDebounceInterval: 0
        )
        let fixture = try makePairedFixture(stem: "autosave_timing")

        model.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleTiming(for: firstID, startText: "00:00:00,400", endText: "00:00:01,800")
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        let srtURL = try #require(autosaveFiles(in: backupDirectory).srtURL)
        let savedContent = try String(contentsOf: srtURL, encoding: .utf8)

        #expect(savedContent.contains("00:00:00,400 --> 00:00:01,800"))
    }

    @Test func autosaveUsesTenSecondDefaultInterval() {
        let model = ContentViewModel(previewMode: false)

        #expect(model.subtitleAutosaveDebounceInterval == 10)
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

    @Test func launchSkipsAutosaveRecoveryPromptWhenBackupHasNoSubtitles() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory)
        let context = SubtitleAutosaveBackupContext(displayStem: "empty", rawIdentity: "empty")
        let metadata = SubtitleAutosaveBackupMetadata(
            savedAt: Date(),
            trigger: "debounce",
            sourceDisplayName: "empty.srt",
            subtitleCount: 0,
            changedSegmentCount: 0,
            projectPath: nil,
            subtitlePath: nil,
            videoPath: nil,
            photoLibraryVideoIdentifier: nil,
            subtitleMetadata: nil
        )
        let env = SubtitleAutosaveBackupEnvironment(
            playheadFrame: 0,
            zoomScale: 1,
            editHistory: nil
        )
        _ = try store.writeBackup(for: context, metadata: metadata, srtContent: "", env: env)
        let model = ContentViewModel(
            previewMode: false,
            removeAdsEntitlementRestorer: { Task { RemoveAdsStoreKitResult(status: .notPurchased) } },
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveRecoveryEnabled: true
        )

        model.onAppear()
        await waitForViewModelTasks()

        #expect(model.subtitleAutosaveRecoveryPrompt == nil)
    }

    @Test func launchInterstitialMonetizationStateForcesFreeInReleaseAndInternalChannels() {
        let internalEnv = [
            "AISS_APP_CHANNEL": "internal",
            "AISS_ACCESS_MODE": "paid"
        ]
        let releaseEnv = [
            "AISS_APP_CHANNEL": "release",
            "AISS_ACCESS_MODE": "paid"
        ]

        let internalState = ContentViewModel.launchInterstitialMonetizationState(
            from: .removeAdsActive,
            appEnvironment: AppEnvironment(environment: internalEnv),
            environment: internalEnv
        )
        let releaseState = ContentViewModel.launchInterstitialMonetizationState(
            from: .removeAdsActive,
            appEnvironment: AppEnvironment(environment: releaseEnv),
            environment: releaseEnv
        )

        #expect(internalState == .free)
        #expect(releaseState == .free)
    }

    @Test func launchInterstitialMonetizationStateRespectsDisableOverride() {
        let env = [
            "AISS_APP_CHANNEL": "internal",
            "AISS_ACCESS_MODE": "paid",
            "AISS_FORCE_LAUNCH_AD_MODE": "0"
        ]

        let state = ContentViewModel.launchInterstitialMonetizationState(
            from: .removeAdsActive,
            appEnvironment: AppEnvironment(environment: [
                "AISS_APP_CHANNEL": "internal",
                "AISS_ACCESS_MODE": "paid"
            ]),
            environment: env
        )

        #expect(state == .removeAdsActive)
    }

    @Test func launchInterstitialEnvironmentForStartPreservesExplicitDisableOverride() {
        let env = [
            "AISS_APP_CHANNEL": "internal",
            "AISS_FORCE_LAUNCH_AD_MODE": "0"
        ]

        let launchEnvironment = ContentViewModel.launchInterstitialEnvironmentForStart(environment: env)

        #expect(launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] == "0")
    }

    @Test func onAppearLaunchInterstitialForcesLaunchAdPathForReleasePaidState() async {
        let recorder = AutomationEventRecorder()
        let adProbe = SequencedAdMobAdServingProbe(statuses: [.completed])
        let model = ContentViewModel(
            previewMode: false,
            monetizationState: .removeAdsActive,
            appEnvironment: AppEnvironment(
                environment: [
                    "AISS_APP_CHANNEL": "release",
                    "AISS_ACCESS_MODE": "paid"
                ]
            ),
            removeAdsEntitlementRestorer: { Task { RemoveAdsStoreKitResult(status: .notPurchased) } },
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            adMobAdServing: adProbe,
            launchInterstitialPresentationOverride: nil,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.onAppear()
        await waitForViewModelTasks(until: {
            adProbe.requests.first(where: { $0.placement == .appLaunchInterstitial }) != nil
        })

        let launchRequest = adProbe.requests.first(where: { $0.placement == .appLaunchInterstitial })
        #expect(launchRequest?.adUnit?.adUnitID == AdMobRuntimeConfiguration.current().saveInterstitialAdUnitID)
        #expect(!recorder.events.contains { entry in
            entry.0 == "launch_interstitial_skipped"
            && entry.1["reason"] == .string("disabled_by_settings")
        })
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
            appEnvironment: AppEnvironment(environment: ["AISS_FORCE_LAUNCH_AD_MODE": "1"]),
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

    @Test func launchInterstitialWatchdogReleasesBlockingWhenAdNeverReturns() async {
        let recorder = AutomationEventRecorder()
        let adProbe = SuspendedAdMobAdServingProbe()
        let model = ContentViewModel(
            previewMode: false,
            appEnvironment: AppEnvironment(environment: [
                "AISS_FORCE_LAUNCH_AD_MODE": "1",
                "AISS_LAUNCH_INTERSTITIAL_MAX_BLOCK_SECONDS": "0.3"
            ]),
            removeAdsEntitlementRestorer: { Task { RemoveAdsStoreKitResult(status: .notPurchased) } },
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            adMobAdServing: adProbe,
            launchInterstitialPresentationOverride: true,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.onAppear()
        await waitForViewModelTasks(until: {
            model.isLaunchInterstitialBlocking && adProbe.showCallCount == 1
        })

        #expect(model.isLaunchInterstitialBlocking)

        await waitForViewModelTasks(until: {
            !model.isLaunchInterstitialBlocking
        })

        #expect(!model.isLaunchInterstitialBlocking)
        #expect(recorder.events.contains { entry in
            entry.0 == "launch_interstitial_forced_resolve"
                && entry.1["reason"] == .string("watchdog_timeout")
        })
        #expect(recorder.events.contains { entry in
            entry.0 == "launch_interstitial_watchdog_elapsed"
                && entry.1["reason"] == .string("blocking_timeout_without_ad_cancel")
        })
    }

    @Test func dismissingLaunchInterstitialOverlayImmediatelyReleasesBlocking() async {
        let recorder = AutomationEventRecorder()
        let adProbe = SuspendedAdMobAdServingProbe()
        let model = ContentViewModel(
            previewMode: false,
            appEnvironment: AppEnvironment(environment: [
                "AISS_FORCE_LAUNCH_AD_MODE": "1"
            ]),
            removeAdsEntitlementRestorer: { Task { RemoveAdsStoreKitResult(status: .notPurchased) } },
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            adMobAdServing: adProbe,
            launchInterstitialPresentationOverride: true,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.onAppear()
        await waitForViewModelTasks(until: {
            model.isLaunchInterstitialBlocking && adProbe.showCallCount == 1
        })

        model.dismissLaunchInterstitialBlockingOverlay()
        await waitForViewModelTasks(until: {
            !model.isLaunchInterstitialBlocking
        })

        #expect(!model.isLaunchInterstitialBlocking)
        #expect(recorder.events.contains { entry in
            entry.0 == "launch_interstitial_forced_resolve"
                && entry.1["reason"] == .string("user_dismissed_overlay")
        })
    }

    @Test func launchInterstitialDoesNotRepeatAfterFirstSessionAttempt() async {
        let recorder = AutomationEventRecorder()
        let adProbe = SequencedAdMobAdServingProbe(statuses: [.completed, .completed])
        let model = ContentViewModel(
            previewMode: false,
            appEnvironment: AppEnvironment(environment: [
                "AISS_FORCE_LAUNCH_AD_MODE": "1"
            ]),
            removeAdsEntitlementRestorer: { Task { RemoveAdsStoreKitResult(status: .notPurchased) } },
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            adMobAdServing: adProbe,
            launchInterstitialPresentationOverride: true,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.onAppear()
        await waitForViewModelTasks(until: {
            adProbe.requests.count == 1 && !model.isLaunchInterstitialBlocking
        })

        model.onAppear()
        await waitForViewModelTasks()

        #expect(adProbe.requests.count == 1)
        #expect(recorder.events.contains { entry in
            entry.0 == "launch_interstitial_skipped"
                && entry.1["reason"] == .string("already_attempted_this_session")
        })
    }

    @Test func concurrentFullScreenAdRequestIsSuppressedWhileLaunchAdIsActive() async {
        let recorder = AutomationEventRecorder()
        let adProbe = SuspendedAdMobAdServingProbe()
        let model = ContentViewModel(
            previewMode: false,
            adMobAdServing: adProbe,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let launchRequest = AdMobAdapterRequest(
            decision: MonetizationAdDecision(
                placement: .appLaunchInterstitial,
                purchaseState: "free",
                shouldShowAd: true,
                format: .shortInterstitial,
                requiredWatchSeconds: nil,
                reason: "test_launch"
            ),
            adUnit: AdMobAdapterAdUnit(
                placement: .appLaunchInterstitial,
                format: .shortInterstitial,
                adUnitID: "launch-unit",
                provider: .admob,
                isTestUnit: true
            ),
            context: "launch"
        )
        let autosaveRequest = AdMobAdapterRequest(
            decision: MonetizationAdDecision(
                placement: .autosaveRecovery,
                purchaseState: "free",
                shouldShowAd: true,
                format: .shortInterstitial,
                requiredWatchSeconds: nil,
                reason: "test_autosave"
            ),
            adUnit: AdMobAdapterAdUnit(
                placement: .autosaveRecovery,
                format: .shortInterstitial,
                adUnitID: "autosave-unit",
                provider: .admob,
                isTestUnit: true
            ),
            context: "autosave_recovery"
        )

        let launchTask = Task { @MainActor in
            await model.showFullScreenAdRequest(launchRequest)
        }
        await waitForViewModelTasks(until: {
            adProbe.showCallCount == 1
        })

        let duplicate = await model.showFullScreenAdRequest(autosaveRequest)

        #expect(duplicate.status == .failed)
        #expect(ContentViewModel.isDuplicateFullScreenAdResult(duplicate))
        #expect(adProbe.showCallCount == 1)
        #expect(recorder.events.contains { entry in
            entry.0 == "fullscreen_ad_duplicate_suppressed"
                && entry.1["placement"] == .string(MonetizationAdPlacement.autosaveRecovery.rawValue)
        })

        adProbe.completeShow()
        _ = await launchTask.value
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
            removeAdsEntitlementRestorer: { Task { RemoveAdsStoreKitResult(status: .notPurchased) } },
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveRecoveryEnabled: true
        )
        secondLaunch.onAppear()
        await waitForViewModelTasks(until: { secondLaunch.subtitleAutosaveRecoveryPrompt != nil })
        secondLaunch.restoreSubtitleAutosaveRecovery()
        await waitForViewModelTasks()

        #expect(secondLaunch.subtitleAutosaveRecoveryPrompt == nil)
        #expect(secondLaunch.subtitles.first?.text == "Recovered restore text")
        #expect(secondLaunch.selectedSrtURL?.lastPathComponent == "autosave_recovery_restore.srt")
        #expect(secondLaunch.unsavedSubtitleChanges.isEmpty == false)
        #expect(secondLaunch.statusMessage == AppUIStrings.subtitleAutosaveRecoveryAppliedMessage)
    }

    @Test func requestingAutosaveRecoveryRestoreWaitsForAdBeforeApplyingBackup() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory)
        let firstLaunch = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveDebounceInterval: 0
        )
        let fixture = try makePairedFixture(stem: "autosave_recovery_ad")

        firstLaunch.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(firstLaunch.subtitles.first?.id)
        firstLaunch.updateSubtitleText(for: firstID, to: "Recovered after ad")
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
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveRecoveryEnabled: true
        )
        secondLaunch.onAppear()
        await waitForViewModelTasks(until: { secondLaunch.subtitleAutosaveRecoveryPrompt != nil })

        secondLaunch.requestSubtitleAutosaveRecoveryRestore()
        await waitForViewModelTasks(until: { adProbe.showCallCount == 1 })

        #expect(secondLaunch.pendingAutosaveRecoveryAdRequest?.placement == .autosaveRecovery)
        #expect(secondLaunch.subtitles.isEmpty)
        #expect(secondLaunch.subtitleAutosaveRecoveryPrompt != nil)

        adProbe.completeShow()
        await waitForViewModelTasks(until: { secondLaunch.subtitles.first?.text == "Recovered after ad" })

        #expect(secondLaunch.pendingAutosaveRecoveryAdRequest == nil)
        #expect(secondLaunch.subtitleAutosaveRecoveryPrompt == nil)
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
            removeAdsEntitlementRestorer: { Task { RemoveAdsStoreKitResult(status: .notPurchased) } },
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveRecoveryEnabled: true
        )
        secondLaunch.onAppear()
        await waitForViewModelTasks(until: { secondLaunch.subtitleAutosaveRecoveryPrompt != nil })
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
            removeAdsEntitlementRestorer: { Task { RemoveAdsStoreKitResult(status: .notPurchased) } },
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveRecoveryEnabled: true
        )
        secondLaunch.onAppear()
        await waitForViewModelTasks(until: {
            secondLaunch.subtitleAutosaveRecoveryPrompt != nil
        })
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
        let exportedFile = outputDirectory.appending(path: "voice_export_00.wav")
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

    @Test func cancellingSRTExportAdGateKeepsPendingSaveAdRequirement() {
        let model = ContentViewModel(previewMode: false, srtSaveAdGateOverride: true)
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")]

        model.requestSRTExport()
        model.cancelSRTExportAdGate()

        #expect(model.hasPendingSRTSaveAdRequirement == true)
        #expect(model.pendingSRTExportAdRequest == nil)
        #expect(model.srtExportAdGatePresentation == nil)
    }

    @Test func pendingSaveAdRequirementForcesGateEvenWhenOverrideWouldSkip() {
        let model = ContentViewModel(previewMode: false, srtSaveAdGateOverride: false)
        let configuration = AdMobRuntimeConfiguration.current()
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")]
        model.hasPendingSRTSaveAdRequirement = true

        model.requestSRTExport()

        #expect(model.hasPendingSRTSaveAdRequirement == true)
        #expect(model.isSRTExportPresented == false)
        #expect(model.srtExportAdGatePresentation?.placement == .srtExport)
        #expect(model.srtExportAdGatePresentation?.adUnitID == configuration.saveInterstitialAdUnitID)
        #expect(model.pendingSRTExportAdRequest?.shouldShowAd == true)
    }

    @Test func completingSRTExportAdGateClearsPendingSaveAdRequirement() async throws {
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            srtSaveAdGateOverride: true
        )
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")]

        model.requestSRTExport()
        #expect(model.hasPendingSRTSaveAdRequirement == true)

        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks()

        let localProjectURL = try #require(model.loadedAISSProjectURL)
        #expect(model.hasPendingSRTSaveAdRequirement == false)
        #expect(model.srtExportAdGatePresentation == nil)
        #expect(model.isSRTExportPresented == false)
        #expect(localProjectURL.deletingLastPathComponent().standardizedFileURL.path == localProject.directory.standardizedFileURL.path)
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

    @Test func onAppearRestoresFromPersistedPaidStateThenLaunchInterstitialPlays() async {
        let recorder = AutomationEventRecorder()
        let restoreProbe = RemoveAdsEntitlementRestoreProbe(result: .init(status: .notPurchased))
        let adProbe = SuspendedAdMobAdServingProbe()
        let model = ContentViewModel(
            previewMode: false,
            monetizationState: .removeAdsActive,
            appEnvironment: AppEnvironment(environment: [
                "AISS_FORCE_LAUNCH_AD_MODE": "1",
                "AISS_DEBUG_AUTO_RESTORE_PREMIUM_ON_LAUNCH": "1"
            ]),
            removeAdsEntitlementRestorer: { restoreProbe.restoreTask() },
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            adMobAdServing: adProbe,
            launchInterstitialPresentationOverride: true,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.onAppear()
        await waitForViewModelTasks(until: {
            adProbe.showCallCount == 1
        })

        #expect(restoreProbe.callCount == 1)
        #expect(model.monetizationState.removeAdsStatus == .inactive)
        #expect(model.isLaunchInterstitialBlocking)
        #expect(recorder.events.contains { event in
            event.0 == "launch_interstitial_skipped" &&
            event.1["reason"] == .string("disabled_by_settings")
        } == false)
        adProbe.completeShow()
        await waitForViewModelTasks(until: {
            recorder.events.contains { event in
                event.0 == "ad_adapter_result" &&
                event.1["placement"] == .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue)
            }
        })

        let launchAdResult = recorder.events.first { event in
            event.0 == "ad_adapter_result" &&
            event.1["placement"] == .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue)
        }
        #expect(launchAdResult != nil)
    }

    @Test func onAppearLaunchInterstitialRetriesWithInternalSampleInterstitialOnUnavailable() async {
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
            removeAdsEntitlementRestorer: { Task { RemoveAdsStoreKitResult(status: .notPurchased) } },
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            adMobAdServing: adProbe,
            launchInterstitialPresentationOverride: true,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.onAppear()
        await waitForViewModelTasks(until: {
            adProbe.requests.count == 2
        })

        let requests = adProbe.requests
        #expect(requests.count == 2)
        #expect(requests[0].adUnit?.adUnitID == AdMobRuntimeConfiguration.current().saveInterstitialAdUnitID)
        #expect(requests[0].adUnit?.isTestUnit == false)
        #expect(requests[1].adUnit?.adUnitID == AdMobRuntimeConfiguration.sampleInterstitialAdUnitID)
        #expect(requests[1].adUnit?.isTestUnit == true)
        #expect(recorder.events.contains { entry in
            entry.0 == "launch_interstitial_internal_sample_fallback_requested"
                && entry.1["placement"] == .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue)
                && entry.1["status"] == .string(AdMobAdapterResultStatus.unavailable.rawValue)
        })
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
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: .fileURL(URL(fileURLWithPath: "/tmp/sample-prepared-export.mov")),
            waveformSourceID: "sample.mp4",
            waveformCacheKey: "runtime-override:sample-prepared-export.mov"
        )
        model.waveformCache = WaveformLowResolutionCache.build(
            peaks: model.waveformPeaks,
            duration: 1,
            fps: 30,
            sourceID: "sample.mp4"
        )
        model.videoState = .preview
        model.isPlaying = true
        model.isSRTExportPresented = true
        let lumaDirectoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("LumaExitCleanup-\(UUID().uuidString)", isDirectory: true)
        let lumaPackageURL = lumaDirectoryURL.appendingPathComponent("Exit.lfpackage")
        try? FileManager.default.createDirectory(at: lumaDirectoryURL, withIntermediateDirectories: true)
        try? Data("luma".utf8).write(to: lumaPackageURL)
        model.lumaPreparedDirectoryURL = lumaDirectoryURL
        model.lumaPreparedPrimaryURL = lumaPackageURL
        model.lumaPreparedExportURLs = [lumaPackageURL]
        model.isLumaExportPickerPresented = true
        model.lumaTrackPrompt = LumaProjectTrackPromptState(
            projectTitle: "Exit",
            workingProjectURL: lumaPackageURL,
            workingDirectoryURL: lumaDirectoryURL,
            fileKind: .lfarchive,
            cueCount: 1,
            options: [],
            suggestedOptionID: nil
        )
        model.lumaProjectPreparationID = UUID()
        model.lumaProjectPreparationTask = Task {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
        }
        model.updateSubtitleText(for: SubtitleSegment.examples[0].id, to: "Exit undo source")
        model.undoSubtitleEdit()

        model.exitEditorSession()

        #expect(model.subtitles.isEmpty)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.selectedSrtURL == nil)
        #expect(model.selectedVideoURL == nil)
        #expect(model.loadedMediaRuntimeOverrides == nil)
        #expect(model.waveformPeaks.isEmpty)
        #expect(model.waveformCache.isEmpty)
        #expect(model.waveformLoadState == .idle)
        #expect(model.waveformSpeechRanges.isEmpty)
        #expect(model.waveformSpeechRegionLoadState == .idle)
        #expect(model.videoState == .empty)
        #expect(model.isPlaying == false)
        #expect(model.isSRTExportPresented == false)
        #expect(model.lumaPreparedPrimaryURL == nil)
        #expect(model.lumaPreparedExportURLs.isEmpty)
        #expect(model.lumaPreparedDirectoryURL == nil)
        #expect(model.lumaTrackPrompt == nil)
        #expect(model.lumaProjectPreparationTask == nil)
        #expect(model.lumaProjectPreparationID == nil)
        #expect(model.isLumaExportPickerPresented == false)
        #expect(FileManager.default.fileExists(atPath: lumaPackageURL.path) == false)
        #expect(model.canUndoSubtitleEdit == false)
        #expect(model.canRedoSubtitleEdit == false)
        #expect(model.statusMessage == AppUIStrings.editorExitedMessage)
        #expect(model.isHomeScreen == true)
    }
}
