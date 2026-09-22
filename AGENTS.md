# AGENTS.md

## Product

- Taption is a local-first mobile subtitle production studio. The complete
  product definition is owned by
  `docs/product_behavior/PRODUCT_DEFINITION.md`.
- Project data, edit meaning, frame truth and export semantics are shared across
  iPad and iPhone. Layout, resource tuning and exposed editing surfaces may
  differ by device when every project remains losslessly interoperable.
- English is the stable source language for user-visible copy. Every shipping
  string must use the localization catalog, and a paid Korean public release
  requires authored and reviewed Korean copy instead of runtime translation.
  Korean menu names in discussion use normal spacing such as `자동 자막` and
  `영상 분석`.
- Source FPS, frame boundaries, subtitle timing, project data and export output
  must remain exact.

## Conversation

- Address the user as `대표님` and use polite Korean.
- Lead with the result. Keep progress updates short and evidence-based.
- Ask only blocking questions.
- Queue successive Taption change requests until the user says
  `한 번에 실행해` or `전체 진행`; then deduplicate and execute the batch.
- In a fresh chat, `Taption 이어서`, `새 채팅 이어서` or
  `이어가기 프로토콜 실행` invokes `$taption-resume-work`. Read `temp.md`
  first when it exists, then recover durable work and current facts from the
  repository and live evidence; do not require a pasted chat summary or create
  a per-chat handoff file.

## Before changing anything

- Run `git status --short --branch` and preserve unrelated dirty work.
- Read the current request, then only the closest owner and focused tests in
  `docs/project_reference/CODEMAP.md`.
- Inspect current source and evidence before theorizing.
- Derive the live SHA, app version, build, release note and PR state from their
  current owners. Never promote a dated handoff label into current fact.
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
| Physical-device install, readback or verification handoff | `$taption-device-handoff` |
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

## Branch and pull-request workflow

- Keep one approved task or batch on one topic branch and in one pull request.
  Do not mix unrelated fixes, cleanup or experiments into that branch or PR.
- Use an isolated branch and worktree plus a Draft PR by default for runtime
  bugs, performance work, architecture or data-model changes, new features,
  dependency changes, or edits crossing multiple `CODEMAP` owners. A direct
  `main` commit is allowed only when the owner explicitly requests it; small
  documentation or copy-only changes do not require a PR when directly
  authorized.
- Keep `main` unchanged until the PR's changed paths match the approved
  allowlist, focused tests or CI have run, required runtime evidence is stated,
  and remaining evidence gaps are visible. Never merge a PR without explicit
  owner approval.
- Before PR handoff, report the changed owners and paths, behavior and data
  impact, validation results, device-only gates, and rollback boundary. A
  second-agent review may inspect the PR but must not silently expand its scope.
- Parallel coding work uses separate worktrees, topic branches and PRs with
  disjoint file ownership. Do not let multiple agents edit the same timeline
  core or shared worktree concurrently.
- Branch protection and required CI are GitHub repository settings. Verify
  their actual state before describing `main` as protected or a check as
  required; agent instructions alone do not establish either control.

## Universal safety

- Search with `rg` and edit narrowly. Do not rewrite unrelated files or clean
  another session's work.
- Do not use destructive Git recovery commands unless the user explicitly
  requests them.
- Staging, commit, push, merge, branch deletion and worktree cleanup require
  the user's explicit request.
- TestFlight or App Store Connect upload is an external write and requires an
  explicit owner request. Archive or export approval alone does not authorize
  upload.
- Serialize every Xcode build through `ios/Scripts/build_lock.sh`; never use a
  bare `mkdir` lock. Clean only build output created by the current run.
- Use parallel work only for independent tasks with disjoint file ownership.
  Timeline-core surgery stays single-track.
- Do not create recurring coordination machinery.
- Do not inspect Git history or GitHub discussion unless current source,
  current documents and current evidence cannot answer the task.

## Xcode 27 build compatibility

- Xcode 27 is a supported Taption toolchain. Build 236 was archived, exported
  and accepted by TestFlight from clean source SHA `5d4fbbd2dd29` without
  editing dependency source or `Package.resolved`.
- A default Xcode 27 invocation can select the Swift 6 package manifest in
  `swift-collections` while compiling compiler-6.2 lifetime-gated code without
  the `Lifetimes` feature. Follow-on diagnostics can then appear in
  WhisperKit/argmax under `StrictConcurrency`. These errors do not by
  themselves prove that Xcode 27 or the dependency graph is incompatible.
- For a physical-device Debug build, use
  `ios/Scripts/build_xcode27_device.sh <device-udid>`. It owns the build lock
  and applies the validated compatibility settings.
- For a Release archive, acquire `ios/Scripts/build_lock.sh` and run
  `ios/Scripts/archive_testflight.sh`. The archive script applies the same
  Swift compatibility settings and allows explicit environment overrides.
- If a direct `xcodebuild` call is unavoidable, preserve `SWIFT_VERSION=5` and
  the complete flag set `-Xfrontend -disable-sandbox -Xfrontend
  -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex`.
  Disable the index store for the device Debug lane.
- Before recommending an Xcode downgrade, dependency update or cached package
  edit, inspect the expanded compile command and confirm it contains
  `-swift-version 5`, `-enable-experimental-feature Lifetimes`,
  `-enable-bare-slash-regex` and `-disable-sandbox`. Never patch
  `SourcePackages` as a build workaround.

## Universal implementation rules

- Do not change established UI/UX beyond the owner's explicit behavior.
- New or modified app-owned UI must consume `TaptionThemeKit` semantic or
  component tokens through the app adapters. Do not consume primitive tokens,
  add repeated visual literals, or move exact timeline/frame/gesture geometry
  into the visual token catalog.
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
- Before implementing a net-new feature, define its state, coordinator,
  runtime and persistence owners under
  `docs/project_reference/FEATURE_BOUNDARIES.md`. `ContentViewModel` may compose
  that feature but must not become its state machine, cache, job lifecycle or
  persistence owner.

## Evidence and documentation

- Keep source/build, install, readback, named-test execution, physical
  observation and App Store state as separate facts.
- Keep upload acceptance, App Store Connect processing validity, tester
  visibility, device installation and physical verification as separate facts.
- Generated evidence belongs under `ios/Reports/` or the active `handoff/`
  cycle.
- `docs/` contains current contracts, unfinished work and exactly one active
  release note. Procedures and research/legal references belong in the matching
  repository skill; completed history remains in Git.
- Read immediate work and temporary stabilization priorities from the current
  request and current-session evidence. Put only durable unfinished outcomes in
  `ACTION_ITEMS.md`; never place a dated build handoff in this file.
- Do not store generated design previews, benchmark output, logs or test
  fixtures under `docs/`.
- Documentation-only changes do not require an Xcode build.
