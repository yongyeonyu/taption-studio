# Taption NLE-Style Optimization Goal

이 문서는 남은 최적화의 측정 기준과 금지선을 기록한다. 현재 active target은
Metal default가 아니라 `v01.00.15` timeline behavior baseline을 보존한
app-wide NLE-style owner separation이다.

완전한 NLE 전환 goal activation, phase gates, Jammini/Codex subagent 병렬
검증, evidence ledger, false-done 방지 규칙은 `docs/NLE_GOAL_PROTOCOL.md`를
우선 기준으로 삼는다. 이 파일은 그 goal의 성능 측정 기준과 금지선을 보조한다.
장시간 실행, clean worktree checkpoint, sleep 방지, simulation gate, AV1 codec
lane은 `docs/NLE_EXECUTION_PROTOCOL.md`를 따른다.
한 번에 끝내는 active execution은 `docs/NLE_GOAL_PROTOCOL.md`의
`NLE_TARGET_RUN`으로 선언하고, C0에서 필수 explorer agent set을 만든 뒤
owner lane 단위로 실행한다.

## Objective

Restore the known-good `v01.00.15` SwiftUI timeline and reduce CPU pressure
without changing UI/UX. The user-visible editor contract has priority over
renderer experiments. The optimization answer is not "make everything Metal";
it is to reshape the app internals like an NLE-class video editor while keeping
Taption's 01.00.15 UI/UX scenario unchanged.

## Non-Negotiables

- Default visible timeline behavior matches `v01.00.15`.
- 01.00.15 UI/UX scenarios are frozen. Do not change gesture meaning, keyboard
  behavior, segment chrome, resize/move semantics, or edit flow while migrating
  internals.
- Final Cut Pro, LumaFusion, CapCut, and VLLO are architecture-class
  references only. Do not copy their UI layout, terminology, or workflow unless
  the owner explicitly requests a visible product change.
- Subtitle segment fill/border, red dashed resize preview, red move guide,
  arrows, diamonds, boundary resize, whole-segment move, edit-mode focus, and
  keyboard behavior must match `v01.00.15`.
- iPad Pro visual playback/timeline cadence must remain capable of 120Hz.
- Do not use 60Hz/30Hz visual cadence caps as a performance fix.
- AVPlayer, decoder work, and periodic time observation must follow source
  video frame cadence, not the device display refresh rate. A 30fps source does
  not justify 120Hz AVPlayer callbacks.
- Do not default-enable Metal UI, UIKit input overlay, Metal boundary chrome,
  render-only drag preview, async Canvas, or subtitle chrome `drawingGroup`.
- Do not let high-frequency playback time publish invalidate the full SwiftUI
  editor tree.
- Do not let playback boundary crossing remount the live text editor or
  reacquire keyboard focus.
- Commit, push, archive, and TestFlight upload remain separate user-approved
  steps, except that `docs/NLE_EXECUTION_PROTOCOL.md` pre-approves clean
  checkpoint commit/push for the complete NLE migration run only.
- Parallel Jammini/Codex subagent work is required for the complete NLE
  transition, but every support result must be backed by a physical handoff,
  command log, device log, screenshot, or explicit Dex adoption decision.
- The active NLE run must create the C0 required explorer agents before broad
  implementation, then create worker agents only for disjoint write scopes.
- Long-running execution must use the `caffeinate` guard in
  `docs/NLE_EXECUTION_PROTOCOL.md` and must still close each checkpoint with a
  clean worktree.

## NLE-Style Optimization Model

- `MediaSessionOwner`
  - target: stable media identity, AVPlayer item lifecycle, source FPS,
    readiness, duration, and playback source selection.
  - forbidden: media/player advancement causing editor layout or document
    mutation.
- `MediaCodecRouteOwner`
  - target: extensible codec routing for source media inspection, HW/SW decode,
    H.265/HEVC encode, output container policy, and route diagnostics.
  - first lane: AV1 input to H.265 / HEVC output, using software decode when
    hardware AV1 decode is unavailable and software HEVC encode when hardware
    HEVC encode is unavailable or unsuitable.
  - forbidden: adding codec-specific one-off branches or non-H.265 video output
    routes.
- `PlaybackClockOwner`
  - target: 120Hz-capable visual time on supported iPad hardware.
  - forbidden: using `videoState` as the per-frame visual bus.
  - forbidden: using AVPlayer periodic observation as the 120Hz display driver.
  - rule: AVPlayer observer cadence is source FPS; visual interpolation belongs
    to the timeline render clock.
- `TimelineRenderSurfaceOwner`
  - target: hard 2D subtitle chrome as pixel-aligned filled rect primitives.
  - owns: segment fills, top/bottom borders, playhead body tail, resize dashes,
    move/insertion guides.
  - forbidden: mixed-owner chrome where a SwiftUI block, Canvas, and player
    overlay each draw adjacent 1px lines on different grids.
- `TimelineInteractionOwner`
  - target: preview-first edits during drag, semantic commit on release.
  - owns: boundary resize preview, overwrite preview, diamond adjustment,
    whole-segment move preview.
- `TimelineDocumentOwner`
  - target: low-frequency semantic mutations, undo, autosave, and index rebuild.
  - forbidden: rebuilding document/index/cache on every render tick.
- `EditorCommandOwner`
  - target: semantic command transaction boundaries for trim, overwrite, split,
    merge, move, text edit, undo, redo, save, and autosave.
  - forbidden: committing document mutations on every pointer/render tick.
- `ExportRenderOwner`
  - target: preview/export geometry parity through shared policies.
  - forbidden: export-specific geometry decisions drifting from preview or
    mutating the live editor UI.
- `DiagnosticsOwner`
  - target: sampled/coalesced evidence for performance, owner boundaries,
    keyboard lifecycle, and render cadence.
  - forbidden: diagnostics running as a high-frequency playback cost.
- `TextFocusOwner`
  - target: stable live editor and keyboard lifecycle.
  - forbidden: changing the actual editing `UITextView` owner just because
    playback crossed a subtitle boundary.

## Fully Adopted Jammini Optimization Decisions

- Full app migration, not just timeline patching.
  - Taption is moving toward the internal structure of NLE-class video editors:
    Final Cut Pro, LumaFusion, CapCut, and VLLO.
  - This is not a visible redesign. The 01.00.15 UI/UX scenario remains the
    acceptance baseline for every optimization.
- Memory residency is not the missing optimization.
  - Subtitle timing, frame ranges, and waveform geometry are already small
    memory-resident data structures.
  - The slow path is CPU-bound SwiftUI invalidation, measurement, layout, and
    redraw work caused by feeding playback ticks through view state.
- Static content and dynamic content must be separate.
  - Static timeline content: subtitle boxes, waveform geometry, row/chrome
    backgrounds, and stable labels where practical.
  - Dynamic timeline content: playhead line, frame/time widgets, active guides,
    drag previews, and snap indicators.
  - Normal playback must move dynamic overlays without re-rendering static
    subtitle blocks.
  - C4d applied rule: playback active/selected/editing subtitle state is dynamic
    surface state, not a static subtitle canvas rebuild input.
  - C4e applied rule: playback follow coordinates must be pixel-aligned at the
    display scale, and unchanged snap state must not wake the SwiftUI tree.
  - C4f applied rule: high-frequency playback ticks must not write parent
    viewport bindings; persist playback-follow viewport state at transition
    points instead.
  - C4g applied rule: thin dynamic playhead-tail primitives should render as
    explicit pixel-aligned rect overlays, not asynchronous Canvas strokes.
  - C4h applied rule: static subtitle segment fills should be synchronous
    pixel-aligned fill primitives, not async Canvas paths with fractional edges.
  - C4i applied rule: dynamic selected/active/editing fill overlays must use the
    same display-scale pixel grid as static segment fill.
  - C4j applied rule: waveform and ruler hard 2D primitives should default to
    synchronous Canvas drawing, align to the display pixel grid, and avoid
    unused per-column speech membership calculation in the draw path.
  - C4k applied rule: the playback render clock may coalesce publishes that
    cannot produce a physical-pixel movement, but it must keep the device-max
    display-link cadence available for visible 120Hz motion.
  - C4l applied rule: speech overlay snap/sort/merge is stable render data and
    should be cached by speech-range/FPS signature, not repeated in every
    waveform Canvas draw.
  - C4m applied rule: ruler tick/label render data should be keyed by a
    viewport/content/display-scale signature instead of recomputed inline in the
    SwiftUI body.
  - C4n applied rule: waveform columns should be keyed by waveform/cache/window
    render signature and passed into Canvas as resolved render data.
- Timeline drawing should use one retained drawing surface.
  - The hot path should treat subtitle blocks as primitive rect data, not as
    many independent SwiftUI views.
  - The preferred direction is CALayer/Metal-style direct drawing for the
    timeline surface, with pixel-aligned filled primitives.
  - SwiftUI remains useful for panels, controls, and text editing, but not as
    the per-frame timeline drawing engine.
- Active subtitle lookup is indexed.
  - Use binary search or an interval index over sorted frame ranges.
  - Full subtitle-list scans are forbidden in the playback hot path.
  - Rebuild indexes only after semantic document edits.
- Frame-to-X lookup is precomputed.
  - On media load, zoom change, viewport resize, or scale change, precompute
    the frame-to-X map for the active timeline scale.
  - During playback, resolve `currentFrame -> x` with O(1) lookup.
  - Push the resulting X coordinate directly to the playhead layer/surface
    transform instead of publishing SwiftUI state.
- AVPlayer cadence follows video cadence.
  - AVPlayer should only advance/observe decoded source video frames.
  - 120Hz ProMotion smoothness is a timeline visual-layer contract, not an
    AVPlayer observer-frequency contract.
  - For 29.97/30fps video, source-frame observation stays around 30Hz while the
    timeline visual overlay can animate at 120Hz between source-frame anchors.
  - For 59.94/60fps video, source-frame observation stays around 60Hz while the
    timeline visual overlay still uses device-max visual cadence.

## Active Performance Patch Set

- `LightweightVideoPlayerView`
  - Register supplemental decoders only when the UIView is created.
  - Keep `AVPlayerLayer` opaque, asynchronous, non-rasterized, and fixed-scale
    for hardware compositor stability.
- `PlaybackPerformanceMonitor`
  - Delay interval context/resource sampling until the sample is actually due.
  - Keep start/stop samples immediate so logs remain useful.
- Playback state publish
  - During playback, skip `videoState` publish when only `currentTime` changes
    inside the same frame.
  - Still publish frame changes, duration/fps/source/metadata changes, and
    active subtitle changes.
- Playback State & UI Sync Isolation
  - Decouple high-frequency playhead/time updates from the main `videoState`
    structure to avoid overall SwiftUI view tree invalidation.
  - Route time/frame updates through a lightweight playback clock/render
    channel.
  - Isolate heavy UI components, especially timeline segments and text
    editors, from this high-frequency observer path.
- AVPlayer cadence policy
  - Configure AVPlayer periodic observation from source FPS, not from
    `UIScreen.maximumFramesPerSecond`.
  - Use AVPlayer callbacks as source-frame anchors only.
  - Let the timeline render surface interpolate/transform playhead and viewport
    visuals up to display cadence.
- Timeline 2D chrome
  - Prefer one hard-2D render owner over per-segment mixed SwiftUI overlays.
  - Use filled rect primitives aligned to device scale for borders, tails,
    dashes, and guides.
- Static/dynamic cache split
  - Cache static timeline content as bitmap, texture, or retained CALayer
    content.
  - Keep playhead and guide overlays as lightweight dynamic layers.
- Coordinate and index cache
  - Maintain frame-to-X lookup data per active zoom/viewport signature.
  - Maintain binary-searchable subtitle interval indexes per document timing
    signature.
- App-wide NLE owner split
  - Move media/session lifecycle, playback visual clock, timeline rendering,
    interaction preview, document commands, text focus, export/render parity,
    diagnostics, and codec route selection behind explicit owners.
  - Keep existing UI surfaces as adapters until each owner proves behavior
    parity with 01.00.15.
- Codec route expansion
  - Import TaptionEncoder's route-based codec architecture concepts.
  - Keep AV1 as the first unsupported-HW source route.
  - Keep future source codecs additive through route rows and HW/SW algorithms.
  - C7a applied rule: Taption now has a route-owner scaffold for AV1 -> HEVC
    with route diagnostics and hardware/mixed/software fallback classification.
  - C7a boundary: this is not runtime AV1 playback/export proof and does not
    introduce SwiftVLC/libVLC, FFmpeg-family binaries, or a changed AV1
    execution strategy.
  - C7b applied rule: AV1 prompt/transcode/export automation logs include
    prefixed `codec_route_*` diagnostics while preserving existing log keys.
  - C7b boundary: default hardware support is still modeled as software-only
    until a real capability bridge and runtime artifact proof are added.
  - C7c applied rule: AV1 hardware decode support is probed through
    VideoToolbox and attached to route diagnostics as capability input.
  - C7c boundary: HEVC hardware encode remains unclaimed until proven by an
    encoder-session probe or real export artifact; runtime backend execution is
    still a separate proof gate.
  - C7d applied rule: HEVC hardware encode support is probed through a tiny
    hardware-required `VTCompressionSession`.
  - C7d boundary: this is capability proof only; AV1 playback/export artifact
    proof remains separate.
  - C7e applied rule: a generated tiny AV1 simulator fixture now exercises the
    real AV1 -> HEVC transcode service and verifies an HEVC/hvc1 output
    artifact.
  - C7e boundary: synthetic simulator artifact proof does not close iPad CPU,
    thermal, long-media, or App Store software-codec review gates.
  - C9 audit rule: current AV1 opening is compatibility transcode to HEVC before
    native AVPlayer editing. Treat direct original-AV1 editor playback as a
    separate future checkpoint, not as completed current behavior.
  - C7f applied rule: TaptionEncoder's AV1 MP4 fixture now exercises Taption's
    same AV1 -> HEVC artifact test and produces an HEVC/hvc1 output. This closes
    a cross-repo fixture gap, but not real-device or long-media proof.
  - C11 applied rule: SwiftVLC/libVLC release readiness is now guarded by
    `audit_software_codec_release_gate.py`. Runtime dependency detection is
    separate from release approval; app notice, archive-size approval, App Store
    review-risk approval, and connected-iPad proof remain required.
  - C12 applied rule: iPad logs must prove display FPS and AVPlayer observer FPS
    are decoupled for lower-FPS sources. Lowering visible cadence or running the
    AVPlayer observer at display rate cannot pass the NLE proof gate.
  - C13 applied rule: AV1 optimization claims must preserve the current
    compatibility-transcode editor path unless a separate direct original-AV1
    checkpoint is opened and proven.
  - C14 applied rule: performance proof must reject playback logs with static
    cache rebuild churn or SwiftUI publish churn, even if CPU samples look
    acceptable.
  - C15 applied rule: the frame-to-X cache now exists as a tested seam. Runtime
    hookup must be done separately with geometry parity tests before claiming a
    playback CPU win.
  - C16 applied rule: frame-to-X cache content coordinates stay raw; only
    screen-space lookup pixel-aligns. Fractional render-frame interpolation is
    required for 120Hz visual smoothness.
  - C17 applied rule: frame-to-X maps must be retained by signature and rebuilt
    only on zoom/content-width, frame-count, display-scale, or explicit
    invalidation changes.
  - C18 applied rule: cache-fed layout must be geometry-equivalent to existing
    layout math and must ignore mismatched cache signatures.
  - C19 applied rule: live timeline layout now receives a retained frame-to-X
    cache through a non-publishing owner. Device proof still needs rebuild-count
    and CPU/visual evidence.
  - C20 applied rule: frame-to-X cache rebuilds are logged only when the cache
    actually rebuilds, and playback rebuild churn has its own analyzer budget.
  - C21 applied rule: do not claim final NLE performance completion without
    connected-iPad or current iCloud log proof.
  - C22 applied rule: post-live-hookup simulator proof must cover both 11-inch
    and 13-inch iPad layout/clock/cache owner suites before claiming the cache
    path is safe enough to wait for real-device evidence.
  - C23 applied rule: subagent/Jammini outputs do not become project truth until
    Dex classifies them as adopted, modified-adopted, held, or rejected.
  - C24 applied rule: keep UI/UX drift validation and codec/software-codec
    preflight as separate gates so codec work cannot mask timeline regressions.
  - C25 applied rule: UI smoke fixtures must satisfy the real visibility policy
    they assert. Diamond handles require attached subtitle boundaries.
  - C26 applied rule: AV1/software-codec preflight can pass while the release
    gate remains open; do not equate current-path truth with release readiness.
  - C27 applied rule: analyzer readiness is not device proof. It only means the
    next uploaded iPad log can be rejected or accepted with current guards.
  - C28 applied rule: app-visible software-codec notices can be closed without
    claiming license, App Store, binary-size, or real-device approval.
  - C29 applied rule: long-media AV1 simulator rehearsal is useful, but it is
    still not real-device thermal/performance/cancellation proof. Always verify
    the artifact path and ffprobe facts because simulator `launchctl setenv`
    values can survive from older codec checkpoints.
  - C30 applied rule: codec rehearsal should be a command, not a paste recipe.
    Use `ios/Scripts/run_av1_hevc_rehearsal.sh` for non-device long-AV1 proof so
    fixture selection, simulator env, XCTest execution, and ffprobe validation
    stay coupled.
  - C31 applied rule: codec rehearsal commands must be strict. Missing
    fixture/output environment is a failing proof, not an invitation to fall
    back to repo-local fixtures.
  - C32 applied rule: timeline/playback proof should also be command-shaped.
    Use `ios/Scripts/run_nle_timeline_playback_rehearsal.sh` for repeatable
    owner-suite, analyzer, and generic-build rehearsal while keeping hardware
    behavior claims gated on connected-iPad logs.
  - C33 applied rule: analyzer gates must distinguish playback evidence from
    render-surface producer evidence. Playback samples alone are not enough for
    timeline render health claims.
  - C34 applied rule: codec artifact proof and route diagnostic proof should not
    drift apart. The focused AV1 artifact path must assert both output facts and
    route fields.
  - C35 applied rule: protocol docs are not proof unless an executable preflight
    can verify their required markers, continuity guard, routing guard,
    proof-script health, and generic build together.
  - C36 applied rule: optional UI drift smoke must be exercised before
    non-device rehearsal wording claims UI/UX guard coverage. Stale UI tests
    should be repaired to current accessibility/input-owner contracts rather
    than removed from the proof set.
  - C37 applied rule: real-device performance or codec claims must identify the
    app version/build under test and include route execution/capability fields,
    not only source/output codec names.
  - C38 applied rule: reusable codec rehearsal fixtures need a manifest that
    binds the proof to git SHA, simulator target, strict env, source/output
    hashes, sizes, mtimes, ffprobe logs, and xcode log.
  - C39 applied rule: quiet Xcode logs need sidecar metadata with exit status,
    git SHA, destination, selectors, timestamps, and full command args.
  - C40 applied rule: selected owner-suite rehearsals need a suite manifest and
    must be labeled as focused proof, not full regression proof.
  - C41 applied rule: the current verification snapshot must track the latest
    NLE checkpoint; stale headline state is a false-proof risk.
  - C42 applied rule: software-codec release readiness must come from
    structured evidence with resolvable refs, not approval-like strings in
    docs.
  - C43 applied rule: broad non-device NLE rehearsal claims must cite the
    top-level runner manifest, not scattered logs alone.
  - C44 applied rule: final NLE completion claims must pass
    `audit_nle_goal_completion.py --require-complete`; current `partial` status
    is the expected truthful result.
  - C45 applied rule: real-device proof claims must cite
    `run_nle_real_device_proof_gate.py` output; unavailable devices/logs produce
    a manifest, not a pass.
  - C46 applied rule: active-subtitle indexed lookup claims must cite
    `audit_nle_goal_completion.py` structured code/test evidence. Prose that
    merely says "active subtitle lookup" is not enough.
  - C47 applied rule: Jammini/Codex support-output classification claims must
    cite `docs/evidence/nle_agent_output_classification.json` and
    `agent_output_classification.status == proved`; scattered checkpoint prose
    is not enough.
  - C48 applied rule: full non-device rehearsal claims must cite the latest
    selected manifest with `git_sha_matches_head == true`; stale C43 manifests
    are fallback evidence only.
  - C49 applied rule: owner-seam completion claims must cite
    `docs/evidence/nle_owner_seams.json` and `owner_seams.status == proved`;
    scattered owner-map prose is not enough.
  - C50 applied rule: real-device proof claims must cite the selected
    `real_device_manifest.path`, its `status`, and `git_sha_matches_head`.
    `status=unavailable` is proof that current device/log evidence is absent,
    not proof that iPad behavior passed.
  - C51 applied rule: current non-device rehearsal claims must cite the
    selected `nle-goal-full-non-device-manifest.json` plus the post-run
    completion audit. Simulator/build rehearsal still cannot close connected
    iPad cadence, CPU, blur/jitter, keyboard/focus, or release-readiness gates.
  - C52 applied rule: AV1 -> HEVC compatibility artifacts are valid only when
    codec/container and duration/frame count are preserved. XCTest proof must
    assert the same contract as the ffprobe rehearsal gate.
  - C53 applied rule: software-codec release observations are useful evidence,
    not release approval. SwiftVLC/libVLC pin, artifact size, LICENSE, Help
    notice, and source refs may be recorded, but the release gate stays open
    until explicit owner/legal/App Store/release-size and connected-device proof
    exists.
  - C54 applied rule: release binary-size observations must be machine-readable
    and separate from approval. A previous IPA/archive size record can support
    later review, but completion still requires the canonical release audit to
    report `release_ready == true`.
  - C55 applied rule: real-device performance/visual proof must be tied to the
    current project version/build. A valid-looking iPad log from another build
    is stale proof and cannot close 120Hz, CPU, blur/jitter, keyboard/focus, or
    codec route gates.
  - C56 applied rule: full non-device rehearsal proof must be current to
    `HEAD` after every checkpoint that changes proof scripts or completion
    audit behavior. Fresh simulator/non-device proof still cannot close
    connected-iPad cadence, CPU, visual, keyboard/focus, or release-readiness
    gates.
  - C57 applied rule: real-device proof gate currentness must be refreshed after
    each checkpoint that changes `HEAD`. A current `status=unavailable` manifest
    is absence proof only; it cannot close any performance, visual,
    keyboard/focus, AV1 device, or release-readiness gate.
  - C58 applied rule: non-device proof freshness must be scope-aware. Do not
    rerun the full non-device rehearsal just because checkpoint docs changed,
    but require a rerun when app runtime, tests, project files, or proof-runner
    scripts changed since the manifest, or when dirty/untracked relevant files
    are present.
  - C59 applied rule: child proof files referenced by the full non-device
    rehearsal manifest must be hash-checked when the manifest records hash
    metadata. Existence is not enough for broad proof claims. Missing hash
    metadata, size mismatch, or recorded/top-level proof path disagreement also
    invalidates C59+ full non-device evidence.
  - C60 applied rule: software-codec release approval packets are generated
    review material, not approval. Regenerated
    `docs/evidence/software_codec_release_approval_packet.json` must keep
    `release_ready=false`, `release_approval=not_granted`, and
    `release_gate_status=open` until the canonical release gate itself is
    explicitly closed with valid owner/legal, binary-size, App Store review-risk,
    and current real-device proof.
  - C61 applied rule: final real-device proof is not allowed to pass with only
    generic playback samples. It must include at least 5 playback/render samples,
    static/dynamic render separation evidence, frame-drop/cache/SwiftUI publish
    counter evidence, and satisfy CPU p95, frame-drop, playback-cache-rebuild,
    and SwiftUI-publish budgets. Static subtitle surface `rebuilt` diagnostics
    count as cache rebuild evidence, and AVPlayer `dropped_video_frames` counts
    as frame-drop evidence.
  - C62 applied rule: visual sharpness and 01.00.15 UI/UX parity claims require
    structured connected-device screenshot proof. Simulator snapshots, build
    success, and generic analyzer logs do not close segment fill/border,
    playhead tail, dashed resize preview, movement guide, handle chrome, or
    keyboard/focus visual claims. Use
    `docs/evidence/nle_real_device_visual_proof.json` plus
    `audit_nle_real_device_visual_proof.py`; refs must be local non-simulator
    files with matching SHA-256 metadata, and proof-relevant dirty files
    invalidate the visual claim.
  - C63 applied rule: physical build/install readiness is not runtime proof.
    An available paired device plus successful install can only clear the
    device-precondition lane. If `devicectl` launch is rejected because the
    iPad is locked, report `launch_status=locked` and keep every playback,
    visual, keyboard/focus, CPU, 120Hz, AV1, and release claim open. The
    auditor must prefer exact `device-launch.log` output over test transcripts,
    and completion criteria for visual/UX parity must remain gated by a proved
    launch precondition.
  - C64 applied rule: a current-head final real-device proof gate manifest with
    `status=unavailable` is freshness/absence evidence only. It may remove
    stale-manifest noise, but it must not be treated as playback, visual,
    keyboard/focus, CPU, 120Hz, AV1, or software-codec release proof. A
    successful connected-iPad launch only clears the install/launch
    precondition; it still does not prove playback smoothness or NLE runtime
    behavior without analyzer-passing `TaptionLogs` evidence.
  - C65 applied rule: connected-device app-container logs are valid real-device
    evidence even when iCloud export is absent. The first C65 log proves 120Hz
    display cadence and 30fps observer/source decoupling, but fails the final
    gate on CPU p95 99.1, cache rebuild churn 493, missing render packet
    samples, missing frame-drop counter evidence, missing codec route evidence,
    and missing automation session id. The next optimization target is reducing
    real-device playback CPU/cache churn; do not treat C65 as passing proof.

## Deferred Or Rejected

- Metal default backend and Metal subtitle chrome/input ownership.
- VAD snap behavior changes for subtitle movement.
- Playback edit cursor remount/focus-owner changes from build 73.
- Purpose-built Metal/CALayer subtitle chrome until it can reproduce 01.00.15
  pixel and input parity with real-device proof.
- Raw pointer vertex writes, ring-buffer renderer rewrites, or draw-loop
  rewiring before the SwiftUI baseline is stable again.
- Per-frame full subtitle list scans.
- Per-frame SwiftUI block layout/re-measure as the normal playback timeline
  mechanism.
- Per-frame multiplication/division geometry derivation when the same value can
  be precomputed on zoom/viewport changes.
- 120Hz AVPlayer periodic observer callbacks for 30/60fps video.
- Treating `observer_fps=120` as success. It is only success if source media is
  actually 120fps; otherwise it is extra CPU churn.
- Any visible UI/UX redesign inspired by Final Cut Pro, LumaFusion, CapCut, or
  VLLO. Their role is architecture reference, not product-surface replacement.
- App-wide rewrites that land without a 01.00.15 behavior compatibility gate.

## Metrics To Capture

- `NLE_CHECKPOINT` status for every batch: phase, owner, changed files,
  Jammini/subagent artifacts, tests, device logs, proved/partial/unproved
  fields, and next gate.
- `NLE_C9` completion audit before any final-run closeout claim.
- clean checkpoint status: base commit, current commit, push status, and
  whether the next checkpoint starts from a clean worktree.
- sleep guard status during long runs: caffeinate pid, start/stop, and whether
  it was active for the checkpoint.
- `display_fps` or display cadence evidence on iPad Pro.
- `source_fps`, `observer_fps`, and proof that `observer_fps` is bounded by
  source frame cadence rather than display refresh rate.
- owner-boundary evidence for media session, playback clock, render surface,
  interaction transaction, document command, text focus, export render, and
  diagnostics.
- playback `cpu_p50_percent`, `cpu_p95_percent`, and `frame_drop_count`.
- resource sample count per playback minute.
- SwiftUI invalidation/rebuild count around playback boundary crossing.
- text focus lifecycle count: text view dismantle, keyboard hide/show, focus
  reacquire.
- drag transaction commit count vs preview tick count.
- static timeline cache rebuild count per minute.
- frame-to-X cache hit rate and rebuild reason.
- active subtitle lookup mode and per-frame lookup count.
- direct layer/surface playhead update count vs SwiftUI state publish count.
- codec route metrics: source codec, output codec, container, decode backend,
  encode backend, execution kind, and software fallback reason.
- keyboard hide/focus churn counts only as no-regression signals.
- manual screenshot proof for segment border/fill and playhead tail sharpness.

## No-Regression Gates

- Boundary resize commits and red dashed preview match 01.00.15.
- Whole-segment move guide appears at the same boundaries as 01.00.15.
- Arrows and diamonds are sharp and draggable.
- Edit-mode keyboard hide does not re-open unexpectedly.
- Playback through subtitle boundaries does not remount the editor or change
  user-facing focus behavior beyond the 01.00.15 contract.
- Playback through subtitle boundaries does not move the segment surface or
  playhead tail between physical pixels.
- Normal playback does not rebuild static subtitle blocks every frame.
- Current subtitle lookup remains indexed under long projects.
- Playhead X movement uses cached coordinate lookup or equivalent direct
  transform path, not root SwiftUI state propagation.
- For 30fps and 60fps videos, AVPlayer observer cadence does not climb to
  120Hz just because the device display supports 120Hz.
- NLE owner migration does not alter the 01.00.15 UI/UX scenario.
- If a performance patch improves CPU but breaks any gate above, revert that
  patch.
