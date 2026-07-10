# KPD-094 Full Unit Failure Inventory

- Source: `ios/Reports/TestResults/KPD094-unit-all-serial-20260711T013544.xcresult`
- Result: 2,435 passed / 50 failed / 1 skipped / 2,486 total
- Mode: simulator app-container reset, single worker

## Failures

1. `ContentViewModelTests/adjustSubtitleBoundaryAcrossGapCanMergeAndOverwrite()`
   - First failure: Expectation failed: (proposal2?.coveredSegmentIDs → nil) == ([second.id] → [4D43ACA8-5624-4558-B97A-B6D9D58C2309])

2. `ContentViewModelTests/adjustSubtitleBoundaryExactPreviousEndRequestsOverwritePopup()`
   - First failure: Expectation failed: (proposal?.coveredSegmentIDs → nil) == ([first.id] → [A96AF5B9-1E2C-4035-8669-86E46D3D39BC])

3. `ContentViewModelTests/adjustSubtitleBoundaryNearPreviousEndRequestsOverwritePopupWithinOneFrameTolerance()`
   - First failure: Expectation failed: (proposal?.coveredSegmentIDs → nil) == ([first.id] → [B4651305-70C7-48BF-8FFD-A8384E143552])

4. `ContentViewModelTests/autosaveBackupMarksRecentProjectWithTemporarySaveWithoutRecoveryPrompt()`
   - First failure: Expectation failed: (recentEntry.lastTemporarySaveAt → 2026-07-10 16:36:06 +0000) == (metadata.savedAt → 2026-07-10 16:36:06 +0000)

5. `ContentViewModelTests/continuingSRTExportDirectlySavesLoadedSRTFile()`
   - First failure: Expectation failed: (saved → "1

6. `ContentViewModelTests/continuingSRTExportDirectSaveAlsoExportsVoiceScriptRecordingsToSiblingFolder()`
   - First failure: Expectation failed: (FileManager.default → <NSFileManager: 0x102eaea10>).fileExists(atPath: outputDirectory.path() → "/Users/u_mo_c/Library/Developer/CoreSimulator/Devices/974EE90C-BFCB-4CAA-ACA9-2EFAB4A979D2/data/Containers/Data/Application/11D88EA4-45BA-4707-805F-8F4FF2CB85CC/tmp/D6AEDCAC-49D8-4C21-A09C-498018BD700B/voice_export/")

7. `ContentViewModelTests/directSaveAfterAdRefreshesPlaybackObservationBeforeNextPlay()`
   - First failure: Expectation failed: recorder.events.contains { entry in

8. `ContentViewModelTests/directSaveClearsAutosaveBackupAndTemporarySaveMarker()`
   - First failure: Expectation failed: (saved → "1

9. `ContentViewModelTests/directSaveRemovesAutosaveBackupFiles()`
   - First failure: Expectation failed: (files.srtURL → file:///Users/u_mo_c/Library/Developer/CoreSimulator/Devices/974EE90C-BFCB-4CAA-ACA9-2EFAB4A979D2/data/Containers/Data/Application/11D88EA4-45BA-4707-805F-8F4FF2CB85CC/tmp/CA4B6E14-6322-4C7C-B938-57EA5C25B401/autosave_cleanup-cdaff374113fba83.autosave.srt) == nil

10. `ContentViewModelTests/directSaveWritesSubtitleMetadataSidecarAndReloadRestoresSpeakerAvatarState()`
   - First failure: Expectation failed: try SubtitleMetadataSidecar.loadIfPresent(alongside: fixture.srtURL) → nil

11. `HelpContentTests/helpPrivacyPolicyMentionsDataAndCollect()`
   - First failure: Expectation failed: (text → "how taption handles files, purchases, permissions, ads, and local app data. taption is an ipad subtitle editor. this page explains how the app handles files, purchases, permissions, ads, and local app data. 1. what the app does: taption lets you open subtitle and video files, edit subtitles on a frame-based timeline, and save results locally on your device. 2. accounts: the current version does not create user accounts, sign-in profiles, or cloud sync identities. 3. files and content: subtitle text, playback state, waveform data, and edit history remain on your device unless you explicitly export or share them. 4. purchases: taption's first public release is a paid upfront app. the initial public build does not include a separate in-app ad-removal purchase. 5. advertising: the first public release does not show banner, interstitial, rewarded, export-gate, att, or ad-consent surfaces. 6. permissions: photo library, speech recognition, and microphone access are requested only when the related feature is used. 7. auto caption models: downloaded model resources are local machine-learning resource files stored in the app container. they are not executable code and can be removed from the auto caption menu. 8. diagnostics: local debug logs may be stored on device for troubleshooting and are not transmitted by default. 9. contact: for privacy-related questions, contact support@taption.app.").contains("Auto Caption menu")

12. `HelpContentTests/helpTopicsStayUniqueAndOrdered()`
   - First failure: Expectation failed: (HelpContent.topicTitles → ["1. 파일 열고 자동 연결하기", "2. 재생하고 화면 확인하기", "3. 전체 구간 훑고 바로 이동하기", "4. 확대 축소와 화면 맞추기", "5. 플레이헤드로 이동하고 자르기", "6. 멀티터치로 빠르게 조작하기", "7. 이전/다음 자막과 반복 재생", "8. 자막 선택하고 텍스트 고치기", "9. 길이와 경계 조절하기", "10. 실행 취소와 단축 조작", "11. 자막 스타일 바꾸기", "12. 결과물 내보내기", "13. 룰러 컷 핀으로 컷 경계 편집", "Privacy Policy", "Open Source Notices"]) == (expectedTopics → ["1. 파일 열고 자동 연결하기", "2. 재생하고 화면 확인하기", "3. 전체 구간 훑고 바로 이동하기", "4. 확대 축소와 화면 맞추기", "5. 플레이헤드로 이동하고 자르기", "6. 멀티터치로 빠르게 조작하기", "7. 이전/다음 자막과 반복 재생", "8. 자막 선택하고 텍스트 고치기", "9. 길이와 경계 조절하기", "10. 실행 취소와 단축 조작", "11. 자막 스타일 바꾸기", "12. 결과물 내보내기", "Privacy Policy", "Open Source Notices"])

13. `ContentViewModelTests/importingAISSProjectRestoresPhotoRuntimeFromTimelineClipSource()`
   - First failure: Expectation failed: (model.videoState.currentFrame → 0) == 15

14. `ContentViewModelTests/importingPlainTextBuildsTwoSecondSubtitleSeedsAndSkipsBlankLines()`
   - First failure: Expectation failed: (abs(model.subtitles[0].end - 2.0) → 0.8) < 0.0001

15. `ContentViewModelTests/internalBuildUnavailableSRTExportAdRetriesWithSampleInterstitial()`
   - First failure: Expectation failed: (requests.count → 1) == 2

16. `ContentViewModelTests/internalBuildUnavailableSubtitleVideoExportAdRetriesWithSampleRewardedAd()`
   - First failure: Expectation failed: (requests.count → 1) == 2

17. `ContentViewModelTests/loadingPhotoVideoThenSRTRecordsMixedMediaSessionAsRecent()`
   - First failure: Expectation failed: (model.recentProjects.isEmpty → true) == false

18. `ContentViewModelTests/localProjectFolderEntriesAppearInRecentProjectsOnLaunch()`
   - First failure: Expectation failed: (model.recentProjects → []).first → nil → nil

19. `ContentViewModelTests/localProjectSaveReopenRestoresEditedNLETimelineAndRebuildsComposition()`
   - First failure: Expectation failed: (model → Taption.ContentViewModel).focusNLEClip("clip_0_first")

20. `ContentViewModelTests/mediaMetadataOpenAppendsNLETimelineManifestAndFocusesNewClip()`
   - First failure: Expectation failed: (model.player → nil) != nil

21. `ContentViewModelTests/nleMultisourceCompositionSkipsRebuildWhenCurrentSignatureIsReady()`
   - First failure: Expectation failed: (cacheKey → "nle|v2|timeline_fps=30000|id=clip_0_ready_signature_first;kind=video;track=video_track_0:video:0;order=0;timeline=0-30;timeline_time_ms=0-1000;source=0-30-30;source_frame_count=30;source_time_ms=0-1000;source_duration_ms=1000;source_fps=30000;source_size=160x90;media=file:/Users/u_mo_c/Library/Developer/CoreSimulator/Devices/974EE90C-BFCB-4CAA-ACA9-2EFAB4A979D2/data/Containers/Data/Application/11D88EA4-45BA-4707-805F-8F4FF2CB85CC/tmp/ContentViewModelNLEMultisourceTests/5EE2DCEC-FA5F-4AF5-9558-26792CD960FD/ready-signature-first.mov:4699:1783701376|id=clip_1_ready_signature_second;kind=video;track=video_track_0:video:0;order=1;timeline=30-60;timeline_time_ms=1000-2000;source=0-30-30;source_frame_count=30;source_time_ms=0-1000;source_duration_ms=1000;source_fps=30000;source_size=160x90;media=file:/Users/u_mo_c/Library/Developer/CoreSimulator/Devices/974EE90C-BFCB-4CAA-ACA9-2EFAB4A979D2/data/Containers/Data/Application/11D88EA4-45BA-4707-805F-8F4FF2CB85CC/tmp/ContentViewModelNLEMultisourceTests/3501D685-EBC0-4A22-A49C-F0EE1867D715/ready-signature-second.mov:4699:1783701376").contains("id=clip_0_ready-signature-first")

22. `HelpLanguageTests/nonEnglishLanguagesProvideImmediateHelpPreviewShell()`
   - First failure: Expectation failed: (locSlide.description → "룰러 상단의 삼각 핀은 영상 분석(VAD/컷 분석)이 찾은 컷 경계 위치입니다. 핀을 좌우로 드래그하면 컷 경계를 정밀하게 옮길 수 있습니다.") != (srcSlide.description → "룰러 상단의 삼각 핀은 영상 분석(VAD/컷 분석)이 찾은 컷 경계 위치입니다. 핀을 좌우로 드래그하면 컷 경계를 정밀하게 옮길 수 있습니다.")

23. `ContentViewModelTests/onAppearLaunchInterstitialRetriesWithInternalSampleInterstitialOnUnavailable()`
   - First failure: Expectation failed: (requests.count → 1) == 2

24. `ContentViewModelTests/openingRecentFileBackedAISSProjectPreservesWaveformSurfaceUntilDeferredLoadStarts()`
   - First failure: Expectation failed: (model.waveformPeaks → []) == (previousPeaks → [0.1, 0.3, 0.8, 0.2])

25. `ContentViewModelTests/openingRecentMediaSessionRestoresStaleFileBackedNLETimelineUsingStoredSourceAccess()`
   - First failure: Expectation failed: recorder.events.contains { event, fields in

26. `ContentViewModelTests/playbackBeforeDelayedFirstSubtitleKeepsActivePreviewEmpty()`
   - First failure: Expectation failed: (model.activeSubtitleID → 00000000-0000-4000-8000-3A80518FC33B) == nil

27. `ContentViewModelTests/playbackBoundaryTransactionLocalizesVisualActiveSubtitleWithoutVideoStatePublish()`
   - First failure: Expectation failed: (model.videoState.currentFrame → 15) == 0

28. `ContentViewModelTests/playbackC129DefersSnapshotAndSnapRefreshUntilScrubStarts()`
   - First failure: Expectation failed: (model.playbackTimelineCacheSnapshot → TimelineCache(signature: Taption.ContentViewModel.TimelineCacheSignature(sourceFingerprint: 2, fpsMilliframe: 30000, totalFrames: 120), displayedSubtitles: [Taption.SubtitleSegment(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, index: 1, start: 0.0, end: 1.0, text: "First", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil), Taption.SubtitleSegment(id: 2025C303-8A91-43BD-82FF-AB136DEAF165, index: 2, start: 2.0, end: 3.0, text: "Second", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil)], displayedSubtitleIndexByID: [E0B19F3E-A07E-4079-9D42-82929331F8CD: 0, 2025C303-8A91-43BD-82FF-AB136DEAF165: 1], timelineTotalFrames: 120, timelineDurationFrameTime: 4.0, editorSubtitles: [Taption.SubtitleSegment(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, index: 1, start: 0.0, end: 1.0, text: "First", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil), Taption.SubtitleSegment(id: 00000000-0000-4000-8000-53578806F387, index: 2, start: 1.0, end: 2.0, text: "", speaker: nil, speakerLineAssignments: nil, isGap: true, source: Optional("silence")), Taption.SubtitleSegment(id: 2025C303-8A91-43BD-82FF-AB136DEAF165, index: 2, start: 2.0, end: 3.0, text: "Second", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil), Taption.SubtitleSegment(id: 00000000-0000-4000-8000-3E15B211B407, index: 4, start: 3.0, end: 4.0, text: "", speaker: nil, speakerLineAssignments: nil, isGap: true, source: Optional("silence"))], timelineSubtitles: [Taption.SubtitleSegment(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, index: 1, start: 0.0, end: 1.0, text: "First", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil), Taption.SubtitleSegment(id: 00000000-0000-4000-8000-53578806F387, index: 2, start: 1.0, end: 2.0, text: "", speaker: nil, speakerLineAssignments: nil, isGap: true, source: Optional("silence")), Taption.SubtitleSegment(id: 2025C303-8A91-43BD-82FF-AB136DEAF165, index: 2, start: 2.0, end: 3.0, text: "Second", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil), Taption.SubtitleSegment(id: 00000000-0000-4000-8000-3E15B211B407, index: 4, start: 3.0, end: 4.0, text: "", speaker: nil, speakerLineAssignments: nil, isGap: true, source: Optional("silence"))], displayedSubtitleFrameIndex: Taption.FrameClockSegmentIndex(entriesByLowerBound: [Taption.FrameClockSegmentIndex.Entry(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, sourceOrder: 0, segmentIndex: 1, lowerBound: 0, upperBound: 30, segment: Taption.SubtitleSegment(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, index: 1, start: 0.0, end: 1.0, text: "First", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil)), Taption.FrameClockSegmentIndex.Entry(id: 2025C303-8A91-43BD-82FF-AB136DEAF165, sourceOrder: 1, segmentIndex: 2, lowerBound: 60, upperBound: 90, segment: Taption.SubtitleSegment(id: 2025C303-8A91-43BD-82FF-AB136DEAF165, index: 2, start: 2.0, end: 3.0, text: "Second", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil))], prefixMaxUpperBound: [30, 90], firstEntry: Optional(Taption.FrameClockSegmentIndex.Entry(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, sourceOrder: 0, segmentIndex: 1, lowerBound: 0, upperBound: 30, segment: Taption.SubtitleSegment(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, index: 1, start: 0.0, end: 1.0, text: "First", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil))), lastEntry: Optional(Taption.FrameClockSegmentIndex.Entry(id: 2025C303-8A91-43BD-82FF-AB136DEAF165, sourceOrder: 1, segmentIndex: 2, lowerBound: 60, upperBound: 90, segment: Taption.SubtitleSegment(id: 2025C303-8A91-43BD-82FF-AB136DEAF165, index: 2, start: 2.0, end: 3.0, text: "Second", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil))), entriesByID: [2025C303-8A91-43BD-82FF-AB136DEAF165: Taption.FrameClockSegmentIndex.Entry(id: 2025C303-8A91-43BD-82FF-AB136DEAF165, sourceOrder: 1, segmentIndex: 2, lowerBound: 60, upperBound: 90, segment: Taption.SubtitleSegment(id: 2025C303-8A91-43BD-82FF-AB136DEAF165, index: 2, start: 2.0, end: 3.0, text: "Second", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil)), E0B19F3E-A07E-4079-9D42-82929331F8CD: Taption.FrameClockSegmentIndex.Entry(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, sourceOrder: 0, segmentIndex: 1, lowerBound: 0, upperBound: 30, segment: Taption.SubtitleSegment(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, index: 1, start: 0.0, end: 1.0, text: "First", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil))]), timelineSubtitleFrameIndex: Taption.FrameClockSegmentIndex(entriesByLowerBound: [Taption.FrameClockSegmentIndex.Entry(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, sourceOrder: 0, segmentIndex: 1, lowerBound: 0, upperBound: 30, segment: Taption.SubtitleSegment(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, index: 1, start: 0.0, end: 1.0, text: "First", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil)), Taption.FrameClockSegmentIndex.Entry(id: 00000000-0000-4000-8000-53578806F387, sourceOrder: 1, segmentIndex: 2, lowerBound: 30, upperBound: 60, segment: Taption.SubtitleSegment(id: 00000000-0000-4000-8000-53578806F387, index: 2, start: 1.0, end: 2.0, text: "", speaker: nil, speakerLineAssignments: nil, isGap: true, source: Optional("silence"))), Taption.FrameClockSegmentIndex.Entry(id: 2025C303-8A91-43BD-82FF-AB136DEAF165, sourceOrder: 2, segmentIndex: 2, lowerBound: 60, upperBound: 90, segment: Taption.SubtitleSegment(id: 2025C303-8A91-43BD-82FF-AB136DEAF165, index: 2, start: 2.0, end: 3.0, text: "Second", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil)), Taption.FrameClockSegmentIndex.Entry(id: 00000000-0000-4000-8000-3E15B211B407, sourceOrder: 3, segmentIndex: 4, lowerBound: 90, upperBound: 120, segment: Taption.SubtitleSegment(id: 00000000-0000-4000-8000-3E15B211B407, index: 4, start: 3.0, end: 4.0, text: "", speaker: nil, speakerLineAssignments: nil, isGap: true, source: Optional("silence")))], prefixMaxUpperBound: [30, 60, 90, 120], firstEntry: Optional(Taption.FrameClockSegmentIndex.Entry(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, sourceOrder: 0, segmentIndex: 1, lowerBound: 0, upperBound: 30, segment: Taption.SubtitleSegment(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, index: 1, start: 0.0, end: 1.0, text: "First", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil))), lastEntry: Optional(Taption.FrameClockSegmentIndex.Entry(id: 00000000-0000-4000-8000-3E15B211B407, sourceOrder: 3, segmentIndex: 4, lowerBound: 90, upperBound: 120, segment: Taption.SubtitleSegment(id: 00000000-0000-4000-8000-3E15B211B407, index: 4, start: 3.0, end: 4.0, text: "", speaker: nil, speakerLineAssignments: nil, isGap: true, source: Optional("silence")))), entriesByID: [00000000-0000-4000-8000-53578806F387: Taption.FrameClockSegmentIndex.Entry(id: 00000000-0000-4000-8000-53578806F387, sourceOrder: 1, segmentIndex: 2, lowerBound: 30, upperBound: 60, segment: Taption.SubtitleSegment(id: 00000000-0000-4000-8000-53578806F387, index: 2, start: 1.0, end: 2.0, text: "", speaker: nil, speakerLineAssignments: nil, isGap: true, source: Optional("silence"))), E0B19F3E-A07E-4079-9D42-82929331F8CD: Taption.FrameClockSegmentIndex.Entry(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, sourceOrder: 0, segmentIndex: 1, lowerBound: 0, upperBound: 30, segment: Taption.SubtitleSegment(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, index: 1, start: 0.0, end: 1.0, text: "First", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil)), 2025C303-8A91-43BD-82FF-AB136DEAF165: Taption.FrameClockSegmentIndex.Entry(id: 2025C303-8A91-43BD-82FF-AB136DEAF165, sourceOrder: 2, segmentIndex: 2, lowerBound: 60, upperBound: 90, segment: Taption.SubtitleSegment(id: 2025C303-8A91-43BD-82FF-AB136DEAF165, index: 2, start: 2.0, end: 3.0, text: "Second", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil)), 00000000-0000-4000-8000-3E15B211B407: Taption.FrameClockSegmentIndex.Entry(id: 00000000-0000-4000-8000-3E15B211B407, sourceOrder: 3, segmentIndex: 4, lowerBound: 90, upperBound: 120, segment: Taption.SubtitleSegment(id: 00000000-0000-4000-8000-3E15B211B407, index: 4, start: 3.0, end: 4.0, text: "", speaker: nil, speakerLineAssignments: nil, isGap: true, source: Optional("silence")))]), playbackBoundarySnapshot: Taption.PlaybackSubtitleSync.PlaybackBoundarySnapshot(projectionsByLowerBound: [Taption.FrameClockSegmentProjection(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, sourceOrder: 0, segmentIndex: 1, lowerBound: 0, upperBound: 30, segment: Taption.SubtitleSegment(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, index: 1, start: 0.0, end: 1.0, text: "First", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil)), Taption.FrameClockSegmentProjection(id: 00000000-0000-4000-8000-53578806F387, sourceOrder: 1, segmentIndex: 2, lowerBound: 30, upperBound: 60, segment: Taption.SubtitleSegment(id: 00000000-0000-4000-8000-53578806F387, index: 2, start: 1.0, end: 2.0, text: "", speaker: nil, speakerLineAssignments: nil, isGap: true, source: Optional("silence"))), Taption.FrameClockSegmentProjection(id: 2025C303-8A91-43BD-82FF-AB136DEAF165, sourceOrder: 2, segmentIndex: 2, lowerBound: 60, upperBound: 90, segment: Taption.SubtitleSegment(id: 2025C303-8A91-43BD-82FF-AB136DEAF165, index: 2, start: 2.0, end: 3.0, text: "Second", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil)), Taption.FrameClockSegmentProjection(id: 00000000-0000-4000-8000-3E15B211B407, sourceOrder: 3, segmentIndex: 4, lowerBound: 90, upperBound: 120, segment: Taption.SubtitleSegment(id: 00000000-0000-4000-8000-3E15B211B407, index: 4, start: 3.0, end: 4.0, text: "", speaker: nil, speakerLineAssignments: nil, isGap: true, source: Optional("silence")))], prefixMaxUpperBound: [30, 60, 90, 120], firstProjection: Optional(Taption.FrameClockSegmentProjection(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, sourceOrder: 0, segmentIndex: 1, lowerBound: 0, upperBound: 30, segment: Taption.SubtitleSegment(id: E0B19F3E-A07E-4079-9D42-82929331F8CD, index: 1, start: 0.0, end: 1.0, text: "First", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil))), lastProjection: Optional(Taption.FrameClockSegmentProjection(id: 00000000-0000-4000-8000-3E15B211B407, sourceOrder: 3, segmentIndex: 4, lowerBound: 90, upperBound: 120, segment: Taption.SubtitleSegment(id: 00000000-0000-4000-8000-3E15B211B407, index: 4, start: 3.0, end: 4.0, text: "", speaker: nil, speakerLineAssignments: nil, isGap: true, source: Optional("silence"))))), subtitleIndexSnapshot: Taption.SubtitleSegmentIndexSnapshot(displayIndexByID: [00000000-0000-4000-8000-53578806F387: 2, 2025C303-8A91-43BD-82FF-AB136DEAF165: 3, E0B19F3E-A07E-4079-9D42-82929331F8CD: 1, 00000000-0000-4000-8000-3E15B211B407: 4], displayOffsetByID: [E0B19F3E-A07E-4079-9D42-82929331F8CD: 0, 00000000-0000-4000-8000-3E15B211B407: 3, 2025C303-8A91-43BD-82FF-AB136DEAF165: 2, 00000000-0000-4000-8000-53578806F387: 1], exportCueIndexByID: [E0B19F3E-A07E-4079-9D42-82929331F8CD: 1, 2025C303-8A91-43BD-82FF-AB136DEAF165: 2]), overlappingSubtitleIDs: Set([]))) == nil

29. `ContentViewModelTests/playbackStartReplaysLatestWhisperProgressiveSnapshotWithRecognizingRowsVisible()`
   - First failure: Expectation failed: (model.subtitles.map(\.id) → [0D4D406D-DF86-4611-AF8F-103AF40F3B5C, 9853F9D7-9476-1747-6589-0E4296729FE1]) == ([rowID] → [0D4D406D-DF86-4611-AF8F-103AF40F3B5C])

30. `ContentViewModelTests/playbackStartReplaysRecognizingProgressiveRowsWithoutWaitingForStop()`
   - First failure: Expectation failed: (model.subtitles.map(\.id) → [8872201B-6A15-4DF7-8D6B-6BF22CA8C67A, C5597C01-46ED-9486-BD2E-2DFCD4CB9E8F]) == ([liveID] → [8872201B-6A15-4DF7-8D6B-6BF22CA8C67A])

31. `ContentViewModelTests/playbackSyncSelectsSilentGapRow()`
   - First failure: Expectation failed: (model.selectedSubtitleID → nil) == (expectedGapID → 00000000-0000-4000-8000-53578806F387)

32. `ContentViewModelTests/playbackTickCoalescesDuplicateLivePositionFramePublisher()`
   - First failure: Expectation failed: (budgetEvents.last?["playback_position_publish_count"] → .int(1)) == .int(2)

33. `ContentViewModelTests/premiumDirectSaveCanWriteSpeakerColorTaggedSRT()`
   - First failure: Expectation failed: (saved → "1

34. `ContentViewModelTests/progressiveSnapshotPublishesImmediatelyDuringPlayback()`
   - First failure: Expectation failed: (model.subtitles.map(\.id) → [E32DD346-B5EB-40A4-9284-3F260A20C296, F7D6FD4F-207A-12C3-D50F-349701101F1F]) == ([latestID] → [E32DD346-B5EB-40A4-9284-3F260A20C296])

35. `ContentViewModelTests/projectPickerUsesProjectOnlySingleSelectionMode()`
   - First failure: Expectation failed: (model.importPickerAllowedContentTypes → [<_UTTaggedType 0x8e78607ac6f8939f> dyn.ah62d4rv4ge80q25utb002 (dynamic, not declared)]) == ([projectType] → [<UTType 0x12cba81e0> dyn.ah62d4rv4ge80c4pxsr2he55n (dynamic, not declared)])

36. `NLEClipStripTimelineLayoutTests/renderSpinePathKeepsRequestedPlayheadMarkerOverlay()`
   - First failure: Expectation failed: (spineBranch → "if TimelineRenderSpinePolicy.isEnabled, let spineSegmentSurface {

37. `ContentViewModelTests/seekingClearsManualSubtitleSelection()`
   - First failure: Expectation failed: (model.selectedSubtitleID → nil) == (expectedGapID → 00000000-0000-4000-8000-744676D0A7E5)

38. `ContentViewModelTests/selectedNLEClipGapSnapRipplesSubtitlesSpeechRangesAndUndoSnapshot()`
   - First failure: Expectation failed: (model.nleTimelineClips.map(\.timelineEndFrame) → [66, 150]) == [60, 150]

39. `ContentViewModelTests/selectedNLEClipGapSnapSaveReopenAndBurnedExportMatchClosedTimeline()`
   - First failure: Expectation failed: (model → Taption.ContentViewModel).focusNLEClip("clip_0_first")

40. `ContentViewModelTests/selectedNLEClipSplitCutsManifestClipAtPlayhead()`
   - First failure: Expectation failed: (model.nleTimelineClips.map(\.timelineEndFrame) → [90, 120, 140]) == [90, 120, 170]

41. `NLEMulticlipTimelinePlannerTests/snappingSelectedClipToPreviousGapMovesOnlySelectedClipAndPreservesSourceRange()`
   - First failure: Expectation failed: (NLEMulticlipTimelinePlanner.snappingClipToPreviousGap(

42. `ContentViewModelTests/tabTimingIgnoresFarAwayNearestSegmentEdge()`
   - First failure: Expectation failed: (model.subtitles → [Taption.SubtitleSegment(id: A4CAAF30-9C78-47EB-9D41-538908CA62C3, index: 1, start: 0.0, end: 4.5, text: "First", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil), Taption.SubtitleSegment(id: A1300DA4-F0AE-41AD-B47E-717DEC2C53EA, index: 2, start: 8.0, end: 9.0, text: "Second", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil)]) == ([first, second] → [Taption.SubtitleSegment(id: A4CAAF30-9C78-47EB-9D41-538908CA62C3, index: 1, start: 0.0, end: 1.0, text: "First", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil), Taption.SubtitleSegment(id: A1300DA4-F0AE-41AD-B47E-717DEC2C53EA, index: 2, start: 8.0, end: 9.0, text: "Second", speaker: nil, speakerLineAssignments: nil, isGap: false, source: nil)])

43. `ContentViewModelTests/togglePlaybackClearsStaleScrubPreviewSoObservedPlaybackTimeCanAdvancePlayhead()`
   - First failure: Expectation failed: (model.videoState.currentFrame → 0) == 60

44. `ContentViewModelTests/videoCloseButtonDeletesPlayheadSyncedClipWhenNoClipIsSelected()`
   - First failure: Expectation failed: (model.player → nil) != nil

45. `ContentViewModelTests/videoPlayerClipDeleteBurnedExportRendersGapClosedTimelineFile()`
   - First failure: Expectation failed: (exportSubtitles.map(\.text) → ["removed"]) == ["burned one", "burned two"]

46. `ContentViewModelTests/videoPlayerClipDeleteExportSourceMatchesGapClosedTimeline()`
   - First failure: Expectation failed: (rebuildEvent?.1["clip_count"] → nil) == .int(1)

47. `ContentViewModelTests/whisperMenuStartShowsProgressAndVADOnImmediately()`
   - First failure: Expectation failed: (startedFields.last?["vad_runtime_status"] → .string("pending")) == .string("not_run")

48. `ContentViewModelTests/whisperProgressiveCutBoundarySnapAlignsGeneratedEdgesAndPreservesProtectedRows()`
   - First failure: Expectation failed: (protected.end → 8.416666666666666) == 8.0

49. `ContentViewModelTests/whisperProgressiveSnapshotPublishesRecognizingRowsDuringPlayback()`
   - First failure: Expectation failed: (model.subtitles.count → 2) == 1

50. `ContentViewModelTests/whisperProgressiveSplitProtectsDerivedRows()`
   - First failure: Expectation failed: (model.whisperProgressiveProtectedRanges[model.subtitles[1].id] → RecognitionTimeRange(start: 3.0, end: 5.5)) == (RecognitionTimeRange(start: 3, end: 6) → RecognitionTimeRange(start: 3.0, end: 6.0))
