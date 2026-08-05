import AVFoundation
import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// 665 regression pins — recognition requested for a media-less project must
/// fail closed BEFORE it starts, and a project document must never reach
/// AVFoundation as recognition media.
///
/// Device evidence (build 665, `apple_speechtranscriber_recognition_failed`):
/// `NSURL=file:///…/How-to-Filter-…-mp4.fcpxml`, AVFoundation -11828 with
/// `AVErrorFailedDependenciesKey=(assetProperty_Tracks)`, 0.504 s after the
/// menu had already published `.recognizing` at 12 % and installed one
/// placeholder row (`removed_temporary_row_count: 1`).
struct WhisperRecognitionMediaSourcePreflightTests {
    @Test func rejectsTaptionProjectDocumentURL() {
        let deviceObservedURL = URL(
            fileURLWithPath:
                "/var/mobile/Containers/Data/Application/232E3010/Library/Caches"
                + "/TaptionBetaDeviceTest/665-stt-apple-recognition-project"
                + "/How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide-mp4.fcpxml"
        )
        #expect(
            WhisperRecognitionMediaSourcePreflight.rejection(
                mediaURL: deviceObservedURL,
                hasPlayerAsset: false
            ) == .projectDocument
        )
        #expect(
            WhisperRecognitionMediaSourcePreflight.rejection(
                mediaURL: URL(fileURLWithPath: "/tmp/project.taptionproj"),
                hasPlayerAsset: false
            ) == .projectDocument
        )
        #expect(
            WhisperRecognitionMediaSourcePreflight.rejection(
                mediaURL: URL(fileURLWithPath: "/tmp/project.aissproj"),
                hasPlayerAsset: false
            ) == .projectDocument
        )
    }

    @Test func rejectsSubtitleAndTextSidecars() {
        for path in [
            "/tmp/subtitles.srt",
            "/tmp/subtitles.vtt",
            "/tmp/subtitles.itt",
            "/tmp/notes.txt"
        ] {
            #expect(
                WhisperRecognitionMediaSourcePreflight.rejection(
                    mediaURL: URL(fileURLWithPath: path),
                    hasPlayerAsset: false
                ) == .nonMediaDocument,
                "\(path) must not be handed to AVFoundation as media"
            )
        }
    }

    @Test func allowsDeclaredAudiovisualFiles() {
        for path in [
            "/tmp/clip.mp4",
            "/tmp/clip.mov",
            "/tmp/clip.m4v",
            "/tmp/voice.m4a",
            "/tmp/voice.wav"
        ] {
            #expect(
                WhisperRecognitionMediaSourcePreflight.rejection(
                    mediaURL: URL(fileURLWithPath: path),
                    hasPlayerAsset: false
                ) == nil,
                "\(path) is decodable media and must still run"
            )
        }
    }

    /// The multiclip / Photos sources carry a resolved `AVAsset`; their URL is
    /// only a cache token, so URL classification must not apply to them.
    @Test func allowsResolvedPlayerAssetTokens() {
        #expect(
            WhisperRecognitionMediaSourcePreflight.rejection(
                mediaURL: URL(string: "taption-nle://multisource-composition/current")!,
                hasPlayerAsset: true
            ) == nil
        )
        #expect(
            WhisperRecognitionMediaSourcePreflight.rejection(
                mediaURL: URL(string: "taption-photos://selected-video/current")!,
                hasPlayerAsset: true
            ) == nil
        )
    }

    @Test func rejectsSyntheticTokenWithoutPlayerAsset() {
        #expect(
            WhisperRecognitionMediaSourcePreflight.rejection(
                mediaURL: URL(string: "taption-nle://multisource-composition/current")!,
                hasPlayerAsset: false
            ) == .unresolvedSource
        )
    }

    // MARK: - D-7 open-project media ownership

    private static func openProjectMedia(
        declaring paths: [String],
        photoSources: Bool = false,
        hasAttachedRuntimeMedia: Bool = false
    ) -> WhisperRecognitionMediaSourcePreflight.OpenProjectMedia {
        var sourceURLs: [URL?] = paths.map { URL(fileURLWithPath: $0) }
        if photoSources {
            sourceURLs.append(URL(string: "ph://d7-photo-identifier"))
        }
        return WhisperRecognitionMediaSourcePreflight.OpenProjectMedia(
            clipSourceURLs: sourceURLs,
            hasAttachedRuntimeMedia: hasAttachedRuntimeMedia
        )
    }

    /// D-7 core contract: the previous project's video is decodable media, so
    /// only project ownership can refuse it.
    @Test func rejectsDecodableMediaTheOpenProjectDoesNotDeclare() {
        #expect(
            WhisperRecognitionMediaSourcePreflight.rejection(
                mediaURL: URL(fileURLWithPath: "/tmp/d7-previous-project-video.mp4"),
                hasPlayerAsset: false,
                openProjectMedia: Self.openProjectMedia(
                    declaring: ["/tmp/d7-missing-media/current-project-video.mp4"]
                )
            ) == .foreignProjectMedia
        )
    }

    /// A Photos-backed project declares only `ph://` sources; a leftover file
    /// selection is still foreign to it.
    @Test func rejectsFileSelectionAgainstPhotoOnlyProjectSources() {
        #expect(
            WhisperRecognitionMediaSourcePreflight.rejection(
                mediaURL: URL(fileURLWithPath: "/tmp/d7-previous-project-video.mp4"),
                hasPlayerAsset: false,
                openProjectMedia: Self.openProjectMedia(declaring: [], photoSources: true)
            ) == .foreignProjectMedia
        )
    }

    /// Reverse pin: the open project's own media must still run.
    @Test func allowsMediaTheOpenProjectDeclares() {
        let mediaPath = "/tmp/d7-open-project/current-project-video.mp4"
        #expect(
            WhisperRecognitionMediaSourcePreflight.rejection(
                mediaURL: URL(fileURLWithPath: mediaPath),
                hasPlayerAsset: false,
                openProjectMedia: Self.openProjectMedia(
                    declaring: ["/tmp/d7-open-project/other-clip.mp4", mediaPath]
                )
            ) == nil
        )
    }

    /// Fail open #1: a working editing session (any clip resolved runtime
    /// media) is never refused — deleting/splitting a clip must not block
    /// Auto Caption.
    @Test func allowsForeignSelectionWhenOpenProjectHasAttachedRuntimeMedia() {
        #expect(
            WhisperRecognitionMediaSourcePreflight.rejection(
                mediaURL: URL(fileURLWithPath: "/tmp/d7-selected-video.mp4"),
                hasPlayerAsset: false,
                openProjectMedia: Self.openProjectMedia(
                    declaring: ["/tmp/d7-open-project/other-clip.mp4"],
                    hasAttachedRuntimeMedia: true
                )
            ) == nil
        )
    }

    /// Fail open #2: a plain media session (or a media open still in flight)
    /// declares no timeline source, so there is no project identity to
    /// compare against.
    @Test func allowsAnySelectionWhenNoTimelineSourceIsDeclared() {
        #expect(
            WhisperRecognitionMediaSourcePreflight.rejection(
                mediaURL: URL(fileURLWithPath: "/tmp/d7-plain-media-session.mp4"),
                hasPlayerAsset: false,
                openProjectMedia: Self.openProjectMedia(declaring: [])
            ) == nil
        )
    }

    /// The composition / Photos player asset keeps precedence: it is the real
    /// media, so the URL is only a cache token and ownership cannot apply.
    @Test func allowsResolvedPlayerAssetRegardlessOfOpenProjectSources() {
        #expect(
            WhisperRecognitionMediaSourcePreflight.rejection(
                mediaURL: URL(string: "taption-nle://multisource-composition/current")!,
                hasPlayerAsset: true,
                openProjectMedia: Self.openProjectMedia(
                    declaring: ["/tmp/d7-open-project/clip.mp4"]
                )
            ) == nil
        )
    }

    /// The 665 reasons stay exact: a foreign project DOCUMENT still reports
    /// `projectDocument`, not the new ownership reason.
    @Test func keepsDocumentReasonPrecedenceOverOwnership() {
        #expect(
            WhisperRecognitionMediaSourcePreflight.rejection(
                mediaURL: URL(fileURLWithPath: "/tmp/previous.fcpxml"),
                hasPlayerAsset: false,
                openProjectMedia: Self.openProjectMedia(
                    declaring: ["/tmp/d7-missing-media/current-project-video.mp4"]
                )
            ) == .projectDocument
        )
    }

    /// Fail open for containers the system type database does not declare, so
    /// an unusual but valid media file is still decoded by the extractor.
    @Test func allowsUndeclaredExtensions() {
        #expect(
            WhisperRecognitionMediaSourcePreflight.rejection(
                mediaURL: URL(fileURLWithPath: "/tmp/clip.taptionrawmedia"),
                hasPlayerAsset: false
            ) == nil
        )
        #expect(
            WhisperRecognitionMediaSourcePreflight.rejection(
                mediaURL: URL(fileURLWithPath: "/tmp/clip"),
                hasPlayerAsset: false
            ) == nil
        )
    }
}

@Suite(.serialized)
@MainActor
struct WhisperRecognitionProjectDocumentMediaGateTests {
    private static func projectDocumentURL() -> URL {
        URL(
            fileURLWithPath:
                "/tmp/665-stt-apple-recognition-project"
                + "/How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide-mp4.fcpxml"
        )
    }

    private static func loadedVideoState(sourceName: String) -> VideoPresentationState {
        VideoPresentationState(
            currentTime: 0,
            duration: 180,
            currentFrame: 0,
            totalFrames: 5_400,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: sourceName
        )
    }

    /// Both engines resolve media through the same
    /// `currentWhisperMenuRecognitionSource()`; this pins that the shared
    /// resolver is what produced the `.fcpxml` URL in the 665 log.
    @Test func sharedRecognitionSourceResolverReturnsSelectedProjectDocument() {
        let model = ContentViewModel(previewMode: false)
        let projectURL = Self.projectDocumentURL()
        model.selectedVideoURL = projectURL
        model.videoState = Self.loadedVideoState(sourceName: projectURL.lastPathComponent)

        guard let source = model.currentWhisperMenuRecognitionSource() else {
            Issue.record("recognition source missing")
            return
        }

        #expect(source.mediaURL == projectURL)
        #expect(source.recognitionMediaSource == "file_url")
        #expect(source.playerAsset == nil)
        // …and the shared preflight refuses exactly that resolved source.
        #expect(
            model.rejectWhisperMenuRecognitionIfMediaIsNotDecodable(
                source,
                modelID: .appleSpeechTranscriber
            )
        )
    }

    @Test func appleEntryRefusesProjectDocumentWithoutStartingRecognition() {
        var rejectedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_recognition_media_preflight_rejected" {
                rejectedFields.append(fields)
            }
        })
        let projectURL = Self.projectDocumentURL()
        model.selectedVideoURL = projectURL
        model.videoState = Self.loadedVideoState(sourceName: projectURL.lastPathComponent)
        guard let source = model.currentWhisperMenuRecognitionSource() else {
            Issue.record("recognition source missing")
            return
        }

        let rejected = model.rejectWhisperMenuRecognitionIfMediaIsNotDecodable(
            source,
            modelID: .appleSpeechTranscriber
        )

        #expect(rejected)
        #expect(model.whisperUserRecognitionTask == nil)
        #expect(model.whisperRecognitionMenuState.phase == .failed)
        #expect(rejectedFields.count == 1)
        #expect(
            rejectedFields.last?["reason"]
                == .string(
                    WhisperRecognitionMediaSourcePreflight.Rejection
                        .projectDocument.rawValue
                )
        )
        #expect(rejectedFields.last?["media_path_extension"] == .string("fcpxml"))
        #expect(rejectedFields.last?["recognition_media_source"] == .string("file_url"))
        #expect(rejectedFields.last?["player_asset_present"] == .bool(false))
    }

    /// The user-visible failure must land BEFORE the recognizing phase: no
    /// progress at all, no placeholder rows, no running task.
    @Test func whisperEntryFailsClosedBeforePublishingRecognizingPhase() {
        var startedEvents = 0
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            if event == "whisper_menu_recognition_started" {
                startedEvents += 1
            }
        })
        let projectURL = Self.projectDocumentURL()
        model.selectedVideoURL = projectURL
        model.videoState = Self.loadedVideoState(sourceName: projectURL.lastPathComponent)

        // Owner 2026-08-05: the launch selection is installed-aware now, so a
        // test of the WhisperKit path states its own installed STT1.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        #expect(startedEvents == 0)
        #expect(model.whisperUserRecognitionTask == nil)
        #expect(model.whisperRecognitionMenuState.phase == .failed)
        // 665: the device run showed 0.12 before dying. Nothing may be published.
        #expect(model.whisperRecognitionMenuState.progressFraction == 0)
        // …and no temporary/placeholder subtitle row may be created and removed.
        #expect(model.subtitles.isEmpty)
        #expect(model.whisperProgressivePlaceholderSegmentIDs.isEmpty)
        #expect(model.whisperProgressiveRecognizingSegmentIDs.isEmpty)
        // Reuses the shipped "no usable media" ask instead of a new string.
        #expect(model.statusMessage == "Open a video before Auto Caption")
    }

    /// The only assignment that could put a project document into
    /// `selectedVideoURL` was the beta-device harness media preparation. It now
    /// resolves a non-media document to nil instead of publishing the document
    /// as the current video.
    @Test func betaDeviceMediaPreparationRefusesProjectDocumentAsSelectedVideo() {
        let model = ContentViewModel(previewMode: false)

        _ = model.prepareBetaDeviceTestMedia(
            mediaURL: Self.projectDocumentURL(),
            duration: 180
        )

        #expect(model.selectedVideoURL == nil)
        #expect(model.currentWhisperMenuRecognitionSource() == nil)
    }

    @Test func betaDeviceMediaPreparationStillSelectsRealMedia() {
        let model = ContentViewModel(previewMode: false)
        let mediaURL = URL(fileURLWithPath: "/tmp/665-preflight-prepared-media.mp4")

        _ = model.prepareBetaDeviceTestMedia(mediaURL: mediaURL, duration: 180)

        #expect(model.selectedVideoURL == mediaURL)
    }

    /// Mutation guard: a real media file on the same code path must still start,
    /// so the fix cannot degrade into "recognition never runs".
    @Test func whisperEntryStillStartsForMediaFile() {
        let model = ContentViewModel(previewMode: false)
        let mediaURL = URL(fileURLWithPath: "/tmp/665-preflight-recognition-source.mp4")
        model.selectedVideoURL = mediaURL
        model.videoState = Self.loadedVideoState(sourceName: mediaURL.lastPathComponent)

        // Owner 2026-08-05: the launch selection is installed-aware now, so a
        // test of the WhisperKit path states its own installed STT1.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        #expect(model.whisperRecognitionMenuState.phase == .recognizing)
        #expect(model.whisperUserRecognitionTask != nil)
    }
}

/// D-7 regression pins — opening a project whose media is missing leaves the
/// PREVIOUS session's `selectedVideoURL` in place
/// (`ContentViewModel+FCPXMLProjectApply.swift`: `replaceSelectedVideoURL` runs
/// only when `mediaExists`). Auto Caption must never transcribe that previous
/// project's video into the currently open project.
@Suite(.serialized)
@MainActor
struct WhisperRecognitionOpenProjectMediaGateTests {
    private static let previousProjectVideoURL = URL(
        fileURLWithPath: "/tmp/d7-previous-project/previous-project-video.mp4"
    )
    private static let missingProjectMediaURL = URL(
        fileURLWithPath: "/tmp/d7-open-project-missing-media/current-project-video.mp4"
    )

    private static func loadedVideoState(sourceName: String) -> VideoPresentationState {
        VideoPresentationState(
            currentTime: 0,
            duration: 180,
            currentFrame: 0,
            totalFrames: 5_400,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: sourceName
        )
    }

    private static func projectClip(
        id: String = "clip_d7_primary",
        sourcePath: String
    ) -> AISSProjectMappedClip {
        makeNLESaveClip(
            id: id,
            order: 0,
            sourcePath: sourcePath,
            startFrame: 0,
            endFrame: 5_400,
            sourceStartFrame: 0,
            sourceEndFrame: 5_400,
            sourceMediaFrameCount: 5_400
        )
    }

    /// THE contract: media-less project open + Auto Caption must not recognize
    /// the previous project's video.
    @Test func mediaLessProjectOpenRefusesPreviousProjectVideo() {
        var rejectedFields: [[String: AutomationLogValue]] = []
        var startedEvents = 0
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_recognition_media_preflight_rejected" {
                rejectedFields.append(fields)
            }
            if event == "whisper_menu_recognition_started" {
                startedEvents += 1
            }
        })
        // Post-open state of a project whose media is missing: the timeline is
        // the opened project's, the selection is the previous session's video.
        model.selectedVideoURL = Self.previousProjectVideoURL
        model.videoState = Self.loadedVideoState(
            sourceName: Self.previousProjectVideoURL.lastPathComponent
        )
        model.nleTimelineClips = [
            Self.projectClip(sourcePath: Self.missingProjectMediaURL.path)
        ]

        // Owner 2026-08-05: the launch selection is installed-aware now, so a
        // test of the WhisperKit path states its own installed STT1.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        #expect(startedEvents == 0)
        #expect(model.whisperUserRecognitionTask == nil)
        #expect(model.whisperRecognitionMenuState.phase == .failed)
        #expect(model.whisperRecognitionMenuState.progressFraction == 0)
        #expect(model.subtitles.isEmpty)
        #expect(model.whisperProgressivePlaceholderSegmentIDs.isEmpty)
        #expect(model.whisperProgressiveRecognizingSegmentIDs.isEmpty)
        // Existing shipped ask; no new user-visible string.
        #expect(model.statusMessage == "Open a video before Auto Caption")
        #expect(rejectedFields.count == 1)
        #expect(
            rejectedFields.last?["reason"]
                == .string(
                    WhisperRecognitionMediaSourcePreflight.Rejection
                        .foreignProjectMedia.rawValue
                )
        )
        #expect(rejectedFields.last?["open_project_declared_source_count"] == .int(1))
        #expect(rejectedFields.last?["open_project_has_runtime_media"] == .bool(false))
    }

    /// Reverse pin: a normal project whose media IS its selection keeps running.
    /// Over-blocking is a defect.
    @Test func projectWithItsOwnMediaStillStartsRecognition() {
        let model = ContentViewModel(previewMode: false)
        let mediaURL = URL(
            fileURLWithPath: "/tmp/d7-open-project/current-project-video.mp4"
        )
        model.selectedVideoURL = mediaURL
        model.videoState = Self.loadedVideoState(sourceName: mediaURL.lastPathComponent)
        model.nleTimelineClips = [Self.projectClip(sourcePath: mediaURL.path)]

        // Owner 2026-08-05: the launch selection is installed-aware now, so a
        // test of the WhisperKit path states its own installed STT1.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        #expect(model.whisperRecognitionMenuState.phase == .recognizing)
        #expect(model.whisperUserRecognitionTask != nil)
    }

    /// Reverse pin: a working editing session (runtime media attached) is never
    /// refused, even when the selection is not one of the clip sources.
    @Test func sessionWithAttachedRuntimeMediaStillStartsRecognition() {
        let model = ContentViewModel(previewMode: false)
        let mediaURL = URL(fileURLWithPath: "/tmp/d7-attached-session-video.mp4")
        let clip = Self.projectClip(sourcePath: "/tmp/d7-open-project/other-clip.mp4")
        model.selectedVideoURL = mediaURL
        model.videoState = Self.loadedVideoState(sourceName: mediaURL.lastPathComponent)
        model.nleTimelineClips = [clip]
        model.nleRuntimeAssetByClipID[clip.id] = AVURLAsset(
            url: URL(fileURLWithPath: "/tmp/d7-open-project/other-clip.mp4")
        )

        // Owner 2026-08-05: the launch selection is installed-aware now, so a
        // test of the WhisperKit path states its own installed STT1.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        #expect(model.currentOpenProjectRecognitionMedia().hasAttachedRuntimeMedia)
        #expect(model.whisperRecognitionMenuState.phase == .recognizing)
        #expect(model.whisperUserRecognitionTask != nil)
    }

    /// The fail-open escape is only trustworthy if a genuinely missing source
    /// resolves to NO runtime media through the real project-open call
    /// (`replaceNLETimeline` → `reconcileNLERuntimeAssets`, which also resolves
    /// bookmark/security-scoped sources a bare `fileExists` would miss).
    @Test func projectOpenWithMissingMediaAttachesNoRuntimeAsset() {
        let model = ContentViewModel(previewMode: false)
        model.replaceNLETimeline(
            with: [Self.projectClip(sourcePath: Self.missingProjectMediaURL.path)],
            selectedClipID: "clip_d7_primary",
            primaryFPS: 30
        )
        defer {
            model.nleMultisourceCompositionTask?.cancel()
            model.nleMultisourceCompositionTask = nil
        }

        #expect(model.nleRuntimeAssetByClipID.isEmpty)
        let openProjectMedia = model.currentOpenProjectRecognitionMedia()
        #expect(!openProjectMedia.hasAttachedRuntimeMedia)
        #expect(openProjectMedia.declaredSourceCount == 1)
        #expect(!openProjectMedia.declares(Self.previousProjectVideoURL))
        #expect(openProjectMedia.declares(Self.missingProjectMediaURL))
    }
}
