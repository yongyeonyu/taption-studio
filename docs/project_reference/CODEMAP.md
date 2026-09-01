# CODEMAP

Use this file only to find the nearest source owner and focused tests. Product
behavior belongs in `docs/product_behavior/`; procedures belong in repository
skills. Confirm every path or symbol with `rg` before editing.

## Entry points

- App: `ios/Taption/TaptionApp.swift`
- Root UI: `ios/Taption/ContentView.swift`
- Root model: `ios/Taption/UI/Release/ContentViewModel.swift`
- UI-free engine: `ios/Taption/Core/Engine/` and
  `ios/Packages/TaptionCoreEngine/Sources/TaptionCoreEngine/`; frozen external
  distribution is owned by `ios/Scripts/build_taption_core_engine_xcframework.sh`
  and `ios/Packages/TaptionCoreEngine/API_CONTRACT.md`.

No file under either engine root may import UIKit, SwiftUI or AppKit.
`TaptionEngineImportBoundaryTests`, the package tests and
`Scripts/validate_version.sh` enforce that boundary.

In the owner table, `Core/`, `UI/`, `UX/`, `Components/` and `Resources/`
resolve under `ios/Taption/`; `Packages/`, `Scripts/` and `TaptionTests/`
resolve under `ios/`. Paths beginning with `ios/` or `Language/` are already
repository-root relative. Resolve bare filenames and wildcard families with
`rg --files` before editing.

## Owner routing

| Area | Primary owner | Focused proof starts at |
|---|---|---|
| User-visible copy | `Language/screens/*.json`, `build_localization.py`, `AppUILocalization.swift` | localization check, `AppUIStringsTests` |
| Reproducible Xcode Cloud pre-build | `ios/ci_scripts/ci_pre_xcodebuild.sh`, `ios/Scripts/build_localization.py`, `ios/Scripts/validate_documentation.py` | `ios/Scripts/test_ci_pre_xcodebuild.py`, `ios/Scripts/test_build_localization.py` |
| Media open/import | `ContentViewModel+Media*.swift`, `+Import.swift`, `+LoadedMediaSession.swift` | `ContentViewModelTests+Import`, media-open tests |
| Project open/save | `ContentViewModel.ProjectOpenLoadSession` owns asynchronous open generations and `ContentViewModel+RecentProjectOpen.swift` admits only the current completion; `ContentViewModel+*ProjectOpen.swift` and `+LocalProjectSave.swift` are app bridges; `ContentViewModel+FCPXMLSave.swift` captures immutable `TaptionFCPXMLProjectSaveSnapshot` input and publishes save results; `Core/Common/Project/TaptionFCPXMLProjectWriter.swift` owns the snapshot, atomic writer and rollback; remaining project codecs/stores live in `Core/Common/Project/` | `TaptionFCPXMLProjectWriterTests`, `ContentViewModelTests+Import`, `ContentViewModelTests+SaveExport`, `ContentViewModelTests+FCPXMLOpen`, `LocalAISSProjectStoreTests` |
| Canonical black/silent timeline filler | `Core/Common/Project/TaptionTimelineFiller.swift` owns stable source-less leading/trailing filler clips and the frame-native extension plan. `ContentViewModel+SubtitleSegmentEdit.swift` coordinates one preview/apply result; `NLEMultisourceCompositionBuilder.swift` materializes black video and silent audio without a fabricated media URL or transition; `TaptionFCPXMLProjectWriter.swift`, timeline frame sidecars and `SubtitleAutosaveBackupStore.swift` persist the dedicated state; `SubtitleEditHistory.swift` restores filler and translated timeline anchors in the same edit entry | `TaptionTimelineFillerTests`, `ContentViewModelTests+Edit`, `NLEMultisourceCompositionBuilderTests`, `TaptionFCPXMLProjectWriterTests`, frame-sidecar and autosave round-trip tests |
| Factory and project settings | `Resources/FactoryDefaults.json` is the immutable factory contract and `Core/Common/Utilities/FactoryDefaults.swift` is its fail-closed decoder; existing settings stores own recent/My Defaults precedence, while `TaptionProjectUserSettingsAsset` owns the versioned complete per-project snapshot and migration. `ContentViewModel+Settings.swift` and `+FCPXMLProjectApply.swift` are publication bridges only | `FactoryDefaultsTests`, `TaptionFCPXMLProjectWriterTests`, focused settings/open tests and bundled-resource readback |
| Project browser edit metadata | `Core/Common/Project/LocalAISSProjectStore.swift` owns normalized bounded memo persistence and rename rollback in the managed project assets folder; `RecentProjectStore.swift` carries the optional presentation value; `SharedEditorHomeViews.swift` owns swipe/edit presentation | `LocalAISSProjectStoreRenameDuplicateTests`, project-browser source tests and physical swipe/edit proof |
| Temporary/cache storage routing | `Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift` owns the owner inventory, idle-only legacy reset marker, active-file exclusion, compression classification and shared 2 GiB LRU policy; `Core/Common/Diagnostics/TaptionGzip.swift` owns bounded checksum-verified gzip and atomic publication; `Core/Common/Project/SubtitleAutosaveBackupStore.swift` owns compressed recovery generations; `Core/Release/Media/WaveformDiskCacheStorage.swift`, `AV1EncodedMediaCache.swift`, `VideoPreviewProxyCache.swift` and `NLESeekOptimizedPreview.swift` remain their cache data owners and use the shared policy | `TaptionTemporaryWorkspaceTests`, `SubtitleAutosaveBackupStoreTests`, `AV1EncodedMediaCacheTests`, `VideoPreviewProxyCacheTests`, waveform disk-cache tests and gzip tests |
| Playback clock | `Core/Engine/Frame/PlaybackRefreshClock.swift` adapter, `Packages/TaptionCoreEngine/Playback/`, `VideoPlaybackUXController.swift`, `ContentViewModel+Playback*.swift` | `PlaybackRefreshClockTests`, `VideoPlaybackUXControllerTests`, `TaptionCoreEngineTests` |
| Frame/index/input/cache kernels | `Core/Engine/Frame/` and `Core/Engine/Policy/` app adapters, including the `SubtitleCueFrameSchedule.swift` value adapter; `Core/Engine/Presentation/SubtitleTimelineStaticSurfaceCarryOver.swift` adapter/store; `Packages/TaptionCoreEngine/Frame/` owns frame quantization, half-open subtitle cue scheduling and frame-to-X transforms; `Packages/TaptionCoreEngine/Performance/` owns shared budget/allocation policies | frame quantizer, cue frame schedule, interval index, interaction budget, cache allocation, static-surface carry-over and `TaptionCoreEngineTests` |
| NLE frame/index/edit library | `Packages/TaptionCoreEngine/NLE/` owns UI-free clip values, immutable index and single-video-track trim/split/move/delete; `Core/Engine/NLE/` owns app-model conversion; `NLESingleVideoTrackEditor.swift` and `NLEMulticlipTimelinePlanner.SyncedClipIndex` are compatibility seams | `NLESingleVideoTrackEngineTests`, `NLESingleVideoTrackEditorTests`, `NLEMulticlipTimelinePlannerTests`, public/binary API contract tests and release performance lane |
| Clip transitions | `Packages/TaptionCoreEngine/NLE/` owns UI-free ordered-pair values, open raw-value effect/audio identities, frame constraints, unknown-effect retention, immutable timeline projection, effect dispatch metadata and A/B render-strategy requests; unsupported identities round-trip but project as a hard cut with no transition audio. `Core/Engine/NLE/NLEClipTransitionEngineAdapter.swift` and `Core/Release/Media/NLEMultisourceTransitionRenderPlan.swift` are app conversion seams, `NLEClipTransitionProjectionSnapshot` resolves one revision-keyed frame result for all visible/output consumers, and `NLEClipTransitionSubtitleProjector.swift` owns canonical multi-transition subtitle reprojection. `UI/Release/Features/ClipTransition/NLEClipTransitionCoordinator.swift` owns draft/session/preview state; `ClipTransitionEditor.swift` owns popup values and view; `ContentViewModel+NLEClipTransition.swift` is the main-actor playback/document/Undo/save bridge. `NLEClipStripView.swift`, `WaveformPanelView.swift` and `SubtitleFrameTrackView.swift` own the hard-cut add handle, full clip-height 50% effect mask, centered property-only transition handle, mutually exclusive selection chrome and clearance from adjacent clip-trim arrows. `Core/Common/Project/TaptionFCPXMLProjectWriter.swift` owns sidecar persistence; `NLEClipTransitionFCPXMLCodec.swift` owns standard resource allocation, import matching, export emission and unsupported fallback. `NLEMultisourceCompositionBuilder.swift` materializes the package-selected video/audio strategy for playback, export and external flattening | `NLEClipTransitionTests`, public/binary API contract tests, effect-dispatch tests, `NLEClipTransitionProjectionSnapshotTests`, `NLEClipTransitionSubtitleRemappingTests`, `ClipTransitionEditorTests`, `NLEClipStripTimelineLayoutTests`, `NLEMultisourceCompositionBuilderTests`, `TaptionFCPXMLProjectWriterTests`, import/export tests and physical preview/trim/reorder proof |
| Clip Edit touch-widget mode | `Packages/TaptionCoreEngine/NLE/NLEClipEditSessionPolicy.swift` owns the immutable stable-ID session, selection, reorder, staged delete, neighboring focus, exact half-open subtitle slicing, disconnected-transition removal requests, reset/cancel and final diff; `NLEClipEditProjectionCache.swift` owns validated frame-only clip slots and source-local subtitle pieces for linear materialization; `NLEClipReorderModePolicy.swift` remains the in-place permutation primitive. `Core/Engine/NLE/NLEClipReorderModeEngineAdapter.swift` converts app clips/subtitles and `ClipReorderModeCoordinator.swift` publishes the package snapshot synchronously. `ContentViewModel+NLEClipReorderMode.swift` owns the prebuilt clip layout plus lift-only subtitle/VAD materialization and the one-confirm document/Undo/save/player bridge; the display callback consumes only the newest stable-ID order. `Core/Common/Project/AISSProjectNLEClipEditCacheStore.swift` owns the bounded, checksum-verified project cache asset; `ContentViewModel+NLEProgressiveClipAnalysis.swift` prepares it once after final Cut Analysis and `ContentViewModel+FCPXMLSave.swift` publishes it after canonical save. The ordinary immediate deletion owner remains `ContentViewModel+NLEClipDeletion.swift`. UI state, bounded thumbnails, one interaction lifecycle, latency diagnostics, 0.5-second lift qualification, fixed three-row scrolling subtitle viewport, lower horizontal touchpad lane, fixed footer trash slot and reset/confirm/cancel presentation live in `UI/Release/Features/ClipReorderMode/`. `NLEClipStripView.swift` limits normal clip-body input to selection and seek; `VideoTimelinePanels.swift` and `TimelineLandscapeEditingFrameControls.swift` own the shared overlay and input suppression | `NLEClipEditSessionPolicyTests`, `NLEClipReorderModePolicyTests`, `AISSProjectNLEClipEditCacheStoreTests`, `ClipReorderModeCoordinatorTests`, focused ContentViewModel Clip Edit transaction tests, production 240 Hz input/display benchmark, layout/input-callback tests and Simulator plus physical portrait/landscape touch proof |
| AI Settings (P1 read-only availability `AI8S4M2Q7V`) | `Core/Release/AI/AIProviderCapabilityRegistry.swift` owns UI-free provider/capability availability truth; `UI/Release/Features/AISettings/AISettingsState.swift` and `AISettingsCoordinator.swift` own immutable rows and ephemeral presentation state; `SettingsRelease/EditorSettingsPopupView+AISettings.swift` renders the localized read-only category with stable accessibility identifiers. Existing translation and proofreading owners remain authoritative. Secret/model persistence, a `ContentViewModel` bridge, provider runtime, credentials, model downloads, external subtitle transfer and network transport remain uncreated and unadmitted | `AISettingsContractTests` for registry/state/coordinator, category order, read-only source and localized catalog truth; physical Settings presentation and VoiceOver remain device gates |
| Subtitle special-button move mode | `UI/Release/Features/SubtitleMoveMode/SubtitleMoveModeCoordinator.swift` owns sibling `<<`/`>>` chord state, fail-closed entry, consumed presses, cancellation and accelerated directional preview. `TrackpadSpecialTouchAreaView.swift`, `VideoTimelinePanels.swift` and `TimelineLandscapeEditingFrameControls.swift` own presentation/wiring. `UX/Release/SubtitleFrameTrackGestureManager+Move.swift` owns current-playhead real-subtitle targeting, terminal-slot activation at the first/last cue midpoint, existing `.segmentReorder` live frame preview and one-release commit; `TimelineInteractionCallbacks.onCommitSubtitleMoveToFrame` owns the exact final navigation to the canonical moved-subtitle start. `SharedEditorBottomMenuViews.swift` removes the retired `VideoTransportButton` hold path while preserving normal jumps | `SubtitleMoveModeCoordinatorTests`, `SubtitleFrameTrackGestureManagerTests`, `ContentViewModelDragTransactionTests`, `TrackpadShuttleAndFrameDetentTests`, `SubtitleSegmentInteractionContractTests`, `EditorInputCallbackVisibilityContractTests` and physical portrait/landscape special-button proof |
| Subtitle editing calculations | `Packages/TaptionCoreEngine/SubtitleEditing/` owns ripple, drag smoothing, snapping, frame-only trim/split/merge, body/boundary long-press promotion, silence-inclusive reorder, overwrite-sweep state, shared-seam ownership, immutable UX session/delta/commit decisions and `PackagedSubtitleEditModeDecisionPolicy` for pencil/F2 entry. `Core/Engine/Policy/SubtitleSegmentInteractionEngineAdapter.swift`, `SubtitleFrameTrackGestureManager*.swift` and `ContentViewModel+SubtitleDrag.swift` convert app models/pointers and apply document, Undo, save, haptic and rendering effects. `EditorCanvasView+SubtitleEditorEditMode.swift` consumes the packaged entry plan while retaining keyboard/responder, Pencil filtering, scene mounting and synchronous app publication. Signed-frame time drafts and project sidecars remain with their existing app/persistence owners | package session/overwrite/edit-mode tests, app adapter and input-scene tests, `SubtitleTimeEditingTests`, sidecar tests, public/binary API and engine-boundary tests |
| Subtitle proofreading | `Core/Engine/Policy/SubtitleProofreadingPolicy.swift` owns UTF-16/composed-character word selection and exact replacement; `Core/Release/Speech/SubtitleProofreadingRuntime.swift` owns deterministic and `UITextChecker` exact-range scan candidates plus capability-gated Foundation Models sentence candidates; `UI/Release/Features/SubtitleProofreading/SubtitleProofreadingScanCoordinator.swift` owns the immutable final-generated-cue snapshot, provider selection, bounded transient scan job/cache, cancellation and stale-result rejection; `SubtitleProofreadingCoordinator.swift` owns the one opened suggestion session. `SubtitleProofreadingPopupView.swift`, `SubtitleEditorRowComponents.swift`, `SubtitleMultilineTextInputView.swift` and `SubtitleEditorPanelView.swift` own exact glyph anchoring, destructive-red editor-only waves, marked-word single-tap routing and presentation. `ContentViewModel+WhisperProgressiveRecognition.swift` emits only the final non-gap immutable trigger, and `ContentViewModel+SubtitleSegmentEdit.swift` remains the single existing text mutation/Undo/save bridge. A local LLM stays unavailable until its `AI8R4M2Q7V` runtime/artifact/legal boundary is admitted | `SubtitleProofreadingPolicyTests`, `SubtitleProofreadingCoordinatorTests`, `SubtitleProofreadingScanCoordinatorTests`, `SubtitleMultilineTextInputViewTests`, final Auto Caption publication tests and subtitle popup source/layout tests |
| Video canvas editing | `VideoPlayerPanelView.swift`, `VideoPlayerPanelOverlays.swift` and `EditorCanvasView+PrimaryPanelWidgets.swift` own transient button/slider/pan/zoom drafts; `ContentViewModel+Settings.swift` owns one atomic `VideoCanvasDisplaySettings` commit per button tap or gesture release and resets to source resolution, source aspect ratio and fit in one transaction; optional before/after canvas snapshots live in `SubtitleEditHistory.swift` and decode absent fields for older history records | `SubtitleEditHistoryTests`, focused canvas interaction tests and physical iPad/iPhone aspect/fit/fill Undo proof |
| Packaged interaction/presentation policies | `Packages/TaptionCoreEngine/Interaction/` owns UI-free touch-widget behavior, timer-free gesture runtime state, circular-touch-footprint target arbitration and video-canvas snap; `/Frame/PackagedTimelineFrameXTransform.swift` owns the `PackagedTimelineFrameXTransform` frame↔content mapping; `/Presentation/` owns global-canvas and touch-widget/control-rail geometry and pure presentation state; `/Diagnostics/` and `/Speech/` own their matching policies. App compatibility wrappers are forwarding-only; app side-effect adapters own UIKit sampling/recognizers, target-frame registration, suppression clocks, runtime flags, timers/display links, AVPlayer/audio, drawing/caches, marker identity, SwiftUI publication, logging, persistence, document mutations and haptic emission | `TaptionCoreEngineTests`, circular-touch resolver performance tests, `SubtitleGlobalCanvasSnapshotTests`, `VideoCanvasCenterSnapPolicyTests`, `TimelineTrackpadSurfaceLayoutTests`, trackpad gesture tests and engine-boundary tests |
| Editor theme and design-token library | `Packages/TaptionThemeKit/` owns the append-only 36-theme color schema/RGB data, complete custom-palette payload, validation/resolution/signature plus JSON-backed primitive -> semantic -> component typography, spacing, radius, elevation, opacity, size, responsive and shared-control tokens. `EditorThemePaletteCatalog.swift` and `EditorChromePalette.swift` are rendering adapters; `EditorInterfaceUserThemeCatalog.swift` owns the bounded UUID/name/order collection, `EditorInterfaceUserSettingsStore.swift` owns atomic catalog persistence and legacy migration, `EditorInterfaceSettings.swift` carries the portable resolved snapshot plus optional ID, and `EditorThemePreviewScene.swift` owns only read-only draft presentation. Timeline/frame/gesture geometry remains with its interaction owner. Player side-rail volume and fullscreen controls resolve contrast from the upper-surface appearance, including inverse-polarity split themes | `TaptionThemeKitTests`, `TaptionDesignTokenCatalogTests`, `TaptionThemeKitBoundaryTests`, `EditorInterfaceSettingsTests`, `EditorInterfaceUserSettingsStoreTests`, `EditorThemePaletteCatalogTests`, cache-identity tests, `SubtitleBoundaryHandleVisualPolicyTests`, `VideoPlayerPanelViewportPolicyTests`, engine-import boundary tests; pending gallery geometry, preview-reuse and active-delete replacement proof` |
| Bottom menu library | `Packages/TaptionBottomMenuKit/` owns stable Home-through-Help identities, iPad/iPhone action order, selection priority, action-preparation, progress, status-message and phone-toast policies; `BottomMenuIconCatalog` owns the outline-only SF Symbol/template mapping while `SharedEditorBottomMenuViews.swift` applies the common thin symbol weight, common 0.9 glyph scale and the Auto Caption template's matching 1pt stroke. App adapters own localized copy, SwiftUI/theme rendering, selected tint/underline, popup state, diagnostics and feature execution | `TaptionBottomMenuKitTests`, `TaptionBottomMenuKitBoundaryTests`, `BottomMenuPresentationTests`, `PhoneTabBarCatalogTests`, chapter discoverability and menu-cleanup tests |
| Frozen engine binary | `Scripts/build_taption_core_engine_xcframework.sh`, `Packages/TaptionCoreEngine/API_CONTRACT.md` | public package tests, `TaptionCoreEngineBinaryConsumer.swift` typecheck, `TaptionArchitectureBoundaryTests` |
| Component dependency graph (`PL8R4M2Q7V`, Phase 0) | `ios/Scripts/build_dependency_graph_report.py` owns the read-only reconciliation of Xcode-linked products, local `Package.swift` manifests, resolved pins, binary targets and native/runtime provenance; its JSON/Markdown output is generated evidence under `ios/Reports/` and does not move source or resolve/build packages | `ios/Scripts/test_build_dependency_graph_report.py`, cycle-free graph readback, bidirectional shipping/build-test scope and inventory checks |
| Sealed waveform runtime | review sources `Packages/TaptionCoreEngine/Sources/TaptionCoreEngine/Waveform/WaveformRasterSafeWindowPolicy.swift` and `WaveformRetainedPagePlan.swift`; shipping binary and locks `Packages/TaptionCoreEngine/Binaries/TaptionWaveformRuntime*`; compatibility aliases `TaptionWaveformRuntimeCompatibility.swift`; builder `Scripts/build_taption_waveform_runtime_xcframework.sh` | `--verify-existing`, direct binary-consumer typecheck, public package tests, `TaptionWaveformRuntimeBoundaryTests`, waveform render-surface tests |
| Timeline rendering | `TimelineViewportCanvas.swift`, `TimelineTrackHostView.swift`, `TimelineScenePresentation.swift` | render-surface and viewport tests |
| Waveform/VAD presentation | `ContentViewModel+Waveform*.swift`, `Core/Engine/Waveform/`, `Packages/TaptionCoreEngine/`, `WaveformAsyncLoader.swift` | waveform/VAD owner tests and `TaptionCoreEngineTests` |
| Subtitle/clip gesture | `UX/Release/SubtitleFrameTrackGestureManager*.swift`, `SubtitleBoundary*.swift`, `NLEClipTrimStagedInteractionPolicy.swift` | gesture, boundary and clip-trim tests |
| Subtitle-segment UX contract | UI-free public kernels and overwrite state machine in `Packages/TaptionCoreEngine/SubtitleEditing/`; model/proposal conversion in `Core/Engine/Policy/SubtitleSegmentInteractionEngineAdapter.swift`; app session, retained-presentation and commit-plan adapters in `UX/Release/SubtitleSegmentInteraction/`, bridged by `SubtitleFrameTrackGestureManager*.swift` | package subtitle/public API tests, `SubtitleSegmentInteractionContractTests`, retained-surface and gesture tests |
| Clean-room edit command contract (`PIRE827B02`) | `Packages/TaptionCoreEngine/EditingCommands/TaptionEditingCommandPlanner.swift` owns revision-stamped immutable NLE snapshots, bounded command batches, zero-mutation dry-run proposals and exact change receipts by adapting the existing `NLESingleVideoTrackEngine`; app Undo/save/publication and any future transport remain separate owners | `TaptionEditingCommandPlannerTests`, package public/binary-consumer tests, app transaction parity before any integration |
| Persisted silence-segment reorder and boundary editing | frame policy `Core/Engine/Policy/SubtitleBoundary*.swift`, UIKit arbitration `UI/Release/TimelineSilenceAddTouchOverlay.swift`, live session `UX/Release/SubtitleFrameTrackGestureManager*.swift`, document bridge `UX/Release/ContentViewModel+SubtitleDrag.swift`, native frame persistence `Core/Common/Project/AISSProjectTimelineFrameSidecarStore.swift` and `UI/Release/ContentViewModel+TimelineFrameSidecars.swift` | `ContentViewModelDragTransactionTests`, `SubtitleFrameTrackGestureManagerTests`, `SubtitleTimelineRowsTests`, `SubtitleUnsavedChangeStateTests`, `AISSProjectTimelineFrameSidecarStoreTests` and physical timeline-lane proof |
| Timeline document edits | NLE algorithms `Packages/TaptionCoreEngine/NLE/`, app-model adapter `Core/Engine/NLE/`, document publication `ContentViewModel+NLE*.swift`; subtitle mutation `ContentViewModel+Subtitle*.swift` | packaged NLE, app NLE edit and subtitle mutation tests |
| Input callback visibility | owning input view/coordinator plus post-cache presentation owner | `EditorInputCallbackVisibilityContractTests`, nearest interaction test |
| Keyboard/text focus | `EditorCanvasView+Keyboard*.swift`, `EditorTextInputNavigationController.swift`, `EditorInputScenePolicy.swift` | input-scene, navigation and shortcut tests |
| Shuttle/playhead knob | `TrackpadShuttle*.swift`, `PlayheadKnobShapePolicy.swift`, `TimelinePlayheadKnobModeStore.swift` | shuttle, audio-policy and knob-shape tests |
| Avatar/emoticon packs | policy `Packages/TaptionAvatarPolicy/`; library/import/cache `Core/Common/Utilities/SpeakerAvatarPackStore.swift`; performance `Core/Common/Models/SpeakerAvatarPerformance.swift`; project transaction `Core/Common/Project/SpeakerAvatarProjectAssetStore.swift`, `TaptionFCPXMLProjectWriter.swift`; reopen/save/export/style seams `ContentViewModel+FCPXMLProjectOpen.swift`, `ContentViewModel+FCPXMLSave.swift`, `ContentViewModel+Export.swift`, `SubtitleVideoExportRenderer.swift`, `SubtitleStylePanelView.swift`; generation procedure `.agents/skills/taption-avatar-pack/` | `TaptionAvatarPolicyTests`, `TaptionAvatarPolicyBoundaryTests`, `SpeakerAvatarLibraryStoreTests`, `SpeakerAvatarPerformanceTests`, `TaptionFCPXMLProjectWriterTests`, focused FCPXML reopen/save/export/style/accessibility tests, `Scripts/test_avatar_asset_scripts.swift` |
| Avatar speech animation | immutable cue state and UI-free VAD/energy policy `Core/Common/Models/SpeakerAvatarPerformance.swift`; VAD result bridge `ContentViewModel+SpeakerAvatarPerformance.swift`, `ContentViewModel+WaveformSpeechRegionResultApplication.swift`; persistence `Core/Common/SRT/SubtitleMetadataSidecar.swift`, `Core/Common/Project/AISSProjectVADAssetStore.swift` | `SpeakerAvatarPerformanceTests`, `SubtitleMetadataSidecarTests`, `AISSProjectVADAssetStoreTests`, focused VAD-result application tests |
| Subtitle overlay presentation | `Packages/TaptionSubtitlePolicy/Sources/TaptionSubtitlePolicy/SubtitleRendering.swift` owns the immutable subtitle-style input, canonical 3840px-wide 4K/16:9 reference canvas, rounded horizontal-width scaling, text/background/speaker geometry and glyph/effect raster safety insets. App views and renderers only bridge package plans into SwiftUI, CoreText and AVFoundation. Style preview treats its visible preview width as 100%; editor player, fullscreen, subtitle-only video and burned video consume the same plan at their actual visible/output width so every supported aspect ratio preserves one authored scale and sufficient ascender/outline margins | `Packages/TaptionSubtitlePolicy/Tests/TaptionSubtitlePolicyTests/SubtitleRenderingTests.swift`, `SubtitleOverlayPresentationMetricsTests`, `VideoPlayerSubtitleExportParityTests`, subtitle export renderer tests and visual iPad/iPhone aspect-ratio proof |
| Subtitle-video export | Source package `Packages/TaptionVideoOutputKit/` owns app-independent output DTOs, ordered half-open overlay layers, frame-append plans, render-buffer bounds, source-fidelity codec/profile/bit-depth/color/rate-control resolution, thermal scheduling and the AVFoundation/Core Image/Metal/VideoToolbox hardware-only render/encode runtime. It depends only on `TaptionSubtitlePolicy` for canonical geometry. `ContentViewModel+Export*.swift` and narrow app adapters retain menus, project snapshot conversion, security-scoped URLs, localized status/errors, progress publication, Photos/share delivery and cleanup. Unsupported H.264, HEVC or HEVC-with-alpha settings fail before output creation and never use a software or export-session fallback | `TaptionVideoOutputKitTests`, package consumer/import-boundary tests, app export adapter tests, `VideoPlayerSubtitleExportParityTests`, effective-encoder/stage-timing logs and physical H.264/HEVC/alpha parity proof |
| Codec route and AV1 workflow | `Core/Codecs/MediaIngestCodecPolicy.swift` and `MediaCodecAV1OutputPolicy.swift` own capability-first import/output decisions and explicit fail-closed alternatives; `Core/Release/Media/AV1*.swift` owns bounded compatibility derivatives; `Packages/TaptionDav1d/` owns permissive AV1 decode; `Packages/TaptionWebMCodecs/` owns the single Matroska/WebM demux and future narrow AV1/Opus mux bridge. A separately admitted encoder package owns any libaom fallback. `UI/Release/Features/AV1Workflow/` owns future request/progress/error state, while `ContentViewModel+AV1Transcoding.swift` remains a composition bridge and `AV1EncodedMediaCache.swift` owns derivative persistence | `MediaIngestCodecPolicyTests`, `MediaCodecAV1OutputPolicyTests`, codec registration/route audits, permissive codec integration tests, cache tests and physical frame/color/audio readback |
| Video cut analysis | `ios/Packages/TaptionCutAnalysisKit/` owns the review source, level profiles, detector, native CLI and public API; `ios/Packages/TaptionCutAnalysisRuntime/` is the sole active sealed app binary; `ContentViewModel+ManualMediaAnalysis.swift` owns explicit sealed-runtime versus automatic-legacy routing and app composition; bounded media-open prescan remains in `ContentViewModel+MediaCutBoundaryPrescan.swift`; `ios/Scripts/build_cut_analysis_level_ladder_fixture.py` and `evaluate_cut_analysis_level_ladder.py` own fixture generation and scoring, while `evaluate_cut_analysis_app_diagnostics.py` owns app-recovery field parity and provenance validation | `TaptionCutAnalysisKitTests`, `TaptionCutAnalysisRuntimeBoundaryTests`, focused clip-analysis/prescan tests, matching script unit tests, direct binary-consumer verification, and the 63-boundary level-ladder gate |
| Auto Caption | `Packages/TaptionSpeechPolicy/` owns UI-free recording-quality, fail-closed regional STT2 selection and start-power/cut-precision policies; the popup adapters own the localized external-power confirmation before any recognition job exists. `Core/Release/Speech/` adapters and `ContentViewModel+*Recognition.swift`, `+Whisper*.swift` own model lifecycle, download, runtime and publication; `ContentViewModel+ManualMediaAnalysis.swift` consumes the run's effective precision without rewriting the stored preference or existing cut boundaries | speech runtime/model tests, `WhisperRecognitionSTT2SelectionPlannerTests`, `AutoCaptionPowerRunPolicyTests`, focused menu/run tests and physical battery/charging/unknown proof |
| Audio enhancement (`NF8R4M2Q7V`, `NR8R4M2Q7V`, P1 engine-only) | `Core/Release/AudioEnhancement/AudioEnhancementEngine.swift` owns immutable WebRTC APM engine settings, mono 16/32/48 kHz admission, bounded 10 ms processing, progress and generation/cancellation rejection; `AudioEnhancementALACDerivativeStore.swift` owns original-file checksum verification, lossless ALAC `.m4a` readback and atomic derivative publication. This P1 slice is not the future project asset/reopen owner and does not activate audio for player, waveform, VAD, STT, speaker or export. `UI/Release/Features/AudioEnhancement/`, project persistence and `ContentViewModel+AudioEnhancement.swift` remain uncreated; DeepFilterNet and Taption Clear Voice remain unadmitted | `AudioEnhancementEngineTests`, `AudioEnhancementALACDerivativeStoreTests`; pending channel-preserving runtime, project/routing/UI tests and physical audio-quality/device-resource evidence |
| Headless Studio speech runtime (`STU31RTM08`) | `Packages/TaptionSpeechServerCore/` owns UI-free server request/result/provenance contracts, canonical frame quantization and ordered VAD -> Whisper -> packaging/refinement orchestration. The concrete adapter must be an extraction of the existing Studio owners `Core/Release/Media/AudioSpeechRegionExtractor.swift`, `Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift`, `Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift`, and `Core/Release/Speech/SubtitleTimingRefinementPipeline.swift`; the macOS host owns only process/configuration and model-path wiring. `ContentViewModel+*Recognition.swift` remains the iOS composition bridge and is not imported by the package. WhisperKit, VAD, packaging, refinement, model, and provenance versions are one shared route; `FIX31ASR06` whisper.cpp remains a separate fallback and is not Studio parity | `TaptionSpeechServerCoreTests`, extracted-runtime tests, CLI preflight, one real speech fixture with SRT/provenance, model-manifest/hash verification and host `ffprobe` output |
| Raw STT recognition snapshots | The speech recognition coordinator captures immutable pre-merge STT1 and STT2 cue snapshots; the managed-project derivative writer stores them atomically beside project assets as `<sanitized-video-stem>_stt1.srt` and `<sanitized-video-stem>_stt2.srt` using recognition source times rounded to SRT milliseconds. These files are diagnostic/recovery derivatives, never editable project truth, and are removed only with their managed project | raw snapshot writer tests, progressive-recognition tests, save/reopen noncanonical-truth tests |
| Canonical Transcript state | `Core/Release/Speech/TranscriptSnapshotStore.swift` owns the immutable generation-stamped analysis/provenance snapshot and explicit replace/register/remove/clear commands; `ContentViewModel.swift`, `ContentViewModel+WaveformSpeechRegionResultApplication.swift`, `ContentViewModel+WhisperProgressiveRecognition.swift`, FCPXML open/save and close/restore files are composition and persistence bridges only. Editable source-caption truth remains separate in `NLESourceSubtitleStore` | `TranscriptSnapshotStoreTests`, `ContentViewModelTests+WhisperProgressive`, `ContentViewModelTests+WhisperMenu`, `ContentViewModelTests+FCPXMLOpen`, `ContentViewModelTests+SaveExport`, `ContentViewModelTests+CloseRestore` |
| Subtitle translation tracks | `Core/Common/SubtitleTranslation/SubtitleTranslationProposal.swift` owns provider-neutral request/proposal identity, frozen source snapshot and exact count/ID/order/style/provider/revision validation; `SubtitleTranslationTrack.swift` owns immutable source-bound accepted tracks, styles, language/provider provenance and exact cue identity; `SubtitleTranslationTrackStore.swift` owns atomic project-sidecar persistence; `SubtitleTranslationSRTExporter.swift` owns lossless multilingual SRT planning; `Core/Release/Translation/AppleSubtitleTranslationProvider.swift` and `UI/Release/Features/SubtitleTranslation/AutoCaptionTranslationCoordinator.swift` own view-hosted Apple Translation batches, language availability, progress, cancellation and stale-result rejection. `ContentViewModel+SubtitleTranslation.swift` only snapshots canonical subtitles, selects an accepted track and bridges save/open/export | `SubtitleTranslationProposalValidatorTests`, `SubtitleTranslationTrackTests`, `SubtitleTranslationTrackStoreTests`, `SubtitleTranslationSRTExporterTests`, `AutoCaptionTranslationCoordinatorTests`, `AutoCaptionMergedMenuTests` |
| Auto Caption final boundary | pure validation/50:50 integer-frame midpoint fallback/exact-cut policy `Packages/TaptionSubtitlePolicy/Sources/TaptionSubtitlePolicy/SubtitleFinalBoundaryPolicy.swift`; promoted first-party weights `Packages/TaptionSubtitlePolicy/PolicyArtifacts/subtitle_boundary_mlp_v1.json` and local Swift inference `SubtitleBoundaryMLPModel.swift`; immutable strategy adapter `Core/Release/Speech/SubtitleTimingRefinementPipeline.swift`; persisted decision/provenance `Core/Release/Speech/SpeechAnalysisProvenance.swift`; packet seam `Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift`; Whisper/Apple final assembly `ContentViewModel+WhisperRecognitionExecution.swift`, `ContentViewModel+AppleSpeechTranscriberRecognition.swift`; one publish adapter `ContentViewModel+WhisperProgressiveRecognition.swift`; offline trainer `Scripts/train_subtitle_boundary_model.py` | `SubtitleFinalBoundaryPolicyTests`, `SubtitleBoundaryMLPModelTests`, `SubtitleTimingPolicyTests`, `AppleSpeechAutoCaptionPlanTests`, `ContentViewModelTests+WhisperProgressive`, trainer script tests, speech-timeline persistence tests |
| Speaker recognition | `Core/Release/Speech/SpeakerDiarization*.swift` including engine catalog, artifact manifest and model installer; `ContentViewModel+SpeakerDiarization.swift` | `SpeakerDiarizationTests`, `SpeakerDiarizationEngineSelectionTests` |
| Monetization/Help | `Core/Common/Monetization/`, `Components/Help/`, `Language/screens/help.json` | paid-release and Help tests |
| Diagnostics/device harness | `InteractionDiagnosticsLogger.swift`, `ios/Taption/test/`, `ios/Scripts/run_*device*` own internal evidence. `TaptionExternalBugReportPackageBuilder` owns bounded forced-redaction output; `EditorSettingsPopupView` owns ephemeral consent; `BugReportMailPresenter` owns MessageUI/Bcc/MIME/result cleanup | diagnostics masking/package tests, `BugReportShareTests`, script unit tests, dry runs and separate physical Mail proof |

Resolve wildcard families with `rg --files` before choosing a file. Do not add
line numbers or per-build behavior summaries here.

## Net-new feature registration

Before implementing a new feature, register its exact UI state/coordinator,
UI-free policy/runtime, persistence adapter and focused-test owners in the table
above. Follow `FEATURE_BOUNDARIES.md`; a `ContentViewModel+<Feature>.swift` file
is an app composition bridge, not the feature's state machine, cache, job
lifecycle, algorithm or persistence owner. Do not add placeholder owner paths
until the feature is explicitly authorized.

## Timeline hot path

### Frame and presentation truth

- `Core/Engine/Frame/FrameClockSync.swift`
- `Core/Engine/Sync/PlaybackSubtitleSync.swift`
- `Core/Engine/Presentation/TimelineScenePresentation.swift`
- `Core/Engine/Presentation/TimelineSegmentSurfacePlan.swift`
- `Core/Engine/Presentation/TimelineLiveSurfacePresentationPolicy.swift`
- `UI/Release/TimelineViewportCanvas.swift`
- `UI/Release/TimelineTrackHostView.swift`
- `UI/Release/TimelineWaveformGPUScene.swift`

### Visible lanes and chrome

- `UI/Release/TimelineRulerView.swift`
- `UI/Release/WaveformPanelView.swift`
- `UI/Release/DetailedWaveformView.swift`
- `UI/Release/NLEClipStripView.swift`
- `UI/Release/VideoTimelinePanels.swift`
- `UI/Release/SegmentTimelineBlockView.swift`
- `UI/Release/SubtitleEditorPanelView.swift`
- `UI/Release/SubtitleEditorScrubTranscriptSurface.swift`

### Interaction and commits

- `UX/Release/SubtitleSegmentInteraction/`
- `UX/Release/SubtitleFrameTrackGestureManager*.swift`
- `Core/Engine/Policy/SubtitleBoundary*.swift`
- `Core/Engine/Policy/NLEClipTrimStagedInteractionPolicy.swift`
- `UX/Release/ContentViewModel+SubtitleDrag.swift`
- `UI/Release/TimelineSilenceAddTouchOverlay.swift`
- `UI/Release/ContentViewModel+TimelineFrameSidecars.swift`
- `UI/Release/ContentViewModel+SourceSubtitleStructure.swift`
- `UI/Release/ContentViewModel+SubtitleMerge.swift`
- `UI/Release/ContentViewModel+NLEClip*.swift`
- `UI/Release/ContentViewModel+NLETimeline*.swift`

`SubtitleSegmentInteraction/` owns `SubtitleSegmentUXController`, session and
presentation-delta state, commit plans, the overwrite compatibility facade and
visual constants. The package owns overwrite-sweep resolution and shared-seam
selection; the Core/Engine adapter converts those results. Its supported lifecycle is `begin -> update -> end ->
confirm/cancel`; document owners apply the resulting commit plan once. UI
renderers must not independently decide subtitle-segment opacity, dash pattern,
z-order, shared-seam ownership or overwrite targets.

Use `$taption-edit-timeline` for the full-surface synchronization and
measurement contract. The app-wide publication order is defined in
`docs/product_behavior/EDITOR_INPUT_CALLBACK_VISIBILITY.md`.

## Project persistence

- Canonical project writer:
  `Core/Common/Project/TaptionFCPXMLProjectWriter.swift`
- Managed-project listing:
  `Core/Common/Project/LocalAISSProjectStore.swift`
- Imported AISS final-track save:
  `Core/Common/Project/AISSProjectFinalTrackSaver.swift`
- Runtime media registry/recovery:
  `ContentViewModel+NLERuntimeMedia*.swift`,
  `ContentViewModel+NLELocalSourceRecovery.swift`,
  `ContentViewModel+NLEPhotoLibraryRuntimeRecovery.swift`
- Home poster:
  `HomeProjectPosterStore.swift`, `ContentViewModel+HomePosterCapture.swift`
- Chapter export:
  `ChapterNavigationList.swift`, `YouTubeChapterExport.swift`,
  `ContentViewModel+ChapterExport.swift`

## Speech and AI

- UI-free recording-quality policy:
  `Packages/TaptionSpeechPolicy/`; app adapter:
  `Core/Release/Speech/VoiceInputRecordingQualityPolicy.swift`
- Apple Speech plan/runtime:
  `AppleSpeechAutoCaptionPlan.swift`,
  `AppleSpeechTranscriberRecognitionRuntime.swift`
- Whisper model lifecycle:
  `Whisper/WhisperRecognitionModelCatalogStore.swift`
- Recognition execution:
  `ContentViewModel+AppleSpeechTranscriberRecognition.swift`,
  `ContentViewModel+WhisperRecognitionExecution.swift`,
  `ContentViewModel+WhisperMenuRecognition.swift`
- VAD/audio preprocessing:
  `AudioSpeechRegionExtractor.swift`,
  `WebRTCAPMNoiseSuppressor.swift`,
  `Speech/ThirdParty/libfvad/`
- Speaker diarization:
  `SpeakerDiarization.swift`,
  `SpeakerDiarizationAudioExtractor.swift`,
  `SpeakerDiarizationSubtitleAssembler.swift`

Use `$taption-speech-ai` for current policy matrices, legal provenance and
runtime-quality gates.

## Focused test index

| Topic | Test owners |
|---|---|
| Baseline subtitle UX | `SubtitleBoundaryArrowLayoutPolicyTests`, `SubtitleBoundaryHandleVisualPolicyTests`, `SubtitleTrackSnapGuideFramePolicyTests` |
| Protected subtitle-segment UX | `SubtitleSegmentInteractionContractTests`, `TimelineSegmentSurfaceHostTests`, `SubtitleFrameTrackGestureManagerTests` |
| Playback | `PlaybackRefreshClockTests`, `PlaybackPerformanceMonitorTests`, `PlaybackSubtitleSyncTests`, `VideoPlaybackUXControllerTests` |
| Render surface | `TimelineViewportLayoutTests`, `TimelineRenderSpineTests`, `WaveformRetainedRenderWindowPolicyTests`, `NLEClipStripTimelineLayoutTests` |
| Gesture/edit | `SubtitleFrameTrackGestureManagerTests`, `NLEClipTrimStagedInteractionPolicyTests`, `TimelineTrackpadGesturePolicyTests`, `SubtitleTimelineRowsTests` |
| Input callback visibility | `EditorInputCallbackVisibilityContractTests` plus the nearest gesture/action owner test |
| Keyboard/focus | `EditorInputScenePolicyTests`, `EditorTextInputNavigationControllerTests`, `KeyboardShortcutCatalogTests`, `SubtitleEditHistoryFocusResolverTests` |
| Export/codec | `BurnedSubtitleVideoEncodingPolicyTests`, `FinalCutProjectExportTests`, `VideoPlaybackCodecRegistrationTests` |
| Auto Caption | tests under `ios/TaptionTests/Core/Speech/` plus `BottomMenuPresentationTests` |
| Device interaction | exact selectors under `ios/TaptionUITests/` and the current release note |

Test commands, destinations, xcresult counting and verdict rules live in
`$taption-validate-change`; do not duplicate them here.

## Maintenance

Update this map only when an owner boundary, primary entry path or focused-test
route changes. Current implementation details are source truth and should not
be narrated here.
