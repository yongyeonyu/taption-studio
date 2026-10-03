# Physical verification

## QUE002V285 · 실기기 보류 중 iPad 테마·큰 앱 글꼴 검증

- 범위: 대표님이 외출 중이므로 iPad 암호 인증/재시도를 보류하고 QUE001U259/U272/U275의 Mac에서 가능한 화면 검사를 진행했다. 앱 소스/설치된260은 변경하지 않았고 BatchCaptionQueueUITests.swift에 두 선택자와 공통 준비/실패 캡처만 보완했다. 입력은 기존 소유 시뮬레이터 QUE261 draft8개·8초 무음 영상/3개 자막이며 실제 원본 처리/재생 증거가 아니다.
- 실행 조건: 밝은 rose-paper/Special왼쪽/컨트롤아래, 어두운 blue/Special오른쪽/컨트롤위의 두 조합에 앱 textSizeStep4를 요청했다. 시스템 Dynamic Type를 조작한 검사가 아니다. final-effective-themes.json의 새 세션은 각각 rose-paper/prefers_light true,blue/prefers_light false로 요청한 테마와 일치하고 실제 캡처에서도 좌우·상하 위치와 밝기 차이를 확인했다.
- 실패/대조군: 첫 theme-large.xcresult는2/2였지만 rose-paper의 dark 요청이 light로 정규화돼 어두운 모드 통과 증거로 쓰지 않는다. blue로 바꾼 dark-corrected/dark-prepared/dark-scene-ready/dark-diagnostic은 각1개 실행/실패이며 시작 가로 방향 판정 전에 멈췄다. 같은 검사 절차의 light-control도1개 실패했다. 실패 캡처는 실제 앱 창이1024×1366 세로로 남는 것을 보였으며 단순 AX 조회 오류라고 확정하지 않는다. 별도 native launch에서 일시적인 시스템 Translation 창을 관측했지만 이것이 회전 실패 원인이라는 인과는 미확정이다. 다른 세션/실기기 작업을 보존한 채 소유 시뮬레이터만 shutdown/boot했고 앱·큐 데이터 초기화/삭제 없이 회전 전제가 복구됐다.
- 최종: after-reboot.xcresult에서 정확한 BatchCaptionQueueUITests/testQueueLightThemeLargeTextAndLeftToolsOnSimulator(),BatchCaptionQueueUITests/testQueueDarkThemeLargeTextAndRightToolsOnSimulator() total2/pass2/fail0/skip0/missing0·zero-execution gate PASS. 두 조합의 가로/세로에서 add/start/clear/stop을 실제 가로 스크롤로 완전히 표시한 뒤 접근 가능·43pt 이상·높이 차1pt 이내·패널 내 전체 프레임을 확인했다. 컨트롤 비겹침, 최소화 높이, 복원 높이1pt 이내, 큐 개수 유지/자동 실행 미발생도 통과했다. final-attachments에20개 스크린샷·상태/중앙 로그 첨부를 보존했다.
- 보존/제한: final-queue.json은 queue-before.json과 전체 레코드가 동일하며8개 draft 상태를 유지한다. source/selector/테마 로그·화면 경로·정확한 counts는 Reports/QUE002V285/verdict.json에 묶었다. 모든 테마·교차 위치 전체 조합·컨트롤 배율·OS Dynamic Type·실제 터치/자막 인식·메모리/발열/성능은 OPEN이다. 이번 scoped 검증만 temp.md에서 제거하고 기존 실기기·iPhone 보류 항목은 유지한다.

## IPD002V284 · 실제 iPad XCUITest 초기화 전제

- 후보/기기: clean main8b7365f21bee18665e9b3ebaf3dfd8dccf345d93,00.02.56(260). 실제 iPad Pro12.9 6세대/iPadOS27.0.1(24A446), 동적 조회한 CoreDevice4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E의 무선 connected·DDI true를 확인했다. iPhone은 사용자 요청으로 보류한다.
- 버전 검사: candidate-version 첫 시도는 커버리지 설정 차이로 준비 중 중단했다. r2의 target/suite 누락 선택자는0개 실행으로 PASS가 아니다. 후보 커밋 설명과 candidate-source.json에1/1을 먼저 적은 오류를 확인해 기록을 정정했다. r3은 정확한 TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()를 실행했고 동일 xcresult에서 total1/pass1/fail0/skip0·정확한 nodeIdentifier 및 zero-execution gate PASS를 확인했다. r2를 성공 증거로 재사용하지 않는다.
- 빌드/설치: canonical build_xcode27_device.sh와 owner-aware lock·Swift5/Lifetimes/disable-sandbox/bare-slash-regex/index NO로 앱 빌드 exit0. built-identity.json의 bundle/version/build/전체 provenance SHA가 일치한다. install.json/launch.json은 성공했고 apps-installed.json에서 실제 com.taption.studio의00.02.56/260을 읽었다. 빌드 SHA는 설치본 화면 SHA readback과 구분한다.
- XCUITest 준비: canonical connected-iPad planner의 실제 기기/host preflight로 계획했다. 별도 잠금 아래 TaptionPhysicalUITests build-for-testing exit0. physical-target-proof.json의 실제 UITargetAppPath는 Taption.app/com.taption.studio/260/동일 SHA이며 테스트 호스트 앱과 구분한다.
- 실행 결과: physical-ui.xcresult의 total1/pass0/fail1은 ‘The test runner failed to initialize for UI testing. (Underlying Error: Timed out while enabling automation mode.)’ 시스템 실패다. 정확한 RemoteControlUITests/testRemoteControlSession() 노드는 없고 메뉴·회전·카드 조작은0개 실행/미검증이다. 제품 테스트1개 실패나 앱 크래시로 해석하지 않는다. physical-ui.exit65와 summary/tests를 함께 보존했다.
- 원인 구분: Mac Developer Tools enabled·Automation Mode disabled/auth bypass on demand로 host preflight warning/실행 허용이었다. 복구 wrapper는 sudo 암호가 없어 실행되지 않았다. 이후 실제 기기 screenshot(after-automation-timeout.png)에 ‘XCTest 앱을 사용하려면 iPad 암호 입력 / Enable UI Automation’ 인증 창을 확인했다. 대표님의 직접 암호 입력이 필요하며 새로운 전제 확인 전 같은 러너를 반복 실행하지 않는다.
- 보존/OPEN: queue-after-install.json에서 기존 job의 active0·archived15, 보관 결과 레코드와 동결 설정이 queue-before.json과 동일하다(preservation.json). 이전 실패5개는 현재 목록에 없으며 복원/새 큐 실행·원본/완료 결과 삭제를 하지 않았다. 전체 설치 SHA 화면 readback·실제 메뉴/회전/독립 스크롤·원본 LRF 처리·외부 출력/원본 바이트 해시·청취/메모리/발열/성능은 OPEN이다. 증거는 ios/Reports/IPD002V284/에 보존한다.

## SEQ001V278 · iPhone 보류 후 iPad 회전·반복 복원 추가 검증

- 범위 변경: 대표님이 iPhone을 건너뛰도록 요청했다. UIX001V279 및 다른 iPhone 전용 기준은 보류/OPEN으로 보존하며 삭제·통과 처리하지 않는다. 기존 미커밋 앱/테스트 변경을 보존한 채 다음 iPad 시뮬레이터 게이트만 실행했다. 제품 소스 추가 변경·기기 파일 서비스·배포는 수행하지 않았다.
- 테스트 보완: 마지막 회전이 세로→세로였던 시나리오를 iPad에서 가로→세로→가로로 바꿨다. 처음 실행은 큐 AX frame maxY980.5와 File minY980의 0.5pt 겹침에서 실패했다. 공통 popup chrome의 1pt centered stroke가 바깥 0.5pt를 포함하는 것을 소스/AX와 대조했고, 본문 겹침은 계속 거부하면서 매 화면 File 실제 탭→메뉴 열기→취소로 접근성을 확인하도록 보완했다. 두 번째 실행은 세로의 좁은 외부/내부 가로 스크롤을 움직이기 전에 clear 전체 사각형을 요구해 실패했다. 실제 action/header viewport 안에서만 드래그해 모든 버튼을 완전히 보이게 한 뒤 접근성을 검사하며, 클리핑된 버튼을 직접 누르거나 offset을 주입하지 않는다. 앞선 실패는 그 지점에서 종료돼 이후 회전/복원의 증거가 아니다.
- 최종 실행: ios/Reports/SEQ001V278/ipad-rotation-next-r3.xcresult의 정확한 BatchCaptionQueueUITests/testQueueLayoutSurvivesRotationAndRepeatedCollapseOnSimulator() 1/1 PASS, failed/skipped/missing 0·repository zero-execution gate PASS. iPad Pro 12.9 시뮬레이터/iOS26.5, 기존 소유 QUE261 draft8개와 8초 무음 영상/3개 SRT, 플레이어 비활성화 레이아웃 입력이다. 세 화면에서 각각 두 번 최소화/복원(총6회), 큐 개수 유지·화면 내 배치·transport 비겹침·File 메뉴 실제 동작·action/toggle 완전 표시를 확인했다. 복원된 확장 위치/크기는 직전 값과1pt 이내, 같은 화면의 최소화 높이는 일정했다.
- 증거/제한: ipad-rotation-next-source.json은 첫 실행의 동결 소스, ipad-rotation-next-verdict.json은 최종 소스 해시/정확한 selector/9개 화면 및 상태 기록을 연결한다. 각 시도의 log/xcresult/summary/tests·자동 녹화를 보존했다. 소유 build lock/Swift5/Lifetimes/disable-sandbox/bare-slash-regex/index NO 유지. 실기기·원본 LRF 실패5개 재시도·독립 자막 스크롤·다른 테마/큰 글꼴·Special 좌우·transport 이동/배율·메모리/발열/성능은 OPEN이며 이번 결과로 닫지 않는다. iPhone은 미실행/보류다.

## UIX001V280 · 영상 위 불러오기 메뉴의 바깥 탭 입력 소유권

- 범위/원인: clean main ea0f63cb715acef3e61a57d78b608d70079f74d7에서 시작했다. iPad는 tunnel disconnected·DDI unavailable라 기존 실패 5개 재시도를 재시작하지 않았다. 영상의 UIWindow 탭 인식기는 화면 좌표로 입력을 먼저 소유하며, ContentView는 불러오기 메뉴가 열려도 기존 isAppModalInputBlocked에 Help 상태만 전달했다. 영상 탭이 메뉴 backdrop보다 우선되는 문제를 현재 앱 소스에서 재현했다.
- 최소 수정: ContentView.swift의 기존 앱 모달 입력 차단에 일반 파일/큐 소스 메뉴 상태를 함께 전달한다. 영상 인식기·다중 손가락 실행 취소는 기존 경로로 잠시 차단하고 메뉴가 닫히면 복원한다. 공통 제스처 구현/프로젝트/큐 처리 엔진은 변경하지 않았다. BatchCaptionQueueUITests.swift에는 해당 입력 경로만 검증하는 새 검사와 선택 진단/실제 플레이어 옵션을 추가했다.
- 수정 전: baseline.xcresult 1개 실행/실패는 AX 조회가 느려 준비 단계 프레임 안정화 8초 대기가 만료된 러너 문제다. 메뉴 탭에 도달하지 않아 제품 실패로 세지 않는다. 준비 조건을 실제 isHittable로 바꾼 baseline-r2.xcresult에서는 정확한 testImportMenuOutsideTapOwnsVideoSubtitleAndTimelineOnSimulator() 1/1이 영상 바깥 탭 후 메뉴가 남는 제품 실패를 재현했다. 입력 전/후 화면과 트리·자동 녹화를 보존했다.
- 수정 후: fixed.xcresult는 정확한 BatchCaptionQueueUITests/testFileAndQueueImportMenusStayBottomLeadingAndCancelOnSimulator(), BatchCaptionQueueUITests/testImportMenuOutsideTapOwnsVideoSubtitleAndTimelineOnSimulator() 2/2 PASS, failed/skipped/missing 0. 일반 파일 메뉴의 하단 배치·큐 소스 전환·취소와 두 메뉴의 영상/자막 영역/빈 타임라인 6개 바깥 탭을 확인했다. 이 실행의 플레이어 비활성화 입력을 실제 영상 재생 증거로 사용하지 않는다.
- 보강: real-player.xcresult는 위 새 selector 정확히 1/1 PASS, failed/skipped/missing 0. 실제 8초/30fps 무음 영상 플레이어와 3개 SRT, 기존 소유 QUE261 대기 영상 8개를 사용했다. 영상 좌표가 실제 stage AX frame 안에 있음을 확인하고, 자막은 고정 빈 좌표 대신 실제 두 번째 행의 중앙 좌표를 눌렀다. 두 메뉴 × 영상/자막 행/빈 타임라인에서 메뉴가 닫히고 선택 index·재생 버튼 label·큐 개수가 유지됐다. 메뉴 종료 후 같은 영상 좌표 탭으로 재생이 시작돼 화면 00:01/F38 및 Pause 아이콘을 관측했고 transport 버튼으로 정지했다. 입력 차단이 영구히 남는 경우를 구별하는 대조군이다.
- 증거: ios/Reports/UIX001V280/verdict.json의 정확한 selector readback과 소스 SHA256, 각 xcresult/summary/tests/log, before/after 화면·AX 트리·녹화, normal-video-playback.png. repository zero-execution gate도 fixed 2·real-player 1로 PASS. 소유 build lock 및 Swift 5/Lifetimes/disable-sandbox/bare-slash-regex/index NO 유지. diff 공백/허용 경로 확인 완료.
- 판정/제한: UIX001V280의 iPad 가로 시뮬레이터 범위만 완료해 temp.md에서 제거했다. 실제 iPad 입력·장시간 LRF·실패 5개 재시도·재연결 후 전체 SHA·메모리/발열/성능은 기존 OPEN으로 유지한다. 새 앱 소스는 로컬 미배포 변경이며 버전 문자열 259를 기존 설치본의 동일 소스 증거로 쓰지 않는다. iPhone footer UIX001V279는 이후 대표님 요청으로 보류했다.

## GIT002P283 · main 커밋·푸시

- 대표님 요청 시 시작 상태는 tracked/untracked clean, main의 로컬 3커밋(f07aa345c/708ad8f0f/4d3030f34)이 원격보다 앞서 있었다. 원격 fetch 뒤 behind 0·ahead 3, fast-forward 가능을 확인했다. TEMP trace 0건, 추가 앱 소스 변경 없음.
- 실제 GitHub main 메타데이터 protected=false, Actions workflows 0개. 일반 `git push origin main` exit 0, 원격을 6c293d6b3에서 4d3030f34701585927352d9f3d3a8458e4d9b2e8로 갱신했고 ls-remote SHA가 일치했다. 해당 SHA의 check-runs/statuses는 각각 0개이며 aggregate pending은 검사 실행/PASS 증거가 아니다. force/보호 우회·브랜치/원본/보관 산출물 삭제 없음.
- 이 검증 기록도 별도 문서 커밋으로 전달하며 최종 원격 HEAD/clean readback은 ios/Reports/GIT002P283/에 보존한다. 앱 후보 소스 708ad8f0f·259 설치와 기존 실기기 재시도/전체 SHA·외부 저장·청취 OPEN은 유지한다. TestFlight 업로드는 이번 요청 범위에 포함하지 않았다.

## IPD001V281 · 재연결 iPad 설치·기존 20개 큐 재검증 (258 실행 종료)

- 기기: 목록/상세에서 선택한 iPad Pro 12.9, UDID 00008112-000964980E45401E, iPadOS 27.0, 무선 localNetwork·paired·개발자 모드·잠금 해제를 확인했다. 실제 설치본은 00.02.51 (255)이었으며 이전 회사 iPad 제외의 전제는 이번 재연결 요청으로 바뀌었다.
- 후보: SEQ001V278의 검증된 UI 소스를 동결해 00.02.54 (258)을 준비했다. 기존 main 커밋 승인으로 `f07aa345cda7cb06b33230d2904017b4dc9c31c2`에 고정했고 build 직전 tracked clean이었다. push/새 TestFlight 업로드는 하지 않았다. 4개 버전 소유자·활성 노트/문서/공백 검사 PASS, `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 정확히 1/1 PASS(missing 0). 근거 ios/Reports/IPD001V281/candidate-source.json, candidate-version.xcresult, version-summary/tests.json.
- 설치: canonical Xcode 27 device wrapper·소유 lock·Swift 5/Lifetimes/disable-sandbox/bare-slash-regex/index NO 빌드 exit 0, deep/strict 서명 검사 PASS, install/launch exit 0. 기기 앱 목록 및 실제 도움말 화면에서 00.02.54 (258)와 전체 SHA를 읽어 빌드 provenance와 일치시켰다. 버전/SHA는 호스트 파일명에서 추정하지 않았다. 근거 built-app-readback.json, install/launch.json, device-apps-after.json, help-readback-response.json, installed-version-tree.txt/jpg.
- 보존: 현재 job 36786413-E6D0-4424-BE3D-C1B95DF4165C의 원본 20개/112.11분, large_multilingual 동결 설정을 확인했다. 설치 직전 상태 failed 9·paused 1·ready 10이며 설치 직후 JSON은 동일하다. 원본 파일 자체의 해시 검증과 외부 목적지 바이트 readback은 별도 OPEN이다.
- 실제 화면: 가로에서 큐 확장 (-0,666,456,314) ↔ 최소화 (-0,666,456,54)를 두 번 반복해 원위치 복원/위치 누적 없음, transport AX (458,663,450,64)와 비겹침 및 큐 20개 유지 확인. transport AX에는 외부 여백이 포함되므로 chrome 높이와 혼동하지 않는다. 파일/큐 사진·파일·폴더 소스 메뉴는 x16 하단에 배치되고 취소 후 사라졌다. 실제 가져오기 완료·영상 영역 바깥 닫기·회전/모든 테마/독립 자막 스크롤은 이 화면으로 닫지 않는다.
- 실제 처리: 실패 항목 다시 시도의 UI 탭 → 활성 Pause/‘분석 중’ 전환과 job.running을 함께 확인했다. 앱 세션 25614D56-B9C2-4989-9FCA-7C32C71D939B의 recognition_preflight가 검증한 두 설치 모델, 요청 large_multilingual, startRecognition을 게시했고 실제 Whisper 준비/인식 lane으로 진입했다. runtime_status=not_run인 preflight 자체를 완료로 계산하지 않는다. 첫 관찰 completed 3·noSpeech 1·신규 실패 0. Pause → ‘일시 정지됨’/활성 Resume → 실제 Resume 탭/활성 Pause 전환을 확인했고 동결 설정이 같았다. Pause 직전 원래 비실패 11개는 JSON 비교로 변경 없음을 확인했다. 그 뒤 Resume는 전체 큐의 남은 항목을 이어가므로 ‘실패 항목만 9개 완료’ 결과와 혼동하지 않는다.
- 자동화: 전체 단위 타깃이 함께 컴파일된 physical-ui.xcresult는 자기 준비 실행 SIGINT 중단(exit 75), 실제 화면 테스트 0건/PASS 아님이다. 변경 없는 253 UI 명령 러너와 실제 258 앱은 구분한다. 최종 physical-ui-reused.xcresult에서 정확한 `RemoteControlUITests/testRemoteControlSession()` 1개 matched/Failed(signal kill); 추가 System Failure 1개는 재시작 러너 52355의 automation mode 초기화 timeout이다. aggregate total 2·passed 0·failed 2·skipped 0은 두 제품 테스트 실패가 아니다. 테스트 session 70833 exit 65, 드라이버 50414 exit 1(정확한 UI 명령 timeout), 자체 build lock 없음. Pause/quit 복구 시도는 성공 확인이 없어 앱 중지로 판정하지 않는다. 근거 physical-summary/tests.json, physical-ui-reused-exit.json, driver-error.json, preservation-error.json, observation-after-runner-failure.json.
- 최신 실제 상태: 23:21 devicectl 화면에 활성 ‘일시정지’와 13/20, 23:25 직접 queue JSON 재수집에 running·completed 9·noSpeech 2·failed 4·analyzing 1·ready 4가 있었다. 원본 20개 ID/이름·동결 설정·Resume 전 완료 4개의 전체 JSON 일치. 설치한 앱 PID 52082가 살아 있고, 접근 가능한 Jetsam 목록은 0개다. 러너 kill의 원인이 메모리라는 증거 및 앱 크래시 증거는 없다. 앱은 러너 없이 계속 처리 중이며 새 UI 테스트/빌드를 시작하지 않았다. 근거 after-error-screen.png, queue-after-error-2325.json, processes-after-error.json, jetsam-index.json.
- 제품 실패 QUE001F282: 0079·0083·0086·0088의 VAD native_proof_capture에서 Taption.BatchCaptionQueueCheckpoint/code 1이 발생했다. 실제 경로는 waveform-source-peaks-*.tpwpeak.tmp-UUID, *.manifest.json.backup-UUID, source-subtitle-structure.json.tmp-UUID다. 파형 이름은 현재 제외 판별에 해당하지만 errorHandler는 무조건 실패로 변환하므로 metadata prefetch 경합은 가설로 남긴다. 자막 구조 임시파일은 AISSProjectSourceSubtitleStructureMarker가 원자적 교체 후 없애는 파일이고 현재 파형 전용 제외 대상에 없다. 소스는 동결을 유지했으며 아직 수정/재시험 PASS가 아니다. 앞선 AVFoundation -11828/-12847 chunk 실패는 0078 완료 전에 있었으므로 체크포인트와 같은 원인이나 전체 음성 커버리지 PASS로 계산하지 않는다.
- 로그 전제: app-after-error-current.jsonl 등의 0바이트는 네트워크 socket closed 전송 실패이며 오류 부재 증거가 아니다. 90초 전송 예산으로 app-progress-2323.jsonl(7,798,586바이트)을 받아 0083/0086/0088 실제 실패 이벤트를 보존했다. 최신 로그에 없는 0079 이벤트는 앞선 app-error.jsonl.events.json에서 유지한다.
- 남은 상태: 자동 관찰 20은 기존 승인에 따라 읽기 전용·직렬 관찰로 전환했고 활성 인덱스의 종료된 핸들을 갱신했다. 전체 20개 최종 상태, retained SRT/MOV 해시·길이/FPS/decoded alpha·외부 Files/Photos 바이트·원본 해시·0085 언어 청취·재열기·백그라운드 만료·메모리/발열·240Hz/120Hz는 OPEN이다. 실제 종료/결과 기록 뒤 자동 관찰을 중지한다. 커밋·푸시·새 TestFlight 업로드는 이번 heartbeat에서 수행하지 않았다.
- 최종 258 실행: queue-final-258.json의 completed는 처리 종료 상태이며 전체 PASS가 아니다. 실제 항목은 completed 13·noSpeech 2·failed 5(0079/0083/0086/0088/0093)이고, 최종 화면은 20/20·실패 항목이 있는 상태로 완료를 표시했다. 동결 설정·원본 ID/이름·Resume 전 완료 4개의 전체 JSON 일치. 0093 실패도 파형 tmp의 VAD native_proof_capture다. 근거 queue-terminal-screen.png, app-final-258.failures.json, verdict-258.json.
- 실제 내부 출력: collect_retained_outputs.py가 직렬 읽기 전용으로 받은 SRT 15/MOV 13 전부 앱 retained proof의 크기·SHA 일치. 무음 2건은 빈 SRT·MOV 없음. 13 MOV의 원본 대비 길이 오차 1프레임 이내, VFR 프레임 수·SRT 시작/종료 경계 ↔ ffprobe 프레임 PTS 일치. Apple 디코더의 첫 6개 sparse frame마다 alpha를 세어 13/13 투명 배경과 nonzero 자막 픽셀을 확인했고, 불투명 대조군은 투명도 검사를 통과하지 않았다. 길이 +5초 대조군도 실패했다. 평균/nominal FPS는 sparse VFR이라 CFR 원본 프레임 수나 FPS로 단정하지 않는다. 전체 프레임 alpha·실제 원본 말소리 정확도·외부 목적지 바이트/원본 해시는 이 내부 출력 증거로 닫지 않는다. 근거 retained-output-readbacks.json, retained-final-decoded-alpha.json, alpha-opaque-control.json.
- QUE001F282 구현 진입: 대표님의 ‘계속 해’에 따라 258 실행 종료 뒤 두 소유자만 최소 수정했다. 실제 정책 소스를 모델/storage shim과 함께 host에서 실행한 capture-probe-before.json은 tmp/backup 3개 혼입으로 FAIL, after.json은 제외·영속 파일 포함·손상 거부로 PASS다. writer의 appendingPathExtension으로 만든 assets URL은 끝 슬래시가 없고 enumerated child parent는 있어 URL ==가 false/path ==가 true다. 경합 제거 실험은 prefetch 35,014회/없음 30,376회에서 errorHandler 0건이므로 prefetch 가설을 확정하지 않는다. host shim은 앱 integration/실기기 수정 통과 증거가 아니다. BatchCaptionQueueStoreTests의 27개 selector 검사는 checkpoint-fix.xcresult에서 실행 중이다.
- 258 관찰 종료: 실제 실행·최종 출력 기록을 마쳐 기존 자동 관찰 20을 PAUSED로 변경했다. 최종 실패의 구현/새 후보 재시도와 외부 저장·원본·0085 청취·재열기·백그라운드·메모리/발열·240Hz/120Hz는 OPEN이다. 설치된 258에는 이 미커밋 수정이 없으며 새 버전 없이 같은 258로 재설치하지 않는다.
- QUE001F282 단위 최종: checkpoint-fix.xcresult aggregate 27/27 PASS, failed 0·skipped 0, checkpoint-selector-readback.json의 요청 27개 전부 matched/PASS·missing 0. 실제 앱 타깃 실행이며 host shim과 구분한다. 두 구현/검사 소유자만 수정했고 원본/기존 완료 및 필수 project/manifest·영속 손상/경로 검사를 유지한다. 새 후보 00.02.55 (259)의 버전 4개 소유자·활성 노트/문서/공백 정적 검증 PASS; 앱 소스는 frozen-259-source.json으로 동결했고 named 버전 검사와 실기기 build/install/readback/retry는 각각 별도 기록한다.
- 259 후보·전달: named `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 1/1 정확히 matched/PASS. 기존 main 커밋 승인으로 `708ad8f0faafea671badc39dde37615972a01cf7`에 고정해 build 직전 tracked clean, canonical Xcode 27/Swift 5/full flags/index NO 빌드 exit 0·deep/strict 서명 PASS. 실제 install/launch exit 0, device-apps-259.json의 com.taption.studio는 00.02.55 (259); built provenance SHA는 해당 후보와 같다. built SHA를 설치본 Help SHA 확인으로 대체하지 않는다.
- 259 재시도 선행 실패: 설치 직후 queue JSON 읽기가 CoreDevice 4016(usage assertion requirements unavailable)으로 실패했고 실제 devices 목록도 iPad unavailable다. 제품 체크포인트 실패나 원본 소실로 분류하지 않는다. Help 전체 SHA·설치 후 15개 완료/동결 설정 readback·5개 실패 재시도는 아직 미실행이다. 새 UI 러너/동일 실패 빌드를 시작하지 않았고 기기 재연결을 요청했다. 근거 delivery-259-readback.json, retry-259/queue-after-install.log, device-connectivity-after-install.json; 이번 후보에 대해 push/새 TestFlight 업로드는 수행하지 않았다.
- 연결 최종 재확인: 목록 메타데이터의 OS는 27.0.1/24A446(이전 관측 27.0/24A437), tunnel disconnected·ddiServicesAvailable false다. 연결이 없는 목록 메타데이터이므로 새 OS의 실제 실행/재시도 증거나 단절 원인 확정으로 쓰지 않는다. 기기 재연결/잠금 해제 확인을 기다리며 동일 queue copy나 UI 러너를 반복 실행하지 않는다. 근거 device-prerequisite-259.json.

## SEQ001V278 · 남은 목록 정리·시뮬레이터 화면 추가 검증

- 범위: temp.md의 이전 후보/미배포 문구 정리, 큐 회전·반복 최소화와 파일/큐 불러오기 메뉴의 배치·취소 검증. 검증 중 발견한 iPhone 큐 표시와 작은 화면 메뉴 잘림을 ContentView.swift에서 최소 수정했다. 이번 로컬 소스는 기존 TestFlight 257 이후의 미커밋·미배포 변경이며 버전 표기 257을 배포 증거로 사용하지 않는다. 요청과 정확한 selector는 ios/Reports/SEQ001V278/request.json.
- 목록 정리: QUE001F276/U275/FOP001U274/R265/L262/QUE930F258/U260/U259의 완료 구현/배포를 최신 REV001R277 증거로 대체하고 필요한 OPEN 기준과 기존 ID를 보존했다. 옛 성능 기록의 ‘미커밋’을 당시 기록으로 구분했다. 기본 UI·이미 통과한 단위 검사를 반복하지 않았다.
- 첫 화면 실행 r1: 요청 2개가 실행됐으나 측정 하네스 2건 실패. 메뉴의 isModal 접근성 컨테이너를 카드로 읽어 1366pt 전체 화면을 300pt 카드와 비교했고, 최소화 높이 54.5pt를 바깥 reposition 여백이 포함된 transport 접근성 높이 63.5pt와 비교했다. source의 transportOuterPadding 5pt/edge 및 실제 화면 녹화와 대조해 실제 메뉴 controls/visible chrome을 측정하도록 수정했다. 이 실행을 제품 PASS나 제품 결함으로 판정하지 않는다. 근거 ipad-ui-r1.xcresult/log, r1-attachments 및 r1-file-menu-final.png.
- 원본 전제 조건: Mac Downloads/Movies 깊이 2까지 LRF/LRV를 찾지 못했다. 컴퓨터 전체 부재 주장은 아니며 원본 경로를 대표님께 요청했다. local-source-availability.json 참고. 회사 iPad 설치/실행과 실제 20개 STT·출력·자동 언어·열/메모리·백그라운드 복구는 OPEN이다.
- 후속 r2: 메뉴 전환/취소까지 확인됐으나 바깥 터치 닫기는 실패했고, iPad 회전 요청은 실제 세로 viewport로 전환되지 않았다. r2 로그·녹화를 보존하며 회전 환경/메뉴 입력 문제를 분리한다. 전용 iPhone r3에서는 draft 8개가 디스크에 복원돼도 편집기의 큐 패널이 없었다. 따라서 원본/모델 문제와 구분되는 화면 경로 결함을 확인했다.
- 최소 수정: ContentView.swift의 iPhone 큐를 root에서 단일 표시하고, 기존 배치 소유자로 실제 transport 프레임을 제외한다. 첫 safeAreaInset 방식 r4는 큐/transport 겹침을 재현해 철회했다. 메뉴 backdrop은 공통 EditorTapDismissOverlay로 변경했다. UIKit 접근성 여백·phone safe area는 검사에서 구분한다. XCTest 모드가 저장 UI 설정을 무시하는 기존 계약을 확인해 테스트는 기존 AISS_FORCE_EDITOR_INTERFACE_SETTINGS_JSON으로 rose-paper/좌측 Special/하단 transport/글꼴 step 4를 요청한다. 요청 설정과 실제 적용은 따로 확인하며, 이 소스는 257 배포 이후의 미배포 로컬 수정이다.
- 최종 범위: iPhone 큐는 footer 44pt를 예약하고 transport를 제외하는 root 영역에 단일 배치한다. 메뉴는 화면 높이 안의 scroll viewport로 모든 선택/취소에 접근할 수 있다. r5는 테스트 본문 종료 뒤 결과 수집이 멈춰 자기 xcodebuild만 sample/INT/TERM으로 종료했다(불완전 xcresult, PASS 아님). r8의 존재하지 않는 SwiftUI accessibilityFrame 호출은 컴파일 실패로 제거했으며 실행 0건이다. r9의 큐 UI 1/1 PASS, r10의 iPhone 메뉴 UI 1/1 PASS, r12의 iPad 가로 메뉴 UI 1/1 PASS를 각각 정확한 selector와 같은 로컬 앱 소스로 대조한다. r9 전체 2개 중 메뉴 1개 실패는 최종 r10으로 대체하며 aggregate를 통과로 표현하지 않는다.
- 실제 화면 범위: 합성 8개 draft와 무음 짧은 편집기 입력. iPhone 가로→세로/세로 재확인, 6회 최소화·복원, 큐 개수 유지·현재 transport/File 비겹침·action 접근, rose-paper/한국어/큰 글꼴 요청 화면을 확인했다. iPhone 가로/세로와 iPad 가로에서 파일→큐 소스 전환·Photos/Files/폴더 메뉴 접근·취소와 지정한 빈 영역 터치 닫기를 확인했다. 실제 시스템 Photos/Files 선택 완료·STT·출력·재시도/복구·원본·기기 성능 증거가 아니다. collapsed chrome 높이와 확대 AX hit 영역을 동일시하지 않으며 모든 테마/배율 일치도 주장하지 않는다.
- 남은 입력 문제: iPhone File AX y836~880pt/화면874pt에서 중앙 탭은 실패하고 보이는 위쪽 20% 지점은 통과했다(UIX001V279). iPad 영상 영역(85%,20%)의 바깥 터치 닫기는 실패했고, 빈 타임라인(55%,50%)은 통과했다(UIX001V280). 이 두 실패와 iPad 회전 환경은 OPEN으로 보존하며 다른 영역의 PASS로 닫지 않는다.
- 도움말 조사: 한국어/영어 Slides 각 28개와 28개 서로 다른 첫 프레임, legacy root capture provenance를 확인했다. 이것은 28개 실제 동작 실행의 증거가 아니다. HelpTutorialSampleMedia의 6문장/640×360/30fps 예제 생성·캐시와 튜토리얼 연결은 이미 구현돼 있어 ‘예제 없음’ 문구를 정정했다. 실제 캡처/설명·기기 재생은 OPEN이며 범위 인터뷰 답변은 아직 없다. 근거 help-current-provenance.json, help-slides-audit.json.
- 최종 readback: final-selector-readback.json에서 요청한 기기/selector 조합 3개를 matched/PASS로 대조했고 missing 0이다. r11의 영상 영역 실패와 r9 전체 실패는 원본 xcresult·summary/tests에 보존한다. final-source-frozen.json/source.patch는 수정 허용 경로 5개와 미배포 소스를 식별한다. 문서·공백 검사 통과, 소유 build lock 해제 확인. 커밋·푸시·새 후보·업로드·실기기 설치는 이번 후속 검증에서 수행하지 않았다.

## REV001R277 · 다방면 리뷰·상위 3개 리팩토링·배포

- 변경 소유자: `BatchCaptionQueueWorkerConfiguration`(동결 설정/검증 모델 전달·취소 가능한 복원 게시 대기), `BatchCaptionQueueProjectProofs`(필수 파일/열거 실패/경로 검증 및 손상 체크포인트의 출력 재사용 차단), `BatchCaptionQueuePanelLayout`(독립 배치·비정상/중복/화면 밖 좌표 처리). ContentViewModel에 큐 상태 소유자를 추가하지 않았다.
- 코너케이스: 모델 미설치·동결 선택·편집기 검증 태스크 보존, 필수 manifest 누락/변조/외부 symlink, 미완료 단계/손상 체크포인트와 유효 출력, 결과 무효화 시 예약 이름/Photos receipt/기존 바이트 보존, 양쪽 컨트롤/중복 장애물/비정상 좌표/좁은 화면/위치 누적 방지. 기존 큐 순차 처리·늦은 콜백·삭제·실패 복구·파일 수집·언어/스크롤 검사도 대조했다.
- 첫 실행: 로그상 102개 중 101 통과·LRF 파일명 대소문자 충돌 1 실패. Xcode 커버리지 수집 종료가 멈춰 자기 실행만 SIGINT/TERM으로 종료했다. xcresult 미완성이라 이 실행은 최종 PASS 증거가 아니다. 입력의 stem을 구분하고 커버리지 수집을 끈 r2에서는 정확한 106개 selector가 모두 있었고 105 통과·1 실패였다. 실패는 업그레이드된 체크포인트 NSError를 이전 enum으로 단정한 테스트 계약이다.
- 최종 단위 검사: 손상 복구 대조군 2건과 진단의 domain/실제 경로/underlying 오류를 반영한 r3 29/29 통과. r2의 변경 없는 소유자와 r3를 합친 최종 요청 108개 전부 matched/PASS, missing 0·실패 0. 파라미터형 `(fails:)`를 포함한 정확한 selector는 `ios/Reports/REV001R277/final-unit-selector-readback.json`; 각 xcresult·로그·소스 해시도 같은 폴더에 있다.
- 실제 시뮬레이터 UI: `BatchCaptionQueueUITests/testQueueToolbarAndIndependentCardListLayoutOnSimulator()` 1/1 PASS, 버튼 높이·정렬·적응 폭·컨트롤 non-overlap·실제 카드 스크롤·큐 상태 보존·최소화/복원을 확인했다. 전용 QUE261 짧은 입력이며 원본 오즈모 20개 시험이 아니다. 콘솔의 기존 Translation 확장/appearance 경고를 보존했고 무경고 판정은 하지 않는다.
- 정적 검사: 버전 00.02.52 (256), 4개 버전 소유자·활성 릴리스 노트 일치; 문서·지역화·diff whitespace 통과. 2,479개 후보 파일 해시를 동결했다. GitHub main metadata protected=false; 상세 규칙은 계정 플랜 HTTP 403, Actions 워크플로/최근 실행 없음. CI PASS로 계산하지 않는다.
- 준비 후보 256 버전 named test 1/1 PASS, 아직 archive/upload하지 않았다. 새 배치 파일의 EOF 공백 경고를 최종 스테이징에서 정리한 뒤 00.02.53 (257)으로 최종 후보를 다시 동결했다. 최종 후보 257 버전 named test 1/1 PASS, 동결 파일 해시 일치. 소스 main 커밋 `7f26abc33a5eaeed8bb97d178b3a3eea8e2b056b` 및 origin main push 성공. 서명 archive/export/upload exit 0, archive/IPA 버전·SHA 일치와 deep/strict 서명 검사 통과. ASC 빌드 `22c786df-b0f0-4833-a628-ccd4f0d32fd0` VALID/IN_BETA_TESTING, Internal 그룹의 257 포함·기존 테스터 1명의 그룹/앱 접근·한국어/영어 beta 안내 readback 확인. 증거 `ios/Reports/REV001R277/delivery-257-readback.json`. 2,479개 후보 해시가 전달 완료까지 같았다. 조용한 archive의 exit-code-zero 컴파일 진단은 보존하며 무경고로 주장하지 않는다. 회사 iPad 설치 및 브라우저 테스터 화면 확인은 수행하지 않았다. `.kiro/`는 보존하며 스테이징하지 않고 로컬 exclude에만 추가했다. 이번 요청의 완료 항목 REV001R277을 temp.md에서 제거하고 기존 OPEN은 유지한다. 회사 iPad 설치/실기기·실제 20개 LRF·음성 정확도·출력 실측·240Hz/120Hz·메모리/발열과 기존 OPEN은 이 결과로 닫지 않는다.

## QUE001F276 · 255 LRF 폴더 큐 전체 실패 로그/수정

- 실제 로그: iCloud TaptionLogs-20261001-153148.txt.gz, 생성 2026-10-01T06:31:48.061Z, 00.02.51 (255), iPadOS 27.0, 세션 45746474-A99B-4F3F-BF56-CBA0CC84A97A, 큐 36786413-E6D0-4424-BE3D-C1B95DF4165C. 첫 20개(고유 ID 20개) 모두 실패: 15개 자동 자막 unavailable/빈 detail, 5개 VAD 뒤 native_proof_capture/사용 불가. 추가 9개 재시도도 unavailable. 총 29 실패 이벤트를 최초 20개 실패와 구분했다. 로그 원본/관련 이벤트/요약은 ios/Reports/QUE001F276/에 보존했다.
- 주요 원인: 화면 모델 복원은 large_multilingual·large_v3_turbo_stt2 설치/체크섬을 확인했지만 독립 ContentViewModel은 installedModelIDs 기본 빈 집합이며 onAppear 복원을 실행하지 않는다. 기존 큐 apply는 동결 선택만 적용해 STTRecognitionPopupInteractionPolicy.startTap이 설치되지 않은 모델로 판정, 실제 인식 시작 전 unavailable로 끝났다. 수정 전 Adapter/Store 해시가 업로드 255의 동결 소스와 일치함을 candidate-255-baseline-match.json으로 확인했다. LRF 열기/VAD 이후 실패이므로 해당 로그만으로 포맷 디코더 실패로 판정하지 않았다.
- 수정: 편집기의 진행 중 모델 복원을 기다린 뒤 검증한 설치 ID/정보/URL만 워커에 전달한다. 동결한 큐 모델 선택을 다시 적용하며 편집기의 active task·선택 상태를 공유하지 않는다. preflight 로그는 요청/설치 모델과 실제 시작 정책을 기록하고 runtime_status=not_run을 유지한다. 빈 failure.detail은 기존 사용 불가 문구로 대체한다.
- 체크포인트 보강: 필수 project.fcpxml·manifest를 열거 metadata에 의존하지 않고 직접 해시한다. 나머지 영속 자산 해시/경로 포함 여부/복구 검증은 유지한다. 삭제되는 poster 캐시는 metadata 조회 전에 제외한다. 캡처 오류는 실패 경로와 underlying error를 보존하고 어댑터가 로그에 남긴다. 예전 5개 오류의 정확한 누락/이탈 경로는 기존 로그에 없어 미입증이며 모두 해결됐다고 판정하지 않는다.
- 컴파일: 최종 ARM 시뮬레이터 Debug BUILD SUCCEEDED·exit 0. owner-aware lock·Swift 5·Lifetimes/disable-sandbox/bare-slash-regex·index store NO 유지, 변경 소스 2개 동결 SHA-256이 빌드 후 동일하다. 문서/공백 검사 PASS. 근거 ios/Reports/QUE001F276/build.log, source.patch, source-frozen.json, summary.json. named tests/실제 신경망 인식/20개 LRF 재실행/출력 및 기기 관찰은 미실행.
- OPEN: 새 소스의 동일 입력 재실행과 모델 시작·체크포인트의 구체 경로, 자막/SRT/MOV 결과. 현재 TestFlight 255는 이번 수정과 FOP001U274/QUE001U275 UI 변경 전 후보이며 새 업로드는 미실행. 기존 실기기/장시간 OPEN 유지.

## QUE001U275 · 큐 패널 자동 폭/최소화 높이

- 수정: 재생 메뉴바의 외부 패딩/그림자를 제외한 chrome 전역 프레임을 PreferenceKey로 게시하고 EditorCanvasView가 동일 값 변경 시에만 환경에 전달한다. 메뉴바의 상위 배율·위치 이동은 전역 프레임에 반영된다. 큐 배치는 Special 열과 메뉴바 주변 8pt 간격을 제외한 공간에서 폭을 최대 480pt로 정하고, 가로 공간이 부족하면 비어 있는 위/아래 영역을 사용한다.
- 최소화: 기존 여러 줄 상태/전체 진행률 헤더 대신 제목·영상 수·펼치기 버튼의 요약 헤더를 사용한다. 상하 19pt 패딩을 제거하고 메뉴바의 실측 chrome 높이에 맞춘다(컨테이너가 더 낮으면 그 높이로 제한). 최소화한 카드의 실제 높이 범위에서만 충돌을 계산해 아래쪽 메뉴바 때문에 불필요하게 폭이 줄지 않는다. 낮거나 좁은 펼친 영역은 큐 내부를 스크롤하며 실행/순서/저장 설정은 변경하지 않았다.
- 소유자/검토: SharedEditorBottomMenuViews의 프레임 게시, EditorCanvasView의 환경 전달, VideoTimelinePanels의 큐 위치, BatchCaptionQueuePanelView의 배치/헤더만 변경했다. 새 큐 상태·문서 데이터·분석/인코딩 변경 없음. 경계 계약을 FEATURE_BOUNDARIES에 갱신했다. 근거 ios/Reports/QUE001U275/allowlist.json, source.patch, source-frozen.json.
- ARM 시뮬레이터 Debug 최종 컴파일 PASS·BUILD SUCCEEDED·exit 0: build-adaptive.log/build-adaptive-exit-code.txt. 최소화 충돌 영역과 좁은 화면의 내부 가로 스크롤을 반영한 소스 4개 SHA-256이 빌드 후 동결 기록과 동일하다. owner-aware lock·Swift 5·Lifetimes/disable-sandbox/bare-slash-regex·index store NO 유지. 정적 문서/공백 검사 PASS. named tests/XCUITest·실제 회전/최소화/스크롤 관찰·기기 설치/새 TestFlight 업로드는 미실행. 이전 255 후보/UI 테스트 결과를 이 변경의 화면 통과로 전용하지 않는다.
- OPEN: 메뉴바 위/아래 이동과 배율 변경, Special 좌/우, 가로/세로·작은 화면에서 실제 비겹침/최소화 높이·펼치기·내부 스크롤. 컨트롤과 큐가 들어갈 영역 자체가 없는 극소 뷰포트는 패널을 그리지 않고 큐 상태를 보존한다. 회사 iPad 실기기 제외 및 기존 OPEN 유지.

## FOP001U274 · 파일 열기 메뉴 하단 정렬

- 원인/수정: ContentView.batchCaptionQueueImportMenu의 기본 중앙 ZStack/투명 배경을 영상 출력이 사용하는 ProjectMenuPopupPlacement.alignment·cardWidth·leadingInset·bottomInset과 테마 overlayScrim/하단 전환으로 바꿨다. 일반 파일 열기와 다음 큐 소스 선택이 동일한 왼쪽 하단 배치를 사용한다. 선택/취소 콜백·큐 상태는 변경하지 않았다.
- 소스 확인: 직전 ContentView와 비교한 source.patch에서 변경은 해당 overlay에만 존재한다. 폭/여백/정렬/전환은 기존 영상 출력 소유자의 상수를 재사용했다. 근거 ios/Reports/FOP001U274/source-inspection.json 및 source.patch. 정적 비교를 실제 화면 관찰로 판정하지 않는다.
- 초기 빌드: generic iOS Simulator의 x86_64 컴파일에서 TaptionCoreEngine이 TaptionWaveformRuntime 의존성을 찾지 못해 exit 65. 기존 XCFramework가 x86_64를 제공하지 않는 기록을 확인하고 ARM 시뮬레이터를 명시한 빌드로 대상을 변경했다. 패키지/의존성 소스는 수정하지 않았다. 로그 ios/Reports/FOP001U274/build.log.
- ARM 시뮬레이터 컴파일 PASS: Xcode 27, Debug, QUE001E261 Queue iPad (1C966013-1B02-4A53-BAB2-0032BC459AF1), BUILD SUCCEEDED·exit 0. owner-aware build lock·Swift 5·Lifetimes/disable-sandbox/bare-slash-regex·index store NO 유지, 실행 후 자체 lock 해제. 근거 ios/Reports/FOP001U274/build-arm64.log 및 build-arm64-exit-code.txt. 신규 named tests/XCUITest·실기기 관찰·설치·TestFlight 업로드는 이번 변경에서 미실행. 현재 배포된 00.02.51 (255)는 이 수정 전 동결 소스이며 해당 UI 수정을 포함한다고 주장하지 않는다.
- OPEN: 실제 화면의 왼쪽 하단 위치, 닫기/취소·파일 열기/큐 소스 선택 전환, 작은 화면 잘림. 회사 iPad 실기기 제외 방침과 기존 OPEN은 유지한다.

## QUE001F273 · 큐 구현·시뮬레이터 검증·TestFlight 255 배포

- 승인 범위: 회사 iPad 설치·실기기 검증 제외, TestFlight 업로드까지. 실행 중 완료 카드 삭제 허용·저장물 보존, 한국어 강제 없이 음성 자동 감지.
- 구현: 네이티브 한 줄 버튼·가로 카드·우측 상태/영상 수·전체 진행률, 실행 중 완료 카드 제거와 체크포인트/이름 예약/출력/편집본 보존, await 뒤 항목 ID 재조회. 완료 큐의 모든 카드를 지운 후 새 입력을 추가하면 이전 작업을 저장하고 새 큐·설정·진행률로 시작한다. VAD 발화 구간을 최대 30초로 제한해 자동 언어 감지하고 결과/실패를 기록한다.
- 최종 단위 검증: 63개 요청 메서드 각각 PASS·누락 0. Coordinator 23개는 queue-fresh-batch-r5.xcresult, 변경 없는 Store 20·미디어 5·출력 이름 3·언어 12는 queue-unit-r1.xcresult의 PASS를 재사용했다. 정확한 selector와 xcresult는 final-unit-selector-readback.json에 기록했다. 실제 신경망 인식 정확도를 이 정책 테스트로 판정하지 않는다.
- 실패 이력 보존: 첫 r1은 62 실행/61 PASS/1 FAIL/0 skip. 체크포인트 재시도 테스트의 선행 해제를 barrier가 버리는 경합을 r2에서 재현했다. 해제 상태를 보존한 뒤 r3 Coordinator 22개와 새 회귀가 포함된 r5 23개 모두 PASS. 앱 결과 손실로 오판하지 않았다.
- 화면: queue-ui-r4.xcresult의 BatchCaptionQueueUITests/testQueueToolbarAndIndependentCardListLayoutOnSimulator() 1 실행/1 PASS/0 fail/0 skip. 실제 버튼 44pt·같은 y·간격 8pt, 패널 약 481pt(480+outline), 오른쪽 count, 카드 스크롤·목록 수/실행 상태 유지. r3 swipeUp 실패는 XCTest의 비어 있는 visibleFrame에 의한 드라이버 문제이며 실제 AX frame 442×163pt를 확인해 기존 좌표 드래그로 통과했다. 소유한 1초 무음 Files 입력을 사용했으며 실제 오즈모 처리나 자막 목록과 동시 스크롤의 실기기 PASS가 아니다.
- 후보: 00.02.51 (255), main HEAD 5789dddf1d1b53008aaaa4852beeded6e8ece39c 기반 미커밋 소스. TaptionTests/versionMatchesCurrentReleaseCheckpoint()는 candidate-255-version.xcresult에서 1 실행/1 PASS/0 fail/0 skip. candidate-source-freeze.json의 2,278개 소스/카탈로그 SHA-256이 업로드 뒤에도 일치했다. 이번 범위에서 Git staging·커밋·push는 실행하지 않았다.
- 아카이브/업로드: Xcode 27·Swift 5·Lifetimes/disable-sandbox/bare-slash-regex와 소유자 build lock을 유지했다. /tmp/taption-que273-255/Taption.xcarchive 서명 검증·export·upload 성공. IPA SHA-256 c2529f4e3b13a72f41fe6c108f92ce2a14f9d2ac4176d41c7838c8b7e1fb2bff. 254는 아카이브 후 새 큐 설정 재사용 결함을 발견해 교체했으며 업로드하지 않았다. 254 quiet 로그의 exit-code-zero 진단과 실제 성공 아카이브도 구분해 보존했다.
- ASC readback: 빌드 UUID 76aaad48-fc13-47ca-ade1-072a9679bcbd, VALID·IN_BETA_TESTING. Internal 그룹 bd60bcb3-e583-4915-b605-6b1deb16712b의 빌드 목록에 255 존재·hasAccessToAllBuilds=true. 기존 테스터 1명의 Internal/앱 소속과 영어·한국어 What to Test를 API로 확인했다. 개별 직접 할당 /builds 목록은 이전 빌드까지 비어 있어 그룹 접근 경로로 기록했다. 브라우저 테스터 화면·255 기기 설치/실행은 관찰하지 않았다.
- 증거: ios/Reports/QUE001F273/delivery-255-readback.json, validation-summary.json, xcresult/selector readback/zero-execution 기록, archive/export/upload-255 로그, ASC 응답, ui-r4-attachments의 실제 앱 PNG·MP4. 이전 개발 후보와 실패 로그도 보존했다.
- 최종 정적 검증: git diff --check, 언어 카탈로그/생성 리소스 일치, 개발문서/링크·단일 릴리스 노트·버전/빌드 체크 모두 PASS. 문서 정리 후에도 동결 소스 2,278개 경로의 변경 0. 근거 ios/Reports/QUE001F273/closure-checks.json.
- OPEN: 0085 원본은 Mac에 없어 실제 음성 자동 감지·자막 정확도 비교 미실행(원본 경로/첨부 요청 대기). 기존 18개 성공 증거를 보존하고 마지막 0081·0085의 vad/cut_analysis native_proof_capture 오류는 정확한 누락 경로가 미입증이다. 실제 20개 처리, MOV 길이/FPS/투명도·외부 저장·원본 보존, 실제 인식 중 편집/장시간·복구·메모리/발열과 기존 실기기 OPEN은 그대로 남긴다. 자동 관찰은 PAUSED이며 과거 running 파일을 현재 실행으로 판정하지 않았다.

## QUE001U272 · 큐 버튼 공통 스타일

- 실제 앱: BatchCaptionQueuePanelView의 큐 전용 80% GeometryReader 축소 상자를 제거하고 기존 taptionButtonFamilyBox/HitTarget/SoftControlChrome을 재사용했다. 추가/시작/일시 정지/재개/재시도/비우기/목적지 action은 popupPrimary/Secondary(높이 44pt·14pt semibold, 가로 패딩 24/20pt), compact 아이콘은 36pt 외형/44pt 터치. 텍스트 action은 앱 팝업과 같은 텍스트 전용 label이다. 버튼 외형이 배정된 폭을 채워 공통 actionSpacing 8pt가 실제 외형 사이 간격으로 적용된다. 카드 글꼴·19pt 패널 패딩·동작/문구는 보존한다.
- 기존 브라우저 미리보기도 같은 높이/글꼴/패딩/8pt 간격으로 변경했다. DOM readback에서 네 버튼 모두 높이 43.9949px(렌더 반올림·150% 확대 외형 65.9923px), 같은 y, 글꼴 14px, 간격 8px(확대 11.9986px), 시작 가로 패딩 24px/나머지 20px, 문구 overflow=false를 확인했다. 초기 좁은 브라우저에서는 패널을 가로 스크롤해야 하며, 임시 화면 크기 조정 후 전체 배치를 캡처하고 원래 브라우저 크기를 복원했다. 실제 readback viewport는 1910×1433으로 기록됐으며 요청한 1280×960을 측정 크기로 단정하지 않는다.
- Xcode 27 시뮬레이터 Debug BUILD SUCCEEDED. 소유자 lock·Swift 5·호환 플래그·index store NO 유지. 당시 새 단위/XCUITest는 미실행했으며, 이후 QUE001F273의 native UI selector가 통과했다. 근거 ios/Reports/QUE001U272/build.log, source.patch, source-sha256.json, button-metrics.json, preview-ipad.jpg, queue-buttons.jpg. 브라우저 예시/컴파일로 실제 큐 실행 또는 실기기 스타일 통과를 주장하지 않는다.
- OPEN: 새 개발 후보 iPad 설치/readback, 실제 패널의 잘림·동적 글꼴·테마·가로/세로 배치 확인. 기존 다른 OPEN 항목 유지.

## QUE001B271 · 완료 카드 편집과 독립 큐 처리

- 구현: 큐 어댑터가 전용 ContentViewModel을 소유하고, ContentView는 별도 큐 번역 코디네이터/Apple 번역 세션을 제공한다. 기존 화면의 영상/자막/편집 상태로 다음 큐 항목을 처리하지 않는다. 완료 카드 열기는 검증한 네이티브 프로젝트/자산의 독립 편집본을 게시하고, 다시 열 때 기존 편집본을 유지한다. 전달된 SRT/MOV와 재시도 체크포인트는 편집 저장 경로에서 제외한다.
- 격리/검토: 워커 최근 목록·설정·백업 저장소 분리, 전역 테마/스크럽/화자 선택 게시 방지, 동결 화자 엔진/스크럽 속도 저장. 일시 정지/취소는 워커만 중단한다. 각 항목 반환 시 워커 미디어를 해제한다. 카드 열기는 직렬 대기·세대 잠금·현재 job ID·실제 편집본 URL/미디어 준비를 확인하며, 오래된 완료/오류가 새 열기를 잠금 해제하거나 다른 큐에 오류를 게시하지 않는다. 큐 순서/설정 스냅샷은 실행 중 유지한다.
- 빌드: Xcode 27 시뮬레이터 Debug r1/r2 모두 BUILD SUCCEEDED. 동일 owner-aware build lock, SWIFT_VERSION=5·Lifetimes/disable-sandbox/bare-slash-regex·index-store NO 유지. 동결한 최종 Swift 9개 파일의 SHA-256이 r2 빌드 뒤 동일함을 확인했다. 근거: ios/Reports/QUE001B271/build-r2.log, source-frozen-r2.json, source.patch, review.json.
- 추가 검증: QUE001F273에서 취소 시 foreground 미디어 준비/설정 유지, 독립 편집본 수정·재열기와 원 체크포인트/SRT 보존, 완료 카드 제거 후 복구·ID 보존·새 큐 설정 초기화의 단위 검사가 통과했다. 실제 신경망 처리와 동시 편집의 결과를 대신하지 않는다.
- OPEN/미실행: 새 후보 iPad 설치/readback, 실제 오즈모 큐 진행 중 완료 카드 텍스트/타이밍 편집·저장·다른 카드 열기·재열기와 체크포인트/SRT/MOV 해시 대조, 일시 정지·재개, 메모리/발열, 앱 전환/화면 잠금·만료·종료 복구. 기존 OS 백그라운드 lease/자원 정책을 유지했으며 무제한 백그라운드 실행을 보장하지 않는다. 실제 20개 큐와 기존 다른 OPEN 항목은 완료 처리하지 않았다. 설치된 253은 이번 변경 증거가 아니다.

## QUE001P270 · 시작 버튼 문구

- 미리보기의 대기열 시작만 시작으로 줄였다. 브라우저의 정확한 시작 버튼에서 표시 문구를 확인했다. 배치/기능/실제 앱 소스 변경 없음. 근거: ios/Reports/QUE001P270/preview-full.jpg, queue-preview-start.jpg. 완료 항목만 temp.md에서 제거했다.

## QUE001P269 · 완료 항목 삭제·취소 미리보기

- 비우기를 완료 항목 삭제로 변경하고 옆에 취소를 추가해 네 action을 한 줄로 배치했다. 시작은 실행 중 일시 정지/일시 정지 뒤 재개로 바뀐다. 완료 항목이 없거나 실행/일시 정지 중이면 정리 비활성화, 취소는 실행/일시 정지 때 활성화한다. 네 action의 y=403.294로 동일하고 문구가 화면에서 잘리지 않음을 비교했다.
- 브라우저 예시 동작: 3개 완료의 처리 상태에서 취소→8개 카드 모두 유지, 취소됨·3/8 완료·38%(현재 파일 일부 진행은 제외). 완료 항목 삭제 확인→완료 3개만 제거, 대기 5개 D/A/B/C/D 유지. 전부 완료 상태에서 정리→0개·0/0·0%, 초기화→8개. 실제 저장 결과/원본에는 접근하지 않는 예시 데이터다.
- 근거: ios/Reports/QUE001P269/cleanup-checks.json, panel-bounds.json, preview-full.jpg, cancelled-full.jpg, queue-preview-cleanup.jpg, cleanup-panel.png, comparison.png, previous-design-qa.md 및 최신 preview/design-qa.md passed. 같은 대기 상태의 전/후 UI를 한 이미지로 대조했고 이번 브라우저 오류/경고는 빈 목록이다.
- 독립 미리보기와 작업 기록만 변경했다. 실제 앱·원본·완료 저장물·기존 실기기 OPEN은 보존한다. 이번 완료된 미리보기 항목만 temp.md에서 제거했다.

## QUE001P268 · 큐 미리보기 우측 상태·전체 진행률

- 미리보기 헤더 오른쪽에 상태·영상 개수를 옮기고, 제목 아래에 전체 진행률 문구/완료 수/4pt 막대를 넣었다. 기존 폭 480·높이 310pt, 한 줄 버튼, 가로 카드·독립 목록은 유지한다. native HTML progress에 전체 작업 진행률과 접근성 상태를 제공한다.
- 실제 브라우저 조작/readback: 대기 0%·0/8; 처리 예시 3개 완료+현재 파일 35%로 41.875%(표시 42%)·3/8; 일시 정지/재개 모두 같은 값 유지; 완료 100%·8/8; 비운 큐 0%·0/0; 초기화 뒤 8개·0%. 중앙 예시 로그도 완료 3/8·남은 5개로 일치한다. 값은 실제 미디어 실행이 아닌 화면 상태 예시다.
- 근거: ios/Reports/QUE001P268/progress-checks.json, panel-bounds.json, preview-full.jpg, queue-preview-progress.jpg, running-full.jpg, queue-progress-running.jpg, progress-panel.png, comparison.png. 같은 대기 상태의 전/후 패널을 함께 대조해 우측 정렬·진행률·기존 카드/버튼 유지 확인, 최신 preview/design-qa.md passed. 이전 QA는 previous-design-qa.md에 보존. 이번 브라우저 오류/경고는 빈 목록이다.
- 허용된 독립 미리보기와 temp.md/test.md만 수정했다. 실제 앱 SwiftUI·카탈로그·미디어/큐, 기존 실기기 OPEN은 보존하며 이 미리보기 완료 항목만 temp.md에서 제거한다.

## QUE001P267 · 큐 미리보기 한 줄 버튼·가로 카드

- 대표님 요청대로 기존 브라우저 미리보기만 수정했다. 추가/대기열 시작/비우기는 한 줄, 패널 320→480pt(+50%)·높이 310pt 유지, 카드 파일명 12→10pt·정보 9→8pt, 카드 높이 62pt의 가로 배치다. 열기/위/아래/삭제는 정보 옆에 나란히 두고 44pt 터치 영역은 유지한다. 패널 패딩 19pt, 카드 내부는 밀도를 위해 세로 8/가로 10pt다.
- 브라우저 읽기: 세 action의 y=407.789로 동일(150% 확대), outer height≈66px(44pt), panelWidth=480, cardHeight=62, nameSize=10px/infoSize=8px. 카드 이동 후 B가 첫 행, A 삭제 후 7개, Files 예시 추가 후 8개, 초기화 뒤 8개·목록 offset 0 확인. 이번 브라우저 오류/경고 읽기는 빈 목록이다.
- 근거: ios/Reports/QUE001P267/preview-full.jpg, queue-preview-wide.jpg, wide-panel.png, comparison.png, panel-bounds.json 및 기존 preview/design-qa.md의 최신 passed 기록. 원본 native/기존 미리보기와 새 화면을 같은 비교 이미지에 놓고 요청한 의도적 폭/행/글꼴 차이를 대조했다. 기존 QA는 previous-design-qa.md로 보존했다.
- 앱 SwiftUI 소스·카탈로그·실제 미디어/큐는 변경하지 않았다. 이번 미리보기 완료만 temp.md에서 제거하며 앱 반영/실기기/자막 처리 검증으로 전용하지 않는다.

## QUE001P266 · 큐테이블 UI 미리보기

- 현재 BatchCaptionQueuePanelView와 QUE001E261 실제 화면 캡처를 기준으로 독립 브라우저 미리보기를 만들었다. 허용 경로는 ios/Reports/QUE001P266/, temp.md/test.md이며 앱 소스·카탈로그·실제 큐/원본은 변경하지 않았다. 샘플 8개, 제목 16/body·버튼 12/meta 9, 버튼 외형 80%·터치 영역 44pt, 패딩 19pt, 박스 스크롤을 반영한다.
- 미리보기 주소 http://127.0.0.1:4186/ 를 Codex 브라우저에 열어 보존했다. 카드 이동/삭제, 추가·중복 제외/포함, 시작/일시 정지/재개, 완료 상태, 접기/펼치기·초기화를 실제 화면 조작으로 확인했다. 목록 wheel 이후 scrollTop=320.8955, pageScrollY=0. 실제 자막 처리·파일 저장은 실행하지 않는 예시 데이터다.
- EXIF 정규화 뒤 320×310 기준 같은 대기 상태의 source/preview를 comparison-r2.png에 함께 대조했다. 첫 비교에서 섹션 간격을 8→12pt로 보정하고 라이브러리 말풍선 아이콘으로 맞췄다. 디자인 QA passed; 브라우저와 SF Symbols의 렌더 차이는 P3로 명시했다. 처음 잘못된 아이콘 export로 발생한 렌더 오류는 수정했고 이 기록은 browser-logs.json에 보존했다.
- 산출: ios/Reports/QUE001P266/queue-preview.jpg, preview-full.jpg, duplicate-dialog.jpg, comparison-r2.png, preview/design-qa.md 및 독립 prototype 소스. 이번 미리보기 완료 항목만 temp.md에서 제거한다. 기존 앱 테스트/실기기/언어 진단 OPEN은 유지한다.

## QUE001R265 · 최근 큐·스크롤·안내창 코드 리뷰

- 범위: Coordinator의 카드 편집/중복 처리/가져오기/초기 복원 및 연결 UI, 자막 ScrollView resolver, 자동 안내창의 앵커·높이 계산. 변경 소스는 `BatchCaptionQueueCoordinator.swift` 한 파일이다. 원본·기존 결과·다른 미커밋 변경·.kiro는 보존한다.
- P2 수정 1: 중복 확인의 pending 요청이 있어도 canEditQueue가 true였으므로 카드 이동/삭제 및 홈의 자동 첫 영상 프리뷰가 가능했다. 사용자 편집 조건에는 pending 부재를 요구하고, 중복 응답은 별도 idle 조건으로 허용한다. clear는 기존처럼 요청을 폐기하고 새 큐 ID를 만든다.
- P2 수정 2: addFiles/addFolder가 isImporting을 명시적으로 해제한 뒤 admission/store await에서 중단되고, 다음 가져오기가 시작되면 옛 defer가 새 잠금을 해제할 수 있었다. 수집 성공/실패에서만 한 번 해제하도록 바꿨다. 폴더의 security-scoped access 정리는 유지했고, 취소/clear 뒤의 오래된 폴더 오류는 게시하지 않는다.
- P2 수정 3: 복원의 기존 !hasItems/task guard는 clear 이후의 새 빈 큐와 새 폴더 설정을 구별하지 못했다. await 전 job 스냅샷과 동일하고 현재 편집 가능할 때만 복원 또는 복원 오류를 반영한다. 새 큐/새 설정/진행 중 가져오기는 보존한다.
- 위 경쟁 조건은 코드의 await/반환 순서로 확인했으며 이번 실행에서 기기 재현 실험으로 입증한 것은 아니다. `ios/Reports/QUE001R265/review.json`에 원인·해결·소스 동결 해시를 기록했다. 스크롤 resolver의 자기 상위 UIScrollView 한정 연결 및 live offset 동기 게시, 안내창의 viewport 교차/최소 카드 높이/rail 계산을 검토했으며 추가 소스 변경은 하지 않았다.
- 문서 검사 통과(61 Markdown·18 링크·9 repo skills·3 wrappers), 버전/활성 노트 검사 통과(00.02.49, 253). Xcode 27 iPad 시뮬레이터 Debug 빌드 성공(`build.log`, exit 0), 지정 SWIFT_VERSION/전체 호환 플래그 유지, repo owner-aware lock 정상 해제. 리뷰한 다섯 소스의 빌드 전후 해시 일치 및 이번에 변경한 네 경로의 allowlist 일치를 `source-scope.json`으로 대조했다. 이번 코드 리뷰에서 새 테스트 추가/실행·iPad 설치·TestFlight 배포는 수행하지 않았다. 이전 E261의 19 unit/1 UI, S263의 17개 검사는 이전 스냅샷의 증거이며 이번 Coordinator 수정의 새 실행 결과로 전용하지 않는다.
- OPEN: 수정본의 중복 확인 중 편집 차단/응답, 연속 가져오기·초기 복원 중 clear/폴더 지정의 실제 동작 확인. 기존 S263/P264의 실기기 스크롤·안내창 위치와 L262의 0085 언어 진단도 유지한다.

## SUB001P264 · 자동 경고 안내창의 아래쪽 위치 이탈

- 대표님 이미지 `스크린샷, 2026-10-01 오전 9.37.58.png`에서 `DJI_20260619150841_0085_D.LRF`의 낮은 신뢰도 안내창이 자막 편집기 밖의 터치패드에 표시됨을 확인했다. 이 창은 삼각형 버튼의 native popover가 아니라 `popup.subtitle_editor_marker_preview` 자동 프리뷰다. 기존 배치는 자막 내용 좌표 `rowMinY - shippingScrollOffsetY + railHeight`를 화면 경계 검사 없이 사용했다. 다른 큐 스크롤에 잘못 연결되던 driver는 별도 QUE001S263에서 재현/수정했고, 잘못되거나 오래된 offset과 증가하는 행 내용 좌표가 합쳐지면 이번 화면처럼 아래로 이동할 수 있다. 이전 팝업 위치를 더하는 `+=` 경로가 원인은 아니다.
- 수정: 자기 자막 스크롤을 연결하는 QUE001S263 수정에 더해 `visibleTopOffset`에서 현재 행의 viewport 교차·유효 크기/좌표를 확인한다. 화면 밖 행은 앵커를 내보내지 않고 부분 표시 행은 편집기 경계 안으로 배치한다. 재생의 고정 retained anchor는 기존 계산을 유지한다. 카드 높이는 rail을 포함한 실제 viewport 하단까지 남은 공간으로 제한하며, 최소 48pt를 강제해 영역 밖으로 넘기던 경로를 제거했다. 이전 팝업 위치/높이를 다음 위치에 누적하지 않는다.
- 소스 산술 확인: rail 32pt·viewport 300pt에서 옛 shipping 계산 384pt는 하단 332pt를 벗어나므로 표시하지 않는다. 52pt 행의 retained 재생 위치 156pt는 유지한다. 소스 변경은 `SubtitleEditorRowPresentationPolicy.swift`, `SubtitleEditorPanelView.swift` 두 파일에 한정했고 해시는 `ios/Reports/SUB001P264/source-scope.json`에 보존했다. 빌드 결과는 아래에 별도로 기록한다.
- Xcode 27 iPad 시뮬레이터 Debug `BUILD SUCCEEDED`, exit 0(`build.log`). 실행 전후 두 소스 해시 동일, 문서·버전/활성 노트·diff 검사 통과. 이 요청에서는 named tests/XCUITest를 새로 추가하거나 실행하지 않았다.
- 미실행: 이번 안내창 수정의 named tests/XCUITest 및 새 후보 iPad 설치·실제 화면 검증. 앞선 스크롤 검사 17개 통과를 이 안내창 위치 검증으로 전용하지 않는다. OPEN: 실제 영상·130개 자막에서 반복 표시, 재생/정지, 큐/자막 스크롤, 긴 문구·iPhone/회전의 좌표 확인. 원본 이미지/영상·큐·자막 내용은 보존했다.

## QUE001S263 · 큐·자막 편집기 독립 스크롤

- 원인 구분: 자막 resolver가 자기 ScrollView 외부에 있어 공통 상위 트리의 모든 스크롤을 탐색했다. 큐가 먼저 준비되면 큐를 선택하고 driver의 sticky attachment가 잘못된 연결을 유지했다. 기존 동작의 `ResolverNeverBindsTheQueueWhileItsOwnListIsMounting()`은 실제 큐 UIScrollView에 연결됨·자막 목록 마운트 후에도 큐 소유가 유지됨·큐 offset이 driver에 게시됨을 드러내며 실패했다(`scroll-baseline.xcresult`, 실패 1개; 테스트 fixture의 자동 safe-area inset도 별도 관찰했다).
- 수정: `SubtitleEditorPanelView.swift`의 resolver를 자막 목록 내용 내부로 이동하고 `SubtitleEditorViewportAndScrollSupport.swift`에서 자식/형제 트리 탐색을 제거했다. 가장 가까운 상위 UIScrollView만 선택한다. 동기 live-scroll callback·게시 순서·큐 처리/프로젝트 형식·원본은 바꾸지 않았다.
- `scroll-fixed-r1.xcresult`: Xcode 27 시뮬레이터 빌드/검사 성공, `SubtitleEditorScrollNotificationPhaseTests` 17개 실제 실행·통과, 실패/스킵 0. 정확한 17개 selector가 모두 일치함을 `selector-readback.json`, 최소 실행 수는 `execution-gate.json`, 실행 전후 동일 소스는 `source-scope.json`으로 대조했다. 새 구분 검사는 큐 선행 마운트의 무연결→자막 내부 마운트의 정상 연결→큐/자막 offset 독립 변경을 확인했고 기존 실제 SwiftUI ScrollView 마운트·동기 live-scroll 게시 검사도 통과했다.
- 근거는 `ios/Reports/QUE001S263/`에 보존한다. 테스트 호스트의 TranslationError 14·UIHostingController appearance 경고는 로그에 있으며 실기기 런타임 무경고를 주장하지 않는다. OPEN: 새 후보 설치 후 실제 영상/충분한 자막의 큐 스크롤·자막 직접 스크롤·큐 밖 터치패드, iPhone/레이아웃 전환의 화면 동작. 기존 iPad 253에는 이번 수정이 설치되지 않았다.

## QUE001E261 · 큐 카드 편집·중복 확인

- 완료/중지 뒤 카드 추가·이동·삭제, 묶음 단위 중복 제외/포함/취소, 새 중복 항목의 독립 ID·결과 상태, 실행/일시 정지의 기존 편집 잠금을 구현했다. 기존 완료 결과는 유지한다. 카탈로그의 영어 원문·작성 한국어 및 도움말/제품 계약/기능 경계를 갱신했다.
- `cards-r1.xcresult`: Coordinator Swift Testing 19/19 PASS. 요청한 19개 selector가 모두 실제 실행·통과함을 `ios/Reports/QUE001E261/unit-selector-readback.json`에 기록했다. 같은 번들의 UI 실패와 구분하며 전체 번들을 PASS로 보고하지 않는다. 공통 Files/Photos admission 상태 검증은 실제 Photos 선택기 검증을 대신하지 않는다.
- 시뮬레이터는 이 작업 전용 `QUE001E261 Queue iPad`(iOS 26.5), 1초 영상 4개로 제한한다. r1/r2는 클립된 SwiftUI 스크롤의 자동화 visible-frame/빠른 드래그 문제, r3는 화면 이동·삭제 성공 후 테스트 앱 재설치로 사전 주입한 원본 URL이 달라 중복 기대가 실패했다. r4는 기존 `button.openFiles`가 Other 타입인데 Button으로 찾은 하네스 실패다. 실패 기록/영상은 보존했고 r5는 빈 큐에서 실제 Files 선택으로 등록한다. 이 시뮬레이터 입력·상태는 실기기 오즈모 20개와 별개이며 분석·출력 완료를 주장하지 않는다.
- `cards-ui-r5.xcresult`: `BatchCaptionQueueUITests/testQueueCardsEditAndConfirmDuplicateFilesOnSimulator()` 실제 1개 실행·PASS(280.849초), 실패/스킵 0. 정확한 selector는 `ui-selector-readback.json`에 기록했다. 실제 폴더 선택으로 4개를 추가하고 D 삭제·A 아래/위 이동·C 삭제 뒤 2개를 유지했다. 중복 취소=2개, 제외=4개, 포함=8개, 종료/재열기=8개를 화면으로 확인했다. 일시 정지 버튼 없음과 저장 JSON의 draft/모든 ready·빈 완료 단계로 편집이 처리를 시작하지 않았음을 대조했다.
- `r5-persistence-and-originals.json`: 재열기 후 독립 항목 ID 8개·원본 identity 4개, 테스트 영상 4개 SHA-256 모두 입력과 동일. `r5-queue-readback.json`, `r5-recording.mp4`, 단계별 `que261-*.png`/접근성 트리를 보존했다. 완료/중지 후 편집과 완료 결과 보존은 19개 상태 검사에서 확인했고 r5의 실제 화면 입력은 미처리 draft다. 실제 분석/내보내기 성공 또는 Photos/외부 폴더 저장 검증으로 확대하지 않는다.
- Xcode 27 테스트 빌드 r1~r5 통과. 앱/카탈로그 및 unit test 소스 해시는 첫 빌드 이후 같고 후속 수정은 UI 테스트 드라이버에 한정했다(`source-freeze-r5.json`). 현지화 생성 리소스·문서·diff 검사 통과. OPEN: Photos 선택기·실기기·iPhone/다른 테마 화면 검증. 새 변경을 iPad에 설치하지 않았다.

## QUE001L262 · 자동 언어 진단

- 보관한 253r2 설정: `translation.isEnabled=false`, 번역 대상 없음, 다국어 모델. 시작 로그는 `recognition_language_setting=automatic`·`recognition_language_source=automatic_audio_detection`, 완료 로그 2개는 `auto_caption_policy_detected_language=ko-KR`다.
- 252의 로컬 SRT 11개 중 빈 파일 2개를 제외한 9개 모두 한국어 문자를 포함한다. 이는 신고된 영어 자막 항목을 재현하거나 해결했다는 근거가 아니다. 9.37.58 스크린샷에서 `DJI_20260619150841_0085_D.LRF`의 영어 자막과 오즈모 20개 큐를 확인했다. 음성 처리 소스는 바꾸지 않았다. OPEN: 이 0085의 최신 실행 로그·입력 음성 언어·감지/출력 대조. 근거: `ios/Reports/QUE001E261/language-diagnostic.json` 및 대표님 원본 스크린샷.

## QUE930F258 · 큐리스트 구현과 실기기 자동 검증

- 큐 상태/저장 소유자, 순차 기존 모두 시작 어댑터, 단계별 네이티브 체크포인트, 출력 이름 예약과 개별 전달 기록, 반대편 큐 패널·편집 잠금을 구현했다. 빌드 및 실행 검증은 진행 중이다.
- 현지화 카탈로그/생성 리소스 일치, 문서 검사(61개 Markdown·18개 로컬 링크·9개 스킬·3개 wrapper), `git diff --check` 통과. 이는 큐 처리·출력의 실기기 통과를 의미하지 않는다.
- iPad `00008112-000964980E45401E`의 설치 앱은 2026-10-01 직접 설치 readback 기준 `00.02.45 (249)`다. 당시 기기 상태와 개발자 테스트 출처를 각각 기록했다. 이전 TestFlight 243 서버 표시와 구별한다.
- 우선 실기기 입력은 대표님의 Downloads 오즈모 액션 프록시 20개. 원본을 보존하고, 실제 폴더 선택/수집/명시적 시작/일시 정지·재개/완료·실패/생성물·원본 FPS·길이·투명도를 확인한다. 현재 실행·출력 결과는 미확인이다. 증거는 `ios/Reports/QUE930F258/`에 보존한다.
- OPEN: 신규 미디어 준비 회귀 검사, 큐 실제 처리·Photos/Files·중첩 폴더, 출력 검증, 앱 종료/권한/부분 저장 복구, 백그라운드/메모리/발열, 단일 처리와 동일 설정 비교. 이전 실기기 OPEN 항목은 별도로 유지한다.
- 후보 244: 앱/테스트 실행기 빌드 및 iPad 설치·bundle readback 완료(`00.02.40`, `244`, `main@5789dddf1d1b-dirty`). 앱 소스 지문 `6df5f1ee3dd48b8035870cf107c26a0ebaebc28d25ad34d364b49c0218609a27`; 파일별 해시 `candidate-244-source.json`, 설치/빌드 readback JSON은 같은 보고서 폴더에 보존한다.
- `BatchCaptionQueueUITests/testOsmoDownloadsTwentyVideoQueue()` 실제 1건 실행, 통과 0·실패 1·스킵 0. 42.872초에 Files의 Browse 탐색을 요구한 하네스 실패. 화면은 이미 로컬 Downloads를 표시했으며 DJI 입력은 `.LRF`임을 확인했다. 큐 실행과 출력 생성은 아직 미실행이다. 원본 xcresult·selector/집계 JSON·화면 녹화·스크린샷·접근성 트리는 `osmo-twenty-244-r1*`에 있다.
- 같은 xcresult에 `Publishing changes from within view updates is not allowed` 경고가 기록됐다. 발생 소유자와 기존 후보 대비 회귀 여부는 미확정이며 경고 없음으로 판정하지 않는다.
- 후보 245: Xcode 27 앱/테스트 빌드 및 직접 설치·기기 readback `00.02.41 (245)` 완료. 동결한 앱 소스 1,863개 파일의 지문이 빌드 후에도 일치했다(`candidate-245-build-source-check.json`). 새 불러오기/입력 팝업이 실제 테마로 표시되고 두 메뉴 행의 44pt 이상 터치 영역 검사를 통과했다.
- `osmo-twenty-245-r1.xcresult`: 정확한 UI selector 1개 실행·실패 1·스킵 0. 실제 폴더 선택과 `영상 20개` 수집은 완료됐으나 LazyVStack의 재사용 행을 인덱스로 조회한 하네스가 시작 전에 실패했다. 실행·SRT/MOV 출력은 미실행이다. `queue-245-before-start.json`은 원본 DJI LRF 20개와 draft/ready 상태를 보존한다.
- 같은 후보의 실제 입력 점검: MP4 컨테이너의 `.LRF`에서 AVFoundation 트랙/길이/화면 크기를 읽지 못해 프리뷰가 거부됐다(`media_ingest_codec_probe`, `app-245-live.jsonl`). 홈에는 같은 큐의 패널이 두 개 표시됐다. 공개 MIME 형식 지정 옵션과 단일 패널 표시 조건을 보완 중이며 수정본 검증은 아직 OPEN이다. 해당 xcresult의 runtimeWarnings는 0개였으며 이전 244 경고 원인은 별도로 미확정이다.
- 후보 247: LRF 공개 MIME 옵션 적용 후 실제 첫 입력의 H.264/AVC·1280×720·29.97fps·ready player 확인. `rc-247-ready.jpg`에서 Special 반대편의 단일 테마 큐 패널을 확인했다. 폴더 접근 재요구는 `/var`·`/private/var` 별칭 오판으로 재현했으며 원본/결과를 삭제하지 않고 수정했다.
- 후보 248: 집중 8개 모음의 정확한 selector 46개 실행, 43 통과·3 실패·0 스킵(`focused-248-r1.xcresult`, `focused-248-selectors.json`). 실제 MP4를 LRF/LRV로 읽는 6개, 큐 순차/실패/취소/재시도 8개, 저장·해시·네이티브 증거 14개, 결합 파이프라인 4개, 기존 lifecycle/stop 6개와 폴더 별칭 검사는 통과했다. 실패 3개는 별칭 기대값 2건·사용 문자가 없는 이름 fallback 1건이다.
- 후보 249: 위 3건 수정 후 SourceResolver 5개·OutputNamePlanner 3개를 재실행하여 **8 통과·0 실패·0 스킵**, 각 `()` selector를 xcresult에서 확인했다(`focused-249-r2.xcresult`, `focused-249-selectors.json`). 관련 없는 43개는 같은 검사로 반복하지 않았다. 빌드·bundle·iPad readback `00.02.45 (249)`, 소스 1,864개·테스트 597개의 해시 일치 확인(`candidate-249-build-source-check.json`, `installed-249-readback.json`).
- 후보 249 실제 자동 실행: 화면에서 20개 카운트와 시작 버튼을 확인하고 탭했으며 running/동결 설정 JSON을 회수했다. 이후 20개 모두 실패, SRT/MOV 생성 0개, 일시 정지/재개는 미실행(`queue-249-final.json`, `unattended-249-verdict.json`, `rc-249-*.jpg/txt`). 실패 뒤 다음 항목 진행은 실제 관찰했지만 처리 전체 통과는 아니다. VAD 시작 뒤 늦은 NLE 파형 교체가 VAD 상태를 초기화하는 순서 오류를 `app-249-live.jsonl`에서 확인했다. 큐 미디어 준비 완료 대기를 보완한 후보로 실패만 재시도한다.
- 후보 249 XCUITest 원격 화면 실행기의 종료는 성공했지만 큐 기능 실패와 구별한다. AVAudioSession 메인 스레드 경고 2개는 별도로 미확정이다. 크래시 없음/메모리·발열/원본 전체 해시는 아직 입증하지 않았다.
- 후보 250: 준비/취소 4개와 정확한 버전 selector 1개 모두 실행·통과·0 스킵(`focused-250-r1.xcresult`, `focused-250-tests.json`). Xcode 27 빌드·iPad 직접 설치/readback `00.02.46 (250)` 및 동결한 앱/config 1,864개·테스트 598개 해시 일치 확인. 실제 실패만 재시도에서 기존 동결 설정은 그대로였다.
- 같은 후보 로그에는 `load_task_terminal` VAD 완료와 `caption_queue_checkpoint` 네이티브 저장 성공이 기록됐지만 다음 증거 수집에서 실패했다. 실제 첫 항목의 `project.fcpxml`·`project.assets/manifest.json`은 존재한다(`checkpoint-250-first-files.json`). 상대 경로 계산의 별칭 처리·경계 확인을 보완하며, 단계 완료/자막 생성 통과는 아직 아니다.
- 자동 관찰 프로세스는 `CoreDeviceError 7000`/remote session 오류로 중단됐고 XCUITest 화면 실행기는 quit 이후 종료했다. 마지막 회수 상태는 running·실패 8·진행 1·대기 11로 최종 결과가 아니다(`queue-250-after-connection.json`, `unattended-250-error.json`, `app-250-live.jsonl`). 연결 실패만으로 앱 크래시 판정을 하지 않는다. 다음 후보에서 보존된 작업을 재개하고, 이미 실패한 항목만 재시도한다.
- 후보 251 Store 16개(별칭/경계 추가 2개 포함)·버전 1개 모두 실행·통과·0 스킵, 정확한 selector readback 완료(`focused-251-r1.xcresult`, `focused-251-tests.json`). 직접 설치/readback `00.02.47 (251)` 및 앱/config 1,864개·테스트 598개 소스 해시 일치 확인.
- 후보 251 복구 화면은 실제 `일시 정지됨`/`이어하기`를 표시했다(`rc-251-started.jpg/txt`). 자동 하네스가 갱신 전 디스크 running 상태를 읽어 재개를 생략했으므로 **251의 초기 started 로그와 frozen-start JSON은 실행 통과 증거가 아니다**. 처리 중이 아닌 복구 화면임을 확인해 자체 드라이버/XCUITest를 종료했다. 실제 UI 제어 버튼 확인 후 재개하도록 하네스를 보완하며 원본/큐 데이터는 보존한다.
- 후보 252: Xcode 27 build-for-testing·버전 named test 1개 실행/통과/0 스킵·직접 설치/readback `00.02.48 (252)` 완료. 앱/config 1,864개·테스트 598개 해시가 동결 소스와 일치한다(`candidate-252-build-source-check.json`, `focused-252-tests.json`, `installed-252-readback.json`). 실행 중/복구 버튼 두 칸 배치와 실제 UI 재개 확인을 포함한 자동 검증을 진행한다. 처리·출력·복구 통과는 실제 결과 회수 뒤 기록한다.
- 후보 252의 실제 재개는 `이어하기` 탭→활성 `일시정지` 제어·`분석 중` 표시·갱신된 queue JSON으로 확인했다. 05:33 KST 현재 `DJI_20260619145741_0082_D.LRF`의 `completedStages=[vad]`, `hasProjectSnapshot=true`, FCPXML/manifest를 포함한 proof 14개가 기록됐다. 이는 단계 준비/저장 연결 증거이며 자막·MOV 전체 완료가 아니다. 기존 실패 8개와 잔여 항목은 보존하고 자동 처리·이후 실패만 재시도를 진행한다(`queue-252-live.json`, `rc-252-started.txt`, `unattended-252.log`).
- 이어진 실제 실행에서 7개가 성공 상태에 도달했다(자막 5개·음성 없음 2개). 앱의 저장 후 검증 기록은 자막 5개 각각 SRT/MOV 전달 true, 음성 없음은 빈 SRT 전달 true·MOV 생략이다. 첫 완료 뒤 실제 Pause→Paused→Resume→Running 전환과 완료 생성물 보존을 확인했다(`queue-252-paused.json`, `rc-252-paused/resumed.jpg/txt`, `unattended-252.log`). 외부 파일의 독립 readback·MOV alpha/프레임·청취 통과와 구별한다. `DJI_20260619150841_0085_D.LRF`는 새 실패로 원인 확인이 남아 있으며 앞선 실패 8개는 재시도 대기 상태다. 전체 결과는 자동 처리 종료 후 회수한다.
- 06:00 KST 관찰에서 0089(원본 1,339.6383초·29.97003fps)가 423개 자막을 생성하고 완료됐다. 처리 기록은 991.97초이며 SRT/MOV 전달 true와 앱 측 해시가 기록됐다. 다음 0090은 VAD 완료 후 분석 중으로 진행했으므로 앞선 긴 분석을 정지로 판정하지 않는다. 현재 7개 성공·9개 실패·1개 분석·3개 대기, 시작 시 동결 설정과 일치한다(`heartbeat-252-0600.json`). 원본 전체 해시·실제 출력 길이/FPS/투명도 검증은 여전히 OPEN이다.
- 252 첫 실행 최종(06:22 KST): 자막 생성 9개·음성 없음 2개·실패 9개, 대기/진행 0개. 실패는 이전 후보의 0074~0081 8개와 이번 0085 1개다. 동결 설정 유지와 실제 Pause/Resume는 관찰 완료했다. XCUITest `RemoteControlUITests/testRemoteControlSession()`는 정확한 selector 1개 Passed(3,115.56초)이며 **화면 실행기 통과와 큐의 9개 실패를 구별한다**(`remote-252-r1-tests.json`, `queue-252-final.json`, `unattended-252-verdict/error.json`).
- 생성물 독립 회수: 내부 보관 SRT 11개·MOV 9개 모두 저장 proof 해시와 일치하고 SRT cue 수/양수 시간/원본 길이 범위 검사도 통과했다. MOV 9개 모두 길이 오차 1원본 프레임 이내이며 Apple decoder에서 alpha 형식과 최초 6개 샘플의 투명/비투명 픽셀을 확인했다(`output-252-local-audit.json`, `output-252-apple-alpha.json`). **외부 Downloads 전달 파일의 독립 해시 검증은 아니다.** 기존 renderer는 VFR sparse-append이므로 29.97fps 시간 격자와 실제 패킷 수·Apple nominal FPS를 구별한다. 원본 전체 프레임 수 일치/동일 단일 실행 대조/편집기 재생은 OPEN이다.
- 보존된 진단 로그 범위(06:13:36~06:22:50 KST)에서는 resident 328.375~682.9375MiB, thermal nominal을 기록했다(`retained-252-resource-observations.json`). 전체 세션의 peak/메모리·발열 수락 기준 통과나 크래시 없음 증거로 확대하지 않는다. 0085 실패 시각(05:38)은 크기 제한으로 회전된 로그 범위 밖이라 원인 미확정이다. 다음 재시도 드라이버는 실패 직후 로그를 회수하도록 보완했다.
- 실패만 재시도 252-r2는 큐 실행 전 XCUITest 자동 조작 모드 초기화 timeout으로 중단됐다. named selector 실행/기능 재시도는 미실행이다. 드라이버도 응답 timeout으로 자체 종료했다. 기기 연결 및 암호 불필요 상태, 실패 실행기 종료를 확인하고 실제 앱을 foreground로 다시 연 뒤 252-r3 실행기를 준비했다. 원본/완료 결과·설정·소스는 변경하지 않았다(`remote-252-r2.log`, `retry-252r2-lock-state.json`, `retry-252-foreground-launch.json`).
- 252-r3도 실제 앱 foreground 복귀 후 같은 `Timed out while enabling automation mode`로 selector 실행 전에 실패했다. 자체 드라이버는 시작하지 않았고 테스트 프로세스 종료·lock 해제를 확인했다. 현재 자동 재시도는 사용자 기기 조치 대기다. iPad 화면을 잠금 해제하고 개발자 설정의 Enable UI Automation을 껐다 켠 뒤 재확인해야 한다. 설정이 꺼졌다고 단정하거나 앱 처리 실패로 분류하지 않는다(`remote-252-r3.log`, `active-unattended-run.json`).

- 실패 원인 재확인: 0074~0081 8개는 후보 250의 실패 항목과 후보 252 시작/종료 항목이 필드 전체까지 동일하며 252에서 재처리되지 않았다. 250 로그의 VAD 네이티브 저장 성공 직후 실패와 당시 `/var`·`/private/var` 상대 경로 증거 수집 오류를 구별했다. 해당 경로 계산은 후보 251에서 수정됐지만 재시도 검증은 남았다. 드라이버의 `failed_ids.issubset(initial_failed_ids)` 조건은 새 0085 실패가 추가되자 기존 8개 자동 재시도도 건너뛰었다(`failure-cause-252.json`).
- 새 실패 0085의 실제 내부 프로젝트를 별도 회수했다. VAD 음성 구간 319개·VAD 엔진 provenance가 저장돼 있고 manifest의 필수 파일 5개 크기/해시가 모두 일치한다(`failed-0085-native/`, `failed-0085-files.json`, `failed-0085-manifest-audit.json`). 큐에는 snapshot/완료 단계가 없으므로 **VAD 결과 저장→큐 단계 체크포인트 확정 구간**으로 실패 범위를 좁혔다. 정확한 exception은 미확정이며 원본 영상 손상으로 판정하지 않는다. 현재 Mac의 최신 iCloud 로그는 09-29 파일로 이번 10-01 실패의 근거가 아니다. 재현 시 저장 반환값·증거 수집 오류를 구분해 기록해야 한다.

- 대표님 요청으로 252-r4 재시도: 앱/config 1,864개와 test source 598개가 후보 252 해시와 동일함을 확인했다(`retry-252r4-source-check.json`). 08:14:33 KST 정확한 `TaptionUITests/RemoteControlUITests/testRemoteControlSession`이 실제 시작했으며 08:15:44 실패 재시도 버튼→활성 Pause/분석 중·새 running JSON을 확인했다(`remote-252-r4.log`, `rc-252r4-before-start/started.txt`, `queue-252r4-frozen-start.json`). 이전 완료 11개 필드 전체와 동결 설정 유지, 0074의 정상 음성 없음 완료를 관찰했다. 이는 진행 증거이며 나머지 8개나 출력 전체 통과가 아니다. 이번 실행은 앞서 통과한 Pause/Resume를 불필요하게 반복하지 않고 그 증거와 구별한다.
- 이어서 0075·0076도 자막 생성 완료했고 0077의 VAD 체크포인트가 확정됐다. 현재 총 14개 성공(기존 11개+재시도 3개), 재시도 잔여 6개·새 실패 0개다. 이전 완료 항목 필드 전체/설정 동등성은 매 회수에서 검사한다. XCUITest와 드라이버 세션은 각각 `88585`/`34086`, prefix `252r4`이며 실행 중에는 다른 기기 파일/UI 명령을 겹치지 않는다. 최종 named selector 결과와 추가 출력 회수는 아직 대기다(`unattended-252r4.log`, `active-unattended-run.json`).

- 최신 회수에서는 0077도 자막 생성 완료해 재시도 4개 성공·잔여 5개(전체 성공 15개)이며, 0078을 분석 중이다. 이전 완료 11개 및 동결 설정 검사는 계속 일치한다. 이후 수치는 활성 ledger를 따른다.

- 252-r4 중단: 정확한 RemoteControl selector는 시작했으나 `Test crashed with signal kill`로 종료됐다. 재시작 runner는 UI automation 초기화 timeout이었다. xcresult는 0 통과·2 실패 기록(해당 test crash 1개와 runner 초기화 오류 1개)이며 큐 실패 2개로 환산하지 않는다(`remote-252-r4-summary/activities.json`). 큐의 현재 보존 상태는 자막 13개·음성 없음 3개·paused 1개·ready 3개다. 0074~0078 5개는 이번 재시도에서 성공했고, 0079 분석 중단과 0080/0081/0085 미실행을 구별한다. 메모리 부족 원인은 미확정이며 현재 crash index에는 08:25의 Jetsam 기록이 없다.
- 별도 실제 복구 결함: 0079 VAD project proof가 `.tpwpeak.tmp-UUID`를 포함했다. Aggregate/source waveform writer는 temp/backup UUID 파일을 commit 후 정리한다. Store가 그 파일까지 durable proof로 검사하면 파일 정리 이후 복구를 거절할 수 있다. 후보 253은 소유 writer의 UUID staging만 수집/legacy 검증에서 제외하며 FCPXML·manifest·정식 분석/파형 검증과 경로 경계 검사는 유지한다. proof 수집 실패에는 Adapter가 stage/operation/error domain/code를 기록한다. 0085의 원래 실패 원인과 동일하다고 단정하지 않는다.
- 후보 253 집중 검사: Store 18개(새 staging/legacy 회귀 2개 포함)와 정확한 버전 checkpoint 1개를 실행해 **19 통과·0 실패·0 스킵**, 모든 `()` selector readback 일치(`focused-253-r1.xcresult`, `focused-253-selector-readback.json`). 임시 파일 제거 후 복구 성공과 정식 파일 변경/삭제 시 복구 거절을 각각 확인했다. Xcode 27 build-for-testing 통과, source/test hash 동결 유지, 직접 iPad 설치·readback `00.02.49 (253)` 및 launch 완료(`candidate-253-build-source-check.json`, `installed-253-readback.json`, `launch-253.json`). 실기기 legacy 복구·잔여 4개 결과는 재개 검증 전 OPEN이다.
- 드라이버 자동 재시도 조건도 수정했다. 실제 252 시작/종료 실패 ID(8→9)와 원본/수정 AST 조건을 비교해 수정본은 1회 재시도, 이미 재시도/실패 없음은 재시도하지 않음을 확인했다(`driver-failure-retry-regression.json`). 모든 항목 ID/원본 수 및 이전 완료 항목/동결 설정 검사는 유지한다. 이 검사는 Swift/XCTest selector 통과와 별개의 Python 조건 검증이다.

- 253 초기 실행 후 UI와 fresh running JSON은 관찰했으나 시작 시 추가한 진단 로그 복사가 CoreDeviceError 7000/NSPOSIX 60(무선 socket closed)로 실패해 드라이버가 중단했다. 기록상 총 성공 18개(자막 15·음성 없음 3), 나머지 2개이며 이후 실제 Pause→paused를 회수했다(`queue-253-frozen-start.json`, `queue-253-live.json`, `unattended-253-error.json`). RemoteControl selector는 349.43초 실행 후 quit 종료로 통과했다; 앱 처리 20개 완료로 해석하지 않는다. 원본/완료 생성물은 보존됐다. 큰 진단 로그의 전송 실패가 처리 실패로 번지는 드라이버 문제를 수정해, 관찰 실패를 별도 error JSON으로 기록하고 필수 UI/queue/출력 검증은 유지한다. 성공/고의 전송 실패 대조를 실제 함수 AST로 실행해 반환값/오류 기록을 확인했다(`driver-optional-log-regression.json`). 동일 후보의 253-r2는 남은 2개 재개를 위한 새 실행기만 준비한다.
- 253-r2: 실제 Resume→활성 Pause/분석 중·새 running JSON을 08:51 KST 확인했다. 이전 완료 18개 필드 전체는 보존됐으며 0081을 분석하고 0085는 대기 중이다(`rc-253r2-before-start/started.txt`, `queue-253r2-frozen-start.json`). 현재 세션은 XCTest `59490`, 드라이버 `46056`이며 active ledger에 기록했다. 0085 해결·남은 출력 회수·실기기 legacy 단계 재사용은 최종 증거까지 OPEN이다.

## QUE001U260 · 대기열 패널의 컴팩트 표시

- 구현: `BatchCaptionQueuePanelView.swift` 한 파일에만 국소 크기 보정을 적용했다. 제목 16pt, 본문/버튼 12pt, 보조 정보 9pt. 기존 테마의 글꼴 굵기·색·테두리·모서리를 재사용하고 전역 토큰은 변경하지 않았다.
- 표시 버튼 높이: primary/secondary 44→35.2pt, compactStep 36→28.8pt. 가로 표시 크기는 할당 너비의 80%(아이콘 44→35.2pt)이며 외부 최소 터치 영역은 44pt로 유지한다. 글꼴에는 배율을 곱하지 않아 정확히 2pt 감소한다.
- 패널/행 패딩은 사방 16→19pt. 기존 LazyVStack/수직 ScrollView를 유지하고 viewport에 테마 박스 및 콘텐츠 3pt 여백을 추가했다. 버튼 동작·접근성 식별자·큐 상태/설정 전달은 변경하지 않았다.
- `git diff --check`·문서 검사 및 Xcode 27 Device Debug 컴파일 모두 통과했다(`ios/Reports/QUE001U260/build-ui-debug.log`, BUILD SUCCEEDED/exit 0). 이전 동결 253의 1,864개 앱/설정 파일 해시와 비교해 이번 변경 소유자는 패널 파일 하나임을 확인했다(`source-scope.json`); 테마 토큰에서 도출한 크기는 `source-metrics.json`에 기록했다. 테스트를 새로 실행하거나 기기에 설치한 결과는 아니다. OPEN: 새 UI의 iPad/iPhone 실제 화면·스크롤·잘림·테마 및 터치 확인. 설치된 253 후보의 이전 UI 화면을 이번 변경의 증거로 재사용하지 않는다.
- 후속 QUE001E261 UI r5에서는 변경된 작은 글꼴/버튼·박스 목록을 전용 iPad 시뮬레이터에서 표시하고 실제 스크롤·카드 위/아래/삭제를 조작했다(`ios/Reports/QUE001E261/que261-reopened-eight-cards.png`, `cards-ui-r5.xcresult`). 실기기·iPhone·다른 테마 화면은 여전히 OPEN이다.

## QUE001U259 · 큐 UI 공통 스타일

- 새 불러오기/입력 선택 팝업과 큐 패널에 기존 팝업 텍스트 역할·카드 chrome·패딩 및 버튼 family adapter를 적용했다. Primary/Secondary 버튼과 compactStep 아이콘은 기존 표의 글꼴·박스·터치 영역·테마를 재사용한다.
- 후보 245의 실제 불러오기/입력 메뉴 화면 및 44pt 터치 영역은 확인했다(`osmo-twenty-245-r1-attachments/`, 메뉴 스크린샷과 접근성 트리). OPEN: 중복 패널 수정 후 큐 패널 화면·테마별·iPhone 크기 대조. 기능 실행 실패를 UI 전체 통과로 계산하지 않는다.
- 후보 247/249의 실제 단일 큐 패널은 기존 금색 테마와 공통 primary/secondary/compact 버튼으로 표시됐다. 249 시작 화면에서 Add/Start/Collapse/행 열기·이동·삭제의 44pt 박스와 공통 패딩·팝업 텍스트 어댑터 사용을 확인했다(`rc-249-before-start.jpg/txt`). 전체 테마·iPhone·실행 버튼 상태별 대조는 OPEN이다.
- 같은 UI 소스의 249 화면 트리에서 버튼 14개 박스가 모두 44pt 이상인 것을 기록했다(`queue-style-token-audit.json`). 251 복구 화면의 Resume 버튼은 91pt 폭에서 글자가 잘려 실패로 남긴다. 실행/일시 정지 시 2개 버튼 배치로 보완하고 새 화면을 대조한다.
- 후보 252에서 iPad 금색 테마의 Resume/Stop·Pause/Stop 각 140×44pt 프레임과 공통 글꼴·여백 유지, `이어하기` 한 줄 표시를 화면에서 확인했다(`rc-252-before-start.jpg/txt`, `rc-252-started.txt`). 그 외 테마·iPhone 화면 검증은 OPEN이다.

## ALL930R257 · 후보 커밋·TestFlight 검증

- 지정 시뮬레이터 9개 모음 775개 실행·통과, 실패 0·스킵 0. 모음별 실행 수: ScrubSurfacePromotion 25, ContentViewModel 637, EditorCanvasActions 6, EditorMode 9, SmartCutVideoExporter 2, TextInputNavigation 66, CommittedPresentationCoordinator 9, SilenceAddHitTarget 9, StaticSurfaceCoverage 12. 원본 xcresult·전체 selector·집계: `ios/Reports/ALL930R257/`.
- Xcode 테스트 종료 후 `simctl diagnose` 수집은 600초 timeout이었으나 테스트 runner와 xcodebuild는 정상 종료했다. 기능 소스 해시는 실행 전후 동일했고 임시 TRACE 코드는 0건이다. 문서·현지화 생성 리소스·언어 정책 검사 통과.
- 이전 iPad -O 측정은 `ios/Reports/BGT929P256/r8/ip-r8.jsonl` 등에 보존한다. r8 목록 갱신은 병합 약 3.2 ms, 삭제·추가 약 2.7 ms, 구조 편집 약 4.5~5.4 ms였으며 이번에 실기기 재측정하지 않았다.
- Claude 검증 wrapper는 읽었으나 CLI가 없어 caveman·ponytail 활성화 불가; Codex가 직접 검증했다. GitHub main은 `protected=false`; 보호/rules 상세 조회는 계정 요금제 제한으로 403. 기존 원격 SHA의 status/check run은 0건이다. 설정 우회는 하지 않았다.
- 후보 소스 `677f74d0250dcee4d766902aee5369567035d132`를 기존 미푸시 2개 커밋과 함께 `origin/main`에 푸시했다. 후보 SHA의 status context·check run·Actions run은 모두 0건이며 CI 통과를 뜻하지 않는다. `.kiro/`는 스테이징에서 제외했다.
- Xcode 27 archive/export/upload 완료. 아카이브와 IPA에서 `com.taption.studio`, `00.02.39 (243)`, 후보 SHA를 확인했고 서명·ZIP 무결성 검사도 통과했다. IPA SHA-256: `4fe408621535b27feaed2b9ef629361252f29cf045bf5e977bfbeea872c287d8`.
- ASC delivery `ff953000-5651-455a-8d03-aa0d9c3c8c56`: `VALID` / `INTERNAL_ONLY`. API와 실제 Chrome 화면에서 Internal의 67개 빌드 중 243·테스터 1명·테스트 중 상태를 확인했다. 테스터 행은 `설치됨 00.02.39 (243)`으로 표시됐다. 서버 표시만 확인했으며 독립적인 기기 설치 출처·실행·동작 검증은 OPEN이다. 증거: `ios/Reports/ALL930R257/asc-readback-243.json`, `browser-readback.md`, `archive-readback.json`, `ipa-readback.json`, `upload.log`.
- OPEN: `CLP929R254`, `EDX929B255`, `KBD928R252`/`KBD928V248`, `CLP928R251`, 편집 중 재생 후 키보드·캐럿, BGT 행 모양·분할/무음 삭제 재측정, 스마트 컷 AUDI_A6 4K HEVC 10-bit/B-frame 실측과 사진/QuickTime/FCP 재생·자막 트랙 확인. 신규 후보 기기 설치·실행도 별도 게이트다.

This file holds open physical and listening gates. Read the live version in `ios/Taption/Core/Common/AppVersion.swift`, the active release note, and current device/App Store state before identifying a candidate. Candidate-specific results belong in `ios/Reports/`; Git retains previous build diaries. A simulator test, archive, developer install or static screenshot does not close a physical behavior gate.

## Current priority

1. `PAD927A007`: independently confirm build 243 TestFlight-client installation origin/version and launch on the paired iPad. App Store Connect processed 243 as `VALID`/`INTERNAL_ONLY`; API and browser confirmed Internal visibility with one tester (`ios/Reports/ALL930R257/asc-readback-243.json`, `browser-readback.md`). The tester row reports installed `00.02.39 (243)`, but this server observation does not close physical readback, launch or behavior gates.
2. `NSF922V001` / `VAD922U240` / `VAD921D001`: exercise the owner's original Photos project through filter intent, VAD Start/Start All, completion, Off/reapply, save/reopen, playback, crash and peak memory. Complete the 12-input Photos/Files menu, cancellation, retry and project-switch observations. Synthetic 20-second and 1,250-second results remain separate evidence.
3. `NSF922L002`: listen at equal volume for speech-ending loss, muffling and metallic artifacts. The 406-output matrix and 42 Photos PCM-parity outputs are numerical/source-route evidence; default raw5 previously had three WebRTC/combined quality failures. Evidence: `ios/Reports/NSF922V001/` and `ios/Reports/ALL922P002/`.
4. `VAD922P240` / `TMP908P001` / `PV-006`: measure direct-touch/trackpad visible synchronization and editor-playback CPU on representative iPad media. The panel is 120 Hz; 240 Hz is the synchronous input budget. The previous normal-playback probe observed 30 fps, zero video drops and CPU p95 64.2%, not actual display latency. Open the saved recovery copy in the Mac app separately.
5. `BGR920A001` / `AVS920D001` / `HLP908G003`: verify background/lock render recovery, real 44.1 kHz A/V content and native Help playback/interaction on the actual devices. Focused XCTest and Help frame generation do not close these.

## Admission rules

- Bind physical evidence to exact app version, build and source SHA. Record TestFlight visibility, device installation/origin, launch, runtime, direct touch, output and audio listening separately.
- A zero-test run, unavailable fixture, locked device, denied permission or unavailable UI automation is an unmet prerequisite, not a product PASS or FAIL.
- Before changing source after a device failure, reproduce and classify on the same candidate. Proof definitions live in `docs/quality_validation/VALIDATION.md`.

## Approved integration verification gates

- [ ] `AVD917A001`: 자막입힌 영상 내보내기 A/V 싱크 드리프트 — **소스 구현은 완료**
  (`BurnedSubtitleVideoExportRenderer.swift:987·1027·1174` `compositionAudioHasNonUnitScale`,
  비단위 스케일 시 AAC 재인코딩 강제). 남은 것은 실기기·측정 게이트다.
  1. 설치된 빌드에서 215와 동일 프로젝트(133 clips)를 내보내 A/V 싱크 육안 확인.
     ~~2026-09-17 블로커: iPad 저장 공간 약 356 MB 부족 — 설치 불가~~
     **해소 (2026-09-17 22:1x)**: Debug 앱 **944 MB가 정상 설치**되고 기기 테스트가 실행됐다
     (`ios/Reports/DEV917P1/device-verification-20260917-2205.md`).
     다만 표면 오류 `IXRemoteErrorDomain 7 / CoreDeviceError 3002`가 **저장 공간 부족**에서도 나온다는
     사실은 그대로 유효하다 → 오진 주의. 진단 시 `device-run-summary.md`(07:40)를 현재 상태로 인용하지 말 것.
  2. export 로그의 `source_audio_preservation_policy`가 `reencode_edited_audio_aac`로 바뀌고
     `audio_copy=28.71 ms`가 사라지는지 확인(패스스루면 수십 초 걸릴 AAC가 28ms일 수 없다).
  3. **Δ 측정 미완료**: Δ = `|mediaDur − audioTrackDuration|`. 대표님 Photos 원본
     (`E92B7E37-…`, 약 21분) 1개에서 트랙 duration 2개만 읽으면 확정된다.
  4. **잔차 측정 미완료**: 재인코딩 경로도 잔차가 0이 아니다 — 통제실험 scale 0.998→+0.059 ms/s,
     1.05/0.95→+0.788 ms/s. 실자산 규모는 미측정(1250초 외삽 시 0.07~1.0초).
     **"완전 수정"으로 보고하지 않는다.**
  - 측정 도구: `~/.workbuddy-ai/skills/taption-export-av-drift/` (`probe2.swift`, `av_offset.py`, `make_clicks.py`).
    드리프트 프로파일 `offset(T) = (T / mediaDur) × Δ`.
  - AV1/WebM 경로는 영향 없음(이미 LPCM 디코드).
  - 롤백 경계: `BurnedSubtitleVideoExportRenderer.swift` 1개 파일.

- [ ] `RFR913A001`: 새 후보에서 저장 중 연속 자막 편집의 dirty 상태, overlay 전체 취소 후 저장/재열기, 프로젝트 전환 중 저장, 백업 실패 시 기존 프로젝트 보존을 실기기에서 확인한다. 클립 1/10/100/300개 메타데이터 회귀 테스트는 성능 측정이 아니므로 실제 지연·메모리·thermal은 별도 측정한다. 집중 증거는 `ios/Reports/RFR913A001/summary.md`; 이번 작업에서는 실기기 설치·TestFlight 업로드를 수행하지 않았다.

- [ ] `HLP908F001` / `HLP908F002`: 네이티브 도움말 4개 탭, 홈~도움말 항목, 개별 동작, 클립 편집모드와 기존 법률 문서 접근을 iPad 가로·세로 및 언어·테마별로 확인한다. 시뮬레이터의 탭 전환 실행과 화면 방향/전체 픽셀 적합성은 구분한다. 첫 가로 방향 요청의 실패 원인은 확정 전이며, 실제 UI 12fps 기록 재생은 별도 미완료 항목이다.

- [ ] `TMP908H001`: 클립 순서 미리보기 중 다른 위치로 탐색한 뒤 lift/settle 시 현재 프레임을 유지하고, 명시적 취소 시 진입 프레임으로 복원하는지 새 iPad 후보에서 확인한다. 집중 테스트 2개 통과는 실제 영상·터치·저장/재열기 증거가 아니다 (`ios/Reports/TMP908H001-sync-checkpoint.md`).

- [ ] `TMP908J001`: 새 후보에서 최대 지연 샘플의 프레임·노드 수·모드 로그와 실제 화면을 대조하고 작업별 240개 이상의 전체 표시 지연을 재측정한다. 기존 iPad209 로그 수집/전면 실행은 새 소스 설치·실기기 동작 PASS가 아니다. 컷 후보 1.3.4의 정확도·cold 7·3-slice 봉인은 완료됐지만, 실제 후보 설치·화면·동작은 별도 미완료다.

- [ ] `TMP908G001`: 새 후보에서 cache revision 교체 중 파형 잔상, 키보드 mode/session 변경·빈 취소 후 반복 종료, 정상/취소/다중 터치 가위 hold를 확인한다. Simulator의 0.8초 hold 두 번 원복은 실기기 증거가 아니다.
- [ ] `TMP908G001`: 컷 선완료 후 ETA, 편집 충돌 후 최종 STT 발행, passive prewarm 대기·취소·재개를 실제 미디어와 정상/발열 상태에서 확인한다. 정책 테스트는 진행 중 ML 커널의 양보를 증명하지 않는다.
- [ ] `HLP908F009`, `HLP908G003`: 영어 blue 실제 UI 15개 시퀀스와 향후 생산할 한국어 blue 시퀀스의 네이티브 기록 재생을 실제 iPad에서 검증한다. 직접 입력 정지·다시 보기·역탐색·백그라운드·동작 줄이기·VoiceOver와 전체 UI 표시 간격을 확인한다. 2026-09-22 시뮬레이터 집중군 769/769 및 15개 번들 시퀀스 구조 통과는 실기기 표시 증거가 아니다. 캡처가 없는 영어 13개·한국어 28개와 다른 언어/테마는 승인된 드로잉/번역 폴백을 사용한다. 재생 기록과 실제 편집기 터치 실행을 구분한다.

- [ ] `CUT908E001` / `CUT908E002` / `CUT908E003` — Candidate 1.3.4 is sealed separately; on a new candidate device:
  verify exact cut seams, silence removal,
  three-second limit, short residual gaps, unchanged real text/IDs, Undo and
  save/reopen on the iPad project. Read-only device evidence and 117 passing
  final integration tests are in `ios/Reports/CUT908E001/summary.md`.
  Source implementation is complete; no device project was overwritten.

- [ ] `VAD908D001` — Physical iPad/iPhone: Original/Filtered audition at the same
  playback position, first-preview generation/cancel, all-Off original fallback,
  VAD-only and combined-run filtered input, stop/project switch during filtering,
  persisted final selection/reopen and VoiceOver. The separate Run/Apply/Bypass
  controls are removed; VAD start commits enabled filters. Focused simulator tests:
  23 executed/passed, 0 failed/skipped; `ios/Reports/VAD908D001/summary.md`.
  No new device installation or TestFlight upload for this source.

- [ ] `NSF908C001` / `NSF908C002` — New candidate physical iPad/iPhone proof:
  independent engine switches and 1...10 controls (factory 5), disabled controls,
  saved draft/reopen, WebRTC → Clear Voice real-speech listening, cancellation,
  VAD-start application/original comparison and VoiceOver; measure memory and thermal behavior.
  Source tests and simulator controls passed separately; details and historical
  harness failures are in `ios/Reports/NSF908C002/summary.md`. No changed-source
  physical install or TestFlight upload was performed for this request.

- [ ] `RFR908A001` — Independently establish device-side embedded source/hash. Archive/export/upload,
  processing and Internal build/tester visibility are proved in the active
  release note. iPad version readback and launch passed. The newer device-specific
  TestFlight installation record now matches iPad209; see
  `ios/Reports/SYN908B001/testflight-device-readback.md`. The download-button
  interaction was not observed.
  Developer direct installation is not a substitute. Verify stopped scrub
  centering, stable playback selection and rapid alternating input separately;
  focused tests do not establish physical motion or the 240 Hz budget.

`DEP908A001` requests a developer checkpoint installation of the current partial
implementation, not completion of the entire batch. The active release note
owns its candidate label; exact commit, signed build, install, readback and
launch evidence belong in the device handoff. TestFlight upload is outside this
cycle. Unfinished production synchronization, detector correction and recovery
output remain in `temp.md` and cannot be closed by installation.

- [ ] `DEP908A001` — Independently read the installed device-side embedded
  source SHA/executable hash; built-bundle provenance and installed version
  readback are separate evidence. Historical developer installation/launch
  results are in `handoff/00.02.06-208-20260907T160929Z-DEP908A001/summary.md`;
  physical interaction and TestFlight origin remain unproved.

The related implementation remains open in `temp.md`; these checks require the
finished candidate and are not evidence that its source is complete.

- [ ] `SYN907K001` — First silence I (including frame zero), ordinary shrink
  with a separate remaining silence, adjacent persisted gaps, Undo/Redo and
  save/reopen. Check subtitle-canvas pan removal without losing boundary or
  qualified long-press editing, relocated clip-canvas pan, native vertical
  subtitle browsing, tap-only navigation and portrait/landscape layout.
- [ ] `CLP907K005` — Card/subtitle/editor/player/all-canvas bidirectional
  exact-frame navigation, centered card, rapid alternating selections, default
  previous/next and entry-reset Move toggle, hold reorder, one-confirm save/Undo
  and cancellation. Record full callback-to-all-surface state for at least 240
  samples per operation: maximum 4.167 ms and zero overruns are the target,
  not a current result. Measure visible display and decoder latency separately.
  Include partial-viewport clips, gaps, source-cache identity, VAD placement,
  normal/confirm/cancel restoration and GPU-disabled fallback; path reuse in a
  synthetic renderer test does not prove physical pixels or the complete budget.
- [ ] `DUP907K002` — Compare original video frames around suspected cuts;
  retain true cuts and repeated speech. Verify each aligned word is owned once,
  VAD supports speech alignment without confirming visual cuts, uncertain text
  remains reviewable, and only a separate recovered project changes. Verify
  combined STT/cut ETA under either completion order and unknown estimates.
- [ ] `PLY907K003` — Simulator source-focused proof is 88 executed/passed with 0 failed/skipped; physical UIKit touch/keyboard hold, additional contacts, cancellation,
  focus/mode/scene changes and redundant play/pause requests must leave no
  repeat running and allow normal use without restarting the app. Pure press
  policy tests do not prove UIKit multitouch cancellation.
- [ ] `THM907K004` — Simulator resource-policy proof is included in the 88 passed tests; repeat editing/navigation under nominal and sustained
  elevated thermal states; verify background analysis pacing, cancellation and
  staged recovery without starving foreground playback or editing. Record
  actual thermal state and full input latency separately from worker counts.

## Earlier source-complete device gates

- [ ] `CLP907H003` — On an iPad candidate containing the fixed global-coordinate
  Clip Edit lower pan lane, compare footer-scrollbar and lower-lane forward/back
  drags using real video with enough clips to overflow the viewport. Require no
  alternating old/new positions, no release jump, and a usable next gesture
  after cancellation; cover portrait and landscape. Simulator A/B removed the
  reproduced oscillation (`ios/Reports/CLP907H003/summary.md`); candidate install
  and distribution evidence do not close the physical-motion gate.

- [ ] `SGTR907A01` — On iPad with the original restored subtitle project,
  change a subtitle boundary beyond the snap/no-op range and release. Require
  the new length to remain, with text/UUID preservation and single-step
  Undo/Redo/save/reopen; confirm no stale projection blocks the commit.
- [ ] `NV9K6M2Q4V` — On iPad, open local video without an existing saved
  project, use VAD > Noise Filter > `실행`, and verify project preparation,
  progress/stop, ready/apply and audible original/filtered comparison.
- [ ] `PV9K6M2Q4V` — On iPad, open custom theme colors and confirm the editor
  preview fits an iPad portrait canvas without clipping, with immediate color
  changes and working fit/zoom controls; keep touch and VoiceOver separate.

- [ ] `CA9S6M2Q8V` — On an admitted iPad candidate containing the batched
  automatic-cut refinement and motion-safe temporal verification, replay the
  annotated actual car video and the original long 4K source. Compare cut
  frame/pixel truth, progressive timeline updates, cancellation/restart,
  peak memory, elapsed time and sustained thermal behavior against baseline.
  Record the automatic/concurrent route separately from the unchanged sealed
  manual route; Mac host benchmarks and simulator XCTest do not close this gate.

- [ ] `AC9E6R2M4V` — On an admitted build containing the stale continued-task
  guard, run VAD + Auto Caption + Cut Analysis on iPad and keep the app in the
  foreground through completion. Require all three stages and the combined run
  to finish with zero failures, then wait past the previous expiration window.
  A late task from another identifier must log
  `continued_analysis_stale_task_ignored` or
  `continued_analysis_stale_expiration_ignored` and must not replace the
  successful system banner with `작업 실패`.

- [ ] `PIRE827B02` — On iPad with a representative saved multiclip project,
  submit one mixed edit-command batch, confirm preview/apply pixel parity at
  every reported boundary frame, one-step Undo/Redo, autosave reopen and SRT/
  FCPXML export parity; separately record stale-envelope rejection and current-
  session logs. Local package/build proof does not close this physical gate.

- [ ] `UI9S5T2Q8K` — On iPad, traverse every Settings category with all built-in
  theme families and one custom palette. Confirm shared text, button, slider,
  popup and dropdown geometry is unchanged while foreground, fill, border,
  selected, disabled and destructive colors update immediately; separately
  verify touch targets, clipping, Dynamic Type and VoiceOver.
- [ ] `UI9N5T2Q8K` — On iPad, inspect Auto Caption > Noise Filter with every
  built-in and custom theme: segmented selections, slider, action buttons,
  disabled states, text contrast, padding and touch targets must match the
  shared settings UI.
- [ ] `UI9A5T2Q8K` — On iPad, inspect Settings > AI > Provider, Subtitle
  Learning and Correction Notes with every built-in and custom theme: button
  fills, selected states, text size/color, padding, contrast and VoiceOver
  labels must match the other settings categories.
- [ ] `AC9L4F2Q8K` — Re-run Auto Caption on iPad with the same representative
  video and correlate one request/generation across current-session app and
  console logs. Generated subtitle count, stage terminal state and the final
  top notification must all report success; cancellation and replacement-run
  behavior remain separate observations.
- [ ] `AF9R6M2Q4V` — Install and read back an exact candidate containing the
  Auto Caption audio-window recovery fix, then rerun the reported
  1,269.1679-second NLE source while Cut Analysis, foreground subtitle editing,
  playback, background/foreground transitions and thermal changes are active.
  Require `canonical_pcm_window` extraction, a successful terminal state and
  preserved published captions; if extraction still fails, bind the structured
  stage, route, attempt, reader/writer status and underlying domain/code to the
  current-session app and console logs.

- [ ] `CUT907B001` — On iPad with representative real media, run Auto Caption
  and Cut Analysis together. Require each confirmed cut boundary to appear on
  the timeline before analysis reaches its terminal state, then require subtitle
  alignment to run exactly once only after both jobs succeed for the same
  request. Separately exercise cancellation, component failure, request-ID
  replacement, project switching and a conflicting manual subtitle edit; none
  may apply a stale boundary or deferred alignment result. Preserve frame truth,
  Undo, save/reopen and rerun behavior. The existing 7/7 physical runtime
  comparison does not close this full-app touch/render gate.

- [ ] `TF7I9P2D4V` — Build `00.02.04 (206)` remains `VALID`, attached to the
  Internal group and visible as `테스트 중`. The iPad TestFlight-client lane is
  complete under `ios/Reports/REL907E001/`: client installation, exact
  version/build readback and launch are separately evidenced. Complete the same
  TestFlight-client download/install, version/build readback and launch on the
  paired iPhone; the finished iPad lane does not close the iPhone lane.

## Admission and evidence rules

- Bind every run to one exact app version, build and embedded source SHA.
- Record TestFlight-client visibility, installation/readback, launch,
  current-session app log, console log, direct touch/render, output/performance
  and each device as separate evidence classes. A developer-signed install is
  never TestFlight-client installation evidence.
- Physical XCUITest is owner-approved for automatable gates. Owner-finger feel,
  visual pixels, VoiceOver, Dynamic Type, audio quality, output readback,
  sustained performance and thermal behavior remain separate observations.
- A zero-test run, unavailable fixture/account/runtime, denied permission,
  locked device or disabled UI Automation is an unmet prerequisite, not a
  product PASS or FAIL.
- After a device failure, reproduce and classify it on the same candidate before
  changing source, bumping a version, rebuilding or uploading.
- Completed and superseded run details belong in `ios/Reports/`, `handoff/` and
  Git. Keep this file limited to the unchecked outcomes below.

## Candidate 172 cold-timeline performance blocker

- [ ] `RC8Q4N2V7P` On the next admitted candidate containing the
  cold-timeline fix, rerun the 1,000-subtitle profile with the same subtitle and
  clip counts and 24 stage samples. Require p50/p95/max/count, p95 and max at or
  below `4.167 ms`, nominal thermal state, exact version/build/SHA readback,
  save/reopen frame truth and separate owner-visible motion proof. Compare with
  the preserved build-172 failure under
  `ios/Reports/BetaDeviceTest/RC8Q4N2V7P-ipad-1000-cold-b6a949489/`;
  do not re-upload build 172 or replace physical timing with Simulator timing.

## Candidate 173 fixed-center D3 performance blocker

- [ ] `D3R38R4N2Q` After the measurement/repair owner is admitted,
  rerun the reduced 0 / 50 / 100 in/out diagnosis and full 44-scale physical
  sweep on one exact candidate. Require the release performance budget,
  fixed-center model projection, retained-layer offset readback, visible pixels,
  compositor acknowledgement, actual touch and player timebase. Compare against
  preserved baseline `TG8R4N2Q7V-full-783980180-r1`; alpha-harness or
  zero-test attempts do not close the gate.

## Candidate 168 and PV-007

- [ ] `IP9D4M2Q7T`, `RS8P7V2K4M`, `CR9L4Q2K7M`, `CT9M4Q2K7P`,
  `RH9M4Q2K7P`, `CS9M4Q2K7P`, `PW9M4Q2K7P` Validate exact candidate
  `cc72f7ad20e513d0243ffd903271491a625a91a0`, version `00.01.67`, build
  `168`. Archive, signed IPA identity, upload, App Store Connect `VALID`
  processing and Internal-group association are already complete and must not
  be repeated for this gate.

  - TestFlight visibility: record whether build 168 appears in the TestFlight
    client on each target device.
  - Install/readback: install that binary and independently read back bundle ID,
    version, build and full embedded SHA.
  - Launch: record a separate successful or failed app launch result.
  - Logs: capture the current-session app log and console log separately and
    bind both to the installed identity.
  - Direct touch/render: run the PV-007 Clip Edit flow with real media. Verify
    thumbnail swiping from both thumbnail and subtitle areas, immediate and
    stable thumbnails, the moving-state red border only after promotion, clip
    cells directly below playback, the first owned subtitle under each clip,
    reorder/reset/confirm behavior, and the forced Top playback-widget position
    restoring the stored position on exit. Record p50/p95/max/count separately
    for the 240 Hz input and 120 Hz presentation budgets.
  - Device comparison: record 12.9-inch iPad Pro and compact-width iPhone results
    independently. The iPad cycle does not close the iPhone or owner-finger gate.

## Clip Edit NLE project-cache and 240 Hz matrix

- [ ] `CN8L4E2Q7V` Validate the first explicitly admitted candidate
  containing the source-complete Clip Edit projection-cache pipeline.

  - TestFlight visibility: record the admitted build's client visibility on the
    12.9-inch iPad Pro and compact-width iPhone separately.
  - Install/readback: independently record bundle ID, version, build and full
    embedded source SHA on each device; do not infer installation from upload or
    TestFlight visibility.
  - Launch: record one clean launch on each installed identity as its own gate.
  - Cache artifact: run combined Auto Caption through final Cut Analysis, save
    the project, and prove the manifest plus gzip payload exist under that
    project's managed `.assets/` directory. Reopen the saved project and bind
    `nle_clip_edit_projection_cache_saved`, `hydrated` and `consumed` events to a
    validated project-asset hit; a stale/corrupt asset must log a canonical
    rebuild without damaging FCPXML/SRT.
  - Current-session logs: capture app JSONL and console logs separately. During
    sustained dragging require `nle_clip_edit_input_latency` and
    `nle_clip_edit_presentation_latency` p50/p95/max/count, input p95 and max at
    or below `4.167 ms`, presentation p95 and max at or below the device's
    visible-frame budget, zero timeline/composition rebuilds inside pointer
    callbacks, and no more than one player rebuild after each settled lift.
  - Direct touch/frame truth: on the representative iPad project and a compact
    iPhone project, verify select-to-playhead, continuous middle-to-last and
    last-to-middle-to-last moves, subtitle/waveform materialization on lift,
    reset, cancel, confirm, Undo and save/reopen. For a caption crossing a
    deleted clip, verify exact clip-boundary splitting, deletion of the owned
    piece and frame-exact retained pieces on both sides.
  - Device comparison: report iPad and iPhone cache hit, drag metrics, touch
    behavior, frame results, memory and thermal state independently. Simulator
    and generic-build PASS do not close either physical lane.

## Fixed-build project recovery

- [ ] `AV8I4Q2K7M` Install and read back a candidate containing the completed
  missing-media recovery fix; build 166 proves only the old failure. On iPhone,
  reopen the reported AV1-origin project, recover a uniquely matching readable
  source from its authorized companion folder, verify ambiguous or missing
  matches fail closed, confirm playback and touch behavior, and capture the
  fixed-build runtime log. Keep TestFlight visibility, install/readback, launch,
  log and direct AV1 playback observations separate.

## Auto Caption physical matrix

- [ ] `CE9R6M2Q4V` On an exact installed candidate, start Auto Caption, Cut
  Analysis, speaker recognition, translation and VAD individually, then keep
  playback and seeking active while editing subtitle text and timing. Require
  the popup to stop intercepting editor input after dispatch, immediate visible
  edit publication, no edited-field overwrite from late or out-of-order job
  completion, per-subtitle conflict rejection, independent cancellation and
  failure handling, one-step analysis Undo that preserves foreground edits,
  save/reopen fidelity, current-session app and console logs, p50/p95/max/count,
  thermal and VoiceOver evidence on iPad; verify compact iPhone separately.

- [ ] `BGA0902A01` On an admitted candidate containing the `1.3.3`
  runtime, restore the physical-XCUITest prerequisite and run STT, VAD, Cut
  Analysis, speaker recognition and automatic translation as five separately
  attributable background sessions. Start each operation in foreground, move
  the app to background before completion, wait for an exact terminal state,
  return to foreground and read back the published result plus save/reopen
  persistence where applicable. Bind app JSONL, current console log,
  version/build and source provenance to every run. Distinguish cancellation,
  background expiration and component failure; require CPU-safe background
  routes, reject stale or duplicate completion and partial publication, and
  satisfy required model, media and permission prerequisites before assigning a
  product verdict.

- [ ] `BG29L6Q8R4` On an exact installed candidate, select Large Multilingual
  as STT1 and Large V3 Turbo as STT2, start Auto Caption on representative
  long-form media, then background the app immediately after recognition
  preparation starts. Bind the iCloud app log and console log to the installed
  version/build/SHA. Require STT2 selection to preserve the STT1 prewarm, no
  `continued_analysis_expired` or recognition cancellation, Auto Caption
  completion, and generated-cue persistence after foreground, save and reopen.
  Current source and Simulator evidence does not close physical-iPad background
  behavior or distinguish user cancellation from system expiration.

- [ ] `BA8K4M2Q7W`, `VAD18MID50`, `VAD18DLMID`, `AC18LOGBUG`,
  `AC18POWER0`, `AC18CUTZER` Run one admitted-candidate Auto Caption matrix on
  physical iPad and compact iPhone.

  - Power: prove STT2 Cross-validation starts on battery without a battery
    prompt, while standalone, combined and automatic Cut Analysis refuse on
    unplugged/unknown power without creating a job or changing stored precision,
    existing progress or cut boundaries; connect the charger and prove start.
  - VAD: with a real gap, verify the shared boundary, persistence and DL-first
    or canonical integer-frame midpoint provenance.
  - Language/restart: run the 8-second English `Welcome to Taption` fixture with
    Automatic and English first in device Languages, then explicit Korean;
    stop and immediately restart, and prove the last cue never exceeds media end.
  - Logs and results: bind current app/console logs to installed identity and
    record iPad and iPhone outcomes separately.

## Editor and runtime physical matrix

- [ ] `DB31PHY001` Install and read back one candidate that contains the
  `DB31ALL001` fixes, then bind all evidence to that exact identity.

  - On the physical iPad, split a subtitle with a leading silence gap and type
    the first character directly into the gap through both software-keyboard
    and retained/hardware-keyboard paths. Require a new subtitle UUID, matching
    focus and selection, one canonical commit, one Undo, save/reopen fidelity,
    and no new duplicate-key/precondition crash report.
  - Re-run the 1,269.1679-second NLE source. Require the terminal event to
    distinguish `cache_cap`, filesystem, reader/writer, cancellation and input
    failures, including generated bytes, cap, writer/reader state and underlying
    domain/code. Rapidly reopen/change source and prove stale/cancelled
    generations cannot overwrite the latest state or cache.
  - With the representative large subtitle document, measure reconciliation
    p50/p95/max and dropped-frame/thermal impact of duplicate-ID validation;
    reject any regression outside the 240 Hz interaction budget.

- [ ] `OV31PHY001` On the exact `00.01.78 (180)` candidate, verify the
  edit-mode subtitle preview during fast playback and timeline search.

  - On the physical iPad, run `x2` and every faster supported playback rate
    across dense cue boundaries and gaps. Require exactly one complete active
    subtitle, immediate gap clearing, live authored-line-break updates and zero
    stale or stacked preview rows.
  - Scrub rapidly in both directions while editing. Require every intermediate
    cue to follow the canonical search frame and the final frame to hand back
    to the committed selection without a delayed refresh.
  - Record subtitle-refresh p50/p95/max/count against the 240 Hz `4.167 ms`
    interaction budget, plus dropped-frame and thermal state, a screen
    recording, current app/console logs and exact install identity.

- [ ] `LOG6P4N8Q2`, `LE9K4M2Q7V`, `ST18RIPBLK`, `ST18BOUND0`,
  `CR8M4Q2K7N`, `MV19K2Q7R4`, `CA9R2M7K4Q`, `SE8M3Q7K2R` On one admitted
  physical-iPad candidate with representative media, record install/readback,
  launch, current app/console logs and direct touch/render evidence separately.

  - Reproduce the named clip cut, dissolve, subtitle ripple/duration, black-tail,
    move reversal, Special-button movement, playhead/highlight, chapter/time
    popup, fullscreen seek and original-source fullscreen flows. Require exact
    projected/canonical frames and synchronized visible surfaces.
  - Re-run pinch, scrub, selection, timing edit, text edit, Undo and host
    recreation for the repaired viewport-box, shared-clock/seek-settle and
    mounted-consumer paths. Require zero genuine Contract 15, frame-sync or
    mounted-consumer failures in the bound logs.
  - For the 3840x2160 59.94 fps subtitle fixture, verify equal-delta following-
    subtitle movement, selected-only duration change, backward-crossing
    rejection, same-callback publication, save/reopen, one Undo and zero-valued
    waveform samples throughout the generated black tail.
  - In Clip Edit, verify `middle -> last` and `last -> middle -> last`, then
    confirm/cancel, clip/caption/waveform/Undo/save truth and sustained drag
    performance. Record p50/p95/max/count, peak memory and thermal state.
  - Drag both visible clip-boundary arrows and prove frame-exact live trim with
    one release commit; keep the transition handle a separate action.
  - Verify the subtitle-style footer exports exactly transparent subtitle-only
    MOV and subtitle-plus-video output, including dismissal, save/apply,
    localized status, progress, cancellation, error behavior and final files.

## Source-frozen TP8 and current-tree render pass

- [ ] `SF8K4M2Q7P`, `SD8K4M2Q7P`, `AD8K4M2Q7P`, `IS8K4M2Q7P`,
  `PR8K4M2Q7P`, `CT8K4M2Q7P`, `VB8K4M2Q7P`, `PO8K4M2Q7P`,
  `SP9G4M2Q7R`, `DV9G4M2Q7T`, `SL9T4M2Q7P`, `AF9T4M2Q7P`,
  `ZF9K4M2Q7P` Run one source-frozen UI pass on a freshly installed and read-
  back candidate, recording iPad and compact-iPhone results separately.

  - Project open: screen-record the first visible subtitle frame and prove it
    already matches the settled saved style without an oversized flash.
  - Factory reset: verify exact Subtitle Style, Auto Caption and Settings values,
    including background width `20`, reset versus My Defaults/existing project,
    highest-quality eligible STT1 selection, repeated fresh runs and model
    selection.
  - Prefix and transition: verify 150% prefix/body spacing across preview,
    fullscreen and both export routes; verify fixed transition-popup geometry,
    semantic colors, new hard-cut defaults and exact video/audio preview/export.
  - System/project controls: verify hardware and widget volume synchronization,
    stale-panel/route changes, Project Browser trailing Edit swipe, title/memo
    save/cancel/reopen and iPhone/iPad card layout.
  - Render/touch audit: compare equal top-rail visual gaps, body-only divider,
    one-step slider endpoint controls, pan-invariant subtitle arrows and
    zoom-invariant subtitle fills during a continuous `100% -> 0% -> 100%`
    pinch. Preserve exact hit targets and record screen evidence.

## Storage, fixture and Cut Analysis physical matrix

- [ ] `TC9M4Q2K7P`, `CS9D4M2Q7P` On one admitted iPad candidate, inventory
  every app-owned temporary-storage class before and after Clear Cache. Record
  logical, allocated and reclaimable bytes plus file counts by owner; prove the
  E5RT root is removed or honestly deferred, the filesystem rescan agrees, and
  iPadOS Documents & Data is observed again after its accounting refresh.
  Preserve installed Whisper models, projects and active work, and separately
  record 240 Hz editing, export throughput, memory and thermal results.

- [ ] `VC9M4Q2K7P`, `CF9R1M2Q7P` On the same admitted iPad, use the exact local
  fixture `taption_test_sample_자막입힘.MP4`, bind its checksum to the installed
  bundle/version/build/SHA, UI actions, requested/effective language, app JSONL
  and console log, and repeat Auto Caption plus Cut Analysis. Read back cue
  timing against speech/burned subtitles and require the red-to-green split and
  persisted boundary at first-changed frame `90`, not recovery frame `91`.

- [ ] `CR9V4M2Q7W`, `VH8T5M2Q7N`, `VD8T5M2Q7N`, `PL8R4M2Q7V` On the final
  admitted candidate, separately read back the app identity and run Cut
  Analysis with the canonical sealed runtime. In Help > Detailed Version on
  iPad and compact iPhone, prove the exact rendered order `App Information ->
  Packages -> Libraries`; the App rows `App Version -> Build -> Source Commit
  -> Date`; every manifest dependency partitioned once; LoRA and DL under
  Libraries; no visible Done button or reserved trailing control; left-aligned
  title, scrolling, scrim-tap dismissal and accessibility Escape. After the PL
  inventory prerequisite is complete, also prove every shipping component
  appears exactly once, nonshipping build/test tools remain in their labelled
  subsections, and installed-candidate values remain selectable and readable.

- [ ] `CO9P4M2Q7X`, `AR9M4Q2K7P` After corpus admission and source/runtime
  parity pass, run the physical-iPad Cut Analysis lane with representative
  short, controlled-ladder, Audi 4K/59.94 and 76,074-frame long sources at low,
  nominal and high sensitivity. Keep one warm-up plus seven balanced cold runs
  per lane and record exact detected/persisted frames, save/reopen, phase
  p50/p95/max, first boundary, total time, Vision requests, scratch/cache bytes,
  peak footprint, cancellation, progress, background/foreground recovery,
  energy/thermal state, current-session logs and owner-touch behavior.

## Popup, Settings and subtitle-style physical matrix

- [ ] `AB9M4Q2K7P`, `AC9P4M2Q7X`, `UI8S4Q2K7M`, `SG9M4Q2K7P`,
  `CS9B4M2Q7Y`, `SL9U4M2Q7Z`, `PM9K4Q2V7X`, `SB8T4M2Q9V`,
  `PB8T4M2Q9V`, `SS9T4M2Q8A` On iPad and compact iPhone, verify the retired Auto
  Caption controls and listed row/card/menu outlines are absent, shared trailing
  alignment and popup title/tab/footer geometry remain exact, the unified
  Text | Border | Shadow navigation works, and the shared per-tab and Start All
  controls preserve every retained toggle, model lifecycle, progress and
  selection action.

- [ ] `SL9G4M2Q8C`, `PS9G4M2Q8D`, `PV9G4M2Q8F`, `PV9A4Q2K7M`,
  `TS9M4Q2K7P`, `TS9W4Q2K7A`, `ZR9M4Q2K7P`, `PH9C4M2Q7U`,
  `BM9G4M2Q7S` Verify slider gestures and columns, preview-option taps and
  three-button geometry, multiplier-only sensitivity presentation, the restored
  red zoom button, distinct front/rear playhead colors and equal iPad bottom-menu
  optical gaps. Bind screenshots and touch results to each installed identity.

- [ ] `CT9U4M2Q7V`, `SP8K4M2Q7V`, `PT9K4M2Q7V`, `PB9K4M2Q7V`,
  `TU9M4Q2K7P` Verify factory/custom theme color editing, Prefix Style preview,
  fullscreen and transparent/burned exports, Settings-matching typography and
  footer Save reachability, plus Clip Transition popup geometry and cancellation
  on physical iPad and compact iPhone. Keep source/output readback and touch
  observations as separate evidence.

- [ ] `CI9G4M2Q8G`, `CI8T5M2Q7N`, `ST9L4M2Q7P`, `MI9P4D2Q7R`,
  `SI8T4M2Q9V` On iPad and compact iPhone, verify the clip/transition special
  icons, relocated Subtitle Time Format row, Project/File bottom-menu remap and
  exactly four 110% Touch Widget glyphs. Preserve original actions, ordering,
  cell geometry, hit targets and every unaffected glyph.

- [ ] `LP8T5M2Q7N`, `LG8T5M2Q7N` On iPad and compact iPhone, compare Settings
  and Subtitle Learning side by side: shared cards, toggles, value fields and
  footer actions; Correction Note back navigation; light, dark, split and
  custom themes; Dynamic Type; VoiceOver order and action reachability. In the
  row-warning popup and marker preview, prove title precedes detail, the Korean
  CPS value and limit use locale-aware numbers, no numbered prefix or joined em
  dash remains, and compact/regular scrolling preserves both lines.

- [ ] `WH8R4M2Q7V` On the exact iPad candidate used to author the Help capture,
  perform every documented Touch Widget, Playback Menu and sixteen Special
  Button gesture. Prove each live result matches its 12-fps Help animation and
  localized text, including cancellation and unavailable states. On iPad and
  compact iPhone, verify full Help and context-popup playback, looping,
  offscreen/background pause, Reduce Motion tap-to-play, Dynamic Type,
  VoiceOver, Obsidian Gold contrast, scroll reachability and aspect fit.

- [ ] `AL8R4M2Q7V` On iPad, verify language admission, Current Project/Files/
  Photos pairing, security-scoped and iCloud-backed selection, dataset export,
  style-policy fit, artifact import/verify/activate/remove/reset, cancellation,
  stale-source rejection, Dynamic Type and VoiceOver. Separately run the Mac
  boundary/timing and LLM-adapter trainer against source-disjoint held-out data,
  record metrics and checksum, then prove imported artifacts are consumed only
  by their admitted proposal runtimes without changing canonical frame truth.

- [ ] `TH8R4M2Q7V`, `TH0309S001` On the same source revision, compare built-in
  and custom theme switching plus idle editor updates with Instruments/signposts,
  then inspect all 36 built-in
  theme tiles plus My Themes, the right-side read-only editor preview and every
  create/rename/edit/duplicate/delete/reset path. Prove immediate draft preview,
  Cancel isolation, persistence/project transfer, zoom and pan hand feel,
  custom-theme touch/render p95, memory and thermal behavior,
  contrast under True Tone, Increase Contrast and Differentiate Without Color,
  Dynamic Type, VoiceOver order and another-device fallback.

## Font, avatar and support-flow physical matrix

- [ ] `CF9G4M2Q8B`, `FI9K4M2Q7V`, `FT8T3K9Q2M`, `FC8T4M2Q9V`,
  `FD8T4M2Q9V`, `FL8T4M2Q9V`, `FP9K4M2Q7V` On iPad, run the same Files-picker
  session with local-only fixtures
  `/Users/u_mo_c/Downloads/Hakgyoansim_OcarinaR.ttf` (SHA-256
  `81757e29122c9073f4007465ca172c4cfc87ecd110173f365f4c7eab61cc97df`)
  and `/Users/u_mo_c/Downloads/Hakgyoansim_OcarinaOTFR.otf` (SHA-256
  `c3519a3e7c28f953dd24045e4b26b959e076b2dd7ff7bdca4d03b6993132a400`).
  Prove picker presentation, import-stage diagnostics, app-owned copy, immediate
  and relaunch listing/registration, distinct face rendering, scroll-to-last,
  deletion, preview/project reopen and both output routes. Repeat the visible
  list/render/export checks on compact iPhone. Never bundle or commit the fonts.

- [ ] `SP8C4R2N7V` On the exact installed candidate, record
  version/build/embedded-SHA readback and repeat Subtitle Style > Speaker
  open/close on the crash-origin iPad Pro 12.9-inch (6th generation,
  `iPad14,6`) and compact iPhone. Visit every speaker slot and exercise prefix,
  avatar, playback, border and color controls, then Save, Cancel and reopen.
  Preserve current-session app/console logs and prove that no new Taption
  `.ips` appears. Keep XCUITest accessibility/control results separate from
  owner-finger visual, VoiceOver, Dynamic Type and hand-feel observations.

- [ ] `SD8C4R2N7V` On the exact installed candidate, run the canonical
  `TEST_PLAN=speaker_diarization` beta-device console plan separately on the
  iPad Pro 12.9-inch (6th generation, `iPad14,6`) and compact iPhone. Record
  version/build/embedded SHA, requested and effective engine, fixture contract,
  progress, completion, assigned speaker IDs within the admitted `1...4`
  range, unchanged subtitle count/order/text/timing envelope, current console
  logs and absence of a new Taption `.ips`. The no-ground-truth lane requires
  media of at least 1,790 seconds with exactly 1,000 non-gap subtitles and a
  paired SRT. The ground-truth lane additionally requires a matching
  `.srt.taption.json` with labeled samples and at least two expected speakers;
  record permutation-invariant quality metrics. Run every release-admitted
  engine as a separate result. This runtime gate is independent of the
  `SP8C4R2N7V` Speaker-style popup gate and cannot be closed by XCUITest or
  Simulator evidence.

- [ ] `AP8T4M2Q9V`, `AT9G4M2Q8E`, `AB8T5M2Q7N`, `AV8T5M2Q7N` Verify the avatar reference
  template opens the system save browser and produces an exact `1800 x 1800`
  PNG at the chosen location. Prove the duplicate top-level pack importer is
  absent while the More Avatars importer remains. Separately prove saved avatar
  border styling in player/export and refresh of the special-button badge plus
  5x5 menu on iPad and compact iPhone.

- [ ] `AS8T5M2Q7N` On iPad and compact iPhone, verify Border Shape order
  `None -> Circle -> Square`, persistence and player/subtitle-only/burned-video
  parity. Prove the live line preview, adaptive English/Korean popup layout,
  bottom-right footer, outside-tap dismissal, Dynamic Type and VoiceOver with
  no clipped or off-screen control.

- [ ] `BR9K4M2Q7V` On physical iPhone and iPad, verify Report a Problem consent,
  bounded/redacted attachment readback, Mail-account availability, account
  selection, recipient/Bcc, Send and Cancel. Actual delivery/read receipt is a
  separate external result.

## Voice, navigation and direct-manipulation physical matrix

- [ ] `VD9T4M2Q7P`, `VP9H4M2Q7P`, `VS9R4M2Q7P` Verify Voice shows no touch-widget
  popup, leaves the full trackpad draggable, starts live replacement for the
  selected subtitle, commits after one second of verified silence, restores on
  re-tap cancel/failure and keeps playback plus boundary controls usable.

- [ ] `PS8L4Q2K7M`, `FS9X4M2Q7P` Reproduce save-failure Home navigation on the
  admitted iPad and bind the resulting app/container and iCloud logs. Reuse the
  fullscreen-seek gate to prove the dismiss control is inside the control bar,
  remains touchable and preserves frame-exact play/seek restoration.

- [ ] `SM7K2Q9R4L`, `PH6M9K2Q4R`, `MB8Q2K7R4N`, `EC7M2Q9K4R`,
  `UV8K3Q7R2M`, `SY8K3M7Q2R`, `DI8S4N2Q7M`, `SD9M4Q2K7P`,
  `MS9G4M2Q7V`, `MS9F4Q2K7P`, `SM8T5M2Q7N` On the connected iPad, keep the
  dragged subtitle under the owner's original fingertip anchor through
  reversals, first/last drops and edge scrolling. On every sampled touch,
  verify the timeline and subtitle editor show the same moving UUID and live
  order. Record raw finger target, grab offset, lifted range,
  p50/p95/max/count, same-session app/console logs, exact frame result, Undo and
  save/reopen.

- [ ] `SA8T5M2Q7N`, `AH8R4M2Q7V`, `TR8T4M2Q9V`, `TP8T5M2Q7V`,
  `SM8T4M2Q9V`, `UT8R4M2Q7V` On iPad and compact iPhone, verify whole-row
  movement and leading/trailing trim retain one dimmed origin arrow at exact
  `0.50` opacity while the active arrow follows the live guide on every sample
  across attached seams, snapping, reversal, cancel and release. Prove waveform
  pixels stay above arrow pixels while hit priority remains unchanged, with no
  duplicate visual or accessibility nodes on retained/fallback and
  dense/edit/normal surfaces. In Subtitle Time Edit, prove the large Start/End
  hierarchy, one canonical value per row, editable duration, direct entry and
  press-and-hold minus/plus one-frame controls; then prove the Time/Frame
  selector shape, absence of sign-toggle buttons and signed-value entry.
  Exercise every previous/following checkbox combination, duration-only
  selected-row behavior, signed cross-zero leading/trailing filler, cancel, one
  Undo, save/reopen, player, waveform and export frame truth.

- [ ] `GC29D6R8P4`, `GC9D6F2K8R` On one admitted iPad and compact-iPhone
  candidate, compare one-finger Global Canvas drags with Track Direction
  reversal Off and On. From a playhead position different from the touch-down
  position, the first moving sample and every reversal must place the project
  frame at the current finger X on the full-duration overview without zoom or
  sensitivity scaling; both ends must clamp exactly. The detailed playhead must
  remain fixed at center while video, ruler, waveform, clips and subtitles stay
  on that frame. A right/left Global Canvas drag must keep the same respective
  physical mapping in both settings, while Touch Widget, waveform, precise
  scrub and shuttle must still flip with the setting. Verify tap/marker and
  two-finger pinch remain distinct, and record exact finger/start/end frames,
  synchronized surfaces, owner-finger observation and current-session console
  logs.
  Enable Settings > Developer > Enable UI Automation before retrying physical
  XCUITest; the latest attempt executed zero product tests. Owner-finger
  observation remains required.

- [ ] `SE29F6P8Q4` On an admitted physical iPad in landscape Subtitle Edit
  mode, verify the marked lower-left region shows one previous subtitle, the
  playhead subtitle fixed in the second row and every following row that fits.
  Play across real-subtitle and gap boundaries with the software keyboard up:
  the second row must follow the canonical frame without lag, the edit session
  and keyboard must remain, the caret must stay hidden while playing, and stop
  or natural end must restore it to the subtitle under the committed stop
  frame. Repeat at the first and last subtitle and capture rendered pixels,
  owner-finger behavior and same-session console logs.

- [ ] `DT8R4M2Q7V`, `DH8R4M2Q7V` On the same hard-cut fixture and exact signed
  candidate, verify with owner-finger input that opening Clip Transition and
  changing effect, duration or audio leaves the video and effective transition
  unchanged until Apply; Cancel and outside dismissal must remain zero-mutation.
  Apply must publish the latest draft once. The 18pt square hard-cut handle must
  keep its idle color while ordinary, pressed, selected, popup-open and after
  Cancel, while its 44pt target and routing remain usable; an applied bow-tie
  retains its existing selected appearance. Record current-session pixels,
  frame truth, Undo, save/reopen and console logs separately from source tests.

- [ ] `FX8R4M2Q7V` After the package/schema/renderer prerequisite is admitted,
  verify all nine transition effects on physical iPad and compact iPhone using
  representative adjacent clips. Prove real A/B preview, replay/scrub and
  Reduce Motion fallback; Center/Start/End/Custom and linked/unlinked asymmetric
  frame values; effect-specific controls; exact 0/25/50/75/100% player/export
  pixels; subtitle visual-midpoint placement; SDR/HDR/alpha/audio behavior;
  Cancel zero-mutation, one Apply/Undo/save, old/new reopen and FCPXML/flatten
  parity. Record decode/texture/frame-time/CPU/RSS/thermal evidence separately
  from XCUITest control reachability.

- [ ] `SN8R4M2Q7V` On physical iPad, hold one start-edge drag and one end-edge
  drag continuously while leaving, entering, leaving and re-entering the
  four-frame magnet threshold at an exact adjacent-subtitle seam. Compare a
  zero-gap seam with one explicit silence row: both must show the snapped edge
  and subtitle guide before release, commit the last visible frame once, leave
  the neighbour unchanged and never open an overwrite/merge popup. Repeat with
  magnet Off and record frame truth, Undo, save/reopen and current-session logs.

- [ ] `WD8T4M2Q9V`, `VP8T5M2Q7N`, `VR8T5M2Q7N`, `NH8R4M2Q7V` Compare
  continuous physical drags on iPad and iPhone: upper-waveform one-finger
  navigation must match Touch Widget direction and frame truth; the video-player
  `ㄴ` handle must follow both directions, diagonal reversals and clamps; and
  every Canvas Adjust sample must visibly move the retained still surface before
  release and hand off to the real player with no jump or flash. Require
  synchronous p95/max `<= 4.167 ms`, physical 120-Hz presentation p95
  `<= 8.333 ms`, zero stalls and zero per-sample player/composition rebuilds.
  Reset Canvas must immediately synchronize all three sliders, reject late
  pre-reset callbacks and preserve the reset values after reopen. Record
  current-session latency, presentation, peak RSS and thermal evidence.

## On-device runtime-only gates

- [ ] `TH9P4I2Q8K` On physical iPad, open Display > Custom Theme color editing
  and verify the preview reads as a 4:3 iPad editor with top bar, tool rail,
  video/player badge, subtitle overlay and panel, timeline/waveform, bottom
  controls and popup. Change representative dark/light/accent/status colors and
  confirm immediate preview refresh, fit/reset/zoom/pan, clipping and VoiceOver;
  verify the real editor layout and saved theme payload remain unchanged.

- [ ] `UI9N4F2Q8K`, `UI9A4I2Q8K` On iPad and compact iPhone, visually verify
  that Auto Caption > Noise Filter and Settings > AI use the same card,
  spacing, value-control and footer-action style as their sibling menus while
  preserving every existing action, disabled state and VoiceOver target.

- [ ] `EN8V5Q2K7P`, `LG9F4M2Q7P` On physical iPad and compact iPhone, use
  admitted English and supported-language audio fixtures to prove learned-
  artifact-independent fallback, exact word/VAD/midpoint/cut frame timing,
  source/runtime policy identity, save/reopen and SRT/FCPXML parity without
  hard-coded language exceptions.

- [ ] `AP8K4M2Q7X`, `AT8T4M2Q9V` On one admitted build and fixed source/device/
  charger/thermal state, compare logged stage timestamps with displayed elapsed
  and estimate. Require coordinator-only Auto Caption-to-next-stage handoff p95
  at or below `100 ms`, classify any post-analyzer Cut tail separately, and
  record peak RSS/thermal behavior.

- [ ] `SC8T5M2Q7N` On Apple Intelligence-capable hardware, verify sentence
  suggestions only when the on-device Foundation Models runtime is available;
  verify the honest unavailable state while deterministic/dictionary word
  correction continues when it is unavailable.

- [ ] `PW8R4M2Q7V`, `CP9D6F2K8R` On one exact installed candidate and
  current-session console, finish Auto Caption on physical iPad and compact
  iPhone, then verify only the finalized non-gap cues receive exact destructive-
  red word waves in both the normal row and active editor. Owner-finger tap a
  marked glyph once to open its suggestions; prove the popup never covers the
  complete subtitle text rectangle and uses the current theme's fully opaque
  popup surface. Prove unmarked single tap, unmarked double tap, row selection
  and ordinary editing remain unchanged. Apply one word candidate and record
  one Undo plus save/reopen text and timing truth; Cancel/outside dismissal
  remains zero-mutation. Confirm player, Clip Edit, SRT and video output contain no
  proofreading chrome, memory-only findings do not persist, Apple Intelligence
  available/unavailable states remain honest, and no local-LLM UI or execution
  appears before `AI8R4M2Q7V` admission. The scan scope is only the finalized
  generated cues; provider selection is deterministic rules + UITextChecker,
  with Apple AI when supported and an approved local LLM only after admission;
  the marked word opens on one tap and findings remain memory-only. Record
  install readback and new `.ips` absence separately; Simulator or XCUITest
  does not close rendered-touch proof.

- [ ] `TR8T5M2Q7N` On physical iPhone and iPad, verify Apple Translation pair
  availability, system model download permission, translation, offline reuse,
  cancellation, stale-result rejection, memory and thermal behavior. Simulator
  menu/export proof does not close this runtime gate.

- [ ] `AI8R4M2Q7V`, `AI8S4M2Q7V`, `CG8P4M2Q7V` On physical iPad and compact
  iPhone, verify truthful Apple/local/manual capability states. Prove Qwen model
  download/checksum/delete and local translation, memory warning, thermal and
  cancel/stale handling. Separately prove explicit ChatGPT JSON copy/import,
  exact cue identity/order, preview then one Apply, clipboard clear,
  save/reopen/SRT parity and zero media/audio/voice or credential transfer.
  Simulator source/test proof does not close these device gates.

- [ ] `NF8R4M2Q7V`, `NR8R4M2Q7V` After the engine/artifact prerequisite is
  admitted, run Noise Filter and Taption Clear Voice on physical iPad and compact
  iPhone. Compare Off, WebRTC APM and Taption Clear Voice using
  headphones and speakers; verify background completion, A/B switching,
  waveform/VAD/Auto Caption/speaker/player/export routing, exact duration and
  channel layout, ALAC derivative readback, save/reopen, cancellation/low-space
  cleanup, blinded audio quality, runtime factor, RSS, energy and low-end thermal
  behavior. XCUITest control reachability does not replace listening or file
  readback.

- [ ] `TL8R4M2Q7V` On one exact signed candidate, compare the same named cues in
  the editor, normal and fullscreen player while paused, scrubbing and playing,
  Clip Edit, subtitle-only video, burned-subtitle video and exported SRT. The
  selected Preview Language and Auto Translation output style must republish all
  live surfaces immediately without changing canonical subtitle text. Record
  install/readback, render completion, output-file text and pixels, frame/FPS
  parity, save/reopen and current-session logs as separate facts.

## Clip trim and Clip Edit owner-finger matrix

- [ ] `CT8H4M2Q7V`, `CM8H4N2Q7V`, `CA8H4P2Q7V`, `CS8H4P2Q7V`,
  `CE8H4P2Q7V`, `CV8T5M2Q7N` On regular iPad and compact iPhone, verify
  immediate trim from
  touch-down, no neighboring-clip ripple, subtitle-parity arrow geometry and
  outward direction, the smaller diamond-styled boundary handle, and the
  three-row per-clip subtitle viewport. Verify exact eight-card slots for 8 and
  9+ clips, stable slot width for 1 and 7 clips, the explicit compact 44 pt
  fallback, mixed-aspect fit without stretching, and stable selection, scroll,
  lift and reorder geometry through split-view/orientation resize. Keep
  horizontal filmstrip movement and vertical subtitle scrolling axis-separated;
  confirm reset/cancel/commit, frame truth, Undo/save/reopen and current-session
  console markers. XCUITest may cover the automatable path only; retain the
  owner-finger and visual checks above as separate evidence.

- [ ] `CE8D4S2K7V`, `SG8R4M2Q7V`, `CL8R4M2Q7V`, `CD8R4M2Q7V` On the exact
  installed candidate, use real media plus small, medium and hundreds-of-clips
  projects. Tap every clip class without movement and prove exact clip-start
  pause plus playhead/video/subtitle-editor identity, including explicit
  no-subtitle clearing. Prove complete multi-line cue text, `12 pt` row gaps and
  vertical scrolling; then cross the `8 pt` reorder threshold from thumbnail
  and subtitle regions in both directions, reverse, edge-scroll, cancel and
  release without a trailing tap. Exercise ordinary horizontal pan through
  both input surfaces and endpoints, matching Touch Widget direction and
  sensitivity. Require synchronous p95/max `<= 4.167 ms`, 120-Hz visible p95
  and max `<= 8.333 ms`, bounded `840 x 348 px` thumbnail decode, truthful cache
  metrics, zero timeouts/stalls/per-sample composition rebuilds and one Confirm
  Undo/save transaction after reopen. Bind cold/warm metrics, screen recording,
  current-session app and console logs to version/build/embedded SHA; XCUITest
  cannot replace owner-finger motion, visual spacing or thermal proof.

## Full-surface owner-observation closeout

- [ ] `QE8A4M2Q7V` After every automatable menu/function case has a named
  physical iPad XCUITest result, run compact-only, availability and differing
  routes on physical iPhone. Exercise real allowed/denied system permissions,
  Files/Photos outputs, configured share/mail effects, model/language
  download/delete, iCloud/project publication and reversible QE-owned cleanup;
  missing accounts or fixtures remain unmet prerequisites. Bind exact
  version/build/SHA, xcresult count, screenshots/recording, app/console logs,
  crash inventory and output readback to every case. Separately verify the
  remaining owner-finger feel, sustained motion, rendered pixels, audio quality,
  VoiceOver reading order, Dynamic Type reachability and thermal behavior;
  neither a screenshot nor XCUITest alone closes those observations.

## Subtitle file-export physical matrix

- [ ] `SE8T5M2Q7N`, `SF8T5M2Q7N` On iPad and compact iPhone, verify the final
  footer `Export SRT Subtitles` route for both video-backed and subtitle-only
  projects, then export video-backed SRT files
  through the real Files browser and prove the exact media stem is preserved
  for spaces, Unicode, dots, apostrophes and hyphens. Record system collision
  renaming separately, then verify project-sidecar/save/reopen readback and the
  exported subtitle contents without substituting an autosave or fallback
  project name.

- [ ] `RP8T5M2Q7N` On iPad and compact iPhone, delete managed projects through
  every supported exact-path, alias and in-flight persistence state and verify
  matching Home recents disappear without removing unrelated rows. Reopen the
  app and confirm the same canonical recent-project state.

- [ ] `TX8R4M2Q7V`, `MT8R4M2Q7V` After the export and multi-translation source
  prerequisites pass, use physical iPad and compact iPhone to export Original,
  Combined and Translated text to plain/speaker-tagged SRT, transparent subtitle
  video and burned video. Exercise One Language and All Selected Languages,
  exact stored order, partial failure/cancel, Files/Photos completion, collision
  replacement, Unicode media/language stems, output pixels/text, frame/FPS truth
  and reopened project files while canonical source rows remain unchanged.

## Encoded-video export and performance matrix

- [ ] `AV1R4M2Q7V` After codec/dependency admission, verify MP4, MOV, WebM and
  MKV AV1 import, thumbnail, seek, scrub, playback, editing, save/reopen and AV1
  export on representative physical iPad hardware and compact iPhone. Cover Main
  8/10-bit SDR/HLG/PQ, separately labelled Professional 12-bit, CFR/VFR, PTS,
  orientation, long-GOP, audio/silent routes and independent output readback.
  Bind FPS/frame/color/audio truth, cancellation, storage, memory and thermal
  metrics to the exact candidate. Direct dav1d is primary; offer the HEVC edit
  proxy only after this device evidence proves the admitted budget is missed,
  and never silently substitute HEVC output or AV1 alpha.

- [ ] `EN18HOT148`, `TE18ENGIN1`, `GH18ENCOPT`, `ENC7H3M9Q2`,
  `EX9H2A7Q4M`, `VQ8M3K6R2P`, `EN8F4S2Q7M` On the same admitted physical
  iPad and representative 4K fixture, run each matrix cell once rather than once
  per historical request.

  - Export repeated H.264, HEVC, HDR/10-bit and full-canvas HEVC-alpha outputs;
    bind each artifact to settings, source and installed identity.
  - Verify SDR BT.709, real HLG/PQ HDR, quality envelope, unchanged-audio packet
    passthrough, edited-audio AAC fallback without a cut click, duration,
    aspect/resolution, alpha metadata and transparent/opaque pixel behavior.
  - Record effective VideoToolbox encoder ID and hardware flag, Metal/direct-
    pool path, stage timings including writer backpressure, cancellation, total
    elapsed time, peak RSS and thermal state. Compare the exact fixture with the
    build-143 `551,936 ms` baseline and the build-148 heat report.
  - Force hardware unavailability once and prove the localized notice appears
    before any encode or output-file creation.
  - `TF8M4Q2K7P`, `SV9E4M2Q7K`, `TF9K4M2Q8R`: on the admitted
    Release candidate, complete independent bundle/version/build/SHA readback,
    launch, current-session app and console logs, direct touch and non-empty
    subtitle-only alpha MOV readback.
# Voice-filter physical and listening gates

- [ ] `NSF922L002`: listen to equal-volume original/WebRTC/Clear Voice/combined outputs on the iPad. Check speech endings, muffling and metallic artifacts. The selected WebRTC 5 levels and Clear Voice 4 levels are measured approximations, not perceptual proof. Evidence: `ios/Reports/NSF922V001/noise-step-decision.md`.
- [ ] `NSF922V001`: on iPad, import the 12 noisy inputs from Photos and Files and exercise VAD Start and Start All with the saved menu values. Simulator Photos/Files each passed 12/12; this does not establish iPad picker/menu behavior.
- [ ] `NSF922V001`: resolve or explicitly accept the remaining default-strength WebRTC/combined quality limitations. Previous raw5 scoring was 21 PASS, 3 FAIL, 382 report-only across 406 selected outputs. Clear Voice passed 8/8 sustained-noise cases, combined 7/8, WebRTC 6/8. Evidence: `ios/Reports/ALL922P002/selected-combinations-analysis/`.
- [ ] `NSF922V001` / `VAD921D001`: on the identifiable installed candidate, observe cancel/retry, project switch, save/reopen, bypass and playback with the owner's original Photos project; retain completion, crash and peak-memory evidence. The synthetic 20-second and 1,250-second inputs do not close this gate.

Current source-route evidence: 42/42 Photos/Files decoded PCM hashes matched; 20-second menu automation completed 12/12 per route. The 1,250-second synthetic Photos combined filter completed on iPad. Source/test details are in `ios/Reports/ALL922P002/` and `ios/Reports/NSF922V001/`. No listening or original-project outcome follows from those counts.
## UIP002A286 · UI 여백 점검 및 영역 캡처

- 범위: 현재260 시뮬레이터. Help 및 Phone 디렉터리를 제외한 UI330 Swift 파일의 padding400곳은 정적 목록이며 모든 화면 PASS를 뜻하지 않는다. Reports/UIP002A286/padding-inventory.json에 경로/행을 보존했다. 기존 QUE002V285의 큐 화면20장 및 새 settings/analysis/style-text/style-background/video-info/frame-jump 정상 화면을 대조했다.
- 캡처: simctl terminate/launch/io를 직렬 실행했다. 첫7장은 시작 화면/애니메이션으로 판정에서 제외했다. 대기 후 ready PNG를 직접 확인했다. style-export-ready는 실제 텍스트 탭이므로 출력 메뉴 증거가 아니다. 이번 실행은 XCUITest가 아니며 새 named-test PASS를 주장하지 않는다.
- 관찰1: 세로 좁은 큐 패널은 상단 경계부터 제목까지 약185pt 공백이 보인다. 좁은 viewport의 양방향 ScrollView·고정300pt expandedContent 및 내부 높이 제약이 조사 대상이며 정확한 원인은 미확정이다. issue-queue-top-gap.png.
- 관찰2: 프레임 입력 행은 고정168pt 값 영역으로 왼쪽 약16pt/오른쪽 약68pt 여백을 보여 숫자패드 전체 폭과 정렬이 다르다. VideoTimelinePopupViews.swift의 입력 HStack 및 FrameJumpValueDisplayView.frame(width:168,height:44)이 근거다. 기능 실패가 아닌 정렬 검토 사항이다. issue-frame-input.png.
- 관찰3: 설정 본문과 footer 사이 약60pt 이상의 공백이 나타난다. EditorSettingsPopupView.swift의 Spacer(minLength:0)·고정 panelSize 및 footerSupplementalInset으로 의도된 footer 고정 배치다. 패딩 오류로 확정하지 않고 밀도 검토 후보로 기록한다. review-settings-footer.png.
- 제외: 큐 카드 수평10/수직8, 큐 추가3pt, 자막 행 좌10/우1+scrollbar clearance, 분석 카드2pt clipping 여유, 스타일 하단 scroll inset은 근거 있는 차이로 오류 목록에 넣지 않았다. 원본 PNG와 crop-index.json의 픽셀 좌표를 보존했다.
- OPEN: 미관측 메뉴/다른 설정 탭/스크롤 하단/전체 테마 조합. 도움말 및 실기기/iPhone 보류 유지. 앱 소스·버전·큐 처리 결과는 수정하지 않았다.

### UIP002A286 · 수정 및 확대 점검 결과 (2026-10-02)

- 위의 초기 관찰은 수정 전 단계다. 최종 수정 소유자는 BatchCaptionQueuePanelView.swift, EditorSettingsPopupView.swift, VideoTimelinePopupViews.swift의 3개뿐이며 기존 릴리스 노트/UITest 변경을 보존했다.
- 큐: 좁은 양방향 ScrollView의 작은 콘텐츠가 가운데 정렬되는 원인을 상단 정렬 anchor로 수정했다. 좁다는 이유만으로 short viewport를 적용하던 조건을 실제 높이 조건으로 제한하고 긴 세로 패널의 내부 높이를 명시해 목록이 빈 영역을 채우게 했다. 짧은 화면의 스크롤과 144pt 목록은 유지한다.
- 프레임 입력: 고정168pt 대신 최소168pt/가용 폭 확장으로 숫자패드와 좌우 정렬을 맞췄다. 설정: 본문 최대 높이 제한과 중간 Spacer를 제거하고 본문이 고정 footer까지 차지하도록 했다. 하단 버튼 높이/보충 inset은 유지했다.
- 빌드: fix-build는 build에 test 전용 enableCodeCoverage 인수를 준 실행 오류(exit64)로 컴파일 전 실패했다. 해당 인수 제거 후 fix-build-r2는 exit0/BUILD SUCCEEDED다. 최종 큐 높이 수정까지 포함한 final-queue.xcresult의 빌드 및 테스트도 성공했다. 모든 Xcode 실행은 소유자 build lock과 Xcode27 Swift5/Lifetimes 호환 플래그를 사용했다.
- 확대 관측: RemoteControlUITests/testRemoteControlSession()은 ui-audit.xcresult에서 executed1/passed1이다. 이는 명령 러너 완료이며 전체 화면 검증 PASS를 뜻하지 않는다. 메인, 불러오기/큐 불러오기, 프로젝트/출력 메뉴, 설정5탭과 하단, 분석5탭, 스타일3탭/테두리/그림자, 정보/프레임 입력, 자막 분할/병합, 메모와 재생 위치 메뉴를 실제 열고 JPEG58장을 보존했다. 이 감사 실행은 최종 큐 높이 변경 전이며 나머지 두 수정 소유자는 최종과 같다.
- 감사 한계: 초기/전환 중 빈 캡처, 잘못된 autoCaption 탭 요청, 열리지 않은 클립 전환은 통과 증거에서 제외했다. auto_caption 탭은 올바른 식별자로 재관측했다. 폰트 추가는 시스템 Files 선택기이며 앱 스타일 검증과 구분했다. 시뮬레이터 음성 입력은 실기기 요구 화면이라 OPEN이다. 의도된 행/그룹 여백과 scrollbar clearance는 변경하지 않았다. 관측 범위에서 추가 확정 패딩 오류는 없었다.
- 최종 집중 검증: final-queue.xcresult의 BatchCaptionQueueUITests/testQueueDarkThemeLargeTextAndRightToolsOnSimulator() 및 BatchCaptionQueueUITests/testQueueLightThemeLargeTextAndLeftToolsOnSimulator() 정확한 두 selector가 모두 Passed다. executed2/passed2/failed0/skipped0, zero-execution min2 gate PASS. 큰 앱 글꼴/밝은·어두운 테마/좌우 도구/가로·세로/실제 가로 스크롤/버튼 높이·터치/접기·펼치기/컨트롤 비겹침을 확인했고 첨부62개 중 화면20장을 보존했다. 큐 세로 목록이 상단부터 아래까지 채워지는 실제 최종 캡처를 확인했다.
- 보존: 소유한 시뮬레이터 큐55F1EBDB-13DB-44C2-8277-6D37A687C0FC의 전후 전체 JSON 동일과 current.txt 동일을 확인했다. 큐 실행을 시작하지 않았다. 감사의 편집 조작은 전용 fixture이며 모든 편집기 설정 불변을 주장하지 않는다. final-source-hashes.json의 3개 파일 hash가 최종 소스와 일치한다. 버전260의 미커밋 수정이며 실기기 설치/배포 증거가 아니다.
- 수정 영역 크롭: fixed-queue-region.png, fixed-frame-region.png, fixed-settings-region.png. 원본과 픽셀 좌표는 fix-crop-index.json, 결과는 fix-verdict.json, 정확한 테스트 구조는 final-queue-tests.json과 final-queue-summary.json에 보존했다.
- OPEN: 미관측 상태/전체 테마·Dynamic Type 조합, 클립 전환 화면과 실기기 음성 화면. 도움말 제외, iPhone/실기기 보류 및 기존 실제 기기 OPEN을 유지한다.

## IPD002I287 · iPad 설치 후보 준비

- 대표님이 로컬 main 커밋 후 설치를 승인했다. UIP002A286 최종 소스와 관련 테스트/문서를 보존해00.02.57/261 후보를 동결한다. 기존2개 큐 테스트 PASS는 행동 수정 증거이며 새 버전의 named checkpoint 실행은 별도다. 설치·실행·readback 결과는 Reports/IPD002I287/에 기록한다.

### IPD002I287 · 설치 결과

- 로컬 후보 커밋0faf0b018e5fdff1ac76b61e57500d6ded73c936, clean main에서 canonical build_xcode27_device.sh 실행. 공용 owner lock, Swift5/Lifetimes 플래그 유지. BUILD SUCCEEDED/exit0, 서명 완료. 버전/문서 검사 PASS.
- iPad00008112-000964980E45401E에 devicectl 무선 설치 및 실행 성공. 설치 앱 목록 readback00.02.57/261. 산출물 TaptionBuildProvenance.plist의 전체 SHA가 후보와 일치한다. 설치된 SHA의 실제 화면 readback은 미실행이며 산출물 provenance와 구분한다.
- 교체 전후 current.txt와 해당 큐 전체 JSON 동일. 원본/결과 삭제와 큐 실행·UI 테스트는 하지 않았다. 기존 실기기 OPEN 유지. 증거 Reports/IPD002I287/{candidate-source,built-provenance,install,launch,apps-after,verdict}.json 및 device-build.log.
- 푸시/업로드 없음. 설치 기록의 후속 문서 커밋은 설치된 앱 소스 SHA가 아니다.

## UIX002S288 · 파일 열기 메뉴 스타일

- IMG_0836/IMG_0837을 PNG로 변환해 실제 메뉴 비교. ProjectMenuPopupView의 header/Divider/command row/outer chrome 토큰을 BatchCaptionQueueImportMenuView에 적용했다. 내부 section padding/chrome와 하단 취소 행을 제거하고 기존 cancel 식별자를 header X에 유지했다. open/source 두 모드의 실행 콜백은 유지했다. 실제 렌더/빌드/기기 설치는 미실행이며 사진과 동일한 시각 결과 PASS를 주장하지 않는다.

### UIX002S288 · 실제 시뮬레이터 메뉴 검증

- QUE002S289/focused-r2.xcresult의 testFileAndQueueImportMenusStayBottomLeadingAndCancelOnSimulator() 및 testImportMenuOutsideTapOwnsVideoSubtitleAndTimelineOnSimulator() 모두 PASS다. title/icon/X/divider/flat command rows의 실제 캡처를 확인했다. 파일→큐 입력 전환·X/바깥 닫기·실제 플레이어/자막/타임라인 입력 회귀를 검사했다. UI 2/2와 이미지15개를 보존했으며 iPad 실제 화면은 별도다.

## QUE002S289 · 최신 메인 설정과 결과 보존

- 모든 시작/재개/실패 재시도/자동 복귀에 composition의 latestSettings callback을 연결했다. 명시적으로 전달한 설정이 우선하며 한 실행에서는 고정한다. 이전 job 설정의 SHA256 지문을 선택되지 않은 legacy 항목에도 남겨 새 job 설정으로 잘못 귀속하지 않는다.
- 설정이 달라진 선택된 미완료 항목만 단계/proof를 무효화하고 별도 artifactRevisionID 디렉터리에서 재처리한다. schema1 기존 경로/기록을 읽으며 완료 항목은 변경하지 않는다. 이름과 이전 내부 체크포인트/SRT/MOV/Photos receipt를 보존한다. 검증한 이전 전달 proof와 목적지 현재 바이트가 동일할 때만 외부 파일을 원자 교체한다. 사용자 변경/다른 파일 및 손상된 소스는 실패 대조군으로 확인했다.
- focused.xcresult/exit65는 새 테스트 #expect 안의 throwing expression 컴파일 오류로 실행 전 중단됐다. 값을 미리 계산한 뒤 focused-r2.xcresult는65 실행·65 통과·0 실패·0 스킵이다. 정확한 selector readback: Coordinator27, Store29, Worker3, CombinedPipeline4, 메뉴UI2. 새 회귀6개·UI2개 missing0; min65 zero gate PASS. selector-readback.json 및 menu-attachments/manifest.json 보존.
- 새 버전262의 TaptionTests/versionMatchesCurrentReleaseCheckpoint()는 version-262.xcresult에서1 실행/통과,0 실패/스킵이다. 정적 version/docs 검사와 별도 증거다. 합계66 실행/통과이며 실제 음성 엔진/실기기 성능/원본 출력 결과를 뜻하지 않는다.
- 변경 소유자는 ContentView, 큐 Job/Store/Coordinator/ProcessingAdapter/Panel/ImportMenu, 관련 Coordinator/Store tests 및 버전4개/doc owners다. 공개 프로젝트 형식·원본 FPS/미디어를 변경하지 않았다. 후보 commit/build/install 결과는 후속 증거로 기록한다.

## ALL002E290 · temp 전체 실행 범위와 선행 조건

- 도움말/iPhone/TestFlight를 보류하고 iPad·공통 작업을 진행한다. 첫 목록41개 ID와 분류를 QUE002S289/temp-item-inventory.json에 보존했다. 과거 후보/완료 수치는 역사 증거이며 현재 후보 실행으로 사용하지 않는다.
- 원본 LRF20/0085와 AUDI_A6/기준 SRT/Photos 프로젝트는 대표님 선택·위치 답변을 요청했다. Downloads의 깊이2 및 현재 마운트 볼륨에서는 Mac 원본을 찾지 못했다. 없는 자료로 실제 품질/출력/스마트 컷/장시간/성능을 통과 처리하지 않는다.
- 위상 보존 v2 실험의 보존 CSV406건은 수치 판정24 PASS/382 REPORT_ONLY/0 FAIL이다. 이전 미달3건 기록과 구분하며 현재 원본·현재 후보의 청취 판정은 OPEN이다. 기존 비교 음원은 ALL922P002/webrtc-phase-v2-analysis/level5-listening에 보존돼 있다.

### QUE002S289 · 후보262 실제 설치·화면·큐 설정

- 로컬 main 후보는 `3063133ca259d1ad950e0360b95bfaf5f4848b8a`,00.02.58(262)다. canonical Xcode27 device build·서명·무선 설치·실행·앱 목록 버전 readback을 완료했고 실제 버전 상세에서 전체 SHA가 일치했다. administrative 버전 조회는 도움말 기능 검증이 아니다. candidate-source.json, runner-provenance.json, physical-source-identity.txt/jpg 참고. 푸시/업로드 없음.
- 실제 큐는 fresh job9575DD42-1DB0-4DD6-93A0-7A5F75FDBA73,LRF0074~0093 원본20개/총6726.3887초다. 과거258의 실패5개 job을 주입/복원하지 않았다. 실제 Start→활성 Pause 화면과 진행을 확인했다. 처음4개는 filter OFF의 완료3/음성없음1이고, Pause/Stop 후 메인 filter ON으로 재개할 때 완료4개의 전체 JSON/예약 이름/proof는 동일하며 미완료16개만 새 설정 지문·artifactRevisionID를 받았다. 물리 시작·정지·재개는 response/shot/신규 queue JSON을 대조했다. physical-settings-verdict.json 참고.
- 완료0076을 독립 편집본으로 연 뒤에도 큐는 실행 중 ON 스냅샷을 유지했다. Settings 앱 전환에서 시스템 중단/paused+resumeOnForeground=true, 복귀에서 running을 확인했다. 완료 카드 재열기로 메인 필터는 OFF가 되었으므로 복귀 실행은 최신 OFF 설정으로 미완료 항목을 새 세대로 처리했다. 따라서 복귀 전후 동일 설정이라고 주장하지 않는다. 완료6개는 보존됐다. queue-before/during/after-background-262.json 참고. GPU 백그라운드 지속·실제 만료·앱 종료 복구는 OPEN이다.
- 첫 physical-262 러너는 잘못된 array drag 좌표가0,0으로 처리돼 상단 다른 앱 복귀 링크를 눌렀고 이후 snapshot timeout으로 끝났다. 앱 크래시 증거가 아니다. 드라이버를 dictionary 좌표로 바꿨다. SwiftUI isHittable=false 요소의 element-relative 탭이 재개 상태를 바꾸지 않은 관측은 통과로 쓰지 않았고, 관측한 global frame/실제 중심 좌표의 Pause→Resume→Pause 전환을 확인했다. 좁은 portrait의 toggle은 outer horizontal scroll로 노출한 후 조작했다. 드라이버 기대 실패와 제품 실패를 구분한다.
- 실제 LRF0076/51행의 큐·자막 독립 스크롤 PASS: 큐 직접 스크롤 때 subtitle row records/좌표가 동일하고, subtitle 직접 스크롤 때 queue row records/좌표가 동일하다. 양쪽 직접 스크롤은 각자의 행을 바꿨다. actual screen sequence와 physical-independent-scroll-verdict.json 보존. iPhone/다른 레이아웃·손 체감까지 확장하지 않는다.
- 내부 첫4개 출력 SRT4/MOV3의 SHA·크기 일치, 무음 빈 SRT/MOV 생략, MOV 원본 길이 오차1프레임 이내·sparse VFR PTS↔SRT 경계 PASS. Apple 디코더 첫6개 변화 프레임의 실제 transparent/nonzero alpha3/3 PASS, 불투명 대조군은 투명 검사를 실패했고 +5초 길이 대조군도 실패했다. source CFR 프레임 수와 sparse MOV sample count/FPS를 동일하다고 주장하지 않는다. retained-first4-output-verdict.json, retained-first3-decoded-alpha.json 참고. 외부 Files/Photos bytes와 원본 독립 해시는 OPEN이다.
- 0078은 실제745.876초 오디오의 WebRTC→Clear Voice 결합 처리·VAD/STT/컷/SRT/MOV 저장까지 완료했다. 파생ALAC28,588,234bytes의 해시가 manifest와 일치, 입력/출력 sampleCount35,802,048·길이 동일·출력 clipping0이다. 원본 hash는 앱 보고값이며 독립 Mac before/after 해시가 아니다. original-78-filter-verdict.json 참고. Photos20분/0085 언어·청취/원본 비교 음원은 별도 OPEN이다.
- 7.38MB 로그 readback은90초 전송 예산에서 성공했다. 먼저 실패한60초 socket-closed의0bytes는 오류 부재 증거로 쓰지 않는다. 같은 automation session D647680F-5E94-4F75-9B0E-5BF6C16E0E5E의 관측 RSS 최대417,366,016bytes/footprint374,392,608bytes, 기록된 thermal nominal을 보존했다. 이는 기록된 구간의 표본이며 전체 STT peak/CPU/발열·경고 없음·240Hz/120Hz 통과가 아니다. app-progress-262-r2.jsonl, observed-runtime-resource-summary.json 참고.

### UIX002S288 · 실제 iPad 메뉴 스타일 완료

- 후보262에서 파일 메뉴와 프로젝트 메뉴를 직접 캡처해 공통 header icon/title/X/Divider/command rows/chrome·폭300pt·공통 패딩/테마를 확인했다. 파일 행268×44pt와 프로젝트 행269×45pt의 AX stroke 차이를 포함해 동일 토큰 사용을 확인했으며 서로 다른 행 수의 bitmap 동일성을 주장하지 않는다. 실제 파일 X 닫기 뒤 해당 식별자의 부재를 확인했다. physical-file-menu/project-menu/r2, file-style-reopen-response.json 참고. 파일→큐 mode 전환은 집중 simulator의 exact2 selectors에서 PASS이며, 실제 실행 중 queue import 전환은 잠금 때문에 진행하지 않았다. 스타일 요청은 완료하고 temp.md에서 제거한다.


### QUE002S289 · 실제20개 종료·실패만 재시도·중복

- 첫 순회는 완료15/무음3/실패2(0085/0086)였다. 현재 메인 Large Multilingual/자동언어/VAD ON/컷 OFF/filter OFF로 실패2개만 재시도해 완료17/무음3/실패0으로 종료했다. 성공18개 전체 기록/원본20개 ID는 불변이고 실패2개만 새 설정 지문/세대를 받았다. 두 실패는 이전 출력 이름 예약이 없었으므로 재시도 성공 후 처음 예약했다. 재시도 시작의 활성 Pause·화면/JSON과 실제 완료를 대조했다. 기존 컷ON 일반 STT 실패 원인은 로그 회전으로 미확정이며 컷OFF 성공으로 닫지 않는다. physical-failed-only-retry-terminal-verdict.json 참고.
- 최종 내부 SRT20/MOV17의 SHA/크기 일치, 무음3 빈 SRT/MOV 생략, MOV17 길이·프레임·source nominal FPS 정합과 Apple 실제 샘플 decoded alpha17/17을 확인했다. strict cue boundary는14/17 PASS였고 나머지3 MOV의7 경계는 같은 문장이 정확히 이어진 중간 경계였다. renderer의 lastAppendedSignature는 동일 시각 내용을 유지하므로 새 sample이 없어도 정상이며 실제 표시 변화 경계17/17 PASS다. 원 strict 결과와 보완 판정을 모두 보존했다. sparse VFR avg/Apple nominal fps가 source29.97과 같다는 주장은 하지 않는다. retained-all-successful-output-verdict.json/decoded-alpha.json, retained-visible-boundary-verdict.json 참고. 외부 목적지/원본 bytes·청취는 OPEN.
- 실제0085는8.3083초 VAD speech에서 en/raw confidence−0.164462, 시스템 hint ko-KR·요청 언어 없음·detected 적용으로 영어119개를 생성했다.0086은0.9009초/ko·한국어36개다. raw score는 확률로 표시하지 않았다.0085 실제 원본 청취와 감지 구간 대조가 없어 오판 여부/수정은 OPEN이다. app-retry-terminal.events.json과 SRT 보존.
- 실제 Files에서0085를 재선택해 취소/중복 제외에서 기존20개 기록 불변, 포함에서 새ready1개/기존20개 불변을 확인했다. 새1C34DC9E-57A1-4004-BEA4-67F8E9043A88은 종료 복구용 검증 항목이다. 원본/완료 카드 삭제를 수행하지 않았다. physical-duplicate-triad-verdict.json 참고. Photos·가져오기 경쟁은 OPEN.
- r3 physical-262-r3.xcresult: RemoteControlUITests/testRemoteControlSession() exact1 실행/통과,0 실패/스킵. 명령 러너 종료/자체 build lock 해제 확인. r1은 잘못된 드라이버 좌표/다른 앱 snapshot, r2는 작은 diagnostic isHittable 활성점 오류로 실패했다. r3 PASS는 개별 관측된 제품 기준만 지지한다. physical-r3-summary/tests.json 참고.
- 실제 한국어 키 탭 한→Undo→하→ㅎ→원문 복원과 keyboard498pt/editing1 유지 스크럽을 확인했다. marked-range 직접 판정·10회 진입/닫기·합치기/팝업·손/캐럿은 OPEN이다. physical-korean-undo-verdict.json 및 캡처 보존.
- 복구용 추가 항목은 Start/활성 Pause 후 Settings 앱 전환에서도 running이었으므로 paused/true로 기록하지 않았다. 실제 screenshot으로 Settings foreground를 확인했다. 허가된 앱 종료 복구 시험으로PID1437을 종료하고 Taption 프로세스 부재, 저장된 running/unfinished1·원래20개 기록을 보존했다. controlled-termination.json, queue-after-controlled-termination.json 참고. 종료 후 재개는 새 후보에서 판정한다.

## QUE003R291 · 프로세스 복원 정책 최소 수정

- 이전258 job36786413-E6D0-4424-BE3D-C1B95DF4165C의 readback은 성공15개 전체 기록이 당시와 동일했다. 이전 실패5개는 현재 그 manifest에 없으며 삭제 시점/주체는 입증되지 않았다. 이번 새 job20개/원본 참조와 구분하며, 이전20개 manifest가 모두 그대로라는 주장은 하지 않는다. 이번 실행은 이전 job을 수정/삭제/재시도하지 않았다. older-258-job-preservation-verdict.json 참고.

- cold-restore-green.xcresult는57 실행/통과·0 실패/스킵, Coordinator27/Store30 exact selectors missing0이다. 새 coldRestorationDisarmsForegroundResumeWithoutChangingResults(phase:)의 paused/stopped 두 argument도 PASS다. 기존 running 복원·설정만 변경 미실행 selectors도 확인했다. version-263.xcresult의 TaptionTests/versionMatchesCurrentReleaseCheckpoint()는1/1 PASS다. 정적 version/document validator PASS. 앱 후보는00.02.59(263)이며 실제 빌드/설치/전체 SHA/복원은 후속 게이트다.

- Store.restore는 running에만 resumeOnForeground=false를 적용해 paused/true 기록의 cold launch 자동 시작을 허용했다. paused/stopped2개 대조군 모두 기존 코드에서 FAIL(cold-restore-red.xcresult/exit65)로 재현했다. 같은 프로세스 복귀와 cold restore를 구분해 항상 플래그를 해제했다. 설정/단계/세대/완료 기록/예약 이름은 변경하지 않는다. Store·StoreTests·FEATURE_BOUNDARIES만 수정했고 물리 러너 종료/락 해제·실제 앱 종료 후 수정했다. 집중 회귀/새 후보/실기기 종료 복구는 후속 결과로 기록한다.
- temp.md는 남은 기준 중심으로298→206줄 정리했다. 원본 상세와 모든 ID를 보존했고 최신 설정 실행이 완료된 QUE002S289의 작업 헤더만 제거했다. 과거 회사 iPad 제외 문구를 현재 승인으로 사용하지 않는다. ios/Reports/ALL002E290/temp-before-consolidation.md 참고.


### QUE003R291 · 263 실제 설치·종료 복구·카드 검증

- 후보00.02.59(263), 로컬 main 소스1da99c0501816697403efd6a8e5c121ff42dfc23에서 canonical device build/signature verify 및 무선 설치·실행 성공. 앱 목록 builtByDeveloper와 실제 버전 상세 화면의263/00.02.59/전체SHA가 일치한다. candidate-source.json, device-263-install/launch/app-readback.json, physical-263-source-identity.txt/jpg와 빌드 provenance를 보존했다. TestFlight 출처가 아니다.
- 종료된262 running 큐의 cold launch는 실제 ‘일시 정지’/활성 Resume 상태였고20초 추가 대기에도 실행되지 않았다. 직접 Resume를 탭한 뒤 새 검증 항목 analyzing과 활성 Pause 전환을 확인했다. Stop 이후 cleanup을 기다려 stopped로 저장된 것을 확인했다. paused/true 물리 기록과 실제 시스템 만료는 별도 OPEN이며 같은 프로세스 자동 복귀를 cold restore와 혼동하지 않는다.
- 추가했던 검증용0085 카드만 위로 이동→원래 순서 복원→제거했다. 버튼 중심이 목록의 잘린 부분에 놓인 첫 MoveDown/Delete는 드라이버 좌표 no-op이며, 목록과 버튼 frame 교집합을 탭해 성공했다. 원래20개 전체 기록은 동일, 완료17/앱 보고 무음3/실패0이다. 원본 영상/완료 출력 삭제 없음. physical-recovery-and-card-verdict.json 참고. 남은 항목0개인데 Resume가 enabled인 실제 UI 코너케이스를 QUE003C292로 분리했다.
- 실제0085 완료 카드에서 경고5회 반복 위치683,93,332,43 동일, 세로 편집기 범위 안에 있었다. 기존 iPad 정책은 가로로 편집기 바깥1pt에 표시하는 것이다. 재생6초 후 경고 없는 다른 행으로 이동하면 안내창이 사라졌다. physical-263-warning-position-verdict.json은 이 한 경고/정지 반복만 지지하며 긴 경고·스크롤/회전 전체 조합의 PASS가 아니다.
- 실제0085 편집 중 왕복 스크럽10회 모두 keyboard498pt/editing1 및 편집 필드를 유지했다. 진입/닫기10회도 closed keyboard0/editing0→open498/editing1이었다. physical-263-keyboard-scrub-verdict.json, physical-263-keyboard-open-close-verdict.json과 매회 화면/AX 보존. 실제 한글 marked range/병합 뒤 캐럿·손 체감과4.167ms/8.333ms 예산은 별도 OPEN이다.
- 가로→세로→가로 화면을 캡처했다. 기본 어두운 테마의 전환 관측이며 전체 테마/글꼴/컨트롤 이동 조합이 아니다. physical-263-portrait-editor 및 landscape-restored.txt/jpg 참고.
- physical-263.xcresult: 정확한 RemoteControlUITests/testRemoteControlSession() executed1/passed1/failed0/skipped0. 명령 러너 정상 quit/exec94506 exit0/자체 build lock 해제 확인. unchanged260 명령 호스트와 실제263 앱 소스를 구분한다. 이 count는 제품 동작 전체를 한 개 테스트로 통과시킨 의미가 아니다.
- 증거 루트: ios/Reports/QUE003R291/. 독립 원본/외부 저장 바이트·0085 청취·20분 Photos·AUDI_A6·실제 시스템 만료·Debug/Release 성능·전체 peak 메모리/발열은 OPEN.


## QUE003C292 · terminal 큐 실행 버튼 최소 수정

- 실제263에서 remaining0/completed17/noSpeech3인데 ‘이어하기’ enabled=true를 AX/화면으로 재현했다. 기존 canResume는 paused/stopped 단계만 확인했다. 시작 처리도 남은0개 검사 전 settingsFingerprint를 채워 실제 실행하지 않는 실패 카드의 기록을 바꿨다.
- terminal-action-red.xcresult의 terminalOnlyQueuesCannotResumeOrMutateOnStart(phase:) exact1 실패/paused·stopped2 argument8 issues를 기존 코드에서 확인했다. ‘완료/무음/실패만’ 세 상태의 canResume와 실패 카드 metadata 불변 대조군이다. zero execution이 아니다.
- Coordinator의 캐시 remainingCount로 Start/Resume 가능 조건을 판단하고, 시작은 retryFailed에 따라 처리 대상이 없으면 설정/체크포인트 변경 전에 반환한다. Panel은 canStart로 시작을 비활성화한다. 실패만 재시도는 failedCount로 별도 허용한다. 원본·프로젝트 형식·STT/렌더 엔진 변경 없음.
- terminal-action-green.xcresult는29 exact selectors executed/passed,0 failed/skipped,missing0이다. 새 terminalOnlyQueuesCannotResumeOrMutateOnStart(phase:)와 removingLastPendingCardDisablesResumeAndNewImportEnablesStart()를 포함하며 기존 순차/일시정지/설정 세대·실패만 재시도·완료 결과 보존을 확인했다. min29 zero-execution gate PASS.
- 소스 동결 후00.02.60(264) 새 후보를 지정했다. version-264.xcresult의 TaptionTests/versionMatchesCurrentReleaseCheckpoint() exact1/1 PASS,0 failed/skipped,min1 gate PASS. 정적 version/document validator와 임시 TEMP TRACE0건 확인. 실제 설치/전체 SHA/terminal 버튼 상태는 후속 게이트로 기록한다. 증거 ios/Reports/QUE003C292/.


### QUE003C292 · 264 실제 전달·메뉴·화면 조합

- 로컬 main511ee324dcb3d8a27f3b18d8cd58bbc04511f55e의00.02.60(264)를 canonical wrapper/서명 확인 후 무선 설치·실행했다. bundleVersion264/builtByDeveloper 및 실제 버전 상세의 전체 SHA 일치. 남은0개 큐 시작 disabled/Resume 부재, 설치 전후·UI/레이아웃 후 전체queue JSON 불변. 완료17/앱 보고 무음3/실패0은262 엔진 결과를 보존한 것이다. candidate-source.json/delivery-verdict.json/physical-264-source-identity.txt/jpg 참고.
- physical-264.xcresult와 physical-264-layout.xcresult 각각 RemoteControlUITests/testRemoteControlSession() exact1 실행/통과,0 실패/스킵. unchanged260 명령 호스트와264 앱을 구분한다. quit/exit0/lock 해제. 제품 관측을 러너 count와 분리한다.
- 실제 일반 파일→큐 사진/파일/폴더 하단 메뉴 전환·가로/세로·취소 후 부재를 캡처했다. 원본 선택/추가/출력 삭제 없음. native picker/iPhone은 OPEN.
- 기본 가로/세로 접힌 큐chrome54pt와 transportchrome54pt 일치/비겹침. AX64pt는 양쪽5pt 바깥 패딩 포함; negative overlap 대조군 거부. physical-264-collapse-layout-verdict.json 참고.
- 앱 글꼴+5/rose-paper·blue 가로·세로4조합 actions44pt/동일 중심행/비겹침. 좁은 폭은 가로 스크롤로 접기 버튼 노출·동작 확인. OS Dynamic Type/모든 테마/배율은 OPEN. 원래blue/−2 복원과 전체queue JSON 불변. theme-layout/style-restoration-verdict.json 참고.
- Special 좌/우·transport 상/하·회전6관측에서 큐 반대편/비겹침. 전체 맞춤에서 실제 삭제 disabled,8s 직후 Editing enabled. 이후 Settings/회전 뒤 final Fit0%/Read only여서 줌까지 원복됐다는 로컬 assertion 실패. 원인/기대 정책은 OPEN이며 원시 AX/화면 보존. physical-264-move-zoom-verdict.json은 배치 복원과 즉시 줌 복원만 통과한다.

## QUE003C293 · 메인 모두 시작의 공통 실행 조건

- 실제264 남은0개에서 표 시작 disabled인데 button.auto_caption_menu.start enabled=true. 실행하지 않고 main-start-before.txt/jpg/verdict에 음성 대조군 보존. main-start-before.xcresult host exact1/1,0 실패/스킵.
- duplicate-resume-red.xcresult exact duplicateConfirmationDisablesResumeWithoutChangingQueue() 실행1/실패1/issue1을 기존 소스에서 재현했다. Coordinator.canResume가 task/import/foreground-open/duplicate/stop 전제를 확인하고 canStartOrResume를 메인 환경/Popup/ContentView 어댑터에 전달한다. 설정/키보드/클립 변경 이전에 거부하며 엔진 변경 없음.
- main-start-green.xcresult Coordinator30/AutoCaptionCombinedQueuePipeline4 exact34 실행/통과,0 실패/스킵/missing. 최신 설정/실패만 재시도/결과 보존 포함; min34 gate PASS. main-start-selector-readback.json에 정확한 selector 보존.
- 소스 동결 후00.02.61(265) 버전4소유자 지정. checkpoint/설치/전체 SHA/두 시작 disabled·큐 기록 불변은 후속 게이트. 증거 ios/Reports/QUE003C293/.

- version-265.xcresult의 TaptionTests/versionMatchesCurrentReleaseCheckpoint() exact1 실행/통과,0 실패/스킵. min1 gate 및 version/document validator PASS. 소스34건과 합쳐 실행35/통과35이며 설치/화면 게이트는 별도다.


### QUE003C293 · 265 실제 전달·후보 식별 보정·검증 완료

- 로컬 main273276da7d3101a136da1d3e405f5a573bbd5dda의00.02.61(265), clean canonical device build/서명/expanded Swift5·Lifetimes·sandbox bypass·regex 인자 확인. AppBuildProvenance.commit_sha 및 실제 r2 UI 런 시작/끝의 전체 SHA/버전 일치. 최종 apps.bundleVersion265/builtByDeveloper와 launch readback 보존. delivery-verdict.json 참고. 이후 문서 커밋을 설치 앱 SHA로 주장하지 않는다.
- 초기 physical-265.xctestrun은 UITargetAppPath만 새 앱으로 지정했지만 DependentProductPaths에 남은260 Taption.app이 설치265를 덮어썼다. 실제 화면00.02.56(260)/8b7365f21bee18665e9b3ebaf3dfd8dccf345d93으로 확인했다. host는 exact1/1 PASS이나 candidate admission FAIL이며 제품 판정 제외다. wrong-app-finish로 quit/lock 해제 후 의존 앱 경로를 canonical265로 바꾸고 같은 후보를 재설치했다. Source 변경/새 후보 증가 없음; 원래 queue 전체 JSON 불변. physical-265-precondition-error.json과 r1 원시 기록 보존.
- **귀속 보정:** 위에264로 표기했던 layout-only/main-start-before의 런은 같은 이전 의존 경로가 있고 그 런 안의 실제 전체 SHA readback이 없다. 설치했다는 이유만으로264 제품 증거로 사용하지 않는다. 기존 실제264 source-identity/install 증거는 별도로 유효하지만 새 테스트 런을 자동으로 인증하지 않는다. 이전 기하/줌 관측·원 assertion 실패는 원시 사실로 보존하고 현재 후보 판정은 r2의 실제265 증거로 대체한다. 이전264 소스의 canStartCombinedRun에 eligible guard가 없었던 것은 소스 확인 사실이며 실제264 UI 관측과 구분한다.
- physical-265-r2.xcresult: RemoteControlUITests/testRemoteControlSession() exact executed1/passed1/failed0/skipped0,min1 gate PASS. 명령 host260 재사용과 실제 앱265를 구분했다. Python 제품 assertion/readback과 단순 host count를 분리한다. quit/exec79376 exit0/own lock 해제 확인.
- 실제265 remaining0의 표 Start disabled/Resume 부재, Main All Start disabled. 버튼을 눌러 작업을 실행하지 않았다. 전후 queue 전체 JSON 동일·완료17/앱 보고 무음3/실패0·표시6/보관14. 이는262 엔진 결과 보존이며265에서20개 재실행한 결과가 아니다. physical-265-r2-product-verdict.json 참고.
- 완료0085를 다시 열어 실제 영상1280×720/29.97fps/9:20와 waveform53769peaks/8levels를 확인했다. 원본 및 출력 삭제 없음. 직접 영상/SRT의 단일/큐 비교·외부 바이트 판정이 아니다.
- 실제265 한국어·앱 글꼴+5/rose-paper·blue ×가로/세로4조합은 actions44pt/같은 중심행/큐·transport 비겹침. font 값의 실제 '+5'를 숫자로 확인했으며 처음 '5' 문자열 비교 오류는 드라이버 오류였다. 추가 탭 없이 저장했고 종료 전blue/−2로 복원했다. theme-layout-verdict.json/font-value-harness-correction.json 참고. OS Dynamic Type/모든 테마·배율/가독성 손 판정은 OPEN.
- 글꼴+5에서도 가로/세로 collapsed queue54pt=transport chrome54pt(AX64−양쪽5); negative overlap 대조군 거부. 세로 펼치기도 관측. collapsed-layout-verdict.json 참고.
- 실제265에서8s(50%)→설정 열기/닫기/저장→회전6기록, 두 테마/큰 앱 글꼴4기록, transport 상하/Special 좌우·회전6기록 모두 Editing enabled/50% 유지. 큐 반대편/비겹침과 original top/right 복원 확인. settings-rotation-zoom-verdict.json/control-move-verdict.json 참고. 이전 미귀속 런의0% 발생 조작/원인은 미확정이며 현재 후보의 제품 실패로 올리지 않는다.
- 일반 파일→큐 하단 메뉴를 실제 캡처했고 native Files/폴더/Photos를 각각 열고 취소했다. 원본 선택/권한 추가/큐 추가 없음. native 서비스 AX는 wrapper/1pt 취소만 보여 실제 screenshot close X 좌표로 취소했으므로 전체 AX/VoiceOver PASS가 아니다. Photos의 차량 실내20:50 영상이 요청 원본인지 질문했고 선택/전체 인식·필터는 답변 전 OPEN이다.
- 내부 SRT20/MOV17 이전 해시·길이·sparse VFR/실제 sampled alpha 증거는 변경 없는 처리 소유자에서 재사용한다. 이번 후보에서 바이트를 다시 복사한 것으로 주장하지 않는다. Files/Photos 외부 바이트·독립 원본 해시·청취·실제 만료/peak자원·240Hz/120Hz·AUDI_A6/기준SRT·20분Photos·남은 편집 손 판정은 OPEN. C293 완료 항목만 temp.md에서 제거했다.
- 이번 새 소스34 exact 및 checkpoint1은35/35 PASS, 유효 physical command host는1/1 PASS다. r1 host PASS를 여기에 제품 통과로 합산하지 않는다. 도움말/iPhone/푸시/TestFlight는 보류 상태다.

## COL003F295 · 모음 프로젝트·초안 컷 편집의 현재 구조 조사

- 기준: main 0c0eb764f565492d7228ca4ccd740959783eb7a0, 작업 시작 git status clean/ahead8. 새 요청은21개 영상이며 이전 QUE002S289의20개 LRF 실행을 새21개 검증으로 인정하지 않는다. 이번 기록은 소스 확인이며 자동/실기기 테스트를 실행하지 않았다.
- BatchCaptionQueueStore.save/restore는 앱 내부 작업 폴더의 queue.json과 current.txt를 저장·복원한다. editableProjectURL은 항목별 편집 사본을 최초1회 만들고 이후 저장된 편집을 보존한다. 사용자 상위 모음 프로젝트의 저장/열기 manifest 및 자식 목록을 여는 경로는 현재 프로젝트/포맷 소유자에 없다.
- BatchCaptionQueueProcessingAdapter.preview/protectCurrentEditor는 카드 전환 전에 현재 네이티브 프로젝트 저장을 기다린다. run은 유효한 불변 체크포인트 또는 원본에서 처리한다. BatchCaptionQueueCoordinator.start의 성공 항목 제외 조건 때문에 편집한 완료 카드의 선택 재시작은 별도 구현이 필요하다.
- TaptionFCPXMLProjectSaveSnapshot은 subtitles/clips/cutCandidates/speechRanges/speechTimelineAnalysis/settings를 저장한다. 기존 자식 형식을 재사용할 수 있지만 상위 모음의 저장·복원과21개 전체 상태 유지가 입증된 것은 아니다.
- SubtitleBoundarySnapping+ClipTrim에는 자막·컷·플레이헤드·VAD 경계 후보 및 드래그/확정 스냅 정책이 있다. SmartCutVideoExporter는 일반 GOP 복사와 경계 GOP 재인코딩 방식이다. 존재 확인을 실제 오즈모21개의 편집·출력 품질 통과로 처리하지 않는다.
- 대표님께 재시작 범위, 개별/합본 출력, 외부 툴/회수 방식, LRF와촬영 원본MP4 처리 방식4개 선택을 질문했다. 답변에 의존하는 앱 소스 변경은 미실행이며 temp.md COL003F295의 완료 기준은 모두 OPEN이다. 기존 후보265·원본/완료 결과·기존 실패 증거는 유지한다.

## QUE003U296 · 큐테이블 카드3개 세로 최적화

- 기준: main0c0eb764f565492d7228ca4ccd740959783eb7a0에서 PanelView 하나의 앱 소스를 변경했다. 이전 COL003F295 temp/test 기록을 보존했다. source-freeze.json/source.patch에 변경 소유자·SHA256·dirty 상태·치수를 보존했다. 앱 후보 버전 변경·커밋·푸시·TestFlight·실기기 설치는 미실행이다.
- 구현: 파일명/상태와 해상도·FPS/길이를 각각 한 줄에 배치했다. 카드의 추가 세로8pt 패딩을 제거하고 공통44pt 터치 높이를 유지한다. 카드3개132pt+행 간격16pt+목록 inset6pt=154pt를 목록 최소 높이로 사용한다. 헤더/버튼 각44pt·19pt 외곽 여백·12pt 섹션 간격을 더한 최소 펼침 높이는304pt다. 작은 viewport의 외부 스크롤에도 이 목록 공간을 적용한다. 버튼 가로 스크롤의 높이는44pt로 고정하고 접힌 패널/위치 소유자는 변경하지 않았다.
- 오류: 카드의 오류 줄은 한 줄로 제한하고 경고 버튼에서 전체 메시지를 여는 popover를 추가했다. 큐 전체 메시지는 헤더 경고 버튼과 목록 하단 전체 텍스트로 남겨 카드 위 공간을 차지하지 않는다. 상세 조작/실패 카드의 실제 화면은 미실행이며 소스·컴파일 확인만 있다.
- 빌드: Xcode27, QUE001E261 Queue iPad(1C966013-1B02-4A53-BAB2-0032BC459AF1/iOS26.5), Debug arm64 시뮬레이터 BUILD SUCCEEDED/exit0. 공유 owner-aware lock·SWIFT_VERSION5·Lifetimes/disable-sandbox/bare-slash-regex·index NO를 사용했다. build.log/build.xcresult/build-exit-code.txt 보존, 종료 후 own lock 해제. named tests/XCUITest는 이번 요청에서 실행하지 않았고 xcresult를 테스트 PASS로 표현하지 않는다.
- 화면: 새 빌드의00.02.61(265) 개발 앱을 시뮬레이터에 설치·fixture 영상8초/SRT3개를 사전 로딩해 기존8개 draft 큐를 표시했다. simulator-after.png에서 A/B/C 카드3개 전체·상단 추가/시작/완료 항목 삭제/취소의 한 줄·transport 비겹침을 직접 확인했다. simulator-before.png는 홈 화면이므로 이전 UI의 A/B 증거가 아니다. sim-queue-before/after.json은 바이트 동일(SHA2560dec2f186dda8e66f320f1060ec5daacdbd535dbe2e9346697fdb2ff000dd371),8개/draft 유지. sim-install/launch 로그와 launch-settings.json에 입력을 기록했다. 실제 오즈모21개 분석 결과가 아니다.
- CUA에서 Simulator 이름/공식 앱 경로 선택 모두 Invalid app이며 UI 조작에 사용 가능한 연결을 얻지 못했다. simctl 설치·launch·스크린샷만 수행했다. 실기기/다른 크기·큰 글꼴·실패 상세·목록 스크롤 조작은 OPEN이다. 기존 큐 처리/저장/원본과 모음 프로젝트 설계에는 변경이 없다.

## LLC003S297 · 스마트 컷 싱크·복사·출력 이름 (2026-10-03)

- 기준: main0c0eb764f565492d7228ca4ccd740959783eb7a0, 원래 엔진의 불변 복사본과 현재 앱 엔진을 같은 Mac에서 실행했다. source-freeze-final.json에 앱4개/테스트 소유자 해시와 selector를 보존했다. Mac 엔진 실행·독립 출력 계측·시뮬레이터·실제 iPad는 서로 다른 게이트다. 증거는 ios/Reports/LLC003S297/summary.md/verdict.json/result-table.csv와 각 원본·출력·JSON·로그에 있다.
- 원인: 원래 H264 B-frame/AAC 입력은 video input 대기 중 준비된 audio input을 공급하지 않아61/157프레임에서 input stalled로 실패했다(59.14초). 압축 트랙 media-time의66.733ms와 표시시간의0을 구분하지 못했고 P-frame 재정렬 지연을 decoder delay로 사용해 유효한 GOP도 전체 인코딩했다. 고친 엔진은 edit mapping·keyframe 지연·이전 GOP reader preroll·준비된 트랙 공급을 사용한다. 경계 encoder는 필요한 경우만 생성한다.
- 오디오: 원래 rate/channel count의 Float32 PCM, 절대 프레임→샘플 경계 반올림, AAC decoder preroll,8192프레임 이하 무음 패딩을 적용했다. 실제 reader 실패를 무음 성공으로 바꾸지 않고 혼합 rate/channel·비선형 edit mapping은 거절한다. 원본 AAC 패킷 복사는 아니며 PCM 파일 용량은 증가한다. 전체 GOP만 바이트 무손실이고 임의 컷 경계 영상은 재인코딩이다.
- 출력76/76: 최대1799.9982초/53946프레임의29.97fps 기준 영상에서48kHz·44.1kHz 각각 매분30개+30컷 연결+순서 변경32개, 짧은 H264/HEVC Main10 B-frame4개, 스테레오/1.25초 지연/3.25초 오디오/무음의 연결 및 전체 복사8개가 통과했다. 모든 유지 프레임 ID/순서·표시 PTS·오디오 샘플 수·신호 지연·누적 드리프트를 독립 FFmpeg/NumPy로 대조했다.68개 펄스 측정의 지연/드리프트0샘플,8개 corner의 오디오 좌우 채널 차이0/무음 트랙 없음이다.
- 복사/속도:48kHz30컷 연결본53406프레임 중51780(96.96%)의 압축 패킷 SHA256이 원본과 같고 timestamp오차<1µs다. 경계1626프레임만 인코딩했다.320×180 Mac 단일 관측은 readiness만 고친 구 엔진24.479초(전체 인코딩/AAC)→현재3.609초(복사/PCM), 양쪽 독립 sync 검사는 통과했다. 이는 무수정 baseline·동일 오디오 압축·iPad/4K 성능 비교가 아니다.
- 계측 음성 대조군: 동일 HEVC 영상에서 오디오만50ms 지연한 negative-control은2205샘플/44.1kHz 오차로 실패했다. 프레임/샘플 수가 같아도 싱크 오류를 검출한다. 반복되는 동일 압축 payload의 원본 PTS 후보를 모두 보관하도록 oracle을 수정한 이전 중간 결과는 최종 판정에서 제외했다.
- 이름/안전: 영상제목_cut_01.mov부터 번호를 영속 예약하고 기존·동시 예약·대소문자 충돌·재시작·금지 문자/UTF8 길이를 검증했다. 기존 출력 경로 거절 시 파일 바이트 보존이 통과했다. 앱 저장 어댑터는 기존 Photos/Files 전달 경로를 사용한다. 실제 외부 저장 충돌/취소 보존은 OPEN이다.
- exact selector5개: exportCopiesWholeGOPsReencodesCutsAndKeepsEveryFrameInOrder(), timelineBuilderMapsHardCutsAndRejectsGaps(), compressedEditMappingPreservesPresentationTimeAndRejectsSpeedChanges(), outputNamesPersistAndNeverOverwriteAnExistingExport(), exportKeepsBFrameOrderAndLosslessAudioAcrossReorderedCuts(). focused-simulator-r5.xcresult/tests.json에서 SmartCutVideoExporterTests의5 executed/passed,0 failed/skipped/missing와 exit0/TEST SUCCEEDED를 확인했다. 마지막 테스트는48/44.1kHz PCM·B-frame 순서/복사·샘플 일치를 포함한다.
- 중간 러너 실패는 보존했다: 최초 fixture 공급 대기 중 중단, r2/diagnostic의24/22샘플 차이는 fixture 영상 timescale600의 반올림, r4의 예외는 테스트 audio input에 금지된 mediaTimeScale 지정이었다. 정밀 영상 timescale+audio 기본 timescale인 r5에서 모두 통과했다. r5의 후속 simctl diagnose 수집 정체만 종료했고 xcodebuild는 정상exit0/유효xcresult로 끝났다. 제품 크래시/통과로 바꾸지 않는다.
- 업스트림: 공식 LosslessCut3.69.0/SmartCut issue와 FFmpeg9.0.2 확인, 참고 문서에 링크·라이선스·선택 이유를 기록했다. 앱에 새 dependency/GPL 코드를 추가하지 않았다.
- 후보 준비: 기존 로컬 main 커밋·iPad 개발 설치 승인으로4개 버전 소유자를00.02.62(266)으로 함께 갱신했다. static version/document/diff 검사는 통과했다. release-checkpoint의 최초 괄호 없는 필터는0실행으로 zero gate FAIL이며 PASS에서 제외했다. 괄호를 유지한 r2 xcresult의 정확한 TaptionTests/versionMatchesCurrentReleaseCheckpoint()는1 executed/passed,0 failed/skipped와 exit0다. focused5/min5와 checkpoint1/min1 zero gate 모두 통과했다. source writer는 동결됐고 공유 lock은 각 실행 후 해제됐다.
- 설치 전 전제 기록: 이전 265는273276da7d3101a136da1d3e405f5a573bbd5dda였다. 외부 FileProvider UUID의 CoreDevice 직접복사는 ContainerLookupErrorDomain7로 실패했고, 이 중간 전제를 원본 없음/제품 오류로 해석하지 않았다. 이후 정상 앱 경로에서 원본을 확보한 아래 결과가 최신 근거다.
- 후보 전달: 깨끗한 로컬 main441cf490c8c84b18656f2a20e7a326b3821cc536을 canonical Xcode27 device wrapper/owner lock으로 빌드(성공·서명), devicectl로 설치했다. 설치 metadata00.02.62/266/com.taption.studio, 실제 도움말 전체 SHA readback을 두 물리 실행에서 확인했다. source.json/candidate-source.json/device-build·install 로그와 final-photo-source-identity.jpg에 근거가 있다. 재사용 260 UI 명령 호스트와 실제 266 AUT를 구분하며 xctestrun의 UITargetAppPath/DependentProductPaths는 266 앱을 가리킨다.
- 실기기 명령 호스트: physical-266.xcresult와 physical-266-photos.xcresult 각각 정확한 RemoteControlUITests/testRemoteControlSession() 1 executed/passed,0 failed/skipped, exit0다. 각 종료 후 own lock 해제, 마지막 quit와 정상 앱 재실행·원래 0085 완료 카드 재열기·원본 16786프레임/135행을 화면 확인했다. 호스트 PASS는 아래 오디오/프레임 계측과 별도다.
- 실제 원본: 앱의 원본 보존 Final Cut media bundle로 Downloads/DJI_20260619150841_0085_D.LRF를 회수했다. 원본497529868 bytes/SHA256 f95999495775f02721aa9b1296e71eadf8b011348934725063b4bbf9b0a7e127, H264 1280×720/30000÷1001fps/16786프레임, AAC48kHz mono다. original-reference.json·zip·probe 보존. LRF 전체 컷 출력 _cut_01.mov(582645270 bytes)과 [15007,16775]→[1805,3585]→[9005,10785]의 _cut_02.mov(196408388 bytes)를 실제 앱에서 만들고 회수했다. 전체 16786/재배열5328프레임, 오디오 샘플 수·지연·드리프트 차이0, 영상 PTS 최대0.334µs/복사 PTS 최대0.667µs다. 압축 패킷 원본 SHA 일치율은100%/97.97%(5220복사·108경계 인코딩). 렌더 시간11.800초/7.532초이며 저장 창·전송·청취 시간은 포함하지 않는다.
- AAC 계측 전제 수정: 처음 raw FFmpeg PCM 비교는 실패했다. 독립 CoreAudio ExtAudioFile의 원본 packet table이 priming2112/valid26883008을 보고했고, Apple 공식 AAC implicit-delay 설명 및 원본 elst/sgpd/sbgp 검사와 일치한다. 이를 출력에 맞춰 추정하지 않고 원본의 재생 기준으로 사용했다. 같은 기준의 CoreAudio/FFmpeg PCM 차이는 최대4.77e-7, 실제 LRF 155개 정규화 상관 기준점의 지연·드리프트0샘플이다. 전체 출력의 끝1450샘플 무음은 실제 음성 끝부터 영상 끝까지의 보존이다. 최초 실패·광범위 lag 진단·독립 디코더·real-lrf-measurements-r2.json을 모두 보존했다. 앱 출력 바이트나 엔진을 이 판정 때문에 변경하지 않았다.
- 실제 LRF oracle 대조군: 10/60/180/300/500초의 원본 기준5곳에서 정상 출력은0샘플, 메모리상50ms 지연을 넣은 대조군은2400샘플로 모두 거부됐다. normalized-lrf-negative-control.json에 기록했으며 제품 입력·출력은 변경하지 않았다. 기존44.1kHz 합성 대조군과 별도인 계측 교정이며 출력 사례 수를 늘리지 않는다.
- 30분 실제 Files→Photos 경로:1799.9982초/53946프레임/320×180/29.97fps/48kHz 생성 입력을 iPad에 제공했다. 정상 FCPXML import로 매분30개의 임의 프레임 컷을 연결(53406프레임/1781.9802초)하고, 실제 Photos 저장·앨범 선택·photos_direct 로드·파일명 LLC003S297-sync30m-48k_cut_01.mov와 PHAsset16A91FA5-2DF5-4F21-9A79-D31CE4D99CC5/L0/001을 확인했다. 첫 출력 렌더31.728초/51780복사·1626경계 인코딩이다. 앨범 선택은 기존 타임라인에 정상 추가돼106812프레임이 되었으며 이 합본을 30분 출력으로 판정하지 않았다. PHAsset 하나만 참조한 별도 검사 프로젝트의 재출력(53406복사·0재인코딩/19.810초)을 controlled Files fallback으로 회수했다. 이 fallback은 XCTestConfigurationFilePath로 유도했으며 실제 사진 권한 실패로 해석하지 않는다.
- 사진 경로 최종 출력: physical/sync30m-from-photos.mov(370581164 bytes/SHA25609e93219b1b4c692205a1db224f192225b3ee5022ecd457c7ba7bef2b89bd945)의 독립 FFmpeg 검사에서 유지 프레임 ID53406개 전체·PTS·85535050 오디오 샘플·888개 펄스 지연/드리프트0, 원래 생성 입력 대비 압축 패킷51780개 SHA 일치(96.96%), Float32 PCM 파형 최대차2.68e-5/RMSE최대2.63e-7을 확인했다. Photos의 저장 전 원본 컨테이너 SHA는 회수하지 못했으므로 원래 생성 입력과 최종 재출력의 대조 범위다. source ID·설정·동작·render/save 이벤트·측정 JSON을 physical/에 보존했다. 외부 Downloads 저장은 화면/완료 callback 성공이며 바이트 readback은 OPEN이다.
- 추가 하네스 전제: UI 러너가 같은 266 앱을 재설치해 Data container UUID가 바뀌었다. 이전 절대 경로 preload가 기존 LRF/번들 fixture를 열었던 시도는 30분 PASS에서 제외하고, copy-to가 보고한 새 실제 경로·파일명·53406프레임을 확인한 r2만 사용했다. 자막0개인 검사 프로젝트의 Final Cut bundle 버튼은 기존 nonempty-caption guard로 반환하므로 Photos 원본 bundle 회수는 미실행이다. 이름 _cut_03.mov의 추가 LRF Photos 저장은 성공했지만 독립 byte/sync 검사 사례 수에 넣지 않는다. 실제 결과/원본/시도 로그를 삭제하지 않았다.
- 보존: stopped 큐20개(visible6/archived14,17 completed/3 app noSpeech/0 failed)의 검사 전후 JSON은 바이트 동일(SHA2569276c70c15cda1e6ad110a296575155d9fb664df8e32852394e88bda0734a602), 모든 ID·설정·artifact proof가 유지됐다. output-names.json에서 LRF1~3, 생성 입력/사진 입력의 번호 예약을 readback했다. 실제 3카드 UI도 확인했으며 QUE003U296의 실패 상세·작은 viewport·큰 글꼴은 OPEN이다.
- 최종 증거: physical/physical-verdict.json·physical-result-table.csv·physical-artifact-manifest.json에 독립 물리 출력3/3, 출력/원본 SHA·오디오 파형 기준2e-4·경로·계측 수·렌더 시간·OPEN을 모았다. 후보의 소스/테스트9개 해시는 동결 기록과 일치한다. 합성76개, 시뮬레이터5개, 버전1개, 실제 명령 호스트 각1개와 물리 출력3개는 합쳐 한 테스트 수로 보고하지 않는다.
- 남은 게이트: 식별되지 않은 촬영 원본 MP4/기존 앨범 원본·외부 Files 바이트/Photos 원본 컨테이너 SHA·실제 취소/실패 보존·청취/손·메모리/발열/백그라운드 만료·4K 및 Debug/Release240Hz/120Hz. 생성 입력의 Photos 성공으로 이전20분50초 원본 필터·AUDI_A6·0085 언어/청취·COL003F295를 닫지 않는다. push/TestFlight는 보류다. app 후보 SHA는441cf490c이며 이후 증거 문서 커밋은 새 앱 후보가 아니다.

## CLP003S298 · 클립 트림과 무음 원본 프레임 동기화 (2026-10-03)

- 입력: 첨부33.762초 녹화와 실제 iPad0075 편집 프로젝트의 읽기 전용 사본. 30000/1001fps·1039프레임, 컷239/410, progressive silence0..<525·1007..<1039. 원본/완료 큐는 변경하지 않는다. ios/Reports/CLP003S298/initial-observation.json·original-0075-editor 참조.
- 로그 범위: automation5176행은2026-10-02T19:52:52Z~10-03T00:28:44Z, input3242행은10-02T17:12:10Z~10-03T00:28:23Z이며 녹화의16:27Z가 없다. iCloud 최신10월1일, device LogPackages 열거도 실패했으므로 해당 과거 오류 로그는 미확보다. 0개 오류/제품 PASS로 계산하지 않는다.
- 원인: NLESubtitleTrimSync.recomputedSubtitles의 isGap 무조건 제외. 소스가 잘려 자막은 이동하지만 무음 길이는 그대로 남아 겹침이 생긴다. registerNLETimelineEdit의 projection-only before도 무음을 제외해 Undo가 소실시켰다.
- 수정: 미디어 안 무음을 원본 프레임으로 재투영/클리핑·삭제하고, 같은 무음의 맞닿은 조각만 합쳐 ID를 보존한다. 실제 타임라인 빈 공간은 연결하지 않는다. Undo before에 명시적 무음을 포함한다. UI 레이아웃·원본 디코드·패키지·프로젝트 형식은 바꾸지 않았다.
- 재현: baseline.xcresult exact5 executed/1 passed/4 failed/0 skipped,exit65. 무음0..<525가0..<115로 줄어야 하는데 유지되는 실패와 소스 구조 Undo 실패를 보존했다. 원본 밖 무음 대조는 통과했다.
- 집중 회귀: focused-r1.xcresult exact11 executed/passed,0 failed/skipped/missing,exit0, min11 zero gate PASS. focused-verdict.json에 모든 selector/기능 소스·테스트 해시가 있다. 앞/뒤 트림·완전 소모·prefix 제거·연속/불연속 무음·원본 밖 무음·자막/VAD·Undo/Redo를 검증했다.
- 후보 사전 검증: release-checkpoint.xcresult의 exact versionMatchesCurrentReleaseCheckpoint()1/1 PASS·0 failed/skipped, 기능 소스4개 해시가 focused 실행과 일치한다. 문서·버전·diff 검사 PASS. 기능 소스 동결 후 기존 로컬 main 커밋·개발 iPad 설치 승인으로00.02.63(267)을 전달했다. 실제 설치/readback/경계 드래그·새 실기기 로그·원본 큐 보존의 신규 증거는 아래에 기록했다. 이전266 증거를 재사용해 닫은 게이트는 없다. 다른 temp 항목/청취/손/성능/상위 모음/TF·푸시는 별도다.

- 실기기 완료 근거 추가: 로컬 main ed21e533fce5aa9f6894122010eff17d935b9b2a의00.02.63(267)을 Xcode27 wrapper로 빌드·서명·설치했고 실제 iPad 상세 버전/빌드/전체 SHA가 일치했다. 첫 앞83프레임 축소에서1039→956, 앞 무음525→442·끝 무음924..<956,8개 행 ID/텍스트/출처가 저장 sidecar와 일치했다. 추가 앞20프레임의956/442↔936/422 Undo/Redo와 뒤40프레임의956/8행↔916/7행 Undo/Redo가 실제 화면에서 통과했다. 모든 관측 overlap0, 실제 영상·파형 표시, 새 nle_clip_adjusted 3건 source_remap/status=ok다.
- 명령 호스트: physical-267.xcresult exact1/0/1/0은 화면 밖 클립 isHittable 판정의 하네스 실패이며 앱 크래시/제품 실패로 분류하지 않는다. 접근 변경 후 physical-267-r2.xcresult exact RemoteControlUITests/testRemoteControlSession()1/1/0/0·exit0·min1 zero gate PASS다. 호스트 PASS와 독립 저장 프레임·화면 판정을 구분한다. 새 프로젝트 Save 뒤 히스토리 정리 이후 Undo와 가상화 클립 준비 wait 실패는 해당 회귀 PASS 근거에서 제외했다.
- 보존: 원래0075 편집 프로젝트34개 파일의 모든 해시와 stopped 큐152,733바이트/SHA59fbaa2405137556efbeeedd7e104ac30e0744a7c34aa8b2b00e0e00f34e295e가 전후 일치한다. 표시0/보관20 현재 상태를 유지했다. 생성 사본·실제 로그·화면·프레임 출력은 ios/Reports/CLP003S298/summary.md와 verdict.json에 보존했다. 원본 LRF는 Files에서 읽었으며 직접 외부 파일 해시는 파일 서비스 lookup 실패로 OPEN이다. 종료 후 일반 환경으로 앱 실행 exit0을 확인했다.
- OPEN 유지: 확장/취소·큐 실행 중 동시 편집·프레임별 화면 지연·손/청취·120Hz/240Hz·메모리/발열, 녹화 시각 과거 로그/검은 프리뷰/헤더 불일치. 기존 temp 게이트와 help/iPhone/push/TestFlight를 닫지 않는다. 뒤따르는 증거 문서 커밋은 새 앱 후보가 아니며 설치 앱 소스 SHA는 ed21e533f다.
