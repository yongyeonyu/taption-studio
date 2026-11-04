# Taption 00.03.56 (362)

- Release app version: `00.03.56`
- Document version: `00.03.56-ios`
- App build number: `362`
- Candidate source: the `main` commit that carries this version cut. Later source
  changes need the next cut.

## Changes

- 361 대비 — **변경**: 도움말이 설정창과 같은 크기의 팝업이 됐습니다. 시작하기, 터치 위젯, 단축키, 개인정보 처리방침, 오픈소스 고지 탭 5개에서 내용이 바로 나오고, 맨 아래에 닫기 버튼이 있습니다.
- 361의 변경 사항(iPhone에서 영상을 열 때 튕기던 문제 수정)은 그대로 포함됩니다.

## Evidence status

- 시뮬레이터 Debug, iPad 11과 iPhone 18 Pro(`ios/Reports/HLPPOP1104/`): `testHelpIsAPopupWithItsLegalDocuments` 통과, 탭별 스크린샷 확인. iPad에서 `HelpScreenViewTests`, `KeyboardShortcutCatalogTests` 포함 33건 통과.
- iPad Pro 12.9(6세대), 개발 서명 Debug 앱: 설치와 실행 확인, 대표님이 도움말 화면을 승인했습니다.
- `BasicFlowSmokeUITests/testBasicFlowEditModeTypeAndExit`는 실패 중입니다(`ios/Reports/RTNKEY1104/`).
- 전체 단위 테스트와 전체 UI 테스트는 이 후보에서 돌리지 않았습니다.

## Candidate-specific unproved gates

- TestFlight로 받은 361과 362의 설치, 실행, 영상 열기.
- 도움말의 라이트 테마, VoiceOver, iPhone 가로 화면, 진행 기록이 있을 때 터치 위젯 탭, 단축키 지정과 재설정.
- 키보드 숨김 뒤 자막 편집이 실제로 끝나는지(`ACTION_ITEMS.md`).
- iPhone 11 Pro에서 영상 열기.
- 첫 시작과 7개 챕터의 실제 손가락 통과(iPad, iPhone), 라이트 테마, VoiceOver, 하드웨어 키보드 연결 상태(`ACTION_ITEMS.md`).
- 결과로만 판정하는 동작: 셔틀 속도, 길게 눌러 반복과 연속 탭의 구분, 스냅 위치.
- `hello@bokkiyaw.com`, `support@bokkiyaw.com` 메일 수신 확인.
- 숨긴 클립 칩의 VoiceOver·Switch Control 실제 사용과 자막 약 1,000개 측정(FEAT-027).
- 릴리스 블로커와 PV·BUG 항목의 실기기 증거(`ACTION_ITEMS.md`).
