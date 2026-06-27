# Complete NLE Transition Goal Protocol

이 문서는 Taption의 active product/architecture 목표를 **완전한 NLE 전환**으로
설정하고, Dex, Jammini, Codex subagents가 병렬로 작업할 때 지켜야 하는
프로토콜을 고정한다.

## Goal Statement

Taption의 목표는 더 이상 특정 renderer 실험이나 단일 timeline patch가 아니다.
목표는 `v01.00.15`의 자막 편집 UI/UX 시나리오를 그대로 보존하면서, 앱 내부를
Final Cut Pro, LumaFusion, CapCut, VLLO 같은 NLE-class 동영상 편집기 구조로
완전히 전환하는 것이다.

이 목표에서 NLE는 보이는 UI를 뜻하지 않는다. NLE는 media session, playback
clock, timeline render surface, interaction transaction, document command,
text focus, export render, diagnostics owner가 분리된 내부 구조를 뜻한다.

## Non-Negotiables

- `v01.00.15` UI/UX scenario is the golden contract.
- 자막 세그먼트 fill/border, 빨간 점선 resize preview, move guide, arrows,
  diamonds, boundary resize, overwrite, whole-segment move, keyboard/focus flow는
  visible behavior가 바뀌면 안 된다.
- 성능 개선은 120Hz visual cadence를 낮추는 방식으로 증명하지 않는다.
- AVPlayer/decoder/periodic observer는 source video FPS만 책임진다.
- iPad Pro 120Hz 부드러움은 timeline visual clock/dynamic overlay가 담당한다.
- 계획, handoff, walkthrough, ACK는 proof가 아니다.
- `done`은 build/test/log/screenshot/device evidence가 있는 상태만 의미한다.
- 테스트 수를 줄이거나 파일을 삭제해서 생긴 pass는 full-suite pass로 보고하지
  않는다.

## Goal Activation Protocol

사용자나 owner가 "완전한 NLE 전환" 또는 같은 의미의 목표를 선언하면 Dex는
다음 goal packet을 현재 작업의 상단 기준으로 삼는다.

```text
GOAL_PACKET
name: Complete NLE Transition
baseline: v01.00.15 visible UI/UX
scope: app-wide internal architecture
owners:
  - MediaSessionOwner
  - PlaybackClockOwner
  - TimelineRenderSurfaceOwner
  - TimelineInteractionOwner
  - TimelineDocumentOwner
  - EditorCommandOwner
  - TextFocusOwner
  - ExportRenderOwner
  - DiagnosticsOwner
  - MediaCodecRouteOwner
primary_docs:
  - docs/nle_engine/NLE_GOAL_PROTOCOL.md
  - docs/nle_engine/NLE_EXECUTION_PROTOCOL.md
  - docs/nle_engine/optimize.md
  - docs/planning_queue/ACTION_ITEMS.md
completion_rule: evidence-gated, not claim-gated
```

Dex must then separate the work into phase, owner, evidence, and parallel
agent assignments before implementation starts.

For a long-running one-shot migration run, Dex must additionally follow
`docs/nle_engine/NLE_EXECUTION_PROTOCOL.md`: start a sleep-prevention guard, split work
into clean checkpoint commits, run simulation/device gates between checkpoints,
and keep Jammini/Codex subagent lanes disjoint.

## One-Shot Target Protocol

The owner can promote the NLE transition from a standing direction to an active
finish-this goal. When this happens, Dex treats the run as a single goal with
multiple evidence checkpoints, not as unrelated patches.

```text
NLE_TARGET_RUN
target_id: complete-nle-transition
objective: finish Taption's NLE architecture transition end-to-end
baseline_ui_ux: v01.00.15
execution_doc: docs/nle_engine/NLE_EXECUTION_PROTOCOL.md
planning_docs:
  - docs/nle_engine/optimize.md
  - docs/planning_queue/ACTION_ITEMS.md
agent_mode: required
checkpoint_mode: clean-worktree commit/push after each validated lane
simulation_mode: required before device proof
device_mode: required for performance, visual smoothness, keyboard/focus, and AV1 claims
release_mode: separate explicit owner approval
completion_owner: Dex
```

`NLE_TARGET_RUN`, `GOAL_PACKET`, `NLE_CHECKPOINT`, and
`NLE_EXECUTION_CHECKPOINT` share one inherited schema. More specific packets may
add fields, but must preserve these required fields when applicable:

```text
COMMON_NLE_PACKET_FIELDS
target_id:
checkpoint_id:
phase:
lane:
baseline_tag:
baseline_commit:
baseline_build:
current_commit:
current_version_build:
device_id:
dirty_state_classification:
allowed_files:
forbidden_files:
rollback_point:
owner_exception:
artifact_paths:
commands:
exit_codes:
timestamps:
agent_outputs:
dex_adoption_status:
proved:
partial:
unproved:
```

Activation steps:

1. Record the active goal in the current Codex run when the tool is available.
2. Inspect `git status --short --branch`; if dirty, classify the dirty files as
   `active target docs`, `current checkpoint code`, or `unrelated owner work`.
3. Confirm Jammini routing with `docs/agent_communication/scripts/jammini_watchdog.sh --status`.
4. Create the initial agent set listed in the Agent Creation Protocol.
5. Run `ios/Scripts/run_nle_goal_protocol_preflight.sh` when it exists, so the
   goal docs, sleep guard, route guard, core proof scripts, and generic build are
   checked before broad work starts.
6. Convert the current plan into `NLE_EXECUTION_CHECKPOINT C0`.
7. Do not start broad code migration until C0 has a clean checkpoint or a
   written owner-approved dirty-state exception.

Completion steps:

1. Every required checkpoint from `docs/nle_engine/NLE_EXECUTION_PROTOCOL.md` is either
   complete with proof. A split follow-up counts only if the owner explicitly
   narrows the active goal; otherwise the run is partial, not complete.
2. Every spawned agent output is classified as `채택`, `수정채택`, `보류`, or
   `폐기`.
3. Simulator proof exists for the integrated app.
4. Real-device proof exists for all device-only claims.
5. Final `git diff --stat` is empty or contains only an owner-approved
   release/handoff artifact.
6. The final worktree is clean after the last checkpoint commit/push.
7. A completion audit checkpoint exists and classifies each target-run gate as
   `proved`, `partial`, or `unproved`. Any `partial` or `unproved` device-only
   gate keeps the active run partial unless the owner explicitly narrows the
   target.

## Agent Creation Protocol

For a one-shot target run, agents are not optional. Dex creates a small set of
parallel reviewers before implementation, then creates workers only when write
scopes are disjoint.

Initial explorer agents:

| Agent | Question | Output |
| --- | --- | --- |
| `Architecture Explorer` | Are NLE owners, seams, and file boundaries complete enough to start? | owner map gaps, rollback risks, phase ordering |
| `Validation Explorer` | What build/test/simulation/device proof is required per checkpoint? | proof matrix and skipped-proof risks |
| `Playback Explorer` | How should source FPS, visual cadence, and publish isolation be verified? | hot-path checklist and metric names |
| `Render/Interaction Explorer` | Which 01.00.15 timeline visuals and gestures need guard tests? | UI/UX drift checklist |
| `Export/Preview Geometry Explorer` | Do preview geometry and export/burn-in geometry still share a policy? | preview/export parity gaps |
| `Codec Explorer` | How should TaptionEncoder AV1 -> H.265 route architecture enter Taption? | route owner boundaries and license gates |
| `QA Evidence Explorer` | What false-done cases must block completion? | stale log, deleted test, reduced suite, and missing artifact audit |
| `Device Log Analyst` | Are current iPad logs correlated with the current build, device, and playback window? | latest log path, stale-log rejection, metric summary |

Worker agents may start only after C0 when:

- each worker owns a disjoint lane and file set;
- each worker receives forbidden file/path rules;
- each worker receives required proof commands;
- Dex has a merge order and rollback point;
- no worker is allowed to commit, push, release, or upload.

Jammini should receive one physical handoff packet per checkpoint. If
`worker_handoff_conversation_id` is blank, Jammini chat ACK is not treated as a
live route; Dex may still use physical handoff files and Codex subagents.

## Phase Gates

### G0. Baseline Freeze

- Pin `v01.00.15` as the visible behavior baseline.
- List the exact UI/UX contracts that must not drift.
- Capture current dirty-state risks separately from the target architecture.
- Any current build/test/log claim is classified as `proved`, `partial`,
  `stale`, or `unproved`.

### G1. Owner Map

- Map existing files into NLE owners.
- No owner may secretly mutate another owner's state on a high-frequency tick.
- Produce a "current owner map" before broad code movement.

### G2. Seam Introduction

- Introduce compatibility seams behind existing APIs.
- Existing UI should still behave like 01.00.15 after each seam.
- Do not move multiple owner boundaries in one patch unless each has separate
  evidence.

### G3. Hot-Path Isolation

- AVPlayer observation follows source FPS.
- Playback visual time does not publish through full `videoState` every tick.
- Active subtitle lookup uses an index or binary search.
- Playhead X uses a frame-to-X cache or equivalent O(1) coordinate path.
- Static timeline chrome and dynamic playhead/guide overlays are separated.

### G4. Interaction Transaction Split

- Boundary resize, overwrite, diamond drag, and whole-segment move use preview
  transactions during touch.
- Document mutation, undo, autosave, index rebuild, and cache rebuild happen at
  semantic commit points.
- Text focus and keyboard owner do not remount on playback boundary crossing.

### G5. Device Proof

- Run focused unit/build proof first.
- Then use connected iPad logs/screenshot proof for behavior and performance.
- Required iPad fields include `source_fps`, `observer_fps`, display cadence,
  CPU p95, frame-drop evidence, keyboard/focus lifecycle count, render/static
  cache rebuild count, SwiftUI publish count, owner-boundary traces, and manual
  visual proof for segment border/fill/playhead tail.
- Manual visual proof is structured evidence, not a loose screenshot. The
  `docs/validation_evidence/nle_real_device_visual_proof.json` manifest must be real
  device only, current `HEAD`, and must include screenshot + analysis + reviewer
  evidence for `segment_fill_border`, `playhead_tail`,
  `resize_dashed_preview`, `move_guide`, `arrow_diamond_handles`, and
  `keyboard_focus_edit_mode`. Each screenshot/analysis ref must be a local,
  non-simulator file with matching SHA-256 metadata, and proof-relevant runtime
  or proof-runner files must not be dirty when the manifest is audited.

### G6. Media Codec Route Owner

- Add `MediaCodecRouteOwner` as the extensible source-codec lane.
- First lane is AV1 input to H.265 / HEVC output.
- If AV1 hardware decode is unavailable, select software decode.
- If HEVC hardware encode is unavailable or unsuitable, select software HEVC
  encode.
- Output video codec remains H.265 / HEVC; output containers stay MP4/MOV until
  company policy changes.
- Future codecs are added as route rows and HW/SW implementations, not ad hoc
  branches.

## Parallel Agent Protocol

Parallel work is required for this goal, but only with explicit ownership and
evidence boundaries.

### Dex

- Final owner for patch integration, conflict resolution, validation, release,
  commit, push, and owner-facing reporting.
- May spawn multiple Codex subagents for disjoint work.
- Must not accept Jammini or subagent claims without artifacts.
- Must classify every support result as `채택`, `수정채택`, `보류`, or `폐기`.

### Jammini

- Default bounded support delegate.
- Produces physical handoff files under `docs/agent_communication/sentinel/handoffs/*.md`.
- Chat `ACK/WORKING/DONE` is only a signal; physical handoff plus Dex review is
  the source of truth.
- Good Jammini slices:
  - owner-map review
  - false-confidence audit
  - real-device log field analysis
  - UI/UX drift checklist
  - test gap list
  - architecture risk note

### Codex Subagents

Dex may create multiple subagents when the owner requests parallel agent work
or when the NLE goal needs independent validation.

Use subagents for:

- `Architecture Explorer`: owner boundaries, dependency direction, rollback
  risk.
- `Playback/Clock Explorer`: source FPS observer, visual clock, publish
  isolation, 120Hz cadence.
- `Render Surface Explorer`: static/dynamic split, pixel alignment, line blur,
  retained 2D surface options.
- `Interaction Explorer`: resize, overwrite, diamond, move transaction
  behavior.
- `Text Focus Explorer`: keyboard, live editor, focus retention, playback
  boundary crossing.
- `QA Evidence Explorer`: test count, deleted tests, stale logs, missing
  xcresult, iPad proof gaps.
- `Device Log Analyst`: latest iCloud/app-container logs and metric summaries.

Use workers only when write scopes are disjoint. Each worker must be told:

- the exact files or modules it owns;
- that other agents may be editing nearby files;
- not to revert unrelated changes;
- not to commit, push, release, or upload;
- what evidence it must return.

## Dispatch Matrix

| Track | Primary owner | Safe parallel delegate | Write overlap rule |
| --- | --- | --- | --- |
| Media/session | Dex or worker | Architecture Explorer | no timeline UI edits |
| Playback clock | Dex or worker | Playback/Clock Explorer | no text focus edits |
| Render surface | Dex or worker | Render Surface Explorer | no gesture semantics edits |
| Interaction transaction | Dex or worker | Interaction Explorer | no render backend rewrites |
| Text focus | Dex or worker | Text Focus Explorer | no playback timing edits |
| Document/index/cache | Dex or worker | Architecture + QA | no UI behavior changes |
| Export parity | Dex or worker | Architecture Explorer | no live-editor mutation |
| Diagnostics | Dex or worker | QA Evidence Explorer | no hot-path logging without throttle |
| Media codec routes | Dex or worker | Codec Agent + QA | no timeline UI or export UI redesign |

## Evidence Ledger

Every NLE batch must leave an evidence ledger in a dedicated handoff/checkpoint
file. Live remaining NLE action items stay in `docs/planning_queue/ACTION_ITEMS.md`; plan and
proof context stays in `docs/nle_engine/optimize.md`.

```text
NLE_CHECKPOINT
phase:
owner:
changed_files:
support_agents:
jammini_handoffs:
subagent_results:
tests_run:
device_logs:
manual_artifacts:
proved:
partial:
unproved:
next_gate:
```

`docs/quality_validation/test_result.md` records validation results only after the command or
device proof actually happened. It must not repeat unverified subagent claims
as truth.

## Proof Guard Preservation

The NLE transition may delete old Metal/candidate code, but it must not delete
the proof gates that prevented false success. If an old guard is removed, an
equivalent or stronger replacement must land in the same batch.

Proof guards that need replacement before completion can be claimed include:

- device timeline log analyzers with minimum playback-sample checks;
- stale launch-only log rejection;
- backend/source-FPS/display-cadence drift checks;
- render-packet or render-surface pixel/chrome tests;
- timeline static-cache rebuild and block-cache proof;
- playback/edit sync and text-focus lifecycle tests;
- diagnostics throttle tests that prove logging is not a hot-path cost.

Current replacement:

- C10 restores `ios/Scripts/analyze_device_timeline_log.py` and
  `ios/Scripts/test_analyze_device_timeline_log.py` as the active NLE device
  timeline proof guard. The guard is script/test proof only until a current
  real-device log is collected.

Deleting or shrinking tests is allowed only when the old tested component is
removed and the new owner has equivalent focused proof. Report old test count,
new test count, deleted files, replacement files, and fresh artifacts.

## False-Done Rules

The following are not completion proof:

- a missing or inaccessible `walkthrough.md`;
- a Teamwork/Jammini message that says all tests passed without logs;
- a reduced test target reported as full-suite pass;
- deleted analyzers/tests without equivalent replacements;
- a build success reported as UI/UX behavior proof;
- TestFlight `VALID` reported as performance proof;
- connected-device install/launch reported as playback proof;
- iCloud logs from an older app build reported as current proof;
- screenshot visual judgment without owner-path/log correlation for timeline
  regressions.

## Stop Or Split Conditions

Pause and split the work when:

- visible 01.00.15 UI/UX behavior changes;
- two agents need to edit the same owner files;
- a performance patch requires deleting tests;
- real iPad evidence contradicts simulator proof;
- AVPlayer observer cadence rises to display cadence for 30/60fps media;
- keyboard/text focus churn increases around playback boundary crossing;
- `git diff --stat` shows broad unrelated churn.

## Completion Criteria

The Complete NLE Transition is not complete until:

- all core owners exist as explicit seams or modules;
- high-frequency playback no longer invalidates the full SwiftUI editor tree;
- timeline static and dynamic layers are separated;
- active subtitle lookup is indexed;
- frame-to-X or equivalent O(1) coordinate lookup is in the playback hot path;
- text focus owner is stable through playback boundary crossings;
- `MediaCodecRouteOwner` can route AV1 input to H.265 / HEVC output and keeps
  future source codecs additive through the same route model;
- AV1 route wording matches the current product path. Compatibility transcode to
  HEVC must not be reported as direct original-AV1 editor playback;
- SwiftVLC/libVLC or any future software-codec runtime dependency passes the
  software codec release gate: app notice, binary-size review, App Store
  review-risk review, and connected-device proof;
- iPad Pro keeps max visual cadence without AVPlayer observer overdrive;
- real-device logs prove display cadence and AVPlayer observer cadence are
  decoupled whenever source FPS is below device display FPS;
- CPU/frame-drop metrics improve on real iPad versus the known broken build 73
  range;
- 01.00.15 UI/UX behavior is proven unchanged through focused tests and manual
  device artifacts;
- Dex has reviewed and classified every Jammini/subagent artifact.
