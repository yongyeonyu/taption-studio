# Taption 00.01.54 (155)

- Release app version: `00.01.54`
- Document version: `00.01.54-ios`
- App build number: `155`
- Engine source contract: `TaptionCoreEngine 01.20.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1 1.1.0`
- Help dependency catalog: `25` repository-owned packages and linked libraries

## Changes

- Makes long-press subtitle movement reach the first and last real subtitle
  slots even when the timeline starts or ends with silence.
- Makes every `<<` / `>>` move exactly one ordered subtitle slot for unequal
  cue lengths, including forward/reverse movement through the original slot.
- Moves the final playhead and highlight to the canonical committed subtitle
  start instead of the predicted preview frame.
- Restores the original playhead and clears retained selection immediately if
  a source-backed subtitle move cannot be committed.
- Caches first/last real-slot metadata once per gesture so terminal detection
  does not add a document scan to the display-cadence path.

## Evidence status

- The pre-fix regression reproduced both missing contracts with `0/2` passing
  in `ios/Reports/RF19M7Q2K4-red.xcresult`.
- The final seven-owner simulator suite passed `182/182` with zero failures and
  zero skips in `ios/Reports/RF19M7Q2K4-owner-final-r18.xcresult`; the
  zero-execution gate confirmed all `182` tests ran.
- Localization, documentation, dependency-catalog, version and diff checks are
  passing for the build-155 candidate.
- The signed archive and exported IPA identify source commit
  `f43f1568c1a1c8eb2f8204c727793e28c5d99591`; the IPA SHA-256 is
  `7b4fb96cf0ed5ebb6da92b1b846342970ae5e755f6d098c13ac79c1e0a639ffd`.
- App Store Connect accepted TestFlight build `155` as `VALID` for internal
  testing under delivery UUID `a52f3589-8c27-4d34-88a8-5c0f0c1170a3`.
- Signed iPad installation, provenance readback and direct gesture observation
  remain separate physical-device gates because the registered iPad is
  currently unavailable.
