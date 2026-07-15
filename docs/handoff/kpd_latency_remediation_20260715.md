# KPD latency remediation (P0 STEP 1 + P1 gap-add) — 2026-07-15

Branch `kpd/latency-remediation-20260715` off `main c91c62191`. Build-unverified;
Dex build-gates, device-verifies, and lands on `main`. No physical iPad / XCUI run
by KPD. No timing / frame-grid / export result or D1 fail-open contract changed;
no speculative data-structure replacement.

## P0 — STEP 1 scrub root-videoState leaks — commit `ddd1555a6`

**Owner:** `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
- **Mid-scrub leak (`syncPlaybackState`, scrub-preview paused branch, ~line 601):**
  the coalescing seek's AVPlayer periodic time observer calls `syncPlaybackState`;
  its paused scrub-preview branch wrote `videoState = previewState` every tick.
  STEP 1 (`55675f8f0`) only coalesced the gesture path and never covered this
  observer callback → root publish per tick (D1/D2/D3 = 14/21/19). Changed to
  `publishLivePlaybackPosition(previewState, reason: "timeline_scrub_tick")`.
  `silentVideoState` (set just above) carries the frame for redirected reads.
- **Duplicate release (`seek`, coalescing else-branch, ~line 995):** `scrubWaveform`
  / `scrubTimelineNavigation` call `previewTimelinePosition(toFrame:)` (commits root
  once) then `seek(usesScrubCoalescing: false)` whose else wrote the SAME target
  again (D4 = 2). Both derive `targetState` from the identical
  `synchronizedTimelineState(from: videoState, targetFrame:)`, so the seek now
  guards `else if targetState != videoState` → one release commit.

**Test:** `ios/TaptionTests/UI/TimelineScrubVideoStateCoalescingTests.swift`
- New `midScrubTimeObserverTickDoesNotPublishRootVideoState` invokes
  `syncPlaybackState(currentTime:)` mid-scrub (the callback the STEP 1 tests never
  drove) and asserts zero `$videoState` publishes, live publisher only.
- `waveformAndTimelineNavigationCommitOnlyOnRelease` tightened from
  `allSatisfy { == 90 }` to exact `== [90]` so a duplicate release publish fails.

**Expected device deltas (please re-measure D1–D4 publish counts):**
- mid-scrub root publishes D1/D2/D3: `14/21/19 → 0/0/0`
- release root publish D4: `2 → 1`
- expected secondary effect: fewer `TimelineViewportCanvas` body-evals + dropped
  intervals on the scrub cases (Tier B).

**Remaining risk (device-confirm):** the scrub playhead must still track the finger
(portrait waveform / timeline-nav / global-canvas) via `playTimePublisher`, the
video frame must still update via the AVPlayer seek, and the final frame must land
once at release with no post-release stutter. Concurrency-free change; correctness
is visual.

## P1 — gap-add forced D1 full rebuild — commit `6e5ec5bab`

**Owner:** `ios/Taption/UI/Release/ContentViewModel+SilenceSegmentEdit.swift`,
`addSubtitleFromSilenceSegment`. It mutated `subtitles` in place (append/replace)
then reassigned the reindexed result → `subtitles.didSet` fired twice. The D1
splice saw the intermediate out-of-order append, declined, and cold-rebuilt (E8
rebuild = 1). Now the post-add set is built on a local copy and `subtitles` is
published exactly once (reindexed final state). Final document identical.

**Test:** `ios/TaptionTests/UI/ContentViewModelTests+Edit.swift` →
`addSubtitleFromSilenceSegmentPublishesSubtitlesOnce` asserts exactly one
`$subtitles` publish (was 2) + final-document equivalence (count+1, sorted, gap →
real row, warm cache carries the inserted id).

**Expected device delta:** E8 gap-add D1 rebuild `1 → 0` (matching split/merge/
delete). Its Tier-A compute (14.80 ms) should also drop toward the spliced-edit
band. **Remaining risk:** none functional; if E8 rebuild stays 1, the splice
declines for a different reason (inspect the installer's decline path for an
insert whose new row lands between two existing seams).

---

## Follow-up candidates (NOT implemented — organized per owner request)

After P0/P1, the remaining Tier-A exceeders and the body-eval cascade. Each needs
its own audit + minimal fix; none started here.

### Tier-A > 8.33 ms (device p95, from the 35-case matrix)
| Case | p95 | First-look hypothesis (unverified) |
|---|---:|---|
| E9 multi-select move | 33.15 | `movedSelectionFrameRanges` recomputes per tick over the full doc for N selected; likely the move-session-cache candidate (already flagged in `kpd_interaction_path_audit_20260715.md`) plus selection-scaled work. Highest lever. |
| F3 undo | 20.21 | Undo swaps the whole `subtitles` document → D1 cannot splice a wholesale restore → cold rebuild (~9.6) + selection/index reset. Candidate: undo via changed-range splice when the undo delta is contiguous. |
| E8 add | 14.80 | Should drop after P1 (rebuild 1→0). Re-measure before treating as open. |
| E5 split | 13.47 | D1-supported (rebuild 0) but compute over budget; the splice + surrounding publish. |
| E6 merge | 11.90 | Same as split. |
| F4 redo | 10.24 | Same shape as F3 undo. |
| F2 text commit | 10.03 | Debounced text commit patches timeline/script caches; audit the commit publish path. |
| E7 delete | 9.23 | D1-supported; marginally over — likely closes with the split/merge band work. |

### Body-eval cascade
- `TimelineViewportCanvas` is the top body-eval surface in **every** instrumented
  case. P0/P1 remove scrub/gap-add root publishes that fed it, but the structural
  edits (E5–E9) and undo still churn it. Candidate: confirm whether
  `TimelineViewportCanvas.body` depends on a broad `@Published` (whole-doc or
  `videoState`) that a leaf observable store could narrow — the same pattern that
  cut the waveform-load heartbeat. This is the single highest-value follow-up for
  the felt lag (Tier-A-passes-but-drops-frames cases), and it is a rendering change
  → Dex-owned design + device verify.
- `allocated main-hop ratio` was already 0 — no per-tick allocating main hop to chase.

Recommended order: verify E8 closed by P1 → E9 move (biggest) → F3/F4 undo/redo →
E5/E6/E7 split/merge/delete band → F2 → then the `TimelineViewportCanvas` leaf-store
cascade as the cross-cutting rendering item.
