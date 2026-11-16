# Taption 00.03.63 (369)

- Release app version: `00.03.63`
- Document version: `00.03.63-ios`
- App build number: `369`
- Candidate source: the `main` commit that carries this version cut. Later source
  changes need the next cut.

## Changes

- 368 대비 — **변경**: 앱 기기군을 iPad 전용으로 바꿨습니다(첫 유료 출시, US$14.99 일회성 구매). 테스트 호스트는 iPhone 측정용으로 "1,2"를 유지합니다.
- **추가**: 앱 개인정보 매니페스트(`PrivacyInfo.xcprivacy`)와 한국어 권한 안내 문구.
- **변경**: Release 빌드는 sandbox 영수증(TestFlight·심사)에서도 내부 설정 화면을 열지 않습니다. 설정의 "Coming soon" AI 탭을 숨겼습니다.
  시뮬레이터 Release 빌드만 예외로 sandbox 영수증을 내부 채널로 봅니다(Release 스택 게이트의 UI 테스트용, 기기 동작은 같음). 이 변경은 369 업로드 전에 같은 번호로 반영했습니다.
- **수정**: iPad Release 앱이 첫 화면에서 896KB 스택 게이트를 넘던 문제 — 41개 화면 상태 클래스의 `@Published` 키패스 메타데이터를 시작 시 미리 만듭니다(`PublishedKeyPathPrewarm`). 369 업로드 전에 같은 번호로 반영했습니다.
- **수정**: 컷 분석 중 앱이 백그라운드로 가면 `decode_failed`로 전체 실패하던 문제 — 전경 복귀 후 같은 구간을 다시 분석합니다.
- **수정**: 숨긴 클립이 있을 때 분할·잇기·트림·순서 바꾸기·되돌리기·무음 컷이 저장/표시 프레임을 섞던 문제, 숨긴 클립이 다시 나타나던 문제.
- **수정**: 오래된 자동 백업이 프로젝트를 열 때 타임라인을 되돌리던 문제, 다른 프로젝트를 열 때 저장 안 된 자막 편집이 사라지던 문제, 이름 변경·삭제 중 저장 경합.
- **수정**: 회전된 영상이 옆으로 구워지던 문제, 가변 프레임 영상의 백그라운드 내보내기 실패, 완료된 내보내기 작업 파일 누적, 사진 저장 중 일시정지 시 중복 저장, 저장 공간 사전 확인.
- **수정**: 로컬 번역 분할 처리·취소·모델 해제, 음성 인식 동시 실행 직렬화, 화자 분리 취소 후 중복 실행, 모델 임시 파일 정리.
- **수정**: 일괄 자막 처리의 오래된 폴더 권한, 자동 재개 시 설정·선택 유지, 중단된 삭제 복구.
- **수정**: 자동 자막 안내·진단 업로드 문구 한국어화, 개인정보 처리방침의 내부 메모 제거와 iPad 표기, App Store 문구 iPad 전용.

## Evidence status

- 근거: `ios/Reports/REL1116ALL/result.md`.
  - 시뮬레이터(iPad Pro 13, iOS 27.0) Debug: 변경 영역 집중 단위 테스트 실행 결과는 보고서에 기록.
- Release 스택 게이트와 업로드 결과는 파이프라인 증거(`ios/Reports/TestFlight/`)에 기록합니다.

## Candidate-specific unproved gates

- 실제 iPad에서 확인: 컷 분석 중 백그라운드 전환 후 재개, 숨긴 클립 편집, 세로 영상과 가변 프레임 영상 내보내기, 사진 저장 중 일시정지.
- 30분 4K 원본 컷 분석(실기 전송 크기 문제로 보류).
- TestFlight로 받은 이 빌드의 설치, 실행, 영상 열기(iPad).
- 릴리스 블로커와 PV·BUG 항목의 실기기 증거(`ACTION_ITEMS.md`).
