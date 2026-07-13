# Adaptive editor presentation proof — 2026-07-13

## Scope

This closes the device-tier adaptive-quality execution item removed from the
runtime optimization section now owned by
`docs/planning_queue/ACTION_ITEMS.md`. The policy changes editor-only
presentation work. It does not mutate subtitle/project state, selected source
media, NLE clip source, or export inputs.

## Implemented policy

| Effective tier | Presentation work scale | Static timeline LOD | Decorative effects | Shadow multiplier | Waveform ceiling | Refresh |
| --- | ---: | ---: | --- | ---: | --- | --- |
| high | 1.00 | 1.0x | enabled | 1.00 | high | device maximum |
| medium | 0.85 | 1.5x coalescing | disabled | 0.45 | standard | device maximum |
| low | 0.70 | 2.0x coalescing | disabled | 0.00 | low | device maximum |

- `DeviceResourceManager` remains the hardware-tier source. The live
  `AdaptiveResourceGovernor` adds thermal, Low Power Mode, and memory-pressure
  transitions and publishes presentation-policy changes to the editor.
- Fair thermal state or warning memory pressure moves down one tier.
- Serious/critical thermal state, Low Power Mode, or critical memory pressure
  selects the low tier. Clearing the transient signal restores the hardware
  baseline.
- The work scale narrows the offscreen subtitle render-window margin. Timeline
  static blocks use the tier LOD coalescing threshold; nonfunctional ruler,
  boundary and snap shadows step down; waveform detail is clamped to the live
  tier ceiling.
- Existing tiered preview proxies provide 720p/540p editor playback surfaces
  while the original media remains authoritative. Retained connected-iPad
  proof is in `optimize_preview_proxy_20260713.md`.
- The prior post-recognition software 30-fps window was removed. The playback
  render clock preserves the supplied device display maximum at every tier;
  OS-enforced limits remain outside app policy.

## Automated proof

- Focused suites: `AdaptiveResourceGovernorTests`,
  `DeviceResourceManagerTests`, and `TimelineRenderPerformanceTuningTests` —
  `35/35 PASS`, failures `0`, skipped `0`.
- Focused log:
  `ios/Reports/Logs/optimize-adaptive-presentation-focused-tests.log`.
- Generic iOS build: PASS.
- Final combined generic-build log:
  `ios/Reports/Logs/optimize-execution-final-generic-build.log`.

## Proof boundary

This is policy, source-wiring, focused-test, retained original-media, and
generic-build proof. No current-session physical-device visual or performance
claim is made because the iPad and iPhone were unavailable. The separate
oldest-supported iPad 7th-generation Instruments A/B gate remains open.
