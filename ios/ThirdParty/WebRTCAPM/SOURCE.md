# WebRTC Audio Processing Module

- Upstream packaging repository: `https://gitlab.freedesktop.org/pulseaudio/webrtc-audio-processing.git`
- Pinned tag: `v2.1`
- Pinned commit: `846fe90a289f58b7c9303a635142aa2c7caa93e5`
- Upstream purpose: a packaging-friendly copy of WebRTC AudioProcessing without behavioral source changes.
- Target deployment: iOS 18.0, arm64 device and arm64 simulator.
- Taption bridge: mono signed 16-bit PCM, 10 ms frames, noise suppression at `kModerate`.
- Disabled modules: echo cancellation, gain controller 1, gain controller 2, high-pass filter.
- App behavior: opt-in VAD analysis preprocessing only. Original media audio is never rewritten.

## Binary checksums

- `ios-arm64/libTaptionWebRTCAPM-ios.a`: `dd6c6f2b11f1233e6ccfdbd5f50fb9b512135e8dcf53753392d08db6c190b90e`
- `ios-arm64-simulator/libTaptionWebRTCAPM-sim.a`: `ad99de78bc6efcdf580bd1a744ee7fdecddcd8f45f208f2b7a7c905bf6bd1015`
- `ios-arm64-maccatalyst/libTaptionWebRTCAPM-catalyst.a`: `f027c5a1bdcd0217f655c51948d44ee7ed215630de1b93f4a71730990255910e` (built by `Scripts/add_catalyst_slice.sh`; the two iOS libraries above are unchanged)

## License scope

- WebRTC: BSD-style license plus the upstream PATENTS grant.
- Abseil: Apache License 2.0.
- The linked APM implementation contains its upstream RNNoise RNN VAD weights and code under the included BSD-style notice. These are internal fixed APM artifacts, not a downloadable Taption recognition model.
- The four notice files in `Licenses/` are also copied into the Taption app resources for binary redistribution.
