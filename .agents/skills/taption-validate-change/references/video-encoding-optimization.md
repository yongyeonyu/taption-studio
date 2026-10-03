# Video encoding optimization audit

Snapshot: 2026-08-23. This is a provenance and validation record, not a
dependency allowlist. Recheck upstream revisions and licenses before reuse.

## Smart-cut sync refresh — 2026-10-03 (`LLC003S297`)

- Official [LosslessCut 3.69.0](https://github.com/mifi/lossless-cut/releases/tag/v3.69.0)
  is the latest release read on this date (2026-06-04, tag commit `260603c`).
  Relevant additions are per-file track offsets, optional FFmpeg hardware
  acceleration for certain operations and warnings for insufficient surrounding
  keyframes. These changes do not prove a Taption sync fix.
- The upstream [Smart Cut issue](https://github.com/mifi/lossless-cut/issues/126)
  and README still classify it as experimental, with remaining seeking,
  audio-sample and subtitle-sync limitations. The technique re-encodes partial
  GOPs and copies the rest; arbitrary frame cuts are not fully bit-exact video.
- The [official FFmpeg download page](https://ffmpeg.org/download.html) lists
  9.0.2 (2026-09-18); this Mac's fixture/oracle CLI is already 9.0.2. FFmpeg is
  used only by the independent validation harness; no FFmpeg/GPL app code or
  dependency was added. Other candidates/private pins below were not refreshed
  by this focused check.
- Taption's independent AVFoundation engine now maps compressed media PTS/DTS
  through the source container edit, derives decoder preroll from keyframes,
  services every ready writer input and creates a boundary encoder only when
  needed. Float32 PCM replaces the extra AAC encode. Copied packet hashes,
  decoded frame IDs, absolute audio sample boundaries and pulse correlation
  must agree; a deliberate audio-offset negative control must fail.
- AAC reference clocks must agree before a sync verdict. Apple's
  [implicit encoder-delay contract](https://developer.apple.com/documentation/quicktime-file-format/historical_solution_implicit_encoder_delay)
  can remove 2112 priming samples when explicit sample-group signaling is
  absent. For actual LRF0085, independent `ExtAudioFile` reports that value and
  valid-frame count. Compare presentation PCM and normalize correlation by
  window energy; do not fit or shift an export to pass an oracle. Preserve the
  initial raw-decoder mismatch and require a deliberately shifted control to fail.
- Local evidence belongs in `ios/Reports/LLC003S297/`. Actual266 iPad LRF
  whole/reordered exports and a generated30-minute Files→Photos→re-export
  pass independent frame/sample checks. Generated Photos input does not close
  pre-existing camera MP4/Photos, original-container/external saved-byte,
  full-resolution performance, memory/thermal or human listening gates.

## First-party behavior used by Taption

- Apple `VTCompressionSession` documentation: submitted frames produce samples
  through the compression callback; `VTCompressionSessionCompleteFrames` forces
  pending frames to complete. Taption therefore does not force-complete the
  session after every submitted frame and flushes once at end-of-stream.
  <https://developer.apple.com/documentation/videotoolbox/vtcompressionsession-api-collection>
- Taption creates VideoToolbox sessions with
  `kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder`, reads
  `kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder` and the
  encoder ID, and fails before creating an output workspace unless the exact
  codec/profile/pixel-format/alpha session is confirmed. This is a narrow
  first-party implementation; no source from the projects below is copied.
- The owner's private `yongyeonyu/taption-encoder` repository was last
  reconciled at `main` revision
  `1fab2e446ce2d0f6a19774bc8c4568fe9226925a`. The 2026-08-23 refresh could
  not authenticate to the private remote from this Mac, so that revision stays
  the fail-closed reuse boundary until owner credentials permit a live refresh.
  Studio adopts only the first-party six-frame performance pipeline,
  source-frame-count hint and 0.1ms cooperative video backpressure from
  `TaptionVideoEncodingPlan.swift` and
  `HW_AppleHEVCCodecAlgorithm.swift`. The repository has no root license file,
  so this same-owner reuse is recorded as first-party source rather than a
  redistributable dependency. Its FFmpeg/libVLC bridges, ads, UI and software
  fallback are not imported. Following the owner's explicit fast-mode choice,
  Studio also adopts Taption Encoder's
  `PrioritizeEncodingSpeedOverQuality` request only for final burned or
  flattened H.264/HEVC output. VideoToolbox must accept that property before an
  output workspace exists. The selected canvas, exact FPS and source-derived
  codec/profile/bit-depth/bitrate/color requests remain unchanged, while Apple
  may trade marginal compression quality for speed at that same request.
  Transparent HEVC-alpha subtitle output remains quality-preserving and does
  not receive the speed-priority property.

## Current MIT candidates reviewed

| Project | Revision reviewed | License | Finding |
|---|---|---|---|
| [OxideAV VideoToolbox](https://github.com/OxideAV/oxideav-videotoolbox) | v0.0.3 `a8ef4c4314593`; HEAD `a86345c85f92` | MIT | Useful typed hardware-required and profile/rate-control reference. Its encoder forces `CompleteFrames` after every frame, so that synchronization shape was explicitly rejected for Taption's offline export. |
| [MetalPetal VideoIO](https://github.com/MetalPetal/VideoIO) | 2.3.1 `22f7c00083b7`; HEAD `1623b3d597d8` | MIT | Confirms a configurable reader/compositor/writer architecture. Taption already owns the required frame/color/alpha semantics, so adding the dependency has no demonstrated benefit. |
| [MetalPetal](https://github.com/MetalPetal/MetalPetal) | 1.25.2 `f9b78897bd42` | MIT; examples separately licensed | Render-graph fusion and context reuse are credible future experiments. No dependency or renderer replacement is accepted without same-fixture time, peak-memory, thermal and pixel/color comparisons. |
| [Maya](https://github.com/ronaldo-avalos/Maya) | v1.1 `ac51b3885b00`; HEAD `2e2541e775c7` | MIT | Current native transparent HEVC-alpha and multi-aspect export reference. Its product path does not prove a faster Taption encode, so no code was adopted. |

## Excluded copyleft routes

- [FFmpeg](https://github.com/FFmpeg/FFmpeg), refreshed at
  `b79d4c4c0a16`: LGPL/GPL configuration-sensitive distribution obligations;
  not approved for this paid closed-source app.
- [OBS Studio](https://github.com/obsproject/obs-studio), reviewed at
  `6d0083dd6116`: GPL-2.0; excluded.
- AGPL and unapproved LGPL implementations remain excluded even when their
  benchmark numbers look favorable.

## Acceptance gate

The code records `decode`, `subtitle_raster`, `compositing`,
`pixel_buffer_conversion`, `audio_copy`, `encode_submit`,
`encoder_backpressure`, `writer_backpressure`, and `encode_mux` stage times
plus the effective encoder ID/hardware flag. Accept an optimization only when
repeated runs of the same H.264, HEVC, HDR/10-bit and alpha fixtures improve
total time or the named target stage without increasing peak memory, thermal
severity or output mismatch. The build-143 4K HEVC baseline is 551,936 ms.
Simulator builds cannot satisfy this gate because they do not expose the iPad
hardware encoder.
