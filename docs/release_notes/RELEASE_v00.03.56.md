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
- iPad Pro 12.9(6세대), 같은 소스의 개발 서명 Release 앱: 위 두 테스트 통과. 업로드본의 설치와 실행은 아닙니다.
- 시뮬레이터 Release, 896 KB, iPad: 재생·탐색·분할 경로와 마커 키보드·팝업 경로 통과, 충돌 없음. `testBasicFlowEditModeTypeAndExit`는 Return 판정에서 실패했고 Debug에서도 같습니다. 팝업 4건은 건너뛰어 재지 못했습니다.
- 전체 단위 테스트와 전체 UI 테스트는 이 후보에서 돌리지 않았습니다.
- TestFlight: `58f5a121a`에서 아카이브, IPA 읽기 확인 일치, 업로드 완료, `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`(전달 ID `366dcff2-5621-4582-883e-3260804bf494`, `ios/Reports/TestFlight/00.03.55-361.json`). App Store Connect API에서 빌드 361이 `VALID`이고 `Internal` 그룹에 연결됨을 확인했습니다.
- TestFlight로 받은 361의 설치, 실행, 영상 열기는 아직 확인하지 않았습니다. 위 실기기 결과는 같은 소스를 개발 서명으로 빌드한 앱의 결과입니다.

## Candidate-specific unproved gates

- iPhone 11 Pro에서 영상 열기. iPad의 360 동작은 관찰하지 않았습니다.
- Return으로 자막 입력이 끝나는지(`ACTION_ITEMS.md`).
- 첫 시작과 7개 챕터의 실제 손가락 통과(iPad, iPhone), 라이트 테마, VoiceOver, 하드웨어 키보드 연결 상태(`ACTION_ITEMS.md` FEAT-002H).
- 결과로만 판정하는 동작: 셔틀 속도, 길게 눌러 반복과 연속 탭의 구분, 스냅 위치.
- `hello@bokkiyaw.com`, `support@bokkiyaw.com` 메일 수신 확인.
- 숨긴 클립 칩의 VoiceOver·Switch Control 실제 사용과 자막 약 1,000개 측정(FEAT-027).
- 릴리스 블로커와 PV·BUG 항목의 실기기 증거(`ACTION_ITEMS.md`).
