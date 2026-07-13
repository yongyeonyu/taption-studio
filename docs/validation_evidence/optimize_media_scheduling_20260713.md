# Media and scheduling optimization proof — 2026-07-13

## Scope audit

This closes the media/scheduling execution item removed from the runtime
optimization section now owned by `docs/planning_queue/ACTION_ITEMS.md`.

- Taption currently has no editor thumbnail-strip/image-prefetch feature.
  Therefore thumbnail scroll-direction prefetch and offscreen thumbnail
  cancellation have no production call site to modify. The two
  `AVAssetImageGenerator` owners are compatibility/cut processing, not editor
  thumbnails.
- Waveform extraction uses cancellable async reader tasks. Its audio sample
  loops already use `autoreleasepool`; peak and combined caches use bounded
  memory entries plus source-signature/versioned disk keys, mapped reads,
  atomic writes, byte/file limits and LRU pruning.
- Cut analysis decodes sequentially on a detached adaptive-priority task into a
  32x18 buffer. The fallback asynchronous image generator uses a 144x81
  maximum. The sequential loop now checks cancellation and cooperatively yields
  every 120 accepted samples.
- AV1/WebM compatibility conversion is owned by async service/transcoder
  methods. Only progress and final model publication return to the main actor;
  cancellation and temporary-output cleanup remain explicit.
- Timeline scrubbing uses a tolerant, completion-coalesced seek. Gesture release
  requests an exact zero-tolerance seek.
- Memory-warning/critical governor shedding now clears in-memory waveform,
  combined waveform/VAD and speech-region memoizers. Disk caches remain bounded
  and are not destroyed by transient memory pressure.
- Existing derived disk persistence is kept for expensive waveform/VAD results.
  Editor thumbnails do not exist, and cheap frame-to-X/layout maps remain
  retained in memory with precise invalidation instead of adding storage.
- The retained 4K media profile found nominal thermal completion, AV1 cancel
  cleanup with zero temporary files and stable large-HEVC playback. Existing
  mapped reads/autorelease pools are retained; no blanket mapped-read or
  autorelease rewrite was promoted without a measured peak reduction.

## Automated proof

- Focused suites: `AdaptiveResourceGovernorTests`, `PlaybackSeekPolicyTests`,
  `WaveformAsyncLoaderTests`, `WaveformLowResolutionCacheTests`,
  `WaveformColumnRenderCacheTests`, `VideoCutBoundaryBackgroundDetectorTests`,
  and `VideoPreviewProxyCacheTests` — `74/74 PASS`, failures `0`, skipped `0`.
- Test log:
  `ios/Reports/Logs/optimize-media-scheduling-focused-tests-final.log`.
- Final combined generic iOS build: PASS; log:
  `ios/Reports/Logs/optimize-execution-final-generic-build.log`.
- Retained media-memory proof:
  `docs/validation_evidence/media_peak_memory_v01.01.52.md`.

## Proof boundary

The current session proves source ownership, cancellation/yield/cache-shedding
wiring and focused policy behavior. It does not claim a new physical-device
performance comparison; both connected devices were unavailable. The separate
oldest-supported-iPad Instruments A/B remains open.
