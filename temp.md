# Complete AV1 ingest, editing, preview and export with a permissive codec stack

- [ ] `AV1R4M2Q7V` Make AV1 video a complete, frame-exact Taption workflow:
  import supported AV1 containers, preview and edit the project, then encode a
  final AV1 file without private Apple APIs or a copyleft codec dependency.
  Preserve the original media and every existing H.264/HEVC route. This queue
  item records the investigation and owner decisions only; it does not yet
  authorize a dependency, package, source, UI, build or Git change.

  **Current-state cause analysis.** Taption already recognizes AV1 in
  AVFoundation-demuxable MP4/MOV assets. A playable asset on hardware reporting
  native AV1 decode opens directly; otherwise the pinned `dav1d 1.5.2` decoder
  creates an H.265 compatibility asset for native AVPlayer editing. The original
  remains the source of truth, and the current route has cache, cancellation,
  frame-contract and release-notice owners. WebM/Matroska AV1 is still rejected:
  the bundled libwebm bridge and Opus path exist, but its shipping video decode
  contract is VP8/VP9-only and does not pass `V_AV1` packets to dav1d. Final
  output is also H.265-only because `CodecRoutePlanner.firstReleaseOutputCodec`
  is `.hevc`; there is no AV1 encoder, AV1 mux owner or AV1 export choice.

  Apple publishes `kCMVideoCodecType_AV1` and generic VideoToolbox encoder
  discovery/session APIs, but the current public `AVVideoCodecType` catalog does
  not name AV1. Treat a codec constant as neither an encoder guarantee nor an
  AVAssetWriter mux guarantee: enumerate public encoders and create a public
  session at runtime, then fail closed when the exact device/OS does not expose
  a usable AV1 encoder. Never call the private Apple-only AV1 symbols visible in
  framework binaries. A software encoder is therefore required if AV1 export
  must work independently of an Apple-provided encoder.

  **License and dependency firewall.** Retain the current narrow, pinned
  `dav1d` BSD-2-Clause decoder and its bundled AOM Patent License 1.0 notice.
  Retain the pinned BSD/WebM-patent libwebm and Opus stack. If approved,
  evaluate the official `libaom` reference encoder first: its source is
  permissively licensed and also carries the AOM Patent License 1.0, whose
  notice/reciprocity/defensive-termination conditions must be shipped and
  reviewed. Pin an exact upstream release/archive SHA, audit every compiled
  transitive source, rebuild reproducibly for arm64 device and Simulator, record
  Mach-O and source hashes, and expose the full copyright and patent texts in
  Help and release evidence. “Royalty-free” is not a legal guarantee; final paid
  release remains blocked on owner/legal acceptance of the exact artifact and
  patent terms. Do not add FFmpeg, VLC/libVLC, GPL, AGPL, an unapproved LGPL
  build, a remote codec service or a private Apple symbol.

  Primary references for the later dependency review are Apple's public
  [`kCMVideoCodecType_AV1`](https://developer.apple.com/documentation/coremedia/kcmvideocodectype_av1),
  [`VTCompressionSessionCreate`](https://developer.apple.com/documentation/videotoolbox/vtcompressionsessioncreate%28allocator%3Awidth%3Aheight%3Acodectype%3Aencoderspecification%3Aimagebufferattributes%3Acompresseddataallocator%3Aoutputcallback%3Arefcon%3Acompressionsessionout%3A%29),
  and [`AVVideoCodecType`](https://developer.apple.com/documentation/avfoundation/avvideocodectype);
  AOMedia's [software and patent-license statement](https://aomedia.org/about/legal/),
  official libaom [LICENSE](https://aomedia.googlesource.com/aom/+/refs/heads/main/LICENSE)
  and [PATENTS](https://aomedia.googlesource.com/aom/+/refs/heads/main/PATENTS),
  the [AV1 ISOBMFF binding](https://aomedia.org/specifications/av1/), the AV1
  bitstream specification's
  [profile definitions](https://aomediacodec.github.io/av1-spec/av1-spec.pdf),
  the Matroska
  [AV1 codec mapping](https://datatracker.ietf.org/doc/draft-ietf-cellar-codec/15/),
  and the container-level
  [Matroska alpha contract](https://datatracker.ietf.org/doc/html/rfc9559#section-5.1.4.1.28.4).

  **Confirmed owner choices.** Accept AV1 from MP4, MOV, WebM and
  MKV; make WebM with AV1 video and Opus audio the first output container; use
  the public Apple encoder first when it is genuinely available and otherwise
  use the approved, pinned libaom fallback; use direct `dav1d` decoding when
  native playback is unavailable; and, only when that route misses the admitted
  playback, memory or thermal budget, explain the measured reason and offer an
  HEVC edit proxy through a separate user-approved action. Target every
  currently supported iPad and iPhone. Expose Fast, Balanced and High Quality
  presets plus advanced bitrate/CRF controls. After an AV1 output failure, show
  the exact reason and offer HEVC output only through another explicit approval.
  Support AV1 Main 8/10-bit 4:2:0 SDR, HLG and PQ HDR, with Professional 12-bit
  as a separately labelled advanced profile. AV1 output is opaque only; any
  alpha request stays on the existing HEVC-with-alpha route and must not be
  represented as AV1 alpha.

  **Proposed import, preview and edit architecture.** Keep one capability-first
  route owner. Accept MP4, MOV, WebM and MKV, but determine the container and
  codec from parsed content rather than a filename extension. Native-playable
  AV1 may keep the current AVFoundation/VideoToolbox route. Otherwise libwebm
  demuxes bounded WebM/MKV packets and `dav1d` supplies frames directly to one
  project-owned playback/edit surface; MP4/MOV requires an equally bounded
  existing-or-new demux adapter approved under the container owner. Extend the
  current WebM bridge narrowly for `V_AV1`; do not add a second Matroska parser.
  Retain the existing H.265 compatibility-asset path only as a separately
  admitted, explicit user-approved fallback. Never create that proxy silently.
  Preserve original file identity, rational source FPS,
  PTS/duration, frame count, clean aperture, rotation, pixel aspect, color
  primaries/transfer/matrix/range, HDR/static metadata and audio timing. The
  derivative identity must include source content hash, codec/container and
  conversion policy; save/reopen must reuse only an exact valid derivative and
  must never silently replace or mutate the original. Thumbnails, player,
  scrubbing, waveform, VAD, Cut Analysis, subtitle timing, transitions and
  export all consume the same canonical frame truth. Cancellation, stale source,
  background expiration, low storage, memory pressure and thermal limits leave
  no published partial asset.

  **Proposed AV1 export architecture.** Render once from the existing immutable
  export snapshot, then feed ordered pixel buffers to exactly one selected AV1
  backend. The first container is WebM with AV1 video and Opus audio. Prefer a
  public Apple encoder only when encoder enumeration,
  supported-property inspection, compression-session creation and a short
  readback probe all succeed for the requested profile. Otherwise use the
  approved, narrowly wrapped and reproducibly pinned libaom fallback after the
  exact artifact, compiled sources, notices and patent terms pass the dependency
  review. Neither route may become a generic codec framework or run unbounded
  parallel frame jobs.
  Container muxing is a separate explicit owner: extend the existing libwebm
  writer narrowly for AV1 plus Opus, while MP4/MOV AV1 remains a later reviewed
  permissive ISO-BMFF mux task because a raw AV1 elementary stream is not a user
  video and AVAssetWriter support must not be assumed. An unavailable backend,
  unsupported profile or failed readback is a typed AV1 failure; any H.265
  alternative is an explicit user choice, never a silent codec substitution.

  **Feature boundary and expected allowlist.** Before source work, register the
  AV1 import/proxy/export state, coordinator, runtime, cache and persistence
  owners in `docs/project_reference/FEATURE_BOUNDARIES.md` and update the codec
  row in `docs/project_reference/CODEMAP.md`. The likely source owners are
  `Core/Codecs/MediaIngestCodecPolicy.swift`,
  `MediaCodecCapabilityProbe.swift`, `CodecRoutePlanner.swift` and codec models;
  the existing `Core/Release/Media/AV1*` transcode/cache owners; the narrow
  `Packages/TaptionDav1d/` and `Packages/TaptionWebMCodecs/` bridges; and, only
  after approval, a separately pinned AV1 encoder package/source owner. Import
  prompt and Video Output menu wiring stays in their current UI owners. Every
  new visible label/error/accessibility string goes through
  `AppUIStrings.swift`, `Language/screens/` and generated catalogs. Dependency
  identity, Help notice catalog, bundled notices, release audit scripts and
  focused codec/import/export tests change only for the finally selected stack.
  `ContentViewModel` may connect these owners but must not own encoder state,
  packet queues, cache lifecycle or persistence.

  **Focused tests and evidence gates.** Add pure route tests for native direct,
  dav1d proxy, WebM AV1, missing backend and every explicit fallback. Use
  licensed/generated fixtures covering MP4/MOV/WebM/MKV; AV1 Main 8/10-bit
  4:2:0 SDR, HLG and PQ; Professional 12-bit as a separately identified advanced
  profile; opaque AV1 output; and alpha requests routed only to the existing
  HEVC-with-alpha path; portrait/landscape and mirrored transforms; CFR/VFR,
  non-zero and reordered PTS; mono/stereo/multichannel audio; silent video;
  keyframe seeking; long GOP; film grain; short/empty/corrupt/truncated files.
  Prove exact source FPS, frame count/boundaries, duration, audio sync, color
  metadata, thumbnail/scrub/playback, edits, Cut Analysis, subtitles,
  save/reopen and preview/export parity. Read every encoded result back with an
  independent parser/decoder and compare the requested codec, container,
  profile, bit depth, dimensions, frame timestamps, audio and terminal frame.
  Exercise cancellation at each stage, low storage, background expiration,
  memory pressure and thermal escalation with atomic cleanup. Audit the app and
  binaries for the exact pinned hashes/notices, zero forbidden dependencies and
  zero private symbols.

  **Explicit exclusions.** Do not replace existing H.264/HEVC export, rewrite
  the canonical timeline, duplicate the renderer, transcode originals in place,
  label Professional 12-bit as Main, advertise or emit AV1 alpha, silently make
  an HEVC proxy or substitute HEVC output, upload media, invent an AV1 hardware
  capability, or label the feature legally cleared before the exact release
  artifact and notices pass the approval gate.

  **Execution status.** The AV1 product decisions are complete, but this remains
  a queued architecture/dependency feature. Do not implement, add a package,
  build or perform Git operations until a later explicit batch execution
  approval exists.

# Rebuild Touch Widget Help as 12fps Obsidian Gold gesture animations

- [ ] `WH8R4M2Q7V` Replace the text-only Touch Widget, Playback Menu and
  Special Buttons help with a complete, current UX guide built from actual
  Taption screens rendered in the **Obsidian Gold** theme. Add generated finger
  and hand contact illustrations through ChatGPT image generation so every tap,
  hold, drag, swipe, pinch and multi-finger action is visually unambiguous, and
  animate each action as a continuous `12 fps` sequence. This request updates
  help content, animation presentation and assets only; it does not authorize a
  widget behavior or layout change.

  **Current-state cause analysis.** The context-help owner already defines the
  `help-touch-widget` topic with ten ordered slides and stable image names for
  ordinary scrub, zoom controls, precise scrub, shuttle, two-finger gestures,
  tap chords, Subtitle Split, keyboard-preserving scrub, Playback Menu and
  Special Buttons. None of the ten declared `help_touch_widget_*` imagesets is
  currently present in `ios/Taption/Assets.xcassets`, so
  `HelpScreenView.resolvedSlideImageName` intentionally renders every card as
  text-only. The current Special Buttons slide explains placement generically
  but does not enumerate the behavior, precondition, disabled state or terminal
  result of all sixteen live `SpecialButtonCatalog` actions. Several Playback
  Menu and touch gestures are grouped into one paragraph even though tap,
  long-press, directional, detent, cancellation and release behavior differ.
  Therefore adding decorative screenshots alone would preserve incomplete or
  stale instructions.

  **UX inventory before capture.** Build one mechanical coverage matrix from
  the current interaction owners, not from the existing prose. For every Touch
  Widget gesture, Playback Menu control and all sixteen Special Buttons, record
  its visible icon/glyph, required editor state, finger count, tap/hold/drag
  sequence, direction or detent, immediate visual/haptic feedback, release or
  confirmation result, cancellation path, unavailable state, accessibility
  action and any iPad/iPhone difference. Read behavior from the packaged
  interaction policies, `TrackpadSpecialTouchAreaView.swift`, Playback Menu
  presentation/routing, `SpecialButtonCatalog.swift`,
  `SpecialButtonActionDispatcher.swift` and their focused tests. Do not infer
  an action from its icon or preserve outdated help copy when current runtime
  and tests disagree.

  **Capture and illustration workflow.** Use a dedicated non-private sample
  project with enough clips, subtitles, gaps and transitions to expose every
  state. Select Obsidian Gold explicitly, then capture each required state from
  the connected physical iPad in landscape orientation and record exact app
  version/build/SHA, device, OS and source screenshot path under
  `ios/Reports/WH8R4M2Q7V/`. Generate one consistent transparent, clean 3D-
  illustrated hand set with the built-in ChatGPT image-generation path: one-
  finger tap/hold, horizontal and vertical drag, two-finger pinch/spread/swipe/
  double-tap and three-finger tap. Use those as transparent overlay sprites,
  then deterministically render intermediate hand positions, contact rings and
  motion arrows at exactly `12 fps` over the untouched actual-app background.
  Capture real UI state keyframes when a control changes state; do not ask the
  image model to invent the pressed/result state. Do not ask the image model to
  redraw the full app screen, invent controls, generate labels or alter
  Obsidian Gold colors; a pixel-diff outside the declared overlay/state mask
  must remain zero.

  **Help authoring and animation contract.** Keep every animation frame free of
  localized prose so one visual can serve every language. Put action name,
  exact steps, feedback, result, cancellation and limitations in the normal
  Help slide text, with authored English source and reviewed Korean through
  `Language/screens/help.json` and the generated localization pipeline. Create
  one slide for every individual UX action, including each of the sixteen
  Special Button actions; do not group multiple actions into one replacement
  slide. Each slide owns one actual-app base/keyframe set plus a bounded 12fps
  hand/contact/motion sequence whose duration follows the real gesture and is
  clamped to `1...3 seconds`. With Reduce Motion disabled, the sequence starts
  when its slide becomes visible and repeats continuously while it remains
  visible; offscreen or background slides stop consuming animation resources.
  With Reduce Motion enabled, show the stable start/result presentation without
  autoplay and run one complete sequence only after the user taps it, ending on
  the result frame; another tap replays from the start. Retain stable frames for
  loading failure, backgrounding and accessibility snapshots. Retain
  stable slide IDs where one existing slide already maps one-to-one to the
  action, and add deterministic IDs/orders for every split or missing action.
  The same sequence must render in both the full Help screen and the `?`
  context popup without clipping, illegible fingers, hidden controls or more
  than one offscreen animation consuming resources.

  **Expected owner/allowlist.** Help content and final assets belong to
  `Language/screens/help.json`, generated
  `ios/Taption/Resources/LanguageCatalog.json` and shipping
  `Localizable.strings`, plus narrowly named static app-capture/keyframe and
  transparent hand/overlay assets under `ios/Taption/Assets.xcassets`. Animation
  metadata and rendering stay inside the existing Help owner: extend
  `Core/Common/Help/HelpContent.swift`,
  `UI/Release/Components/Help/HelpScreenView.swift` and, if the current shared
  renderer cannot remain narrow, add one dedicated
  `UI/Release/Components/Help/HelpGestureAnimationView.swift`. Reuse that view
  from `ContextHelpPopupView.swift`; do not add separate full-Help and popup
  playback engines. Choose a compact frame/transform representation that stores
  the actual app background once instead of shipping twelve duplicated full-
  screen screenshots per second. Touch Widget, Playback Menu, Special Button
  catalog/dispatcher, settings, project and timeline owners are inspection-only
  unless a separately numbered behavior defect is found and approved.

  **Focused tests and evidence.** Extend Help content tests so every matrix
  action maps to at least one stable slide and every declared screenshot asset
  exists in the built bundle. Pin unique slide IDs/orders, English/Korean text,
  no missing or orphan assets, all sixteen Special Button identities, and the
  absence of generated text inside visual assets. Add a deterministic clock
  test proving exactly twelve distinct presentation steps per second for every
  `1...3 second` action, terminal-frame reachability, continuous looping while
  visible, deterministic restart after visibility changes, offscreen/background
  pause, one active decoder and bounded decoded memory. With Reduce Motion on,
  prove zero autoplay, stable start/result frames, exactly one full sequence per
  tap and a final stopped result frame. Verify
  the full Help screen and context popup at regular iPad and compact iPhone
  sizes, Dynamic Type, VoiceOver order, Obsidian Gold contrast, scroll
  reachability and aspect fit. Separately inspect every final frame at full
  pixel resolution, prove the underlying app capture is unchanged outside the
  hand/arrow/UI-state mask. A source string, generated hand, animation or
  screenshot alone does not prove the live gesture.

  **Confirmed owner decisions.** Limit coverage to the existing Touch Widget,
  Playback Menu and Special Buttons help topic. Capture the connected physical
  iPad in landscape orientation, create one slide per UX action, use a clean 3D
  illustrated hand, and place no words inside the image. Animate every action
  at exactly `12 fps` for its natural `1...3 second` duration. While visible,
  continuously repeat the sequence. When Reduce Motion is enabled, present the
  start/result still state and play once only on tap, stopping on the result;
  another tap replays it. These decisions complete the WH interview. Until a
  later explicit batch `ㄱㄱ`, do not capture screens, invoke image generation,
  create assets, change help copy, build or run Git operations.

# Clip Edit full subtitles, touch states and synchronized clip focus

- [ ] `CE8D4S2K7V` Make Clip Edit expose the requested complete subtitle
  presentation, preserve a clear tap-versus-lift visual state, and make one
  clip tap move the playhead, video player and subtitle editor to one exact
  frame. The product decisions below are confirmed; keep this queued until a
  later explicit `ㄱㄱ` or `전체 진행` authorizes implementation.

  **Current behavior and cause analysis**

  1. `ClipEditSubtitlePreviewPolicy.textsByClipID` already sends every non-gap,
     non-empty subtitle overlapping each clip in deterministic time order. The
     visible `ClipEditSubtitleViewport` then constrains that complete array to
     a fixed three-row, `76 pt` viewport and constrains every row to one line
     with tail truncation. Therefore “show all subtitles” can mean either all
     rows at once or the complete text of each row; these require different
     layout contracts and must not be guessed.
  2. A thumbnail tap and a tap inside its subtitle viewport already select the
     clip. Selection uses the theme's semantic selection outline, while a
     qualified lift uses the destructive outline. The current source does not
     guarantee that every custom theme renders the first state as literal
     yellow.
  3. Clip lift already uses a `0.5 s` long press and the lifted thumbnail uses
     the red movement outline. Stable-ID thumbnail order is published inside
     the input callback; the more expensive document/subtitle/player preview
     is coalesced to the physical display cadence. Preserve this owner instead
     of adding a second drag state machine or moving whole-document work onto
     the pointer path.
  4. A clip tap currently selects the coordinator clip and seeks exactly to
     `clip.timelineStartFrame` with `clearsSelection: false`. It does not
     explicitly resolve and publish a subtitle-editor target, so an earlier
     subtitle selection can remain while the playhead and player move to the
     new clip. The missing contract is one atomic clip-focus plan containing
     the stable clip ID, exact target frame and resolved subtitle ID or explicit
     no-subtitle result.

  **Approved solution**

  1. Keep `ClipEditSubtitlePreviewPolicy` as the full ordered data owner and
     change only the viewport/text presentation selected in decision 1. Do not
     duplicate subtitle slicing, mutate subtitle data or replace the canonical
     clip projection cache.
  2. Treat the thumbnail and subtitle viewport as one stable clip item's
     approved reorder-start regions, while preserving vertical subtitle
     scrolling and horizontal axis arbitration. Use explicit
     `idle -> selected -> qualified drag` presentation: a completed stationary
     tap publishes the selection state, while movement reaching `8 pt`
     immediately promotes the same touch to the red lifted state. Every
     delivered drag sample moves the lifted card and crossed cards immediately;
     release publishes the terminal sample and commits the displayed order
     once. A qualified drag must not emit a trailing tap or wait for the current
     `0.5 s` long press.
  3. Resolve a clip tap once to the exact clip-start frame, pause playback, then
     synchronously publish that same frame to the playhead/timeline,
     AVPlayer-backed video surface and subtitle-editor selection before the
     input callback returns. A clip without an eligible subtitle clears the
     subtitle-editor selection instead of retaining a stale row.
  4. Keep the pointer hot path allocation-bounded and free of subtitle
     rematerialization, persistence, composition rebuilds and full-document
     sorting. Measure synchronous input work separately from physical display
     presentation: record p50, p95, maximum, count, overruns, display stalls,
     preview seek latency, composition rebuild count, CPU, peak RSS and thermal
     state on the representative saved project.

  **Initial owner and focused-test allowlist**

  1. UI/gesture/layout:
     `ios/Taption/UI/Release/Features/ClipReorderMode/ClipReorderThumbnailProvider.swift`.
  2. Presentation data and selection plan only when required by the approved
     answers:
     `ios/Taption/UI/Release/Features/ClipReorderMode/ClipReorderModeCoordinator.swift`,
     `ios/Taption/ContentView.swift` and
     `ios/Taption/UI/Release/ContentViewModel+NLEClipReorderMode.swift`.
     Do not expand into package policy, project persistence, subtitle mutation,
     composition or localization owners unless a focused reproduction proves
     that the existing bridge cannot satisfy the contract.
  3. Focused proof begins with
     `ios/TaptionTests/UX/ClipReorderModeCoordinatorTests.swift`,
     `ios/TaptionTests/UX/TrackpadSpecialTouchAreaViewTests.swift`,
     `ios/TaptionTests/UX/EditorInputCallbackVisibilityContractTests.swift`
     and the relevant Clip Edit selectors in
     `ios/TaptionTests/UX/NLEClipStripTimelineLayoutTests.swift`. Pin all-row
     ordering, the approved text layout, stationary-tap selection, exact `8 pt`
     drag promotion, selection/red state ownership, no trailing tap,
     first/middle/last drag, terminal release publication and atomic
     clip/playhead/player/editor frame identity.

  **Evidence gates**

  1. Focused tests and a generic iOS build are source gates. Compact-iPhone and
     regular-iPad Simulator checks must prove layout, scrolling, hit regions,
     Dynamic Type and VoiceOver without XCUITest.

  **Confirmed owner decisions.** Keep the fixed viewport sized for three
  normal rows, render complete multi-line cue text and make every overflow
  portion reachable through its internal vertical scroll. Both the thumbnail
  and subtitle viewport may initiate reorder at `8 pt`; a stationary touch
  remains selection, and vertical subtitle scrolling keeps its axis ownership.
  Selection and drag use each theme's authored semantic selection and
  destructive colors. A clip tap targets the exact clip start and always
  pauses playback; if the clip has no eligible subtitle, clear the subtitle
  editor selection. Keep the established `4.167 ms` synchronous-work budget.

# Increase separation between the complete Clip Edit subtitle rows

- [ ] `SG8R4M2Q7V` Keep every subtitle belonging to each Clip Edit clip in the
  ordered subtitle list, and increase only the empty vertical space between
  adjacent subtitle rows so each cue is visibly distinct. Integrate this with
  the subtitle-presentation decision in `CE8D4S2K7V`; do not create another
  subtitle list or clip projection.

  **Current behavior and cause analysis.**
  `ClipEditSubtitlePreviewPolicy.textsByClipID` already supplies every non-gap,
  non-empty subtitle overlapping each clip in deterministic time order, and
  `ClipEditSubtitleViewport` iterates the complete array without `prefix(3)`.
  The viewport shows three fixed `20 pt` rows at a time and provides vertical
  scrolling for later rows, but each `Text` is currently forced through
  `.lineLimit(1)` and tail truncation. That is why a long cue appears with an
  ellipsis even though the complete cue remains in the underlying array.
  Adjacent rows use the shared `TaptionDesignMetrics.compactSpacing` token,
  currently `8 pt`; this is the only intentional visual separator. The same
  viewport is used by fixed cards and the floating dragged card, so a second
  rendering path is unnecessary.

  **Proposed solution.** Preserve the full ordered array and the existing
  vertical-scroll/axis-lock behavior. Change the row-to-row spacing from the
  compact semantic token to the next shared semantic spacing step,
  `TaptionDesignMetrics.standardSpacing` (`12 pt`). Remove the one-line limit
  and tail truncation so each cue wraps to its complete natural multi-line
  height, with `20 pt` retained only as the minimum row height. Derive scroll
  bounds and VoiceOver movement from measured cumulative row heights plus the
  shared spacing rather than `rowCount * 20`, and apply the identical policy to
  fixed and lifted cards. Do not add cards, borders, divider lines, per-row
  backgrounds or raw duplicated spacing literals. Do not truncate cue text or
  the underlying list, alter cue timing/order or change the transparent
  horizontal pan lane.

  **Confirmed owner decisions and compact fit rule.** Present three cues at
  a time and keep every later cue reachable by vertical scrolling; never
  abbreviate a cue with an ellipsis. Use `12 pt` between adjacent cues and let
  each row grow vertically until its entire sentence is reachable. Keep the
  viewport height equal to three normal rows even when unusually long cues
  wrap beyond it; expose the complete wrapped content through internal vertical
  scrolling without truncating text, shrinking type or removing the horizontal
  pan lane.

  **Expected owner/allowlist.** Limit source to
  `ios/Taption/UI/Release/Features/ClipReorderMode/ClipReorderThumbnailProvider.swift`
  and focused tests to
  `ios/TaptionTests/UX/ClipReorderModeCoordinatorTests.swift` and
  `ios/TaptionTests/UX/TrackpadSpecialTouchAreaViewTests.swift`. Do not change
  ThemeKit token values, Clip Edit package policy, coordinator data,
  persistence, localization or canonical subtitles. The current semantic
  `12 pt` token is sufficient; stop for owner approval if a new design token
  or data-dependent card height becomes necessary.

  **Focused verification.** Pin complete stable time ordering with zero list
  or text truncation; three-cue presentation; `20 pt` minimum rows with exact
  multi-line text; `12 pt` inter-row gaps; cumulative variable-height scroll
  bounds for zero, three, four and five-or-more cues; one-cue VoiceOver scroll
  steps; identical fixed/lifted-card presentation; vertical subtitle
  navigation versus horizontal filmstrip pan; and compact-height/footer/hit-
  target stability.
  Run focused tests and regular-iPad/compact-iPhone Simulator visual checks.

# Bring Clip Edit horizontal panning inside the interaction budget

- [ ] `CL8R4M2Q7V` Reproduce and repair the owner-reported very slow left/right
  filmstrip drag in Clip Edit on the connected physical iPad. The synchronous
  input callback must stay within the existing 240-Hz work budget, while actual
  visible motion is judged separately against the physical 120-Hz display
  budget. Integrate this performance lane with `CE8D4S2K7V`; do not redesign
  Clip Edit or change its subtitle, selection or reorder semantics.

  **Current evidence and missing measurement.** The live device inventory on
  2026-08-28 reports an attached iPad Pro 12.9-inch (6th generation). The
  owner's direct observation is valid product-failure evidence for slow motion,
  but there is no same-session numeric trace yet. Existing
  `nle_clip_edit_input_latency` instrumentation begins only after the 0.5-second
  lift into clip-reorder drag, and presentation latency measures document-order
  publication; neither records ordinary horizontal filmstrip pan. Historical
  logs prove projects with hundreds of clips exist, but they do not prove the
  current pan latency or its cause. Do not claim a baseline PASS/FAIL number
  until the exact installed version/build/SHA, representative project, gesture
  sample counts and visible timestamps are captured together.

  **Current source path and competing hypotheses.** Both the subtitle viewport
  and its transparent lower lane deliver cumulative SwiftUI `DragGesture`
  translation to `applyHorizontalPanTranslation`. Every accepted sample calls
  `filmstripScrollPosition.scrollTo(x:)`; `onScrollGeometryChange` then writes
  the observed content offset back into `@State` owned by the complete
  `ClipReorderTouchpadView`. The horizontal strip is currently an eager
  `HStack` containing every clip card, including image, subtitle viewport and
  gestures. The cheapest distinguishing measurements must separate:

  1. nested vertical-scroll/axis-lock gesture delivery producing too few or
     delayed horizontal samples;
  2. `scrollTo` plus geometry readback causing a high-frequency parent-state
     invalidation loop;
  3. eager all-card layout/materialization making each offset publication grow
     with clip/subtitle count;
  4. thumbnail decode, main-actor contention, memory pressure or thermal state
     rather than the pan algorithm itself.

  **Measurement-first repair plan.** Add bounded, privacy-safe horizontal-pan
  instrumentation separate from reorder drag: gesture/session ID, input
  surface, input inter-arrival, callback start/end, requested and clamped
  offset, geometry-observed offset, first visible presentation time, update and
  layout/readback counts, dropped/coalesced samples, main-actor stalls,
  thumbnail/card materialization count, CPU, peak RSS, thermal state and any
  composition/static-surface rebuild. Record p50, p95, maximum and count for
  synchronous work and visible presentation independently. Do not log media or
  subtitle text and do not allocate/log once per sample beyond a preallocated
  bounded recorder.

  Select the smallest repair from the trace. If the state/readback loop is the
  cause, isolate the high-frequency content offset from the parent SwiftUI
  observation graph and directly mutate one retained scroll surface without
  animation on every delivered sample; publish seek-bar/readback state at the
  display boundary without feeding it back into the same input callback. If
  eager materialization is proven, virtualize offscreen cards and derive
  fixed-slot target centers from the existing pure slot geometry rather than
  requiring every card frame to exist; retain exact stable-ID reorder,
  lift-under-finger and edge-scroll behavior. If gesture arbitration is the
  cause, fix only horizontal-versus-vertical ownership without enlarging or
  moving hit regions. Never throttle away terminal input, freeze visible
  content until release, change drag distance/sensitivity, perform document
  work per sample or add a timer/task hop before visibility.

  **Source and Simulator behavior acceptance.** The bounded input benchmark
  must keep synchronous `p95` and `max <= 4.167 ms`. Pan direction and
  sensitivity must match the existing Touch Widget navigation mapping exactly;
  both directions and direction reversal must be symmetric, endpoints must
  clamp exactly, and the subtitle-region and transparent-lane paths must agree.
  There must be zero clip-order mutation, document publication, Undo/save,
  composition rebuild or subtitle rematerialization during ordinary pan.

  **Confirmed owner decisions.** The reported slow interaction is ordinary
  horizontal filmstrip navigation initiated from either the subtitle viewport
  or the transparent lower pan lane. Both delayed/stuttering presentation and
  insufficient travel distance are failures. Match Touch Widget sensitivity,
  and require input `p95` and `max` at or below `4.167 ms`. If measurement
  proves the current SwiftUI scroll path cannot meet that limit, a directly updated
  `UIScrollView` adapter is approved only inside the existing Clip Edit owner.

  **Expected owner/allowlist.** Start with
  `ios/Taption/UI/Release/Features/ClipReorderMode/ClipReorderThumbnailProvider.swift`
  and focused tests in
  `ios/TaptionTests/UX/ClipReorderModeCoordinatorTests.swift`,
  `ios/TaptionTests/UX/TrackpadSpecialTouchAreaViewTests.swift` and the nearest
  existing input-callback/performance test. A narrow retained-scroll adapter
  may be added only under the same ClipReorderMode feature owner if measurement
  proves `ScrollPosition` cannot meet the budget; request that exact new-file
  allowlist before creating it. Do not edit `ContentViewModel`, package edit
  policy, project persistence, thumbnail decode, localization or global
  timeline scrolling without a trace that proves that owner is responsible.

  **Verification sequence.** Add pure offset/clamp/direction tests,
  high-card-count bounded-work tests, same-callback requested-offset publication
  and regressions for vertical subtitle scroll, tap selection, 0.5-second lift,
  multi-slot reorder, edge-scroll and terminal release. Run focused tests, a
  serialized generic build and compact-iPhone Simulator behavior.

- [ ] `CD8R4M2Q7V` Extend the same Clip Edit performance lane to both ordinary
  horizontal navigation and lifted clip reorder, reuse the admitted NLE
  projection cache, and keep thumbnail decoding bounded to the rendered size.
  Integrate this request with `CE8D4S2K7V`, `CL8R4M2Q7V` and the existing
  `CN8L4E2Q7V` physical cache gate; do not create a second clip/subtitle cache,
  drag state machine or persistence format.

  **Confirmed interview decisions (`2 / 1 / 1 / 2 / 1`).** Both the ordinary
  filmstrip pan and clip-reorder drag are in scope. Thumbnail movement reaching
  `8 pt` starts reorder immediately, while a stationary tap remains selection.
  Reuse the existing persistent frame projection cache; during one Clip Edit
  session cache only lightweight stable-ID order and subtitle ownership plus
  the visible and adjacent heavy card/image materialization. Preserve the
  current display-scale decode ceiling of `840 x 348 px` rather than requesting
  source-resolution images. Add privacy-safe cache hit/miss, decoded pixel
  size/time, clip/subtitle counts and drag p50/p95/max/count, then validate the
  result from a newly collected iCloud app log.

  **Current cause and no-op findings.** The live source already passes the
  rendered pixel budget to `AVAssetImageGenerator.maximumSize`; its maximum
  `280 x 116 pt` display size at scale 3 is exactly `840 x 348 px`. Therefore
  replacing an assumed original-resolution thumbnail path is not currently a
  justified source change. The persistent `NLEClipEditProjectionCache` and
  project cache store also already own canonical frame slots and subtitle
  pieces. Remaining competing causes are the current `0.5 s` reorder
  qualification, eager all-card SwiftUI materialization, `ScrollPosition` plus
  geometry-state feedback during pan, full ordered-presentation reconstruction
  when a dragged card crosses slots, cache misses/decode contention, or device
  memory/thermal pressure. The new metrics must distinguish these before any
  wider owner is edited.

  **Smallest complete solution.** Replace only the thumbnail reorder
  recognizer with a deterministic tap-versus-drag state machine: stay eligible
  for selection below `8 pt`, promote once at the threshold, publish the first
  lifted frame in that same callback, and never emit a trailing tap after
  promotion. Keep the retained pointer surface and precomputed slot centers on
  every delivered sample; update stable-ID order only when a slot boundary is
  crossed, publish the terminal sample, and commit document/Undo/save once on
  Confirm. Keep the existing persistent projection cache unchanged. Maintain a
  bounded session index for stable-ID order and clip-to-subtitle membership,
  materialize only visible plus adjacent cards, and keep the existing
  cost-bounded thumbnail cache/in-flight deduplication with cancellation and
  memory-pressure eviction. Never evict a currently visible or lifted card,
  freeze motion, omit subtitle rows or decode synchronously on the input path.

  **Diagnostics contract.** Use a preallocated bounded session recorder and
  summary events, not one unbounded log allocation per pointer sample. Record
  cache kind, hit/miss, requested and actual decoded pixel size, decode and
  wait duration, visible/adjacent materialization counts, total clip/subtitle
  counts, input surface, drag kind and p50/p95/max/count for synchronous work
  and visible presentation separately. Record composition/static-surface
  rebuild count, peak RSS, thermal state and cancellation. Never log subtitle
  text, media/project filenames, file paths, stable IDs, prompts or credentials.

  **Allowlist and focused proof.** Start with
  `ios/Taption/UI/Release/Features/ClipReorderMode/ClipReorderThumbnailProvider.swift`
  and
  `ios/Taption/UI/Release/Features/ClipReorderMode/ClipReorderModeCoordinator.swift`;
  reuse, but do not modify, the package projection cache and project cache store
  unless the trace proves a cache correctness defect. Focused tests remain
  `ClipReorderModeCoordinatorTests`, `TrackpadSpecialTouchAreaViewTests`,
  `EditorInputCallbackVisibilityContractTests` and the nearest Clip Edit
  performance selectors. Pin `7.99 pt` tap eligibility, `8 pt` same-callback
  promotion, no trailing tap, both drag paths, first/middle/last and reversal,
  bounded visible-adjacent materialization at high clip/subtitle counts,
  `840 x 348 px` maximum decode, cache invalidation on source revision, terminal
  release and zero per-sample composition/document work.

  **Evidence gates.** Run focused tests, a serialized generic build and the
  compact-iPhone Simulator regression. Require synchronous p95 and max
  `<= 4.167 ms`, truthful cache/decode metrics, zero dropped terminal input and
  exact frame/subtitle/order behavior in the source-owned benchmark.

# Show source and live boundary arrows during clip and subtitle trim

- [ ] `AH8R4M2Q7V` For the selected leading or trailing arrow handle during
  clip-segment and subtitle-segment length adjustment, keep one dimmed origin
  arrow and make one active arrow follow the live destination guide. In the
  clip/waveform band, place waveform pixels visually in front of arrow/handle
  pixels while preserving the current gesture and accessibility hit priority.

  **Current cause and superseded contract.** Subtitle trim currently splits
  pixels through `SubtitleSegmentTransientArrowOwnershipPolicy`: the grabbed
  edge is removed from the canonical retained node and only the top-level live
  arrow follows transient geometry. This matches the older `SA8T5M2Q7N`
  physical wording that required arrows only at live positions, but conflicts
  with the new request to retain a faint origin reference. Clip trim instead
  keeps canonical arrow chrome in the retained clip surface while
  `WaveformPanelView.nleClipTrimGhostOverlay` draws the live red dashed guide;
  it does not draw a matching active arrow at the guide. Clip arrow pixels,
  waveform pixels and transparent trim hit targets are also coupled through
  sibling surface order, so changing one SwiftUI `zIndex` without separating
  visual and interaction ownership can either hide required chrome or steal
  the existing touch route.

  **Exact visual contract.** Only the grabbed edge receives the two-position
  treatment. At touch-down, preserve its original-frame arrow using the
  existing semantic inactive-arrow color and exactly `0.50` visual opacity.
  On every accepted drag sample, draw one same-size, same-direction active
  arrow centered on the frame-exact red dashed destination guide. Resolve the
  active fill through the existing semantic selected boundary-arrow role
  (blue in the shipping palettes), never a raw RGB literal. The opposite edge
  keeps its existing state. The destination arrow is presentation-only and
  must not create a second gesture or accessibility element. On cancel, remove
  the destination arrow and restore the origin arrow's normal state; on release,
  publish the terminal frame, remove the origin echo and leave exactly one
  canonical active arrow at the committed boundary.

  **Layer and input contract.** In the clip band, use explicit visual planes in
  this order: clip body/chrome, dimmed origin plus live active arrow pixels,
  waveform pixels, red dashed destination guide, then the existing transparent
  trim interaction surface. The waveform and both passive arrow echoes remain
  non-hit-testable. The existing selected-edge high-priority drag target,
  minimum touch size, coordinate space, gesture callbacks, accessibility ID
  and UIKit pass-through/exclusion ownership stay unchanged above the visual
  stack. Do not solve the request by moving, shrinking or duplicating the touch
  target, by letting the waveform claim input, or by adding a second waveform
  renderer. Subtitle-lane stacking remains local to the subtitle surface; only
  the shared origin/live-arrow behavior is unified.

  **Implementation boundary.** Reuse the already published active boundary
  edge and transient frame; do not add document state. Extend the shared arrow
  presentation policy so retained and SwiftUI fallback routes derive the same
  origin visibility, semantic fill and opacity. The existing subtitle
  `activeBoundaryArrowLayer` must follow the same live frame used by its red
  guide. Add the clip destination arrow to the existing trim-ghost transaction
  so guide and arrow cannot diverge by one callback. Keep document, Undo and
  save mutation on release only, with no layout rebuild, seek, sort or
  persistence work per sample.

  **Expected owner/allowlist.** Start with
  `ios/Taption/UX/Release/SubtitleSegmentArrowVisibilityPolicy.swift`,
  `ios/Taption/UX/Release/SubtitleBoundaryHandleVisualPolicy.swift`,
  `ios/Taption/UI/Release/TimelineTrackHostView.swift`,
  `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`,
  `ios/Taption/UI/Release/NLEClipStripView.swift` and
  `ios/Taption/UI/Release/WaveformPanelView.swift`. Use the existing ThemeKit
  semantic arrow colors and opacity token adapters; do not change ThemeKit
  palette values or gesture/package/document owners. If cross-surface waveform
  ordering cannot be completed inside `WaveformPanelView` without altering the
  retained host mount, stop and request the exact additional owner before
  editing it.

  **Focused tests and evidence gates.** Update
  `SubtitleSegmentArrowVisibilityPolicyTests`,
  `SubtitleBoundaryHandleVisualPolicyTests`,
  `TimelineSurfaceSwapParityTests`, retained-surface arrow tests and
  `NLEClipStripTimelineLayoutTests`. Pin leading/trailing, interior/exterior,
  retained/fallback, normal/edit and attached-seam cases; exact origin frame,
  inactive semantic color and `0.50` opacity; active arrow/guide center-X parity
  on every sample; arrow direction/size parity; waveform-above-arrow visual
  ordering with unchanged high-priority hit ownership; cancel/release cleanup;
  and no duplicate arrows or accessibility nodes. Run focused tests and
  Simulator motion proof.

# Cut-analysis v1.3 performance, memory and accuracy program

Current status (2026-08-27): sealed `TaptionCutAnalysisRuntime 1.2.0` remains
the v1.2 full-diagnostics-off-main baseline. The v1.3 long Cut tail is blocked
on corpus admission; private ignored evidence at
`ios/Reports/CO9P4M2Q7X-corpus` contains `60 / 60` unique samples (`48` tune,
`12` holdout). Independent A3 review currently retains `55` candidates: `7`
frame-accurate hard-cut proposals and `48` items requiring adjudication.
Independent B3 review retains `38` coarse candidates, all requiring
adjudication. Mechanical SHA/FPS/timebase matching confirms that A3 and B3
reviewed the same media, but B3 authored no exact boundary frame. The two lanes
therefore share `0` exact proposals; only A3 frame `12873` at `214.550 s` for
record `7f936757d803` falls inside its B3 coarse interval, which is not an exact
agreement. Twelve additional ambiguous A3 items overlap B3 coarse intervals and
can be grouped for review. Partial adjacent-frame owner adjudication is now
recorded; remaining candidate adjudication and corpus sealing stay open; see
`ios/Reports/CO9P4M2Q7X-corpus/AD8M4Q2K7P-independent-cross-review.md`.
Owner-free integrity validation is complete in
`ios/Reports/CO9P4M2Q7X-corpus/AR9M4Q2K7P-mechanical-validation-20260827.md`:
manifest/inventory/A3/B3/B4 identities and splits agree, all redaction-ledger
artifact hashes match and no private paths appear in the redacted ledgers. Its
then-current admission readback was `0` exact labels with `sealed = false`;
the partial owner admission below supersedes only that count. This remains a
mechanical-integrity PASS, not a corpus or accuracy seal.
Owner-free focused validation is also complete in
`ios/Reports/CO9P4M2Q7X-corpus/CO9P4M2Q7X-focused-validation-20260827.md`:
`TaptionCutAnalysisKit` is `115 / 115` PASS, the ladder build/evaluation scripts
are `22 / 22` and `30 / 30` PASS, and the two focused app suites are `35 / 35`
PASS with no XCUITest execution. Current aggregate app telemetry is covered,
but low-level reader/Vision/scratch metrics cannot be read from the immutable
sealed binary and the app may not switch to the newer source-package route
before owner adjudication and exact source-versus-runtime parity. These are
current-contract PASS facts, not a v1.3 accuracy or performance seal.
The first owner decision is isolated in
`ios/Reports/CO9P4M2Q7X-corpus/AR9M4Q2K7P-owner-exact-proposals-20260827.md`
and its adjacent-frame visual sheet: two independent visual readbacks classify
all seven A3 exact proposals as hard-cut approval candidates, including one
holdout truth row that must not guide tuning. B4's 20 proposed hard/gradual rows
were independently rechecked in `AR9M4Q2K7P-owner-b4-review-20260827.md`; the
result is `4` hard, `1` gradual, `11` no-transition and `4` ambiguous,
materially contradicting B4's automatic `9 / 11` proposal split. Nothing was
admitted at that review checkpoint. A subsequent PTS audit in
`AR9M4Q2K7P-b4-pts-correction-20260827.md` rejects B4's average-FPS frame
conversion for irregular-rate sources: three visually retained hard cuts map to
exact decoded first-new frames `2015`, `2015` and `1953`, while the retained
gradual range maps from the authored `2118...2121` to `2082...2085`. Every B4
admission must use the corrected per-source PTS mapping; no global frame offset
is valid. Grouping twelve overlapping A3 windows into six media-level decisions
produced an initial lower bound of `81` decision groups (`72` tune, `9`
holdout), but the complete B4 coarse-interval diagnostic in
`AR9M4Q2K7P-b4-full-interval-scene-scan-20260827.md` shows that this is not a
complete exact-frame queue: 18 retained intervals completed, nine emitted
scene peaks above the diagnostic threshold, and 14 of the 19 peaks scoring at
least `0.5` fall outside every A3 candidate window. A single B3 interval may
therefore contain multiple transitions. The initial exact container-PTS review
of 19 high-score peaks retained by the per-source top-five export is complete in
`AR9M4Q2K7P-exact-high-peak-review-20260827.md`: exact CFR frame mapping and
four-frame strips classify `13` as exact hard-cut candidates (one already in
A3), `4` as hard-cut events whose first-new frame is one frame earlier, and `2`
as no scene transition. Three independent reviewers covered disjoint sets; no
label was admitted at that review checkpoint. The owner first approved the
original decision groups `1`, `2` and `3`, then approved the bounded exact
mid-peak, omitted-high correction and exact lower-peak packets. The canonical
owner ledger and `AR9M4Q2K7P-owner-admission-20260827.md` now admit `77`
decisions: `59` hard cuts, `1` gradual transition and `17` no-transition
decisions. This yields `60` exact transition labels (`57` tune, `3` holdout)
across `73` tune and `4` holdout decisions; holdout truth remains isolated
from tuning.
`AR9M4Q2K7P-exact-mid-peak-review-20260827.md` contributes `16` exact hard
cuts (`15` tune, `1` holdout), including frame `5189` after a blind tie-break
and expanded-strip confirmation.
`AR9M4Q2K7P-omitted-high-peak-correction-20260827.md` contributes `6` exact
tune hard cuts plus `1` layout-only
no-transition decision. `AR9M4Q2K7P-exact-lower-peak-review-20260827.md`
contributes `11` exact tune hard cuts and `3` no-transition decisions. The
five candidate-specific ambiguous events and remaining sub-`0.3`, zero-peak
and coarse intervals stay pending. The corpus remains `sealed = false`, so
this partial admission does not authorize a v1.3 runtime seal, source adoption,
TestFlight upload or device delivery.
No v1.3 seal/tag exists, so keep this item unchecked. The owner separately
authorized internal TestFlight delivery
of clean app candidate `00.01.67 (168)` under `TF9K4M2Q8R`; that distribution
does not seal v1.3 or convert these quality gates to PASS.

Owner clarification (2026-08-26): local analysis of the 60 private corpus
videos is approved. Two independent Luna labelers may produce separate frame
truth candidates, with every disagreement reserved for owner adjudication.
The sealed 1.2.0 artifact remains immutable; only a fully admitted result may
become the new canonical 1.3.0 runtime.

- [ ] `CO9P4M2Q7X`, `AR9M4Q2K7P` Optimize and strengthen the canonical Cut Analysis library
  without modifying or rebuilding the sealed `TaptionCutAnalysisRuntime 1.2.0`
  artifact. This item owns a future source candidate, benchmark and adoption
  program; it does not duplicate the attached-fixture subtitle/cut proof
  `VC9M4Q2K7P`, the exact red-to-green frame-90 correction `CF9R1M2Q7P`, or the
  remaining v1.2 distribution closeout in `CR9V4M2Q7W`. Treat those three and
  the completed 76,074-frame v1.2 physical baseline as protected inputs and
  execute this item only after their current evidence has been reconciled.

  **Measured starting point and cause analysis**

  1. Freeze the existing controlled 4K fixture and v1.2 report as the first
     differential baseline. Its 96-second source currently passes all 21
     levels with seven cold repetitions, including `+10 = 63/63`, zero extras
     and exact frames. On the Mac reference lane, total p50/p95 is
     `29.824/30.053 s` at `-10`, `51.463/51.759 s` at `0`, and
     `66.974/67.364 s` at `+10`; the corresponding real-time factors are
     `0.310`, `0.536` and `0.697`. Process RSS high-water is approximately
     `400-401 MiB`. These are relative Mac measurements, not physical-iPad
     claims.
  2. More than 99% of the lower-level run time is currently decode and feature
     preparation, not candidate selection or boundary refinement. At `+10`,
     gradual-transition evaluation is separately visible at about `1.722 s`
     p50. Optimize the measured decode/feature and gradual owners first; do not
     spend the first iteration rewriting the already sub-millisecond
     lower-level candidate phase.
  3. The sealed-runtime app route currently calls `prepare(source:)` without a
     level, which creates the all-level feature plan, and only later calls
     `analyze(prepared:level:)` with the selected level. It then always calls
     `transitionDiagnostics(prepared:)`; that method runs
     `GradualTransitionDetector` even though app recovery consumes hard,
     structural, local, persistent and flow diagnostics rather than the
     gradual score. This may be preserving the current zero/partial-candidate
     recovery behavior, so classify it as a verified cost and an unproven
     intent: no selected-level shortcut is admissible until recovery decisions
     and final boundaries match v1.2 on the protected corpus.
  4. `CutAnalysisFeatureCache` decodes uncompressed 8-bit NV12 and performs
     several scalar lattice passes per frame. It repeatedly derives oriented
     sample coordinates and bin indexes and stores multiple small arrays per
     `CutFrameFeature`. `DenseEdgeFlowAnalyzer` additionally scales luma to a
     fixed surface, creates normalized/Sobel/tile scratch arrays, and performs
     serial Vision optical-flow requests. `GradualTransitionDetector` evaluates
     every start against spans `6...36` with repeated detail-vector work. These
     are optimization candidates, not permission to change their numerical
     meaning together.
  5. Keep Vision serialization. Apple describes optical flow as
     resource-intensive and permits only one request at a time; speed work must
     reduce requests, reuse memory or improve nomination rather than submit
     concurrent requests. Reuse a preallocated `vImageScale_Planar8` temporary
     buffer for repeated video scaling as recommended by Apple. References:
     [VNGenerateOpticalFlowRequest](https://developer.apple.com/documentation/vision/vngenerateopticalflowrequest?changes=l__6_8),
     [TrackOpticalFlowRequest](https://developer.apple.com/documentation/vision/trackopticalflowrequest),
     [vImageScale_Planar8](https://developer.apple.com/documentation/accelerate/vimagescale_planar8%28_%3A_%3A_%3A_%3A%29?language=objc), and
     [AVAssetReaderTrackOutput](https://developer.apple.com/documentation/avfoundation/avassetreadertrackoutput).

  **Non-negotiable behavior contract**

  1. Preserve supplied-FPS/PTS frame truth, hard-cut first-new-frame semantics,
     gradual interval/midpoint semantics, deterministic output, chronological
     awaited callbacks, cancellation, level `-10...+10` cumulative
     monotonicity and exact saved split frames. Never introduce a global
     `-1 frame` adjustment.
  2. Keep the current public API source-compatible unless a measured accuracy
     requirement makes a public change unavoidable. App-only preparation,
     diagnostics and telemetry may use one narrow existing-owner SPI; do not
     add a coordinator, generic pipeline wrapper or third-party runtime
     dependency.
  3. Change one numerical stage at a time. Every performance patch first runs
     in an exact-parity mode; every intentional detector-output change is an
     accuracy candidate with its own labeled-corpus admission report and may
     not be disguised as an optimization.
  **Phase 0 - instrument the actual bottleneck**

  1. Use the same source SHA, library SHA, profile SHA and release optimization.
     Run one unreported warm-up followed by exactly seven balanced cold
     repetitions per selected level on the existing Mac reference lane.
  2. Add narrow tuning telemetry at the existing analyzer/cache owners for:
     reader wait and decode, canonical extraction, verification/detail
     lattices, orientation/scale, Sobel and cheap-edge work, Vision request
     count and elapsed time, independent nominations versus forced context,
     metric construction, gradual seeds/full windows/accepted intervals,
     callback time, scratch bytes, cache bytes, peak RSS/physical footprint,
     time to first published boundary and total wall time. Keep shipping logs
     aggregate-only and exclude frames, image data and project-identifying
     paths.
  3. Profile the same run with Time Profiler, Allocations and Points of Interest
     before choosing a rewrite. Record the top symbols and allocation sites in
     `ios/Reports/`; a proposed hot loop that is not visible in either elapsed
     time or allocation evidence is removed from the first implementation.

  **Phase 1 - remove avoidable app-route work without changing detections**

  1. Expose the analyzer's existing level-qualified preparation path through a
     narrow SPI used by the app, rather than creating a second analyzer or
     copying feature logic. Add an option for transition diagnostics to omit
     gradual scores when the consumer does not read them. The lab's current
     all-level preparation and full diagnostics remain available for tuning.
  2. Before switching the app, compare the level-qualified cache with the
     all-level cache for every level and every transition metric actually used
     by `VideoClipAnalysisZeroCandidateRecoveryPolicy`. If a low-level cache
     lacks required flow/topology/trajectory evidence, implement a two-stage
     route in the library owner: selected-level analysis first, then only the
     minimum recovery evidence for unexplained/empty regions. Do not silently
     lower recovery recall to obtain a speed result.
  3. Return or expose the result and app-consumed diagnostics from the same
     prepared cache. Remove the unconditional second gradual scan. Preserve
     progress ordering, progressive boundary publication, cancellation and the
     one final timeline/save transaction.
  4. Admission target on the frozen app benchmark, measured against v1.2 on the
     same machine: at least `45%` p50 wall-time reduction at `-10`, `20%` at
     `0`, and `2%` at `+10`, with identical boundaries and recovery decisions.
     These percentages are targets derived from the current level-specific
     timings, not PASS claims. Reject the route if p95 worsens by more than 5%,
     peak memory rises by more than 5%, or any protected result changes.

  **Phase 2 - reduce per-frame CPU and allocation cost**

  1. Precompute exact oriented Y/UV sample offsets, spatial/detail bin indexes
     and active tile ranges once per track dimensions, pixel format and
     transform. Preserve the current rounding order and assert bit-for-bit
     feature equality before deleting the scalar coordinate calculations.
  2. Give `DenseEdgeFlowAnalyzer` one bounded reusable workspace for vImage
     scale/rotate, normalized luma, Sobel X/Y, tile statistics and median
     selection. Query and retain the required vImage temporary-buffer size;
     remove per-frame kernel construction, `zip/map` products and scratch-array
     churn only where Instruments confirms them.
  3. Replace per-frame tiny heap arrays with a contiguous slab or
     structure-of-arrays layout owned by `CutAnalysisFeatureCache`, while
     retaining checked frame indexes and the current `120,000`-frame resource
     limit. Measure cache bytes and peak footprint before changing that limit.
  4. A shared normalized analysis surface may feed canonical, verification and
     detail sampling only if an A/B test proves identical sampled values,
     metrics and boundaries across orientation, HDR/SDR, 8/10-bit source,
     resolution and codec fixtures. Otherwise preserve their independent
     surfaces and optimize their exact loops instead.
  5. Admit each patch only when its changed phase improves p50 by at least 15%
     or removes at least 15% of measured allocations, with exact output parity,
     p95 no worse than 5% and no memory regression. Land or revert each owner
     independently so a fast but inaccurate
     rewrite cannot mask the responsible change.

  **Phase 3 - optimize gradual transitions and optical flow**

  1. For gradual transitions, add a cheap O(N) scalar/prefix-sum prefilter,
     merge overlapping seed windows, and run the existing full detail-vector
     validation only on the surviving clusters. Reuse bounded `Float` scratch
     and Accelerate/vDSP operations for dot products and squared distances only
     after numerical-tolerance tests. Preserve every protected interval and
     exact midpoint; target at least 50% p50 reduction in the currently isolated
     gradual phase with zero event-recall loss.
  2. Do not parallelize Vision. In a tuning-only lane, compare the deployed
     request revision and accuracy with every newer revision or stateful
     `TrackOpticalFlowRequest` actually supported by the app's deployment
     target. Record request count, request time, memory, thermal behavior and
     detector deltas; retain revision 1/low accuracy if a replacement is not
     strictly better under the admission contract.
  3. Evaluate a recall-proven cascade: run cheap photometric/edge evidence for
     all frame pairs, union independently nominated windows with fixed pre/post
     trajectory context and gradual-support windows, then issue one serial
     optical-flow request at a time. The current `+10` every-pair policy is a
     contract change, not a free optimization; reduce it only after the held-out
     corpus proves equal or better recall and the API contract is revised.
  4. Test candidate-only escalation to medium/high flow accuracy or a larger
     verification surface for ambiguous windows. Keep the cheap path for clear
     positives and clear motion negatives. Report speed and accuracy separately
     so a slower high-accuracy verifier is accepted only when it repairs a
     named error class.

  **Accuracy corpus, metrics and algorithm plan**

  1. Keep the controlled 63-boundary ladder as a protected regression fixture,
     not as general accuracy proof. Build a licensed/internal labeled corpus
     partitioned by original source/project, never by extracted clip, with
     separate tuning and untouched holdout sets. Cover hard/match cuts; low
     texture; animation, screen capture and games; pan/tilt/zoom/rotation,
     whip, shake, drone and parallax motion; exposure, flash, strobe, white
     balance, noise and compression changes; dissolves, fades, dip-to-black/
     white and wipes; overlays/subtitles/badges; portrait, landscape and
     letterbox; CFR/VFR plus duplicate or missing PTS; `23.976/24/25/29.97/30/
     50/59.94/60/120/240 fps`; H.264, HEVC and ProRes; SDR, HLG and PQ; 8/10-bit;
     1080p and 4K.
  2. Require two independent frame-level annotations and adjudication. Label a
     hard cut at the first frame of the new shot; label a gradual transition's
     start, end and midpoint; retain an uncertainty mask instead of forcing
     ambiguous frames into tuning truth. Record source license/provenance and
     keep the holdout invisible to threshold tuning.
  3. Report hard-cut precision, recall and F1; exact-frame rate and signed
     `-1/0/+1` error distribution; gradual event precision/recall, interval IoU
     and midpoint error; false positives per hour by error class; and level
     cumulative/monotonic violations. Include sample counts and Wilson
     confidence intervals, not percentages without denominators.
  4. Provisional candidate admission targets, to be frozen after corpus size is
     approved: protected ladder `63/63`, zero extras and exact frames at all
     expected levels; clean held-out hard-cut precision/recall and exact-frame
     rate each at least `0.99`; gradual event precision/recall at least `0.95`,
     midpoint p95 at most one source frame and median interval IoU at least
     `0.80`; zero false positives on designated continuous-motion/flash negative
     controls. Do not tune a threshold to pass a small holdout or exclude a
     failed category from the aggregate.
  5. Convert trajectory, gradual-window and motion magnitudes from implicit
     fixed-frame assumptions to profile-owned time/FPS-normalized values,
     quantized through the supplied rational FPS. First preserve current
     `59.94/60 fps` values exactly, then validate every listed rate. This is the
     primary correction for current `6...36`-frame gradual windows and
     pixels-per-frame flow thresholds that may behave differently by FPS.
  6. Add a candidate-only high-resolution verifier around the refinement window
     to distinguish the first truly changed frame from decode/flow lag. Use
     luma, chroma and edge evidence plus stable surrounding context; return the
     verified source frame directly and protect `CF9R1M2Q7P` frames `89/90/91`.
     Never repair one fixture with a global offset.
  7. Evaluate multi-scale motion-compensated residuals on the existing analysis
     pyramid to recover low-texture/match cuts while rejecting continuous camera
     motion. For HDR/10-bit sources, record pixel format, range, transfer and
     primaries and A/B a 10-bit-aware feature path; do not request an unsupported
     scaled high-bit-depth reader format merely to avoid a conversion.
  8. Only after the labeled corpus exists, evaluate a deterministic calibrated
     fusion of the current explainable diagnostics. Training is offline,
     coefficients are frozen in the signed profile, detector provenance remains
     inspectable, and shipping has no model/third-party dependency. Integrate
     app zero/partial-candidate recovery into the library only after frame-level
     differential parity, then retire the second app detector in a separate
     adoption patch so ownership cannot drift again.

  **`AR9M4Q2K7P` multi-angle algorithm review**

  1. Freeze the unmodified v1.2 source, profile, package tests, native CLI,
     sealed runtime hashes and app adapter as the review baseline. Put generated
     traces and reports under `ios/Reports/cut-analysis-review-<source-sha>/`;
     do not turn review output into a second product contract or edit the sealed
     v1.2 artifact. Review source package, binary consumer and app composition as
     three separate surfaces.
  2. Build one decision trace per analyzed transition: decoded frame/PTS and
     rational FPS; active profile/level; canonical, verification and detail
     feature values; independent nomination reasons; flow/gradual evidence;
     threshold comparisons; refinement window and selected frame; suppression,
     deduplication and minimum-spacing decisions; final boundary kind, score and
     minimum level. The trace is evaluation-only, excludes pixels and source
     paths, and must not slow or enlarge the shipping diagnostics path.
  3. Review temporal correctness independently from visual accuracy. Prove that
     every public boundary is chronological, unique, within `(0, frameCount)`,
     points to the first frame of the new shot, and maps to time through the
     supplied rational FPS/PTS contract without a hidden rounded-FPS or global
     offset. Audit CFR, VFR, reordered, repeated, missing and non-zero-start PTS,
     short assets and the first/last legal boundary.
  4. Review decode and image-domain correctness across supported pixel formats,
     video/full range, color matrix, transfer function and primaries; 8/10-bit
     SDR/HLG/PQ; clean aperture, pixel aspect ratio, rotation/mirroring,
     portrait/landscape and letterbox. Verify that luma/chroma conversion,
     scaling and oriented sampling address the intended source pixels and that
     aliasing or clipping cannot masquerade as a transition.
  5. Review every feature mathematically: units and expected ranges, finite-value
     handling, empty/constant tile behavior, integer overflow, Float/Double
     conversion, normalization denominator, histogram/bin boundaries, Sobel and
     motion-vector sign, comparison direction, equality/tie behavior and score
     clamping. For small hand-computable lattices, compare production output
     with an independent high-precision reference calculation.
  6. Review nomination and classification as a staged decision system. For hard,
     structural, local-change, face/subject, motion and gradual routes, map each
     acceptance and rejection gate to a named error class and prove that one
     route cannot bypass mandatory persistence or motion rejection. Inspect
     intersections as well as individual detectors: flash plus pan, overlay plus
     zoom, dissolve plus camera motion, low texture plus exposure change and
     repeated frames around a true cut.
  7. Review refinement, deduplication and sensitivity together. Establish the
     exact search window, left/right score attribution, tie-break and first-new-
     frame rule; prove adjacent cuts, overlapping gradual/hard candidates and
     minimum-spacing clusters resolve deterministically. Across `-10...+10`,
     verify the profile-defined set-inclusion direction and that a boundary's
     `minimumLevel` agrees with the first level that admits it.
  8. Review concurrency and resource behavior as correctness, not only speed.
     Inspect cancellation checks around decode, Vision, gradual loops, callbacks
     and app recovery; ordered awaited publication; progress units and terminal
     events; task expiration; cache/scratch ownership; integer size calculations
     and the 120,000-frame cap. Include the v1.1 76,074-frame failure so
     no diagnostics phase may allocate another whole-source representation.
  9. Review the app seam independently. Compare level-qualified versus all-level
     preparation, library results versus zero/partial-candidate recovery,
     progressive callback boundaries versus the final result, and displayed
     splits versus saved/reopened project frames. Cancellation, stale media,
     background expiration and failure must each leave exactly one declared
     timeline transaction outcome and one terminal status.
  10. Review public API, profile and distribution integrity: Codable field
      compatibility, invalid/unknown profile values, NaN/Infinity rejection,
      resource-policy bounds, source/profile/binary checksums, Swift interface
      parity, Mach-O versions, package lock and CLI/app output parity. Confirm
      that evaluation traces reveal no media content, filenames or project
      identifiers and that corpus licenses permit the recorded use.
  11. Record each finding as `invariant confirmed`, `test gap`, `observability
      gap`, `accuracy defect`, `performance/resource defect`, `app-integration
      defect` or `contract question`, with severity, exact source owner,
      reproducer, competing hypotheses and the cheapest distinguishing test.
      A reviewer must reproduce every blocker/major finding independently before
      it can authorize a code change; style preferences and speculative rewrites
      do not enter the implementation allowlist.

  **`AR9M4Q2K7P` validation oracles and experiment design**

  1. Use four non-interchangeable oracle lanes: analytic synthetic fixtures with
     construction-known frames; independently double-annotated real media with
     adjudication; v1.2 differential output for no-behavior-change optimization;
     and an independent scalar/reference implementation for feature math. A
     third-party or alternate detector may be a diagnostic comparator but is
     never ground truth.
  2. Freeze corpus and split manifests, source hashes, expected-frame schema,
     uncertainty masks, profile hash and scoring script before tuning. Partition
     by original recording/project and near-duplicate family so frames from one
     scene cannot leak across tune and holdout. Run an untouched final holdout
     once per candidate; a failed holdout causes a new candidate and a recorded
     rationale rather than continued tuning on that holdout.
  3. Add direct property tests below the decoder by generating feature sequences
     around thresholds. Assert finite bounded scores, chronological unique
     output, legal frames, deterministic tie resolution, level set inclusion,
     stable `minimumLevel`, dedup/minimum-spacing behavior, exact gradual
     midpoint rules and invariance to chunk boundaries. Random seeds are fixed
     and printed; every discovered counterexample becomes a minimized fixture.
  4. Define metamorphic expectations before running them. Exact-output cases
     include container remux, audio removal/replacement, metadata-preserving
     timebase rewrites and repeated same-build runs. Frame-equivalent cases pair
     physical rotation with inverse orientation metadata and lossless pixel
     round trips. Robustness cases cover supported resolution/codec/bit-depth,
     bounded global color/exposure changes and non-clipping noise/compression;
     report event and frame deltas rather than silently relaxing to a tolerance.
     Concatenation and time-offset fixtures must translate expected boundaries
     by the exact rational-frame offset without cross-boundary contamination.
  5. Add positive/negative paired controls differing in one factor: true cut
     versus flash, new scene versus large pan, match cut versus continuing
     motion, dissolve versus exposure ramp, overlay appearance versus scene
     replacement and repeated frame versus new content. Use these pairs to
     attribute errors to a gate instead of compensating with a global threshold.
  6. Run decoder/profile/API fuzz and fault injection with bounded deterministic
     inputs: malformed or extreme profile values, truncated sample buffers,
     missing video track, reader start/decode failure, unsupported dimensions,
     empty/one-frame media, non-monotonic PTS, cancellation at each stage,
     background expiration and simulated memory pressure. Require typed failure,
     no crash/hang, no partial result reported as complete and one terminal event.
  7. Verify test sensitivity with non-landed mutation checks that deliberately
     introduce a `+1` refinement error, invert one threshold, break level
     inclusion, disable deduplication, remove a cancellation check and restore
     the v1.1 whole-source allocation. Each mutant must be killed by a named
     focused test; delete the mutations and their artifacts after the run.
  8. Compare candidates with paired per-source statistics. Report denominators,
     per-category precision/recall/F1 and exact-frame error, false positives per
     hour, gradual IoU/midpoint error, bootstrap confidence intervals and the
     count/list of regressions and repairs. Use a paired significance or
     confidence analysis for aggregate movement, but never let aggregate gain
     hide a protected-fixture or safety regression.

  **`AR9M4Q2K7P` layered execution and acceptance**

  1. Gate in order: static review and independent math oracle; package unit,
     property, metamorphic, fuzz and mutation-sensitivity tests; native CLI
     golden/differential corpus; source-versus-sealed-runtime binary parity; app
     recovery/progressive split/save-reopen integration; long-media memory,
     cancellation and soak; then serialized app regression. A later surface
     cannot repair or stand in for an earlier failure.
  2. For each exact selector or script, record command, SHA/dirty state, profile
     and fixture hashes, requested/effective flags, start/end time, exit code and
     total/passed/failed/skipped from the same result artifact. Zero executed
     tests, missing media, stale runtime, unavailable hardware path or a
     requested/effective mismatch is `no evidence`, not PASS.
  3. A parity optimization is admissible only with identical protected
     boundaries, kinds, minimum levels, recovery decisions and terminal state,
     no new corpus regressions, killed required mutants, bounded memory and the
     phase-specific performance target above. An intentional accuracy change
     additionally needs the predeclared holdout thresholds, a reviewed list of
     every added/removed/moved boundary and updated profile provenance.
  4. Release review cannot close while any blocker/major finding is unresolved,
     any frame-truth or level-monotonic invariant fails, the current long-source
     failure reproduces, source/runtime/app output differs, or an evidence lane
     lacks identity. Produce one final matrix linking every review finding to
     its test, artifact, result and owner; only then may the existing v1.3 seal
     and rollback plan proceed.

  **Long-media and streaming follow-up**

  1. Do not combine streaming with the first speed patches. After Phases 1-3
     pass, prototype an internal bounded-lookahead reducer that finalizes a
     boundary only after the detector's maximum future context is available.
     Preserve chronological awaited callbacks, cancellation, duplicate/missing
     PTS behavior and exact batch results.
  2. Compare batch and streaming outputs on every corpus item and long-duration
     stress source before changing the public `120,000`-frame cap. Measure peak
     cache bytes, time to first boundary, total wall time and memory pressure;
     raise/remove the cap only when the streaming lane is output-identical and
     remains within the declared resource bounds.

  **Validation, modification owners and release plan**

  1. Initial implementation allowlist is limited to the closest owners:
     `TaptionCutAnalyzer.swift`, `CutAnalysisFeatureCache.swift`,
     `DenseEdgeFlowAnalyzer.swift`, `GradualTransitionDetector.swift`,
     `CutBoundaryDetector.swift`, the profile/models only when required, their
     package tests and evaluation scripts, and
     `ContentViewModel+ManualMediaAnalysis.swift` plus its focused app tests for
     adoption. Any codec, persistence, timeline or UI owner outside this list
     requires a new scoped approval before editing.
  2. Run package tests, runtime boundary/consumer tests, the 21-level seven-run
     ladder, the labeled holdout and negative corpus, metamorphic
     transcode/resolution/orientation/HDR/FPS checks, cancellation at every
     stage, memory-pressure and long-source tests, app recovery/progressive-split
     tests, and the full app regression. Serialize every Xcode action through
     `ios/Scripts/build_lock.sh`.
  3. Keep `cut-analysis-v1.2.0` and its artifact immutable. A passing source
     becomes candidate `1.3.0`, Mach-O compatibility version `1.0.0`, with a
     new annotated `cut-analysis-v1.3.0` tag, source/profile/binary/evidence
     locks and updated API contract. Rollback is the app's exact package
     reference to the sealed v1.2 artifact.
  4. If later authorized, use at most three scoped commits: source plus
     candidate seal after package gates; app adoption plus the then-approved
     app version/build after app gates; documentation closeout after all
     admitted gates. Do not stage, commit, push, tag, upload TestFlight or
     delete this queue item merely because the plan was documented.

# Clean main and TestFlight delivery

- [ ] `TF8M4Q2K7P`, `SV9E4M2Q7K`, `TF9K4M2Q8R` Finish candidate admission,
  leave `main` clean, push only the admitted batch and upload the matching
  archive to TestFlight. Keep source/build, archive/upload, App Store Connect
  processing/visibility, device install/readback, launch/log and touch proof as
  separate gates.

  The HEVC-with-alpha property-boundary implementation and focused source
  coverage are included in clean candidate SHA
  `b6a9494898137c0e4d31d19b608518004dd62e15`.
  `TF8M4Q2K7P-video-output-kit-r3.log` is 13 / 13 PASS and
  `TF8M4Q2K7P-alpha-source-focused-r1.xcresult` is 98 / 98 PASS. Physical iPhone
  evidence under `TF8M4Q2K7P-iphone-alpha-r3` exercises the real subtitle-only
  renderer at 3840 x 2160 and 59.94 fps: 480 frames, MOV / `hvc1`, a legacy
  3 / 3 alpha-probe report, 11 / 11 workflow assertions, cancellation cleanup,
  312.5 MB peak RSS and fair-to-fair thermal state. The app log reports
  `VideoToolbox.hardware`, positive hardware use and an HEVC-with-alpha encoder
  ID. Detailed classification is in
  `ios/Reports/TF8M4Q2K7P-current-evidence-readback.md`.

  The r3 alpha-probe result is not admissible: that Debug harness accepted a
  completed file and sparsely inspected one decoded sample per probe. The
  replacement runner now fails closed on timeout, requires a non-empty decoded
  video artifact, exact source geometry, CoreMedia alpha-channel and
  premultiplied-alpha metadata, three decoded samples at each of three cue
  positions, transparent and visible pixels, no reader error and clean
  cancellation. The arm64 Simulator Debug app compile is PASS,
  `TF8M4Q2K7P-runner-focused-r1.xcresult` is 58 / 58 PASS, and the beta-device
  analyzer/validation-infra suite is 160 / 160 PASS. The follow-up
  cue-exact/VFR-safe harness is pushed on clean `main` as
  `811d5d97f278a0eb83f628d1c5bd0f1f61f27005`; its analyzer suite is
  104 / 104 PASS and `TG8R4N2Q7V-alpha-probe-focused-r4.xcresult` is
  25 / 25 PASS. Exact-SHA iPad run
  `TG8R4N2Q7V-ipad-alpha-811d5d97f-r3` is PASS: 11 / 11 assertions,
  three cue groups, 9 / 9 distinct in-cue decoded samples, CoreMedia alpha and
  premultiplied-alpha metadata, transparent plus visible pixels, MOV / `hvc1`,
  `VideoToolbox.hardware`, positive hardware readback, the HEVC-with-alpha
  encoder ID and clean cancellation. The pulled run store reports
  version `00.01.72`, build `173`, the same full SHA, integrity PASS and
  zero-execution/workflow verdict PASS. This closes the replacement Debug
  harness classification; the signed Release candidate remains a separate
  repetition and distribution gate.

  Exact-candidate package validation is PASS: `TaptionCoreEngine 206 / 206`,
  `TaptionVideoOutputKit 13 / 13`, `TaptionSubtitlePolicy 31 / 31`,
  `TaptionThemeKit 25 / 25`, `TaptionAvatarPolicy 9 / 9`,
  `TaptionBottomMenuKit 9 / 9`, `TaptionSpeechPolicy 10 / 10` and
  `TaptionCutAnalysisKit 115 / 115`. Version, dependency, release-note and
  documentation validators also pass for `00.01.71 (172)`.

  The failed candidate's cold-build result is preserved as the red baseline:
  five Simulator runs measured p95 `5.646...6.065 ms`, and the exact-SHA
  physical iPad lane measured 24 cold builds at p50 `6.372 ms`, p95
  `6.851 ms`, max `7.410 ms` with nominal thermal state. The approved storage
  optimization is now pushed on `main` as `62b464b6f`; it retains canonical
  subtitle values once in `FrameClockSegmentIndex`, keeps fail-soft duplicate
  ID behavior and adds duplicate-ID regressions. The independent Speaker popup
  compile-complexity repair is pushed as `edee2853f` without changing UI,
  identifiers, bindings or save meaning.

  Post-fix focused evidence is PASS: `RC8Q4N2V7P-approved-focus-r5` is
  `107 / 107`, and four additional clean timeline repeats r6 through r9 are
  each `47 / 47`, giving five consecutive final passes. Generic iOS
  build-for-testing is PASS. The current-main full app run executed `6639`
  tests; the cold-thousand-caption budget test passed. Only the known
  destination-specific orientation and snapshot checks failed on the iPhone
  Simulator, then reran `6 / 6` PASS on an exact iPad Pro 12.9-inch
  (6th generation) Simulator. The temporary simulator was deleted afterward.

  This admits the source and Simulator lanes, not a release candidate. The
  current `00.01.71 (172)` installed binaries still identify the failed
  `b6a9494898137c0e4d31d19b608518004dd62e15` source. Cut a new version/build,
  then measure the cold-build budget and Speaker crash regression on that exact
  physical candidate. Generic Release build, signing, HEVC-alpha hardware
  proof, archive, TestFlight processing/internal-group visibility and device
  install/readback remain separate pending gates.

  The previous physical behavior belongs to the r3 Debug binary and does not
  admit a release candidate. Failed candidate `00.01.71 (172)` is bound to app
  source SHA `b6a9494898137c0e4d31d19b608518004dd62e15`; later
  documentation-only commits do not change that binary identity. No archive or
  TestFlight upload exists. Admit only a new version/build whose exact clean
  SHA passes the remaining device gates, then connect the processed build to
  the internal beta group, verify tester visibility, install/read back on iPad
  and keep physical gates in `test.md`.

# Clean-room Taption Agent Editing Command Layer review

- [ ] `PIRE827B02` Evaluate a staged, clean-room command layer through which
  Taption UI, keyboard actions, internal automation and a future agent can call
  the existing edit owners without mutating `ContentViewModel` state or model
  arrays directly. This entry is queue-only: it does not authorize
  implementation, expansion of the active batch, a branch, commit, push or an
  external integration.

  **Source and license boundary.** The product reference is
  <https://github.com/pireel/pireel> at reviewed commit
  `55da90073b7c74bd53bcb94235bf358b71d916e1`. Its core
  editor/engine/frames/kit/UI repository is AGPL-3.0-only. Do not copy,
  translate, vendor, import, depend on or derive Taption source, types, schemas,
  prompts, tests or assets from that repository. Only general product behavior
  observed publicly may inform an independently authored Taption design. Keep
  an independent-design/provenance record, and require legal review plus
  separate owner approval before any direct AGPL adoption or server coupling.

  **Cause analysis.** Taption already owns frame-exact canonical timeline
  state, stable-ID editing, immutable snapshot/render plans, canonical
  Transcript plus derived caption tracks, one-release Undo/save transactions
  and preview/export parity. It does not yet define a separate typed
  command/proposal/receipt/revision boundary for AI or external automation.
  Direct mutation through `ContentViewModel` or internal arrays would bypass
  stale-state rejection, atomic application, bounded execution, honest change
  reporting and the existing Undo/save owners.

  **Clean-room staged solution and priority.** Treat the stages below as gated
  work, not one implementation batch:

  1. P0: define the feature's state, coordinator, runtime and persistence
     ownership in `FEATURE_BOUNDARIES.md` and register the owner/test map in
     `CODEMAP.md`. Define UI-free typed command, read-only snapshot,
     generation/document revision, dry-run proposal and change-receipt
     contracts before adding executable behavior.
  2. P1: expose a generation/revision-stamped read-only state snapshot and a
     zero-mutation dry-run that returns affected, created, removed and shifted
     stable IDs, exact frame ranges, no-op state and explicit rejection reason.
  3. P2: apply an accepted proposal only through the existing edit bridges as
     one bounded atomic transaction, one Undo entry and one save transaction.
     Reject stale, locked or unsupported work fail-closed with no partial
     mutation.
  4. P3: at the same resulting document revision, locally render or capture
     selected frames and a short sequence for visual verification without
     changing canonical project state.
  5. P4: consider MCP, App Intents or a Mac companion transport only after a
     separate owner approval. Do not begin with a Pireel-style HTTP or browser
     bridge inside the iOS app.

  Bound every proposal by operation count, vectorized batch size, repeated
  inspection of the same frame, elapsed time, memory, thermal state and
  cancellation. Media, subtitle and voice data remain local by default; no
  external provider or transport may receive them without explicit consent.

  **Expected future owner/allowlist.** P0 is documentation-only and is limited
  to `docs/project_reference/FEATURE_BOUNDARIES.md` and
  `docs/project_reference/CODEMAP.md`. After a separate implementation
  approval, the allowlist must name one new UI-free command-contract owner in
  `ios/Packages/TaptionCoreEngine/`, one app coordinator/runtime adapter under
  `ios/Taption/Core/Engine/`, and only the existing operation-specific edit
  bridges required by the first supported commands. `ContentViewModel` may
  compose those owners but must not own their state machine, cache, job
  lifecycle or persistence. Proposal and receipt state is transient by
  default; any persisted audit or transport is a separate owner expansion.
  Existing frame models, stable-ID NLE, render/export snapshots,
  `TranscriptSnapshotStore`, derived caption tracks, Undo/save and
  preview/export parity remain canonical and must be reused through adapters,
  not replaced or duplicated. P4 transport files are explicitly outside this
  initial allowlist.

  **Focused tests and evidence gates.** Add pure contract tests for exact-frame
  command validation, snapshot generation/revision identity, stale-revision
  zero mutation, locked/unsupported atomic rejection, deterministic dry-run,
  dry-run/apply receipt equality, stable-ID and frame-range receipts, no-op and
  failure reasons, operation/batch/repetition budgets, cancellation, memory and
  thermal termination. App integration tests must prove one Undo restores the
  complete proposal, one save transaction, save/reopen/export parity, and
  local visual proof bound to the resulting revision. Add repository and built
  artifact checks proving zero Pireel/AGPL source, artifact, import or
  dependency, plus privacy tests proving zero media/subtitle/voice upload
  without consent. Keep source, Simulator, physical-device and transport
  evidence as separate gates; move any future physical-only gate to `test.md`
  only when that implementation is separately approved.

  **Explicit exclusions.** No implementation in the current batch; no new
  timeline, stable-ID, Transcript, render, export, Undo or save domain; no
  direct internal-array mutation; no persisted agent state by default; no
  Pireel code/schema/prompt/test/asset reuse; no AGPL dependency or server
  coupling; no in-app HTTP/browser bridge; no MCP, App Intents, Mac companion
  or remote-provider transport; and no upload without explicit consent and
  separate approval.

# Evaluate AI translation routes available on iPad

- [ ] `AI8R4M2Q7V` Evaluate and stage an AI-assisted Auto Translation provider
  path for iPad across four distinct routes: a supported remote API, a
  downloaded on-device LLM, user-driven ChatGPT side-by-side copy/paste, and
  optional Shortcuts automation of that interchange. This item records the
  2026-08-28 feasibility review and owner decisions only. It does not authorize
  provider enablement, model download, external subtitle transfer, a server,
  source edits, a build or Git operations.

  **Current cause and integration boundary.** Taption already owns canonical
  source-revision-bound translation tracks, stable cue IDs, exact timing and
  metadata validation, atomic sidecar persistence, SRT export and an Apple
  Translation coordinator. `SubtitleTranslationProviderID.openAI` exists but
  is deliberately disabled; the current coordinator is coupled to a SwiftUI
  `TranslationSession`, and `FEATURE_BOUNDARIES.md` explicitly forbids a remote
  fallback, credential or subtitle upload until a separate boundary is
  approved. The missing layer is therefore a provider-neutral immutable
  request/proposal adapter, not another translation-track store or a direct
  mutation path. Reuse `TL8R4M2Q7V`, `TX8R4M2Q7V` and `MT8R4M2Q7V` for live
  presentation, export projection and ordered multi-language execution, and
  integrate the prior non-API companion review `CG8P4M2Q7V` instead of
  duplicating it.

  **Route comparison and recommended order.**

  1. **Supported API — reliable unattended route.** Use the OpenAI Responses
     API through a separately owned server/credential boundary and request
     Structured Outputs keyed by Taption cue IDs. Never embed an API key in the
     iPad binary or app storage. Each run requires explicit external-transfer
     consent and sends only the selected subtitle text, source/target language
     and opaque cue IDs; it never uploads video, audio, voice, project files or
     credentials. Freeze the source revision, split work into bounded batches,
     validate exact ID/count/order and merge only a complete proposal. Set the
     narrowest supported retention controls, keep subtitle text out of logs,
     and expose cost, network, quota, timeout, retry, cancellation and provider
     failure without partial publication. This is the only currently documented
     route suitable for fully automatic ChatGPT/OpenAI inference from Taption.

  2. **On-device Edge LLM — private but device-constrained route.** Keep the
     existing Apple Translation framework as the shipping local baseline. The
     first LLM candidate is Apple's Foundation Models framework on an Apple
     Intelligence-capable iPad, guarded by runtime availability and supported-
     locale checks; it must beat the baseline on a sealed multilingual subtitle
     corpus before it can be selected. Its context window and OS/model behavior
     are version-dependent, so translate bounded cue batches and preserve cue
     identity outside the prompt. A later optional MLX Swift provider may
     download one pinned, checksummed and separately licensed quantized model
     such as a benchmark candidate from the official Qwen family or
     TranslateGemma. Exact model, weights, quantization and redistribution terms
     require separate approval; add Wi-Fi/on-demand download, size display,
     deletion, integrity, free-space, memory, thermal and cancellation policy.
     Do not bundle a multi-gigabyte model or use a noncommercial/research-only
     artifact in the paid app without explicit legal admission.

  3. **ChatGPT side-by-side copy/paste — recommended no-API first slice.** Add
     a provider-neutral `Prepare External AI Request` action that freezes a
     bounded stable-ID JSON request, includes an exact translation instruction
     and copies it through an explicit user action. The user opens ChatGPT and
     arranges it beside Taption with iPad multitasking, pastes the request,
     copies the result and returns it through a visible `UIPasteControl` or
     document importer. Taption cannot force ChatGPT into a chosen split-window
     position, read its result in the background or depend on an undocumented
     `chatgpt://` URL. The imported JSON must pass schema, cue ID/count/order,
     source revision and content-bound checks, then show a diff/proposal before
     one explicit Apply. Clipboard content should be local-only when supported,
     expire promptly and be clearable; no clipboard polling or surprise read.

  4. **Shortcuts/App Intents — optional assisted automation only.** Expose two
     Taption App Intents: one returns the frozen request text and one accepts a
     result for validation and preview. A user-authored Shortcut may place a
     compatible ChatGPT action between them only when the installed ChatGPT
     version publicly exposes an input-and-result action that can be inspected
     at runtime. No official developer contract for a ChatGPT iPad URL scheme,
     share result callback or App Intent was found in this review, so Taption
     must not ship a silent dependency on it. Without such an action, Shortcuts
     may prepare/copy/open instructions but the user must paste and return the
     answer. Do not use Accessibility/UI scripting, screen scraping, browser
     cookies, clipboard polling or private URL schemes. Fully unattended
     translation remains Route 1 or Route 2.

  **Shared clean result contract.** All four routes build the same immutable
  provider-neutral request from current non-gap source cues and return one
  `SubtitleTranslationProposal`. The proposal contains request/generation ID,
  source revision, provider/model provenance, source/target BCP-47 tags and
  translated text keyed by existing stable cue ID. It cannot carry altered
  timing, ordering, speaker, avatar, style or project metadata. Missing,
  duplicate, extra, reordered, malformed, stale or cancelled results reject
  with zero mutation. Preview and explicit Apply publish through the existing
  coordinator, track builder and store as one accepted translation track and
  one durability transaction; canonical subtitles remain unchanged.

  **Priority and expected owner/allowlist.** P0 defines provider-neutral state,
  coordinator/runtime, consent and persistence boundaries in
  `docs/project_reference/FEATURE_BOUNDARIES.md` and registers the owner in
  `docs/project_reference/CODEMAP.md`. P1 implements only the manual external-
  AI request/import bridge and strict parser, because it needs no Taption-held
  API credential and can validate the product contract early. P2 selects either
  the secure API adapter or Apple Foundation Models after the owner decides
  privacy/cost/device coverage; P3 benchmarks a separately downloaded MLX model;
  P4 adds optional App Intents and retains the `CG8P4M2Q7V` Mac-companion route
  as a separately approved transport. Likely owners are the current
  `Core/Common/SubtitleTranslation/` contract/store, a new UI-free provider
  runtime under `Core/Release/Translation/`, the current Auto Translation
  coordinator/tab bridge, one dedicated consent/settings owner, localization
  catalog files and focused tests. `ContentViewModel` remains a composition
  bridge and must not own credentials, provider sessions, model downloads,
  prompt state, jobs or caches. Exact paths require a fresh CODEMAP allowlist
  before implementation.

  **Focused tests and evidence gates.** Use a shared conformance suite for
  exact cue identity/count/order, source-revision stale rejection, malformed or
  adversarial output, cancellation, batch limits, multi-language sequencing,
  no timing/metadata mutation, preview/apply parity, one accepted publication,
  save/reopen/SRT/video-presentation parity and privacy-safe diagnostics. API
  tests use a local fake transport and prove zero embedded key and zero upload
  before consent; live service, billing/retention and network failures remain
  separate opt-in evidence. Edge tests cover unsupported language/device,
  model absence/download/checksum/delete, memory warning, thermal state and a
  sealed quality/latency corpus. Manual/Shortcuts tests
  cover clipboard permission-safe controls, round-trip JSON, app interruption,
  no ChatGPT installation/action, explicit Apply and accessibility/Dynamic
  Type. Simulator, external-service and output-file evidence are reported
  separately.

  **Research sources.** OpenAI documents Responses/Structured Outputs and
  warns that API keys must not be exposed in client-side code; its API data
  controls describe default abuse-monitoring retention and opt-in training.
  Apple documents in-app Translation, Foundation Models availability/language
  checks, the model context boundary, user-managed iPad windowing,
  `UIApplication` URL opening, privacy-aware paste controls and App Intents.
  MLX Swift is an Apple `ml-explore` MIT project; every downloaded model remains
  subject to its own exact license and artifact audit. Sources:
  [OpenAI Responses](https://developers.openai.com/api/reference/cli/resources/beta/subresources/responses),
  [OpenAI API-key safety](https://platform.openai.com/docs/api-reference/backward-compatibility),
  [OpenAI API data controls](https://platform.openai.com/docs/models/default-usage-policies-by-endpoint),
  [Gemini API-key security](https://ai.google.dev/gemini-api/docs/api-key),
  [Firebase AI Logic for Apple clients](https://firebase.google.com/docs/ai-logic),
  [Apple Translation](https://developer.apple.com/documentation/translation),
  [Apple Foundation Models](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel),
  [Apple Foundation Models languages](https://developer.apple.com/documentation/foundationmodels/supporting-languages-and-locales-with-foundation-models),
  [Apple model context](https://developer.apple.com/documentation/technotes/tn3193-managing-the-on-device-foundation-model-s-context-window),
  [Apple iPad windowing](https://support.apple.com/en-ie/125309),
  [Apple paste controls](https://developer.apple.com/documentation/uikit/uipastecontrol),
  [Apple App Intents](https://developer.apple.com/documentation/appintents/app-intents),
  [MLX Swift](https://github.com/ml-explore/mlx-swift),
  [Qwen3-1.7B artifact](https://huggingface.co/Qwen/Qwen3-1.7B), and
  [TranslateGemma overview](https://blog.google/innovation-and-ai/technology/developers-tools/translategemma/).

  **Confirmed owner decisions.** The first implementation must cover both
  on-device AI routes rather than selecting only one: Apple's Foundation
  Models runtime and a separately downloaded Edge LLM remain distinct,
  selectable providers. External subtitle transfer is approved once when each
  provider is connected, not silently per run. Manual ChatGPT interchange uses
  stable-cue-ID JSON, tries the system share surface first and falls back to
  side-by-side instructions when no compatible handoff exists. Taption App
  Intents may connect a compatible public ChatGPT Shortcut action when one is
  discoverable, with manual copy/paste as the required fallback. Every imported
  or generated translation is a proposal and reaches the document only after
  the user reviews a preview and taps Apply.

  The centralized connection and availability surface is tracked separately as
  `AI8S4M2Q7V` below. The credential transport is confirmed as a Taption-managed
  backend/proxy for OpenAI and Gemini: both providers' production guidance says
  not to expose raw provider keys in a mobile client. OpenAI requires the secret
  to remain in a server or key-management service; Google's supported Swift
  client route is Firebase AI Logic with its proxy, managed service identity
  and enforced App Check rather than a raw Gemini key stored in the app.
  Keychain storage protects a key at rest but cannot keep it secret while the
  client uses it. Model artifact, download size, cellular policy and the
  minimum device/OS matrix are
  selected during the Edge-model admission step, not inferred here.

  **Explicit exclusions under the confirmed transport.** No raw
  provider API key in the production app; no ChatGPT subscription or
  identity login presented as API entitlement; no forced split-window layout;
  no ChatGPT UI/WebView embedding, cookie/session scraping, private URL scheme,
  Accessibility automation or background clipboard reading; no automatic
  application of unvalidated model output; no media/audio/voice upload; no
  canonical subtitle mutation; no duplicated translation store/export system;
  and no unlicensed or unbenchmarked model artifact.

- [ ] `AI8S4M2Q7V` Add a dedicated **AI Settings** category to the existing
  Settings popup as the single user-facing place to inspect and manage local
  LLM, ChatGPT/OpenAI, Gemini and future approved AI-service availability. This
  request fixes the UI placement only and joins `AI8R4M2Q7V` and
  `CG8P4M2Q7V`; it does not authorize a provider runtime, credential transport,
  model download, external subtitle transfer, build or Git operation.

  **Cause.** Taption currently exposes AI-dependent capabilities from their
  individual feature surfaces, while ChatGPT is shown as not configured and a
  local LLM remains unavailable pending admission. There is no centralized,
  capability-aware connection state where the user can distinguish an offline
  Apple runtime, a downloaded local model, a manual ChatGPT interchange, a Mac
  companion, or an approved OpenAI/Gemini remote transport. Treating those
  routes as one generic connected toggle would misrepresent availability,
  privacy, billing and device requirements.

  **Clean solution and priority.** P0 first defines the AI-settings state,
  coordinator, runtime and secret/model persistence owners in
  `FEATURE_BOUNDARIES.md` and registers them in `CODEMAP.md`. P1 adds a
  localized `AI` category immediately after `Voice` in
  `EditorSettingsPopupView`, using the existing Settings cards, section labels,
  controls and footer. The page presents an
  extensible provider registry with separate capability and state rows:
  Apple Foundation Models, downloaded local LLM, ChatGPT/OpenAI, Gemini, and
  later approved providers. Each row reports only truthful states such as
  available, model required, download in progress, connected, consent required,
  unavailable or error; it offers only actions supported by that provider,
  including model install/delete, connect/disconnect, consent review and a
  connection test. P2 wires an approved local runtime; P3 wires an approved
  remote or companion transport. Feature screens continue to select only
  providers that declare the required capability, rather than assuming one
  global provider can perform translation, proofreading and future tasks.

  **Expected owner and allowlist.** Start with
  `docs/project_reference/FEATURE_BOUNDARIES.md`,
  `docs/project_reference/CODEMAP.md`,
  `ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift`, a
  narrowly owned AI-settings extension under the same Settings owner, the
  provider-neutral AI state/runtime owner admitted by P0,
  `ios/Taption/Core/Common/Utilities/AppUIStrings.swift`,
  `Language/screens/settings.json` and generated localization resources.
  `ios/Taption/UI/Release/EditorCanvasView+Popups.swift` may only bridge the
  admitted coordinator. Reuse the existing translation/proofreading stores and
  providers; do not put provider jobs, credentials, model lifecycle or caches
  in `ContentViewModel`. Derive an exact path allowlist from the live CODEMAP
  before implementation.

  **Focused tests and evidence gates.** Lock exact category order and compact
  overflow behavior, stable accessibility IDs, Dynamic Type and VoiceOver
  order, truthful provider/capability states, connect/disconnect and model
  lifecycle transitions, cancellation and stale generation rejection, secret
  redaction, zero subtitle/media/audio/voice transfer before explicit consent,
  persistence migration, offline relaunch and no provider state leaking between
  projects or accounts. Use fake transports for source tests. Report Simulator
  layout, external-service connectivity and billing/privacy evidence as
  separate gates.

  **Confirmed owner decisions.** AI Settings is an independent top-level
  category placed immediately after Voice. It owns one global default provider
  plus explicit per-capability overrides, so translation, proofreading and
  training may resolve different providers. OpenAI and Gemini use a
  Taption-managed backend/proxy; the production app never accepts raw provider
  keys. A local LLM may therefore be ready for proofreading while unavailable
  for translation, and every row must expose that capability-specific truth
  instead of one misleading master switch.

  **Explicit exclusions.** No raw OpenAI or Gemini API-key field in the iOS
  production app; no ChatGPT subscription/login presented as inference access;
  no embedded provider WebView, cookie/session scraping or private URL scheme;
  no unapproved model artifact; no silent upload; no automatic application of
  AI output; and no duplicate translation, proofreading, model or persistence
  owner.

# ChatGPT-plan Codex connection review for iPad

- [ ] `CG8P4M2Q7V` Add a supported, privacy-explicit path for the currently
  inactive ChatGPT subtitle-translation provider without using a manually
  supplied OpenAI API key. This entry is review and design only. It does not
  authorize implementation, a branch, a commit, a push, transport deployment
  or enabling the current disabled provider.

  **Verified desktop reference.** The reviewed
  `/Users/u_mo_c/Downloads/ai_subtitle_studio` checkout does not embed the
  ChatGPT website, copy browser cookies or call its OpenAI API adapter for the
  subscription route. `core/llm/codex_provider.py` finds an installed official
  Codex executable and launches `codex exec` with `--ephemeral`, a read-only
  sandbox, an isolated temporary working directory and JSON output/schema
  controls. Prompt text is written to standard input, the result is parsed from
  a temporary JSON file and the directory is removed after the run. The empty
  API-key route in `core/llm/openai_provider.py` delegates to that provider.
  Authentication is inherited from a prior `codex login` on the Mac; the
  reviewed machine reports `Logged in using ChatGPT`. This is still an OpenAI
  cloud request and sends the supplied subtitle text to OpenAI.

  **Cause and iPad constraint.** Taption already has an inactive `.openAI`
  provider identity, immutable source-revision-bound translation requests,
  translated-track persistence and stale-result rejection, but no approved
  remote provider or credential/transport boundary. An iPad app cannot launch
  the Mac Codex CLI or read its locally stored login credentials. OpenAI's
  current public `Sign in with ChatGPT` contract gives participating third-party
  apps identity information only; it is not a model-inference entitlement.
  The Apple Intelligence ChatGPT extension is a user-facing Siri/Writing Tools
  integration and does not expose a public structured batch-translation API to
  Taption. Do not reverse-engineer either flow, copy Codex credentials, scrape
  ChatGPT in `WKWebView` or label an identity-only login as model access.

  **Recommended non-API architecture.** Treat the following as separately
  approved stages and integrate transport ownership with `PIRE827B02` P4
  instead of creating a second generic agent gateway:

  1. P0: obtain OpenAI terms/legal and App Review confirmation for using a
     user-owned, ChatGPT-authenticated Codex CLI as a local companion service.
     Define state, coordinator, runtime, pairing, transport and transient-data
     ownership in `FEATURE_BOUNDARIES.md` and register them in `CODEMAP.md`.
     The shipping iPad app must remain fully useful through Apple Translation
     when no Mac is paired.
  2. P1: ship a separately owned Mac companion. The owner signs into the
     official Codex client on that Mac; Taption never receives, copies or stores
     an OpenAI access token, refresh token, API key, browser cookie or Codex
     credential file. The iPad discovers only the user's companion over the
     local network with Bonjour, requests local-network permission, pairs by an
     explicit one-time code or QR challenge and pins mutually authenticated
     session keys. Pairing, revocation and companion availability must remain
     visible in Settings.
  3. P2: send one bounded immutable translation job containing request ID,
     source revision, stable cue IDs, source/target language tags, output style
     and only the subtitle text the user explicitly approves. The Mac runs one
     ephemeral, read-only Codex task in an empty temporary directory and
     returns strict schema-validated JSON keyed by the original cue IDs. It
     must not invent or alter timing, order, speaker, avatar, style or project
     metadata. The iPad rejects missing, duplicate, extra, stale or malformed
     results with zero partial publication.
  4. P3: feed an accepted result through the existing
     `AutoCaptionTranslationCoordinator`, `SubtitleTranslationTrackBuilder`
     and track-store/export owners. Canonical source subtitles remain
     unchanged; cancellation, save/reopen, preview and SRT export retain the
     existing contracts. Mac unavailable, CLI missing, not logged in, quota,
     timeout, local-network denial and pairing failure are explicit states with
     Apple Translation fallback.
  5. An iPad-only non-API fallback may export a bounded request document to the
     ChatGPT app/share sheet and import a strict result document after the user
     returns. Treat this as manual interchange, not a connected provider, and
     do not promise automatic response delivery or background completion.

  **Expected future owner/allowlist.** Before source edits, limit P0 to
  `docs/project_reference/FEATURE_BOUNDARIES.md` and
  `docs/project_reference/CODEMAP.md`. A later approved iOS implementation may
  add a UI-free translation transport/request protocol under the existing
  translation owner, a narrow app coordinator adapter, the current Translation
  provider/settings surfaces, localization catalog entries, app privacy/local
  network declarations and focused tests. The Mac companion is a separate
  target or repository with its own lifecycle, signing, distribution and test
  owner; it is not an executable bundled into the iPad app. Any general edit
  proposal or document mutation remains owned by the staged `PIRE827B02`
  command/proposal/receipt boundary.

  **Focused tests and evidence gates.** Prove zero API key, browser cookie,
  copied OpenAI token and copied Codex credential in source, app storage, logs
  and built artifacts; explicit pairing/revocation; rejection of unpaired,
  replayed, tampered and stale messages; protected local transport; exact cue
  count/ID/order and strict JSON schema; no timing/metadata mutation; per-run
  consent and zero media/audio/voice transfer; bounded text/job size, timeout,
  cancellation, memory and thermal behavior; temporary-file deletion; CLI
  missing/login/quota/offline fallback; source-revision cancellation; and
  translation-track save/reopen/preview/SRT parity. Keep source tests, OpenAI
  terms approval and App Review acceptance as separate evidence gates.

  **Explicit exclusions.** No direct OpenAI API integration; no embedded
  ChatGPT web UI, cookie/session scraping or private URL scheme; no copying or
  exporting Codex credentials to iPad; no public Internet relay or server; no
  media/audio upload; no automatic application of model output; no canonical
  subtitle mutation; no broad `PIRE827B02` implementation; and no provider
  enablement before the terms, privacy, pairing and failure-path gates pass.

# Full-surface button and feature QE matrix

- [ ] `QE8A4M2Q7V` Build and execute an exhaustive, mechanically tracked QE
  matrix for every shipping Taption button, menu action and user-reachable
  feature. Use the regular iPad as the complete execution surface and run only
  compact-layout, availability and behavior differences on iPhone. This is a
  test-and-repair program, not permission to redesign UI or change product
  behavior. `RG8R4M2Q7V` authorizes this existing matrix, exact-candidate
  device admission, safe cleanup and the already-defined TestFlight delivery
  sequence; it does not broaden any feature owner or convert manual visual,
  owner-finger, output-pixel, VoiceOver or thermal gates into XCUITest PASS.

  **Cause analysis and coverage contract**

  1. Existing XCUITest files cover important flows, but there is no single
     release-bound inventory proving that every currently reachable action was
     discovered, executed and matched to an expected state/output. A green
     smoke test therefore cannot establish full-app QE coverage.
  2. Generate the inventory from current app-owned menu/action catalogs,
     accessibility identifiers and conditional feature routes, then reconcile
     it against the rendered iPad hierarchy. Every inventory row must name the
     entry screen, control identifier, prerequisites, action, immediate visible
     result, durable/output result when applicable, cleanup and device scope.
     Hidden, disabled and unavailable controls require an explicit expected
     reason; they are not silently counted as PASS.
  3. Cover launch/home/project create-open-rename-duplicate-delete, media and
     subtitle import, player/fullscreen/canvas, timeline/clip/subtitle editing,
     Undo/Redo, waveform/VAD/Cut Analysis, Auto Caption/STT/speaker, style/font/
     avatar, translation/learning/proofreading, settings/theme/cache/help,
     save/reopen, SRT/FCPXML/video/subtitle-video export, Files/Photos/share/mail
     routes, cancellation, interruption, error recovery and accessibility
     reachability. Deterministic cases own acceptance; randomized interaction
     may supplement them but cannot replace a named case.

  **Implementation and repair workflow**

  1. Reuse and extend `ios/TaptionUITests/`; add one test-only QE catalog or
     suite only if the current named tests cannot provide a one-to-one case
     inventory. Reuse canonical device runners, disposable projects and
     fixtures. Add a production accessibility identifier only when a specific
     action is otherwise unreachable, through that control's existing owner;
     do not add test-only product behavior, hidden bypasses or arbitrary waits.
  2. Each case must fail closed on missing prerequisites, zero executed tests,
     stale app identity, unavailable UI, unexpected alert, timeout, crash,
     wrong frame/state/output, failed readback or cleanup failure. Capture the
     exact candidate version/build/SHA, device/OS, xcresult counts, screenshots
     or recording, app log, console log, crash report and created-output
     readback appropriate to that case.
  3. On failure, preserve the failing row, reproduce and classify it, identify
     the smallest CODEMAP owner/allowlist, add the nearest focused non-UI test,
     implement only that repair, then rerun the exact failed XCUITest and its
     affected category. Do not weaken an assertion, skip the action or accept a
     screenshot-only result to make the case green.
  4. Delete each passing case row from this `temp.md` item immediately after its
     exact-candidate evidence is stored under `ios/Reports/`. Keep failed,
     blocked and not-run rows with their first unproved gate. Delete this
     heading when no automated case remains.

  **Initial case groups**

  - [ ] App shell, Home, project lifecycle and destructive disposable-data flows.
  - [ ] Media/subtitle import, permission denial/recovery and missing-media relink.
  - [ ] Player, fullscreen, canvas, timeline, clip and subtitle edit controls.
  - [ ] Auto Caption, VAD, Cut Analysis, speaker, voice and AI/model lifecycle.
  - [ ] Subtitle style, fonts, avatars, translation, learning and proofreading.
  - [ ] Settings, custom theme, cache/storage, Help and accessibility actions.
  - [ ] Save/reopen, Undo/Redo and exact project/frame persistence.
  - [ ] SRT/FCPXML/video exports plus real Files, Photos, share and mail effects.
  - [ ] Compact-iPhone differences, cancellation, interruption and recovery.

# Keep the active translation presentation consistent across playback, Clip Edit and video output

- [ ] `TL8R4M2Q7V` Fix the post-translation presentation split where the
  subtitle editor and SRT use the active combined translation presentation,
  while the video-player overlay, Clip Edit subtitle list and subtitle-video
  output fall back to canonical source-only text. This entry records the
  diagnosis and the owner-started implementation boundary; keep it open until
  focused tests and regular-iPad/compact-iPhone Simulator evidence close the
  remaining gates.

  **Current physical-device evidence.** The connected iPad has
  `com.taption.studio` `00.01.71 (172)` installed. The current app-container
  automation log is preserved at
  `ios/Reports/DeviceLog/TL8R4M2Q7V/20260828-013902-ipad-TL8R4M2Q7V-latest.jsonl`.
  It records Translation publishing successfully at
  `2026-08-27T16:30:29.792Z` with `status=ready/ok`, followed by installation
  of a 504-row translated editor presentation at revision
  `7509028755252549312`. Playback then published localized boundary visual
  transactions at `16:33:10.976Z`, `16:33:13.952Z` and `16:33:16.320Z`. The
  same session rendered and saved the HEVC-with-alpha subtitle video
  successfully at `16:34:55.769Z`/`16:34:56.082Z`, and exported the 504-cue
  SRT successfully at `16:35:27.904Z`. These facts prove that translation,
  playback dispatch and both exporters completed; they do not prove that the
  rendered text was the same. The observed iPad pixels and exported files are
  the product-failure evidence: editor/SRT combined text, but player, Clip Edit
  and subtitle video source-only text.

  **Cause analysis.** The active translation track and its
  `.presentationSegments()` are valid: `ContentView` applies
  `subtitlesApplyingPreparedBilingualTrack(_:)` to editor, panel and timeline
  presentation arrays, while the SRT export path applies the same overlay by
  stable cue ID. Three downstream consumers bypass that presentation:

  1. `ContentViewModel+PlaybackSubtitleSync.swift` resolves boundary and scrub
     transactions from the canonical `timelineSubtitleFrameIndex`. The video
     overlay initially receives the translated segment from `ContentView`, but
     the next `PlaybackActiveSubtitleVisualTransactionBus` event replaces it
     with the canonical source-only segment.
  2. `makeNLEClipReorderDocumentSnapshot()` correctly captures canonical
     subtitles for frame-exact Clip Edit mutation, but
     `ClipReorderModeCoordinator.begin` and `refreshThumbnails` also use that
     canonical array for `ClipEditSubtitlePreviewPolicy.textsByClipID`, so the
     presentation-only subtitle rows lose the active translation.
  3. `requestSubtitleVideoExport` and `requestVideoWithSubtitlesExport` in
     `ContentViewModel+ExportVideo.swift` pass
     `correctedSubtitlesForCurrentFPS()` directly to the render plan. The SRT
     path overlays the active translated text after frame correction, which
     explains why only SRT currently matches the editor.

  **Implementation plan.** Preserve one canonical project document and reuse
  the existing valid active translation track as a presentation overlay; do
  not copy translated text into canonical subtitles.

  1. Add one immutable effective subtitle-presentation snapshot/resolver,
     keyed by canonical subtitle source revision, active translation track,
     output style and FPS. It must preserve stable ID, half-open frame range,
     timing, order, speaker, avatar and style metadata, replacing text only.
     Build or invalidate it when translation state changes; playback lookup
     must remain indexed and must not map the full document on every tick.
  2. Make playback boundary and timeline/global-canvas scrub visual
     transactions resolve their segment and text from that same effective
     presentation. Initial overlay state and every transaction must share the
     same presentation revision. Disabled, missing or stale translation tracks
     must fail closed to canonical text without changing frame lookup.
  3. Keep `ClipReorderDocumentSnapshot.subtitles` canonical for reorder,
     remapping, Cancel, Apply, Undo and save. Pass a separate immutable
     presentation-only subtitle array or stable-ID text map into the
     coordinator for thumbnail creation and refresh. Clip movement must never
     persist translated display text into the source document.
  4. For subtitle-only and burned-subtitle video requests, first obtain the
     frame-correct canonical export rows, then overlay the active translation
     presentation by stable ID and freeze that array at request start. The plan
     and renderer must receive the same frozen rows; no translation request or
     mutable-track read may occur during rendering. Keep the existing SRT path
     unchanged.
  5. Add privacy-safe diagnostics at presentation activation and playback,
     Clip Edit and video-export entry points: presentation revision, track ID
     or hash, output style, source/output cue counts and combined-row count.
     Never log subtitle text. No UI layout, user-visible copy, translation
     provider, canonical persistence or frame policy change is part of this
     repair.

  **Expected owner/allowlist.** Start with
  `ios/Taption/UI/Release/ContentViewModel+SubtitleTranslation.swift`,
  `ios/Taption/UI/Release/ContentViewModel+PlaybackSubtitleSync.swift`,
  `ios/Taption/UI/Release/ContentViewModel+NLEClipReorderMode.swift`,
  `ios/Taption/UI/Release/Features/ClipReorderMode/ClipReorderModeCoordinator.swift`
  and `ios/Taption/UI/Release/ContentViewModel+ExportVideo.swift`.
  `ios/Taption/ContentView.swift` is conditional and may change only if the
  shared immutable presentation snapshot cannot be wired through the existing
  model bridge. Focused tests are limited initially to
  `ios/TaptionTests/UI/ContentViewModelTests+SubtitleTranslation.swift`,
  `ios/TaptionTests/UX/PlaybackSubtitleSyncTests.swift`,
  `ios/TaptionTests/UX/ClipReorderModeCoordinatorTests.swift`,
  `ios/TaptionTests/Core/Export/VideoPlayerSubtitleExportParityTests.swift` and
  the nearest existing ContentViewModel export test. Do not change the
  translation provider/coordinator, track store, SRT exporter, rendering
  package, NLE edit algorithms, localization or project schema. If the fix
  requires another owner, stop before editing it and request that exact
  allowlist expansion.

  **Focused verification and evidence gates.** Add regressions proving that an
  active combined track produces identical cue text in editor presentation,
  paused player, playback-boundary and scrub transactions, Clip Edit rows,
  subtitle-only render input, burned-video render input and SRT, while the
  canonical source array remains byte-for-byte unchanged. Cover translated-
  only and combined output styles, enable/disable, selected-track change,
  stale source revision, gap rows, multiline text, speaker/avatar preservation,
  Clip Edit Cancel/Apply, export snapshot immutability, save/reopen and exact
  frame/FPS parity. Run the focused tests, generic iOS build and regular-iPad/
  compact-iPhone Simulator checks. The current `00.01.71 (172)` log is failure
  evidence, not fix proof.

  **Confirmed owner decisions (`IV8R4M2Q7V`).** The effective translated
  presentation applies identically to the normal player, fullscreen player and
  Clip Edit. The currently selected Preview Language is authoritative and a
  language change republishes those surfaces immediately, including during
  playback or an open Clip Edit session, without closing the mode. Live editor
  and player presentation follows the Auto Translation output style; its
  combined form remains `Translation` on the first line and `(Original)` on
  the second. Export-only ordering choices from `TX8R4M2Q7V` never change the
  live editor/player presentation or canonical subtitle text.

# Choose original, combined or translated text for video and SRT export

- [ ] `TX8R4M2Q7V` When at least one valid translated subtitle track exists,
  add export-time menus for video destination and text presentation. Text must
  support `Original`, `Original (Translation)`, `Translation (Original)` and
  `Translation`; neither combined-line order is hard-coded. The export choice
  must be independent from the Auto Translation tab's preview/generation
  style, so a user viewing a combined track can still save a translation-only
  SRT. This is a queued extension of `TL8R4M2Q7V`, not authorization to
  implement it now.

  **Cause analysis.** `SubtitleTranslationOutputStyle` currently has only
  `.translatedOnly` and `.translationAndOriginal`, and it is stored on the
  translated track as generation/presentation state. The ordinary SRT path
  automatically applies the active bilingual presentation, the dedicated
  translation-SRT path filters tracks to the current stored output style, and
  the subtitle-video entry point has no independent text-selection step.
  Consequently, output choice is coupled to the current preview state: there
  is no explicit original-only route while translation is active, no shared
  output contract for both combined-line orders across SRT and video, and no
  guaranteed way to save translation-only text after choosing a combined
  presentation.

  **Proposed solution.** Add one transient, export-only presentation choice;
  do not add `Original` to `SubtitleTranslationOutputStyle` and do not mutate
  or regenerate the translated track. Derive all four text projections from
  the same immutable canonical source rows plus the selected valid track's
  translated cue text, preserving stable cue IDs, order, exact half-open frame
  timing, speaker/avatar/style metadata and source FPS. Freeze the selected
  projection when the export request begins. A stale, incomplete or mismatched
  track must offer only Original and must never partially mix rows.

  Keep subtitle-only video and burned-video as explicit selectable
  destinations rather than hard-coding the text menu to only one of them. When
  a valid translated track exists, the export flow also lets the user select
  either combined-line order. Without a valid track, retain the existing
  direct original export. The SRT chooser is independent of the editor
  presentation; each invocation can therefore save Original, either combined
  order or Translation without changing the current preview. Reuse the
  effective presentation resolver from `TL8R4M2Q7V` instead of creating a
  second subtitle projection or changing canonical persistence.

  **Expected owner/allowlist.** Begin with
  `ios/Taption/UI/Release/SubtitleStylePanelView+Export.swift`,
  `ios/Taption/UI/Release/ContentViewModel+Export.swift`,
  `ios/Taption/UI/Release/ContentViewModel+ExportVideo.swift`,
  `ios/Taption/UI/Release/ContentViewModel+SubtitleTranslation.swift` and the
  narrow popup/routing seam in `ios/Taption/ContentView.swift` or its existing
  export-popup owner. New visible and accessibility text must be authored in
  `ios/Taption/Core/Common/Utilities/AppUIStrings.swift` and
  `Language/screens/subtitles.json`, then generated through the localization
  pipeline. Focused tests start with
  `ContentViewModelTests+SubtitleTranslation.swift`,
  `ContentViewModelTests+SaveExport.swift`,
  `SubtitleStyleFooterButtonContractTests.swift`,
  `VideoPlayerSubtitleExportParityTests.swift` and translation-SRT exporter
  tests. Do not change translation providers, track persistence, project
  schema, NLE data, rendering geometry or source subtitle text. Stop for an
  exact owner expansion if a complete implementation needs another path.

  **Verification.** Prove the four text choices create exact expected cue text
  for plain and speaker-tagged SRT, transparent subtitle video and burned video;
  output selection does not change editor/preview state; a combined selection
  still permits a later translation-only SRT; canonical source rows remain
  byte-for-byte unchanged; cancel causes zero output; stale/incomplete tracks
  fail closed; export requests are immutable after launch; filename collision,
  Files/Photos completion and save/reopen behavior remain intact. Cover
  multiline/parentheses, Unicode, multiple target tracks, gap rows and exact
  frame/FPS parity. Run localization validation, focused tests, generic iOS
  build and regular-iPad/compact-iPhone Simulator checks.

  **Confirmed owner decisions (`IV8R4M2Q7V`).** Use one export-settings popup
  containing output destination, language scope/language and text-presentation
  sections. Video destination and combined-line order are export-time choices;
  neither is fixed globally. When several completed translations exist, the
  video popup adds `One Language` and `All Selected Languages`: One Language
  requires one explicit target, while All Selected Languages renders separate
  videos sequentially in the stored target order. Original output hides the
  irrelevant language scope and never creates duplicate original videos.

  Original SRT emits exactly `<video>.srt`. Translation emits
  `<video>_<localized language>.srt`; the two combined variants emit
  `<video>_<localized language>_Original-Translation.srt` and
  `<video>_<localized language>_Translation-Original.srt`, with the mode suffix
  localized at the filename presentation boundary. The initial export popup
  selection follows the current Preview Language and Auto Translation output
  style each time and is not remembered. `MT8R4M2Q7V` owns multi-track SRT
  publication and translation execution order.

- [ ] `MT8R4M2Q7V` Extend Auto Translation with an explicit `Multiple
  Translations` On/Off control below `Translated only` / `Translation +
  original`, ordered multi-language selection, sequential translation,
  multi-file SRT publication and reusable user defaults. Factory language
  selection is English only. Integrate this with `TX8R4M2Q7V`; do not create a
  parallel translation or export system.

  **Current capability and gap.** The existing project state already stores an
  ordered `targetLanguageTags` array. `Translated only` accepts up to five
  targets, `AutoCaptionTranslationCoordinator` translates that array
  sequentially, and `SubtitleTranslationSRTExporter` can atomically publish
  completed target tracks using `<exact media stem>_<localized language
  name>.srt`. `Translation + original` currently truncates the target list to
  one, however, and the UI exposes no explicit single/multiple mode. There is
  also no user-level owner for loading/saving a preferred ordered language set,
  no factory translation-language field, and no approved destination contract
  for an automatic external Files write at translation completion.

  **Proposed state and UI contract.** Extend the existing translation owner
  with an explicit single/multiple selection mode. Multiple Translations is
  available only for `Translated only`; `Translation + original` retains one
  target. Off presents one target and never silently deletes stored completed
  tracks; On presents checkable
  language rows and preserves the user's selection order as the execution and
  filename order. The mode, current project targets and translated tracks stay
  project-owned. Add a small user-preference store containing only the default
  mode and ordered default target tags; never put translated text or track data
  in `UserDefaults`. `Load My Defaults` applies the saved valid languages and
  visibly checks them, `Save as My Defaults` stores the current mode/order, and
  Factory Defaults resolves to Multiple Translations Off with English checked.
  Switching to the combined style must not overwrite the saved multi-language
  defaults or delete completed tracks. Unsupported, source-equal,
  duplicate or unavailable languages remain unchecked with an explicit reason.

  Place the localized Multiple Translations toggle and default actions directly
  below the existing output-style segmented control using the current Settings
  popup components and semantic tokens. Turning On must not start translation;
  the existing Start action snapshots the ordered target list and processes one
  target at a time. Cancellation stops the active target and schedules no later
  target. Preserve the coordinator's current bounded sequential execution and
  source-revision/stale-result rejection; do not parallelize language models or
  publish partial cue rows.

  **SRT publication contract.** `Export Translation SRT` snapshots every
  selected language with a complete, non-stale track and emits one file per
  language in selection order, using the exact video stem and localized
  language name. The export presentation choice from `TX8R4M2Q7V` applies to
  every selected track independently, so Original, either combined order and
  Translation remain available without changing preview state. Filename
  normalization, collision detection, UTF-8 round-trip and atomic file
  publication stay owned by `SubtitleTranslationSRTExporter`. Each successfully
  completed language is saved automatically into the current Taption project
  folder. A failure is recorded and shown, but later selected languages
  continue; successfully written language files remain valid and `Export
  Translation SRT` can emit all selected completed languages again. Never
  create an incomplete per-language file.

  **Expected owner/allowlist.** Start with
  `ios/Taption/Core/Common/SubtitleTranslation/SubtitleTranslationTrack.swift`,
  one narrow new or existing user-preference store under
  `ios/Taption/Core/Common/Utilities/`,
  `ios/Taption/Core/Common/Utilities/FactoryDefaults.swift`,
  `ios/Taption/Resources/FactoryDefaults.json`,
  `ios/Taption/UI/Release/ContentViewModel+SubtitleTranslation.swift`,
  `ios/Taption/UI/Release/Features/SubtitleTranslation/SubtitleTranslationTabView.swift`,
  `ios/Taption/UI/Release/Features/SubtitleTranslation/AutoCaptionTranslationCoordinator.swift`,
  `ios/Taption/Core/Common/SubtitleTranslation/SubtitleTranslationSRTExporter.swift`
  only if its existing plan API cannot express the selected export
  presentation, the current `ContentView` translation exporter seam, and the
  narrow pending-intent/project-folder bridge in
  `ios/Taption/UI/Release/ContentViewModel+LocalProjectSave.swift` required to
  resume publication after an owner-approved project save.
  Author new visible/accessibility strings in `AppUIStrings.swift` and
  `Language/screens/subtitles.json`, then regenerate the catalog and all
  shipping localization files. Backward decoding of existing project sidecars
  is mandatory. Do not change the Apple provider, canonical subtitles, timing,
  speaker/avatar/style data, project frame model or renderer.

  **Focused verification.** Add pure tests for Off=one target, On=ordered
  multi-select, selection-order stability, duplicate/source-equal rejection,
  legacy sidecar decoding, user-default load/save, factory English-only reset,
  sequential non-overlapping provider calls, cancellation before later targets,
  stale revision zero publication and per-language progress. Prove one SRT per
  selected completed track with exact Unicode media stem/language filename,
  deterministic order, defined replacement/collision behavior, no incomplete
  file, selected export presentation, and continuation after one language
  fails. UI contracts must fix toggle/default/button identifiers,
  checked-state restoration, Dynamic Type, VoiceOver order and compact
  scrolling. Run localization and documentation validation, focused tests,
  generic build and regular-iPad/compact-iPhone Simulator.

  **Confirmed owner decisions (`IV8R4M2Q7V`).** Multiple Translations does not
  override the combined style's one-language limit. Automatic SRT files are
  durable in the current Taption project folder. If no project folder exists,
  request project save first and resume the same generation/revision-bound
  translation and automatic-publication intent only after save succeeds; Save
  cancellation or failure produces no external SRT and does not start a second
  translation run. Write each successfully completed language immediately and
  atomically. An exact existing `<video>_<language>.srt` is replaced atomically.
  One target failure is reported but does not stop later targets.

  Factory Defaults is Multiple Translations Off with English checked. A new
  project automatically applies the saved user default, falling back to that
  factory value; `Load My Defaults` visibly reapplies it. Turning Multiple
  Translations Off keeps the first selected language active while preserving
  the remaining selections, completed tracks and saved default; turning it
  back On restores the checks. Execution order is check order. Removing and
  rechecking a language moves it to the end; no drag reorder or alphabetical
  reordering is added.

# Add a persistent Noise Filter and Clear Voice audio derivative

- [ ] `NF8R4M2Q7V`, `NR8R4M2Q7V` Add a **Noise Filter** tab immediately after VAD in the
  merged Auto Caption popup. Let the owner reduce background noise and raise
  speech clarity, render a separate filtered audio derivative, and apply that
  derivative without altering or deleting the original media audio. This is
  the first narrow delivery slice of existing `FEAT-011`; do not create a
  competing general-purpose audio-lane implementation.

  **Current-state cause analysis.** Taption already links the pinned WebRTC
  Audio Processing Module and exposes `Noise Reduction (WebRTC APM)` inside the
  VAD tab, but `WebRTCAPMNoiseSuppressor` feeds only the VAD analysis input.
  The current C++ bridge enables noise suppression at one level while disabling
  high-pass filtering and both gain controllers, and it does not write a
  reusable project asset. Separately,
  `WhisperRecognitionAudioExtractor` creates temporary 16 kHz mono raw and
  processed CAF files using a simple amplitude noise gate, RMS gain and peak
  guard. That path is recognition-only, deleted on close, and explicitly does
  not change player or export audio. There is therefore no single project-owned
  filter state, offline enhancement job, durable derivative store or active
  original/filtered audio selection. Adding only a tab would expose a control
  that cannot satisfy playback, reopen and export truth.

  **Confirmed engine release decision.** Offer the already admitted and bundled
  `webrtc-audio-processing` v2.1 source pin
  `846fe90a289f58b7c9303a635142aa2c7caa93e5` and an independently admitted
  DeepFilterNet runtime, plus an independently authored **Taption Clear Voice**
  as a third visible engine. Add other benchmark candidates to the engine menu
  only after their exact source/model/license and device admission gates pass.
  Use an internal Clear Voice controller/preset layer across the feature without
  hiding the separate Taption Clear Voice engine identity.
  Extend the WebRTC bridge with a bounded offline profile combining its noise
  suppressor, full-band high-pass filter, AGC2 adaptive digital gain and
  limiter; echo cancellation remains disabled. DeepFilterNet is not admitted
  merely by this product decision: its reviewed source HEAD
  `d375b2d8309e0935d165700c91da9de862a99c31` is dual MIT/Apache-2.0, but the
  exact 48 kHz pretrained weight artifact, redistribution notice, Rust/iOS ABI,
  binary size and memory must each pass the separate dependency and
  model-artifact gate before it can ship. If that gate
  fails, stop and report the first-release conflict instead of silently
  substituting another model or weakening the approved engine contract.
  Standalone RNNoise remains excluded: its reviewed source is BSD-3-Clause, but the
  separately downloaded model artifact still lacks an independently named
  license in the current Taption audit.

  **Research basis.** The implementation must pin and retain these primary
  sources rather than copying remembered parameters:

  - [WebRTC AudioProcessing configuration](https://webrtc.googlesource.com/src/+/refs/heads/main/api/audio/audio_processing.h)
    documents 10 ms PCM processing, noise-suppression levels, high-pass
    filtering, AGC2 adaptive/fixed digital gain and limiting.
  - [ITU-T P.835](https://www.itu.int/rec/T-REC-P.835/en) requires speech,
    background-noise and overall quality to be judged separately; stronger
    suppression must not pass merely because the background became quieter.
  - [RNNoise hybrid DSP/DNN paper](https://arxiv.org/abs/1709.08243) and the
    [official Xiph source](https://gitlab.xiph.org/xiph/rnnoise) remain a
    research comparison, not release authorization.
  - [DeepFilterNet official repository](https://github.com/Rikorose/DeepFilterNet)
    and [INTERSPEECH 2023 paper](https://www.isca-archive.org/interspeech_2023/schroter23b_interspeech.html)
    define the optional full-band neural comparison. Code and model artifacts
    must still be admitted independently before any Taption target links them.

  **`NR8R4M2Q7V` systematic open-source expansion.** “Find every filter” must
  be implemented as a reproducible review rather than an unverifiable claim of
  completeness. At execution time, freeze the search date, queries and result
  manifest; search IEEE/ICASSP, ISCA/Interspeech, AOM/Xiph/WebRTC upstreams,
  arXiv author preprints and the cited/citing graph for single-channel and
  channel-preserving speech enhancement, noise-PSD estimation, spectral
  suppression, neural masks/deep filtering, dereverberation and perceptual
  evaluation. Record DOI, authors/year, causal/lookahead contract, sample rate,
  channels, algorithmic delay, parameters/MACs, training corpus, metrics,
  official code/revision, code license, model license, dataset terms, patent or
  IP grant, notice duties and iOS feasibility. Put the generated bibliography
  and candidate matrix under `ios/Reports/NR8R4M2Q7V/`, not `docs/`, and retain
  rejected as well as admitted rows so the same dependency is not re-proposed.

  The initial primary-source candidate classification is:

  1. **Existing/admission path:** WebRTC APM remains the already pinned BSD plus
     PATENTS classical path. DeepFilterNet remains the preferred full-band
     neural path because the official repository is dual MIT/Apache-2.0 and
     publishes pretrained weights, but the exact selected weight archive and
     every Rust/iOS binary dependency still require separate checksum, license
     and device admission.
  2. **Benchmark-only permissive candidates:** Xiph SpeexDSP (BSD-3-Clause,
     model-free preprocessor); `timsainb/noisereduce` (MIT stationary and
     non-stationary spectral gating); DTLN (MIT repository and included
     pretrained artifacts, sub-million-parameter STFT plus learned time-domain
     model); FullSubNet/Fast FullSubNet (MIT full-band/sub-band research),
     GTCRN (MIT ultra-light model and repository checkpoints), and
     ClearerVoice-Studio (Apache-2.0 framework). Do not ship their Python,
     PyTorch, TensorFlow, FFmpeg or training stacks. Each exact model/checkpoint
     remains blocked until its own license, training-data provenance,
     conversion, Core ML/Accelerate equivalence and iOS resource proof passes.
     DTLN's narrower-band path cannot become the default if it discards source
     bandwidth. ClearerVoice cannot bring its FFmpeg dependency into Taption.
  3. **Research-only/blocked:** standalone RNNoise remains blocked by its
     separately downloaded model archive with no independently named license;
     PercepNet lacks an admitted official iOS artifact/model contract;
     Microsoft DNS code is MIT but its mixed dataset terms do not automatically
     license a derived checkpoint. Facebook Denoiser is
     CC-BY-NC-4.0 and therefore incompatible with the paid app, while NoiseTorch
     is GPL and prohibited. A permissive wrapper never cures a restricted model,
     dataset, copied file or transitive runtime.

  Primary candidate sources include [WebRTC APM](https://webrtc.googlesource.com/src/+/refs/heads/main/api/audio/audio_processing.h),
  [SpeexDSP](https://github.com/xiph/speexdsp),
  [noisereduce](https://github.com/timsainb/noisereduce),
  [DTLN](https://github.com/breizhn/DTLN),
  [FullSubNet](https://github.com/Audio-WestlakeU/FullSubNet),
  [GTCRN](https://github.com/Xiaobin-Rong/gtcrn), and
  [ClearerVoice-Studio](https://github.com/modelscope/ClearerVoice-Studio).
  Explicit rejection evidence includes the
  [Facebook Denoiser noncommercial license](https://github.com/facebookresearch/denoiser/blob/main/LICENSE)
  and [NoiseTorch](https://github.com/noisetorch/NoiseTorch). Recheck every URL,
  revision and license at dependency action time; this queue snapshot is not a
  release approval.

  **`NR8R4M2Q7V` paper corpus and clean-room algorithm candidate.** The review
  must at minimum trace the classical line from Boll spectral subtraction
  ([DOI 10.1109/TASSP.1979.1163209](https://doi.org/10.1109/TASSP.1979.1163209)),
  Ephraim-Malah MMSE-STSA/log-MMSE
  ([DOI 10.1109/TASSP.1984.1164453](https://doi.org/10.1109/TASSP.1984.1164453)),
  minimum-statistics noise tracking, MCRA/IMCRA
  ([DOI 10.1109/TSA.2003.811544](https://doi.org/10.1109/TSA.2003.811544))
  and speech-presence/OM-LSA estimation; then the hybrid/neural line through
  RNNoise, PercepNet, DTLN, FullSubNet, DeepFilterNet 1/2/3, MetricGAN+, DPCRN,
  CMGAN and current ultra-light models such as GTCRN. Include the DNS Challenge
  and ITU-T P.835 evaluation work, but treat PESQ, DNSMOS, code, model weights
  and datasets as separate licensed tools rather than mathematical facts that
  may be copied into the app. A published paper is research evidence, not a
  copyright or patent license. Before implementing any paper-derived formula,
  perform an independent patent/claims screen and legal review; do not copy
  pseudocode, source, weights, tables or tuned constants from a restricted work.

  Build a first-party **Taption Clear Voice** candidate cleanly inside the new
  audio-enhancement runtime instead of combining third-party source snippets.
  Its bounded offline plan is:

  1. Analyze the unchanged source PCM with exact channel/time mapping, linked
     channel statistics, DC/high-pass safety and overlap-add reconstruction.
  2. Estimate time-varying per-band noise with minimum tracking and
     speech-presence-aware recursive averaging; combine the existing VAD with
     posterior/a-priori SNR, tonality, harmonicity, transient and music-likelihood
     evidence. Never learn a noise profile from speech merely because the first
     seconds are non-silent.
  3. Produce a smoothly bounded spectral gain from an independently derived
     decision-directed Wiener/log-amplitude estimator. Apply explicit gain
     floors, attack/release and time/frequency smoothing to prevent musical
     noise, pumping and consonant loss. Link gain decisions across source
     channels so stereo image and phase relationships do not wander.
  4. Protect voiced harmonics, unvoiced high-frequency consonants, onsets and
     foreground music before suppression. Blend dry and enhanced spectra using
     the measured speech probability and the user's strength controls rather
     than stacking every denoiser serially. Run AGC2 and the limiter only after
     suppression, with true-peak/clipping and loudness guards.
  5. Reconstruct the exact sample count, compensate declared algorithmic delay,
     preserve channel layout and validate the ALAC derivative before atomic
     publication. Every internal stage is bypassable and independently A/B
     measurable so a quality regression identifies the responsible operation.

  Do not claim the new algorithm is superior because it is quieter or because
  an objective score rose. Compare every candidate independently and in the
  same source/preset matrix; serial combinations are candidate experiments, not
  shipping defaults. Admission requires no sample/frame drift, no clipping or
  spatial collapse, improved or non-regressed Korean/English WER/CER, SI-SDR and
  intelligibility, and blinded P.835 SIG/BAK/OVRL improvement with denominators
  and confidence intervals. Include stationary fan/HVAC, traffic, keyboard,
  impulsive handling noise, wind, crowd/babble, music, reverberation, low-SNR
  speech, sibilants, children, elderly speakers and accented Korean/English.
  Keep an untouched holdout split by original recording, not chopped segment.
  A model/algorithm that wins only the tuning corpus, erases speech, changes
  timing or exceeds device memory/thermal bounds is rejected.

  **`NR8R4M2Q7V` scope firewall.** The approved menu may expose WebRTC APM,
  DeepFilterNet, Taption Clear Voice and later benchmark winners, but no
  permissively licensed candidate becomes visible merely because it was found.
  Every additional engine needs a disjoint pinned dependency allowlist, full
  notices, model lifecycle and a successful quality ladder before source
  integration. Taption may train a new weight artifact only from a documented,
  legally admitted dedicated corpus; this does not authorize training on
  scraped or ambiguously licensed internet audio, adding a server, replacing
  another engine or making a new engine silently effective.

  **Required feature boundary before source implementation.** First register
  an app-owned audio-enhancement boundary in
  `docs/project_reference/FEATURE_BOUNDARIES.md` and route it in `CODEMAP.md`:
  immutable `AudioEnhancementSettings` and active-selection state; a coordinator
  owning draft, run, cancellation and generation/revision rejection; a runtime
  owning deterministic streaming PCM processing; and an asset store owning
  temporary output, checksum validation, atomic publication, project reopen,
  replacement and deletion. `ContentViewModel` may connect the menu, player,
  analysis and save owners but must not become the filter state machine or
  cache owner.

  **Proposed processing and persistence contract.** A run snapshots the exact
  source-asset identity, audio-track identity, project revision, engine pin and
  normalized settings. Decode through the existing audio extraction boundary,
  process bounded chunks off the main actor, preserve the source channel count
  and channel layout without a mono downmix, and write a temporary lossless
  ALAC `.m4a` derivative. Validate decoded sample equality, duration, start
  time, channel layout, ALAC readback, peak/clipping, checksum and cancellation
  before an atomic rename. An engine that cannot preserve the source channel
  contract is unsupported for that asset and must fail without publication.
  Only a fully validated result may become active. Failure, cancellation, app
  background expiration, memory pressure or stale source revision leaves the
  currently active audio unchanged and removes only the unfinished temporary
  file. Store the original reference and filtered derivative separately with a
  versioned manifest; never rewrite the video or original audio. Changing
  filter settings marks the previous derivative stale but keeps it active until
  the replacement succeeds. Bypass returns immediately to original audio
  without deleting the derivative.

  Preserve exact video/source FPS, clip ranges, audio start and end frames,
  transitions, subtitles, waveform alignment and project duration. A filtered
  derivative must not add encoder priming drift, change subtitle timing, alter
  canonical transcript text or upload media. Multi-clip projects require a
  stable per-source derivative identity and the same NLE trim/order mapping;
  concatenating the timeline into a second informal media authority is
  forbidden.

  After Apply, the selected derivative becomes the effective audio source for
  player playback, waveform generation, VAD, Auto Caption, speaker recognition
  and every video-output route. All consumers must resolve the same active
  audio identity and frame mapping; no consumer may retain a hidden original-
  audio fallback while the filter is active. Bypass restores the original to
  all consumers together. SRT and subtitle-only data remain text/timing assets
  and are not modified by the audio selection.

  **Proposed UI contract.** The tab order becomes Auto Caption, VAD, Noise
  Filter, Cut Analysis, Speaker Recognition and Auto Translation. Noise Filter
  defaults to Off and opening the tab never starts work. The engine selector
  defaults to DeepFilterNet, but selecting it does not download a model or run
  processing until the explicit user action. If its admitted model is absent or
  unsupported, keep DeepFilterNet visibly selected and show the exact install
  or availability requirement; never silently execute WebRTC APM as a fallback.
  The tab owns only a draft until the user explicitly runs processing and then
  applies the fully validated result. Offer Weak, Balanced and Strong presets,
  independent noise-reduction and speech-enhancement sliders, an original-
  versus-filtered A/B listening control, and an extensible admitted-engine
  selector containing WebRTC APM, DeepFilterNet, Taption Clear Voice and any
  later benchmark winner that passes the full admission gate. Show progress,
  cancellation, requested and effective engine/version, measured input/output
  level and remove/bypass actions through existing Settings popup components
  and semantic tokens. Do
  not move the existing VAD sensitivity controls or silently run filtering
  when media is opened. Author every visible and accessibility string in
  `Language/screens/video_analysis.json`, then regenerate the catalog and
  shipping localizations.

  **Expected owner/allowlist after decisions.** P0 documentation is limited to
  `FEATURE_BOUNDARIES.md` and `CODEMAP.md`. The likely source set is one narrow
  new feature directory under `Core/Release/AudioEnhancement/`, the existing
  `ios/ThirdParty/WebRTCAPM/Bridge/` and `SOURCE.md`,
  `WebRTCAPMNoiseSuppressor.swift` only if retained as the compatibility
  adapter, `WaveformVADRunPopupView.swift`, the current Auto Caption menu host,
  a dedicated project asset store plus the narrow AISS/FCPXML save/open fields,
  and only the playback/NLE/export audio-source adapters required by the
  approved application scope. Reuse the current Whisper extraction and shared
  clip-audio cache as inputs; do not leave persistent ownership inside
  `ContentViewModel+WhisperRecognitionExecution.swift`. Stop for owner approval
  if the final route crosses an unlisted composition or export owner.

  **Focused evidence gates.** Use deterministic clean-speech plus stationary,
  impulsive, fan, traffic, keyboard and music/background fixtures across Korean
  and English voices. Prove original immutability; atomic derivative creation;
  input/output sample-count and frame-duration equality; no clipping/NaN/DC
  drift; cancellation/stale revision/low-space/interruption cleanup; manifest
  checksum and backward-compatible save/reopen; bypass/reactivation; multiclip
  trim/order; waveform/VAD/STT/speaker/player/export routing selected by the
  approved scope; and one save transaction per completed Apply. Compare Off,
  current VAD-only APM, each production profile and the hidden DeepFilterNet
  candidate using level/clipping, recognition WER/CER, runtime factor, peak RSS,
  energy and thermal data plus blinded P.835 SIG/BAK/OVRL ratings. A quieter
  output with worse speech or frame drift is FAIL. Run focused tests, generic
  build and regular-iPad/compact-iPhone Simulator layout.

  **Confirmed owner decisions.** Apply one active derivative consistently to
  player, waveform, VAD, Auto Caption, speaker recognition and video output.
  Preserve the original channel count/layout, save the derivative as lossless
  ALAC `.m4a`, provide Weak/Balanced/Strong presets plus noise and speech
  sliders and A/B listening, default the feature to Off, and require explicit
  Run and Apply. Ship WebRTC APM, DeepFilterNet and Taption Clear Voice as
  user-selectable engines, with DeepFilterNet selected by default while the
  overall feature remains Off. The exact admitted DeepFilterNet weight is
  downloaded on demand over Wi-Fi after checksum, license and device-resource
  validation instead of being bundled in the app. Add benchmark winners to the
  visible engine menu only after full admission. Keep Clear Voice's shared
  control/preset layer internal while exposing Taption Clear Voice as a third
  independent engine. Taption-owned weight training is allowed only with a
  documented, legally admitted dedicated dataset and separate artifact
  admission. Do not edit dependencies, training inputs or binary artifacts
  until those gates are closed.

# Keep the video-player L handle and Canvas Adjust inside the interaction budget

- [ ] `NH8R4M2Q7V` Repair the owner-observed over-budget drag paths for the
  normal video-player `ㄴ` layout handle and `Adjust -> Canvas Adjust`. Every
  delivered input sample must publish its exact visible geometry before the
  owning callback returns while synchronous work remains within the existing
  240-Hz `4.167 ms` budget. On the 120-Hz iPad display, measure visible
  presentation separately against the `8.333 ms` p95 budget; do not describe
  this as a literal 240-fps display requirement. Integrate the Canvas Adjust
  performance repair with `VP8T5M2Q7N` instead of creating a second canvas
  interaction implementation.

  **Current behavior and cause analysis.** The normal `ㄴ` handle is owned by
  `EditorLayoutSplitHandleLayer`. Every `DragGesture.onChanged` computes a new
  `EditorWidgetLayoutPreference`, then `EditorCanvasView+Widgets` assigns it to
  the root `activeEditorLayoutPreference` state. That value rebuilds both the
  complete widget specifications and the prepared pad-landscape layout in
  `EditorCanvasView`, so one finger sample can invalidate the broad editor
  graph containing the subtitle editor, video player, waveform, timeline and
  menus. Existing `editor_layout_l_handle_drag` diagnostics record only begin
  and end ownership; they contain no callback or visible-presentation timing,
  so the owner's over-budget observation is a product failure but the exact
  dominant stage still needs a same-session trace.

  Canvas Adjust already captures one bounded still frame and directly mutates
  its retained `CALayer`, with a real-player fallback and one final settings
  commit. However `publishCanvasAdjustmentPreview` first assigns
  `liveCanvasAdjustmentPreview` on every sample and then applies the retained
  layer. The direct path also reads `layer.presentation()` and appends a full
  diagnostic sample for every input; after 2,048 samples the current array
  uses `removeFirst()`. The existing 240-sample test measures only pure snap and
  publication policy, not the shipped callback, SwiftUI invalidation, retained
  layer mutation, diagnostic work or first visible presentation. The newest
  iCloud package has no current `ㄴ`-handle performance trace and no same-source
  Canvas Adjust budget result, so historical logs cannot select between root
  view invalidation, CA readback/commit, diagnostic overhead and actual layer
  presentation.

  **Measurement-first repair.** Add one bounded, privacy-safe recorder shared
  only in measurement shape, not product state. For each surface, join input
  generation and uptime across callback start, pure layout/snap calculation,
  transient publication, retained geometry apply, narrow SwiftUI body
  evaluation, CA commit and first display-boundary presentation. Report p50,
  p95, maximum, count, overruns, superseded generations, display stalls, CPU,
  peak RSS and thermal state. Record only sizes, frames, generations and timing;
  never media paths, pixels or subtitle text. Use a preallocated ring and emit
  summary logs at gesture end so instrumentation itself cannot become the hot
  path. A missing retained/presentation readback remains unproven rather than
  being counted as PASS.

  **Smallest complete implementation.** For the `ㄴ` handle, keep the current
  44-point target, 8-point activation, clamping, double-tap reset, color and
  exact subtitle/video boundary semantics. Move per-sample geometry into a
  narrow transient layout-preview owner that updates only the two resized panel
  frames, divider and handle synchronously. Do not republish the root editor
  state, rebuild timeline/subtitle data or recreate the player on each sample;
  publish the final `EditorWidgetLayoutPreference` to the existing root owner
  exactly once on release. Cancel must restore the entry geometry.

  For Canvas Adjust, keep the retained-still identity, source frame, crop,
  orientation, color, snap guides and real-player fallback. Apply the newest
  retained still-layer position/scale before any broad reconciliation, and
  isolate the live draft plus guide state to the narrow adjustment surface.
  Replace per-input `presentation()` reads and the shifting diagnostic array
  with generation-stamped ring recording and display-link presentation
  acknowledgement. Do not seek, decode another image, replace the player item,
  rebuild the composition, publish document settings or schedule persistence
  per sample. Release must apply the final geometry to the real player before
  removing the still and commit settings/Undo/save exactly once; cancel or
  interruption restores entry settings with zero document mutation. Never
  throttle away a distinct or terminal input sample, defer first visibility to
  release or trade frame truth for a lower timing number.

  **Initial allowlist.** Start the `ㄴ`-handle lane with
  `ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift`,
  `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift` and only the narrow
  layout-preview seam in `ios/Taption/UI/Release/EditorCanvasView.swift` if the
  trace proves root-state invalidation. Start Canvas Adjust with
  `ios/Taption/UI/Release/VideoPlayerPanelView.swift` and
  `ios/Taption/UI/Release/LightweightVideoPlayerView.swift`. Focused tests are
  `ios/TaptionTests/UX/EditorWidgetLayoutTests.swift`,
  `ios/TaptionTests/UX/EditorInputCallbackVisibilityContractTests.swift`,
  `ios/TaptionTests/UX/VideoCanvasCenterSnapPolicyTests.swift`,
  `ios/TaptionTests/UX/VideoPlayerPanelViewportPolicyTests.swift`,
  `ios/TaptionTests/UI/LightweightVideoPlayerViewTests.swift` and the existing
  source-wiring selectors in
  `ios/TaptionTests/UX/NLEClipStripTimelineLayoutTests.swift`. Expand into the
  interaction-performance runner only for the same-input generation and
  presentation ledger. Do not change layout metrics, persisted project data,
  localization, export geometry or timeline/frame owners without a focused
  reproduction proving that an additional owner is required.

  **Acceptance.** Run focused tests and a serialized generic iOS build. Pin
  both directions, diagonal reversals, minimum/maximum clamps, cancel and
  release for the `ㄴ` handle, plus Canvas Adjust drag and pinch across
  snapped/unsnapped positions, retained-still and fallback paths,
  cancel/interruption and release handoff. The source-owned benchmark requires
  synchronous p50/p95/max/count with p95 and max at or below `4.167 ms`, zero
  per-sample player/composition rebuilds and exact final geometry after reopen.

# Restyle Subtitle Time Edit around a professional timecode workflow

- [ ] `UT8R4M2Q7V` Redesign the Subtitle Time Edit popup using independently
  authored Taption controls informed by established subtitle and NLE workflows.
  This is a queued UI request only. Do not change source, build, branch, commit
  or push until the owner approves the batch with `ㄱㄱ` or `전체 진행`.

  **Current cause analysis.** `SubtitleTimeEditPopupView` currently presents
  Start and End as six separate `MM`/`SS`/`CC` stepper columns in clock mode,
  then places two custom movement checkboxes and a custom Apply button below.
  The implementation is frame-canonical and already supports direct entry,
  press-and-hold stepping, signed cross-zero values, live preview, previous and
  following movement choices, leading/trailing filler and one final
  Undo/save transaction. The problem to solve is therefore visual hierarchy
  and scan efficiency, not timing semantics: the many equal-weight controls
  obscure the primary Start/End relationship, the computed duration is not
  visible and the popup does not share the Settings visual language already
  used elsewhere in Taption.

  **Reference synthesis.** Use only general interaction ideas and do not copy
  source, layout, assets or trade dress. Open-source Subtitle Edit exposes
  explicit Show/Hide/Duration values and supports direct waveform-edge timing;
  Aegisub uses coherent Start/End/Duration time controls with time/frame
  display modes. Commercial reference documentation converges on the same
  semantic hierarchy: Adobe Premiere exposes caption timing/duration controls
  and timeline adjustment, while Final Cut Pro shows Start, End and Duration
  together in the caption inspector. Reference owners:
  [Subtitle Edit grid](https://github.com/SubtitleEdit/subtitleedit/blob/main/docs/features/subtitle-grid.md),
  [Subtitle Edit mouse controls](https://github.com/SubtitleEdit/subtitleedit/blob/main/docs/reference/mouse-controls.md),
  [Aegisub time editor](https://github.com/Aegisub/Aegisub/blob/master/src/subs_edit_box.cpp),
  [Adobe Create Captions](https://helpx.adobe.com/premiere/desktop/add-text-images/insert-captions/create-captions.html),
  [Final Cut Pro caption inspector](https://support.apple.com/en-nz/guide/final-cut-pro/ver23b2d99f0/mac).
  Treat GPL/open-source implementation details as read-only research and keep
  the Taption implementation clean-room and app-owned.

  **Approved original Taption direction.** Keep the centered adaptive popup and
  use the existing Settings semantic components and palette. Present a clear
  Time/Frame segmented selector first, then Start and End as two large labeled
  rows with one coherent fixed-width numeric value each and adjacent frame-step
  controls. Show Duration as a visually secondary editable value; changing it
  moves End while Start remains fixed, so the timing relationship can be
  checked and adjusted at a glance. Put previous/following movement in
  its own card with shared toggle controls, and keep Apply as a pinned shared
  footer action. Preserve a compact vertical layout on iPhone and a balanced
  two-column or full-width layout on iPad without shrinking touch targets.
  Avoid decorative imitation of any reference product, raw color literals,
  rotary wheels that hide exact values and gestures that compete with popup
  scrolling.

  **Behavior and data invariants.** Preserve canonical source FPS and integer
  frame boundaries, the current Time/Frame preference, signed negative and
  cross-zero entry, default movement choices (previous Off, following On), all
  four previous/following combinations, duration-only edits, filler
  persistence, preview/cancel/apply parity, scrim dismissal and one Apply = one
  document mutation + one Undo/save transaction. Every input change must remain
  visible before its callback returns. Do not change project schema, subtitle
  ordering/text/speaker metadata, waveform/player/export frame truth or public
  editing callbacks merely to restyle the popup.

  **Initial owner and allowlist.** Primary owner is
  `ios/Taption/UI/Release/TouchWidgetPopupViews.swift`. Add
  `ios/Taption/UX/Common/PopupViewportPolicy.swift` only if the approved layout
  cannot fit its current adaptive contract. Reuse, rather than modify where
  possible,
  `ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupComponents.swift`.
  If approved labels or accessibility copy are missing, limit localization
  expansion to `ios/Taption/Core/Common/Utilities/AppUIStrings.swift`,
  `Language/screens/subtitles.json`, the generated
  `ios/Taption/Resources/LanguageCatalog.json` and generated locale strings.
  The first focused tests are
  `ios/TaptionTests/UX/SubtitleRowTimeTagSpeakerPopupPolicyTests.swift`,
  `ios/TaptionTests/UX/PopupViewportPolicyTests.swift`,
  `ios/TaptionTests/UI/SubtitleTimeEditingTests.swift` and the existing
  subtitle-time cases in `ios/TaptionTests/UI/ContentViewModelTests+Edit.swift`.
  Stop for owner approval before adding a different file or changing the
  timing-edit callback model.

  **Focused evidence.** Pin the selected semantic hierarchy, stable
  accessibility IDs and VoiceOver order; exact frame/clock conversion at
  fractional FPS; direct entry and press/repeat stepping; compact and regular
  viewport fit at large Dynamic Type; every movement-toggle combination;
  preview/cancel/apply and one-Undo/save behavior; signed overflow filler and
  save/reopen parity. Run focused tests, a generic build and regular-iPad plus
  compact-iPhone Simulator layout checks.

  **Confirmed owner decisions.** Use the professional NLE hybrid with large
  Start/End rows and one coherent canonical timecode value per row. Duration is
  editable; changing it moves End while Start stays fixed. Fine adjustment uses
  minus/plus one frame with press-and-hold repeat, without separate ten-frame
  shortcuts. Value editing uses direct text entry and buttons only; do not add
  horizontal value scrubbing that can compete with popup scrolling.

# Inventory every package and library, then modularize by feature ownership

- [ ] `PL8R4M2Q7V` Keep Detailed Version complete for both Packages and
  Libraries, and reorganize suitable app-owned logic into cohesive modules so
  features can be maintained as bounded units. This is an architecture/UI
  queue item only. Do not move source, create a package/library, change the
  Xcode project, build, branch, commit or push until the owner approves phased
  execution with `ㄱㄱ` or `전체 진행`.

  **Current state and cause analysis.** Detailed Version already renders the
  fixed hierarchy `App Information -> Packages -> Libraries` from
  `HelpVersionCatalog`. The generated catalog currently contains 17 package
  rows (10 shipping local package wrappers and 7 resolved remote packages), 7
  native/runtime library rows, and the view appends LoRA/DL policy metadata to
  Libraries. Local Swift package completeness is checked against every
  `ios/Packages/*/Package.swift`, with the nonshipping source-only
  `TaptionCutAnalysisKit` explicitly excluded. Native libraries are still a
  manually enumerated list, so adding a binary target or vendored runtime can
  compile successfully while Detailed Version silently omits it unless the
  generator is also edited. `Package.resolved` also contains build/test-only
  transitive packages, so “all packages” needs an explicit shipped-versus-tool
  display rule rather than treating every workspace pin as app runtime code.

  The app already has useful package boundaries, but substantial pure logic is
  still spread across broad app folders. The largest safe opportunity is not
  one package per function: it is to group stable DTOs, algorithms and codecs
  that have one dependency direction and their own focused tests. SwiftUI,
  `ContentViewModel`, live player objects, localization, user interaction,
  security-scoped URLs and app persistence transactions must remain app-owned
  adapters. Excessively small packages would increase build time, API surface,
  version coordination and dependency cycles without creating a real feature
  boundary.

  **Detailed Version solution.** Keep exactly one canonical inventory entry for
  every component that ships in the app binary or its embedded resources.
  Generate Packages from Xcode-linked local/remote Swift package products, not
  merely every workspace pin. Generate Libraries from declared binary targets,
  bundled XCFrameworks/C targets and independently versioned native runtimes.
  Give each entry a stable component ID, display name, version, kind, source
  owner and shipping scope; reject missing, duplicate, unversioned and stale
  entries at build/check time. In particular, distinguish a SwiftPM wrapper
  from the binary library it carries without presenting the source-only and
  release-runtime Cut Analysis variants as duplicate products. Keep alphabetical
  child ordering, full selectable version values, compact scrolling, group
  accessibility and visible failure rows. Also show build/test-only tools in
  separately labelled nonshipping subsections so they cannot be mistaken for
  customer runtime dependencies. Do not expose file paths, hashes that are not
  already release metadata or licenses as version values.

  **Best new Swift package candidate — `TaptionProjectFormatKit`.** Extract only
  pure project/interchange schema, DTO, validation, deterministic migration and
  encoding/decoding logic from AISS sidecars, FCPXML and Luma interchange. Use
  internal targets such as ProjectSchema and Interchange under one package,
  with a small stable facade product. Keep filesystem coordination, autosave,
  security-scoped URLs, Photos, project-browser state, document publication and
  Undo/save transactions in the app. This gives project round-trip logic one
  independently testable owner without creating a second project model.

  **Second new package candidate — `TaptionMediaIngestKit`.** Group the pure
  codec capability model, route planner, compatibility inspection, metadata
  DTOs, transcode configuration and cache-key policy now split between
  `Core/Codecs` and `Core/Release/Media`. Keep `AVPlayer`, Photos delivery,
  security scopes, UI progress and project replacement in app adapters. Depend
  on the existing codec wrapper packages instead of copying dav1d/WebM code or
  combining independently licensed binaries into one artifact.

  **Conditional package candidate — `TaptionDiagnosticsKit`.** Package only the
  privacy mask, bounded trace/event schemas, clocks, ring-buffer policy and
  redacted bug-report manifest when at least two independent surfaces consume
  them. Leave MetricKit registration, OSLog wiring, MessageUI, device runners,
  current-session storage and UI consent in the app. Do not create this module
  merely to move files; first prove that it removes duplicated diagnostics
  contracts and does not add work to 240-Hz interaction paths.

  **Best new native/runtime library candidate — `TaptionVADRuntime`.** Move the
  vendored libfvad C sources and their narrow Swift/C bridge out of the app
  target into one versioned SwiftPM C target or sealed XCFramework with its
  license, source pin and contract tests. This creates a real ABI/license
  boundary and lets Detailed Version list the runtime from its own version
  owner. Choose source target versus sealed binary only after measuring build
  cost, symbols and device parity; do not maintain both as simultaneously
  shipping implementations.

  **Existing packages to expand before creating more packages.**

  1. `TaptionCoreEngine`: move additional UI-free frame math, timeline
     projection, NLE and subtitle-edit policies behind internal targets
     (`FrameCore`, `NLECore`, `SubtitleEditingCore`, `TimelinePresentationCore`)
     while retaining one compatibility facade. App model conversion and
     publication stay outside. Do not keep growing one 47-file target or break
     the frozen public/binary API without an explicit versioned migration.
  2. `TaptionSubtitlePolicy`: absorb pure learning/lint/resolution/fitting
     values and algorithms that depend only on Foundation and package DTOs.
     Keep Foundation Models, `UITextChecker`, filesystem stores, localization
     and main-actor training/runtime coordination in the app.
  3. `TaptionSpeechPolicy`: absorb deterministic VAD mapping, Whisper selection,
     diarization assembly and model-slot policies where they are runtime-free.
     Keep Apple Speech, AVFoundation capture, FluidAudio/CoreML execution,
     downloads and model lifecycle in app-owned runtimes.
  4. `TaptionVideoOutputKit`: move remaining app-independent export plans,
     codec/profile decisions, FCPXML transition DTOs and thermal scheduling
     into the existing package. Keep menus, localized errors, Photos/Files,
     project snapshot conversion, progress and cleanup in the app.
  5. `TaptionAvatarPolicy`: add pure prefix, sheet, border-shape and animation
     selection policies when they share the existing avatar DTOs. Keep image
     decoding, disk/cache access, picker UI and project asset transactions in
     the app.
  6. `TaptionThemeKit` and `TaptionBottomMenuKit`: keep their current focused
     boundaries. Add only reusable semantic tokens or menu policies actually
     consumed by more than one screen; never move exact timeline geometry,
     localized copy, SwiftUI popup state or feature execution into them.

  **Existing libraries/runtime wrappers to repair, not merge.** Keep dav1d,
  libvpx, libwebm, Opus, WebRTC APM, TaptionWaveformRuntime and codec/runtime
  XCFrameworks independently versioned because their ABI, license and update
  cadence differ. Wrap WebRTC APM and the proposed VAD runtime with explicit
  package products and lock/version validation. Make
  `TaptionCutAnalysisRuntime` the release wrapper and
  `TaptionCutAnalysisKit` the carried binary identity, while the source package
  remains a nonshipping build/evaluation owner; enforce one runtime route and
  one row per identity/kind. Do not form a large “all native libraries” binary,
  because one library update would then force unrelated rebuild, license and
  rollback boundaries.

  **Do not package.** Keep feature SwiftUI views/coordinators, popup routing,
  `ContentViewModel` bridges, player/layer ownership, device-resource managers,
  app localization, settings stores, project transaction coordinators and
  security-scoped delivery in their current app feature owners. Small helpers
  used by only one owner stay next to that owner. A new module must satisfy at
  least three of these tests: cohesive domain, one-way dependency graph,
  multiple consumers, independent test/version lifecycle, or native
  ABI/license boundary.

  **Phased implementation and initial allowlist.** Phase 0 is a read-only
  dependency graph and cycle report plus a component registry contract in
  `docs/project_reference/FEATURE_BOUNDARIES.md` and routing changes in
  `docs/project_reference/CODEMAP.md`; no source moves. Phase 1 makes Detailed
  Version inventory mechanically complete through
  `ios/Scripts/build_dependency_version_catalog.py`,
  `ios/Taption/Resources/DependencyVersions.json`,
  `ios/Taption/Core/Common/Help/HelpContent.swift`,
  `ios/Taption/UI/Release/Components/Help/HelpScreenView.swift`, and focused
  Help/catalog tests. Phase 2 may restructure existing package targets without
  changing app behavior. Phase 3 creates at most one approved new package at a
  time, starting with ProjectFormatKit. Phase 4 considers a native VAD runtime
  only after source/binary and license decisions. Every phase gets its own
  closed path allowlist; do not combine this architecture program with an
  unrelated feature fix or release candidate.

  **Focused tests and gates.** Add a generator test that compares Xcode-linked
  shipping products, local manifests, binary targets, ThirdParty source pins
  and the emitted catalog bidirectionally. Pin exact group order, stable IDs,
  kind classification, unique rows, sorted names, version owners, failure
  placement and absence of build/test-only false advertising. Each package
  needs pure package tests, public/import-boundary tests, dependency-cycle and
  forbidden-framework checks, app adapter parity and save/reopen/export parity
  where applicable. Run package and focused app tests before a serialized
  generic iOS build.

  **Confirmed owner decisions.** Detailed Version shows customer-app shipping
  packages/libraries and build/test tools, with the latter isolated in clearly
  labelled nonshipping subsections. Modularize one reviewed module per phase,
  starting with `TaptionProjectFormatKit`. Move libfvad first into one SwiftPM
  C source target; consider a sealed XCFramework only after a later
  reproducible-build and ABI review.

# Expand Clip Transition into a previewable effect browser with asymmetric timing

- [ ] `FX8R4M2Q7V` Add a curated transition-effect list to Clip Transition,
  preview the selected effect between screen A and screen B inside the menu,
  open effect-specific advanced controls from a separate icon, move Duration
  and Audio Dissolve into Advanced, and support unequal transition lengths on
  the two sides of the edit point. This is a queued feature/data-contract
  expansion only. Do not edit the package, project schema, renderer, UI,
  localization, build, branch, commit or push until the owner approves the
  batch with `ㄱㄱ` or `전체 진행`.

  **Current state and cause analysis.** The canonical package exposes only one
  known effect, `.dissolve`. Its media dispatch supports only a hard cut and a
  linear cross dissolve; the editor therefore renders `None` and `Dissolve` in
  one segmented control. Duration and Equal-Power Audio Dissolve occupy the
  main popup. Effect changes are transient presentation values until Apply,
  but the popup has no self-contained A/B visual preview. The transition model
  stores only `durationFrames`; projection automatically divides it as
  `duration / 2` before the edit point and the remainder after it. There is no
  persisted alignment/offset or independent before/after frame budget, so an
  unequal transition cannot currently survive preview, save/reopen or export.

  **Reference findings and clean-room boundary.** Apple documents a transition
  browser whose thumbnails can be skimmed to preview an effect and a separate
  inspector for direction, easing, edge treatment and audio curves. Adobe
  groups common transitions into Dissolve, Slide, Wipe and Zoom families and
  supports Center at Cut, Start at Cut, End at Cut and custom placement. These
  are general product patterns only:
  [Final Cut Pro transition browser](https://support.apple.com/en-ca/guide/final-cut-pro/ver761c7432/mac),
  [Final Cut Pro transition inspector](https://support.apple.com/guide/final-cut-pro/adjust-transitions-inspector-viewer-vercf3c6b27/mac),
  [Premiere transition list](https://helpx.adobe.com/premiere/desktop/add-video-effects/effects-and-transitions-library/list-of-video-transitions.html),
  [Premiere transition alignment](https://helpx.adobe.com/premiere/desktop/add-video-effects/apply-video-transitions/align-transitions.html).
  Independently author Taption's code, artwork, parameters and rendering; do
  not copy another editor's implementation, assets or trade dress.

  **Approved effect list.** Deliver all nine effects in the first complete
  browser: `Cross Dissolve`, `Dip to Color`, `Linear Wipe`, `Push`, `Slide`,
  `Cross Zoom`, `Blur Dissolve`, `Luma Fade` and `Circle/Iris`. Internal
  implementation may still stage dissolve, color, crop-mask, affine-motion and
  pixel-renderer families, but do not expose the menu until all nine consume the
  same preview/player/export contract and pass color/HDR parity. Do not include
  Morph Cut, optical-flow warps, 3D cube/page turns,
     particles, random-block effects or automatic flashes in the first
     release. They require separate analysis/render, motion-safety, thermal and
     interchange evidence and would make the first effect browser dishonest.

  **Menu and A/B preview.** Replace the two-option segmented control with a
  scrollable, categorized effect browser. Each effect tile has a localized
  name, stable accessibility ID, selected state and static representative
  frame; only the selected tile animates so hidden cells consume no display
  work. A larger preview surface above the list shows screen A transitioning
  into screen B, supports replay and manual scrubbing, and clearly labels both
  sides. Capture or synthesize the two preview inputs once when the popup opens,
  downscale them to the visible preview size and reuse immutable textures; do
  not seek, decode, rebuild the NLE composition, mutate the document or append
  unbounded frames on every preview tick. Respect Reduce Motion, memory warning,
  thermal state and app interruption, and provide a static midpoint fallback.

  Put a separate `slider.horizontal.3`-style soft-control icon on the selected
  effect tile and in the preview header. It opens Advanced for that transition;
  it must not apply or dismiss the draft. The main menu contains the effect
  browser, A/B preview and Cancel/Apply only. Move all Duration and Audio
  Dissolve controls into Advanced exactly as requested.

  **Advanced common controls.** Show `Center`, `Start at Cut`, `End at Cut` and
  `Custom` alignment presets, then two exact frame-native values: `Before edit
  point (A side)` and `After edit point (B side)`. A link control defaults On
  and changes both sides equally; turning it Off permits unequal values. The
  sum is the displayed total duration. Start/End presets may set one side to
  zero, while Custom preserves any valid pair. Clamp each side independently
  to its actual media handle and adjacent-transition budget and display the
  exact seconds plus frames. Keep Audio Dissolve as the existing capability-
  gated Equal-Power toggle; do not silently add an audio curve or enable it for
  silent clips.

  **Effect-specific Advanced controls.** Cross Dissolve may choose linear or
  smooth easing; Dip to Color chooses black, white or an authored custom color
  plus its midpoint; Linear Wipe chooses direction, reverse and edge softness;
  Push and Slide choose direction and easing; Cross Zoom chooses zoom amount,
  in/out emphasis and easing; Blur Dissolve chooses blur strength; Luma Fade
  chooses light-to-dark/dark-to-light and softness; Circle/Iris chooses center,
  reverse and edge softness. Only persist parameters consumed by that effect.
  Switching effects keeps common timing/audio values but resets incompatible
  effect parameters to authored defaults; do not retain per-effect draft
  memory after switching.

  **Frame/data model expansion.** The package remains the single owner of
  stable effect identity, parameter schema, A/B render strategy and transition
  placement. Add exact nonnegative `framesBeforeEditPoint` and
  `framesAfterEditPoint` semantics, with total duration as their checked sum;
  the semantic edit-point frame remains explicit. Subtitle seam presentation
  follows the transition's visual 50% point rather than the semantic edit
  point. An old record containing
  only `durationFrames` must decode to the current split exactly (`floor` on
  the left, remainder on the right), so every old project renders unchanged.
  Unknown future effects and parameters must continue to round-trip and render
  fail-closed. Because `NLEClipTransition` is a public frozen package value,
  do not append stored properties casually: approve a versioned public API,
  Codable migration and binary/API contract before editing it.

  Projection, handle budgets and neighboring transitions must validate the two
  sides independently. The A/B effect progress still runs from 0 to 1 across
  the complete overlap; for a custom alignment, its 50% visual point need not
  equal the underlying edit point. Resolve the subtitle seam from that visual
  50% frame while retaining the underlying semantic edit point as separate
  frame truth. Preserve clip source ranges, source FPS, exact frames, stable
  IDs, transition ordering and output length.

  **Preview/apply transaction.** Selecting an effect, scrubbing A/B or changing
  Advanced values updates only feature-owned transient preview state. It may
  render inside the menu and, if separately approved, through the existing
  paused player preview without touching document, Undo or save state. Cancel
  restores the exact pre-popup snapshot. Apply validates the final effect,
  parameters and both side lengths atomically, publishes one projection,
  registers one Undo and one save transaction, and rebuilds the player once.
  Preview and Apply must consume the same immutable effect descriptor and frame
  plan so the menu cannot advertise pixels that playback/export cannot render.

  **Persistence and interchange.** Extend the managed project sidecar and
  autosave/restore path with the versioned placement and effect parameters.
  Standard FCPXML mappings may be emitted only when exact import/export
  round-trip evidence exists. Otherwise preserve the Taption sidecar and use
  the existing flattened-video route for an external format that cannot
  represent the effect, keeping subtitles as editable tracks where supported.
  Never map a new effect to Cross Dissolve merely to make an export succeed.

  **Initial owner/allowlist.** Start with the existing clip-transition boundary:
  `docs/project_reference/FEATURE_BOUNDARIES.md`,
  `docs/project_reference/CODEMAP.md`,
  `ios/Packages/TaptionCoreEngine/Sources/TaptionCoreEngine/NLE/NLEClipTransition.swift`,
  `NLEClipTransitionEffectDispatch.swift`, their package tests,
  `ios/Taption/Core/Engine/NLE/NLEClipTransitionEffectCatalog.swift`,
  `ios/Taption/UI/Release/Features/ClipTransition/ClipTransitionEditor.swift`,
  `NLEClipTransitionCoordinator.swift`, and one approved preview-surface file
  under that feature owner. App bridges begin with
  `ContentViewModel+NLEClipTransition.swift`,
  `NLEMultisourceTransitionRenderPlan.swift` and
  `NLEMultisourceCompositionBuilder.swift`. Persistence/interchange begins with
  `TaptionFCPXMLProjectWriter.swift` and
  `NLEClipTransitionFCPXMLCodec.swift`. Localization is limited to
  `AppUIStrings.swift`, `Language/screens/subtitles.json` and generated catalog
  outputs. Stop before adding a custom pixel compositor, GPU package or another
  owner; integrate that decision with `PL8R4M2Q7V` rather than creating an
  unreviewed package.

  **Focused proof.** Package tests must cover every effect registry entry,
  unknown round-trip, old centered migration, Center/Start/End/Custom frame
  math, independent handle clamping, adjacent-transition conflicts, odd frame
  rounding and zero-on-one-side cases. UI tests pin browser order, selected
  preview, Advanced icon, moved Duration/Audio controls, linked/unlinked values,
  accessibility order, compact scrolling and cancel/apply isolation. Renderer
  tests compare A/B frames at 0/25/50/75/100%, preview/player/export pixels,
  orientation, aspect, SDR/HDR, alpha, one-sided/silent audio and frame count.
  Project tests cover old/new save/reopen, Undo, FCPXML/native mapping and
  flatten fallback. Instrument preview decode count, texture allocation, frame
  time, CPU, peak RSS and thermal state; a smooth synthetic card is not proof
  that representative media renders correctly.

  **Confirmed owner decisions.** Deliver all nine approved effects together.
  Preview actual adjacent clip frames with a labelled A/B fallback. The selected
  effect auto-loops with play/pause and a Reduce Motion fallback. Unequal timing
  uses linked A-side/B-side values plus alignment presets. Subtitle seam
  presentation follows the effect's visual 50% point. When the effect changes,
  preserve common timing/audio values and reset incompatible effect-specific
  settings to authored defaults.

# Rebuild Subtitle Learning as AI Settings tabs with truthful LoRA and DL training

- [ ] `AL8R4M2Q7V` Move Subtitle Learning out of the standalone popup and into
  the top-level Settings `AI` category tracked by `AI8S4M2Q7V`. Present
  `Providers`, `Subtitle Learning` and `Correction Notes` as sibling tabs,
  embed Correction Notes in the tab surface instead of opening a separate
  navigation popup, add an explicit language-admission action and a per-language
  `Train` action, and replace the current one-document training action with a
  guided video/subtitle dataset picker that supports Photos albums. This is a
  queued architecture/UI/model request only. Do not edit source, package/model
  artifacts, localization, persistence, build, branch, commit or push until the
  owner approves the batch with `ㄱㄱ` or `전체 진행`.

  **Live cause analysis.** `EditorSettingsPopupView.SettingsCategory` currently
  exposes only Control, Display, Speech and System; Subtitle Learning is routed
  from System to its own `SubtitleLearningHostView`. That host owns a
  `NavigationStack`, toggles `showsCorrectionNote`, and opens
  `WordCorrectionNoteEditorView` through `navigationDestination`, so Learning
  and Correction Notes do not behave as peer tabs. The learning screen already
  renders a `Train` button for its automatically assembled language rows, but
  it has no `Add Language` action or dataset picker and can train only from the
  currently open project's captions when the language matches.

  The current name also overstates the implementation. `trainLora` calls
  `SubtitlePolicyValidation.fitAndValidate`, whose
  `SubtitlePackagingPolicyFitter` fits robust percentiles for caption length,
  duration, CPS and line count. Its source explicitly describes this as an
  on-device stand-in for neural distillation; it is useful deterministic style
  policy fitting, but it is not LoRA. The existing DL path is a bundled
  proprietary boundary/timing MLP used for inference. The user-facing training
  action does not update that model. A visual move alone would therefore keep a
  misleading learning contract and cannot satisfy this request.

  **Approved direction and replacement boundary.** A new versioned learning
  boundary may replace the old public behavior and persistence contract; no
  legacy artifact decode or behavioral compatibility is required. The app must
  still avoid silently deleting old user files during upgrade: archive or
  ignore them until an explicit Reset/Remove action, without loading them into
  the new runtime. Before source edits, define separate feature-owned state,
  coordinator, runtime, dataset store and artifact store contracts in
  `FEATURE_BOUNDARIES.md` and register them in `CODEMAP.md`. `ContentViewModel`
  may provide immutable current-project snapshots and apply a reviewed proposal,
  but must not own the training state machine, media import, jobs, caches or
  artifacts.

  **Truthful learning artifact model.** Do not expose one generic LoRA/DL
  switch. Give every admitted language independent, inspectable artifacts:

  1. `Correction Knowledge` owns authored correction-note rules plus accepted
     and rejected correction examples. Rules remain deterministic; an LLM may
     propose a correction or a structured rule, but the owner reviews it before
     the note or canonical subtitles change.
  2. `Subtitle Style Policy` is the current robust statistical fit for CPS,
     duration, characters and line preferences. Rename it instead of calling it
     LoRA, preserve its deterministic validation, and version its source-media
     IDs, language, sample count and fit metrics.
  3. `Boundary and Timing Model` is a supervised lightweight model over aligned
     video/audio/subtitle evidence. Candidate inputs include word timestamps,
     punctuation and syntax, VAD pauses, speaker changes, shot/cut proximity,
     caption length and frame-native duration. Its output remains a proposal;
     exact FPS/frame clamping, overlap rules and canonical timeline ownership
     stay in the existing deterministic engine.
  4. `LLM Adapter` is an optional real LoRA/PEFT artifact for text correction,
     rewrite and line-break proposals. It must name its exact base model, system
     model version, adapter revision, license, training environment and
     compatible runtime. It must not claim to learn video timing merely because
     its examples contain subtitle text.

  **Research findings and admissible use.** Keep the following primary sources
  and their access date/revision/license notes in a canonical research matrix
  under `.agents/skills/taption-speech-ai/references/` when this request is
  approved; `temp.md` remains the queue, not the long-term research archive.

  - [LoRA](https://arxiv.org/abs/2106.09685) freezes the base model and trains
    injected low-rank matrices. [QLoRA](https://arxiv.org/abs/2305.14314) adds
    4-bit quantization, double quantization and paged optimizers to reduce
    training memory. These terms may be used only when Taption actually trains
    compatible adapters rather than a percentile policy.
  - Apple's MIT-licensed
    [MLX LoRA/QLoRA example](https://github.com/ml-explore/mlx-examples/blob/main/lora/README.md)
    provides a Mac/Linux Python-style reference for adapter training and warns
    that model size, sequence length, batch size and trained-layer count drive
    memory. Do not vendor the example or infer that it is an iPad training API;
    audit the selected base model's separate license and redistribution terms.
  - Apple's
    [Foundation Models adapter toolkit](https://developer.apple.com/apple-intelligence/foundation-models-adapter/)
    uses LoRA but currently requires an Apple-silicon Mac with at least 32 GB
    memory or a Linux GPU machine, Python 3.11+, a model-version-specific
    adapter, toolkit terms and a deployment entitlement. The current 26.0.0
    toolkit is documented as incompatible with OS 27 and later. Treat it as a
    version-pinned Mac/build-pipeline option, not an on-iPad Train button, and
    recheck the official compatibility table at implementation time.
  - Apple's [Core ML model personalization](https://developer.apple.com/documentation/coreml/model-personalization)
    and [MLUpdateTask](https://developer.apple.com/documentation/coreml/mlupdatetask/)
    support updating an explicitly updatable compiled model with labeled data
    on device. This is the candidate for a small boundary classifier only after
    architecture support, energy/memory, cancellation, saved-model integrity
    and output parity are proven; it does not make arbitrary LLM LoRA training
    available on iPad.
  - Subtitle research supports keeping policy, segmentation and timing
    measurements distinct. [MuST-Cinema](https://aclanthology.org/2020.lrec-1.460/)
    preserves subtitle-break annotations; [multimodal automatic segmentation](https://aclanthology.org/2022.aacl-short.59/)
    uses audio and text together; [neural subtitle segmentation](https://aclanthology.org/2021.eacl-main.248/)
    treats break insertion as a tagging problem; and
    [Direct Speech Translation for Automatic Subtitling](https://aclanthology.org/2023.tacl-1.77/)
    shows that text, segmentation and timestamps form one evaluation problem
    even when a direct model predicts them jointly.
  - Evaluate text, segmentation and timing rather than reporting only training
    loss. [SubER](https://aclanthology.org/2022.iwslt-1.1/) measures all three,
    while [Sigma](https://aclanthology.org/2022.lrec-1.328/) isolates subtitle
    boundary quality. Taption-specific gates additionally need boundary F1,
    frame error, CPS/CPL violation rates, unchanged source FPS, and exact
    save/reopen/player/export frame truth.
  - Apple's [PhotosPicker](https://developer.apple.com/documentation/photosui/photospicker)
    supports user-selected image/video assets and multiple selection. Selection
    results are transferable placeholders and an iCloud asset load may fail
    offline. Use it for album video selection; select SRT/VTT/FCPXML or a
    Taption project through the Files importer because the Photos library is not
    a subtitle-file store.

  **Settings and popup redesign.** Extend the existing Settings category list
  with the localized top-level `AI` tab from `AI8S4M2Q7V`, and make that surface
  the single route for AI providers and learning. Inside it use one shared
  Settings segmented/tab control in the fixed order `Providers`, `Subtitle
  Learning`, `Correction Notes`. Remove the learning host's nested
  `NavigationStack`, correction-note chevron card, separate popup destination
  and redundant close/back path. Keep tab state local to the Settings session
  and preserve unsaved correction-note drafts across tab switches until the
  parent Cancel/Apply decision.

  Reuse `SettingsPopupCard`, `SettingsPopupSectionLabel`, shared value chrome,
  toggles and footer action buttons through TaptionThemeKit adapters. The title
  and tabs stay at the top, scrollable content owns the middle, and the common
  footer owns Cancel/Apply; language-row `Train`, provider Connect/Test and
  destructive Remove/Reset actions stay in their relevant cards. Do not add a
  second floating footer, system Form/List, raw palette literals or a standalone
  prominent button. Compact iPhone scrolls without clipping; regular iPad keeps
  stable card widths and action alignment. Dynamic Type, VoiceOver tab order,
  keyboard focus, Escape/scrim dismissal and light/dark/custom theme parity are
  part of this UI contract.

  **Language and training wizard.** `Add Language` opens the app's authored
  language catalog and creates a stable BCP-47 language entry only after
  confirmation. Every admitted language gets a localized `Train` button even
  when no current-project captions match. Tapping it opens an in-surface wizard:

  1. Explain what can be learned and select Style Policy, Boundary/Timing, or
     an available LLM Adapter capability. Unsupported choices explain the exact
     missing runtime instead of silently falling back.
  2. Choose `Current Project`, `Files`, or `Photos Album`. Photos selects one or
     more videos; Files selects video/subtitle pairs or Taption projects. For an
     album video, immediately request the matching subtitle/project file from
     Files unless a validated Taption project association already exists.
  3. Validate language, media readability, exact FPS/timebase, subtitle parse,
     cue order, start/end bounds, duplicate sources, ground-truth eligibility,
     sample count, available storage and iCloud download state before enabling
     Start. An auto-generated subtitle that has not been reviewed must be
     labeled weak data, not ground truth.
  4. Show a privacy/storage summary and obtain explicit consent before any
     external transfer. Default processing extracts bounded local features and
     does not retain an extra raw-media copy. Security-scoped access, temporary
     downloads and cancellation cleanup have feature-owned lifetimes.
  5. Split train/validation/test by source video or project, never random cue
     rows from the same video, then show sample counts, rejected-data reasons,
     progress, cancellation and thermal/memory pause states.
  6. Compare the candidate with the active artifact on a held-out set. Activate
     only after validation passes; keep one atomic artifact replacement and a
     reversible Remove/Reset action. Training never edits canonical subtitle
     text, timing, speaker, style or project data.

  **AI and LLM integration.** Reuse the provider/capability registry from
  `AI8S4M2Q7V`; do not create a second provider model. Providers declare
  correction proposal, structured-rule proposal, segmentation proposal,
  adapter training/import and local/remote execution capabilities separately.
  Apple Foundation Models, a downloaded local LLM, ChatGPT/OpenAI and Gemini
  may assist only through an approved capability and transport. A reviewed LLM
  result carries source revision and stable cue IDs and reaches the correction
  note or document through explicit Preview/Apply. No provider receives video,
  subtitle, voice or correction-note data without the provider-specific consent
  already required by AI Settings; raw OpenAI/Gemini keys remain forbidden in
  the production iOS app.

  **State, persistence and provenance.** Introduce versioned feature values
  equivalent to `SubtitleLearningFeatureState`, `SubtitleTrainingDataset`,
  `SubtitleTrainingJob`, `SubtitleLearningArtifactDescriptor` and
  `SubtitleLearningEvaluation`, with a coordinator enforcing generation,
  cancellation and stale-source rejection. Persist only admitted language IDs,
  correction rules/examples, bounded dataset provenance/bookmarks or extracted
  features, artifact hashes/signatures, base-model/toolkit/OS compatibility,
  metrics and activation state. Never persist provider secrets, raw model
  prompts containing hidden project data, or unbounded copied media. A failed,
  interrupted or incompatible job leaves the active artifact unchanged.

  **Initial owner and allowlist.** Phase 0 is documentation and research only:
  `docs/project_reference/FEATURE_BOUNDARIES.md`,
  `docs/project_reference/CODEMAP.md` and the speech-AI research matrix. Phase 1
  integrates `AI8S4M2Q7V` through
  `ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift` and its
  existing Settings extensions, then narrowly edits
  `ios/Taption/UI/Release/SubtitleLearning/SubtitleLearningHostView.swift`,
  `SubtitleLearningView.swift`, `WordCorrectionNoteEditorView.swift` and their
  view models. Phase 2 admits a dedicated feature-owned dataset picker,
  coordinator/runtime and stores under the existing SubtitleLearning owners;
  ContentViewModel bridges current-project snapshots only. Phase 3 may replace
  `Core/Common/SubtitleLearning` policy artifacts and
  `Packages/TaptionSubtitlePolicy` model schemas only after a separate exact
  package allowlist and license/artifact review. Localization is limited to
  `Language/screens/settings.json`, `Language/screens/subtitles.json`,
  AppUIStrings owners and generated catalog outputs. Stop before adding an
  external training backend, Mac companion, new model artifact or package
  dependency without its own approval.

  **Focused tests and evidence.** Pin Settings category and inner-tab order,
  absence of the old correction-note navigation route, tab draft retention,
  shared component/button layout, compact/regular scroll, Dynamic Type,
  VoiceOver and localization. Test Add Language duplicate/unsupported/removal
  states and Train availability. Dataset tests cover current project, Files,
  album video plus Files subtitle pairing, iCloud unavailable/cancel/retry,
  malformed/out-of-range cues, mixed FPS, duplicate assets, weak-ground-truth
  labeling, security-scoped cleanup and zero external transfer without consent.
  Job tests cover stale generation, cancellation, memory/thermal interruption,
  atomic artifact activation, failed-update rollback, deletion and relaunch.
  Model tests use media-disjoint holdout sets and report style-policy parity,
  boundary F1, frame error, CPS/CPL, SubER/Sigma where applicable, package
  provenance and exact preview/save/reopen/export truth. Simulator layout,
  device training/runtime and external provider evidence remain separate gates;
  no XCUITest runs without separate approval.

  **Confirmed owner decisions.** Actual LLM LoRA training uses an
  Apple-silicon Mac companion/build pipeline; the iPad selects and validates
  data, submits or imports the bounded job/artifact, and runs only an admitted
  compatible result. The first releasable feature must include all three
  artifact families together: Style Policy, Boundary/Timing and LLM Adapter.
  Internal implementation may still proceed in dependency order, but do not
  ship a menu that presents the batch as complete while one family is absent.

  Training sources include Current Project, Files, and Photos Album video with
  its matching subtitle selected from Files. Processing remains local by
  default; every job that needs an approved external trainer requires explicit
  per-job consent and a precise transfer summary. On the first launch of the
  replacement feature, delete legacy learning policy/artifact files instead of
  decoding or migrating them. Resolve and test the exact legacy file allowlist
  before deletion; canonical projects, source video, source subtitles and
  unrelated user data are outside that deletion authority. The Settings `AI`
  surface uses the fixed inner-tab order `Providers`, `Subtitle Learning`,
  `Correction Notes`.

# Rebuild the theme gallery and save named user themes with a zoomable app preview

- [ ] `TH8R4M2Q7V` Give every built-in theme an evocative product name, add
  three original Dark, three White and three dark-upper Split palettes, lay out every
  theme tile at equal width across the Settings menu, add a zoomable full-app
  preview to the right side of the custom color editor, and let the owner name
  and save multiple custom palettes in a `My Themes` row at the bottom. This is
  a queued theme-system expansion only. Do not edit ThemeKit, settings,
  persistence, localization, tests, build, branch, commit or push until the
  owner approves the batch with `ㄱㄱ` or `전체 진행`.

  **Live state and cause analysis.** The bundled ThemeKit catalog currently
  owns 27 complete 108-role palettes: 9 Dark, 8 White and 10 Split. Three Split
  themes already use a dark upper surface and a light lower surface. Their
  public labels mix poetic names such as Desert Sun and Moonlit Sea with plain
  color labels such as Sky Blue, Signal Red and Teal Split. The Settings picker
  renders each family in a fixed 44-point swatch `HStack` aligned to the
  trailing edge, so the available width is not distributed equally and no name
  is visible on each tile.

  Custom editing currently supports one unnamed `EditorThemeCustomPalette`,
  persisted as one `custom_theme.json` payload. The overlay shows a long list
  of color controls but no dedicated full-app preview pane. Apply replaces that
  one palette and selects the `.custom` sentinel. Supporting a bottom row of
  named user themes therefore requires a real collection/selection contract,
  not another button around the single-palette file.

  **Brand-reference boundary.** Use famous interfaces only to study general
  color relationships, hierarchy and restraint; independently author all
  Taption names, values and UI. Do not use a company name as a theme name, copy
  a logo/typeface/layout, advertise affiliation, or reproduce a protected
  signature color or exact brand palette.

  - Tiffany states that Tiffany Blue and the Tiffany Blue Box are trademarks
    and that its exclusive Pantone `1837 Blue` is not publicly available:
    [official history](https://press.tiffany.com/our-story/tiffany-blue/).
    Reference the general high-chroma cool accent plus clean neutral pairing,
    never the proprietary hue or Tiffany name.
  - McDonald's documents the red-and-white restaurant, yellow Golden Arches and
    later red field:
    [official history](https://corporate.mcdonalds.com/corpmcd/our-company/who-we-are/our-history.html).
    Reference only the warm red/gold energy and strong figure-ground contrast.
  - Chanel's current J12 material describes deliberately monochromatic black,
    white and blue expressions:
    [official product story](https://www.chanel.com/us/watches/the-j12-watch/).
    Reference restrained neutral hierarchy, not Chanel trade dress.
  - Microsoft's current Fluent guidance uses layered neutral surfaces and
    sparse, contrast-adjusted accent colors:
    [Color in Windows](https://learn.microsoft.com/en-us/windows/apps/design/signature-experiences/color).
    Reference semantic layering and multicolor balance rather than Microsoft
    logo values.
  - Every original combination must pass Apple's documented contrast guidance
    and be distinguishable without color alone:
    [Apple accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility/)
    and [WCAG 2.2 contrast](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum).

  Record the official URLs, access date, reference relationship, forbidden
  exact assets/values and the final original palette hashes in a small
  `taption-localize-ui` skill reference when implementation is approved. This
  provenance is not permission to copy a branded color system.

  **Proposed final display-name set.** Keep every existing persisted enum/raw
  ID and project value unchanged; rename localized labels only. English remains
  the shipping source and Korean receives authored names. The proposed set is:

  1. `blue`: `Gilded Eclipse` / `황금 일식`
  2. `orange`: `Citrus Voltage` / `시트러스 전류`
  3. `green`: `Emerald Carnival` / `에메랄드 축제`
  4. `yellow`: `Glacier Sunrise` / `빙하의 일출`
  5. `violet-noir`: `Mint Foundry` / `민트 주조소`
  6. `arctic-blue`: `Ivory Compass` / `상아빛 나침반`
  7. `rose-paper`: `Orchid Letter` / `난초빛 편지`
  8. `sage-studio`: `Garden Atelier` / `정원의 작업실`
  9. `warm-sand`: `Navy Porcelain` / `남빛 도자기`
  10. `lavender-fog`: `Bluebell Parchment` / `초롱꽃 양피지`
  11. `aurora-contrast`: `Gilded Horizon` / `황금 지평선`
  12. `fluorescent-split`: `Lime Lantern` / `라임 등불`
  13. `neon-split`: `Ultraviolet Tide` / `자외선 파도`
  14. `mono-contrast`: `Mint Monolith` / `민트 기념비`
  15. `cobalt-split`: `Cobalt Bazaar` / `코발트 시장`
  16. `watercolor-split`: `Rainwashed Clay` / `비에 씻긴 흙빛`
  17. `amber-shield-light`: `Saffron Hearth` / `사프란 화롯불`
  18. `amber-shield-dark`: `Crimson Ember` / `진홍 불씨`
  19. `blueprint-dark`: `Architect's Night` / `건축가의 밤`
  20. `electric-lime-dark`: `Electric Grove` / `전류의 숲`
  21. `neon-pulse-dark`: `Neon Nebula` / `네온 성운`
  22. `pastel-mono-light`: `Silver Paper` / `은빛 종이`
  23. `hanji-warm-light`: `Hanji Afterglow` / `한지의 잔광`
  24. `forest-canopy-light`: `Canopy Morning` / `숲의 아침`
  25. `moonlit-sea-split`: `Moonlit Fjord` / `달빛 피오르`
  26. `pastel-sky-split`: `Glass Harbor` / `유리빛 항구`
  27. `desert-sun-split`: `Desert Sun` / `사막의 태양`
  28. new Dark: `Velvet Signal` / `벨벳 신호`
  29. new Dark: `Copper Nocturne` / `구리빛 야상곡`
  30. new Dark: `Evergreen Cinema` / `상록의 극장`
  31. new White: `Porcelain Arcade` / `도자기 회랑`
  32. new White: `Mint Ledger` / `민트 장부`
  33. new White: `Apricot Gallery` / `살구빛 화랑`
  34. new dark-upper Split: `Midnight Mosaic` / `자정의 모자이크`
  35. new dark-upper Split: `Eclipse Garden` / `일식의 정원`
  36. new dark-upper Split: `Graphite Lagoon` / `흑연빛 석호`

  Do not rename existing raw IDs merely to match these labels; cache identity,
  project decode and existing saved settings continue to resolve the same
  palette. New palettes receive stable neutral IDs such as
  `velvet-signal-dark`, `copper-nocturne-dark`, `evergreen-cinema-dark`,
  `porcelain-arcade-light`, `mint-ledger-light`, `apricot-gallery-light`,
  `midnight-mosaic-split`, `eclipse-garden-split` and
  `graphite-lagoon-split`.

  **Nine original palette directions.** The exact 108-role tables are authored
  and contrast-validated during implementation; these anchors define the
  intended relationships and are deliberately different from both the current
  catalog and the referenced brands:

  - `Velvet Signal` uses plum-black app/panel surfaces near `#161218` and
    `#211A22`, warm ivory ink, burnt-coral `#D86F45`, jade-mint `#78C9B9` and
    muted brass `#D8B45C`. It is the new Dark palette.
  - `Copper Nocturne` uses petrol-black surfaces near `#101820` and `#18242B`,
    pale ivory ink, copper `#C77949`, alpine blue `#6CA6C1` and pistachio
    `#A8C77B`. It is the second new Dark palette.
  - `Evergreen Cinema` uses near-black evergreen surfaces near `#0D1713` and
    `#15231D`, parchment ink, raspberry `#D95B7A`, amber `#D9A441` and powder
    blue `#7AAFC7`. It is the third new Dark palette.
  - `Porcelain Arcade` uses warm porcelain surfaces near `#F7F2E8` and
    `#FFF9EF`, charcoal-brown ink, berry lacquer `#A33E54`, deep jade `#2F7F78`
    and ochre `#C58A2B`. It is the new White palette.
  - `Mint Ledger` uses quiet mint-paper surfaces near `#EEF6F0` and `#F8FBF6`,
    deep gray-green ink, indigo `#5862A6`, persimmon `#C65E42` and moss
    `#678B54`. It is the second new White palette.
  - `Apricot Gallery` uses pale apricot surfaces near `#FBEEE2` and `#FFF7EF`,
    cocoa ink, ultramarine `#3559A8`, terracotta `#C96E4C` and plum `#8C4F7D`.
    It is the third new White palette.
  - `Midnight Mosaic` uses graphite-indigo upper surfaces near `#171A21` and
    `#222631`, a cloud-mint lower direct-control surface near `#E8EFEA`, and
    separate dark/light-safe lagoon, clay-coral and wisteria accents anchored
    near `#4FB7A7`, `#E47B54` and `#B59AD9`. Its explicit arrangement is
    `darkUpperLightLower`.
  - `Eclipse Garden` uses olive-black upper surfaces near `#171A14` and
    `#23261C`, a pale lilac lower surface near `#F1E9F3`, and dark/light-safe
    marigold `#D3A22D`, indigo `#6F79B8` and rose `#C4677F` anchors. Its
    explicit arrangement is `darkUpperLightLower`.
  - `Graphite Lagoon` uses graphite upper surfaces near `#161B1D` and
    `#232B2E`, a pale aqua lower surface near `#E4F1EE`, and dark/light-safe
    lagoon `#2E8F88`, tangerine `#D97745` and plum `#80639A` anchors. Its
    explicit arrangement is `darkUpperLightLower`.

  Generate every semantic leaf from an authored role matrix, not a blind hue
  rotation. Destructive, warning, information, waveform, speaker, playhead,
  clip/subtitle/silence and boundary states must retain their meanings and stay
  distinct. Reject any new theme whose full signature, preview triplet or
  functional-role signature collides with one of the existing 27 or another
  new palette.

  **Full-width theme gallery.** Replace the trailing fixed-swatch rows with a
  responsive equal-cell grid using ThemeKit semantic responsive tokens. Show
  localized `Dark`, `White`, `Split` and `My Themes` headings; every built-in
  tile shows its two-surface preview, signature accent, appearance badge and
  localized name. Regular iPad uses equal flexible columns across the entire
  card; compact iPhone reduces the column count and scrolls vertically. Pad an
  incomplete final row with non-accessible layout placeholders so visible tiles
  retain the same width and left/right edges instead of bunching to one side.
  Preserve a minimum 44-point hit target, selected outline, VoiceOver group/name
  and logical row-major order.

  `My Themes` is always the last gallery section. It contains saved user-theme
  tiles followed by one `New Theme` tile. Selecting a user theme behaves exactly
  like a built-in selection. Editing, duplicating, renaming and deleting are
  secondary tile actions; deleting the active theme requires confirmation and
  an explicit replacement. Do not mix user themes into the bundled catalog or
  mutate its signed definitions.

  **Custom editor and zoomable preview.** On regular iPad, make the custom
  editor a two-pane Settings surface: scrollable semantic color controls on the
  left and a pinned full-app preview on the right. The preview reuses real app
  components and semantic theme adapters over an immutable read-only editor
  snapshot; it must include the player chrome, subtitle editor, timeline,
  waveform, touch controls, selected/disabled/destructive/warning states and a
  representative popup. Do not duplicate those colors or build a second visual
  system in the preview.

  Route the draft palette only into the preview environment while editing.
  Every valid color input updates visible preview state synchronously, but does
  not mutate global settings, the project, Undo or the saved catalog. Support
  pinch zoom, two-finger pan, `Fit`, `100%`, zoom-in and zoom-out actions with a
  bounded transient scale; expose the current percentage to VoiceOver. Cancel
  restores the exact entry snapshot. Compact iPhone uses the same preview in a
  full-width upper card or dedicated preview sheet because a forced right pane
  would make the controls unusable.

  **Named user-theme persistence.** Replace the single-theme document with an
  atomic versioned user-theme catalog owned by the existing settings store.
  Each entry has a stable UUID, trimmed user-authored name, complete validated
  `EditorThemeCustomPalette`, created/modified metadata and deterministic order.
  `Save as Theme` presents a localized name field, validates blank/control/
  overlong input, writes one catalog transaction, selects the new theme and
  dismisses only after readback succeeds. Editing an existing theme updates
  that stable entry; `Save as New` creates another UUID.

  Migrate the current valid single custom palette once into the collection as
  `My Theme`; corrupt data remains fail-closed and archived evidence must not be
  overwritten during recovery. A project using a user theme persists the
  exact resolved palette snapshot as well as the optional user-theme ID so it
  renders identically on another device even when that personal catalog entry
  is absent. It may then offer `Save to My Themes`; it must not silently import
  the entire personal catalog into a project or iCloud. Theme names do not
  participate in render-cache identity; palette signatures do.

  **Owner and initial allowlist.** Extend the existing Editor theme boundary in
  `docs/project_reference/FEATURE_BOUNDARIES.md` and `CODEMAP.md` before changing
  persistence. Package ownership begins with
  `ios/Packages/TaptionThemeKit/Sources/TaptionThemeKit/Resources/editor-theme-palettes.json`,
  `EditorThemePaletteCatalog.swift`, `EditorThemeCustomPalette.swift` and their
  package tests. App ownership begins with
  `ios/Taption/UX/Common/EditorChromePalette.swift`,
  `EditorInterfaceSettings.swift`, `EditorThemePaletteCatalog.swift`,
  `ios/Taption/Core/Common/Utilities/EditorInterfaceUserSettingsStore.swift`,
  `ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift` and
  `EditorSettingsPopupView+Release.swift`, plus one app-owned read-only theme
  preview scene under the Settings owner. Project portability may require the
  existing `TaptionProjectUserSettingsAsset` owner; stop for an exact project
  allowlist before editing it. User-visible names/actions use `AppUIStrings`,
  `Language/screens/settings.json` and generated localization only.

  **Focused proof and evidence gates.** Expand package tests from 27 to 36
  stable palettes and pin all IDs, family counts, split polarity, 108-role
  completeness, unique signatures, semantic-role distance and text/graphic
  contrast in both relevant polarities. App tests pin all English/Korean names,
  unchanged old raw-ID decode, full-width equal tile geometry, stable row-major
  accessibility, My Themes last, preview component/token reuse, synchronous
  draft visibility, zoom/pan bounds and Cancel isolation. Persistence tests
  cover one-theme migration, multiple create/rename/edit/duplicate/delete,
  duplicate names, atomic-write failure, corrupt-entry isolation, selected-theme
  readback, factory reset, project embed/reopen and another-device fallback.
  Then run focused theme/settings tests, a serialized generic iOS build and
  regular-iPad/compact-iPhone Simulator checks for all 36 tiles, right-side
  preview fidelity, contrast, Dynamic Type and VoiceOver layout.

  **Confirmed owner decisions.** Add nine built-ins total: three Dark, three
  White and three Split palettes, with every new Split palette explicitly using
  a dark upper surface and light lower surface. Apply the complete 36-name
  English/Korean set above, while keeping all existing raw IDs stable. The
  custom editor previews an immutable read-only snapshot of the current editor
  and fills unavailable states with the complete representative demo fallback.
  The personal catalog stores at most 24 themes and reports the limit before a
  new draft begins. When a case-insensitive normalized name already exists,
  present `Replace` and `Save as Copy`; replacement preserves the existing
  theme UUID, while a copy receives a new UUID and deterministic suffix.

# Clip Edit drag stutter and selection loss diagnosis

- [ ] `DG8R4M2Q7V` Diagnose and repair intermittent Clip Edit filmstrip drag and clip-selection failure. This is an evidence addendum to `CE8D4S2K7V`, `CL8R4M2Q7V` and `CD8R4M2Q7V`; keep those queue items as the implementation owners and do not implement this item before the next explicit batch signal.

  **Owner request and attached-video evidence (2026-08-28).** The request is to inspect the attached recording and iCloud logs, then queue the cause and repair method; no source, branch, build, upload or device mutation is authorized by this request. The recording is `/Users/u_mo_c/Downloads/ScreenRecording_08-28-2026 18-40-32_1.MP4` (11.7067 seconds, iPad landscape, 2732x2048). It is the Clip Edit surface, not the ordinary subtitle timeline: the readable mid-recording frame shows the filmstrip around clips 16–23 with clip 18 outlined yellow. During the two active portions the filmstrip viewport/content advances in visibly discrete steps, while the yellow selection remains on clip 18 and no successful selection transfer is visible. The recording does not show the finger location or touch recognizer state, so it proves the visible symptom but not which gesture route won the touch.

  **iCloud-log boundary.** The newest files in `/Users/u_mo_c/Library/Mobile Documents/iCloud~com~taption~studio/Documents/TaptionLogs` are `TaptionLogs-20260825-155023.txt.gz` and `TaptionLogs-20260825-150756.txt.gz`; both identify release `00.01.67`, build `168`, source `cc72f7ad20e513d0243ffd903271491a625a91a0`, and neither matches the recording named for 2026-08-28 18:40. No matching 2026-08-28 iCloud app log was found, so a single current-session root cause is not yet proven. Those older logs contain generic `input_touch_trackpad_drag_summary` records: the touch callback p95 is often below 1 ms, but visual callback gaps reach roughly 477–619 ms with main-thread-over-budget/stall counts. This supports presentation/main-thread contention as a competing explanation only; there is no Clip Edit filmstrip-specific event in those files. The current local iPad report for build `00.01.73`/`175` also has no `nle_clip_edit_filmstrip_pan` trace; its existing `nle_clip_edit_input_latency` sample has `sample_count=0`, and its reorder-settled records are not evidence for this ordinary filmstrip interaction.

  **Source-grounded cause candidates.** In `ClipReorderTouchpadView` (`ios/Taption/UI/Release/Features/ClipReorderMode/ClipReorderThumbnailProvider.swift`):

  1. Ordinary horizontal movement from `ClipEditSubtitleViewport` and `ClipEditHorizontalPanLane` is routed through `applyHorizontalPanTranslation`, and every accepted sample calls `filmstripScrollPosition.scrollTo(x:)`. The same parent writes `filmstripScrollMetrics` from `onScrollGeometryChange`, creating a high-frequency scroll-request/readback/state-invalidation loop. The filmstrip is an eager `HStack` of all cards, and every card also owns thumbnail work, a subtitle viewport and gestures. Under real media this is the strongest source-supported explanation for the stepwise visual movement, but it must be confirmed with a same-session trace.
  2. Selection and drag recognition are currently coupled in a way that can look like “drag does not select”: the thumbnail uses `LongPressGesture(minimumDuration: 0.5s, maximumDistance: 12)` sequenced before `DragGesture`, while artwork selection is a separate `onTapGesture`; `selectFromTap` refuses selection while a drag is active, and the horizontal viewport/lane paths only pan. A drag that moves before the long press qualifies can cancel the thumbnail route, and ordinary horizontal panning has no selection commit. The existing post-drop selection applies only after a qualified reorder, not after a filmstrip pan.
  3. Eager card materialization, thumbnail decode, and memory/thermal pressure remain competing hypotheses. The thumbnail provider already has bounded `NSCache`, in-flight deduplication, a decode limiter of three, and a maximum display size of 840x348 pixels, so they must not be called the root cause without cache/decode/RSS evidence. Ordinary `applyHorizontalPanTranslation` does not itself perform document, composition or persistence work; those must also remain hypotheses rather than presumed causes.

  **Cheapest distinguishing measurement before repair.** Add bounded, privacy-safe current-session metrics in the Clip Edit owner, separate from `nle_clip_edit_input_latency`: `clip_edit_filmstrip_pan` and `clip_edit_thumbnail_drag`, with a generated gesture token, surface route (`subtitleViewport`, `panLane`, `thumbnail`), input inter-arrival, callback duration, requested/clamped offset, geometry-observed offset, first-presented time, delivered/coalesced samples, parent update/layout/readback counts, materialized-card count, cache hit/miss/decode time, main-thread stalls, RSS/thermal state, and document/order/selection commit counts. Do not log subtitle text, file paths, raw project identifiers or thumbnail content. Correlate the recording's exact action with the newest iCloud or current app-container log, and distinguish input delay from visual delay; do not infer a current cause from historical telemetry. The input callback target is <=4.167 ms and the visible surface target is <=8.333 ms at the applicable display cadence, with no long gaps or stalls.

  **Smallest complete repair once the trace identifies the bottleneck.**

  1. Separate ordinary filmstrip navigation from reorder recognition in one deterministic state machine: stationary thumbnail tap selects the touched clip synchronously before the input callback returns; pending touch promotes to horizontal pan at the existing 8-point arbitration threshold in the same callback; no trailing tap or 0.5-second wait after a qualified drag. Preserve a deliberate long-press path only for explicit reorder, and ensure subtitle-viewport/lower-lane pan cannot steal a thumbnail tap or silently clear selection. Preserve the existing axis lock and Touch Widget sensitivity/endpoints.
  2. Give the live horizontal offset one retained owner. Remove the measured `ScrollPosition`/geometry feedback loop from the hot path; update the retained scroll surface synchronously for each delivered sample and use geometry only for readback/diagnostics. Introduce a narrow `UIScrollView` adapter only if the trace proves that the current SwiftUI scroll-position path is the bottleneck; do not replace it speculatively and do not move updates to a timer, task or display-only callback.
  3. If the trace proves eager materialization is the limiter, retain stable-ID slot geometry and materialize only visible plus adjacent cards, keeping the active/selected card alive. Do not decode source-resolution frames or rebuild the entire ordered presentation per pan sample.
  4. Keep ordinary horizontal navigation at zero document-order, Undo, save and composition commits. For reorder, publish each transient visual order synchronously, publish the terminal sample once, and commit document order/Undo/save exactly once on release. Selection is a separate synchronous commit with one readback.

  **Focused proof and allowlist for later execution.** Limit source changes to the Clip Edit owner symbols in `ios/Taption/UI/Release/Features/ClipReorderMode/ClipReorderThumbnailProvider.swift` and, only if required by the measured seam, `ClipReorderModeCoordinator.swift`; use the existing focused test owners `ClipReorderModeCoordinatorTests`, `TrackpadSpecialTouchAreaViewTests`, `EditorInputCallbackVisibilityContractTests` and `NLEClipStripTimelineLayoutTests`, adding `NLEClipEditSessionPolicyTests` only if the state-machine boundary requires it. Pin stationary tap selection, 7.99/8.00-point promotion, no trailing tap, first/middle/last/reversal movement, subtitle viewport versus lower-lane arbitration, equal sensitivity/endpoints, terminal-sample publication, zero document mutation for ordinary pan, and separation of ordinary-pan metrics from reorder latency metrics. Do not change unrelated UI/UX, subtitle text, timeline semantics or project persistence.

  **Evidence gates.** This queue update is documentation-only; no test or build is claimed. On execution, require a matching current-session log with app version/build/SHA, focused tests, serialized source/build proof, compact-iPhone and regular-iPad Simulator checks, then real iPad media with actual touch and readback. Keep install, version/SHA readback, launch/log, selection observation and touch responsiveness as separate gates. A missing matching iCloud/app-container log remains an unmet evidence prerequisite, not a PASS.

# Clip Edit seek-bar budget, theme contrast and subtitle ellipsis recheck

- [ ] `UX8R4M2Q7V` Recheck and repair three owner-reported Clip Edit defects: the lower seek bar is visually a separate control but is not proven to fit the 240-Hz input budget, some themes make Clip Edit text the same color as the touch-widget surface, and subtitle text still appears as `...` instead of showing the complete cue. Integrate this evidence update with `CE8D4S2K7V`, `SG8R4M2Q7V`, `CL8R4M2Q7V`, `CD8R4M2Q7V` and `TH8R4M2Q7V`; keep implementation behind the next explicit batch signal. **Confirmed interview decisions (`1 / 1 / 2`, plus clarification):** keep the seek bar as a separate route while measuring and optimizing its 240-Hz input/120-Hz presentation path; use the existing `controlIslandPrimaryText` semantic contrast path; render consecutive subtitle content together without an artificial gap, put a semantic gap before the next subtitle, and scroll when the content exceeds the bounded card area.

  **Request boundary and current verdict (2026-08-28).** This is a queue-only request to inspect and record the current state; do not change source, tests, branch, build or device. The three findings are related to the same Clip Edit owner but have separate acceptance gates: seek-bar input/presentation performance, theme contrast, and complete subtitle text. A passing seek-policy unit test or a source read does not close the physical motion/text-visibility gates.

  **1. Lower seek bar and the 240-Hz budget.** `filmstripSeekBar` is a separate bottom hit surface (`GeometryReader` plus `DragGesture(minimumDistance: 0)`), so the control is separated from the thumbnail/lower-lane gesture regions at the input boundary. It is not a separate performance owner: every accepted `onChanged` sample calculates `ClipReorderFilmstripSeekPolicy.contentOffset`, calls `setFilmstripOffset`, and then calls `filmstripScrollPosition.scrollTo(x:)`; the same parent receives `onScrollGeometryChange` updates into `@State` and eagerly lays out every card in the horizontal `HStack`. The existing `ClipReorderLatencyRecorder` starts only in `beginDragIfNeeded` after qualified thumbnail reorder, while `ClipReorderFilmstripSeekPolicy` tests cover only thumb-width/offset math and clamping. Therefore the seek bar is currently not proven to fit the `InteractionFrameBudgetPolicy.targetRefreshHz == 240` synchronous budget (`4.167 ms`), and the existing reorder latency rows cannot be reused as seek-bar evidence. The visible presentation budget remains separate at 120 Hz (`8.333 ms`).

  **Seek-bar repair and measurement.** Add a bounded `clip_edit_seek_bar` metric separate from ordinary filmstrip pan and lifted reorder. Record input-surface route, callback p50/p95/max/count, requested/clamped offset, `scrollTo` duration, geometry-observed offset, first-presented time, coalesced/dropped samples, parent update/layout/readback counts and main-thread stalls; keep it privacy-safe and do not log media names, subtitles or project paths. If the trace identifies the shared `ScrollPosition`/geometry feedback as the cost, give the filmstrip offset one retained owner and update the retained surface synchronously for every delivered sample; use geometry only for readback/diagnostics. Introduce a narrow retained `UIScrollView` adapter only if the current-session trace proves it is required. Preserve the separate seek-bar hit region, thumb mapping, endpoint clamping, VoiceOver adjustable action and zero document/order/Undo/save/composition work per sample. Require synchronous p95 and max `<= 4.167 ms`, visible p95/max `<= 8.333 ms`, no long presentation gaps/stalls and real iPad motion before calling this fixed.

  **2. Clip Edit text contrast against the touch-widget surface.** Source inspection confirms the failure path: `ClipReorderTouchpadView` paints the whole mode with `editorInterfaceSettings.palette.touchWidgetBase`, while `ClipEditSubtitleViewport` renders each subtitle row with `editorInterfaceSettings.palette.primaryText`. The bundled catalog has an exact collision in `desert-sun-split`: `surface.touchWidget == #3B2A23` and `ink.primary == #3B2A23`. The resulting subtitle text is literally the same color as its background. The existing semantic `controlIslandPrimaryText` already resolves a contrasting light/dark ink for split control surfaces, but the Clip Edit subtitle viewport does not consume it; current palette tests cover control-island contrast but do not pin this Clip Edit text-on-touch-widget pair.

  **Theme repair.** Route primary Clip Edit subtitle text through the existing `controlIslandPrimaryText` semantic adapter, and use the corresponding `controlIslandMutedText` only for intentionally secondary labels. Extend the all-theme and custom-palette contrast proof to the actual `touchWidgetBase` surface (text minimum `4.5:1`, with disabled/muted states checked separately); do not hard-code white/black or alter selection/destructive semantic accents. Keep non-touch-widget text call sites unchanged unless the contrast audit proves they share the same surface. The `desert-sun-split` exact-equality case must be a regression fixture, and rendered checks must include split dark-lower, split light-lower, standard dark, standard light and custom themes.

  **3. Subtitle ellipsis confirmation.** The coordinator already passes the complete ordered subtitle array from `ClipEditSubtitlePreviewPolicy.textsByClipID` into each thumbnail descriptor; it does not `prefix(3)` or shorten the stored cue. The visible owner still applies `.lineLimit(1)` and `.truncationMode(.tail)` to every `Text` in `ClipEditSubtitleViewport`, so the source currently still produces an ellipsis. This confirms the existing `CE8D4S2K7V`/`SG8R4M2Q7V` “show all” decision has not been implemented at the presentation layer; the `test.md` requirement for complete multi-line cue text is an open gate, not proof of completion.

  **Subtitle repair after interview clarification.** Reuse the existing full ordered array, but do not keep the fixed-three-row/one-line presentation contract as the final behavior. Within one card, group consecutive subtitle content and render the complete natural multi-line text without an artificial gap between continuation rows; insert the shared `12 pt` semantic gap before the next subtitle group. Let the card's subtitle region grow to the required natural height within the available Clip Edit layout, and when the content would cross the bounded card area, scroll that card's internal vertical subtitle viewport so every line remains reachable. Never use an ellipsis, horizontal text scrolling, type shrinking or subtitle-data mutation. Apply the same policy to fixed and lifted cards, preserve vertical-versus-horizontal axis arbitration and the lower pan lane, and do not alter subtitle text, timing, order or the canonical projection cache. This clarification supersedes only the earlier fixed-three-row-at-a-time presentation wording in `CE8D4S2K7V`/`SG8R4M2Q7V`; their full-array, axis-lock and no-data-mutation requirements remain. Add focused assertions for a long cue with no ellipsis, consecutive-group adjacency, next-group spacing, natural card growth, bounded overflow scrolling, measured bounds, VoiceOver reachability and compact-height stability.

  **Owner allowlist and proof.** Later implementation starts with `ios/Taption/UI/Release/Features/ClipReorderMode/ClipReorderThumbnailProvider.swift`; palette-only routing may use the existing `ios/Taption/UX/Common/EditorChromePalette.swift` adapter, and contrast tests may extend `ios/TaptionTests/UX/EditorAccentThemePaletteTests.swift`/`EditorChromePaletteWhiteModeContrastTests.swift`. Reuse `ClipReorderModeCoordinatorTests`, `TrackpadSpecialTouchAreaViewTests`, `EditorInputCallbackVisibilityContractTests` and `NLEClipStripTimelineLayoutTests` without changing unrelated timeline, localization, persistence or ThemeKit data. Later evidence must separately report source inspection, focused tests, serialized build, Simulator rendering, physical iPad real-media seek-bar motion, all-theme text visibility and complete subtitle scrolling; a source/test pass cannot replace physical observation or matching current-session logs.
