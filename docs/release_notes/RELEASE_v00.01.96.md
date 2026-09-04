# Taption 00.01.96 (198)

- Release app version: `00.01.96`
- Document version: `00.01.96-ios`
- App build number: `198`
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
- Repairs QE fixtures and stable accessibility contracts needed to exercise
  Settings, Auto Caption, timeline editing, codec and physical-device lanes.

## Evidence status

- Full Simulator unit suite passes `7,317 / 7,319`, with zero failures and two
  intentional skips.
- Python audit and runner suites pass `1,274 / 1,277`, with zero failures and
  three intentional skips.
- Auto Caption overlap tests pass `32 / 32`; focused theme, boundary and
  Settings/UI regression lanes pass with zero failures.
- Physical iPad build, install, independent `00.01.96 (198)`/source-SHA
  readback, launch and device QE are pending this candidate cycle.
- Owner-finger interaction, output pixels, VoiceOver, memory, thermal,
  performance and TestFlight-client installation remain separate gates in
  `test.md`.

## Distribution gate

- `00.01.96 (198)` has not been archived, exported, uploaded or attached to a
  TestFlight group. Earlier TestFlight evidence is not inherited.
