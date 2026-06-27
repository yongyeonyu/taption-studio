DEX_REVIEW_READY
역할: 한결
범위: implementation_plan.md 및 optimize.md 내 UI/UX 간섭 방지 및 순수 성능 개선(P0/P1) 항목 분리 기획
읽은 파일: [implementation_plan.md](file:///Users/u_mo_c/Documents/taption/implementation_plan.md), [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
결론: ADOPT

findings:
- **UI/UX 간섭(수정)으로 읽힐 수 있는 항목 (Strict Isolation Targets - 동작 보존 및 수정 금지)**:
  - `자막 경계/다이아몬드/세그먼트 이동 첫 터치 반응성` (UI 제스처 라우팅 간섭 위험)
  - `playhead tail, subtitle chrome, waveform, ruler 렌더링 정합성` (Visual layout 및 style policy 간섭 위험)
  - `keyboard hide, save/ad/project/import/export/VAD/autosave 동작 보존` (Focus retention 및 lifecycle flow 간섭 위험)
  - `Apple Pencil 또는 direct touch 시작 시 boundary preview 딜레이 제거` (Touch latency 및 preview activation threshold 간섭 위험)
  - *대책*: 다음 작업자는 이 항목들에 대해 성능 튜닝 시 어떠한 UI 레이아웃, 제스처 영역, 혹은 타이밍 파라미터도 직접 수정할 수 없으며, 오직 성능 패치 전후의 "기능 및 비주얼 동일성(No-Regression)" 검증 대상으로만 취급해야 합니다.

- **순수 성능 개선을 위해 남겨야 할 P0/P1 계획 항목 (Performance-Only Optimization Targets)**:
  - **P0. 렌더 패킷 및 캐시 무효화 주기 최적화 (Packet Invalidation Frequency & Cache Lifetime)**:
    - 타임라인 재생 및 드래그 도중 `TimelineRenderPacket` 생성 오버헤드를 낮추기 위해, 불필요한 static geometry rebuild count를 제거하는 튜닝.
    - SwiftUI View 계층의 불필요한 invalidation 방지를 위한 렌더 락 도입 및 `blockCache` 갱신 빈도 조율.
  - **P1. Metal 렌더러 드로어블 스킵 및 프레임 레이트 조율 (Drawable Skip Rate & Cadence Tuning)**:
    - `TimelineMetalSurfaceView`가 draw 호출 시 실질적인 변경이 없을 때 drawable 획득을 건너뛰는 스킵 로직 효율화 (Drawable skip count 감소).
    - 재생 중 CPU p95%가 기존 SwiftUI 백엔드보다 명확히 낮아지도록 Metal Command Buffer 커밋 빈도 및 CPU-GPU 동기화 병목 완화.

defer:
- 없음 (계획 분리 및 분석 테스크이므로 보완 구현이나 작업 연기 불필요)

덱스 확인 포인트:
- `implementation_plan.md` 및 `optimize.md`에서 위 항목들을 명확히 분리하여, 다음 작업자가 성능 개선 패치를 작성할 때 UI/UX를 직접 건드리지 못하게 하는 가이드라인으로 확정할 것을 제안합니다.
- 다음 단계에서는 성능 측정 지표(`frame_drop_p95_ms`, `cpu_p95_percent` 등) 수집 방식이 UI/UX 오버레이와 독립적으로 실행되도록 메트릭 게이지를 분리 보완해야 합니다.
