# Compressed temporary-storage migration

- [ ] `TC9M4Q2K7P` Inventory every app-owned temporary-storage class on the
  current simulator and physical iPad before changing formats: workspace and
  export staging, decoded/render intermediates, audio/CAF and speech artifacts,
  waveform caches, thumbnails, analysis/model download fragments, logs and
  recoverable autosave generations. Attribute logical/allocated bytes, file
  count, lifetime, access pattern and orphan retention to the exact owner so the
  large-footprint cause is measured rather than assumed. Make every newly stored
  temporary artifact compressed at rest: treat already compressed media/model
  containers as compressed instead of wastefully nesting them, and use a
  versioned lossless streaming codec for compressible raw/structured artifacts.
  Preserve exact video frames, FPS, color/alpha, audio samples/timestamps,
  subtitle frames, project recovery data, file protection and backup-exclusion
  semantics. Centralize shared codec/header/checksum and atomic replacement
  behavior in the closest existing temporary-storage owner instead of adding
  per-feature wrappers. Compression/decompression, checksum and migration work
  must stay off the main actor, gesture, playback and export submission hot
  paths; keep bounded hot windows for random-access consumers and measure that
  240Hz editing and export throughput do not regress. Migrate every existing
  eligible file with a journaled, resumable, power/space-aware transaction:
  write a sibling compressed candidate, fsync and checksum/decode-verify it,
  atomically publish it, and only then remove the old file. Preserve originals
  on cancellation, crash, corruption, insufficient space or unsupported format,
  skip files currently in use, and support backward-compatible lazy reads plus
  retry/cleanup on the next safe launch. Add per-storage-class round-trip,
  legacy migration, interruption/resume, corruption rollback, low-space,
  cancellation, concurrent reader, memory/thermal and measured before/after disk
  regressions; report savings by owner and repeat the full inventory after
  migration before deleting any legacy format support.

# Attached fixture subtitle-sync and cut-boundary regression

- [ ] `VC9M4Q2K7P` Use the exact fixture
  `/Users/u_mo_c/Downloads/taption_test_sample_자막입힘.MP4` (current size
  `214,359` bytes) to reproduce two regressions on the currently connected
  physical iPad before changing source: Auto Caption cues do not match the
  spoken audio or the burned-in reference subtitles, and the red-to-green scene
  transition is not emitted as a cut boundary. Record the fixture checksum and
  decoded canonical frame/FPS truth, installed app version/build/SHA, exact UI
  actions, requested/effective speech language and learned-policy eligibility,
  then pull the matching app-container JSONL and console logs. For subtitle
  timing, correlate Whisper word/segment timestamps, VAD speech intervals,
  prepublish/final cue frames, 50:50 silence splitting and exact-cut priority;
  do not compensate with a global offset or re-enable unsupported-language
  LoRA/DL. For the cut miss, trace decoded red/green frame features, candidate
  scores, thresholds, candidate suppression/deduplication and final publication;
  do not globally relax detection thresholds. Establish competing hypotheses
  from the device evidence, fix only the proven speech/cut owners, and add this
  exact fixture as focused frame-gold regressions before repeating both flows on
  the same iPad. Deduplicate execution with `EN8V5Q2K7P` and `CA8M4Q2K7P` while
  retaining this fixture-specific acceptance evidence.

# Physical iPad cut-analysis launch regression

- [ ] `CA8M4Q2K7P` On the freshly installed physical-iPad candidate
  `00.01.56 (157)` at `55e7a2d7f8c9`, reproduce Cut Analysis starting from the
  current project. The reported symptom is that the full screen changes color
  but analysis never starts or completes. Capture the exact tap sequence,
  current app-container and console logs, job/progress state, resource and power
  gates, model availability, media preflight, overlay ownership and cancellation
  state. Distinguish a blocked precondition, invisible running job, stuck modal
  overlay and runtime failure; fix only the proven owner, then run focused
  simulator tests and repeat the same physical-device flow with visible progress
  and generated cut results.

# Language-gated Whisper and VAD timing

- [ ] `EN8V5Q2K7P` English subtitle total duration is now bounded correctly but
  individual cue timing is substantially misaligned. Keep learned LoRA and DL
  independently fail-closed: apply each only when a valid, release-eligible
  artifact exists for the resolved language, and skip it completely otherwise.
  For unsupported languages such as English, derive cue timing from Whisper
  word/segment timestamps plus VAD speech boundaries without learned duration or
  DL timing mutation. Preserve exact-cut final priority and the existing 50:50
  midpoint split between adjacent subtitle boundaries when the shared silence
  interval is eligible. Add English real-fixture timing parity and language
  matrix regressions for Korean learned artifacts, unsupported languages,
  Whisper/VAD boundary selection, 50:50 midpoint, exact-cut priority, save/reopen
  and SRT/FCPXML frame parity.

# Auto Caption stop clears global progress

- [ ] `AC8P4Q2K7M` After Auto Caption starts, pressing Stop must synchronously
  cancel the active caption job and remove its global progress bar, progress
  value and status presentation before the stop callback returns. Do not hide
  progress owned by another active operation, and prevent late worker or
  cancellation callbacks from restoring the stopped Auto Caption progress.
  Preserve cancellation cleanup and any already committed subtitle result, then
  add focused start-stop, late-callback, repeated-stop and cross-operation
  progress-ownership regressions.

# Unified Auto Caption, VAD and Cut Analysis start buttons

- [ ] `AB9M4Q2K7P` In Auto Caption > Auto Caption, make the lower-trailing
  `자동 자막 시작` action use the same rendered and interaction contract as
  `VAD 시작` and `컷 분석 시작`. First compare the three current call sites and
  identify the exact drift in component ownership, semantic fill/foreground,
  border/corner treatment, height, padding, hit target, disabled/loading state
  and trailing placement; then route all three through the proven shared button
  owner without changing their actions, progress or availability gates. The
  current Korean catalog incorrectly renders `컷분석 시작`; correct its authored
  source in `Language/screens/video_analysis.json` to `컷 분석 시작` and
  regenerate the localization outputs instead of editing generated strings or
  hard-coding Swift. Add iPad, compact, Dynamic Type, enabled/disabled/loading,
  localization and three-button visual-contract regressions.

# Unified subtitle-style, Auto Caption and Settings menu layout

- [ ] `UI8S4Q2K7M` + `SG9M4Q2K7P` Make the title baseline, title-to-tab vertical
  gap and first tab-row position identical across Subtitle Style, Auto Caption
  and Settings. The latest observed defect is that Subtitle Style's `자막 스타일`
  title has a different gap above its tab menu than the other two screens, so
  first capture and compare the rendered frames and trace the exact divergent
  owner among the outer stack spacing, title padding, tab-strip padding and any
  conditional description placeholder. Use one existing semantic layout value
  or shared owner for the proven gap; do not hide the mismatch with per-screen
  negative offsets. Remove the explanatory text below `자동 자막` as previously
  requested, preserve existing menu actions and theme behavior, and add iPad,
  compact, Dynamic Type and title-to-first-tab geometry regressions.

# Save failure blocks Home navigation

- [ ] `PS8L4Q2K7M` Read the newest local physical-iPad app-container and iCloud
  logs for candidate `00.01.56 (157)` and reproduce the reported flow where a
  project save fails and the editor does not return Home. Correlate the save
  request/result, error presentation, dirty-project decision, navigation intent,
  modal/overlay ownership and callback ordering. Preserve the failed project and
  expose the save error, but ensure the explicit Home action reaches its defined
  failure policy instead of remaining stuck in the editor. Add focused save
  failure, retry, discard/cancel if applicable, repeated Home, callback-visibility
  and project-data preservation regressions, then repeat the physical flow and
  read back the resulting logs.

# Build 148 video-export thermal regression

- [ ] `EN18HOT148` The matching iCloud log proves build `148`, version
  `00.01.47`, SHA `deb68b6ee505`, and a `2,423,990 ms` 3840x2160 HEVC export
  using `com.apple.videotoolbox.videoencoder.hevc` with hardware enabled.
  Named stages total only about `780,847 ms`; roughly `1,643,143 ms` was
  unclassified writer-readiness waiting while pixel conversion alone consumed
  `121,941 ms`. The current renderer now records `writer_backpressure` around
  that wait. Repeat the same fixture/settings on physical iPad and classify
  elapsed time, peak memory and thermal behavior; simulator timing cannot close
  the reported heat regression.

# Encoded-video optimization physical gate

- [ ] `TE18ENGIN1` The Studio export path now adopts the first-party Taption
  Encoder performance boundary from private repository
  `yongyeonyu/taption-encoder` at
  `1fab2e446ce2d0f6a19774bc8c4568fe9226925a`: bounded asynchronous frame
  submission, source-frame-count scheduling and cooperative writer
  backpressure. Studio retains strict hardware confirmation, cancellation,
  color/HDR/alpha, audio, layered composition and project/frame ownership. The
  repository has no root license file, so provenance is recorded as same-owner
  first-party reuse. Build `151` passed a 640x360 physical-iPad HEVC export with
  the effective Apple hardware encoder, audio/duration/cancellation parity,
  nominal thermal state and all new stage keys. Its `831.5 MB` peak RSS and
  `8,937 ms` render time are not comparable to the missing 4K fixture. Require
  same-fixture physical-iPad parity, elapsed time, peak-memory and thermal
  evidence before accepting the migration.

- [ ] `GH18ENCOPT` The current GitHub revision/license audit and the narrow
  first-party VideoToolbox change are recorded under
  `.agents/skills/taption-validate-change/references/`. After an approved iPad
  install, run repeated same-fixture H.264, HEVC, HDR/10-bit and alpha exports;
  accept the optimization only if total or named-stage time improves without
  higher peak memory, thermal regression or pixel/color/alpha mismatch.

# Auto Caption power physical gate

- [ ] `VAD18MID50` and `VAD18DLMID` source work is complete: the completed STT1
  preview and final publication now use a verified DL boundary inside the two
  VAD lines first, otherwise their canonical integer-frame midpoint (`50:50`).
  Generic learned duration/CPS timing and exact-cut snapping remain final-only,
  and 78 focused/regression simulator tests pass. After an approved install,
  verify the shared boundary, persistence and DL/midpoint provenance on a real
  physical-iPad VAD gap.
- [ ] `AC18LOGBUG` The current source now routes an explicit speech-language
  setting as a hard pin and Automatic from the iPad primary language, rebuilds
  an unreadable shared CAF on an immediate restart, and clamps generated cues
  to the media window. Focused and timing regression tests pass. After an
  approved install, verify the 8-second English `Welcome to Taption` fixture in
  Automatic with English first in iPad Languages, an explicit Korean override,
  stop/immediate restart, and a final cue that never exceeds the media end.
- [ ] `AC18POWER0` Implementation and focused source/simulator tests are
  complete. After an approved install, verify the localized prompt appears
  before Auto Caption creates a job on battery and unknown power, Continue on
  Battery starts a cancellable run, Cancel creates no job, and charging/full
  starts without the battery prompt.
- [ ] `AC18CUTZER` Implementation and policy tests are complete. On the same
  physical run, verify configured `+1...+10` is shown and logged as effective
  `0` on battery/unknown, `-10...0` is unchanged, external power retains the
  configured value, and the stored preference plus existing cut boundaries are
  unchanged after completion.

# Remaining physical-device interaction gate

- [ ] `LOG6P4N8Q2` Build `151` is installed and independently read back on the
  iPad. Its automated model fixture passed boundary resize and whole-segment
  move, while the overall fixture remains a harness failure in unrelated
  legacy L-handle and gap-index checks. Physically reproduce dissolve-aware clip
  cut, hard-cut-only split, new-boundary dissolve creation, equal-delta subtitle
  ripple, duration-only single-segment edits, black-tail silence, same-gesture
  move reversal, Special-button hold movement, post-move playhead/highlight
  alignment, move-then-dissolve-then-`I`, chapter popup geometry, centered time
  popup, fullscreen seek and original-source fullscreen. Read the current app
  container afterward and verify projected/canonical cut frames, transition
  input source/topology revision, subtitle timing commit, retained-presentation
  revision and drag-direction events separately from build/install evidence.

# Encoded-video physical-device performance gate

- [ ] `ENC7H3M9Q2`, `EX9H2A7Q4M`, `VQ8M3K6R2P`, `EN8F4S2Q7M` After the current
  parallel source work is frozen into one clean candidate, export the same
  representative 4K fixture as H.264 and HEVC on iPad, then export a selected
  full-canvas HEVC-alpha subtitle track. Confirm SDR remains BT.709 rather than
  being promoted by the literal `SDR`, real HLG/PQ remains HDR, the contributing
  clip quality envelope is retained, eligible unchanged audio is packet
  passthrough with matching PTS/layout/sample rate, and edited audio is explicitly
  classified AAC fallback with no cut click. Confirm the effective VideoToolbox
  encoder ID and hardware flag, Metal compositor, direct compression-pool render,
  overlapping audio pump, stage timings, cancellation, duration, alpha,
  aspect/resolution, peak memory and thermal parity. Force the
  hardware-unavailable route once and confirm the localized notice is shown and
  no encode or output file starts. Compare elapsed time against the build 143
  baseline of `551,936 ms`; build `151` still has only the smaller 640x360 proof.

# Subtitle translation and black-tail physical gate

- [ ] `ST18RIPBLK`, `ST18BOUND0` On the next clean physical-iPad candidate,
  reproduce the attached 3840x2160 59.94fps project. Confirm equal canonical
  start/end deltas shift the selected and every following subtitle without
  changing durations or gaps, a duration change affects only the selected row,
  and a backward anchor crossing the previous row is rejected. Verify subtitle
  rows, blocks, player/playhead, overlap validation and total frames publish in
  the same callback; save/reopen and one Undo retain the exact result. Every
  waveform sample after the real source-audio end must remain explicit zero in
  the generated black tail at every zoom level.

# Finger-follow subtitle drag-and-drop

- [ ] `SM7K2Q9R4L`, `PH6M9K2Q4R`, `MB8Q2K7R4N`, `EC7M2Q9K4R`,
  `UV8K3Q7R2M`, `SY8K3M7Q2R`, `DI8S4N2Q7M`, `SD9M4Q2K7P` Use the exact
  recording `/Users/u_mo_c/Downloads/ScreenRecording_08-23-2026
  15-43-02_1.MP4` (current size `16,632,454` bytes) and the newest matching
  iCloud Taption log to reproduce the abnormal subtitle-segment move on the
  connected iPad. Record the fixture checksum, recording timestamps, installed
  version/build/SHA, exact entry route and gesture, then correlate input samples,
  coordinate spaces, grab offset, visible-slot cache generation, preview/order
  revisions, edge auto-scroll and terminal commit. Distinguish the current
  fixed-center legacy behavior, stale geometry/cache, gesture translation drift
  and delayed retained-presentation publication before editing the proven owner.
  Long-press and `<<` / `>>` chord must continue to enter one shared subtitle
  move session, but direct dragging must adopt the clip-segment move UX: the
  picked subtitle stays under the owner's fingertip with its original grab
  offset, crosses visible insertion slots continuously, auto-scrolls at the
  first/second and penultimate/last subtitle bands, reaches the first/last
  ordered slot, and commits document/Undo/save exactly once on drop. Every input
  frame must publish the same live order in the timeline and subtitle editor;
  special buttons remain dark blue, the editor retains its themed move
  background, a trackpad tap confirms without seeking, and the final playhead is
  the moved subtitle start. Reuse the clip move session's valid gesture,
  insertion and cached-visible-layout owners instead of duplicating them, while
  preserving subtitle frame timing and `move -> dissolve -> I` rebasing. Keep
  per-input work free of whole-document sorting, persistence, waveform rebuilds
  and synchronous media seeks; prove synchronous p95 `<=4.167 ms` and physical
  presentation p95 `<=8.333 ms` on the representative dense project. Add
  finger-anchor, direction reversal, first/last drop, edge-scroll, cache-refresh,
  single-release commit, no-op/cancel and clip/subtitle UX-parity regressions,
  then repeat the owner-finger flow and read back the same-session iPad logs.

# Build 154 editor interaction physical gate

- [ ] `CR8M4Q2K7N`, `MV19K2Q7R4` Source and simulator work is complete. On the
  physical iPad, keep clip-move mode active and verify `middle -> last` and
  `last -> middle -> last`; then confirm/cancel and inspect clip order, caption
  remap, waveform, Undo/save, container logs and sustained trackpad smoothness
  against the 4.167 ms frame budget. Include a long density-LOD drag on the
  largest representative subtitle document and record frame time, peak memory
  and thermal state so simulator-only array/texture allocation evidence is not
  promoted to a physical-device guarantee.
- [ ] `CA9R2M7K4Q` With real media, drag both visible clip boundary arrows and
  verify frame-exact live trim plus one release commit. Confirm the square
  transition handle remains a separate dissolve-properties action and that
  video, waveform and captions stay synchronized.
- [ ] `SE8M3Q7K2R` Open the subtitle-style footer export popup and verify exactly
  transparent subtitle-only MOV and subtitle-plus-video outputs. Confirm
  outside-tap dismissal, current-style save/apply before export, localized copy,
  progress/cancel/error behavior and both resulting files.
