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
- A serialized Release device build, signing, install, launch and installed
  bundle/version/build/source-SHA readback must pass for the committed candidate
  revision.
- Connected-iPad automation and owner-finger observation remain separate. In
  particular, subtitle body long-press release, cancellation and fixed-speed
  edge scrolling require representative subtitles; automation cannot be
  reported as owner-finger feel.
- TestFlight/App Store upload is not authorized for this cycle.
