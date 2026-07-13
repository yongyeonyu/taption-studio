# RELEASE v01.02.22

Release app version: `01.02.22`
Document version: `01.02.22-ios`
App build number: `254`

## Changes

- Replaces SwiftVLC/libVLC with an Apple-framework-first codec pipeline.
- Adds AV1 decoding through vendored dav1d and VP8/VP9 WebM decoding through
  vendored libwebm, libvpx and Opus. Converted output uses VideoToolbox HEVC
  video and AVFoundation AAC audio.
- Removes Motion JPEG support and bundles the pinned permissive-license and
  patent notices required by the codec sources.

## Validation

- Codec integration, route, inspector and Help simulator tests: `34/34 PASS`.
- Python release, license, support and codec audits: `32/32 PASS`.
- Generic Release iOS build and strict code-sign verification: PASS.
- Final app audit: VLC/FFmpeg bundle names and symbols `0`; shipped WebM test
  fixtures `0`; required third-party notices `7`.
- Connected iPad Pro 12.9-inch (6th generation) Release build/install/launch:
  PASS. Installed metadata: `com.taption.app`, `01.02.22 (254)`.
- Connected-device install/launch evidence is recorded separately from
  physical codec playback and thermal behavior proof.

## Proof boundary

- Build, install and launch do not close physical AV1/VP8/VP9 playback,
  long-form conversion, thermal, peak-memory or App Store legal approval gates.
