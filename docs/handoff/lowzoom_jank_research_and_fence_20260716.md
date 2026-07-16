# 줌 0–50%(overview) 버벅임 — 리서치 종합 + 위젯 호스트 펜스 후보 — 2026-07-16

오너 보고: 줌 0~50% 구간에서 스크롤/핀치/재생 버벅임. 오너 확정 계약:
**"자막 세그먼트 화살표가 안 나오면 길이 조정이 안 되므로, per-segment 계산은
화살표 나오는 시점부터"** — 코드상 그 경계는
`TimelineZoomState.allowsTimelineEditing`(= `totalDuration/detailWindowDuration`
임계, 로그 줌 퍼센트로 통상 ~50%)와 정확히 일치한다.

## 1. 진단 (repo 감사 + 외부 리서치 교차 검증)

### repo 측 사실 (Explore 정밀 매핑)
- 화살표 임계 아래에서는 세그먼트 트랙에 per-segment SwiftUI 노드가 **이미 0**:
  fill은 `SubtitleSegmentTrackViewportStaticCanvasLayer` 단일 Canvas, 텍스트는
  C116 raster 타일/서피스, C114 dense reducer가 임계 직상·재생 중을 커버.
  `materializesTextAndEditBodies`도 같은 임계에서 이미 게이트됨.
- 남은 저줌 비용(감사 `NLE_REACTIVE_BODY_REEVAL_COST_AUDIT_20260707` Q4 랭킹):
  1. **AnyView 위젯 호스트 펜스** (`EditorCanvasView.swift` 위젯 호스트): 줌/팬
     틱마다 6개 위젯 body 전부 재평가 — 본 후보의 타깃.
  2. per-tick `Task{@MainActor}` 홉 (`ContentViewModel+MediaOpen.swift:530`) —
     재생 틱 전 줌 공통, 후속 레버(B1 mailbox/CADisplayLink).
  3. 게이트 이전 시그니처 빌드 (`SubtitleFrameTrackView.swift:756/:879`) — 단,
     empty-text-pass 실험(01.02.41)이 CPU p95 변화 없음으로 비승격된 전례상
     단독 효과는 제한적일 것.
- retained-tile CALayer는 기기 반증으로 폐기(CPU p95 93.9→97.8), OpenGL 금지.
- `SegmentTimelineCanvasDrawPlan`(컬링+병합 코어)은 여전히 미배선 —
  fill 패스에 컬링/병합을 더하는 후속 레버로 유효하나, 현 병목은 fill이 아님.
- **측정 갭**: `BetaDeviceTestRunner+InteractionPerformance`의 zoom p95 lane은
  triangle(화살표 임계)~max만 커버 — **0% overview lane이 하네스에 없음**.

### 외부 리서치 (deep-research 105-agent, 3-vote adversarial 검증 통과분)
- per-item 뷰 노드 수가 CPU 레이아웃/컴포짓 비용을 견인하며 다수-요소 렌더에
  단일 Canvas 패스가 Apple 권장 (Canvas 공식 문서 + WWDC21 10021; 3-0).
- Canvas는 개별 요소 상호작용·접근성 미제공, 텍스트-위주 드로잉은 스위트스팟
  밖 (문서 verbatim; 3-0) → 저줌 fill-only + 텍스트 focus-LOD 방향 재확인.
- 접근성 대체는 1st-party 패턴 존재: SwiftUI `accessibilityChildren`(iOS 15+)
  가상 요소, UIKit `accessibilityElements` + draw frame 재사용, 그리고
  **수백~수천 포인트에서는 per-point 대신 구간(interval) 그룹핑**을 Apple이
  명시 권고 (WWDC21 10119/10122; 3-0) — 저줌 세그먼트 접근성에 직접 적용 가능.
- 핀치줌 canonical 패턴 = **제스처 중 스케일 트랜스폼만, settle 시 재래스터**
  (UIScrollView 설계 + WWDC11-104; pdf.js 동일 패턴 출하; 3-0) — 기존 A/D
  레버(`AISS_NLE_STATIC_SURFACE_TRANSFORM`, 현재 default OFF)와 동일 방향.
- 기각/미해결: Canvas vs CALayer vs MTKView 정량 3자 비교, 상용 NLE LOD 내부
  구현, 120Hz 유지 정량 주장은 검증 통과 근거 없음 — 기기 실측으로만 판단.

## 2. 구현된 후보 — commit `446ed75b1` (dark flag, default OFF)

`AISS_NLE_WIDGET_HOST_FENCE=1` (launch-frozen):
- 위젯 호스트를 감싸던 단일 `TimelineInteractionReader` 제거, 펜스를 호스트
  안쪽으로 이동 (`EditorWidgetHostInteractionFencePolicy.fence(for:)`):
  - `.waveform` / `.subtitleSegments` → per-case `TimelineInteractionReader`
    (지금과 동일하게 틱마다 재평가 — 타임라인 표면이므로 필요).
  - `.subtitleEditor` → 신규 `TimelineEditingGateReader`: 줌 파생 입력이
    화살표 게이트 Bool 하나뿐이므로, `zoomStateDistinctPublisher`를 leaf
    `onReceive`로 구독해 틱당 비교 1회만 수행, **게이트가 실제로 뒤집힐 때만**
    에디터 패널 재평가.
  - `.videoPlayer` / `.bottomMenu` / `.keyboardEditBar` → 펜스 없음: 위젯
    케이스 코드에 상호작용 상태 읽기가 없음을 감사로 확인 — 줌/팬 틱 재평가
    중단.
- flag-off 경로는 기존 배선 그대로. 정책·플래그 파서 단위테스트 동봉
  (`EditorWidgetHostInteractionFencePolicyTests`, 5건).

## 3. Dex 기기 검증 계획 (요청)

1. **A/B 측정** (flag-off vs `AISS_NLE_WIDGET_HOST_FENCE=1`, 동일 기기·프로젝트
   ≥300 자막): overview(0%·fit)와 ~25% 줌에서 (a) 팬/핀치 제스처 중 per-tick
   body-eval 수(기존 reactive-body 계측 로그로 위젯별 카운트), (b) frame time
   p50/p95, (c) dropped intervals. 기대: videoPlayer/bottomMenu/subtitleEditor
   의 제스처-중 body eval → ~0, 프레임타임 개선.
2. **게이트 플립 정합**: 저줌→핀치인으로 화살표 임계 통과 시 에디터 행 편집
   활성화가 지금과 동일 타이밍으로 켜지는지(스냅샷/조작), 반대 방향도.
3. **회귀**: 비디오 재생/일시정지 중 줌, 키보드 편집 중 줌, iPad 랜드스케이프
   편집 모드(펜스 경로 미적용 확인), O2 canvas 설정 suppress와의 상호작용.
4. **하네스 갭**: interaction-performance zoom lane이 triangle~max만 커버 —
   overview(0~50%) lane 추가는 기기 레인 판단에 위임(제스처 드라이버 필요).
5. 승격 판단: 개선 확인 시 default ON 플립은 별도 커밋로 오너/Dex 결정.

## 4. 후속 레버 (이번 미착수, 우선순위 제안)

- **B1 per-tick Task 홉 제거** (audit #2): mailbox+CADisplayLink — 재생 틱
  전반 개선, 중간 난이도.
- **draw-plan 배선** (#6): fill 패스에 가시창 컬링+서브픽셀 병합 —
  `SegmentTimelineCanvasDrawPlan` 소비 뷰(dark-flag), 저줌 fill 비용 추가 절감.
- **A/D 레버 승격 검토**: 핀치 중 transform-only가 외부 리서치로도 canonical
  확인 — 기존 `AISS_NLE_STATIC_SURFACE_TRANSFORM` A/B 재시도 가치.
- 접근성: 저줌 interval-그룹 가상 요소(WWDC21 10122 패턴)는 draw-plan 배선과
  함께 설계.
