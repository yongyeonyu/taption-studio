# KEY011W393 · 소프트 키보드 자막 편집 위젯

## 반영 내용

- 소프트 키보드가 표시된 자막 편집 중에 백스페이스 → 커서 왼쪽 → 줄바꿈 → 커서 오른쪽 → 스페이스를 표시한다. iPad는 실제 메인 재생 위젯 프레임 바로 위에, iPhone 세로는 자막 입력창과 영상 상하 컨트롤을 피한 영상 내부에 배치한다. 각 버튼은 44pt이다.
- 기존 키보드 유지 버튼과 현재 UITextView 입력 소유자를 재사용한다. 같은 자막 ID·first responder·편집 가능 상태만 입력을 받고, 줄바꿈은 Return 분할/종료/하드웨어 연결 감지 없이 bounded soft break만 실행한다. 좌우는 한글·결합 문자·이모지 한 글자 단위다. 20줄 제한, 문서 잠금, 다른 자막 오입력 방지, native backspace의 시작 지점 병합을 유지한다.
- UI 상태와 배치는 새 EditorCanvasView+SoftwareKeyboardToolbar가, 텍스트 수정은 기존 EditorTextInputNavigationController/SubtitleMultilineUITextView가 소유한다. 프로젝트·FPS·프레임·저장 형식·엔진 API는 변경하지 않는다.
- iPhone 영상 위 배치에서 window-level 영상 제스처가 버튼 터치를 재생으로 가져가는 것을 실제로 발견했다(39323). VideoPlayerPanelView의 소유권 판정에 보이는 위젯 bounds만 제외하는 weak UIView 등록을 추가했다. 이동·숨김·dismantle에 따라 영역이 갱신되며, 다른 영상 영역의 입력을 유지한다.
- 영어·한국어 접근성 이름과 Help 키보드 안내를 언어 카탈로그에 반영했다. localization check와 diff check를 통과했다.

## 집중 검사

- 최종 r4 build/test exit0, exact19/19 PASS, 실패/누락/스킵0, zero-execution PASS. source-freeze-r4.json과 최종 소스 SHA-256이 일치한다.
- 처음/중간/끝과 선택 범위의 개행, 한글 IME 확정, 가족 이모지·결합 문자·국기 문자 이동, 선택 접기, 20줄 거부, locked/stale/unfocused 입력 거부, 병합 시 새 자막의 동기화 보존을 검사했다. soft break에서 Return delegate·편집 종료·하드웨어 활동 이벤트0이다.
- 영상 제외 영역은 등록·이동·숨김·window 분리·dismantle 및 영역 바깥을 검사했다. iPad/iPhone 배치, 컨트롤 순서, SF Symbols와 영어·한국어 이름을 확인했다.
- r1은 테스트 fixture의 MainActor 선언 누락으로 컴파일 실패했다. 이를 보완한 r2 exact17, iPhone 배치를 보완한 r3 exact18은 통과했으나 r3 실제 UI에서 영상 터치 충돌을 발견했다. 해당 UI를 PASS로 세지 않는다. 최종 판정은 r4의19개와 아래 실제 화면 증거다.
- 근거: selector-verdict-r4.json, zero-execution-verdict.json, source-freeze-r4.json. build/focused xcresult와 원본 로그는 같은 Reports 폴더에 보존한다.

## 실제 시뮬레이터 입력

- 최종 iPad r4 commands39341–39342: 다섯 버튼을 실제 탭했다. 마지막 글자 앞에서 왼쪽→개행은 ‘위치입니\n다’, 백스페이스로 원문 복구, 오른쪽→스페이스는 원문 뒤 공백 하나, 백스페이스로 다시 원문이다. 매 단계 편집·first responder·498pt 키보드 유지, 하드웨어 키보드 판정0, 자막3행 유지다. 위젯은 재생 위에 표시된다.
- 최종 iPhone17e r4 commands39331–39333: 동일한 중간 개행, ‘위치입니 다’의 공백, 복구, 오른쪽 이동 후 마지막 ‘다’ 삭제를 실제 모델 미리보기와 대조했다. 328pt 키보드·편집 포커스·3행을 유지한다. 위젯은 입력창과 영상 볼륨/전체화면 버튼을 가리지 않는다.
- 두 환경의 입력 trace에서 선택 자막 F0–330, 전체3행과 split draft 없음이 유지된다. iPhone의 위젯 바깥 영상 탭만 video_surface_playback_tapped1회를 발생시켰다. 위젯 버튼에서는 재생을 호출하지 않았다.
- UI runner exact RemoteControlUITests/testRemoteControlSession()은 최종 iPad1/1·iPhone1/1 PASS, 각 quit/종료0. 이 selector 결과와 실제 입력 결과는 별도다. runtime-verdict.json은 receipt·문구·포커스·자막 개수·프레임·영상 탭을 직접 assert한다.
- 앞선 iPad 세로 fresh entry(39308–39309)에서는 403pt 키보드와 위젯, 입력, 편집 종료 후 위젯 제거를 확인했다. r2 동작은 ipad-runtime-verdict.json에 별도 보존한다.
- 화면: commands/39342-ipad-final.jpg, commands/39332-phone-final.jpg. 통제 영상은 CUR011S383/fixture/caret.mp4와 caret.srt이며 decoder 비활성 lane이다. 실제 미디어 재생·실기기 PASS를 뜻하지 않는다.

## 남은 확인과 보존

- iPad 가로 편집 중 세로로 회전한 탐색 검사(39304–39306)에서 키보드가 보이는데 UIKit의 end-frame height0 통지와 1초 settle 뒤 layoutKeyboardHeight0이 관측됐다. 위젯도 숨었다. 새로 세로 편집 진입한 성공으로 회전 문제를 닫지 않는다. rotation-keyboard-evidence.json과 당시 화면을 보존하며, 공통 키보드 높이/회전 소유자의 후속 검증을 temp.md에 남긴다.
- iPhone fallback 레이아웃의 기존 재생 위젯 중앙 탭은 겹친 ruler/안내에 가려 초기 편집 진입을 하지 못했다. 8초 확대 후 노출된 연필 상단 좌표로 정상 진입했다. 새 위젯 검증과 iPhone 전체 기존 레이아웃 품질을 구분한다.
- 대표님이 사용하는 물리 iPad는 설치·재실행·UI 조작하지 않았다. 기기 컨테이너·사용자 프로젝트·57/78 큐에 쓰지 않았다. 이번 변경의 실기기 설치와 물리 터치 증거는 미완료다. 후보 버전 변경이나 TestFlight 배포를 추가하지 않았다.
- temp.md의 다른 작업과 기존 자료를 보존한다. main에는 이번 허용 경로와 작은 검증 결과만 함께 커밋하며, 원본 로그/xcresult/화면 및 사용자 첨부 자료는 Git에 일괄 추가하지 않는다.
