# Compatible devices

## Public contract

- Minimum platform: iOS/iPadOS 18.0. `IPHONEOS_DEPLOYMENT_TARGET = 18.0` is set
  on the project's Debug/Release plus the `TaptionTests` and legacy
  `Taption Tests` configurations (6 literals of 10 build configurations); the
  `Taption` app and `TaptionUITests` targets inherit the project value.
- Public device families: iPad and iPhone. `TARGETED_DEVICE_FAMILY = "1,2"` on
  the `Taption`, `TaptionTests` and `TaptionUITests` configurations; the legacy
  `Taption Tests` target is iPad-only (`= 2`).
- Algorithms, project format, editing semantics, analysis and export behavior
  are shared. Only layout and resource tuning may differ.
- Current connected baselines, confirmed from `devicectl` output in
  `ios/Reports/` (local, git-ignored): iPad Pro 12.9-inch 6th generation
  (`iPad14,6`, iPadOS 26.5.2, build 23F84) and iPhone 14 Pro (`iPhone15,2`,
  iOS 26.5.2) — see `ios/Reports/device-details-ipad-20260727.json` and
  `ios/Reports/Devices/device-list-601.json`. Each proof run still records the
  device it actually used.
- Simulator baseline for the shared destination is iPad Air 11-inch (M4); see
  `docs/quality_validation/VALIDATION.md` for the canonical command.

## Supported iPad families

Derived from the iOS/iPadOS 18 deployment target, not from a list the code
maintains:

- iPad Pro 12.9-inch, 3rd generation and later
- iPad Pro 11-inch, 1st generation and later
- iPad Air, 3rd generation and later
- iPad, 7th generation and later
- iPad mini, 5th generation and later

All iOS 18-compatible iPhones remain enabled. Oldest-device performance is a
release gate, not permission to silently change behavior.

## Resource policy

`ios/Taption/Core/Common/Utilities/DeviceResourceManager.swift` resolves the
device performance tier (high/medium/low, from physical memory, active cores
and idiom, demoted on Low Power Mode or serious/critical thermal state) and the
tier-derived `DeviceResourceProfile`: preview maximum resolution, waveform
resolution, forward buffer duration, deferred metadata/waveform load delays and
waveform extraction points-per-second/frame stride.

It does **not** own concurrency, cache or transient-memory tuning — those live
elsewhere and are the files to open for a worker-count or memory question:

- `ios/Taption/Core/Common/Utilities/AdaptiveResourceGovernor.swift` — burst
  width and worker throttling
- `ios/Taption/Core/Release/Media/AudioWaveformExtractor.swift` — extraction
  parallelism with reserved interactive cores
- `ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionModelCatalogStore.swift`
  — recognition worker count
- `ios/Taption/Core/Release/Media/VideoPreviewProxyCache.swift` — proxy cache

Editor responsiveness may use available cores and memory aggressively, but must
respond to memory pressure, thermal state, Low Power Mode and task expiration
without corrupting project data.

Original media, canonical subtitle timing, project save and export never switch
to lower-quality proxy truth. Proxies and codec compatibility outputs are
purgeable editor/cache artifacts.

AV1 uses native Apple decode when available; otherwise dav1d decode -> HEVC
compatibility output -> AVPlayer. Direct original-AV1 editor playback is not a
current release claim. Hardware AV1 support is probed by
`ios/Taption/Core/Codecs/MediaCodecCapabilityProbe.swift`
(`VTIsHardwareDecodeSupported`), but that probe currently reaches release code
only through codec-route diagnostics; the transcode that actually runs lives
under `ios/Taption/Core/Release/Media/`. See `CODEMAP.md`, MediaCodecRouteOwner.

STT2 and other large models must be optional, removable and loaded
sequentially. Disabling a model must not delete saved subtitles or projects.

## Change gate

Before changing deployment target, required SDK, codec route, background
execution, ML model, GPU requirement or device-specific layout:

1. inspect the affected `DeviceResourceManager` path;
2. run focused tests and the relevant physical-device proof;
3. update this file and the release note if support changes;
4. tell the owner before dropping any listed device.
