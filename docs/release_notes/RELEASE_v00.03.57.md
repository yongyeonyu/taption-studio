# Taption 00.03.57 (363)

- Release app version: `00.03.57`
- Document version: `00.03.57-ios`
- App build number: `363`
- Candidate source: the `main` commit that carries this version cut. Later source
  changes need the next cut.

## Changes

- 362 대비 — **변경**: 시작하기가 예시 프로젝트를 여는 것부터 시작합니다. 최근 프로젝트에 남아 있는 예시와 프로젝트 열기를 먼저 설명하고, 2단계 버튼으로 예시를 엽니다.
- 362 대비 — **변경**: 스페셜 버튼과 확대 단계는 카드가 버튼 왼쪽에 놓여 화살표가 왼쪽 중앙으로 들어갑니다. 자막 생성 단계는 자동 자막 메뉴만 강조합니다.
- 362의 변경 사항(설정창 크기의 5탭 도움말)은 그대로 포함됩니다.

## Evidence status

- 시뮬레이터 Debug(`ios/Reports/HLPPOP1104/`): iPad 11에서 도움말 묶음 78건 통과(`tour4-ipad.xcresult`), iPhone 17 Pro에서 `testTheTourOpensTheExampleProjectFirst` 통과(`tour4-iphone.xcresult`).
- 예시 프로젝트 이름 유지는 재실행 뒤 접근성 라벨로 확인했고, 화면으로는 보지 못했습니다.
- Release 스택 검사: 896 KB 통과.
- 실기기에서는 튜토리얼 변경을 실행하지 않았습니다.
- `BasicFlowSmokeUITests/testBasicFlowEditModeTypeAndExit`는 실패 중입니다(`ios/Reports/RTNKEY1104/`).
- 전체 단위 테스트와 전체 UI 테스트는 이 후보에서 돌리지 않았습니다.

## Candidate-specific unproved gates

- TestFlight로 받은 361, 362, 363의 설치, 실행, 영상 열기.
- 예시 프로젝트로 시작하는 시작하기의 실기기 동작.
- 도움말의 라이트 테마, VoiceOver, iPhone 가로 화면, 진행 기록이 있을 때 터치 위젯 탭, 단축키 지정과 재설정.
- 키보드 숨김 뒤 자막 편집이 실제로 끝나는지(`ACTION_ITEMS.md`).
- iPhone 11 Pro에서 영상 열기.
- 첫 시작과 7개 챕터의 실제 손가락 통과(iPad, iPhone), 라이트 테마, VoiceOver, 하드웨어 키보드 연결 상태(`ACTION_ITEMS.md`).
- 결과로만 판정하는 동작: 셔틀 속도, 길게 눌러 반복과 연속 탭의 구분, 스냅 위치.
- `hello@bokkiyaw.com`, `support@bokkiyaw.com` 메일 수신 확인.
- 숨긴 클립 칩의 VoiceOver·Switch Control 실제 사용과 자막 약 1,000개 측정(FEAT-027).
- 릴리스 블로커와 PV·BUG 항목의 실기기 증거(`ACTION_ITEMS.md`).
