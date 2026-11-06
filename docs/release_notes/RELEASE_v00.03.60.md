# Taption 00.03.60 (366)

- Release app version: `00.03.60`
- Document version: `00.03.60-ios`
- App build number: `366`
- Candidate source: the `main` commit that carries this version cut. Later source
  changes need the next cut.

## Changes

- 365 대비 — **수정**: iPhone 하단 메뉴를 다시 배치했습니다. 실행 취소와 다시 실행은 세로 화면에서는 키 열에, 가로 화면에서는 탭 줄에 한 번씩만 보입니다. 탭 줄 아이콘은 같은 크기와 터치 폭을 씁니다(`PHNCHR1105`).
- **수정**: 더보기 시트의 아이콘을 서로 구분되게 바꾸고, 자동 자막 탭 제목이 잘리지 않으며, 스타일 패널의 굵게 스위치가 화면 안에 들어옵니다. 파일 열기와 영상 내보내기 카드는 iPhone 세로 화면 폭에 맞습니다.
- **수정**: 키보드가 떠도 재생 필이 키보드 바로 위에 보이고, 필에 실행 취소가 나옵니다.
- **수정**: 저장하지 않은 상태는 더보기 대신 탭 줄의 저장 아이콘이 빨간색으로 표시합니다. 한국어 `화면` 칩이 잘리지 않습니다.
- **수정**: 스타일 프리셋 메시지를 VoiceOver가 다시 읽습니다.

## Evidence status

- 시뮬레이터 Debug: `ios/Reports/PHNCHR1105/result.md`. 마지막 소스 기준 집중 묶음 154건 중 153건 통과, 1건은 iPad 전용이라 건너뜀(`final.xcresult`).
- 키보드 위 재생 필은 iPhone 17 Pro 시뮬레이터에서 손으로 조작해 확인했고, 자동 UI 테스트는 없습니다.
- `8d0ac513a` Debug 빌드를 iPhone 18 Pro Max와 iPad Pro에 설치하고 실행했습니다. 라벨은 365였고, 앱 화면은 보지 않았습니다.
- 코드 리뷰에서 미수정 항목 10건이 나왔습니다. iPhone 가로 화면의 키보드 필 위치, 가로 화면에서 영상 내보내기 카드 폭 등입니다(`PHNCHR1105`).
- Release 스택 게이트 896KB 통과(시뮬레이터, 파이프라인 안에서 실행).
- 업로드: IPA 판독 일치, Apple 수락(`UPLOAD SUCCEEDED`), `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`, Issuer ID 일치(`ios/Reports/TestFlight/00.03.60-366.json`). Internal 그룹 표시와 TestFlight 설치는 확인하지 못했습니다.

## Candidate-specific unproved gates

- 실제 사용자 팩이 있는 기기에서 업데이트 뒤 팩 유지. 구버전 위치의 테스트 팩은 iPhone 18에서 목록과 삭제를 확인했습니다.
- TestFlight로 받은 361~365의 설치, 실행, 영상 열기.
- 편집 중 미디어 복사와 재연결 뒤 내용 유지, 프로젝트 재열기 뒤 실행 취소.
- Mail 작성 화면, 실제 공유 대상, 파일 선택으로 키트·의견·아바타 팩 가져오기.
- 미디어를 넣은 큰 리뷰 패키지, 4GB 초과 파일 압축.
- 아바타 가져오기의 실기기 메모리와 발열.
- 테마 변경의 실제 화면 확인.
- 키보드 숨김 뒤 자막 편집이 실제로 끝나는지(`ACTION_ITEMS.md`). 새로 실행한 뒤 첫 연필 탭에서 키보드가 바로 내려가는지(시뮬레이터에서 재현).
- 키보드 위 재생 필과 그 실행 취소, iPhone 가로 화면에서 키보드를 연 상태.
- 예시 프로젝트로 시작하는 시작하기의 실기기 동작, 도움말의 라이트 테마, VoiceOver, iPhone 가로 화면.
- 첫 시작과 7개 챕터의 실제 손가락 통과(iPad, iPhone), 하드웨어 키보드 연결 상태(`ACTION_ITEMS.md`).
- `hello@bokkiyaw.com`, `support@bokkiyaw.com` 메일 수신 확인.
- 릴리스 블로커와 PV·BUG 항목의 실기기 증거(`ACTION_ITEMS.md`).
