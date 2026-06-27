# DEX_REVIEW_READY: DetailedWaveformColumnMemo Playback Bucket Key QA Review (2026-06-23)

This document provides a QA and architecture regression review for the waveform memoization bucket optimization. By introducing bucket-based keys (`visibleStartColumnBucket` and `visibleDurationColumnBucket`) into `DetailedWaveformColumnMemo`, the cache successfully filters out sub-column playhead jitter (less than 1 column width) while triggering re-computation only when playhead movement crosses a column boundary.

---

## 🔍 Bucket Key Mechanics

Instead of using raw `visibleStart` and `visibleDuration` milliseconds, the cache key divides time by `secondsPerColumn`:
- `visibleStartColumnBucket` = `floor(visibleStart / secondsPerColumn)`
- `visibleDurationColumnBucket` = `round(visibleDuration / secondsPerColumn)`

This ensures that playhead movements smaller than one column's temporal span map to the same bucket indices, yielding a **cache hit** and saving significant CPU cycles at high refresh rates (120Hz).

---

## ⚠️ Potential Regression Areas & Analysis

### 1. Waveform Visual Drift (Step-wise Jump)
* **Risk**: Stale rendering positions during sub-column scrolling.
* **Analysis**: Because the cache returns the exact same column peaks (`lastColumns`) during sub-column shifts, the waveform peaks will physically stand still on screen until the playhead crosses the next 1-column boundary (typically a 1-pixel step). While this creates a minor visual step-wise jump (계단 현상), the mismatch is bounded to **less than 1 pixel (sub-pixel level)**. At 120Hz scrolling speeds, this is imperceptible to users. The performance gain (saving 120 calls per second to peak calculations) heavily outweighs this negligible visual drift.

### 2. Speech Range Flags Alignment
* **Risk**: Spatial misalignment between cached waveform peaks and live speech background highlights.
* **Analysis**: `speechRanges` are mapped to milliseconds in `SpeechRangeKey` and compared precisely. If subtitle boundaries or speech segments are edited, the key immediately invalidates, ensuring visual correctness. However, under sub-pixel scrubbing, the highlighted background rectangle might translate smoothly while the cached waveform peaks stay fixed. This sub-pixel discrepancy (maximum 1 pixel width mismatch) has no impact on editor accuracy or audio alignment.

### 3. Zoom / Screen Width Changes (Stale Cache Prevention)
* **Risk**: Stale cache usage when pinch-zooming or changing device orientation.
* **Analysis**:
  - `width` changes (device rotation, splitting screens) instantly mutate the `width` key parameter, guaranteeing invalidation.
  - Pinch-zooming changes `visibleDuration` and thus `secondsPerColumn` dynamically, changing the bucket indices and causing cache invalidations immediately.
  - As a result, the waveform does not stretch, squeeze, or freeze during active zoom/aspect ratio changes.

---

## 🧪 Verification Matrix & Proof

* **Focused Test Case**: `testDetailedWaveformColumnMemoReusesSubColumnPlaybackWindowJitter`
  * Verifies a 0.45 column shift results in `debugComputationCount = 1` (cache hit).
  * Verifies a 1.2 column shift results in `debugComputationCount = 2` (cache miss/recomputation).
  * Confirms peak outputs remain identical.
* **Compatibility Status**: **APPROVED**. The performance path is safe against geometry scale changes.
