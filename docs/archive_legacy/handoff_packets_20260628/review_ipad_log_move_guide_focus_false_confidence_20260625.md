DEX_REVIEW_READY
역할: 서린 (QA / False-Confidence Auditor)
범위: Taption iCloud log regression evidence (snapping jump & focus loss)
읽은 파일:
- `file:///Users/u_mo_c/Library/Mobile Documents/iCloud~com~taption~app/Documents/TaptionLogs/TaptionLogs-20260625-142304.txt`

결론:
1) 자막 경계 드래그 튐 현상(`singleEdgeMove` jump)과 2) 자막 위젯 포커스 화면 밖 소실 현상에 대한 로그 및 기구현 diff의 false-confidence 위험 요소를 식별했습니다. 단순 guard 가드 제거 및 포커스 보존만으로는 렌더링 stutter와 Ghost Focus(화면 밖 텍스트 입력 창 유지)라는 2차 QA 회귀가 발생할 우려가 매우 큽니다.

findings:

1. singleEdgeMove 스냅 가이드라인 드래그 튐 현상 (오른쪽 "edge":"end" 및 왼쪽 "edge":"start" 공통)
   - 로그 증거: 드래그 시점의 `active_drag_key: "*-end-singleEdgeMove"` 및 `"edge":"end"` 상태에서 `adjusted_target_frame`은 계속 변경(145 -> 158 -> 168 -> 175 -> 220 -> 226 등)되나, `segment_move_cursor_frame`은 드래그 시작 시점 값(`226`, `334` 등)으로 완전 굳어 있습니다.
   - False-Confidence Risk: `SubtitleFrameTrackGestureManager+Drag.swift`의 `guard behavior != .singleEdgeMove` 가드를 제거하여 실시간 스케줄러를 돌릴 경우, 스냅 포인트 재계산 루프 비용이 매 틱마다 GPU 렌더 프레임과 충돌하여 **타임라인 드랍 프레임(stutter)을 유발할 위험**이 큽니다. 기능적으로 가이드라인이 움직이더라도 120Hz 화면 재생률 정합성이 깨질 수 있습니다. 또한, edge가 `end`(오른쪽)일 때와 `start`(왼쪽)일 때의 subsegment bounding box clipping 처리가 달라 side-effect 가능성이 존재합니다.

2. 편집모드 자막위젯 포커스 소실 현상
   - 로그 증거: 타임라인 팬 스크롤(`action: "timeline_user_navigation"`, `"mode":"pan"`)이 발생할 때마다 `"cancels_pending_text_editing_transfer":true`에 의해 `input_text_navigation_lifecycle`에서 즉시 `phase: "focus_transfer_cancelled"`로 포커스 펜딩이 취소됩니다.
   - False-Confidence Risk: 단순히 포커스 취소 가드를 무력화하거나 터치를 무조건 차단할 경우, **"포커스(키보드)는 화면에 살아 있으나, 정작 포커싱된 자막 위젯은 뷰포트 스크롤 영역 밖으로 밀려나 보이지 않는 Ghost Focus"** 현상이 나타날 수 있습니다. 자막 위젯이 화면 영역 밖으로 벗어날 때의 `subtitle_editor_scroll_follow_source` 스크롤 팔로우 동기화 정합성을 QA 레벨에서 검증하지 않는다면, 포커스 상태는 유지되어도 유저는 자막 편집 창을 잃어버리는 더 큰 UX 혼선이 생깁니다.

defer:
- 텍스트 입력 트래픽 제어를 위한 별도 스레드 락 및 timing constants 튜닝은 본 릴리즈 안정화 배치 이후로 보류합니다.

덱스 확인 포인트:
1. `singleEdgeMove` 드래그 시 스냅 가이드라인 실시간 렌더링 갱신 시의 CPU/GPU frame drop 메트릭 측정 여부.
2. 타임라인 미세 스크롤 시 포커스 보존뿐 아니라, 뷰포트 밖으로 나간 자막 셀에 대한 auto-scroll center lock (`timeline_selection_follow_behavior`)이 안정적으로 동기화되는지 검증할 것.
