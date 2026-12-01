# FINALiER version contract

Use `$taption-release-version` for the candidate-cut workflow. This document
defines the facts that must agree and when a new label is justified.

## Sources of truth

- App version and build:
  `ios/Taption/Core/Common/AppVersion.swift`
- Xcode app version/build:
  `ios/taption.xcodeproj/project.pbxproj`
- Release checkpoint:
  `ios/TaptionTests/TaptionTests.swift`
- Candidate metadata and gates:
  `docs/release_notes/RELEASE_v<version>.md`

`TaptionCoreEngineVersion.current` is independent from the app version;
`EngineVersion.current` is the app-side forwarding adapter.
`docs/release_notes/` contains only the note matching `AppVersion.current`;
older candidates remain in Git history.

## Label meanings

- A source revision is a Git commit or dirty-worktree state. It is not a release
  candidate by itself.
- A simulator build or focused test run is evidence for that source revision.
  It does not require or create a new app version.
- A physical-device candidate is changed app code intentionally cut for an iPad
  or iPhone install and readback cycle.
- A distribution candidate is intentionally cut for archive, TestFlight or App
  Store processing. Physical and distribution state remain separate evidence.
- An uncommitted version in another worktree, a Draft PR title or a local
  archive filename is not a candidate label.

## Candidate-cut policy

- Do not bump while a feature or fix is being edited, reviewed, simulator-tested
  or iterated in a Draft PR.
- Freeze the intended source scope first. Increment patch and build together
  once, immediately before the owner-requested physical install, archive or
  TestFlight candidate is created.
- Re-running unchanged tests, reinstalling the same candidate or rebuilding an
  unchanged test runner keeps the existing version/build.
- An owner-requested additional TestFlight upload after the prior build has
  already been uploaded needs a unique build number. If app behavior is
  unchanged, record that fact in the new candidate note; the new label does
  not create new physical or listening evidence. The patch may stay when
  only the packaging changes: 00.03.77 (384) re-exported the 383 source for
  App Review under the same version.
- The App Store Connect version string is the app version as written
  (`00.03.77`), because a build attaches only to a matching version.
- If source changes after a candidate cut, do not install or distribute those
  changes under the old label. Cut the next patch/build only when the revised
  source is ready for its next physical or distribution candidate.
- Avoid placeholder or speculative candidate bumps. A failed command with no
  source change is a retry, not a new version.

## Agreement contract

At candidate cut, the same version/build must appear in:

- `AppVersion.current` and `AppVersion.initialBuildNumber`;
- every app-target `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION`;
- all four literals in `versionMatchesCurrentReleaseCheckpoint()`;
- the release-note filename, title, release/document/build metadata and
  `## Evidence status`.

The tracked Xcode project path is lower-case
`ios/taption.xcodeproj/project.pbxproj`. A capitalized staging path can silently
miss it on a case-insensitive filesystem.

The active release note describes the last cut candidate. Dirty or later source
is reported as source state until the next candidate cut; do not rewrite the
release note to make uncut work appear installed.

Do not copy the live version into index, planning or permanent instruction
documents. An owner-requested continuation prompt should point to these
sources of truth instead of preserving a dated label.

## Mechanical validator

`ios/Scripts/validate_version.sh` verifies:

- app/Xcode version and build agreement;
- checkpoint literals;
- release-note title, metadata and Evidence status;
- exactly one active release note;
- engine version uniqueness and format;
- required engine layers and UI-framework import boundary.

The script performs static checks. It does not prove checkpoint-test execution,
build, install, readback, runtime behavior or App Store state.

Commit, push, merge and release actions require the owner's explicit request.
