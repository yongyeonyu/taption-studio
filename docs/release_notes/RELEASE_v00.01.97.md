# Taption 00.01.97 (199)

- Release app version: `00.01.97`
- Document version: `00.01.97-ios`
- App build number: `199`
- Engine source contract: `TaptionCoreEngine 01.24.01`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Speech-server source contract: `TaptionSpeechServerCore 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- WebM codec bridge: `TaptionWebMCodecs 1.1.0`
- AV1 encoder: official `libaom 3.14.1`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.3.3`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Project-format package: `TaptionProjectFormatKit 01.00.00`
- VAD runtime package: `TaptionVADRuntime 01.00.00`

## Changes

- Starts cut analysis alongside an actual Auto Caption recognition run, reuses
  the same request and task in the merged run, and retries once at 80% only
  when immediate overlap is unavailable.
- Cancels overlapping caption and cut work together on stop, project change or
  generation replacement, and publishes completion only for the current
  request and source generation.
- Aligns shared theme, settings, Noise Filter and editor controls with their
  semantic theme tokens while retaining the existing interaction geometry.
- Restores the individual Provider, Subtitle Learning and Correction Notes
  accessibility identifiers in the AI Settings segmented control.
- Preserves the individual Noise Filter slider and action-button accessibility
  identifiers inside their grouped presentation containers.
- Repairs QE fixtures and stable accessibility contracts needed to exercise
  Settings, Auto Caption, timeline editing, codec and physical-device lanes.

## Evidence status

- Full Simulator unit suite passes `7,317 / 7,319`, with zero failures and two
  intentional skips on the preceding candidate source; current focused AI,
  shared-menu and version contracts pass `14 / 14`.
- Python audit and runner suites pass `1,274 / 1,277`, with zero failures and
  three intentional skips on the preceding candidate source.
- Auto Caption overlap tests pass `32 / 32`; the current custom-theme, AI and
  Noise Filter UI path and the Settings release-feature gate each pass `1 / 1`.
- Physical iPad build, install, independent `00.01.97 (199)`/source-SHA
  readback, launch and device QE are pending this candidate cycle.
- Owner-finger interaction, output pixels, VoiceOver, memory, thermal,
  performance and TestFlight-client installation remain separate gates in
  `test.md`.

## Distribution gate

- `00.01.97 (199)` has not been archived, exported, uploaded or attached to a
  TestFlight group. Earlier TestFlight evidence is not inherited.
