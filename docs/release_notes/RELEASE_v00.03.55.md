# Taption 00.03.55 (361)

- Release app version: `00.03.55`
- Document version: `00.03.55-ios`
- App build number: `361`
- Candidate source: the `main` commit that carries this version cut. Later source
  changes need the next cut.

## Changes

- 360 대비 — **수정**: iPhone에서 예제, 사진 앱, 폴더 중 어디서 영상을 열어도 앱이 튕기던 문제를 고쳤습니다.
- 360의 변경 사항(새 첫 시작, 7개 챕터 36단계 튜토리얼, 연결선과 화살표, 연락처 변경, 옛 도움말 삭제)은 그대로 포함됩니다.

## Evidence status

- iPhone 18 Pro Max, 수정 소스의 Release 앱, 커밋과 컷 이전(`ios/Reports/IPHCRS1103/`): `HelpPracticeUITests/testAFirstStartGoesFromWelcomeToTheFirstRunSteps`, `HelpPracticeUITests/testAStepPassesOnlyForTheAskedGesture` 통과. 새 크래시 로그 없음.
- 대표님 손 확인(같은 설치본): 사진 앱 영상 선택과 폴더 파일 열기 정상.
- 시뮬레이터 Release, 스택 제한: 1008·896·832 KB 통과, 768 KB 크래시. 첫 시작 경로 기준이며 더 깊은 편집 경로는 재지 않았습니다.
- 전체 단위 테스트와 전체 UI 테스트는 이 후보에서 돌리지 않았습니다.
- 이 후보의 TestFlight 업로드와 처리 상태, 설치, 읽기 확인은 아직 기록되지 않았습니다.

## Candidate-specific unproved gates

- iPad와 iPhone 11 Pro에서 영상 열기. iPad의 360 동작도 관찰하지 않았습니다.
- 첫 시작과 7개 챕터의 실제 손가락 통과(iPad, iPhone), 라이트 테마, VoiceOver, 하드웨어 키보드 연결 상태(`ACTION_ITEMS.md` FEAT-002H).
- iPad에서 튜토리얼 2단계 수정 확인.
- 결과로만 판정하는 동작: 셔틀 속도, 길게 눌러 반복과 연속 탭의 구분, 스냅 위치.
- `hello@bokkiyaw.com`, `support@bokkiyaw.com` 메일 수신 확인.
- 숨긴 클립 칩의 VoiceOver·Switch Control 실제 사용과 자막 약 1,000개 측정(FEAT-027).
- 릴리스 블로커와 PV·BUG 항목의 실기기 증거(`ACTION_ITEMS.md`).
