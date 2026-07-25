# RNNoise Audio Noise Reduction Review

## Purpose

- Track whether RNNoise can become a future Taption audio noise-reduction
  preprocessing option.
- Keep this separate from current release Recognition proof. Do not ship RNNoise
  code, models, binaries, or UI until license, model packaging, device
  performance, and App Review surfaces are all explicitly approved.

## Source Review

- Upstream source: https://gitlab.xiph.org/xiph/rnnoise
- Convenience copy used for browsable review: https://github.com/xiph/rnnoise
- License status from browsed source: BSD-3-Clause.
- RNNoise is a C audio noise-suppression library. The documented demo tool uses
  raw 16-bit mono PCM at 48 kHz and writes raw 16-bit PCM output.
- The upstream README notes that model files are downloaded from Xiph servers by
  the build script because they are too large for the repository. Taption must
  therefore treat source code and model artifacts as separate review surfaces.
- Loadable model support exists upstream, but any model file would need Taption
  checksum/version metadata and app-container lifecycle proof before shipping.

## RNNoise Source Notice Capture

- Source pin used for the current review:
  - Official upstream URL: https://gitlab.xiph.org/xiph/rnnoise
  - Browsable convenience copy: https://github.com/xiph/rnnoise
  - Reviewed convenience-copy commit:
    `70f1d256acd4b34a572f999a05c87bf00b67730d`
  - Reviewed convenience-copy archive SHA-256:
    `f61ee0b3f4c4cd337303e003d333357c5eaf25ef5d75a742109ee59e9a0a3932`
  - Reviewed archive byte count: `93359`
- Notice text captured from the reviewed `COPYING` file:
  - Copyright (c) 2007-2017, 2024 Jean-Marc Valin
  - Copyright (c) 2023 Amazon
  - Copyright (c) 2017, Mozilla
  - Copyright (c) 2005-2017, Xiph.Org Foundation
  - Copyright (c) 2003-2004, Mark Borgerding
  - Redistribution and use in source and binary forms, with or without
    modification, are permitted when the BSD 3-Clause conditions are met.
  - Neither the name of the Xiph.Org Foundation nor the names of its
    contributors may be used to endorse or promote products derived from this
    software without specific prior written permission.
- This notice capture is documentation proof only. It does not add RNNoise to
  app Help, App Store copy, or the app target while the feature remains hidden
  and blocked.

## RNNoise Model Artifact Metadata

- Model artifact path from the reviewed source's `model_version` /
  `download_model.sh` contract:
  - `https://media.xiph.org/rnnoise/models/rnnoise_data-0a8755f8e2d834eff6a54714ecc7d75f9932e845df35f8b59bc52a7cfe6e8b37.tar.gz`
  - Artifact SHA-256 / version:
    `0a8755f8e2d834eff6a54714ecc7d75f9932e845df35f8b59bc52a7cfe6e8b37`
  - Artifact byte count: `58603099`
- Verified artifact contents:
  - `src/rnnoise_data.c`: SHA-256
    `d6021b7697677c4d2274c912975e143765552b0e6f25500aa660fdb4a9849be5`,
    byte count `78003012`
  - `src/rnnoise_data_little.c`: SHA-256
    `eea1aa6fd8726d161876508a6f7d79022bf6ec82508660b4c1ac27c4f9b76c04`,
    byte count `30121147`
  - `models/rnnoise10Ga_12.pth`: SHA-256
    `1f495605b553ce1f64643e3732249ede58a72c062f42c53e9f929bbd1b1ff31c`,
    byte count `11544286`
  - `models/rnnoise10Gb_15.pth`: SHA-256
    `ff1f6b2a63dcf3b74eff95a77d4deb1b75e26a3a7fa6e4921210086313f412ba`,
    byte count `11544286`
- The reviewed model tarball does not include a separate model license file.
  Keep `model_license_named=false` in the acceptance audit until legal/App
  Review explicitly accepts the model license surface. Pinning checksum and byte
  count alone is not release approval.
- License-file review status is pinned in
  `ios/Reports/ValidationEvidence/rnnoise_source_model_acceptance_20260702.json`:
  the reviewed model tarball license-file check is complete, no separate model
  license file is present, and model license acceptance remains
  `blocked_missing_separate_license`.

## Taption Integration Boundary

- First acceptable prototype: offline preprocessing of an extracted clip-audio
  cache, then hand the denoised PCM/audio file to the existing Recognition
  pipeline.
- Do not put RNNoise on the playback/editor hot path. Playback, scrubbing,
  waveform rendering, and subtitle editing must remain responsive while
  preprocessing runs.
- Do not add RNNoise as a realtime microphone feature in this item. That is a
  separate voice-input product surface.
- Do not bundle training tools or Python dependencies in the app target.
- Do not fetch RNNoise model files at app runtime until model manifest,
  checksum/version display, update/delete behavior, and App Review wording are
  approved.

## Required Proof Before Implementation

- License:
  - BSD-3-Clause notice text captured in app notices.
  - Source commit/tag pinned.
  - Model artifact source, license, checksum, byte count, version, and update
    policy recorded.
- Build:
  - C wrapper builds for iOS device and simulator without x86-only flags.
  - No Python/training dependencies linked into app target.
  - No dynamic runtime model download in first prototype.
- Audio correctness:
  - AVAssetReader extraction to 48 kHz mono PCM.
  - RNNoise-processed output is converted back into the existing shared clip
    audio cache format.
  - Duration drift and sample-count drift are bounded.
- Performance:
  - Low-end iPad/iPhone CPU, memory, thermal, and battery proof.
  - Recognition first-visible/final latency compared against current
    denoise/clear-voice path.
  - Playback/edit responsiveness measured while preprocessing runs.
- Product:
  - Release surface decision: hidden/internal until proof passes.
  - Help/App Review copy updated only when the feature becomes user visible.

## RNNoise Model Lifecycle Policy

- Version display:
  - A future RNNoise model row must show the pinned Taption model artifact name,
    version, checksum status, byte count, and installed date from local manifest
    metadata.
  - Version display is proof-only until a reviewed source/model artifact is
    accepted; no user-visible RNNoise row ships in the first public release.
- Update button:
  - The update button must stay hidden unless Taption has an accepted replacement
    model artifact with pinned version, checksum, byte count, license, and App
    Review/privacy wording.
  - The update action must install only the accepted local/bundled artifact path
    or a Taption-controlled manifest-approved artifact. It must not fetch
    arbitrary RNNoise model files at app runtime.
- Delete behavior:
  - Delete must remove only the RNNoise model/cache directory and sidecar
    manifest owned by the hidden/internal denoise prototype.
  - Delete proof must show no effect on Whisper/Auto Caption model folders,
    shared clip-audio cache ownership, playback, subtitle editing, or export.

## RNNoise App Review / Privacy Wording Draft

- This feature is hidden/internal and is not part of the first public release.
- App Review wording:
  - Noise reduction, when enabled in a future release, processes audio locally on
    device.
  - Future RNNoise preprocessing would run before Auto Caption consumes the
    local clip-audio cache.
  - No user media is uploaded to an external server for RNNoise processing.
  - RNNoise model resources are local ML resource files, not executable code.
  - Runtime model download remains disabled until Taption has an accepted
    source/model artifact, license surface, version/checksum metadata, and
    connected-device performance proof.
- Privacy wording:
  - Taption does not collect or transmit source video, source audio, denoised
    audio, or generated model cache files for RNNoise processing.
  - Delete removes RNNoise-owned model/cache files only.
  - RNNoise processing must not change the existing paid-first/no-ads privacy
    posture or the current Data Not Collected App Store privacy answer without
    a separate owner review.

## Current Decision

- License review is compatible enough for a future spike, but not sufficient for
  release.
- `2026-07-02`: the first local wrapper spike is test-target only and remains
  outside the app target. `OfflineNoiseReductionPrototypeBridge` processes
  generated 48 kHz mono `Int16` PCM through a C wrapper, preserves sample
  count/duration, reports 480-sample frame and tail counts, and rejects
  undersized output buffers.
- `2026-07-02`: focused proof also writes a generated 48 kHz mono WAV fixture,
  extracts PCM with `AVAssetReader`, feeds the test-target C wrapper, writes a
  temporary processed PCM cache file, and verifies cleanup. This is still not an
  app-target RNNoise integration.
- `2026-07-02`: the proof writes and reloads a sidecar manifest for the
  processed PCM cache with schema, processor label, sample rate, channel count,
  `pcm_s16le` encoding, input/output sample counts, duration, frame/tail counts,
  and byte count, so the shared clip-audio cache handoff shape is now pinned.
- `2026-07-02`: source/model acceptance is fail-closed. The current evidence file
  `ios/Reports/ValidationEvidence/rnnoise_source_model_acceptance_20260702.json`
  remains `blocked`, and `audit_rnnoise_source_model_acceptance.py` must report
  `accepted` before any RNNoise source/model code moves into the app target.
- `2026-07-12`: the pure shared-cache drift policy was moved from
  `ios/Taption/` to `ios/TaptionTests/` after the release-surface audit caught
  its accidental app-target membership. Its policy proof remains available,
  while the production target again contains no RNNoise runtime symbol.
- `2026-07-02`: model artifact name, version/checksum, byte count, and content
  checksums are pinned from the official Xiph model tarball. The acceptance gate
  remains blocked because the model license, App Review/privacy approval, and
  device performance proof are still missing.
- RNNoise remains a parked P2 prototype candidate. The next concrete step is a
  reviewed hidden/internal source/model wrapper plus shared clip-audio cache and
  device performance proof, with no app-visible UI and no runtime model
  download.
