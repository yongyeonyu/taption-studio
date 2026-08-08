# ACTION_ITEMS

Only durable unfinished outcomes belong here. Current shift status belongs in
`KPD_OWNER_DIRECTIVES.md`; candidate-specific gates belong in the active release
note; proof methods belong in repository skills. Remove an item when its outcome
is complete. Git retains completed history.

## Release blocker

### RB-001 — Close timeline and waveform synchronization

- Finish PR #21 without changing frame truth, subtitle timing or established
  interaction semantics. Waveform, ruler, playhead, clips and subtitle segments
  must consume one frame-to-X presentation packet during direct-touch and
  trackpad movement in normal and edit modes.
- Closure requires zero relative presentation drift, no disappearing/fading or
  resolution substitution, focused source proof and representative physical
  motion evidence. The live branch state and immediate next action are owned by
  `KPD_OWNER_DIRECTIVES.md`, not duplicated here.

### RB-002 — Cut the first stable public candidate

- Freeze the intended source scope only after release blockers are closed,
  reconcile all active worktrees, then perform one candidate version/build cut
  immediately before the requested physical install, archive or TestFlight
  cycle.
- All required source, test, build, install/readback, physical interaction and
  distribution evidence must identify the same candidate revision. Apply the
  public-candidate gate in `docs/quality_validation/VALIDATION.md`.

## Physical verification

### PV-001 — Representative frame-exact editing pass

- On the owner's representative long project, verify direct touch and trackpad
  drag, reversal, playback, pinch/zoom, subtitle move/trim, clip trim, normal ↔
  edit transitions, software keyboard and real hardware keyboard states.
- Judge video, ruler, waveform, playhead, clips, subtitle blocks/text,
  selection and highlights at one canonical project frame. Confirm transient
  presentation updates per input sample and one document/undo/save commit on
  release.

### PV-002 — VAD-to-final-DL timing quality

- Run Auto Caption on representative real speech and confirm the final DL stage
  consumes the paired interval from prior speech end to following speech start.
  Check short-silence adjustment, long-silence preservation, exact-cut
  sovereignty and the final cut-magnet order from current device logs and
  visible subtitle timing.

### PV-003 — Export and professional-editor handoff

- Reopen a Taption project and validate its current video, subtitle and FCPXML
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

## Bug

### BUG-001 — Resolve playhead knob-shape contract conflict

- Decide whether precise scrub/shuttle-zero uses the current square policy or
  the circle expected by `TrackpadShuttleAudioAndKnobShapeTests`, then align one
  source of truth and its focused proof without changing unrelated shuttle
  behavior.

### BUG-002 — Improve similar-speaker separation

- Reproduce the two-similar-female-voice failure on representative audio and
  compare current separation confidence, cluster score, minority-window share
  and FluidAudio versus built-in routing before changing the diarization policy.

### BUG-003 — Restore reopened-project video-info diagnostics

- Make `video_info_opened` report the restored media details used by the visible
  card after project reopen instead of an empty stale `videoState.details`
  snapshot. Preserve project-open behavior and run a details-only focused sweep.

### BUG-004 — Unify the Learning popup presentation

- Route Settings → System → Learning through the shared popup presentation
  owner while preserving its actions, state, accessibility and iPad/iPhone
  layout behavior.

## Performance

### PERF-001 — Adaptive retained-page capacity and I/O throughput

- Replace the fixed retained timeline-page baseline with a byte-capped adaptive
  target that can expand to the measured hardware limit and contracts under
  memory or thermal pressure. Ruler, waveform, clip and subtitle surfaces must
  retain one frame interval and generation.
- Keep decode, raster preparation, file I/O and allocation-heavy work outside
  input callbacks. Measure cache hits/misses, resident bytes/range,
  refill/eviction latency, queue depth, throughput, I/O wait and stale-result
  rejection against the current gates in `VALIDATION.md`; never trade visible
  synchronization for throughput.

## Feature

Feature implementation is frozen until RB-001 and RB-002 close unless the owner
explicitly changes priority. Every new feature must first satisfy
`docs/project_reference/FEATURE_BOUNDARIES.md`.

### FEAT-001 — Theme and editor-chrome polish

- Consolidate the planned theme-specific contrast, restrained accent usage,
  warm-neutral surface hierarchy, waveform identity, typography hierarchy and
  shared transport/bottom-menu component treatment under one palette and
  metrics ownership change. Preserve interaction, hit targets, accessibility
  and shared iPad/iPhone behavior.

### FEAT-002 — iPhone portrait editing restructure

- After the stable candidate, evaluate the approved compact layout: direct
  timeline scrub/pinch, consolidated transport/tool pill, subtitle-list bottom
  sheet, compact tab bar, inline zoom controls and video-corner volume. Keep
  every existing feature reachable and keep iPad behavior unchanged.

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

## Experiment

### EXP-001 — Opt-in speech-detail timeline visualization

- Use a separate worktree and Draft PR to evaluate a default-Off stack of Mel
  spectrogram, spectral-flux onset evidence, RMS envelope, existing waveform
  and an optional thin voice-state strip. It is an editing aid, not recognized
  words, speaker identity or a replacement for VAD/Whisper truth.
- Demand-driven analysis must reuse one bounded PCM/cache pipeline, remain off
  the main actor, preserve one frame mapping and leave Standard mode unchanged.
  Synthetic DSP tests prove math only; usefulness, alignment and resource cost
  require representative iPad/iPhone evidence before any merge decision.

## Documentation drift

No documentation-drift outcome remains open after the current baseline audit.
If live source, the active release note, KPD directives or version policy
diverge again, add one named outcome here and remove it when corrected. Do not
store a completed cleanup diary.
