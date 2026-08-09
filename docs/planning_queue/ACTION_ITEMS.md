# ACTION_ITEMS

Only durable unfinished outcomes belong here. Live shift state comes from the
current request and current-session evidence; candidate-specific gates belong in
the active release note; proof methods belong in repository skills. Remove an
item when its outcome is complete. Git retains completed history.

## Release blocker

### RB-001 — Close timeline and waveform synchronization

- The waveform-delay implementation and sealed waveform runtime are integrated
  into `main`; the topic branch and dedicated worktree are retired. Do not
  recreate or re-merge that implementation as unfinished work.
- Complete the remaining candidate proof that waveform, ruler, playhead, clips
  and subtitle segments consume one frame-to-X presentation packet during
  direct-touch and trackpad movement in normal and edit modes.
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

### RB-003 — Migrate native projects to an atomic Taption package

- Replace the `.fcpxml` plus sibling `.assets/` native-project truth with a
  versioned `.taptionproj` package whose canonical document can regenerate SRT,
  FCPXML and other exports. Define schema ownership and migration before
  changing the writer.
- A save must write and validate one complete generation in a temporary or
  journaled location before atomically publishing it. Preserve the last valid
  generation across interruption, low storage, crash and iCloud conflict.
- Support external and managed media, protected bookmarks, missing-media
  relink, Consolidate Media and non-destructive import of existing Taption
  projects. Never silently delete the old project during migration.

### RB-004 — Complete reviewed Korean public localization

- Replace every Korean `N/A` on shipping UI, Help, recovery/error, model
  lifecycle, privacy/consent and accessibility surfaces with authored and
  reviewed Korean copy. English remains the stable source language.
- Runtime Apple translation may assist non-shipping language previews but is
  not Korean public-release truth. The localization report must show zero
  missing authored English and Korean shipping entries before release closeout.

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

- Run Auto Caption on representative real speech on the candidate SHA/build and
  retain the device log plus the generated subtitle artifact.
- Confirm the processing record is exactly `VAD -> Whisper using VAD
  boundaries -> LoRA once -> final DL once -> cut-boundary magnet once ->
  publish`; there must be no second DL or snap pass hidden in a post-publish
  callback.
- For each selected utterance, compare the previous speech end and next speech
  start from VAD with the final subtitle frames. Prove that the intervening
  silence is applied to the following boundary as intended, while short silence
  is adjusted and long silence is preserved.
- Check exact-cut sovereignty, final frame boundaries and visible subtitle
  timing. Record the model/VAD/LoRA/DL identifiers, candidate SHA/build and
  representative media so a later run can be compared rather than inferred.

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

### PV-005 — Seal and physically validate cut analysis v1

- The source-package implementation, deterministic 96-second/63-boundary
  fixture and canonical seven-repetition Mac gate are complete on the dedicated
  cut-analysis topic branch. Before calling v1 shipped, explicitly authorize
  and create the source commit plus annotated `cut-analysis-v1.0.0` tag, then
  run the non-overwriting XCFramework builder and its `--verify-existing` lane.
- Replace the app's development source-package link with the verified binary
  distribution from that exact tag, rebuild through the shared build lock and
  prove all 21 levels still preserve frame-exact results through the app
  adapter. Never generate or accept a binary from a dirty or untagged source.
- On representative iPad and iPhone media, retain same-revision elapsed,
  thermal, memory, cancellation, progressive-split ordering and false-positive
  evidence. The synthetic Mac fixture closes the algorithm contract but does
  not close physical-device or long-video performance.

## Bug

### BUG-002 — Improve similar-speaker separation

- Reproduce the two-similar-female-voice failure on representative audio and
  compare current separation confidence, cluster score, minority-window share
  and FluidAudio versus built-in routing before changing the diarization policy.

### BUG-003 — Reconcile reopened-project video-info diagnostics

- Source check on current `main`: the visual popup path is already repaired by
  `VideoInfoSourceMetadataStore` and `VideoTimelinePopupViews`, which load
  source metadata when the reopened presentation has no technical details.
  The diagnostic path is **not** repaired: `ContentViewModel.openVideoInfo()`
  (`ios/Taption/UI/Release/ContentViewModel.swift`) still logs
  `videoState.details`, while the project-reopen paths in
  `ContentViewModel+AISSProjectOpen.swift` and
  `ContentViewModel+MediaMetadata.swift` intentionally rebuild a presentation
  with empty details. The existing reopen test documents this exact mismatch
  and only proves the popup's later source load.
- Keep project-open behavior unchanged, but make the event use the same resolved
  source metadata as the visible card, or emit one explicit pending/unknown
  event followed by one reconciled event after the source load. Do not emit a
  misleading `status=ok` row containing the stale empty snapshot.
- Add a reopened-project-focused test that asserts the `video_info_opened`
  fields (or the documented pending/reconciled pair) agree with the popup source
  metadata. Remove this item only after source proof and a fresh log confirm the
  fix on the current candidate; the current source does not justify marking it
  complete.

### BUG-004 — Unify the Learning popup presentation

- The presentation route is already shared: `EditorSettingsPopupView` closes
  settings and sets the Learning state, and `EditorCanvasView` presents
  `SubtitleLearningHostView` in the in-canvas overlay family. The shared
  `.taptionMainScreenPopupChrome` is also covered by
  `TaptionStudioSoftVisualSystemTests`; this is no longer a routing task.
- Remaining work is a single size/style contract. `SubtitleLearningHostView`
  currently resolves `PopupViewportPolicy.panelSize` from the regular
  `EditorSettingsPopupView.Metrics.regularPopupWidth/Height` (640x560), while
  Settings resolves compact and regular metrics separately. Centralize the
  preferred width/height, panel inset, stack spacing, header/footer heights,
  scroll budget, safe-area handling, scrim, corner radius, border, shadow,
  title/button typography, close affordance and control height in one popup
  metrics owner used by both paths. Compact iPhone/iPad-width behavior must not
  silently fall back to the regular Learning size.
- Owners to update or review: `SubtitleLearningHostView.swift`,
  `EditorSettingsPopupView.swift`, `EditorSettingsPopupComponents.swift`,
  `PopupViewportPolicy.swift` and `TaptionControlMetrics.swift`. Preserve all
  Learning actions, state, accessibility identifiers and shared iPad/iPhone
  behavior.
- Add source/layout tests for compact and regular resolved sizes and shared
  chrome, plus simulator host smoke and one physical iPad/iPhone visual check.
  Do not close this item until the two popups have the same measured panel
  geometry and chrome, not merely the same modifier name.

## Performance

### PERF-001 — Adaptive retained-page capacity and I/O throughput

- The deterministic 4–10 viewport policy already exists in
  `AdaptiveRetainedPageCapacityPolicy.swift`, including byte-budget scaling,
  shedding contraction and the shared interaction/settle hold. It is consumed
  through several independent call sites rather than one immutable packet:
  `WaveformPanelView.swift` resolves the waveform page,
  `TimelineTrackHostView.swift` resolves the retained content layer,
  `SubtitleFrameTrackView.swift` resolves subtitle diagnostics, and
  `TimelineSegmentMaterializationWindowCache.swift` resolves the subtitle
  materialization range through `SubtitleSegmentPanPrefetchWindowPolicy`.
  Verify that all four surfaces sample the same capacity, generation and frame
  interval for one resolve; a policy existing in source is not proof of atomic
  cross-lane residency.
- Audit `WaveformRetainedRenderWindowCache`/
  `WaveformRetainedRenderWindowPolicy` and the retained content-layer window in
  `TimelineTrackHostView.swift` for geometry replacement when capacity changes.
  A capacity change must be held during interaction, contracted immediately
  under pressure, and adopted only at an allowed generation boundary without a
  blank or resolution downgrade.
- The peak cache already has bounded pieces but still needs end-to-end evidence:
  `WaveformAsyncPeakMemoizer` in `WaveformAsyncLoader.swift` uses an 8-entry
  LRU plus a live byte limit; `WaveformPeakDiskCache` uses 24 files/96 MiB and
  performs mapped reads, atomic writes and pruning. Confirm these operations
  remain on utility/background work, never the input callback, and measure
  resident bytes, hit/miss source, eviction, read/write duration and failed or
  stale-result rejection. Existing `waveform_loaded` rows expose peak count,
  elapsed time and cache source, but not the full byte/queue/I/O story.
- `TimelineSegmentMaterializationWindowCache` and
  `TimelineWaveformGPUScene` already expose range/refill and drawable
  back-pressure traces; extend the performance evidence only where needed to
  join those records with cache bytes, queue depth, refill/eviction latency and
  the retained page generation. `TimelineRetainedLaneResidencyProbe` is a
  DEBUG/accessibility diagnostic, not a shipping throughput proof.
- Focused proof owners/tests: `AdaptiveRetainedPageCapacityPolicyTests`,
  `TimelineSegmentMaterializationWindowCacheTests`,
  `WaveformRetainedRenderWindowPolicyTests`,
  `WaveformAsyncLoaderTests`, `WaveformPeakPersistenceCapTests` and
  `TimelineRetainedLaneResidencyProbeTests`, followed by representative
  physical drag/playback memory and I/O evidence against the gates in
  `docs/quality_validation/VALIDATION.md`. Never trade visible synchronization
  or stale-result rejection for throughput.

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

- After the stable candidate, evaluate the approved compact layout: direct
  timeline scrub/pinch, consolidated transport/tool pill, subtitle-list bottom
  sheet, compact tab bar, inline zoom controls and video-corner volume. Keep
  every existing feature reachable and keep iPad behavior unchanged.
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

- Keep Taption bounded to Original Audio, Narration/Recorded Voice, AI Voice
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
  reviewed without a Taption cloud account.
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

- Keep Avatar Generation separate from Avatar Processing and Pack Management.
  The first release provides versioned Reference Sheets, style-specific prompt
  generation, copy/save guidance and optional external-app links; it does not
  call an image-generation API or require ChatGPT, Gemini or one fixed provider.
- Define stable 5-by-5 Talking and Emotion reference contracts with exactly 25
  semantic slots each. Talking roles cover neutral, mouth shape, gaze, gesture
  and transition states; Emotion roles cover reaction and social gestures. The
  slot order, reference-sheet version and prompt version must be persisted.
- Import arbitrary square source sizes without assuming 1800-by-1800 pixels.
  Correct orientation, calculate logical cells from source dimensions, split
  25 cells without depending on generated grid lines, then normalize each tile
  onto a 360-by-360 canvas. Preserve transparency where present and never use
  generative repair to alter the character during import.
- Validate subject presence, boundary risk, crop, duplicate subject, empty cell
  and scale/position inconsistency. Show warnings per tile and a 5-by-5 preview
  with non-destructive scale, X/Y position, reset and individual tile
  replacement so one bad result does not require regenerating the whole sheet.
- Store each pack as a versioned, atomically written `.taptionavatar` package
  with manifest, representative thumbnail, optional reference metadata,
  semantic role mapping and Talking/Emotion tiles. Support reusable library
  rename, duplicate, delete, project reference, import and export without
  silently embedding the user's original identity photograph.
- In the editor, resolve a pack through one overlay identity with owned
  position, size, opacity, flip and rotation. Phase 1 Talking animation uses a
  deterministic state machine that avoids unnatural mouth-state jumps and
  inserts gesture states at bounded intervals; random selection alone is not
  an acceptable animation policy.
- Add subtitle intent/emphasis selection and VAD/audio-energy mouth selection
  only after the package/import path is proven. These later analyzers emit
  semantic roles rather than tile filenames, keep silence neutral, allow a
  per-subtitle user override and never mutate canonical subtitle or audio truth.
- Before implementation, inspect the current image, overlay, speaker-avatar,
  project persistence and export owners and establish a narrow CODEMAP
  allowlist. Acceptance requires fixture and malformed-sheet tests, package
  migration/reopen/export proof, representative iPad/iPhone import, memory and
  thermal evidence, accessibility, external-provider disclosure and source/
  prompt/reference licensing review.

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
  identity or advertise a third party's style as a Taption preset.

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
  a high-end-iPad beta; evaluate Piper Plus only as a long-term Taption-owned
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
  a separate worktree and Draft PR; this experiment must not redefine Taption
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
