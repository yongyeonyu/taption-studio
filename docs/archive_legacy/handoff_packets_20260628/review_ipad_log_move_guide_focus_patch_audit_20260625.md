DEX_REVIEW_READY
역할: 한결 (Architecture Auditor) | 범위: latest iCloud Taption log + current dirty focus/guide fixes
읽은 파일:
- `file:///Users/u_mo_c/Library/Mobile Documents/iCloud~com~taption~app/Documents/TaptionLogs/TaptionLogs-20260625-142304.txt`
- `file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
- `file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleEditorScrollFollowPolicy.swift`

결론 및 10줄 요약 (Sequence & Dirty Patch Audit):
1. **가이드선 튐 근거**: 로그상 `"behavior":"singleEdgeMove"` 시 `"segment_move_cursor_frame"`이 시작 프레임에 락되어 드래그 릴리즈 시 튀었습니다.
2. **가이드선 튐 패치**: `isBoundaryWholeMovePreview` 가드로 `singleEdgeMove` 시에도 preview frame ranges를 뷰에 강제 전달하게 해 락을 막았습니다.
3. **가이드선 남은위험**: 스냅 연산 렌더 틱 유입으로 인해 120Hz UI 드래그 및 스크롤 시 프레임 드랍(stutter) 유발 리스크가 상존합니다.
4. **포커스 유실 근거**: 뷰포트 스크롤/재생 시 `focus_transfer_cancelled`와 함께 `active_text_view_window_attached: false`로 위젯이 화면을 벗어났습니다.
5. **포커스 유실 패치**: `editingTargetToPreserveDuringPlaybackStart`로 재생 중 포커스를 보존하고, `playbackTimelineSelection` 시 `.bottom` 스크롤 정렬을 강제했습니다.
6. **포커스 남은위험**: 키보드가 올라온 상태에서 스크롤뷰 높이가 가려져 자막 셀이 물리적으로 안 보이는 Height Overflow 레이아웃 위협이 남습니다.

덱스 확인 포인트:
- `isBoundaryWholeMovePreview` 하의 120Hz stutter 발생 여부 및 재생 시작 시 `.bottom` 정렬 강제에 따른 viewport jitter 루프 검증.
