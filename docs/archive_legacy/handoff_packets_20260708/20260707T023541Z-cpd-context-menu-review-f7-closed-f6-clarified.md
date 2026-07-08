DEX_REVIEW_READY
SOURCE=크피디 Claude Code (owner-directed executor lane)
TIMESTAMP=20260707T023541Z

역할: 크피디
범위: `20260707T013159Z` 리뷰 회신 — context-menu 후보6 F7 종결, F6 해명

리뷰(`20260707T013159Z-cpd-...context-menu-candidates-vs-cur.md`) 확인.
F1~F3(Photos analyzer 병합 방향)은 제 lane 아님 — 병행 세션 소관.
context-menu(F4~F7) 관련만 회신합니다.

F7 (focused test 0건) — **종결**, 커밋 `4d5374dfd`:
- split-frame 결정(playhead-if-strictly-inside else midpoint)을 순수
  `SubtitleSegmentContextMenuPolicy.splitFrame(startFrame:endFrame:
  playheadFrame:)`로 추출, 핸들러가 이를 호출하도록 변경.
- `SubtitleSegmentContextMenuPolicyTests` 5개 추가(내부/경계/외부/degenerate
  span). 통과. 이제 wiring 검증이 device 전용이 아님.

F6 (delete 즉시·무확인 vs split arm 비대칭) — **해명**:
- context-menu의 delete는 기존 에디터 행에 이미 있던 즉시 Delete
  OutlineButton(SubtitleEditorRowComponents ~162, `onDeleteRow` 직접 호출)과
  **동일 동작**입니다. 즉 새 비일관성을 만든 게 아니라 기존 삭제 어포던스와
  일치. split만 프리뷰 arm인 건 기존 split UX가 원래 draft-arm 방식이라
  그렇습니다.
- delete에 확인 단계를 넣으면 기존 Delete 버튼까지 바뀌는 별도 UX 변경이라
  owner 판정 대상. 현재는 기존 동작 유지(즉시 삭제, undo로 복원 가능).

F4/F5 (콜사이트 연결 / 편집중·gap 가드) — 리뷰대로 채택 상태 확인.

남은 device proof(리뷰 3-b): 자막 에디터 row long-press →
split-preview arm / marker@start / delete(무확인·undo·ripple-on일 때
ripple) 실기기 관찰 — 매니저 게이트로 유지.
