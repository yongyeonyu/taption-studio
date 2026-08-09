# AGENTS.md

## Product

- Taption is a touch-first subtitle editor built on a single-video-track NLE.
- Public behavior is shared across iPad and iPhone; only layout and resource
  tuning may differ.
- User-visible app strings are English. Korean menu names in discussion use
  normal spacing such as `자동 자막` and `영상 분석`.
- Source FPS, frame boundaries, subtitle timing, project data and export output
  must remain exact.

## Conversation

- Address the user as `대표님` and use polite Korean.
- Lead with the result. Keep progress updates short and evidence-based.
- Ask only blocking questions.
- Queue successive Taption change requests until the user says
  `한 번에 실행해` or `전체 진행`; then deduplicate and execute the batch.
- In a fresh chat, `Taption 이어서`, `새 채팅 이어서` or
  `이어가기 프로토콜 실행` invokes `$taption-resume-work`. Recover from the
  repository and live evidence; do not require a pasted chat summary or create
  a per-chat handoff file.

## Before changing anything

- Run `git status --short --branch` and preserve unrelated dirty work.
- Read the current request, then only the closest owner and focused tests in
  `docs/project_reference/CODEMAP.md`.
- Inspect current source and evidence before theorizing.
- Make the smallest complete change and run the smallest proof that can
  validate it.
- For unknown-cause bugs, use
  `reproduce -> competing hypotheses -> cheapest distinguishing measurement`.
- Current code and current-session evidence outrank prose and remembered
  history.

## Change-scope firewall

- Treat the approved request or batch as a closed change set. Do not alter UI,
  behavior, data, or test expectations outside it, including seemingly helpful
  fixes.
- Before the first edit, derive a change allowlist from the closest `CODEMAP`
  owner and edit only those paths and symbols. If a complete fix requires
  another owner or file, stop before editing it and report the exact reason and
  paths for owner approval.
- Without an explicit request, do not refactor, rename, reformat, deduplicate,
  modernize, move files, create folders or packages, or update unrelated failing
  tests. A folder or package boundary is architecture, not permission to widen
  scope.
- Before handoff, compare `git diff --name-only` with the allowlist and report
  every changed path against a requested item. Never stage or commit an
  unexpected path.

## Repository skills

Codex discovers task workflows under `.agents/skills/`. Use every matching
skill; combine only the skills required by the request.

| Task | Skill |
|---|---|
| Continue interrupted or prior work | `$taption-resume-work` |
| Timeline, subtitle, playback, drag, pinch, trim or keyboard work | `$taption-edit-timeline` |
| Avatar or emoticon pack generation, normalization or review | `$taption-avatar-pack` |
| STT, VAD, speaker, Voice, TTS, AI model or license work | `$taption-speech-ai` |
| Tests, build, logs, xcresult, device proof or verdict | `$taption-validate-change` |
| Version/build bump or release candidate | `$taption-release-version` |
| KPD↔Dex or physical-device handoff | `$taption-device-handoff` |
| Development docs, AGENTS or repo skills | `$taption-maintain-docs` |
| User-visible or accessibility copy | `$taption-localize-ui` |

Read the selected `SKILL.md` completely before acting. Do not preload unrelated
product documents or skills.

## External coding agents

- Before using Claude Code in this repository, install and enable both the
  `caveman` plugin for concise output and the `ponytail` plugin for minimal-code
  implementations. If either plugin is unavailable, report that fact before
  delegating work to Claude Code.
- Apply the same intent to every coding agent: keep reports concise and prefer
  the smallest complete implementation, without trading away correctness,
  frame accuracy, tests or required runtime evidence merely to reduce tokens or
  line count.

## Next work (owner handoff, build 39 device pass, 2026-08-06)

Owner installed `7cc4eedee` on the iPad and reported: 비디오 세로 드래그 OK, 영상 정보
OK, 루마퓨전 OK, 자막 스타일 OK. Two defects remain open. Do not re-fix the
verified items.

### 0. Build provenance in the log is a lie — fix before the next capture

`ios/Taption/Core/Common/BuildInfo.swift:10` pins `commitSHA = "c2e75c1"` and
`sourceDate = "2026-07-12"` as hand-maintained constants. Every log captured since
then — including the build-39 waveform captures — carries that stale SHA, so no
device log can prove which source produced it. Make it automatic (build-phase script
writing the real SHA) or at minimum correct it in the same change as the
instrumentation below; otherwise the next debugging cycle inherits the same
unfalsifiable evidence.

### 1. Waveform still wrong after zoom — instrument first, fix second

Owner: "웨이브폼 - NG, 이거 로그 최대한 추가해줘. 디버깅이 안되네." Three fixes have
now failed to close this family, and the owner cannot debug it from the log.
**Treat logging as the deliverable, not a step toward one.**

Already landed (do not repeat): per-stream settle hold; present-until-replaced
(`WaveformRetainedPagePlan.presentsCurrentGeometry`, Metal stays visible while a
retained page cannot present); `staleContentTransform(pageGeometry:currentGeometry:)`
anchoring a stale page to `TimelineFrameXTransform` (engine `01.06.00`); raster-safe
ruler window. Each was proved by unit tests and each left a visible defect on device,
so the gap is between the proven policies and what actually reaches the screen.

Measured from the newest capture (`TaptionLogs-20260806-013246.txt.gz`, 00.00.38 (39),
iPadOS 26.5.2, 10,102 rows) — this is what the current instrumentation can and cannot
say. It can say: 8 zooms, **7 of them replaced the page mid-gesture**; 9 stale-page
intervals in the session, longest **2.158 s**, 16 stale rows; `renderer=none` and
uncovered-viewport both **0**, so nothing recorded a total blank; Metal held the real
pixels for most of it and returned within **31.6–81.8 ms** on the 3 occasions the
retained page went stale. It cannot say which of the two suspects below is acting,
because the page's and the live `pointsPerFrame`, the resolved transform, the visible
frame range and the tracker owner are all absent. That gap is the deliverable.

Add bounded per-gesture telemetry that makes the on-screen geometry reconstructible
without the device in hand: for every presented waveform frame during a gesture,
the page's own geometry (content width, pointsPerFrame, originX, raster generation),
the live geometry it is being presented under, the resolved transform (scaleX,
translationX, anchorPoint), which surface actually holds the pixels (Metal scene /
retained SwiftUI page / legacy Canvas), and the frame span the viewport should be
showing per the canonical mapping. Sample on state change plus a bounded cadence
during the gesture — enough to plot the drift, not a per-frame firehose. The test
is: from one device log, a reader can say which surface was showing which frames at
which scale, and where that diverged from the ruler.

Then reproduce from that evidence. Suspects not yet excluded: the two independent
`WaveformRetainedPageRefillDirectionTracker` instances for one lane (`WaveformPanelView`
vs `TimelineRetainedContentTranslationHost`) sampling at different cadences, and
`TimelineRetainedContentRoot`'s `.offset(-originX)`/`.clipped()` window composing with
the new transform.

### 2. Diamond handles — edit mode only

Owner: "일반 모드 ok, 편집모드 NG." Normal mode was fixed by routing the localized
playback highlight's stroke through `SubtitleLaneBasePresentationOwnerPolicy`
`.swiftUIPageDrawsSegmentOutline`, so the retained lane owns both stroke and diamonds.
Edit mode takes a different ownership path — find which layer draws the segment
outline there and whether `swiftUIPageOwnsDiamondPixels` is false while the page still
strokes. Same acceptance as normal mode: full-strength diamond, in front of its
segment's highlight border, identical glyph in both lanes.

### Open items not yet scheduled

- `PlayheadKnobShapePolicy` returns `.square` while `TrackpadShuttleAudioAndKnobShapeTests`
  expects `.circle` (precise scrub 0.5, shuttle 0) — decide which side is right.
- Speaker recognition separates two similar female voices poorly. Needs a device log
  captured right after a run; `separation_confidence`, `cluster_score`,
  `minority_window_share` and the FluidAudio vs built-in comparison are the inputs.
- `video_info_opened` still logs from `videoState.details`, so a reopened project
  prints empty fields even though the card is now correct; the upstream fix is a
  details-only sweep during project open.

## Universal safety

- Search with `rg` and edit narrowly. Do not rewrite unrelated files or clean
  another session's work.
- Do not use destructive Git recovery commands unless the user explicitly
  requests them.
- Staging, commit, push, merge, branch deletion and worktree cleanup require
  the user's explicit request.
- Serialize every Xcode build through `ios/Scripts/build_lock.sh`; never use a
  bare `mkdir` lock. Clean only build output created by the current run.
- Use parallel work only for independent tasks with disjoint file ownership.
  Timeline-core surgery stays single-track.
- Do not create recurring coordination machinery.
- Do not inspect Git history or GitHub discussion unless current source,
  current documents and current evidence cannot answer the task.

## Universal implementation rules

- Do not change established UI/UX beyond the owner's explicit behavior.
- During gestures, update transient visible state on every input frame and
  commit document, undo and save state once on release.
- A user-visible mutation must publish its post-cache state before the owning
  main-actor input callback returns. Never defer visibility to a later gesture,
  tap, timer or unrelated UX event.
- Do not accept performance gains that freeze or desynchronize visible
  surfaces.
- Respect memory pressure, thermal safety, task expiration and data integrity.
- A new SDK or resource-policy change must preserve the documented device
  contract or be proposed to the owner first.

## Evidence and documentation

- Keep source/build, install, readback, named-test execution, physical
  observation and App Store state as separate facts.
- Generated evidence belongs under `ios/Reports/` or the active `handoff/`
  cycle.
- `docs/` contains current contracts, unfinished work and exactly one active
  release note. Procedures and research/legal references belong in the matching
  repository skill; completed history remains in Git.
- Do not store generated design previews, benchmark output, logs or test
  fixtures under `docs/`.
- Documentation-only changes do not require an Xcode build.
