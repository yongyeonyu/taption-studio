# Taption 00.00.38 (39)

- Release app version: `00.00.38`
- Document version: `00.00.38-ios`
- App build number: `39`
- Engine contract: `01.05.00`

The build-38 owner batch: thirteen tracks reported from the owner's device
sessions, covering waveform presence during zoom and drag, who owns a touch
between the video stage and the subtitle editor, speaker recognition honesty,
subtitle styling, third-party packaging and button metrics. Source FPS, frame
boundaries, subtitle timing, project data and export output are unchanged.

## Fixed

- The waveform stays present until its replacement is ready. After a pinch
  zoom, the first drag used to drop the strip to empty while the new pages
  rendered. Retained pages are now held and reprojected until a covering page
  is actually available, so the visible surface is never handed an empty
  window mid-gesture. The retained page geometry moved into the engine package
  (`WaveformRetainedPagePlan`, contract `01.05.00`) and the duplicated
  window/capacity math at the call sites now reads that single plan instead of
  recomputing its own.
- A two-finger swipe on the video stage is the video's. The stage pan
  recognizer carried `maximumNumberOfTouches = 1`, so a second finger failed it
  out of `.possible` before it could claim anything — no claim row, no
  ownership row — and the subtitle editor's scroll view resolved a gesture that
  happened entirely over the video. The stage now owns up to two touches
  (`VideoStagePanScrollSuspensionPolicy.maximumOwnedTouchCount`) and suspends
  editor scrolling while it owns them; trackpad two-finger scrolling that
  starts over the video enters the same ownership contest instead of falling
  through.
- Split-mode taps are recognized under forced playhead mode. Neither tap fired
  on the split pad before, because the forced-playhead route consumed the touch
  ahead of the split handle. Routing is now decided by one policy
  (`SubtitleSplitTrackpadHandleRoutingPolicy`) that keeps the split handle
  reachable while the forced mode is active.
- The subtitle row time tag no longer depends on the timeline zoom gate. Its
  visibility and its speaker popup are owned by the row itself, so the tag is
  reachable at any zoom.
- Selected diamonds render undimmed and in front. The selected diamond drew at
  `0.70` opacity and behind the live drag border, which read as a disabled
  marker exactly while it was being dragged; it now draws at full opacity above
  the border.
- The icon-alignment menu finally changes the preview. The on-canvas overlay
  only ever varied the shared frame width, and a multi-line cue already took
  that whole frame, so the control could not produce a visible difference. The
  overlay now mirrors the burned-in export semantic (`rowX = contentX` for icon
  rows), so icon rows line up in one column while every other row keeps the
  caption alignment.
- The canvas menu is sized against the whole canvas instead of a sub-region, so
  it no longer clips or mis-places itself on either idiom.
- 영상 정보 resolves the fields it used to refuse. The pre-change iPad capture of
  a plain H.264/MP4 source
  (`ios/Reports/20260804-owner-batch/videoinfo-before-pad-rows.txt`) shows nine
  `정보 없음` rows plus one wrong value — `pixel_format` printed the encoder
  string `Lavc62.28.100 libx264`. Chroma, bit depth, pixel format and HDR are
  now read from the AVC/HEVC/AV1 configuration record, provenance rows that the
  file genuinely does not carry (camera, location, recorded) are dropped
  instead of printing unknown, and per-field audio rows collapse to one summary
  for a silent or compressed source. For that fixture only the three rows a
  file with no colour tags cannot answer remain — `color_primaries`,
  `transfer`, `ycbcr` — and iPhone-recorded media, which carries the tags,
  leaves none. The codec icon was removed from the row.
- Chapter memo rows keep their gray separator line, and the YouTube chapter
  export follows the same list contract.
- LumaFusion packaging accepts file-backed sources. Security-scoped access is
  taken for the duration of the copy, colliding file names are de-duplicated
  inside the package instead of overwriting each other, and the export runs
  behind a preflight plus real progress rather than a silent long pause.

## Changed

- Speaker recognition reports what it measured, not what it assumed. The
  FluidAudio route now applies the requested speaker-count constraint, records
  a confidence grade derived from real window embeddings, and stores the
  co-speaker set it actually measured. The fabricated partner table — which
  filed 화자4 under 화자2 without any measurement behind it — is deleted.
  Project storage moved to `taption.project.speaker_recognition.v2`, which
  carries the confidence grade and the measured co-speaker set, and a re-run
  overwrites the previous result instead of accumulating alongside it.
- Speaker prefixes are styled per slot. Font, colour and background are set for
  each speaker slot and applied by both the on-canvas overlay and the burned-in
  export, so the preview and the exported video agree.
- Subtitle WARNING gains linguistic rules: truncation, anomalous words and
  spelling. iOS ships no Korean spell dictionary — the on-device probe
  (`ios/Reports/20260804-owner-batch/subtitle-warning-linguistic-capability-probe.txt`)
  records `UITextChecker.availableLanguages` with `has ko: false`, and
  `학꾜`/`갔슴니다`/`됬어요` all return no misspelling — so Korean uses a closed
  20-entry confusable table (`됬→됐`, `왠일→웬일`, `역활→역할`, …) instead of a
  dictionary. Contested forms are deliberately left out, and a caption with no
  Hangul skips the table entirely.
- STT defaults follow what is installed. With no model present the app defaults
  to Apple STT1 rather than offering a slot that cannot run.
- One button family owns the editor's metrics: shared sizing with 44 pt
  touch targets, the project popup anchored bottom-left, and the voice popup
  placed above the help badge.
- The silence row and the add-silence control carry explicit enabled and
  disabled icon states, so an inert control now looks inert.

## Known issues

`battery-v38-r1.xcresult` carries 11 failures. Ten of them also failed in the
pre-batch `battery-v37-r1` run on the same simulator:

- `assignNextSpeakerCyclesSpecificLineAndAllowsNone()`
- `clipBoundaryJoinNearPlayheadHealsNearestCutAndLogsWrapper()`
- `importedAISSProjectBackupFailureFallsBackWithoutOverwritingFinal()`
- `mediaMetadataOpenAppendsNLETimelineManifestAndFocusesNewClip()`
- `playbackC129DefersSnapshotAndSnapRefreshUntilScrubStarts()`
- `segmentArrowDragClosesGapToNextByMovingCurrentSegmentWithMovingBehavior()`
- `segmentArrowDragClosesGapToPreviousByMovingCurrentSegmentWithMovingBehavior()`
- `segmentArrowDragModePromotionKeepsOriginalGapSourceWhenSwitchingToMovingBehavior()`
- `videoCloseButtonDeletesPlayheadSyncedClipWhenNoClipIsSelected()`
- `videoCloseButtonDeletesSelectedClipBeforePlayheadSyncedClip()`

The eleventh,
`SubtitleEditorSpeakerFilterPolicyTests.speakerAndTextFiltersComposeWithoutMutatingDocumentOrder()`
(`filtered.map(\.id) → []` expected `[selected.id]`), was NOT part of the
`battery-v37-r1` selection, so it has no same-revision baseline and is not
classified as pre-existing on evidence. Its owner
(`SubtitleEditorSpeakerFilterPolicy.swift`, `SpeakerPresentation.normalizedID`
and the test file itself) is untouched by this batch and unchanged since build
24, so it is not produced by this diff; it is carried as a known issue until it
is measured against a baseline run.

One failure from the baseline,
`mediumDownloadButtonUsesCompleteLocalCacheBeforeRuntimeGate()`, now passes.

## Evidence status

- Static version, diff, localization and documentation validation: required for
  this candidate.
- Batch battery: `ios/Reports/20260804-owner-batch/battery-v38-r1.xcresult`
  executed 2100 tests — 2088 passed, 11 failed, 1 skipped — on the Taption iPad
  Pro 13-inch (M4) simulator, iOS 26.5 (23F77). The 11 failures are listed
  under Known issues.
- Pre-batch baseline for comparison:
  `ios/Reports/20260804-owner-batch/battery-v37-r1.xcresult` executed 1531
  tests — 1519 passed, 11 failed, 1 skipped — on the same simulator. The
  selections differ (this batch added test files), so only the shared tests are
  comparable.
- Engine package: `swift test` in `ios/Packages/TaptionCoreEngine` ran 73 tests
  in 11 suites, all passed, at this revision. Log:
  `ios/Reports/20260804-owner-batch/battery-v38-r1-enginepkg.log`.
- Waveform blank capture: the owner reported repeated blank waveform windows
  after a zoom-then-drag on device. The repository artifact that measures it is
  the 7.65 s, 120 fps band-energy reduction of the zoom→drag recording
  (`ios/Reports/20260804-owner-batch/wavedrift-frames/band_energy.csv` and
  `blank-onset-frames-512-533.png`), which shows the waveform band dropping to
  ink-zero while the ruler and clip bands keep drawing — a 0.56 s full blank
  starting at 4.44 s plus one single-frame drop. The longer multi-second blanks
  in the owner's own device session are the reported symptom and are not
  reduced to a measurement in this repository.
- No signed archive and no TestFlight upload were produced for this candidate;
  the owner scoped this cut to version, release note, validation, commit and
  push. TestFlight and App Store state for build 39 are therefore UNPROVED.
- Physical install, version readback and device observation of the thirteen
  tracks are UNPROVED for this build. Simulator unit and UI runs prove the
  decision logic and layout policies, not device pixels.
