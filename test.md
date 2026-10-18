# 미완료 검증

## CLN015S500 · 산출물 정리와 소스 보존

- 범위: 대표님이 빌드 가능한 프로젝트 유지(소스·필수 설정·리소스·개발 문서 보존)를 선택했다. 시작 `main`은 clean, HEAD `fc9c04ab704284c7577b53b0ed74647822822498`, 앱 `00.03.35 (339)`다. 삭제 allowlist·실행 결과는 `ios/Reports/CLN015S500/stage1-plan.json`부터 `stage5-result.json`까지 남겼다.
- 삭제: archive·IPA·xcresult 187개, 비활성 검증 미디어·승인된 보존 복사본·원시 실행 로그, Taption 전용 DerivedData 2곳, 검증용 Python 환경·미리보기 node_modules를 삭제했다. 시뮬레이터 앱을 제외한 파일 112,025개와 테스트 앱/데이터의 삭제 전 할당량 합계는 31,318,597,632바이트(29.17GiB)다. APFS 공유 블록과 다른 실행 중 작업이 있으므로 이 수치를 실제 여유 공간 증가량으로 해석하지 않는다.
- 원본/소스: NAS 아우디 원본과 로컬 검증 사본 9,070,208,181바이트의 전체 SHA-256 `931faf25d30a141eeaff452fd4d15b2f1e20cef1879f3eb6c7c08407a9d51e85`가 일치함을 확인한 뒤 로컬 사본만 삭제했다. NAS·실기기 원본/프로젝트에는 쓰지 않았다. 추적 파일 3,930개의 삭제 전후 SHA-256이 모두 일치한 뒤 이 정리 기록만 temp.md/test.md/new_chat.md에 반영했다. 필수 XCFramework·앱 리소스·설정·Git 이력과 핵심 복구 기록을 보존했다. 의존성 복제본 54개도 수정 사항이 없는 것을 확인했다.
- 시뮬레이터: `ALL015R481 focused tests` (`9432B13F-F695-4A85-871B-B5CDBA5A98D0`)의 `com.taption.studio`만 제거했다. 재조회에서 해당 Bundle ID 0개, 앱·데이터 컨테이너 삭제를 확인하고 기기를 Shutdown으로 돌렸다. 다른 앱·기기·공용 runtime은 유지했다. `simulator-cleanup-result.json`.
- 근거 보존/제한: 판정·selector/해시 manifest·실행 요약·개발 문서는 유지했다. 아래 과거 기록의 xcresult·archive·IPA·원시 로그·이미지/영상은 이번 정리로 삭제됐을 수 있다. 해당 원본이 있어야 하는 추가 감사는 재생성이 필요하며, 남은 JSON 판정을 원본 artifact의 현재 존재 증거로 쓰지 않는다. 339의 TestFlight 서버 배포 기록은 유지하지만 실기기 설치/동작이 새로 입증된 것은 아니다. CoreDeviceService가 열고 있는 로그 25개는 미삭제로 temp.md에 남겼고, 기존 91개 미완료 제품 요청도 유지한다. 앱 코드 변경·새 빌드·커밋·푸시·재업로드는 하지 않았다.

수용 조건과 실행 범위는 `temp.md`의 대표 ID가 소유합니다. 아래는 재검증 시 대조할 근거 위치입니다. 근거에 있는 통과 검사와 과거 실패를 구분하고, 남은 조건만 실행합니다. 완료 내역은 이 파일에 보관하지 않습니다.

## RFL015T499

- 범위: main `17248497b8be62eef522961e21c4db4b80bdb501`에서 이전 REM015N498 수정을 보존하고 캐시 식별·파일 무결성·경로·읽기 상한·취소/복구·재시도·진행률·저장 호환성·라이브러리 의존성을 검토했다. 상위 10개 선정과 owner/허용 경로는 `ios/Reports/RFL015T499/review-scope.md`, 상세 결과는 `result.md`다.
- 구현: FileSupportKit `01.02.00`에 fresh file stamp, 변경 중 읽기 거부 streaming proof, stamp 검증 메모, contained path, 실제 byte 상한 읽기 및 호환 checkpoint digest를 통합했다. CoreEngine `01.27.00`에 phase/복원/선택/재시도/유한 경과시간과 성공 때만 100%가 되는 진행률 정책을 분리했다. 기존 앱 adapter에 연결하며 schema·phase raw 값·proof key·체크포인트 digest를 유지했다. `%`·콜론 같은 기존 자산 이름은 literal filesystem 모드로 보존한다. frozen 바이너리와 engine 태그는 변경하지 않았다.
- 패키지 PASS: 공개 import만 사용하는 파일 처리 21개·신규 정책 3개, 같은 소스의 기존 공개 API 10개 합계 34개 근거. `ios/Reports/RFL015T499/package-verdict.json`. 전체 SHA, 읽는 중 변경·취소, 같은 크기/mtime 덮어쓰기, 경로 탈출, 읽기 상한, 저장 호환과 finite/monotonic 계산을 확인했다. 기기 성능이나 외부 provider 보증은 아니다.
- 앱 검사 PASS: iOS 27.0 iPad Pro 13-inch (M5) 시뮬레이터에서 정확 selector 60개 / 실제 69회 실행, 실패 0·건너뜀 0·누락 0·소스 해시 불일치 0. `ios/Reports/RFL015T499/focused-verdict.json`, `focused.xcresult`. 앞선 직접/간접/테스트 생성자의 import 누락은 `build-import-failure/`, `build-indirect-import-failure/`, `build-test-import-failure/`의 테스트 0개 실패 기록으로 보존했고 실제 소비자 21개 파일의 의존성을 보완했다. xcresult runtimeWarnings는 0개지만 컴파일 경고와 시뮬레이터 player 로그가 있어 실제 기기의 무경고·codec 품질 판정으로 쓰지 않는다.
- 문서: 전체 개발문서 inventory 55개와 저장소 Markdown/링크/skill/agent wrapper 검사를 진행했다. 변경된 CODEMAP·FEATURE_BOUNDARIES·검증 계약·패키지 API와 docs 인덱스를 갱신했고 요청된 `new_chat.md`를 작성했다. 제품 의미가 바뀌지 않은 문서는 유지했다. `development-doc-audit.json`.
- 자원/제한: 전체 빌드의 16GiB 사전 기준 미달은 exit 75/test 0개로 구분했다. 이 대화의 비활성 시뮬레이터 중간물과 이번 패키지 scratch만 정리했으며 원본·증거·다른 프로젝트 작업은 보존했다. 의존성 컴파일 후 증분 재시도는 사전 10GiB, 실행 중 중단 하한 8GiB를 적용했다. Device Hub 입력 불능·후보 실기기 동작과 기존 91개 요청의 남은 조건은 유지한다.
- 후보/배포 PASS: `00.03.35 (339)` 버전·활성 릴리스 노트·48개 의존성 catalog 정합성 및 정확 `versionMatchesCurrentReleaseCheckpoint()` 1회 실행 PASS. 번들 버전과 의존성 resource도 대조했다. 소스 후보 `d8a6bcfd2d9f2243b7e8d9a33b950be9a9a20d1f`의 clean main 커밋·정상 push/원격 SHA 일치, Release archive 610초·서명, IPA 압축 해제 후 deep/strict 서명·배포 profile·전체 SHA 일치, 업로드 성공·Apple `VALID / IN_BETA_TESTING`·Internal 그룹 및 테스터 1명 가시성을 확인했다. `ios/Reports/RFL015T499/delivery-verdict.json`, `archive-verdict.json`, `ipa-verdict.json`, `asc-group339.json`. 기존 Release 의존성을 재사용한 archive는 사전 12GiB/실행 중 8GiB 하한을 적용했다.
- 정리/제한: 이번 RFL015T499의 리뷰·상위 10개 구현·패키지화·문서·Internal 배포를 완료해 temp.md에서 제거했다. 기존 91개 요청의 남은 실기기/원본/입력/청취 조건은 유지한다. 339의 기기 설치·전체 SHA readback·TestFlight 클라이언트 다운로드·실제 동작은 미입증이며 서버 배포로 대체하지 않는다. 공개 심사 제출은 하지 않았다. 후속 문서 커밋은 위 앱 후보 SHA와 구분한다.

## REM015N498

- 범위: Device Hub 없이 진행 가능한 파일 반례·집중 검사를 선정했다. 시작 HEAD `17248497b8be62eef522961e21c4db4b80bdb501`, 앱 `00.03.34 (338)`, 시작 worktree clean. 기존 91개 요청 중 6개 대표 ID의 세부 조건을 다뤘다. 전체 목록은 `ios/Reports/REM015N498/remaining-scope.json`.
- 재현/수정: 파형 캐시의 경로·크기·반올림 mtime 키는 같은 크기로 내용을 덮어쓰고 mtime을 복원하면 충돌했다. 수정 전후 실제 owner에서 추출한 함수 실행과 서로 다른 전체 SHA-256을 대조했다. 신선한 파일 stat의 장치/파일 번호·크기·나노초 mtime/ctime을 사용하고 NLE 파일 키에도 적용했다. `ios/Reports/REM015N498/key-comparison.json`. 이는 파일시스템 변경 토큰이며 전체 내용 해시 보증이나 외부 제공자 실기기 검증이 아니다. 기존 키의 파형 캐시는 첫 사용 시 재생성이 필요할 수 있다.
- 검증 PASS: iOS 27.0 iPad Pro 13-inch (M5) 시뮬레이터에서 정확 selector 12개 / 동적 인자 포함 21회 실행, 실패 0·건너뜀 0·누락 selector 0. 메모리·디스크 stale peak 거부, 동일 파일 재사용, NLE trim/저장, 큐 복원/재시도 예산을 확인했다. `ios/Reports/REM015N498/focused-verdict.json`, `focused.xcresult`, `test-summary.json`, `source-freeze.json`. 빌드 전후 소스 해시 일치, Swift 5/Lifetimes/index-store OFF 확인. NLE 모델 테스트의 메인 스레드 AVAudioSession 호출 경고 1건은 기록했으며 무경고·성능 PASS로 쓰지 않는다.
- 기존 근거 재사용: R3 출력 복구 16개와 R8 프로젝트 삭제/복구 11개 selector의 Passed 기록 및 해당 owner·테스트 파일 SHA가 현재와 일치한다. 재실행하지 않았다. `ios/Reports/REM015N498/reused-evidence.json`. 실제 프로세스 종료·외부 provider 권한 상실·실기기 출력/조작은 별도 미완료다.
- 정리: 이 실행 항목 REM015N498은 완료해 temp.md에서 제거했다. 기존 91개 중 모든 실기기·환경 조건까지 충족한 항목은 0개이며, FCK012P412의 입증된 로컬 내용 변경 반례는 남은 조건에서 제거하고 외부 provider·실제 편집·재생성 비용으로 범위를 좁혔다. 앱 소스 2개·테스트 2개와 temp.md/test.md만 변경했고 버전·실기기 설치·배포는 변경하지 않았다. 설치된 338에는 이번 수정이 아직 포함되지 않는다.

## ALL015R481

- 이번 후보 대조: `ios/Reports/ALL015R481/remote337-r1/runtime-verdict.md` (337, 설치 소스 SHA `e936b885f7eb0d79ad0217b9891de69c7662fc4c`, iPad Pro 12.9 6세대). 부분 통과 범위와 남은 조건을 분리한다.

- 대조 근거: `ios/Reports/ALL015R481/scope.json`, `ios/Reports/DEV014R480/`, `ios/Reports/ALL015R481/`, `ios/Reports/IPD012R423/`, `ios/Reports/IPD012R423/result.md`, `ios/Reports/RUN012T409/result.md`, `ios/Reports/IPD002V284/physical-target-proof.json`, `ios/Reports/ALL015R481/ipad337-testflight/readback-verdict.json`, `ios/Reports/ALL015R481/mixed335-output/recovery/final-original-restoration-verdict.json`, `ios/Reports/ALL015R481/mixed335-output/recovery/icloud-backup-empty.png`

## QUE015I495

- 이번 후보 대조: `ios/Reports/ALL015R481/remote337-r1/runtime-verdict.md` (337, 설치 소스 SHA `e936b885f7eb0d79ad0217b9891de69c7662fc4c`, iPad Pro 12.9 6세대). 부분 통과 범위와 남은 조건을 분리한다.

- 대조 근거: `ios/Reports/ALL015R481/ipad337-queue-input-audit/`

## PRJ015B496

- 대조 근거: `ios/Reports/ALL015R481/remote337-r1/baseline-audit.md`, `ios/Reports/ALL015R481/remote337-r1/baseline-recovery/verdict.json`, `ios/Reports/ALL015R481/remote337-r1/baseline-repro-saved/`, `ios/Reports/ALL015R481/remote337-r1/project1-save-events.json`, `ios/Reports/ALL015R481/remote337-r1/baseline-swift-parse.log`. 최근 열기 누락은 소스로 확정했고 사용자 원본 복구 readback은 통과했다. R24는 재빌드 중 가용 공간이 8GiB 아래로 내려가 안전 중단(exit 75)됐으며 테스트는 실행되지 않았다. 컴파일 결함 판정이 아니다. 추가 정리 후 20.05GiB에서 R25를 재개해 정확 3개 selector/3개 실행 PASS를 확인했다. `ios/Reports/ALL015R481/focused-r25-verdict.json`에 실제 실행 노드와 소스 해시를 남겼다. 338 버전 validator/checkpoint 정확 1개 실행 PASS(`ios/Reports/ALL015R481/checkpoint338-verdict.json`). 338 후보 `02d97219f010e0ae95deb9c45fbd78f28c9c4671`의 Release archive·서명·iPad 설치/실행/full SHA는 PASS다(`ios/Reports/ALL015R481/release338/archive-verdict.json`, `ipad338-readback-proof.json`). 실제 최근 열기→저장→재열기는 Device Hub 입력 미전달(대표님 직접 클릭도 무반응 확인)로 미입증이며 `release338/ui-limitation.json`에 기록했다. 설치 전후 19,749개 파일 경로 누락 없음, 원본/독립 프로젝트 81개 파일 SHA 동일, 큐·컬렉션 내용과 일반 설정 보존은 `post338-preservation/verdict.json`으로 구분한다. 338 TestFlight는 VALID/IN_BETA_TESTING, Internal 그룹/테스터 1명 가시성 PASS이며 클라이언트 설치는 미입증이다. 종합 근거 `ios/Reports/ALL015R481/delivery338-verdict.json`. 근거 `ios/Reports/ALL015R481/focused-r24-disk-runtime.json`, `ios/Reports/ALL015R481/focused-r25-disk-preflight.jsonl`.

## CLN015D497

- 대조 근거: `ios/Reports/CLN015D497/cleanup.json`, `ios/Reports/CLN015D497/module-cleanup.json`. Taption 소유의 비활성 Build 및 모듈 캐시를 삭제했다. 종료된 검증용 시뮬레이터 3개의 앱/공유/설정/Media 자료 1,139개 파일(174,012,045 bytes)을 SHA 검증해 보존한 뒤 환경을 재생성했다. 물리 기기·NAS 원본·프로젝트 복구 사본은 유지했다. 소스 변경 파일 해시가 일치하고 R25 시작 여유 공간은 20.05GiB였다. 추가 근거 `ios/Reports/CLN015D497/simulator-preservation/verdict.json`, `ios/Reports/CLN015D497/simulator-erase-results.json`, `ios/Reports/CLN015D497/post-cleanup.json`. APFS와 스왑 변동이 있어 폴더 논리 크기를 실제 회수 공간으로 합산하지 않는다. NAS Porsche 원본과 로컬 사본의 전체 SHA-256을 재검증하고 열린 파일이 없는 로컬 중복 영상 13,179,016,828 bytes를 삭제했다. 원본은 그대로 유지되며 삭제 직후 여유는 30.11GiB다. `ios/Reports/CLN015D497/porsche-cache-cleanup.json`, `result.md`. R25 소스 빌드 및 정확 3개 검사 PASS로 정리·검사 재개 항목을 완료 처리했다. 후속 후보 배포는 별도 판정한다.

## PRJ015R493

- 이번 후보 대조: `ios/Reports/ALL015R481/remote337-r1/runtime-verdict.md` (337, 설치 소스 SHA `e936b885f7eb0d79ad0217b9891de69c7662fc4c`, iPad Pro 12.9 6세대). 부분 통과 범위와 남은 조건을 분리한다.

- 대조 근거: `ios/Reports/ALL015R481/focused-r22-verdict.json`

## VAD015S492

- 대조 근거: `ios/Reports/ALL015R481/focused-r19-verdict.json`

## PRJ015A488

- 이번 후보 대조: `ios/Reports/ALL015R481/remote337-r1/runtime-verdict.md` (337, 설치 소스 SHA `e936b885f7eb0d79ad0217b9891de69c7662fc4c`, iPad Pro 12.9 6세대). 부분 통과 범위와 남은 조건을 분리한다.

- 대조 근거: `ios/Reports/ALL015R481/group335-physical/save-events.json`, `ios/Reports/ALL015R481/focused-r15-verdict.json`

## PRJ015G487

- 이번 후보 대조: `ios/Reports/ALL015R481/remote337-r1/runtime-verdict.md` (337, 설치 소스 SHA `e936b885f7eb0d79ad0217b9891de69c7662fc4c`, iPad Pro 12.9 6세대). 부분 통과 범위와 남은 조건을 분리한다.

- 대조 근거: `ios/Reports/ALL015R481/group334-physical/`, `ios/Reports/ALL015R481/focused-r13-selector-verdict.json`

## TST015B483

- 대조 근거: `ios/Reports/ALL015R481/help-independent334/validation.md`, `ios/Reports/ALL015R481/tst-popup-return-r1/visual-and-selector-review.md`, `ios/Reports/ALL015R481/tst-popup-return-r1/capture03-selector-verdict.json`

## STT014R479

- 대조 근거: `ios/Reports/STT014R479/`, `ios/Reports/STT014R479/result.md`, `ios/Reports/DEV014R480/result.md`, `ios/Reports/ALL015R481/ipad333-0092-bench/20261015-054119-warm5-verdict.md`, `ios/Reports/QUE014A475/`, `ios/Reports/QUE014A475/result.md`, `ios/Reports/QUE014A472/`, `ios/Reports/QUE014A472/result.md`

## QUE014R476

- 이번 후보 대조: `ios/Reports/ALL015R481/remote337-r1/runtime-verdict.md` (337, 설치 소스 SHA `e936b885f7eb0d79ad0217b9891de69c7662fc4c`, iPad Pro 12.9 6세대). 부분 통과 범위와 남은 조건을 분리한다.

- 대조 근거: `ios/Reports/QUE014R476/`, `ios/Reports/QUE014R476/result.md`, `ios/Reports/DEV014R477/device-verdict.json`

## QEP014R459

- 이번 후보 대조: `ios/Reports/ALL015R481/remote337-r1/runtime-verdict.md` (337, 설치 소스 SHA `e936b885f7eb0d79ad0217b9891de69c7662fc4c`, iPad Pro 12.9 6세대). 부분 통과 범위와 남은 조건을 분리한다.

- 대조 근거: `ios/Reports/QEP014A474/`, `ios/Reports/QEP014A474/result.md`, `ios/Reports/QEP014R459/`, `ios/Reports/QEP014R459/result.md`

## PRJ014Y466

- 대조 근거: `ios/Reports/PRJ014Y466/`, `ios/Reports/PRJ014Y466/result.md`

## VAD014V463

- 이번 후보 대조: `ios/Reports/ALL015R481/remote337-r1/runtime-verdict.md` (337, 설치 소스 SHA `e936b885f7eb0d79ad0217b9891de69c7662fc4c`, iPad Pro 12.9 6세대). 부분 통과 범위와 남은 조건을 분리한다.

- 대조 근거: `ios/Reports/VAD014V463/`, `ios/Reports/VAD014V463/result.md`

## SGF014U462

- 대조 근거: `ios/Reports/SGF014U462/`, `ios/Reports/SGF014U462/result.md`

## QFL014T461

- 이번 후보 대조: `ios/Reports/ALL015R481/remote337-r1/runtime-verdict.md` (337, 설치 소스 SHA `e936b885f7eb0d79ad0217b9891de69c7662fc4c`, iPad Pro 12.9 6세대). 부분 통과 범위와 남은 조건을 분리한다.

- 대조 근거: `ios/Reports/QFL014T461/result.md`, `ios/Reports/QEX014P458/`, `ios/Reports/QEX014P458/result.md`, `ios/Reports/QUE013U441/result.md`, `ios/Reports/QEX013P429/`, `ios/Reports/QEX013P429/result.md`

## MNU014S460

- 이번 후보 대조: `ios/Reports/ALL015R481/remote337-r1/runtime-verdict.md` (337, 설치 소스 SHA `e936b885f7eb0d79ad0217b9891de69c7662fc4c`, iPad Pro 12.9 6세대). 부분 통과 범위와 남은 조건을 분리한다.

- 대조 근거: `ios/Reports/MNU014S460/`, `ios/Reports/MNU014S460/result.md`, `ios/Reports/REV003R302/`, `ios/Reports/ALL015R481/ipad337-readback-proof.json`

## QLG014N457

- 대조 근거: `ios/Reports/QLG014N457/`, `ios/Reports/QLG014N457/result.md`

## IPQ013H454

- 대조 근거: `ios/Reports/IPQ013H454/`, `ios/Reports/IPQ013H454/result.md`

## OPT010C370

- 대조 근거: `ios/Reports/QOP013G453/result.md`, `ios/Reports/QUE012P421/`, `ios/Reports/QUE012P421/result.md`, `ios/Reports/CUT012B408/`, `ios/Reports/CUT012B408/result.md`

## QRT013F452

- 추가 검증: REM015N498의 `automaticRetryBudgetSurvivesInterruptionAndColdRestore()`가 실행·통과했다. 파일 기반 store를 새 coordinator로 복원한 뒤 예산 1회를 유지하고 재실패 파일 다음 항목을 처리했다. 실제 Whisper/저장 실패·앱 프로세스 종료·미리보기 전환은 남은 실기기 조건이다.
- 대조 근거: `ios/Reports/QRT013F452/result.md`, `ios/Reports/ALL015R481/retry-device330-verdict.json`

## QCP013E451

- 이번 후보 대조: `ios/Reports/ALL015R481/remote337-r1/runtime-verdict.md` (337, 설치 소스 SHA `e936b885f7eb0d79ad0217b9891de69c7662fc4c`, iPad Pro 12.9 6세대). 부분 통과 범위와 남은 조건을 분리한다.

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## QEP013B448

- 대조 근거: `ios/Reports/QEP013B448/`, `ios/Reports/QEP013B448/result.md`, `ios/Reports/REL013C449/result.md`

## SIL013X444

- 대조 근거: `ios/Reports/SIL013X444/`, `ios/Reports/SIL013X444/result.md`, `ios/Reports/QEP013B448/result.md`

## VPC013W443

- 대조 근거: `ios/Reports/VPC013W443/`, `ios/Reports/VPC013W443/result.md`

## TRN013V442

- 대조 근거: `ios/Reports/TRN013V442/`, `ios/Reports/TRN013V442/result.md`

## HDR013T435

- 대조 근거: `ios/Reports/HDR013T435/`

## SIL013C430

- 대조 근거: `ios/Reports/SIL013C430/result.md`

## QSV013M428

- 이번 후보 대조: `ios/Reports/ALL015R481/remote337-r1/runtime-verdict.md` (337, 설치 소스 SHA `e936b885f7eb0d79ad0217b9891de69c7662fc4c`, iPad Pro 12.9 6세대). 부분 통과 범위와 남은 조건을 분리한다.

- 대조 근거: `ios/Reports/QSV013M428/`, `ios/Reports/QSV013M428/result.md`

## QOP013L426

- 대조 근거: `ios/Reports/QOP013L426/`, `ios/Reports/QOP013L426/result.md`

## QUE012S420

- 대조 근거: `ios/Reports/QUE012S420/`, `ios/Reports/QUE012S420/result.md`

## FCK012A413

- 대조 근거: `ios/Reports/ALL015R481/encoding334-physical/device-readback-verdict.json`

## FCK012B414

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## FCK012C415

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## FCK012D416

- 대조 근거: `ios/Reports/ALL015R481/encoding334-physical/device-readback-verdict.json`, `ios/Reports/ALL015R481/encoding334-physical/timing-origin-runtime-events.json`

## FCK012P412

- 추가 검증/수정: REM015N498에서 동일 경로·4096바이트·정확한 mtime을 유지한 내용 변경의 기존 키 충돌을 재현했다. 파일 stat 기반 키와 NLE 공통 사용으로 수정했고 새 파형 메모리/디스크 재추출, 불변 원본 캐시 재사용, trim/동일 topology 복원과 저장의 집중 검사 8개가 통과했다. `ios/Reports/REM015N498/key-comparison.json`, `ios/Reports/REM015N498/focused-verdict.json`. 파일시스템 변경 토큰은 전체 내용 해시가 아니며 외부 provider·실제 Undo/편집과 기기 성능은 미완료다.
- 대조 근거: `ios/Reports/EXT012F411/result.md`, `ios/Reports/ALL015R481/filmcraft/FCK05-experiment.md`, `ios/Reports/ALL015R481/filmcraft/fck05-benchmark-results.json`, `ios/Reports/ALL015R481/original-142-execution-ledger.json`, `ios/Reports/ALL015R481/filmcraft/FCK07-line-metadata-repro.md`, `ios/Reports/ALL015R481/focused-r1-selector-verdict.json`, `ios/Reports/ALL015R481/focused-r1-source-hashes.json`, `ios/Reports/ALL015R481/focused-r2-source-hashes.json`

## FIL012S407

- 대조 근거: `ios/Reports/FIL012S407/`, `ios/Reports/FIL012S407/result.md`

## PRJ012S406

- 근거 보강: REM015N498에서 현재 삭제 owner·테스트의 SHA와 R8의 11개 Passed selector를 대조해 재사용했다. `ios/Reports/REM015N498/reused-evidence.json`. 주입된 staging/cleanup/접근 실패와 원본·SRT/MOV 보존은 단위 검사 근거이며 실제 다중 삭제·외부 provider 권한·용량 표시는 별도다.
- 대조 근거: `ios/Reports/PRJ012S406/`, `ios/Reports/PRJ012S406/result.md`

## KEY012P405

- 대조 근거: `ios/Reports/KEY012P405/`, `ios/Reports/KEY012P405/result.md`, `ios/Reports/KEY011A394/`, `ios/Reports/KEY011A394/result.md`

## UIF012C404

- 대조 근거: `ios/Reports/UIF012C404/`, `ios/Reports/UIF012C404/result.md`

## KEY011G403

- 대조 근거: `ios/Reports/KEY011G403/`, `ios/Reports/KEY011G403/result.md`, `ios/Reports/KEY011E397/`, `ios/Reports/KEY011M395/`

## KEY011B402

- 대조 근거: `ios/Reports/KEY011B402/`, `ios/Reports/KEY011B402/result.md`

## KEY011W393

- 대조 근거: `ios/Reports/KEY011W393/`, `ios/Reports/KEY011W393/result.md`

## SPL011I392

- 대조 근거: `ios/Reports/SPL011I392/`

## NAV011C391

- 대조 근거: `ios/Reports/NAV011C391/`

## KEY011N390

- 대조 근거: `ios/Reports/KEY011N390/`

## UND011F384

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## CUR011S383

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## STT010M382

- 대조 근거: `ios/Reports/STT010M382/`

## SUB010A380

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## CUT010F378

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## CUT010S379

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## CUT010L369

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## STT006F353

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## PTH006F348

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## SET006D340

- 대조 근거: `ios/Reports/SET006D340/`

## SUB006M341

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## SET006M342

- 대조 근거: `ios/Reports/REL006D345/`

## PRJ006F339

- 근거 보강: REM015N498에서 R8의 프로젝트 삭제/복구 11개 selector 및 current owner/test SHA 일치를 확인했다. 격리 이동 실패 rollback, commit 후 cleanup 재시도, 불명확한 삭제 표식 보존, 경로 탈출 차단의 기존 근거를 재사용한다. 실제 외부 권한 상실·부분 삭제·편집 자식 재등록은 유지한다.
- 대조 근거: `ios/Reports/PRJ012S406/result.md`

## QUE005B337

- 대조 근거: `ios/Reports/QUE005B337/resume-r2/`, `ios/Reports/QUE005B337/physical-r1/`

## QUE005F334

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## QUE005S332

- 대조 근거: `ios/Reports/ALL015R481/ipad337-queue-input-audit/`, `ios/Reports/IPD005V328/`, `ios/Reports/IPD001V281/running-proof.json`, `ios/Reports/QUE001F276/`, `ios/Reports/ALL015R481/ipad334-group-reopen-queue-membership-verdict.json`, `ios/Reports/ALL015R481/i7-language-current-review.json`, `ios/Reports/ALL015R481/i7-language-current-review.md`, `ios/Reports/QUE930F258/`, `ios/Reports/QUE001F273/`

## PRJ005U333

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## QUE005F331

- 대조 근거: `ios/Reports/QUE005F331/physical-r1/`, `ios/Reports/FOP001U274/`, `ios/Reports/QUE005F331/`

## QUE005V329

- 대조 근거: `ios/Reports/QUE005V329/physical-r4/`, `ios/Reports/QUE004C309/summary.md`

## QUE005F326

- 대조 근거: `ios/Reports/IPD005V328/`

## HLP927R001

- 대조 근거: `ios/Reports/HLP005F323/normalization-r1/final-verdict.json`, `ios/Reports/ALL015R481/tst-popup-return-r1/`, `ios/Reports/HLP927R001/`, `ios/Reports/ALL015R481/tst-popup-return-r1/remaining-captures-r10/verdict.json`, `ios/Reports/ALL015R481/focused-r23-verdict.json`, `ios/Reports/ALL015R481/help-final-registry-mirror.json`, `ios/Reports/ALL015R481/ipad334-help-playback-portrait-observation.json`, `ios/Reports/help-physical334-iphone/physical-validation.md`, `ios/Reports/ALL015R481/cleanup-current/physical-observations.json`, `ios/Reports/HLP005F323/`, `ios/Reports/ALL015R481/ipad337-testflight/readback-verdict.json`

## COR004V314

- 대조 근거: `ios/Reports/COR004V314/runtime-278-verdict.json`, `ios/Reports/COR005F321/delivery-verdict.json`

## COR004F310

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## COL003F295

- 대조 근거: `ios/Reports/PRJ004G308/summary.md`, `ios/Reports/PRJ004G308/build-verdict.json`, `ios/Reports/COL003I303/`, `ios/Reports/COL003I303/device269-verdict.json`, `ios/Reports/ALL004E311/`, `ios/Reports/ALL015R481/ipad-i7-current-files-inventory-observation.json`, `ios/Reports/ALL015R481/nas-audi-input-inventory.json`, `ios/Reports/QUE001E261/`

## CUT004R306

- 근거 보강: REM015N498에서 R3 출력 복구 16개 selector의 실행/통과와 current owner/test SHA 일치를 확인했다. 동일 예약 이름의 SRT 복구, 변경 입력·목적지·완료 실행·손상/경로 탈출 거부 및 proof 검증을 재사용한다. `ios/Reports/REM015N498/reused-evidence.json`. 가짜 MOV payload를 사용하는 단위 검사를 실제 영상 디코드·프로세스 종료·외부 권한 만료 증거로 확대하지 않는다.
- 대조 근거: `ios/Reports/CUT004R306/`

## QUE003P300

- 대조 근거: `ios/Reports/ALL015R481/queue-ui-r4/rotation-verdict.json`, `ios/Reports/QUE003S301/`, `ios/Reports/ALL015R481/ipad337-readback-proof.json`, `ios/Reports/ALL015R481/cleanup-current/physical-observations.json`, `ios/Reports/QUE003U296/`, `ios/Reports/QUE003P300/`

## BGT929P256

- 대조 근거: `ios/Reports/CLP003S298/`, `ios/Reports/BGT929P256/`

## LLC003S297

- 대조 근거: `ios/Reports/SCT013S431/result.md`, `ios/Reports/ALL015R481/nas-audi-full-decode.json`, `ios/Reports/LLC003S297/`

## QUE003R291

- 추가 검증: REM015N498에서 5개 큐 상태×패널 표시/숨김의 10조합 복원, 늦은 running snapshot 저장 뒤 store 재생성, 설정 복원만으로 runner를 실행하지 않는 검사에 통과했다. `resumeOnForeground=true`는 복원 정책에서 false가 된다. `ios/Reports/REM015N498/focused-verdict.json`. 이는 단위 검사이며 실제 앱 종료/재실행·동일 프로세스 만료 후 복귀는 남겨 둔다.
- 대조 근거: `ios/Reports/QUE003R291/physical-recovery-and-card-verdict.json`, `ios/Reports/ALL015R481/ipad337-queue-input-audit/`

## ALL928P246

- 대조 근거: `ios/Reports/UIP002A286/fix-verdict.json`, `ios/Reports/HLP927R001/`, `ios/Reports/ALL928P246/menu-inventory.md`

## UIX001V279

- 대조 근거: `ios/Reports/RUN012T409/result.md`

## QUE001U272

- 대조 근거: `ios/Reports/QUE001U275/`, `ios/Reports/ALL015R481/ipad337-readback-proof.json`, `ios/Reports/QUE001U272/design-qa.md`

## SUB001P264

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## OPT927P240

- 대조 근거: `ios/Reports/OPT927P240/summary.md`, `ios/Reports/BGT929P256/`

## RVD928V250

- 대조 근거: `ios/Reports/BGT929P256/`, `ios/Reports/ALL015R481/nas-audi-input-inventory.json`, `ios/Reports/ALL015R481/nas-audi-full-decode.json`, `ios/Reports/EDX929B255/`

## KBD928V248

- 대조 근거: `ios/Reports/EDX929B255/`

## PLB928R249

- 대조 근거: `ios/Reports/PLB928R249/`

## CLP928R251

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## CLP929R254

- 대조 근거: `ios/Reports/CLP929R254/`

## QUE001B271

- 대조 근거: `ios/Reports/QUE001B271/`, `ios/Reports/QUE005B337/`

## NSF922V001

- 대조 근거: `ios/Reports/NSF922V001/`, `ios/Reports/VAD921D001/`

## VAD013D433

- 대조 근거: `ios/Reports/VAD922P240/device-239/performance-comparison.md`, `ios/Reports/TMP908P001-clip-domain.md`, `ios/Reports/VAD013D433/result.md`, `ios/Reports/ALL015R481/`

## BGR920A001

- 대조 근거: `ios/Reports/BGR920A001/implementation-status.md`, `ios/Reports/AVS920D001/`

## UIX003Z294

- 대조 근거: 기존 현재 조건은 `temp.md`에 있으며, 해당 실기기 실행 근거를 새로 확보해야 합니다.

## CUT013P432

- 대조 근거: `ios/Reports/CUT013P432/result.md`, `ios/Reports/RCV013A447/result.md`, `ios/Reports/ALL015R481/nas-porsche-source-validation.json`

## QUE013P434

- 대조 근거: `ios/Reports/QUE013P434/result.md`, `ios/Reports/ALL015R481/ipad337-readback-proof.json`

## BRD015N502 R1 이름 적용 증거(2026-10-15, 후보 컷 전, 커밋 전)

- 범위: 사용자 노출 문구만 FINALiER로 변경(현지화 JSON·Swift 문구·Info.plist·실행 화면·App Store 문구·문서). 내부 식별자 변경 0건. 출현 분류: `ios/Scripts/inventory_app_brand.py`, 결과 `ios/Reports/BRD015N502/inventory.json`.
- 소스/문서 증거: `build_localization.py check` OK, `validate_documentation.py` OK(77 파일).
- 단위 테스트(시뮬레이터 iPad Pro 13-inch (M5), Xcode 27 호환 플래그, 공용 잠금): 9개 스위트 199개 중 196 통과·3 실패(`ios/Reports/BRD015N502/r1.xcresult`). 실패 3건 중 `AppUIStringsTests.videoInfoStringsStayEnglishAndActionable()`(기대 문구가 HEAD 소스에 없음)와 `HelpContentTests.helpVersionDetails…()`(WebMCodecs 기대 1.1.0 대 카탈로그 1.1.1)는 이름 적용과 무관한 기존 불일치로 미수정. `AutomationLoggerTests.interactionDiscardInvalidatesTheIdleDeadline()`은 정확한 셀렉터 재실행에서 1개 실행·통과(`r1b.xcresult`)로 타이밍 변동 확인.
- 미증명: 실기기 표시 이름·파일 앱 폴더·권한 창·실행 화면 읽기, 시스템 언어별 표시, App Store Connect 변경, 상표/이름 사용 가능성. 지원 URL(`yongyeonyu.github.io/taption-support/`)·`TaptionLogs` 진단 폴더명·SKU·번들 ID는 의도적으로 미변경.

## CRH016L341 실기기 실행 증거(2026-10-17)
- 원인 측정: iPad Pro 12.9 M2(00008112-000964980E45401E) 크래시 로그 `ios/Reports/CRASH016/crashlogs/*.ips`(스택 가드 위반), 스택 프로브 4회(body→mainViewContent 약 500KB, editorCanvasView 약 393KB).
- 수정 확인: HEAD 6749a78bb + 프로브 빌드를 `devicectl`로 설치·실행, 20초 이상 프로세스 생존, 새 크래시 로그 없음, 스택 피크 약 602KB/1008KB. 빌드·설치·실행은 서로 다른 증거면이며 화면 조작·Release 구성은 미증명.

## 00.03.37 (342) 후보 증거(2026-10-18, 진행 중)
- 소스: 리뷰 수정 커밋 f28f6ea9d → 97e6cf7c2(QUE/THM/FIX-B/DEVUI). 전체 회귀 r2(f28f6ea9d): 8608 중 8547 통과·24 실패(신규 17 → FIX-B 16 해소). r3(97e6cf7c2): 실행 중, 결과는 아래에 추가.
- 레인 증거: FIX-A `ios/Reports/REVIEW018/fix-a/app-r2.xcresult` 202/202, 패키지 51/51 · FIX-B `fix-b/r4.xcresult` 376/368 · QUE `ios/Reports/QUE018/que4.xcresult` 32/31 · THM `ios/Reports/THM018/thm1.xcresult` 149/149 · DEVUI `ios/Reports/DEVUI017/triage/pins.xcresult` 6/6 · KOS `ios/Reports/UXD015H/kos/` 1차 39/37(수정 후 재실행은 r3에 포함).
- 실기기: 중간 빌드(341, f28f6ea9d 이전 스냅샷) 설치·실행 생존 확인. XCUITest d2 15/15 실패 → 제품 회귀 없음(접근성 트리 복원), 하네스·픽스처 원인, 샘플 제공 완료, 재실행 미완.
- 남은 게이트: 아카이브·업로드·TestFlight 처리·iPad 설치 readback(각각 별개 사실로 추가), 발열/메모리/VoiceOver/키보드/Pencil/iCloud 실기기.
