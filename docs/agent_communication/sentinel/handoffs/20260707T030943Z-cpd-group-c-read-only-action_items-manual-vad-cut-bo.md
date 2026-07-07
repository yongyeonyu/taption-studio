DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260707T030943Z-cpd
TIMESTAMP=2026-07-07T03:14:02Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260707T030943Z-cpd.json

I have enough to complete the read-only review. Returning the handoff via stdout.

---

DEX_REVIEW_READY
역할: 크피디
범위: Group C read-only — `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment` plan review (visual cut authority vs audio/VAD support, frame semantics, no-overwrite merge, smallest safe first slice). Read-only; no edits, no push, dirty worktree preserved (worktree was clean at main `8ce6f08f3`).

읽은 파일:
- `AGENTS.md`, `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md` (lines 103–111, 145–153, 220–228, 1110–1231)
- `ios/Taption/Core/Release/Media/VideoCutBoundaryBackgroundDetector.swift`
- `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
- `ios/Taption/UX/Release/FrameClockSync.swift`
- `ios/Taption/Core/Common/Project/AISSProjectReader.swift` (cut-boundary type + parse)
- `ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift` (persist path 255–439)
- `ios/Taption/UI/Release/ContentViewModel+Waveform.swift` (manual-VAD scan 150–239)
- `ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift` (project-meta load 340–390; background prescan 600–760)
- `ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift` (persistence source 1598–1620; autosave restore 1530–1596)
- `ios/Taption/UI/Release/ContentViewModel+Autosave.swift`, `+SubtitleEdit.swift` (dirty tracking)
- `ios/TaptionTests/Core/VideoCutBoundaryBackgroundDetectorTests.swift`

결론:
The plan direction is sound and most authority wiring already exists correctly, but it currently rests on **one concrete no-overwrite defect and one frame-precision over-claim**. The single most valuable and safest first slice is **not** the ruler UI or the follower-veto algorithm — it is fixing the media-open background prescan so it stops replacing (and thereby silently deleting) project-loaded `cut_exact`/user boundaries. That is a pure-logic, unit-testable, non-UI, non-device change that closes a real data-loss path before any of the larger detection/UI work lands.

findings:

1. **[HIGH — no-overwrite violated] Media-open background prescan does a full REPLACE, not a merge.**
   `ContentViewModel+MediaOpen.swift:730-734` sets `timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore.detected(frames:...)`, wholesale replacing the store. On a project reopen, `MediaOpen.swift:363-373` first loads saved `cut_exact`/`cut_detected` from project metadata, but the async prescan (fired unconditionally from `startMetadataLoad` → `startBackgroundCutBoundaryDetectionIfPossible`, no guard for an already-populated exact store) completes later and overwrites with detected-only. The next autosave (`currentProjectCutBoundariesForPersistence`, `ProjectImports.swift:1598`) then persists detected-only → **saved exact/user boundaries are lost**. The `"immutable_candidate_array": true` log field at `MediaOpen.swift:759` is misleadingly reassuring here. Contrast the manual-VAD path (`Waveform.swift:204`) which correctly uses `mergingDetected` and is safe. Fix: make the prescan use `mergingDetected` or skip when the store already holds exact/loaded boundaries. This is the smallest safe first slice.

2. **[MED — false confidence] "Precise / exact first-post-cut-frame" is not what the detector produces.**
   `VideoCutBoundaryBackgroundDetector.detect` samples only ~48 frames total (`sampleTimes`: one per `(index+0.5)*step` second, ImageGenerator tolerance ±0.08s), and `detectedFrames` returns `current.frame` of the coarse transition. Reported frames can be off by up to ~half the sample step — this is a legitimate provisional/`cut_detected` scan, **not** the exact `n-2…n+2` first-post-cut frame the plan (ACTION_ITEMS 1153-1155, 1180-1182, validation gate 1203-1205) requires. Good: both runtime paths only ever emit `.detected`, and nothing promotes to `cut_exact` from this scan today. Risk is purely if a handoff claims the desktop parity sub-slice is satisfied by the existing scan — it is not; exact-refine + follower veto remain fully open.

3. **[MED — merge] No user-delete tombstone: deleted boundaries resurrect.**
   `mergingDetected`/`merging` only ever add candidates, and dedup keeps the higher-priority kind on frame collision. There is no representation of "user deleted this boundary," so re-running manual VAD (or a future prescan) re-adds provisional frames the user removed, and a future exact-promotion has no way to honor a delete. The plan's persistence/merge slice (ACTION_ITEMS action 3, gate 1) must introduce a delete/tombstone concept or the ruler delete affordance (action 4) will not survive a rescan.

4. **[LOW-confirm] fps threading is correct; 30-fallback is respected.**
   Both runtime call sites pass real source fps — `Waveform.swift:157` (`videoState.normalizedFPS`) and `MediaOpen.swift:623` (`normalizeFPS(metadata.fps)`). `FrameClockSync.normalizeFPS` only falls to 30 for non-finite/≤0, and persistence keeps `timeline_frame` canonical with `timeline_sec == frame/fps` (`LocalAISSProjectStore.swift:418-426`; reader prefers `timeline_frame`, `AISSProjectReader.swift:464-478`). Residual: `AISSProjectReader.cutBoundaries` recomputes per-row fps and can 30-fallback if a row omits fps *and* `primaryFPS` is unknown — low risk, but the 59.94-fps gate test (gate 2) should assert the persisted→reloaded round-trip, not just detection.

5. **[LOW-confirm] Visual authority vs audio/VAD support is correctly ordered.**
   `SubtitleBoundarySnapping.candidatePriority`: `cut_exact`=13 > playhead=12 > subtitle=11 > gap=8 > `cut_detected`=7 > `vad`=6 > timeline=5 (matches ACTION_ITEMS 1191-1194). The detector is a pure visual (luma/histogram/edge) pass; audio/VAD never authors a cut, it only triggers the visual scan. This part of the plan is already satisfied; the open work is the follower promotion-to-exact (gray-adjacent/color-average/dense-flow/same-scene-fade veto), which is unimplemented.

defer (larger / UI- or device-gated — not the first slice):
- Follower exact-refine (`n-2…n+2`) + camera-motion/fade veto and promotion to `cut_exact`.
- Ruler triangle handles: draw / drag-to-adjust / long-press add / long-press delete (UI, owner-gated).
- Whisper/STT edge-forcing to cut frames (touches `ContentViewModel+WhisperProgressiveRecognition.swift`, protected segments).
- Connected-iPad visual proof (candidate/confirmed/rejected/merge-non-overwrite log rows + ruler readiness).

덱스 확인 포인트:
- Confirm the finding #1 task-ordering on a connected iPad (reopen a project that has saved `cut_exact`/user boundaries, let the background prescan finish, then check `currentProjectCutBoundariesForPersistence` / autosave output for dropped exact rows). Recommended first landing = route the `MediaOpen.swift:730` prescan through `mergingDetected` (or guard on existing exact), matching `Waveform.swift:204`.
- Recommended focused tests/commands (simulator/unit, no device needed for the first slice):
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/VideoCutBoundaryBackgroundDetectorTests -quiet`
  - `-only-testing:TaptionTests/SubtitleBoundarySnappingTests` (priority/authority), `-only-testing:TaptionTests/LocalAISSProjectStoreTests` and `-only-testing:TaptionTests/AISSProjectReaderTests` (persistence round-trip) — **use parenthesized selectors and verify run count via xcresult; bare function selectors 0-test false-pass** ([[taption-swift-testing-only-testing-parens]]).
  - Add a new merge-preserves-exact test and a 59.94-fps persist→reload frame/time round-trip test to cover findings #1, #3, #4.
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet` before any commit.
- Note: a concurrent Dex session may be editing this same worktree — re-read `MediaOpen.swift`/`Waveform.swift` fresh and validate against HEAD before landing ([[taption-concurrent-dex-session-worktree]]).
