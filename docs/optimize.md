# Taption optimization queue

KPD의 2026-07-11 성능 리서치를 현재 코드와 대조한 뒤, 이미 구현된 권고는
삭제하고 아직 실행 가치가 있는 항목만 남긴 문서입니다.

## Current measured baseline

- iPad Pro 12.9-inch (6th generation), current validated Taption
  `01.01.51 (183)`; retained dense-performance baseline was measured on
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

## Remaining optimization work

### 1. First-preview latency

- Instrument the classification window separately from visual callback time.
- Compare a manual same-direction two-finger slice with XCUITest pinch and
  deterministic replay; do not combine their source types.
- Optimize only after the trace identifies whether the 185ms is intentional
  ambiguity/detent policy, recognizer arbitration or render scheduling.

### 2. Interaction signpost metric

- `PerfSignpost` names and JSONL counters exist, but no real
  `XCTOSSignpostMetric` interaction interval is currently measured.
- Wrap actual scrub/drag/playback interactions with begin/end intervals, then
  add a fixed-device metric test. A synthetic interval is not sufficient.
- Gate hitch ratio and frame rate only after repeated-device variance is known.

### 3. Launch latency

- Measure first-frame launch on the connected iPad.
- No runtime `dlopen`/`NSBundleLoad` use was found in the current app source.

### 4. Large-media peak memory

- Record peak resident memory for AV1 -> HEVC and large HEVC open, including
  cold/warm runs and cancellation.
- Count VideoToolbox hardware selection and software fallback explicitly.
- Keep the managed-cache/storage cleanup separate from transient peak memory.

### 5. Subtitle editor row reuse

- The editor intentionally uses a custom `LazyVStack` for exact scroll/focus
  behavior. Prototype `List` behind a test-only flag and require scroll target,
  selection, inline edit, keyboard and large-project parity before adoption.

### 6. iPhone ProMotion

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
