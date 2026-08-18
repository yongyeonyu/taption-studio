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
  zero failures or skips. The release checkpoint passed 1 of 1 tests;
  `TaptionThemeKit` passed 15 of 15 and `TaptionSpeechPolicy` passed 10 of 10.
- Version agreement passed. The clean signed iPad build embeds source
  `0b3c913479ce9ba4a53a7e5d78d904426fdf6db2`, includes both ThemeKit JSON
  resources, and installed/read back as `00.01.50 (151)` on `iPad14,6`.
- A 640x360, 7.867-second physical-iPad HEVC subtitle export passed all 8
  assertions including audio, duration, orientation and cancellation. It used
  `com.apple.videotoolbox.videoencoder.hevc` with hardware confirmed and the
  Core Image/Metal compositor, completed rendering in `8,937 ms`, stayed at
  nominal thermal state and measured `831.5 MB` peak RSS. This small fixture is
  functional evidence, not the pending same-fixture 4K performance verdict.
- The automated editor fixture proved boundary resize and whole-segment move,
  but its overall run remains a harness failure because the unrelated legacy
  landscape L-handle model and gap-inclusive index check failed. The requested
  hold, reversal and fullscreen interactions remain physical-observation gates.
- The Release archive reports `00.01.50 (151)`, embeds the exact source SHA and
  design-token resource, and passes strict code-sign verification. The exported
  48,680,266-byte IPA is Apple Distribution signed with
  `get-task-allow=false` and `beta-reports-active=true`; its SHA-256 is
  `7d0e65833d5e47eb339560694c6cb31453563887f988b028019a1857d691017e`.
- App Store Connect accepted delivery
  `0ad8aac8-d275-402c-901a-8e02eb77ebb8`; build/import/processing status are
  `VALID` for the `INTERNAL_ONLY` TestFlight audience.
- Same-fixture 4K H.264/HEVC/HDR/alpha parity, elapsed time, peak memory and
  thermal improvement plus Auto Caption battery behavior remain physical gates.
