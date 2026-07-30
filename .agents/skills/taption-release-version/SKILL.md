---
name: taption-release-version
description: Prepare, verify, or review a Taption patch/build bump and matching release note. Use when changed app code will be installed on a physical device, when creating a new release candidate, when version or build labels change, or when checking AppVersion, Xcode project, checkpoint literals, and release metadata for consistency.
---

# Prepare a Taption release version

## Decide whether to bump

- Increment patch and build together before installing changed app code on a
  physical device.
- Do not bump for an unchanged app/test-bundle rerun.
- Never install code committed after a bump under that old version/build label;
  create the next bump first.
- Treat app version, build, installed readback and App Store state as separate
  facts.

Read `docs/project_reference/VERSIONING.md` before editing.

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

Do not copy the live version into planning or index documents.

## Validate before delivery

Run:

```bash
cd ios
Scripts/validate_version.sh
```

If this is a candidate cut, prove the required isolated build and release gates
from the matching release note. Static checkpoint validation does not replace
executing the checkpoint test when that gate is required.

## Git safety

- Stage the project file only through its lower-case tracked path.
- Commit, push, merge or delete branches only when the user explicitly asks.
- After a bump commit, inspect the committed lower-case pbxproj values with
  `git show`.
- Trigger a Dex install cycle only when the candidate HEAD itself is the
  validated bump commit.

Use `$taption-device-handoff` for the physical install and verdict cycle.
