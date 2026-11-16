---
name: taption-release-version
description: Prepare, verify, or review a Taption patch/build bump and matching release note. Use when changed app code will be installed on a physical device, when creating a new release candidate, when version or build labels change, or when checking AppVersion, Xcode project, checkpoint literals, and release metadata for consistency.
---

# Prepare a Taption release version

## Decide whether to bump

- Read `docs/project_reference/VERSIONING.md` before editing; its
  "Candidate-cut policy" decides whether a bump is justified. In short: freeze
  the source scope, then bump patch and build together once, immediately before
  an owner-requested physical install, archive or TestFlight candidate, and
  never for a retry, a reinstall or unchanged source.
- Check `docs/planning_queue/ACTION_ITEMS.md` `RB-002` for changes that belong
  to the cut itself (for example the device family of the first paid release).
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

- Stage the project file only through its lower-case tracked path, and only
  the paths of the bump itself (`AGENTS.md` "Git").
- Commit, push, merge or delete branches only when the user explicitly asks.
- After a bump commit, inspect the committed lower-case pbxproj values with
  `git show`.
- Install only a validated candidate revision. If documentation-only commits
  follow a candidate cut, do not attribute the installed app to those commits:
  rebuild the recorded candidate revision, or cut a new version only when app
  source has changed and is ready for a new physical cycle.

Use `$taption-device-handoff` for the physical install and verdict cycle.
