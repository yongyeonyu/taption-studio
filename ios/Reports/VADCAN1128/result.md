# VADCAN1128 — a cancelled deferred VAD start still runs (review finding 11)

## Cause (confirmed by reading at d933748ed)
`cancelWaveformLoad(resetState: false)` cancels the deferred start task but keeps
the VAD request ID. `try? await Task.sleep` swallows the cancel and
`matches(requestID)` is still true, so the cancelled start runs.

| caller | speech-region lane after cancel | late start before the fix |
|---|---|---|
| beginMediaLoadSession | set `.idle` | media-open, FCPXML and batch-open callers first reset the ID (`beginSpeechAnalysisProjectTransition`), so blocked there; the Photos project reattach has no direct reset (overlap not shown) |
| handleContinuedAnalysisExpiration | left `.loading` | starts after expiry, lease already finished |
| direct-source peaks reload | left `.loading` | finishes the lane |
| multisource placeholder | left `.loading` | finishes the lane |
| composition peaks reload, full-source recovery, derived assembly | set `.idle`/`.loaded` | can overwrite preserved ranges with a stale result |

An earlier note claimed an ordinary media open applies the old video's ranges;
that was wrong.

## Fix
- A cancelled sleep returns without starting.
- `cancelWaveformLoad(resetState: false)` moves a `.loading` lane to `.cancelled`.
- First version (`9aefb85c4`) failed after the merge:
  `waveformSpeechRegionLoadingStateCommitsAsyncResultWithoutBlockingEditor()`
  (`run18merge`, ranges empty); the merge was reverted (`e4e7d7d3a`). Cause by
  reading: a peaks-only reload calls the same cancel inside the 80 ms debounce,
  and the manual VAD run had survived only through the swallowed cancel.
- Second version: the five peaks-reload callers use the new
  `cancelWaveformPeaksLoad()`, which leaves VAD work alone (pending or running).
  Full cancel stays for a new media session and background expiration.
- Not fixed: a VAD run started before a composition edit still finishes and
  applies (the finding's pre-edit case; same as before this change for a pending
  start, new for a running one). While it runs after a composition peaks reload,
  those callers still set the lane `.idle`/`.loaded`, so no progress shows.

## Tests
- New `DeferredSpeechRegionStartCancelTests` (5 tests, one is the control).
- One expectation and name changed in `AutoCaptionCombinedRunStopStateTests`.

## Evidence
The second version has not been run. `run1neg` stopped before compilation finished
(package link missing on the first try, then interrupted on the manager's disk
request). The manager runs the tests.

- Selectors: `TaptionTests/DeferredSpeechRegionStartCancelTests`,
  `TaptionTests/AutoCaptionCombinedRunStopStateTests`,
  `TaptionTests/NLEClipStripTimelineLayoutTests` (source pin on
  WaveformLoadSession).
- Also run
  `TaptionTests/ContentViewModelTests/waveformSpeechRegionLoadingStateCommitsAsyncResultWithoutBlockingEditor()`.
- Negative A (original defect): restore only
  `ContentViewModel+WaveformSpeechRegionScheduling.swift` from `d32d08c81`.
  Expected failures: `cancelledDeferredStartNeverRunsAndSettlesTheLane`,
  `cancelledSleepDoesNotFallThroughToTheStart`.
- Negative B (merge regression): restore the four `ContentViewModel+NLE*` files
  from `d32d08c81` (callers use the full cancel again). Expected failure: the
  VoiceInput selector above. `peaksReloadCancelKeepsThePendingStart` guards the
  new function itself.
- In a worktree under `/Volumes/.../wt`, the tracked
  `ios/Packages/FinalierProjectFormatKit` link does not resolve; point it at
  `~/Documents/finalier-kit` for the run and restore it.

## Remaining gates
Test run and negative check; device behavior; Photos reattach overlap.

## 2026-12-01 — test run and negative check (simulator)

- With the fix: `full4` (PROPTS1130) ran `DeferredSpeechRegionStartCancelTests`; all passed (`cancelledDeferredStartNeverRunsAndSettlesTheLane`, `cancelledSleepDoesNotFallThroughToTheStart`, `peaksReloadCancelKeepsThePendingStart`, …).
- Negative A (`run_negA.sh`, scheduling file restored from `d32d08c81` under the build lock): exactly the two expected tests fail (`starts.count == 0` at `ContentViewModelTests+DeferredVADCancel.swift:35`); the other three pass. File restored, `git diff` clean. Log `negA.log`.
- Negative B not run. Remaining: device behavior and the Photos-reattach overlap.
