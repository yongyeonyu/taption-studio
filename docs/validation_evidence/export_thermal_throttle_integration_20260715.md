# Export thermal throttle (P1) — integration note

Branch `kpd/export-thermal-throttle`. Adds `ExportThermalThrottlePolicy` (pure,
standalone-verified: THERMAL PASS) — the mid-export throttle decision that today
is missing (thermal is read only at export start to pick a preset, never during
encode). Wiring is device work (Dex).

## Where it plugs in

`SubtitleVideoExportRenderer` per-frame loop (currently only checks
`Task.isCancelled` at `~:508`): after the cancellation check, sample thermal and
apply the decision:

```
for frame in 0..<plan.totalFrames {
    if Task.isCancelled { … }
    if ExportThermalThrottlePolicy.shouldEvaluate(frameIndex: frame, sampleEvery: 30) {
        switch ExportThermalThrottlePolicy.decision(
            thermalState: ProcessInfo.processInfo.thermalState,
            lowPowerModeEnabled: ProcessInfo.processInfo.isLowPowerModeEnabled) {
        case .proceed: break
        case .slow(let delay): try? await Task.sleep(nanoseconds: UInt64(delay * 1e9))
        case .pause:
            repeat { try? await Task.sleep(nanoseconds: 500_000_000) }
            while !ExportThermalThrottlePolicy.canResumeFromPause(
                thermalState: ProcessInfo.processInfo.thermalState) && !Task.isCancelled
        }
    }
    … existing frame append …
}
```

## Path coverage

- `SubtitleVideoExportRenderer` (AVAssetWriter reader/writer loop) — per-frame
  hook exists; the throttle applies directly (above).
- `BurnedSubtitleVideoExportRenderer` (AVAssetExportSession) — NO per-frame hook.
  Two options: (a) observe `thermalStateDidChangeNotification` and, at
  `.critical`, `session.cancelExport()` then resume from a checkpoint (coarse);
  or (b) fold this in when the burned path migrates to AVAssetWriter for
  bitrate/hvc1/color control (P1 item #2 in the research audit) — that migration
  also unlocks per-frame thermal throttling. Recommend (b).

## Notes
- Reuse the existing `AdaptiveResourceSignals`/`AdaptiveResourceBudgetPolicy` for
  the same thermal enum; this policy is the export-loop-specific decision the
  budget policy did not provide.
- Delays (0.05 s serious / 0.02 s low-power) are `Tuning` defaults — Dex
  device-tunes against thermal-state dwell and export-time impact.
- Acceptance: export on a warmed device drives thermalState down (or holds) vs
  the un-throttled baseline; 120 Hz UI unaffected; export completes; cancel still
  works during a pause.
