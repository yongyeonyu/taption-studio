---
name: taption-release-version
description: Prepare, verify, or review a Taption patch/build bump and matching release note. Use when changed app code will be installed on a physical device, when creating a new release candidate, when version or build labels change, or when checking AppVersion, Xcode project, checkpoint literals, and release metadata for consistency.
---

# Prepare a Taption release version

## Decide whether to bump

- Read `docs/project_reference/VERSIONING.md` before editing.
- Do not bump during ordinary source edits, code review, simulator testing or a
  Draft PR iteration.
- Freeze the intended source scope, then increment patch and build together once
  immediately before an owner-requested physical install, archive or TestFlight
  candidate.
- Do not bump for unchanged tests, a same-candidate reinstall, a test-runner-only
  retry or a failed command that changed no source.
- Never install or distribute code changed after a candidate cut under that old
  version/build. Cut the next candidate only when the revised source is ready
  for another physical or distribution cycle.
- Treat source revision, app version/build, installed readback and App Store
  state as separate facts.

## Update the complete version set

Change all four owners in one patch:

1. `ios/Taption/Core/Common/AppVersion.swift`
   - `AppVersion.current`
   - `AppVersion.initialBuildNumber`
2. lower-case `ios/taption.xcodeproj/project.pbxproj`
   - every app-target `MARKETING_VERSION`
   - every app-target `CURRENT_PROJECT_VERSION`
3. `ios/TaptionTests/TaptionTests.swift`
   - four literals in `versionMatchesCurrentReleaseCheckpoint()`
4. `docs/release_notes/RELEASE_v<version>.md`
   - exact `# Taption <version> (<build>)` title
   - release, document and build metadata
   - exact `## Evidence status`
   - candidate-specific gates

Replace the previous active release note in the same change; do not accumulate
inactive candidates under `docs/release_notes/`. Git preserves their history.

Do not copy the live version into planning, index, AGENTS or other permanent
instruction documents.

## Validate before delivery

Run:

```bash
cd ios
Scripts/validate_version.sh
```

If this is a candidate cut, prove the isolated build and required release gates
from the matching release note. Static checkpoint validation does not replace
executing a named test, physical interaction or install/readback gate.

## Git safety

- Stage the project file only through its lower-case tracked path.
- Commit, push, merge or delete branches only when the user explicitly asks.
- After a bump commit, inspect the committed lower-case pbxproj values with
  `git show`.
- Install only a validated candidate revision. If documentation-only commits
  follow a candidate cut, do not attribute the installed app to those commits:
  rebuild the recorded candidate revision, or cut a new version only when app
  source has changed and is ready for a new physical cycle.

Use `$taption-device-handoff` for the physical install and verdict cycle.
