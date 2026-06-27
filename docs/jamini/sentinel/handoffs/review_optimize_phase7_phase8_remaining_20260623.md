# DEX_REVIEW_READY: Optimize Phase 7/8 Remaining Items & Evidence Gates QA Review (2026-06-23)

This document provides an architectural QA review of the remaining items in Phase 7 and Phase 8 of `optimize.md`. It categorizes pending items into code-level vs. device/simulator-level evidence requirements, and exposes critical "false confidence" (거짓 신뢰) risks across drag commits, selection sync, backend comparisons, and regression checklists.

---

## 🔍 Code-Level vs. Simulator/Device Evidence Categorization

To prevent premature phase closeouts, the remaining tasks are split into two distinct verification gates:

### 1. Code-Level Closure Candidates (Static Proof)
These can be marked complete by code patches, target flag toggles, and mock XCTests:
* **`Commit model changes only on drag end`**: Toggle the production default value of `AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW` to `true` (making render-only preview the default path) and lock in test assertions.
* **`Switch default backend to .metal`**: Modify `defaultTimelineRenderBackend` to `.metal` in `TimelineRenderPerformanceTuning.swift` once code-level parity is verified.

### 2. Simulator/Device Evidence Required (Dynamic Proof)
These **MUST NOT** be marked complete without live 11/13-inch simulator metrics or real iPad interaction logs:
* **`Preserve playhead and selection sync in normal and edit mode`**: Focus retention, keyboard presentation, and editor cursor sync depend heavily on UIKit/SwiftUI focus cycle synchronization which cannot be mocked. Requires simulator screen recordings or direct trace logs.
* **`Run backend comparison (swiftui vs. layer vs. metal)`**: Absolute metrics (`frame_drop_ms`, `CPU p95`, `RSS memory`) during a 60-second playback and 20-scrub script require actual profiling logs.
* **`Regression Checklist (20+ items)`**: Visual parity (such as playhead tail clipping, alignment of waveform peaks, and simultaneous display of multi-modals like AdMob and autosave recovery) can only be verified by actual UI execution.

---

## ⚠️ False Confidence (거짓 신뢰) Risks & Countermeasures

### 1. `commit-only-on-drag-end` False Confidence
* **Risk**: XCTests easily pass by verifying that `subtitles` stays unchanged during updates and mutates only on finish. However, in real workflows:
  - If a drag gesture is interrupted or fails to send the release/end event (due to concurrent alert sheets or frames dropping), the commit callback is lost, leading to user edits silently rolling back.
  - If the 10-second autosave scheduler fires *during* a drag, it saves the unchanged `subtitles` model, potentially wiping recent edits if the app crashes before drag release.
* **Countermeasure**: Add stress tests simulating gesture interruptions (cancellations) and concurrent autosave ticks during active preview states.

### 2. `normal/edit selection sync` False Confidence
* **Risk**: Frame-tick sync tests pass cleanly in mock models. In reality:
  - When the user taps a segment *while playing*, the playhead clock sync (`syncPlaybackActiveSubtitleIfNeeded`) and the tap gesture callback simultaneously race to update `selectedSubtitleID`, causing selection flickering.
* **Countermeasure**: Verify playhead selection synchronization under rapid interactive seek/tap stressors.

### 3. `backend comparison` False Confidence
* **Risk**: Measuring CPU and memory on a macOS-hosted simulator gives a false sense of security. The host CPU hides the main-thread layout invalidation overhead of SwiftUI.
  - Once deployed to a real 120Hz ProMotion iPad, same-frame publishes that were imperceptible on the simulator translate to visible hitches.
* **Countermeasure**: **Never promote Metal to default based solely on simulator metrics**. Require real-device profiling logs as the final gate.

### 4. `regression checklist` False Confidence
* **Risk**: Declaring VAD cache restore, project delete, and save-ad flows "unaffected" because their parsing tests are green.
  - **The presentation race**: Real-world crashes often occur when the interstitial launch ad dismisses exactly when the autosave recovery popup tries to present, causing UIKit hierarchy collision.
* **Countermeasure**: Execute manual verification sequences on simulator or connected iPad specifically targetting overlapping presentation lifecycles.

---

## 🧪 Verification Matrix & Proof

* **Current Status**: Structural review only. No code changes were committed to preserve the dirty worktree.
* **Verification Command**:
  ```bash
  xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests -quiet
  ```
