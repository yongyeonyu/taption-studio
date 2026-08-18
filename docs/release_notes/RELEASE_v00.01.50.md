# Taption 00.01.50 (151)

- Release app version: `00.01.50`
- Document version: `00.01.50-ios`
- App build number: `151`
- Engine source contract: `01.19.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Adds the KRDS-informed three-level design-token catalog and applies shared
  semantic/component metrics to buttons, toggles, popups and editor menus.
- Keeps a held subtitle segment fixed at the playhead while the timeline moves,
  continues edge scrolling outside the viewport at half speed, and decelerates
  before reversing after the drag crosses its original touch point.
- Makes held Special `<<` and `>>` controls enter subtitle-move mode, recolor
  while active and move the selected segment to the actual previous or next
  subtitle midpoint every 0.5 seconds with centered focus.
- Adds a draggable full-screen playback seek bar and standard player controls,
  and makes full-screen preview plus burned output share the same subtitle size,
  bottom placement and upright coordinate convention.
- Ports the first-party Taption Encoder hardware performance boundary from
  `yongyeonyu/taption-encoder` revision
  `1fab2e446ce2d0f6a19774bc8c4568fe9226925a`: bounded asynchronous frame
  submission, source-frame-count scheduling and cooperative writer
  backpressure, while preserving Studio's layered composition, highest-source
  quality policy, HDR/color/alpha/audio handling and strict hardware-only gate.

## Evidence status

- The current source passed 288 of 288 focused timeline/player/export tests,
  39 of 39 design-parity tests and 51 of 51 Taption Encoder/export tests with
  zero failures or skips.
- The unsigned generic iOS device test build succeeded after the encoder port.
- Exact encoder identity, same-fixture 4K H.264/HEVC/HDR/alpha output parity,
  peak memory, elapsed time and thermal improvement remain physical-iPad gates.
- Version agreement, package tests, signed device build/install/readback and
  TestFlight archive/export/upload are pending for this candidate cut.
