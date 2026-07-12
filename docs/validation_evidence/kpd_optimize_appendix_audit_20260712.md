# KPD optimize body/appendix execution audit — 2026-07-12

## Scope

- KPD source commits: `a1698a497` (Appendix A) and `af682e397`
  (performance body + Appendix B).
- final source/install candidate: Taption `01.01.71 (203)` on iPad Pro
  12.9-inch (6th generation).
- Final Cut validation excluded by owner direction.

## Promoted changes

- non-real-time subtitle-only/burned export Tasks use explicit
  `AdaptiveResourceGovernor` utility/background priority and log the selected
  priority; policy tests cover cool and stressed budgets.
- `swift-snapshot-testing` `1.19.2` is attached only to `TaptionTests`; the
  production Taption target and binary remain free of the test framework.
- a deterministic public-XCUI randomized smoke records seed, every action,
  foreground state, failures and a final screenshot; its analyzer fails closed.
- simulator automation builds once, uses `test-without-building`, grants only
  named privacy services, defaults to two Xcode workers and optionally balances
  retained-duration test filters across explicit shards.

## Existing proof retained

- CADisplayLink/playback visual clock, dense primitive reduction, large-media
  memory, thermal hooks, Whisper governor, VideoToolbox route and launch metrics
  were already implemented and measured.
- retained scrub signpost re-analysis passes mean `>=45fps` and `<=10ms/s` at
  `47.732fps` and `6.797ms/s`.
- the previous `List` replacement experiment remains rejected because it
  regressed the editor surface.

## Rejected AV1 experiment

The first implementation lowered top-level AV1 QoS and added optional parallel
AVFoundation audio/video track pumps. Connected-iPad runs on builds 199–201
proved that this iPad cannot enter AVFoundation AV1 reader/writer decode
(`-11833`) and instead uses the real-time VLC frame-stream fallback.

- build 199/background and build 200/utility both reached about 181/300 captured
  frames and failed the H.265 frame contract.
- build 201 restored inherited task priority but reproduced the frame-contract
  error; the proof runner then timed out after the app session ended.
- after the third failure, every AV1 QoS/parallel source change was removed.
  Final build 202 retains the last known-good AV1 source. The failed artifacts
  remain under `ios/Reports/BetaDeviceTest/optimize-av1-*` as non-promotion
  evidence.

## Final validation

- automation/analyzer/runner/sharding tests: `19/19` PASS.
- policy + snapshot tests: `18/18` PASS,
  `ios/Reports/TestResults/optimize-final-policy-snapshot-202.xcresult`.
- seeded random UI smoke: `32/32`, three action kinds, foreground retained,
  failures `0`,
  `ios/Reports/BetaDeviceTest/optimize-randomized-runner-198/`.
- parallel Xcode clone proof: two classes on Clone 1/Clone 2, `2/2` PASS,
  `ios/Reports/TestResults/optimize-parallel-sharding-198.xcresult`.
- generic iOS build: PASS,
  `ios/Reports/Logs/optimize-generic-ios-203.log`.
- installed app metadata: `com.taption.app`, `01.01.71 (203)`.
- current iPad basic-feature proof: `23/23` assertions, workflow failures `0`,
  waveform/VAD idle PASS and four valid visual snapshots,
  `ios/Reports/BetaDeviceTest/optimize-final-basic-features-203/`.
- current iPad subtitle-only export: governed `utility` priority, 360 frames,
  `2060.8ms`, `174.7fps`, render `ok` and memory start/end evidence,
  `ios/Reports/BetaDeviceTest/optimize-subtitle-only-export-qos-203/`.
- burned export is hidden in the current product surface; the direct launch
  stopped at `hidden_in_current_surface` before a render Task. Its current QoS
  policy is unit/build-proven while behavior proof remains the retained
  `24.118s` device artifact.

All performance-body and Appendix A/B proposals now have a current-main
implementation, retained proof, or explicit rejection. No unchecked checklist
copy remains in the live queue.
