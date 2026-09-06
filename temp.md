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
- 진행: 전체 Simulator 단위 테스트는 `7,319 PASS / 2 SKIP / 0 FAIL`,
  이전 canonical XCUITest의 제품·fixture·호스트 실패를 분리한 뒤 관련 집중
  회귀와 iPad 물리 XCUITest를 통과시켰다. Global Canvas는 clean main
  `bf478ffd90ae`의 `00.02.00 (202)`에서 절대 손가락 X 매핑으로 수정했고
  Simulator 계약 `79 / 79`, drag `1 / 1`, pinch 회귀 `1 / 1`이 PASS했다.
  같은 202 Debug test host의 25-plan iPad 인앱 콘솔은 `18 PASS / 6 SKIP /
  1 unmet`이며 unmet은 실행 0건인 Photos 권한 사전조건이다. current-session
  로그에서 Small/Large 자동 자막과 컷 분석의 `automatic_concurrent` 경로가
  각각 동시 시작하고 정상 종료했으며 thermal은 nominal이다. 80% fallback은
  이번 세션에서 실행되지 않아 미검증으로 유지한다. 실행 중 발견한 콘솔 앱
  bundle ID 오류를 수정·검증해 clean main `25205b423451`에 푸시했다. 같은
  202 제품의 build/codesign과 iPad 개발자 앱 readback은 PASS했지만, 최신
  Global Canvas 물리 XCUITest는 iPad의 `Enable UI Automation`이 꺼져 있어
  `0 executed / product not evaluated`다. 해당 기기 설정, Photos 권한,
  대표자 직접 터치·육안·VoiceOver, iPhone·출력 픽셀·장시간 thermal 및
  나머지 `test.md` 복합 게이트는 계속 미완료다.
- 상태: 실행 중.
