# KEY011N390 · Shift+Enter 개행 수정

## 결과

수정 전 재현한 세 입력 경로를 수정했고 iOS 27 시뮬레이터의 exact 50개 검사가 모두 통과했다. 대표님이 편집 중인 iPad는 설치·재실행·UI 자동화를 하지 않았다. 현재 앱에서의 수정 후 실물 키보드 검증은 남아 있다.

## 원인과 수정

사용자 관측은 “자막 분할창이 뜨거나 자막이 나뉨”이다. 기존 Shift+Return 키 명령은 개행을 삽입했지만, UIKit/IME의 텍스트 입력 경로에는 Shift 조합 처리가 없었다.

1. `insertText`로 들어온 Return은 Shift chord 표시를 남기지 않아 Shift release의 단독 분할 후보가 살아 있었다. 수정 전 native UIKeyInput 재현에서 이 상태가 확인됐다.
2. delegate replacement 경로는 Shift가 눌린 상태도 software Return으로 보고 자막 분할 콜백에 보냈다. 수정 전 선택 영역 재현에서 분할 콜백이 호출되고 개행이 들어가지 않았다.
3. 일반 Return selector는 Shift 유지 상태를 확인하지 않고 편집을 종료했다. 수정 전 직접 selector 전달에서 편집 종료가 호출됐다.

공통 `SubtitleMultilineUITextView.swift`와 `SubtitleMultilineTextInputView.swift` 두 파일에서 위 경로를 같은 bounded soft-break 삽입에 연결했다. Shift 조합을 소비한 뒤 키를 놓아도 분할창을 요청하지 않는다. 조합 중 문자를 확정하고 UTF-16 caret 및 텍스트 동기화를 같은 콜백에서 게시한다. 명시적 U+2028 soft break도 software Return 분할과 구분한다.

## 검증

- 수정 전 r0: build exit0, exact4 실행, 1 PASS / 3 FAIL / 0 SKIP. 일반 Enter/software Return 기존 동작은 통과했다.
- 수정 후 r1: build/test exit0, exact50/50 PASS, 실패·스킵·누락0. xcresult test case를 요청 selector 각각과 대조했다. zero-execution gate PASS.
- UIKit Shift press → `insertText` 개행 → Shift release: 문장 중간에 개행 하나, 자막 분할 알림0. Shift 단독 tap은 알림1인 negative control.
- 처음·중간·끝 caret, emoji UTF-16, 선택 영역 교체, 한글 marked text 확정, 동기 caret/text, 20줄/locked 제한, 일반 Enter 종료, software Return 분할 및 기존 focus/selection 회귀 통과.
- source-freeze-r1.json의 네 입력 소스/테스트 해시는 검사 후와 동일하다. Xcode owner-aware lock과 기존 simulator DerivedData/컴파일 플래그를 사용했다.
- 시뮬레이터: TaptionFIX006C351, 9A9B8A89-20D0-4E44-BE25-525DEC18107B. UIKit 입력을 호출한 자동 검사이며 실제 물리 키보드 관측과 구분한다.

## 기기와 보존

기존 앱 container의 input.jsonl에서 2026-10-11 16:27:27~16:28:36 KST 최신 tail만 읽기 전용 회수했다. editModeOverlay에서 사용자 편집이 진행 중임을 확인했다. 이 범위에는 문제 Shift+Enter 이벤트가 없어 물리 수신 경로를 확정하지 않는다.

앱/프로젝트/대기열 쓰기·설치·재실행·UI 자동화·버전 변경·TestFlight 전달은 수행하지 않았다. 컷/VAD·프레임/FPS·저장 소유자도 변경하지 않았다. iPad의 현재 313 설치 소스는 이전 전달 기록의 e57a8c13de0a48e201bf1661a7fc9d4b6402b202이며 이번 소스가 설치됐다고 주장하지 않는다. 다음 후보 설치 후 실물 Shift+Enter/Shift release 검증은 temp.md에 유지한다.

## 산출물

- `selector-verdict-r0.json`, `selector-verdict-r1.json`: 정확한 selector 및 판정.
- `focused-r0.xcresult`, `focused-r1.xcresult`, `build-r0.xcresult`, `build-r1.xcresult`: 로컬 원본 결과.
- `source-freeze-r0.json`, `source-freeze-r1.json`, `zero-execution-verdict.json`.
- `read-input-tail.py`, `ipad-input-tail.jsonl`, `ipad-relevant-input.json`: 로컬 기기 관측. 사용자 로그 원문은 Git에 추가하지 않는다.
