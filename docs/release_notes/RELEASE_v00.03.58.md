# Taption 00.03.58 (364)

- Release app version: `00.03.58`
- Document version: `00.03.58-ios`
- App build number: `364`
- Candidate source: the `main` commit that carries this version cut. Later source
  changes need the next cut.

## Changes

- 363 대비 — **추가**: 문제 신고에서 동의 전에 내용을 볼 수 있고, Mail 외에 파일로도 공유할 수 있습니다(FEAT-012).
- 363 대비 — **추가**: 프로젝트 메뉴와 iPhone 더보기의 미디어 관리자. 목록, 재연결 비교, 프로젝트로 복사와 취소, 미사용 참조 제거, 임시 파일 용량(FEAT-009).
- 363 대비 — **추가**: 자막 스타일의 내 기본값에서 여는 스타일 프리셋과 브랜드 키트 내보내기·가져오기(FEAT-014).
- 363 대비 — **추가**: 브라우저로 여는 오프라인 리뷰 패키지와 의견 가져오기(FEAT-017).
- 363 대비 — **추가**: 정사각형 아바타 시트 가져오기, 아바타 팩 라이브러리, 프로젝트 아바타 교체의 중단 복구(FEAT-022).
- 363 대비 — **변경**: 팝업 행 테두리가 강조색에서 중립색으로, Obsidian Gold 기본 파형이 따뜻한 색으로 바뀝니다(FEAT-001).

## Evidence status

- 시뮬레이터 Debug: 기능별 보고서 `ios/Reports/SUPDGN1104/`, `MEDMGR1104/`, `STYPRS1104/`, `REVPKG1104/`, `AVTPCK1104/`, `THMPOL1104/`.
- 여섯 기능을 합친 iPad 11 회귀 묶음 127건 통과(`ios/Reports/THMPOL1104/regression-ipad.xcresult`).
- 업로드 뒤 수정본 개발 빌드로 iPhone 18 Pro Max에서 일부를 실행했습니다(`ios/Reports/DEVTST1104/result.md`). 업로드된 빌드 자체는 설치하지 않았습니다.
- `BasicFlowSmokeUITests/testBasicFlowEditModeTypeAndExit`는 원인 미확정으로 실패 중입니다(`ios/Reports/RTNKEY1104/`).
- 전체 단위 테스트와 전체 UI 테스트는 이 후보에서 돌리지 않았습니다.

## Known defect in this upload

- iPhone 세로 화면에서 스타일 프리셋 이름 입력칸에 키보드가 뜨지 않습니다. 수정은 소스에 있고 이 업로드에는 없습니다(`ios/Reports/DEVTST1104/result.md`).

## Candidate-specific unproved gates

- 실제 사용자 팩이 있는 기기에서 업데이트 뒤 팩 유지. 구버전 위치의 테스트 팩은 iPhone 18에서 목록과 삭제를 확인했습니다.
- TestFlight로 받은 361~364의 설치, 실행, 영상 열기.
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
