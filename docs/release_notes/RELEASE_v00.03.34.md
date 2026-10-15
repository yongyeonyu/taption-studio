# Taption 00.03.34 (338)

- Release app version: `00.03.34`
- Document version: `00.03.34-ios`
- App build number: `338`
- Request: `ALL015R481`, `PRJ015B496`, `CLN015D497`. 승인된 main 커밋·푸시, iPad 검증 및 TestFlight Internal 배포. 공개 심사 제출은 제외한다.
- Candidate source: 이 버전 checkpoint를 포함하는 clean main 커밋. 전체 SHA는 `ios/Reports/ALL015R481/candidate338-commit.json`에 기록한다.

## Changes

- 홈 최근 프로젝트 열기의 공통 검증 계획에 인식 원본 자막 기록을 포함한다. 최근 열기 후 저장·재열기에서 기존 기록과 manifest 항목을 유지한다. 파일 선택기 경로의 중복 로드를 제거하고, 두 경로가 같은 검증된 기록을 사용한다.
- 실제 미디어와 프로젝트 파일로 공통 계획 적용 → 저장 → manifest 읽기 → 재열기 회귀를 추가한다. 프로젝트 저장 형식과 자막·컷·FPS 의미는 유지한다.
- 기존 대기열 전체 파일별 출력, 영상 3종 다중 선택, SRT 기본 저장 및 337의 최근 경로·VAD·그룹 자동 저장 수정은 유지한다.

## Evidence status

- 소스 동결 후 R25 정확 3개 selector/3개 테스트 PASS: 인식 원본 기록 저장·재열기, 정상 sidecar 빠른 열기, 손상 sidecar 대체 경로. 요청 이름과 실제 실행 노드를 대조했고 3개 수정 소스 해시가 일치한다. `ios/Reports/ALL015R481/focused-r25-verdict.json`.
- R24는 디스크 안전 하한으로 중단(exit 75)되어 테스트 0개다. R25의 첫 검사는 약 177초였으며 시뮬레이터 서비스 경고와 호스트 부하가 동반됐다. 성능 판정이나 개선율로 해석하지 않는다.
- 337 iPad 실측의 그룹 자식 자동 저장 두 번·cold reopen, VAD24 구간 보존·표시·프로젝트 전환, 독립 큐 no-audio 조기 종료·파일별 3종 출력은 기존 근거를 재사용한다. `ios/Reports/ALL015R481/remote337-r1/runtime-verdict.md`, `output-verdict.md`, `autosave-verdict.md` 및 `test.md`.
- 설치 전 변경 자료 206개 파일 해시와 독립 프로젝트 manifest 7개 항목이 일치한다. `ios/Reports/ALL015R481/pre338/current-backup-verdict.json`, `baseline-fixture-before-verdict.json`.
- 338 버전 validator와 정확 checkpoint 1개 실행 PASS. `ios/Reports/ALL015R481/checkpoint338-verdict.json`.
- 338 후보 `02d97219f010e0ae95deb9c45fbd78f28c9c4671`의 clean main/원격 SHA, Release archive·서명(554초), iPad 설치·실행·full SHA와 배포 IPA provenance를 확인했다. `ios/Reports/ALL015R481/release338/archive-verdict.json`, `ipa-verdict.json`, `ipad338-readback-proof.json`. 이후 문서 커밋은 설치 앱의 소스 SHA로 표시하지 않는다.
- 설치 후 19,749개 파일 경로 누락 없음, 원본/독립 프로젝트 81개 SHA 동일, 큐·컬렉션 JSON과 일반 설정 보존을 확인했다. 최근 경로/북마크의 앱 컨테이너 갱신과 생성 파형 캐시 차이는 별도 기록했다. `ios/Reports/ALL015R481/post338-preservation/verdict.json`.
- Device Hub는 주 창의 noWindowsAvailable, 별도 창/화면 공유 재연결 후 입력 미전달과 대표님 직접 클릭 무반응으로 최근 열기 저장 검증과 TestFlight 클라이언트 설치가 미입증이다. `ios/Reports/ALL015R481/release338/ui-limitation.json`. 338 TestFlight 업로드·처리 VALID/IN_BETA_TESTING, Internal 그룹 연결·테스터 1명 가시성을 확인했다. `ios/Reports/ALL015R481/delivery338-verdict.json`, `release338/asc-group338.json`. 클라이언트 다운로드·실행은 별도 미입증이다.

## Candidate-specific unproved gates

- `PRJ015B496`: 새 후보의 독립 프로젝트에서 Files 열기 후 Home 최근 열기 → 저장 → 재열기, 인식 원본 파일·manifest 해시 유지 및 사용자 원본 보존.
- iPad 및 사용 가능한 iPhone의 후보별 설치·버전·전체 SHA·실제 동작을 구분한다. iPhone 18 Pro Max 미연결을 iPad 증거로 대체하지 않는다.
- 혼합 큐 재생성·복수 출력·앨범 전달·추가 편집 조합, 도움말 28개·언어·큰 글꼴·접근성의 남은 조건은 `temp.md`에 유지한다.
- NAS Audi20:50/Porsche29:56 앱 완주, 정확 21번째 원본 및 120,000프레임 초과 입력, 지속 자원/열·동일 조건 성능, 실제 SD·외부 키보드·직접 청취·손가락/트랙패드 조건은 미입증이다. Porsche 로컬 입력 캐시는 NAS 원본과 전체 해시 대조 후 공간 확보를 위해 삭제했으며 정확 원본 경로와 검증 근거를 보존한다.
- `RCV015D491`: 이전 iPhone 자료 전송 중 손실은 프로젝트 13개/127개 파일 및 설정 복원·readback 이후 사용자가 현재 복구 상태를 수용하고 후속 iPad 검증·배포를 승인했다. 역사적 자동 학습/지원 데이터의 완전 복구는 미확인으로 유지한다.
- `QUE015I495`: 기존 21항목 큐 복원·readback을 유지하며 과거 보관 입력 원인은 미확정이다. 원격 입력 제한과 제품 결함을 구분한다.
