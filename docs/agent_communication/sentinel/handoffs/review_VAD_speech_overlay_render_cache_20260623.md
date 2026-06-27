# DEX_REVIEW_READY: QA Review of VAD Speech Overlay Render Cache (2026-06-23)

This document provides a QA regression review and design audit for caching the `WaveformSpeechOverlayLayout.snappedAndMergedSpeechRanges` calculation within the `DetailedWaveformView` rendering loop.

---

## 🔍 The Issue: Redundant Calculations in the Render Loop
In `DetailedWaveformView.swift` at line 16, the following line runs on every SwiftUI rendering tick (120Hz during ProMotion playback or scrolling):
```swift
let renderSpeechRanges = WaveformSpeechOverlayLayout.snappedAndMergedSpeechRanges(
    speechRanges,
    fps: cache.descriptor.fps
)
```
- **Vulnerability**: Since `speechRanges` (the VAD intervals) and `fps` are static properties of the loaded media asset, recalculating snapped frame boundaries and merging overlapping segments on every frame is a CPU leak.
- **Proposed Solution**: Introduce a `DetailedWaveformSpeechRangeMemo` class (similar to `DetailedWaveformColumnMemo`) to cache the result.

---

## ⚠️ Regression Risk & QA Audit Matrix

### 1. Visual Rendering Invariance (시각 결과 불변)
- **Audit**: The proposed cache must output the exact same `[WaveformSpeechRange]` array for identical input criteria.
- **Risk**: None, provided the caching key captures all functional inputs. The drawing logic in `drawSpeechOverlayBands` and `drawWaveformColumns` only depends on the resolved ranges, which will be structurally identical.

### 2. Cache Invalidation upon Input Changes (Invalidation triggers)
- **Audit**: The cache must invalidate immediately when the source file, project, or settings change.
- **Risk**: Invalidation fails if the cache key only checks `speechRanges`. If two different videos have the same number of ranges (or empty ranges), a collision could occur.
- **Countermeasure**: The cache key `Key` must contain:
  1. `sourceID: String` (from `cache.descriptor.sourceID` to invalidate across different video files).
  2. `fpsMilliframe: Int64` (to handle FPS adjustments or different transcoding profiles).
  3. `speechRanges: [WaveformSpeechRange]` (direct Equatable check of the range array).
- *Note*: It does **not** need to invalidate on `visibleRange` changes, as the visible window does not affect the global VAD frame alignment.

### 3. Concurrency and Thread Safety
- **Audit**: Ensure multithreaded view updates or background rendering tasks cannot trigger data races in the cache.
- **Risk**: SwiftUI views can be evaluated on different thread contexts during complex animation layouts. Storing mutable cache states in a reference object without locking can cause memory corruption.
- **Countermeasure**: Guard all read/write access to the internal `lastKey` and `lastMergedRanges` using a synchronization lock (`NSLock`), matching the thread-safety baseline in `DetailedWaveformColumnMemo`.

---

## 🛠 Proposed Code Snippet (Memo Class Design)

```swift
private nonisolated final class DetailedWaveformSpeechRangeMemo {
    private struct Key: Equatable {
        let sourceID: String
        let fpsMilliframe: Int64
        let speechRanges: [WaveformSpeechRange]
    }

    private let lock = NSLock()
    private var lastKey: Key?
    private var lastMergedRanges: [WaveformSpeechRange] = []

    func mergedRanges(
        sourceID: String,
        fps: Double,
        speechRanges: [WaveformSpeechRange]
    ) -> [WaveformSpeechRange] {
        let key = Key(
            sourceID: sourceID,
            fpsMilliframe: Int64((FrameClockSync.normalizeFPS(fps) * 1000).rounded()),
            speechRanges: speechRanges
        )

        lock.lock()
        if lastKey == key {
            let ranges = lastMergedRanges
            lock.unlock()
            return ranges
        }
        lock.unlock()

        let merged = WaveformSpeechOverlayLayout.snappedAndMergedSpeechRanges(speechRanges, fps: fps)

        lock.lock()
        lastKey = key
        lastMergedRanges = merged
        lock.unlock()
        return merged
    }
}
```

Integration in `DetailedWaveformView`:
```swift
@State private var speechRangeMemo = DetailedWaveformSpeechRangeMemo()

// Inside body:
let renderSpeechRanges = speechRangeMemo.mergedRanges(
    sourceID: cache.descriptor.sourceID,
    fps: cache.descriptor.fps,
    speechRanges: speechRanges
)
```

---

## 🧪 Test Case Expansion (WaveformSpeechOverlayLayoutTests)

To prevent false confidence, we should add unit test suites verifying:
1. **Cache Hits**: Repeated calls with same `sourceID`, `fps`, and `speechRanges` return the identical pre-calculated array (comparing pointer/identity of the returned array elements if possible, or verifying that it doesn't invoke the underlying layout calculator).
2. **Invalidation on Source Change**: Changing `sourceID` invalidates the cache.
3. **Invalidation on FPS Change**: Changing `fps` (e.g. 30 -> 60) invalidates the cache.
4. **Thread Safety Verification**: Concurrently calling `mergedRanges` from 10 different concurrent background tasks does not cause crashes or race conditions.
