# Taption 00.03.35 (339)

- Release app version: `00.03.35`
- Document version: `00.03.35-ios`
- App build number: `339`
- Request: `RFL015T499`, `REM015N498`. 승인된 다방면 리뷰·상위 10개 리팩토링·패키지화, 개발문서 갱신, main 커밋·푸시 및 TestFlight Internal 배포. 공개 심사 제출은 제외한다.
- Candidate source: 이 checkpoint를 포함하는 clean main 커밋. 전체 SHA는 `ios/Reports/RFL015T499/candidate-commit.json`에 기록한다. 후속 문서 커밋을 앱 소스 SHA로 표시하지 않는다.

## Changes

- 파형/NLE 및 준비된 출력의 파일 식별을 신선한 stat 기반 공통 토큰으로 통일한다. 같은 크기로 덮어쓰고 mtime을 복원한 원본의 오래된 캐시 재사용을 거부한다.
- FileSupportKit에 안정된 streaming proof, 변경 감지 메모, contained path, 실제 byte 상한 읽기와 호환 checkpoint digest를 통합한다. 읽는 중 바뀐 원본은 proof로 확정하지 않고, 기존 자산의 literal 파일명을 유지한다.
- CoreEngine에 대기열 phase·복원·선택·재시도·유한 경과시간과 단조 진행률 정책을 분리한다. 전달 성공 때만 100%를 표시한다. phase 문자열·proof JSON 키·checkpoint digest·프로젝트/큐 schema는 유지한다.
- 기존 패키지 공개 계약을 FileSupportKit `01.02.00`, CoreEngine `01.27.00`으로 갱신한다. UI·권한·파일 조정·저장·실행의 책임은 앱 adapter에 유지하고 소비자의 모듈 의존성을 명시한다. 기존 frozen 바이너리·engine 태그는 변경하지 않는다.
- 개발문서 전체를 점검하고 관련 계약·CODEMAP·검증 기준·API 문서 및 요청된 `new_chat.md`를 갱신한다.

## Evidence status

- 공개 API 패키지 검사 34개 PASS: 파일 처리 21개, 신규 대기열 정책 3개, 동일 소스 공개 API 계약 10개. `ios/Reports/RFL015T499/package-verdict.json`.
- iOS 27.0 iPad Pro 13-inch (M5) 시뮬레이터 집중 검사 정확 60개 selector / 69회 실행 PASS. 실패 0·건너뜀 0·누락 0, 소스 해시 불일치 0. `ios/Reports/RFL015T499/focused-verdict.json`, `focused.xcresult`. 저장 호환, sidecar 세대, 복구, 취소, 출력 진행률, 캐시 무효화와 재시도 예산을 확인했다.
- 기존 REM015N498의 파형 키 충돌 반례와 앞선 삭제/원본 보존 근거는 `test.md`에서 적용 범위를 구분한다. 이번 60개 검사는 변경된 owner 때문에 새로 실행한 근거다.
- 앞선 빌드의 직접·간접 import 누락은 수정하고 실패 기록을 보존했다. 테스트 0개의 빌드 실패를 실행 PASS로 세지 않는다.
- 후보 checkpoint 정확 1개 실행과 버전/48개 의존성 catalog 정합성 PASS. `ios/Reports/RFL015T499/checkpoint/focused-verdict.json`, `version-check.txt`.
- clean main 후보 `d8a6bcfd2d9f2243b7e8d9a33b950be9a9a20d1f`의 정상 push/원격 SHA 일치, Release archive 610초·서명과 배포 IPA의 deep/strict 서명·배포 profile·버전/전체 SHA 일치를 확인했다. `ios/Reports/RFL015T499/archive-verdict.json`, `ipa-verdict.json`, `push-verdict.json`.
- 업로드 후 Apple `VALID / IN_BETA_TESTING`, Internal 그룹 연결과 테스터 1명 가시성 PASS. `ios/Reports/RFL015T499/delivery-verdict.json`, `asc-group339.json`. 후속 문서 커밋은 앱 후보 SHA가 아니며 클라이언트 다운로드·설치·실제 동작은 아래 미입증 조건으로 유지한다.

## Candidate-specific unproved gates

- 새 후보의 iPad/iPhone 설치·버전/전체 SHA readback, TestFlight 클라이언트 다운로드·실제 동작은 아직 미입증이다. Device Hub 입력이 자동·직접 클릭 모두 전달되지 않았던 기존 제한을 유지한다.
- 외부 Files/iCloud/SD 제공자의 변경 메타데이터, 권한 상실과 실제 출력·취소·재개, 직접 청취·손가락/트랙패드 및 장시간 성능·발열은 별도 조건이다. 단위 검사·서버 배포로 닫지 않는다.
- 캐시 키 변경으로 기존 파형 캐시는 첫 사용 시 재생성될 수 있다. 파일 stat은 전체 내용 해시 보증이 아니며 이번 실행으로 처리 속도 개선율을 주장하지 않는다.
- 기존 91개 요청의 남은 수용 조건과 원본·자료 제한은 `temp.md`에 유지한다. 과거 iPhone 자동 학습/지원 자료의 역사적 복원 여부도 새 배포로 해결됐다고 표시하지 않는다.
