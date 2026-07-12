# WebRTC APM VAD Noise Suppression Proof

Date: `2026-07-12`
Final behavior checkpoint: `01.01.86 (218)`
Final installed release checkpoint: `01.01.87 (219)`
Device: iPad Pro 12.9-inch (6th generation), iPadOS 26.5

## Implementation contract

- VAD menu option: `Noise Reduction (WebRTC APM)`; default OFF.
- Processing scope: mono signed 16-bit PCM supplied to VAD analysis only.
- Frame contract: 10 ms at 16 kHz.
- WebRTC configuration: moderate noise suppression ON; echo cancellation, AGC1, AGC2, and high-pass filtering OFF.
- Original video/audio files are never rewritten.
- Cache keys and detector provenance separate filtered and unfiltered runs.

## Supply chain and licensing

- Source package: freedesktop `webrtc-audio-processing` tag `v2.1`, commit `846fe90a289f58b7c9303a635142aa2c7caa93e5`.
- Device and simulator arm64 archives are source-built and pinned by SHA-256 in `ios/ThirdParty/WebRTCAPM/SOURCE.md`.
- WebRTC BSD license/PATENTS, Abseil Apache-2.0, and the upstream RNNoise BSD notice are included in the repository and app resources.
- The final linked implementation includes upstream RNNoise RNN VAD symbols and fixed weights. This is not a separately downloaded Taption recognition model.
- `RNNoiseSharedCacheDriftPolicy` exists only under `TaptionTests`; Taption does not have a standalone RNNoise filter or reusable RNNoise product pipeline.

## Proof stages

- Source-built XCFramework: device arm64 and simulator arm64 PASS.
- Generic iOS build: PASS (`ios/Reports/Logs/webrtc-apm-generic-build.log`).
- Final generic Debug and Release builds: PASS (`ios/Reports/Logs/webrtc-apm-final-generic-debug-219.log`, `ios/Reports/Logs/webrtc-apm-final-generic-release-219.log`).
- Connected-iPad focused tests: `3/3 PASS` at `ios/Reports/XCResult/webrtc-apm-final-218.xcresult`.
  - chunked 10 ms APM processing matches whole-buffer processing;
  - detector provenance is `webrtc_vad_bsd+webrtc_apm_ns_bsd`;
  - physical UI and real-file VAD gate produces non-empty APM results.
- Real 180.05-second fixture runtime:
  - input size `185,476,154` bytes;
  - extraction `1,804 ms`;
  - `177` speech ranges;
  - state `loaded 177 ranges WebRTC VAD + APM Noise Suppression (BSD)`;
  - log `ios/Reports/Automation/WebRTCAPM-218/20260712-200029-webrtc-apm-218-latest.jsonl`.
- Visual proof:
  - toggle ON: `ios/Reports/XCResult/webrtc-apm-final-218-attachments/EFB9B3C0-75DA-4277-A103-8B7FA4927036.png`;
  - completed waveform/VAD overlay: `ios/Reports/XCResult/webrtc-apm-final-218-attachments/5A68F72F-90BD-43F0-A645-117367B2E872.png`.
- Final connected-iPad install/launch: PASS, `01.01.87 (219)`.

## Recognition-quality boundary

- This proof establishes APM processing, VAD detector provenance, runtime, and UI behavior. It does not establish improved Whisper WER.
- The option filters the PCM used to derive VAD speech windows. It does not replace the audio supplied to Whisper recognition with APM-filtered PCM.
- Before expanding APM to Whisper recognition audio or changing the option to default ON, compare OFF/ON on the same real noisy and clean Taption media. Record transcript reference, WER/no-harm, selected VAD windows, latency, and failure rate separately.

## Remaining gate

- The feature is default OFF and does not remove any supported iPad.
- Low-end supported-iPad CPU, thermal, battery, and Recognition-latency comparison remains open before changing the default to ON.
- Same-content Whisper OFF/ON WER and clean-audio no-harm evidence remains open; the current `177`-range device proof is not a substitute for recognition-quality proof.
- Final Cut/FCPXML validation is outside this batch and remains deferred by owner direction.
