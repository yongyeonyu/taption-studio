# KEY011H399 · 도움말 단축키 메뉴

2026-10-11 KST · 구현·집중 검사·시뮬레이터 표시 검증 PASS

## 변경

- 기존 단축키 버튼은 참고 목록 내부에만 있어 기본 튜토리얼 도움말에서 표시되지 않았다. `HelpScreenView`의 공통 헤더 아래에 **단축키 / Shortcuts** 메뉴를 배치했다. 튜토리얼·참고 목록 및 가로·세로 레이아웃 분기 밖의 같은 메뉴를 사용한다.
- `docs/product_behavior/EXTERNAL_KEYBOARD_SHORTCUTS.json`의 24개 항목을 기준으로 일반·재생·편집·팝업 동작 설명을 작성했다. 실제 키와 제목은 기존 `KeyboardShortcutCatalog`에서 계속 파생하며, 설명은 `shortcuts.guide.<id>`를 통해 `Language/screens/help.json`에서 읽는다. 입력 처리·바인딩·프로젝트 데이터는 변경하지 않았다.
- 한국어·영어로 24개 설명과 메뉴·소개·사용자 지정 설명·빈 상태 등 총 28개 항목을 작성했다. 나머지 7개 예약 언어는 N/A를 유지하며 기존 영어 폴백을 따른다.
- 키·제목·설명을 세로로 배치하고 화면 크기에 맞게 팝업 폭·높이를 제한했다. 사용자 지정 단축키와 빈 상태, 접근성 제목·행·닫기 동작을 제공한다.

## 검증

- 현지화 생성/검사 PASS. `audit-help.py`: JSON 인벤토리와 실제 카탈로그 24개 ID·키·원본 해시 일치, 28개 한국어·영어 항목 누락 없음. 항목이나 한국어를 의도적으로 누락하면 검증이 실패하는 것도 확인했다. `localization-inventory-audit.json`, `localization-check.log`.
- owner-aware Xcode lock, 동일 DerivedData/Swift 5/Lifetimes 설정으로 simulator `build-for-testing` exit 0. 원본 freeze 7개 파일 해시는 모든 실행 후 동일했다. `source-freeze.json`, `build-r1.log`.
- Swift Testing **19/19 PASS**, 실패·스킵·누락 0. `KeyboardShortcutCatalogTests` 17개와 `HelpScreenViewTests`의 기본 가이드 정책/한국어 카탈로그 2개다. 요청한 `()` 포함 selector를 xcresult 실제 test list와 전부 대조했고 zero-execution gate도 통과했다. `selectors.txt`, `selector-verdict.json`, `focused-r1.xcresult`, `zero-execution-verdict.json`.
- iPad Pro 13-inch (M5), iOS 27.0 시뮬레이터: 한국어·영어 튜토리얼 도움말에서 공통 메뉴 탭, 팝업의 24개 ID 표시, 끝까지 스크롤, 빈 사용자 지정 상태, 완료 및 배경 탭 닫기 확인. 임시 Command+Shift+P → Play/Pause 지정이 표시되었고, 검사 후 해당 시뮬레이터 설정을 원래 바이트로 복구했다. `simulator-settings-restored.json`.
- iPhone 17e, iOS 27.0 시뮬레이터: 세로 화면의 24개 행 실제 접근성 설명을 한국어 JSON 전문과 대조했다. 마지막 빈 상태까지 스크롤, 완료 닫기, 가로 전환 후 다시 메뉴 탭·닫기를 확인했다. 가로 팝업 프레임은 `252,12,341,347`로 844×390 화면 안에 있으며 헤더·본문은 겹치지 않았다.
- UI 하네스는 두 기기 각각 `RemoteControlUITests/testRemoteControlSession()` 1/1 PASS, 합계 2/2·실패/누락/스킵 0. 이 selector 수는 제어 하네스 실행 근거이며 제품 동작 근거는 명령 39901–39905, 39910–39912의 실제 UI readback과 화면이다. `runtime-verdict.json`, `ui-*-summary.json`, `ui-*-tests.json`, `commands/`.
- 화면 직접 검수: `commands/39902-shortcuts-ko-top.jpg`, `39904-custom-en.jpg`, `39910-phone-ko-top.jpg`, `39911-phone-bottom-ko.jpg`, `39911-phone-landscape-ko.jpg`.
- 문서 검사와 `git diff --check` PASS. 기존 요청의 미완료 검증은 유지했다.

## 범위와 제한

- 참고 목록 분기는 공통 메뉴 위치와 기존 정책 검사로 확인했다. 별도 참고 목록 UI fixture 실행으로 표현하지 않는다.
- 도움말 표시 작업으로 외부 키보드의 24개 동작을 다시 전수 실행한 것은 아니다. 기존 KEY011E397의 물리 키 미확인 gate를 닫지 않았다.
- 실제 iPad 연결·설치·재실행·사용자 프로젝트 조작 없음. 앱 버전 변경 및 TestFlight 작업 없음. 검사에 사용한 iPhone 시뮬레이터는 처음의 종료 상태로 돌려놓았다.
