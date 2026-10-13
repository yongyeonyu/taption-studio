# Taption 00.03.19 (323)

- Release app version: `00.03.19`
- Document version: `00.03.19-ios`
- App build number: `323`
- Request: `REL013C449`. 대표님이 승인한 대기열 개선·정밀 컷 복구 소스를 새 TestFlight Internal 후보로 전달한다.
- Candidate source: `main` HEAD `e17dc162a9bfef746c33433c8937ffdde1216363`과 동결된 미커밋 변경. 정확한 경로·해시·패치와 배포 결과는 `ios/Reports/REL013C449/`에 기록한다.
- Source publication: 동일 앱 소스를 후속 main 커밋 `9839486d14ed23ab5be21e677f9bb7d882bb8292`에 기록하고 정상 푸시했다. 배포 앱의 내장 provenance는 원래 `e17dc162a9bfef746c33433c8937ffdde1216363-dirty`이며 이 후속 Git 기록으로 바뀌지 않는다.

## Changes

- 충전기 미연결 대기열은 경고 후 분석을 계속하고, 현재 처리 영상과 생성 중 자막을 메인 미리보기에 게시한다.
- 실패 단계·오류 코드·경로·하위 원인을 저장하고 실패 카드에서 확인할 수 있다.
- 영상 컷 분석과 무음 컷 분할을 두 섹션으로 나누고 설정 순서를 정리한다.
- 각 출력 버튼 위에서 앨범/폴더를 선택하며, 개별/통합 출력 범위 버튼은 색을 채운다. SRT는 폴더 출력으로 안내한다.
- 정밀 컷 분석 결과를 복구할 때 기존 수동·무음 컷과 사용자 자막 편집을 보존한다.

## Evidence status

- 동결 전 소스 해시가 기존 검증 기록과 일치한다. `QEP013B448` 집중 검사 132/132, 최종 보완 8/8과 iPad·iPhone 각각 3개 UI selector PASS를 재사용한다. 정밀 복구의 iPad 27/27·iPhone 6/6 근거는 `RCV013A447`에 있다.
- 323 버전 체크포인트 exact 1/1, Release 아카이브와 IPA의 버전·전체 HEAD-dirty provenance·서명을 확인했다. TestFlight 업로드가 `VALID`, Internal 상태가 `IN_BETA_TESTING`이며 지정 Internal 그룹의 동일 빌드 연결과 테스터 1명 가시성을 확인했다. 배포 근거는 `ios/Reports/REL013C449/result.md`, 후속 main 게시·작업 트리 정리 근거는 `ios/Reports/GIT013D450/result.md`에 있다.

## Candidate-specific unproved gates

- 물리 기기의 설치·버전/SHA readback, 배터리 상태에서 사용자 영상의 실제 VAD/STT/컷 분석·실시간 자막·청취·싱크·발열·메모리와 앨범/폴더 출력.
- 기존 사용자 영상의 전환 색감·방향·재편집, 한국어 화면과 iPhone 전환창·세로 미리보기의 미완료 물리 조건은 `temp.md`·`test.md`에 유지한다. 두 무음 슬라이더 조작·재열기는 양쪽 시뮬레이터에서 확인했다.
- 이번 TestFlight 배포는 설치·실행·청취 검증을 대신하지 않는다.
- 기존 한국어 카탈로그에는 자동 번역 대기 항목 159개가 남아 있어 공개 출시의 지역화 게이트는 별도 확인이 필요하다.
