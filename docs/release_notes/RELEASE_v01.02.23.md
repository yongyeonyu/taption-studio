# RELEASE v01.02.23

Release app version: `01.02.23`
Document version: `01.02.23-ios`
App build number: `255`

## Changes

- Preserves the current playhead frame when switching between normal and edit
  modes, including while playback is active.
- Restores the edit-mode playhead handle, red/green grips and subtitle slice
  gestures, with a true 50% first detent and a one-second dwell before the
  destructive stage can continue.
- Centers the active playback subtitle row, keeps subtitle-editor and timeline
  text/caret presentation synchronized, and refreshes timeline text immediately.
- Adds external-keyboard Escape, Space, Shift slice and split-popup arrow/Enter
  handling, plus boundary-arrow double-tap merge/overwrite proposals.
- Centers the main playback controls inside their actual touch region, adds
  press-and-hold fast scanning to previous/next frame, reduces the split popup,
  and changes edit-mode special controls to Backspace and Space.
- Aligns imported and progressively analyzed subtitles to confirmed cut/VAD
  boundaries, fills sub-second gaps, and adds one-shot subtitle cut alignment
  plus unified boundary navigation.
- Retains the Apple-framework-first codec pipeline from `01.02.22`: dav1d AV1,
  libwebm/libvpx VP8/VP9 and Opus input with VideoToolbox/AVFoundation output,
  with SwiftVLC/libVLC, FFmpeg, Motion JPEG and WebM output absent.

## Automated validation

- Integrated edit-mode focused physical-device logic tests: `121 PASS`,
  failures `0`, skipped `0`.
- Source-inspection simulator tests: `50 PASS`, failures `0`, skipped `0`.
- Generic iOS Simulator build: PASS.
- Generic Release iOS build, archive and export: PASS.
- `01.02.23 (255)` installed on both connected iPad and iPhone; installed
  metadata readback PASS. iPad launch PASS; iPhone automatic launch was denied
  because the phone remained locked.
- Vendored framework device/simulator metadata tests PASS; final archive and
  IPA contain `CFBundleVersion=1` / `CFBundleShortVersionString=1.0.0` for both
  codec frameworks. Strict archive code-sign verification PASS.
- App Store Connect: `VALID / INTERNAL_ONLY`; delivery UUID
  `b1554aaa-d9fe-4fd0-bfad-4e37ac50f2f0`.
- IPA SHA-256:
  `9092a73013596daf3c48c181d7ca82b41a920a16bfcf51a9d430a7a150a086ba`;
  size `14,963,221` bytes.

## Proof boundary

- Build, install, launch and TestFlight delivery do not replace current-session
  touch, external-keyboard, long-form performance, or codec playback proof.
- Physical AV1/VP8/VP9 playback, thermal/peak-memory behavior and final App Store
  legal/product approval remain OPEN.
