# 미완료 검증

수용 조건과 실행 범위는 `temp.md`의 대표 ID가 소유합니다. 아래는 재검증 시 대조할 근거 위치입니다. 근거에 있는 통과 검사와 과거 실패를 구분하고, 남은 조건만 실행합니다. 완료 내역은 이 파일에 보관하지 않습니다.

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

- 대조 근거: `ios/Reports/EXT012F411/result.md`, `ios/Reports/ALL015R481/filmcraft/FCK05-experiment.md`, `ios/Reports/ALL015R481/filmcraft/fck05-benchmark-results.json`, `ios/Reports/ALL015R481/original-142-execution-ledger.json`, `ios/Reports/ALL015R481/filmcraft/FCK07-line-metadata-repro.md`, `ios/Reports/ALL015R481/focused-r1-selector-verdict.json`, `ios/Reports/ALL015R481/focused-r1-source-hashes.json`, `ios/Reports/ALL015R481/focused-r2-source-hashes.json`

## FIL012S407

- 대조 근거: `ios/Reports/FIL012S407/`, `ios/Reports/FIL012S407/result.md`

## PRJ012S406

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

- 대조 근거: `ios/Reports/CUT004R306/`

## QUE003P300

- 대조 근거: `ios/Reports/ALL015R481/queue-ui-r4/rotation-verdict.json`, `ios/Reports/QUE003S301/`, `ios/Reports/ALL015R481/ipad337-readback-proof.json`, `ios/Reports/ALL015R481/cleanup-current/physical-observations.json`, `ios/Reports/QUE003U296/`, `ios/Reports/QUE003P300/`

## BGT929P256

- 대조 근거: `ios/Reports/CLP003S298/`, `ios/Reports/BGT929P256/`

## LLC003S297

- 대조 근거: `ios/Reports/SCT013S431/result.md`, `ios/Reports/ALL015R481/nas-audi-full-decode.json`, `ios/Reports/LLC003S297/`

## QUE003R291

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
