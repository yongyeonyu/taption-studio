# Handoff

## Purpose

This file defines what a future Codex session should leave behind so the next
session can restart safely without rediscovering the repo structure.

## Current Baseline

- repo root contains the active iOS app workspace under `ios/`
- canonical branch: `main`
- current working branch should be checked live with `git status --short --branch`
- canonical project identity:
  - project: `ios/taption.xcodeproj`
  - scheme: `Taption`
  - bundle id: `com.taption.app`
- current release checkpoint: `01.00.13 (48)`
- latest release commit: `735c5198d Release 01.00.13 edit mode stabilization`
- latest release tag: `v01.00.13`
- execution queue: `docs/ACTION_ITEMS.md`
- completed queue history: `docs/complete_action_item.md`
- release notes: `docs/releases/`
- generated evidence: `ios/Reports/`
- source-of-truth rule: always prefer live repo state, latest device logs, and current Xcode project values over old static notes

## Latest Repository Note

2026-06-22:

- `01.00.13 (48)` is the current edit-mode stabilization release. It bundles
  the latest keyboard/focus retention, playhead-driven editor cursor sync,
  overwrite popup placement, playback focus restoration, trace logging, and app
  icon polish pass.
- TestFlight upload succeeded for build `48` with `BUILD-STATUS: VALID`,
  `IMPORT-STATUS: VALID`, `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, delivery UUID
  `034eef49-6841-438d-812a-4cd3992e41b0`.
- Connected iPad install / launch succeeded on
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.
- The strongest prior stable behavioral reference remains TestFlight build
  `46` / `01.00.11`, but active release truth is now `01.00.13 (48)`.
- Build/install/upload proof must not be reported as behavior proof. For any new
  edit-mode bug, inspect the newest `ios/Reports/Automation/*-input.jsonl` and
  attached artifact first.

## What Every Meaningful Handoff Should Include

Keep handoffs short, but include all of the following:

1. what changed
2. which owner files were touched
3. which validation commands ran
4. whether snapshots/logs/reports were updated
5. any blocker or skipped validation
6. the next recommended action item
7. whether the worktree already had unrelated dirty files

## Required Artifacts By Task Type

### Docs-only Task

- update `docs/HANDOFF.md` if the handoff workflow changed
- review `git status --short`, `git diff --stat`, targeted `git diff`, and `git diff --check`
- verify the new/updated docs are linked from `docs/README.md`
- mention any prompt-vs-repo mismatch that affected the documentation

### Product Or UX Task

- update the relevant product docs in `docs/` or the owning in-app help/source files
- update Help/test docs when behavior changed
- include focused unit/build/log proof appropriate to the owner path
- include screenshot, screen recording, simulator, or connected iPad evidence when the task is visual or interaction-heavy
- keep final wording aligned to the top unchecked action item rule

### Release Task

- update `ios/Taption/Core/Common/AppVersion.swift`
- update `ios/taption.xcodeproj/project.pbxproj`
- update `ios/TaptionTests/TaptionTests.swift` release checkpoint assertions
- add or update `docs/releases/RELEASE_v*.md`
- update `docs/test_result.md`
- run `cd ios && Scripts/validate_version.sh`
- separate archive/export/upload proof from connected-device behavior proof

## Preferred Handoff Locations

Use these existing repo surfaces instead of inventing new ones:

- repo-level workflow: `docs/HANDOFF.md`
- active queue: `docs/ACTION_ITEMS.md`
- completed queue history: `docs/complete_action_item.md`
- release notes: `docs/releases/`
- validation evidence: `ios/Reports/Logs/`, `ios/Reports/Automation/`, `ios/Reports/Snapshots/`
- Jammini physical handoff: `.agents/sentinel/handoffs/*.md`

## Handoff Checklist

Before finishing a meaningful session:

- re-open `docs/ACTION_ITEMS.md` and identify the next live item
- confirm that any item completed in the current run was removed from `docs/ACTION_ITEMS.md` and archived in `docs/complete_action_item.md`
- confirm whether you changed docs only, or docs plus product behavior
- verify that validation was appropriate for the scope
- call out anything intentionally not validated
- do not hide unrelated dirty files in the worktree; mention them

## Archived Notes Policy

Older dated handoff notes are historical context only. Do not copy large dated
logs back into this file. Use git history, `docs/releases/`, `docs/old/`, and
`ios/Reports/` when a past proof detail is truly needed.
