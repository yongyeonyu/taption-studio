# ACTION_ITEMS.md

## 실행 운영 규칙
- 자동 실행은 이 파일의 가장 위 미완료 작업 1개만 선택한다.
- 완료된 작업은 이 파일에 남기지 않고 같은 배치에서 `complete_action_item.md`로 옮긴다.
- `complete_action_item.md`는 참고용 아카이브이며, 실행 큐로 취급하지 않는다.
- `UX Priority Action Items`에 미완료 작업이 있으면 Phase 8 이후 신규 기능보다 먼저 선택한다.
- repo root `docs/` 허브는 이 하위 앱 문서의 router 역할을 하므로, ownership/validation/handoff 규칙이 바뀌면 같은 배치에서 함께 갱신한다.
- 구현 배치마다 `AGENTS.md`, `FILE_STRUCTURE.md`, `Docs/MOBILE_RELEASE_ROADMAP.md`, `Docs/AUTOMATION_LOGGING.md`를 먼저 확인한다.
- 사용자에게 보이는 앱 UI 문구는 영어로 작성한다.
- 기능 추가/삭제 시 Help 내용과 자동 테스트를 같은 배치에서 갱신한다.
- 구현 전 `/Users/u_mo_c/Downloads/ai_subtitle_studio` 데스크탑 AI Subtitle Studio의 동일 기능 코드와 동작을 먼저 확인하고 모바일에 맞게 포팅한다.
- 데스크탑과 다른 UX/알고리즘을 선택하면 성능, 터치/Pencil UX, iOS 정책, 화면 크기 중 어떤 이유인지 문서에 남긴다.
- 광고/유료 기능 영향이 있는 기능은 Free/Pro 동작 차이를 함께 정의한다.
- 배치 종료 시 `Reports/Morning/latest.md` 또는 자동화 최종 메시지에 짧은 보고를 남긴다.
- 스냅샷이 있는 배치 종료 보고는 경로만 적지 않고, 이 채팅창에 이미지를 바로 보여주는 형식으로 남긴다.

## 완료 항목 아카이브
- 완료된 액션 아이템 상세 이력은 `complete_action_item.md`에 보관한다.
- 과거 구현 방식, supersede된 UX, 오래된 검증 근거가 필요하면 `complete_action_item.md`를 참고한다.
- 이 파일에는 남은 작업과 바로 이어서 실행할 메모만 유지한다.

## UX Priority Action Items

- [ ] TestFlight 내부 테스트 업로드
- [ ] 대표님 iPad에서 import/edit/export 수동 검증
- [ ] RC 커밋, 태그, 푸시, 새 채팅 handoff 작성

## Phase 10: App Store 출시 준비
## 자동 실행 시간표
- 매일 04:00: 새벽 개발 루프가 상단 미완료 작업 1개 구현
- 매일 05:30-06:10: build/test/snapshot/report 정리
- 매일 08:30: 아침 보고 알림
- 6시간 간격 유휴시간: 승인 불필요한 작은 작업만 1개 수행
- 저녁: 대표님이 결과 확인 후 다음 우선순위 수정

## 현재 가장 중요한 다음 작업
- `TestFlight 내부 테스트 업로드`
