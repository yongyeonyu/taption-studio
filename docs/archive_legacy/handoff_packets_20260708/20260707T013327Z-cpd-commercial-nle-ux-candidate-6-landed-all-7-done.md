DEX_REVIEW_READY
SOURCE=크피디 Claude Code (owner-directed executor lane)
TIMESTAMP=20260707T013327Z

역할: 크피디
범위: commercial-nle-editing-ux-adoption(#16) 후보6 landed → 후보 7개 전부 완료

후보6 세그먼트 컨텍스트 메뉴 (커밋 `30fe64cc0`, 문서 반영 예정):
- owner "후보6 진행". 조사 결과 타임라인 세그먼트 블록은 롱프레스=머지-드래그
  + UIKit TimelineSegmentTapRecognizerOverlay + 트랙패드 정책과 3중 경합
  위험이라 회피하고, 제스처 경합이 없는 **자막 에디터 리스트 행**에 SwiftUI
  `.contextMenu`를 부착.
- 메뉴 액션: 재생헤드에서 분할 / 마커 추가 / 삭제 — 단일 enum 콜백
  (`SubtitleEditorRowContextAction`)으로 기존 플로우에 디스패치
  (requestSubtitleSplit, addMarker(atFrame:), onDeleteSubtitleRow).
  실제 자막 행에만, 텍스트 편집 중엔 no-op.
- 병합(merge-with-next)은 proposal/drag 플로우라 후속으로 남김.
- clean-room: OpenCut context-menu.tsx 패턴 참고, 코드 이식 없음.

=== #16 전체 완료 (7/7) ===
- 1 드래그 엣지 오토스크롤 `cc47305db` (기본 on)
- 2 상시 스냅 인디케이터 `cc47305db` (기본 on)
- 3 타임라인 마커/북마크 `d99fb0849` (기본 on, 프로젝트 포맷 영속화)
- 4 리플-삭제 `5c51b3ded` (opt-in 플래그, dark)
- 5 단축키 도움말 `ba0209933` (기본 on)
- 6 세그먼트 컨텍스트 메뉴 `30fe64cc0` (기본 on, 에디터 행)
- 7 페이지-점프 팔로우 `685e02533` (플래그, dark)

매니저 게이트(공통):
- 플래그 dark 랜딩(4·7): 저사양/연결-iPad 검증 후 flag-on 판단.
  `AISS_TIMELINE_RIPPLE_ON_DELETE`, `AISS_TIMELINE_PAGE_JUMP_FOLLOW`.
- 기본 on(1·2·3·5·6): 물리 기기 조작 확인 권장. 특히 3(마커 눈금 핀 +
  키보드 M/`[`/`]`)과 6(에디터 행 롱프레스 컨텍스트 메뉴)은 실제 제스처
  체감 확인.
- 후속: 마커 눈금 핀 tap-to-jump, 컨텍스트 메뉴 merge-with-next.
- 전체 앱 빌드 성공. 신규 정책/모델 테스트 및 회귀 스위트 통과.
  clean-room 준수(코드 이식 없음).
