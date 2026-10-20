# CODEMAP

Use this file only to find the nearest source owner and focused tests. Product
behavior belongs in `docs/product_behavior/`; procedures belong in repository
skills. Confirm every path or symbol with `rg` before editing.

## Word correction notes (`COR004F310`)

`Core/Common/SubtitleLearning/WordCorrectionLearningPolicy.swift` owns strict
word admission/alignment and original recognition identities.
`UI/Release/SubtitleLearning/WordCorrectionLearningCoordinator.swift` owns edit
drafts/review, `CorrectionSuggestionPersistence` owns evidence, and
`WordCorrectionNoteStore` owns concurrent note mutations. Native original assets
belong to `FinalierProjectStore`; queue settings freeze note/preference.
`WordCorrectionNoteEditorViewModel.applicationNote` captures the visible draft
for explicit re-apply, passed through the Settings/Canvas callbacks to the
existing revision-gated applier without saving the note.
Focused suites: `WordCorrectionLearningPolicyTests`,
`WordCorrectionLearningCoordinatorTests`, `WordCorrectionAppleReviewRuntimeTests`,
`WordCorrectionRecognitionBaselinePersistenceTests`,
`BatchCaptionQueueWorkerConfigurationTests` and `AISettingsContractTests`.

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
| Shared file integrity and queue policies (`RFL015T499`) | `TaptionFileSupportKit` owns fresh file-change stamps, stable streaming proofs, stamp-validated proof memoization, contained paths, bounded reads and deterministic checkpoint digests. App queue stores keep authorization/publication. `TaptionCoreEngine` owns portable queue phases, recovery/retry/elapsed and export progress policies; app adapters retain settings, localized labels and async lifecycle | package file-policy/queue-policy tests; waveform cache, output preparation, collection export, queue store/coordinator tests |
| User-visible copy | `Language/screens/*.json`, `build_localization.py`, `AppUILocalization.swift` | localization check, `AppUIStringsTests` |
| Collection cut output selection/runtime | `CollectionCutExportCoordinator.swift`, `BatchCaptionQueueProcessingAdapter.prepareCutExport`, `BatchCaptionQueueEnvironment.swift`; behavior: [`boundaries/batch-queue.md`](boundaries/batch-queue.md) “Batch Caption Queue boundary” (collection cut export) | `CollectionCutExportCoordinatorTests`, `BatchCaptionCollectionStoreTests/cutInputSnapshotIsIndependentOfLaterEditorSave()`, `SmartCutVideoExporterTests`; actual 21-source output and physical UI gates remain separate |
| Saved video collection and selected reanalysis (`COL003I303`) | `TaptionProjectFormatKit/TaptionCollectionManifest.swift` owns portable values; `BatchCaptionCollectionStore.swift` owns external parent/child publication, relative paths and recovery; queue coordinator/store/processing adapter own selection, immutable edited input and execution; `BatchCaptionQueueOriginalMediaResolver.swift` and `SmartCutOriginalSourceAdapter.swift` own validated original substitution | package `collectionManifest` tests, `BatchCaptionCollectionStoreTests`, `BatchCaptionQueueCoordinatorTests`, `BatchCaptionQueueOriginalMediaResolverTests`, `ContentViewModelTests/editedQueueSingleTrimUsesCompositionRecognitionSource()`; actual 21-source and combined-output proof remain separate |
| Batch Caption Queue (`QUE930F258`) | `Core/Release/BatchCaptionQueue/`, `UI/Release/Features/BatchCaptionQueue/`, `Core/Engine/Policy/BatchCaptionQueueProgressEngineAdapter.swift`, `Packages/TaptionCoreEngine/.../Presentation/BatchCaptionQueuePanelLayout.swift`, `UI/Common/TaptionSpecialControlChrome.swift`; behavior: [`boundaries/batch-queue.md`](boundaries/batch-queue.md) | `BatchCaptionQueue*Tests` (coordinator, store, generation snapshot, source resolver, output name planner, worker configuration, panel layout, media formatting), package `BatchCaptionQueueProgressSummaryTests`, `TaptionPairedOutputNamePlannerTests`, `AutoCaptionCombinedQueuePipelineTests`, `CameraProxyVideoAssetTests`; `BatchCaptionQueueUITests` uses the actual iPad Downloads folder or its preserved draft; complete processing/output and iPhone behavior need separate proof |
| Reproducible Xcode Cloud pre-build | `ios/ci_scripts/ci_pre_xcodebuild.sh`, `ios/Scripts/build_localization.py`, `ios/Scripts/validate_documentation.py` | `ios/Scripts/test_ci_pre_xcodebuild.py`, `ios/Scripts/test_build_localization.py` |
| Media open/import | `ContentViewModel+Media*.swift`, `+Import.swift`, `+LoadedMediaSession.swift` | `ContentViewModelTests+Import`, media-open tests |
| Project open/save | `Packages/TaptionProjectFormatKit/` (`TaptionProjectFormatKit`, `TaptionFinalierPackageIO`), `Core/Common/Project/FinalierProject*.swift`, `ContentViewModel+FCPXMLSave.swift`, `+FCPXMLProjectOpen.swift`, `+TimelineFrameSidecars.swift`, `+RecentProjectOpen.swift`, `+FinalierMediaRelink.swift`, `UI/Release/Features/FinalierMedia/`; behavior: [`boundaries/project-storage.md`](boundaries/project-storage.md) “FINALiER project package” | `TaptionProjectFormatKitTests`, `FinalierProjectStoreTests`, `FinalierMediaRelinkTests`, `LocalAISSProjectStoreRenameDuplicateTests`, `ContentViewModelTests+Import`, `ContentViewModelTests+SaveExport`, `ContentViewModelTests+FCPXMLOpen`, `LocalAISSProjectStoreTests` |
| Canonical black/silent timeline filler | `Core/Common/Project/TaptionTimelineFiller.swift` owns stable source-less leading/trailing filler clips and the frame-native extension plan. `ContentViewModel+SubtitleSegmentEdit.swift` coordinates one preview/apply result; `NLEMultisourceCompositionBuilder.swift` materializes black video and silent audio without a fabricated media URL or transition; `FinalierProjectStore.swift`, timeline frame sidecars and `SubtitleAutosaveBackupStore.swift` persist the dedicated state; `SubtitleEditHistory.swift` restores filler and translated timeline anchors in the same edit entry | `TaptionTimelineFillerTests`, `ContentViewModelTests+Edit`, `NLEMultisourceCompositionBuilderTests`, `FinalierProjectStoreTests`, frame-sidecar and autosave round-trip tests |
| Factory and project settings | `Resources/FactoryDefaults.json` is the immutable factory contract and `Core/Common/Utilities/FactoryDefaults.swift` is its fail-closed decoder; existing settings stores own recent/My Defaults precedence, while `TaptionProjectUserSettingsAsset` owns the versioned complete per-project snapshot and migration. `ContentViewModel+Settings.swift` and `+FCPXMLProjectApply.swift` are publication bridges only | `FactoryDefaultsTests`, `FinalierProjectStoreTests`, focused settings/open tests and bundled-resource readback |
| Project browser edit metadata and group/individual catalog | `Core/Common/Project/LocalAISSProjectStore.swift`, `RecentProjectStore.swift`, `BatchCaptionCollectionStore.swift`, `BatchCaptionQueueEditorSession` (processing adapter), `SharedEditorHomeViews.swift`; ContentViewModel save/open/catalog properties are bridges; behavior: [`boundaries/editor-ui.md`](boundaries/editor-ui.md) “Project-browser edit boundary”, [`boundaries/batch-queue.md`](boundaries/batch-queue.md) | `LocalAISSProjectStoreTests`, `LocalAISSProjectStoreRenameDuplicateTests`, `RecentProjectStoreTests`, `BatchCaptionCollectionStoreTests`, project-browser source tests and physical save/reopen proof |
| Caption queue output defaults and project-folder admission | `BatchCaptionQueueOutputDestinations.swift` owns managed-project SRT destinations and preserves legacy paired-name metadata; item SRT receipts and the processing adapter own caption-only delivery, while footer output coordinators own explicit video encoding/delivery; queue coordinator owns confirmation before creating a missing managed project folder | `BatchCaptionQueueOutputDestinationsTests`, coordinator `missingProjectFolderRequiresConfirmationBeforeRunning()`, `confirmedProjectFolderStartsOnlySelectedItem()`, `stopRejectsLateProjectFolderConfirmation()`, `existingProjectFolderStartsWithoutPrompt()`; physical source/output bytes remain separate |
| Temporary/cache storage routing | `Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift` owns the owner inventory, idle-only legacy reset marker, active-file exclusion, compression classification and shared 2 GiB LRU policy; `Core/Common/Diagnostics/TaptionGzip.swift` owns bounded checksum-verified gzip and atomic publication; `Core/Common/Project/SubtitleAutosaveBackupStore.swift` owns compressed recovery generations; `Core/Release/Media/WaveformDiskCacheStorage.swift`, `AV1EncodedMediaCache.swift`, `VideoPreviewProxyCache.swift` and `NLESeekOptimizedPreview.swift` remain their cache data owners and use the shared policy | `TaptionTemporaryWorkspaceTests`, `SubtitleAutosaveBackupStoreTests`, `AV1EncodedMediaCacheTests`, `VideoPreviewProxyCacheTests`, waveform disk-cache tests and gzip tests |
| Playback clock | `Core/Engine/Frame/PlaybackRefreshClock.swift` adapter, `Packages/TaptionCoreEngine/Playback/`, `VideoPlaybackUXController.swift`, `ContentViewModel+Playback*.swift` | `PlaybackRefreshClockTests`, `VideoPlaybackUXControllerTests`, `TaptionCoreEngineTests` |
| Frame/index/input/cache kernels | `Core/Engine/Frame/` and `Core/Engine/Policy/` app adapters, including the `SubtitleCueFrameSchedule.swift` value adapter; `Core/Engine/Presentation/SubtitleTimelineStaticSurfaceCarryOver.swift` adapter/store; `Packages/TaptionCoreEngine/Frame/` owns frame quantization, half-open subtitle cue scheduling and frame-to-X transforms; `Packages/TaptionCoreEngine/Performance/` owns shared budget/allocation policies | frame quantizer, cue frame schedule, interval index, interaction budget, cache allocation, static-surface carry-over and `TaptionCoreEngineTests` |
| NLE frame/index/edit library | `Packages/TaptionCoreEngine/NLE/` owns UI-free clip values, immutable index and single-video-track trim/split/move/delete; `Core/Engine/NLE/` owns app-model conversion; `NLESingleVideoTrackEditor.swift` and `NLEMulticlipTimelinePlanner.SyncedClipIndex` are compatibility seams | `NLESingleVideoTrackEngineTests`, `NLESingleVideoTrackEditorTests`, `NLEMulticlipTimelinePlannerTests`, public/binary API contract tests and release performance lane |
| Clip transitions | `Packages/TaptionCoreEngine/NLE/` (incl. `NLETransitionVideoFramePlan.swift`), `Core/Engine/NLE/NLEClipTransition*.swift`, `Core/Release/Media/NLEMultisourceTransitionRenderPlan.swift`, `NLETransitionVideoCompositor.swift`, `NLEMultisourceCompositionBuilder.swift`, `UI/Release/Features/ClipTransition/`, `ContentViewModel+NLEClipTransition.swift`, `Core/Release/Export/NLEClipTransitionFCPXMLCodec.swift`; behavior: [`boundaries/editor-timeline.md`](boundaries/editor-timeline.md) “Clip transition boundary” | `NLEClipTransition*Tests`, `NLETransitionVideoFramePlanTests`, `NLETransitionVideoCompositorFrameTests`, `ClipTransitionEditorTests`, `NLEClipStripTimelineLayoutTests`, `NLEMultisourceCompositionBuilderTests`, `FinalierProjectStoreTests`, `FinalCutProjectTransitionExportTests`, public/binary API and effect-dispatch tests, then physical preview/trim/reorder proof |
| Clip Edit touch-widget mode | `Packages/TaptionCoreEngine/NLE/NLEClipEditSessionPolicy.swift`, `NLEClipEditProjectionCache.swift`, `NLEClipReorderModePolicy.swift`; `Core/Engine/NLE/NLEClipReorderModeEngineAdapter.swift`, `Core/Common/Project/NLESubtitleTrimSync.swift`, `AISSProjectNLEClipEditCacheStore.swift`; `UI/Release/Features/ClipReorderMode/`, `ContentViewModel+NLEClipReorderMode.swift` (immediate deletion: `+NLEClipDeletion.swift`); behavior: [`boundaries/editor-timeline.md`](boundaries/editor-timeline.md) “Clip Edit touch-widget mode boundary” | `NLEClipEditSessionPolicyTests`, `NLEClipReorderModePolicyTests`, `AISSProjectNLEClipEditCacheStoreTests`, `ClipReorderModeCoordinatorTests`, focused ContentViewModel Clip Edit transaction tests, production 240 Hz input/display benchmark, layout/input-callback tests and Simulator plus physical portrait/landscape touch proof |
| AI Settings and translation model actions | `Core/Release/AI/AIProviderCapabilityRegistry.swift` owns provider/capability truth; `Packages/TaptionSpeechRuntimeKit/LocalLLM/` owns approved local-model metadata, install integrity, MLX lifecycle and resource policy; `Core/Release/AI/LocalLLMTranslationRuntime.swift` converts subtitle requests/results only; `UI/Release/Features/AISettings/` owns presentation and model actions. Credentials and automatic remote network transport remain unadmitted | `TaptionSpeechRuntimeKitTests`, `AISettingsContractTests`, `AITranslationPresentationTests`, local-Qwen adapter tests; physical Settings, download/delete and VoiceOver remain device gates |
| Subtitle Learning and local trainer (`AL8R4M2Q7V`) | Owner files and behavior: [`boundaries/speech-analysis.md`](boundaries/speech-analysis.md) “Subtitle Learning and local training boundary” | `TaptionSubtitleLearningKitTests`, `tools/subtitle_learning_trainer/tests/test_pipeline.py`, app adapter tests and separate iPad Settings/device/runtime evidence; no iPad LLM training or external backend is implied |
| Subtitle special-button move mode | `UI/Release/Features/SubtitleMoveMode/SubtitleMoveModeCoordinator.swift`, `UX/Release/SubtitleFrameTrackGestureManager+Move.swift`, `TrackpadSpecialTouchAreaView.swift`, `VideoTimelinePanels.swift`, `TimelineLandscapeEditingFrameControls.swift`; behavior: [`boundaries/editor-timeline.md`](boundaries/editor-timeline.md) “Subtitle move-mode boundary” | `SubtitleMoveModeCoordinatorTests`, `SubtitleFrameTrackGestureManagerTests`, `ContentViewModelDragTransactionTests`, `TrackpadShuttleAndFrameDetentTests`, `SubtitleSegmentInteractionContractTests`, `EditorInputCallbackVisibilityContractTests` and physical portrait/landscape special-button proof |
| Subtitle editing calculations | `Packages/TaptionCoreEngine/SubtitleEditing/` (incl. `PackagedSubtitleEditModeDecisionPolicy`); app adapters `Core/Engine/Policy/SubtitleSegmentInteractionEngineAdapter.swift`, `SubtitleFrameTrackGestureManager*.swift`, `ContentViewModel+SubtitleDrag.swift`, `UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift`; behavior: [`boundaries/export-video.md`](boundaries/export-video.md) “Editing package extraction boundary”, [`boundaries/editor-timeline.md`](boundaries/editor-timeline.md) “Persisted silence-segment editing boundary” | package session/overwrite/edit-mode tests, app adapter and input-scene tests, `SubtitleTimeEditingTests`, sidecar tests, public/binary API and engine-boundary tests |
| Subtitle proofreading | `Core/Engine/Policy/SubtitleProofreadingPolicy.swift`, `Core/Release/Speech/SubtitleProofreadingRuntime.swift`, `UI/Release/Features/SubtitleProofreading/`, `SubtitleProofreadingPopupView.swift`, `SubtitleEditorRowComponents.swift`, `SubtitleMultilineTextInputView.swift`, `SubtitleEditorPanelView.swift`; `ContentViewModel+SubtitleSegmentEdit.swift` is the text mutation/Undo/save bridge; behavior: [`boundaries/editor-ui.md`](boundaries/editor-ui.md) “Subtitle proofreading boundary” | `SubtitleProofreadingPolicyTests`, `SubtitleProofreadingCoordinatorTests`, `SubtitleProofreadingScanCoordinatorTests`, `SubtitleMultilineTextInputViewTests`, final Auto Caption publication tests and subtitle popup source/layout tests |
| Video canvas editing | Owner files and behavior: [`boundaries/editor-timeline.md`](boundaries/editor-timeline.md) “Video-canvas draft and Undo boundary” | `SubtitleEditHistoryTests`, focused canvas interaction tests and physical iPad/iPhone aspect/fit/fill Undo proof |
| Packaged interaction/presentation policies | `Packages/TaptionCoreEngine/Interaction/`, `/Frame/PackagedTimelineFrameXTransform.swift`, `/Presentation/`, `/Diagnostics/`, `/Speech/`; app wrappers forward only; behavior: [`boundaries/editor-timeline.md`](boundaries/editor-timeline.md) “Circular editor touch arbitration boundary”, “Touch-widget trackpad behavior boundary” | `TaptionCoreEngineTests`, circular-touch resolver performance tests, `SubtitleGlobalCanvasSnapshotTests`, `VideoCanvasCenterSnapPolicyTests`, `TimelineTrackpadSurfaceLayoutTests`, trackpad gesture tests and engine-boundary tests |
| Editor theme and design-token library | `Packages/TaptionThemeKit/` (incl. `TaptionSettingsComponentTokens.swift`, `EditorThemeContrastPolicy.swift`), `EditorTheme*.swift`, `EditorChromePalette.swift`, `EditorInterfaceUserThemeCatalog.swift`, `EditorInterfaceUserSettingsStore.swift`, `EditorInterfaceSettings.swift`, `ios/Scripts/audit_theme_contrast.py`; behavior: [`boundaries/editor-ui.md`](boundaries/editor-ui.md) “Editor theme boundary” | `TaptionThemeKit*Tests`, `TaptionDesignTokenCatalogTests`, `EditorThemeContrastPolicyTests`, `EditorChromePaletteWCAGContrastTests`, `Scripts/test_audit_theme_contrast.py`, `EditorThemePaletteCatalogTests`, `EditorInterfaceSettingsTests`, `EditorInterfaceUserSettingsStoreTests`, `MenuStyleConsistencyTests`, `PopupViewportPolicyTests`, cache-identity and engine-import boundary tests; gallery/preview/active-delete proof remains separate |
| iPhone portrait editor layout (`IPHN019A1`) | `UX/Common/Orientation/Portrait/EditorWidgetLayout+PadPortrait.swift`, `UX/Release/PhonePortraitTimelinePresentation.swift`, `Phone*Store.swift`, `UI/Release/Phone/`, `SharedEditorBottomMenuViews.swift`, `EditorCanvasView+Widgets.swift`, `+MainMenuWidgets.swift`, `VideoTimelinePanels.swift`, `UI/Common/TaptionPhoneSheet.swift`, `TaptionLaunchSplashView.swift`; behavior: [`boundaries/editor-ui.md`](boundaries/editor-ui.md) “iPhone portrait editor state boundary” | `EditorWidgetLayoutTests`, `PhoneTransportPillLayoutTests`, `PhoneTabBarCatalogTests`, `BottomMenuPresentationTests`, `SubtitleEditorPanelLayoutMetricsTests`, `TrackpadSpecialTouchAreaViewTests`, `TimelineTrackpadSurfaceLayoutTests`, `ProjectMenuPopupPlacementTests`; simulator iPhone 17 screens in `ios/Reports/IPHN019A1/`; physical iPhone proof is a separate gate |
| Bottom menu library | `Packages/TaptionBottomMenuKit/` owns stable Home-through-Help identities, iPad/iPhone action order, selection priority, action-preparation, progress, status-message and phone-toast policies; `BottomMenuIconCatalog` owns the outline-only SF Symbol/template mapping while `SharedEditorBottomMenuViews.swift` applies the common thin symbol weight, common 0.9 glyph scale and the Auto Caption template's matching 1pt stroke. App adapters own localized copy, SwiftUI/theme rendering, selected tint/underline, popup state, diagnostics and feature execution | `TaptionBottomMenuKitTests`, `TaptionBottomMenuKitBoundaryTests`, `BottomMenuPresentationTests`, `PhoneTabBarCatalogTests`, chapter discoverability and menu-cleanup tests |
| Project and queue operation tracing (`PRJ014Y466`) | `Core/Common/Diagnostics/ProjectOperationTrace.swift` owns transient operation IDs, stage outcomes and bounded error chains; project-browser confirmation/model deletion and queue coordinator/store/collection store retain their existing mutation ownership | `ProjectOperationTraceTests`, deletion/import/folder-choice cases in `BatchCaptionCollectionStoreTests`, `BatchCaptionQueueCoordinatorTests` and `ContentViewModelTests`; `ProjectBrowserDeletionUITests/testGroupDeletionCancelThenConfirmRetainsItsTarget` uses an isolated simulator group and exercises close, cancel and confirm |
| Auto Caption settings save (`SET014A468`) | `WaveformVADRunPopupView.swift` owns the transient comparison baseline; `AutoCaptionMenuSettingsSnapshot.swift` builds field changes; `ContentViewModel+Settings.swift` saves app-wide recognition model order/full-comparison defaults after successful Save; `ContentViewModel.init` hydrates and normalizes those defaults for the global runtime menu state, while queue workers remain isolated; `AutoCaptionSettingsStore.swift` preserves translation choices without generated tracks; `ContentViewModel+LoadedMediaSession.swift` uses saved gates for new media | Save/relaunch/failure and model-selection hydration cases in `AutoCaptionMergedMenuTests`, `AutoCaptionSettingsUITests/testSaveRestoresAfterReopenAndRelaunchAndReportsChanges()`, `testSystemLoudnessUsesCommonControls()` |
| App popup menu cards (`MNU014S460`) | `UI/Common/TaptionPopupMenu.swift` owns shared title/close/scrim/command chrome, context-menu triggers and transient bounded placement; existing menu callers retain action and selection ownership, including the Luma prompt in `ContentView.swift` | `PopupMenuLayoutTests`, `MenuStyleConsistencyTests`, `SubtitleStyleFooterButtonContractTests`, `SubtitleEditorSurfaceTrailingLaneParityTests`; `BatchCaptionQueueUITests/testQueueMultiSelectStartsWithSRTFolderAndCancelsBeforeProcessing` covers current output preflight; `testHomeContextCardPreservesShortTapAndRemovesOnlyChosenFixtureEntry` covers context-menu input |
| Frozen engine binary | `Scripts/build_taption_core_engine_xcframework.sh`, `Packages/TaptionCoreEngine/API_CONTRACT.md` | public package tests, `TaptionCoreEngineBinaryConsumer.swift` typecheck, `TaptionArchitectureBoundaryTests` |
| Component dependency graph and Detailed Version catalog (`PL8R4M2Q7V`, `RF4L8P2K7M`) | `ios/Scripts/build_dependency_graph_report.py` owns read-only Xcode/SwiftPM/runtime reconciliation. `ios/Scripts/build_dependency_version_catalog.py` generates the immutable `Resources/DependencyVersions.json` consumed by Help; there is no runtime `TaptionDependencyCatalogKit` or duplicate registry API. Reports belong under `ios/Reports/` and neither script resolves packages, builds targets nor mutates runtime source | both script unit suites, deterministic inventory/catalog checks, cycle-free shipping/build-test graph and generated-resource readback |
| Sealed waveform runtime | review sources `Packages/TaptionCoreEngine/Sources/TaptionCoreEngine/Waveform/WaveformRasterSafeWindowPolicy.swift` and `WaveformRetainedPagePlan.swift`; shipping binary and locks `Packages/TaptionCoreEngine/Binaries/TaptionWaveformRuntime*`; compatibility aliases `TaptionWaveformRuntimeCompatibility.swift`; builder `Scripts/build_taption_waveform_runtime_xcframework.sh` | `--verify-existing`, direct binary-consumer typecheck, public package tests, `TaptionWaveformRuntimeBoundaryTests`, waveform render-surface tests |
| Timeline rendering | `TimelineViewportCanvas.swift` composes lanes; `TimelinePinchSurfaceCoordinator.swift`, `TimelineRetainedContentHost.swift`, `TimelineRetainedLaneFrameSyncLedger.swift`, `TimelineSegmentSurfaceHostView.swift` (its retained per-segment node and density strip live in `TimelineSegmentSurfaceHostUIView+SegmentNode.swift` and `+DensityStripNode.swift`), `TimelineClipSurfaceHostView.swift` and `TimelineTrackHostView.swift` separately own pinch coordination, retained hosting, frame-sync evidence, subtitle/gap layers, clip layers and the playhead. `SubtitleFrameTrackSupport.swift`, `SubtitleFrameTrackView+Interaction.swift` and `SubtitleFrameTrackView.swift` separate cache/policy values, interaction assembly and view rendering without changing frame truth | render-surface, viewport, subtitle-track interaction and cache tests |
| Waveform/VAD presentation | `ContentViewModel+Waveform*.swift`, `Core/Engine/Waveform/`, `Packages/TaptionCoreEngine/`, `WaveformAsyncLoader.swift`; `DetailedWaveformView.swift` owns cached column paths and the retained Clip Edit waveform API, mounted by `TimelineViewportCanvas.swift`; `SubtitleTimelineCommittedPresentation.swift` owns its exact source/destination frame map and synchronous fanout. Production session activation remains gated in `docs/planning_queue/ACTION_ITEMS.md` | waveform/VAD owner tests, `TimelineWaveformGPUScenePresentationTests` and `TaptionCoreEngineTests` |
| Subtitle/clip gesture | `UX/Release/SubtitleFrameTrackGestureManager*.swift`, `SubtitleBoundary*.swift`, `NLEClipTrimStagedInteractionPolicy.swift` | gesture, boundary and clip-trim tests |
| Subtitle-segment UX contract | UI-free public kernels and overwrite state machine in `Packages/TaptionCoreEngine/SubtitleEditing/`; model/proposal conversion in `Core/Engine/Policy/SubtitleSegmentInteractionEngineAdapter.swift`; app session, retained-presentation and commit-plan adapters in `UX/Release/SubtitleSegmentInteraction/`, bridged by `SubtitleFrameTrackGestureManager*.swift` | package subtitle/public API tests, `SubtitleSegmentInteractionContractTests`, retained-surface and gesture tests |
| Clean-room edit command contract (`PIRE827B02`) | `Packages/TaptionCoreEngine/EditingCommands/` owns revision-stamped immutable NLE snapshots, bounded dry-run proposals, exact receipts, revision-bound local capture plans and a bounded Codable transport envelope; `ContentViewModel+NLECommandPlanner.swift` owns the one-shot app publication through existing subtitle remap, Undo, autosave and player rebuild seams; `NLESingleVideoTrackEngineAdapter.swift` restores source metadata for multi-cut batches | `TaptionEditingCommandPlannerTests`, package public/binary-consumer tests, app build and physical save/reopen/export parity |
| Persisted silence-segment reorder and boundary editing | frame policy `Core/Engine/Policy/SubtitleBoundary*.swift`, UIKit arbitration `UI/Release/TimelineSilenceAddTouchOverlay.swift`, live session `UX/Release/SubtitleFrameTrackGestureManager*.swift`, document bridge `UX/Release/ContentViewModel+SubtitleDrag.swift`, native frame persistence `Core/Common/Project/AISSProjectTimelineFrameSidecarStore.swift` and `UI/Release/ContentViewModel+TimelineFrameSidecars.swift` | `ContentViewModelDragTransactionTests`, `SubtitleFrameTrackGestureManagerTests`, `SubtitleTimelineRowsTests`, `SubtitleUnsavedChangeStateTests`, `AISSProjectTimelineFrameSidecarStoreTests` and physical timeline-lane proof |
| Timeline document edits | NLE algorithms `Packages/TaptionCoreEngine/NLE/`, app-model adapter `Core/Engine/NLE/`, document publication `ContentViewModel+NLE*.swift`; subtitle mutation `ContentViewModel+Subtitle*.swift` | packaged NLE, app NLE edit and subtitle mutation tests |
| Input callback visibility | owning input view/coordinator plus post-cache presentation owner | `EditorInputCallbackVisibilityContractTests`, nearest interaction test |
| Keyboard/text focus | `EditorCanvasView+Keyboard*.swift`, `EditorTextInputNavigationController.swift`, `EditorInputScenePolicy.swift` | input-scene, navigation and shortcut tests |
| App-wide keyboard remapping (`FCK012B414`) | `KeyboardShortcutCatalog.swift` owns action IDs, validation and Help/HUD projection; `EditorInterfaceUserSettingsStore.swift` owns versioned overrides; `GlobalKeyboardShortcutView.swift` and `SubtitleMultilineUITextView.swift` dispatch to existing editor actions; `KeyboardShortcutsHelpView.swift` owns capture/reset | `KeyboardShortcutCatalogTests`, `GlobalKeyboardShortcutResponderTests`, `SubtitleMultilineTextInputViewTests`, `EditorInterfaceUserSettingsStoreTests`, iPad/iPhone simulator and separate physical-keyboard proof |
| External SRT decoding (`FCK012A413`) | `Core/Common/SRT/SRTDocumentPreview.swift` owns bounded coordinated bytes and SRT-only encoding selection; `ContentViewModel+Import.swift` validates all cues and sidecar before project mutation | `SRTDocumentPreviewTests`, `ContentViewModelTests+Import`, simulator and separate Files/provider proof |
| Shuttle/playhead knob | `TrackpadShuttle*.swift`, `PlayheadKnobShapePolicy.swift`, `TimelinePlayheadKnobModeStore.swift` | shuttle, audio-policy and knob-shape tests |
| Avatar/emoticon packs | policy `Packages/TaptionAvatarPolicy/`; library/import/cache `Core/Common/Utilities/SpeakerAvatarPackStore.swift`; performance `Core/Common/Models/SpeakerAvatarPerformance.swift`; project transaction `Core/Common/Project/SpeakerAvatarProjectAssetStore.swift`, `FinalierProjectStore.swift`; reopen/save/export/style seams `ContentViewModel+FCPXMLProjectOpen.swift`, `ContentViewModel+FCPXMLSave.swift`, `ContentViewModel+Export.swift`, `SubtitleVideoExportRenderer.swift`, `SubtitleStylePanelView.swift`; generation procedure `.agents/skills/taption-avatar-pack/` | `TaptionAvatarPolicyTests`, `TaptionAvatarPolicyBoundaryTests`, `SpeakerAvatarLibraryStoreTests`, `SpeakerAvatarPerformanceTests`, `FinalierProjectStoreTests`, focused FCPXML reopen/save/export/style/accessibility tests, `Scripts/test_avatar_asset_scripts.swift` |
| Avatar speech animation | immutable cue state and UI-free VAD/energy policy `Core/Common/Models/SpeakerAvatarPerformance.swift`; VAD result bridge `ContentViewModel+SpeakerAvatarPerformance.swift`, `ContentViewModel+WaveformSpeechRegionResultApplication.swift`; persistence `Core/Common/SRT/SubtitleMetadataSidecar.swift`, `Core/Common/Project/AISSProjectVADAssetStore.swift` | `SpeakerAvatarPerformanceTests`, `SubtitleMetadataSidecarTests`, `AISSProjectVADAssetStoreTests`, focused VAD-result application tests |
| Subtitle overlay presentation | `Packages/TaptionSubtitlePolicy/Sources/TaptionSubtitlePolicy/SubtitleRendering.swift`; app views and renderers bridge the package plan; behavior: [`boundaries/export-video.md`](boundaries/export-video.md) “Unified subtitle rendering boundary”, “Subtitle overlay presentation boundary” | `Packages/TaptionSubtitlePolicy/Tests/TaptionSubtitlePolicyTests/SubtitleRenderingTests.swift`, `SubtitleOverlayPresentationMetricsTests`, `VideoPlayerSubtitleExportParityTests`, subtitle export renderer tests and visual iPad/iPhone aspect-ratio proof |
| Subtitle-video export | `Packages/TaptionVideoOutputKit/`, `ContentViewModel+Export*.swift`, `Core/Release/Export/ExportThermalPacer.swift`, `Core/Release/Export/SubtitleExportFileNaming.swift`; behavior: [`boundaries/export-video.md`](boundaries/export-video.md) “Subtitle video-output package boundary”, “Ordered export-overlay and hardware-encoding boundary” | `TaptionVideoOutputKitTests`, package consumer/import-boundary tests, app export adapter tests, `VideoPlayerSubtitleExportParityTests`, effective-encoder/stage-timing logs and physical H.264/HEVC/alpha parity proof |
| Playback sync diagnostics | `UI/Release/PlaybackSyncDiagnostics.swift` owns the plain counters and the 240-sample frame-interval ring buffer the playback sync paths accumulate for automation logs; `ContentViewModel` holds one `playbackSyncDiagnostics` value and the `ContentViewModel+Playback*.swift` extensions write to it. Behavior-bearing playback state (pending selection, last publish frames) stays on the model | `PlaybackSyncDiagnosticsTests`, `ContentViewModelTests+PlaybackSelection.swift` |
| Smart-cut video export (`LLC003S297`) | `Core/Release/Export/SmartCut/` (`SmartCutVideoExporter.swift`, `SmartCutTimelineRequestBuilder.swift`, `SmartCutExportNameStore.swift`), `ContentViewModel+ExportVideo.swift`; behavior: [`boundaries/export-video.md`](boundaries/export-video.md) “Smart-cut (lossless) cut-video export boundary” | `SmartCutVideoExporterTests`, `ios/Reports/LLC003S297/` independent frame/PCM/packet-hash oracle and separate actual iPad Files/LRF/Photos proof |
| Background burned-video export (`BGR920A001`) | `Core/Release/Export/BackgroundBurnedExportJobStore.swift`, `UI/Release/Features/BackgroundBurnedExport/`, `ContentViewModel+BackgroundBurnedExport.swift`, `BurnedSubtitleVideoExportRenderer.swift`, `Core/Release/Media/AV1WebMExportCoordinator.swift`; behavior: [`boundaries/export-video.md`](boundaries/export-video.md) “Background burned-video export boundary” | `BackgroundBurnedExportJobStoreTests`, `BackgroundBurnedExportCoordinatorTests`, focused renderer checkpoint/format tests, localization checks, serialized Xcode tests, then iPad/iPhone background, lock, force-quit recovery, project-lock and Photos playback proof |
| Continued analysis task outcomes | `Core/Common/Utilities/ContinuedAnalysisTaskCoordinator.swift` owns task-identifier-scoped terminal outcome records for late OS callbacks; succeeded publishes completed progress, failed reports failure, and unknown may complete the OS task without claiming 100% progress | `ContinuedAnalysisTaskCoordinatorTests/lateTaskCompletionUsesKnownTerminalOutcome()`, `staleSystemTaskCannotAttachToOrExpireAnotherAnalysisSession()`, `finalOwnerCompletesWithoutPublishingAnEmptyRunningState()` |
| Burned-video loudness normalization (`FCK012C415`) | `Core/Release/Export/StreamingLoudnessNormalizer.swift` owns streaming BS.1770 measurement and uniform PCM gain; `BurnedSubtitleVideoExportRenderer.swift` measures final edited audio, applies gain and reads AAC output; `AV1WebMExportCoordinator.swift` reads Opus output. `BackgroundBurnedExportJobStore.swift` persists opt-in settings, input identity and one correction; the runtime owns stage sequencing and peak failure. The settings owner exposes default-off target selection; Smart Cut source-copy stays separate | `StreamingLoudnessNormalizerTests`, `BackgroundBurnedExportJobStoreTests`, `EditorInterfaceSettingsTests`, controlled PCM and encoded readback, hardware export and listening/thermal proof |
| WebVTT subtitle export (`FCK012D416`) | `Core/Common/WebVTT/WebVTTFormatter.swift` owns WebVTT cue serialization from the existing FPS-corrected subtitle snapshot; `UI/Release/WebVTTExportDocument.swift`, `ContentViewModel+Export.swift` and the subtitle footer route own file delivery. SRT style defaults and project schema stay unchanged | `WebVTTFormatterTests`, `ContentViewModelTests+SaveExport/footerWebVTTExportUsesVideoStemAndLeavesSRTSaveFormatAlone()`, `SubtitleStyleFooterButtonContractTests` and Safari simulator subtitle-track display/sync proof |
| Codec route and AV1 workflow | Owner files and behavior: [`boundaries/export-video.md`](boundaries/export-video.md) “AV1 workflow boundary” | `MediaIngestCodecPolicyTests`, `MediaCodecAV1OutputPolicyTests`, codec registration/route audits, permissive codec integration tests, cache tests and physical frame/color/audio readback |
| Video cut analysis | `ios/Packages/TaptionCutAnalysisKit/`, `ios/Packages/TaptionCutAnalysisRuntime/`, `Core/Common/Utilities/ClipAnalysisSettingsStore.swift`, `ContentViewModel+ManualMediaAnalysis.swift`, `+NLEProgressiveClipAnalysis.swift`, `+MediaCutBoundaryPrescan.swift`, `Core/Release/Media/VideoCutAnalysis*.swift`, `ios/Scripts/evaluate_cut_analysis_level_ladder.py`; behavior: [`boundaries/speech-analysis.md`](boundaries/speech-analysis.md) “Sealed Cut Analysis runtime boundary”, “Long-source cut analysis window boundary” | `TaptionCutAnalysisKitTests` (incl. `EngineOptionsTests`), `TaptionCutAnalysisRuntimeBoundaryTests`, `VideoCutAnalysis*Tests`, `ClipAnalysisSettingsStoreTests`, focused clip-analysis/prescan and concurrent-edit tests, script unit tests, direct binary-consumer verification and the 63-boundary reference gate with its negative control |
| VAD silence cuts (`SIL013C430`, `SIL013X444`) | `SilenceCutFramePolicy.swift`, `SilenceCutEditPlanner.swift`, `ClipAnalysisSettingsStore.swift`, `TaptionProjectUserSettingsAsset`, `ContentViewModel+SilenceCutEditing.swift`, `ContentViewModel+AutoCaptionMenuRun.swift`, `SubtitleBoundarySnapping.swift`; behavior: [`boundaries/speech-analysis.md`](boundaries/speech-analysis.md) “Long-source cut analysis window boundary” (silence cuts) | `SilenceCutFramePolicyTests`, `ClipAnalysisSettingsStoreTests`, `SilenceCutEditPlannerTests`, focused menu/origin/persistence tests, simulator build and separate physical VAD/media sync proof |
| Auto Caption | `Packages/TaptionSpeechRuntimeKit/`, `Packages/TaptionSpeechPolicy/`, `Core/Release/Speech/`, `ContentViewModel+*Recognition.swift`, `+Whisper*.swift`, `+ManualMediaAnalysis.swift`; behavior: [`boundaries/speech-analysis.md`](boundaries/speech-analysis.md) “Shared speech runtime package boundary”, “Auto Caption start-power boundary” | `TaptionSpeechRuntimeKitTests`, speech adapter/model tests, `WhisperRecognitionSTT2SelectionPlannerTests`, `AutoCaptionPowerRunPolicyTests`, focused menu/run/concurrent-edit tests and physical battery/charging/unknown proof |
| Standalone VAD runtime | `Packages/TaptionVADRuntime/`, `Core/Release/Speech/VoiceInputWebRTCVAD.swift`; behavior: [`boundaries/speech-analysis.md`](boundaries/speech-analysis.md) “Standalone VAD runtime boundary” | `TaptionVADRuntimeTests`, `LiveVoiceInputVADProcessorTests`, `VoiceInputLiveVADCaptureTests`, `AudioSpeechRegionExtractorTests`, source-pin/release-notice audits and physical VAD-to-STT boundary proof |
| Audio enhancement (`NSF908C001`, `NSF908C002`, `VAD908D001`) | `Core/Release/AudioEnhancement/` (`AudioEnhancementEngine.swift`, `AudioEnhancementPCMFile.swift`, `AudioEnhancementALACDerivativeStore.swift`), `Core/Common/Project/AudioEnhancementAssetStore.swift`, `UI/Release/Features/AudioEnhancement/`, `WaveformVADRunPopupView.swift`, `ContentViewModel+AudioEnhancement.swift`, `ContentViewModel+AutoCaptionMenuRun.swift`; behavior: [`boundaries/speech-analysis.md`](boundaries/speech-analysis.md) “Audio enhancement boundary” | `AudioEnhancementEngineTests`, `AudioEnhancementStreamingTests`, `AudioEnhancementAssetStoreTests`, `AudioEnhancementFeatureCoordinatorTests`, `AudioEnhancementMediaEvidenceTests`, `AudioEnhancementPlaybackRouteTests`, `AutoCaptionMergedMenuTests`; physical audio quality, resource use and UI proof remain separate |
| Headless Studio speech runtime (`STU31RTM08`) | `Packages/TaptionSpeechServerCore/`; adapter extraction owners `Core/Release/Media/AudioSpeechRegionExtractor.swift`, `Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift`, `WhisperRecognitionSkeleton.swift`, `Core/Release/Speech/SubtitleTimingRefinementPipeline.swift`; behavior: [`boundaries/speech-analysis.md`](boundaries/speech-analysis.md) “Headless Studio speech runtime boundary” | `TaptionSpeechServerCoreTests`, extracted-runtime tests, CLI preflight, one real speech fixture with SRT/provenance, model-manifest/hash verification and host `ffprobe` output |
| Raw STT recognition snapshots | The speech recognition coordinator captures immutable pre-merge STT1 and STT2 cue snapshots; the managed-project derivative writer stores them atomically beside project assets as `<sanitized-video-stem>_stt1.srt` and `<sanitized-video-stem>_stt2.srt` using recognition source times rounded to SRT milliseconds. These files are diagnostic/recovery derivatives, never editable project truth, and are removed only with their managed project | raw snapshot writer tests, progressive-recognition tests, save/reopen noncanonical-truth tests |
| Canonical Transcript state | `Core/Release/Speech/TranscriptSnapshotStore.swift` owns the immutable generation-stamped analysis/provenance snapshot and explicit replace/register/remove/clear commands; `ContentViewModel.swift`, `ContentViewModel+WaveformSpeechRegionResultApplication.swift`, `ContentViewModel+WhisperProgressiveRecognition.swift`, FCPXML open/save and close/restore files are composition and persistence bridges only. Editable source-caption truth remains separate in `NLESourceSubtitleStore` | `TranscriptSnapshotStoreTests`, `ContentViewModelTests+WhisperProgressive`, `ContentViewModelTests+WhisperMenu`, `ContentViewModelTests+FCPXMLOpen`, `ContentViewModelTests+SaveExport`, `ContentViewModelTests+CloseRestore` |
| Subtitle translation tracks | `Core/Common/SubtitleTranslation/`, `Core/Release/Translation/AppleSubtitleTranslationProvider.swift`, `LocalQwenSubtitleTranslationAdapter.swift`, `AITranslationProviderCoordinator.swift`, `UI/Release/Features/SubtitleTranslation/`, `ContentViewModel+SubtitleTranslation.swift`; behavior: [`boundaries/speech-analysis.md`](boundaries/speech-analysis.md) “Subtitle translation-track ownership” | `SubtitleTranslationProposalValidatorTests`, `SubtitleTranslationExternalAIInterchangeTests`, `LocalQwenSubtitleTranslationAdapterTests`, `AITranslationPresentationTests`, translation track/store/export tests, `AutoCaptionTranslationCoordinatorTests`, `AutoCaptionMergedMenuTests` |
| Auto Caption final boundary | `Packages/TaptionSubtitlePolicy/Sources/TaptionSubtitlePolicy/SubtitleFinalBoundaryPolicy.swift`, `SubtitleBoundaryMLPModel.swift`, `PolicyArtifacts/subtitle_boundary_mlp_v1.json`; `Core/Release/Speech/SubtitleTimingRefinementPipeline.swift`, `SpeechAnalysisProvenance.swift`, `Whisper/WhisperRecognitionSkeleton.swift`; `ContentViewModel+WhisperRecognitionExecution.swift`, `+AppleSpeechTranscriberRecognition.swift`, `+WhisperProgressiveRecognition.swift`; `Scripts/train_subtitle_boundary_model.py`; behavior: [`boundaries/speech-analysis.md`](boundaries/speech-analysis.md) “Auto Caption final boundary ownership” | `SubtitleFinalBoundaryPolicyTests`, `SubtitleBoundaryMLPModelTests`, `SubtitleTimingPolicyTests`, `AppleSpeechAutoCaptionPlanTests`, `ContentViewModelTests+WhisperProgressive`, trainer script tests, speech-timeline persistence tests |
| Explicit cut/gap alignment | `Core/Engine/Policy/SubtitleCutGapAlignmentPolicy.swift` pairs neighboring caption edges at exact cuts within three seconds per edge and reconciles covered silence in the same result; `ContentViewModel+ImportCorrection.swift` and `ContentViewModel+NLECutBoundarySubtitleAlignment.swift` own explicit/import/progressive publication. The Auto Caption finalizer in `SubtitleTimingRefinementPipeline.swift` consumes the same cut-only policy before publication, with user-edited frame barriers and the three-second limit supplied by `ContentViewModel+WhisperProgressiveRecognition.swift` | `SubtitleCutGapAlignmentPolicyTests`, final packet timing tests and physical save/reopen/Undo proof |
| Speaker recognition | `Core/Release/Speech/SpeakerDiarization*.swift` including engine catalog, artifact manifest, model installer and stable-ID assignment filter; `ContentViewModel+SpeakerDiarization.swift` merges acoustic assignments only when timing and manual speaker state remain compatible, while preserving concurrent text edits | `SpeakerDiarizationTests`, `SpeakerDiarizationEngineSelectionTests` and concurrent-edit merge tests |
| Monetization/Help | `Core/Common/Monetization/`; `Core/Common/Help/` (`HelpContent.swift`, `HelpGuideManifest`, `HelpGuideShipGate`, `HelpStartStateCatalog`), `Components/Help/HelpScreenView.swift`, `Resources/Help*.bundle`, `Resources/HelpGuide/help_guide_manifest.json`, `Resources/HelpSample/`, `Language/screens/help.json`; behavior: [`boundaries/editor-ui.md`](boundaries/editor-ui.md) “Help guide navigation” | paid-release tests, `HelpScreenViewTests`, `HelpGuideManifestTests`, `HelpGuideShipGateTests`, `HelpStartStateTests`, `HelpTutorialSampleMediaTests`, `ios/Scripts/test_check_help_guide_ship_gate.py`, four-guide-tab portrait/landscape and recorded-frame lifecycle `TaptionUITests`, `PlaybackMotionUITests/testHelpNatureWholeEditorPlayback()`, separate media and language/theme visual proof |
| Diagnostics/device harness | DEBUG/test-only `Packages/TaptionEditorTestSupport/` owns file-request decisions, run manifests/mirroring, preflight, Test Console run requests, Help screenshot scenario identities, pure editing-latency measurement/acceptance policies and result folding; `InteractionDiagnosticsLogger.swift`, `ios/Taption/test/` and `ios/Scripts/run_*device*` retain actual device/UI/media adapters and evidence. `TaptionExternalBugReportPackageBuilder` owns bounded forced-redaction output; `EditorSettingsPopupView` owns ephemeral consent; `BugReportMailPresenter` owns MessageUI/Bcc/MIME/result cleanup | `TaptionEditorTestSupportTests`, Test Console request/model tests, diagnostics masking/package tests, `BugReportShareTests`, script unit tests, dry runs and separate physical Mail proof |

Resolve wildcard families with `rg --files` before choosing a file. Do not add
line numbers or per-build behavior summaries here.

## Net-new feature registration

Queue live-preview publication and stale-session rejection are owned by
`UI/Release/Features/BatchCaptionQueue/BatchCaptionQueueLivePreview.swift`,
with focused `BatchCaptionQueueLivePreviewTests`. Structured queue failure
records are owned by `Core/Release/BatchCaptionQueue/BatchCaptionQueueFailureDetail.swift`,
with `BatchCaptionQueueFailureDetailTests` and queue persistence/coordinator tests.
Queue empty-audio/VAD admission and checkpoint reuse are owned by
`Core/Release/BatchCaptionQueue/BatchCaptionQueueProcessingPolicy.swift` with
`BatchCaptionQueueProcessingPolicyTests`, `BatchCaptionQueueProcessingTests`
and combined-run tests. The processing adapter produces captions/projects;
`CollectionQueueOutputCoordinator` owns explicit video and SRT/WebVTT output.
Its transient `CollectionQueueOutputActivity` and observed
`CollectionQueueOutputStatusView` own stage/file/frame progress in the center.
`BatchCaptionQueueProcessingAdapter.subtitleExportSnapshot` reuses validated
frame sidecars for subtitle-only preparation, with canonical fallback for
translation/avatar restoration. `SubtitleVideoExportEvaluationSchedule` in
`SubtitleVideoExportActivity.swift` skips unchanged static cue spans; configured
avatars retain per-frame evaluation. Focused coverage includes
`SubtitleVideoExportEvaluationScheduleTests` and queue preparation/output tests.
`BatchCaptionQueueExecutionPolicy` owns selected-run admission, retry authority,
checkpoint metadata merging and copied elapsed-time persistence; the coordinator
keeps its revocable run and retained cleanup ownership separate.
`BatchCaptionQueueRunCoordinator` owns the transient multi-selection, SRT-first
destination preflight and serial per-original output chain (`QFL014T461`).
Its focused suite is `BatchCaptionQueueRunCoordinatorTests`;
the same run owns the existing/new caption choice before destination preflight.
`BatchCaptionQueueSubtitleRegeneration` validates immutable inputs and stages a
new recognition revision only at run admission. `SubtitleVideoCaptionChoiceCoordinator`
owns the editor intent; `ContentViewModel+ExportCaptionRegeneration` awaits the
canonical recognition run. Both use `SubtitleVideoCaptionChoiceMenu`.
Focused proof includes `BatchCaptionQueueSubtitleRegenerationTests`,
`SubtitleVideoCaptionChoiceCoordinatorTests` and the queue caption-choice UI selector.
`BatchCaptionQueueOutputPreparationSession` owns revocable, proof-keyed input
copies and bounded metadata reuse for that run. `CollectionQueueOutputCoordinator`
prepares individual outputs on demand. Their focused proof is
`BatchCaptionQueueOutputPreparationSessionTests` and `CollectionQueueOutputCoordinatorTests`.
`TaptionVideoOutputKit.VideoOutputSamplePipeline` overlaps bounded immutable
frames with encoding and mux; `SubtitleVideoExportRenderer` draws directly into
BGRA buffers. Focused proof is `VideoOutputSamplePipelineTests` and
`SubtitleVideoExportPipelineTests` (pixel parity, order, cancellation and cost).
`BatchCaptionQueueUITests/testQueueMultiSelectStartsWithSRTFolderAndCancelsBeforeProcessing`
checks the three selected buttons, SRT-only state and cancelled preflight.
`CollectionQueueOutputPlan` owns indexed child/clip projection and stable,
namespaced export-only cue identities; source/project identities stay unchanged.
Focused regression suites are `BatchCaptionQueueCoordinatorTests`,
`CollectionQueueOutputCoordinatorTests`, `BatchCaptionQueueFailureDetailTests`
and `WebVTTFormatterTests`.
Ready-source preview gate preservation is owned by `BatchCaptionQueueProcessingAdapter`
through `EditorInterfaceSettings.applyingAutoCaptionFeatureGates`; frozen worker
configuration/evidence remains in `BatchCaptionQueueWorkerConfiguration`, with
`BatchCaptionQueueProcessingTests` and `BatchCaptionQueueWorkerConfigurationTests`.
The two physical i7 selectors in `BatchCaptionQueueUITests` use the actual folder
picker, verify the selected gates and benchmark the real admitted queue.

Queue footer activity (`QLG014N457`) is a transient `BatchCaptionQueueActivity`
value owned by `BatchCaptionQueueCoordinator`; the processing adapter observes
worker stages and measured progress. `WhisperRecognitionRuntimeActivity` and
`WhisperKitRecognitionRuntime` publish actual entered preparation/decode ranges
through attempt-scoped observers. `BatchCaptionQueueStatusLogView` presents the
current file/stage in the shared footer. Focused owners are
`BatchCaptionQueueActivityTests`, `BatchCaptionQueueCoordinatorTests` and
`WhisperRecognitionRuntimeActivityTests`; physical recognition remains separate.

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

- Source-caption overlay save ordering and completion admission:
  `Core/Common/Project/NLESourceSubtitleStore.swift` owns per-project/source task
  chains and stale-session rejection; `ContentViewModel+SourceSubtitleDomain.swift`
  supplies the existing asset writer. Focused proof: `NLESourceSubtitleRecognitionSchedulerTests`.
- Canonical project writer:
  `Core/Common/Project/FinalierProjectStore.swift` (one atomic generation per
  save; crash safety is the package's rename commit and highest-valid-generation
  recovery in `TaptionFinalierPackageIO`). Focused proof: `FinalierProjectStoreTests`.
- Managed-project listing:
  `Core/Common/Project/LocalAISSProjectStore.swift`
- Runtime media registry/recovery:
  `ContentViewModel+NLERuntimeMedia*.swift`,
  `ContentViewModel+NLELocalSourceRecovery.swift`,
  `ContentViewModel+NLEPhotoLibraryRuntimeRecovery.swift`
- Home poster:
  `HomeProjectPosterStore.swift`, `ContentViewModel+HomePosterCapture.swift`
- Chapter export:
  `Packages/TaptionProjectFormatKit/Sources/TaptionProjectFormatKit/TaptionChapterTextCodec.swift`
  owns shared title/timestamp formatting; app marker selection and ordering use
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
- Prepared-model coalescing and invalidation:
  `Packages/TaptionSpeechRuntimeKit/Sources/TaptionSpeechRuntimeKit/Decoder/SpeechRuntimePreparedModelCache.swift`;
  focused tests: `SpeechRuntimePreparedModelCacheTests`.
- Progressive runtime cost accounting:
  `Whisper/WhisperRecognitionCostMeter.swift` and `WhisperKitRecognitionRuntime.swift`;
  focused tests: `WhisperRecognitionCostMeterTests`. Count physical decoder calls,
  not replayed snapshots; callback packaging overlaps transcription wall time.
- Recognition execution:
  `ContentViewModel+AppleSpeechTranscriberRecognition.swift`,
  `ContentViewModel+WhisperRecognitionExecution.swift`,
  `ContentViewModel+WhisperMenuRecognition.swift`
- STT2-enabled empty-gap recovery:
  `Whisper/WhisperRecognitionEmptyGapRecovery.swift` owns frame planning,
  independent confirmation and the bounded prepare/verify runner;
  `ContentViewModel+WhisperEmptyGapRecovery.swift` owns the installed-model,
  resource/request and final-packet bridge. Full Whisper comparison stages
  primary candidates before the model handoff and retains STT2 through verification;
  selective/Apple routes retain their existing order. Focused tests:
  `WhisperRecognitionEmptyGapRecoveryTests`,
  `WhisperRecognitionEmptyGapRecoveryRunnerTests`.
- VAD/audio preprocessing:
  `AudioSpeechRegionExtractor.swift`,
  `WebRTCAPMNoiseSuppressor.swift`,
  `Packages/TaptionVADRuntime/`,
  `VoiceInputWebRTCVAD.swift`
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
| Auto Caption | `Packages/TaptionSpeechRuntimeKit/`, `Packages/TaptionSpeechPolicy/`, `Core/Release/Speech/`, `ContentViewModel+*Recognition.swift`, `+Whisper*.swift`, `+ManualMediaAnalysis.swift`; behavior: [`boundaries/speech-analysis.md`](boundaries/speech-analysis.md) “Shared speech runtime package boundary”, “Auto Caption start-power boundary” | `TaptionSpeechRuntimeKitTests`, speech adapter/model tests, `WhisperRecognitionSTT2SelectionPlannerTests`, `AutoCaptionPowerRunPolicyTests`, focused menu/run/concurrent-edit tests and physical battery/charging/unknown proof |
| Device interaction | exact selectors under `ios/TaptionUITests/` and the current release note |

Test commands, destinations, xcresult counting and verdict rules live in
`$taption-validate-change`; do not duplicate them here.

## Maintenance

Update this map only when an owner boundary, primary entry path or focused-test
route changes. Current implementation details are source truth and should not
be narrated here.
