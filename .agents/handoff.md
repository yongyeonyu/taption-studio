# Handoff Report — Sentinel Review Coordination

## Observation
1. **NLE/STT Parallel Architecture**: Playback stutter is triggered by `@MainActor` thread contention. Whisper STT progressive drafts, playhead updates, and timeline redrawing all compete on the MainActor, running O(N log N) segment calculations synchronously on every frame update.
2. **Large STT Model Lifecycle**: Incomplete compilation of Whisper models (due to interrupted downloads or compile phases) leaves empty/broken folders. The lifecycle checks only for `MelSpectrogram.mlmodelc`, triggering re-download loops if it's missing but other files exist. The Medium multilingual model is currently locked by runtime path gates.
3. **STT Medium Stuck Deletion**: Deletion routines miss hidden files inside the repository (e.g. Hugging Face `.cache` dot-folders) because they use `fileManager.enumerator` with `.skipsHiddenFiles` enabled. In addition, empty parent folders `<repo_owner>/<repo_name>` are not cleaned up.
4. **SubtitleFrameTrackView Splitting**: `SubtitleFrameTrackView.swift` is a 2,073-line file that makes merges and changes prone to conflict. A clean splitting plan has been mapped out to partition the file into 4 distinct roles using `internal` visibility.

## Logic Chain
- Synchronous MainActor execution of `applyWhisperProgressiveSnapshot` and time observers creates micro-hitches. Moving these to a three-tier architecture (STTWorkerActor -> SubtitleRepositoryActor -> MainActor ViewModels) resolves contention.
- Deletion logic skips Hugging Face cache files by skipping hidden folders. Removing the skip flag and running a post-delete parent-pruning check ensures total disk cleanliness.
- Splitting `SubtitleFrameTrackView.swift` into main view body, cache models, rendering overlay subviews, and helper computation modules preserves identical behaviour while ensuring small, manageable files.

## Caveats
- Moving structures to background actors requires ensuring thread safety (`Sendable` compliance) of cache structures.
- Pruning directories recursively must be scoped carefully to only clean up empty child directories inside `WhisperModels/Menu/models/` without touching unrelated data.
- Extraction of views and layout helpers from private structures to `internal` scope must be managed with group packaging to prevent namespace pollution.

## Conclusion
The codebase static audits are complete, and structured recommendations have been written to `docs/agent_communication/sentinel/handoffs/review_taption_sentinel_compiled_20260701.md`. Pointers are registered in `docs/agent_communication/sentinel/handoff.md`. The workspace is ready for parent review and implementation phase decisions.

## Verification Method
1. Compilation integrity: The project successfully builds (`xcodebuild` check).
2. Deletion cleanliness: Verified by scanning directories for hidden files and empty parent structures.
3. Automated regression checks: Beta device test runners verify gesture and viewport snapping metrics remain stable post-refactoring.
