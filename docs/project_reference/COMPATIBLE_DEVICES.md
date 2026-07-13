# Compatible Devices

Last updated: `2026-07-13`

## Current app target
- Platform target: `iOS / iPadOS 18.0`
- Device families: `iPad + iPhone`
- Public release scope: shared editing/analysis/export behavior on iPad and
  iPhone, with device-specific screen layout only
- Current iPhone validation baseline: `iPhone 14 Pro (iPhone15,2)`
- Current rule: if a future feature or SDK change removes support for any device below, update this file and mention the drop in the release summary before shipping.

## Runtime resource policy
- Taption uses `DeviceResourceManager` to auto-tune preview resolution, waveform density, and deferred loading based on device memory, CPU, low-power mode, and thermal state.
- The current public release targets iPad and iPhone. Editing algorithms, UX
  scenarios, project I/O, Auto Caption, Video Analysis, timeline behavior and
  export policy are shared; only the screen layout is split by device family.
- iPhone uses the Phone layout and `DeviceResourceManager` resource tier. The
  video overlay menu is placed before Canvas, and subtitle editor rows display
  exactly three standard rows without truncating stored subtitle text. The
  top-positioned main playback widget owns a separate 64pt lane above the
  touch widget so it does not overlap the global canvas, zoom toolbar or
  trackpad.
- External hardware keyboards add editing and shortcut input without changing the current normal-mode layout or orientation.
- Older supported iPads may run with lower preview resolution or lighter waveform density, but they remain in the supported list.
- AV1 source media stays on the native Apple path when hardware decoding is available; otherwise pinned `dav1d 1.5.2` performs only AV1 software decode and Apple frameworks write the bounded H.265 / HEVC compatibility output loaded by AVPlayer. WebM uses `libwebm 1.0.0.32` demux, decoder-only `libvpx 1.15.2` VP8/VP9 decode and `Opus 1.5.2` audio decode before Apple HEVC/AAC output. `DeviceResourceManager` continues to bound transient decode memory and cache work, so this addition does not remove an existing public iPad or iPhone from support. Motion JPEG is not supported.
- File-based AV1 compatibility output is stored as a bounded, purgeable `_enc` cache in `Library/Caches`. Reopen reuses it only when source size, modification time, and duration still match; Clear Cache removes it. This reduces repeated software transcode cost without removing older iPads from support.
- Medium/low resource tiers generate a purgeable 720p/540p local preview proxy in the background after the first open. Later opens use the proxy only for editor playback; metadata, waveform, timeline source, project save and export remain bound to the original full-resolution media. High tier keeps direct original playback.
- On-device Auto Caption uses `DeviceResourceManager` and `WhisperRecognitionPerformanceProfile` to choose worker count, clip/window limits, and warnings. The first public release keeps Small Multilingual as the default model path; Medium/Large remain gated until model manifest, checksum, thermal, battery, memory, and real-device proof are accepted.
- The optional internal/TestFlight STT2 lane is visible without Admin Mode and
  uses a separately downloadable Whisper
  Large-v3 Turbo 632 MB resource. Its default mode rechecks only STT1 omissions,
  speech-backed long gaps and low-confidence ranges, then publishes one final
  assembled subtitle track. iPhone is selective-only; full-track comparison is
  disabled. On iPad, full comparison requires high tier, at least 7 GB physical
  memory, nominal thermal state, charging/full battery state, Low Power Mode
  off and no warning/critical memory pressure. These gates disable STT2 rather
  than dropping any currently supported iPhone or iPad. STT1 and STT2 Core ML
  caches are loaded sequentially and released at the lane boundary to avoid
  retaining both models on mobile.
- Auto Caption model resources are stored in the app container and are removable from the subtitle-side Auto Caption menu. Removing a model must not delete final subtitles or local project data.
- VAD offers default-OFF WebRTC APM noise suppression on 16 kHz mono analysis PCM. It does not rewrite media or remove any supported iPad; low-end CPU/thermal/battery proof remains required before changing the default to ON.
- User-started Auto Caption, VAD, and Video Analysis share a continued-analysis session. On iPadOS 26 and later, Taption submits a CPU `BGContinuedProcessingTaskRequest`; iPadOS 18 through 25 use finite `beginBackgroundTask` time. Auto Caption loads every WhisperKit Core ML stage with CPU + Neural Engine compute so background correctness does not depend on Background GPU Access. Current source tests and generic build pass, while long-media Home/lock/app-switch completion still requires a new physical-device proof.
- Continued analysis keeps the normal burst worker budget after backgrounding, but critical memory pressure, serious/critical thermal state, Low Power Mode, system expiration and user force-quit remain safety/OS gates. Background GPU Access is an optional future acceleration gate, not a correctness requirement. No supported device is removed by the CPU route.

## Supported iPhone models
- iPhone 14 Pro is the current connected-device release proof baseline.
- Other iOS 18-compatible iPhones remain enabled through the same target and
  automatic low/medium resource tuning. Oldest-device performance and memory
  proof remains an explicit release-quality gate rather than a different UX or
  algorithm contract.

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
