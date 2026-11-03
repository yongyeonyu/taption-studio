# Taption 00.03.54 (360)

- Release app version: `00.03.54`
- Document version: `00.03.54-ios`
- App build number: `360`
- Candidate source: the `main` commit that carries this version cut. Later source
  changes need the next cut.

## Changes

- 359 대비 — **첫 시작**: 환영 화면 한 장, 예제로 따라 하는 핵심 6단계, 완료 카드로 바뀌었습니다. iPhone도 첫 실행 때 바로 시작합니다.
- **도움말 튜토리얼**: 터치 위젯 기능을 7개 챕터 36단계로 나누었고, 챕터별 진행 상태가 저장됩니다. 요청한 동작을 정확히 해야 다음으로 넘어가며, 틀리면 무엇이 달랐는지 알려 줍니다.
- **화면**: 연결선과 화살표를 다시 그렸습니다. 화살촉이 곡선 방향을 따르고 대상 컨트롤을 가리지 않습니다. 설명 투어와 튜토리얼이 같은 모양을 씁니다.
- **수정**: 튜토리얼이 2단계에서 넘어가지 않던 문제. 예제가 최근 프로젝트와 자동 저장에 남을 수 있던 문제. 예제 열기에 실패해도 튜토리얼을 본 것으로 기록되던 문제.
- **연락처**: 개인정보 문의는 `hello@bokkiyaw.com`, 버그 리포트 숨은 참조는 `support@bokkiyaw.com`으로 바뀌었습니다.
- **정리**: 쓰이지 않던 옛 도움말 화면과 리소스를 삭제했습니다. 올가미는 가르치지 않으며, 터치 버튼도 없습니다.

## Evidence status

- 시뮬레이터(컷 직전 소스, `ios/Reports/HLPLND1103/`): `HelpPracticeUITests/testAStepPassesOnlyForTheAskedGesture()`, `HelpTourCatalogTests`, `HelpPracticeTutorialTests` 통과.
- 시뮬레이터(2단계 수정 직전 소스): `testAFirstStartGoesFromWelcomeToTheFirstRunSteps()`, `testHelpIsAPopupWithItsLegalDocuments()`, `HelpCoreTutorialSubtitleUITests`, 나머지 도움말 단위 테스트 통과.
- 전체 단위 테스트와 전체 UI 테스트는 이 후보에서 돌리지 않았습니다.
- TestFlight: 업로드 완료, `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`(전달 ID `8ae48e09-6a01-4c91-a2e6-7de2035950d2`, `ios/Reports/TestFlight/00.03.54-360.json`). Internal 그룹의 빌드·테스터 표시는 확인하지 않았습니다.
- 이 후보의 설치, 읽기 확인, 실기기 동작은 아직 확인하지 않았습니다. iPad 재테스트는 자동화 모드 시간 초과로 실행되지 않았습니다.

## Candidate-specific unproved gates

- 첫 시작과 7개 챕터의 실제 손가락 통과(iPad, iPhone), 라이트 테마, VoiceOver, 하드웨어 키보드 연결 상태(`ACTION_ITEMS.md` FEAT-002H).
- 튜토리얼 2단계 수정의 실기기 확인.
- 결과로만 판정하는 동작: 셔틀 속도, 길게 눌러 반복과 연속 탭의 구분, 스냅 위치.
- `hello@bokkiyaw.com`, `support@bokkiyaw.com` 메일 수신 확인.
- 숨긴 클립 칩의 VoiceOver·Switch Control 실제 사용과 자막 약 1,000개 측정(FEAT-027).
- 릴리스 블로커와 PV·BUG 항목의 실기기 증거(`ACTION_ITEMS.md`).
