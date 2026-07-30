# ACTION_ITEMS

Only durable unfinished outcomes belong here. Immediate shift work belongs in
`KPD_OWNER_DIRECTIVES.md`; methods and acceptance rules belong in repository
skills. Delete an item when it is complete.

## P0 — editor correctness and responsiveness

### Timeline synchronization

- On the representative long project, prove the fixed-center playhead and one
  exact project frame across video, ruler, waveform, clips, subtitle blocks and
  text, active editor, selection and highlights during playback, direct touch,
  navigation-widget drag, pan, pinch and trim.
- Cover every zoom step and gesture origin in normal, software-keyboard and real
  external-keyboard edit modes on iPad and iPhone.
- Keep the same frame transform before waveform peaks finish loading.
- Preserve first/final trim controls, live destination previews, one
  document/undo/save commit on release and restored cut-delete controls after
  reopen.
- Fix subtitle text becoming soft after pinch settles while it remains crisp
  during the gesture; investigate canonical-width rescaling without stretching
  retained glyphs.
- Stop video-panel scrolling from leaking into the subtitle editor while
  preserving each panel's intended scroll and gesture ownership.

### Large-project decoder and presentation

- Determine why a release lane still reaches `awaited_active_seek` without
  reusing a completed seek after a newer preview request.
- Repeat 0%, repeated 50% and 100% lanes in both directions with
  `terminalScrubReuseRejection` classification enabled.
- Prove exact immediate frame commit, visible presentation and decoder settle
  separately; require no blank subtitle text, missing clip coverage or lost
  selection border.
- Correlate open, pan, zoom, playback, cut and trim measurements to one source,
  revision and session.

### Keyboard gaps

- Decide and implement edit-mode `↑/↓` subtitle-row navigation; its existing
  route is not invoked.
- Confirm whether plain Delete/Backspace remains the intended wider contract or
  should require the documented modifier.
- Prove explicit software-keyboard hide stays hidden until deliberate re-entry.

## P1 — release gates

### Current physical candidate

- Confirm installed version/build, current SHA, representative media/subtitles,
  device model/OS and session start before judging behavior.
- Complete one owner-observed iPad/iPhone session covering:
  - `I` alignment and exact subtitle-boundary updates;
  - drag/playback/pinch synchronization and no textless segment;
  - first/last clip and subtitle trims;
  - first/middle/last editor focus with software and hardware keyboards;
  - 0/50/100% round trips and real `AVPlayerLayer` pixels;
  - shuttle, save-on-exit and current release-note gates.
- Report synchronous input work, visible presentation, raw display stalls and
  decoder settle as separate metrics from the same session.

### Retained surface and harness

- Run the physical A/B for `AISS_RELEASE_SEEK_PRIMING`
  (`TimelineReleaseSeekPriming`, default off).
- Require `retained_subtitle_transform_reverse_count = 0` while retained tick
  and transform counts still match.
- Exercise trim/retime resident-page changes through
  `TimelineRetainedLaneResidencyPolicy`.
- Restore physical XCUITest startup or classify the current iPad automation
  prerequisite; a host automation result is not iPad-state proof.
- Close the two remaining preconditions in the 9/9 XCUITest lane.

### Compatibility and export

- Open the current generated 30-minute/1,000-cue LumaFusion package in
  LumaFusion and verify linked media plus first/middle/last editable text and
  timing. Regenerate local reports under `ios/Reports/` when needed.
- Export and reopen the current Taption project, then import its FCPXML/FCP
  outputs in Final Cut Pro. Verify relink, single-track clip order/in-out and
  first/middle/last editable caption text/timing.
- On iPad and iPhone, prove subtitle-burned export codec selection, orientation,
  duration/FPS, audible audio, styled first/middle/last captions, cancellation,
  peak RSS and thermal behavior.
- Approve the current codec/Whisper/VAD license packet. Legal approval,
  binary-size approval, App Store dependency-risk approval, current-device AV1
  proof and final release-ready intent remain open.

### App Store closeout

- Publish the current Help/support page without removed VLC/FFmpeg claims and
  with current codec/audio notices.
- Replace the public privacy page's free-version, Remove Ads and Google Ads
  wording; resolve legal entity and effective-date fields.
- Capture accepted-size, no-alpha, clean current-build screenshot families for
  both iPad and iPhone from the representative subtitle project.
- Rerun the submission packet with `--require-ready`, then verify saved
  screenshots, review notes, paid-upfront price, no first-release IAP and Data
  Not Collected in App Store Connect.

## P2 — retained feature work

- Complete lasso range selection and expose it through
  `SpecialButtonCatalog.defaultPlacements`.
- Re-evaluate archived features against current `main` one at a time; never
  merge stale branches wholesale.
- Candidate order: lasso → Batch Studio → `.taptionproj` → iCloud sync → TTS →
  Chatterbox.
- If Chatterbox is selected, follow
  `.agents/skills/taption-speech-ai/references/chatterbox.md`.
- Decide user-selected companion-directory naming for Script recording export.

## Acceptance

- Current source and current-session evidence outrank historical material.
- Build/install/readback does not prove user-visible behavior.
- Physical installs with changed app code follow `$taption-release-version`.
