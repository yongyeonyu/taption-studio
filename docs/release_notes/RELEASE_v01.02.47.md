# RELEASE v01.02.47

Release app version: `01.02.47`
Document version: `01.02.47-ios`
App build number: `279`

## Changes

- Integrates the KPD power, burned-export, waveform/VAD cache, playback-clock,
  editor and boundary-drag optimization batch.
- Routes live timeline and waveform scrub positions through the narrow playback
  publisher while keeping the committed `videoState` stable until release.
- Keeps the timeline playhead bridge and interactive slice synchronized with the
  narrow live position during scrub.

## Validation

- `git diff --check`, version validation, simulator focused tests `161/161`,
  connected-iPad focused tests `159/159`, and generic iOS Debug/Release builds
  PASS.
- Connected-iPad build/install/launch/readback PASS. Direct physical addenda
  cover live-VAD PCM ordering/gain/finalize, binary cache regeneration and a
  30-cue actual burned export with LRU-24 and pixel/orientation checks. The
  post-review combined addendum passed `40/40` on both the connected iPad and
  M5 simulator.
- Manual human-microphone transcription, real-finger scrub feel and a
  30-minute burned-export RSS trace remain separate; no TestFlight upload is
  claimed.
