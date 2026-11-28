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
- Behavior change: at the three callers that left the lane `.loading`, a VAD run
  cancelled there now ends as cancelled instead of being finished by the late start.

## Tests
- New `DeferredSpeechRegionStartCancelTests` (4 tests, one is the control).
- One expectation and name changed in `AutoCaptionCombinedRunStopStateTests`.

## Evidence
None yet: no test has run. `run1neg` stopped before compilation finished
(package link missing on the first try, then interrupted on the manager's disk
request). The manager runs the tests.

- Selectors: `TaptionTests/DeferredSpeechRegionStartCancelTests`,
  `TaptionTests/AutoCaptionCombinedRunStopStateTests`,
  `TaptionTests/NLEClipStripTimelineLayoutTests` (source pin on
  WaveformLoadSession).
- Negative check: reverse the two `Taption/UI/Release/ContentViewModel+Waveform*`
  files to d933748ed, keep the tests. Expected failures: the first two new tests
  and the renamed stop-primitive test.
- In a worktree under `/Volumes/.../wt`, the tracked
  `ios/Packages/FinalierProjectFormatKit` link does not resolve; point it at
  `~/Documents/finalier-kit` for the run and restore it.

## Remaining gates
Test run and negative check; device behavior; Photos reattach overlap.
