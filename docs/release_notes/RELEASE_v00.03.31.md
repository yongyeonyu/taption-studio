# Taption 00.03.31 (335)

- Release app version: `00.03.31`
- Document version: `00.03.31-ios`
- App build number: `335`
- Request: `ALL015R481`. 승인된 기존 142개 항목 실행, main 커밋·푸시, iPad/iPhone 검증과 TestFlight Internal 전달. 공개 심사 제출은 제외한다.
- Candidate source: 버전 checkpoint를 포함하는 main 커밋이며 전체 SHA와 clean 상태는 `ios/Reports/ALL015R481/candidate335-commit.json`에 기록한다.

## Changes

- `PRJ015G487`: 대기열이 자동으로 만든 그룹을 최초 저장 직후 최근 항목과 프로젝트 목록에 등록한다. 저장 실패 또는 취소·교체된 실행의 늦은 결과는 등록하지 않는다. 기존 복원·명시 열기 및 원본 보존 의미는 유지한다.
- `TST015B483`: 편집기 팝업의 큰 Group 반환값을 AnyView 경계로 감싸 테스트 앱의 팝업 구성 중 충돌을 줄이는 최소 수정을 적용했다. 자식 순서, 조건, binding/action과 동기 interaction 갱신은 유지한다. 실기기 테스트 앱 동작은 이 후보에서 검증한다.
- 큐 전체 파일별 출력, 영상 3종 다중 선택, SRT 기본 저장, 원본 FPS·프레임·자막 타이밍·프로젝트 형식은 유지한다.

## Evidence status

- R13 정확 7 selector/7 case PASS, 실패·스킵 0, 테스트 중 소스 해시 일치. 자동 그룹 게시, 취소, 초기 저장 실패, 변경 설정 시작, 명시 폴더 및 중지 후 늦은 결과를 확인했다. `focused-r13-selector-verdict.json`.
- 팝업 경계 R1 build-for-testing PASS. 이전 334의 Help 진입 SIGSEGV 재현 경로에서 정확 Step03 still/clip selector가 통과했고, Step23의 실제 Subtitle Style 팝업 렌더링과 두 selector 노드가 통과했다. Step03 이미지는 Photos 권한 창에 가려 자산으로 사용하지 않는다. Step16은 clip 노드 PASS, still은 로그만 확인되어 직접 노드 검증 미완료다. 실제 스타일 편집·저장/닫기와 실기기 Beta 동작으로 확대하지 않는다. `tst-popup-return-r1/visual-and-selector-review.md`.
- 334 원격/main SHA `51222bbd56696ffba2a5aaa3b20ab47766f91002`: 양 기기 개발 설치·full SHA, archive/서명·업로드·VALID·Internal 그룹/테스터 가시성, iPhone TestFlight 실제 다운로드·실행·full runtime SHA 확인. iPad TestFlight 다운로드는 i7 처리 후 확인한다. `release334/`.
- 334 iPhone 무오디오 2개는 0.979527초에 완료, 빈 SRT 2개·영상 0개이며 입력 SHA 보존. 같은 세션 목록 누락과 재시작 후 그룹 출현을 구분하여 PRJ015G487로 수정했다. `group334-physical/`.
- 333 동일 설정 0092 warm 5회 p50 20.011초/p95 21.936초/최대 22.092초, 330 p50 21.472초 대비 관측값 -6.80%. 최초 STT2 준비 175.620초를 포함한 197.776초 실행은 분리했다. 전체 큐·인식 품질·열/메모리 개선율이 아니다. `ipad333-0092-bench/`.
- 변경되지 않은 저장/복구·자막 병합·설정·VAD/출력 집중 검사, 330 출력·재시도·중지/복원, 331–334의 실기기 결함 수정 근거는 `test.md`와 각 보고서에서 재사용한다.
- 335의 정적 버전 검사, checkpoint 실행, 빌드·서명, main/원격 SHA, 설치/readback, 실기기 동작, archive/업로드/처리/Internal 및 TestFlight 설치는 각각 새 근거로 판정한다. 앞 단계의 성공을 뒤 단계의 성공으로 취급하지 않는다.

## Candidate-specific unproved gates

- 335에서 새 독립 큐 생성 후 재시작 없이 Home/프로젝트 목록 등록, 자식 재열기, 취소·저장 실패/삭제 및 원본 보존을 실기기로 확인한다.
- 테스트 앱의 수동 편집기 진입과 NLE/컷 assertion 계획이 실제 실행·완료되는지 확인한다. 이전 331–334의 실패는 새 후보 설치만으로 닫지 않는다.
- 진행 중인 334 i7 20개 완주·외부 SRT 저장·파일별 기록과 원본 보존은 별도 세션 근거다. 335 설치로 작업을 중단하지 않는다.
- 혼합 큐 재사용/새 생성, 복수 출력, VAD 표시, 도움말 28개 실제 기능·언어/테마/접근성, 긴 원본·자원과 편집 지연의 남은 조건은 temp.md에 유지한다.
- 별도 21개/29:56/120,000프레임 초과 원본의 접근 부족, 외부 키보드·실제 SD 제공자·직접 청취/손가락/트랙패드 및 Release 성능 환경을 수치나 시뮬레이터로 대체하지 않는다. FilmCraft는 승인된 제한 실험 범위다.
