# RELEASE v01.00.68

Release date: 2026-07-08
Phase: IOS_EDITOR_RELEASE_V01_00_68
Base branch: `main`
Immediately previous release: `v01.00.67`
Release app version: `01.00.68`
Document version: `01.00.68-ios`
App build number: `125`

## Summary

v01.00.68 is an iPad diagnostics hotfix. It makes log export reachable without
requiring the hidden Admin surface first, and it restores TestFlight hidden-menu
activation by treating sandbox TestFlight receipts as internal distribution
proof.

## Changes

### Diagnostics
- Shows the Settings `Send Logs` action for all channels so iPad testers can
  create and upload the iCloud `TaptionLogs` folder even when Admin activation
  is unavailable.

### Hidden Admin Activation
- Treats TestFlight sandbox receipts as internal distribution proof for channel
  detection while keeping Admin mode opt-in.
- Widens the hidden activation tap movement tolerance so real finger taps on
  iPad are less likely to be rejected as drags.

## Validation

- `git diff --check` passed.
- Focused simulator tests passed:
  `FeatureAccessResolverTests`, `AdminGestureSequencePolicyTests`, and
  `AutomationLoggerTests`.
- Generic iOS build passed.
- Archive succeeded:
  `ios/Reports/Archives/Taption-01.00.68-125.xcarchive`.
- Export succeeded:
  `ios/Reports/TestFlightExport/01.00.68-125/Taption.ipa`.
- TestFlight upload succeeded and processed as `VALID` / `INTERNAL_ONLY`.
  Delivery UUID: `2cab4688-dff4-445c-9ebf-1d95ca742295`.
  Upload log: `ios/Reports/Logs/testflight-upload-01.00.68-125.log`.
