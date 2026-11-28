# REVIEW1128: four-angle code review of `main` at `0f47160e5`

Session S2 of `ios/Reports/WIREDQ1128/result.md`. Read-only: no source or test
edit, no build, no test run, no commit, no device. Four read-only subagents
(data integrity, concurrency, timeline state, export and speech) proposed 25
claims; each was then re-read against the current source by this session
before it was recorded. Nothing here was executed, so "confirmed" always means
**confirmed by reading**, never observed at runtime.

Confidence words used below:

- **Confirmed by reading**: the lines exist as quoted and the path from input to
  wrong result was followed in source by this session.
- **Plausible**: the code facts were re-read and hold, but the trigger depends
  on timing, OS or third-party behaviour that reading cannot settle.

Paths are relative to `ios/`. Items already tracked as `BUG-00x` are excluded.

## Summary

| # | Finding | Severity | Confidence |
|---|---|---|---|
| 1 | Backgrounding while in subtitle editing mode publishes nothing | data loss | confirmed by reading; device check needed |
| 2 | Recovery copy restores clips, cuts and markers but never subtitles | data loss / wrong output | confirmed by reading |
| 3 | Media Manager and review package rebuild the live working set and drop unpublished assets | data loss | confirmed by reading |
| 4 | STT and diarization read only the first audio track of a transition/filler composition | wrong output | confirmed by reading |
| 5 | A coalesced autosave is never re-run, and the older save deletes the newer recovery copy | data loss (narrow) | confirmed by reading |
| 6 | Durable save captures its snapshot after awaits with no session-identity check | data loss (narrow) | plausible |
| 7 | An audio-enhancement result alone is not an autosave-eligible change | data loss (derived asset) | confirmed by reading |
| 8 | Typing-effect SRT export writes overlapping cues | wrong output | confirmed by reading |
| 9 | FCPXML reopen: captions in a gap land at the wrong time; `<caption>` is not parsed | wrong output | confirmed by reading (slow path only) |
| 10 | FCPXML nested caption offset is clip-local, not parent-source time | wrong output in Final Cut | plausible; pinned by a test, owner decision |
| 11 | A cancelled deferred VAD start still runs | wrong output | mechanism confirmed; effect plausible |
| 12 | Media-compatibility task opens a stale video after an unchecked await | wrong output | confirmed by reading (narrow) |
| 13 | A Consolidate Media run killed mid-copy can never be retried | stuck feature, leaked storage | confirmed by reading |
| 14 | Blob GC ignores arriving and quarantined generations | data loss on synced packages | plausible |
| 15 | Scrub transcript keeps the old marker flag colour | stale UI | confirmed by reading |
| 16 | Interrupted boundary trim leaves the manager's preview live | stale UI | plausible |
| 17 | Long-press subtitle move has no interruption path | stale UI | plausible |
| 18 | Pinch recognizer removed mid-gesture is never cancelled | stale UI | plausible |
| 19 | Background autosave assertion: taken late, no expiration handler, released early | minor to data loss | confirmed by reading (a weak) |
| 20 | `copyPackage` shows the copy before its managed media is in place | minor | confirmed by reading |
| 21 | An invalid middle generation makes its parent a permanent conflict head | minor | plausible |
| 22 | FCPXML `<format name>` built from height only | wrong output in Final Cut | plausible; one case pinned by a test |
| 23 | `ServerSubtitleTransparentMOVRenderer`: unbounded raster cache, 1/600 s timestamps | latent (no app caller) | confirmed by reading |
| 24 | Volume slider callbacks bound once in `makeUIView` | minor | plausible |

## Findings

### 1. Backgrounding while in subtitle editing mode publishes nothing

- `Taption/UI/Release/ContentViewModel+Playback.swift:58-84`
  (`prepareForBackgroundEnergySaving`) calls `runInstantDurableAutosave(reason:
  background)`; `Taption/UI/Release/ContentViewModel+Autosave.swift:121-127`
  returns when `isSubtitleEditingSessionActive` is true.
- Scenario: open a saved project, enter editing mode
  (`EditorCanvasView.swift:1664` → `ContentView.swift:3003`
  `setSubtitleEditingSessionActive(true)`), edit several rows without leaving
  the mode, switch apps. `ContentView.swift:1813` calls
  `prepareForBackgroundEnergySaving()`; nothing in that handler ends editing
  mode. The guard returns, so only the recovery copy is written. If iOS then
  terminates the app, the head is the old generation, and the recovery copy does
  not bring the subtitles back (finding 2). The mid-editing debounce is off by
  default (`SubtitleAutosaveDebouncePolicy.defaultUsesMidEditingDebounce =
  false`), so background is the only automatic save point.
- Severity: data loss (every subtitle edit of the current editing-mode stint).
- Confidence: confirmed by reading. Not checked: whether a UIKit first-responder
  path flips `editorMode` to normal on background on a real device. That is a
  device check for S1 (edit in editing mode, background, kill, reopen).
- Smallest fix: let the `background` reason bypass the
  `isSubtitleEditingSessionActive` guard. The snapshot is captured synchronously
  on the main actor, so a mid-edit capture is consistent.
- Test: load a `.finalier` project, `setSubtitleEditingSessionActive(true)`,
  `updateSubtitleText`, `prepareForBackgroundEnergySaving()`, await
  `subtitleAutosaveTask`; expect a new head generation holding the edited text.

### 2. Recovery copy restores clips, cuts and markers but never subtitles

- `Taption/UI/Release/ContentViewModel+RecentProjectOpen.swift:426-501`
  (`restoreRecentAutosaveNLETimelineIfAvailable`) applies `env.nleTimelineClips`,
  canvas, cut boundaries and markers. `performAutosaveBackup` writes
  `srtContent` (`ContentViewModel+Autosave.swift:249-260`), and a search of
  `Taption/` finds no reader of `srtContent` outside
  `SubtitleAutosaveBackupStore.swift` itself; only tests read it.
- Scenario: on head G0, cut or move a clip (this also changes `subtitles`), or
  edit text. A recovery copy is written with parent G0 and no durable save lands
  (finding 1, finding 5, a failed save). Reopen: the copy passes
  `isRestorable`, clips come from the copy, subtitles stay at G0. Captions sit
  under the wrong footage, the session is marked dirty, and the next save
  persists the mismatch. Text-only edits are simply gone.
- Severity: data loss and wrong output.
- Confidence: confirmed by reading. Not checked: whether source-subtitle-
  structure projects re-project captions after `replaceNLETimeline`.
- Smallest fix: store the stored subtitle rows in the backup environment and
  restore them together with the clips; restore neither if the copy has no rows.
- Test: write a copy for the opened head whose clips and subtitles both differ
  from head; after the restore expect `model.subtitles` to equal the copy's rows.
  `ContentViewModelTests+FCPXMLOpen.swift:1316-1335` pins only the identity gate
  and the clip restore.

### 3. Media Manager and review package rebuild the live working set

- `Taption/Core/Common/Project/FinalierProjectStore.swift:455-475` (`open(url:)`
  always calls `materializeWorkingSet`) and `:626-677` (the set is rebuilt from
  the head's blobs, swapped in, and the old directory removed). Callers on the
  live project: `Taption/UI/Release/Features/FinalierMedia/FinalierMediaManagerCoordinator.swift:81`
  (`refresh()`, run by `present`) and
  `Taption/UI/Release/ContentViewModel+ReviewPackage.swift:63`.
- `AudioEnhancementAssetStore.install` writes into
  `FinalierProjectPaths.workingDirectory(for:)`
  (`AudioEnhancementAssetStore.swift:136`), and
  `ContentViewModel+AudioEnhancement.swift` saves the project before the run
  (`:431-446`) but not after the install (`:231-275`).
- Scenario: run the Noise Filter on an open project. Open Project → Media
  Manager. `open` rebuilds the working set from head, which has no enhancement
  blob, and deletes the old directory holding the only copy. The next save
  publishes a generation without the enhancement. The swap also happens under
  the live session while the main actor may be reading that directory.
- Severity: data loss (minutes of processing, silent).
- Confidence: confirmed by reading. Not checked: which other sidecars are
  rewritten from memory at save time and so survive.
- Smallest fix: a read-only open (`materializesWorkingSet: false`, no registry
  update) used by both callers.
- Test: open a package, write `AudioEnhancement/x.bin` into the working
  directory, call the listing path the Media Manager uses, expect the file to
  still exist, then publish and expect a blob with that role.

### 4. STT and diarization read only the first audio track

- `Taption/Core/Release/Media/NLEMultisourceTransitionRenderPlan.swift:114`
  (`lane: index & 1`); `Taption/Core/Release/Media/NLEMultisourceCompositionBuilder.swift:880-885`
  (one audio track per lane); the single-track path is used only when
  `transitions.isEmpty && fillerClips.isEmpty` (`:719-721`).
- `Packages/TaptionSpeechRuntimeKit/Sources/TaptionSpeechRuntimeKit/Audio/WhisperRecognitionAudioExtractor.swift:737,791`
  (`audioTracks.first` → `AVAssetReaderTrackOutput`);
  `Taption/Core/Release/Speech/SpeakerDiarizationAudioExtractor.swift:18-19`
  (`tracks.first`).
- `currentWhisperMenuRecognitionSource`
  (`ContentViewModel+WhisperRecognitionExecution.swift:667-685`) hands
  `player?.currentItem?.asset` to recognition for a multisource composition.
- Scenario: clips A, B, C with one dissolve. Lanes are 0, 1, 0, so B's audio is
  on the second track. Recognition reads the first track: B's range is silence
  and B gets no captions. Diarization has the same gap.
- Severity: wrong output (captions missing for every other clip).
- Confidence: confirmed by reading. Not run; not confirmed at runtime that the
  two override flags (`prefersPlayerAssetWaveformReload`, waveform source ID)
  are set for this composition. `AudioWaveformExtractor.swift:287, 1489` use the
  same `.first` pattern and were not reviewed.
- Smallest fix: read with `AVAssetReaderAudioMixOutput(audioTracks: all,
  audioSettings:)`, as `BurnedSubtitleVideoExportRenderer` already does.
- Test: build the transition composition from two tone clips with one
  dissolve, run the extractor, assert RMS > 0 inside clip 2's range.

### 5. A coalesced autosave is never re-run

- `Taption/UI/Release/ContentViewModel+Autosave.swift:128-132` (coalesce and
  return), `:165` and `:194-197` (`finishSave()` true →
  `scheduleAutosaveBackupIfNeeded()`), `:51-57` (that function returns at once
  while the debounce policy is off, which is the default);
  `ContentViewModel+FCPXMLSave.swift:296-299` (`removeAutosaveBackup`, chained
  after the pending backup write, `ContentViewModel+Autosave.swift:327-339`).
- Scenario: edit-mode exit starts save S1 and its snapshot is captured. Edit E
  lands while S1 publishes. The app backgrounds: the recovery copy with E is
  written, the background autosave coalesces and returns, and its background
  assertion ends. S1 finishes, deletes that recovery copy, and the re-run is a
  no-op. E is only in memory; a background kill loses it with no restore offer.
- Severity: data loss in a narrow window; the dropped re-run is deterministic.
- Confidence: confirmed by reading. Reported independently by two reviewers.
- Smallest fix: when `shouldReschedule` is true, call
  `runInstantDurableAutosave(reason:)` again directly; remove the recovery copy
  only when the live state still equals the captured baseline.
- Test: hold the first publish (`FinalierProjectStore.publishWillSerializeObserver`),
  edit, call `runInstantDurableAutosave(reason: "background")`, release, drain;
  expect a second generation containing the edit.
  `SerialAutosaveCoalescingStateTests` pins only the state struct.

### 6. Durable save has no session-identity check before the capture

- `Taption/UI/Release/ContentViewModel+FCPXMLSave.swift:14, 64, 93, 108`: the
  only cross-await guard is `projectDeletionGeneration`, which changes only in
  the delete path (`ContentViewModel.swift:3135`). `exitEditorSession`
  (`ContentViewModel+Playback.swift:388`) clears `subtitles` and
  `loadedAISSProjectURL` without changing it. The
  `loadedAISSProjectURL == previousProjectURL` guard (`:243`) runs after the
  publish, and `previousProjectURL` is read after the first await (`:72`).
- Scenario: save S1 for project A is suspended in
  `resolveFinalCutProjectExportVideo` or
  `persistSourceSubtitleStructureAssetsAndWait`. The Home-exit save S2 (not
  coalesced with S1) overtakes it, publishes, and runs `exitEditorSession()` or
  opens project B. S1 resumes, every guard passes, and it captures the empty
  session or B's state and publishes it as a new generation of A.
- Severity: data loss.
- Confidence: plausible. The guards were re-read and the gap is real; S1 has to
  lag S2 by a whole publish, which needs a starved utility hop or a slow media
  lookup. No test covers a save in flight across exit or open.
- Smallest fix: capture a session token at entry (bumped in `exitEditorSession`
  and the project-apply path) and re-check it beside each
  `deletionGeneration` guard, above all at `:108`.
- Test: load A dirty, start `saveProjectAsFCPXML`, hold it before the capture,
  call `exitEditorSession()`, release; expect A's head unchanged and `false`.

### 7. An audio-enhancement result alone is not autosave-eligible

- `Taption/UI/Release/ContentViewModel+Autosave.swift:34-49`
  (`hasAutosaveEligibleEditChanges` has no enhancement or working-set term).
- Scenario: saved project, no other edit; run and apply the Noise Filter;
  background the app; the autosave returns at the eligibility guard; the app is
  killed; reopen rebuilds the working set from head and the derivative is gone.
  Home exit and explicit Save do publish it.
- Severity: data loss of a derived asset. Confidence: confirmed by reading.
- Smallest fix: a working-set-dirty flag set on install and selection change,
  included in `hasAutosaveEligibleEditChanges`, cleared in
  `resetSubtitleSaveBaseline`.
- Test: after a simulated install with no other edit,
  `prepareForBackgroundEnergySaving()` publishes a generation with the
  `AudioEnhancement|…` blob.

### 8. Typing-effect SRT export writes overlapping cues

- `Taption/Core/Common/SRT/SRTFormatter.swift:64-68` pads every cue to at least
  0.1 s; `Taption/Core/Common/TypingEffect/SubtitleTypingEffectSettings.swift:194-195`
  emits per-keystroke cues of 1 to 3 frames.
- Scenario: "표현을", 1.0–3.0 s, 30 fps, speed 1.5. Key interval 0.11 / 1.5 =
  0.0733 s, so the first cues are 2 frames. Output: cue 1
  `00:00:01,000 --> 00:00:01,100`, cue 2 `00:00:01,067 --> 00:00:01,167`: a
  33 ms overlap on every short pair, so a player stacks two or three partial
  lines.
- Severity: wrong output. Confidence: confirmed by reading (arithmetic from the
  reviewer; the padding rule and cue times re-read).
- Smallest fix: cap the padded end at the next exported cue's start
  (`min(padded, max(segment.end, nextStart))`); zero-length behaviour, which
  `SRTFormatterTests` pins, is kept.
- Test: expand "표현을" at 30 fps and speed 1.5, format, parse back, assert
  `cue[i].end <= cue[i+1].start`.

### 9. FCPXML reopen: gap captions and `<caption>` elements

- `Taption/Core/Release/Export/FinalCutProjectImport.swift:203-206`: a `gap`
  clears the owning clip and its own offset is not kept; only `title` is parsed.
  `FinalCutProjectImport+AppModel.swift:172-178` uses `0` as the start for a
  caption with no owning clip.
- Scenario A: clips A [0, 5 s) and B [10, 15 s), caption at 6–7 s, exported as
  `<gap offset="5s"><title offset="1s">`. On reopen it lands at 1–2 s, over
  clip A. Scenario B: the user-facing export writes `<caption>` elements; the
  slow path (`subtitleSource: "fcpxml_titles"`,
  `ContentViewModel+FCPXMLProjectOpen.swift:284`) reads none of them.
- Severity: wrong output; silent caption loss in B.
- Confidence: confirmed by reading for the parser. Not checked: how often the
  slow path runs (the fast path installs the sidecar subtitles verbatim).
- Smallest fix: keep the gap's offset as the parent start; accept `caption`
  beside `title`.
- Test: `makeXML` for scenario A → `parse` → `reconstruct`; expect the start at
  6 s. Repeat with `.caption` and expect one subtitle.

### 10. FCPXML nested caption offset (owner decision)

- `Taption/Core/Release/Export/FinalCutProjectExport.swift:1026-1035`:
  `localStartFrame = title.startFrame - element.seqStartFrame`.
- Claim: in FCPXML an anchored child's `offset` is in the parent's local time,
  which begins at the parent's `start`. For
  `<asset-clip offset="100/30s" start="200/30s">` with a caption at sequence
  frame 110, the file says `1/3s`; Final Cut would need `7s`.
- Severity: wrong caption timing in Final Cut for clips with a non-zero
  in-point or camera timecode.
- Confidence: plausible. It rests on the FCPXML specification, not on a Final
  Cut import. The current value is deliberately pinned by
  `FinalCutProjectExportOffsetProbeTests.multiclipTitleOffsetIsClipLocal`,
  whose note says interop was checked in LumaFusion. **Do not change without an
  owner decision and a Final Cut import check.**
- Fix if confirmed: emit `sourceStartFrame + localStartFrame` for children of
  clip elements; the importer subtracts it.

### 11. A cancelled deferred VAD start still runs

- `Taption/UI/Release/ContentViewModel+WaveformSpeechRegionScheduling.swift:56-62`
  (`try? await Task.sleep` then `matches(requestID)`);
  `ContentViewModel+SessionTypes.swift:124-134` (`cancel(resetRequestID: false)`
  cancels the task and keeps the ID); `ContentViewModel+WaveformLoadSession.swift:23`.
  Seven call sites pass `resetState: false`.
- Scenario: a `.settingsChange` reload schedules request R with an 80 ms delay;
  inside it a composition rebuild calls `cancelWaveformLoad(resetState: false)`.
  The cancelled sleep returns at once, `matches(R)` is still true, and VAD
  starts on the URL captured before the rebuild.
- Severity: wrong output (speech ranges of the pre-edit composition) and work
  started after a cancel.
- Confidence: mechanism confirmed by reading. The effect is plausible only: I
  did not check whether each canceller starts a new request straight away
  (which changes the ID and blocks the stale start), and with `resetState:
  false` the load state stays `.loading`, so this late start may be what
  finishes it today. Check that before fixing.
- Smallest fix: `do { try await Task.sleep(...) } catch { return }`.
- Test: schedule a `.settingsChange` load with a counting loader, call
  `cancelWaveformLoad(resetState: false)`, await the old task, expect 0 calls.

### 12. Media-compatibility task opens a stale video

- `Taption/UI/Release/ContentViewModel+MediaCompatibilityOpen.swift:139-165`:
  the awaits at `:87` and `:98` are followed by `guard !Task.isCancelled`; the
  cache lookup await is not, and then calls `loadVideoDirectlyIfAllowed` or the
  transcode prompt.
- Scenario: the detection task for A (AV1/WebM conversion path) is suspended in
  the lookup; the user picks B or exits to Home; A resumes and opens A or
  raises A's prompt.
- Severity: wrong output. Confidence: confirmed by reading; window is one
  utility-priority lookup on the conversion path only.
- Smallest fix: `guard !Task.isCancelled else { return }` after the lookup.
- Test: slow lookup seam, cancel `mediaOpenPreparationTask`, expect
  `selectedVideoURL` unchanged and no prompt.

### 13. A Consolidate Media run killed mid-copy cannot be retried

- `Packages/FinalierProjectFormatKit/Sources/FinalierPackageIO/FinalierPackage+ManagedMedia.swift:28-31`
  throws `managedMediaDestinationExists` when the file is already there;
  `Taption/Core/Common/Project/FinalierProjectStore+Media.swift:180-209` removes
  created directories only on the in-process error path.
- Scenario: two external media; the first is copied to `Media/<id>/file`; the
  app is killed during the second. Head still says `external`. Every later
  Consolidate throws on the first record; the orphan also holds storage.
- Severity: stuck feature and leaked storage, no edit loss.
- Confidence: confirmed by reading; no orphan cleanup was found in the package.
- Smallest fix: before copying a record head still marks `external`, remove an
  existing `Media/<mediaID>/` directory.
- Test: create `Media/<id>/clip.mov` by hand for an external record, call
  `consolidateMedia`, expect success.

### 14. Blob GC ignores arriving and quarantined generations

- `Packages/FinalierProjectFormatKit/Sources/FinalierPackageIO/FinalierPackage+Publish.swift:251-271`:
  `referenced` is built from valid, kept generations only; any other blob older
  than the grace period is removed.
- Scenario: an iCloud Drive package edited on two devices; device B's
  generation arrives with its blobs before its `generation.json`. A saves,
  `maintain()` deletes those blobs, and the deletion syncs back. The same rule
  deletes blobs of generations moved to `Quarantine/`.
- Severity: data loss of blob-class assets of the other version.
- Confidence: plausible. The rule was re-read; sync ordering is not verified.
- Smallest fix: skip blob GC while any candidate is `.unavailable`; add blobs
  named by quarantined `generation.json` files to `referenced`.
- Test: in-memory file system, a sibling generation directory without
  `generation.json` plus an old blob; `publish` must not remove it.

### 15. Scrub transcript keeps the old marker flag colour

- `Taption/UI/Release/SubtitleEditorPanelView.swift:1124, 1321-1326` (row packet
  colour from `primaryMarker?.contentKind`); the key carries frames only
  (`SubtitleEditorScrubTranscriptSurface.swift:43-45`,
  `EditorCanvasView+PrimaryPanelWidgets.swift:141`), and
  `SubtitleEditorScrubTranscriptRowReuseToken` (`:57-80`) has no marker member.
- Scenario: a row has a marker with no memo. Save a memo or chapter title
  (`ContentViewModel+TimelineMarkers.swift:156`: frame unchanged, content kind
  changes). The promoted UIKit transcript keeps the old colour until a scope
  change. This is the same class as `TYPEFX1128`.
- Severity: stale UI. Confidence: confirmed by reading; not seen on a device.
- Smallest fix: add the per-frame marker content kinds to
  `SubtitleEditorScrubTranscriptVisualStateKey` and its `sharesRowReuseScope`.
- Test: two keys differing only in a marker's content kind must be unequal and
  must not share the row reuse scope.

### 16. Interrupted boundary trim leaves the preview live

- `Taption/UI/Release/TimelineDiamondHandleView.swift:141-150, 404-425`:
  `resetInteractionState()` notifies the owner only for the reorder route.
  `gestureManager.cancelBoundaryDrag()` is called only from
  `SubtitleFrameTrackView.swift:141` (editing no longer allowed) and when a
  long-press reorder begins (`:2608, 2866`).
- Scenario: a boundary drag is cancelled by SwiftUI without `.onEnded` (a
  competing gesture, or the handle unmounts). The handle resets, the manager
  keeps `activeBoundaryDragKey` and the preview ranges, and the lane shows a
  trim that was never committed.
- Severity: stale UI. Confidence: plausible; whether a second finger cancels
  this gesture without `.onEnded` needs a device.
- Smallest fix: an `onDragCancelled` callback from `resetInteractionState()`
  for a non-reorder drag, wired to `cancelBoundaryDrag()`.
- Test: begin and update a boundary drag on the manager, fire the interruption
  callback, expect no active key and no preview ranges.

### 17. Long-press subtitle move has no interruption path

- `Taption/UI/Release/SegmentTimelineBlockView+Gestures.swift:112-173`: the
  sequenced gesture has only `.onChanged` and `.onEnded`; no `@GestureState`.
  `beginLongPressMergeIfNeeded` returns while `isLongPressMergeActive` is true.
- Scenario: a long-press move is cancelled without `.onEnded`; the flag stays
  true, the manager keeps the move session, and the next long-press feeds the
  orphaned session with the old anchor.
- Severity: stale UI, possibly a wrong commit on the next release.
- Confidence: plausible; same unverified premise as finding 16.
- Smallest fix: a `@GestureState` live flag; on live → not live while active,
  run the `.onEnded` cleanup and `onCancelLongPressMerge()`.
- Test: begin a long-press merge on the manager, cancel it, expect no hidden
  segment IDs and a fresh begin to re-anchor.

### 18. Pinch recognizer removed mid-gesture is never cancelled

- `Taption/UI/Release/TimelineViewportGestureModifier.swift:288-290, 321-325`:
  `uninstall()` removes the recognizers; `cancelPinch()` (`:78-87`) runs only on
  `.cancelled` or `.failed`.
- Scenario: the canvas is dismantled or moved to another window while two
  fingers pinch. `isPinchInteractionActive` and the pinch coordinator's active
  role stay set, so retained pages stop re-materializing until a later pinch
  from the same lane ends.
- Severity: stale UI. Confidence: plausible; whether UIKit delivers a cancel on
  `removeGestureRecognizer` was not verified.
- Smallest fix: in `uninstall()`, if the pinch is `.began` or `.changed`, call
  `onPinch(.cancelled, 1)` first.
- Test: begin a pinch on the coordinator, run the teardown path, expect
  `isAcceptingPinchInput == false`.

### 19. Background autosave assertion

- `Taption/UI/Release/ContentViewModel+Playback.swift:67-84`.
- (a) `beginBackgroundTask` runs inside the new `Task`, one main-actor turn
  after the scene-phase handler returned. (b) No expiration handler. (c) When
  the new task coalesces into a save already in flight (finding 5), `defer`
  ends the assertion at once and the running publish continues unprotected.
- Severity: minor to data loss on termination; the atomic publish keeps the
  previous generation. Confidence: (b) and (c) confirmed by reading; (a) is
  weak, since iOS normally grants a short grace period after the handler.
- Smallest fix: begin the assertion synchronously with an expiration handler
  and end it after the in-flight save and its re-run finish.
- Test: a seam around begin/end; begin happens before
  `prepareForBackgroundEnergySaving` returns.

### 20. `copyPackage` shows the copy before its media is in place

- `Taption/Core/Common/Project/FinalierProjectStore.swift:883-901`: the package
  is created at the destination, then `Media` is moved in. The comment at
  `:853-855` states the opposite intent.
- Scenario: the process dies between the two steps: the copy opens with every
  managed record unresolved and a hidden `.name.media-<uuid>` stays behind.
- Severity: minor. Confidence: confirmed by reading.
- Smallest fix: build at a temporary sibling, move `Media` in, one final rename.

### 21. An invalid middle generation makes its parent a conflict head

- `Packages/FinalierProjectFormatKit/Sources/FinalierPackageIO/FinalierPackage.swift:316-317`:
  only valid generations contribute `referencedParents`.
- Scenario: chain 5←6←7 where 6 becomes invalid and is quarantined; 5 has no
  valid child, so it is reported as a conflict head and retained forever.
- Severity: minor. Confidence: plausible; the prompt UI was not traced.
- Smallest fix: count parents named by invalid or quarantined candidates.

### 22. FCPXML `<format name>` from height only

- `Taption/Core/Release/Export/FinalCutProjectExport.swift:700-707`.
- Scenario: 1080×1920 gets `FFVideoFormat1920p30`, not a Final Cut preset;
  720×720 gets the 1280×720 preset name.
- Severity: wrong output or rejection in Final Cut for vertical and square
  projects. Confidence: plausible; Final Cut's handling of an unknown name was
  not checked, and `FinalCutProjectExportTests:186` pins the 720×720 case.
  Owner decision together with finding 10.

### 23. `ServerSubtitleTransparentMOVRenderer` (latent)

- `Packages/TaptionVideoOutputKit/Sources/TaptionVideoOutputKit/ServerSubtitleTransparentMOVRenderer.swift:141, 176, 186-189`:
  one full-frame `CGImage` per cue is cached and never evicted; timestamps use
  timescale 600, which cannot hold 1001/30000.
- No app file references this type (searched `Taption/` and `Packages/`), so it
  cannot fail in the shipping app. Record only; fix when it gets a caller.

### 24. Volume slider callbacks bound once

- `Taption/UI/Release/VolumeSliderTrackView.swift:289-308`: closures and track
  metrics are assigned in `makeUIView`; `updateUIView` updates the value only.
- Severity: minor. Confidence: plausible; not verified that `player` identity
  or `preservesKeyboardOnTouch` changes while the slider stays mounted.
- Smallest fix: assign the closures and metrics in `updateUIView`.

## First claims that turned out wrong or weaker

- `ios/Reports/REFACT1128/result.md`, "Findings that are not refactors":
  - "No typing-effect file sits in `UI/Release/` outside
    `Features/TypingEffect/`" is **not fully true**:
    `Taption/UI/Release/ContentViewModel+SubtitleTypingEffect.swift` is there.
  - "`SegmentTimelineCanvasDrawPlan.swift` is referenced only by its tests" is
    **true**: the only other hit is `TaptionTests/UX/SegmentTimelineCanvasDrawPlanTests.swift`.
- Finding 11 was reported as a certain wrong-output bug. The mechanism is real,
  but whether stale ranges are ever applied depends on the cancellers, which I
  did not trace; downgraded to "effect plausible".
- Finding 19 (a) was reported as a suspension risk; iOS's normal grace period
  makes it weak. Kept only with (b) and (c).
- Finding 6's sub-claim that B's working set is adopted into A was not followed
  to the end; only the missing guard is recorded.
- Finding 10 contradicts a test that pins the current value on purpose; it is
  recorded as an owner decision, not as a confirmed bug.
- Finding 23 was reported as crash severity; it has no app caller.
- No reviewer claim was found to misquote the source.

## Reviewed and ruled out by the reviewers (not re-verified here)

Stale blob through the file-hash memo; an older save committing over a newer
one (`publishInCaptureOrder`); undo splice on a drifted document; partial
generation after a crash; export job double-resume; project-open request
identity (`projectOpenLoadSession`); `MainActor.assumeIsolated` sites; SRT
timestamp `,1000` or negative values; typing-effect division by zero or split
graphemes; STT window offsets added twice; smart-cut partial output.

## Not reviewed

`BatchCaptionQueueStore` and `BatchCaptionCollectionStore` beyond their first
lines, `BackgroundBurnedExportRuntime`, `NLEClipStripView` trim state,
`TimelineTrackpadTouchSurface`, the keyboard coordinators,
`SubtitleTimelineStaticSurfaceCache` keys, `AudioWaveformExtractor` track
selection, most of `Taption/UX`, avatar pack caches. One open suspicion from
the timeline reviewer: `suppressesPlaybackHighlightChrome` is not part of
`SubtitleFrameTrackRetainedContentIdentity`; a device look at selection chrome
when playback starts would settle it.

## Ordered fix list for S1 (one writer at a time)

Each fix lands with the behavior test named in its finding. Groups share files,
so one writer takes a whole group.

1. **Autosave group** (`ContentViewModel+Autosave.swift`,
   `ContentViewModel+Playback.swift`): findings 1, 5, 7, 19. Start with 1 and 5.
2. **Recovery copy** (`SubtitleAutosaveBackupStore.swift`,
   `ContentViewModel+RecentProjectOpen.swift`): finding 2. Changes the backup
   format; keep old copies readable.
3. **Project store** (`FinalierProjectStore.swift`, Media Manager coordinator,
   review package): finding 3, then 20.
4. **Durable save identity** (`ContentViewModel+FCPXMLSave.swift`): finding 6,
   after group 1 because both touch the save path.
5. **Speech audio** (`WhisperRecognitionAudioExtractor.swift`,
   `SpeakerDiarizationAudioExtractor.swift`): finding 4. Package change:
   follow the package version rules.
6. **SRT** (`SRTFormatter.swift`): finding 8.
7. **FCPXML import** (`FinalCutProjectImport*.swift`): finding 9.
8. **Small guards**: finding 12, then 11 after checking the cancellers.
9. **Package kit** (`FinalierProjectFormatKit`): findings 13, 14, 21.
10. **Timeline, single writer for timeline core**: finding 15 first (pure key
    change), then 16, 17, 18 only after a device run shows the interruption
    really happens; 24 last.

Not for S1 without the owner: findings 10 and 22 (need a Final Cut import and
an owner decision), finding 23 (no caller).

Device checks to queue for S1: finding 1 (edit in editing mode, background,
kill, reopen), finding 3 (Noise Filter, open Media Manager, save, reopen),
finding 4 (three clips with one dissolve, run captions), findings 16–18 (second
finger during a trim, a long-press move and a pinch across rotation).

## Acceptance criteria

- `ios/Reports/REVIEW1128/result.md` exists with verified findings: met.
- Every recorded finding re-read against current source by this session: met
  for the quoted lines; limits are stated per finding.
- No source, test, build, commit, stage or device action: met.

## Remaining gates

- Nothing was built or run; every finding still needs its failing test.
- Findings 6, 10, 11, 14, 16, 17, 18, 21, 22, 24 are plausible, not confirmed.
- Findings 10 and 22 wait for the owner.
