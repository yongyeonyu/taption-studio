# Compatible Devices

Last updated: `2026-06-27`

## Current app target
- Platform target: `iOS / iPadOS 18.0`
- Device families: `iPad`
- Public release scope: `iPad landscape + iPad portrait integrated edit mode`
- Next device roadmap: `iPhone support`
- Current rule: if a future feature or SDK change removes support for any device below, update this file and mention the drop in the release summary before shipping.

## Runtime resource policy
- Taption uses `DeviceResourceManager` to auto-tune preview resolution, waveform density, and deferred loading based on device memory, CPU, low-power mode, and thermal state.
- The current public release intentionally targets only the iPad family. Landscape remains the full editing surface, while portrait is limited to the integrated edit mode with software keyboard and touchpad.
- External hardware keyboards add editing and shortcut input without changing the current normal-mode layout or orientation.
- Older supported iPads may run with lower preview resolution or lighter waveform density, but they remain in the supported list.
- AV1 source media is currently opened through Taption's compatibility-transcode path: the source is detected as AV1, converted to H.265 / HEVC, and the HEVC output is loaded into the native AVPlayer editor path. Direct AV1 editor playback with a software decoder is not the current release path and needs a separate proof gate if revived.
- File-based AV1 compatibility output is stored as a bounded, purgeable `_enc` cache in `Library/Caches`. Reopen reuses it only when source size, modification time, and duration still match; Clear Cache removes it. This reduces repeated software transcode cost without removing older iPads from support.
- Medium/low resource tiers generate a purgeable 720p/540p local preview proxy in the background after the first open. Later opens use the proxy only for editor playback; metadata, waveform, timeline source, project save and export remain bound to the original full-resolution media. High tier keeps direct original playback.
- On-device Auto Caption uses `DeviceResourceManager` and `WhisperRecognitionPerformanceProfile` to choose worker count, clip/window limits, and warnings. The first public release keeps Small Multilingual as the default model path; Medium/Large remain gated until model manifest, checksum, thermal, battery, memory, and real-device proof are accepted.
- Auto Caption model resources are stored in the app container and are removable from the subtitle-side Auto Caption menu. Removing a model must not delete final subtitles or local project data.
- VAD offers default-OFF WebRTC APM noise suppression on 16 kHz mono analysis PCM. It does not rewrite media or remove any supported iPad; low-end CPU/thermal/battery proof remains required before changing the default to ON.
- User-started Auto Caption, VAD, and Video Analysis share a continued-analysis session. On iPadOS 26 and later, Taption can submit a CPU `BGContinuedProcessingTaskRequest`; iPadOS 18 through 25 use finite `beginBackgroundTask` time. Current real-iPad proof shows the request registers and starts, but AVFoundation frame decoding stops shortly after Home because the shipping provisioning profile does not include Background GPU Access. Do not claim long-media background completion until that account capability and a new device proof pass.
- Continued analysis keeps the normal burst worker budget after backgrounding, but critical memory pressure, serious/critical thermal state, Low Power Mode, system expiration, user force-quit, and unavailable Background GPU capability remain safety/OS gates. No supported device is removed by the CPU route.

## Deferred device families
- iPhone is not part of the first public release.
- The next device-surface roadmap is `iPhone support`.

## Supported iPad models
- iPad Pro (M4)
- iPad Pro 12.9-inch (3rd generation and later)
- iPad Pro 11-inch (1st generation and later)
- iPad Air (M2)
- iPad Air (3rd generation and later)
- iPad (7th generation and later)
- iPad mini (5th generation and later)

## Release rule
- Every release that changes `deployment target`, `SDK requirements`, `GoogleMobileAds`, `AVFoundation export`, `Speech`, or `GPU-heavy rendering` must re-check this file.
- If a feature becomes unsupported on part of the current iPad list, do not silently ship it. Update this file, update `AGENTS.md`, and call out the dropped devices in the release notes.
