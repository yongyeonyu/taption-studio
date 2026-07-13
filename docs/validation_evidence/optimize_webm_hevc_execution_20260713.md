# Optimize WebM HEVC execution evidence — 2026-07-13

## Scope

- VP8/VP9 WebM inspection through SwiftVLC/libVLC.
- Opus PCM extraction and Apple HEVC/AAC output.
- Source-duration normalization, managed `_enc` cache reuse and playback.
- `.webm` document import routing into the compatibility conversion flow.

## Root cause and correction

- Builds 240 and 241 produced HEVC/AAC at the correct geometry but failed the
  duration contract (`5.008 -> 4.5` seconds).
- Build 242 telemetry proved Opus was complete (`240384/240384` samples,
  `5.008` seconds), while the decoded HEVC track was `4.5` seconds. The WebM
  frame-rate metadata used for the fixed output timebase was higher than the
  source's actual 60 fps.
- The mux now preserves the full decoded video range and normalizes that range
  to the source container duration. Audio is no longer truncated to the shorter
  intermediate video track.

## Local proof

- Focused route/import tests: `13/13 PASS`.
  - log: `ios/Reports/Logs/webm-public-import-focused-tests.log`
  - xcresult: `Test-Taption-2026.07.13_04-49-12-+0900.xcresult`
- Generic Debug build: PASS.
  - `ios/Reports/Logs/webm-public-import-generic-debug.log`
- Generic Release build: PASS.
  - `ios/Reports/Logs/webm-public-import-generic-release.log`

## Connected iPad proof

Device: iPad Pro 12.9-inch (6th generation), iPadOS 26.5,
`4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.

- Build `01.02.11 (243)`, VP8: PASS.
  - `ios/Reports/BetaDeviceTest/codec-transcode-vp8-243/`
  - HEVC/AAC, 640x360, `5.008 -> 5.008` seconds.
  - decoded Opus `240384/240384` samples.
  - managed `_enc` cache reuse and playback advancement PASS.
  - peak RSS `138.8 MB`, thermal state nominal.
- Build `01.02.11 (243)`, VP9: PASS.
  - `ios/Reports/BetaDeviceTest/codec-transcode-vp9-243/`
  - HEVC/AAC, 640x360, `5.008 -> 5.008` seconds.
  - decoded Opus `240384/240384` samples.
  - managed `_enc` cache reuse and playback advancement PASS.
  - peak RSS `146.4 MB`, thermal state nominal.
- Build `01.02.12 (244)`, implemented VP8 route regression: PASS.
  - `ios/Reports/BetaDeviceTest/codec-transcode-vp8-244/`
  - route support recorded as `implemented`.
  - copied artifact inspection: HEVC/AAC, 640x360, 48 kHz stereo,
    `5.008333` seconds.
  - managed `_enc` cache reuse and playback advancement PASS.
  - peak RSS `139.4 MB`, thermal state nominal.
- Build `01.02.13 (245)`, VP8 cancellation cleanup: PASS.
  - `ios/Reports/BetaDeviceTest/codec-transcode-cancel-vp8-245/`
  - cancellation observed: `true`.
  - temporary leftover count: `0`.
  - focused Test Console plan/autorun tests: `47/47 PASS`.

## Remaining gate

- The oldest supported iPad Instruments A/B run in the runtime optimization
  section of `docs/planning_queue/ACTION_ITEMS.md` remains an external hardware
  gate. This 6th-generation iPad proof does not substitute for that
  device-specific measurement.
