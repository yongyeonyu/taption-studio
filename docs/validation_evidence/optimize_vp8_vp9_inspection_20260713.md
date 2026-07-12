# VP8 / VP9 compatibility inspection proof

Date: 2026-07-13 KST

Build: `01.02.04 (236)`

Device: iPad Pro 12.9-inch (6th generation), iPadOS 26.5

Device id: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`

## Scope and result

- Added `MediaCompatibilityInspector` over the existing SwiftVLC `0.10.0`
  dependency. It parses the libVLC track list and normalizes FourCC values in
  either byte order.
- Added VP8 and VP9 to `MediaCodecVideoCodec` and the existing codec route table.
  Their route support is intentionally `planned`, not `implemented`, until the
  Apple HEVC/AAC writer preserves both WebM video and audio in a reusable `_enc`.
- Connected-iPad VP8 fixture: three assertions PASS; detected `VP80`,
  `640x360`, `60.0024fps`, `5.008s`, Opus stereo `48kHz`.
- Connected-iPad VP9 fixture: three assertions PASS; detected `VP90`,
  `640x360`, `60.0024fps`, `5.008s`, Opus stereo `48kHz`.
- Focused connected-iPad tests: `49/49 PASS`.
- Debug and Release generic iOS builds: PASS.
- Installed metadata and final normal-app launch: `01.02.04 (236)`, PASS.
- Existing AV1 software-codec release audit: PASS after correcting four archived
  checkpoint references; VP8/VP9 are not included in that AV1 approval.

## Open-source decision

- Reused the already-linked SwiftVLC wrapper, pinned to revision
  `9065ad6338ddd2d689bf6220b45e90ab4695b3a8` (`0.10.0`). Its local wrapper
  license is MIT. The bundled libVLC runtime remains covered by the existing
  app-visible notice and software-codec release gate.
- VideoLAN's official VLCKit mirror identifies iOS support and LGPLv2.1 terms:
  <https://github.com/videolan/vlckit>.
- `libvpx` and `libwebm` remain evaluated alternatives, not new dependencies.
  The official sources describe their BSD/WebM patent terms:
  <https://chromium.googlesource.com/webm/libvpx/+/main/LICENSE> and
  <https://chromium.googlesource.com/webm/libwebm.git>.
- FFmpegKit was not added because the upstream project is retired and archived:
  <https://github.com/arthenica/ffmpeg-kit>.
- Homebrew FFmpeg `8.1.1` was used only to generate local test fixtures and is
  not linked, bundled or called by Taption.

## Artifacts

- VP8 device proof:
  `ios/Reports/BetaDeviceTest/codec-inspection-vp8-236/beta-device-test.jsonl`
- VP9 device proof:
  `ios/Reports/BetaDeviceTest/codec-inspection-vp9-236/beta-device-test.jsonl`
- Focused result:
  `ios/Reports/XCResult/codec-inspection-focused-236.xcresult`
- Focused log:
  `ios/Reports/Logs/codec-inspection-focused-device-236.log`
- Debug generic build:
  `ios/Reports/Logs/codec-inspection-generic-debug-236.log`
- Release generic build:
  `ios/Reports/Logs/codec-inspection-generic-release-236.log`
- Final launch:
  `ios/Reports/Logs/codec-inspection-final-launch-236.log`

## Remaining execution gate

Implement one shared libVLC decoded-video + decoded-audio pipeline into Apple
HEVC/AAC output, connect it to the managed `_enc` cache, then prove VP8 and VP9
output codec, duration, audio presence/playback, cancellation cleanup, thermal/
memory behavior and same-source cache reuse on the connected iPad. Only then may
the VP8/VP9 route support change from `planned` to `implemented`.
