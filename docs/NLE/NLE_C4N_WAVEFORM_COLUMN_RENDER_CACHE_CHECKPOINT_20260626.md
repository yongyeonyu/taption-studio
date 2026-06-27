# NLE C4n Waveform Column Render Cache Checkpoint

- date: `2026-06-26`
- branch: `main`
- lane: `C4. Render Surface / Static-Dynamic Split`
- base commit: `d543750c`
- goal: move waveform column derivation behind an explicit render-signature
  cache before the larger retained/tiled waveform surface work.

## Change

- Added `WaveformColumnRenderCache`.
- `DetailedWaveformView` now resolves drawing geometry in a `GeometryReader`,
  obtains waveform columns through the render cache, and lets Canvas draw the
  already-resolved columns.
- The cache signature includes waveform descriptor fields, cache level shape,
  visible time window, width, max height, and waveform column mode.

## Why

The waveform column path was still owned directly by the Canvas draw closure.
That made it hard to distinguish stable render data from per-draw painting and
blocked the next NLE step toward retained/tiled waveform surfaces. This
checkpoint keeps visible behavior intact while creating a cache owner and
tests for same-signature reuse.

## Validation

- focused waveform column/cache tests passed:
  `ios/Reports/Logs/nle-c4n-waveform-column-render-cache-tests.log`
- generic iOS build passed:
  `ios/Reports/Logs/nle-c4n-generic-ios-build.log`

## Remaining Proof

- The waveform is still a visible-window render path, not yet a retained/tiled
  full timeline surface.
- Fresh physical iPad CPU and visual proof is still required.
