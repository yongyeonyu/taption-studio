# FINALiER (internal codename: Taption)

## Product invariants

- Public product name is FINALiER (exact casing). Internal identifiers keep the
  Taption codename: bundle ID, iCloud container, module/type/target names, repo
  paths and skill names. Change only user-visible copy; run
  `python3 ios/Scripts/inventory_app_brand.py --check` to find legacy names.
- Product contract: `docs/product_behavior/PRODUCT_DEFINITION.md`.
- iPad and iPhone share lossless project data, edit meaning and export semantics.
  Preserve source FPS, frame boundaries, subtitle timing and original media.
- Shipping copy uses the localization catalog with English as its source.
  Korean public releases require authored Korean copy. Use normal Korean spacing.
- Icon controls stay icon-only: no visible captions, tooltips or helper lines
  that explain what a button does (bottom menu, tab bar, toolbars). Meaning goes
  in the accessibility label/hint and in Help, never in on-screen chrome.
- App UI uses `TaptionThemeKit` semantic/component tokens through app adapters.
  Exact frame/gesture geometry does not belong in the visual token catalog.
- Publish visible post-cache state before the owning main-actor callback returns.
  During gestures, update every input frame; commit document/undo/save once on
  release. Never improve a timing metric by freezing or desynchronizing surfaces.
- Preserve memory/thermal limits, task expiration and data integrity. Define new
  feature state/runtime/persistence owners in
  `docs/project_reference/FEATURE_BOUNDARIES.md`; do not put them in
  `ContentViewModel` merely because it composes the feature.

## Execution and scope

- Follow the user's current global working principles. Address 대표님 in polite
  Korean; report results, evidence and remaining limits concisely.
- Track each request by a ten-character ID in its `ios/Reports/<ID>/result.md`
  (cause, solution, acceptance criteria, evidence). There is no root queue file.
  An explicit 실행/수정/재구성/ㄱㄱ/전체 진행 instruction authorizes its scope;
  do not wait for a second magic phrase or approval.
- Start with `git status --short --branch`. Use the closest owner and focused
  tests in `docs/project_reference/CODEMAP.md`; read only the relevant section.
- Current files and current-session evidence outrank memory and dated handoffs.
  Unknown failures: reproduce, list competing causes, make the cheapest
  distinguishing measurement. Read history only when current evidence is insufficient.
- Derive a path/symbol allowlist before editing. Preserve unrelated dirty work;
  do not expand UI, behavior, data, architecture or test expectations beyond the
  request. Report the exact paths/reason before editing another unapproved owner.
- No unsolicited refactoring, renaming, reformatting, packages or cleanup.
  Compare final changed paths with the allowlist; never stage an unexpected path.
- Do not create temporary branches/worktrees without permission. Main commits,
  staging, push, merge, branch deletion and worktree cleanup require an explicit
  request. Existing authorization persists. Verify real GitHub protection/CI
  before claiming it exists; never bypass it.
- Keep an approved change set together. Use a PR only when requested or when
  its branch workflow is authorized; do not force an unapproved branch to proceed.
- Parallelize only independent work with disjoint ownership. Use Luna, never SOL
  or fast mode; Fable 5.1 (`claude-fable-5-1`) is also allowed for agents. Keep timeline core under one writer. Pass bounded files/goals/
  constraints instead of the entire conversation; do not create coordination timers.
- Freeze participating writers before building. A failed build is retried only
  after its specific cause or prerequisite changes; preserve other sessions' locks.
- Before using Claude Code, follow its repo wrappers and enable both `caveman`
  and `ponytail`; report unavailable prerequisites before delegation.

## Read workflows on demand

Select only the skills needed for the current work under `.agents/skills/`.
Read a selected `SKILL.md` completely on first use. Reuse it in this conversation
unless it changed or the evidence is insufficient; do not preload the catalog,
linked documents, old logs or unrelated skills.

| Work | Skill |
|---|---|
| Resume unfinished work / 이어가기 프로토콜 | `taption-resume-work` |
| Timeline, subtitle, playback, gestures, trim, keyboard | `taption-edit-timeline` |
| Avatar/emoticon packs | `taption-avatar-pack` |
| STT, VAD, speaker, Voice, TTS, AI models/licenses | `taption-speech-ai` |
| Tests, builds, logs, xcresult and evidence verdicts | `taption-validate-change` |
| Candidate version/build and release note | `taption-release-version` |
| Physical install, readback and runtime proof | `taption-device-handoff` |
| Development docs, AGENTS and repo skills | `taption-maintain-docs` |
| Shipping/accessibility copy | `taption-localize-ui` |

## Xcode 27

- Xcode 27 is supported. Lifetimes/StrictConcurrency diagnostics alone do not
  establish dependency incompatibility. Never patch `SourcePackages` or
  `Package.resolved` to bypass compilation.
- A bare agent invocation can select swift-collections' Swift 6 manifest while
  omitting the `Lifetimes` feature, then surface follow-on StrictConcurrency
  diagnostics in WhisperKit. Treat that sequence as a missing Taption build
  compatibility configuration. Inspect the expanded compile command before
  diagnosing the app source, dependency graph or installed Xcode.
- Device Debug: `ios/Scripts/build_xcode27_device.sh <device-udid>` owns the lock
  and builds `-O`; an `-Onone` device app overflows the 1 MB main stack.
- Archive: acquire `ios/Scripts/build_lock.sh`, then run
  `ios/Scripts/archive_testflight.sh`. Every other Xcode build/test must acquire
  and release the same owner-aware lock. Never replace it with a bare mkdir lock.
- Direct calls retain `SWIFT_VERSION=5` and all flags:
  `-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex`.
  Disable the device Debug index store. Check expanded compiler arguments before
  proposing a downgrade, dependency update or compatibility workaround.

## Evidence and delivery

- Default app UI and runtime testing to a connected physical device through
  `devicectl` (install, launch with the internal-channel seams, screenshot and
  log capture) plus named XCUITests run against the device id. Use Device Hub
  only when the owner asks for it or a hands-on touch gate needs it. Follow
  `taption-device-handoff` for execution and unavailable-device fallbacks;
  focused unit tests and builds remain separate proof surfaces.
- Keep source/build, install/readback, named-test execution, physical observation
  and App Store state separate. No later gate follows merely from an earlier one.
- Preserve exact Swift Testing selectors, including `()`. Confirm every requested
  selector appears in the xcresult; a passing aggregate can hide unmatched tests.
- Store large logs in `ios/Reports/`; return only errors, summaries and required
  ranges. Reuse a running session handle, and wait meaningfully instead of
  repeated status calls. Do not rerun passed tests without changes or new risk.
- Cut a new candidate version only after source freeze and immediately before
  authorized physical/distribution work; use the version and device skills.
- Upload requires explicit authorization. TestFlight delivery includes processing,
  the designated Internal group's build/tester visibility, and separate device
  install/launch/behavior evidence. Archive approval alone does not authorize upload.
- The trigger phrase "테스트플라이트 연결해서 빌드업해" means
  `ios/Scripts/build_testflight.sh --authorized`: pre-flight → archive → export →
  upload → verify → evidence. `--authorized` *is* the authorization; without it the
  run stops after a verified IPA. Credentials resolve only through
  `ios/Config/AppStoreConnect.json`, and **never judge an `altool` step by its exit
  status — it returns 0 on a 401**. The Issuer ID is opaque: copy it byte for
  byte, never "normalise" it, and treat a mismatch with
  `~/.appstoreconnect/issuer-id.txt` as a stop. See
  `docs/project_reference/TESTFLIGHT_PIPELINE.md`.
- Keep remaining gates and evidence links in the request's `ios/Reports/<ID>/`
  report and the active release note. Do not close physical/listening gates with
  simulator or numeric evidence. Do not create per-chat handoff files.
- `docs/` holds current contracts, durable unfinished `ACTION_ITEMS.md` and one
  active release note. Procedures/references belong in the relevant skill;
  generated fixtures, logs and previews belong in `ios/Reports/` or active `handoff/`.
- Documentation-only work needs no Xcode build. Preserve source, user records,
  evidence and active artifacts; clean only verified regenerable, inactive output
  owned by this run. No blanket cache purge, trash emptying or destructive Git recovery.
