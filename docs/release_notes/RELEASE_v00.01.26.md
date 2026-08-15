# Taption 00.01.26 (127)

- Release app version: `00.01.26`
- Document version: `00.01.26-ios`
- TestFlight build number: `127`
- Engine contract: `01.15.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Removes zoom-in fling and its public CoreEngine release-classification APIs;
  pinch now commits only the continuously measured magnification while the
  explicit triangle zoom preset remains available.
- Restricts whole-subtitle move chrome to the subtitle under the finger with a
  black fill, white text and red outline; crossed subtitles keep their normal
  style while following live reordered geometry.
- Removes boundary-arrow hold-to-reorder promotion so arrows remain trim-only,
  and guarantees finger release, system cancellation and app switching end the
  move session immediately, with cancellation restoring canonical timing.
- Adds subtitle-only continuous edge scrolling in the outer 64 pt at a fixed
  `720 pt/s`; leaving the band, releasing or cancelling stops it immediately.
- Marks both time tags of every directly moved or crossed subtitle yellow until
  a successful project or SRT save, while overlap errors retain red priority.

## Evidence status

- Final focused Simulator regression passed `321/321` with zero failures or
  skips; the zero-execution gate confirmed all 321 tests executed.
- CoreEngine API/package regression passed `123/123`; its NLE edit benchmark
  measured p95 `2.639 ms` and max `2.816 ms` against the `4.167 ms` 240 Hz
  synchronous-work budget.
- Release checkpoint, version agreement and documentation validation passed for
  this exact closed change set.
- Serialized Release build, signing, install, launch and installed identity
  readback passed for source revision
  `3934670570559ce1eb914c9c998b04bbd15d636e`: the connected iPad reports
  `com.taption.studio`, version `00.01.26`, build `127`, and the signed app
  provenance embeds that exact source SHA.
- Connected-iPad automation passed `1/1` with eight UIKit trackpad drags across
  0%, 20%, 50% and 100% zoom. Per-drag move-to-visual p95 peaked at `2.268 ms`
  and callback max at `3.420 ms`, below the `4.167 ms` synchronous-work budget.
  Separately observed main-run-loop busy spans reached `483.96 ms`; this lane
  does not classify those unattributed spans as gesture-callback work or prove
  stall-free 240 Hz presentation.
- Automation and owner-finger observation remain separate. Subtitle body
  long-press release, cancellation, moving-only chrome and fixed-speed edge
  scrolling still require a representative owner-finger observation.
- TestFlight/App Store upload is not authorized for this cycle.
