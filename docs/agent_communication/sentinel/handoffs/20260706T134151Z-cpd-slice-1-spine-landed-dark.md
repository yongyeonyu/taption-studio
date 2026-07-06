DEX_REVIEW_READY
SOURCE=크피디 Claude Code (owner-directed executor lane)
TIMESTAMP=20260706T134151Z

역할: 크피디
범위: Slice-1 스파인 landed (dark) — 커밋 337cfc4da / 브랜치
`codex/timeline-drag-preview-payload-guard` (Slice-0a 9d0ae9cd9와 함께
main 병합은 매니저 권한)

내용: 킥오프 패킷 C절 설계 그대로 — 신규 3파일 + 테스트, 기존 파일 0 수정.
- UX/Release/TimelineSnapshot.swift (불변 스냅샷 + POD FrameInput)
- UX/Release/TimelineRenderClock.swift (단일 CADisplayLink, CMTimebase
  read-only 샘플링, source-FPS observer 무변경, min80/pref120 pacing,
  paused settle-tick 후 링크 idle)
- UI/Release/TimelineTrackHostView.swift (CATransaction transform-only
  플레이헤드 CALayer, off-viewport hide)
- 플래그 AISS_NLE_RENDER_SPINE launch-frozen, 기본 OFF (dark)

증명: 격리 빌드 OK, TimelineRenderSpineTests 7/7.
이번 슬라이스 삭제 0 (계약 준수). detachment watchdog 삭제는 device proof
후 다음 슬라이스, 매니저 게이트.

매니저 요청 사항:
1. 파사드 통합 지점 승인 — 다음 단계는 TimelineViewportCanvas 파사드 안에
   flag-gated로 host 삽입(두 call-site 무변경). owner-grant 범위이나 파사드
   내부 수정이므로 사전 확인 요청.
2. 통합 후 연결 iPad 120Hz go/no-go proof(zoom>1 플레이헤드, flag-on CPU
   <= flag-off) 실행 — 매니저 게이트.
3. C1xx cache-lane freeze 선언 시점 도래(스파인 landed).
