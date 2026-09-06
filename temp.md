# temp.md — 미완료 구현 큐

`temp.md`에는 소스 구현이 남은 항목만 유지합니다. 실기기·TestFlight·출력 픽셀·VoiceOver·성능·thermal 검증은 `test.md`가 소유하며, 완료 이력은 Git과 `ios/Reports/`에서 확인합니다.

## QE9A4M2Q7V — `test.md` 전수 실행 중 발견 결함 수정

- 요청: `test.md`의 미완료 검증을 모두 처리하고, 실행 중 재현되는 제품
  결함은 해당 소유자 범위에서 즉시 수정·회귀 검증한다.
- 원인 분석: 현재 63개 미완료 묶음 행에는 현행 후보 검증, 과거
  source/build 고정 재현, iPad·iPhone, 대표자 직접 터치·육안·VoiceOver,
  장시간 성능·thermal, Files·Photos·iCloud, TestFlight/App Store 외부
  상태가 섞여 있다. 실행 기준 없이 일괄 PASS 처리하면 서로 다른 후보와
  증거 표면이 합쳐지고, 제품 실패와 fixture/자동화 실패가 혼동된다.
- 해결 방안: 인터뷰에서 과거 후보 처리, 직접 관찰 방식, 수정·배포 권한을
  확정한다. 이후 각 행을 현행 실행·과거 증거 감사·외부 승인·대표자 관찰로
  분류하고, 자동화 가능한 항목부터 동일 후보에서 실행한다. 제품 실패만
  `재현 → 경쟁 가설 → 최소 구분 측정 → 소유자 한정 수정 → 집중 회귀`로
  처리하며, 앱 소스가 바뀐 경우에만 새 version/build 후보를 만든다.
- 확정 기준: 구버전 고정 행은 기존 증거를 감사해 현행 계약으로
  이관·정리하고, 유효한 계약은 현행 후보에서 전수 실행한다. 자동화 뒤
  직접 터치·육안·VoiceOver·계정 조작은 대표님과 단계별로 확인한다.
  검증된 수정의 commit/push, 필요한 새 version/build, TestFlight 업로드와
  Internal 그룹 연결까지 승인되었으며 공개 제출은 범위에 포함하지 않는다.
- 진행: QE 표면 매트릭스 `13 / 13`, 실행 가능 행 연결 `238 / 238`, 전체
  Simulator 단위 테스트 `7,319 / 7,321`(실패 0, 의도적 skip 2), Python
  스크립트 테스트 `1,274 / 1,277`(실패 0, 의도적 skip 3), 자동 자막 중첩
  `32 / 32`, 현행 AI/공용 메뉴/version 계약 `14 / 14`, 커스텀 테마·AI·
  Noise Filter UI 및 Settings 릴리스 게이트가 각각 `1 / 1` PASS했다.
  실기기 QE에서 발견한 AI 탭과 Noise Filter 하위 제어 접근성 식별자 덮어쓰기
  결함을 수정했다. `00.01.97 (199)` iPad 인앱 콘솔은
  `18 PASS / 6 SKIP / 1 unmet` Photos permission, 자동 자막과 컷 분석의 실제
  동시 실행·각 terminal
  완료, crash/fatal 0, thermal nominal을 확인했다. 집중 기기 테스트는 호스트
  소스 검사 9건을 정직한 SKIP으로 분리한 뒤 `10 PASS / 9 SKIP / 0 FAIL`,
  동일 호스트 검사는 Simulator `19 / 19 PASS`다. 현행 `00.01.98 (200)`의
  깨끗한 iPad Air 11-inch (M4) Simulator에서 canonical XCUITest를 직렬
  전수 실행해 `28 PASS / 67 FAIL / 6 SKIP`으로 전체 lane은 FAIL이다.
  실패에는 잘못된 기기 목적지·물리 fixture/모델 전제, 오래된 SRT와 Return·
  특수 버튼 계약, 개별 재현이 필요한 UI 동작이 섞여 있다. 이 중 400pt 초과
  Simulator 키보드 높이에서 80pt를 빼 재생 컨트롤을 키보드 안에 놓던 결함과
  지속 애니메이션 대기 정지를 수정했고, 레이아웃 `17 / 17`, 실제 좌표 탭·
  다중 자막 이동·키보드 유지 XCUITest `1 / 1`이 PASS했다. 전체 101건은
  집중 결과로 승격하지 않으며 남은 실패 정리 뒤 canonical 재실행이 필요하다.
  `QF9S5M2K7R`에서 iPad Pro 12.9-inch (6세대)의 실제 터치 XCUITest를
  복구해 키보드/L-handle, pinch, 2손가락 slice, STT prewarm/drag와 영상 분석
  VAD/Cut/설정 저장·재실행을 각각 `1 / 1 PASS`로 확정했다. Auto Caption
  팝업 위에서도 window-level 영상 drag recognizer가 살아 Cut 탭 터치를
  가로채던 제품 결함을 팝업 입력 차단 조건으로 수정했고 소스 회귀
  `36 / 36`, 관련 Python `191 / 191`도 PASS다. 실기기 로그의 컷 수는
  `VAD 2 -> 1`, `+10 = 63`, `-10 = 4`, 재실행 `4`, thermal `0`, memory
  pressure `normal`이다. iPad Downloads에 대상 영상이 없는 Files-picker
  항목과 iCloud entitlement가 없는 Debug 테스트 호스트의 실제 iCloud
  업로드는 외부 전제라 `test.md`에 미완료로 유지한다. 전체 101건의 남은
  실패 정리, Photos 권한, 대표자 육안/VoiceOver 확인도 계속 필요하다.
- 상태: 실행 중.
