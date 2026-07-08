DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: subtitle boundary hitch real-device log action-item review
읽은 파일:
- [nle-device-timeline-analysis-strict.txt](file:///Users/u_mo_c/Documents/taption/ios/Reports/BetaDeviceTest/c106-changed-feature-fix-20260628T1449Z-nle_playback/nle-device-timeline-analysis-strict.txt)
- [nle-device-timeline-analysis.txt](file:///Users/u_mo_c/Documents/taption/ios/Reports/BetaDeviceTest/c106-dense-snap-off-20260628T1450Z/nle-device-timeline-analysis.txt)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
실기기(connected iPad) 플레이백 로그 분석 결과, 자막 경계면을 지날 때 발생하는 미세한 멈춤(hitch) 현상은 캐시 리빌드(0회)의 문제가 아니라, 경계 진입 시 수반되는 잦은 selection/active 자막 동기화 publish pressure가 CPU p95 극대화(97.2% ~ 100.1%) 상태와 맞물려 발생하는 SwiftUI 메인 스레드 렌더 블로킹이 원인인 것으로 식별되었습니다.

findings:
1. **자막 경계 통과 시의 Publish 폭주 (Boundary Sync Overload)**
   - 플레이백 중 자막 경계를 통과하는 횟수인 `playback_subtitle_boundary_crossing_count`가 70회 발생하는 동안, active 자막 동기화 이벤트(`playback_active_subtitle_sync_event_count`)가 71회, 선택 변경 이벤트(`input_editor_selected_subtitle_change_count`)가 67회 동시다발적으로 일어납니다.
  - static render surface의 캐시 재생성(`playback_cache_rebuild_event_count`)은 `0`으로 완전 억제되었으나, 자막 경계를 넘는 프레임에서 active/selected 상태 변화가 수십 회 방출되면서 SwiftUI의 View Invalidation과 redraw 연산이 일시에 몰리게 됩니다.

2. **CPU Peak 임계 상태 (Marginal Thread Budget)**
   - 실기기 테스트 중 CPU p95 퍼센트가 **97.2%** 및 **100.1%**로 여유 마진이 전혀 없는 임계 상태에 도달해 있습니다.
   - 이로 인해 자막 경계면에서 자막 노드의 active 테두리 색상 갱신 및 에디터 캔버스 포커스 리스너 등의 데이터 동기화(publish) 처리가 집중될 때, 메인 스레드가 일시적으로 블록(hitch)되어 재생이 멈칫거리는 현상이 발생합니다.

3. **ACTION_ITEMS.md 개선안 제안**
   - **재생 중 포커스 변경 지연 (Defer Selected Sync)**: 재생 중(`isPlaying == true`)에는 active ID만 백그라운드로 갱신하고, 전체 자막 선택 동기화(`selectedSubtitleID`, `editingSubtitleID`) 및 에디터 캔버스의 무거운 포커스 리빌드 처리는 플레이백 정지 시까지 뒤로 지연(defer)시킵니다.
   - **갱신 대상 국소화 (Targeted Invalidation)**: 자막 경계 통과 시 전체 자막 뷰 목록을 무효화하지 않고, 오직 상태가 전이되는 2개의 자막 셀(기존 active, 신규 active)만 pinpoint로 갱신하도록 redraw 영역을 가둡니다.

defer: (none)
덱스 확인 포인트:
- 캐시 최적화(C104)만으로는 자막 경계의 멈춤 현상을 극복하기 어렵습니다. 플레이백 진행 중과 드래그/정지 상태의 UI 동기화 결합도를 느슨하게(loose coupling) 쪼개는 NLE split 작업이 동반되어야 합니다.
