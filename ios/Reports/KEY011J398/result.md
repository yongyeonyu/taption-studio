# KEY011J398 · 외부 키보드 단축키 JSON

- 결과: `docs/product_behavior/EXTERNAL_KEYBOARD_SHORTCUTS.json`에 현재 카탈로그24기능/37 UIKeyCommand 바인딩을 누락 없이 정리했다. 기능키1개·일반키11개·조합키12개와 사용자 지정 가능16동작을 구분했다.
- 기준: main `ace1c535ecde8d1aebc3b782150b29c639529a7f`의 현재 앱 소스. `KeyboardShortcutCatalog.swift` SHA256 `78d25cc7f2601479340108311cf49a47183d2af7cc9eec152a137814c143695a`. 앱 선언의 정본은 기존 Swift 카탈로그로 유지한다. 이 JSON은 실행 설정이 아니다.
- 범위: 편집/일반/재생/팝업별 설명, 수정키와 키 유지 조합, Shift 단독 release, 한글 조합·줄바꿈, 사용자 지정 키의 조건, 기존 Shift 좌우 도움말 별칭과 실제 소유자 경로를 기록했다. `I` 버튼 표기와 기본 키보드 바인딩 부재를 구분했다.
- 검증: `validate-inventory.py`에서24 ID/37바인딩의 키·host·수정키·availability·system priority 및 영문 제목/현지화 키를 원본과 대조했다. 중복/누락/차이0,16 사용자 지정 action·빈 기본값·소유자 파일/심볼·해시 모두 PASS. `inventory-verdict.json`.
- 문서 검증: `PYTHONDONTWRITEBYTECODE=1 python3 ios/Scripts/validate_documentation.py` PASS(69 Markdown/19 links/9 skills/3 wrappers), `git diff --check` PASS. JSON은 Python 표준 parser로 읽었다.
- 제한: 각 실제 키보드/OS 조합의 동작을 새로 전수 실행한 결과가 아니다. Esc+좌우의 편집 UITextView 전달은 선언 의도와 raw gate를 분리해 표시했다. 기존 물리 검증은 KEY011E397의 별도 증거로 기록한다. 앱 소스·버전·설치 후보·TestFlight는 변경하지 않았다.

검증 재실행: `PYTHONDONTWRITEBYTECODE=1 python3 ios/Reports/KEY011J398/validate-inventory.py`.
