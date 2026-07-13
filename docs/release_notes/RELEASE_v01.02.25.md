# RELEASE v01.02.25

Release app version: `01.02.25`
Document version: `01.02.25-ios`
App build number: `257`

## Changes

- Releases the STT1 Core ML cache before sampling STT2 resource eligibility,
  so the resident STT1 graph cannot falsely trip the memory-pressure gate at
  the mobile lane handoff.
- Retains sequential STT1/Turbo residency, selective-only iPhone behavior,
  high-tier iPad full-comparison resource gates and one final assembled mobile
  subtitle track.
- Extends the DEBUG physical-device runner to execute real selective/full STT2
  recognition with installed Small and Turbo models and assert the final STT2
  lane state.

## Validation

- Focused policy/configuration tests `25/25 PASS`; adjacent focused batch
  `138/138 PASS`; script tests `11/11 PASS`. Version validation,
  `git diff --check`, generic iOS and generic Release builds PASS.
- Connected iPad Pro 12.9-inch (6th generation): selective STT2 and Full STT2
  Comparison actual Turbo inference PASS, video analysis `10/10 PASS`, Release
  install/launch/readback `01.02.25 (257)` PASS.
- Archive/export/upload PASS. App Store Connect reports `VALID` /
  `INTERNAL_ONLY`; delivery UUID
  `57157331-d04a-4549-9608-a6ecb9076d72`.
- TestFlight remains internal-only; public App Store distribution remains on
  the existing legal/product HOLD.
