# ACTION_ITEMS

Only durable unfinished outcomes belong here. Live shift state comes from the
current request and current-session evidence; candidate-specific gates belong in
the active release note; proof methods belong in repository skills. Remove an
item when its outcome is complete. Git retains completed history.

## Release blocker

### RB-001 — Close timeline and waveform synchronization

- The source implementation and focused simulator proof are complete and
  integrated into `main`. Do not recreate or re-merge that implementation as
  unfinished work.
- Complete the remaining installed-candidate proof in `PV-006` that waveform,
  ruler, playhead, clips and subtitle segments consume one frame-to-X
  presentation packet during direct-touch and trackpad movement.
- Closure requires zero relative presentation drift, no disappearing/fading or
  resolution substitution, focused source/test proof and representative
  physical motion evidence from the installed merged candidate. Installation
  and version readback alone do not close the visible-motion gate.

### RB-002 — Cut the first stable public candidate

- Freeze the intended source scope only after release blockers are closed,
  reconcile all active worktrees, then perform one candidate version/build cut
  immediately before the requested physical install, archive or TestFlight
  cycle.
- All required source, test, build, install/readback, physical interaction and
  distribution evidence must identify the same candidate revision. Apply the
  public-candidate gate in `docs/quality_validation/VALIDATION.md`.

### RB-003 — Replace native projects with an atomic `.finalier` package

- Replace the `.fcpxml` plus sibling `.assets/` native-project truth with a
  versioned `.finalier` package whose canonical document can regenerate SRT,
  FCPXML and other exports. Schema ownership and layout are defined in
  `docs/project_reference/FEATURE_BOUNDARIES.md` (`PKG015F504`). Owner decision
  2026-10-15: no backward compatibility, no migration, and the legacy
  `.aissproj` open entry points are removed.
- A save must write and validate one complete generation in a temporary or
  journaled location before atomically publishing it. Preserve the last valid
  generation across interruption, low storage, crash and iCloud conflict.
- Support external and managed media, protected bookmarks, missing-media
  relink and Consolidate Media. Final Cut/LumaFusion files remain import sources
  that create new projects.

### RB-004 — Complete reviewed Korean public localization

- Replace every Korean `N/A` on shipping UI, Help, recovery/error, model
  lifecycle, privacy/consent and accessibility surfaces with authored and
  reviewed Korean copy. English remains the stable source language.
- Runtime Apple translation may assist non-shipping language previews but is
  not Korean public-release truth. The localization report must show zero
  missing authored English and Korean shipping entries before release closeout.

## Osmo collection workflow

### COL003F295 — Persist and edit a 21-video collection

- Save a parent collection manifest and one native child project per video.
  Reopening the parent restores queue order, active child, captions, cuts, VAD,
  speaker/translation settings and each child's saved edit state.
- Save the active child before switching cards. Restart selected children with
  existing cuts preserved and recognize only surviving media using the current
  main Auto Caption snapshot. Preserve other children and completed outputs.
- Link each LRF proxy to its original camera MP4 and verify duration, FPS and
  frame correspondence. Support individual or combined cut outputs using the
  existing collision-safe naming rule; prioritize A/V sync, quality, then speed.
- Support the final-video return from LumaFusion/Final Cut and define/test the
  actual project-exchange formats independently. Do not infer full project
  compatibility from selecting a file.
- Define collection persistence/runtime owners and bounded adapters before
  implementation. Reuse current child projects and preserve original media.
- The owner identified My iPad/Downloads as the input location. Actual inventory
  and pairing of 21 original MP4s and corresponding LRFs remain unverified.
  Existing 20-proxy evidence cannot close this acceptance gate.

## Physical verification

### PV-001 — Representative frame-exact editing pass

- On the owner's representative long project, verify direct touch and trackpad
  drag, reversal, playback, pinch/zoom, subtitle move/trim, clip trim, normal ↔
  edit transitions, software keyboard and real hardware keyboard states.
- Exercise packaged clip trim, split, move and delete plus dissolve add, resize
  and removal, then save/reopen. Preserve exact source/project frames, clip
  identity/order, transition duration, subtitle identity/timing and media
  metadata throughout the round trip.
- Judge video, ruler, waveform, playhead, clips, subtitle blocks/text,
  selection and highlights at one canonical project frame. Confirm transient
  presentation updates per input sample and one document/undo/save commit on
  release.

### PV-002 — VAD-to-final-boundary timing quality

- Run Auto Caption on representative real speech on the candidate SHA/build and
  retain the device log plus the generated subtitle artifact.
- Confirm the processing record is exactly `VAD -> Whisper using VAD
  boundaries -> language packaging once -> word/speech-edge refinement ->
  learned readability timing -> short-gap resolution (verified local boundary
  model, otherwise deterministic 50:50 integer-frame VAD-gap midpoint) ->
  exact-cut finalizer once -> publish`;
  there must be no second model, timing or snap pass hidden in a post-publish
  callback.
- For each selected utterance, compare the previous speech end and next speech
  start from VAD with the final subtitle frames. Prove that the previous cue end
  and incoming cue start meet at the verified model frame or, when no verified
  value exists, the deterministic 50:50 VAD-gap midpoint; long silence remains
  unchanged.
- For every claimed neural result, require `boundary_dl`/`value`,
  `actual_neural_inference=true`, model version `1.0.0` and the bundled artifact
  SHA in runtime metrics and persisted provenance. Separately exercise one
  unavailable or invalid model result and prove the recorded source switches to
  `midpoint_50_50` rather than claiming neural inference.
- Check exact-cut sovereignty, final frame boundaries and visible subtitle
  timing. Record each boundary source/status plus the model/VAD/packaging identifiers,
  candidate SHA/build and representative media so a later run can be compared
  rather than inferred.

### PV-003 — Export and professional-editor handoff

- Reopen a FINALiER project and validate its current video, subtitle and FCPXML
  outputs with first/middle/last editable caption text and timing, linked media,
  clip order and in/out ranges.
- Keep native LumaFusion package compatibility unclaimed until a documented
  schema or accepted user-owned sample passes. Repeat the burned-subtitle export
  lane on required iPhone hardware and keep codec, orientation, duration/FPS,
  audio, styling, cancellation, memory and thermal evidence separate.

### PV-004 — Distribution and account closeout

- Complete archive, TestFlight/App Store processing, metadata, screenshots,
  review notes, price, privacy declarations and submission readiness only for
  the selected public candidate. Account-side state does not close source or
  physical behavior gates.

### PV-005 — Physically validate the adopted sealed cut analysis v1.1

- On representative 4K iPad and iPhone media with natural camera motion,
  angle changes and similar-but-different backgrounds, retain same-revision
  accuracy, elapsed, thermal, memory, cancellation, progressive-split ordering
  and false-positive evidence. Record the loaded v1.1 runtime tag/source, exact
  frame sets, and decoded/candidate/verified/rejected counts; higher sensitivity
  may equal (but must not lose or move) lower-level detections. The synthetic Mac
  fixture closes the algorithm contract but does not close physical-device,
  real-footage or long-video performance.

### PV-006 — Validate retained-page and waveform-cache performance on iPad

- On the installed candidate, exercise settled playback, rapid bidirectional
  direct-touch and trackpad drag, pinch release and a memory-pressure
  contraction with representative long media. Verify no blank lane, stale
  raster, frame drift or visible resolution downgrade.
- Join `waveform_surface_state` and `materialization_window_resolve` by
  `retained_page_generation`, `retained_frame_lower` and
  `retained_frame_upper`. The ruler/waveform host, subtitle GPU page and
  subtitle materialization interval must report the same capacity and packet
  boundary, including immediate contraction under pressure and stable capacity
  during ordinary interaction.
- Preserve cold extraction, memory-hit and disk-hit `waveform_loaded` rows.
  Confirm `cache_work_main_thread=false`, bounded
  `in_flight_extraction_count`, resident and eviction bytes, mapped-read and
  atomic-write latency, prune counts, I/O failure status and actual stale-result
  rejection. A shared extraction must persist its result once per extraction.
- Retain the current-session device log and motion recording. Installation and
  version/SHA readback alone do not close this physical behavior gate.
- Candidate 349 also changed three waveform/track behaviors that only simulator
  compilation and existing suites have seen. Observe each on the installed
  build: a nil Metal drawable replays the latest presentation once per
  generation (a paused waveform converges without a new input); a resident
  buffer result dropped because the adaptive byte limit moved is prepared again
  at the current limit (speech overlay appears after a memory-pressure change);
  and backgrounding during a boundary drag or selection move cancels the preview
  and leaves the next sweep selectable.

### PV-007 — Physically validate Clip Reorder scrolling and delayed lift

- Source implementation is complete: the thumbnail strip, upper empty region
  and lower seek bar share one bounded filmstrip position; a clip lifts only
  after a fixed 0.5-second press; changed thumbnails show their original
  one-based position; and Reset restores the entry order without leaving or
  committing the session. Thumbnail work is visible-first, concurrency-bounded
  and decoded to stable actual-render-size buckets; every clip keeps its first
  subtitle column; touch-down selection no longer recenters or owns the
  following horizontal swipe; and an actively lifted clip uses the semantic red
  movement border. Clip Reorder hides the main playback widget for the full mode
  lifetime without changing the stored Top/Bottom setting; normal Bottom
  playback remains inside the touchpad with its mirrored 10pt margin, and the
  filmstrip top aligns to the special-buttons start line.
- On the same installed iPad and iPhone candidate, validate slow and fast
  horizontal swipes beginning on selected and unselected thumbnails, subtitle
  columns and the upper region; stationary selection; the exact lift threshold
  and red-border transition; seek tracking; direction reversal; first/last
  bounds; edge auto-scroll; first-visible thumbnail latency and zero persistent
  blanks; 213-clip responsiveness; first-subtitle alignment; compact-width
  layout.
- Playback evidence: while Clip Reorder is active, confirm the main playback
  widget stays hidden for the entire mode and the stored Top/Bottom setting is
  unchanged; after exit, confirm normal Bottom playback is inside the touchpad
  with the mirrored 10pt margin.
- Filmstrip geometry evidence: confirm the thumbnail top edge aligns with the
  special-buttons start line on both device classes while preserving the
  existing seek, lift, scroll and Reset/Confirm behavior.
- Confirm Reset is disabled before a change and during an active lift, restores
  the entry order and stable selection without document, Undo or save mutation,
  and leaves Confirm as the single commit. Installation or build success alone
  does not close this physical touch gate.

## Bug

### BUG-002 — Physically close similar-speaker A/B quality

- The source and simulator lane is complete: the device harness requires an
  explicit built-in or FluidAudio engine and paired ground truth, records full
  engine/model provenance, scores speaker ids after permutation matching,
  requires complete labeled-sample coverage, preserves canonical subtitle
  truth and cancels a timed-out run. Do not replace these gates with a selected
  model label or an arbitrary accuracy threshold.
- Run both engines on the same representative two-similar-voice media and
  labeled sidecar on one candidate SHA/build. Retain the logs and compare
  separation confidence, cluster scores, minority-window share, assigned and
  unassigned samples, permutation-invariant accuracy, false merges/splits,
  elapsed time, memory and thermal state.
- Close this item only when each log proves the requested engine actually ran,
  ground-truth measurement is complete, subtitle text/order/ids/timing remain
  exact and the representative failure is characterized well enough to accept
  the current policy or approve a separate policy change.

### BUG-003 — Physically close reopened-project video-info diagnostics

- The source and simulator lane is complete: an unread reopened presentation
  emits `video_info_opened` as pending, then one
  `video_info_metadata_reconciled` event from the exact displayed rows. Missing
  source references fail closed as unavailable, and dismissing during a read can
  restart without leaving the popup on `Checking…`. Public diagnostics mask the
  displayed-row payload and exact location while internal device proof keeps
  the values needed for comparison.
- Reopen a representative saved project on the installed iPad candidate and
  compare the visible container, codec, bitrate, pixel/color, HDR and audio rows
  with the reconciled event from the same popup session. Also dismiss during one
  read, reopen and confirm the metadata settles exactly once.
- Close this item only after a fresh same-candidate log proves there is no stale
  `status=ok` empty snapshot, no indefinite pending state and no disagreement
  between the visible rows and recorded snapshot.

### BUG-004 — Physically close the unified Learning popup

- The source and simulator lane is complete: Settings and Learning consume one
  `PrimaryEditorPopupLayout` contract for compact/regular size, panel inset,
  stack density, header/footer geometry, scroll budget and shared scrim/chrome.
  Focused layout, source and host tests preserve Learning actions, state and
  accessibility routing.
- On the same candidate, open Settings and Learning on one physical iPad and
  iPhone. Compare their measured panel geometry and chrome within each device
  class; verify rotation/compact constraints, scroll-to-last-row reachability,
  footer clearance, close control, tap targets and keyboard/safe-area behavior.
- Close this item only when the physical pair has matching geometry and chrome
  without clipped content or a regular-size fallback on compact width.

### BUG-005 — Stabilize the parallel Swift Testing lane and refresh the regression baseline

- A full parallel `TaptionTests` run (8,053 Swift Testing tests) still fails on
  tests that pass in the serial lane (`-parallel-testing-enabled NO`):
  `focusRetryClaimsFirstResponderAfterDelayedWindowAttachment`,
  `focusRetrySuppressesStaleQueuedRefocusAfterExplicitKeyboardHide`,
  `idleMainActorReportsNoStall`, `outputPreparationProgressAndCenteredLogStayLiveUntilDelivery`,
  `timeoutCancelsPendingMetadataRead`,
  `twentyDistinctThirtyMillisecondResolvesWaitAtMostCeilNOverWidthInTurn`,
  `thirtyMinuteThousandSubtitleReorderKeepsEveryCueWithItsClip`, plus the
  already-baselined queue tests. They wait on the main actor or wall-clock
  budgets and starve under parallel load. `fullSourceExtractionFillsProducerOnceAndPersistsBundleAsset`
  (`.notAssembled`) fails intermittently on its own.
- Done: 13 timing-sensitive tests carry `.tags(.timingSensitive)` and run in the
  serial lane (`ios/Scripts/run_timing_sensitive_tests.sh`): 12/13 pass serially.
  A parallel `TaptionTests` run that skips them passed: 8,040 Swift Testing
  tests, 0 failures; XCTest 665, 0 failures (`ios/Reports/BUG005/full2.log`).
  Left: `thirtyMinuteThousandSubtitleReorderKeepsEveryCueWithItsClip` misses its
  4.167 ms p95 budget under machine load (4.24 ms at load 26, passed once idle);
  re-measure on a quiet Mac, then decide whether the budget is a product
  requirement. `fullSourceExtractionFillsProducerOnceAndPersistsBundleAsset` is
  not a scheduling failure and stays open.
- Close when each is either made independent of scheduling (injected clock or
  isolated actor) or moved to a documented serial lane, and a same-revision full
  parallel run reports zero failures outside an updated
  `ios/Reports/PKG015F504/b2b/baseline-preexisting-failures.txt`. XCTest already
  runs 665 tests with zero failures; do not weaken assertions to pass.

### BUG-006 — Measure suspected launch and lifecycle costs before changing them

- Review found, but did not measure, these: `TaptionApp.init` runs the file-layout
  migration, font catalog reload and E5RT purge synchronously before the first
  frame; `ContentViewModel.deinit` never cancels several long tasks and
  `ContentViewModel+AutoCaptionMenuRun.swift` holds `self` strongly across a run
  (batch worker models); 22 `@Published betaDeviceTest*` probes sit unguarded
  in the shipping model; the playback refresh in `TimelineViewportCanvas` writes
  `localPlayheadFrame` from an unordered `DispatchQueue.main.async` (at most one
  frame stale; a naive guard risks the earlier frozen-initial-window bug).
- Static inventory (2026-10-20, not a measurement): 19 `Task` properties in the
  `ContentViewModel` files are not named in `deinit`, among them
  `combinedAutoCaptionMenuRunTask`, `combinedAutoCaptionConcurrentCutAnalysisTask`,
  `sourceSubtitleRecognitionTask`, `subtitleLintRefreshTask`,
  `playbackVisualActivationTask`. Save/export tasks (`projectSaveTask`,
  `explicitProjectSaveTask`, `taptionProjectExportTask`) may be left running on
  purpose so a save finishes. Prove a leak with a deallocation test per task
  before cancelling any.
- Fixed for the batch worker (2026-10-20, commit `5de6939e7`): a released
  `ContentViewModel` outlived its combined auto-caption run because the run task's
  `guard let self` retains it and `deinit` never runs. `BatchCaptionQueueProcessingAdapter`
  now stops the worker run in its own `deinit`.
  `BatchCaptionQueueAdapterReleaseTests` fails without that line and passes with it;
  `ContentViewModelReleasedModelRunTests` keeps the direct-model case as a
  `withKnownIssue` (the editor model's own run still retains it until the run ends).
  Serial simulator run of the five related suites: 26 tests passed, 1 known issue
  (`ios/Reports/BUG006/reg1.log`). Editor model: `ContentView` owns it as a
  `@StateObject`, so it is released only when its scene is discarded; a run in
  flight then finishes before the model is freed. That is bounded work, so it is
  left as the documented known issue; revisit only if multi-window scene teardown
  during a run shows up in a measurement. Static classification of the other task
  properties (2026-10-20): 14 capture `[weak self]` (timing, recognition, lint,
  playback activation, hydration, autosave backup, footer wait, usage refresh) or
  resolve it only for work that should finish (project save/export, Luma
  preparation); `sourceSubtitleRecognitionTask` runs a scheduler that does not
  hold the model; `projectBrowserDeletionTask` captures `self` but must complete
  its deletions. None of them shows the run-task shape (a long `guard let self`
  body), so no deallocation test is warranted without a new measurement.
- Measure launch time to first frame on a large store, a leaked batch worker
  model, and `objectWillChange` churn from the probes. Change only what a
  measurement shows; keep each as its own reviewable change.

## Performance

Physical performance gates belong under Physical verification; the current
retained-page and waveform-cache gate is `PV-006`. Open build-cost outcomes
(none changes shipped behavior; each needs a Release archive plus the dependency
graph report and `Scripts/validate_version.sh` before it lands):

### PERF-001 — Trim build and test link surface

- `TaptionTests` re-links all 18 package products although it runs inside
  `Taption.app`; trim the products the tests do not import, and prove no
  "implemented in both" warnings and the same executed-test counts.
- Link survey (2026-10-20, read-only): `TaptionTests` links 19 package products
  and no test file imports `TaptionAvatarPolicy` or `TaptionAOMCodecs`; the other
  17 are imported. Those two are the only trim candidates, so the saving is small.
  Prove removal with a test build free of "implemented in both" warnings and the
  same executed-test counts before changing the project file.
- The single `#huggingFaceTokenizerLoader()` call in `LocalLLMRuntime.swift`
  pulls the swift-syntax macro plugin into app and archive builds. Replace it
  with a hand-written loader only if the LocalLLM runtime tests and a Release
  archive match the macro's tokenizer behavior.
- `Packages/TaptionCutAnalysisRuntime/Candidates/1.3.4` holds about 4.4 MB of
  tracked blobs beside the live xcframework; remove it from HEAD only after the
  xcframework build script test and the CODEMAP note agree.

## Feature

Feature implementation is frozen until all Release blocker outcomes close
unless the owner explicitly changes priority. Every new feature must first satisfy
`docs/project_reference/FEATURE_BOUNDARIES.md`.

### FEAT-001 — Theme and editor-chrome polish

- Consolidate the planned theme-specific contrast, restrained accent usage,
  warm-neutral surface hierarchy, waveform identity, typography hierarchy and
  shared transport/bottom-menu component treatment under one palette and
  metrics ownership change. Preserve interaction, hit targets, accessibility
  and shared iPad/iPhone behavior.

### FEAT-002 — iPhone portrait editing restructure

- Landed in source (IPHN019A1, commits `e953c237f`, `11db542be`, `72c19b96e`,
  `0e1a8118d`; iPad and landscape unchanged): phone bottom sheets, collapsible
  six/nine-button transport pill with the key column always visible, pill
  anchored above the touch widget, three guaranteed subtitle rows plus a
  preview-height handle (one row per step), centered preview that runs through
  the status-bar strip with the top rail floating over it, smaller time tags,
  save/export/undo/redo tab icons raised above the home-indicator gestures,
  compact zoom strip in the touch-widget corner, splash logo at wordmark height.
- Still open: physical iPhone proof of all of it (the iPhone 11 Pro has the
  `0e1a8118d` development build but touch input did not reach the app; the
  stage 4 screens were only observed in the iPhone 17 simulator), VoiceOver and
  touch-target review, other iPhone sizes, keyboard-editing layout with the
  handle and extended editor, landscape, the subtitle list as a three-detent
  sheet, direct timeline pinch, and the Help guide captions/diagrams that
  describe the old key column and transport row.
- Define a reviewed iPad/iPhone role matrix before hiding or simplifying any
  advanced surface. Project data, edit meaning and reopen/export results remain
  identical; changing the current shared-public-behavior contract requires
  explicit owner approval and device-specific accessibility/QA evidence.

### FEAT-003 — Native LumaFusion package compatibility

- Implement or claim native package compatibility only from a vendor-documented
  schema or accepted user-owned sample. Prove relinked media and editable
  first/middle/last text and timing before shipping the claim.

### FEAT-004 — Pexels stock-video search and clip import

- Add optional manual search and caption-derived query suggestions, filters,
  preview, explicit selection, download progress/cancel and ordinary local-clip
  import. Keep network credentials out of the app and retain required source,
  creator and license metadata.
- Automatic insertion, picture-in-picture, multi-track editing and generative
  ranking remain separate scopes requiring explicit approval.

### FEAT-005 — Add a canonical Transcript domain

- Preserve recognition model/version/provenance, language and word-level text,
  start/end frame, confidence, speaker and alternatives independently from
  editable subtitle segmentation and styling.
- Persist recognition engine, model hash/version, word-timing source, VAD
  source and speaker source so STT1/STT2 candidates can be compared without
  silently merging or replacing the original evidence. Route uncertain words
  and provenance mismatches into FEAT-006 Review.
- Derive Subtitle tracks, edit decisions, Script, Translation and Word Motion
  from immutable Transcript snapshots without destroying the original speech
  evidence when a subtitle is edited.

### FEAT-006 — Unify Review, QC, glossary and AI Cleanup candidates

- Build one sequential Review queue over existing lint, damage-scan, overlap,
  recognition-confidence, timing and speaker evidence, then add missing CPS,
  line length/count, gap, safe-area, cut-crossing and terminology checks.
- Add candidate-only detection for Korean filler words, repeated speech and
  user-configurable long silence thresholds. Each finding must show its exact
  time/frame, transcript evidence or duration, confidence and optional speaker,
  then offer play, explicitly approved remove/shorten, keep or ignore-and-next.
- AI must never modify the timeline by itself. It may recommend removal, B-roll,
  a cut transition or scene separation, but only an explicit user action may
  route a finding into FEAT-007's reversible edit-decision path. A deterministic
  automatic fix is still user-invoked and must preview its affected range.
- Reuse one project glossary for STT correction, search, translation and TTS
  pronunciation. Speaker-specific Cleanup filtering may follow the same
  candidate contract; automatic rough cut, Storyboard and Voice Timing linkage
  remain deferred until the owner separately approves them.

### FEAT-007 — Non-destructive transcript-based video cleanup

- Convert approved transcript sentence deletion, long-silence shortening,
  filler-word removal and repeated-take selection into reversible edit
  decisions rather than destructive media writes.
- Show affected frames and before/after duration, support individual and batch
  application, and preserve exact VAD/cut/frame boundaries and undo. Never
  interpret detection confidence alone as approval to edit.

### FEAT-008 — Deliver Word Motion v1

- Start with word timestamps, active-word highlighting, numeric/amount/brand
  emphasis, a bounded motion-preset set, word-level color/size/font overrides,
  saved style presets and glossary-driven preset assignment.
- Defer free paths, 3D, Pencil handwriting, stroke animation and arbitrary
  asset substitution to FEAT-020 and FEAT-021 until this packet-based first
  phase passes timeline, export, memory and Reduce Motion gates.

### FEAT-009 — Add a user-facing Media Manager

- Consolidate existing recovery routes into Missing Media, Relink Media,
  managed-media copy, proxy copy, unused-media cleanup and cache-size controls.
  Offer filename, duration, geometry and content-identity candidates without
  silently accepting the wrong asset.
- Support Photos, Files and external SSD sources while preserving security
  scope and the native package's external-versus-managed media choice.

### FEAT-010 — Expand reliable export profiles and media contracts

- Add explicit original, YouTube, vertical, square, H.264, HEVC,
  intermediate-quality, transparent-caption, subtitle-only, Final Cut and
  LumaFusion handoff profiles only where the receiving format is proven.
- Define VFR/PTS, HDR/color transfer/bit depth, audio format/loudness, free-space
  preflight, background interruption and partial-file recovery contracts before
  exposing each profile.

### FEAT-011 — Add limited audio lanes and pluggable voice synthesis

- Keep FINALiER bounded to Original Audio, Narration/Recorded Voice, AI Voice
  and Music/SFX lanes with owned mute/solo, gain, fades, normalization, limiter
  and music ducking semantics; do not expand into a general-purpose multitrack
  NLE.
- Model noise reduction and voice enhancement as optional, non-destructive,
  versioned effects with bypass, preview and export parity. Never replace or
  rewrite the original recording to apply an audio finishing operation.
- Place preset, cloned-local, cloned-remote and system-fallback providers behind
  `VoiceSynthesisEngine`. Persist consented `VoiceProfile` provenance and route
  generated audio through the owned Voice Clip installation path.
- Add Korean number/date/unit/proper-name normalization, sentence or bounded
  duration chunking, silence/crossfade assembly and deterministic cache keys.
  Provider selection remains blocked on EXP-002.

### FEAT-012 — Add consented support diagnostics export

- Keep diagnostics local by default. A user-initiated support package may
  include version/SHA, device/OS, model versions, resource state, error codes
  and count/hash-only project structure after the user reviews and consents.
- Exclude media, subtitle/transcript text and voice references. Support upload
  cancellation, server retention disclosure and local/server deletion.

### FEAT-013 — Incrementally extract legacy feature Stores

- Move project, media, timeline, transcript, subtitle, speech-analysis,
  speaker, style, motion, audio and export state out of shared mutable
  `ContentViewModel` ownership only when the matching approved feature or
  reproduced bug requires that boundary.
- Each extraction must introduce explicit commands, immutable generated
  snapshots, cancellation and stale-result ownership, persistence compatibility
  and focused tests before removing the old path. Do not perform a whole-app
  rewrite or mix extraction with unrelated UI changes.

### FEAT-014 — Add reusable Style Presets and Brand Kit

- Store reviewed caption typography, color, background, speaker treatment,
  safe-area and Word Motion defaults as reusable project-independent presets.
- A Brand Kit must remain editable, versioned and portable without rewriting
  canonical subtitle text or timing. Preview, project reopen, video burn-in and
  professional-editor export must resolve the same preset generation.

### FEAT-015 — Add independent Translation tracks

- Derive each language track from a named Transcript or Subtitle source while
  preserving the original text, word timing, speaker identity, provenance and
  user edits. Never overwrite the source track with a translated result.
- Support per-segment review, glossary reuse, stale-source detection, explicit
  retranslation and export-language selection. Local processing remains the
  default; any remote provider requires separate consent, privacy and license
  approval.

### FEAT-016 — Complete editor accessibility

- Provide VoiceOver subtitle navigation and frame-adjustment actions, complete
  keyboard-only editing, Switch Control hit targets, high-contrast and
  non-color-only state, and an explicit Dynamic Type support range.
- Reduce Motion must preserve edit meaning while disabling or simplifying
  motion-caption previews. Canvas and Metal surfaces require equivalent
  accessibility elements and ordered Review-queue navigation on iPad and
  iPhone.

### FEAT-017 — Add an offline review package

- Export a self-contained, privacy-preserving review artifact with proxy or
  owner-approved media, captions, timecoded findings and comments that can be
  reviewed without a FINALiER cloud account.
- Reimport comments through stable project and segment identities, show
  conflicts instead of overwriting newer edits, and exclude source media or
  transcript content unless the owner explicitly selected it for the package.

### FEAT-018 — Defer Storyboard and Publishing handoff until core stability

- After project durability, Transcript, Review, text-based editing and Word
  Motion are stable, derive storyboard cards and publishing metadata from
  immutable project snapshots without becoming a second project authority.
- First scope is an exportable handoff package and platform-ready metadata.
  Direct account connection, upload, scheduling, cloud collaboration and
  generative video remain separate scopes requiring explicit owner approval.

### FEAT-019 — Add independent Script, Recording and Voice Timing domains

- Keep Script separate from Subtitle and Transcript so narration edits never
  overwrite the recognized speech record or the displayed caption track.
- Recording must own capture sessions, permissions, interruption recovery and
  alternate takes, countdown, live waveform, replace, trim and preview.
  Voice Timing/VoiceFit must align an approved recorded or generated Voice Clip
  to a target range without silently changing canonical transcript, subtitle or
  timeline timing. Prefer silence, phrase-pause and sentence-break adjustment
  before a bounded speech-rate change; never use whole-clip speed stretch as
  the default fit policy.
- Route recording and synthesis through explicit provider/runtime boundaries,
  immutable handoff artifacts and focused reopen, cancellation, memory and
  frame-accuracy proof before exposing the workflow publicly.

### FEAT-020 — Add advanced Word Motion paths and per-word animation

- Extend the v1 word packet with exact start/end frames, style, effect, energy
  and animation metadata. Support bounded per-word position, rotation, scale,
  entry and exit motion paths while preserving one canonical frame-to-X map.
- Touch, trackpad and Pencil manipulation must publish transient presentation
  state on every input frame and commit document, undo and save state once on
  release. Reopen, preview and export must resolve the same generation.
- Gate free-path editing and richer effects on timeline performance, memory,
  accessibility and Reduce Motion behavior; 3D remains a separately approved
  extension rather than part of the first advanced phase.

### FEAT-021 — Add Pencil handwriting and reusable keyword assets

- Provide guided Apple Pencil capture for word or partial-word vector assets,
  preserve editable stroke order, and allow reviewed keyword assets to be
  recommended or explicitly substituted without changing canonical text.
- Support reusable asset metadata, alignment guides, style/effect assignment,
  deterministic project packaging and collision-safe import. Stroke animation
  must reproduce the stored order and timing in preview, reopen and export.
- Keep automatic replacement opt-in and reversible, with keyboard, VoiceOver,
  memory-pressure and unsupported-device fallbacks defined before release.

### FEAT-022 — Add a structured Custom AI Avatar Pack workflow

- The implemented foundation owns strict 1,800-by-1,800, 5-by-5 Talking and
  Expression sheets, 360-pixel circular-safe tiles, Talking-only registration,
  optional Expression data, immutable content-fingerprint versions, the
  `고정 / 말하기` modes and deterministic 1-through-25 preview/talking order.
  `Avatars/Talking` with optional same-named `Avatars/Expression` import,
  approved built-ins, project embedding, cue-level manual performance, slow
  FCPXML reopen and video export now share this identity.
- Complete arbitrary-square import and normalization without assuming a fixed
  source resolution. Add orientation correction, logical 5-by-5 splitting,
  subject/crop/boundary diagnostics and a preview with non-destructive scale,
  X/Y adjustment, reset and individual tile replacement.
- Keep Avatar Generation separate from Avatar Processing and Pack Management.
  Add versioned reference sheets, style-specific provider-neutral prompts,
  copy/save guidance and disclosure without requiring one external provider or
  uploading the original identity photo from FINALiER.
- Define the reusable `.taptionavatar` library contract for rename, duplicate,
  delete, import and export. Preserve immutable versions referenced by projects
  and add migration coverage before exposing cross-device pack sharing.
- Close the remaining power-loss window between committing the main project
  manifest and replacing `AvatarCharacters` by moving the complete `.assets`
  generation to one recoverable directory transaction. Synchronous failures
  already roll back canonical project files and discard staged avatar data.
- Add subtitle intent/emphasis and VAD/audio-energy role selection only after
  the import/library transaction is proven. Keep semantic-role output,
  silence-neutral behavior and per-subtitle override without changing
  canonical subtitle or audio truth.
- Before public release, collect representative iPad and iPhone proof for
  import, reopen, export, memory pressure, thermal behavior, accessibility and
  provider/source/reference licensing. Automated policy, persistence, export,
  performance and malformed-sheet coverage does not replace those device gates.

### FEAT-023 — Build the Word Motion Composition and reusable asset layer

- Derive stable `WordSlot` presentation objects from FEAT-005 Transcript words
  without mutating recognition evidence. Each slot owns exact start/end frames,
  confidence and energy references plus position, size, rotation, scale,
  anchor, opacity, shadow, stroke, inherited sentence style and explicit
  word-level overrides.
- Store entry, active and exit motion as frame-addressed tracks. Free motion
  paths use editable Bezier geometry; waveform energy may drive only bounded,
  previewable parameters. A timing or energy change must invalidate the exact
  dependent generation rather than silently shifting canonical words.
- Build a versioned Motion Library over the FEAT-008/020 primitives, beginning
  with a small proven set such as Bounce, Slide, Elastic, Pop, Typewriter, Wave,
  Orbit, Follow Path and Handwriting. Templates expose parameters and Reduce
  Motion alternatives instead of baking opaque animation output.
- Extend FEAT-021 assets into reusable Word, Word Group and Sentence
  compositions that can include handwriting paths, style, motion and effects.
  Define link-versus-copy semantics, project-independent identity, versioning,
  collision-safe import and an explicit update preview before changing an
  existing project's composition.
- Offer rule-based candidates first for number, price, brand, person, place,
  warning and highlight roles. A later LLM adapter may explain and rank motion,
  map, logo or card suggestions, but it must preserve provenance, never apply
  automatically and always allow accept, modify or ignore per occurrence.
- One immutable composition packet must drive editor preview, Metal/SwiftUI
  presentation, reopen and export so word geometry and timing cannot diverge
  between surfaces. Direct touch and Pencil changes publish transient state on
  every input frame and commit document, undo and save once on release.
- Deliver in phases: exact Word Slots and simple presets, then reusable group/
  sentence assets and recommendations. Particle systems, unrestricted 3D and
  scene-level documentary graphics remain separate resource-gated work under
  EXP-003. Named publishers are inspiration only; do not copy protected visual
  identity or advertise a third party's style as a FINALiER preset.

### FEAT-024 — Add language-aware Subtitle Reflow

- Derive a new Subtitle segmentation proposal from an immutable Transcript or
  existing Subtitle snapshot without changing its source. Support maximum
  characters per line, two-line limit, CPS, minimum/maximum display duration,
  minimum gap, punctuation, semantic phrase, cut boundary and speaker-change
  priorities.
- Use explicit language policies rather than one universal heuristic; begin
  with separately tested Korean and English rules and record the policy version
  that produced each proposal.
- Preview affected text, lines and exact frame ranges before applying. Preserve
  user locks, speaker identity and canonical media boundaries, create one undo
  transaction, and route unresolved overlap, timing, CPS and line-break findings
  back to FEAT-006 Review.

### FEAT-025 — Complete a capability-driven TTS and Voice Profile workflow

- Build the user workflow only on FEAT-011's replaceable
  `VoiceSynthesisEngine`; provider selection remains owned by EXP-002. Expose
  voice, local/server mode, language, speed, pitch, emotion and streaming only
  when the effective engine capability proves support. Distinguish generation
  progress from actual playable PCM streaming.
- Add a guided Voice Profile enrollment flow with rights/consent disclosure,
  environment and microphone checks, prompted recording, SNR, clipping,
  silence, reverberation, speaker-count and duration validation, a generated
  test sentence and explicit user acceptance before saving the profile.
- Persist stable profile identity, type, language, engine/model version/hash,
  protected reference and derived-data locations, consent version/time,
  local/server processing mode, disclosure and license snapshot. Encrypt
  sensitive data, never include voice content in diagnostics, and make one
  irreversible delete remove reference, normalized audio, prompts, embeddings,
  temporary files, synthesis caches and confirmed server copies.
- Implement Script-to-Speech as normalized, pronunciation-aware, bounded
  sentence chunks routed through the existing Voice Clip/recording artifact
  installation path. Keep visible Script and Subtitle text unchanged; store
  separate Global, Project and Voice Profile pronunciation dictionaries with a
  deterministic precedence and support Korean numbers, dates, units, mixed
  proper names, URLs and user overrides.
- Link each generated sentence and word timing to stable Script, Subtitle and
  Voice Profile identities. Use engine timing when proven or an explicit
  forced-alignment result otherwise. Support selected-sentence preview,
  segment-only regeneration, changed-segment invalidation and a TTS-first mode
  that derives a proposed Subtitle/Word timeline from the generated audio
  without replacing existing tracks automatically.
- Key synthesis caches by normalized text, pronunciation, profile, engine,
  model version, language and supported controls. Preserve unaffected timeline
  placement when one segment regenerates, and route duration mismatch through
  FEAT-019 VoiceFit rather than applying unbounded speed changes.
- Reuse or extend the existing model lifecycle owner for download, pause,
  resume, integrity verification, delete, update and rollback. Every artifact
  records model ID/version, SHA-256, source, size, minimum app/device, separate
  code and weight licenses, output rights, attribution and redistribution
  duties; a provider label never establishes production approval.
- Acceptance requires preset and consented clone paths to prove preview/final
  parity, exact segment installation and reopen, cancellation, interruption,
  offline/fallback truth, first-audio latency, real-time factor, peak RSS,
  thermal and low-power behavior, memory return, long-form continuity, partial
  regeneration, deletion and current App Store archive/license gates on every
  supported device tier.

### FEAT-026 — Add multilingual Dubbing Tracks and Voice Library orchestration

- Derive each Dubbing Track from a named Script, Subtitle or FEAT-015
  Translation Track while preserving stable source segment IDs, language,
  speaker, Voice Profile, engine/model provenance and stale-source state. Never
  overwrite the original audio, source text or another language track.
- Provide a capability-driven Voice Library for installed preset voices and
  consented user profiles. Voice names and categories come from verified model
  manifests rather than fictional hard-coded voices; support preview, rename,
  duplicate semantics, irreversible delete and storage size. Treat profile
  export/import as protected identity data requiring encryption, rights
  confirmation and explicit disclosure before implementation.
- From a selected subtitle or script segment, offer Generate Voice, preview and
  explicit Replace, Append or Cancel choices. Store alternatives as versioned
  Voice Clips, preserve unaffected placement during regeneration, and apply
  FEAT-019 VoiceFit only after showing the proposed silence, pause, rate or
  downstream-boundary effect; never shift later subtitles automatically.
- Allow a user to map one approved Voice Profile to each diarized speaker and
  reuse that mapping across selected language tracks. Speaker identity may
  suggest a mapping but cannot enroll, clone or assign a voice without consent.
- Expose manual emotion and intensity only when supported by the effective
  engine. Later text-based emotion analysis remains a candidate suggestion with
  preview and per-segment override; it must not claim support from a model label
  or silently change approved delivery.
- Keep the default product route local-first and show Offline only after the
  selected engine actually runs without network access. Any remote synthesis
  requires explicit opt-in, transfer disclosure, cancellation and confirmed
  server deletion; it is not an invisible fallback from a failed local run.
- Generate the final mix through FEAT-011's bounded Original, Narration, AI
  Voice and Music/SFX lanes with non-destructive mute, solo, ducking and export
  parity. Multi-language reopen/export proof must cover source linkage, word
  timing, stale translation, model removal and missing Voice Profile recovery.
- Automatic facial lip-sync and a marketplace for sharing or selling cloned
  voices remain separate, explicitly approved scopes. Neither proceeds without
  identity verification, consent withdrawal, ownership, output rights,
  moderation, revocation, biometric-data handling and App Store policy review.

## Experiment

### EXP-001 — Opt-in speech-detail timeline visualization

- Use a separate worktree and Draft PR to evaluate a default-Off stack of Mel
  spectrogram, spectral-flux onset evidence, RMS envelope, existing waveform
  and an optional thin voice-state strip. It is an editing aid, not recognized
  words, speaker identity or a replacement for VAD/Whisper truth.
- Evaluate an optional Speech Rhythm View that compresses speech, silence,
  filler and emphasis into clearly differentiated bands and overlays only the
  Cleanup findings awaiting review. It must not replace the canonical waveform
  by default or imply that a candidate was accepted.
- Demand-driven analysis must reuse one bounded PCM/cache pipeline, remain off
  the main actor, preserve one frame mapping and leave Standard mode unchanged.
  Synthetic DSP tests prove math only; usefulness, alignment and resource cost
  require representative iPad/iPhone evidence before any merge decision.

### EXP-002 — Select replaceable Korean TTS providers

- Evaluate Supertonic 3 only as an isolated preset-local candidate because its
  official repository announced archival and support termination. Evaluate
  Qwen3-TTS Base as the remote voice-clone priority and a pinned native port as
  a high-end-iPad beta; evaluate Piper Plus only as a long-term FINALiER-owned
  Korean-model path and sherpa-onnx only as a replaceable ONNX runtime.
- Keep `AVSpeechSynthesizer` as an unapproved preview/fallback candidate until
  output rights are confirmed. Keep the owner-excluded providers in
  `.agents/skills/taption-speech-ai/references/tts-engine-candidates.md` out of
  source and model downloads.
- Keep Chatterbox as P2 research rather than the default local engine. Evaluate
  Nano and Multilingual variants separately and do not claim offline execution,
  emotion control, multilingual coverage or PCM streaming until the pinned
  native runtime and selected weights prove those exact capabilities.
- No candidate advances without separate code/weight/output-license proof,
  consent and deletion behavior, Korean quality, real-time factor, peak RSS,
  download size, cancellation, interruption, offline, thermal, long-form and
  App Store archive evidence.

### EXP-003 — Prototype Vox Studio AI as a text-to-motion documentary engine

- Treat `Vox Studio AI` and `Text to Motion Documentary` as working names that
  require trademark and brand-confusion review. Do not copy another publisher's
  protected visual identity or claim equivalent quality without measured proof.
- Start only after the current release blockers and FEAT-018's project,
  Transcript, Review, Word Motion and Storyboard prerequisites are stable. Use
  a separate worktree and Draft PR; this experiment must not redefine FINALiER
  Studio's shipping product or destabilize its subtitle editor.
- Accept a user script first, then evaluate provenance-preserving article URL,
  PDF, video-link transcript and generated-summary import. Separate the source
  into Hook, Problem, Background, Explanation, Evidence, Comparison and
  Conclusion; derive editable scenes, keywords, entities, numbers and evidence
  links without presenting inferred facts as source truth.
- Define one versioned, renderer-neutral Scene Graph as the canonical draft:
  background, camera, text, icons, images, maps, charts, diagrams, animation,
  audio, subtitles, timing, asset provenance and user locks. Generated scene
  drafts must remain editable, reversible and reproducible from pinned inputs.
- Map comparison, chronology, geography, quantitative data, structure,
  sequence, explanation and mechanism to bounded Split Screen, Timeline, Map,
  Chart, Diagram, Flow, Icon and Infographic templates. Maps, vector tiles,
  icons, photos, B-roll, fonts, music and effects must come through replaceable
  adapters with source, creator, license, attribution and download consent.
- Prototype camera and object motion as explicit tracks rather than destructive
  effects: zoom, pan, dolly, orbit, tilt, rotation and push; text, shape, SVG and
  image presets; numeric emphasis; parallax and depth only where the target
  device can preview and export deterministically.
- Reuse FEAT-011/019 voice artifacts and FEAT-008/020 Word Motion timing for TTS,
  subtitles and emphasized words. Music and effect sounds are recommendations
  with preview, mute, replacement and explicit application; never auto-publish
  or overwrite approved audio.
- Prove one rendering path and MP4/MOV export before evaluating Canvas, WebGL,
  Metal, Core Animation, Lottie, Rive or Remotion adapters. GIF, PNG sequence,
  SVG, HTML, Lottie/Rive and Final Cut, Premiere, Resolve, Motion or After
  Effects interchange require separate round-trip and format-ownership proof.
- Measure the `AI drafts 90%, user refines 10%` vision as scene acceptance rate,
  manual correction time, factual error rate, asset-license completeness,
  render determinism, peak memory, thermal cost and export success. The AI may
  generate an initial project, but the user remains the final editorial owner.

## Documentation drift

No documentation-drift outcome remains open after the current baseline audit.
If live source, the active release note or version policy diverges again, add
one named outcome here and remove it when corrected. Do not store a completed
cleanup diary or a transient shift handoff.
