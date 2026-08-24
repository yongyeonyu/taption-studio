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
  migration before deleting any legacy format support. `CS9D4M2Q7P` adds the
  explicit Clear Cache correctness gate from the physical iPad screenshot and
  container audit. At `2026-08-23T10:26:30Z`, build `00.01.58 (159)` logged a
  safe clear with zero errors but removed `0` bytes and left
  `4,981,375,384` logical bytes across `470` files; the recursive container
  listing attributes that exact remainder to
  `Library/Caches/com.taption.studio/com.apple.e5rt.e5bundlecache`. Installed
  Whisper models remain a separate preserved `1.27 GB` category. The proven
  cause is that Settings includes the Core ML E5RT cache in its logical-byte
  total, while `TaptionManagedCacheWorkspace.clear` deliberately ignores
  `includesE5RT` and `WhisperKitRecognitionRuntime.clearCachedModel` only drops
  in-memory references, so the button cannot remove the bytes it advertises.
  Also stop presenting summed logical file sizes as physical device usage:
  expose logical and allocated/reclaimable totals from the existing inventory
  without double-counting clones or compressed files. Implement an idle-safe,
  first-party-supported E5RT reclaim transaction after every recognition/model
  handle is released; if immediate reclaim is unsafe, persist a user-requested
  cold-launch purge before any Core ML load and report the deferred state
  honestly. Preserve downloaded models, projects and active work. Accept only
  when Clear Cache reports the exact removed and remaining logical/allocated
  bytes, the E5RT root is absent or explicitly deferred, a rescan agrees with
  the filesystem, and iPadOS Documents & Data is re-observed separately after
  its accounting refresh.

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
  retaining this fixture-specific acceptance evidence. `CF9R1M2Q7P` narrows
  the red-to-green failure: decoded source truth changes on frame `90`
  (`3.000000 s`), while the physical-iPad sealed-v1.1 run missed the primary
  candidate and its `zero_nomination_recovery` published frame `91`
  (`3.033333 s`). Distinguish right-hand-frame score attribution from a
  recovery/refinement frame-domain `+1` conversion; do not apply a global
  one-frame subtraction because the second boundary is already exact at frame
  `180`. Normalize only the proven recovery owner to the first changed source
  frame, add adjacent-frame `89/90/91` gold assertions, and require the iPad
  clip split plus persisted cut boundary to read back as frame `90`.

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

# Canonical cut-analysis runtime package and version

- [ ] `CR9V4M2Q7W` In Help > Detailed Version, replace the two rows
  `TaptionCutAnalysisRuntime 1.0.0` and
  `TaptionCutAnalysisRuntimeV1_1 1.1.0` with exactly one canonical
  `TaptionCutAnalysisRuntime` row carrying the next real runtime version. The
  duplicate is generated rather than authored Help copy:
  `build_dependency_version_catalog.py` inventories both frozen package roots,
  emits both entries into `DependencyVersions.json`, and
  `HelpVersionCatalog` renders every catalog entry. The app project currently
  links only the `V1_1` package, while boundary tests and the API contract
  intentionally preserve the old v1.0/v1.1 split. Consolidate the active
  package name, manifest and Xcode reference under
  `Packages/TaptionCutAnalysisRuntime`; remove the version suffix from every
  current builder/verifier/catalog/test/CODEMAP owner and expose one stable Help
  identity. Preserve the immutable v1.0 and v1.1 seals in Git history instead
  of keeping two shipping package rows or overwriting either sealed artifact.
  Do not relabel the existing v1.1 binary as a newer version: after the queued
  cut-boundary correction and its required accuracy/timing gates are complete,
  build and seal the canonical next runtime as `1.2.0` with a distinct
  `cut-analysis-v1.2.0` tag, updated source/profile/binary/evidence locks,
  Mach-O current version `1.2.0` and compatibility version `1.0.0`. Regenerate
  the catalog so Help shows exactly one canonical row at `1.2.0`, and update
  the focused Help, binary-consumer, package-boundary and seal verification
  tests. At the final physical-device candidate cut, also advance the app patch
  and build once from their then-live owners under `VERSIONING.md`; do not bump
  the app speculatively while this queued batch is still changing. Keep source,
  runtime seal, app version/build, install/readback and physical Cut Analysis
  behavior as separate evidence, and deduplicate execution with
  `CF9R1M2Q7P` rather than sealing before that frame fix.

# Auto Caption popup control cleanup

- [ ] `CS9B4M2Q7Y`, `SL9U4M2Q7Z` Apply two scoped control removals across the
  existing merged Auto Caption popup without
  changing recognition, cut-analysis or speaker-learning behavior:
  1. In the Cut Analysis tab, delete the bottom-right `Run Subtitle Auto Snap`
     button entirely. `cutFooter` currently mounts an explicit secondary
     `button.clip_analysis.subtitle_auto_snap_now` and forwards
     `onRunSubtitleAutoSnap` through the popup/canvas/content seams even though
     the existing `Subtitle Auto Snap` toggle already owns automatic alignment
     behavior. Remove the visible control and its now-orphaned callback and
     localized string plumbing, then leave the primary Cut Analysis start
     button alone at the common trailing edge. Preserve the toggle, persisted
     value, cut/gap alignment transaction and all automatic-run semantics.
  2. In the Speaker Recognition tab's Speaker Learning row, identify the
     reported meaningless circle against the physical frame/accessibility tree
     before deletion. Current source has exactly one trailing sibling after the
     On/Off toggle: the secondary `Forget` (`초기화`) action
     `button.settings.speaker_learning.reset`; its presence prevents
     `TaptionStandardToggleSwitch` from owning the rightmost alignment. If this
     is the reported circle, remove it from the row and move the existing toggle
     to the common trailing edge. Preserve the learning toggle ID,
     enabled/disabled dependency on Speaker Recognition, persistence, learned
     profile data and recognition behavior. Source search also shows that this
     is currently the only app wiring for irreversible learned-voice deletion,
     so retain the underlying reset capability and do not silently relocate or
     permanently retire user deletion; confirm that product decision before the
     batch ships if no approved deletion surface remains.
  Update the focused merged-menu and layout expectations to assert absence of
  both retired controls, exact shared trailing-edge alignment and unchanged
  start/toggle actions. Regenerate and check localization after removing any
  truly orphaned catalog keys. Classify source/tests and physical iPad/iPhone
  touch/layout observation as separate evidence.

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
  and SRT/FCPXML frame parity. `LG9F4M2Q7P` generalizes the fallback beyond
  English: for every resolved language, evaluate LoRA and DL artifact
  availability independently; when neither has a valid release-eligible
  artifact, generate subtitles with the same base-model/default timing path
  used by the current English fallback instead of rejecting the language or
  applying another language's learned policy. The cause boundary is capability
  gating that is phrased or implemented as an English special case rather than
  artifact availability. Replace any such language special case with one
  language-to-capability decision, preserve the user's selected base STT model
  and settings, and record requested/effective language plus independent
  `no_learned_profile` outcomes. Cover no-artifact languages, LoRA-only,
  DL-only, both-artifact, corrupt/ineligible-artifact and Automatic-language
  resolution without changing Korean learned behavior.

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

- [ ] `AB9M4Q2K7P` + `AC9P4M2Q7X` In Auto Caption > Auto Caption, make the lower-trailing
  `자동 자막 시작` action use the same rendered and interaction contract as
  `VAD 시작` and `컷 분석 시작`. First compare the three current call sites and
  identify the exact drift in component ownership, semantic fill/foreground,
  border/corner treatment, height, padding, hit target, disabled/loading state
  and trailing placement; then route all three through the proven shared button
  owner without changing their actions, progress or availability gates. Source
  inspection now identifies the extra right-side space: only the Auto Caption
  action adds `.frame(maxWidth: 220)` after the shared button, creating a
  transparent wrapper that stops its visible edge before the common trailing
  edge. Remove that wrapper while retaining the shared popup inset and minimum
  hit target. The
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

# Unified Text, Border and Shadow subtitle-style menu

- [ ] `SS9T4M2Q8A` Fold the current top-level Effect tab into the Text tab so
  the Subtitle Style popup exposes one Text menu with an inner segmented order
  of exactly `Text | Border | Shadow`. Current structure splits
  `textControls` into top-level `.text`, while top-level `.effect` mounts a
  second `SubtitleStyleEffectTab` containing only `.border` and `.shadow`;
  this duplicates navigation ownership for three settings that all style the
  subtitle glyph. Remove Effect from the top-level tab strip and make Text the
  single owner of one inner selection state: Text shows the existing font,
  size, alignment, spacing, position, bold and color controls; Border and
  Shadow reuse their current control trees without changing bindings, ranges,
  enablement or preview behavior. Keep Background, Speaker and every export/
  footer action in their current relative positions, default to the inner Text
  section, and preserve draft/apply/cancel, preset, project reopen, preview and
  burned/subtitle-only export parity. Reuse the existing localized Text,
  Border and Shadow titles, remove the Effect title only if it becomes truly
  orphaned, and update Help screenshot forcing so legacy `effect` capture
  requests resolve deterministically to the unified Text menu instead of
  failing. Add exact top-level/inner order, state retention while switching
  tabs, compact/iPad, Dynamic Type, localization, accessibility and
  preview/export parity regressions; classify the physical menu flow separately
  from source/test evidence.

# User-imported fonts in subtitle preview and output

- [ ] `CF9G4M2Q8B` Complete and prove the existing `Text > Font > Add` flow so
  tapping Add presents the system document browser, accepts a user-selected
  `.ttf` or `.otf`, immediately selects it, renders subtitle preview with its
  real PostScript face, and uses the same face in burned and subtitle-only
  video output. This is not a net-new subsystem: current source already mounts
  `fileImporter`, copies a security-scoped URL into
  `Application Support/Taption/Fonts`, registers it with
  `CTFontManagerRegisterFontsForURL(..., .process, ...)`, persists
  `library.json`, and resolves the stored PostScript name in the video renderer.
  The unproven gaps are end-to-end reachability, relaunch registration before
  every preview/export consumer, honest failure behavior when a face is missing
  or invalid, and pixel/metrics parity between preview and output. The Add guard
  is also fed by `isPremiumActive || speakerSettings.isUnlocked`, coupling font
  access to an unrelated speaker feature even though `customFontImport` itself
  is enabled; route visibility and activation from that feature's own access
  state without introducing a new paywall. GitHub source review confirms the
  native URL + process-registration approach in
  [SwiftMacTypes](https://github.com/MaddTheSane/SwiftMacTypes/blob/master/CoreTextAdditions/CTFontManagerAdditions.swift),
  the document-picker security-scope/copy boundary in
  [skip-kit](https://github.com/skiptools/skip-kit), and launch-time custom-font
  registration practice in MIT-licensed
  [FontKit](https://github.com/danielsaidi/FontKit); use these as references only
  and add no third-party dependency because Taption already owns the required
  native implementation. Keep imported font binaries app-local and do not
  silently embed or redistribute them in project/FCPXML/Luma assets; SRT cannot
  carry a font, while external project formats may only name the face and
  therefore require it on the receiving system. Localize every success,
  invalid-file, missing-name and registration error instead of surfacing the
  current hard-coded English store descriptions. Add a provenance-recorded,
  redistribution-safe font fixture and focused import/deduplication, relaunch,
  save/reopen, missing-file fallback, preview glyph/metrics, burned-video and
  subtitle-only-video parity tests. Execute its Text-menu wiring together with
  `SS9T4M2Q8A` to avoid duplicate edits, while keeping project font embedding or
  cross-device font transfer outside this request unless separately approved;
  classify source/test, install/readback and physical picker/preview/export
  observation as separate evidence.

# Avatar reference-template save browser

- [ ] `AT9G4M2Q8E` Fix `Subtitle Style > Speaker > More Avatars > Download
  Template` so one tap always presents the system Files destination browser and
  saving creates the 1800 × 1800 PNG at the chosen location. Physical behavior
  currently reports no visible response. Source already generates
  `SpeakerAvatarReferenceTemplate.pngData()`, replaces a non-optional
  `SpeakerAvatarReferenceTemplateDocument`, sets
  `isAvatarReferenceTemplateExporterPresented = true`, and mounts
  `.fileExporter` on the outer `SubtitleStylePopupView`; existing tests prove
  only that these declarations exist and that independently generated template
  pixels are valid, not that the nested More Avatars tap reaches a live system
  presenter. Reproduce first and distinguish: button gesture interception,
  PNG generation returning nil, document replacement plus presentation in one
  SwiftUI update being dropped, and the inner avatar overlay requesting an
  exporter owned by an inactive outer presentation layer. Use the cheapest
  temporary measurements for action receipt, generated byte count/hash,
  exporter flag transition, active overlay identity and Files picker appearance,
  then remove the measurements after the cause is isolated. Keep one stable,
  visible presentation owner for the prepared non-empty document and issue the
  presentation only after that owner has received the payload; do not add a
  second save implementation or write directly to an assumed folder. Preserve
  the selected speaker, More Avatars overlay and subtitle-style draft across
  save or cancel, treat user cancellation as a quiet no-op, and retain the
  localized generation/export error path for real failures. Add action-to-picker
  state tests plus a real UI flow that taps
  `button.subtitle_style.speaker_avatar.download_template` and observes the
  system document picker, then verify the saved file's default name, PNG type,
  byte equality/hash, 1800 × 1800 dimensions, alpha and guide geometry. Keep
  source/test, installation/readback, picker appearance and physical file
  existence/readback as separate evidence; do not use TestFlight without
  separate approval.

# Policy-driven subtitle-style sliders

- [ ] `SL9G4M2Q8C`, `PS9G4M2Q8D` Replace every Subtitle Style stepper instance for Line
  Spacing, Text Height, Border Width, Shadow X, Shadow Y, Background Opacity,
  Background Corner, Background Margin, Background Height and manual Background
  Width with the existing slider presentation, including every remaining
  `Speaker > Prefix > Style` `-`/`+` row. That nested style currently still
  uses `stepperRow` for Border Width, Shadow X/Y, Background Opacity,
  Background Corner and Background Margin; convert all six to sliders, while
  retaining its Font Size row because that row is already a slider.
  The current main controls use `stepperRow` with UI-local ranges (`0...50`,
  `-720...720`, `0...20`, `-20...20`, `0...100`, `0...80` and `0...320`)
  while normalization and prefix-style models separately repeat their own
  bounds; this prevents automatic min/max propagation and permits UI/algorithm
  drift. The prefix controls' min/max must be exactly the corresponding main
  Subtitle Style min/max by referencing the same descriptors, not parallel
  `SubtitlePrefixStyle.supported*Range` constants. Establish one typed
  range-and-step descriptor per style property at
  the owning settings/render policy, and make Slider bounds, endpoint text,
  binding clamping, normalization, accessibility values and export input all
  consume the same resolved descriptor. Resolve geometry-sensitive bounds from
  the canonical subtitle reference/output geometry rather than device-specific
  persisted values, so iPad/iPhone layout may resize the track without changing
  a project's saved style or cross-device output. Preserve the current discrete
  granularity unless the owning algorithm requires another value: Line Spacing,
  Border Width, Shadow X/Y and Background Corner currently step by 1; Text
  Height by 5; Background Opacity by 5; Background Margin by 2; Background
  Height/Width by 10. Keep Background Width's existing Manual/Fit behavior and
  show its slider only in Manual mode. Reuse Subtitle Style's shared
  `sliderRow` instead of globally converting unrelated steppers, and give its
  min/max labels the same one-step tap, bound-disable and synchronous-publication
  contract queued in `SL9T4M2Q7P` without duplicating the interaction policy.
  Preserve live preview, draft/apply/cancel, preset/save/reopen, disabled
  background/shadow states and preview/burned/subtitle-only export parity. Add
  focused descriptor single-source, lower/upper bound, step, rapid drag/tap,
  prefix override, manual/fit, iPad/iPhone/Dynamic Type, accessibility and
  preview/export geometry regressions; classify physical slider gestures
  separately from source/test and install/readback evidence.

# Direct subtitle-preview option toggles

- [ ] `PV9G4M2Q8F` Replace the two popup `Menu` controls in `Subtitle Style >
  Speaker` preview with direct one-tap toggle buttons and add Background Fit as
  a third direct toggle in the preview's top-leading control group. Render the
  live state exactly as `Icon Alignment: On/Off`, `SRT Color Tags: On/Off` and
  `Background Fit: Auto/Manual`; only the value word `On` or `Auto` uses the
  theme's semantic red, while the title, punctuation and `Off` or `Manual` use
  the normal preview-control text color. A tap must toggle the corresponding
  draft state synchronously and update both its visible value and live preview
  before the input callback returns, without opening a popup, menu or
  confirmation. Preserve the Subtitle Style transaction: Save persists the
  current draft and Cancel restores the opening state rather than letting one
  preview toggle bypass the popup's existing commit owner. Icon Alignment maps
  directly between `.off` and `.longestLine`; SRT Color Tags must continue to
  update `draft.usesSpeakerColorTags` and `draftSubtitleSaveFormat` together.
  Move the current Background tab's Fit/Manual selector out of that tab and
  remove only that duplicate selector. For behavior parity, map `Auto` to the
  existing content-fit behavior currently displayed as `Fit` (stored under the
  misleading `.manual` case) and `Manual` to the existing fixed-percentage
  behavior currently displayed as `Manual` (stored under `.fit`); do not swap
  their algorithms, presets, saved raw values or export meaning while changing
  the presentation. Keep the background enable toggle and conditional
  width/preset controls in the Background section. Replace the current menu
  helper and `menu.*` accessibility identities with a shared direct-toggle
  button that exposes localized label, current value, toggle trait and hint,
  preserves a 44-point hit target, uses no literal red, and lays out all three
  controls at the preview's upper-left without covering the subtitle at compact
  width or Dynamic Type. Author the new state-form Korean copy (`켜짐`, `꺼짐`,
  `배경 맞춤`, `자동`, `수동`) from the English source in
  `Language/screens/subtitle_style.json` and regenerate outputs; do not hard-code
  it in Swift. Add exact order, no-menu presentation, one-tap state transition,
  red-value-only, disabled-speaker, background-off, Save/Cancel, preset/reopen,
  compact/iPad/RTL/Dynamic Type, accessibility and preview/export parity tests,
  then verify physical tap/state feedback separately from source/test and
  install/readback evidence.

# Clear clip reorder and transition-property icons

- [ ] `CI9G4M2Q8G` Replace only the two circled icons in the trackpad special
  area's bottom row: use SF Symbol `rectangle.2.swap` for Reorder Clips and
  `slider.horizontal.3` for Edit Selected Clip Transition. The current
  `rectangle.3.group` reads as a generic layout/grid, while
  `rectangle.split.2x1` reads as a pane split, so neither communicates the
  existing actions clearly at the rendered 16-point bold/0.9-scale size.
  `rectangle.2.swap` directly depicts clip cards exchanging order, and the
  three-slider glyph communicates the transition editor's effect, duration and
  audio properties; both resolve in the installed Xcode 26.6 symbol catalog and
  remain simple enough for the small control. Change only these system-name
  arguments in `clipReorderControlRow`; preserve button positions, glyph size
  and weight, theme colors, enabled/disabled opacity, 44-point hit regions,
  accessibility IDs/labels, diagnostics actions, reorder-mode exclusion and
  callbacks. Do not rename the actions or alter clip reorder/transition behavior.
  Update the focused symbol assertions and add enabled/disabled plus every-theme
  visual checks that distinguish the two glyph silhouettes, then compare the
  physical iPad row against the supplied screenshot and tap each action
  separately from source/test and install/readback evidence.

# Unified editor top-rail control spacing

- [ ] `SP9G4M2Q7R` Make every red-line-indicated horizontal gap in the supplied
  frame visually identical: speaker-filter pill to Search, Search to subtitle
  Close, subtitle Close to the center split divider, the divider to Canvas,
  and Canvas to Adjust. The current rail composes independent owners:
  `subtitleEditorTopActions` uses `HStack(spacing: 4)` while Search and Close
  reserve 44-point layout frames around smaller circular chrome, and the video
  leading group uses `HStack(spacing: 2)` plus separate 8/10-point leading
  padding. Those hit-frame insets and unrelated stack values produce unequal
  visible-edge gaps even when the controls remain centered. Resolve one shared
  semantic outer-gap metric from rendered control bounds, including equal
  clearance on both sides of the split divider, without changing each
  control's internal icon/text spacing, width, action, state or alignment.
  Preserve every 44-point minimum touch target by allowing hit regions to
  extend independently of visual layout, and prevent overlapping hit targets
  from changing tap ownership. Add regular/compact, iPad/iPhone, localization,
  enabled/disabled Adjust and visual-bound/hit-bound geometry regressions, then
  compare a physical screenshot against the supplied frame separately from
  source/test evidence.

# Clip the subtitle/video divider to the upper content frames

- [ ] `DV9G4M2Q7T` Remove every visible vertical divider pixel from the circled
  top reserved/header area. The subtitle/video divider must begin exactly at
  the top edge of the subtitle-editor and video content frames below the shared
  menu chrome, and end exactly at the bottom edge of that paired upper-panel
  frame; it must not extend into the header above or the timeline below. The
  current `EditorPanelBoundaryLayer` already intends to offset its divider by
  `topReservedHeight + topMenuBarHeight`, so the supplied physical frame points
  to a competing pixel owner or coordinate mismatch rather than proving that
  rectangle alone is wrong. Distinguish the divider rectangle from the exposed
  `splitHandleReservedWidth` channel, adjacent panel background seams and the
  menu rail's negative reserved-height offset before editing. Establish one
  clipped boundary owner using the actual rendered subtitle/video body
  intersection, and fill the header channel with the same uninterrupted top-
  rail background instead of a divider color. Preserve the split width,
  subtitle scrollbar, panel resize L-handle geometry/hit target and all menu
  controls. Add nonzero reserved-height, resized-panel, regular/compact,
  light/dark and exact start/end-pixel regressions, then verify the absence of
  the circled line and the retained body-only divider on a physical iPad
  separately from source/test evidence.

# Subtitle time-format row placement

- [ ] `ST9L4M2Q7P` In Settings > Display, move the existing Subtitle Time
  Format row directly below the Time/Frame Widget row and make its segmented
  control width identical to the row above. The current layout places
  `subtitleTimeFormatRow` in `displaySubtitleSection` while
  `timeFrameWidgetToggle` is in `displayAppearanceSection`, and their explicit
  maximum control widths have drifted to `210` and `260` respectively. Keep
  the existing options, localization, persistence and time/frame rendering
  behavior unchanged; establish one shared width contract for these two rows
  and add focused ordering and equal-width layout regressions for iPad,
  compact width and Dynamic Type.

# Trackpad sensitivity multiplier-only display

- [ ] `TS9M4Q2K7P` In Settings > Controls, keep the existing persisted
  `-32...+32` sensitivity step domain and its piecewise mapping unchanged, but
  present only the effective multiplier. Replace the slider endpoint labels
  `-32` and `+32` with `x0.01` and `x10.00`, and replace the adjacent combined
  text such as `+8.0 / 2.00x` with the multiplier alone using the same prefix
  format, for example `x2.00` (`x1.00` at the default). The current cause is
  presentation leakage: `trackpadHorizontalSensitivityRow` binds its endpoint
  labels directly to the internal step range, while
  `trackpadHorizontalSensitivityDisplayValue` concatenates the raw signed step
  with a suffix-form multiplier. Change only these presentation adapters and
  matching accessibility value; do not alter persistence, slider granularity,
  multiplier checkpoints, trackpad direction, gesture behavior or 240Hz input
  work. Reuse the current localized title/detail keys because no new prose is
  introduced, and add endpoint, default, intermediate, iPad/compact and
  accessibility formatting regressions.

# Slider endpoint one-step controls

- [ ] `SL9T4M2Q7P` Make every min/max label owned by the shared Settings
  `sliderValueRow` an interactive one-step control without changing its rendered
  text or layout: tapping the left/min label decreases the bound value by one
  slider-defined `step`, and tapping the right/max label increases it by one
  `step`. “One point” means one discrete step already supplied by each row
  (`1`, `0.5`, `0.1` or `0.05` as applicable), not an unconditional numeric
  `1.0`; clamp synchronously to the row's closed range, disable the matching
  direction at its bound, and route the mutation through the existing binding
  so normalization and persistence stay single-owned. The current cause is
  that both endpoint labels are inert `Text` views even though the common row
  already owns the range and step. Convert them to plain-style hit targets with
  unchanged geometry, adequate touch area and localized accessibility
  decrement/increment semantics. Do not make a label jump directly to its
  endpoint and do not alter slider drag behavior. Cover every current shared
  row, lower/upper clamping, rapid/repeated taps, disabled rows, iPad/compact
  layout, Dynamic Type and VoiceOver; verify each tap publishes the displayed
  value before the callback returns.

# Triangle identity for duration zoom button

- [ ] `TW9R4M2Q7P` Give only the duration zoom preset button (shown as `8s` in
  the supplied frame) a clearly recognizable rounded-triangle widget inside
  its existing outer touch target, matching the blue hand-drawn reference,
  with the duration text centered and scaled to fill the triangle as closely
  as its safe insets allow. The current `SegmentTextToolButton` applies the
  same circular text-button presentation to both the duration preset and the
  percentage fit control, so the former has no visual triangle identity.
  Introduce a code-native rounded-triangle label treatment for the duration
  preset only, using the existing `timelineFitDurationAccent` theme color and
  shared geometry across the trackpad toolbar, landscape editing controls and
  phone zoom strip. Preserve the outer button size, hit target, action,
  accessibility identifier/value, configured duration and all zoom/frame
  behavior; do not alter the adjacent percentage button. Add focused visual
  geometry, supported-duration text-fit, light/dark theme and compact/iPad
  layout regressions plus physical touch confirmation.

# Stable subtitle-arrow visibility during triangle-zoom pan

- [ ] `AF9T4M2Q7P` The supplied 1.837-second screen recording is physical
  visual evidence that subtitle-segment boundary arrows flash while the
  timeline is dragged horizontally at the triangle zoom preset; it does not
  by itself identify which render owner toggles them. Reproduce with the same
  project and distinguish (a) width-threshold recomputation, (b) visible-window
  node admission/culling and (c) SwiftUI/retained-vector ownership handoff.
  During an offset-only pan, resolve each segment's arrow state once from its
  full, frame-domain segment geometry and keep that state deterministic across
  every input frame: selected segments remain on under the existing exterior
  placement rule, while unselected segments remain on or off according to the
  existing width/neighbor contract until zoom, document geometry or selection
  actually changes. Feed the same resolved state to visible pixels and hit
  targets so no arrow disappears, duplicates or changes interactivity during
  left/right drag. Preserve exact pan, playhead, subtitle, selection and trim
  behavior. Add offset-invariance, viewport-edge admission, owner-parity and
  triangle-threshold regressions, then verify a continuous physical drag at
  120 Hz separately from source/test evidence.

# Distinct front and rear playhead-knob colors

- [ ] `PH9C4M2Q7U` Give the larger outer/rear selection bean highlighted in the
  supplied frame a visibly different color from the front `빨콩` in every
  theme and on both light and dark surfaces. The renderer currently fills both
  the front grip and `showsRestingSelectionBean` with the same
  `searchModeAccent`, even though `TaptionThemeKit` and `EditorChromePalette`
  already expose separate `playheadFrontKnob` and `playheadRearKnob` semantic
  roles. Route the front grip and its outer/rear bean through their respective
  existing roles, preserving the established search-mode/interaction-state
  meaning while guaranteeing that the two simultaneously visible fills never
  resolve to the same or visually indistinguishable color. Apply the rear role
  to its shadow/stroke treatment as needed so the outer silhouette remains
  legible instead of reading as a thicker red knob. Do not change either
  shape, size, shared center X, z-order, opacity lifecycle, slice/delete state,
  touch target or gesture behavior. Add all-theme light/dark role-distinction,
  normal/fast/precise shape-state and overlap rendering regressions, then
  verify the two colors in a physical iPad frame separately from source/test
  evidence.

# Project and File bottom-menu icon remap

- [ ] `MI9P4D2Q7R` In the shared bottom-menu icon catalog, change Project
  (`.openProject`, currently `rectangle.stack.badge.play`) to the outline folder
  icon and change File (`.openFiles`, currently `folder`) to the outline
  document/paper icon shown by the requested semantic mapping. The current
  catalog assigns the folder metaphor to File and a media-stack metaphor to
  Project, so the two visible meanings do not match the supplied frame and
  owner request. Change only `BottomMenuIconCatalog` descriptors and their
  presentation expectations; preserve action order, labels, accessibility IDs,
  selection/progress styling, routes and popup behavior. Apply the same mapping
  to iPad and iPhone through the existing shared catalog and verify default,
  selected, disabled, light/dark and compact rendering.

# Equal optical spacing for the iPad bottom menu

- [ ] `BM9G4M2Q7S` Make every circled gap in the supplied iPad frame visually
  identical: the leading screen edge to Home, every adjacent icon inside the
  left group, every adjacent icon inside the right group, and Help to the
  trailing screen edge. Keep the intentional large flexible gap between the
  left and right groups unchanged. The current `PadBottomMenuBarView` gives
  both groups `HStack(spacing: 14)` and the band 24-point horizontal padding,
  while `BottomMenuTextLabel` reserves a 44-point minimum layout width around
  SF Symbols whose actual drawn widths differ. Equal slot spacing therefore
  does not produce equal visible icon-edge gaps, and the outer gaps use another
  value. Resolve one shared optical-gap metric from the rendered glyph bounds
  and use it for every marked internal and outer interval. Preserve icon size,
  vertical alignment, order, actions, selected underline, progress/state
  rendering and the full 44-point minimum hit target; keep hit regions
  deterministic and non-overlapping even when their visible glyph frames are
  independently spaced. Scope the layout change to the iPad full bottom menu;
  do not alter the iPhone tab bar or the large center separation. Add exact
  glyph-bound, outer-inset, light/dark, selected/disabled and hit-ownership
  regressions, then compare a physical iPad screenshot against the supplied
  frame separately from source/test evidence.

# Voice input without a touch-widget popup

- [ ] `VD9T4M2Q7P` + `VP9H4M2Q7P` Pressing the bottom Voice icon must not show
  `VoiceInputSpeechPanelView` or any replacement popup/menu on the touchpad;
  the complete touchpad remains available for its existing drag navigation.
  The current direct-Voice route creates a speech session and
  `voiceSurfaceState.showsSpeechPanel` then mounts that panel as a full-area
  overlay on `trackpadMainArea`, which both violates the new presentation
  request and can intercept the underlying `TimelineTrackpadView` gesture.
  Remove this touch-widget popup presentation while preserving Voice mode,
  recording/session state, the existing special control column, exact frame
  navigation and all single/double/two-finger trackpad gestures. Do not invent
  or relocate a replacement panel. Before implementation, prove that the
  existing non-popup controls/lifecycle still provide every required
  start/stop/accept/cancel action; if accepting recognized content would become
  unreachable, ask the owner before changing that workflow. Cover every speech
  session phase, Voice re-tap exit, left/right control-column placement,
  iPad/iPhone and compact/landscape layouts, then verify the absence of the
  popup and actual physical drag separately from source/test and install
  evidence.

# Selected-subtitle Voice replacement lifecycle

- [ ] `VS9R4M2Q7P` Build on the popup-free Voice surface above so pressing
  Voice with a real selected subtitle starts recognition for that exact UUID.
  This is live dictation: the app listens while the owner speaks and displays
  each recognized partial immediately, not a record-first/transcribe-later
  workflow.
  The current session keeps `currentSubtitleText` and the live transcript as
  separate panel values, waits in review for explicit confirmation and has no
  one-second speech-inactivity endpoint; cancellation also only tears down the
  recognizer because the canonical subtitle has not been treated as a
  rollback-capable draft. Once the recognizer actually reaches `.listening`,
  clear only the selected subtitle's text as transient visible state and keep
  its exact start/end frames, duration, UUID, order, style and speaker data.
  Publish recognized partial text into that same selected block on every
  callback without writing the document, Undo or save state. End recognition
  after exactly 1.0 second of continuous verified voice inactivity, measured
  from entry into listening for initial silence and reset by each accepted
  speech update, then automatically commit the latest non-empty transcript
  once and exit Voice mode without a popup. A second Voice-icon tap during
  permission, listening or finalization cancels immediately, rejects late
  callbacks, restores the exact pre-session text and timing, and creates no
  document, Undo or save mutation; recognition failure/interruption follows
  the same rollback rule. Keep playback, selected-subtitle boundary-arrow
  length adjustment and attached/detached diamond adjustment enabled during
  Voice mode. Those geometry edits must continue through their existing
  frame-exact gesture paths, and the eventual text commit must retain the
  then-current adjusted frame range rather than restoring session-start
  geometry. Cover initial silence, silence reset after speech, repeated and
  late partials, empty results, cancel in every active phase, failure,
  interruption, stable target UUID, playback plus trim/diamond concurrency and
  one-commit semantics. Verify physical Voice start, automatic stop, re-tap
  cancel and concurrent controls separately from source/test, install and
  bundle-readback evidence.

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
- [ ] `FS9X4M2Q7P` The attached physical-iPad fullscreen screenshot shows the
  circular `x` dismiss control outside and below the rounded seek-control bar.
  Move that existing dismiss button into the same bottom `HStack` as the play
  button and frame-exact seek slider, after the slider, and center it vertically
  within the bar. The current cause is split layout ownership: the play button
  and slider own one rounded bottom container, while the dismiss button is a
  separate full-screen `.bottomTrailing` overlay with independent safe-area
  padding. Remove only that independent placement; preserve the current xmark,
  circular visual, localized accessibility label, minimum touch target,
  dismissal callback, player frame/play-state restoration and seek behavior.
  Keep the bar horizontally inset within every safe area and prevent the button
  from covering the slider track or shrinking its usable range below the
  existing compact contract. Add iPad landscape/portrait, iPhone compact,
  safe-area, Dynamic Type, RTL, hit-target and play/seek/dismiss geometry tests,
  then reuse the existing fullscreen-seek physical gate instead of creating a
  duplicate device flow.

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
  `UV8K3Q7R2M`, `SY8K3M7Q2R`, `DI8S4N2Q7M`, `SD9M4Q2K7P`, `MS9G4M2Q7V`
  Use the exact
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
  frame must publish the same live order in the timeline and subtitle editor.
  Current-source inspection confirms chord entry pins
  `subtitleMoveModeSegmentID`, the active drag key and editor selection to one
  UUID, while the supplied screenshot shows the editor's move emphasis on an
  adjacent row. Before editing, distinguish a stationary-neighbor insertion
  index translated against the full editor projection, stale retained editor
  highlight state and playhead-active emphasis overriding the move identity.
  Log the move UUID, active drag UUID, insertion neighbor/slot, editor
  projection revision and editor move-highlight UUID at entry and after every
  previous/next step. Keep the moving UUID as a first-class retained
  presentation value separate from the insertion target and playback/current
  row: the timeline moving block and subtitle-editor move highlight must use
  that same UUID synchronously for the complete session and must never derive
  identity from the neighbor index. Cover exact shared boundaries, first/
  middle/last rows, previous/next, reversal, accelerated hold, filtered editor
  projections, confirm and cancel, and assert the three move identities remain
  equal while only the insertion slot changes. Special buttons remain dark
  blue, the editor retains its themed move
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

# Clean main and TestFlight delivery

- [ ] `TF8M4Q2K7P` Resolve the candidate-160 physical HEVC-with-alpha failure at
  the proven VideoToolbox property boundary, cut the next patch/build, retain
  install/readback, automated runtime, direct touch and App Store Connect as
  separate evidence, then leave `main` clean, push the admitted three-commit
  batch and upload the matching archive to TestFlight. Candidate
  `e1f1f6c30010e004ea229418a82b1e0ffd0776b7`, version `00.01.60 (161)`, passes
  the focused export lane at `78 / 78 / 0 / 0`; its fresh broad lane is
  `6,871 / 6,846 / 23 / 2`, with the same exact `23` failure identifiers as the
  prior baseline and zero new failures. Both registered iOS devices became
  unavailable before the revised alpha app could be installed, so physical
  alpha, install/readback, launch, automated runtime and direct touch remain
  open. The owner explicitly authorized `main` push and TestFlight upload on
  `2026-08-24` without converting those missing physical gates into PASS. Keep
  this queue until the remaining physical evidence is complete.
