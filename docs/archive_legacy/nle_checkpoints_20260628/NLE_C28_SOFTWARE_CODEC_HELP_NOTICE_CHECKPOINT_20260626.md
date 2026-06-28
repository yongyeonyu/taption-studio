# NLE C28 Software-Codec Help Notice Checkpoint

Date: 2026-06-26

## Purpose

Close the software-codec release gate item that can be proven without a
connected iPad: app-visible Help notice for SwiftVLC/libVLC use.

This is not legal approval, App Store review approval, binary-size approval, or
real-device proof.

## Changes

- `ios/Taption/Core/Common/Help/HelpContent.swift`
  - Open Source Notices now mention that SwiftVLC and libVLC components may be
    used for AV1 compatibility conversion before native Apple playback.
- `ios/TaptionTests/Core/Help/HelpContentTests.swift`
  - Open-source Help test now checks for SwiftVLC/libVLC notice text.
- `ios/Scripts/test_audit_software_codec_release_gate.py`
  - The release-ready failure test now expects `app_help_notice_present` to be
    closed while the remaining approval/device gates keep release-ready open.

## Validation

- Help content tests:
  - log: `ios/Reports/Logs/nle-c28-help-open-source-notice-tests.log`
  - result: passed
- Software-codec release-gate audit tests:
  - log: `ios/Reports/Logs/nle-c28-software-codec-help-notice-audit-tests.log`
  - result: passed
- Generic iOS build:
  - log: `ios/Reports/Logs/nle-c28-generic-ios-build.log`
  - result: passed

Audit facts after this checkpoint:

- `app_help_mentions_swiftvlc_or_libvlc`: `true`
- `gates.app_help_notice_present`: `true`
- `release_ready`: `false`
- missing gates:
  - `license_notice_approved`
  - `binary_size_review_approved`
  - `app_store_review_approved`
  - `real_device_proof_pass`

## Still Open

- Explicit license notice approval marker.
- Binary-size review approval marker.
- App Store review-risk approval marker.
- Connected-iPad software-codec/AV1 route proof.
- `audit_software_codec_release_gate.py --require-release-ready`.

## Verdict

C28 closes the app-visible Help notice portion of the software-codec release
gate and keeps all approval/device gates open.
