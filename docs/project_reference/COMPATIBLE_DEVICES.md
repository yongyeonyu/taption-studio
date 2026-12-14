# Compatible devices

## Public contract

- Minimum platform: iOS/iPadOS 18.0. `IPHONEOS_DEPLOYMENT_TARGET = 18.0` is set
  on the project's Debug/Release plus the `TaptionTests` and legacy
  `Taption Tests` configurations (6 literals of 10 build configurations); the
  `Taption` app and `TaptionUITests` targets inherit 18.0 for iOS/iPadOS, and
  `Taption` also sets `SUPPORTS_MACCATALYST = YES` with
  `"IPHONEOS_DEPLOYMENT_TARGET[sdk=macosx*]" = 26.0` (`MACCAT1205`).
- Device families in `ios/taption.xcodeproj/project.pbxproj`: the `Taption` app
  target sets `TARGETED_DEVICE_FAMILY = "2,6"` (iPad and Mac Catalyst; iPhone
  family `1` is excluded from the shipped app target); the six test-target
  configurations (`TaptionTests`, `TaptionUITests`, `Taption Tests`) keep
  `TARGETED_DEVICE_FAMILY = "1,2"`. The public App Store release stays iPad-only
  until the owner adds Mac or iPhone in App Store Connect
  (`docs/product_behavior/MULTIPLATFORM_SUPPORT_PLAN.md`, `ACTION_ITEMS.md` `RB-002`).
- Algorithms, project format, editing semantics, analysis and export behavior
  are shared. Only layout and resource tuning may differ.

## Supported iPad families

Derived from the iOS/iPadOS 18 deployment target, not from a list the code
maintains:

- iPad Pro 12.9-inch, 3rd generation and later
- iPad Pro 11-inch, 1st generation and later
- iPad Air, 3rd generation and later
- iPad, 7th generation and later
- iPad mini, 5th generation and later

iPhone source stays in the repository (tested through the `"1,2"` test targets)
and is scheduled after Mac (`MULTIPLATFORM_SUPPORT_PLAN.md`). Oldest-device
performance is a release gate, not permission to silently change behavior.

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
under `ios/Taption/Core/Release/Media/`. See `CODEMAP.md` “Codec route and AV1 workflow”.

STT2 and other large models must be optional, removable and loaded
sequentially. Disabling a model must not delete saved subtitles or projects.
Current model memory gates in source: Cohere Transcribe 2.0 requires 8 GB
nominal RAM (7 GiB physical memory, `COH8GB1213`, while Cohere 2.0 Nano has no
RAM gate), and local Qwen LLM polish requires 4 GiB physical memory.
