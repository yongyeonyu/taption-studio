# Taption 00.03.18 (322)

- Release app version: `00.03.18`
- Document version: `00.03.18-ios`
- App build number: `322`
- Request: `REL013R446`. 기존 시뮬레이터 집중 검사를 통과한 변경을 main 후보로 고정하고 TestFlight Internal에 전달한다.
- Candidate source: 이 릴리스 노트와 함께 커밋한 앱 소스 SHA를 `ios/Reports/REL013R446/result.md`에 기록한다.

## Changes

- 무음 컷 분할의 판단 길이와 발화 여백을 조절하고 프로젝트·대기열에 저장/복원한다.
- 전환 효과의 영상 방향과 보타이 재편집을 보완하고 A→B 카드 미리보기를 제공한다.
- 대기열 하단 폴더 선택과 개별/통합 출력 메뉴를 정리하고, 늦게 완료되는 폴더 선택과 출력 취소 상태를 보완한다.
- 세로 영상 미리보기를 중앙에 배치하고 전환·대기열·무음 설정의 중복 연결을 정리한다.

## Evidence status

- 변경 소유자별 시뮬레이터 집중 검사와 문서·현지화 검사는 `test.md`, `ios/Reports/SIL013X444/`, `VPC013W443/`, `TRN013V442/`, `QUE013U441/`, `REF013A445/`에 기록돼 있다.
- 322 버전 체크포인트 exact 1/1, clean main 후보 고정·푸시, 아카이브/IPA 버전·전체 소스 SHA·서명을 확인했다. TestFlight 업로드가 `VALID`로 처리됐고 `Internal` 그룹에 빌드와 테스터 1명이 보인다. 근거는 `ios/Reports/REL013R446/result.md`에 있다.

## Candidate-specific unproved gates

- iPad 실제 한국어 UI와 사용자 영상의 무음 컷·자막/음성 싱크, 전환 색감·방향·재편집, Files 제공자와 사진/폴더 출력.
- iPhone 작은 화면의 두 번째 무음 슬라이더 조작, 전환창 진입, 세로 미리보기 화면 확인.
- 이번 TestFlight 배포는 설치·실행·청취 검증을 대신하지 않는다.
- 기존 한국어 카탈로그에는 자동 번역 대기 항목 159개가 남아 있어 공개 출시의 지역화 게이트는 별도 확인이 필요하다.
