# Handoff

## Purpose

This file defines what a future Codex session should leave behind so the next
session can restart safely without rediscovering the repo structure.

## Current baseline

- repo root contains the active iOS app workspace under `ios/`
- current canonical project identity is:
  - project: `ios/taption.xcodeproj`
  - scheme: `Taption`
  - bundle id: `com.taption.app`
- app version source-of-truth should be read from the live Xcode project and app-version files, not an old static note here
- the execution queue lives in `docs/ACTION_ITEMS.md`
- completed queue history lives in `docs/complete_action_item.md`
- generated evidence lives under `Reports/`
- repo-level AI router docs now live under `docs/`
- the canonical branch is `main`
- a Git remote is configured; push steps should still start by checking current branch and worktree cleanliness

## What every meaningful handoff should include

Keep handoffs short, but include all of the following:

1. what changed
2. which owner files were touched
3. which validation commands ran
4. whether snapshots/logs/reports were updated
5. any blocker or skipped validation
6. the next recommended action item
7. whether the worktree already had unrelated dirty files

## Required artifacts by task type

### Docs-only task

- update `docs/HANDOFF.md` if the handoff workflow changed
- review `git status --short`, `git diff --stat`, `git diff`, `git diff --check`
- verify the new/updated docs are linked from `docs/README.md`
- mention any prompt-vs-repo mismatch that affected the documentation

### Product or UX task

- update the relevant product docs in `docs/` or the owning in-app help/source files
- update Help/test docs when behavior changed
- update `Reports/Morning/latest.md`
- include snapshot evidence if UI changed
- keep the final report aligned to the top unchecked action item rule

## Preferred handoff locations

Use these existing repo surfaces instead of inventing new ones:

- repo-level workflow: `docs/HANDOFF.md`
- app-specific short report: `Reports/Morning/latest.md`
- longer queue/context: `Reports/Morning/new_chat_handoff_2026-05-27.md`
- validation evidence: `Reports/Logs/` and `Reports/Snapshots/`

## Handoff checklist

Before finishing a meaningful session:

- re-open `docs/ACTION_ITEMS.md` and identify the next live item
- confirm that any item completed in the current run was removed from `docs/ACTION_ITEMS.md` and archived in `docs/complete_action_item.md`
- confirm whether you changed docs only, or docs plus product behavior
- verify that validation was appropriate for the scope
- call out anything you intentionally did not validate
- do not hide unrelated dirty files in the worktree; mention them

## Latest repository note

Older dated notes below are historical snapshots. Current version/build/path truth
should be read from `docs/ACTION_ITEMS.md`, `AGENTS.md`, and the live Xcode
project before acting on them.

2026-06-21:

- `01.00.12` keyboard-hide stabilization promotes build `47`. The batch is a
  narrow connected-iPad log follow-up for explicit software-keyboard hide in
  edit mode: keyboard retention cannot re-arm while an explicit hide request is
  pending, preserving-cancel paths cannot reintroduce focus shields during that
  hide intent, and collapsed keyboard-frame dismissal ignores stale focused-text
  flags. Focused proof should include version validation, `TaptionTests`
  release assertions, `EditorTextInputNavigationControllerTests`,
  `KeyboardNavigationOverlayPolicyTests`, generic iOS build, connected iPad
  install/launch, and TestFlight archive/export/upload evidence for
  `01.00.12 (47)`. App Store Connect accepted build `47` as `VALID` /
  `INTERNAL_ONLY` with delivery UUID
  `bd84107a-fd57-40da-bc25-ed33c6a199d2`.

2026-06-19:

- `01.00.11` landscape-editing release follow-up promotes build `46`. The
  batch keeps the new frame-host lane scoped to `.landscapeEditing`, restores
  keyboard-hide recovery ownership to editor/keyboard policy seams, converges
  the landscape video resize `ㄴ` handle to a single owner, and keeps timeline
  expansion tied to video-width changes without widening the release claim to a
  global 4-mode frame system. The same release also refreshes the app icon
  assets while preserving the requested orange/purple/green palette. Focused
  proof should include version validation, `TaptionTests` release assertions,
  frame-layout and keyboard-policy slices, the landscape keyboard-hide / zoom
  UI smokes, generic iOS build, and TestFlight archive/export/upload evidence
  for `01.00.11 (46)`. Connected iPad install/launch succeeded, and App Store
  Connect accepted build `46` as `VALID` / `INTERNAL_ONLY` with delivery UUID
  `d7e8cf10-eca6-49ea-bd48-516d48285787`.

2026-06-18:

- `01.00.10` iPad editor hardening release promotes build `45`. The batch
  fixes keyboard-hide reappearance by treating software keyboard hide as an
  explicit queued/consumable edit-exit intent, suppressing stale refocus owners,
  and ignoring orphan keyboard frames after dismissal. It also keeps the main
  playback transport visible in edit mode, locks landscape playback controls
  directly above the keyboard, and preserves video tap-to-play/pause inside edit
  mode while keeping keyboard-preserving touch interception inside the real
  video rect. Focused proof should include keyboard policy/controller tests,
  `EditorWidgetLayoutTests`, version validation, generic iOS build, and
  TestFlight archive/export/upload evidence for `01.00.10 (45)`. App Store
  Connect accepted build `45` as `VALID` / `INTERNAL_ONLY` with delivery UUID
  `1e2f9233-0180-4972-8aeb-eb2a9afefb32`.

2026-06-16:

- `01.00.09` aggressive refactor/review batch introduced a single
  `EditorEditingSession` truth inside `EditorMode`, so selection, editing
  target, focus acquisition/transfer, and keyboard-navigation retention no
  longer drift across separate booleans/IDs. The same batch added
  `ProductSurfaceGatingPolicy` as the runtime cutline owner for
  `Common/Release/Beta` feature visibility, removed public-path
  `Task.detached` from waveform/speech-region/voice-recording-export work, and
  split `AppUIStrings` into smaller domain files without crossing the
  `Common/Release/Beta` boundary. Focused proof should at minimum include the
  edit-mode/gating test slice plus a generic iOS build before ship closeout.

- AV1 -> HEVC release-media refactor pass scoped `AV1HEVCTranscodingService`
  active export/output state to each transcode run, removed software fallback
  `Task.detached` cancellation breaks, joined export progress polling tasks, and
  cleaned abandoned `videoOnlyOutputURL` files when VLC/ImageGenerator finalize
  does not complete. The same pass migrated AVFoundation export/image generation
  calls to iOS 18 async APIs and rechecked generic iOS build with warning-free
  output. A follow-up fixed stale final failure logging so ReaderWriter,
  ImageGenerator, and VLC fallback errors replace prior AVFoundation failure
  context before `ContentViewModel` logs `av1_transcode_completed`.

2026-06-06:

- historical truth at 2026-06-06 was:
  - branch: `main`
  - project: `ios/taption.xcodeproj`
  - scheme: `Taption`
  - bundle id: `com.taption.app`
  - app version: `00.00.06 (16)`
  - first public release scope: `iPad landscape only`
- the latest release batch also includes:
  - `EditorCanvasActions` extraction merging the former `VoiceInputSessionActions` and `TimelineSubtitleEditActions`
  - `EditorSettingsPopupView` dismiss-save path fix so closing the popup no longer writes user defaults implicitly
  - current release-note / TestFlight / premium-gate scripts synced to build `16`
- current VAD release-truth is narrower than the older queue wording:
  - `AudioSpeechRegionExtractor` no longer retains full PCM in `detectorSamples`; energy refinement now keeps frame amplitude summaries only
  - `VoiceInputEnergyVADGate` now uses strict `>` threshold comparison so flat/noisy beds are less likely to flood the full waveform lane
  - focused acceptance proof now includes:
    - synthetic guards: `flat tone does not flood full lane`, `noisy bed keeps short speech burst bounded`
    - real fixture guards: repo `no_audio_fallback_8s.mp4` returns empty speech ranges, and the local bench clip does not flood the whole lane
    - stale-cache guards: `stale request result ignored`, `settings-change latest-only deferred start`
  - current remaining VAD work is mostly release evidence packaging, not core implementation

2026-06-05:

- historical truth at 2026-06-05 was:
  - branch: `main`
  - project: `ios/taption.xcodeproj`
  - scheme: `Taption`
  - bundle id: `com.taption.app`
  - app version: `00.00.06 (16)`
  - first public release scope: `iPad landscape only`
- first-release waveform speech-region path is now live through:
  - `ios/Taption/Core/Release/Media/AudioSpeechRegionExtractor.swift`
  - `ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift`
  - `ios/Taption/UI/Release/ContentViewModel.swift`
  - `ios/Taption/UI/Release/EditorCanvasView.swift`
  - `ios/Taption/UI/Release/VideoTimelinePanels.swift`
- the latest release-critical non-UI refactor slices also include:
  - `TimelineSubtitleTrackGeometry` in `ios/Taption/UX/Common/PlayheadVisualState.swift`
  - `VoiceInputMenuContextResolver` in `ios/Taption/UX/Release/VoiceInputMenuState.swift`
  - `VoiceInputMenuContextResolver.resolveContext(...)` now reuses `resolveState(...)` and `resolvePresentationState(...)` instead of rebuilding the same menu/presentation truth a second time
  - `VoiceInputEntryAction` plus `boundaryButtonAction(...)` / `primaryToolbarButtonAction(...)` now hold the direct voice-entry button branching outside `EditorCanvasView`
  - `ContentViewModel` speech-region asset/url loaders now share the same task-handling and deferred-start helper path instead of duplicating `replace task -> await -> apply` wiring
  - `ContentViewModel` waveform asset/url loaders now also share `scheduleDeferredWaveformStart(...)`, so waveform and speech-region deferred-start scheduling follow the same request-guard pattern
  - `ContentViewModel` file/photo-library media-open paths now also share `beginMediaLoadSession()`, so metadata request, waveform reset, and speech-region loading-state setup start from the same owner
  - `ContentViewModel` file/photo-library media-open paths now also share `prepareLoadedMediaPlayer(...)` and `logLoadedMedia(...)`, so player wiring and load-complete logging are no longer duplicated across the two entry paths
  - `ContentViewModel` file/photo-library media-open paths now also share `preloadLoadedMediaPlayer(...)`, so `asset preload -> metadataRequestID stale guard -> player prepare/log` wiring is no longer duplicated across the two entry paths
  - `ContentViewModel` file/photo-library media-open paths now also share `prepareLoadedMediaPlayerIfNeeded(...)`, so `testing bypass + preload 후 player/log` entry choreography is no longer duplicated across the two entry paths
  - `ContentViewModel` file/photo-library media-open paths now also share `finalizeLoadedMediaOpen(...)`, so `status message + metadata load + waveform/speech-region start` post-open choreography is no longer duplicated across the two entry paths
  - `ContentViewModel` file/photo-library media-open paths now also share `openLoadedMedia(...)`, so `selection reset + playback reset + session begin + player wiring + post-open kickoff` entry choreography is no longer duplicated across the two entry paths
  - file/photo-library media-open 차이는 now `LoadedMediaOpenContext` descriptor로 먼저 모이고, actual open choreography는 `openLoadedMedia(using:)` 한 경로를 탄다
  - app-source production `print` diagnostics were removed from `AutomationLogger`, `AppUILocalization`, and beta `SubtitleVideoExportRenderer`; long-running render/writer back-pressure diagnostics now use `OSLog.Logger` instead of stdout
  - pure subtitle export text-layout DTO/accessor paths now declare `nonisolated`, reducing Swift 6 actor-isolation warnings in `SubtitleVideoExportRenderer`, `SpeakerDecoratedTextLayout`, text policy, and privacy copy surfaces
  - `handleImportedFiles(_:)`의 status/count reporting은 now `ImportedFileBatchSummary` helper로 분리되어 file classification/loading과 reporting choreography가 같은 본문에 덜 얽혀 있다
  - `handleImportedFiles(_:)`의 project/video/srt/text 분류와 paired/standalone split은 now `ImportedFileBatch` / `ImportedVideoSubtitlePair` helper로 분리되어, import classification과 actual load/report choreography의 owner boundary가 더 선명해졌다
  - `handleImportedFiles(_:)`의 actual paired/standalone load execution과 summary assembly는 now `applyImportedFileBatch(...)` helper로 분리되어, batch classification과 status/log reporting 사이의 execution seam도 독립 owner로 읽히게 됐다
  - `handleImportedFiles(_:)`의 project-only import path와 unsupported early-return guard는 now `applyImportedProjects(...)` / `shouldIgnoreImportedFileBatch(...)` helper로 분리되어, import classification 이후의 branch ownership도 더 명확해졌다
  - `handleImportedFiles(_:)`의 final status message 적용과 `import_batch_loaded` automation logging은 now `reportImportedFileBatchResult(...)` helper로 분리되어, import classification/guard/execution/reporting 경계가 실제 코드와 문서 truth 모두에서 일치한다
  - `applyImportedFileBatch(...)`의 summary/status 조합은 now `importedFileBatchSummary(for:pendingCompanionSubtitleFilename:)`가 `ImportedFileBatch` 자체를 받아 수행하므로, execution 이후 count plumbing이 줄고 batch context owner가 더 자연스럽게 이어진다
  - `ImportedFileBatch` now also owns `videoCount / srtCount / textCount / projectCount / pairCount / hasMediaOrTextImports`, so guard and summary helpers no longer re-derive the same array count/emptiness truth outside the batch owner
  - `ImportedFileBatch` now also owns `isProjectOnlyImport` and `isUnsupportedImport`, so selection-state branch truth for project-only and unsupported imports no longer lives only inside the guard helper
  - `ImportedFileBatchSummary` now assembles its own `statusMessage` and count summary from `ImportedFileBatch`, so execution -> summary assembly no longer depends on a separate summary helper function outside the summary owner
  - `ImportedFileBatchSummary` now also owns `automationFields`, so `reportImportedFileBatchResult(...)` no longer re-expands summary counts when building the `import_batch_loaded` payload
  - `TimelineTrackpadControlColumnPolicy` in `ios/Taption/UI/Release/VideoTimelinePanels.swift`
  - `TimelineTrackpadVoiceSurfacePolicy` in `ios/Taption/UI/Release/VideoTimelinePanels.swift`
  - `TimelineTrackpadVoiceSurfaceState.resolve(...)` in `ios/Taption/UI/Release/VideoTimelinePanels.swift`
  - `TouchWidgetDraftDismissPolicy` in `ios/Taption/UI/Release/VideoTimelinePanels.swift`
- focused proof for the current VAD batch is:
  - `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests -only-testing:TaptionTests/WaveformAsyncLoaderTests -only-testing:TaptionTests/AudioSpeechRegionExtractorTests`
  - `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build`
- focused proof for the current gating / monetization batch is:
  - `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/FeatureAccessResolverTests -only-testing:TaptionTests/MonetizationStateTests -only-testing:TaptionTests/AdMobAdapterTests`
- current first-release residual risk is narrower than the old queue wording:
  - repo-side gating, VAD loader/cache, and ad-policy code paths have fresh focused proof
  - real-device purchase / restore evidence and live AdMob serving proof are still release-gate weak evidence, not closed proof
- current unrelated dirty file note:
  - `docs/VALIDATION.md` was already dirty and should remain untouched unless the owner explicitly asks for it
- focused proof for the current trackpad voice-surface slice is:
  - `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' build-for-testing`
  - `xcodebuild test-without-building -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests`
  - latest result after the current draft-dismiss follow-up: `14 tests in 1 suite passed`
- focused proof for the current voice-input menu-context slice is:
  - `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' build-for-testing`
  - `xcodebuild test-without-building -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/VoiceInputMenuStateTests`
  - latest result after the current entry-chrome-reset follow-up: `15 tests in 1 suite passed`
- latest Jammini batched queue rule remains:
  - send one compact queue packet at a time covering `release-critical refactor split`, `VAD cache/cancellation seam`, `shared portrait strategy`, and `md sync audit`
  - canonical project conversation is still `f3ca16c8-34fc-4cc0-8715-d99b9e7a4f29`
  - latest compact queue refresh asked for:
    - next `ContentViewModel` media-open helper candidates
    - `iPad portrait / iPhone portrait` shared owner seams
    - md sync misses against current repo truth
  - this turn still has no new readable `DEX_REVIEW_READY` body, so portrait split remains Dex provisional truth only
- the speech-region memoizer now keeps recently reused entries hot instead of using pure FIFO eviction, so repeated reopen flows are less likely to throw away the active media's VAD cache first
- the speech-region async loader now also deduplicates same-cache-key in-flight extraction, so concurrent requests for the same media reuse one shared extraction task before memoized reuse takes over
- older notes below this date should be treated as historical context, not current release truth

2026-06-04:

- the Taption rename follow-through now includes the repo-local Jammini helpers:
  `ios/Scripts/jammini_delegate.sh` and `ios/Scripts/jammini_watchdog.sh` still
  prefer direct `workspaceUris`, but they now also fall back to the current
  repo's Git remote identity so Dex can auto-rediscover the existing Taption
  conversation even when Antigravity metadata still points at the historical
  `ipad Subtitle Editor` path
- focused proof for that helper batch is `bash -n` on both scripts, successful
  `ios/Scripts/jammini_watchdog.sh --status` auto-discovery of conversation
  `f3ca16c8-34fc-4cc0-8715-d99b9e7a4f29`, and a no-`--conversation-id`
  `ios/Scripts/jammini_delegate.sh` transport check that sent to the same
  conversation
- the current helper status view should now be read as:
  `canonical_conversation_id=f3ca...` for the project thread, plus optional
  `worker_handoff_conversation_id=12fe...` when Jammini is replying from a
  separate worker session

2026-05-28:

- the repo-root AI router still applies: this is an iOS/Swift subtitle editor
  workspace under `iPadSubtitleEditor/`, not a Python/PyQt desktop repo
- the current release-prep baseline includes expanded `Video Info`,
  keyboard-free `Go to Frame`, save-summary plus numbered `Save As`, the Voice
  placeholder/live speech flow, and the live `WebRTC VAD (BSD)` capture path
- this older `00.00.01` export blocker note is historical only and should not override the current `com.taption.app` / `00.00.06` release truth above
- a newer ad hoc subtitle-editor hotfix added `Del` to silence helper rows and routed it through a ripple-close delete path that removes the selected silence span and shifts later subtitle timing earlier by the same duration
- the newest ad hoc merge-policy hotfix keeps blank manual `Add Row` subtitles on the normal drag/resize/merge-growth path, but collapses any merge proposal popup involving them to `Merge` only; overwrite/delete commit paths are intentionally blocked for that specific proposal type
- the newest subtitle-style hotfix fixes the popup footprint to the largest tab layout and removes the visible `Cancel` button, so dismissal now depends only on tapping outside the popup
- the newest settings-popup hotfix removes the visible `Done` button and keeps only outside-tap dismiss, because settings changes in that panel already apply live as the controls move
- the newest save-summary hotfix removes the visible `Cancel` button from `panel.ad.export_gate` and leaves outside-tap dismiss as the only cancel path while keeping `Save` / `Save As` unchanged
- proof for that save-summary batch is `Reports/Logs/test-save-summary-outside-dismiss-focused.log` plus `Reports/Snapshots/latest_save_summary_outside_dismiss_app.png`; direct simulator UI automation against `panel.ad.export_gate` remained flaky, so `Reports/Logs/ui-test-save-summary-outside-dismiss-exploratory.log` is informational only
- the newest subtitle-editor icon hotfix removes the legacy `+` button from silence rows and the legacy `x` delete icon from normal subtitle rows, leaving the text-button/popup actions as the surviving edit controls
- the newest timeline-segment touch hotfix separates touch-only selection from the settled tap playhead-sync path, so touching a subtitle segment now immediately selects it again on real touch input
- proof for that batch is `Reports/Logs/test-timeline-segment-touch-selection-focused.log`; direct simulator `tile.subtitle_segment.*` UI seams stayed flaky, so the rerun smoke logs are informational only
- proof for that icon-removal batch is `Reports/Logs/test-subtitle-editor-icon-removal-focused.log` plus `Reports/Snapshots/latest_subtitle_editor_icon_removal_app.png`
- the newest split-handle relocation hotfix moves the horizontal editor/timeline resize handle from the subtitle-editor bottom center to the video-player bottom center while preserving the same resize ownership
- proof for that relocation batch is `Reports/Logs/test-editor-layout-handle-relocation-focused.log` plus `Reports/Snapshots/latest_editor_layout_handle_relocation_app.png`
- the newest top-row spacing hotfix gives the left/right split handle its own dedicated column between the subtitle editor and video player, so the visible order is now editor content, editor scrollbar, gray handle, then video player with no scrollbar/handle overlap
- proof for that spacing batch is `Reports/Logs/test-editor-layout-scrollbar-handle-separation-focused.log` plus `Reports/Snapshots/latest_editor_layout_scrollbar_handle_separation_app.png`
- the newest `Go to Frame` hotfix removes the visible `Cancel` button from the frame-jump popup and leaves dimmed-background tap as the only cancel path while still restoring the original preview frame
- proof for that frame-jump batch is `Reports/Logs/test-go-to-frame-outside-dismiss-focused.log` plus `Reports/Snapshots/latest_go_to_frame_outside_dismiss_app.png`
- the newest `Video Info` metadata hotfix adds `Recorded`, `Camera`, and `Location` rows by reading creation date and tagged camera/location metadata from `AVAsset`
- proof for that metadata batch is `Reports/Logs/test-video-info-metadata-tags-focused.log` plus `Reports/Snapshots/latest_video_info_metadata_tags_app.png`
- focused proof for that silence-row batch is `Reports/Logs/test-silence-row-delete-focused.log`, `Reports/Logs/ui-test-silence-row-delete-smoke.log`, and `Reports/Snapshots/latest_silence_row_delete_app.png`
- a newer ad hoc UX hotfix widened the subtitle split start area so the full raised rectangular playhead handle, not just the old center hotspot, now owns the downward split gesture
- focused proof for that handle batch is `Reports/Logs/test-playhead-split-handle-hit-area-focused.log` plus `Reports/Snapshots/latest_playhead_split_handle_hit_area_app.png`; direct simulator UI smoke was left exploratory because `handle.playhead_slice` is not a stable accessibility seam
- a newer ad hoc UX hotfix now lets the silence-playhead inline arrows dismiss from any tap outside the subtitle-segments timeline panel; `EditorCanvasView` owns the parent-level outside-rect dismiss overlay while `VideoTimelinePanels` keeps the local arrow popup
- proof for that silence-playhead cancel batch is `Reports/Snapshots/latest_silence_playhead_outside_cancel_app.png` plus `Reports/Logs/snapshot-silence-playhead-outside-cancel.log`; the exploratory XCUITest seam remained unstable, but manual Simulator verification confirmed that a tap in the player area dismisses the arrows
- a newer ad hoc touch-widget layout hotfix now uses a right control column: the zoom tools sit at the top, and a widened boxed gray special touch area with the centered play/pause shortcut sits directly underneath it
- proof for that touch-widget layout batch is `Reports/Logs/test-trackpad-special-area-under-zoom-focused.log`, `Reports/Logs/ui-test-trackpad-special-area-under-zoom-smoke.log`, and `Reports/Snapshots/latest_trackpad_special_area_under_zoom_app.png`
- a newer ad hoc diamond-visibility hotfix now treats silence gap rows as non-attached neighbors, so diamond handles only render on real subtitle-to-subtitle boundaries and stay hidden across separated gap rows
- proof for that attached-diamond batch is `Reports/Logs/test-diamond-attached-only-gap-focused.log` plus `Reports/Snapshots/latest_diamond_attached_only_gap_hidden_app.png`
- a newer ad hoc silence-row relabel hotfix shortens the visible gap-row action copy from `Del / Add Row / Add Sub` to `Del / Add / Sub` without changing the underlying delete/split/create wiring
- proof for that relabel batch is `Reports/Logs/test-silence-row-button-relabel-focused.log`, `Reports/Logs/ui-test-silence-row-button-relabel-smoke.log`, and `Reports/Snapshots/latest_silence_row_button_relabel_app.png`
- a newer ad hoc keyboard-navigation hotfix keeps the software keyboard alive while the subtitle editor's floating `Up / Down` arrows move between editable rows; transfer completion now waits for the next row `UITextView` to actually begin editing, and transfer-driven `keyboardWillHide` events no longer clear editor state early
- proof for that keyboard handoff batch is `Reports/Logs/test-keyboard-navigation-row-handoff-focused.log` and `Reports/Logs/ui-test-keyboard-navigation-row-handoff-smoke.log`; this was an interaction-only fix, so no new static snapshot was required
- a newer ad hoc detached-arrow merge-growth hotfix now pauses once at first magnetic attach so a silence gap can close without trimming the neighbor, then grows into attached resize and finally into a release-only `Merge / Overwrite / Delete` proposal as more fully covered subtitles accumulate
- proof for that merge-growth batch is `Reports/Logs/test-detached-arrow-merge-growth-focused.log`; direct simulator UI smoke and snapshot proof were intentionally skipped because this drag-preview path still does not expose a stable accessibility seam
- a newer ad hoc file-open hotfix removed the startup folder chooser again and restored the intended one-step import path: fresh Home launch stays on `Open File`, and selecting one subtitle or video file immediately auto-scans that file's folder for a same-basename companion when iOS grants sibling access
- proof for that one-file auto-pairing batch is `Reports/Logs/test-open-file-auto-pairing-focused.log` plus `Reports/Logs/ui-test-open-file-auto-pairing-smoke.log`; no new snapshot was required because this batch restores startup/import ownership instead of adding a new static surface
- a newer ad hoc timeline-duration hotfix now makes the shared global canvas/timeline follow the longer of video duration or subtitle duration; subtitle-over-video tails keep extending the timeline while waveform drawing stops at the real media end, and video-over-subtitle tails synthesize a trailing silence row
- proof for that timeline-duration batch is `Reports/Logs/test-timeline-length-waveform-tail-focused.log`, `Reports/Logs/ui-test-timeline-length-waveform-tail-smoke.log`, and `Reports/Snapshots/latest_timeline_length_waveform_tail_app.png`
- a newer ad hoc touch-widget playback hotfix widened the effective play/pause tap target from the centered icon to the entire boxed special touch area under the zoom tools
- proof for that whole-box playback batch is `Reports/Logs/test-trackpad-special-area-whole-box-focused.log` plus `Reports/Logs/ui-test-trackpad-special-area-whole-box-smoke.log`; the UI smoke taps below the left zoom tool so the proof comes from the blank area of the box rather than the centered icon
- fresh local evidence in `Reports/Logs/testflight-readiness-2026-05-28.log` shows the refreshed archive metadata and current signing identity, so the next real action is still Apple account/App Store export readiness rather than app-code changes
- the current top unchecked queue item is now the Phase 10 `Apple Developer Program` activation check
- the latest broad regression pass reached `436 tests in 68 suites` on the full
  `iPadSubtitleEditorTests` target, and the focused live-VAD/UI-snapshot
  evidence remains current under `Reports/Logs/` and `Reports/Snapshots/`
- a recent Computer Use attach attempt could not grab the Simulator window
  (`cgWindowNotFound`), so the stable manual proof for the current release
  state remains XCTest plus forced simulator snapshots
- the repo still has no configured Git remote, so push remains blocked until a
  remote destination is added or confirmed
