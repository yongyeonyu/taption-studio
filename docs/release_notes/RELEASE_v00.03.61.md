# Taption 00.03.61 (367)

- Release app version: `00.03.61`
- Document version: `00.03.61-ios`
- App build number: `367`
- Candidate source: the `main` commit that carries this version cut. Later source
  changes need the next cut.

## Changes

- 366 대비 — **변경**: iPhone 편집 화면을 다시 구성했습니다. 상단 바(홈, 제목, 실행 취소, 다시 실행, 저장, 내보내기)와 하단 6개 카테고리 도구 줄을 세로와 가로 화면에 적용했습니다.
- **변경**: iPhone의 주요 팝업을 하단 시트로 통일했습니다. iPhone의 실행 취소와 다시 실행은 상단 바에만 있습니다. iPad 화면은 그대로입니다.
- **수정**: 새로 실행한 뒤 처음 연필을 누르면 키보드가 내려가던 문제를 고쳤습니다.
- **변경**: 단축키 연습을 33단계로 늘리고 키보드 그림을 Apple과 Windows 배열 전체로 다시 그렸습니다.
- **수정**: `⌥[`, `⌥]`, `⌘⌥←`, `⌘⌥→`가 클립 다듬기와 이동으로 동작합니다.
- **변경**: 언어와 화면 비율별 예시 영상을 넣었고, 스플래시 로고를 50% 줄였습니다.

## Evidence status

- 시뮬레이터 Debug: `ios/Reports/IPHNUX1107/result.md`.
  - 집중 단위 테스트 통과.
  - iPhone 팝업 18종 한국어·영어 통과. 영어는 시스템 부하 중 닫기 확인 2건이 실패한 뒤 재실행에서 통과했습니다.
  - 첫 연필 탭 테스트 15회 통과.
- 실기기(코드 리뷰 수정 전 소스):
  - iPhone 18 Pro Max에서 팝업 18종 한국어·영어 통과.
  - iPad Pro 12.9에서 키 열과 메뉴 유지 확인. 테스트 전체는 앱 재실행 대기 문제로 실패로 기록됐습니다.
- Release 스택 게이트와 업로드 결과는 파이프라인 증거(`ios/Reports/TestFlight/`)에 기록합니다.

## Candidate-specific unproved gates

- 실제 iPhone에서 손으로 확인: 첫 연필 탭 키보드 유지, 키 열 4줄, 상단 바와 도구 줄 터치.
- 분할·합치기·플레이헤드 제스처 팝업, 프롬프트와 시스템 팝업.
- iPhone에서 영상 닫기와 클립 숨기기 수단이 없습니다. 대표님 결정이 필요합니다(`ACTION_ITEMS.md`).
- 물리 키보드가 필요한 단축키 연습 9단계.
- TestFlight로 받은 이 빌드의 설치, 실행, 영상 열기.
- 릴리스 블로커와 PV·BUG 항목의 실기기 증거(`ACTION_ITEMS.md`).
