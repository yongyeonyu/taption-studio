# Taption runtime optimization execution

KPD의 2026-07-11 성능 본문, 부록 A 자동화 리서치, 부록 B 통합
체크리스트를 현재 `main`에서 실제 코드·테스트·빌드·iPad 증거로 실행한
결과입니다. 최종 설치 후보는 `01.01.71 (203)`이며, 기존 종합 behavior
baseline `01.01.65 (197)`과 이번 basic-feature proof를 분리해 기록합니다.

## Current measured baseline

- dense 320-subtitle paired run at 120Hz: frame drops `0/0`; render-spine
  off/on CPU p95 `100.1% -> 98.9%`.
- physical pinch: first preview `186.23ms -> 40.55ms`; first-move-to-mode-lock
  `158.78ms -> 10.45ms`.
- managed 320-subtitle project open: prefetch `14ms`, tap-to-shell `33ms`,
  first paint/media ready and open complete `39ms`.
- subtitle-only export `1.789s`; burned export `24.118s`; both retained proofs
  pass duration/decode/visual/Photos checks.
- iPad AppLaunch five-run mean `0.827s`, median `0.806s`, range
  `0.804–0.902s`.
- 4K AV1 cold/warm retained peak RSS `507.0/509.3MB`, elapsed
  `13.104/13.087s`; cancellation leaves `0` temp files.
- real global-canvas scrub, five iterations: mean `47.73fps`, hitch ratio
  `6.80ms/s`, duration `2.208s`.

## Performance body execution

| Research item | Execution result |
| --- | --- |
| CADisplayLink scrub/playhead clock | Already implemented through `PlaybackRefreshClock` and the timeline visual clock; retained real-iPad signpost evidence remains the acceptance source. |
| ProMotion and frame budget | iPad 120Hz path is active. Phone-only `CADisableMinimumFrameDurationOnPhone` remains correctly gated behind public iPhone enablement. |
| Per-segment observation and dense reducer | Already implemented through the dense primitive reducer and idle/fit-zoom extension; retained 320-row proof remains non-regressing. |
| Replace large editor stack with `List` | Rejected by the prior `7b3ad8314` experiment because it regressed the editor surface. |
| Launch/dyld audit | Five physical launches are retained. SnapshotTesting links only to `TaptionTests`; the production app binary contains no SnapshotTesting/XCTest linkage. No runtime code loader was added. |
| Large-media memory | Retained 4K AV1/large HEVC cold, warm and cancellation artifacts cover peak RSS, pressure, cleanup and thermal fields. |
| VideoToolbox route | Existing `MediaCodecRouteOwner`/`CodecRouteDiagnostics` retains hardware HEVC encode and AV1 software-fallback truth. |
| Export/transcode/STT QoS | Non-real-time subtitle-only and burned exports now use the live governor's explicit utility/background priority. Whisper already owns its governed background lane. AV1 top-level QoS lowering was rejected after three physical failures because its VLC fallback captures a real-time frame stream. |
| Export track parallelization | Experimental AV1 audio/video track pumps were removed after three failed device runs. The current iPad cannot enter the AVFoundation AV1 reader/writer route (`AVFoundationErrorDomain -11833`), so no unproved parallel code was promoted. |
| Thermal response | Existing `DeviceResourceManager` and `AdaptiveResourceGovernor` hooks remain authoritative; serious/critical budgets already reduce workers and caches. |
| Hitch regression gate | Existing signpost analyzer accepts configurable mean FPS/hitch thresholds. Retained proof passes `>=45fps` and `<=10ms/s` at `47.732fps` and `6.797ms/s`; the research's `<5ms/s` target is not misrepresented as the current baseline. |

## Appendix A — automation execution

| Automation item | Execution result |
| --- | --- |
| Named simulator privacy pregrant | `run_all_simulator_xcui_tests.sh` grants only `photos` and `microphone`; `grant all` is not used. |
| Build reuse | Full simulator runner uses `build-for-testing` once and `test-without-building` for execution. |
| Parallel clones | Default simulator execution enables two Xcode workers. A two-class proof ran on Clone 1/Clone 2 and passed `2/2` (launch dynamic repetitions `8/8`). |
| Timing sharding | Optional retained-duration manifest support uses longest-processing-time balancing through `shard_xcui_test_filters.py`; invalid/duplicate manifests fail closed. |
| Visual regression | Official `swift-snapshot-testing` `1.19.2` is linked only to `TaptionTests`. The Auto Caption 50% progress and Premium crown snapshot passes deterministically. |
| Random crash hunting | Archived SwiftMonkey is not embedded. `RandomizedInteractionSmokeUITests` provides a public-XCUI, seeded, replayable substitute with a JSON trace and final screenshot. Seed `20260712`: `32/32` actions, three action kinds, failures `0`, app foreground retained. |
| App-internal vs physical input | Deterministic app/model seams and Mac-hosted XCUITest remain separate. No private touch injection is shipped and Mac-free physical touch is not claimed. |

## Appendix B — consolidated checklist

### P0

- [x] Adaptive QoS for non-real-time subtitle exports; AV1 exception proven and
  documented.
- [x] SnapshotTesting package and stable bottom-menu visual snapshot.
- [x] Hitch/FPS analyzer gate with an honest retained baseline.
- [x] Named simulator privacy preflight.

### P1

- [x] Dense/per-segment render reduction disposition and retained proof.
- [x] CADisplayLink scrub-clock audit and retained signpost proof.
- [x] Large-media peak-memory/cancellation evidence.
- [x] Deterministic app lane and Mac-hosted physical-XCUITest boundary.

### P2

- [x] `List` experiment disposition: rejected with prior regression evidence.
- [x] Export parallelization disposition: rejected after failed physical proof;
  no experimental AV1 implementation remains in the final candidate.
- [x] Thermal hooks, launch/dyld and VideoToolbox route audited.
- [x] SwiftMonkey objective adapted to deterministic public XCUI randomized
  smoke because the upstream project is archived.
- [x] Build reuse, two-worker parallel clones and optional timing sharding.

## Final candidate proof

- focused policy + visual snapshot tests: `18/18` PASS,
  `ios/Reports/TestResults/optimize-final-policy-snapshot-202.xcresult`.
- automation/analyzer/runner/sharding tests: `19/19` PASS.
- deterministic randomized smoke:
  `ios/Reports/BetaDeviceTest/optimize-randomized-runner-198/`.
- parallel clone proof:
  `ios/Reports/TestResults/optimize-parallel-sharding-198.xcresult`.
- generic iOS build: PASS,
  `ios/Reports/Logs/optimize-generic-ios-203.log`.
- connected iPad `01.01.71 (203)` basic features: `23/23` assertions, four
  visual snapshots, waveform/VAD idle and workflow failures `0`,
  `ios/Reports/BetaDeviceTest/optimize-final-basic-features-203/`.
- current iPad subtitle-only export: `task_priority=utility`, 360 frames,
  `2060.8ms`, `174.7fps`, memory start/end and render status `ok`,
  `ios/Reports/BetaDeviceTest/optimize-subtitle-only-export-qos-203/`.
- current burned-export launch was blocked by the intentional
  `hidden_in_current_surface` product gate before a render Task started. It is
  not counted as a failure or a current changed-feature pass; the retained
  `24.118s` burned proof plus policy/unit/generic evidence remains the boundary.
- AV1 rejected experiments and failure artifacts are retained under builds
  `199–201`; they are evidence for non-promotion, not product completion.
- Final Cut validation is deferred by owner direction.

## Reopen rule

No owner-free optimization item remains. Reopen a body/appendix item only with
a failing current-session measurement, a newly supported hardware route, or an
explicit owner gate in `docs/planning_queue/ACTION_ITEMS.md`.
