# ACTION_ITEMS.md

## Operating Rules

- This file is the single source of truth for every remaining Taption action
  item. Do not keep a separate live NLE queue, Whisper queue, roadmap queue, or
  handoff-only queue outside this file.
- Completed work and proof summaries move to
  `docs/planning_queue/complete_action_item.md`.
- Rejected experiments and false proof methods move to
  `docs/planning_queue/waste_action_item.md`.
- `docs/nle_engine/*`, `docs/speech_stt/*`, release notes, validation evidence,
  and Jammini handoffs are reference/proof ledgers only. If a future task still
  needs action, copy the action here and keep the other document non-live.
- UI / UX changes are allowed only when the owner explicitly requested them.
- UI / UX baselines may change when the owner explicitly requests a new
  direction; preserve unrelated behavior outside that requested scope.
- Broad simulator/full regression runs are owner-requested only. Default
  validation is focused test/build/log proof for the touched owner path.
- Connected iPad proof is preferred when the owner reports an iPad-only runtime,
  touch, playback, or STT symptom.

## Current Context

- canonical branch: `main`
- project: `ios/taption.xcodeproj`
- scheme: `Taption`
- bundle id: `com.taption.app`
- latest local checkpoint: `01.00.63 (120)`
- latest TestFlight result: build `120`, `VALID` / `INTERNAL_ONLY`, delivery UUID
  `11eede48-f022-43b7-83f5-6949bc34aa99`
- current release candidate: `01.00.63 (120)` archived/exported/uploaded;
  TestFlight build `120` is the latest delivery proof.
- latest connected-iPad install/launch proof: app `01.00.59 (116)` installed
  and launched on iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`; app-container
  logs copied to
  `ios/Reports/Automation/20260706-075947-ipad-build116-install-launch-*`.
- latest connected-iPad NLE playback proof is
  `ios/Reports/NLEValidationMatrix/current-head-final-nle-playback-proof-20260702T152900Z-build108/`
  plus strict real-device proof gate
  `current-head-final-nle-real-device-proof-20260702T152900Z-build108-cpu66`.
  Latest connected-iPad visual proof is
  `ios/Reports/BetaDeviceTest/current-head-nle-visual-proof-20260702T153100Z-build108/`.
  Latest connected-iPad AV1 route/cancel proof is
  `ios/Reports/NLEValidationMatrix/current-head-av1-route-proof-20260702T153300Z-build108/`.
- latest release tag: `v01.00.19`
- current product direction: paid-upfront first public release, no ads in the
  public paid product, on-device Recognition included as a paid value pillar.
- current implementation priority: playback/NLE speed, visible UI breakage
  guards, Recognition quality/lifecycle proof, paid-release cleanup.
- 현재 AV1 release path는 direct original-AV1 editor playback이 아니라 AV1
  detection -> HEVC compatibility transcode -> native AVPlayer editing이다.

## Live Action Item Order

- remaining live action item count: `15`
- current active order: `1 / 15`
- current active item: `nle-render-engine-restructure-retained-surfaces`
- Detailed completed proof context for the live queue moved to
  `docs/planning_queue/complete_action_item.md`; current executable evidence
  remains under `docs/validation_evidence/` and `ios/Reports/`.
- Current blockers by item (0-based blocker index; maps to the order list
  below by `index + 1`):
  0. NLE render engine restructure: owner-approved full teardown; live audit
     now accounts this item as safely blocked. Slice-0 local prerequisites now
     landed: screenshot diff harness/parity scripts, AutomationLogger hot-path
     retained-handle hardening, vDSP waveform extraction, retained-engine
     analyzer profile, fullscreen scrub seek coalescing, and the actual
     simulator screenshot parity capture, `timeline_drag_preview_updated`
     payload/sink guard, launch-resolved flag freeze, and C1xx cache-lane
     freeze. Slice-0 local gates are now closed except for the device-conditional
     diagnostics drain follow-up if slice-1 proof still shows diagnostic I/O
     pressure; go/no-go is the slice-1 retained-surface/device proof (120Hz
     playhead at zoom>1 with flag-on CPU <= flag-off).
     Dex/CPD proof-boundary note: the `489fd31d6` scrub seek cadence change is
     only an AVPlayer preview/seek-cadence fix, not retained-surface render
     engine proof. Do not close slice-1 on 120Hz scrub feel or display-fps
     samples unless the retained playhead/surface flag-on path, CPU p95, and
     frame-drop gates are measured separately from seek cadence.
  1. Touch latency: physical two-finger slice UITouch proof is still required;
     internal replay remains separate. Physical UITouch evidence is now
     scheduled to be captured during the render-engine gesture slice. The live
     audit now requires the comprehensive physical two-finger slice row to carry
     `touch_event_source=ui_touch` before this item can be accepted, preventing
     replay/synthetic rows from closing the physical UITouch gate.
  2. Project open time-to-interactive and tap feedback: immediate project-row
     pressed feedback is now implemented as a local/install slice; project open
     must still stop blocking first interaction on synchronous project/SRT/
     reference parsing. Keep this separate from Photos album restore
     correctness and launch-path proof.
  3. iPad keyboard stuck dismissal: a focus-reacquisition source fix is pushed,
     but affected-workflow real-device logs and closure proof are still required.
  4. Restore external keyboard input regression: previously shipped hardware
     keyboard shortcuts/text edit routes must be reproduced and restored before
     the new hardware-keyboard inline no-layout-lift UX is layered on top.
  5. Hardware-keyboard inline subtitle edit mode: when an external keyboard is
     connected, edit mode must enter the yellow/cursor subtitle edit state
     without presenting software-keyboard layout lift.
  6. Manual VAD menu: VAD now stays idle on load, the bottom-menu `VAD` popup
     can start explicit detection, Auto Caption runs VAD preflight when needed,
     and the popup can deep-link to the existing advanced VAD settings.
  7. Manual VAD-linked cut boundaries: existing media-load cut candidate
     background scan stays provisional, and manual VAD now also triggers a
     provisional cut-candidate scan/merge foundation. Current runtime
     candidates persist through local project save and autosave env, while
     precise cut-boundary detection, ruler edit handles, magnetic snapping, and
     Whisper edge forcing remain open.
  8. Recognition model lifecycle: Medium manifest-accepted install/relaunch
     proof and VAD accuracy acceptance are still open; Dex may choose an
     acceptable Medium replacement by quality/capacity constraints if the
     current route remains unavailable.
  9. App Store closeout: tracked TestFlight VALID probe summaries are accepted
     when ignored local logs are absent, but account-side App Store Text,
     metadata, privacy, screenshots, review notes, and paid pricing are
     owner/account decisions and remain unverified.
  10. NLE compatibility: local Taption package/FCPXML compatibility gates pass;
      owner approved attempting LumaFusion/VLLO native-format work despite
      missing public docs, connected-device multiclip touch proof remains open,
      and commercial cut-edit clip-length affordance needs staged proof.
  11. iPhone support: Release target expansion to iPhone is owner-approved now;
      low-end phone connected-device performance proof is still required before
      public release confidence.
  12. High-tier STT1/STT2/VAD: split-source audit false-fails are fixed; owner
      approved public/default exposure once internal proof passes.
  13. RNNoise: owner approved proceeding from prototype/source review; connected/
      low-end performance and artifact evidence remain required proof surfaces.
  14. Commercial NLE editing UX adoption: several clean-room interaction
      candidates have landed, but connected-device drag/trim/ripple behavior
      proof and the remaining staged clip-operation gates are still open.
      Handoff wording such as "all 7 candidates done" means source slices landed
      only; it must not move this item to complete until candidate-specific
      connected-iPad UX proof is recorded.
- order:
  1. `nle-render-engine-restructure-retained-surfaces`
  2. `touch-latency-procreate-class-input-pipeline`
  3. `project-open-time-to-interactive-and-browser-tap-feedback`
  4. `ipad-keyboard-spurious-popup-stuck-dismissal`
  5. `restore-external-keyboard-input-regression`
  6. `hardware-keyboard-inline-subtitle-edit-mode`
  7. `manual-vad-menu-and-explicit-speech-region-detection`
  8. `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`
  9. `recognition-model-lifecycle-hardening`
  10. `app-store-closeout`
  11. `nle-project-compatibility-and-multiclip-editing`
  12. `ipad-portrait-refinement-and-iphone-support`
  13. `high-tier-stt1-stt2-vad-ensemble`
  14. `rnnoise-audio-noise-reduction`
  15. `commercial-nle-editing-ux-adoption`

## Execution Grouping / Agent Distribution

- Manager rule (`2026-07-07 KST`): Dex is the final integration owner for all
  live items. 보조 개발 채팅1, 보조 개발 채팅2, 보조 개발 채팅3, and 크PD may
  work in parallel only on bounded, non-overlapping scopes. Jammini/Antigravity
  is out of scope because tokens are unavailable; do not ask any agent to find
  or use Jammini/Antigravity.
- Agent output is advisory until Dex reviews it. Dex must classify each handoff
  as adopted, adopted-with-modifications, deferred, or rejected before merging
  it into main, docs, tests, or proof ledgers.
- CPD realtime handoff health (`cpd-realtime-handoff-health-and-timeout-routing`)
  is an agent-ops action, not an app feature. Dex must run `cpd_delegate.sh
  --status` before CPD work and `--probe` when CPD responsiveness is in
  question. If a CPD request returns no `DEX_REVIEW_READY` handoff, returns
  `aborted_streaming` / `tool_use`, creates an empty handoff, or stalls on a
  broad task after the agreed wait window, Dex must mark that slice stalled and
  redistribute it to 보조1/보조2/보조3 or shrink it to a single-file CPD
  question. Do not cut broad CPD reviews at the two-minute mark; wait at least
  five minutes, or until the wrapper finishes, unless the task is blocking a
  release-critical action that must be rerouted. The physical handoff file under
  `docs/agent_communication/sentinel/handoffs/*.md` remains the source of truth;
  live chat/runtime JSON is only supporting evidence.
- CPD health proof requires at least two sample tasks showing status/probe,
  bounded delegate request, handoff file creation, timeout/stall fallback when
  applicable, and Dex classification. Current probe anchor:
  `docs/agent_communication/sentinel/handoffs/20260706T164900Z-cpd-cpd-handoff-probe.md`
  completed successfully in about 23 seconds, proving the route is alive while
  leaving broad-review timeout behavior as the open reliability work.
- CPD review anchor
  `docs/agent_communication/sentinel/handoffs/20260706T165109Z-cpd-docs-agent_communication-scripts-cpd_delegate.sh.md`
  confirms that `cpd_delegate.sh` is synchronous request/capture/write, has no
  built-in timeout/watchdog, and should be treated as point-in-time
  `--status`/`--probe` health only. Dex must define timeout from outside the
  wrapper for broad tasks; absent handoff file or missing leading
  `DEX_REVIEW_READY` means no-response/stalled, not a valid advisory result.
- CPD reference review anchor
  `docs/agent_communication/sentinel/handoffs/20260706T171227Z-cpd-capcut-opencut-public-repo-applicability-review-.md`
  is adopted-with-modifications as a clean-room reference only. It does not add
  a new live item and does not authorize importing code/scripts, reverse
  engineering CapCut/JianYing project formats, or claiming compatibility with
  proprietary/undocumented formats. Group D project-open / Photos reopen has no
  applicable external-repo candidate from this review; keep that work on Taption
  internal logs and app code. Usable concepts are limited to Group C audio/
  subtitle auxiliary heuristics, Group E timeline source/target invariants, and
  validation harness cautions.
- Group completion requires Dex final review, focused tests, generic iOS build,
  connected-iPad proof when the item is device-gated, main commit/push, and
  iPad install/download before moving any live work to
  `complete_action_item.md`.
- Current execution groups:
  - Group A, performance spine + touch latency:
    `nle-render-engine-restructure-retained-surfaces` and
    `touch-latency-procreate-class-input-pipeline`.
    Dex owns retained-engine/input implementation and connected-device proof;
    보조1 audits UIKit/coalesced/predicted touch and source parity; 보조2 owns
    snapshot/FrameInput/test matrix lanes; 보조3 owns connected-iPad
    touch-to-photon and 120Hz proof checklists; 크PD owns heavy read-only
    architecture, publish/fan-out, and false-confidence review.
  - Group B, keyboard/focus:
    `ipad-keyboard-spurious-popup-stuck-dismissal`,
    `restore-external-keyboard-input-regression`, and
    `hardware-keyboard-inline-subtitle-edit-mode`. Restore shipped external
    keyboard routes first, then layer inline hardware-keyboard edit behavior,
    then prove software-keyboard hide/stability regressions. Device proof must
    include real external keyboard and no-hardware control runs.
  - Group C, VAD/cut/silence:
    `manual-vad-menu-and-explicit-speech-region-detection` and
    `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`, including
    the VAD-menu video cut-boundary option and silence-overwrite bypass
    follow-up. Keep audio VAD, visual cut-boundary authority, ruler handles,
    magnetic snapping, and STT edge alignment as distinct proof surfaces.
    Clean-room external reference, if used: subtitle-gap silence / duplicate
    take collapse heuristics may inform an audio/subtitle auxiliary lane only;
    they must not replace visual cut-boundary authority.
  - Group D, project-open:
    `project-open-time-to-interactive-and-browser-tap-feedback`. Album-backed
    Photos reopen video restore was closed on `2026-07-07` by direct owner
    device confirmation ("이제 된다" / A안 강행); see `complete_action_item.md`.
    Keep the stale-identifier restore/fallback regression tests green when
    touching project open, and keep treating direct Photos picker success as
    only a control.
  - Group E, NLE multiclip editing + playback clip operations:
    `nle-project-compatibility-and-multiclip-editing`, including staged clip
    length affordance, playhead slice action menu, upward-handle clip split, and
    main playback scissors cut at current playhead. Visual affordances remain
    dependent on retained/input proof where noted; model-side split tests can
    proceed independently. Clean-room external reference, if used: track ->
    segment -> material and source/target timerange shapes may cross-check
    Taption timeline snapshot invariants only; proprietary CapCut/JianYing
    format compatibility remains out of scope.
  - Group F, editor layout/interaction:
    double-tap selected-subtitle centering before edit focus and edit-mode video
    player resize pushing main playback controls, plus
    `settings-modal-generous-unified-tab-size`. Keep these as
    layout/navigation work with no model mutation; coordinate with Group B when
    keyboard lift geometry is touched.
- Independent tracks are not part of the first parallel fan-out unless Dex
  explicitly opens them: `recognition-model-lifecycle-hardening`,
  `app-store-closeout`, `ipad-portrait-refinement-and-iphone-support`,
  `high-tier-stt1-stt2-vad-ensemble`, and `rnnoise-audio-noise-reduction`.

## Connected-iPad Validation Harness Addendum

- Cross-cutting validation item (`connected-ipad-taption-uitests-validation-
  harness`): when a connected iPad is detected, the validation loop for any
  device-gated group must include the Taption UI test app / `TaptionUITests` /
  XCUITest harness when that harness can exercise the relevant path. If no iPad
  is connected, record `skipped_no_connected_ipad`; do not silently substitute
  simulator UITest proof for connected-iPad behavior proof.
- XCUITest can cover fixture setup, project open flows, screenshot/log capture,
  taps, simple drags, and scripted UI state checks. It does not replace manual
  physical multi-touch, real external keyboard, owner feel checks, or
  touch-to-photon performance proof when those are the acceptance gates.
- Suggested owner split: Dex owns harness/script gating and report fields;
  보조1 audits scheme/script coverage; 보조2 adds skip/fail-closed analyzer or
  script tests; 보조3 maintains connected-iPad UI test proof checklists; 크PD
  reviews false-confidence and device-proof boundaries. Release proof remains
  separate from behavior proof.

## P0. UI / Editor Interaction Follow-ups

- This is the Group F follow-up bucket. It does not change the live-count gate
  until Dex opens a specific slice as the active implementation target.
- `double-tap-edit-centers-selected-subtitle-before-focus`: when a subtitle is
  selected and the owner double-taps to edit, center that selected subtitle in
  the editor/timeline before focus acquisition so the edit cursor appears in
  the expected place. Keep model state unchanged except for the normal edit
  entry/focus path.
- `edit-mode-video-player-resize-pushes-main-playback-controls`: when the
  edit-mode video player is resized, push the main playback controls/layout
  predictably instead of overlapping or leaving controls in an awkward position.
  Coordinate with keyboard-lift geometry if touched.

## 대표님 확인 필요 / Owner Decision Queue

- These are not delegated implementation tasks. Keep them blocked until the
  owner/account/legal decision is explicit, then route the resulting
  implementation/proof back into the live item above.
- `owner-account-app-store-closeout`: create/verify App Store Connect app
  version text, metadata, privacy answers, screenshots, review notes, and paid
  pricing tier from the actual account UI.
- Resolved owner decisions recorded on `2026-07-06`:
  retained engine release/Metal/dense-aggregation decisions stay in the live
  implementation item; Dex may choose an acceptable Medium replacement by
  quality/capacity constraints; LumaFusion/VLLO native-format implementation
  attempts are approved despite missing public docs; iPhone target expansion is
  approved now; high-tier STT2/STT+VAD public/default exposure is approved after
  internal proof; RNNoise may proceed from prototype/source review. These are no
  longer blocked as owner-decision items, but their live proof gates still apply.

## P0. Complete NLE / Playback Speed

### `nle-render-engine-restructure-retained-surfaces`

- **Owner escalation (`2026-07-07 KST`) — TOP PRIORITY, full structural
  overhaul program.** The owner reconfirmed this as the single highest
  priority ("이거 전체 구조를 갈아 엎는 걸 최우선") and broadened it from the
  render engine alone into a **two-lane structural overhaul**, to be
  **executed by 크피디(KPD)** (owner is asking Dex to delegate this lane to
  KPD, not keep KPD as file-scoped reviewer for it):
  - **Lane A — retained render engine (this item's existing body).** Complete
    the `TimelineSnapshot` + single `TimelineRenderClock` + retained CALayer
    surfaces per the slice plan below. Already behind the dark flag
    `AISS_NLE_RENDER_SPINE`.
  - **Lane B — `ContentViewModel` decomposition (strangler-fig).** The
    monolith is 33 extension files / ~27,185 lines / 83 `@Published` (audit
    #3). Do NOT big-bang it. Carve ONE domain store at a time (e.g. export,
    markers, undo/history — the quiet extensions) behind clear seams, leaving
    the legacy VM reads intact until each store is proven. **Never touch the
    extensions Dex is live in now** (`ContentViewModel+MediaOpen`,
    `+Waveform`, `+WhisperProgressiveRecognition`, `+NLEMulticlip`) until
    those in-flight lanes land and a coordination window opens.
  - **Non-overlap execution mechanism (mandatory while Dex is active):**
    (1) work in an **isolated git worktree** so Dex's uncommitted tree is
    never clobbered; (2) land **additively behind dark flags** — legacy
    immediate-mode + legacy VM reads stay alive, so there is no destructive
    overwrite; the real rip-out (deleting the legacy render path / swapping VM
    reads) happens only in a **coordinated cutover window** after device proof
    AND after Dex's in-flight lanes (Group C VAD cut boundary, Group E staged
    trim, Group D Photos, Whisper edge) have landed; (3) **file-lane scoping**
    — Lane A touches render-engine files only (`TimelineRenderClock`,
    `TimelineTrackHostView`, `TimelineSnapshot`, `TimelineViewportCanvas`,
    `SubtitleFrameTrackView`, `TimelineRulerView`, `WaveformPanelView`); the
    one shared file `VideoTimelinePanels.swift` gets a single flag-branch line
    only. Post a `KPD_LANE_CLAIM` packet declaring the exact file lane before
    starting each slice so Dex can steer clear.
  - Sequencing: **Lane A first** (biggest perf win, near-zero Dex overlap),
    Lane B incrementally after / alongside from quiet extensions. This
    supersedes the older "크PD = file-scoped review only" distribution hint
    below for this program: for this overhaul KPD is the executor.
  - **KPD progress (`2026-07-07`):** Lane A **slice-1 landed** in the isolated
    worktree lane branch **`kpd/nle-overhaul-lane-a`** (commit `df76b8d61`),
    NOT yet on `main`. First slice is Dex's re-designated **WaveformPanelView
    retained tile preflight** (old Option A discarded as stale). Adds
    `WaveformRetainedTilePolicy` (launch flag `AISS_WAVEFORM_RETAINED_TILES`,
    default off / dark) + `WaveformRetainedTileView` (signature-keyed CGImage
    on a CALayer, reused when the tile key is unchanged) wired flag-gated into
    `WaveformPanelView`; legacy `DetailedWaveformView` Canvas stays shipped.
    Preflight scope = baseline + bars; speech bands + clip highlights next.
    6 policy tests + full worktree build green. **Incident:** a first attempt
    in the main working tree was wiped when release `01.00.64 build 121`
    (`bf81a1a87`) cut a clean checkout mid-slice — confirming main is NOT
    quiescent (dozens of active codex worktrees). KPD now works only in the
    isolated worktree per the sanctioned protocol; merge to `main` is a
    coordinated cutover after device proof.
  - **KPD slice-2 landed (`2026-07-07`, commit `5ec456494`, pushed
    `origin/kpd/nle-overhaul-lane-a`):** retained waveform tile brought to
    visual parity with the legacy Canvas — per-bar clip colors
    (base/selected/playhead), speech-overlay bands, audio-region placement
    (waveformRect); clip ranges fold into the tile content hash. Dex verdict
    수정채택/진행 승인; constraints honored (worktree-only, retained-tile
    files + policy tests + WaveformPanelView flag-on parity wiring only,
    dark/additive, no merge/deletion/default-on/cutover). 9 policy+parity
    tests + worktree build green.
  - **KPD slice-3 landed (`2026-07-07`, commit `f62b1248b`, pushed
    `origin/kpd/nle-overhaul-lane-a`):** ruler retained tile
    (`TimelineRulerRetainedTilePolicy`, flag `AISS_RULER_RETAINED_TILES`
    default off) — ticks + timestamp labels bake into a CGImage on a CALayer,
    reused while the tile spec + pixel size are unchanged; flag-gated in
    `TimelineRulerView`, legacy Canvas+Text shipped, marker pins stay SwiftUI
    overlays. 13 policy/parity/spec tests + worktree build green (freed disk;
    a stale DerivedData 100%-full failure was environment-only, code
    compiled). The two clean immediate-mode surfaces (waveform, ruler) are
    now retained-tile-convertible behind dark flags. **Remaining surfaces are
    higher-risk and NOT low-effort:** mini-map (global canvas) is medium;
    the subtitle-track pooled-CALayer scene is the "LAST / highest parity
    risk" slice (needs behavioral geometry tests + owner-approved
    source-literal test rewrites) — do it at higher reasoning effort with
    device proof, not rushed. Cutover stays gated on Dex spine + Group
    C/D/E landing + device proof.
  - **KPD subtitle-track scene started (`2026-07-07`, pushed
    `origin/kpd/nle-overhaul-lane-a`):** owner directed "go big on the
    subtitle track" at raised effort. Deep pipeline investigation done;
    slice-4 seam (`SubtitleTrackRetainedScenePolicy`, flag
    `AISS_SUBTITLE_TRACK_RETAINED_SCENE`, `af46d78b3`) + **slice-4a static
    chrome** (`eaf7a4a2f`) landed: the already-baked static fill + static
    text composited-surface CGImages host on pooled CALayers
    (`SubtitleTrackRetainedSurfaceSceneView`), consumed verbatim (TextKit
    untouched → CJK parity); per-block/tile vector fallback + all dynamic
    layers (highlight bus, dynamic fill, chrome, handles) stay legacy.
    Dark/additive. Remaining sub-slices: highlight-as-single-mutation, then
    drag/handles, then vector/tile-fallback conversion + cache/analyzer-gate
    teardown at cutover. Device parity/CPU proof (flag-on) required before
    any default-on.
  - **Parity gate REVISED (`2026-07-07`, Dex adopted Option I):**
    byte-identical pixel parity retired (structurally unachievable for
    retained CALayer vs SwiftUI Canvas; diffs imperceptible, mean
    0.04/255). New perceptual gate: `different_pixel_ratio <= 1.0%`,
    `mean_absolute_channel_delta <= 0.10/255`, diff mask limited to
    waveform/ruler/text-edge AA; FAIL on position/baseline/clipping/
    large-fallback/CJK-glyph shifts. Lane `4710455f9` accepted (subtitle
    frame-align reverted, waveform pixel-align kept, byte-identical
    patching stopped). **Two prerequisite gates before ANY dynamic
    sub-slice: (1) CPU/render p95 proof unblock (automation logs too big
    for CoreDevice copy — needs session-scoped copy or log rotate); (2)
    CJK-fixture subtitle parity.** Retained surfaces continue only if
    flag-on CPU p95 <= flag-off; no CPU win => waveform/ruler retained
    defer/abandon candidates.
  - **⛔ OUTCOME / VERDICT (`2026-07-07`, owner-approved abandon):** the
    retained-tile approach is **FALSIFIED on device evidence** and abandoned.
    Connected-iPad proof: flag-on CPU p95 **93.9 → 97.8 (WORSE)** — the
    retained CALayer tiles (`{calayer:16,swiftui:16}`) run alongside the
    unconverted SwiftUI, adding overhead without removing the real cost;
    parity also failed structurally on CJK (8.9%) and large-segment (7.2%).
    Key learning: the static fill/text surfaces were ALREADY signature-keyed
    pre-baked CGImages (already cheap); the real CPU headline is the per-
    tick/scroll re-evaluation of the giant reactive SwiftUI body + fan-out +
    C1xx signature building (audit #1–4). **Redirect:** the overhaul's CPU
    win must come from stopping the reactive-body re-eval (snapshot/render-
    clock spine isolation — Dex's active `retained-spine-*` area) and cutting
    per-eval C1xx cost, NOT from retaining the already-cached rasterization.
    The waveform/ruler/subtitle-static retained slices stay DARK on lane
    `kpd/nle-overhaul-lane-a` as a preserved negative-result artifact (not
    merged, not default-on). KPD awaits a non-conflicting lane (the real
    target overlaps Dex's active spine zone).
  - **Living dev doc:**
    `docs/nle_engine/NLE_RETAINED_SURFACE_OVERHAUL_LANE_A_CHECKPOINT_20260707.md`
    — retained-tile design pattern, slice ledger, non-overlap protocol,
    remaining surfaces, proof/cutover gates. Any agent picking up the lane
    reads this first. **Top of that doc now carries the abandon verdict.**

- Owner request (`2026-07-06 KST`): the app still stutters after the C-series
  checkpoints and the slice 1-6 leaf-isolation work. The owner explicitly
  approved a full render-architecture teardown ("구조를 갈아 엎어서라도") with
  the target: Final Cut Pro / LumaFusion-class responsiveness — fast on
  low-end iPads, locked 120Hz on ProMotion devices. The owner also explicitly
  requested (a) an enforceable wrapper/helper-minimization directive against
  AI-coding layer accretion, and (b) concrete hardware-utilization work. For
  THIS item only, the owner grant covers the normally protected timeline
  files (`TimelineViewportCanvas.swift`, `TimelineViewportState.swift`,
  `SubtitleFrameTrackView.swift`, trackpad surfaces, segment visuals); pixel
  parity is still mandatory (no visible UI/UX change without a separate
  owner request).
- Symptom: whole-screen jank during playback, pan/pinch, and global-canvas
  drag on hardware where heavier NLE apps are smooth.
- Clean-room external architecture reference (`2026-07-07`): CPD's OpenCut
  v0.3.0 render-architecture deep dive supports the existing retained-spine
  direction: a plain playback/render clock outside the reactive store,
  wall-clock anchored extrapolation, frame-grid snapping, direct playhead node
  mutation, and immutable scene graph rebuilds only on edits. This is direction
  validation only. The proposed page-jump auto-scroll alternative would be a
  visible follow-playhead UX change and remains deferred until the owner
  explicitly approves that behavior; it must not be folded into the retained
  spine as an invisible optimization.
- Root-cause audit (verified at current HEAD, `2026-07-06` multi-agent audit;
  anchor on symbols, not line numbers — the files churn):
  1. Zero retained/GPU surfaces. Every timeline surface (waveform, ruler,
     clip boxes, mini-map, segment chrome, static-text tiles) is an
     immediate-mode SwiftUI `Canvas` CPU-rasterized on the main thread with
     `rendersAsynchronously: false`; the only CALayer in the app is the
     `AVPlayerLayer`. Scrolling is `.offset(x:)` re-layout — a NEW body
     evaluation and tree diff per visual change, not a layer transform. This
     is the structural reason 120Hz is unreachable: the per-frame unit of
     work is "rebuild, diff, re-rasterize a view tree" where an NLE's is
     "update a transform".
  2. Three unsynchronized CADisplayLinks (two `TimelinePlaybackRenderClock`
     instances — waveform panel + subtitle track — plus
     `TimelineDragPreviewClock` during drags), each publishing `@Published`
     per device-pixel of motion, each re-evaluating its entire
     `GeometryReader`/content pipeline (the subtitle track closure is a
     ~1,500-line layout/cache/text pass), twice per frame, unsynchronized.
     `TimelinePlaybackRenderClockPublishPolicy` caps high zoom at 24Hz — a
     workaround for CPU-bound drawing, not a fix.
  3. Fan-out: `playTimePublisher` has 7 live subscribers; a fresh
     `Task { @MainActor }` is allocated per observer tick
     (`ContentViewModel+MediaOpen`); gesture ticks publish through
     `TimelineInteractionStateStore` whose reader fences wrap essentially
     the whole editor in `AnyView`-erased closures; `ContentViewModel` is an
     81-`@Published` monolith.
  4. The C1xx accretion pyramid: ~19 cache/policy/owner types and ~287
     unique c1XX identifiers sit on the hot path; many burn CPU building
     signature structs/dictionaries per body evaluation just to CHECK their
     cache. The subtitle track alone owns 9 `@StateObject` caches plus the
     C110/C111 shadow bus, dense-primitive reducer, c137 hit-test overlay,
     and a 4-layer `TimelineFrameXCoordinateCache` stack that materializes a
     `(0...totalFrames)` coordinate array.
  5. Main-thread diagnostics tax: `AutomationLogger` synchronously allocates
     an `ISO8601DateFormatter` per call and does open/seek/write/close file
     I/O per event on the calling thread across ~5 diagnostic streams with
     40-70-field dictionaries; per-tick diagnostic structs/strings are built
     even when nothing is logged.
  6. Hardware idle: zero Metal, zero Accelerate/vDSP anywhere (waveform
     extraction is a scalar Int16 walk; `DeviceResourceManager` degrades low
     tier to 48pts/stride-4 purely to mask that cost); no `drawingGroup`;
     async-canvas flags default off; `CAFrameRateRange(minimum: 30, ...)`
     invites ProMotion demotion.
- Target end-state (the three-domain engine; backend-agnostic seam):
  1. `TimelineSnapshot`: immutable, versioned document/geometry model built
     OFF-MAIN only on edits (documentVersion bump from existing mutation
     funcs — no undo/command-queue rework). Replaces the per-eval signature
     economy: caches become unnecessary when geometry is rebuilt only on
     documentVersion change. Memory O(segments), never O(frames).
  2. `TimelineRenderClock`: ONE CADisplayLink
     (`preferredFrameRateRange(minimum: 80, maximum: 120, preferred: 120)`
     on ProMotion; tier-capped strictly by `DeviceResourceManager` profile so
     120Hz proof devices are never capped) samples AVPlayer time READ-ONLY
     via `CMTimebase` on the item timebase plus latest gesture state, and
     emits a POD `FrameInput` (time, offset, scale, dragOverlay) — no
     Combine, no SwiftUI invalidation on the hot path. The source-FPS
     AVPlayer periodic observer stays EXACTLY as-is for model bookkeeping
     (NLE_GOAL_PROTOCOL non-negotiable).
  3. Retained CALayer surfaces hosted in UIKit behind the EXISTING
     `TimelineViewportCanvas` ~30-param init facade (both call sites —
     waveform panel, subtitle track — stay untouched): scroll = container
     layer bounds/transform mutation inside a `CATransaction` with implicit
     animations disabled (CoreAnimation server-side); playhead = 1px
     transform-moved layer; waveform = background-rendered CGImage tile
     layers keyed in SOURCE space (existing invariant), NSCache byte-cost
     limit + memory-warning flush; ruler = tile strips + pre-baked
     digit/timestamp bitmap table; subtitle track = pooled CALayers reusing
     the EXISTING TextKit raster path verbatim for pixel parity (no SDF/glyph
     atlas — open-vocabulary CJK); selection/highlight = single layer
     mutation (obsoletes the C110/C111 bus).
  4. Metal is a phase-3 backend upgrade behind the same (Snapshot,
     FrameInput) seam — one `CAMetalLayer` per panel, `CAMetalDisplayLink`,
     instanced segment quads in persistent `MTLBuffer`s, waveform zoom-bucket
     texture pyramid, TextKit-sourced tile atlas — pursued ONLY if the
     CALayer end-state misses the ratcheted CPU budget on-device. The
     measured bottleneck today is CPU, not GPU; whole-strip Metal is the
     longest two-parallel-paths bridge and never gates any deletion.
- Slice plan (each behind a launch-resolved flag, device-gated, legacy path +
  its caches + their unit tests + their analyzer gate requirements deleted
  together in the slice AFTER two consecutive device passes — never
  wholesale, never while the rollback flag still points at a cache-dependent
  SwiftUI path):
  0. Pre-engine prerequisites (remaining live work only; completed slice-0
     support pieces moved to `complete_action_item.md`):
     - If device proof still shows diagnostic I/O pressure, finish the broader
       `InteractionDiagnosticsLogger` ring-buffer / utility-QoS drain follow-up
       without changing automation log schema.
  1. Spine proving slice (go/no-go for the whole program):
     `TimelineSnapshot` builder + single `TimelineRenderClock` + FrameInput
     mailbox driving ONLY a new playhead CALayer behind a flag; legacy
     clocks untouched. Device proof: 120Hz playhead motion at zoom>1
     (currently capped 24Hz by C112/C148 policy) with flag-on CPU <=
     flag-off on the connected-iPad text-visible probe. Delete the playhead
     detachment watchdog in the following slice (playhead X and viewport
     offset derive from the same snapshot in the same CATransaction —
     desync becomes impossible by construction).
     CPD proof-boundary follow-up (`2026-07-07`): the retained playhead proof
     wrapper now plans/runs paired flag-off and flag-on device probes by
     default and compares their device analyzer summaries. The flag-on
     candidate fails closed if its CPU p95 exceeds the flag-off baseline; Dex
     follow-up (`2026-07-07`) split the perceived-delay analyzer profiles so
     the flag-off baseline uses the baseline-safe `legacy-c1xx-v1` profile and
     the flag-on candidate alone must satisfy `retained-engine-v1` layer/frame
     evidence.
     Dex/KPD source slice (`3510fc9f2` + `5f8fd1cbc`, `2026-07-07`):
     retained-spine clock/host instrumentation landed as source/test proof
     only. The slice adds `timeline_render_clock_health`, retained host
     snapshot attribution, a non-finite layer-position guard, deterministic
     late-tick test coverage, and host teardown consumer clearing;
     `TimelineRenderSpineTests` passes 10/10 and generic build-for-testing
     passes. This does **not** close slice-1 until the connected-iPad paired
     flag-off/flag-on 120Hz + CPU/frame-drop gate passes.
     Dex proof-wrapper hardening (`2026-07-07`): the first connected-iPad
     paired proof attempt reached flag-off `beta_device_test_completed`, but
     CoreDevice automation-log copy failed before flag-on/comparison. A retry
     showed flag-off latest JSONL could be produced even when `devicectl`
     exited nonzero, and also exposed that candidate-only observer/CPU gates
     were being applied to the legacy flag-off baseline. The wrapper now uses
     stable/retry JSONL copy, accepts only readable non-empty JSONL fallback,
     and separates baseline device gates from candidate retained-engine
     gates. This is still wrapper/readiness proof only; a fresh full paired
     flag-off/flag-on run is required before slice-1 go/no-go.
  2. Waveform CGImage tile layers (source-space keys; delete
     `WaveformColumnRenderCache` FNV fingerprint + `.id()` Canvas teardown
     path after proof).
  3. Ruler tile strips + digit/timestamp pre-render table (delete
     `TimelineRulerRenderDataCache` dual live/retained paths + two static
     LRUs after proof).
  4. Mini-map layers (baseline is post-C163 batched paths; this slice also
     owns deleting the fresh C149 `SubtitleGlobalCanvasSnapshotGeometryCacheOwner`).
  5. Subtitle track pooled CALayer scene LAST (it owns the measured 77.4%
     text-visible headline but is highest parity risk). Sub-slices: static
     chrome -> highlight-as-single-mutation -> drag/handles. Prerequisites
     in the same PR chain: behavioral geometry tests on the scene builder;
     owner-approved rewrite of source-literal tests (e.g.
     `NLEClipStripTimelineLayoutTests` pins cache source text); engine
     analyzer profile replacing the c103/c104/c115/c116/c119/c122-c125/
     c132/c137 gate requirements. Then delete: the 9 `@StateObject` caches,
     C110/C111 shadow bus, dense-primitive reducer, c137 overlay, the
     4-layer FrameXCoordinateCache stack (both instantiation sites incl.
     trackpad), and the 4 near-duplicate DiamondHandleView copies.
     - Fullscreen dense-subtitle aggregation (`2026-07-06` owner intake):
       when fullscreen timeline navigation/scrub is slow and subtitle
       segments are too dense to inspect individually, do NOT draw every
       segment as a full detail object. Add a paint-only aggregate strip pass
       that coalesces adjacent visible subtitle spans into merged rect/layer
       runs while preserving active/hover/edit-target segments as detail
       layers. Desktop source-app parity anchor:
       `/Users/u_mo_c/Downloads/ai_subtitle_studio/ui/timeline/paint_passes.py`
       `build_aggregate_vector_subtitle_paint_plan(...)` plus
       `/Users/u_mo_c/Downloads/ai_subtitle_studio/ui/timeline/timeline_paint.py`
       `_draw_vector_subtitle_strips(...)`; roughcut paint also has
       `coalesce_roughcut_paint_markers(...)`. Acceptance: the dense mode is
       visual-only, never mutates subtitle model rows, never hides the active
       or hovered segment, and has a focused planner test plus fullscreen
       device proof comparing aggregate-on vs aggregate-off navigation cost.
       Owner distribution hint: Dex owner = retained subtitle-track scene
       implementation/proof; 보조1 = desktop parity audit; 보조2 = scene
       builder/test plan; 보조3 = fullscreen device-proof checklist; 크PD =
       file-scoped review of aggregate threshold and model-mutation boundary;
       device proof = connected iPad fullscreen scrub/navigation; release
       proof = none until the retained subtitle-track slice passes twice.
       Root-cause/fix path to record in the implementation brief: treat the
       observed drag/touch delay as touch-to-photon delay until proven
       otherwise, with the leading hypothesis that fullscreen dense timelines
       force too much post-touch work: every gesture tick can fan out through
       SwiftUI/Canvas re-evaluation, multiple render clocks, per-visible
       subtitle detail drawing, cache-signature checks, and non-snapshot
       hit-testing. The fix is NOT a gesture-only patch: (a) measure
       touch-down/move -> first visual-change with os_signpost/CADisplayLink
       timestamps; (b) choose dense mode from visible pixel density
       (`pps`, zoom, visible segment count, min segment width) and route
       non-active segments to aggregate rect/layer runs; (c) keep active,
       hovered, selected, edited, and handle-target segments on the detail
       path; (d) drive fullscreen drag through the single
       `TimelineRenderClock` / `FrameInput` mailbox and retained layer
       transforms; (e) move hit-testing to sorted `TimelineSnapshot` arrays
       with binary search; (f) prove aggregate-on lowers fullscreen
       scrub/navigation CPU and touch-to-photon p95 without changing visual
       parity outside intentionally aggregated dense spans.
       CPD review additions (`20260706T135054Z-cpd`, accepted with
       modifications): before starting aggregation, promote the
       touch-down/move -> first visual-change os_signpost/CADisplayLink
       measurement to a go/no-go gate so dense detail drawing is proven to be
       a material contributor rather than assuming it. Dense-mode switching
       must use hysteresis/debounce so `pps`/zoom/visible-count thresholds do
       not thrash between aggregate/detail during scrub. Aggregate spans must
       remain paint-only: tap/drag/hit-test still resolves to the correct
       individual segment from `TimelineSnapshot`, selected/edited segments
       promote to detail without a visible pop, and VoiceOver/accessibility
       elements for individual segments are preserved. Device proof must fix
       the same clip, gesture path, cache state, and device tier for
       aggregate-on/off comparison before claiming the UI policy improved
       fullscreen drag/touch response.
     - Commercial clip-length staged affordance dependency (`2026-07-06` owner
       intake, CPD reviewed): do not add a separate SwiftUI `@State` color
       machine to timeline surfaces before the retained highlight/handle layer
       and slice 6a input mailbox land. The visual implementation for NLE clip
       length editing must route inactive gray -> arrow-tapped armed state ->
       dragging/editing state as paint-only retained-layer mutations, with no
       clip-length model mutation until drag commit. Treat this as dependent on
       subtitle-track sub-slice 5 (`highlight-as-single-mutation` and
       `drag/handles`) plus slice 6a touch-to-photon proof; if any prototype
       lands earlier, it must sit behind a launch-resolved flag with a deletion
       manifest.
  6. Input pipeline:
     - Slice 6a input fast-path (`2026-07-06` owner intake, may land before
       subtitle-track slice 5): treat the reported slow touch reaction as a
       touch-to-photon problem, not a gesture-recognizer-only bug. Use only
       public UIKit input APIs: direct `UITouch` / `UIEvent` callbacks on the
       host view, `coalescedTouches(for:)` for catch-up samples, and
       `predictedTouches(for:)` for lead samples. Do not pursue private raw
       touch APIs. First add an os_signpost/CADisplayLink measurement gate for
       hardware touch timestamp -> first retained-layer visual change. Then
       route playhead drag, viewport offset, and drag preview visual feedback
       through the single `TimelineRenderClock` / `FrameInput` mailbox into
       retained CALayer transforms, bypassing SwiftUI `@Published` / `.offset`
       relayout for the preview path. Keep model commits, undo/history, and
       final subtitle mutations debounced behind the immediate visual ack.
       `TimelineDragPreviewClock` deletion is allowed only after two
       consecutive connected-iPad fast-path passes.
     - Continue the broader input pipeline after 6a: GestureIntent sampled at
       vsync into FrameInput; recognizers on the host view; read-only
       binary-search hit-testing against sorted snapshot arrays; port
       `TimelineSubtitleSegmentTouchSelectionPolicy` /
       `SubtitleFrameTrackGestureManager` policy structs VERBATIM (their pure
       tests are the only automated coverage of proofed gesture areas).
       Capture touch-timestamp -> os_signpost touch-to-photon intervals here:
       this produces the physical two-finger UITouch evidence blocking live
       item `touch-latency-procreate-class-input-pipeline` (simulator drags are
       inadmissible per waste ledger).
     - Slice 6a acceptance: same connected iPad, same clip, same gesture path,
       same cache state, and same device tier must show fast-path on/off
       improvement for playhead drag and same-direction two-finger slice:
       lower touch-to-photon p95, physical `touch_event_source=ui_touch`
       evidence, no visual parity drift, no model mutation before commit, and
       no increase in SwiftUI publish/fan-out counters.
       Owner distribution hint: Dex owner = input fast-path implementation,
       deletion manifest, and connected-device proof; 보조1 = public UIKit
       touch API / coalesced-predicted sample audit; 보조2 = FrameInput mailbox
       and snapshot hit-test test plan; 보조3 = connected-iPad touch-to-photon
       proof checklist; 크PD = file-scoped review of touch publish path,
       model-mutation boundary, and `TimelineDragPreviewClock` deletion gate;
       device proof = connected iPad; release proof = none until two device
       passes.
  7. Fan-out teardown, one publisher per PR, in fan-out order, each deletion
     preceded by measured publish-count-zero device evidence
     (`swiftui_playback_publish_budget` counters): playTimePublisher's 7
     subscribers -> 0; interaction-store fences narrowed; AnyView removal
     from the widget host; `PlaybackSessionModel` (~10 props) split out of
     the 81-`@Published` monolith. Removal with zero counts — not
     coalescing that measures skipped_count=0 (anti-C102/C103 lesson).
  8. Closeout: ratchet `TEXT_VISIBLE_CPU_P95_MAX` 80 -> 40 only after two
     consecutive passing device runs on the new subtitle-track path
     (separate owner-approved scripts-only PR); decide Metal phase-3 by
     measured budget; delete remaining bridge flags.
- Wrapper/helper minimization directive (owner-mandated, binding for all
  engine work and all future hot-path changes):
  1. A new type (cache/policy/owner/wrapper/helper) may be added on the
     render hot path ONLY with a deletion-manifest entry naming the existing
     layers it replaces; manifest approval by Dex, no mechanical ratio.
  2. Zero per-frame heap allocation on the render hot path (no per-tick
     Task/dictionary/string/array construction), enforced by an
     XCTMemoryMetric zero-growth test per surface.
  3. Diagnostics are compiled off the hot path: os_signpost + POD ring
     buffer; verbose paths DEBUG-only; no diagnostic struct/string built
     unless its sink is enabled.
  4. No `AnyView` on hot paths; no new `@Published`/`@StateObject` cache on
     timeline surfaces (grep CI gate).
  5. Legacy path deleted in the slice immediately following its device
     proof — parallel old/new paths may not coexist past one slice.
  6. Existing source-literal tests are grandfathered per-area: each is
     removed only in the same PR that lands its behavioral replacement,
     with owner approval.
- Hardware utilization checklist (fold into the slices above):
  - CoreAnimation server-side scroll (bounds/transform mutation, batched
    CATransaction, implicit animations disabled) instead of `.offset`
    re-layout.
  - ProMotion pacing: `preferredFrameRateRange(min 80, max 120, preferred
    120)`; remove min-30 ranges that invite demotion; idle-pause the link
    (keep emitting display-fps evidence during probe windows so
    `--min-display-fps 119` still passes).
  - `CMTimebase` read-only sampling for inter-frame playhead interpolation.
  - Accelerate/vDSP for waveform peaks; consider vImage for tile scaling.
  - Background TextKit rasterization into NSCache (byte-cost limits +
    memory-warning flush); pre-baked digit/timestamp bitmaps for ruler.
  - Coalesced + predicted touches on all timeline gestures; vsync-aligned
    input application.
  - os_signpost intervals + MetricKit for touch-to-photon and frame-time
    evidence; true-vsync frame_time from CADisplayLink timestamps.
  - `DeviceResourceManager` tier -> quality profile (tile resolution,
    waveform density, fps cap) — caps keyed strictly off tier; low-end
    gets fewer pixels, never a different architecture.
  - AVPlayerLayer stays the video path; MediaCodecRouteOwner seam untouched.
- Dex owner: entire item (implementation, device proof, deletions).
- Dex 확인: slice-1 go/no-go device proof before any teardown; each surface
  deletion after two consecutive device passes; gate-profile fork approval.
- Jammini owner: none (support-slice reviews only, on request).
- Jammini 승인 필요: none.
- 병렬 목표: slice-0 items are parallelizable (logger, vDSP, harness,
  profiles); surfaces migrate strictly in the listed order afterward.
- Owner files (initial): `ios/Taption/UX/Release/TimelineInteractionState.swift`,
  `ios/Taption/UI/Release/TimelineViewportCanvas.swift`,
  `ios/Taption/UX/Release/TimelineViewportState.swift`,
  `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`,
  `ios/Taption/UI/Release/WaveformPanelView.swift`,
  `ios/Taption/UI/Release/DetailedWaveformView.swift`,
  `ios/Taption/UI/Release/TimelineRulerView.swift`,
  `ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift`,
  `ios/Taption/Core/Common/Diagnostics/AutomationLogger.swift`,
  `ios/Taption/Core/Release/Media/AudioWaveformExtractor.swift`,
  new `ios/Taption/UX/Release/TimelineSnapshot.swift`,
  new `ios/Taption/UX/Release/TimelineRenderClock.swift`,
  new `ios/Taption/UI/Release/TimelineTrackHostView.swift`,
  `ios/Scripts/*` analyzer gate profiles.

### `touch-latency-procreate-class-input-pipeline`

- Symptom: touch response feels slow during editing.
- Current evidence:
  1. `20260705T062754Z-touch-two-finger-replay-postpush` connected-iPad
     XCUITest internal replay passed with analyzer `failures: []`; replay counts
     were mode `2`, visual `2`, request `1`, drag summary `1`, model commit
     `1`, and replay source `6`. This remains a replay anchor only, not
     physical proof.
  2. `20260705-153310-touch-physical-two-finger-postpush-check` physical gate
     copied fresh app-container logs and intentionally failed the physical
     requirement: mode/visual/request/drag-summary/model-commit physical counts
     all remained `0`, while replay counts stayed present. Keep this item open
     until a real manual production observation or XCTest body emits non-replay
     UITouch evidence.
  3. `2026-07-05 KST` continuation check on `main` commit `48fc2d98e` installed
     and launched the current build on connected iPad
     `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`, collected fresh app-container
     automation/input logs under
     `ios/Reports/Automation/20260705-210752-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E*`,
     and reran the live gate audit with current host and device-lock status.
     Device lock was OK (`passcodeRequired=false`, `unlockedSinceBoot=true`);
     the item remains blocked only by host Automation Mode
     `host_automation_mode_on_demand_timeout` and the still-missing physical
     same-direction two-finger UITouch slice proof.
  4. `2026-07-06 KST` latest speed/keyboard/waveform context: completed
      C-series NLE response, waveform/cache, launch-path, subtitle-generation,
      global-canvas, and touch-harness hardening slices through C163 have moved
      to `docs/planning_queue/complete_action_item.md`. The live touch item
      remains open only because current-session physical same-direction
      two-finger UITouch slice proof is still missing.
  5. Completed C162/C164-C170 source, simulator, build, install, album restore,
     coalescing, and frame-timing instrumentation history has moved to
     `docs/planning_queue/complete_action_item.md`. It remains context only;
     the live blocker is still the current-session physical UITouch proof.
  6. `20260706-073711-ipad-physical-two-finger-slice-manual-build115-smoke`
      installed and launched app `01.00.58` build `115`, staged the
      `touch_keyboard_fixture`, and copied current app-container logs. Fixture
      readiness passed for session `A1BF752A-35B4-4467-8804-C466B2D5E6CE`; the
      trackpad surface was enabled
      (`touch_trackpad_surface_two_finger_slice_enabled_count=3`), but
      `touch_trackpad_sample_count=0`,
      `input_touch_trackpad_drag_summary_record_count=0`, and
      `touch_trackpad_physical_slice_missing_hint=surface_enabled_no_uitouch`
      kept the physical gate open. This supersedes the build `114` smoke as the
      latest readiness/enabled-surface proof, but it is not physical UITouch
      closure proof.
  7. `2026-07-07 KST` current main lock-state preflight captured
     `docs/validation_evidence/connected_ipad_device_lock_state_20260707.log`;
     `audit_live_action_item_gates.py` now auto-discovers this tracked evidence
     and removes the lock-state preflight blocker. This is not touch behavior
     proof; the current-session physical same-direction two-finger UITouch slice
     proof remains the live blocker.
- Remaining actions:
  1. Keep any future physical same-direction two-finger drag as a separate
     proof row if XCTest or manual production observation can emit real UITouch
     evidence with `touch_event_source=ui_touch`; do not merge it with the
     internal replay row.
  2. Rerun connected-iPad comprehensive proof with
     `--require-xcui-trackpad-two-finger-slice-proof` only after the physical body
     can emit current-session slice mode, visual, request, drag-summary, and
     model-commit evidence.
  3. For the manual route, use the runbook command with
     `INSTALL_AND_LAUNCH_FIRST=1`, `PREPARE_TOUCH_FIXTURE_FIRST=1`, and
     `FIXTURE_READY_TIMEOUT_SECONDS=30`, `MANUAL_PROOF_WAIT_SECONDS=90`, and
     `POST_MANUAL_GESTURE_SETTLE_SECONDS=2`, then perform the real
     same-direction two-finger slice only after the editor, timeline ruler, and
     Timeline Trackpad are visible.
  4. Keep touch widget, playhead, subtitle boundary handles, red slice handle,
     and global canvas movement as separate report rows so future regressions do
     not hide under one broad touch pass.
  5. Batch connected-iPad proof with the NLE UI proof pass when the waveform/clip
     unification, subtitle-slice conflict, and clip-delete routes are ready; keep
     detailed logs for precise debugging instead of treating install success as
     behavior proof.
  6. Evaluate remaining non-NLE-engine acceleration ideas that can produce a
     large speed jump before or alongside a full `100% NLE` architecture pass.
     Completed source/simulator/build/runtime slices through C170 are archived in
     `complete_action_item.md`; they are no longer live blockers. Use the fresh
     `interaction_frame_budget` / `swiftui_playback_publish_budget` fields
     before choosing retained CALayer/Metal-backed timeline surfaces, edit-time
     proxy frame snapshots for scrubbing, true layoutSubviews counting, or
     another primitive reduction. C117 sent/source, C114 hit-test-only
     primitive, C116/C119 text cache, C124 pruning, and C132 layout cache gates
     are no longer active blockers.
  7. For the waveform/VAD cache slice, keep the closure gate separate from
     physical UITouch closure: install the dirty source on device and capture a
     reload session whose app-container logs contain `cache_hit=true` with
     `cache_source` equal to `disk`, `memory`, `combined_disk`, or
     `combined_memory`. Treat installed-build `116` logs without these fields
     as device-inside state evidence only.
  8. Preserve the source-space / timeline-space invariant for NLE cache work:
     source-media waveform/VAD disk caches may feed timeline rendering and
     Recognition preflight, but timeline edits such as clip trim/move/delete
     must not write edited ranges back into source-space disk cache entries.
  9. After freeing iPad staging space, install current HEAD and run the same
     media twice or relaunch/reopen to prove current-source runtime reuse with
     `waveform_speech_region_loaded cache_hit=true cache_source=disk` and, for
     the combined reader, `nle_multisource_waveform_vad_combined_load_completed`
     with `cache_source=combined_disk` / `speech_region_cache_source=combined_disk`.
  10. Coordinate with render-engine slice 6a input fast-path for the commercial
      app-grade response target: physical UITouch collection alone does not
      close this item unless the same connected-iPad run also proves immediate
      retained-layer visual feedback for playhead drag / two-finger slice,
      consumes coalesced and predicted touch samples in the visual preview
      path, keeps model commits debounced behind the preview, and improves
      touch-to-photon p95 without raising SwiftUI publish/fan-out counters.
- Owner files:
  - `ios/Taption/UI/Release/TimelineTrackpadView.swift`
  - `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadCompletionPolicy.swift`
  - `ios/Taption/UX/Release/TimelineViewportState.swift`
  - `ios/Taption/UX/Release/TimelineRenderClock.swift`
  - `ios/Taption/UX/Release/TimelineSnapshot.swift`
  - `ios/Taption/UI/Release/TimelineTrackHostView.swift`

### `project-open-time-to-interactive-and-browser-tap-feedback`

- Owner report (`2026-07-06` owner intake): loading a project feels too slow
  compared with commercial editing apps. Also, from the bottom `Project` menu,
  tapping a project row in the popup should immediately show that the row was
  pressed, for example with a background fill/pressed animation, before or while
  the project opens.
- Scope boundary:
  1. This item is project-open perceived speed and project-browser tactile
     feedback. Album-backed project video restore correctness is a separate
     live item; do not close it from project-open timing or direct picker proof.
  2. This item is not a generic app-launch item and not a timeline render-engine
     item. Media player metadata, waveform, VAD, and cut-boundary work should
     stay deferred/asynchronous unless measurement proves they are on the open
     critical path.
- Current evidence / root hypotheses:
  1. `ContentViewModel+ProjectImports.loadAISSProject(from:)` runs as a
     main-actor synchronous path: project manifest read/parse, editable
     `final.srt` load, reference-track reads, SRT parsing, subtitle
     normalization, sidecar metadata application, frame quantization repair,
     auto-repair, recent-project recording, and optional Photos restore routing
     are all chained before the user sees the loaded editor state.
  2. `ContentView.projectBrowserSheet` dismisses the project browser and calls
     `openRecentProject(entry)` in the same tap closure, so synchronous project
     load work can collide with sheet dismissal animation and make the tap feel
     ignored or frozen.
  3. `RecentProjectStore.resolvedAccess(for:)` resolves bookmarks
     synchronously, and autosave restore helpers can decode large backup/env
     payloads during open. Media-session autosave routes should avoid decoding
     the same backup twice.
  4. `ProjectBrowserView` and `HomeRecentProjectsView` now have shared
     pressed-state row paint and stable project-browser row identifiers. The
     remaining UX proof is connected-iPad visual/timing evidence, not source
     implementation.
  5. Local project-open timing instrumentation now emits the analyzer-required
     project row touch-down, browser dismissal, shell interactive, first
     subtitle paint, media attach, waveform defer, and open-complete events
     under one `project_open_trace_id`. This is source/focused-test proof only;
     the live item still needs real connected-iPad timing logs and progressive
     loading work.
  6. The first progressive source slices now defer file-backed project media
     attach until after shell/subtitle-paint timing markers and run recent AISS
     project manifest / editable SRT / reference-track loading through a
     background `projectOpenLoadTask` before applying the already-loaded result
     on the main actor. This is source/focused-test proof only; it does not
     close connected-iPad perceived latency.
  7. `2026-07-07` Dex wrapper slice: `run_project_open_timing_log_gate.sh`
     now collects connected-iPad app-container logs and runs
     `analyze_project_open_timing.py` with explicit threshold env vars. This
     prevents existence-only timing logs from being accepted as closure, but it
     does not provide the required large-project / Photos-backed device proof.
- Remaining actions:
  1. Use the new measurement gate to compare current vs progressive project open
     on at least one large subtitle/reference project and one Photos-backed
     project, with explicit `--max-*` thresholds for tap -> shell, tap -> first
     subtitle paint, media attach, waveform defer, and full open completion.
     - Wrapper command shape:
       `DEVICE_ID=<connected-ipad-id> MAX_BROWSER_DISMISS_START_MS=150
       MAX_TAP_TO_SHELL_MS=500 MAX_TAP_TO_FIRST_SUBTITLE_PAINT_MS=1000
       MAX_MEDIA_ATTACH_DURATION_MS=2000
       MAX_TAP_TO_PROJECT_OPEN_COMPLETE_MS=4000
       ios/Scripts/run_project_open_timing_log_gate.sh`. Threshold values are
       closure decisions and must be chosen explicitly for the proof run.
  2. Continue hardening the commercial-app-style progressive path only if the
     connected-iPad timing gate still shows tap-to-shell or first-paint misses:
     the next likely candidates are sidecar metadata, autosave backup restore,
     and bookmark/security-scope resolution. Do not claim this from source tests.
  3. Keep reference tracks, waveform/VAD/cut-boundary work, model warmups, and
     heavy autosave environment restore out of the initial time-to-interactive
     path unless the owner explicitly opens that surface. Remove duplicate
     autosave backup decodes and preserve security-scoped resource lifetime
     until the background parse/apply phase is done.
  4. If measurement shows the tap still appears ignored because the project
     browser dismiss/open transition immediately covers the pressed paint,
     adjust only the paint/transition proof path without delaying
     `onOpenProject` or mutating model state before the open request.
- Validation gate:
  1. Focused tests prove background project parsing / autosave restore produce
     the same subtitles, style settings, project metadata, NLE clips,
     cut-boundaries, and security-scope behavior as the current synchronous
     path.
  2. Performance proof compares current vs progressive project open on at least
     one large subtitle/reference project and one Photos-backed project:
     tap -> interactive shell, tap -> first subtitle paint, main-thread stall
     time, and full open completion must be logged separately.
  3. UI proof shows `ProjectBrowserView` row touch-down fills/animates the row,
     touch-up/release reverts or transitions to opening state, and the same
     works for `HomeRecentProjectsView`; VoiceOver labels and existing
     accessibility identifiers remain unchanged. The source/build/install slice
     is complete, but connected-iPad visual/feel proof is still required.
  4. Connected-iPad proof is required before closing because the owner reports
     perceived slowness/touch feedback on device. Simulator/source tests alone
     cannot close this item. Analyzer runs must use current app-emitted
     `project_open_trace_id` rows and explicit `--max-*` thresholds; existence-
     only synthetic logs are not proof.
- Suggested distribution:
  - Dex owner: measurement gate, progressive project-open implementation,
    focused tests, and connected-device proof.
  - 보조1: background parse/autosave single-decode test plan and parity matrix.
  - 보조2: project-open timing signpost/analyzer fields and device checklist.
  - 보조3: connected-iPad project browser/home recent-row pressed-state visual
    QA and proof checklist.
  - 크PD: file-scoped review of main-thread parsing boundary,
    security-scoped-resource lifetime, background-to-main state apply boundary,
    and row pressed-style no-model-mutation boundary.
  - device proof: required on connected iPad.
  - release proof: none until behavior proof is closed; no TestFlight task.
- Owner files:
  - `ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift`
  - `ios/Taption/Core/Common/Project/AISSProjectEditableTrackLoader.swift`
  - `ios/Taption/Core/Common/Project/AISSProjectReader.swift`
  - `ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift`
  - `ios/Taption/Core/Common/Project/RecentProjectStore.swift`
  - `ios/Taption/UI/Common/SharedEditorHomeViews.swift`
  - `ios/Taption/ContentView.swift`

### `ipad-keyboard-spurious-popup-stuck-dismissal`

- Owner request: a real iPad session showed the software keyboard suddenly
  popping up and then refusing to disappear; add a fix item based on current
  device logs.
- Current evidence:
  1. Standard iCloud lookup under `~/Library/Mobile Documents/**/TaptionLogs`
     found the TaptionLogs folder but no `TaptionLogs-*.txt` payload in this
     session, so the implementation pass must first collect the latest
     app-container/iCloud log from the affected iPad.
  2. Latest local device automation logs contain keyboard/text-focus diagnostic
     fields, but they are not enough to prove the specific stuck-keyboard
     incident without the owner-session log.
  3. Completed popup cleanup, focus reacquisition fixes, keyboard extractor
     improvements, focused tests, generic builds, and non-repro/current-session
     log collections have moved to `docs/planning_queue/complete_action_item.md`.
     They are source/build/log context only; they do not replace the missing
     affected owner-session stuck-keyboard workflow proof.
- Remaining actions:
  1. Capture the affected iPad's latest Taption log and narrow the event chain
     around `keyboard_visible`, `keyboard_height`,
     `keyboard_retention_active`, pending explicit keyboard hide, first
     responder registration, and `text_focus` phases.
  2. Re-run the owner-reported workflow on device and confirm whether any path
     still opens the keyboard without an explicit subtitle text edit request,
     including playback selection sync, timeline navigation, keyboard-retention
     responder, preserved focus acquisition, and subtitle editor transfer.
  3. If the behavior persists, fix the remaining dismissal path so outside tap,
     explicit keyboard hide, leaving edit mode, clip/timeline selection, popup
     presentation, and playback/navigation cancel pending focus acquisition,
     release keyboard retention, and resign any stale first responder.
  4. Keep intentional keyboard-preserving flows intact: owner-enabled text edit,
     LOCK/continuous subtitle editing, subtitle editor transfer, boundary drag
     preservation, and hardware-keyboard navigation must not regress.
  5. Capture connected-iPad proof that the keyboard does not reappear or remain
     stuck after the reported workflow, then move the item only if that proof is
     current-session and matches the affected owner path.
- Owner files:
  - `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`
  - `ios/Taption/UX/Release/EditorTextInputNavigationController.swift`
  - `ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift`
  - `ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift`
  - `ios/Taption/UI/Release/VideoTimelinePanels.swift`

### `restore-external-keyboard-input-regression`

- Owner report (`2026-07-06` owner intake, CPD reviewed): external keyboard
  input scenarios that used to work have vanished/regressed. This is a shipped
  behavior restoration item, not a new layout-lift UX feature.
- Scope boundary:
  1. Keep this separate from `hardware-keyboard-inline-subtitle-edit-mode`.
     Restore the previous external-keyboard input routes first, then layer the
     new no-software-keyboard-layout-lift behavior on top.
  2. Keep this separate from `ipad-keyboard-spurious-popup-stuck-dismissal`.
     The stuck-keyboard item tracks unwanted software-keyboard popup/dismissal;
     this item tracks keyboard shortcut/text-input routing and first-responder
     ownership.
- Current evidence / root hypotheses:
  1. Existing infrastructure is still present: `GlobalKeyboardShortcutView`,
     `KeyboardRetentionResponderView`, `EditorTextInputNavigationController`,
     and subtitle text input handlers remain wired into the editor surface.
  2. Unit tests can stay green while real keyboard input fails because the
     missing layer is likely first-responder acquisition, overlay host mounting,
     or editor-mode routing on the actual iPad responder chain.
  3. Render-spine work is default-off and likely not the default-path cause
     unless `AISS_NLE_RENDER_SPINE=1` was present in the affected session.
  4. Local diagnostic slice landed on `2026-07-06`: shortcut responder lifecycle,
     first-responder owner probe, editor-mode description, hardware-keyboard
     presence, and render-spine state are now logged. Focused responder route
     dispatch tests and generic iOS build passed, including a connected-iPad
     focused test run. This is not physical keyboard behavior proof.
  5. Additional route-dispatch coverage landed on `2026-07-07` for Space, F2,
     Ctrl+Delete, Tab, plain arrow movement/repeat, modifier-arrow boundary
     adjustment, and repeat stop/reset. Production routing is unchanged; real
     external-keyboard device proof remains the blocker.
  6. The keyboard focus extractor now exposes a route-by-route
     `external_keyboard_route_restore` matrix and a `--require-matrix-lane`
     gate. It no longer accepts one generic keyboard event as proof for the
     whole segment/timeline route set.
- Remaining actions:
  1. Reproduce on connected iPad with a real external keyboard and collect
     current-session iCloud/app-container logs using the new
     `input_keyboard_responder_lifecycle` and `input_first_responder_probe`
     fields. Distinguish first-responder starvation, host responder-chain loss,
     editor-mode resignation, keyboard-retention interception, and optional
     render-spine-enabled sessions.
  2. Restore segment/timeline mode routes: Space play/pause, F2 text edit,
     Ctrl+Delete selected delete, Left/Right frame step/repeat, Up/Down subtitle
     row movement/repeat, Shift+Left/Right start adjustment, Ctrl/Alt+Left/Right
     end adjustment, Tab boundary align, and Escape edit exit.
  3. Restore editor text mode routes: Shift+Enter newline, Enter commit,
     Up/Down subtitle-row transfer/repeat, and Left/Right cursor movement.
  4. Add a host/integration-level regression guard for overlay mounting if real
     device logs classify the fault as host/window/responder-chain loss. The
     current local guard covers responder decisions and route dispatch only.
  5. Cross-check the fix against hardware-inline and stuck-keyboard items so
     no new first-responder resign path breaks text input or keyboard retention.
- Validation gate:
  1. Connected-iPad proof with a real external keyboard covers every route in
     the segment/timeline and editor-text mode checklists; a single "keyboard
     works" result is not enough. Run the extractor with
     `--require-keyboard-focus-matrix --require-matrix-lane
     external_keyboard_route_restore` for the segment/timeline route proof.
  2. Logs must include `input_keyboard`, `text_focus`,
     `input_text_navigation_lifecycle`, editor-mode state, first-responder
     acquisition/release, and hardware-keyboard state fields sufficient to
     classify the root cause.
  3. Simulator Cmd-K can help local triage but cannot close the item without
     physical external-keyboard proof.
- Suggested distribution:
  - Dex owner: device repro, root-cause fix, responder-chain integration guard,
    and connected-device proof.
  - 보조1: route checklist/source audit for segment/timeline shortcut paths.
  - 보조2: editor text-mode first-responder and text navigation test plan.
  - 보조3: connected-iPad real external-keyboard proof checklist.
  - 크PD: read-only review of first-responder starvation, overlay mounting, and
    editor-mode resign candidates.
  - device proof: required with real external keyboard.
  - release proof: none until device behavior proof is closed.
- Owner files:
  - `ios/Taption/UI/Release/GlobalKeyboardShortcutView.swift`
  - `ios/Taption/UI/Release/KeyboardRetentionResponderView.swift`
  - `ios/Taption/UX/Release/EditorTextInputNavigationController.swift`
  - `ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift`
  - `ios/Taption/UI/Release/EditorCanvasView.swift`
  - `ios/Taption/UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`

### `hardware-keyboard-inline-subtitle-edit-mode`

- Owner request (`2026-07-06` owner intake): when an external hardware keyboard
  is connected, pressing edit mode must not bring up the software keyboard or
  its lifted/avoidance layout. Instead, the current editor surface should enter
  subtitle text edit state in place: the subtitle segment turns yellow and the
  edit cursor blinks, so hardware-keyboard typing can begin without the canvas
  jumping.
- Relationship to nearby keyboard item:
  1. This is not the same bug as
     `ipad-keyboard-spurious-popup-stuck-dismissal`, which tracks software
     keyboard pop-up/dismissal failures. This item is a hardware-keyboard UX
     route and should stay separate, while sharing owner files and proof logs.
  2. Keep the existing software-keyboard path unchanged when no external
     keyboard is connected.
- Current evidence / root hypotheses:
  1. `2026-07-07` source/policy slice landed: keyboard hide/finalize policy now
     accepts hardware-keyboard state, `EditorCanvasView` and keyboard handling
     pass `GCKeyboard.coalesced != nil`, and keyboard logs include
     `hardware_keyboard_present`. Focused policy tests cover zero/low-height
     collapse preservation and explicit-hide dismissal. This is source/local
     proof only, not real hardware-keyboard behavior proof.
  2. Edit entry flows through `beginSubtitleTextEditingCommon` -> deferred text
     focus -> `SubtitleMultilineTextInputView.becomeFirstResponder()`. For the
     requested blinking cursor and hardware typing, first responder should stay
     alive; the suppression target is software keyboard presentation and
     synthesized layout lift, not text focus itself.
  3. Layout lift can still be driven by `keyboardHeight` and synthetic
     `KeyboardNavigationOverlayPolicy.simulatedKeyboardHeight` preservation
     paths. Connected-iPad proof must show that the hardware-keyboard edit path
     keeps focused text ownership without applying a software-keyboard lift, and
     a no-hardware control run must show the existing lift path still works.
  4. The keyboard focus matrix classifier now rejects shortcut-responder-only
     first responder evidence for this lane. Inline no-lift proof must show a
     real text-edit owner or focused text commit, so a global shortcut responder
     cannot be mistaken for editable cursor/text ownership.
- Required behavior:
  1. With a real external keyboard connected, tapping edit mode enters the
     selected subtitle's yellow edit visual state and blinking cursor state on
     the current editor/canvas layout without software keyboard appearance,
     simulated keyboard height, or bottom safe-area/avoidance jump.
  2. Hardware keyboard typing, arrows/shortcut navigation, LOCK/continuous
     editing, subtitle editor transfer, and keyboard-retention navigation remain
     functional because first responder/text input is still active.
  3. Without an external keyboard, the existing software keyboard and avoidance
     layout behavior remains intact.
  4. Mid-session connect/disconnect must be handled: connecting a hardware
     keyboard suppresses software-keyboard lift for future edit entry, and
     disconnecting returns to the software-keyboard path.
  5. If the iPad assistant/shortcut bar still consumes space or looks like a
     software-keyboard remnant, evaluate clearing `inputAssistantItem` groups as
     a narrow follow-up; do not hide useful hardware-keyboard input state without
     visual proof.
- Validation gate:
  1. Connected iPad with a real Magic Keyboard or Bluetooth keyboard: edit entry
     shows yellow subtitle edit state plus blinking cursor, `keyboard_height`
     stays below the software-keyboard threshold or is not synthetically lifted,
     and no software keyboard/avoidance layout appears.
  2. Hardware keyboard disconnected control run: same edit entry still shows the
     software keyboard and expected layout lift, proving the touch-only path did
     not regress.
  3. Mid-session connect/disconnect proof covers edit entry after each state
     change and preserves text input/navigation.
  4. Logs must include hardware-keyboard state, `keyboard_frame`,
     `keyboard_height`, `keyboard_visible`, `text_focus`, and
     `input_text_navigation_lifecycle` phases; simulator Cmd-K can be a local
     approximation but cannot close the item without real-device hardware proof.
- Suggested distribution:
  - Dex owner: hardware-keyboard state gate, focus/lift policy patch, focused
    tests, and connected-device proof.
  - 보조1: `GCKeyboard` connect/disconnect and orientation-policy reuse audit.
  - 보조2: keyboard-height/simulated-lift policy test matrix.
  - 보조3: real-iPad external-keyboard visual/log proof checklist.
  - 크PD: read-only review of first-responder preserved / software-lift
    suppressed boundary and no-regression path for touch-only editing.
  - device proof: required with real external keyboard.
  - release proof: none until device behavior proof is closed.
- Owner files:
  - `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`
  - `ios/Taption/UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift`
  - `ios/Taption/UX/Release/EditorTextInputNavigationController.swift`
  - `ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift`
  - `ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift`
  - `ios/Taption/UX/Release/SubtitleEditModeCoordinator.swift`
  - `ios/Taption/Core/Common/Utilities/TaptionOrientationPolicy.swift`
  - `ios/Taption/UI/Release/VideoTimelinePanels.swift`

## P0. Recognition / Whisper / STT

### `manual-vad-menu-and-explicit-speech-region-detection`

- Owner request: remove automatic VAD when files are loaded, then add a `VAD`
  menu immediately to the right of `Auto Caption` so speech-region detection
  starts only after the user opens a detailed VAD settings popup and confirms.
- Current progress:
  1. Manual VAD source work is implemented locally: media open no longer starts
     speech-region detection automatically, the bottom-menu `VAD` popup starts
     explicit detection after confirmation, Auto Caption can run VAD preflight
     when needed, and runtime VAD speech ranges follow local NLE edits.
  2. Completed waveform/VAD progress-publish, visible partial-cache application,
     runtime-only export guards, and standalone VAD priority/publish
     optimization history has moved to
     `docs/planning_queue/complete_action_item.md`.
  3. Remaining blockers are connected-iPad visual proof only: prove no-auto-VAD
     on media open, prove the popup starts detection only after confirmation,
     and prove overlays stay synchronized after physical multiclip edits.
- Remaining actions:
  1. Capture connected-iPad visual proof that media open does not automatically
     run VAD and the bottom VAD popup starts detection only after confirmation.
  2. Capture connected-iPad visual proof that VAD overlays stay synchronized
     after physical multiclip trim/move/delete routes.
- Owner files:
  - `ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Waveform.swift`
  - `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift`
  - `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift`

### `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`

- Owner request: when the user runs `VAD`, also run desktop-style cut-boundary
  detection to find joined visual cuts precisely. Keep the existing background
  cut candidate scan as a provisional helper, persist confirmed/editable cut
  boundaries in the project, show them on the ruler with triangle handles, make
  them magnetic snap targets, and force nearby Whisper STT subtitle starts/ends
  to those cut frames.
- Current evidence:
  1. Taption already has `VideoCutBoundaryBackgroundDetector`,
     `TimelineCutBoundaryCandidateStore`, project metadata read support for
     `cut_boundaries` / `cut_boundary_provisional_boundaries`, and subtitle
     snapping candidates for `cut_exact` and `cut_detected`.
  2. Current local project/autosave save paths do not yet persist user-edited or
     newly detected cut boundaries as editable project state.
  3. Desktop reference semantics define a cut boundary as the transition from the
     previous frame into the boundary frame; the iPad implementation must keep
     exact fps/frame semantics to avoid one-frame drift.
  4. Completed manual-VAD provisional cut scan and cut-boundary persistence
     foundation history has moved to
     `docs/planning_queue/complete_action_item.md`. The live work starts at
     precise desktop-style detection, editable ruler UI, magnetic snapping,
     Whisper edge forcing, and connected-iPad visual proof.
  5. Desktop reference is a two-stage pioneer/follower path: scene/packet/
     visual scouts emit `refine_pending` provisional rows, candidate fusion
     clusters them, and strict visual verification owns promotion/rejection.
     Audio/VAD can support a boundary but must not authorize a hard cut without
     visual/scene confirmation.
  6. `2026-07-07` Dex/CPD no-overwrite guard: media-open low-resolution
     prescan now merges detected candidates into the existing store instead of
     replacing saved/project-loaded `cut_exact` candidates. This protects the
     persistence foundation only; precise desktop-style detection, ruler
     handles, STT edge forcing, and connected-iPad visual proof remain open.
  7. `2026-07-07` Dex STT publish slice: progressive Whisper generated-row
     starts/ends now snap to nearby exact cut boundaries before protected-row
     overlap filtering, with `cut_boundary_snapped_edge_count` counted only for
     published/generated rows. Focused source/runtime tests include a 59.94-fps
     frame semantics case and generic iOS build passes; detected/provisional cut
     policy, ruler handles, and connected-iPad visual proof remain open.
  8. `2026-07-07` Dex detector-authority slice: a pure
     `VideoCutBoundaryVerificationPolicy` now models the follower decision for
     provisional candidates as `refine_pending`, `confirmed`, or `rejected`
     with `camera_motion_veto`, `same_scene_veto`, `fade_veto`, and
     `insufficient_visual_delta` reasons. Focused synthetic tests cover a true
     hard cut at the first post-cut frame, 59.94-fps frame/time semantics,
     gradual/fade veto, camera-motion veto, same-scene low-delta veto,
     insufficient visual delta, and unsampled pending candidates.
     This is source/test readiness only; the manual VAD runtime still has to
     route provisional candidates through this policy before exact promotion.
  9. `2026-07-07` Dex runtime wiring slice: manual `VAD` cut-boundary completion
     now uses exact-frame follower samples from the detector result before
     merging candidates. Confirmed follower rows merge as `cut_exact`,
     `refine_pending` rows remain `cut_detected`, rejected rows are logged and
     dropped from the candidate store, and both manual `VAD` and background
     prescan logs now include frame-set preservation proof for existing exact
     candidates, not only count monotonicity. This remains source/focused-test
     proof; connected-iPad manual `VAD` logs still have to prove real candidate,
     confirmed, rejected, merge/no-overwrite, and source-fps behavior.
- Remaining actions:
  1. Keep media-open low-resolution prescan as provisional preview and use
     manual `VAD` follower verification logs as the runtime detector authority;
     continue hardening device proof and runtime fixtures so confirmed exact,
     rejected veto, refine-pending preview, and existing exact/user boundary
     preservation are proven by behavior, not only source/focused tests.
     - VAD-triggered desktop parity sub-slice (`2026-07-06` owner intake):
       when the user confirms `VAD`, run a video-frame pioneer -> follower
       cut-boundary pass, not an audio-only pass. The iPad scout may emit
       `refine_pending` provisional rows from bounded source-fps scene/visual
       analysis; the follower promotes only confirmed visual cuts to Taption's
       exact boundary model after gray adjacent/window rollback, color-average,
       dense-flow motion rejection, and same-scene/fade veto checks. Keep
       `timeline_frame` canonical and derive seconds as frame/fps from the real
       AVAsset source fps; do not fall back to 30 fps when source fps is known.
  2. Adapt the desktop cut-boundary algorithm for iPad with bounded source-fps
     scout/refine, low-resolution visual features, local `n-2...n+2` exact-frame
     verification, and camera-motion false-positive veto; treat audio/VAD only
     as supporting evidence, not authority over visual cuts.
  3. Extend the persistence foundation to ruler-created and user-dragged exact
     cut boundaries once the ruler UI exists; current runtime exact/detected
     candidates already persist through local project save, autosave, and recent
     autosave restore.
  4. Draw cut boundaries on the timeline ruler first: triangle handles above the
     ruler, drag-to-adjust, long-press empty ruler -> `Add Boundary`, and
     long-press existing handle -> delete.
  5. Feed cut boundaries into magnetic snapping for subtitle boundary edits,
     ruler/playhead navigation where applicable, and NLE clip/segment boundary
     operations; keep `cut_exact` stronger than playhead/subtitle/VAD and
     `cut_detected` above VAD.
  6. During Whisper/STT subtitle publishing or post-processing, if a generated
     subtitle start/end is within the existing subtitle snap threshold of a cut
     boundary, force that edge to the cut frame without rerunning recognition
     and without changing user-protected segments.
     - Local exact-cut slice landed for progressive Whisper generated rows only;
       keep device proof and detected/provisional boundary policy open.
- Validation gate:
  1. Focused planner/runtime tests prove `VAD` confirmation produces a
     provisional preview first, then follower-confirmed exact cut rows, without
     overwriting saved exact/user boundaries.
  2. Frame semantics proof confirms the boundary frame is the first post-cut
     frame and `timeline_sec == timeline_frame / source_fps`, including a
     non-30-fps clip such as 59.94 fps to block 2x drift.
  3. Visual robustness proof covers at least one true hard cut and one camera
     pan/zoom/fade clip where dense-flow or same-scene/fade veto prevents false
     positives.
  4. Connected-iPad proof shows one manual `VAD` run emitting candidate,
     confirmed, rejected, and merge/non-overwrite log rows, plus visible ruler
     readiness when the ruler slice lands.
- Suggested distribution:
  - Dex owner: iPad detector wiring, persistence merge, focused tests, and
    connected-device proof.
  - 보조1: desktop parity audit for pioneer/follower sources and frame
    semantics.
  - 보조2: Swift/AVAsset source-fps and exact-frame verification test plan.
  - 보조3: connected-iPad manual `VAD` + cut-boundary proof checklist.
  - 크PD: read-only final review of threshold authority, audio/VAD support-only
    boundary, and no-overwrite merge behavior.
  - device proof: required on connected iPad.
  - release proof: none until the behavior proof is closed; no TestFlight task.
- Owner files:
  - `ios/Taption/Core/Release/Media/VideoCutBoundaryBackgroundDetector.swift`
  - `ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Waveform.swift`
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`
  - `ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift`
  - `ios/Taption/Core/Common/Project/SubtitleAutosaveBackupStore.swift`
  - `ios/Taption/UI/Release/TimelineRulerView.swift`
  - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`

### `recognition-model-lifecycle-hardening`

- Owner decision (`2026-07-06`): if the current Medium route remains
  unavailable, Dex may choose an acceptable replacement Medium model by quality,
  capacity, license/commercial-use fit, and on-device resource constraints. Do
  not wait for a separate owner decision, but do not enable Medium without the
  manifest/checksum/download/relaunch proof below.
- Remaining actions:
  1. Run connected-iPad post-relaunch persistence proof for Medium after a clean,
     manifest-accepted install. Small and Large now have connected-iPad
     no-redownload proof, but the full Small/Medium/Large gate remains open until
     Medium is present. Medium must be fixed before release; if the current
     Medium model route keeps failing, Dex may connect an alternate acceptable
     Medium model instead, but keep the gate blocked until Taption-controlled
     manifest/checksum/download/relaunch proof exists for that exact model.
  2. Add accepted remote-download behavior before public release. Local partial-folder,
     checksum-mismatch repair, storage-pressure cleanup, and download-failure
     rollback are in place, but connected-iPad post-relaunch proof for
     Medium after a clean manifest-accepted download remains open.
  3. Implement accurate progressive Whisper publishing so reliable segments
     appear during Recognition without waiting for the full job to finish.
  4. Complete model metadata display follow-up for full detail surfaces. Version
     plus installed size now appears from cached install-info; checksum/source,
     install date, and local path category remain proof/detail fields until a
     dedicated expanded model-info surface is added. Keep update buttons visible
     only when a verified newer manifest version exists.
  5. Run the Medium regression audit against older working behavior, then attach
     connected-iPad proof for install, recognition, delete, and relaunch
     persistence before enabling public Medium download.
  6. Run the VAD-assisted Whisper accuracy benchmark on the same connected-iPad
     media with accepted reference transcript/timed rows, completed
     `disabled` / bounded `raw` / `overlap_merge` proof logs, WER/CER,
     timestamp drift, missed-speech, and coverage scoring. Keep the default path
     on the most accurate non-regressing result, not merely the fastest result.
  7. Capture a fresh connected-iPad accuracy-first live publishing proof. Stable
     rows may publish progressively, but unstable recognizing rows must stay out
     of the editable subtitle timeline until they are reliable.
- Medium unavailable improvement plan:
  1. Fix Medium availability before release. Keep Medium unavailable only until a
     Taption-controlled manifest entry is paired with actual connected-iPad
     post-relaunch no-redownload proof for the chosen or Dex-selected Medium model
     (`medium_multilingual` or an accepted replacement Medium route).
     Medium remains runtime-download unavailable. Keep Medium unavailable until a Taption-controlled manifest entry exists.
     That manifest entry must have checksum, byte-count, connected-iPad
     manifest-accepted download proof, and post-relaunch persistence proof for
     the exact chosen Medium route.
  2. Do not enable Medium by only flipping `isRuntimeDownloadSupported`; the
     runtime gate must require manifest/checksum/download proof and reject
     stale or partial local cache folders.
  3. Keep the implemented menu rejection copy/log field split covered:
     diagnostics now distinguish `runtime_download_supported=false`,
     `model_gate_reason`, `manifest_gate_reason`,
     `manifest_gate_original_reason`, `medium_manifest_missing`,
     `medium_manifest_entry_invalid`, and `medium_download_proof_missing`.
  4. Add focused tests and connected-iPad proof for Medium download rejection,
     manifest-accepted enablement, partial-download cleanup, storage-pressure
     rollback, and post-delete `extra_remaining_file_count=0`.
- Current connected-iPad proof refresh:
  1. `20260705T2320-medium-gate-current-head` ran the current opened iPad video
     with `SKIP_BUILD=1` and `run_stt_medium_manifest_gate_beta_plan.sh`; the
     analyzer passed the expected rejection gate with `failures=[]`,
     `medium_manifest_download_rejection_record_count=1`,
     `runtime_download_supported=false`, `manifest_gate_reason=medium_manifest_missing`,
     `model_gate_reason=medium_manifest_missing`, and `download_task_present=false`.
  2. `20260705T2320-medium-gate-current-head-relaunch` then ran
     `run_stt_model_lifecycle_relaunch_beta_plan.sh` with `SKIP_BUILD=1`;
     it restored `small_multilingual` and `large_multilingual` after hydrate,
     recorded `stt_model_lifecycle_post_relaunch_download_event_count=0`, and
     failed only because `medium_multilingual` remained missing. This confirms
     the current connected iPad is not stuck on a partial Medium install; Medium
     still needs manifest-accepted install proof before runtime download can be
     enabled.
- Mechanical release gate:
  - `STT_RELEASE_QUALITY_MATRIX.json` must keep
    `model_lifecycle_manifest_checksum_storage` failing until
    connected-iPad post-relaunch Small/Medium/Large persistence proof is
    attached.
  - `release_wording_local_ml_resource` now has Help/App Review wording evidence
    attached and should remain passing unless that copy regresses.
  - `audit_medium_model_enablement_gate.py --require-blocked` must pass until
    Medium has both connected-iPad manifest-accepted download proof and
    post-relaunch Small/Medium/Large no-redownload proof. After those proofs are
    attached, the same audit should be moved to `--require-accepted` before
    public release.
  - `audit_whisper_model_storage_surface.py --require-pass` must keep passing so
    model storage stays in user-visible app-owned Documents storage rather than
    silently drifting back to private Application Support-only storage.

## P1. Release-Adjacent Backlog

### `app-store-closeout`

- Final pass for App Store metadata, screenshots, privacy, support URL, review
  notes, open-source notices, and build-number bump.
- Any future build-number bump requires `cd ios && Scripts/validate_version.sh`.
- Remaining actions:
  1. Create or verify the App Store Connect app version text for `01.00.63`,
     then verify metadata, privacy answers, screenshots, review notes, and paid
     pricing tier from the actual account UI before release. Local source copy
     and TestFlight delivery are audited, but account-side fields are still not
     proven.
  2. Re-run version validation after any future build-number bump.

## P2. Post-Release Roadmap

- Deferred non-live candidate intake (`2026-07-07`): CPD proposed a clean-room
  SRT sidecar + original-video passthrough export path inspired only by the
  general "copy when no burn-in/re-encode is required" idea from public video
  tooling. Dex classification is deferred/non-live: useful as a future export
  performance candidate, but not part of the current 15-item live queue and not
  allowed to import external code/scripts. Promotion would need an owner request,
  AVAssetExportSession passthrough feasibility proof, codec/container fallback
  policy, and UX proof that users understand they are exporting sidecar SRT plus
  source video rather than a burned-in subtitle video.

### `nle-project-compatibility-and-multiclip-editing`

- Direction: keep Taption's NLE path moving toward a video-editing program, not
  only a single-video subtitle editor. Completed simulator/local multiclip edit,
  waveform/VAD, save/reopen, perceived-delay, and analyzer proof history has
  moved to `docs/planning_queue/complete_action_item.md`.
- Local Taption package round-trip fixture/reporting and FCPXML compatibility
  reporting now pass at
  `docs/validation_evidence/nle_project_compatibility_report_20260704.json`.
- 2026-07-05 KST source slice: the local NLE compatibility report now includes
  a `production_fcpxml_exporter_contract` section that watches the app's Swift
  `FinalCutProjectExport.makeXML` source and XCTest coverage for FCPXML 1.10,
  relative media references, caption anchoring, source timecode, UHD format, and
  exclude-video gap routing. This keeps the local report tied to the production
  exporter contract without claiming real Final Cut Pro import or connected-iPad
  multiclip touch proof.
- 2026-07-06 KST source slice: the local NLE compatibility report now includes
  `undocumented_project_format_gates` for LumaFusion `.lfpackage` and VLLO
  native project formats. Owner decision now approves attempting native-format
  implementation despite missing public docs, but compatibility must still be
  treated as unproven until Taption can validate against documented schema,
  vendor permission, or accepted user-owned export samples.
- 2026-07-07 KST source/test slice: `NLEClipTrimStagedInteractionPolicy`
  now models the owner-requested clip-length staged flow before visible UI
  wiring: inactive -> armed -> editing preview -> commit. Focused tests prove
  arm and preview phases do not emit a model-mutation commit, drag-end is the
  only phase that emits a clip-adjust commit delta, sub-frame drags cancel
  without commit, edge switching cancels, and frame delta math uses timeline
  frame counts rather than a 30-fps assumption. This slice was source/test
  readiness; the follow-up source slice below wires it into `VideoTimelinePanels`
  while connected-iPad UX proof remains separate.
- 2026-07-07 KST source slice: `VideoTimelinePanels` now adopts the staged trim
  policy for selected NLE clip trim handles. Tap arms the edge, drag-changed
  updates preview-only state and the yellow editing visual, and model mutation
  is routed only through drag-end commit. Existing leading-gap snap and normal
  `onAdjustClip` commit routes are preserved but no longer fire during
  `DragGesture.onChanged`. The handle keeps existing identifiers and adds an
  English accessibility value for inactive/armed/editing state. Connected-iPad
  visual/touch/accessibility proof is still required before closing the live
  staged affordance.
- 2026-07-07 KST connected-iPad focused proof: staged trim tap-to-arm XCUITest
  now passes on physical iPad after aligning the proof path with staged device
  media instead of host-local fixture paths. Evidence:
  `ios/Reports/BetaDeviceTest/nle-staged-trim-arm-proof-20260707T1415/`.
  Same-session logs show staged media NLE fixture creation and `clip_count=2`.
  This proves the handle can be tapped to reach `Armed` accessibility state; it
  does not yet close drag-to-yellow preview, drag-end commit, touch-to-photon
  feel, or retained-layer publish/fan-out proof.
- Remaining actions:
  1. Attempt LumaFusion `.lfpackage` and VLLO native project compatibility as a
     bounded feasibility lane despite missing public schema. Prefer official
     documentation, vendor permission, or accepted user-owned export samples when
     available; do not claim compatibility or synthesize private project bundles
     without real sample/schema evidence.
  2. Capture one batched connected-device touch proof for visible multiclip
     controls, unified waveform/clip movement, subtitle slice after clip
     gestures, and the video-player top-right `X` / clip-delete route before
     treating simulator UI proof as physical interaction closure. Preserve
     precise per-route logs for debugging.
  3. Add commercial cut-edit clip-length UX as a staged interaction gate, not a
     separate top-level item:
     - Scope: NLE clip length/trim affordance first. If subtitle-segment
       boundary length editing should share the same language, route that
       separately through `SubtitleBoundaryDragging` and the ruler/cut-boundary
       handle item instead of silently changing both owners in one patch.
     - Required state flow: inactive/unarmed trim affordance is gray and
       non-mutating; tapping the arrow arms that edge and gives a clear active
       state; dragging changes to the move/editing state using the existing
       yellow drag language; commit happens only on drag completion.
       - Source/test prerequisite landed: pure policy now locks this state
         contract, and `VideoTimelinePanels` uses it for preview-only drag
         updates plus commit-only drag end. Remaining closure is connected-iPad
         proof for the visual gray/armed/yellow states, accessibility state, and
         touch-to-photon behavior.
     - Implementation boundary: reuse/extend existing arrow and handle assets
       (`SegmentTimelineBlockView+Gestures`, `TimelineDiamondHandleView`,
       `SubtitleFrameTrackView`, `VideoTimelinePanels`) and centralize the
       state owner in the NLE/gesture policy path rather than scattering per-row
       color state. The armed state is paint-only and must not write undo,
       autosave, or clip model fields.
     - Palette note: gray and yellow match existing inactive/drag semantics.
       Purple for armed state is owner-requested but overlaps existing silence
       region language, so the implementation brief must either prove it is not
       ambiguous in the relevant surfaces or request an owner palette decision
       before final UI closeout.
     - Snap/cut-edit integration: drag commit should respect source-fps frame
       semantics, clip adjustment availability, merge/overwrite proposal
       routing, and future exact cut-boundary magnetic snapping. No second
       handle language should compete with the ruler triangle/cut-boundary
       handles.
     - Accessibility: color may not be the only signal. The armed/editing
       states need shape/handle change or equivalent non-color cue plus English
       VoiceOver/accessibility state without changing existing identifiers.
     - Validation gate: focused planner/state tests for inactive -> armed ->
       editing -> commit, proving armed does not mutate clip length; non-30-fps
       frame-semantics proof; connected-iPad visual proof of gray/armed/yellow
       states with touch-to-photon timing and no extra SwiftUI publish/fan-out;
       accessibility proof for color-independent state announcement.
     - Suggested distribution: Dex owner = staged trim semantics, retained-layer
       visual integration, tests, and device proof; 보조1 = NLE adjustment/merge
       state test matrix; 보조2 = frame semantics and cut-boundary snapping
       checklist; 보조3 = connected-iPad visual/accessibility proof checklist;
       크PD = read-only review of no-mutation armed state and retained-engine
       dependency; device proof = required; release proof = none until behavior
       proof is closed.

### `ipad-portrait-refinement-and-iphone-support`

- Owner decision (`2026-07-06`): include iPhone in the Release target now. This
  moves the item from owner-scope decision to implementation/proof, while
  low-end iPhone performance and layout validation remain required before public
  release confidence.
- shared frame assembly
- bottom safe-area / keyboard flow proof
- iPhone portrait reuse
- compact-width layout overflow audit
- low-memory iPhone Recognition/AVPlayer peak guard
- touch-target and 2D gesture arbitration proof
- Remaining actions:
  1. Change the Release target path to include iPhone, then capture low-end phone
     connected-device performance, memory, layout overflow, keyboard flow, and
     touch-target proof before treating the expanded target as release-ready.

### `high-tier-stt1-stt2-vad-ensemble`

- Product direction: add STT2 regional-specialized models and implement the
  higher-tier STT/VAD/RNNoise ensemble path. This is not discarded as
  post-release optional polish. Owner direction allows continuing toward
  public/default exposure after internal proof passes, but the machine-readable
  enablement evidence remains fail-closed until license, quality,
  connected-device performance, privacy/App Review, and final owner enablement
  are recorded in `docs/validation_evidence/whisper_ensemble_mode_proof.json`.
- Keep single-model Recognition as default until the internal ensemble proof
  passes.
- High-tier ensemble stays hidden/internal until connected-device
  memory/thermal/performance proof passes.
- 2026-07-05 KST source slice: added
  `docs/speech_stt/STT2_REGIONAL_MODEL_CATALOG.json` and a focused audit for
  Korean/German regional STT2 slots. The catalog is fail-closed now:
  downloads, release candidates, and public/default exposure remain `0` until
  license/commercial-use, checksum, byte size, model version, runtime,
  privacy/App Review wording, connected-device performance, quality-vs-default,
  and app-language-selection proof are all accepted.
- Remaining actions:
  1. Keep default Recognition on the single-model path until internal high-tier
     proof passes; do not flip `owner_enablement_decision_present` or expose
     high-tier STT2/STT+VAD until the final proof record and owner enablement
     entry exist in the validation evidence.
  2. Rerun the connected-device mitigation proof on the target build/media before
     enabling high-tier STT2/STT+VAD for users.
  3. Build a separate STT2 model list/download surface. STT2 must add
     regional/language-specialized models where they beat the multilingual
     default for the user's app language, and candidates must be
     commercial-use-safe only.
  4. Add app-language-aware STT2 selection planning: Korean UI should prefer a
     proven Korean-specialized model when its license, quality, and runtime
     proof beat the multilingual default; German should do the same for a
     German-specialized model; unsupported locales should fall back to the
     verified multilingual model.
  5. Keep STT2 model catalog entries fail-closed until license/commercial-use,
     model artifact checksum, byte size, version, runtime compatibility,
     privacy/App Review wording, and connected-device performance proof are all
     accepted.

### `rnnoise-audio-noise-reduction`

- Owner decision (`2026-07-06`): proceed from prototype/source review without a
  separate owner license/App Review approval blocker. Keep model artifact
  provenance, privacy wording, and low-end device behavior visible as proof
  surfaces before any release closeout.
- license check
- bridge/wrapper design
- AVAssetReader/Writer proof
- required ensemble integration
- release/premium surface decision
- Remaining actions:
  1. Replace the test-target prototype with a reviewed hidden/internal
     source/model wrapper after the prototype/source review reports acceptable
     implementation risk.
  2. Replace the prototype processor with reviewed RNNoise source/model
     processing and prove it preserves the existing shared-cache manifest
     contract with duration/sample drift bounds.
  3. Integrate RNNoise into the higher-tier ensemble path after the wrapper and
     processing proof are accepted; keep the user-visible route gated until
     prototype/source review, model artifact evidence, and performance proof
     pass.
  4. Add low-end iPad/iPhone CPU, memory, thermal, battery, Recognition latency,
     and playback/edit responsiveness proof before any user-visible UI.
  5. Add accepted model license proof before shipping. Model name/version/
     checksum/byte count, hidden/internal version-display/delete lifecycle proof,
     and App Review/privacy wording draft are pinned. The model tarball license
     review is now explicit and found no separate model license file, so legal /
     App Review must accept that surface or a replacement model artifact before
     release.

### `commercial-nle-editing-ux-adoption`

- Owner request (`2026-07-07 KST`): actively adopt UI/UX patterns that a
  video-editing app is expected to have, referencing commercial NLEs and
  OpenCut (MIT). This is an explicit owner UI/UX direction, so the normal
  "UI/UX only on owner request" rule is satisfied for this item. Clean-room
  only: reference the interaction pattern, never import external code
  (AGENTS.md external-source boundary).
- Current baseline (already implemented — do NOT re-build):
  - Boundary/VAD magnetic snapping + snap visual feedback
    (`SubtitleBoundarySnapping`, `SubtitleMagneticPauseLock`,
    `SubtitleBoundarySnapFeedback`).
  - Segment split/merge, selection move, long-press merge, slice gesture.
  - Multi-finger undo/redo, trackpad gesture policy, zoom state, scrub-seek
    coalescing.
  - Keyboard shortcuts (`GlobalKeyboardShortcutView`, `KeyboardConfig`),
    hardware-keyboard inline edit (separate live item).
- Reference candidates (gaps vs commercial NLE / OpenCut v0.3.0, clean-room):
  1. **[LANDED — owner "후보 1,2 승인. 실행", commit `cc47305db`]** Drag edge auto-scroll: while dragging a segment/clip/boundary near a viewport
     edge, auto-scroll the timeline at a rate scaling with edge proximity
     (OpenCut `use-edge-auto-scroll.ts`: edgeThreshold≈100px, rAF loop,
     clean-room reference only). Implemented as
     `TimelineDragEdgeAutoScrollPolicy` (pure velocity policy) +
     `TimelineDragEdgeAutoScrollClock` (CADisplayLink driver, same
     begin/end-scoped lifecycle as `TimelineDragPreviewClock`) +
     `TimelineViewportState.nudgeContentOffset` + a
     `TimelineDragEdgeAutoScrollModifier` wired into
     `SubtitleFrameTrackView`. Source of truth is the gesture manager's
     already-published drag target frame (boundary/segment-move/
     selection-move), not raw touch pixels, so the translation-based drag
     contracts are untouched. Proof: isolated build OK,
     `TimelineDragEdgeAutoScrollPolicyTests` (4) +
     regression suite (97 tests across viewport/snap policies) pass.
     Connected-iPad physical drag confirmation not yet done.
  2. **[LANDED — owner "후보 1,2 승인. 실행", commit `cc47305db`]** Standing snap indicator: a full-height vertical guide line drawn at the active
     snap target during a drag (OpenCut `snap-indicator.tsx` +
     `use-snap-indicator-position`, clean-room reference only). We already
     held the feedback state for the duration of a snap (not a timed
     flash); the only gap was visual — `SubtitleBoundarySnapFeedbackView`
     was drawn at single-row height. Changed to span the full track height
     (`topY: 0, bottomY: size.height`) so it reads as a persistent
     "you will land here" guide line, matching commercial NLE snap guides.
  3. **[LANDED — owner "후보 3~7 승인", commit `d99fb0849`]** Timeline
     markers / user bookmarks: user-placed markers on the ruler,
     jump-to-marker (OpenCut `bookmarks` command set, clean-room). Persisted
     through the full project round-trip as an additive backward-compatible
     `analysis.markers` array (reader/writer/field-mapper/autosave). Pure
     `TimelineMarkerStore` + ContentViewModel add/remove/jump/prev-next with
     unsaved-change tracking, ruler pin indicators, hardware-keyboard entry
     points (M toggle, `[`/`]` jump) in the shortcuts cheat sheet. Ruler
     pin tap-to-jump deferred (scrub-gesture contention).
  4. **[LANDED — owner "삭제시 리플만, 옵션 플래그", commit `5c51b3ded`]**
     Ripple edit (delete-only): `TimelineRippleEditPolicy` (launch-frozen
     flag `AISS_TIMELINE_RIPPLE_ON_DELETE`, default off / dark). On real
     subtitle delete, following segments shift earlier by the deleted span
     before removal so the hole closes. Segment-move ripple intentionally
     remains out of scope; legacy simple-delete stays default. Clean-room
     reference only to OpenCut `lib/ripple`. Generated silence-gap delete now
     closes the gap by keeping the left subtitle fixed and pulling the right
     subtitle plus later subtitles left by the gap span, preserving subtitle
     durations and later inter-subtitle spacing.
  5. **[LANDED — owner "후보 3~7 승인", commit `ba0209933`]** Keyboard
     shortcuts help dialog: data-driven `KeyboardShortcutReference` catalog
     (single source of truth) + `KeyboardShortcutsHelpView` overlay, entry
     point in Settings > System (OpenCut `shortcuts-dialog`, clean-room).
  6. **[LANDED — owner "후보6 진행", commit `30fe64cc0`]** Context actions
     on segment: a `.contextMenu` on the subtitle EDITOR list rows (a
     non-gesture-contested surface — the timeline block was avoided because
     long-press there is owned by merge-drag / UIKit recognizer / trackpad,
     a documented triple-conflict) surfacing Split at playhead / Add marker
     / Delete in one place, dispatched via a single enum callback to
     existing flows. Real subtitle rows only, no-op during text editing.
     Merge-with-next left as a follow-up (proposal/drag flow). Clean-room
     reference to OpenCut `context-menu.tsx`.
  7. **[LANDED — owner "후보 3~7 승인", commit `685e02533`]** Playhead
     auto-scroll page-jump: `TimelinePlaybackFollowPolicy` (launch-frozen
     flag `AISS_TIMELINE_PAGE_JUMP_FOLLOW`, default off / dark) +
     `followPlayheadPageJump`, re-center only on safe-band exit instead of
     continuous per-tick centering — low-end CPU win. Manager device-proofs
     the flag before flipping on.
- Constraints / gates:
  - Every item is a visible UI/UX change: land behind an owner-approved
    behavior, preserve unrelated interaction, pixel-parity where a legacy
    surface stays. Manager verdict (채택/수정채택/보류/폐기) per item.
  - Items 1-2 touch `TimelineViewportState` / trackpad surfaces (owner-
    protected) — bounded per-item grant + manager gate before starting.
  - Sequence by value/risk: (1) edge auto-scroll and (2) snap indicator are
    highest value / lowest risk; (3) markers and (4) ripple are larger
    features; (5) shortcuts dialog and (6) context menu are additive.
- Dex owner: final integration, verdict, device proof, release.
- 병렬 목표: items are independent; KPD can take (1)/(2) as bounded UI
  slices once the render-engine lane reaches a pause point, on manager
  assignment.
