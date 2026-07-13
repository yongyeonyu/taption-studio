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

- Focused policy, configuration and script tests: pending final release proof.
- Connected-iPad selective/full STT2 execution: pending final device proof.
- TestFlight remains internal-only; public App Store distribution remains on
  the existing legal/product HOLD.
