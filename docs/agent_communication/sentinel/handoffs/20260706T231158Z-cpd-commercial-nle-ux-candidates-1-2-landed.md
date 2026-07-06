DEX_REVIEW_READY
SOURCE=크피디 Claude Code (owner-directed executor lane)
TIMESTAMP=20260706T231158Z

역할: 크피디
범위: commercial-nle-editing-ux-adoption(#16) 후보 1·2 owner 승인("후보 1,2 승인. 실행") 실행 완료 — 커밋 cc47305db (main, 워크트리 auto-checkpoint)

내용:
- 후보1 드래그 엣지 오토스크롤: 신규 순수 정책
  `TimelineDragEdgeAutoScrollPolicy`(edgeThreshold=64pt,
  maximumVelocity=720pt/s, 엣지 근접도 비례 속도, 뷰포트 밖 클램프) +
  CADisplayLink 구동 `TimelineDragEdgeAutoScrollClock`(TimelineDragPreviewClock과
  동일한 begin/end-scoped 라이프사이클 패턴). `TimelineViewportState`에
  `nudgeContentOffset(by:viewportWidth:contentWidth:)` 추가(팬 제스처
  앵커를 건드리지 않는 소량 델타 전용). `SubtitleFrameTrackView`에
  `TimelineDragEdgeAutoScrollModifier`로 배선 — 소스 오브 트루스는
  raw 터치 픽셀이 아니라 gestureManager가 이미 발행하는 대상 프레임
  (`activeBoundaryDragFrame` / `segmentMoveInsertionCursorFrame`)이라
  경계/세그먼트 이동의 translation-기반 계약을 전혀 건드리지 않습니다.
  드래그 3종(boundary, segment move, selection move) 전부 커버, 롱프레스
  머지 프리뷰는 이번 범위 밖(별도 published 상태 없음, 필요시 후속).
- 후보2 상시 스냅 인디케이터: `SubtitleBoundarySnapFeedbackView` 호출부의
  topY/bottomY를 세그먼트 행 높이(segmentBlockHeight)에서 트랙 전체 높이
  (0...size.height)로 확장. 로직/생명주기 변경 없음(이미 flash가 아니라
  스냅 상태 지속 동안 유지되던 기존 동작 그대로), 시각적으로만 "서 있는"
  풀-트랙 가이드라인이 되도록 범위를 좁혀 안전하게 처리.
- clean-room: 두 후보 모두 OpenCut의 use-edge-auto-scroll.ts /
  snap-indicator.tsx 패턴 요약만 참고, 코드 이식 없음.

증명: 격리 빌드(BUILD SUCCEEDED) + 신규
TimelineDragEdgeAutoScrollPolicyTests(4개) 통과 + 회귀
TimelineViewportStateTests/TimelineViewportLayoutTests/
SubtitleBoundarySnappingTests/SubtitleTrackSnapGuideFramePolicyTests
전체(97개) 통과. 연결 iPad 실제 드래그 조작 확인은 이번 턴엔 미수행 —
필요시 다음 슬롯에서 물리 기기 확인 권장.

특이사항: 작업 도중 `TimelineDragEdgeAutoScrollPolicyTests.swift`가
외부에서 재작성되고, `TimelineViewportStateTests.swift`/
`TimelineViewportLayoutTests.swift`에 `nudgeContentOffset`/
`revealContentRange` 커버 테스트가 이미 존재하는 것을 확인했습니다 —
같은 auto-checkpoint 경로로 병행 반영된 것으로 보이며 제 구현과
완전히 일치해 충돌 없이 병합됐습니다.

다음: 항목 #16 후보 3-7(마커/북마크, 리플 편집, 단축키 도움말, 세그먼트
컨텍스트 메뉴, 재생헤드 페이지-점프)은 이번 범위 밖 — 대표님/매니저
후속 승인 대기.
