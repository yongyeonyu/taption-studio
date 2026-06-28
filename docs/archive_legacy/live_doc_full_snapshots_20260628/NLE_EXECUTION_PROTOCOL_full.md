# Complete NLE Execution And Verification Protocol

이 문서는 `docs/nle_engine/NLE_GOAL_PROTOCOL.md`의 완전한 NLE 전환 목표를 실제로
실행하기 위한 장시간 운영 프로토콜이다. 목표는 큰 전환을 한 번의 연속 실행으로
밀고 가되, 중간중간 clean worktree checkpoint, simulator/device proof,
Jammini/Codex subagent 병렬 검토, sleep 방지, codec-lane 확장을 모두 증거로
남기는 것이다.

## Execution Goal

- Taption의 내부 구조를 NLE owner architecture로 전환한다.
- `v01.00.15` UI/UX scenario는 계속 golden contract로 유지한다.
- 실행 중간마다 워크트리를 깨끗하게 만들고 checkpoint commit을 남긴다.
- 각 checkpoint는 focused build/test/simulation proof를 가진다.
- Jammini와 Codex subagents를 적극 활용하되 Dex가 최종 merge, 검증, 보고를
  소유한다.
- 장시간 실행 중 macOS display sleep / system sleep으로 작업이 끊기지 않게
  operation guard를 시작한다.
- media/codec lane에는 TaptionEncoder의 AV1 -> H.265 구조를 우선 편입한다.
  이후 codec은 같은 route-based 구조로 하나씩 추가한다.

## Long-Running Operation Guard

NLE 장시간 실행을 시작하기 전에 Dex는 sleep 방지 상태를 만든다.

Recommended command:

```bash
nohup caffeinate -disu -t 86400 >/tmp/taption-nle-caffeinate.log 2>&1 &
echo $! > .codex_work/caffeinate.pid
if ! ps -p "$(cat .codex_work/caffeinate.pid)" -o pid=,comm=; then
  pgrep -n caffeinate > .codex_work/caffeinate.pid
  ps -p "$(cat .codex_work/caffeinate.pid)" -o pid=,comm=
fi
```

Rules:

- `-d`: display sleep 방지
- `-i`: idle sleep 방지
- `-s`: AC power에서 system sleep 방지
- `-u`: user activity assertion
- `-t 86400`: long-running target run을 위한 24시간 assertion window
- `nohup`: non-interactive shell 종료와 함께 assertion process가 같이
  종료되는 것을 피한다.
- `$!`가 stale pid를 가리키면 `pgrep -n caffeinate`로 살아 있는 assertion
  pid를 다시 기록한다.
- 이 workspace macOS의 `caffeinate` usage는 `[-disu]`다. 지원되지 않는
  `-m`을 넣으면 assertion이 시작되지 않고 즉시 종료될 수 있다.
- `.codex_work/caffeinate.pid`는 로컬 scratch이며 커밋하지 않는다.
- PID file 생성 후 `ps -p "$(cat .codex_work/caffeinate.pid)"`로 생존을 확인한다.
- 장시간 실행 종료 또는 owner가 중단을 요청하면 `kill "$(cat .codex_work/caffeinate.pid)"`
  후 pid 파일을 제거한다.
- sleep guard는 build/test/release proof가 아니다. 단지 execution continuity
  guard다.

Do not use `caffeinate -w "$$"` for this workflow. A short-lived shell can end
before the NLE run ends, which can silently drop the assertion.

## Checkpoint Protocol

한 번의 큰 NLE 전환도 다음 checkpoint 단위로 쪼개야 한다.

```text
NLE_EXECUTION_CHECKPOINT
id:
phase:
lane:
branch:
base_commit:
changed_files:
jammini_handoffs:
codex_subagents:
validation:
simulation:
device_logs:
known_risks:
commit:
push:
next_checkpoint:
```

This checkpoint format extends the `NLE_CHECKPOINT` in
`docs/nle_engine/NLE_GOAL_PROTOCOL.md`. Use `NLE_EXECUTION_CHECKPOINT` when the checkpoint
also includes clean-worktree status, simulation, commit, push, or sleep-guard
state.

Checkpoint rules:

- 각 checkpoint 시작 시 `git status --short --branch`가 clean이어야 한다.
- checkpoint 변경 후 `git diff --check`를 통과해야 한다.
- 가능한 경우 focused unit/build/simulator smoke를 실행한다.
- checkpoint 완료 시 commit을 만들고 push한다.
- 다음 checkpoint는 clean worktree에서 시작한다.
- broad rewrite를 하더라도 checkpoint는 owner lane 기준으로 분리한다.
- 실패한 checkpoint는 커밋하지 않고 원인/로그/다음 가설을 남긴다.

## Checkpoint Authority

The default repo rule is that commit/push/release need owner approval. For the
complete NLE one-shot migration, the owner has pre-approved checkpoint
commit/push as part of the execution mode. That approval is scoped only to
NLE checkpoint commits that satisfy this protocol.

Still not pre-approved:

- TestFlight upload
- App Store submission
- release version/tag creation
- account, legal, AdMob, payment, tax, or credential actions
- checkpoint commits that skip validation without recording the skipped proof

If owner instructions change, the latest owner instruction wins.

## Required Checkpoint Sequence

### C0. Bootstrap And Proof Guard Restore

- Confirm clean worktree.
- If the worktree is dirty, hard-block broad code migration until Dex records a
  dirty-state classification and either commits the docs/checkpoint batch or
  writes an owner-approved dirty-state exception in the checkpoint ledger.
- Confirm Jammini route with `docs/agent_communication/scripts/jammini_watchdog.sh --status`.
- Record `canonical_conversation_id`, `worker_handoff_conversation_id`, and
  whether a physical handoff route is available.
- If active or worker ids are blank, treat Jammini chat ACK as unavailable and
  rely only on physical handoff files or Codex subagents until routing is
  bootstrapped.
- Start `caffeinate` guard for long execution.
- Verify `caffeinate` pid is alive.
- Verify proof guards removed during prior checkpoints have replacements:
  device log analyzers, minimum playback sample checks, render-surface visual
  tests, cache rebuild tests, edit/playback sync tests, diagnostics throttle
  tests.

### C1. Baseline UX Contract

- Re-state `v01.00.15` UI/UX contracts in the active checkpoint.
- Record golden baseline identity: tag, commit, app version/build, and any
  available screenshots/videos/logs used as behavior references.
- Record exact scenarios: arrows, diamonds, resize, overwrite, whole-segment
  move, red dashed resize preview, red move guide, keyboard hide, edit focus,
  playback boundary crossing, preview/export geometry parity.
- Add/restore focused tests or smoke scripts for arrows, diamonds, resize,
  overwrite, move guide, keyboard hide, and edit focus.
- No NLE code movement starts until this contract is explicit.

### C2. Owner Map And Seams

- Create or update the NLE owner map:
  `MediaSessionOwner`, `PlaybackClockOwner`, `TimelineRenderSurfaceOwner`,
  `TimelineInteractionOwner`, `TimelineDocumentOwner`, `EditorCommandOwner`,
  `TextFocusOwner`, `ExportRenderOwner`, `DiagnosticsOwner`,
  `MediaCodecRouteOwner`.
- Add seams behind existing APIs before moving logic.
- Simulation proof: generic iOS build plus focused owner tests.

### C3. Playback Clock / Timeline Hot Path

- AVPlayer observer cadence follows source FPS.
- Timeline visual clock handles device-max cadence.
- Full SwiftUI `videoState` publish is not the 120Hz visual bus.
- Simulation proof:
  - source_fps / observer_fps unit tests
  - playback publish-count test
  - simulator timeline playback smoke where feasible

### C4. Render Surface / Static-Dynamic Split

- Static subtitle/waveform/chrome surfaces are cached.
- Dynamic playhead, frame/time widgets, dashes, and guides move independently.
- Playback active/selected/editing subtitle state is dynamic overlay state; it
  must not rebuild the static subtitle surface.
- Playback-follow offsets and playhead screen primitives must align to the
  display pixel grid; 120Hz visual cadence must not be reduced to hide jitter.
- High-frequency playback ticks must not write parent viewport bindings; persist
  playback-follow viewport state at playback/seek/interaction transitions.
- Thin dynamic primitives, especially playhead tails and guide lines, should use
  explicit pixel-aligned rect/layer overlays instead of asynchronous Canvas.
- Static subtitle segment fill must align its min/max rect edges to the display
  pixel grid before drawing.
- Dynamic selected/active/editing fill overlays must use the same pixel-aligned
  rect policy as static subtitle segment fill.
- Waveform, fallback waveform, and ruler hard 2D primitives must default to
  synchronous Canvas drawing and display-scale pixel alignment unless a
  checkpoint explicitly proves async rendering is sharper and cheaper on device.
- The playback render clock may skip publishing interpolated ticks that cannot
  move the viewport/playhead by a physical-pixel threshold, but it must not
  lower the device-max display-link cadence to hide performance issues.
- Waveform speech overlay snap/sort/merge is stable render data; cache it by
  speech-range/FPS signature and only slice it by visible window in the draw
  path.
- Timeline ruler tick/label render data should be owned by an explicit
  viewport/content/display-scale signature cache.
- Waveform columns should be resolved by a render-signature cache and passed
  into Canvas as render data; Canvas should paint, not derive stable columns.
- Pixel-aligned hard 2D primitives own segment borders and playhead tail.
- Simulation proof:
  - render surface geometry tests
  - snapshot/pixel analyzer if available
  - simulator visual smoke

### C5. Interaction Transaction / Document Commit

- Boundary resize, overwrite, diamond drag, whole-segment move update preview
  transactions during touch.
- Undo/autosave/index rebuild happen only at commit.
- Simulation proof:
  - gesture manager tests
  - transaction commit-count tests
  - simulator drag smoke

### C6. Text Focus / Keyboard Owner

- Playback boundary crossing does not remount or reacquire live text editor.
- Keyboard hide remains explicit and does not re-open unexpectedly.
- Simulation proof:
  - text focus lifecycle tests
  - keyboard hide smoke
  - edit-mode playback cursor/focus tests

## Unified Validation Matrix

Before claiming broad NLE behavior coverage, run the matrix audit:

```bash
python3 ios/Scripts/audit_nle_validation_matrix.py --repo-root . --require-covered
```

For an execution plan without touching a device, run:

```bash
cd ios && DRY_RUN=1 Scripts/run_nle_validation_matrix.sh
```

For the full non-device rehearsal through the same matrix runner:

```bash
cd ios && RUN_NON_DEVICE_REHEARSAL=1 Scripts/run_nle_validation_matrix.sh
```

For connected-device validation, provide an unlocked iPad plus both general and
AV1 media fixtures:

```bash
DEVICE_ID=<connected-ipad> \
RUN_DEVICE_VALIDATION=1 \
RUN_AV1_DEVICE_VALIDATION=1 \
MEDIA_PATH=<general-video> \
AV1_MEDIA_PATH=<av1-fixture> \
ios/Scripts/run_nle_validation_matrix.sh
```

The matrix runner covers the automated validation surfaces for:

- NLE owner architecture seams
- basic editor feature assertions and visual snapshots
- subtitle boundary resize and whole-segment move
- UI visual proof and simulator UI drift guards
- playback performance benchmark and trace logs
- Whisper STT skeleton/progressive/device proof hooks
- AV1 route, cancellation, soak, and route-table coverage
- non-device rehearsal and completion audit routing

The matrix runner does not grant legal, App Store review, binary-size, or
release-ready approval. Those remain explicit owner gates.

### C7. Media Codec Route Owner / AV1 First

- Import TaptionEncoder's route-based codec architecture concepts into Taption.
- First supported unsupported-HW source lane is AV1 input.
- Output video codec remains H.265 / HEVC.
- If hardware AV1 decode is unavailable, use software decode.
- If hardware HEVC encode is unavailable or unsuitable, use software HEVC
  encode.
- Later codecs must plug into the same route model; do not add one-off codec
  branches.
- Distinguish scaffold proof from executable codec proof:
  - route scaffold proof means inspection, route selection, diagnostics, and
    tests exist;
  - AV1 playback/export proof means the actual decode/encode path ran on
    simulator or device with artifacts;
  - software codec release proof also requires license, binary-size, App Store
    review-risk, and real-device evidence.
- C7a checkpoint: `MediaCodecRouteOwner` scaffold exists with AV1 -> HEVC
  route selection, hardware/mixed/software route modes, diagnostic fields, and
  focused unit tests. This is route-model proof only, not AV1 runtime
  playback/export proof.
- C7b checkpoint: existing AV1 prompt/transcode/export automation logs carry
  `codec_route_*` diagnostic fields without changing executable AV1 strategy
  order. This is log-evidence proof only, not measured backend execution proof.
- C7c checkpoint: route diagnostics now use a `MediaCodecCapabilityProbe` for
  AV1 hardware decode support and preserve a conservative `false` default for
  HEVC hardware encode until encoder-session proof exists.
- C7d checkpoint: HEVC hardware encode support now uses a tiny
  hardware-required `VTCompressionSession` probe. It is still capability proof,
  not AV1 export artifact proof.
- C7e checkpoint: a generated tiny AV1 fixture ran through
  `AV1HEVCTranscodingService` in the simulator and produced an HEVC/hvc1 output
  artifact. This is simulator artifact proof, not connected-iPad proof.
- C7f checkpoint: a TaptionEncoder AV1 MP4 fixture ran through the same Taption
  `AV1HEVCTranscodingService` artifact test in the simulator and produced a
  matching HEVC/hvc1 output artifact. This strengthens cross-repo route evidence
  but still does not close connected-iPad, long-media, thermal, or release-risk
  proof.
- C29 checkpoint: a generated 30-second AV1 source ran through the same Taption
  AV1 -> HEVC artifact test in the simulator and produced a 30-second HEVC/hvc1
  output artifact. This closes only the non-device long-media rehearsal gap;
  connected-iPad thermal/performance/cancellation/retry and release-risk proof
  remain open.
- C30 checkpoint: `ios/Scripts/run_av1_hevc_rehearsal.sh` is the repeatable
  non-device AV1 rehearsal gate. It writes fresh simulator fixture/output
  environment values, runs the XCTest artifact proof, and validates source plus
  output `ffprobe` facts.
- C31 checkpoint: the C30 rehearsal runner now sets
  `TAPTION_AV1_REHEARSAL_STRICT=1`, and the focused AV1 artifact test fails if
  strict fixture/output environment values are missing. This prevents
  repo-local fallback from masking stale simulator proof.
- C32 checkpoint: `ios/Scripts/run_nle_timeline_playback_rehearsal.sh` is the
  repeatable non-device timeline/playback rehearsal gate. It runs the C22 owner
  suite on 11-inch and 13-inch iPad simulators, analyzer fixture tests, and
  generic iOS build. C25 UI drift can be added with `RUN_UI_DRIFT=1`.
- C33 checkpoint: `analyze_device_timeline_log.py` now supports
  `--min-render-packet-samples`, so playback-only logs cannot satisfy timeline
  producer proof without `timeline_render_packet_sample` evidence.
- C34 checkpoint: the AV1 -> HEVC artifact proof now asserts
  `MediaCodecRouteOwner` route diagnostics in the same focused test. This binds
  non-device output artifact proof to route contract proof without claiming
  real-device backend behavior.
- C35 checkpoint: `ios/Scripts/run_nle_goal_protocol_preflight.sh` is the
  repeatable goal-protocol preflight. It verifies active protocol markers,
  sleep guard, Jammini canonical routing, core proof scripts, and generic iOS
  build before broader NLE checkpoint work begins.
- C36 checkpoint: the full non-device rehearsal passed with
  `RUN_UI_DRIFT=1` timeline/playback rehearsal plus AV1 route rehearsal. The
  stale trackpad UI smoke was repaired by wiring the existing forced playhead
  movement seam into the UIKit touch owner and by using the current zoom control
  identifier/direction contract.
- C37 checkpoint: the real-device analyzer now supports `--expected-version`
  and `--expected-build`, and `--require-codec-route` requires route execution
  kind plus hardware/software capability fields. This prevents stale app logs
  and partial route records from satisfying future iPad proof.
- C38 checkpoint: `run_av1_hevc_rehearsal.sh` writes a manifest binding AV1
  rehearsal proof to git SHA, simulator target, strict env, source/output
  SHA256, sizes, mtimes, ffprobe logs, and xcode log.
- C39 checkpoint: `run_xcodebuild_quiet` writes `<log-path>.json` sidecars with
  git SHA, exit status, timestamps, destination, selectors, result bundle path,
  and full command args so sparse Xcode logs are not the only proof artifact.
- C40 checkpoint: `run_nle_timeline_playback_rehearsal.sh` writes a suite
  manifest that marks the run as `suite_kind=focused_owner_suite` and
  `is_full_regression=false`, with explicit owner/UI selector lists.
- C41 checkpoint: `audit_nle_current_snapshot.py` fails when
  `docs/quality_validation/test_result.md` Current Verification Snapshot does not mention the
  latest `docs/nle_engine/NLE_C*.md` checkpoint.
- C42 checkpoint: software-codec release approval is now sourced from
  `docs/validation_evidence/software_codec_release_gate.json`, not prose/string markers in
  docs. The current expected state is still `open`.
- C43 checkpoint: `ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh`
  runs the full non-device protocol path and writes a top-level manifest that
  links preflight, timeline rehearsal, and AV1 rehearsal proof.
- C44 checkpoint: `ios/Scripts/audit_nle_goal_completion.py` classifies goal
  completion criteria as `proved`, `partial`, or `unproved`; current expected
  status is `partial`.
- C45 checkpoint: `ios/Scripts/run_nle_real_device_proof_gate.py` records
  device/log availability and runs the strict real-device analyzer when a
  current log exists. Current expected status is `unavailable`.
- C46 checkpoint: `ios/Scripts/audit_nle_goal_completion.py` now proves
  `active-subtitle-indexed-lookup` from current owner code and focused tests,
  not documentation text.
- C47 checkpoint: `ios/Scripts/audit_nle_goal_completion.py` now proves
  `agent-output-classification` from
  `docs/validation_evidence/nle_agent_output_classification.json`, not scattered prose.
- C48 checkpoint: `ios/Scripts/audit_nle_goal_completion.py` now selects the
  newest full non-device rehearsal manifest candidate, so stale C43 manifests do
  not shadow current-head proof.
- C49 checkpoint: `ios/Scripts/audit_nle_goal_completion.py` now proves
  `owners-explicit-seams` from `docs/validation_evidence/nle_owner_seams.json`, including
  module/test refs for every GOAL_PACKET owner.
- C50 checkpoint: `ios/Scripts/audit_nle_goal_completion.py` now selects the
  newest real-device proof manifest candidate, so stale C45 unavailable
  manifests do not shadow future current iPad/iCloud proof.
- C51 checkpoint: the audit-selected full non-device rehearsal manifest was
  rerun on current `HEAD`, and the new `Anscombe` subagent output is classified
  as `수정채택`. This removes stale non-device manifest warnings without
  changing real-device gate status.
- C52 checkpoint: AV1 -> HEVC artifact proof now includes duration/frame
  preservation. A successful codec/container XCTest is not enough if ffprobe or
  the artifact test shows frame loss.
- C53 checkpoint: local SwiftVLC/libVLC release observations are now recorded in
  `docs/validation_evidence/software_codec_release_observations.json`, while
  `docs/validation_evidence/software_codec_release_gate.json` remains open. Observation
  evidence must not be treated as legal, App Store, release-size, or real-device
  approval.
- C54 checkpoint: release binary-size observations are now recorded in
  `docs/validation_evidence/release_binary_size_observations.json`, and the NLE completion
  audit embeds the canonical software-codec release audit output. The selected
  local export is observation evidence only and does not close release approval.
- C55 checkpoint: final real-device proof gates now auto-pin expected
  app version/build to the current project settings and record those values in
  the manifest, including field-level `expected_value_sources`, so stale device
  logs cannot satisfy completion accidentally.
- C56 checkpoint: the audit-selected full non-device rehearsal manifest was
  rerun on current `HEAD`, and the new `Jason` subagent output is classified as
  `수정채택`. This removes stale non-device manifest warnings introduced after
  C55 without changing real-device or release gate status.
- C57 checkpoint: the final real-device proof gate was rerun on current `HEAD`,
  and the new `Sartre` subagent output is classified as `수정채택`. The selected
  manifest is current but `status=unavailable`, so this is absence/currentness
  proof only.
- C58 checkpoint: full non-device proof freshness is now scope-aware. A
  manifest can remain compatible after docs/checkpoint-only commits, but runtime,
  test, project, fixture, proof-runner, or dirty/untracked relevant changes
  still make it stale. Peirce's C58 review is classified as `수정채택`.
- C59 checkpoint: full non-device rehearsal manifests record SHA-256/size
  metadata for child proof files, and completion audit reports hash mismatches.
  This prevents post-run child proof-file edits from satisfying broad
  non-device proof. Missing hash metadata and recorded/top-level proof path
  disagreement also invalidate C59+ full non-device evidence. Helmholtz's C59
  review is classified as `수정채택`.
- C60 checkpoint: software-codec release approval prep writes regenerated
  `docs/validation_evidence/software_codec_release_approval_packet.json` review packets.
  The packet output is ignored by git because it contains current `HEAD` and
  generation-time facts; it must report `release_gate_status=open`,
  `release_ready=false`, and `release_approval=not_granted` until the canonical
  release gate is explicitly closed. Beauvoir's C60 review is classified as
  `수정채택`.
- C61 checkpoint: final real-device proof gates now require at least 5
  playback/render samples, static/dynamic render separation evidence,
  frame-drop/cache/SwiftUI publish counter evidence, CPU p95 <= 65, zero
  dropped frames, zero playback cache rebuilds, and zero high-frequency SwiftUI
  publish churn. Static subtitle surface `rebuilt` diagnostics now count as
  cache rebuild evidence, and AVPlayer `dropped_video_frames` counts as
  frame-drop evidence.
- C62 checkpoint: real-device visual proof is now a structured manifest gate.
  `audit_nle_real_device_visual_proof.py` requires current-HEAD connected-device
  screenshot, analysis, and reviewer evidence for segment fill/border, playhead
  tail, resize dashes, movement guide, arrow/diamond handles, and edit-mode
  keyboard/focus. Refs must be local, non-simulator files with matching hashes,
  and proof-relevant dirty files invalidate the gate. The completion audit keeps
  visual/UI parity criteria open until this manifest passes.
- C63 checkpoint: real-device build/install/launch readiness is now audited as
  a separate precondition. `audit_nle_device_launch_precondition.py` records the
  current build sidecar, install log, launch log, and launch status. A locked
  iPad is `partial` precondition evidence, not runtime playback or visual proof.
  Default log discovery must prefer exact `device-launch.log` output and ignore
  test/precondition/run transcripts.
- C64 checkpoint: the final real-device proof gate was refreshed against
  current `HEAD` after C63. A current manifest with `status=unavailable` removes
  stale metadata but remains absence proof only; it must not close playback,
  visual, keyboard/focus, CPU, 120Hz, AV1, or release criteria. The connected
  iPad launch precondition may be proved independently, but launch alone is not
  runtime playback or visual proof.
- C65 checkpoint: connected-iPad app-container logs collected with
  `collect_device_automation_log.sh` are valid real-device evidence. The
  completion audit must select current `*real-device-log*manifest.json` attempts
  as well as `*real-device-proof*manifest.json`; an `analysis_failed` manifest is
  stronger evidence than an older `unavailable` manifest and must stay visible.
- C11 checkpoint: `audit_software_codec_release_gate.py` now guards
  SwiftVLC/libVLC release readiness. It detects the runtime dependency and must
  remain open until app notice, archive-size review, App Store review-risk, and
  connected-iPad proof are explicitly approved.
- C12 checkpoint: `analyze_device_timeline_log.py` now has
  `--require-display-observer-decoupled` so iPad logs must prove 120Hz visual
  cadence without driving AVPlayer observer ticks above source FPS for lower-FPS
  media.
- C13 checkpoint: `audit_av1_current_path.py` now guards active wording and
  owner-flow evidence so the current AV1 path stays compatibility transcode to
  HEVC followed by native AVPlayer editing, not direct original-AV1 editor
  playback.
- C14 checkpoint: analyzer fixture tests now prove
  `--max-cache-rebuild-events` and `--max-swiftui-publish-events` reject
  playback logs with static-cache rebuild churn or SwiftUI publish churn.
- C15 checkpoint: `TimelineFrameXCoordinateCache` creates the first explicit
  frame-to-X coordinate cache seam with tests against existing viewport geometry;
  live playback wiring remains a separate checkpoint.
- C16 checkpoint: frame-to-X cache lookup now supports fractional render frames
  and keeps content-space coordinates unquantized; pixel alignment stays in
  screen-space lookup.
- C17 checkpoint: `TimelineFrameXCoordinateCacheStore` reuses matching
  frame-to-X maps and rebuilds only when content-width, frame-count, display
  scale, or explicit invalidation requires it.
- C18 checkpoint: `TimelineViewportLayout.make` can accept a matching
  `TimelineFrameXCoordinateCache` without geometry drift and ignores mismatched
  caches.
- C19 checkpoint: `TimelineViewportCanvas` now owns a non-publishing
  frame-to-X cache owner and passes the retained cache into layout creation.
- C20 checkpoint: frame-to-X cache rebuilds now emit low-frequency diagnostics
  and the device analyzer can budget playback cache rebuild events separately.
- C21 checkpoint: physical iPad/iPhone were visible but unavailable and no
  current iCloud Taption log was found, so real-device proof remains open.
- C22 checkpoint: after the C19/C20 live hookup, the focused owner-suite passed
  on both 11-inch and 13-inch iPad simulators and generic iOS build passed.
  This is non-device proof only.
- C23 checkpoint: Dex classified earlier Poincare/Pasteur/Nash subagent outputs
  and current Sentinel/Jammini direct-AV1 notes as `수정채택` or `보류`.
- C24 checkpoint: Dex classified Hubble/Halley explorer outputs as
  `수정채택` and selected C25 UI/UX drift guard plus C26 codec preflight as the
  next executable non-device gates.
- C25 checkpoint: simulator UI/UX drift guard passed on 11-inch and 13-inch
  iPad destinations after fixing a stale diamond-handle fixture to use attached
  subtitle boundaries.
- C26 checkpoint: AV1 current-path guard, software-codec release-gate audit,
  Taption AV1 -> HEVC simulator artifact test, and TaptionEncoder route truth
  checks passed as non-device preflight. Software-codec release readiness
  remains open.
- C27 checkpoint: device-log analyzer fixture rehearsal passed 10 tests and
  physical iPad/iPhone plus latest iCloud Taption log remained unavailable.
- C28 checkpoint: app Help Open Source Notices now mention SwiftVLC/libVLC for
  AV1 compatibility conversion, closing only `app_help_notice_present` while
  keeping approval and real-device software-codec gates open.
- C29 checkpoint: long-AV1 simulator rehearsal produced a 30-second HEVC/hvc1
  artifact and documented the stale simulator `launchctl setenv` false-proof
  risk.
- C30 checkpoint: the AV1 rehearsal runner now automates the C29 proof sequence
  and should be used instead of hand-written `simctl setenv` / `xcodebuild`
  command chains.
- C31 checkpoint: strict AV1 rehearsal proof rejects missing simulator
  fixture/output env instead of silently falling back.
- C32 checkpoint: timeline/playback rehearsal proof is now scriptable and
  repeatable without connected-device access.
- C33 checkpoint: analyzer proof now distinguishes playback samples from
  timeline render packet producer evidence.
- C34 checkpoint: AV1 artifact proof now also checks route diagnostic contract
  fields for the software AV1 -> HEVC lane.
- C35 checkpoint: NLE target execution now has a top-level preflight runner for
  protocol docs, sleep guard, Jammini route, proof-script health, and generic
  iOS build.
- C36 checkpoint: full non-device rehearsal now proves the simulator
  timeline/UI drift guard and AV1 route rehearsal can pass together. Device
  behavior proof remains blocked until a current connected-iPad log exists.
- C37 checkpoint: future connected-device proof should pass expected
  app-version/build gates and expanded codec route execution/capability gates.
- C38 checkpoint: future AV1 rehearsal proof should cite the run manifest as
  well as xcode and ffprobe logs.
- C39 checkpoint: future Xcode proof should cite the `.log.json` sidecar when
  a quiet log is sparse or empty.
- C40 checkpoint: future timeline/playback rehearsal proof should cite the suite
  manifest and must not be described as a full app regression pass.
- C41 checkpoint: future docs/quality_validation/test_result updates should keep the Current
  Verification Snapshot aligned with the latest checkpoint or run the snapshot
  audit before closeout.
- C42 checkpoint: future software-codec release approvals must update the
  structured evidence file with `release_ready_intent=true` and resolvable
  evidence refs. Mentioning approval-like marker strings in prose is not proof.
- C43 checkpoint: when claiming broad non-device NLE rehearsal, cite the
  top-level runner manifest rather than separate log names alone.
- C44 checkpoint: future completion claims must run the completion audit with
  `--require-complete`; failure means the active goal remains open.
- C45 checkpoint: future real-device completion claims should cite the C45
  manifest. `status=unavailable` or `analysis_failed` is not behavior proof.
- C46 checkpoint: active-subtitle indexed lookup claims must cite the C46 audit
  field `active_subtitle_lookup.status == proved`, plus the focused
  `PlaybackSubtitleSyncTests` and ViewModel integration proof.
- C47 checkpoint: Jammini/Codex support-output claims must cite
  `agent_output_classification.status == proved` and the structured evidence
  file with empty `open_outputs`.
- C48 checkpoint: full non-device rehearsal claims must cite the selected
  manifest path and `git_sha_matches_head == true`; older C43 manifests are
  fallback evidence only.
- C49 checkpoint: explicit owner seam claims must cite
  `owner_seams.status == proved` and the structured owner evidence file with
  empty `open_owner_gaps`.
- C50 checkpoint: real-device proof claims must cite the selected
  `real_device_manifest.path`, its `status`, and `git_sha_matches_head`.
  `status=unavailable` remains proof of absence, not behavior proof.
- C51 checkpoint: non-device rehearsal freshness claims must cite
  `nle-goal-full-non-device-manifest.json` and the post-run completion audit.
  They must not be used as proof of connected-iPad 120Hz, CPU, blur/jitter, or
  keyboard/focus behavior.
- C52 checkpoint: AV1 artifact claims must cite the focused artifact XCTest,
  the strict rehearsal log, and ffprobe evidence for codec, container, duration,
  frame rate, and frame count.
- C53 checkpoint: software-codec observation claims must cite
  `docs/validation_evidence/software_codec_release_observations.json` and the release gate
  audit. They do not close `license_notice_approved`,
  `binary_size_review_approved`, `app_store_review_approved`, or
  `real_device_proof_pass`.
- C54 checkpoint: binary-size claims must cite
  `docs/validation_evidence/release_binary_size_observations.json`, the canonical release
  audit fields embedded in `audit_nle_goal_completion.py`, and the expected-open
  release-ready/complete audit logs. A previous export size observation is not
  owner binary-size approval.
- C55 checkpoint: real-device proof claims must cite a manifest with
  `final_gate=true`, `expected_version`, `expected_build`, current git SHA, and
  analyzer args. Field-level `expected_value_sources` should be used when
  explicit and current-project defaults are mixed. `status=unavailable` is still
  absence proof only.
- C56 checkpoint: current non-device rehearsal claims must cite
  `nle-goal-full-non-device-manifest.json`, the post-run completion audit, and
  Jason's structured classification. They must not be used as proof of
  connected-iPad cadence, CPU/frame-drop, blur/jitter, keyboard/focus, or
  software-codec release readiness.
- C57 checkpoint: current real-device proof claims must cite
  `nle-c57-real-device-proof-refresh-manifest.json`, the device-list log, and
  Sartre's structured classification. `status=unavailable` is proof that this
  run found no current analyzable iPad/iCloud log, not proof of device behavior.
- C58 checkpoint: non-device proof freshness claims must cite both
  `git_sha_matches_head` and `proof_scope_matches_head`. A false
  `git_sha_matches_head` is acceptable only when
  `proof_relevant_changes_since_manifest == []` and
  `dirty_proof_relevant_changes == []`.
- C59 checkpoint: full non-device proof-integrity claims must cite
  `proof_file_hashes_match == true` and an empty
  `proof_file_hash_mismatches`, `proof_file_metadata_missing`, and
  `proof_file_path_mismatches` list.
- C60 checkpoint: software-codec release approval-prep claims must cite a
  regenerated `docs/validation_evidence/software_codec_release_approval_packet.json` and
  the canonical release audit status. Approval packets are not owner/legal,
  binary-size, App Store review-risk, or connected-device proof.
- C61 checkpoint: connected-device proof claims must cite the final real-device
  proof gate analyzer args and resulting summary fields for static/dynamic
  render evidence, CPU p95, frame-drop evidence/count, cache rebuild counter
  evidence, playback cache rebuild count, SwiftUI publish counter evidence, and
  SwiftUI publish count.
- C62 checkpoint: connected-device visual claims must cite
  `docs/validation_evidence/nle_real_device_visual_proof.json`, the matching current-head
  `audit_nle_real_device_visual_proof.py` output, and every required scenario's
  screenshot/analysis/reviewer/hash evidence.
- C63 checkpoint: device-precondition claims must cite
  `audit_nle_device_launch_precondition.py` output and the current build/install
  / launch logs. `launch_status=locked` means the owner must unlock the iPad
  before runtime proof collection can continue. While launch is not proved,
  real-device visual proof, static/dynamic layer proof, and v01.00.15 UI/UX
  parity proof must remain open.
- C64 checkpoint: real-device proof gate currentness claims must cite
  `ios/Reports/Logs/nle-c64-real-device-proof-refresh-manifest.json`. If
  `status=unavailable`, report it as unavailable/current only and keep all
  behavior/performance criteria open. A separate
  `audit_nle_device_launch_precondition.py` result may prove install/launch, but
  it cannot replace analyzer-passing playback logs.
- C65 checkpoint: app-container real-device log claims must cite
  `ios/Reports/Automation/20260627-002518-ipad-c65-latest.jsonl`,
  `ios/Reports/Automation/20260627-002518-ipad-c65-input.jsonl`, and
  `ios/Reports/Logs/nle-c65-app-container-real-device-log-manifest.json`.
  `status=analysis_failed` is negative runtime evidence; it should drive
  optimization work but must not close final runtime criteria.

### C8. Integrated Simulation And Device Proof

- Run generic iOS build.
- Run focused simulator smoke for playback, drag, edit mode, and media open on
  the available 11-inch and 13-inch iPad simulator destinations.
- When connected iPad proof is requested/available, install and collect logs.
- Correlate every device proof with current app version/build, commit, device
  id, log path, log timestamp window, and playback sample count.
- Reject stale logs from older builds or launch-only sessions when the claim is
  playback, 120Hz feel, blur/jitter, keyboard/focus, or codec behavior.
- Required runtime evidence:
  source_fps, observer_fps, display cadence, CPU p95, frame drops, render cache
  rebuilds, SwiftUI publish count, codec route selected, decode backend, encode
  backend, output codec, output container.

### C9. Completion Audit And Proof-Gap Classification

- Before claiming the one-shot NLE run is complete, create a completion audit
  checkpoint that classifies every required gate as `proved`, `partial`, or
  `unproved`.
- The audit must explicitly separate:
  - simulator proof from real-device proof;
  - route-model proof from executable codec artifact proof;
  - tiny fixture proof from representative long-media proof;
  - compatibility transcode proof from direct editor playback proof;
  - install/launch proof from playback, blur/jitter, keyboard/focus, or CPU proof.
- If the current implementation opens AV1 through a HEVC compatibility output,
  docs must say that clearly. Do not describe that path as direct original-AV1
  editor playback.
- A C9 audit is not completion proof by itself. It only prevents false
  completion claims and defines the next proof gate.

### C10. Device Timeline Analyzer Guard

- Restore or maintain an analyzer that can reject stale, launch-only, and
  under-sampled real-device timeline logs.
- The analyzer must cover at least session freshness, playback sample count,
  backend drift, display cadence, source FPS vs observer FPS, CPU p95, frame
  drops, codec route evidence, and keyboard/focus churn counters.
- `collect_device_automation_log.sh` should be able to run this analyzer next to
  the copied real-device logs when `ANALYZE_NLE_TIMELINE_LOG=1`.
- C10 is proof-guard restoration only. It does not replace connected-iPad proof.

## Simulation Matrix

Simulator proof cannot close real-iPad behavior or performance gates. It is a
checkpoint filter before device proof.

| Gate | Command / artifact | Pass condition |
| --- | --- | --- |
| Static hygiene | `git diff --check` | no whitespace/patch errors |
| Generic build | `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet` | build exits 0 |
| 11-inch iPad smoke | focused `xcodebuild test` on `platform=iOS Simulator,name=iPad Air 11-inch (M4)` | touched-owner tests pass |
| 13-inch iPad smoke | focused `xcodebuild test` on an available 13-inch iPad simulator, usually `platform=iOS Simulator,name=iPad Air 13-inch (M4)`; confirm with `xcrun simctl list devices available` before execution | touched-owner tests pass |
| Timeline playback | focused playback/publish/observer tests | source FPS observer and no root publish storm |
| Interaction | focused resize/diamond/move tests or UI smoke | preview ticks and commit counts match contract |
| Edit focus | focused keyboard/text-focus tests or UI smoke | no unintended hide/reacquire loop |
| Media open / codec | media inspection and codec route tests | source codec, route, backend, output codec/container match expected |

Artifacts should be recorded in the checkpoint ledger. A simulator pass becomes
`partial` when the claim is visual sharpness, real CPU, 120Hz feel, keyboard
hardware behavior, or AV1 device playback/export.

## Final Metric Thresholds

Unless a checkpoint records a stricter owner-approved threshold, the final NLE
completion claim must satisfy these defaults on the same representative asset
and device class:

| Metric | Completion threshold |
| --- | --- |
| Playback samples | latest real-device proof must include `playback_sample_count > 0`; a performance claim should use at least a 60-second playback window or an explicitly recorded shorter smoke window |
| AVPlayer observer cadence | observer cadence stays at source-video cadence, with no 120Hz AVPlayer observer path for 30/60fps sources |
| Visual cadence | ProMotion iPad visual timeline/playhead path reports device-max cadence capability; do not cap the visual path to 30/60Hz as the optimization |
| CPU p95 | lower than the known broken build 73 range on the same workload; target steady-state p95 is 65% or lower before release-readiness is claimed |
| Frame drops | no sustained frame-drop bursts during the measured playback window; any drop burst must be tied to a logged non-hot-path event |
| SwiftUI publish count | high-frequency playback time does not publish through the full editor tree every display tick |
| Static cache rebuilds | no rebuild on every playback tick; rebuilds must have logged semantic reasons such as zoom, viewport signature, media load, or document commit |
| Keyboard/focus churn | playback boundary crossing must not hide/reacquire the keyboard or remount the live editor unless the user explicitly requested keyboard hide |
| Visual chrome | segment fill, top/bottom borders, playhead tail, resize dashes, move guides, arrows, diamonds, and edit-mode keyboard/focus require current-head connected-device screenshot + analysis + reviewer evidence in `docs/validation_evidence/nle_real_device_visual_proof.json` before any blur-free/sharpness/UI-parity claim |
| Codec route | AV1 proof logs source codec, decode backend, encode backend, output codec, output container, and whether the route is hardware, software, or mixed |

These thresholds are checkpoint blockers when the checkpoint makes the
corresponding claim. They are final-run blockers when the one-shot run claims
complete.

## Parallel Agent Dispatch

Use Jammini and Codex subagents aggressively, but only by disjoint lane.

### C0 Required Agent Set

C0 must create or assign the initial review set before broad implementation.
These agents are used to reduce false confidence, not to replace Dex ownership.

| Agent | Type | Scope | Must return |
| --- | --- | --- | --- |
| Architecture Explorer | read-only | NLE owners, seams, dependency direction | owner-map gap list, risky shared files, phase ordering |
| Validation Explorer | read-only | validation docs, tests, simulator/device gates | checkpoint proof matrix and missing artifact list |
| Playback Explorer | read-only | AVPlayer cadence, visual clock, publish isolation | source FPS vs visual cadence checklist and metrics |
| Render/Interaction Explorer | read-only | timeline surface, resize, move, arrows, diamonds | 01.00.15 UI/UX guard list and candidate tests |
| Codec Explorer | read-only | TaptionEncoder AV1 -> H.265 route import | route owner shape, dependency/license gates |
| QA Evidence Explorer | read-only | false-done and stale proof risk | deleted-test, stale-log, reduced-suite, missing-device-proof audit |

C0 is valid with fewer agents only when Dex records why a lane is deferred.
Deferred lanes become blockers for the first checkpoint that touches that owner.

### Worker Creation Rules

Codex worker agents may be created after C0 only when the write scope is
disjoint. Worker packets must include:

- checkpoint id;
- lane name;
- exact allowed files or directories;
- forbidden files or directories;
- visible UI/UX contracts that must not change;
- expected proof commands;
- stop condition;
- reminder that the worker must not revert unrelated changes;
- reminder that the worker must not commit, push, tag, release, upload, or
  change account/App Store/AdMob/legal settings.

If two workers need the same owner file, do not run them in parallel. Serialize
under Dex and keep only read-only reviewers active.

### Jammini Packets

Send one batched queue packet per checkpoint:

```text
DEX_TASK_PACKET
goal: Complete NLE transition
checkpoint:
lanes:
  - architecture_owner_map
  - qa_false_confidence
  - device_log_contract
  - codec_av1_route_review
lane_id:
allowed_files:
forbidden_files:
proof_commands:
stop_condition:
expected_handoff_file:
dex_adoption_status:
baseline: v01.00.15 UI/UX
output: physical handoff under docs/agent_communication/sentinel/handoffs/
```

Jammini output is advisory until Dex classifies it as `채택`, `수정채택`, `보류`,
or `폐기`.

### Codex Subagent Lanes

- `Architecture Agent`: owner map, dependency direction, rollback boundary.
- `Playback Agent`: source FPS observer, visual clock, publish isolation.
- `Render Agent`: static/dynamic split, pixel alignment, retained 2D surface.
- `Interaction Agent`: preview transactions and commit semantics.
- `Text Focus Agent`: keyboard and live editor lifecycle.
- `Codec Agent`: TaptionEncoder AV1 route, software fallback, HEVC output.
- `QA Agent`: deleted proof guards, stale logs, reduced tests, missing
  simulations.

Workers may edit only disjoint write scopes. Explorers may review overlapping
areas but must not edit.

## Media Codec Route Owner

Taption must gain a codec architecture that can grow one codec at a time.
The first imported lane is AV1.

### Source Of Truth

- TaptionEncoder repo: `/Users/u_mo_c/Documents/taption_encoder`
- TaptionEncoder AGENTS rule: output video codec is fixed to H.265 / HEVC.
- Current output containers: MP4 and MOV only.
- Codec implementations stay route-based and portable through explicit
  `HW_` and `SW_` core files.

### Port Boundary

Taption may import TaptionEncoder architecture concepts and carefully selected
core code, but it must not blindly import the standalone app shell.

Allowed first:

- codec/core models needed for route selection;
- codec route planner;
- media inspector logic;
- HW/SW algorithm descriptors;
- capability probes;
- diagnostic labels and route evidence.

Not allowed without a separate gate:

- TaptionEncoder Home UI;
- monetization, Stars, Device Info UI, or save-gate surfaces;
- SwiftVLC/libVLC executable dependency;
- FFmpeg-family executable dependency;
- broad output codec selectors;
- non-H.265 video output routes.

SwiftVLC/libVLC or FFmpeg-family runtime inclusion requires target wiring,
license notice, binary-size review, App Store review risk review, and real
device proof before any executable claim is made.

### TaptionEncoder Reference Files

- `TaptionEncoder/Core/Codecs/CodecRoutePlanner.swift`
- `TaptionEncoder/Core/Codecs/CodecTranscodingRegistry.swift`
- `TaptionEncoder/Core/Codecs/AV1/HW_AV1HEVCCodecAlgorithm.swift`
- `TaptionEncoder/Core/Codecs/AV1/SW_AV1HEVCCodecAlgorithm.swift`
- `TaptionEncoder/Core/Codecs/SW_SoftwareCodecBackendRegistry.swift`
- `TaptionEncoder/Core/Codecs/SW_FFmpegCodecCommandPlanner.swift`
- `TaptionEncoder/Core/Encoding/EncoderService.swift`
- `TaptionEncoder/Core/MediaInspection/MediaInspector.swift`
- `TaptionEncoder/Core/VideoCore/TaptionVideoEncodingPlan.swift`
- `TaptionEncoder/Scripts/run_core_codec_truth_checks.sh`

### Taption Target Shape

Add a `MediaCodecRouteOwner` lane with these responsibilities:

- inspect media by codec metadata, not file extension;
- classify source codec, output codec, container, decode backend, encode
  backend, and route execution kind;
- keep output video codec fixed to H.265 / HEVC;
- prefer hardware decode/encode when available and compatible;
- use software decode for AV1 when hardware AV1 decode is unavailable;
- use software HEVC encode when hardware HEVC encode is unavailable,
  unsupported for settings, or simulator validation requires software;
- keep route selection visible in diagnostics/logs;
- preserve audio or explicitly report unsupported audio preservation;
- expose future codec additions as new route rows, not new ad hoc branches.

Recommended Taption module shape:

- `ios/Taption/Core/Codecs/CodecModels.swift`
- `ios/Taption/Core/Codecs/MediaInspector.swift`
- `ios/Taption/Core/Codecs/CodecRoutePlanner.swift`
- `ios/Taption/Core/Codecs/CodecAlgorithm.swift`
- `ios/Taption/Core/Codecs/CodecTranscodingRegistry.swift`
- `ios/Taption/Core/Codecs/Hardware/HW_CodecCapabilityProbe.swift`
- `ios/Taption/Core/Codecs/Hardware/HW_AppleHEVCCodecAlgorithm.swift`
- `ios/Taption/Core/Codecs/Software/SW_SoftwareCodecBackendRegistry.swift`
- `ios/Taption/Core/Codecs/AV1/HW_AV1HEVCCodecAlgorithm.swift`
- `ios/Taption/Core/Codecs/AV1/SW_AV1HEVCCodecAlgorithm.swift`

Add future codecs in this order:

1. enum / fourCC mapping
2. route descriptor
3. HW/SW algorithm descriptor
4. registry registration
5. route simulation row
6. fixture/evidence row
7. UI readiness label

### AV1 Acceptance Criteria

- AV1 source can be inspected in Taption.
- Route selection reports AV1 -> H.265.
- No-HW AV1 decode path selects software decode.
- No-HW HEVC encode path selects software HEVC encode.
- Output video codec is HEVC.
- Output container is MP4 or MOV.
- The selected route is logged with source codec, decode backend, encode
  backend, output codec, and container.
- App Store/license notice risks for bundled software codecs are tracked before
  release.
- C7a accepted only the route scaffold. Runtime AV1 playback/export, hardware
  probe bridging, route-log integration, and software codec dependency review
  remain open gates.
- C7b accepted route-log integration with prefixed `codec_route_*` fields.
  Hardware capability bridging, executable AV1 artifact proof, and software
  codec dependency review remain open gates.
- C7c accepted AV1 hardware decode capability probing and capability fields in
  route diagnostics. HEVC hardware encode, executable AV1 artifact proof, and
  software codec dependency review remain open gates.
- C7d accepted HEVC hardware encode capability probing. Executable AV1
  artifact proof and software codec dependency review remain open gates.
- C7e accepted simulator AV1 -> HEVC artifact proof for the current service.
  Connected-iPad AV1 proof and software codec dependency review remain open
  gates.
- C10 restores the active real-device timeline analyzer proof guard. Current
  real-device logs are still required before final-run completion can be claimed.
- C11 restores the software-codec release gate. Current SwiftVLC/libVLC runtime
  wiring is local evidence only; release readiness is still blocked by missing
  app-visible notice, binary-size approval, App Store review-risk approval, and
  real-device AV1 proof.
- C12 strengthens the real-device analyzer. Future logs must distinguish source
  FPS, observer FPS, and display FPS before 120Hz/performance claims are accepted.
- C13 retires stale direct-original-AV1 wording from the active lesson surface
  and adds a non-device audit guard for the current AV1 editor path.
- C14 strengthens the non-device proof guard so cache rebuild and SwiftUI publish
  churn cannot slip through the next real-device NLE log review.
- C15 adds the precomputed frame-to-X owner seam required by the NLE hot path,
  without changing live UI behavior yet.
- C16 proves the frame-to-X seam preserves smooth fractional playback geometry
  before any live render-loop hookup.
- C17 adds the cache retention owner needed before live hookup, so the map is not
  rebuilt every display tick.
- C18 proves the layout API can consume the frame-to-X cache safely before live
  render-loop injection.
- C19 performs the first live frame-to-X cache hookup. Real-device logs still
  have to prove rebuild count and playback performance.
- C20 adds the log evidence needed to prove the C19 hookup is not rebuilding the
  frame-to-X map on every playback tick.
- C21 records the current device-proof blocker. This is not a completion gate;
  it prevents false completion while devices/logs are unavailable.
- C22 records post-live-hookup simulator proof across 11-inch and 13-inch iPad
  destinations. It does not close the required connected-iPad proof.
- C23 records agent-artifact classification for completed earlier agents. Fresh
  Hubble/Halley explorer outputs remain pending classification until completion.
- C24 records Hubble/Halley classification and next-gate selection. It is a
  governance checkpoint; execution proof begins again at C25.
- C25 proves simulator UI/UX drift guard coverage for snap arrow, snap diamond,
  keyboard retention, and playback-boundary live text owner stability. It is
  not real-device behavior proof.
- C26 proves the non-device AV1/software-codec preflight while keeping direct
  original-AV1 playback and software-codec release readiness blocked.
- C27 proves the analyzer is ready for the next current iPad log. It keeps
  completion open because no current real-device/iCloud proof exists.
- C28 closes the app-visible software-codec notice gate. Release readiness still
  requires explicit approval markers and connected-device proof.
- C46 closes the active-subtitle lookup proof gap in the completion audit. It
  does not close real-device cadence/performance, software-codec release, or
  final-run completion gates.
- C47 closes the agent-output classification proof gap in the completion audit.
  It does not close real-device cadence/performance, software-codec release, or
  final-run completion gates.
- C48 refreshes current-head full non-device rehearsal proof and removes stale
  manifest warnings. It does not close real-device cadence/performance,
  software-codec release, or final-run completion gates.
- C49 closes the explicit owner seam proof gap in the completion audit. It does
  not close real-device cadence/performance, software-codec release, or
  final-run completion gates.
- C50 refreshes current-head real-device proof gate selection. It does not close
  real-device cadence/performance, software-codec release, or final-run
  completion gates while status remains `unavailable`.
- C51 refreshes current-head full non-device rehearsal proof and classifies the
  new subagent artifact. It does not close real-device cadence/performance,
  software-codec release, or final-run completion gates.
- C52 closes the non-device AV1 frame-contract proof gap. It does not close
  connected-device AV1 thermal/performance, software-codec release, or
  real-device playback gates.
- C53 records local SwiftVLC/libVLC pin, artifact size/slices, LICENSE, Help
  notice, and source refs. It deliberately keeps software-codec release
  readiness open until explicit approval and connected-device proof exist.
- C54 records local IPA/archive/app/executable size evidence and bridges the
  canonical release audit into the completion audit. It deliberately keeps
  release readiness open.
- C55 hardens the real-device gate against stale build logs by pinning final
  analyzer expectations to current project version/build. It deliberately keeps
  real-device behavior proof open when no current log exists.
- C56 refreshes current-head full non-device rehearsal proof after C55. It
  deliberately keeps real-device cadence/performance, software-codec release,
  and final-run completion gates open.
- C57 refreshes current-head real-device proof gate selection after C56. It
  deliberately keeps real-device cadence/performance, visual, keyboard/focus,
  and software-codec release gates open while `status=unavailable`.
- C58 prevents docs-only checkpoint commits from forcing unnecessary full
  non-device reruns, while still requiring a rerun when proof-relevant files
  change or are dirty/untracked.
- C59 prevents child proof-file tampering from passing as non-device proof after
  a successful rehearsal run.
- C60 prepares a structured software-codec release approval packet. It does not
  close the software-codec release gate, real-device proof, or release-ready
  intent.
- C61 hardens the real-device final gate. It does not provide the connected
  iPad log required to close device-only criteria.
- C62 hardens the real-device visual proof gate. It does not provide the
  connected iPad screenshots required to close blur-free, handle, movement
  guide, or edit-mode focus criteria.
- C63 records physical iPad build/install readiness but launch is blocked by
  device lock state. It does not provide playback, visual, keyboard/focus, CPU,
  120Hz, AV1, or release proof. Cicero's C63 review was classified as
  `수정채택` and the completion audit now gates visual/UI parity claims on a
  proved launch precondition.
- C64 refreshes the final real-device proof gate to current `HEAD`. It removes
  stale-manifest noise but `status=unavailable` is still not runtime proof.
  Current iPad launch precondition is proved separately.
- C65 proves the app-container log collection path and surfaces the first
  current real-device analyzer failures: CPU p95 99.1, cache rebuild churn 493,
  missing render packet samples, missing frame-drop counter evidence, missing
  codec route evidence, and missing automation session id.
- C29 closes only the non-device long-AV1 rehearsal gap. It also makes artifact
  tests use an XCTest wrapper when focused `xcodebuild -only-testing` proof is
  required.
- C30 turns the long-AV1 rehearsal into a scriptable gate. It remains
  simulator-only proof and cannot satisfy connected-device or release-risk
  acceptance criteria.
- C31 makes that scriptable gate strict. It is still simulator-only proof, but
  stale or missing rehearsal environment can no longer pass as proof.
- C32 provides a fast no-iPad proof gate for timeline/playback owner health. It
  does not prove hardware 120Hz, CPU, blur/jitter, or keyboard/focus behavior.
- C33 strengthens the next real-device log review by requiring render packet
  producer evidence when the caller opts into that gate.
- C34 strengthens codec proof by tying output artifacts to route diagnostics.
  Connected-device backend evidence is still required for hardware/software
  runtime claims.

## Simulation Protocol

Use simulation as checkpoint proof, not as final device truth.

Minimum simulation tiers:

1. static hygiene: `git diff --check`
2. build: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
3. focused tests for touched owners
4. simulator smoke for timeline playback/drag/edit focus/media open when the
   changed owner affects UI behavior
5. real iPad logs/screenshots for performance or visual claims

If a simulation is skipped, record why and what replaces it.

## Commit / Push Policy

- Commit after each clean checkpoint.
- Commit messages should identify lane and checkpoint, for example:
  - `refactor: checkpoint playback clock owner`
  - `refactor: checkpoint render surface owner`
  - `feat: add av1 codec route owner scaffold`
- Push after each checkpoint when build/test proof passes.
- Do not batch unverified code, deleted proof guards, and release changes into
  the same checkpoint unless the owner explicitly asks for a risk snapshot.

## Final Run Completion

The one-shot NLE migration run is complete only when:

- every checkpoint has a clean commit and push;
- all NLE owners exist as explicit seams or modules;
- AV1 codec lane exists and is route-based for future codec additions;
- software decode/encode fallback policy is documented and tested;
- simulator proof has run for the integrated app;
- real-device proof exists for claims about performance, 120Hz smoothness,
  visual blur/jitter, keyboard/focus, and AV1 playback/export behavior;
- Dex has classified all Jammini and Codex subagent outputs.
