# Taption 00.03.62 (368)

- Release app version: `00.03.62`
- Document version: `00.03.62-ios`
- App build number: `368`
- Candidate source: the `main` commit that carries this version cut. Later source
  changes need the next cut.

## Changes

- 367 대비 — **추가**: iPhone 프로젝트 카테고리에 영상 닫기·클립 숨기기 도구를 넣었습니다. 클립이 여러 개면 선택한 클립을 숨기고, 마지막 클립이면 영상을 닫습니다.
- **변경**: iPhone 플레이백 메뉴가 접히지 않고 항상 9개 버튼을 모두 보여 줍니다.
- **수정**: iPhone 도움말의 실행 취소 안내에서 상단 바에 없는 숫자 표시 설명을 뺐습니다.

## Evidence status

- 근거: `ios/Reports/PHNCLS1108/result.md`(이 버전 번호를 올리기 전 같은 소스).
  - iPhone 11 Pro 개발 빌드: 닫기 도구와 9개 메뉴 UI 테스트 1개 통과.
  - 시뮬레이터 Debug: 집중 단위 테스트 56개 통과.
- Release 스택 게이트와 업로드 결과는 파이프라인 증거(`ios/Reports/TestFlight/`)에 기록합니다.

## Candidate-specific unproved gates

- 실제 iPhone에서 손으로 확인: 첫 연필 탭 키보드 유지, 키 열 4줄, 상단 바와 도구 줄 터치, 닫기 도구, 9개 플레이백 메뉴.
- iPhone 도움말의 실행 취소 안내 화면 확인.
- 분할·합치기·플레이헤드 제스처 팝업, 프롬프트와 시스템 팝업.
- 물리 키보드가 필요한 단축키 연습 9단계.
- TestFlight로 받은 이 빌드의 설치, 실행, 영상 열기.
- 릴리스 블로커와 PV·BUG 항목의 실기기 증거(`ACTION_ITEMS.md`).
