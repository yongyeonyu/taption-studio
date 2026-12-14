---
name: taption-resume-work
description: Resume unfinished Taption work from repository truth, live trackers, and newest evidence. Use when the user says 이전 작업 이어서, 새 채팅 이어서, 이어가기 프로토콜 실행, asks to continue an interrupted Taption task, or needs the current unfinished item restored without a pasted chat summary.
---

# Resume Taption work

## Restore current facts

1. Run `git status --short --branch`.
2. Record `HEAD`, the configured upstream and the live values in
   `ios/Taption/Core/Common/AppVersion.swift`. Fetch the configured remote when
   remote comparison, push or candidate admission is relevant. Otherwise keep
   the local tracking ref explicitly unverified; do not fetch merely to resume
   local edits or documentation work.
3. Treat every dirty file as active user work. Do not discard, rewrite, stage or
   clean it unless the current request requires that exact file.
4. If a request's `ios/Reports/<ID>/result.md` exists, read it as the current
   pending queue or an owner-requested new-chat continuation prompt. Treat it
   as routing context; confirm every version, build, delivery and device claim
   from live state. Keep unproved items separate from durable
   `docs/planning_queue/ACTION_ITEMS.md` outcomes and remove an item only after
   its requested proof passes. If the report is absent, do not recreate it
   unless the current request adds a queued item.
5. Treat the current request and current-session evidence as immediate shift
   work and version-label risk; do not require or create a separate handoff
   directive file.
6. Read `docs/planning_queue/ACTION_ITEMS.md` only for durable unfinished work;
   read its last section (remaining work and physical-device tests) when the
   task is a device test or the owner asks what is left.
7. Read only the selected owner's section and focused tests in
   `docs/project_reference/CODEMAP.md`.
8. Read only the proof needed from
   `docs/quality_validation/VALIDATION.md` and the release note matching the
   live version.

For a named request, search its ID/headings and read its sections rather than
dumping all reports or old logs. Read the whole queue only
when the user requests all remaining work. Reuse current-session evidence;
reopen a source only after a change or when an unresolved question requires it.

The explicit current user request outranks trackers. Within trackers, a present
item is unfinished; completed items should already be absent.

## Restore evidence

- Select the newest relevant artifact by modification time under `ios/Reports/`.
- For device work, inspect the newest completed `handoff/*/summary.md`; treat a
  cycle without its final summary as incomplete. If no completed handoff cycle
  exists, use the matching release note and newest
  `ios/Reports/*device-app-readback.json` instead; do not recreate historical
  handoff folders. A successful device build plus an interrupted install does
  not establish install, launch or readback; report the first unproved device
  gate and use the newest build/install logs only as separate evidence.
- For current device logs, use the collection rule in `$taption-validate-change`
  ("Validate on a connected device").
- Treat filenames, remembered counts and older reports as routing hints only.
- Keep source/build, install, readback, named-test execution and visible
  physical behavior as separate facts.

## Post the continuation update

State, in one short update:

- branch and dirty scope;
- live version/build;
- selected request report and any durable `ACTION_ITEMS.md` dependency;
- newest evidence path;
- next distinguishing check.

Identify remembered context as memory-derived until reverified.

## Resume at the next unproved action

- Do not repeat completed work unless source changed, evidence belongs to
  another revision/session, or the acceptance gate was never proved.
- When `HEAD` equals its freshly fetched tracking ref, the worktree is clean and installed readback
  matches the live candidate, continue with the next unproved physical
  behavior. Do not bump, rebuild or reinstall unchanged code merely to resume
  a chat.
- Preserve established UI and data contracts during diagnosis.
- Use `$taption-edit-timeline` for timeline/editor interaction work.
- Use `$taption-validate-change` before making a PASS or behavior claim.
- Use `$taption-release-version` before changing or installing a new app
  candidate.
- Use `$taption-device-handoff` for physical-device install, readback or
  verification cycles.

## Close out

- Update only current contracts or still-unfinished work.
- Leave generated artifacts in `ios/Reports/` or the active `handoff/` cycle.
- Do not create per-chat handoff files, summaries, ledgers or agent prompts
  unless the owner explicitly asks for one.
- Report code/build, install, readback and physical observation separately.
