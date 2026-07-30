# Taption 01.06.52 (684)

- Release app version: `01.06.52`
- Document version: `01.06.52-ios`
- App build number: `684`

This candidate consolidates the current public-release audit, removes four
proved-unreachable declarations and makes Script recording exports follow the
SRT filename selected by the user.

## Public release surface

- The in-app marketing and support links now open the published Taption Help
  and Support page, and the privacy link opens its exact Privacy section.
- First-release audits use the current paid-upfront distribution contract
  rather than removed administrator-mode or StoreKit-era assumptions.
- The public support and privacy page was rendered over HTTPS and passed the
  required-copy and forbidden-claim audit.

## Focused source cleanup

- Removed the unreachable Help slide-description switch, unused bottom-menu
  localization environment and two obsolete global-canvas drawing methods.
- Updated stale source-contract tests without changing the retained viewport
  overlay, subtitle timeline, clip timeline or editor interaction contract.
- Added a Release physical-UI scheme and explicit classification for the iPad
  UI Automation prerequisite.

## Script recording export

- A successful SRT save now derives the companion recording directory and
  recording filenames from the actual saved SRT filename.
- Existing companion directories remain untouched; a deterministic numeric
  suffix is selected on collision.
- The focused save/export regression proves that a different source-video name
  cannot override the user-selected SRT name.

## Required gates

- Pass version, localization, source and public-release audits.
- Pass the focused App Store, Script export and timeline source-contract tests.
- Pass a serialized generic iOS Release build.
- Commit and push the complete candidate before installing that exact commit.
- Install and read back `01.06.52 (684)` on the connected iPad and iPhone.
- Keep current physical behavior, App Store account state and third-party NLE
  application opens classified separately from local build/test evidence.

## Evidence status

- Script companion-directory regression passed 1/1 on the iPad simulator.
- Public-release Python regression suites passed 43/43.
- Long-project retained/decoder policy tests passed 93/93 device-reported
  dynamic cases with zero failures.
- Compatibility/export focused tests passed 141/141; the generated
  30-minute/1,000-cue LumaFusion package contains linked media and editable
  first/middle/last subtitle clips.
- Changed-surface focused regressions passed 72/72.
- The serialized generic Release build produced a signed app whose bundle
  readback is `01.06.52 (684)`.
- Exact-commit device install/readback and physical behavior remain pending for
  this candidate.
