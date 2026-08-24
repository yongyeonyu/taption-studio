# Taption 00.01.62 (163)

- Release app version: `00.01.62`
- Document version: `00.01.62-ios`
- App build number: `163`
- Engine source contract: `TaptionCoreEngine 01.21.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.2.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Help dependency catalog: `24` repository-owned packages and linked libraries

## Changes

- Allows STT2 cross-validation without a battery or charger gate while requiring
  live external power before any standalone, automatic or combined Cut Analysis
  task starts.
- Makes the default speaker prefix use the caption face at 80% size, speaker
  color and no effects, with matching preview and video-export centering.
- Progressively shades subtitle segments toward their border color as timeline
  zoom approaches 0%, consistently across cached, retained and fallback paths.

## Evidence status

- Source implementation commit `d0eda1616` is frozen beneath this version cut.
- The exact distribution candidate is
  `69c9e48ce4b02a7c7a8b5e49df1ff314e571aa62`; archive provenance records that
  full SHA and `main@69c9e48ce4b0`.
- Focused app tests pass `153 / 153 / 0 / 0`; direct power-policy tests pass
  `10 / 10 / 0 / 0`; TaptionSpeechPolicy passes `10 / 10 / 0 / 0`; and
  TaptionCutAnalysisKit passes `115 / 115 / 0 / 0`.
- The fresh serialized broad regression executed `6,878` tests: `6,853` passed,
  `23` failed and `2` skipped. No new failure identifier was added against the
  previous candidate baseline; two prior failures no longer reproduce.
- Version consistency, the release checkpoint (`1 / 1 / 0 / 0`), localization
  generation, documentation validation and diff checks pass.
- Both registered iOS devices are unavailable. Install/readback, launch,
  battery/charger interaction, prefix rendering/export and physical 240 Hz
  low-zoom behavior remain unproved.
- The future Cut v1.3 corpus is unavailable and no v1.3 runtime is sealed or
  adopted. This candidate continues to ship immutable runtime `1.2.0`.
- The owner explicitly authorized direct `main` push and TestFlight upload on
  `2026-08-24`. Upload or processing acceptance is not physical-device PASS.
- The matching `49,071,020`-byte IPA has SHA-256
  `c388e5a8196096767bddd5325f8d3fc82c4609fe007e91c3a2d8a7d3f62fb961`.
  Its distribution signature is valid, `get-task-allow` is false,
  `beta-reports-active` is true and the iCloud environment is Production.
- App Store Connect accepted and processed build `163` as `VALID` for the
  internal TestFlight audience. Delivery UUID:
  `292801e8-ebbb-4288-b561-b1cea2de53c9`. Tester visibility, installation and
  physical behavior remain separate, unproved gates.
