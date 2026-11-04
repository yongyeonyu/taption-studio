# Taption 00.03.59 (365)

- Release app version: `00.03.59`
- Document version: `00.03.59-ios`
- App build number: `365`
- Candidate source: the `main` commit that carries this version cut. Later source
  changes need the next cut.

## Changes

- 364 대비 — **수정**: iPhone 세로 화면의 스타일 프리셋 이름 입력칸을 탭하면 키보드가 뜹니다. 입력칸이 영상 영역 위에 있어 탭을 영상 쪽에 빼앗기던 문제입니다.
- 363에서 바로 올라오는 경우 364의 추가 사항도 함께 받습니다: 문제 신고 공유(FEAT-012), 미디어 관리자(FEAT-009), 스타일 프리셋과 브랜드 키트(FEAT-014), 오프라인 리뷰 패키지(FEAT-017), 아바타 시트 가져오기와 라이브러리(FEAT-022), 테마 다듬기(FEAT-001).

## Evidence status

- 시뮬레이터 Debug: 기능별 보고서 `ios/Reports/SUPDGN1104/`, `MEDMGR1104/`, `STYPRS1104/`, `REVPKG1104/`, `AVTPCK1104/`, `THMPOL1104/`.
- 여섯 기능을 합친 iPad 11 회귀 묶음 127건 통과(`ios/Reports/THMPOL1104/regression-ipad.xcresult`).
- 이 수정을 담은 개발 빌드로 iPhone 18 Pro Max에서 일부를 실행했습니다(`ios/Reports/DEVTST1104/result.md`). 그 빌드의 라벨은 364이고, 이 후보의 업로드 빌드 자체는 설치하지 않았습니다.
- 그 실행에서 `ReviewPackageUITests`는 테스트가 Mac 경로를 읽어 실패했습니다. 테스트를 고친 뒤 기기에서 다시 돌리지 않았습니다.
- `BasicFlowSmokeUITests/testBasicFlowEditModeTypeAndExit`는 원인 미확정으로 실패 중입니다(`ios/Reports/RTNKEY1104/`).
- 전체 단위 테스트와 전체 UI 테스트는 이 후보에서 돌리지 않았습니다.
- 이 후보의 버전 체크포인트와 `StylePresetsUITests`는 iPhone 시뮬레이터에서 통과했습니다(`ios/Reports/DEVTST1104/cut365.xcresult`).
- 업로드: IPA 판독 일치, Apple 수락, `BUILD=VALID`, `IMPORT=VALID`, Release 스택 게이트 896KB(`ios/Reports/TestFlight/00.03.59-365.json`). Internal 그룹 표시와 설치는 확인하지 못했습니다.

## Candidate-specific unproved gates

- 실제 사용자 팩이 있는 기기에서 업데이트 뒤 팩 유지. 구버전 위치의 테스트 팩은 iPhone 18에서 목록과 삭제를 확인했습니다.
- TestFlight로 받은 361~365의 설치, 실행, 영상 열기.
- 편집 중 미디어 복사와 재연결 뒤 내용 유지, 프로젝트 재열기 뒤 실행 취소.
- Mail 작성 화면, 실제 공유 대상, 파일 선택으로 키트·의견·아바타 팩 가져오기.
- 미디어를 넣은 큰 리뷰 패키지, 4GB 초과 파일 압축.
- 아바타 가져오기의 실기기 메모리와 발열.
- 테마 변경의 실제 화면 확인.
- 키보드 숨김 뒤 자막 편집이 실제로 끝나는지(`ACTION_ITEMS.md`).
- 예시 프로젝트로 시작하는 시작하기의 실기기 동작, 도움말의 라이트 테마, VoiceOver, iPhone 가로 화면.
- 첫 시작과 7개 챕터의 실제 손가락 통과(iPad, iPhone), 하드웨어 키보드 연결 상태(`ACTION_ITEMS.md`).
- `hello@bokkiyaw.com`, `support@bokkiyaw.com` 메일 수신 확인.
- 릴리스 블로커와 PV·BUG 항목의 실기기 증거(`ACTION_ITEMS.md`).
