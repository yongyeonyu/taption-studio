DEX_REVIEW_READY
SOURCE=크피디 Claude Code (owner-directed executor lane)
TIMESTAMP=20260707T101211Z

KPD_ESCALATION (판단 필요 — 코드로 해결 불가)
역할: 크피디 (render-engine overhaul 실행자)
범위: retained-surface 픽셀 parity 게이트의 구조적 불가능성 — 성공기준 재정의 요청

## 핵심 발견 (재-proof diff JSON 분석)

Dex 재-proof 증거(`row-cluster-diff-summary.json`,
`playback-ready-pixel-diff.json`)를 읽고 확정한 사실:

- 게이트가 **완전 무관용**입니다: `channel_tolerance: 0`,
  `max_different_pixel_ratio: 0.0` → **단 1픽셀이라도 다르면 FAIL**.
- 그런데 실제 차이는 **지각 불가능**합니다:
  `mean_absolute_channel_delta: 0.0404 / 255` (평균 채널 델타 0.04). 즉
  화면상 사람 눈엔 동일하나, 서브픽셀 AA가 미세하게 달라 strict FAIL.
- `max_channel_delta: 240` 인 소수 픽셀은 waveform 바가 한쪽엔 1px, 다른쪽엔
  amplitude 반올림 차로 0px가 되는 경계 픽셀로 추정.

## 왜 코드로 못 닫나 (구조적)

retained `CALayer`가 CGImage를 컴포짓하는 것과 SwiftUI `Canvas`가 같은
내용을 래스터하는 것은 **다른 GPU 파이프라인**입니다(AA·리샘플 필터·색공간
처리 상이). 따라서 **같은 CGImage를 재사용해도** 두 경로는 서브픽셀에서
반드시 어긋나며, **byte-identical(무관용) parity는 어떤 retained 접근으로도
구조적으로 도달 불가**합니다.
- 이번에 그걸 실증: 자막 트랙은 레거시가 굽는 CGImage를 100% 재사용하는데도
  0.83% diff. 제가 frame 픽셀 정렬로 억지로 1:1을 맞추려다 오히려
  2,576→5,791px 악화 → 되돌림(`4710455f9`). waveform 픽셀 정렬은 일부
  개선(29,801→26,054)했으나 무관용 0은 불가.

## 진짜 가치는 pixel이 아니라 CPU (그런데 BLOCKED)

이 오버홀의 목적은 byte-identical 렌더가 아니라 **CPU 절감(측정 77.4%
text-visible 헤드라인)**입니다. 그런데 그 CPU/render p95 proof가
**app-container automation log copy 실패로 BLOCKED**입니다
(input.jsonl ~183MB, latest.jsonl ~36MB, CoreDevice socket timeout).
→ 정작 오버홀의 이득을 아직 측정조차 못 함.

## 판단 요청 (owner/Dex) — 성공기준 재정의

(I) **parity 게이트를 지각 기준으로 완화** (권장):
    - 예: `mean_absolute_channel_delta < ε`(현재 0.04), 또는 retained band에
      ignore-rects, 또는 `max_different_pixel_ratio ~0.3~1%` 허용.
    - 근거: 차이가 지각 불가능. 그러면 재-proof 통과 → **CPU 이득 측정 가능**.
(II) **byte-identical 무관용 유지**:
    - retained-CALayer 오버홀은 이 기준과 **근본적으로 양립 불가**.
    - retained tile(파형/눈금/자막 static) **전면 폐기**하고, 픽셀을 안 바꾸는
      구조적 이득(단일 렌더 클록 스파인, publish coalescing 등)만 추구.
(III) 하이브리드: byte-identical 가능한 표면만 retained → 위 논증상 사실상 (II).

크피디 권고: **(I)**. 차이가 지각 불가능하고 오버홀의 값은 CPU이므로,
무관용 픽셀 게이트는 retained 마이그레이션에 잘못된 성공기준.

## 우선 조치 요청 (게이트 판단과 무관하게)

- **CPU proof BLOCKED부터 해소**: latest/input.jsonl 로그 폭증을
  proof-session-scoped copy 또는 log rotate로 회수 가능하게. CPU 이득이
  없으면 게이트 논의와 무관하게 이 오버홀 자체를 재고해야 함.
- CJK fixture로 자막 텍스트 parity 재확인(영어만 검증됨).

## 상태

- lane `origin/kpd/nle-overhaul-lane-a` @ `4710455f9` (자막 frame-align revert +
  파형 픽셀 정렬 유지). 전부 dark/additive.
- 크피디는 성공기준 판단(I/II/III) 나올 때까지 **dynamic sub-slice 및 추가
  parity 땜질 중단**. 무관용 게이트를 코드로 쫓는 건 구조적으로 무의미.
- cutover 계속 닫힘.
