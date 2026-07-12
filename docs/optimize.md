# Taption optimization queue

KPD의 2026-07-11 성능 리서치를 현재 코드와 대조한 뒤, 이미 구현된 권고는
삭제하고 아직 실행 가치가 있는 항목만 남긴 문서입니다.

## Current measured baseline

- iPad Pro 12.9-inch (6th generation), current validated Taption
  `01.01.58 (190)`; retained dense-performance baseline was measured on
  `01.01.40 (172)` and remains the comparison source until re-profiled.
- dense 320-subtitle paired run, 120Hz, frame drops 0/0.
- render spine off/on CPU p95: `100.1% -> 98.9%`.
- seven audited cache builds/body-eval: all non-regressing.
- main-hop Task allocations/playback tick: `0`.
- physical pinch move-to-visual p95: `0.38ms`; first-preview/mode-lock p95:
  about `185ms`, so gesture classification/first preview remains the latency
  target rather than steady visual propagation.
- real managed 320-subtitle project-browser row: prefetch load `14ms`,
  tap-to-shell `33ms`, first paint/media ready `39ms`, open complete `39ms`.
- current iPad export: subtitle-only VFR `1.789s`, duration delta `0.0007s`,
  cue error max `3.333ms`, `3597 -> 4` frames; burned export `24.118s`, duration
  delta `0.0007s`, full decode/visual/Photos PASS. Both outputs opened in
  QuickTime and loaded as playable AVFoundation assets.
- current iPad AppLaunch metric, five launches: mean `0.827s`, median `0.806s`,
  range `0.804–0.902s`.
- 4K AV1 -> HEVC cold/warm peak RSS `507.0/509.3MB`, elapsed
  `13.104/13.087s`; large HEVC cold/warm playback peak RSS `400.6/400.6MB`.
- 4K AV1 cancellation peak RSS `476.9MB`, temp files after cancel `0`; thermal
  state remained nominal in all AV1 runs.
- real global-canvas scrub signpost, five iPad iterations: frame-rate mean
  `47.73fps` (range `43.42–54.86`), hitch-ratio mean `6.80ms/s` (range
  `0–18.90`), duration mean `2.208s`.
- XCUITest pinch first-preview `186.79ms`: pending-to-first-move `28.13ms`,
  first-move-to-mode-lock `155.46ms`, mode-lock-to-preview `0.29ms`.

## Remaining optimization work

### 1. First-preview latency

- Instrument the classification window separately from visual callback time.
- Compare a manual same-direction two-finger slice with XCUITest pinch and
  deterministic replay; do not combine their source types.
- The XCUITest pinch trace places about `159ms` in classification and `0.28ms`
  after lock. With distance and both dominance guards already true, measured
  scale-threshold crossings were `0.5%=8.29ms`, `1.0%=50.01ms`,
  `1.5%=150.17ms`, and `2.0%=158.55ms`. Add slice/noise ambiguity guards before
  selecting a lower production threshold; manual same-direction slice remains
  required.

### 2. Subtitle editor row reuse

- The editor intentionally uses a custom `LazyVStack` for exact scroll/focus
  behavior. Prototype `List` behind a test-only flag and require scroll target,
  selection, inline edit, keyboard and large-project parity before adoption.

### 3. iPhone ProMotion

- Add `CADisableMinimumFrameDurationOnPhone` only with the iPhone Release-target
  enablement batch. iPad CADisplayLink/preferred-frame-rate paths already exist.

## Guardrails

- QoS utility/background routing, thermal-state observation, WhisperKit
  acceleration, VideoToolbox route ownership, CADisplayLink clocks and the
  dense primitive reducer are already present; do not reopen them without a
  failing measurement.
- Treat 5ms frame work and vendor Whisper throughput as hypotheses, not device
  acceptance thresholds.
- Prefer current-session device artifacts over simulator or generic benchmark
  claims.
