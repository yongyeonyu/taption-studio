# Taption 00.00.68 (69)

- Release app version: `00.00.68`
- Document version: `00.00.68-ios`
- App build number: `69`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`

## Changes

- Adopted the sealed cut-analysis v1.1 runtime for explicit clip analysis and
  device validation while preserving the bounded media-open scan and automatic
  concurrent route.
- Preserved progressive cut-analysis transaction ownership across cancellation,
  media replacement and failures, and made the stage-local v1.1 progress stream
  monotonic in the app.
- Corrected final Auto Caption short-gap ownership: the previous cue now ends at
  the authoritative VAD speech end and only the incoming cue start moves to the
  resolved frame or an eligible exact cut.
- Reopened subtitle pairs that arrived already joined at one frame when an
  authoritative VAD silence gap exists, instead of skipping final resolution.
- Separated learned timing-policy evidence from boundary-model evidence in the
  device log. This candidate contains no verified local subtitle-boundary model;
  its honest boundary-model state is `not_run`, followed by the deterministic
  integer-frame 50:50 fallback.
- Added retained-subtitle playback attribution and an identical-offset no-op.
  The previously observed 161.77 ms physical spike still requires a fresh
  candidate measurement before the playback-hitch gate can be closed.

## Evidence status

- The current candidate source passed `TaptionCutAnalysisKit` package tests
  (`108/108`), `TaptionSubtitlePolicy` package tests (`13/13`), the final focused
  simulator lane (`119/119`), documentation tests (`7/7`) and live documentation
  validation with no failures or skips.
- The version contract passed for `00.00.68 (69)`. A final signed device build
  is required from the clean committed source before installation.
- Physical iPad verification must distinguish learned timing applied from a
  boundary model that actually ran, and must record the VAD left edge, original
  right edge, resolved incoming-cue start and preserved silence frames.
- Automatic launch is process evidence only. Cut-boundary accuracy, Auto Caption
  generation, subtitle-gap frame evidence and the playback-hitch budget remain
  separate physical-device gates.
