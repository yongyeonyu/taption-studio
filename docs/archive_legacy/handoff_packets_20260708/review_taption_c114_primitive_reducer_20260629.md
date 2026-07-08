DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: C114 dense subtitle track primitive reducer QA
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [SegmentTimelineChromeStyleResolver.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift)

결론:
C114(조밀 자막 트랙 프리미티브 개수 감쇄 및 렌더링 무효화 감쇄) 최적화 계획 검토 결과, 인터랙션 피드백 손실 및 릴리즈 닫기(Closeout) 전 룰러/그리드 검증 블로킹 요건을 식별하여 격리 정의 완료했습니다.

findings:
1. **Ruler/Grid Proof의 Closeout 블로킹 당위성 (Closeout Blocker)**
   - **결정**: Ruler/Grid 드로잉 성능 정합성 입증은 **릴리즈 closeout을 블로킹해야 하는 필수 게이트**입니다.
   - **이유**: 타임라인 뒷배경의 격자 그리드(Grid)와 눈금(Ruler tick lines)은 캔버스 전체 영역에서 가장 큰 드로잉 프리미티브 점유율을 가집니다. 이들의 캐싱 무효화 격리를 정량 로그로 입증하지 않고 출시를 승인할 경우, 대용량 자막 편집 환경에서 디바이스 CPU 발열 및 hitching이 손쉽게 재발하게 됩니다.

2. **인터랙션 피드백 정합성 보존 요건 (Interactive States Guarantee)**
   - 프리미티브 감쇄 최적화를 위해 Canvas 드로잉 명령을 단일화하거나 오버레이 뷰를 제거하는 과정에서, 사용자가 resize 드래그 시 마주하는 **5대 인터랙션 스타일 피드백**이 훼손되거나 픽셀이 뭉개져서는 안 됩니다:
     - `overlapping` (자막 겹침 시 적색 경고선)
     - `boundaryDragAdjusted` (경계 Resize 드래그 시 분홍색 점선 테두리)
     - `mergePreview` (자막 병합 프리뷰 시 액센트 색상 채우기)
     - `active/selected` (포커스 획득 시 테두리 하이라이트)
     - `longPressSelected` (롱프레스 다중 선택 영역 피드백)
   - 터치 제스처의 히트테스트 좌표와 시각 피드백 픽셀의 오차는 상시 **`0px`**로 잠금되어야 합니다.

3. **False Confidence Risk (거짓 신뢰 요인)**
   - 단순히 `static primitive` 수치를 288개에서 100여 개로 줄였다는 결과에만 만족하고, 재생 스크롤 전진에 따라 `SegmentTimelineStaticRenderSignature` mismatch 리빌드 루프가 계속 돌고 있는 상황(C104 캐시 누수)을 방치한다면, 여전히 매 틱마다 Canvas 전체가 새로 그려지게 되어 최적화 효과가 무색해지는 False Confidence에 빠집니다.

proof gaps:
- 눈금(Ruler)과 자막 트랙의 렌더링 무효화 횟수를 분리 측정할 수 있는 `ruler_surface_rebuild_count` 지표가 diagnostics 로그 필드에 누락되어 있어 입증의 공백이 있습니다.

DEX_REVIEW_DECISION_CONTEXT:
- **수정채택**: Ruler/Grid 캐싱 무효화 검증을 릴리즈 closeout의 최종 blocker 조건으로 채택하며, 5대 인터랙션 피드백의 무결함(Desync = 0px) 및 `static_primitive_max <= 120` 축소를 iPad 실기기 검증 조건으로 지정하여 최적화 구현을 수정 채택합니다.
