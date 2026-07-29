# CODEMAP.md

짧게 파일 owner를 찾기 위한 문서다. 새 채팅 부트스트랩은 `AGENTS.md`가 맡고, 이 문서는 구현 직전 빠르게 파일을 집을 때만 쓴다.

## Entry Points
- `ios/Taption/TaptionApp.swift`
- `ios/Taption/ContentView.swift`
- `ios/Taption/UI/Release/ContentViewModel.swift`

## User-Visible Language Owner
- `Language/screens/*.json`
  - screen-grouped editable English/Korean copy and reserved 3-letter languages
- `ios/Scripts/seed_language_catalog.py`
  - discovers newly added AppUIStrings, SwiftUI literals and Help entries
- `ios/Scripts/build_localization.py`
  - validates the catalog and generates bundled `.strings`/runtime JSON
- `ios/Taption/Core/Common/Utilities/AppLanguageCatalog.swift`
  - runtime lookup, `N/A` English fallback, automatic translation cache
- `ios/Taption/Core/Common/Utilities/AppUILocalization.swift`
  - view-facing static and automatic translation resolution

## Taption Engine (UI-free core)

`ios/Taption/Core/Engine/` is the UI-free timeline core. No file under it may
import UIKit/SwiftUI/AppKit; `TaptionEngineImportBoundaryTests` and
`Scripts/validate_version.sh` enforce that mechanically.

- `ios/Taption/Core/Engine/EngineVersion.swift`
  - engine contract version, independent of `AppVersion.current`
- `ios/Taption/Core/Engine/Frame/`
  - frame arithmetic and clocks: `FrameClockSync`, `FrameTimeQuantizer`,
    `PlaybackRefreshClock`, `TimelineIntervalIndex`, `SubtitleCueFrameSchedule`,
    `AudioVideoAbsoluteFrameMapper`
- `ios/Taption/Core/Engine/Presentation/`
  - presentation packets/plans and static-surface rebuild rules. Frequently
    opened members: `TimelineSceneSnapshot` and `TimelinePresentationPacket`
    (both in `TimelineScenePresentation.swift`),
    `TimelineSegmentSurfacePlan.swift`, `TimelineSnapshot`,
    `TimelineViewportState`, `TimelineZoomState`,
    `SegmentTimelineStaticSurfaceRebuildPolicy`,
    `SubtitleLaneBasePresentationOwnerPolicy` (which surface paints the
    subtitle lane's base artwork; exists to make the 664 double-paint
    regression impossible) and `TimelineSegmentFlatGeometryProjection`
    (whole-document flat-array subtitle geometry, diff-only CA writes)
- `ios/Taption/Core/Engine/Policy/`
  - the largest engine layer. Pure playback/seek, clip trim/cut, subtitle
    boundary and ripple policy, plus the subtitle-editor and keyboard policies
    that moved here from `UX/Release/` on 2026-07-29:
    `SubtitleEditorRowColorPolicy`, `SubtitleEditorRowPresentationPolicy`,
    `SubtitleEditorSearchPolicy`, `SubtitleEditorTapGesturePolicy`,
    `SubtitleEditorScrollFollowPolicy`,
    `SubtitleEditorScrollNotificationPhasePolicy`,
    `SubtitleEditorScrubSurfacePromotionPolicy`, `SubtitleRowTimeLabelPolicy`,
    `EditorInputScenePolicy`, `HardwareKeyboardPresumptionPolicy`,
    `KeyboardHideContextClassifier`, `KeyboardNavigationOverlayPolicy`.
    List the directory before assuming a policy lives in the UI layer.
- `ios/Taption/Core/Engine/Waveform/`
  - source-domain peaks (`WaveformPeaks`, `NLEWaveformSourcePeakStore`) and
    pure render-window/column layout
- `ios/Taption/Core/Engine/Sync/`
  - playback/timeline/subtitle synchronization policy

Platform seams stay in the UI layer:

- `ios/Taption/UX/Release/PlaybackRefreshClock+PlatformDisplay.swift`
  - reads `UIScreen.main.maximumFramesPerSecond` and publishes it to the engine
    through `PlaybackDisplayRefreshRateSource`. This is the seam the engine
    consumes, not the only reader in the app:
    `ios/Taption/UX/Release/TimelinePlaybackRenderClockPublishPolicy.swift`
    reads the screen directly for its own 120 Hz check, and the device
    harness under `ios/Taption/test/` reads it throughout. Changing the
    refresh-rate contract means touching those too.

## NLE Owner Map

### MediaSessionOwner
- `ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift`
  - single-media entry points, selection leases and preview-asset factory
- `ios/Taption/UI/Release/ContentViewModel+MediaBatchOpen.swift`
  - file/Photos batch draft loading, cancellation and timeline replacement
- `ios/Taption/UI/Release/ContentViewModel+PhotoLibraryMediaImport.swift`
  - Photos permission, single/batch loading, stale rejection and failures
- `ios/Taption/UI/Release/ContentViewModel+LoadedMediaSession.swift`
  - loaded-media context, player setup, metadata/waveform start and diagnostics
- `ios/Taption/UI/Release/ContentViewModel+MediaCompatibilityOpen.swift`
  - AV1/WebM compatibility routing and preview-proxy selection
- `ios/Taption/UI/Release/ContentViewModel+MediaMetadata.swift`
  - video/project metadata, source FPS, cut-candidate and marker application
- `ios/Taption/UI/Release/ContentViewModel+MediaCutBoundaryPrescan.swift`
  - waveform-readiness gating, low-resolution cut detection and cancellation
- `ios/Taption/UI/Release/ContentViewModel+NLETimelineMediaOpen.swift`
  - pending single-media append and batch-media timeline replacement
- `ios/Taption/UI/Release/ContentViewModel+Import.swift`
- `ios/Taption/UI/Release/ContentViewModel+FCPXMLProjectOpen.swift`
  - validated-sidecar fast path, canonical parse fallback and open planning
- `ios/Taption/UI/Release/ContentViewModel+FCPXMLProjectApply.swift`
  - clip, subtitle, marker, settings, workspace and player state application
- `ios/Taption/UI/Release/ContentViewModel+LumaFusionProjectOpen.swift`
  - LumaFusion archive loading, shared project-state apply and diagnostics
- `ios/Taption/UI/Release/ContentViewModel+AISSProjectOpen.swift`
  - AISS project state application, runtime-media restoration and failures
- `ios/Taption/UI/Release/ContentViewModel+LocalProjectSave.swift`
  - DEBUG local snapshot persistence, save-action cleanup and project naming
- `ios/Taption/UI/Release/ContentViewModel+NLERuntimeMediaRegistry.swift`
  - clip runtime-asset mapping, file-source recovery and security-scoped leases
- `ios/Taption/UI/Release/ContentViewModel+NLECompositionPlayback.swift`
  - composition playback recovery, readiness probes and request cleanup
- `ios/Taption/UI/Release/ContentViewModel+NLECompositionRebuild.swift`
  - detached build payloads, request coalescing and MainActor player apply
- `ios/Taption/UI/Release/ContentViewModel+NLEClipSplitMedia.swift`
  - pure-split identity, zero-rebuild media finalization and fail-closed routing
- `ios/Taption/UI/Release/ContentViewModel+NLEDirectSourcePlayback.swift`
  - direct-source project-open player preparation and waveform reload
- `ios/Taption/UI/Release/ContentViewModel+NLEMediaIdentity.swift`
  - waveform cache fingerprints, media-output signatures and export identity
- `ios/Taption/UI/Release/ContentViewModel+NLELocalSourceRecovery.swift`
  - stale app-container Documents source relocation and coherent clip healing
- `ios/Taption/UI/Release/ContentViewModel+NLEPhotoLibraryRuntimeRecovery.swift`
  - Photos runtime reattachment, fallback routing and source-identity healing
- `ios/Taption/UI/Release/ContentViewModel+NLERuntimeMedia.swift`
  - timeline presentation and shared runtime-media support
- `ios/Taption/Core/Release/Media/WaveformAsyncLoader.swift`
- `ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift`
  - source-space waveform/VAD extraction, memory/disk cache, and cache-source
    diagnostics feeding NLE timeline surfaces

### PlaybackClockOwner
- `ios/Taption/Core/Engine/Frame/PlaybackRefreshClock.swift`
  - AVPlayer observer cadence policy; must follow source FPS
- `ios/Taption/UX/Release/VideoPlaybackUXController.swift`
  - AVPlayer periodic observer install/reinstall and playback diagnostics
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
  - low-frequency playback state integration and play-time publishing
- `ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift`
- `ios/Taption/UX/Release/PlaybackPerformanceMonitor.swift`

### TimelineRenderSurfaceOwner
- `ios/Taption/Core/Engine/Presentation/TimelineLiveSurfacePresentationPolicy.swift`
  - single owner for GPU-resident base-surface eligibility, live CALayer
    translation, materialization refresh and physical-touch live-state policy
- `ios/Taption/Core/Engine/Presentation/TimelineScenePresentation.swift`
  - immutable document/style scene snapshot plus one generation-stamped
    project-frame presentation packet shared by retained timeline surfaces
- `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
  - viewport layout, display-link visual clock, waveform/timeline surface;
    mounts the persistent Metal waveform and subtitle/clip vector bases below
    interactive chrome, and keeps trim ghosts in the direct foreground so
    previews never wait for retained-page materialization
- `ios/Taption/UI/Release/TimelineTrackHostView.swift`
  - one-callback retained CALayer pan/playback/pinch presentation coordinator;
    frame-projects persistent subtitle/clip vector nodes during drag, playback
    and pinch while text, arrows and cut-delete chrome remain fixed-size
    children; one disabled-actions transaction covers each presentation
  - pinch release keeps the live presentation until every retained page has
    the same committed frame, content width and total-frame identity, then
    resets retained pages, vector replacements and overlays in one atomic
    disabled-actions transaction
  - half-open frame containment gives each subtitle/clip boundary exactly one
    live highlight owner; clip fills and trim arrows follow the shared project
    frame even while model selection persistence is deferred to release
  - rapid back-to-back pinch begins synchronously inherit the still-visible GPU
    scale/frame while the preceding SwiftUI commit materializes; playback frame
    updates and the mini-map viewport use that same coordinator callback
  - bounded retained-layer host, fixed-center content translation and shared
    static GPU-surface modifier
- `ios/Taption/UI/Release/TimelineWaveformGPUScene.swift`
- `ios/Taption/UI/Release/TimelineGPUSceneShaders.metal`
  - persistent CAMetalLayer waveform scene; document cadence prepares resident
    peak/VAD buffers, while drag/playback/pinch only submits the current
    viewport/project-frame uniforms and a bounded visible peak range
  - a presented Metal drawable stays visible while a replacement waveform
    revision prepares; the new resident-buffer frame replaces it only after
    successful GPU completion
- `ios/Taption/Core/Engine/Presentation/TimelineSegmentSurfacePlan.swift`
  - per-input frame-domain subtitle/clip projection and deterministic 64-bit
    clip presentation identity; computes one viewport transform and updates
    visible retained segment positions/bounds without bitmap scaling; a
    document-prepared start-frame order and binary visible-range lookup keep
    subtitle and clip callbacks proportional to on-screen nodes
- `ios/Taption/UI/Release/TimelineRulerView.swift`
- `ios/Taption/UI/Release/WaveformPanelView.swift`
  - feeds waveform buffers and exact clip frame/title/selection truth to
    persistent presenters, leaves touch semantics in a separate interactive
    overlay, and renders clip-trim destination ghosts as immediate foreground
    UI
- `ios/Taption/UI/Release/DetailedWaveformView.swift`
  - shared retained ruler, waveform and default/selected clip-border surfaces
- `ios/Taption/Core/Engine/Waveform/WaveformRetainedRenderWindowPolicy.swift`
  - four-viewport resident pixel window, reuse threshold and frame/time mapping
- `ios/Taption/UI/Release/VideoTimelinePanels.swift`
  - subtitle panel composition and recognition-menu presentation
- `ios/Taption/UI/Release/NLEClipStripView.swift`
  - NLE clip-strip layout, render window, trim handles and edge auto-scroll;
    first/final trim controls move inward while their arrow tips retain the
    exact boundary, preserving the complete arrow and 52pt touch surface;
    cut-delete `×` uses a retained UIKit/CAShapeLayer hit target with inverse
    pinch-scale compensation so no stale SwiftUI image remains
- `ios/Taption/UI/Release/TimelinePanelInteractionSupport.swift`
  - shared panel layout metrics, drag-preview clock and UIKit tap bridge
- `ios/Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift`
  - explicit VAD and clip-analysis entry points, primary analysis-source
    resolution, verified cut-candidate application and analysis expiration
- `ios/Taption/UI/Release/ContentViewModel+NLEWaveform.swift`
  - NLE multisource waveform placeholder, player-ready deferred reload,
    derived timeline assembly and extraction fallback orchestration
- `ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegions.swift`
  - URL and asset VAD request construction plus single-result task dispatch
- `ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegionCombinedLoad.swift`
  - combined waveform/VAD request construction, project-cache restoration,
    diagnostics and asynchronous result dispatch
- `ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegionScheduling.swift`
  - VAD load-state admission and reason-aware immediate or deferred request
    scheduling
- `ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegionNormalization.swift`
  - frame-exact speech-range snapping, overlap merging and in-place FPS
    renormalization
- `ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegionProgress.swift`
  - active VAD load progress admission plus synthetic display-progress begin,
    completion and reset lifecycle
- `ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegionResultApplication.swift`
  - single and combined waveform/VAD result admission, state publication,
    coverage diagnostics and completion logging
- `ios/Taption/UI/Release/ContentViewModel+WaveformLoadSession.swift`
  - media-load request lifecycle, waveform/VAD cancellation and next-request
    context initialization
- `ios/Taption/UI/Release/ContentViewModel+WaveformLoadScheduling.swift`
  - direct file and asset readiness marking plus deferred waveform starts
- `ios/Taption/UI/Release/ContentViewModel+WaveformProjectOpenScheduling.swift`
  - project-open player readiness, bounded timeout and interaction-idle gates
    before background waveform extraction starts
- `ios/Taption/UI/Release/ContentViewModel+WaveformIncrementalPresentation.swift`
  - partial waveform progress admission and bounded progress diagnostics
- `ios/Taption/UI/Release/ContentViewModel+WaveformCachedPreviewPresentation.swift`
  - completed-cache preview publication during a background refresh
- `ios/Taption/UI/Release/ContentViewModel+WaveformResultApplication.swift`
  - completed waveform result publication, coverage diagnostics, project
    persistence scheduling and fallback-state reporting
- `ios/Taption/UI/Release/ContentViewModel+Waveform.swift`
  - shared waveform peak request dispatch and priority-window resolution;
    cache/extraction belongs to MediaSessionOwner, displayed results feed
    render/document owners, and automation rows belong to DiagnosticsOwner
- `ios/Taption/UI/Release/ContentViewModel+WaveformProjectPersistence.swift`
  - durable project waveform-peak asset writes during explicit persistence
- `ios/Taption/UI/Release/ContentViewModel+WaveformProjectPersistenceScheduling.swift`
  - immutable post-load peak capture plus detached encoding, hashing and atomic
    project writes
- `ios/Taption/UI/Release/ContentViewModel+WaveformVADProjectPersistence.swift`
  - combined waveform/VAD cache asset writes into the project bundle
- `ios/Taption/UI/Release/ContentViewModel+WaveformProjectIdentity.swift`
  - canonical media and NLE timeline fingerprint resolution for resident and
    project-bundled peaks
- `ios/Taption/UI/Release/ContentViewModel+WaveformProjectSavePreparation.swift`
  - save-time waveform reconstruction from resident source-domain peaks
- `ios/Taption/UI/Release/ContentViewModel+WaveformProjectFileRestore.swift`
  - direct file URL to canonical fingerprint adaptation before exact project
    bundle restoration
- `ios/Taption/UI/Release/ContentViewModel+WaveformProjectRestore.swift`
  - synchronous exact-fingerprint project-bundle validation, fail-closed
    asset loading and restore orchestration
- `ios/Taption/UI/Release/ContentViewModel+WaveformProjectRestoreResultApplication.swift`
  - restored waveform publication plus restored/fallback diagnostics
- `ios/Taption/UI/Release/ContentViewModel+WaveformProjectRestorePreparation.swift`
  - detached project-bundle preparation scheduling and caller cancellation
    bridging away from MainActor
- `ios/Taption/UI/Release/ContentViewModel+WaveformProjectRestorePreparationWork.swift`
  - project-bundle reading, hashing, decoding, timing and result construction;
    live extraction remains in
    `ContentViewModel+Waveform.swift`, single VAD execution remains in
    `ContentViewModel+WaveformSpeechRegions.swift`, combined execution remains
    in `ContentViewModel+WaveformSpeechRegionCombinedLoad.swift`, scheduling
    remains in `ContentViewModel+WaveformSpeechRegionScheduling.swift`, and
    progress remains in `ContentViewModel+WaveformSpeechRegionProgress.swift`
- `ios/Taption/UI/Release/SegmentTimelineBlockView.swift`
  - subtitle segment block fallback surface and hit/label composition; the
    active edit target covers stale retained text and owns one top-aligned text
    surface
- `ios/Taption/UI/Release/SubtitleEditorPanelView.swift`
- `ios/Taption/UI/Release/SubtitleEditorViewportAndScrollSupport.swift`
  - subtitle editor viewport index cache, materialized-window resolution,
    always-visible scrollbar and UIKit scroll-view attachment
- `ios/Taption/UI/Release/SubtitleEditorScrubTranscriptSurface.swift`
  - retained UIKit subtitle transcript, promoted in 01.06.29 (661) to the
    subtitle editor's always-on presentation surface in normal and edit mode;
    01.06.31 (663) fixed the accessibility occlusion it caused; precomputed row
    presentations, lightweight drawing cells and fixed-center release handoff
    stay off the SwiftUI boundary-frame path
- `ios/Taption/Core/Engine/Policy/SubtitleEditorScrubSurfacePromotionPolicy.swift`
  - single owner of the promoted always-on transcript topology: rest-visible
    mounting in both modes, edit-mode mirror-follow of the shipping list, and
    the `AISS_EDITOR_SCRUB_SURFACE_ALWAYS=0` kill switch back to the pre-660
    scrub-only transient surface
- `ios/Taption/Core/Engine/Policy/SubtitleEditorScrollFollowPolicy.swift`
  - subtitle-list virtualization and source-aware follow; normal-mode retained
    scrub handoff and edit-mode timeline navigation both keep the shipping list
    on one fixed center anchor through the final frame
  - retained scrub rows rebuild when warning, unsaved-edit, marker, speaker or
    palette truth changes and keep the shipping row's colors, source label and
    warning visibility before and after touch release
- the rest of the subtitle-editor row policy, all pure and all under
  `ios/Taption/Core/Engine/Policy/` since 2026-07-29:
  - `SubtitleEditorRowPresentationPolicy.swift` — precomputed row presentation
  - `SubtitleEditorRowColorPolicy.swift` — row/source/warning colors
  - `SubtitleRowTimeLabelPolicy.swift` — row time labels
  - `SubtitleEditorSearchPolicy.swift` — editor search
  - `SubtitleEditorTapGesturePolicy.swift` — row tap classification
  - `SubtitleEditorScrollNotificationPhasePolicy.swift` — scroll phase
- `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift`
- `ios/Taption/UI/Release/Pad/PadBottomMenuBarView.swift`
- `ios/Taption/UX/Release/BottomMenuPresentation.swift`
  - bottom-center status feedback: three fixed rows, newest entry on the visual
    center row, rapid duplicate suppression and three-second expiration
- `ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift`
  - subtitle chrome policy, cached/static layer routing
- `ios/Taption/UX/Release/SubtitleOverlayPresentationMetrics.swift`
  - preview/export subtitle overlay geometry policy

### TimelineInteractionOwner
- `ios/Taption/UI/Release/SubtitleFrameTrackGestureManager.swift`
- `ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift`
- `ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift`
- `ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Merge.swift`
- `ios/Taption/Core/Engine/Policy/SubtitleBoundaryDragging.swift`
  - preview ranges vs semantic row mutation contracts
- `ios/Taption/Core/Engine/Policy/NLEClipTrimStagedInteractionPolicy.swift`
  - clip-edge selection, staged trim direction and commit policy

### PlayheadShuttleOwner
- `ios/Taption/UX/Release/TrackpadShuttleGesturePolicy.swift`
  - pure shuttle rate ladder, precise-scrub slowdown and detent policy
- `ios/Taption/UX/Release/TrackpadShuttleAudioPolicy.swift`
  - audible-rate ceiling and silence-fallback policy for shuttle audio
- `ios/Taption/UX/Release/PlayheadKnobShapePolicy.swift`
  - knob shape per mode, shared by the red and green playhead beans
- `ios/Taption/UI/Release/TrackpadShuttleController.swift`
- `ios/Taption/UI/Release/TrackpadShuttleAudioPlayer.swift`
  - AVPlayer rate seam; `setRate(_:time:atHostTime:)` requires a ready item and
    a valid finite time, and fails to silence while frames keep moving
- `ios/Taption/UI/Release/TimelinePlayheadKnobModeStore.swift`
- `ios/Taption/UI/Release/PlayheadKnobActionPopupView.swift`

### ProjectPersistenceOwner
- `ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift`
  - managed-project listing; `managedProjectExtensions == ["fcpxml"]`
- `ios/Taption/Core/Common/Project/TaptionFCPXMLProjectWriter.swift`
  - canonical FCPXML plus the `<name>.assets/` sidecar tree
    (`taption-project.json`, `manifest.json`, `project-settings.json`)
- `ios/Taption/Core/Common/Project/AISSProject*AssetStore.swift` plus
  `ios/Taption/Core/Common/Project/AISSProjectTimelineFrameSidecarStore.swift`
  - waveform peak, VAD, source-subtitle and timeline-frame sidecar assets
- `ios/Taption/Core/Common/Project/AISSProjectFinalTrackSaver.swift`
  - imported desktop `.aissproj` `final.srt` save plus `자막백업/` backup
- `ios/Taption/Core/Common/Project/HomeProjectPosterStore.swift`
- `ios/Taption/UI/Release/ContentViewModel+HomePosterCapture.swift`
  - exit-frame poster baked beside the sidecar so the home row survives a
    missing media file
- `ios/Taption/UI/Common/ProjectThumbnailProvider.swift`
- `ios/Taption/UI/Common/HomeRecentProjectRowMetadata.swift`

### ChapterOwner
- `ios/Taption/Core/Common/Utilities/ChapterNavigationList.swift`
- `ios/Taption/Core/Common/Utilities/ChapterMenuVisibilityContract.swift`
- `ios/Taption/Core/Common/Utilities/YouTubeChapterExport.swift`
- `ios/Taption/UI/Release/ChapterNavigationListPanelView.swift`
- `ios/Taption/UI/Release/ContentViewModel+ChapterExport.swift`
  - chapter list presentation and export; markers come from
    `ios/Taption/UX/Release/TimelineMarkerStore.swift`

### TimelineDocumentOwner / EditorCommandOwner
- `ios/Taption/UI/Release/EditorCanvasView+PlayheadEditCommands.swift`
  - transport scissors and hardware-keyboard clip edit routing
- `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift`
  - project-timeline replacement, presentation and selection
- `ios/Taption/UI/Release/ContentViewModel+NLEForcedEditingFixture.swift`
  - deterministic multiclip and clip-trim automation fixture replay
- `ios/Taption/UI/Release/ContentViewModel+NLEClipSplitting.swift`
  - single clip-split commits and ignored-split diagnostics
- `ios/Taption/UI/Release/ContentViewModel+NLEProgressiveClipAnalysis.swift`
  - VAD auto-split, progressive boundary publication and batch lifecycle
- `ios/Taption/UI/Release/ContentViewModel+NLECutBoundarySubtitleAlignment.swift`
  - cut-edge subtitle snapping, overlap reconciliation and short-caption merge
- `ios/Taption/UI/Release/ContentViewModel+NLEClipDeletion.swift`
  - video-player clip deletion confirmation/commit and timeline-gap cleanup routing
- `ios/Taption/UI/Release/ContentViewModel+NLEClipMovement.swift`
  - adjacent and drag/drop clip movement commits with subtitle/VAD remapping
- `ios/Taption/UI/Release/ContentViewModel+NLEClipMergeProposals.swift`
  - merge, overwrite and covered-clip deletion proposal commits
- `ios/Taption/UI/Release/ContentViewModel+NLEClipJoining.swift`
  - selected-clip and playhead-adjacent boundary-join commits
- `ios/Taption/UI/Release/ContentViewModel+NLESubtitleMutationDiagnostics.swift`
  - shared subtitle-mutation loss diagnostics for NLE edit commits
- `ios/Taption/UI/Release/ContentViewModel+NLEClipSpeechRangeMapping.swift`
  - source-aware VAD remapping across clip topology changes and cut splitting
- `ios/Taption/UI/Release/ContentViewModel+NLETimelineRangeCleanup.swift`
  - frame-exact subtitle and VAD cleanup for range deletion and ripple trim
- `ios/Taption/UI/Release/ContentViewModel+NLEClipTrimming.swift`
  - leading/trailing clip trim commits, boundary snapping and frame conversion
- `ios/Taption/UI/Release/ContentViewModel+NLETimelineEditing.swift`
  - gap-snap commits, selected-gap cleanup and edit snapshots
- `ios/Taption/UI/Release/ContentViewModel+SubtitleEdit.swift`
- `ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift`
- `ios/Taption/UI/Release/ContentViewModel+SubtitleMerge.swift`
- `ios/Taption/UI/Release/ContentViewModel+SubtitleSegmentEdit.swift`
- `ios/Taption/UI/Release/ContentViewModel+Autosave.swift`
- `ios/Taption/Core/Engine/Frame/FrameClockSync.swift`
- `ios/Taption/Core/Engine/Sync/PlaybackSubtitleSync.swift`

### TextFocusOwner
- `ios/Taption/UI/Release/EditorCanvasView.swift`
- `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`
- `ios/Taption/UX/Release/EditorTextInputNavigationController.swift`
  - per-input timeline navigation keeps the keyboard and exact editing target
    live without republishing an unchanged retention or edit-session value
- `ios/Taption/UI/Release/EditorCanvasView+KeyboardShortcuts.swift`
  - hardware shortcut composition, subtitle/clip command routing and special-button dispatch
- `ios/Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift`
- `ios/Taption/UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift`
- `ios/Taption/UX/Release/SubtitleEditHistoryFocusResolver.swift`
- pure keyboard/edit-scene policy (moved out of `UX/Release/` on 2026-07-29):
  - `ios/Taption/Core/Engine/Policy/KeyboardHideContextClassifier.swift`
  - `ios/Taption/Core/Engine/Policy/HardwareKeyboardPresumptionPolicy.swift`
  - `ios/Taption/Core/Engine/Policy/KeyboardNavigationOverlayPolicy.swift`
  - `ios/Taption/Core/Engine/Policy/EditorInputScenePolicy.swift`

### ExportRenderOwner
- `ios/Taption/UI/Release/ContentViewModel+Export.swift`
- `ios/Taption/UI/Release/ContentViewModel+ExportVideo.swift`
- `ios/Taption/UI/Release/ContentViewModel+ForcedExports.swift`
- `ios/Taption/UX/Release/SubtitleOverlayPresentationMetrics.swift`

### DiagnosticsOwner
- `ios/Taption/UX/Release/PlaybackPerformanceMonitor.swift`
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
- `ios/Taption/UI/Release/EditorCanvasView+InteractionDiagnostics.swift`
  - editor input trace schema and correlated keyboard/playback/timeline state;
    unchanged per-frame edit-target proof uses the compact sampled path
- `ios/Taption/test/EditingLatencyTierBProbe.swift`
- `ios/Taption/test/BetaDeviceTestRunner+InteractionPerformance.swift`
  - input-to-next-presentation samples, raw display cadence, exact release
    commit and AVPlayer decoder-settle measurements
- `ios/Scripts/run_beta_device_test.sh`
  - connected-device fixture launch and explicit render/seek diagnostic flags
- `ios/Reports/`

### MediaCodecRouteOwner
- the transcode that actually runs at release lives here:
  - `ios/Taption/Core/Release/Media/AV1HEVCTranscodingService.swift`
  - `ios/Taption/Core/Release/Media/AV1HEVCTranscodeConfigurations.swift`
  - `ios/Taption/Core/Release/Media/AV1HEVCAVFoundationExportSupport.swift`
  - `ios/Taption/Core/Release/Media/AV1Dav1dVideoOnlyHEVCTranscoder.swift`
  - `ios/Taption/Core/Release/Media/AV1ReaderWriterHEVCTranscoder.swift`
  - `ios/Taption/Core/Release/Media/AV1ImageGeneratorHEVCTranscoder.swift`
  - `ios/Taption/Core/Release/Media/AV1EncodedMediaCache.swift`
  - `ios/Taption/Core/Release/Media/WebMHEVCTranscodingService.swift`
  - `ios/Packages/TaptionDav1d/`
  - `ios/Packages/TaptionWebMCodecs/`
  - `ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift`
- `ios/Taption/Core/Codecs/` — the route-owner layer. Wired unevenly today;
  check reachability before assuming a change here is user-visible:
  - `MediaCompatibilityInspector.swift` is on the release path
    (`ContentViewModel+MediaCompatibilityOpen.swift`,
    `WebMHEVCTranscodingService.swift`)
  - `MediaCodecCapabilityProbe.swift` (hardware AV1 decode via
    `VTIsHardwareDecodeSupported`) reaches release only through
    `ContentViewModel+CodecRouteDiagnostics.swift`
  - `MediaCodecRouteOwner.swift` and `CodecRoutePlanner.swift`
    (`MediaCodecRoutePlanner`) are reached only by `CodecRouteDiagnostics.swift`
    and tests; no open/transcode path consults them yet

### AutoCaptionRecognitionOwner
- `ios/Taption/Core/Release/Speech/AppleSpeechAutoCaptionPlan.swift`
  - Apple Speech capability policy and timestamped result-to-subtitle mapping
- `ios/Taption/Core/Release/Speech/AppleSpeechTranscriberRecognitionRuntime.swift`
  - iOS 26 SpeechTranscriber locale/assets/analyzer runtime
- `ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionModelCatalogStore.swift`
  - shared Auto Caption model catalog; Apple is system-managed, Whisper models
    remain app-managed artifacts
- `ios/Taption/UI/Release/ContentViewModel+AppleSpeechTranscriberRecognition.swift`
  - Apple model task lifecycle, audio extraction, progress and timeline publish
- `ios/Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift`
- `ios/Taption/UI/Release/ContentViewModel+WhisperMenuRecognition.swift`
  - common Auto Caption command and model-menu routing
- `ios/Taption/UX/Release/BottomMenuPresentation.swift`
- `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift`
  - iOS-version availability and system-model menu presentation

### SpeakerRecognitionOwner
- `ios/Taption/Core/Release/Speech/SpeakerDiarization.swift`
  - data contracts and on-device acoustic window clustering
- `ios/Taption/Core/Release/Speech/SpeakerDiarizationAudioExtractor.swift`
  - AVFoundation 16 kHz mono PCM extraction
- `ios/Taption/Core/Release/Speech/SpeakerDiarizationSubtitleAssembler.swift`
  - speaker assignment and editable two-line dialogue assembly
- `ios/Taption/UI/Release/ContentViewModel+SpeakerDiarization.swift`
  - task lifecycle, progress, stale-result rejection and document commit
- `ios/Taption/test/BetaDeviceTestRunner+SpeakerDiarization.swift`
  - connected-device 30-minute / 1,000-cue proof plan

## Tests By Topic

### C1 Baseline UX
- `ios/TaptionTests/UX/SubtitleBoundaryArrowLayoutPolicyTests.swift`
- `ios/TaptionTests/UX/SubtitleBoundaryHandleVisualPolicyTests.swift`
- `ios/TaptionTests/UX/SubtitleTrackSnapGuideFramePolicyTests.swift`
- `ios/TaptionTests/UX/KeyboardNavigationOverlayPolicyTests.swift`

### C3 Playback Clock
- `ios/TaptionTests/UX/PlaybackRefreshClockTests.swift`
- `ios/TaptionTests/UX/PlaybackPerformanceMonitorTests.swift`
- `ios/TaptionTests/UX/PlaybackSubtitleSyncTests.swift`
- `ios/TaptionTests/UX/VideoPlaybackUXControllerTests.swift`
- `ios/TaptionTests/UI/LightweightVideoPlayerViewTests.swift`

### C4 Render Surface
- `ios/TaptionTests/UX/TimelineViewportLayoutTests.swift`
- `ios/TaptionTests/UX/PlayheadVisualStateTests.swift`
- `ios/TaptionTests/UX/SegmentTimelineChromeStyleResolverTests.swift`
- `ios/TaptionTests/UX/TimelineRenderSpineTests.swift`
- `ios/TaptionTests/UX/WaveformRetainedRenderWindowPolicyTests.swift`
- `ios/TaptionTests/UX/NLEClipStripTimelineLayoutTests.swift`

### C5 Interaction
- `ios/TaptionTests/UI/SubtitleFrameTrackGestureManagerTests.swift`
- `ios/TaptionTests/UX/NLEClipTrimStagedInteractionPolicyTests.swift`
- `ios/TaptionTests/UX/TimelineTrackpadGesturePolicyTests.swift`
- `ios/TaptionTests/UX/SubtitleTimelineRowsTests.swift`
- `ios/TaptionUITests/PlayheadSnapInteractionUITests.swift`

### C6 Text Focus
- `ios/TaptionTests/UX/SubtitleEditHistoryFocusResolverTests.swift`
- `ios/TaptionTests/UX/EditorTextInputNavigationControllerTests.swift`
- `ios/TaptionUITests/TaptionUITests.swift`

### C7 Codec Route
- `ios/TaptionTests/Core/VideoPlaybackCodecRegistrationTests.swift`
- `ios/TaptionTests/Core/Export/BurnedSubtitleVideoEncodingPolicyTests.swift`

### Speaker Recognition
- `ios/TaptionTests/Core/Speech/SpeakerDiarizationTests.swift`

### Auto Caption Recognition
- `ios/TaptionTests/Core/Speech/AppleSpeechAutoCaptionPlanTests.swift`
- `ios/TaptionTests/UX/BottomMenuPresentationTests.swift`

## Reference Commands
```bash
rg "PlaybackRefreshClock|VideoPlaybackUXController|TimelineViewportCanvas|SubtitleFrameTrackGestureManager|AV1HEVC" ios/Taption
```

Test/build commands are not duplicated here. The canonical destination,
focused-selector form and executed-count proof live in
`docs/quality_validation/VALIDATION.md`.

## Maintenance Rule
- owner가 바뀌거나, 새 hot surface가 생기거나, 새 채팅에서 먼저 열어야 할 파일이 달라지면 바로 갱신한다.
- 경로·심볼은 추측하지 말고 `rg`/`ls`로 확인한 뒤 적는다. 파일명과 타입명이
  다른 경우가 있다(예: `TimelineScenePresentation.swift` 안의 타입은
  `TimelineSceneSnapshot`).
