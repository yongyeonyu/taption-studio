# KEY011M395 · Shift 방향키 인접 자막 합치기

## 결과와 범위

외부 키보드 **Shift+↑는 이전, Shift+↓는 다음 자막**의 기존 합치기 팝업을 연다. 일반 모드와 F2 편집 모드에서 사용할 수 있다. 방향 확인 질문에 응답이 없어 직전 ↑·↓ 요청의 연장으로 해석했고, 사용자에게 이 해석을 알린 뒤 구현했다. 편집 중 Shift+←·→ 글자 선택과 일반 모드의 기존 Shift+←·→ 경계 팝업은 유지한다.

- 소스/빌드: 최종 r7 동결 후보, exact **54/54 PASS**, 실패·누락·스킵 0.
- 시뮬레이터: iPad 가로와 iPhone 세로의 요청 단축키/터치 흐름 대조 **31항목 PASS**, 최종 UI runner 각각 1/1 PASS.
- 미확인: 물리 키보드, 편집에서 연 팝업의 Enter 확정 및 Esc 취소의 전체 입력 경로. Esc 합성 receipt 뒤 팝업이 남았으므로 취소 PASS가 아니다. 원인은 미확정이다.
- 전달 범위: 기존 승인에 따른 main 커밋·푸시. 실기기 설치, 버전 상승 및 TestFlight는 이번 작업에 포함하지 않는다.

## 원인과 수정

기존 편집 Shift+↑·↓는 문서 처음/끝 선택 확장에 연결돼 있었고, 일반 모드는 좌우에만 합치기 진입 경로가 있었다. 카탈로그와 raw 입력이 같은 방향 정책을 사용하도록 연결했다. 텍스트 입력 소유권을 확인한 후 현재 편집 세션의 자막을 우선하고, 기존 인접 자막 proposal/resolver를 재사용한다. 한글 조합과 초안을 반영하고 팝업만 열며, 확정 전 문구를 합치거나 행/프레임을 변경하지 않는다. 인접 자막이 없으면 처리하지 않는다.

실제 화면 검증에서 추가로 드러난 두 포커스 문제도 같은 소유자 안에서 수정했다. 첫 focus policy가 허용해도 실제 획득 함수의 두 번째 guard가 편집창을 foreign input으로 차단했다. 두 검사가 같은 규칙을 쓰게 했고, 기존 controller의 동기 `performTextViewFocusHandoff`로 넘겨 프로그램에 의한 resign을 사용자 키보드 닫기로 분류하지 않도록 했다. 취소와 확정 뒤에는 navigation suppression을 끝내 편집 포커스를 복원한다. 포커스가 넘어갈 때 누른 Shift 상태도 해제해 이후 Enter가 줄바꿈으로 바뀌지 않도록 했다.

새 저장 상태/형식·공개 엔진 API·FPS·원본 영상은 변경하지 않았다. 영어/한국어 도움말을 변경한 키 동작과 맞췄다. 이전 네 방향 Shift 선택용 DEBUG 진단은 새 계약을 검증하지 못하므로 `unavailable`을 반환하게 했으며, 구 계약을 PASS로 재사용하지 않는다.

## 확인한 동작

통제 fixture는 30fps/900프레임이다. 원래 두 문구 F0–330, F330–660 및 무음 F660–900을 사용했고 decoder는 비활성화했다.

| 검증 | 실제 증거 | 판정 |
| --- | --- | --- |
| 최종 빌드/집중 검사 | `source-freeze-r7.json`, `focused-r7-verdict.json`, `zero-execution-r7.json` | build/test exit0, exact54/54 |
| 첫 자막 Shift+↑ | iPad39571, iPhone39521 | 팝업 없음·3행/문구 유지 |
| 편집 Shift+↓ / Shift+↑ | iPad39571/39573, iPhone39521 | next/previous 대상 UUID·F0–660 일치 |
| 터치 취소 후 편집 | iPad39571, iPhone39522 | 동일 문구 보존·Y 입력 가능·Enter 종료 |
| 편집에서 합치기 버튼 확정 | iPad39572 | 문구 순서 보존·2행·편집 포커스 복귀·Enter 종료 |
| 일반 모드 이전 합치기 Enter 확정 | iPad39573, iPhone39523 | 2행 |
| 한 번 Undo | iPad39572/39573, iPhone39523 | 문구/3행/0·11·22·30초 원복 |
| 마지막 실자막 Shift+↓ | iPhone39522 | 뒤의 무음만 있는 조건에서 팝업 없음 |
| 전체 동작 대조 | `verify-runtime.py`, `runtime-verdict.json` | 31항목 PASS, 미확인 gate 별도 |
| 언어/문서 | `localization-check.txt`, `documentation-check.txt` | PASS |

F2는 해당 iOS 27 시뮬레이터에서 XCTest F3 합성 요청이 HID59로 전달되는 것을 확인했다(`f2-input-readback.json`). Enter는 `lineFeed` 합성과 실제 `hardware_return` 종료/merge 확인으로 검증했다. 단순 입력 합성 receipt를 동작 성공으로 쓰지 않는다.

정확 selector 검증기는 누락 selector negative control을 거부한다. runtime 검증기도 확인 전 행 감소, 팝업이 남은 tree, 취소되지 않은 Esc receipt를 성공으로 받아들이지 않는다. `runtime-source-events.json`은 두 최종 실행 로그의 merge 관련 원본 레코드만 발췌한 것이다. 큰 원본 로그·xcresult·중간 화면은 이 Reports 폴더에 보존한다.

## 실패 증거와 남은 제한

- r1 빌드의 private 등록 필드 접근은 소유권 조회 함수로 수정했다. r4 mounted 테스트는 scene 없는 UIWindow가 실제 foreign-input 탐색을 실행하지 못했던 setup 오류로, UIWindowScene에 연결해 고쳤다.
- r1 화면에서 팝업은 열렸으나 편집창이 입력을 잡았다. r2는 popup focus 획득 중 편집 모드가 종료됐다. 최종 후보는 편집 세션을 보존하고 터치 취소/확정 뒤 원래 입력창을 복원한다.
- r3에서 Esc 합성 뒤 팝업이 남았고 이어진 `typeText`가 `Neither element nor any descendant has keyboard focus`로 실패해 UI runner exit65였다. r5에서도 Esc 합성 후 잔존한 팝업을 확인했다. native mounted responder의 Enter/Esc command dispatch는 통과했지만 실제 Esc 취소와 동일한 증거는 아니다. 원인 구분 및 물리 키보드 gate를 `temp.md`에 남겼다.
- 39573의 첫 `no-next` tree에는 직전 팝업이 남아 있어 경계 검증에서 제외했다. 별도의 정상 상태인 iPhone39522에서 마지막 실자막 조건을 확인했다. r4의 hardware Delete 합성도 글자를 지우지 않았으며 이번 자막 합치기 검증으로 삭제 키 동작을 주장하지 않는다.
- 무음 자체, 잠금, 조합 입력, 다른 창/미등록 입력, 다른 modifier와 중복 팝업, Shift 해제의 분할 방지는 집중 검사 근거다. 실제 사용자 영상·오디오 또는 모든 물리 키보드 조합을 검사한 것은 아니다.

실기기 iPad/iPhone, 사용자 프로젝트와 기존 57/78개 대기열에 접근하거나 쓰지 않았다. 다른 pending 작업·소프트키보드 회전 gate를 보존했다. Git 원격 SHA 및 clean readback은 커밋 후 로컬 `delivery.json`에 기록한다.
