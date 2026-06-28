DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: ACTION_ITEMS C103/playhead proof ledger only
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [complete_action_item.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/complete_action_item.md)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)

결론:
commit `5333020c`를 통해 `C103 NLE visible-range filtering` 및 `playhead-time-frame-widget-placement-guard` 의 기능 구현과 분석기 diagnostics 연동이 완벽하게 완료되었음을 확인했습니다. 해당 항목들은 여전히 `ACTION_ITEMS.md` live queue에 남아 있으며, 완료 ledger(`complete_action_item.md`)로 이관할 때 누락될 수 있는 핵심 proof 및 residual risk 요소를 도출했습니다.

findings:
1. **완료 상태 점검**
   - **C103 Filtering & Diagnostics**: `is_c103_visible_range_filtering_active`, `visible_subtitle_render_node_count`, `subtitle_render_node_skipped_count`, `frame_time_widget_sync_sample_count` 의 4대 진단 필드가 분석기 수집 및 `args.require_c103_visible_range_filtering_evidence` 검증 조건으로 추가되었습니다.
   - **Playhead Unified Guard**: `playhead_time_widget_out_of_bounds`, `playhead_time_widget_unexpected_right_side`, `playhead_time_widget_overlap_when_space_available` 에러를 집계하고 검출하는 3대 가드 기능이 분석기 및 시뮬레이션 테스트에 완전히 추가되었습니다.

2. **완료 Ledger 이관 시 보강해야 할 Proof / Risk Gaps (QA Skepticism)**
   - **p95 CPU Performance Verification 실측치**: C103 구현으로 렌더 노드가 필터링되고 진단 필드가 추가된 것은 입증되었으나, 실기기(iPad) NLE 재생 시의 **p95 CPU 점수(이전 96.6% 기준)가 실제로 몇 %까지 개선되었는지에 대한 구체적인 수치 증거**가 ledger에 기입되어야 합니다.
   - **Flickering / Pop-in 시각 결함 리스크**: viewport 렌더링 생략 및 padding buffer 처리가 동작할 때, 빠른 스크롤/Seek 시 화면 깜빡임이나 자막pop-in 현상이 발생하지 않았는지에 대한 **Visual Proof(시뮬레이터 스냅샷 또는 디바이스 자동화 스크린샷 데이터)**를 결합해야 완벽한 종결이 성립합니다.
   - **재생/Seek 위젯 Clamping 검증**: Seek 직후 혹은 좁은 뷰포트 경계면에서 Clamping 가드가 오작동하여 위젯 에러 필드가 1개라도 발생하지 않았음을 확인한 `playhead_time_widget_out_of_bounds_count = 0` 로그 수치 증거가 완성본에 편입되어야 합니다.

defer: (none)
덱스 확인 포인트:
- ACTION_ITEMS.md의 live queue에서 두 항목을 제거하고 `complete_action_item.md`로 옮길 때, 단순히 구현 코드 커밋(`5333020c`)만 인용하지 말고, 상기 **실기기 성능 통계(CPU p95, frame-drop = 0) 및 에러 카운트 = 0** 로그 분석 결과를 Proof 섹션에 명문화하여 통합 정리해 줄 것을 권장합니다.
