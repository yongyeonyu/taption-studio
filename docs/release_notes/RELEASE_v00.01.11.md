# Taption 00.01.11 (112)

- Release app version: `00.01.11`
- Document version: `00.01.11-ios`
- App build number: `112`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`

## Changes

- Makes a direct tap on the loaded video surface toggle playback reliably even
  when SwiftUI has replaced the stage while the tap waits for pan recognition.
- Moves the close, help, volume and full-screen controls onto one narrow
  trailing centreline fully contained by the video player's right margin.
- Keeps one stable player host and explicit render target before, during and
  after canvas adjustment so exiting Adjust does not reapply aspect-fit and
  restore black margins.
- Preserves drag ownership, canvas values, subtitle timing and project data.

## Evidence status

- Candidate app revision: `b532a0850706c0dfd95a93c5437e08bbc8c3dcc6`.
- Focused simulator video-stage, canvas-render, input-ownership, trailing-rail
  and version-checkpoint tests: `7/7 PASS` across the two valid matching result
  bundles. An earlier selector typo executed `0/1` and is not counted.
- Version and documentation validation: `PASS`.
- Signed Release build, wired iPad install and launch: `PASS`.
- Installed app readback: `com.taption.studio`, `00.01.11 (112)`; the installed
  Release artifact provenance records candidate revision
  `b532a0850706c0dfd95a93c5437e08bbc8c3dcc6`.
- Device: iPad Pro (12.9-inch) (6th generation), iPadOS 26.5.2 (`23F84`).
- Direct physical tap playback, control placement and Adjust-mode transition
  remain unproved until observed on the installed candidate.
