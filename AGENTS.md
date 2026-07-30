# AGENTS.md

## Product

- Taption is a touch-first subtitle editor built on a single-video-track NLE.
- Public behavior is shared across iPad and iPhone; only layout may differ.
- User-visible app strings are English. Korean menu names in discussion use
  normal spacing such as `자동 자막` and `영상 분석`.
- Source FPS, frame boundaries, subtitle timing, project data and export output
  must remain exact.

## Conversation

- Address the user as `대표님` and use polite Korean.
- Lead with the result. Keep progress updates short and evidence-based.
- Ask only blocking questions. When choices are required, use concise
  multiple-choice options.

## Workflow

- Work directly in this repository. Parallel tracks are allowed only for
  independent work with disjoint file ownership (owner decision 2026-07-29);
  timeline-core surgery stays single-track. Builds must serialize through
  `ios/Scripts/build_lock.sh` (`taption_build_lock_acquire`; the lock records
  `owner.pid` and dead owners are safely reclaimed — do not reintroduce a
  bare mkdir lock). Clean your own DerivedData after building: concurrent
  builds have filled the volume and put every shell into an ENOSPC deadlock.
  Do not create recurring coordination machinery.
- Do not read historical Git content unless the current task cannot be solved
  from current code, current logs and the core documents below.

## Start every task

1. Run `git status --short --branch`.
2. Preserve unrelated dirty changes.
3. Read the user's current request, then only the closest owner in
   `docs/project_reference/CODEMAP.md`.
4. Inspect current artifacts before theorizing: screenshot, selected file,
   current iPad log, app-container log, xcresult or report.
5. Make the smallest complete change and run the smallest proof that can
   validate it.

Tiny answers and single commands do not need a plan. Unknown-cause bugs use
`reproduce -> competing hypotheses -> cheapest distinguishing measurement`.

## New-chat continuation protocol

When the user says `이전 작업 이어서`, `새 채팅 이어서` or
`이어가기 프로토콜 실행`, continue from repository truth instead of asking
for a pasted chat summary:

1. Run `git status --short --branch`, then record `HEAD`, `origin/main` and the
   live `AppVersion.current`. Dirty files are active user work; preserve them.
2. Read unfinished work from `KPD_OWNER_DIRECTIVES.md` (live tracker: present =
   unfinished, completed items are deleted on commit) and `ACTION_ITEMS.md`,
   then the closest current owner and focused tests from `CODEMAP.md`. Read
   `VALIDATION.md` only for the proof required by that item and the release
   note matching the live version.
3. Inspect the newest relevant evidence by modification time under
   `ios/Reports/`. For device-log work, also locate the newest iCloud log using
   the command in this file. Never treat an older report as current because its
   filename looks authoritative.
4. Post one short continuation update naming: branch/dirty scope, live version,
   selected unfinished item, newest evidence path and the next distinguishing
   check. Separate remembered context from facts reverified in this session.
5. Resume at the next unproven action. Do not repeat completed work unless the
   source changed, the evidence belongs to another build/session, or the
   required acceptance gate was never proved.
6. Preserve product contracts while diagnosing performance. A faster result
   is invalid if drag/playback stops moving any synchronized surface, subtitle
   text or clip/default-selection border.
7. Before closeout, update only durable current contracts or unfinished work;
   leave generated evidence in `ios/Reports/`. Report code/build, install,
   readback and observed physical behavior as separate facts.

This protocol is the only new-chat handoff mechanism. Do not create per-chat
handoff files, summaries, ledgers or agent prompts in `docs/`. The standing
KPD ↔ Dex coordination files live at the repository root (see next section)
and are not per-chat artifacts.

## KPD ↔ Dex verification handoff

Two sessions share this repository: KPD implements, commits and pushes from
the main tree; Dex verifies on device from its own worktree and never touches
source. The contract lives in `DEX_HANDOFF_PROTOCOL.md` (roles, channels,
bump checklist, verdict discipline, shared-resource rules, shift handover);
Dex-lane operational detail and dated KPD→Dex messages live in
`DEX_HANDOFF_PROMPT.md`. Evidence flows back through `handoff/<version>-
<build>-<UTC>/summary.md`. Non-negotiables, restated because they have each
caused a real incident:

- Only a version-bump commit triggers an install cycle. Code pushed after a
  bump must never be installed under the old label — bump again first.
- `handoff/.last_tested_sha` is written only after a successful, verified
  install.
- Regression calls compare against the known full-suite baseline (~14
  standing failures); source-scanning suites run on the simulator lane.

## Core documents

Read only when relevant:

1. `docs/planning_queue/ACTION_ITEMS.md` — unfinished product work.
2. `docs/project_reference/CODEMAP.md` — current code owners and focused tests.
3. `docs/quality_validation/VALIDATION.md` — proof selection and commands.
4. `docs/project_reference/COMPATIBLE_DEVICES.md` — public device contract.
5. `docs/project_reference/VERSIONING.md` — version/install rules.
6. The release note matching `AppVersion.current`.

`docs/README.md` is only an index. Other repository artifacts are on-demand
technical inputs, not default reading. Old history is available through Git.

## Implementation rules

- Search with `rg`; edit narrowly with `apply_patch`.
- Do not rewrite unrelated files or clean someone else's changes.
- Do not use destructive Git recovery commands unless the user explicitly
  requests them.
- Put every new user-visible menu, button, help, status and accessibility text
  in the matching `Language/screens/*.json` file. Keep `eng` as the required
  base, use the reserved three-letter fields, and run
  `python3 ios/Scripts/build_localization.py check`.
- Do not change UI/UX beyond the owner's stated behavior.
- Keep visible behavior functional before accepting performance gains:
  playback moves the playhead, drag updates the screen, and trim/cut edits
  remain visible and durable.
- During timeline gestures, prefer preview-only state and one model/undo/save
  commit on release. Preview-only means transient visible state still updates
  on every input frame; it never permits release-only rendering. Avoid
  whole-document or whole-waveform work per frame.
- Use cached waveform, subtitle and clip-frame indexes where valid. Preserve
  exact source/project/export truth.
- Memory and CPU may be used aggressively for editor responsiveness, while
  respecting OS memory pressure, thermal safety and data integrity.
- New SDK or resource-policy changes must preserve the device list or clearly
  report a proposed support drop before implementation.

## Product contracts

- **드래그 입력 프레임 전체 표면 실시간 동기화 계약:** 드래그 중 매
  입력 프레임마다 비디오 미리보기, 룰러, 파형, 클립, 자막 블록·텍스트,
  활성 자막 편집기, 선택·하이라이트를 하나의 동일한 프로젝트 프레임으로
  즉시 갱신한다. 손을 뗄 때 일괄 갱신하거나 어느 한 표면만 먼저 움직이는
  동작은 금지한다. 240Hz 성능 목표는 이 계약을 훼손하지 않는 범위에서만
  적용한다.
- The following timeline synchronization contract is absolute in normal mode
  and in edit mode with either the software or external keyboard.
- Drag input-frame full-surface synchronization is a functional prerequisite
  and always outranks the 240 Hz work budget. Every input frame must move the
  video preview, ruler, waveform, clips, subtitle blocks and text, active
  subtitle editor, selection and highlights to one project frame. Updating
  only one surface during the drag or waiting until release for any other
  surface is a functional failure; no performance result from that path may
  pass.
- The complete center playhead (handle and full-height tail) is permanently
  fixed to one shared horizontal center X during playback and every timeline
  navigation, seek, scrub and drag interaction. It must never move away from
  center.
- Playback and timeline navigation move the ruler, waveform, clip segments and
  subtitle segments together underneath the fixed playhead as one timeline
  from the same player timebase and frame-to-X transform.
- During a touch-navigation-widget drag, every input frame updates the subtitle
  segments, active subtitle editor, video preview, waveform and clip segments
  to the same exact project frame. The subtitle and clip containing that frame
  are highlighted immediately; release-only synchronization is a failure.
- During playback at every project time, every visible subtitle segment keeps
  both its block and its internal text. A blank or textless timed subtitle
  segment is a functional failure.
- Clip editing includes cut creation, movement, deletion and leading/trailing
  trim on one video track.
- A selected clip's trim arrows adjust the clip edge and the subtitle touching
  that edge as one undoable operation; unrelated subtitles remain unchanged.
- Saved cut boundaries restore their delete control after project reopen.
- Ruler, waveform, clip and subtitle lanes share one frame-to-X transform,
  including before waveform peaks finish loading.
- At every zoom level, a direct timeline touch or one-finger scrub maps the
  gesture to the exact current project frame and translates the synchronized
  timeline beneath the fixed-center playhead in the same interaction update.
  Moving the playhead away from center is a functional failure.
- During every two-finger zoom input frame, ruler, waveform, clip segments and
  cut-delete controls, subtitle blocks/text, active editor, selection chrome
  and the global overview consume one shared scale around that same fixed
  project frame. The GPU preview must not publish full layout/model scale per
  input, pause playback, leave a stale/ghost surface, or wait for release;
  playback may advance the project frame, and every surface must advance with
  it before the final scale is committed once.
- During that zoom, subtitle segments are newly projected as retained GPU
  vector layers by changing each block's position and bounds width. Scaling a
  rasterized subtitle page or stretching subtitle text, boundary arrows or
  touch chrome is a functional failure; glyph, stroke and hit-target sizes
  remain fixed in screen space while only time-domain segment width changes.
- Clip segments follow the same zoom rule: every input frame reprojects each
  visible clip's vector position and bounds from exact project frames. Clip
  filenames, trim arrows, cut-delete controls, strokes and touch targets keep
  fixed screen-space sizes. Stretching a clip bitmap or leaving old clip
  chrome visible as a trailing/ghost surface is a functional failure.
- Subtitle-boundary and clip-boundary trims keep their destination preview
  visible on every input frame while video, editor, selection, waveform and
  both segment lanes consume the same project frame. A missing, stale or
  release-only trim preview is a functional failure. The document, undo and
  save state still commit exactly once on release.
- Ruler, clip, subtitle and empty global-canvas regions support pan and
  two-finger zoom without losing selection, trim or edit semantics.
- Playback continuously advances the retained project frame from the AVPlayer
  timebase while the playhead X stays fixed; drag and playback timeline motion
  must remain functional before any performance result can pass.
- Video-only Save creates one empty subtitle spanning the media duration.

## Validation

- Keep docs, focused tests, generic build, simulator, physical-device install,
  runtime behavior, archive/upload and App Store state as separate facts.
- Do not claim physical behavior from a build or simulator result.
- Preserve exact parenthesized XCTest selectors and prove executed counts from
  the xcresult.
- Run broad simulator/full suites only when requested or when the change radius
  genuinely requires them.
- Prefer a connected iPad over the simulator when device behavior is in scope.

When the user asks for current device logs, first locate the newest iCloud log:

```bash
find "$HOME/Library/Mobile Documents" -path '*TaptionLogs/TaptionLogs-*.txt*' \
  -type f -print0 2>/dev/null | xargs -0 ls -t | head -1
```

If none exists, collect the current app-container log and report its exact path,
app version/build and session time.

## Version and Git

- The live version truth is `ios/Taption/Core/Common/AppVersion.swift` plus the
  Xcode project settings.
- Installing changed app code on a physical device requires patch `+1` and
  build `+1`, plus a matching release note. Re-running unchanged test bundles
  does not.
- A bump touches four places: `AppVersion.swift`, the project file, the four
  checkpoint literals in `ios/TaptionTests/TaptionTests.swift`, and the
  release note (`# Taption <version> (<build>)` header plus three backtick
  bullets). `Scripts/validate_version.sh` checks all of them.
- The project file's tracked path is lowercase
  `ios/taption.xcodeproj/project.pbxproj`. `git add` with a capitalized path
  silently no-ops on this case-insensitive filesystem and ships a stale
  version — always stage the lowercase path and grep the committed content.
- Validate with `cd ios && Scripts/validate_version.sh`.
- Commit, push, merge, branch deletion and worktree cleanup require the user's
  explicit request.

## Common commands

```bash
git status --short --branch
cd ios && Scripts/check_local_fixtures.sh
cd ios && Scripts/validate_version.sh
cd ios && xcodebuild -project taption.xcodeproj -scheme Taption \
  -destination 'generic/platform=iOS' build -quiet
cd ios && Scripts/list_test_devices.sh
cd ios && Scripts/install_connected_device.sh
```

Logs and generated proof belong under `ios/Reports/`, not in development
documents.

## Documentation maintenance

- `ACTION_ITEMS.md` contains unfinished work only and stays concise.
- Keep one active release note matching the current source version.
- Do not add handoff ledgers, completed-item ledgers, historical snapshots,
  agent prompts or generated logs to `docs/`.
- Update a core document only when its current contract changes.
