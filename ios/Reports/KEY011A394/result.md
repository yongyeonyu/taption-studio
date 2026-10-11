# KEY011A394 · 외부 키보드 편집 커서 이동

## 결과

- 소스/빌드: 완료. 한글 여러 줄·이모지·선택 범위·조합 입력을 포함한 exact 41/41 PASS, 실패·누락·스킵 0. 동결 소스는 `source-freeze-r2.json`(기준 main `876fccabab98554614485e01d078ce75f940a08b` + 기록된 파일 해시).
- 시뮬레이터: iPad 가로와 iPhone 세로에서 F2 진입 → ↓·↓ 뒤 끝에 Z 입력 → ↑·↑ 뒤 앞에 A 입력 → Shift+Enter 줄바꿈 → F2 편집 유지 → Enter 초안 반영·편집 종료 → ↓ 다음 자막 / ↑ 이전 자막을 확인했다. 자막 3개 유지. UI runner는 최종 각 1/1 PASS, 별도 runtime assertion PASS.
- 실기기: 사용 중인 iPad에 설치·실행·조작하지 않았다. 실제 외부 키보드 및 기기 표시/영상 재생 검증은 남았다. 후보 버전·TestFlight는 이번 변경에 포함하지 않는다.

## 원인과 수정

수정 전 `39401`에서 첫 자막을 F2로 편집한 뒤 ↓를 누르면 편집 인덱스가 1→2로 바뀌었다. UITextView의 bare-arrow 입력이 `onMoveUp`/`onMoveDown`을 거쳐 인접 자막 이동으로 연결됐고, 전역 fallback도 같은 자막 전환 함수를 호출했다. 일반 위/아래 키 명령은 카탈로그에 없어 UIKit 기본 행 이동으로 처리될 여지도 있었다.

현재 일반 ↑/↓를 subtitle text view의 우선순위 key command와 raw press 양쪽에서 소비한다. ↑는 해당 자막 텍스트 offset 0, ↓는 전체 UTF-16 끝으로 이동한다. 경계에서 반복해도 인접 자막으로 넘어가지 않는다. 조합 입력은 먼저 확정하고 selection delegate가 공유 커서를 같은 콜백에 게시한다. 전역 편집 fallback도 현재 focused/등록 타깃에만 같은 커서 동작을 적용한다.

편집 밖 이전/다음 자막 및 무음 경계 이동, 터치 이전/다음 위젯, Shift 화살표 선택, Enter 종료, Shift+Enter 개행은 유지한다. Enter 구현은 기존 계약 그대로이며 집중 검사와 두 화면에서 분할 없이 종료하는 것을 재확인했다. FPS·프레임/자막 시간·저장 형식·원본 영상은 변경하지 않았다. 영어/한국어 도움말도 동작별로 정리했다.

## 검증 근거

| Gate | 근거 | 판정 |
| --- | --- | --- |
| 수정 전 재현 | `baseline-r0.json`, command 39401 | 편집 자막 1→2로 잘못 전환 |
| 빌드 | `build-r2.log`, `build-r2.xcresult` | exit 0 |
| 집중 검사 | `focused-r2-verdict.json`, `focused-r2-summary.json`, `selectors-r2.txt` | exact 41/41, zero-execution PASS |
| iPad UI | `simulator-r1-verdict.json`, commands 39410–39413 | runner 1/1, 실제 text/state 검증 PASS |
| iPhone UI | `phone-r1-verdict.json`, commands 39422–39425 | runner 1/1, 실제 text/state 검증 PASS |
| 동작 판정 | `runtime-verdict.json`, `verify-runtime.py` | 동일 자막·앞/끝 위치·개행·종료·일반 탐색 PASS |
| 음성/영상/물리 기기 | 통제 fixture, decoder disabled | 해당 gate의 증거 아님 |

XCTest F3 명령은 이 iOS 27 simulator에서 앱의 F2(HID 59)로 수신된다(`f2-input-readback-r0.json`, `f2-input-readback-r1.json`). 이름만으로 F2 실행을 주장하지 않았다. Enter는 harness `lineFeed` 키가 앱의 hardware_return 경로로 들어간 기록과 상태 종료로 확인했다.

검사 스크립트는 일부 selector가 실행되지 않으면 실패하고, 존재하지 않는 selector를 넣은 negative control을 거부한다. UI 판정도 이전의 잘못된 row 2 편집 상태를 넣으면 실패한다. 초기 r1 빌드는 테스트용 UIKey subclass 생성자 요구조건에서 실패해 custom initializer를 제거한 후 r2에서 성공했다. iPhone 첫 39421은 앱 launch 전 tap으로 not found였으며 실제 검증에 포함하지 않고 39422에서 통제 fixture를 연 뒤 재검증했다.

## 보존과 남은 검증

실제 iPad 및 사용자 프로젝트·기존 57/78개 대기열에 접근하거나 쓰지 않았다. 변경은 허용한 키보드 입력 소유자·관련 검사·언어 리소스·기록에 한정했다. 다른 pending 작업과 이전 소프트키보드 회전 gate는 유지한다. 물리 키보드 실기기 gate는 `temp.md`에 남긴다. 정상 main push 후 원격 SHA와 clean readback은 로컬 `delivery.json`에 기록한다.
