# Phase 10 — Batch Studio (KPD → Dex handoff)

Branch: `phase10` (based on `main` @ eca81db11). Commits:

- `de3206235` — A0 VAD project-asset persistence (cherry-pick of `78bc011c9`).
- `b1bd0e54f` — A2 engine core (device-independent, fully unit-tested).
- `3b66b4d53` — A3 UI surface (`.batchQueue` widget, panel, "Start All").

Status: **build-unverified; Dex build-gates + device-verifies.** The engine and
UI compile as self-contained units; three integration seams are deliberately
left for Dex because their correctness is only verifiable on device.

---

## What landed (safe to build as-is)

**Engine (`ios/Taption/Core/Common/BatchStudio/`)**
- `BatchStudioModels` — `BatchStudioItem` + state machine
  (pending/inProgress/completed/failed/skippedExistingSRT), Sendable
  `BatchStudioQueueSnapshot`.
- `BatchStudioPolicy` — pure start/stop decision functions.
- `BatchStudioMediaScanner` — reuses `PairedFileResolver.isVideoFile`;
  `<name>.srt` sibling ⇒ skip-by-default.
- `BatchStudioSystemEnvironment` + `LiveBatchStudioSystemEnvironment` — battery /
  isIdleTimerDisabled behind a protocol.
- `BatchStudioPipeline` — per-item processing seam (protocol).
- `BatchStudioQueue` (actor) — bookmark (reuses `CompanionFolderAccessStore`),
  scan, selection, run loop, boundary-checked policy.
- Tests: `ios/TaptionTests/Core/BatchStudio/` (policy, scanner, actor).

**UI (`ios/Taption/UI/Common/BatchStudio/`)**
- `BatchStudioQueueController` (@MainActor ObservableObject).
- `BatchStudioQueuePanelView` (queue table).
- `EditorFrameKind.batchQueue` + render arm (`EditorCanvasView+LandscapeEditingFrames.swift`).
- "Start All" in `STTRecognitionPopupView` (gated on `isBatchModeActive`).

---

## Seam 1 — Real per-item pipeline (`BatchStudioPipeline` conformer)

Replace `BatchStudioUnwiredPipeline` with a `@MainActor` bridge over
`ContentViewModel`. Per item, in order (all entry points verified to exist):

1. **Load** `sourceURL` as the current editor media (media-open path).
2. **VAD + STT** — `ContentViewModel.startWhisperRecognition()`
   (`+WhisperRecognitionExecution.swift:6`); it runs its own VAD preflight and
   inherits current menu settings (`whisperRecognitionMenuState.selectedModelID`,
   `editorInterfaceSettings.effectiveWaveformVADSettings`,
   `effectiveVoiceInputLocaleIdentifier`). It is **fire-and-forget** — await
   completion by observing recognition phase / `whisperUserRecognitionTask`, not
   a return value. This observation is the main device-verify point.
3. **Write SRT to the source folder** — `<name>.srt` next to the video. Use the
   pure formatter in `Core/Common/SRT/SRTExport.swift` (the UI-gated
   `requestSRTExport()` presents a document picker — not suitable for batch).
4. **Subtitle video** (only if `options.exportsSubtitleVideo`) —
   `requestSubtitleVideoExport(...)` / `requestVideoWithSubtitlesExport(...)`
   (`+ExportVideo.swift:36/268`); also fire-and-forget, observe export state.
5. **Save project + VAD asset** — `await saveCurrentProjectAsFCPXMLForSaveAction(reason:)`
   (`+FCPXMLSave.swift:226`, async→Bool). **NOTE:** the Release FCPXML save path
   does *not* call `saveWaveformVADProjectAssetIfPossible(projectURL:)` — the
   bridge must call it explicitly with the saved project URL so A0's VAD asset is
   persisted (grep confirms only the DEBUG `.aissproj` path calls it today).
6. **Thumbnail** — display the item's frame in the player (`previewFrameJump(to:)`,
   `+Playback.swift:397`). No file thumbnail generator exists; "썸네일 표시" = show
   the in-progress item in the video player.

Report 0…1 progress via `onProgress`; throw to fail the item (queue continues).

## Seam 2 — Mode activation + controller unification

- Batch mode starts when a **folder** is opened via the auto-subtitle menu.
  A folder picker already exists: `CompanionFolderAccessPickerView`
  (`ContentView.swift:898`, `.folder`, `asCopy:false`). Route its URL to
  `controller.openFolder(_:)`.
- Unify the controller instance: `EditorCanvasView.batchStudioController`
  (`@StateObject`) renders the panel; the popup's `onStartAllBatch` /
  `isBatchModeActive` must bind to the **same** controller (thread a callback
  from `ContentView` → the STT popup call site at
  `EditorCanvasView+Popups.swift:978`).
- Insert the `.batchQueue` slot into the active layout while batch mode is on.
  A0-style additive order/rects were intentionally *not* added to
  `landscapeEditingOrder`/`landscapeEditingPercentRects` to avoid disturbing the
  default editor (keeps `EditorFrameLayoutTests` green); add a batch-mode order
  or overlay presentation and give `.batchQueue` a percent rect.
- Lifecycle: call `controller.handleEnteredBackground()` /
  `controller.handleBecameActive()` from the `scenePhase` handler
  (`ContentView.swift:355`).

## Seam 3 — Export-setting inheritance

Set `controller.setExportsSubtitleVideo(...)` from the existing editor export
toggle before a run (subtitle video only when that setting is on).

---

## Device-verify checklist (E2E, one pass)

1. Open a folder of mixed files → only playable videos appear; items with an
   existing `<name>.srt` are pre-unchecked ("Has SRT"); others checked.
2. Unplug power → "Start All" refuses (surfaces power-not-connected). Plug in →
   run proceeds; screen stays awake (keep-awake) during the run only.
3. Each item: VAD→STT→SRT written next to source→(if export on) subtitle video→
   project saved with VAD asset (reopen skips re-analysis)→player shows the item.
4. Pull the charger mid-run → current item finishes, queue stops (low battery).
5. Background the app mid-run → current item finishes, queue pauses; foreground →
   resumes where it left off (no item processed twice).
6. Failed item is marked Failed; the run continues to the next item.
7. 120Hz / undo / accessibility unaffected in the normal editor (batch panel is
   additive; default layout unchanged).

## Owner action item (needs 대표님 confirm — do not merge until resolved)

- **Low-battery ≤30% stop** is implemented to fire only when **not charging**, so
  a plugged-in run started at low charge does not immediately halt after item 1
  (reconciles "start=전원필수 + keep-awake 충전중 + 배터리≤30% 정지"). Confirm this
  is the intended semantics, or switch to a literal ≤30%-always stop.
