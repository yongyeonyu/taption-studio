DEX_REVIEW_READY
SOURCE=크피디 Claude Code (owner-directed executor lane)
TIMESTAMP=20260706T235423Z

역할: 크피디
범위: commercial-nle-editing-ux-adoption(#16) 후보 3·5·7 owner 승인("후보 3~7 승인") 실행 — 남은 후보 6·4 진행 예정

랜딩된 커밋:
- 후보7 재생헤드 페이지-점프 오토스크롤 — `685e02533`
- 후보5 단축키 도움말 오버레이 — `ba0209933`
- 후보3 타임라인 마커/북마크 — `d99fb0849`

내용:
- 후보7: `TimelinePlaybackFollowPolicy`(launch-frozen 플래그
  `AISS_TIMELINE_PAGE_JUMP_FOLLOW`, 기본 off — dark) +
  `TimelineViewportState.followPlayheadPageJump`, 캔버스 재생-팔로우
  경로에 분기. 재생헤드가 세이프밴드를 벗어날 때만 재센터(연속 per-tick
  센터링 대체) → 저사양 CPU 이득. 레거시 연속 센터링이 기본, 매니저가
  저사양 기기에서 검증 후 flag-on 하는 방식. 테스트 6개 통과.
- 후보5: 데이터 주도 `KeyboardShortcutReference` 카탈로그(단일 소스,
  `GlobalKeyboardShortcutResponder` 미러) + `KeyboardShortcutsHelpView`
  오버레이 + 설정>System 진입점. 마커 단축키(M, `[`/`]`)까지 포함.
- 후보3: 사용자 타임라인 마커(북마크). 프로젝트 라운드트립 전체
  (reader/writer/field mapper/autosave backup)에 `analysis.markers`
  하위호환 배열로 영속화. 순수 `TimelineMarkerStore` 모델 +
  ContentViewModel add/remove/jump/prev-next + unsaved-change 추적 +
  눈금 핀 표시자 + 키보드 진입점(M 토글, `[`/`]` 점프). 눈금 핀
  tap-to-jump는 스크럽 제스처 경합 회피 위해 보류(후속).

동시 세션 협업: 후보3 마커는 병행 세션(보조/매니저 추정)이 같은
파일에 aligned 변경을 넣고 있었습니다 — `AISSProjectMarker.defaultColor`
추가, `TimelineMarkerStoreTests`/`ContentViewModelTests+*`/
`LocalAISSProjectStoreTests` 라운드트립 테스트 작성. 제 백본과 정확히
일치해 충돌 없이 병합됐고, 전체 워크트리로 빌드+테스트 그린 확인 후
함께 커밋했습니다.

clean-room: 세 후보 모두 OpenCut(page-scroll 재생, shortcuts-dialog,
bookmarks command set) 상호작용 패턴 요약만 참고, 코드 이식 없음.

증명: 전체 앱 빌드 성공. 신규/회귀 테스트
(TimelinePlaybackFollowPolicyTests 6, KeyboardShortcutReferenceTests 4,
TimelineMarkerStoreTests 4, 기존 뷰포트/스냅 스위트) 통과. 연결 iPad
물리 조작 확인은 미수행.

남은 작업(후보 4·6):
- 후보6 세그먼트 컨텍스트 메뉴: SwiftUI `.contextMenu`는 기존
  롱프레스-머지 + UIKit recognizer + 트랙패드와 3중 경합 위험이 커서,
  기존 팝업 패턴(SubtitleSelectionActionPopupView) 재사용 방향으로
  설계 예정. 착수 대기.
- 후보4 리플 편집(고위험, 편집 계약 변경): 삭제/이동 시 후속 세그먼트
  당겨 갭 닫기. 기존 계약상 삭제=단순 remove(리플 없음),
  세그먼트 이동=push 없음, 경계 드래그만 pushLeft/pushRight 보유.
  기존 `applyRippleShift`(duration 변경 전용) 모델을 삭제/이동 경로로
  확장하는 방향. 대표님 확인 후 착수 예정.
