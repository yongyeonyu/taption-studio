# RELEASE v01.00.48

Release date: 2026-07-02
Phase: IOS_EDITOR_RELEASE_V01_00_48
Base branch: `main`
Immediately previous release: `v01.00.47`
Release app version: `01.00.48`
Document version: `01.00.48-ios`
App build number: `104`

## Summary

v01.00.48 refreshes the post-v01.00.47 NLE proof and release routing state.
The app-facing binary remains aligned with the paid-upfront public release
surface while the validation harness now resolves duplicate simulator devices by
UDID during timeline playback rehearsal.

## Changes

- Recognizes the current connected-iPad NLE real-device proof gate as complete
  when the proof is current, SHA-matched, version-pinned, and device-launched.
- Keeps NLE snapshot wording aligned with the current `NLE C97` audit token.
- Resolves duplicated iPad simulator names to concrete UDIDs for timeline
  playback rehearsal, avoiding ambiguous `xcodebuild` destinations.

## Validation

- Pending: `git diff --check`.
- Pending: `cd ios && Scripts/validate_version.sh`.
- Pending: NLE non-device rehearsal refresh for the current `main` SHA.
- Pending: Release archive/export/upload.

## Next Owner

Connected-iPad touch/L-handle physical coordinate proof remains blocked until
host Automation Mode allows the XCUITest body to run. App Store account-side
metadata, pricing, screenshot, privacy answer, and public support URL proof
remain separate open gates.
