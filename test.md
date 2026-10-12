## EXT012F411 · FilmCraft KO 소스 다운로드와 Luna 구조 분석 (2026-10-12 KST)

- 다운로드: `/Users/u_mo_c/Downloads/filmcraft-ko`, origin `https://github.com/tlsdlftn79/filmcraft-ko.git`, main `6a76615bc99389a19654570c6ea2962bce0ef3cf`, shallow clean. tracked1,301파일/35,307,440B·Rust45crate/854파일/345,869줄, LFS pointer/symlink0. 모델·패키지·release 실행 파일 추가 설치와 downloaded script 실행 없음.
- Luna: gpt-6-luna/high 4개로 timeline7/interface6/rendering9/platform23개 모듈과 앱/빌드·포장 경로를 독립 읽기 분석했다. 전체 Rust854파일의 선언/모듈/테스트 구조 확인, 핵심 본문108/구조903/인벤토리만290파일로 구분했다.108개도 관련 본문 구간 검토이며 전39만줄 수동 감사가 아니다. 스크립트/셰이더74개·Rust 선언20,835개 텍스트 색인은 AST/실행 보장이 아니다.
- 검산/보존: 전체1,301경로·45모듈 unique, 누락/중복0·missing/duplicate negative control 거부. 소스 HEAD/clean과1,301파일 bytes/SHA 유지. Taption 시작 main `c7ef41ac7435ec1a389e676a79f6270fc247d24c`/clean을 확인했고 연구 기록 temp.md/test.md 외 제품 소스·버전·기기·배포/Git commit/push를 추가하지 않았다. 테스트·빌드·실기기 실행 PASS 없음.
- 결과: 현재 기능과 중복된 history/save/ASR/VAD/codec/cache 재구현을 제외하고 개별 후보9개를 `feature-backlog.json`에 정리했다. 첫 추천은 CP949/EUC-KR SRT 공통 decoder이며 미리보기와 loadSrt가 별도 경로이고 Foundation 자동 판별 가능성을 포함해 재현해야 한다. 단축키 remap/LUFS/WebVTT, 별도 컷 비교와 기존 cache/metadata/PTS audit, OTIO/Mac 연동은 각각 범위를 구분한다.
- 컷 제한: 실제 FilmCraft는 width256 공간 축소·모든 sequence-frame 요청·분석 끝 one Undo 적용이며 초기 화면 결과 단축 근거 없음. 기본 threshold0.285. flash 테스트는 진입컷20 유지/복귀22 제거, 높은 sensitivity에서 밝기+12만으로 컷15를 기대하므로 기존 오탐 해결책으로 채택하지 않는다. revision/foreground 보호 및 원본 clock/VAD edge 유지·실제 시간/품질 비교는 후속 실험이다.
- 권리/플랫폼: source workspace MIT OR Apache-2.0와 MPL-2.0 오디오 의존성·OFL 폰트·별도 브랜드 조건을 구분했다. 브랜드·영어 한정 TTS·macOS cfg/외부 FFmpeg를 iPad 구현 후보로 직접 복사하지 않는다. 전체 transitive license/legal 인증은 미실시.
- 근거: `ios/Reports/EXT012F411/result.md`, `download.json`, `inventory.json`, `modules.json`, `coverage-verdict.json`, Luna `review_*.md`/`coverage_*.json`, `feature-backlog.json`; 사용자 보기용 동일 자료는 `/Users/u_mo_c/Downloads/filmcraft-ko-analysis/README.md`에 연결했다. EXT012F411 완료 항목은 temp.md에서 제거하고 나중 개별 구현은 FCK012P412 한 목록으로 남겼다.

## REL012I410 · 316 후보 확정과 main/TestFlight/iPad 전달 (2026-10-12 KST)

- 후보/검사: 기존 검증된68파일 변경 해시 유지, AppVersion·lower-case pbxproj·checkpoint·활성 note를00.03.12(316)으로 함께 갱신했다. version/docs/diff/localization check PASS. 새 checkpoint exact `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()`1/1·실패/스킵/누락0·미실행 negative control 거부. 이전68 focused·32 controls 등은 이전 요청의 별도 실행 근거로 유지한다.
- Git/빌드: 후보 `bbac6b2078ff3c8d169cb806f526e595f4a1c939`를 main에73파일 커밋·정상 upstream/main 푸시하고 원격 SHA/clean을 읽었다. GitHub main protected=false·후보 check-runs0이며 서버 CI PASS라고 표현하지 않는다. exact clean 후보에서 owner-aware lock으로 canonical archive/export exit0, expanded Swift5/Lifetimes 전체 플래그 및 deep/strict signing PASS. IPA138,332,281B와 빌드 provenance 전체 SHA를 확인했다. 최종 문서 후속 commit은 설치 소스와 구분하고 `final-git-readback.json`에 원격 SHA/clean을 기록한다.
- TestFlight 서버: canonical upload exit0, build ID `adc6d89b-0a97-4c69-becc-1a0a2013ebd6`,316 `VALID`·`IN_BETA_TESTING`. `Internal` 그룹 자동 연결/84개 빌드/테스터1명, 실제 브라우저 목록에서00.03.12(316)·`테스트 중`을 읽었다. 별도 이메일 전송 없음.
- iPad 설치/실행: iPad14,6/iPadOS27.0.1/localNetwork에서 TestFlight4.4.0(692.1)의316 설치→현재 앱 대치 확인→열기를 실제 조작했다. CoreDevice 설치 bundle com.taption.studio/00.03.12/316과 정상 앱 Help 세부 버전의 전체 SHA가 후보와 일치했다. 사용자 문서로 전환/수정하지 않고 Home으로 돌아왔다. `builtByDeveloper=true` 속성은 배포 경로 판정에 쓰지 않았으며 실제 TestFlight flow/화면으로 구분했다.
- 자동화 분류: 초기 세션은 iPadOS 재인증 대기에서1개 initialization failure·제품 명령 미실행으로 분류했다. 대표님 인증 후 r2 exact `TaptionUITests/RemoteControlUITests/testRemoteControlSession()`1/1 PASS·누락/실패/스킵0·미실행 negative control 거부.41002~41008의 ID/길이/모든 성공 receipt를 확인했다. `UseDestinationArtifacts=true`로 이전315 앱/러너 산출물 재설치를 막았다. 러너 PASS는 편집키/컷 등 미실행 기능의 PASS가 아니다. Xcode owner lock 해제.
- 바이트 보존: 설치 전후 project81파일/1,140,227B,57큐15파일/1,316,623B,78큐76파일/11,337,139B 및 별도 CUT/DEV/STT 복구 자료69파일이 모두 bytes/SHA 동일·변경/누락0. 큐 항목 수57/78 유지. 현재 사용자 자료를 삭제/재생성/과거 상태로 복원하지 않았다.
- 저장 위치/제한: Documents의208파일은 같은 경로/크기/mtime 유지. 모델·기본 아바타93파일을 Application Support에서 확인했고91파일은 크기/mtime 동일,2개 설치 JSON은 새 category로 갱신됐다. 큰 모델/원본/아바타 전체 해시 비교와 모델 실제 사용은 미입증이다. 원본35,235,119,400B 크기/mtime 유지, 실제 공간 회수는 실행하지 않았다. 물리 편집키·Files/provider·30분 컷/정답/스냅/peak/열·STT2/청취/12만 프레임 gate를 유지한다. 한국어159 N/A는 공개 shipping 조건 미충족이며 Internal 전달과 구분한다.
- 근거/마감: `ios/Reports/REL012I410/result.md`, `delivery-verdict.json`, 단계별 archive/ASC/client/설치 SHA·xcresult·전후 manifest와 `handoff/00.03.12-316-20261011T232821Z/summary.md`. 요청한 전달 gate가 완료돼 이 ID만 temp.md에서 제거했다. `handoff/.last_tested_sha`는 실제 설치 후보 전체 SHA로 갱신했다. 다른 미완료 요청을 완료 처리하지 않는다.

## RUN012T409 · temp/test 실행과 현재 소스 시뮬레이터 통합 검증 (2026-10-12 KST)

- 결과/범위: 기존106 ID를 요청별로 연결하고 완료된 소스/시뮬레이터 증거는 재사용했다. 원본·청취·실기기·provider·장시간 gate는 유지한다. main0d0572a5/00.03.11(315)와 기존 dirty62파일을 보존했고 stage/commit/push/버전/실기기 정상 앱 설치·종료·프로젝트 전환은 하지 않았다. iPad read-only 재연결/315 readback은 localNetwork이며 USB/설치 전체SHA 새 확인이 아니다.
- 구현: iPhone390pt의 420pt transport와 오른쪽 >> 잘림을 재현·수정했다. 허용4소유자에서 기존40.6pt 버튼 크기·순서·콜백을 유지하며 좁은 폭의 간격/여백과 floating footer 앵커를 조정했다. R1 두 줄은 소스67 PASS여도 실제 두 번째 줄 입력 실패로 거부했다. R2 정책375/390/393/430pt 및 현재 iPhone390세로/844가로, iPad 가로·세로9버튼 프레임/입력 PASS.320pt는 정책 검사만 수행했고 iPhone AX root390×882의 전체 세로 safe-area PASS를 주장하지 않는다.
- 빌드/검사: build-r1/build-ui-r2 exit0, R1 exact67/67·R2 exact60/60, 실패/스킵/누락0 및 미실행 selector 거부. R2 Phone14+Shuttle46과 변경 없는 실제 컷8개 합집합 **68개**다.127개 unique가 아니다. 현재 R2 UI iphone-r3/ipad-r1/iphone-r4 각각 exact `TaptionUITests/RemoteControlUITests/testRemoteControlSession()`1/1·zero-execution PASS. R2 source freeze4파일 일치, lock 해제. 러너 성공과 실패한 제품 조작은 별도로 분류했다.
- 편집/저장: 연필 진입·Enter 종료, ↓뒤 Z/↑앞 A/Shift+Enter 줄바꿈을 실제 문구로 확인했고3문구+빈 tail을 유지했다. Undo/Redo 직전 F30→변경된 자막 F0로 이동. 편집 Shift+→ 팝업·배경 취소 후 같은 문구 입력 PASS; 합성 Esc는 미입증이다. 요청한 XCTest f2가 실제 F1/HID58, f3가 실제 F2/HID59로 수신되어 후자는 편집에 진입했다. 물리 F2/Esc 증거는 아니다. iPad 별도 sample_6에 `P\nI첫 자막` 저장→fixture preload 없는 재실행→최근 제목 탭 재열기에서3문구 UUID/문구/프레임,30fps/236프레임, clip source/timeline와 SRT 두 줄 유지 PASS. 카드 중앙 탭과 iPhone 세로 더보기 저장/닫힘은 보류하며 iPhone 가로 저장은 실제 toast/파일 PASS다. 새 direct file URL은 Operation not permitted로 미실행, 기존 FIL native Files Open In 증거와 구분한다.
- 컷/성능: 동일8,704프레임60000/1001fps/+10의 전체→4096→4096→전체에서 첫 backend 콜백 평균81.530→40.773초, 전체81.533→90.725초.4경계2048/4096/6144/8192 모두 동일; 첫 결과 약50% 빨라도 총 시간 약11.3% 늘어 기본 승격/전체 속도 PASS가 아니다.4096/8192 seam·missing PTS/track offset·취소 PASS. +5 VAD 내부 skip은2048→699 decoded,18.951→11.441초이며 내부1024 제외/±1초 edge330·1680 및 비음성120·1920 유지. 정상 앱 첫 화면/물리29:56·RSS peak/열 증거로 표현하지 않는다.
- 통제: 봉인1.3.4+같은 app motion review/무조건 diagnostic recovery의 별도 Simulator bench에서 flash/hard/gradual/micro 각300프레임30fps×8단계=32행 metadata 보존. +10 authored4종 exact PASS, 전체30/32이며 micro−10/−5는150프레임 미검출. 가짜149 negative control 거부.256격자 후보나 정상 앱 조건부 recovery·스냅 전체 시간의 검증이 아니다. canonical arm64 빌드 exit0만 채택하고 초기 module/x86 실패는 별도 기록했으며 Bench 종료.
- 보존/제한: 현재 컨테이너 상대 경로로 기존 iPhone54+iPad518=572파일 bytes/SHA 동일, 변경/삭제0. 예전 컨테이너 UUID와 NLEProjects 0파일 inventory는 보존 근거에서 제외했다. 새 own sample 저장 파일은 분리했다. 실제 사용자 프로젝트/57·78큐에는 쓰지 않았고 새 실기기 바이트 비교는 수행하지 않았다. 새 실기기 전달·물리 키/화면·정상 앱29:56·>12만 프레임·STT2/청취·provider/모델/아바타·35.24GB 실제 회수 등은 temp.md에 남았다. 65개 과거 보존 gate를 전부 개별 재실행했다는 주장을 하지 않는다.
- 문서/마감: git diff --check exit0, documentation validator PASS(75 Markdown/19 local links/9 repo skills/3 wrappers). 기존106개 미완료 본문 보존, 예상 밖 경로0·독립 dirty62해시 동일·HEAD/index 보존·owner build lock 없음. 근거 `ios/Reports/RUN012T409/result.md`, `final-verdict.json`, `runtime-verdict.json`, `focused-r1-verdict.json`, `focused-r2-verdict.json`, `cut-integration-metrics.json`, `controls-verdict.json`, `preservation-verdict.json`, `final-path-audit.json`, `validation-final.json`. `allQueueItemsComplete=false`다.

## CUT012B408 · 컷 단계 축소와 iPad +10 성능 비교 (2026-10-12 KST)

- 구현: 선택 버튼을 대표8단계(−10,−5,−1,0,+1,+5,+6,+10)로 줄였다. 기존 중간 raw 값은 읽기 때 보존하고 실제 선택할 때만 다음 대표값으로 이동한다. +5/+6의 완료 VAD 검사 범위 구분은 유지한다. 추가 검사의 ±2프레임 샘플 선택은 전체 array filter 대신 이진 탐색을 사용하며 판정/임계값/NMS/FPS/프레임/저장 형식은 그대로다. 영어/한국어 UI·Help와 기존 소유 경계를 반영했다.
- 소스/시뮬레이터: detector R1 exact33/33, settings R2 exact4/4·각 zero-execution PASS, 누락/실패/스킵0. 합집합37개이며 단일37개 실행이 아니다. 최종 UI R4 build exit0·exact `TaptionUITests/RemoteControlUITests/testRemoteControlSession()`1/1·zero-execution PASS. 대표 단계 양방향20이동, +10 증가 비활성, legacy+9 유지→명시 증가+10 및 한국어 설명을 실제 화면/receipt로 확인했다.42조작 client55초 timeout은 실제 완료42개 receipt를 회수해 검증했고 초기 translation overlay/label wait 실패는 성공 건수에서 제외했다.
- iPad21단계: iPad14,6/iPadOS27.0.1/localNetwork, 독립 `com.taption.cutbench.cuthost133` Release 앱에서96초1920×1080/30fps/2880프레임을21raw×2회(정·역),42행 비교했다. 캐시 준비27.335초는 한 번만 측정했다. raw별 주 분석 warm+무조건 no-seed 추가 검사 능력이며 정상 앱의 조건부 진단/복구/자동 스냅 전체 시간은 아니다. 전체 시간 추정과 cold 실제 ABBA를 구분했다. 이 fixture의 동일 컷 그룹을 근거로8대표값을 골랐으나 모든 원본에서 동등한 단계를 보장하지 않는다.
- +10 별도 격자 실험: 현재 봉인1.3.4와 Sources가 같은320×180 clone→256×144→256×144→320×180 순서로 fresh feature cache 비교. 평균 총28.648→21.077초(26.43% 단축), 첫 backend 콜백28.65→21.08초. 정상 앱 첫 컷 화면 표시/30분 처리 시간은 측정하지 않았다. 두 반복 모두 clone29경계/후보33경계, 기존 누락·프레임 이동0, 추가1530/2160/2205/2295는 작성된 경계다. 전체63 작성 경계의 미검출34→30으로 전체 정확도 PASS가 아니므로 기본 엔진 교체 NO_GO. 컷 제거/가짜 컷 추가 negative control을 거부했다.
- 자원/함수 성능: ABBA 종료 resident point 최대96,092,160→79,282,176B, thermal point0. 연속 peak/전체 thermal gate가 아니다. iPad107,669샘플/231후보의 구간 탐색은5회 median20.527ms→0.083ms, 결과 동일.4096샘플/241후보는1.179ms→0.082ms였다. 영상 디코드/특징/판정/앱 전체 성능을 포함하지 않는 함수 결과다.
- 원본/보존: 기존 recovery MOV80,541,136B를 읽기만 해 별도 Bench로 복사했으며4.02초4K 구간을 원본 FPS60000/1001로 재검사했다. 유효 clone320은3.611초/후보120·123,256은2.701초/후보123이었다. 둘 다241프레임이며 단일 짧은 구간 pilot/연속 카메라 회전 후보로 최종 앱 motion review를 포함하지 않는다. 최초 nominal FPS59.690308 결과와 캐시된 embedded tag가 candidate256인 clone-clock consumer 결과는 정확한 비교에서 제외하고 분리 출력의 clone320 embedded tag를 확인해 재검증했다. 정상 Taption315/원본/검수본/57·78큐에 직접 쓰기/삭제·정상 앱 재설치를 하지 않았다. 별도 Bench PID1119 종료 후 정상00.03.11(315)을 terminateExistingInstances=false로 활성화/readback했다. 자연스러운 background autosave 가능성이 있어 이번에 프로젝트 바이트 동일 PASS를 새로 주장하지 않는다.
- 남은 gate: 전체63/다양한 밝기·점진·미세 컷/4096 seam 원본 정확도와 엔진 reseal, 전체29:56 정상 앱 첫 화면 결과/총 시간/자막 스냅·저장/재열기, peak memory/thermal/취소/백그라운드/동시 편집. 독립 idle bench 결과로 닫지 않는다. main/index/버전/커밋/푸시/TestFlight/정상 iPad 설치 변경 없음. 근거 `ios/Reports/CUT012B408/result.md`, `benchmark-verdict.json`, `level-summary-with-tier.json`, `lookup-verdict.json`, `focused-coverage-verdict.json`, `ui-final-verdict.json`, `sealed-check-final.json` 및 최종 경로/기기 readback.

## FIL012S407 · Files 공개 폴더 분리와 SRT 미리보기 (2026-10-12 KST)

- 구현: 알려진 Whisper/diarization 모델 루트를 Application Support로 이동하고 런타임/다운로드/진단 경로를 맞췄다. 같은 볼륨 비덮어쓰기 이동, 모델 variant 전체 충돌 보관·권한 실패 재시도·symlink 보존을 적용했다. 사용자 Avatars는 Talking/Expression/Templates만 공개하고 BuiltIn/receipt·기존 수정 사본은 private로 옮겼다. Bundle 기본 아바타·pack/project identity·FPS/프레임/저장 형식은 유지한다.
- SRT: Viewer/Default 형식 등록과 독립 읽기 전용 snapshot/coordinator/view를 추가했다. UTF-8/UTF-16 한글·여러 줄·밀리초 보존,16MiB 제한/잘못된 입력/취소·stale 결과 보호, preview 중 입력 차단/번역 팝업 우선순위를 처리했다. 현재 프로젝트 import/undo/save는 호출하지 않는다. authored EN/KO localization/Help/소유 경계를 반영했다.
- 집중 검증: R2 exact31/31·R3 10/10·R4 5/5 및 각 zero-execution PASS·누락/실패/스킵0. 변경 없는 소유자 검증 재사용의 합집합35개이며 단일35개 실행이 아니다. 최종 R5 build exit0, UI selector `TaptionUITests/RemoteControlUITests/testRemoteControlSession()` exact1/1·zero-execution PASS. 처음 경로 기대값1개 실패와 UI 번역 팝업/Close 식별자 실패는 수정한 뒤 재검증했으며 최초 실패를 PASS에서 제외했다. 기존 AVAudioSession main-thread 경고는 남아 있다.
- 시뮬레이터: 최종8명령/53조작 PASS. Files에 모델/BuiltIn/receipt가 없고 Avatars3폴더만 표시됨, UTF-8/UTF-16 가로·세로 한글 여러 줄/Close·현재 편집 문구 동일 확인. native Files Quick Look의 Taption Studio Open In 버튼을 눌러 cold launch→SRT 표시→Close까지 통과했다. 일반 파일 첫 탭40717은 Quick Look이므로 Taption 직접 preview PASS가 아니며 별도 negative/제한으로 남겼다.
- 보존: 기존 시뮬레이터 프로젝트410파일 SHA 동일·누락/변경0, 이전 독립 dirty32파일 해시 동일·예상 밖 경로0. 기존 통제 프로젝트 PRJ012S406과 실제 iPad CUT/DEV/STT 복구 폴더는 원본 참조를 위해 보존한다. 실제 iPad/57·78큐/대형 MP4·검수본 조작·설치·삭제·새 해시 없음. main/index/버전/커밋/푸시/TestFlight 변경 없음.
- 남은 gate: iPad 설치/실제 Files·외부 provider·모델/아바타 사용, 기존 복구 폴더의 참조별 안전 이전. 기존 사용자 기본 연결을 강제로 바꾸지 않으므로 필요 시 Files의 ‘항상 다음으로 열기’로 Taption Studio를 설정한다. 숨김은 용량 회수가 아니며35.24GB 실제 회수는 PRJ012S406 별도 gate다. 근거 `ios/Reports/FIL012S407/result.md`, `focused-coverage-verdict.json`, `ui-r5-verdict.json`, `ui-zero-r5.json`, `runtime-verdict.json`, `sim-project-preservation-verdict.json`, `final-path-audit.json`.

## PRJ012S406 · 프로젝트 다중 삭제와 미참조 생성 파일 정리 (2026-10-12 KST)

- 원인: iPad 앱 파일 목록의 논리 합계40,317,563,528B 중 `Documents/STT011Q387/포르쉐바이브_취합.MP4` 작업용 복사본35,235,119,400B가 기존 캐시 루트 밖에 남았다. 프로젝트 루트에는 FCPXML 없이65개 SRT/242,379B다. 별도 native 프로젝트·모델 약3.55GB·큐257MB·검수 SRT는 보존 대상이다. 실제 독점 할당/OS 회수량 증거와 구분한다.
- 구현: 브라우저 선택/전체 선택·해제/개수 확인/순차 다중 삭제/실패 재시도와 그룹·자식·별칭 중복 정규화. 성공한 삭제 후 및 캐시 비우기에 명시 등록된 Documents 생성물의 파일 정체성·원본 존재·현재 문서/native sidecar·collection·queue 참조 검사를 연결했다. 활성 작업·해석 불가·심볼릭 링크/경로 이탈·원본 소실은 보존한다. 용량의 비동기 스캔 취소, 로그 준비 후 표시 유지, 보호 파일이 남아도 회수 가능0/오류0이면 완료를 표시한다. 기존 저장/FPS/엔진 API 유지, 영어/한국어 설명·Help/소유 경계 반영.
- 소스/집중: R3 build/test exit0·exact36/36 PASS·누락/실패/스킵0. R4는 CVM 캐시 완료/스캔 취소만 보완해 build/test exit0·관련 exact6/6 PASS와 실제 UI로 재검증했다. R6 최종 참조 소유자15/15 PASS·build/test exit0, 새 큐/원본의 미해석 bookmark2사례와 FCPXML 아닌 루트는 정리 보류. 각 zero-execution PASS, 변경 없는 소유자 증거 재사용의 unique selector 합집합37/37이며 단일37개 실행이 아니다. 최종 Swift5/Lifetimes 등 확장 컴파일 인자 확인.
- 시뮬레이터: UI runner R3/R4 exact1/1, 기능9명령/60조작 PASS.2개 선택·취소6파일 해시 동일·재확인2폴더 삭제/1개 보존·앱 재실행 목록 유지·전체 선택24→해제0. 삭제 후 미사용4MiB 자동 회수, 실제 캐시 버튼으로 별도2MiB 회수→회수 가능0KB/완료. 반복 정리는 생성물0B 회수/완료와 보호6파일 해시 동일. 영상은 번들 통제 sample이며 이번에 존재하지 않은 Downloads 녹화의 새 decode/물리 검증 증거가 아니다. 초기 UI 준비/설정 wrapper 실패와 R2 await 누락은 최종 PASS에 포함하지 않았다.
- 실제 iPad: 원본/프로젝트/queue payload 삭제·설치·종료·전환 없음.142개 참조 파일+52개 sidecar 조사 후, 확인된 복사본에 원본 Photos ID를 연결한 새 소유 기록327B 한 파일만 저장·회수 바이트 동일.35.24GB 복사본/검수 SRT 크기·mtime 유지,57/78큐 바이트/해시 동일. 대형 영상의 새 해시·Photos 실제 접근·기기 저장 공간 감소는 미검증이다.
- 전달/보존: 시작29개 dirty 중 독립23경로 해시 및 이전 temp/test 기록을 유지했다. main/인덱스 변경 없이 새 커밋·푸시·후보 버전·물리 설치·TestFlight 없음. 실기기 설치/다중 삭제·Photos/실행 참조 최종 검사·실제 회수량/OS 갱신은 temp.md에 남긴다. 근거 `ios/Reports/PRJ012S406/result.md`, `runtime-verdict.json`, `selectors-r3-verdict.json`, `selectors-r4-verdict.json`, `selectors-r6-verdict.json`, `focused-coverage-verdict.json`, `device-queue-preservation-verdict.json`, `final-path-audit.json`.

## KEY012P405 · 외부 키보드 연필의 자막 세그먼트 편집 진입 (2026-10-12 KST)

- 재현/원인: 수정 전 실제 영상 시뮬레이터에서 가로 연필은 timeline, 외부 키 활동 직후의 세로 연필40504는 subtitle_editor, F2(HID 합성 F3의 앱 keyboard_f2 수신)40505는 timeline이었다. 정상 세션은 생겼지만 화면 방향에 따른 표면 선택이 달랐다. baseline UI exact1/1·quit40509/exit0. `baseline-verdict.json`, `baseline-ui-verdict.json`.
- 수정: 기존 `EditorEditingEntryPresentationPolicy`에서 외부 씬은 timeline, 내부 씬은 요청 표면을 선택한다. 공통 진입 소유자가 같은 값을 package plan과 기존 자막/무음/첫 자막 진입에 전달한다. 기존 scene_resolved 로그에 요청/해석 표면을 추가했다. 소프트키보드·F2 재중심·연필 재탭 종료·FPS/프레임/저장 형식은 유지한다.
- 집중: 최종 build/test exit0·exact28/28 PASS·실패/누락/스킵0·zero-execution PASS. 네 입력 씬/8표면 조합, 공통 동기 게시/진입 흐름·입장권 유지, 숨김 후 재진입/소프트키보드 억제, 실제 텍스트 입력의 Shift+Enter/Enter·조합 확정 및 기존 F2를 확인했다. 문서 잠금 guard는 표면 결정 전의 기존 소스를 그대로 유지한 것으로 확인했다. `focused-r1.xcresult`, `focused-r1-verdict.json`, `zero-execution-r1.json`, `source-freeze-r1.json`.
- 화면/입력: 실제 첨부 영상87프레임·25.202429fps decoder ON과 자막2개. 최종11명령/75조작·문구6상태/화면6상태/외부 씬2개 PASS·UI selector1/1·quit40529/exit0. 가로는 `첫 자막`→`첫 자막Z`→`A첫 자막Z`→`A첫 자막Z\nN`, 세로는 `첫 자막`→`첫 자막Q`→`P첫 자막Q`→중간 줄바꿈 `P첫\nK 자막Q`다. 실제 first responder/focused registration과 같은 편집UUID·자막2개/첫 자막[0,44)/F0/87 유지. Enter 종료0·문구 보존 재진입·연필 재탭 종료0와 세로 F2 동일 입력창을 확인했다. 원본 PNG 두 장을 확인했다. `runtime-verdict.json`, `final-ui-verdict.json`.
- 구분/보존: 첫40510/40511의 상대 로그 경로는 호스트 Reports에 로그가 없어 전체 trace 증거에서 제외했다. 절대 경로40515/40516에서 유효 로그를 회수했고 소스/집중 검사는 바꾸거나 재실행하지 않았다. 기존25 dirty 경로의 독립 코드와 기존 문서 항목을 보존했다. 허용된 코드/검사4파일·입력 계약 및 temp/test만 수정했다. 물리 iPad 설치/재실행/조작·사용자 프로젝트/57·78큐 쓰기·새 바이트/재열기 검증, 후보 버전·커밋·푸시·TestFlight 없음. 실제 외부 키보드 gate는 temp.md에 유지한다. 근거 `ios/Reports/KEY012P405/result.md`, `final-path-audit.json`.

## UIF012C404 · 팝업 선택 테두리의 테마별 보색 대비 (2026-10-12 KST)

- 원인/수정: 공통 팝업 버튼의 선택 테두리가 밝은 버튼에도 흰 `chromeOutline`을 사용했다. `TaptionThemeKit`이 실제 버튼/팝업 알파를 합성하고 현재 테마 팔레트의 읽을 수 있는 보색 근접 색을 우선한다. 해당 색이 없으면 보색의 밝기를 보정하며 무채색은 명암 대비, 저블루 테마는 기존 색역 제한을 유지한다. 앱 어댑터와 공통 버튼에 연결해 내장/사용자 테마가 같은 규칙을 사용한다. 선택3pt/비선택1pt·버튼 위치·확정 동작은 유지한다.
- 패키지/앱: 패키지 exact7/7 PASS(`package-r2.log`, 생성 `package-r2-swift-testing.xml`·`package-verdict.json`), 최종 simulator build/test exit0·앱 exact15/15 PASS·누락/실패/스킵0(`focused-r3.xcresult`, `focused-r3-verdict.json`, `zero-execution-r3.json`). 36테마×3버튼108조합의 독립 WCAG 대비3:1 이상, 사용자 팔레트 재계산·무채색·알파·저블루·패키지 경계/44pt 터치·기존 키보드 선택을 확인했다.
- 실제 화면: 실제 첨부 녹화87프레임·25.202429fps decoder ON과 자막2개로 blue/arctic-blue/pastel-mono-light의 팝업을 검증했다. 9명령/40조작·5선택 상태 PASS, Overwrite→Delete→Merge N의 선택 이동과 네 버튼160×44·자막2행/F0/87 유지. 원본 `simctl` PNG에서 실제 테두리/배경 대비3.1331–5.6563:1, 어두운 테마의 노란 Overwrite는 청록#006A70/배경#E0C272·3.6804:1이다. UI exact1/1·정상 quit40430/exit0·시뮬레이터 설정 복원 PASS. `runtime-verdict.json`, `pixel-verdict.json`, `sim-ui-verdict.json`.
- 구분한 실패/제한: 초기 패키지6/7은 순수 노랑/파랑 대비8.00의 `>8` 예상, 앱 초기 compile은 test import 누락, 두 번째14/15는 SwiftUI 의미 `.yellow`를 고정RGB로 간주한 검사 fixture 오류였다. 기준3:1은 유지하고 테스트만 바로잡아 최종 통과했다. Reports readback의 자식 delete 중복ID/값 내 pipe 파싱 실패도 같은 원본 증거로 수리했다. 기록은 보존했다. 실제 키보드·물리 iPad/모든 눌림 애니메이션의 대비 PASS로 확대하지 않는다.
- 보존/전달: 기존18개 독립 dirty 파일·최종 source freeze 해시 동일, 허용된5개 소스/검사 파일과 temp/test만 변경했다. 현재 iPad315의 설치/화면/문서 및 사용자 프로젝트·57/78큐 쓰기/재실행 없음. 새 바이트 보존 검사는 수행하지 않았다. 후보 버전·커밋·푸시·TestFlight 없음. 소스/시뮬레이터 완료와 다음 실기기 전달 gate를 구분해 temp.md에 남겼다. 상세 `ios/Reports/UIF012C404/result.md`, `final-path-audit.json`.

## KEY011G403 · 무음 세그먼트 Shift 좌우 합치기 (2026-10-12 KST)

- 원인/수정: 기존 키보드 제안·확정은 무음을 제외했다. 첫 후보의 F25→F51 실제 영상 검증에서 이전 실제 자막 선택이 남는 추가 원인도 재현해, 일반 모드의 플레이헤드 무음을 우선하도록 바꿨다. 편집 대상과 실제 자막끼리의 합치기 의미는 유지한다. 붙어 있는 자막의 문구·UUID를 보존하며 무음 프레임만 흡수하고, 무음끼리는 빈 구간을 유지한다.
- 최종 소스/집중: r3 build/test exit0, exact59/59 PASS·누락/실패/스킵0, zero-execution PASS. 무음 앞/뒤·이웃 없음·분할/겹침/오래된 제안·fractional FPS/1프레임·source overlay/sidecar/재투영·Undo/Redo와 기존 편집·자막 합치기·KEY011B402를 확인했다. authored EN/KO 도움말·JSON·localization/diff check PASS.
- 실제 영상 시뮬레이터: 첨부 녹화87프레임·25.202429fps decoder ON과 통제 문구를 사용했다. 앞 무음 Shift+→·Enter는 실제 자막[25,50)→[0,50), 뒤 무음 F51의 Shift+←·Enter는[25,87)로 합쳤다. 같은 UUID/문구·source-backed canonical revision1회, 취소/재시도·중복 팝업0·Undo/Redo의 문구/프레임과 포커스 F25/F51을 확인했다. 기존 debug entry로 나눈 무음[0,12)/[12,25)의 Shift+←·Enter→[0,25) 및4→3→Undo4→Redo3행/F12도 확인했다. 실제 화면/명령29항목 PASS·UI selector1/1 PASS·quit40347/exit0.
- 구분한 실패/제한: r1 exact55/55 뒤 실제 뒤 무음 팝업 실패를 발견해 후보를 수정했다. r2는 중첩 #require test 매크로 컴파일 exit65/검사 실행0이며 test-only 수리 후 r3를 확인했다. 최초 UI keyboard-focus assertion, timestamp fixture/미노출 부모 ID 조회와 raw Shift 로그 예상 실패는 보존하고 PASS에서 제외했다. Shift는 합성 우선 UIKeyCommand·소유자 trace·popup, Enter는 raw HID40 began/ended3회다. 물리 키보드/새 Esc 입력 PASS로 확대하지 않는다.
- 보존/전달: KEY011B402 독립 코드4파일 해시 유지, 허용 경로만 변경. iPad315 로그는 읽기 전용이며 앱/화면/문서·57/78큐 쓰기·설치/종료 없음. 이번 바이트 동일 검사를 새로 수행하지 않았다. 버전·커밋·푸시·TestFlight 없음. 소스/시뮬레이터는 완료하고 다음 후보 전달·물리 외부 키보드 gate를 temp.md에 남겼다. 근거 `ios/Reports/KEY011G403/result.md`, `focused-r3-verdict.json`, `runtime-verdict.json`, `final-path-audit.json`.

## KEY011B402 · 선택 자막 첫·마지막 프레임 이동 수정 (2026-10-11 KST)

- 원인/수정: 일반 ↑·↓가 이웃 자막 ID를 고르던 경로를 현재 선택 자막의 첫/마지막 유효 프레임으로 바꿨다. 종료 시각은 배타적이므로 마지막은 end−1이며, 기존 선택·seek 콜백으로 같은 자막을 유지한다. 편집 중 텍스트 커서 및 화면 이전/다음 탐색 소유자는 유지한다. 새 요청이 이전 일반 모드 이전/다음 이동 계약을 대체한다.
- 소스/집중: frozen11파일, build/test exit0. exact39/39 PASS·누락/실패/스킵0, zero-execution PASS. 반복·붙은 경계·소수점 FPS·단일 프레임·선택 없음/갭·동기 게시·문서 보존과 기존 편집 키를 검사했다. 영어/한국어 도움말·단축키 JSON24개/37바인딩·문서 검사 PASS.
- 시뮬레이터: 실제 첨부 녹화 파일 decoder ON·통제 자막으로21항목 PASS. 첫 자막 F0↔75, 마지막 자막 F76↔86, 같은 자막 선택·반복 유지, 편집 중 UTF16 커서0↔7과 동기화, 실제 수신 HID40의 편집 종료1→0 및 종료 후 경계 이동을 확인했다. 최종40220 화면에 시간 팝업/텍스트 편집 필드가 없음을 확인했다. 관련 UI selector는 각1/1 PASS이며 개별 command 판정과 구분한다.
- 제외/제한: 초기 timestamp 행 탭은 시간 편집 팝업을 열어 일반 화면 검증에서 제외했다. XCTest Return 별칭은 HID40이 미수신되어 종료 증거가 아니며, 검증된 lineFeed 경로로 다시 확인했다. activate-only 새 세션의 fixture 누락도 제외했다. 잘못된 +1프레임을 넣으면 비교가 실패했다. 실제 iPad/iPhone 키보드·240Hz 물리 성능·새 설치 PASS로 확장하지 않는다.
- 전달/보존: 현재 iPad는 로그만 읽었고 설치/재시작/화면 조작/프로젝트·큐 쓰기 없음. 버전·커밋·푸시 변경 없이 main 작업 변경으로 보존했다. 다음 실기기 전달 gate는 temp.md에 남겼다. 근거 `ios/Reports/KEY011B402/result.md`, `focused-verdict.json`, `runtime-verdict.json`, `final-path-audit.json`.

## LOG011U401 · 현재 iPad 연결·편집 로그 수신 확인 (2026-10-11 23:11 KST)

- 현재 연결은 CoreDevice `localNetwork`다. USB 전용 장치 목록0개·IOUSB iPad 일치0개로 유선 데이터 연결은 인식되지 않았다. 케이블의 물리 연결 여부와 구분한다.
- 네트워크 전용 읽기로 정상 앱00.03.11(315)의 runtime/input 로그 회수 성공. 최신 runtime23:09:47.950, input23:03:23.038 KST. 증분 읽기에서 runtime1행/1,246바이트 추가, input0바이트를 확인했다.
- 기존 현재 세션의 텍스트 포커스79개와 선택/조합 범위·커서 동기화 필드를 확인했고 후속 요청용 증분 회수기를 준비했다. 이번 새 문자 입력/문서 변경 재현은 없으며 지속 수집기를 실행하지 않았다.
- 현재 편집·앱 실행 유지. 설치/재시작/UI 조작/소스 변경/빌드/커밋·푸시 없음. 근거 `ios/Reports/LOG011U401/result.md`, `readiness-verdict.json`. 확인 요청은 완료해 temp.md에서 해당 항목만 제거했다.

## LOG011R400 · 실시간 편집 로그·리뷰 수정·315 iPad 전달

- 원인과 수정: 입력이 멈추면 8개 미만 로그가 무기한 버퍼에 남던 문제에 deadline drain을 추가했다. 직접 Shift+Enter가 부모 입력 잠금을 우회하던 경로도 수정했다. 제어키/커서/한글 조합/문서 결과와 Undo/Redo revision 연결을 추가하며 본문·문자 키 값은 기록하지 않는다.
- 다방면 리뷰: 진단 동시성/개인정보, 키보드/편집/팝업, JSON 도움말의 독립 리뷰3개. 확정된 두 결함을 반영하고 새 소유자·저장 형식·관련 없는 리팩터링은 추가하지 않았다.
- 집중 검증: 최종79/79 PASS, 실패/스킵/누락0. 실첨부 영상+통제 자막 시뮬레이터9항목, UI selector1/1 PASS. `ios/Reports/LOG011R400/result.md`, `review.md`, `focused-r2-selector-verdict.json`, `sim-runtime-verdict.json`.
- 전달: 후보 `6d55175d53a68badb8be0eaa466f68930a7354a8`를 clean main에서 정상 푸시한 뒤 canonical 기기 빌드/서명/설치/실행 PASS. iPad14,6/iPadOS27.0.1의 CoreDevice 및 정상 Help 세부 버전에서00.03.11(315)와 전체 SHA 일치. checkpoint1/1 PASS. 이 요청의 도움말→단축키 설명도 iPad에서 확인했다.
- 실기기 로그: 본문 입력 없이 원래 자막 편집 진입·합성 Left/Enter 후 새 진단79개에서 HID80/40, 선택 범위·동기화·잠금 필드를 회수했다. 전체 물리 키보드/IME PASS와 구분한다.
- UI runner: 첫 세션1/1은 Help AX 조회 뒤 signal kill 종료. 정상 앱은 유지됐고 해당 시각의 root crash 기록은 없어 원인 미입증. 짧은 좌표 조작+native screenshot 재검증1/1 PASS·실패/스킵/누락0. `physical-ui315-classification.json`에 두 결과를 모두 보존했다.
- 최종 보존: 프로젝트519파일 중517개 동일, 파생 waveform-source 캐시2개만 변경·추가/누락0.57/78대기열91/91개 동일. 자막491개·223클립·222컷·FPS60000/1001·107669프레임·저장F59620 및 원본 편집 환경 동일. 정상 앱은 ‘포르쉐 바이브 최종’506표시행/F59620으로 복귀했다.
- 현재 요청은 완료. 앱 코드는 후보 커밋 이후 수정하지 않았으며 결과 문서 커밋과 설치 소스를 구분한다. 기존 물리 조합·회전/IME·컷/VAD/STT 미완료 항목은 유지한다. 기기 cycle: `handoff/00.03.11-315-20261011T134450Z/summary.md`.

# 검증 기록

## KEY011H399 · 도움말 단축키 메뉴·모드별 설명 (2026-10-11 KST)

- 도움말 공통 헤더 아래에 ‘단축키’ 메뉴를 추가했다. 참고 목록 안에만 있던 버튼을 옮겨 기본 튜토리얼에서도 접근할 수 있다. 취합된 JSON의 24개 항목으로 일반·편집·재생·팝업 설명을 작성했고, 실제 키 목록은 기존 Swift 카탈로그에서 계속 파생한다. 한국어·영어 28개 현지화 항목 및 사용자 지정 키/빈 상태를 반영했다.
- 현지화 생성/검사 및 JSON 대조 PASS. 카탈로그 24개 ID·키·해시 일치, 한국어·영어 설명 누락 0. 항목이나 한국어를 의도적으로 누락하면 검증이 실패하는 것도 확인했다. 빌드 exit 0, exact 19/19 PASS·실패/스킵/누락 0, zero-execution PASS. 동결 소스 7개 해시 동일.
- iPad·iPhone 시뮬레이터에서 메뉴 열기·24개 항목 표시·끝까지 스크롤·닫기 PASS. iPhone은 한국어 24개 설명 전문을 JSON과 대조하고 세로/가로 레이아웃을 확인했다. iPad는 영어 및 사용자 지정 Command+Shift+P 표시를 확인하고 설정을 원래 바이트로 복구했다. UI 하네스 exact 1/1씩 합계 2/2 PASS, 실제 표시 근거는 별도 명령 readback/화면이다.
- 참고 목록은 공통 메뉴 위치·기존 정책 검사로 확인했으며 별도 참고 목록 UI fixture는 실행하지 않았다. 실제 iPad 및 프로젝트는 조작하지 않았고 앱 버전/설치/TestFlight 작업은 없다. 기존 물리 키 미완료 검증은 유지한다. 근거 `ios/Reports/KEY011H399/result.md`, `selector-verdict.json`, `localization-inventory-audit.json`, `runtime-verdict.json`.

## KEY011J398 · 외부 키보드 단축키 JSON 정리 (2026-10-11 KST)

- `docs/product_behavior/EXTERNAL_KEYBOARD_SHORTCUTS.json`: 기능키1·일반키11·조합키12, 사용자 지정16동작을 분리했다. 편집/재생/팝업의 조건과 같은 키의 다른 동작, raw 입력·별칭·현재 소유자·원본 SHA를 포함한다. 기존 입력 계약에서 목록을 연결했다.
- 소스 대조 PASS: 카탈로그24항목과37바인딩의 키/수정키/host/availability/priority/제목·현지화 키가 일치하고 누락·중복·차이0이다. 사용자 지정 action16개/빈 기본값, 파일·심볼·원본 해시도 확인했다. JSON은 참조 목록이며 Swift 선언 정본과 앱 동작은 유지했다.
- 문서 validator PASS, diff 검사 PASS. 앱 빌드/버전 변경 없이 처리했다. 물리 키 전수 검증과 Esc 편집 조합의 미확인 경로는 구분했다. 근거 `ios/Reports/KEY011J398/result.md`, `inventory-verdict.json`, `validate-inventory.py`.

## KEY011E397 · 편집 팝업 물리 Enter/Esc 재개 (2026-10-11 KST)

- 314 설치 버전 재조회, 앱 구현38파일과 기존 UI 앱/test bundle 해시 일치. 새 빌드/제품 변경 없이 동결 하네스를 재사용했다.
- 원래 프로젝트의 실제 Save/Home 저장 성공과33파일+57/78큐91파일 baseline 확보. 별도 실제 녹화/통제 한글 자막3행/F0–87 준비. 첫 launch의 container 경로 변경/fallback은 제외하고39703의 실제 파일 로드를 확인했다.
- 대기 중 UI runner는 quit39704/exit0, exact1/1 PASS·실패/누락/스킵0으로 종료했다. teardown에서 닫힌 앱은 devicectl 독립 실행으로 다시 열었으며 이1개 결과는 준비 도구 증거다.
- 물리 확인: 대표님이 F2→Shift+→→Esc 뒤 같은 자막 입력을 ‘정상동작하네’로 답변했다. 실제 F2/HID59와 next 합치기 팝업에서 Esc began/ended→취소2회, 같은 자막 ID·26글자·F6와 편집 대상 복귀를 확인했다. Enter 확정2회(12:24:36.422Z/12:25:17.113Z)는 같은 key-up에서 편집을 유지했고, 다음 독립 Enter에서만12:25:20.250Z에 종료했다.
- 판정 범위: 편집 중 오른쪽 합치기 팝업 Esc 취소·같은 자막 입력은 사용자 확인+물리 로그, Enter 확정·후속 종료는 물리 로그로 확인했다. 물리 왼쪽 조합 및 Enter 확정 직후 문자 재입력은 미확인으로 남긴다. 기존 일반 모드 Esc 증거와 구분한다. 근거 `ios/Reports/KEY011E397/result.md`, `physical-escape-confirmed-events.json`, `progress.json`.
- 복귀/보존: 별도 복귀 하네스 exact1/1 PASS·quit39707/exit0, 종료 후 정상 ‘포르쉐 바이브 최종’505행·최신F42663/107669 화면 유지. 큐91파일 동일. 원래 자막은 대기 중 수정으로5개 문구/일부 프레임 변경·ID1개 교체가 있어 바이트 동일로 선언하지 않았다. 총489개 중483개 문구/프레임,223클립·222컷·FPS는 동일하며 최신 저장본을 보존했다. `physical-input-verdict.json`, `preservation-classification.json`, `ui-restore314-selector-verdict.json`, `after-runner-exit.png`.

## DEV011P396 · 314 iPad 설치·입력 검증 완료 (2026-10-11 KST)

- 후보/main 커밋·푸시: `157c3beb529650cdec3c2f69bf585b4903a54b97`,00.03.10(314), exact clean revision으로 canonical 기기 빌드/서명/설치 PASS. Help 전체 SHA와 CoreDevice314를 읽었다. 이후 결과 문서 커밋과 설치 소스는 구분한다.
- 테스트: 새314 checkpoint exact1/1, 저장용/입력용 UI runner 각각 exact1/1 PASS·실패/누락/스킵0. 최종38개 소스 동결 해시 일치. KEY011M395의15파일 일치로 기존58개 집중 검사/32개 시뮬레이터 동작을 재사용했다.
- 실기기: 실제 첨부 영상 decoder ON·별도 한글/이모지 자막으로24개 동작 PASS. F2 수신 HID59, 상하 처음/끝·Enter 종료·중간 Shift+Enter, Shift 좌우 합치기/Enter/Undo/터치 취소 후 입력, 소프트 키보드5버튼, 자막+실제 NLE clip F15 경계 이동, 끝 글자2분할과 무음/Undo/Redo를 확인했다. 대부분의 하드웨어 키는 XCTest 합성이다.
- 실제 Esc: 대표님 답변 `Esc로 닫힙니다`, 팝업 표시→물리 began/ended(11:54:09Z)→팝업 없음과 native 전후 화면을 확인했다. F2 명칭/HID 오프셋과 합성 Esc 미전달은 하네스 한계로 분리했다.
- 보존: 설치 직후 기존 프로젝트430/큐91파일 모두 동일. UI 검증·원본 재열기 후 프로젝트428파일 동일, 파생 waveform cache2파일만 갱신·누락0. 문구/프레임/프로젝트 본체와57/78큐91파일은 그대로다. 시험 프로젝트2개에60파일 추가. 정상 앱 `포르쉐 바이브 최종`505표시행/489원본자막, F41015·11:24로 복귀했고 runner 종료 후 화면도 확인했다.
- 제외/남은 검증: 초기 GC 전환·가려진 숫자판·잘못된 fixture 경로는 성공 처리하지 않았다. 분할 팝업 끝 좌표의 영상 gesture 수신 관측은 안쪽 터치와 비교가 필요하다. iPad 회전·물리 I 및 나머지 실제 키 조합, 장시간 컷/VAD/STT 품질과 TestFlight는 이번 결과로 닫지 않는다.
- 근거: `ios/Reports/DEV011P396/result.md`, `runtime314-verdict.json`, `physical-escape314.json`, `ui-runtime314-selector-verdict.json`, `preservation-final-classification.json`, 이번314 handoff. 원본 FPS·저장 형식·기능 소스 수정은 이번 전달에서 없었다.


## KEY011M395 · 확정: Shift+좌우로 인접 자막 합치기 (2026-10-11 KST)

- 현재 계약/수정: 대표님 확인 답변으로 Shift+← 이전/Shift+→ 다음 합치기 팝업으로 정정했다. native raw와 우선순위 key command, 일반 모드가 같은 정책을 사용한다. 편집 중 Shift+상하는 자막 처음/끝까지 글자 선택으로 복원한다. 조합/초안/선택 보존, Shift 해제로 분할0, 일반 ↑·↓ 탐색, 편집 ↑·↓ 커서 이동·Enter 종료·Shift+Enter 개행을 유지한다. 도움말 영어/한국어와 계약 문서를 갱신했다.
- 최종 소스/빌드: `source-freeze-resume-r2.json`, build/test exit0, exact **58/58 PASS**, 실패/누락/스킵0, zero-execution gate PASS. `focused-resume-r2-verdict.json`. Esc raw/command 조합의 중복 취소 방지, cancelled 뒤 재시도와 기존 Esc+좌우 탐색 검사 포함. 소스 동결 해시는 화면 검증 뒤에도 일치했다.
- 최종 시뮬레이터: iPad 가로39603–39604/iPhone 세로39611, 실제 첨부 HEVC 화면 녹화 파일과 대표 통제 자막, decoder ON. 이전/다음 대상 UUID와 F0–60, 첫/마지막 이웃 없음, 확정 전3행·Enter 확정2행·Undo3행 및 원래0/30/60/87프레임 시간, 터치 취소 뒤 같은 편집/문구 입력을 확인했다. **32항목 PASS**, `horizontal-runtime-verdict.json`; exact UI selector 각1/1 PASS. 이전 상하 매핑의 r7/재개 baseline 증거는 현재 매핑과 분리한다.
- Enter/Esc 구분: 편집에서 연 팝업의 Enter 확정도 전체 경로로 확인했다. Esc 합성은 성공 receipt 뒤에도 팝업이 남고, 새 수신 단계 로그가0이다. Enter/HID40 양성 대조는 성공했다. `resume-escape-diagnosis.json`, 39603-escape.txt. 입력 전달이 해당 처리부에 도달하지 않은 상태이며, 실제 Esc 취소 또는 물리 키보드 성공으로 보고하지 않는다.
- 제외/보존: 첫 추가 UI 시도는 다른 프로젝트가 build lock을 소유해 시작하지 못했으며, 미실행39601/receipt timeout은 검증에서 제외했다. 소유자 종료와 소스 해시 일치 뒤 재시작했다. 기존 락·원본 첨부·사용자 데이터는 보존했다. 실기기 설치·조작/새 버전/TestFlight 없음. main 커밋·푸시 후 SHA/clean은 Reports의 로컬 `delivery-resume.json`에 읽어 기록한다.
- 상세 근거: `ios/Reports/KEY011M395/result.md`. 물리 Shift+좌우와 Esc 전체 입력 gate는 temp.md에 유지한다.

## KEY011A394 · F2 편집 중 위·아래 커서 및 Enter 종료 (2026-10-11 KST)

- 재현: 수정 전 UI command39401에서 F2(HID59) 후 ↓가 편집 자막을1→2로 전환했다. `baseline-r0.json`.
- 수정: UITextView 우선순위 key command/raw press가 현재 자막의 맨 처음/끝 이동을 소비한다. 전역 편집 fallback도 같은 커서를 이동하고, 일반 모드 자막·무음 이동은 유지한다. 조합 확정·공유 커서 게시, stale/focus/잠금 검사 포함. English/Korean Help 갱신.
- 빌드/집중: r1은 테스트 UIKey 생성자 오류, 원인 수정 뒤 r2 build/test exit0. exact41/41 PASS·실패/누락/스킵0, zero-execution PASS. Shift 선택/개행·Enter 초안 flush/종료·F2 계약·카탈로그·일반 탐색 포함. `focused-r2-verdict.json`, `source-freeze-r2.json`.
- 화면: iPad 가로와 iPhone 세로의 최종 runner 각1/1 PASS. ↑·↓ 반복 후 A/Z 입력 위치로 현재 자막 처음/끝을 확인했다. Shift+Enter 후 동일 자막3개 유지, Enter 후 editingSession0/focusedReg0, 이후 ↓는 index2/↑는index1. `runtime-verdict.json`, UI commands39411–39412/39423–39424. iPhone39421은 launch 전 tap 실패로 제외하고39422에서 시작했다.
- 제한/보존: 통제 fixture/decoder 비활성이므로 실물 키보드·영상 재생 증거는 아니다. 현재 iPad 설치/조작과 사용자 프로젝트·57/78큐 쓰기 없이 작업했다. main 커밋·푸시 승인을 이어 적용하며 새 버전/TestFlight는 추가하지 않는다. 실기기 gate는 temp.md에 유지한다. 근거 `ios/Reports/KEY011A394/result.md`.

## KEY011W393 · 소프트 키보드 자막 편집 위젯 (2026-10-11 KST)

- 반영: 백스페이스·커서 왼쪽·줄바꿈·커서 오른쪽·스페이스. iPad는 재생 위, iPhone 세로는 자막/기존 영상 컨트롤을 가리지 않는 영상 내부에 표시한다. 현재 자막/first responder만 수정하며 줄바꿈은 soft break, 좌우는 한 글자 단위다. 영어·한국어 접근성/Help와 localization check PASS.
- 최종 r4: build/test exit0, exact19/19 PASS·실패/누락/스킵0, zero-execution PASS. 한글/이모지/선택·20줄/잠금/이전 타깃/병합·배치·영상 터치 제외 영역을 검증했다. `ios/Reports/KEY011W393/selector-verdict-r4.json`, `source-freeze-r4.json`.
- 실제 입력: 최종 iPad/iPhone에서5버튼의 문구 변화와 편집/커서/키보드 유지, 자막3개/F0–330, 분할0을 assert했다. iPhone 영상 window gesture의 버튼 가로채기를 r3에서 발견해 실제 위젯 영역만 제외했고 r4에서는 위젯 밖 탭만 영상 재생 이벤트1회다. UI exact 각1/1·quit/종료0. `runtime-verdict.json`, `ui-selector-verdict.json`, `result.md`.
- 제한: iPad 회전 중 height0 통지로 위젯이 숨는 현상은 새 세로 진입 성공과 별개로 미완료다. 실기기 설치/검증도 남긴다. 대표님 물리 iPad·사용자 프로젝트·57/78 큐에는 쓰지 않았고, 버전/TestFlight는 추가하지 않았다.

## SPL011I392 · 자막 분할 끝 커서의 3분할 및 시간 위치 (2026-10-11 KST)

- 녹화에서 끝 글자 커서 확정 후510→512행·원문/무음/New subtitle을 확인했다. 최신 업로드 16:25 로그의 별도16:19 재현은330프레임을198/66/66으로 분배했다. 요청 프레임을 무시하는60/20/20% 분기 및 짧은 자막의 placeholder 대체를 제거하고 지정 프레임에서 원문/무음 두 구간으로 수정했다. 미리보기 빈쪽도 무음이며0.1초 최소 제한/FPS/저장 형식을 유지한다.
- 수정 전 exact5 실행·1 PASS/4 FAIL. 수정 후 simulator build/test exit0, exact42/42 PASS·실패/스킵/누락0·zero-execution PASS. 60000/1001fps F26817, 처음/중간/끝 글자, 최소 길이/불가 길이, 인접 자막 및 한 번 Undo/Redo, 동기 committed 게시와 기존 caret 분할 계약을 검증했다. 동결3파일 해시 일치.
- UI: 기존 debug entry로 production popup을 열고 실제 커서/확인/취소/Undo/Redo를 눌렀다. F150에서0–150/150–330 두 구간, 전체3→4행, placeholder0. 취소3행 유지·Undo/Redo4→3→4. RemoteControl exact1/1 PASS·정상 quit/종료0. `Reports/SPL011I392/result.md`, `runtime-verdict.json`, `ui-selector-verdict.json`.
- 제한/보존: 초기 메인 I는 경계 정렬로 관측되어 분할창 생성과 구분했다. 소프트 키보드에 가려진 초기 harness 시도는 제외하고 새 fixture의39211–39216만 채택했다. decoder/실물 외부 키보드/현재 iPad의 편집 흐름 PASS로 확대하지 않는다. 물리 iPad 설치·재실행·조작 및 사용자 프로젝트·57/78 큐 쓰기는 하지 않았다. 다음 물리 gate는 temp.md에 유지한다.

## NAV011C391 · 메인 재생 자막·클립·컷 경계 이동 (2026-10-11 KST)

- 원인/수정: 편집 모드의 인접 자막 전용 탐색을 일반 모드와 같은 프레임 경계 정책으로 연결했다. 자막 시작·끝, NLE clip edge, 검출/수동 컷, 기존 marker와 양 끝을 정렬·중복 제거한다. 컷 revision을 탐색 cache key에 포함했다. 컷이 자막 중간에 있으면 커서 재취득도 그 프레임을 유지하며 무음 이동은 자막을 생성하지 않는다.
- Simulator build/test exit0, exact29/29 PASS·실패/스킵/누락0·zero-execution gate PASS. 60000/1001fps 원래 프레임, 경계 중복, 자막 없는 컷/무음, 컷 추가·이동·삭제 cache 갱신, selection과 입력 콜백/기존 키보드 보존을 검사했다. 동결6파일 해시 일치.
- 실제 시뮬레이터 메인 버튼: 일반 모드330→450→660 및 뒤로450, 편집 모드450→330→450, 무음/끝660→900→660→450. 자막 중간450프레임에서1초 후에도 원위치·editingSession1/focusedReg1/textResponder1이며 자막 행3개 유지. RemoteControl exact1/1 PASS·정상 quit. 앱의 실제 NLE clip 경계450과 자막 경계330/660을 독립 기대값으로 확인했다.
- 제한/보존: 통제 영상·decoder 비활성 UI lane이므로 영상 재생/실물 키보드 PASS가 아니다. 검출 컷은 모델 검사, 실제 버튼은 NLE clip 경계에서 검증했다. iPad 설치/재실행/연결 및 사용자 프로젝트·57/78 큐 쓰기 없이 편집을 유지했다. 버전/TestFlight는 미실행이며 다음 실기기 gate는 temp.md에 남겼다. 근거 `ios/Reports/NAV011C391/result.md`, `selector-verdict-r1.json`, `runtime-verdict.json`, `ui-selector-verdict.json`, `source-freeze-r1.json`.

## KEY011N390 · 자막 중간 Shift+Enter 분할 오인 수정 (2026-10-11 KST)

- 사용자 관측: Shift+Enter에서 줄바꿈 대신 자막 분할창이 뜨거나 분할된다. 키 명령 밖의 UIKit 텍스트 입력은 Shift chord 표시가 없어 Shift release에서 단독 분할로 오인할 수 있다. delegate는 이 개행을 software Return의 자막 분할로 전달하며 일반 Return selector도 Shift 유지 상태를 확인하지 않았다.
- 수정: 공통 UITextView의 `insertText`와 delegate 우회 입력, Return selector가 Shift 유지 시 같은 bounded soft-break 소유자를 사용한다. 조합 중 한글을 확정하고 caret·동기 텍스트를 같은 콜백에서 게시한다. U+2028 soft break는 software Return 분할에 보내지 않는다. 편집 UI 두 파일만 변경하며 저장/FPS/프레임·컷/VAD 소유자는 유지했다.
- 회귀 근거: 수정 전 exact4 실행·1 PASS/3 FAIL/0 SKIP; 수정 후 simulator build exit0, exact50/50 PASS·실패/스킵/누락0·zero-execution gate PASS. 실제 UIKit Shift press→텍스트 시스템 개행→Shift release에서 분할 알림0, Shift 단독 negative control은1이다. 문장 처음/중간/끝, 선택 영역/이모지 UTF-16, 한글 조합·커서 동기화, 20줄·locked 제한, 기존 Enter 종료·software Return 분할도 통과했다. 동결4파일 해시 일치.
- 전달/제한: iPad의 16:27:27~16:28:36 KST 입력 로그를 읽기 전용 회수했다. 문제 조합키 이벤트는 남아 있지 않아 기기의 정확한 수신 경로와 수정 후 물리 동작은 미확인이다. 앱 설치/재실행/UI 자동화·프로젝트/57·78 큐 쓰기 없이 대표님 편집을 유지했다. 후보 버전과 TestFlight는 추가하지 않았다. 근거 `ios/Reports/KEY011N390/result.md`, `selector-verdict-r0.json`, `selector-verdict-r1.json`, `source-freeze-r1.json`; 남은 실기기 gate는 temp.md에 유지한다.

## CUT011V389 · VAD 내부 컷 검사 생략 (시뮬레이터 완료, 2026-10-11 KST)

- 요청/구현: 정밀도 +5 이하에서 완료되고 현재 시간 범위가 유효한 VAD의 시작·끝 전후1초와 음성 밖을 검사한다. +6 이상, VAD 없음/미완료/손상은 전체 검사를 유지한다. 2초 이하와 겹치는 VAD의 각 경계를 보호한다. 모델·봉인 엔진·원본 FPS/프레임·프로젝트 형식은 유지했다.
- 소유자: `VideoCutAnalysisInspectionPolicy.swift`의 순수 프레임 범위 정책, 기존 `VideoCutAnalysisWindowedRunner.swift`의 lazy 선택 구간/추가 검사, 수동 컷 연결부 및 해당 테스트·FEATURE_BOUNDARIES. 선택 구간을 이어 붙이지 않고 원래 프레임 시계로 각각 분석하며, 추가 검사도 같은 범위만 사용한다. 고정 4096 격자/256 문맥과 64배수 디코딩 시작을 유지한다.
- exact19/19 PASS·실패/스킵/누락0, simulator build exit0, 동결 6파일 해시 일치. 정책7, encoded/취소2, 기존 분할 회귀8, 연결/추가검사 계약2다. `Reports/CUT011V389/selector-verdict.json`, `source-freeze-r1.json`.
- ABBA 통제영상: 30fps/2048프레임/+5, VAD 10~57초. 원래 5컷 중 내부 1024만 의도적으로 생략하고120/330/1680/1920은 원래 프레임에 유지했다.330과 1680은 VAD 경계에서 정확히 1초인 위치다. 주 분석/진단 평균19.328749→11.533817초(40.33% 감소), 첫 게시19.328714→5.497169초(71.56% 감소), 문맥 포함 디코딩2048→1227이다. 추가 검사도 내부 미게시·330/1680 검출·샘플 수 감소 PASS지만 그 시간은 이 ABBA 수치에 포함하지 않는다. `controlled-abba.json`.
- 전달 구분: iPad는 설치 소스 e57a8c13d의 313을 유지한다. 이 변경은 그 후 시뮬레이터만 사용해 검증했고 추가 설치하지 않았다.160×96 통제 영상 수치를 iPad 4K/29:56 실영상 전체 시간으로 확대하지 않는다. 유효 VAD가 없거나 짧으면 생략 효과가 없다. 남은 실영상 전체 성능은 CUT011P388에 유지한다.

## CUT011P388 · 컷 분석 지연 수정 및 편집용 iPad 전달 (2026-10-11 KST)

- 원인 근거: 312 수동 컷 시작 직전 raw thermal0이지만 열 회복 유예로 budget background였다. 시작 직후 utility로 회복해도 실행 Task의 시작 우선순위는 고정돼 있었다. 전체 캐시 준비 전에는 첫 경계를 게시하지 않는다. 입력 Photos/NLE·실행 의도 차이의 비용은 아직 분리하지 않았으며 이전 311과 직접 회귀 비율을 계산하지 않는다. `Reports/CUT011P388/baseline-recovery-priority.json`.
- 수정: 4096프레임 초과는 기존 4096 소유/256 문맥의 순차 구간 분석으로 게시한다. 매 구간/전체 캐시 단계에서 현재 회복 유예 포함 자원 예산을 적용하고 이전 coordinator 우선순위가 worker에 기부되지 않게 한다. 취소는 token과 worker에 전달하고 worker 종료 후 성공 게시를 차단한다. 봉인 엔진·FPS/프레임·자막/저장 형식은 유지한다.
- 집중 검사 r2: exact32 실행,31 PASS/1 FAIL/0 SKIP. 실패1은 바뀐 기본 경로의 이전 기대값이며 해당 라우팅 기대만 수정했다. 우선순위 상승/하락·취소·실제 encoded 영상 경계·PTS·누락 sample 검사는 PASS다. 실제 수행 selector와 소스 해시는 `focused-r2-selectors.json`, `source-freeze-r2.json`에 있다. 수정 라우팅과 whole→bounded→bounded→whole 통제 영상 r3 exact2/2 PASS·누락/스킵0이며 최종 서로 다른 통과 selector는33개다. 동일8704프레임/+10 경계4개 모두 정확했고 첫 경계 평균91.875→50.360초, 전체 평균91.882→111.704초다. 첫 표시는 빨라졌으나 이 fixture의 전체 시간은 증가했으므로 전체 성능PASS로 표시하지 않는다. `controlled-abba-r3.json`.
- 대표님 우선순위 변경: 진행 중인 312 컷을 정상 중지·저장하고 현재 수정의 main 커밋·푸시→새 후보 설치·readback을 우선한다. 자동 후속 `ipad-312`를 PAUSED로 확인했다. 설치 후 iPad를 편집용으로 돌려드리고 성능 최적화는 시뮬레이터만 사용한다. iPad 전체 분석/자막 재생성을 새로 시작하지 않는다.
- 기존312 정상 중지/저장: 06:56:38.024Z `auto_caption_menu_stop` 취소를 확인했다. 첫 컷 없이 약112분46초 후 대표님 편집 복귀 요청으로 중지한 실행이며 완료로 판정하지 않는다. 실제 저장 버튼 명령38827 뒤 저장 표시가 해제된 정상 편집 화면을 확인했다. 명령38828로 UI runner만 종료했으며 exact RemoteControl1개 PASS다. `cut312-cancel-events.json`, `commands/saved-before-install.png`, `ui-resume-baseline312-tests.json`.
- 313 후보: 버전 소유자4곳을 함께 갱신하고 버전/문서 검사, 새 simulator build 및 `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` exact1/1 PASS·스킵/누락0을 확인했다. 컷 소스/집중 테스트6파일은 r3 동결 해시와 일치한다. 설치 소스는 `Reports/CUT011P388/candidate-313.json`에 별도로 기록한다.

- 313 전달 완료: clean main 후보 `e57a8c13de0a48e201bf1661a7fc9d4b6402b202`를 정상 푸시하고 원격 SHA를 확인했다. canonical 기기 build exit0·서명 deep/strict PASS, 설치/실행 exit0. CoreDevice와 도움말이00.03.09(313)/전체SHA를 반환했다. UI RemoteControl exact1/1 PASS 뒤 명령38830 quit로 화면 자동화를 종료했다. 현재 앱은 정상 Home이며 이후 iPad를 조작하지 않는다. 설치 전후 프로젝트430파일과 큐57/78의91파일 모두 바이트·해시 일치·누락/추가/변경0이다. `built-app313-readback.json`, `installed-source313-readback.json`, `preservation-install313-verdict.json`. iPad 성능 개선 검증은 수행하지 않았다.

## STT011Q387 · 전체 자막 음성 대조·개선 및 재생성 비교 (진행 중, 2026-10-11 KST)

- 기준 보존: 시작 main `8f5c85cc8`, 설치 앱 309/`6f7955d1f`. Documents/project 250개 파일을 회수했다. 대상 ‘포르쉐바이브_취합_5’는 Photos `AAFD2B58-194F-4671-8F28-DFBEDF1CB414/L0/001`, 60000/1001 FPS·107669프레임·223클립·490자막이며 빈 구간은 31개다. 모든 클립의 source/timeline 프레임이 일치한다. `Reports/STT011Q387/baseline.json`, `baseline-paths.json`, `initial-project-copy.json`.
- 원본 접근: Photos ‘무수정 원본 내보내기’를 앱 Documents/STT011Q387에 저장했다. 실제 전송은 network다. 전체 35.24GB 전송은 중지하고 정상 페어링 AFC READ ONLY로 MP4 메타데이터와 AAC 3592청크만 회수했다(28.92MB, 97.45초). AAC bitstream→16kHz mono PCM, 원음 길이 1796.272083초. sparse MP4는 영상 데이터가 없어 원본 영상 백업으로 사용하지 않는다. `original-audio-extraction.json`, `original-audio.m4a`, `original-16k.wav`.
- 전체 대조 완료: 490개 자막+31개 빈 구간을 531개 입력으로 분할하여 로컬 MLX Whisper large-v3-turbo와 Qwen3-ASR 0.6B가 각각 531/531 처리했다. 입력 PCM 해시가 양쪽에서 일치하며 기존 문구를 prompt로 전달하지 않았다. 같은/한쪽 지지/불일치가 179/112/199개로, 199개를 확정 오타로 취급하지 않는다. 두 모델의 75개 연속 문맥 대조도 완료했다. 원본 외부 전송·앱 모델/패키지 추가 없음. `audit-comparison.json`, `whisper-audit.jsonl`, `qwen-audit.jsonl`, `*-context.jsonl`.
- 검수 기준본: 490개 전수 검수표·41개 gap-window 판정표를 작성했다. 문구 변경 127개에는 중복 연결 2개와 음악의 자막 제작자 환각 1개 제거가 포함된다. 확인된 빈 구간 11개를 추가해 498개 기준본을 만들었다. 고유명사·주변 화자 중첩 등 불명확한 문구는 보존/표시하며, ASR 보조 편집 기준본을 사람의 완전한 정답으로 주장하지 않는다. `review-decisions.csv/json`, `gap-review.json`, `reviewed-reference.srt/json`, `reference-verdict.json`.
- planner 재현·수정: 시작 소스는 STT010M382의 planner SHA-256과 동일했다. 기존 903범위의 기본 경로에서 36.2초 owner/stable 0→1, decode 208→210, 누적 입력 1678.038→1688.388초(+10.350초, +0.617%)다. 집약 경로는 23→20회·1816.658→1805.388초다. 이전에 읽던 오디오가 새 계획에서 빠진 범위는 두 경로 모두 없다. 단일 게시/stable 소유와 3초 이하 VAD 공백을 보완하며 기본 전략·raw 정책·긴 무음·FPS는 유지한다. 원음을 새 기본 창에서 재인식하자 누락 인사말이 나왔고, 음악 대조군의 환각은 별도로 남았다. `planner-coverage-verdict.json`, `planner-audio-probe.json`.
- STT2 보완: 동일 문구가 앞뒤 문맥과 함께 반환된 경우, 신뢰도·시간·전체 secondary row 문구와 일치하는 단어 근거가 있을 때만 후보 구간 문구를 비교한다. 퍼지 일치/새 호출 없이 기존 자막 ID·문구·편집 보호를 유지한다.
- 저장 복원 실기기 재현: 309에서 새 SRT 498개를 기존 223컷에 가져와 저장한 `_6`는 timeline sidecar 498개지만 source domain 490개가 남아 재열기 시 옛 문구로 돌아왔다. 새 자막 파일 교체 시 이전 source session을 해제하도록 Import 한 곳을 수정했다. 설치 전 기존 앱의 ‘자막 닫기→가져오기’로 만든 `_7`은 저장/재열기 로그와 화면에서 498개를 유지한다. 223클립·107669프레임·60000/1001 FPS 보존, 모든 문구 순서 일치. 가져오기 자체의 기존 3초 컷 정렬로 38개 자막 시간이 조정됐으며 이를 ASR 개선으로 계산하지 않는다. `reference-save-first/`, `reference-save-closed/`, `reference-save-verdict.json`, `reference-current-automation.jsonl`.
- 집중 검사: 패키지 7/7, 앱 planner 통합 exact 26/26(r2), empty-gap exact 20/20(r3), 가져오기/복원 exact 4/4(r4) PASS·실패/스킵/누락 0. 최종 동결과 후보 checkpoint에서 가져오기 4개를 함께 확인한다. UI r2는 재열기 직후 runner signal kill로 끝났으며 앱은 498개로 재열기 완료했다. 이를 UI suite PASS나 앱 실패로 바꾸지 않는다. 정상 309로 r3 화면 확인을 이어간다.
- 이름 변경 문제: 309의 native rename은 frame sidecar에 이전 project_identity를 남겨 Photos FCPXML이 열리지 않았다. LocalAISSProjectStore는 검증된 frame snapshot을 새 identity로 격리 저장한 후 원본 세 파일을 보관하며 교체한다. 손상된 원본은 이동 전 거절하고, 부분 이름 변경/커밋 실패를 되돌린다. rename/duplicate/실패 복구 exact 11/11 PASS. Photos 가져오기→이름 변경→복제→재열기 exact 1/1 PASS이며 첫 시도는 fixture의 폴더/파일명 불일치로 nil, fixture 보정 후 통과했다. `rename-selector-verdict.json`, `import-rename-selector-verdict.json`.
- 검수본 저장 완료: `_7` 백업의 엄격한 canonical frame restore/save API로 task-owned 최종 프로젝트의 identity만 복구하고 세 파일의 iPad readback을 확인했다. 기존 309 정상 앱에서 ‘포르쉐 바이브 최종’을 열어 498자막/223클립/107669프레임을 확인하고 Save/exit 저장까지 마쳤다. 필러/아바타 상태가 없는 해당 복사본에만 쓰는 보고서 하네스이며 다른 상태는 거절한다. `reference-rebind-verdict.json`, `reference-rebind-device-receipts.json`, `reference-final-automation.jsonl`, `commands/reference-final-reopened.png`.
- 보존: 초기 250개 프로젝트 파일 중 249개 바이트/해시 동일, `_5` home-poster.json은 동일 프레임/동일 JPEG의 generated_at_ms만 갱신됐다. 57/78큐의 15/76파일은 앞선 REL011I386 보존본과 모두 동일하다. 원본 자막·컷·미디어는 수정하지 않았다. 설치 직전 `preservation-ready/`를 별도로 회수했다.
- 후보: 310의 5개 checkpoint/가져오기 검사는 통과했으나 설치 전 이름 변경 회귀가 발견돼 전달하지 않았다. 수정 source freeze 뒤 00.03.07 (311)을 확정하며 버전 검사와 checkpoint를 새로 실행한다.
- 311 사전 검사: source freeze 12개 파일 해시 일치, 버전/문서 검사 PASS, simulator build PASS 및 `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()` exact 1/1 PASS·실패/스킵/누락 0. 검수본 대비 기존 490개 자막의 정규화 문자 편집 거리 469/5463=8.585%를 비교 기준으로 고정했다. 이는 ASR 보조 편집 기준과의 차이이며 사람의 정답 대비 오류율을 뜻하지 않는다.
- 311 전달 완료: main/upstream `a15b0907e5b23c822516d763f420d8956eb20bd0` 및 clean 확인 후 canonical 기기 빌드/서명/설치/정상 실행 PASS. CoreDevice 311, 앱 도움말 전체 SHA를 읽었다. 설치 직전/직후 프로젝트 312개 파일 및 57/78 큐 15/76파일의 바이트·해시 동일. `candidate-311.json`, `built-app-311.json`, `install-311.json`, `installed-app-311.json`, `commands/311-provenance.tree`, `preservation-install-verdict.json`.
- 첫 실제 생성: 같은 Photos 원본에 Large Multilingual STT1/Large V3 Turbo STT2 전체 비교·VAD·컷 +10·자동 스냅을 선택했다. 19:45:45.950Z~20:18:59.859Z, 1993.909초에 507개 문구/85개 gap/223클립으로 완료·저장했다. VAD 942범위/215창, STT1 약 10분 6초이며 STT2와 빈 구간 복구는 thermal_gate/stt2_unavailable로 실행되지 않았다. 컷 1985.758522초, 107669프레임, 231후보→222경계; 기존 모든 source/timeline 경계와 정확히 같다. `generation-311-terminals.json`, `generation-311-run1/`, `cut-comparison.json`.
- 품질 1차 결과: 검수본 5463개 정규화 문자 대비 기존 469편집(8.585%), 첫 생성 766편집(14.022%)이다. ±3초 내 검수 문구 일치는 387/498→316/498. 인사말은 돌아왔지만 ‘윤무시’ 등 오인식이 남고 전체 문구 차이는 커졌다. 개선 PASS로 판정하지 않는다. 검수본은 기존 자막을 편집한 ASR 보조 기준이며 미확정 발화가 있어 사람 정답 대비 CER로 주장하지 않는다. baseline의 실제 모델 provenance가 없어 변경 코드만의 인식 품질 효과를 분리할 수 없다. 비교기 300개 Unicode 대조 PASS. `generation-comparison.json`, `generation-comparator-controls.json`.
- 운영 재시도: 첫 결과를 311 native UI로 ‘포르쉐 바이브 STT1 311’로 변경·복제·재열기했다. 컷을 끈 복사본에서 nominal 상태로 자막 단독 실행을 시작했으나 NLE asset의 VAD가 0.0066초에 실패해 전체 225창을 사용했다. 실제 추출 CAF를 회수해 Mac의 AVAudioFile/AVURLAsset/AVAssetReader 첫 샘플 읽기 PASS를 확인했다. iPad 실패의 구체적 OS 오류는 해당 로그가 보존하지 않아 미확정이며 읽을 수 있는 CAF만으로 해결됐다고 하지 않는다. `commands/311-sequential-caption-settings.png`, `sequential-vad-asset-probe.json`, `runtime-311.jsonl`.
- 하네스 구분: 311 첫 UI runner는 무거운 편집 화면의 accessibility tree 조회 중 signal kill됐다. 정상 앱 PID와 분석은 유지됐고 끝까지 완료됐다. 동일 후보 runner를 다시 연결해 screenshot/좌표 기반으로 저장·이름 변경·복제를 수행했다. UI runner 중단을 앱 분석 실패나 suite PASS로 처리하지 않는다.
- 두 번째 완료: 20:31:37.755Z~20:42:32.395Z, 654.640초. 289개 자막/245 gap/1클립이며 raw STT1 289개·STT2 0개도 저장됐다. STT2는 다시 thermal_gate, 빈 구간 복구는 stt2_unavailable이다. NLE/VAD 실패 경로에서 첫 30초의 언어가 en-US로 고정되어 한국어 발화를 영어로 생성했다. 현재/backup SRT를 구분하여 current 289개와 frame snapshot을 회수했다. 검수본 문자 차이 5292/5463=96.870%, 가까운 문구 일치 7/498. `generation-311-run2-presave/`, `generation-311-run2.srt`, `generation-311-run2-terminals.json`, `generation-cue-comparison.csv`.
- 언어 원인/수정: `detectionRange`가 VAD 음성 근거가 없어도 0~30초를 반환하고 runtime이 이 영어 결과를 모든 창에 전달했다. 유효 음성 범위가 없으면 nil로 전역 감지를 생략해 decoder의 기존 창별 자동 감지를 유지한다. 시스템 언어는 강제하지 않고 사용자 명시 언어·VAD 시작0/뒤쪽음성·짧은영상·잘못된범위 대조를 보존했다. simulator build PASS, exact 14/14·실패/스킵/누락0. `language-selector-verdict.json`.
- 추가 음성 관측: 원본 AAC와 311 NLE 분석 CAF의 RMS envelope를 20ms 격자로 비교하면 5분 0.30초/15분 0.90초/25분 1.50초 누적 차이가 난다. 원본 MP4 자체는 video/audio duration 1796.261133/1796.272083초, 60000/1001fps다. 프레임 변환은 정확한 유리수이며 단순 FPS 반올림 원인으로 확정하지 않았다. Photos current 표현·composition audio mapping·extraction 경로를 구분할 실제 기기 메타데이터가 더 필요하다. `sequential-audio-alignment.json`, `original-container-timing.json`. 영상 payload가 없는 sparse 파일로 영상 검수는 하지 않았다.
- 312 사전 검증: 추가 source freeze 뒤 00.03.08(312)로 확정했다. 버전/시뮬레이터 빌드와 exact checkpoint 1/1 PASS. `source-freeze-312.json`, `candidate-312-selector-verdict.json`. 311의 실제 결과를 312 품질 검증으로 재사용하지 않는다.
- UI 제한: 311 저장 동작 후 runner가 signal kill됐으며, 후속 runner는 automation mode 초기화 시간 초과였다. CoreDevice native screenshot에서 XCTest 암호 재인증 창을 직접 확인했다. passcodeRequired=false라는 일반 잠금 조회는 UI Automation 인증을 대신하지 않는다. 기존 프로젝트/큐 백업과 코드 작업은 계속하되 추가 UI 재시도는 멈췄다. `commands/native-ui-recovery.png`, `ui-postgeneration-311-summary.json`.
- 312 전달: main/upstream `77961812d88e582f7986e90289230b855e33c701`·clean을 확인하고 canonical 기기 빌드·codesign deep/strict PASS, 설치/실행 exit0. 빌드 embedded SHA와 후보 일치, CoreDevice 설치본 com.taption.studio/00.03.08/312 readback PASS. 별도 LLDB plist 조회는 process connected 상태에서 expression을 평가하지 못했으므로 설치본 SHA readback으로 사용하지 않는다. 이후 정상 앱을 다시 실행했다. `candidate-312.json`, `built-app-312.json`, `install-312.json`, `installed-app-312.json`, `normal-relaunch-312.json`.
- 312 최종 보존: 세 copy receipt가 모두 exit0인 완전 수신 뒤 비교했다. 설치 전후 프로젝트385개·큐57의15개·큐78의76개 파일 모두 바이트/해시 일치, 변경/누락/추가0. 311 준비 시점의 기존312개 프로젝트 파일도 두 실험 후 모두 그대로다. `preservation-before312-verdict.json`, `preservation-install312-verdict.json`.
- 실제 오디오의 로컬 언어 대조: 회수한 CAF를 8초 창으로 별도 자동 감지한 Mac MLX Turbo는 음악0초를en, 발화32/40/56/300/1500초를ko로 인식했다. 입력 해시·빈 prompt·출력 문구를 기록했다. 이는 312 기기 전체 생성/품질 성공을 대신하지 않는다. `window-language-probe.json`.
- 312 재개(06:05~ KST): live main/upstream `28036b3ca` 일치·clean, CoreDevice 설치본312와 정상 Home을 다시 읽었다. 동결 UI runner를 build 없이 한 번 실행했으나 06:06 XCTest 암호 인증 화면 뒤 `Timed out while enabling automation mode`로 종료(exit65)했다. xcresult의 runner 초기화 오류1/Passed0은 요청한 RemoteControl 본문 실행 성공이 아니다. 인증을 요청한 뒤 반복하지 않았고 앱 소스·설치·프로젝트/큐 쓰기는 없었다. `resume312-installed-app.json`, `commands/resume312-runner-state.png`, `ui-resume-312-summary.json`.
- 추가 구분: Mac AVAssetReader로 실제 NLE CAF 전체3,594버퍼/28,747,696샘플을 읽어 completed, 오류/불연속/잘못된 블록0을 확인했다. 원본 sparse MP4의 metadata만 AVFoundation으로 읽으면 video1796.261133/audio1796.272083초, 양쪽 track mapping 배율1이며 audio media start0.044초다. 파일이 Mac에서 읽힌다는 증거이며 iPad VAD 실패 해결·Photos current/runtime composition 동등성은 미입증이다. `sequential-vad-all-buffers.json`, `original-avfoundation-track-timing.json`.
- 컷 수 기록 정정: 두 번째311는 20:31:37.420Z `nle_timeline_reset_to_single_clip` 223→1 후 컷 분석을 끄고 진행했다. current timeline frame sidecar generation3도1클립이다. `EditorCanvasView+Popups.swift`의 Start callback 및 기존 `AutoCaptionMenuOwnerBuild38Tests`는 새 시작의 reset을 명시하므로 이번에 그 계약을 변경하지 않았다. 이전 ‘223클립 유지’ 기록을1클립으로 정정했고, 첫 생성223클립과 검수본498자막/223클립 보존은 별도 유효하다. `run2-cut-lifecycle.json`, `resume-312-evidence.json`.
- test.md 실행(06:12 KST): main/upstream `871a3f9ce` 및 소스 동결15파일 일치, 버전312 검사PASS. 기존 언어14/버전1/이름 변경11/가져오기 재실행1의 정확 selector27개 결과를 대조해 재사용했다(이번 재실행 아님). 과거 rename bundle의 전체12중1실패는 가져오기 fixture이며 별도 exact1 재실행에서 통과했다는 구분을 유지한다. 정상 Home 뒤 UI 연결은 다시 iPadOS XCTest 암호 인증에서 초기화 시간 초과(exit65); xcresult는 runner 오류1/통과0, 요청 RemoteControl 본문 미실행이다. 새 전체 생성·앱 내 SHA·재열기는 미검증이다. `testmd312-execution.json`, `ui-testmd-312-summary.json`, `ui-testmd-312-tests.json`, `commands/testmd312-ui-state.png`.
- 인증 후312 readback: 대표님 인증 완료 뒤13:41 KST UI 본문이 시작됐다. 도움말00.03.08(312)/전체SHA77961812d88e582f7986e90289230b855e33c701을 직접 읽었고 ‘포르쉐 바이브 최종’의498자막/223클립 재열기를 확인했다. 시작 전 프로젝트385파일·큐91파일은 앞선 설치 후 보존본과 바이트/해시가 동일했다. 검수본은 Home 복귀 시 exit_session 저장이 발생했으므로 이번 실행 후 파일 보존은 다시 대조한다. `installed-source-312-readback.json`, `312-reference-reopen-events.json`, `preservation-before-generation312-comparison.json`.
- 312 전체 자막: 별도 ‘포르쉐 바이브 자동 312’에서 Large STT1/Turbo STT2 전체 비교를 선택하고 자막만 실행했다. 별도VAD 단계는 껐지만 내부VAD는 실행되어0.014274초에 실패했고,225창/음성 근거 없는 언어 감지 보류 경로를 실제 확인했다. 04:50:04.095Z~05:00:00.257Z,596.162초에460문구/447gap/1클립. 한국어와34.93~37.04초 인사말이 돌아왔으나 이름은 ‘유묻’으로 오인식했다. STT2는 thermal_gate로0행, 빈 구간 복구도 stt2_unavailable이며 recognition terminal은 unavailable이다. 전체 요청 성공으로 올리지 않는다. `generation-312-terminals.json`, `generation-312-timing.json`, `generation-312-precut/`.
- 312 컷 전 품질: 검수5463문자 대비911편집(16.676%), ±3초 문구 일치301/498, 새로 보완한11빈 구간 중정확 문구2/11. 영어 오고정 실패의96.870%보다는 줄었으나 기존8.585%/첫311의14.022%보다 커서 전체 품질 개선PASS가 아니다. 기준본은ASR 보조 편집이며 독립적인 사람 정답이 아니다. `generation-comparison-precut312.json`, `generation-cue-comparison.csv`, `generation-recovered-gap-comparison.json`.
- UI runner 구분: 인증 뒤 도움말·복제·이름 변경·시작 명령은 실행됐지만13:51 runner는signal kill로 끝났다. xcresult exact RemoteControl1개는Failed이며 정상 앱은중단 없이 전체 자막을 마쳤다. 생성 완료 뒤 새 UI 세션으로 Save를 실행하고 current SRT/프레임/raw STT1·STT2를 회수했다. `ui-authenticated-312-summary.json`, `generation-312-progress-readback.json`, `commands/38820-result.json`.
- 컷 진행: 05:03:51.709Z standalone +10/auto snap ON,60000/1001fps·107669프레임·whole_cache,run92CC9BFB-E203-4EF5-81A3-28C1679A0B59로 시작했다. 시작thermal0/메모리normal. 자막 직후 열 차단은 약4분 뒤 정상화됐으나 새STT2 실행을 완료한 것은 아니다. 컷 완료·전후 자막 시간·저장/재열기·최종 보존은 진행 중이다. `generation-312-cut-events.json`, `commands/312-cut-enabled.png`.
- 남은 검증: 312 컷 완료·저장/재열기·최종 보존 비교. STT2 실제 실행/열 상태 회복 뒤 재개 정책과 NLE 음성 누적 시간 차이/VAD 실패의 추가 원인도 OPEN이다. TestFlight 범위 없음.
- 컷 지연 조사(15:15 KST): 최신 로그 06:14:46.057Z, 시작 후 4254.348초·표시 22.199%·첫 경계 0이다. 코드 진행률 매핑으로 디코딩·특징 준비 단계임을 확인했으며 기기 화면도 22%를 표시한다. 전체 준비 후 분석하는 whole_cache 구조가 첫 결과를 막고 있다. 전체 원인별 비용은 미확정이다. 이전 311 컷 1985.758522초와 입력(Photos/NLE), 실행 의도·작업 우선순위·캐시 API가 달라 직접 성능 회귀 비율로 판정하지 않는다. 특히 +10에서는 all_levels 기본 특징 계획과 단일 +10 계획이 같아 해당 이름 차이를 원인으로 단정하지 않는다. 관측 thermal 0/메모리 normal, 앱·UI 변경 없음. `Reports/STT011Q387/cut-delay-312-investigation.json`, `commands/312-cut-delay-0615.png`.

## REL011I386 · main 커밋·푸시 및 iPad 후보 전달 (2026-10-11 KST)

- 승인/범위: 대표님이 워크트리 정리·main 커밋·푸시·iPad 설치를 요청했다. 초기 dirty 경로 전체를 보존하고 버전 소유자 4곳과 전달 기록만 추가한다. 원격은 main의 configured upstream인 upstream/main이며 fetch 후 시작 HEAD와 일치했다.
- 소스 동결: CUR011S383 7개, UND011F384 누적 16개, STT011G385 누적 27개 경로의 집중 검사 당시 SHA-256이 현재 파일과 모두 같다. 통과한 exact 74/74·39/39·34/34 검사를 재사용하며 모델 실추론/실기기 상호작용으로 확대하지 않는다. `Reports/REL011I386/reused-evidence.json`.
- 후보 확정: source freeze 뒤 00.03.05 (309)를 한 번 확정했다. main `6f7955d1fe55492b5e55d336d21f3fcbfdfabfe8`를 커밋·푸시한 뒤 원격 SHA 일치와 clean을 확인하여 동일 revision을 빌드했다. 설치 소스는 이후 전달 문서 커밋과 구분한다.
- 후보 사전 검사: 새 버전 build-for-testing PASS, `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()` exact 1/1 PASS·실패/스킵/누락 0. 버전/문서/번역 검사와 diff whitespace 검사 PASS. `Reports/REL011I386/checkpoint-selector-verdict.json`. 시작 dirty 31개와 버전 소유자 5개(이전 note 삭제·새 note 생성 포함)의 합 36개 경로만 변경했다.
- 설치 전 관측: iPad14,6의 정상 앱은 00.03.04 (308). 로그에 2026-10-11 01:56:50 KST continued_analysis_completed(status=ok), 02:19:58에 포르쉐바이브_취합_5의 223클립·490자막 저장 성공이 있다. 이는 완료/저장 로그이며 원본 컷 정확도·새 후보 동작 검증으로 확장하지 않는다. `before-automation.jsonl`.

- 실기기 전달 완료: 기기 Debug 빌드 exit 0·오류 0, Swift 5/Lifetimes expanded compile 3개 및 index store 비활성화, codesign deep/strict PASS. 설치/정상 실행 후 CoreDevice의 bundle/version/build와 앱 도움말의 소스 SHA가 후보와 일치했다. `built-app-readback.json`, `device-build-verdict.json`, `installed-readback.json`.
- 실제 화면: UI runner `TaptionUITests/RemoteControlUITests/testRemoteControlSession()` exact 1/1 PASS·실패/스킵/누락 0. 도움말 309/SHA readback 후 가장 최근 포르쉐바이브_취합_5를 재열어 원본 영상·파형·자막 490개 표시를 확인했다(표시 목록 521개는 무음 포함). 107669프레임·59.94fps, 저장 위치106114프레임에서 열렸다. 사용자 프로젝트 편집·추가 STT 실행은 하지 않았다. `commands/38602-provenance.txt`, `commands/38604-project-reopened.jpg`.
- 보존 PASS: 설치 전후 Documents/project 250개 파일(383803609 bytes)과 큐57의15개/큐78의76개 파일 모두 이름·크기·SHA-256이 동일하며 누락/추가/변경 0이다. 전체 큐 복사 시 제한 시간을 초과했지만 보호 대상91개는 완전하게 수신됐고 이전308 snapshot과도 일치했다. 이후 각 큐의 설치 후 복사는 exit0로 완료했다. 동시 파일 전송 중 별도 로그/중복 큐 요청의 timeout·접속 중단은 수집 오류로 보존하며 앱 실패로 판정하지 않는다. `preservation-verdict.json`, `after-copy-receipts.json`.
- 남은 제한: 이번 UI 검증은 설치·실행·정확한 버전/소스와 재열기다. 새 F2/Enter/커서/Undo/Redo의 실물 키보드 동작, 실제 STT2 빈 구간 복구·무음 오탐·34~37초 인사말, 장시간 자원/컷 정확도는 각 기존 항목에 남긴다. TestFlight 미실행. 완료된 REL011I386만 temp.md에서 제거하고 해당 기능 항목에는 설치 결과만 추가한다.

## STT011G385 · STT2 선택 시 빈 구간 추가 인식·검증 (2026-10-11 KST)

- 요청/원인: 완료 뒤 비어 있는 무음 세그먼트만 추가 인식하고 해당 결과를 STT2로 검증하도록 요청했다. 기존 selective STT2의 missingSpeech/longGap 계획은 VAD 음성 범위를 기반으로 하므로 STT010M382의 VAD false negative는 다시 빠질 수 있다.
- 구현: 기존 STT1/STT2 완료 결과에서 원본 프레임 격자의 자막·사용자 편집 범위를 뺀 나머지만 한 차례 처리한다. decoder 입력은 최대 30초, 선택된 STT1 모델을 순차 호출한 뒤 해제하고 후보가 생긴 범위만 선택한 STT2로 검증한다. 양쪽 confidence ≥ 기존 0.64 기준 및 시간 중첩/문구 일치를 요구하며 문장부호·공백·대소문자만 무시한다. 확인되지 않은 후보는 게시하지 않는다. 기존 rows/ID/text를 덮지 않고 최종 보호 범위를 다시 확인하며, 기존 단일 언어/타이밍/게시 단계로 추가 결과를 전달한다. STT2 off/사용 불가/자원 차단·취소/실패는 기존 완료 결과를 보존한다. 새 영구 설정·저장 형식·모델/패키지는 추가하지 않았다.
- 집중 실행: frozen app source build r1/r2 PASS. exact 34/34 PASS, 실패/스킵/누락 0. 새 계획/runner/문구 18개, 기존 STT2 정책/보존 계약 12개, 최종 게시·언어 처리·동시 편집·컷 완료 회귀 4개다. 처음 선택기 생성이 extension 아래의 helper struct를 suite로 잡아 4개가 누락됐으며 실제 xcresult 목록으로 대조해 ContentViewModelTests의 4개만 추가 실행했다. 소스 probe의 변경된 helper 선언 2개와 기존 자동 교정 getter 구분자 1개를 갱신했고 1회 게시 등의 원래 검증 조건은 유지했다. `Reports/STT011G385/focused-r1-selector-verdict.json`, `focused-r2-selector-verdict.json`, `final-verdict.json`.
- 판별 사례: STT2 off decoder 0회, 30분 빈 영상의 60개 bounded window 및 마지막 프레임 도달, VAD 없이 34~37초 범위 포함, 29.97fps 경계·수동 무음 보호, primary→해제→secondary 호출 순서, 진짜 빈 decoder 출력의 secondary 0회, 고신뢰 다른 문구/시간/저신뢰 결과의 거부, 취소·실패 시 게시 결과 없음, 검증 도중 이전 구간 편집도 보호한다. 이들은 통제된 decoder 출력/정책 검사이며 음성 품질 성공을 의미하지 않는다.
- 보존/제한: 이전 CUR/UND 등 dirty Swift 16개 해시 동일, 허용 경로 밖 0, 원본/사용자 프로젝트/57·78 큐와 iPad에 쓰기·설치·재실행을 하지 않았다. 실제 모델 추론과 인사말 원음 복구·진짜 무음 오탐·iPad 메모리/발열/지연/저장 재열기는 미실행이다. 기존 STT2 지원/자원 gate와 Apple STT1의 STT2 미지원은 그대로 유지한다. STT010M382의 VAD/planner 근본 수정도 별도로 남긴다. 버전·commit/push·배포 미실행. 근거 `Reports/STT011G385/result.md`.

## UND011F384 · Undo/Redo 변경 위치로 플레이헤드 이동 (2026-10-11 KST)

- 원인: 공통 Undo/Redo는 문서와 편집 창 focusTarget만 복원하고 실제 seek를 호출하지 않았다. 기존 위치 판정은 gap·비자막 스냅샷을 제외하며 이동 전후 구간의 중간이나 삭제 자막과 관계없는 생존 행을 선택할 수 있었다.
- 수정: history entry가 optional 프레임/FPS/자막 ID를 보존한다. 순수 resolver가 복원된 변경 자막/무음·마커·클립·삭제 위치를 결정하고 source-overlay 재투영 후 공통 callback에서 실제 seek와 live playback bus를 동기 게시한다. NLE player 재구축도 같은 목표를 사용한다. 새 Undo entry나 키보드 모드 변경은 만들지 않는다. 기존 FPS/프레임/자막 내용·저장 의미를 유지하고 과거 history의 optional 필드 없는 decoding도 검사했다.
- 집중 검증: build r2 PASS. r2 34개 + 원본 자막 복원 r3 5개 = exact 39/39 PASS, 실패·스킵·누락 0. 추가/삭제·분할/병합·먼 위치 이동·반복 왕복·마커 추가/이동/메모/삭제·canvas-only Codable·빈 history·composition folding·clip/source projection·auto snap 복원을 검사했다. 현재 프레임과 silentVideoState/live bus/focusTarget이 callback 반환 직후 일치한다. 최초 test macro 컴파일 오류 2건은 수정했고, 최초 source suite 이름 오지정 5개는 결과 대조로 발견 후 해당 5개만 정확히 추가 실행했다. 중간 실패/누락 근거는 보존한다.
- 화면 검증: UI runner exact 1/1 PASS. 30초 통제 영상의 두 자막을 수정하고 다른 위치로 이동한 뒤 Undo/Redo 실제 버튼을 각각 눌렀다. 첫 자막 330→0프레임 2회, 둘째 자막 0→330프레임 2회 모두 편집 창의 선택 행·타임라인 플레이헤드/선택·텍스트 복원과 모델 target/presented frame이 일치했다. `commands/38402~38406` tree/화면 및 `runtime-verdict.json`에 보존했다. decoder 비활성 simulator이며 실제 iPad 영상 decode·물리 키보드 근거가 아니다.
- 보존/제한: 이전 CUR 소스/검사 7개 해시 동일, 이번 허용 목록 밖 경로 0, 최종 Swift 소스는 build r2 freeze와 동일하다. iPad 연결·설치·재실행·사용자 프로젝트/57·78 큐 쓰기를 하지 않았다. 과거 global-only 기록의 당시 프레임은 저장되지 않았으므로 현재 위치를 유지한다. 새 기록부터 위치를 저장하며 이전 자막/마커/클립 기록은 변경점으로 이동한다. 실기기 후보 설치/실행과 commit/push·버전 변경·배포는 남아 있다. 근거 `Reports/UND011F384/result.md`, `focused-final-verdict.json`, `simulator-r1-selector-verdict.json`, `runtime-verdict.json`.

## CUR011S383 · 자막 세그먼트 ↔ 편집 창 커서 동기화 (2026-10-11 KST)

- 실기기 원인: 01:53:53 대표님 재현 직후 입력 로그 회수. timelineBlock first responder와 active/selected/editing ID는 일치하지만 editor responder는 비어 있었다. 정적 표시부에 문자 selection consumer가 없으며, 외부 키보드는 별도 normal 배치의 상시 transcript를 사용한다. 로그에 실제 문자 offset은 없어 포커스 근거와 위치 검증을 구분한다.
- 수정: 기존 leaf store에서 전체 문장 overlay 및 상시 transcript의 편집 행으로 UTF-16 caret/선택/draft를 직접 전달한다. passive input selection 역전파를 차단하고 focus는 하나만 유지한다. 행 높이/스크롤·문서/Undo·저장 형식·FPS·컷/STT 소유자는 유지한다.
- 집중 검사: 최종 build r4 성공, exact 74개 실행/통과·실패/스킵/누락 0. callback 내 전달, 한글/이모지/개행/자동 줄바꿈, 선택/잘못된 범위/행 교체/해제, packet·scroll 불변과 기존 입력·상시 transcript 회귀를 검사했다. 최초 컴파일 shadowing 및 emoji caret 높이 assertion 실패는 원시 로그로 보존하고 수정 후 최종 전체 검사를 통과했다.
- 화면 검사: r1은 전체 문장 overlay 수정만으로 외부 키보드 화면을 고치지 못한 중간 결과다. 상시 transcript 연결 후 r2 UI exact 1/1, 상하 문자 위치·둘째 줄·동일 선택 범위·다른 자막·draft 입력·Enter 종료와 커서 제거를 실제 simulator 화면에서 확인했다. 30초 통제 fixture이며 실제 페어링 키보드/실영상 근거는 아니다. Xcode F3→HID59/F2 및 LF Return 합성 한계를 기록했다.
- 보존/제한: iPad 읽기 전용 로그만 회수하고 설치/재실행·분석 중단·사용자 프로젝트/57·78 큐 쓰기는 하지 않았다. 실제 후보 설치·외부 키보드·한글 조합은 남아 있어 temp.md에 유지한다. 버전 변경·stage/commit/push·TestFlight는 미실행. 근거 `Reports/CUR011S383/result.md`, `live-caret-verdict.json`, `focused-final-verdict.json`, `runtime-verdict.json`과 `commands/38312~38315`.

## STT010M382 · 34~37초 인사말 누락 원인 재현 (2026-10-11 KST)

- 원본/인식 대조: 같은 Photos ID의 raw STT1과 recognition-original 490개 모두 첫 문장이 37.604초의 “오늘은 포르쉐…”이고 인사말은 없다. 컷 후 SRT의 36.320초는 후속 스냅이다. job A8E2AF75/run 77245C1F의 실제 완료 로그는 large_multilingual·8초 adaptive_window·overlap_merge·208창·cached VAD 903개, STT2 thermal_gate 미실행이다.
- 누락 경로 재현: 저장 VAD의 34.217517~38.838800초 무음 구간을 포함해 프레임 보완으로 903개 범위를 복원했다. 실제 과거 SHA의 Swift planner 실행은 실제 로그와 같은 208창이며 35.467517~37.588800초(2.121283초)에 decoder 0개다. 같은 파일의 현재 aggregated 전략은 36.2초를 읽는 decoder 2개, 해당 문장을 수용하는 owner 0개다. 프레임 복원 오차 최대 1프레임과 실제 원시 subframe 기록을 구분한다.
- 원음 비교: 기존 2177 원본 검수 clip의 4.0207초 오디오를 로컬 MLX Whisper Turbo로 offline/예상 문장 prompt 없이 인식했다. “안녕하세요. 소설가 유무시입니다. 오늘은”으로 인사말 존재는 확인되지만 고유명은 틀렸고 iPad 동일 모델 검증은 아니다.
- 판정/제한: 원인 경로 재현 PASS, 수정·iPad 재인식 미실행. 앱 소스/프로젝트/대기열·진행 중 분석에 쓰지 않았다. 최신 기기 로그와 SRT 복사는 socket/20초 timeout 실패이고 저장된 동일 원본 기록을 사용했다. 관련 근거·해시·후속 소유자와 기준은 `Reports/STT010M382/result.md`, `diagnosis-verdict.json`, `planner-probe-result.json`에 남겼다.

## KEY010F381 · 외부 키보드 F2·Enter·Shift+Enter (2026-10-11 KST)

- 원인 근거: 읽기 전용으로 회수한 iPad `input.jsonl`에서 Enter 5회가 편집 유지로 끝났다. 코드에서는 연필 overlay의 하드웨어 Return을 커서 분할 훅이 먼저 소비하고 종료 콜백도 빠져 있었다. 무음 retention 필드도 키 조합을 분리하지 않았다. `Reports/KEY010F381/ipad-key-observations.json`.
- 수정: 하드웨어 Enter를 기존 typed terminal owner에 연결해 조합 글자·draft 반영 후 편집/포커스를 종료한다. overlay의 software Return 분할은 유지하고 하드웨어 경로를 분리했다. Shift+Enter는 현재 자막 개행으로 일관되게 처리하며 시스템 중복 바인딩·키패드 Enter·retention 경로를 보강했다. F2 진입 전용 정책과 저장 포맷·자막 프레임/FPS는 유지한다. 한·영 Help와 키보드 계약을 갱신했다.
- 집중 검증: simulator build r1/r3/r4 성공. r1 exact 64개 중 63 PASS·1 FAIL·스킵/누락 0. 실패는 기존 queue document lock 강제 종료를 누락한 source assertion이다. 잠금 동작을 바꾸지 않고 해당 기존 소유자만 명시해 보정했으며 변경 영향 r3 exact 4/4 PASS. 현재 canonical 64개 selector의 성공을 `focused-final-verdict.json`에 결합하고 최초 실패도 보존했다. 실제 mounted representable make/update·overlay draft flush, Shift+Enter 선택 영역 교체, 한글 조합, software Return 분할 negative control, retention 및 F2 경로를 포함한다.
- 화면 검증: UI runner r2/r5 각각 exact 1/1. 수신 HID 59/F2로 편집 진입·재진입·반복 유지를 확인했다. Shift+Enter 후 `First caption\nSecond line`, Enter 후 normal/커서·retention 0을 확인했다. 15106프레임 무음에서 Shift+Enter·Enter 후에도 Add subtitle/총 6행(3 cue+3 gap)을 유지했다. `commands/38113~38115`, `38120`, `runtime-verdict.json`.
- 검증 제한: Xcode 27 simulator가 XCUI `.F2`를 F1/HID58로 전달하고 Return/Enter 상수는 전달하지 않아 `.F3`→HID59, LF→하드웨어 Return 경로를 관측해 구분했다. 잘못 전달된 38102~38108과 앱 실행 전 키 명령으로 실패한 r4는 제품 PASS에서 제외했다. 38116 행 탭은 timeline 소유자를 유지했으므로 별도 subtitle-editor 화면 증거가 아니다. 30분 통제 영상 결과이며 실영상·실제 페어링 외부 키보드 판정은 열어 둔다.
- 보존/전달: iPad 설치·재실행·프로젝트/대기열 쓰기 없이 source/simulator만 변경했다. 마지막 iPad 로그 복사는 socket timeout으로 실패해 최신 진행률은 확인하지 못했다. 설치 전 새 버전 확정이 필요하며 TestFlight는 미실행이다. 근거 `Reports/KEY010F381/result.md`.

## SUB010A380 · 무음 + 생성 입력 경로 (2026-10-11 KST)

- 사용자 재현: 외부 무선 키보드 연결 상태에서 편집기/캔버스 무음 `+`는 생성되지 않고 연필은 `New subtitle`을 만든다. 308 정상 앱과 실제 `포르쉐바이브_취합_5`를 USB로 읽었다. 앱 설치·재실행·화면 자동화는 수행하지 않았다.
- 원인: 00:26:49~00:27:12 캔버스 `silence_gap_overlay_geometry.is_enabled=false`; 00:28:12.667 연필은 2030~2242프레임을 정상 생성했다. 시뮬레이터 실제 XCUI + 탭에서 편집기 raw touch가 UIKit에 의해 취소되는 호출 스택을 확인했다. 편집 대상을 옮기는 공통 함수가 무음에서도 생성 콜백을 호출하는 코드가 자동 생성 원인이다.
- 수정: 편집기 +는 하나의 탭 인식기로 생성하며 캔버스 +는 블록 표시/문서 잠금/제스처 잠금 조건을 유지하고 확대율 제한만 분리했다. 무음 retarget는 생성과 지연 caret 획득을 하지 않고, 연필/F2 entry 및 실제 문자 입력은 유지한다. 소스 3개/테스트 2개만 변경했다.
- 검증: 시뮬레이터 빌드와 exact 32/32 검사 통과, 실패·스킵·누락 0. 화면에서 낮은 확대율 0%의 두 +가 각각 60~18000프레임 자막 1개만 생성하고 1회 Undo로 복원됐다. +에서 드래그하면 생성하지 않고, 편집 중 플레이헤드 이동은 무음을 유지하며 문자 입력 `Typed cue`와 연필 `New subtitle`은 생성한다. 키보드 유지도 확인했다. Reports/SUB010A380/focused-r1-selector-verdict.json, runtime-verdict.json, commands/38021~38027 및 result.md 참조.
- 물리 상태/제한: 00:58:27 KST USB 읽기에서 동일 iPad 세션의 컷 분석 진행률 43.071%/running을 확인했다. 대표님이 분석 유지를 지시해 앱 설치·중지·재실행·프로젝트 전환을 하지 않았다. 기존 iPad 308에는 이 수정이 없으며 외부 키보드 실물 검증은 열려 있다. 시뮬레이터 RC의 key 명령은 문자열 입력이라 하드웨어 방향키 검증으로 사용하지 않았다.

## CUT010F378 · 사용자 지적 2177프레임 오탐 (2026-10-10 KST)

- 사용자 판정: 동일 원본의 2177프레임은 오탐이다. 기존 230개 기준에도 이 프레임이 있으므로 CUT010E377의 ‘230개 기준과 일치’는 기존 출력과의 동등성만 입증하며 컷 정답 검수 완료를 뜻하지 않는다. 정확도 검증을 다시 열었다.
- 경로 확인: 306 전체 분석 로그에서 2177/36.3196167초는 `taption_cut_analysis_kit_v1_3`, `motion_jump`, score 0.3395934로 직접 표시됐다. 추가 검사 경로에서 발견한 이전 79733 밝기 펄스와 구분한다. 앞의 2030은 `hard`이며 추가 검사도 같은 프레임을 발견했다. 원시 이벤트는 Reports/CUT010F378/boundaries-2030-2177.json이다.
- 캡처 방식: 307/d8453c9b46d3의 보존된 native host로 원본 짧은 구간을 추출했다. 기존 캡처 테스트의 79733 전용 밝기 거부 assertion은 새 2177 입력의 제품 판정으로 사용하지 않는다.
- 원본 추출/관측 완료: 241프레임 구간 8개에서 실제 컷 2030과 연속 움직임 2177·43081·55927·55930·71879·77283·84255·84258을 대조했다. 5456은 화면 안 LED 영상의 고립된 변화로 별도 CUT010S379에 남겼다. 캡처용 기존 pulse assertion 실패들은 목적이 다른 캡처 결과로 보존했다. 정상 307 앱 재설치·실행과 이전 진단 입력 복구를 완료했다.
- 소스/집중 검증: sealed motion 후보에 원본 5프레임·동일 PTS 시간축 검사를 추가하고, 요청별 판정을 진행 중 표시·복구·최종 결과가 공유한다. r1 빌드 성공, exact 11개 실행 중 10개 통과·1개 fixture 실패다. 실패 fixture는 60프레임 빈 구간을 제외한 총 프레임 수와 잘못된 조회 위치를 썼다. 앱 코드는 유지하고 fixture를 80프레임/66프레임 위치로 고친 r2의 exact 1/1이 통과해 고유 11개 모두 통과했다. tests-r1/r2.json 및 selector-verdict-r1/r2.json으로 누락·스킵 0을 확인했다. QoS/decoder 경고는 원시 xcresult에 별도 보존하며 경고 없음으로 판정하지 않는다.
- 후보/전달: 00.03.04 (308), source `d16256dec752e2dfcc27c5072c24ced358c028c6`를 main 커밋·푸시했다. 정상 device 빌드/서명/설치/실행을 각각 확인했고 Help의 버전·빌드·전체 SHA가 일치했다(명령 37882). 문서 커밋은 설치 소스와 구분한다.
- iPad 원본 검사: exact 3/3 통과, 누락/스킵 0. 2177과 같은 연속 움직임 8개를 거부하고 실제 컷 2030을 유지했다. 기존 230개 목록에 판정을 적용하면 222개이며 전체 재분석 결과라는 뜻은 아니다. 2177 원본 5프레임 검사는 0.1365초였다. `native-308-r1-selector-verdict.json`, `ipad-motion-review-verdict.json` 참조.
- 정상 앱 실제 재분석: 정밀도 +10/4096프레임 경로에서 첫 컷 2030이 198.125초에 표시됐다. 2177은 `same_scene_veto`로 거부(215.38ms)됐고 표시 이벤트가 없으며 다음 2533은 유지됐다. 초반 표시 로그의 실자막 수는 490이었다. 이 입력은 저장된 컷을 포함한 `nle_multisource_composition`이므로 이전 raw 원본 실행과 동일 입력 성능 비교로 사용하지 않는다. `ui-runtime-observation.json` 참조.
- 보존: 정상 308 실행 중 읽은 스냅샷에서 기존 사용자 프로젝트 177파일, 57/78큐 91파일의 바이트/해시가 동일하며 이전 진단 입력도 복구됐다. 사용자 후속 편집 이전 저장본 `_5`는 231클립/490실자막, 프레임/텍스트/FPS가 이전과 같았다. 진행 중 결과의 최종 저장·재열기를 입증하지는 않는다. `preservation-after308-verdict.json`, `saved-project-during-analysis.json` 참조.
- 남은 상태: UI runner r1/r2는 각각 exact 1개가 signal kill로 실패했다. 정상 앱은 살아 있고 분석은 계속됐으므로 UI 테스트 통과나 앱 크래시로 바꾸어 기록하지 않는다. 사용자 편집을 위해 추가 자동화·설치·재실행을 멈췄고 대표님은 분석 유지로 답했다. 308 전체 결과/총 시간, 취소, 최종 저장/재열기는 미완료이며 handoff 완료 표시와 `.last_tested_sha`를 갱신하지 않는다. 5456 LED 화면 변화는 CUT010S379에 남긴다. TestFlight는 범위 밖이다.

## CUT010E377 · 컷 오탐 수정·첫 결과 실험 (2026-10-10 KST)

- 최종 결과: 오탐 수정·분할 비교 실험과 승인된 자막 연결 확장을 완료했다. 306 전체 분석은 첫 컷 3분 1.4초·전체 96분 11.2초·230컷이며, 307 iPad에서 490개 자막 복원/추가/Undo/자동 스냅/저장/cold 재열기를 통과했다. 분할은 실험 상태를 유지한다. 결과와 제한은 Reports/CUT010E377/result.md 및 final-verdict.json에 모았다.
- 재현: 기존 304 iPad에서 79727~79925프레임을 연속 재생하고 79732/79733/79734프레임을 직접 이동했다. 79733의 한 프레임만 부분 조명이 밝아지고 다음 프레임은 원래 장면으로 돌아온다. Reports/CUT010E377/commands/37703·37704·37705와 UI 1/1 결과를 보존한다. 화면 crop 관측과 원본 디코더 수치는 구분한다.
- 원인/수정: 시간적으로 고립된 변화가 컷 검사를 통과하지 않아도 후속 hard-cut/recovery-seed 경로에서 승인될 수 있었다. 원래 공간 영상으로 즉시 복귀하는 단방향 밝기 펄스를 그 승인보다 먼저 배제한다. 4096프레임 분할 실험은 별도 실행 플래그이며 기본 자동 경로·봉인 엔진·FPS·저장 형식은 유지한다.
- 집중 검사: Simulator r1 정확한 selector 11/11, r2 2/2 PASS이며 실패·스킵·누락은 0이다. 밝기 펄스, 지속 컷, 서로 다른 삽입 장면, 점진 전환, 분할 이음새, 취소, 진행량·경과 시간 회귀를 검사했다. selector-verdict-r1.json과 selector-verdict-r2.json에 xcresult를 연결했다. 영상 디코더 경고는 원시 로그에 보존한다.
- 305 물리 후보: main 6ef5e0705312a5db56d6717ea6165d8c17f5be28을 clean 커밋·푸시하고 정상 서명 앱을 설치·실행했다. Help 화면은 전체 SHA, 00.03.01 (305), 봉인 엔진 1.3.4와 일치했다. candidate-305.json, artifact-305.json, installed-305-verdict.json 참조.
- 원본 오탐 판정: 실제 Photos 원본 241프레임 디코드와 4초 연속 구간으로 검증했다. 79733의 공간 변화는 0.123635, 복귀 차이는 0.010214, 단방향성은 0.963671이다. 기존 seed fallback 점수 0.219918은 기준 0.08 이상이지만 지속 장면 전환이 아니다. 새 추가 검사에서 해당 로컬 119~121프레임은 컷 0개이며 transient_illumination_veto로 거부됐다. native 테스트 PASS. real-region/recovery-region-verdict.json과 real-pulse-measurement.json 참조.
- Native 305 r1: 5개 중 4 PASS, 1 FAIL. 실제 구간·밝기 회귀·진행·버전은 통과했고 A/B는 세 번째 실행 중 시스템이 종료했다. 처음 두 번은 정답 4컷과 일치했으나 원본 사본 전송이 겹친 예비 관측이므로 최종 성능 결론에 사용하지 않는다. native-r1-verdict.json과 native-termination-system-local.log에 19:57:41 열 경고 직후 Developer testing assertion 조건 변경에 따른 종료가 남아 있다.
- 305 UI 통제: RemoteControl selector 1/1 PASS는 명령 수행 증거이며 제품 취소 PASS가 아니다. 별도 29:56/490자막 문서에서 분할 4096·정밀도 +10, 준비 775/4352프레임·경과 33초와 백그라운드→복귀 전환을 확인했다. 중지 후에도 준비량이 1936→3226으로 증가했다. 원인은 통합 실행 activeStage가 nil이면 단독 컷 작업을 취소하지 않는 연결부였다. commands/37723~37726과 control-stop-readback.jsonl 참조.
- 정지 수정 집중 검사: Simulator r4 정확한 selector 4/4 PASS이며 실패·스킵·누락은 0이다. 단독 작업 취소, 요약 초기화 시 작업 보존, 기존 VAD/파형 로딩 보존을 검사했다. r3은 테스트 헬퍼 Task 반환형 오류로 컴파일에 실패했고 명시적 Void로 수정한 뒤 r4를 통과했다.
- 306 후보: 093c25b849d7191eed8536f9b9f919c21970034d main 커밋·푸시, 정상 서명 앱 설치·실행, Help의 전체 SHA·00.03.02 (306) 직접 readback PASS. candidate-306.json, artifact-306.json, installed-306-verdict.json 참조. 이후 기록 커밋과 설치 앱 소스는 구분한다.
- 통제 A/B 306: 실행 사이 120초 냉각 후 기존→4096분할→분할→기존 순서로 네 번 완료했고 정답 2048/4096/6144/8192프레임과 모두 정확히 일치했다. 기존 첫 결과는 83.510/83.734초, 전체는 83.515/83.738초다. 분할 첫 결과는 42.175/42.263초, 전체는 92.975/93.239초다. 평균 첫 결과 49.51% 단축, 전체 11.34% 증가다. 시작·종료 열 상태는 모두 nominal이며 50ms 간격 RSS 표본 최댓값은 462.41~464.78MiB다. native-r2 정확한 selector 4/4 PASS(정지 2개·버전·A/B), 실패·스킵·누락 0. 측정 중 기기 전송·화면 조작은 없었으며 연속 peak·에너지는 미확인이다. result-ab.md와 ab-306-verdict.json 참조.
- 306 통제 문서: _4에서 단독 컷 실행 중 새 자막 491을 추가했다. 약 2.3초 백그라운드→복귀→정지 후 신규 자막과 107669프레임을 보존·저장했다. 취소와 편집 정리 로그 간격은 2ms이며 첫 후속 UI 확인에서 중지 버튼이 disabled였다. 별도 문자열 입력은 UI 값 변경이 관측되지 않아 성공으로 세지 않는다. control-306-verdict.json과 commands/37803~37806 참조.
- UI r2는 1 FAIL: 20:46:36 시스템 Thermal Warn/Developer testing assertion이 러너 3298과 앱 3305를 종료했다. 동시 Jetsam 보고는 발견되지 않았으며 20:48:51 열 경고가 None으로 복귀했다. 통제 문서에서 관측한 취소·편집 보존과 테스트 러너 실패를 구분한다. ui-r2-termination-verdict.json 참조.
- 사용자 확인: 19:57 종료 무렵 앱 종료·전환·잠금 조작이 없었고, 답변 시점에는 기기가 뜨겁거나 화면 온도 경고가 없다고 답했다. 과거 iOS 내부 열 상태 기록, 사용자 조작 여부, 현재 물리 관측을 구분하며 실제 과열을 단정하지 않는다. user-device-condition-readback.json 참조.
- 장시간 검증 절차: 냉각 후 정상 앱을 devicectl로 독립 실행하고 UI 테스트는 activate만 사용했다. 테스트 종료 후 같은 PID 3326이 유지됐으며 r3 정확한 selector 1/1 PASS다. r4 1/1 PASS로 같은 원본 107669프레임·490자막·정밀도 +10·스냅 OFF·분할 4096 전체 분석을 20:58:17.894 KST에 시작하고 UI 테스트를 종료했다. full-run.json과 attach-only-lifecycle-verdict.json 참조.
- 전체 분석 중간 관측: 첫 컷 2030프레임은 181.399초(3분 1.4초)에 표시돼 기존 4723.954초보다 96.16% 빨랐다. 앞 20480프레임의 컷 38개는 기존 기준과 일치했다. full-first-window-verdict.json과 runtime/full-013-summary.json 참조. 이는 전체 완료·최종 정확도 판정이 아니다. r5 UI 1/1 PASS로 표시된 클립과 단계·관측 프레임 수·경과 시간을 확인했다.
- 전체 분석 추가 관측: 21:45까지 회수한 로그에서 57344프레임/14구간의 88개 컷이 기존 230개 기준의 해당 범위와 같았다. 22:08 직접 기기 캡처에서는 85805프레임(23:51)까지 컷 표시가 진행됐다. 21:45 이후 로그 파일 전송은 작은 파일도 timeout이며 화면 캡처·메타데이터 조회는 가능했다. 이 당시 전체 시간·최종 정확도는 미확정이었고 아래 최종 로그 회수로 확정했다. runtime/full-032-summary.json, full-screen-1312.png 참조.
- 자막 보존 FAIL 재현: _5 검증 사본의 원본 자막 490개는 소스 도메인에 남았으나 21:35 추가 편집에서 표시 1개, 21:36 되돌리기에서 0개로 줄었다. 원본 1796.272초를 컷 분할하면서 마지막 프레임 경계 1796.277817초로 늘려 Photos 소스 키가 둘로 나뉘는 것을 Simulator r5 정확한 selector 1개에서 재현했다(빌드 0, 테스트 exit65, 실패 1/1). focused-r5.xcresult·focused-r5-tests.json·caption-identity-reproduction.json 참조. 대표님이 해당 추가·되돌리기 조작을 확인했다. 정상 조작으로 드러난 제품 결함이며 사용자 잘못으로 분류하지 않는다.
- 자막 연결 추가 승인/수정: 대표님이 자막 추가·되돌리기 조작과 수정 진행을 확인했다. NLESingleVideoTrackEngineAdapter.swift의 마지막 소스 끝값을 원본 길이로 유지했다. Simulator r6 정확한 selector 6/6 PASS, 실패·스킵·누락0이다. 실제 Photos 키로 컷3회→490개 보존→추가491→Undo490 복원, 반복 컷/직렬화·프레임/FPS·계보, 기존 트림과 Undo를 검사했다. selector-verdict-r6.json과 scope-extension-caption-approval.json 참조. 저장·재열기 연결은 아래 후속 수정 및 307 물리 결과로 검증했다.
- 306 전체 컷 분석 완료: 13:34:29.112Z에 최종230컷/적용230분할로 완료했다. 시작→완료5771.218초(96분11.2초), 기존5370.129초보다7.47% 증가이며 첫표시181.399초는96.16% 단축이다. 최종 확정 프레임 집합은 기존230개와 추가/누락/이동0,79733오탐 없음이다. 개별 window cost15~18은 전송 장애·로그순환으로 미회수지만27구간 완료요약과최종확정230이벤트를 회수했다. result-full-306.md·full-runtime-verdict.json 참조.
- 306 보존 대조 PASS: 기존 project177파일 및57/78큐의15/76파일은 바이트·SHA256 동일, 누락0이다. 앱 Preferences1파일 변화와 새 검증파일56개는 분리했다. preservation-after306-verdict.json 참조. 검증 사본_5의490원본 도메인 보존과 표시0개실패를 구분한다. 후보후속 설치 이후 보존은 다시대조한다.
- 재열기 연결 후속: 기존 포맷의 프레임 복원과 원본 밀리초 키를 좁게 연결했다. 정확 키가 우선이며 동일 Photos ID·프레임·FPS, 반 프레임 반올림 범위, 유일 후보만 허용한다. 원본 hash/schema/grid 검증과 기존 파일 키를 유지한다. Simulator r7 정확한 selector 12/12, manifest 격자 거부 보강 r8 2/2, 마지막 밀리초 경계 검사 r9 3/3 PASS다. 최종 7개 소스·테스트 해시는 source-freeze-r9.json에 고정했다.
- 307 후보 전달: `d8453c9b46d38291472c1fff886a7c467cc34a60`을 main 커밋·푸시하고 clean 상태에서 canonical Xcode 27 빌드를 완료했다. 정상 앱에는 테스트 PlugIns가 없으며 서명·내장 provenance·확장 Swift 5/Lifetimes 인수를 검증했다. iPad Help에서 00.03.03 (307)와 전체 SHA를 직접 확인했다. candidate-307.json, artifact-307.json, installed-307-verdict.json 참조.
- 307 실행 검사: iPad의 버전·Photos 키 거부 대조·저장 복원·편집/인식 범위 selector 4/4 PASS, UI RemoteControl selector 1/1 PASS다. selector-verdict-native-307-r1.json과 selector-verdict-ui-307-r1.json이 정확한 실행 목록을 검증한다. native 콘솔의 AVAudioSession main-thread 경고를 보존했으며 경고가 없었다고 주장하지 않는다.
- 307 자막 복원·편집 PASS: 실제 _5 사본에서 306이 빈 자막 1개로 저장한 231클립 문서를 열었다. 기존 raw 도메인 490개를 복원해 표시했고 추가 491개→Undo 490개를 확인했다. 저장된 문구·순서·원본 FPS·107669프레임·230개 컷이 기준과 같다. commands/37834~37840, saved307off-project-verdict.json 참조.
- 307 자동 스냅·cold 재열기 PASS: OFF의 시험 경계 2963을 ON에서 2960프레임으로 옮겼다. 총 8자막의 10경계가 바뀌고 490개 문구와 231클립은 유지됐다. 정상 앱 PID 3417을 번들 ID로 종료·재실행한 PID 3428에서 같은 프로젝트를 다시 열고 저장했다. 모든 자막·클립 프레임 의미가 ON 저장값과 같고 원본 도메인의 바이트 SHA256도 306 원본과 같다. saved307on-project-verdict.json, cold307-project-verdict.json, caption-preservation-307.json, commands/37845 참조. 최종 실행은 실험 환경 변수 없이 시작했다.
- 도구 실패 구분: 첫 cold 명령은 devicectl이 빈 환경 변수 사전을 거부해 앱 종료 전에 실패했다. 해당 인수를 빼고 성공한 cold-launch-307-r2.json만 재실행 증거로 사용한다. 마지막 UI 명령 37846의 수신은 파일 전송 중 45초 제한을 넘겼지만 UI runner 자체는 정상 종료했다. 이후 37846-recovered-result.json과 화면을 회수해 모든 명령 성공·스냅 ON을 확인했다. 마지막 UI r2 1/1로 시간 편집 창을 닫고 가위 대상을 원래 클립으로 복원했으며 정상 앱 PID 3428이 유지됐다.
- 조작 오류: 305 UI 종료 뒤 Taption 실행파일 이름만으로 PID 3005를 선택해 다른 앱 com.taption.app을 SIGTERM했다. 번들 URL 대조로 오류를 확인하고 no-activate로 해당 앱을 재실행(PID 3300)했으며 사용자에게 알렸다. 파일 삭제·재설치는 없으나 기존 메모리 내 작업 복원은 미확인이다. terminated-process-owner-verdict.json과 restore-other-taption-process.json 참조. 이후 종료 대상은 번들 ID·설치 URL·PID를 함께 대조한다.
- 최종 보존 PASS: 기존 프로젝트 177파일(377863728바이트), 57개 큐의 15파일(1316623바이트), 78개 큐의 76파일(11337139바이트)이 모두 최초 SHA256·바이트와 같고 누락은 0이다. 전체 기준 2288파일 중 Preferences 1파일과 새 검증 산출물 73개를 구분했다. 편집 설정은 의미상 원래 값으로 복원했고 자동 스냅도 최초 ON과 같다. 남은 설정 차이는 검증 사본의 최근 목록·폴더 권한 기록과 JSON 키 순서다. preservation-after307-verdict.json, preferences-final307-verdict.json, final307-project-verdict.json 참조.
- 범위와 남은 제한: 전체 29:56 분석·시간·정확도는 306, 추가 자막 연결 수정·복원/편집/스냅/재열기는 307의 증거다. 변경 없는 분석 경로를 307에서 다시 96분 실행한 것으로 표현하지 않는다. 분할 기본 적용은 보류한다. 개별 비용 로그 15~18, 연속 최고 자원/에너지, 미접근 159291프레임 원본과 실제 Whisper 비용/청취는 OPEN이며 TestFlight는 범위 밖이다. 최종 보존 대조까지 완료해 CUT010E377만 temp.md에서 제거했다.

## DEV010P372 · 303 로컬 후보·iPhone 실기기 결과 (2026-10-10 KST)

- 후보: 대표님의 ㄱㄱ와 후속 명시 답변으로 로컬 main 커밋·설치·검증을 승인받았다. 허용 경로 20개를 `44f953b72ca47d29dded54873d22d7c4ac7e8f57`에 커밋했고, clean 상태에서 canonical Xcode 27 기기 빌드·서명·전체 provenance 및 303 일치를 확인했다. 동결한 Swift/project 입력 14개의 최종 해시가 동일하다. 원격 push·업로드는 이번 범위에 포함되지 않는다.
- Native: iPhone 11 Pro/iOS 27.0.1에서 정확한 48개를 실행해 43 PASS / 5 FAIL / 0 SKIP·누락이다. 실패 5개는 Mac의 절대 소스·패키지 경로를 읽는 source-only 검사의 NSCocoaError 260·파일 없음이다. 전체 xcresult Failed를 보존하고 동작 43개의 PASS와 구분했다. Source-only 검사는 이전 Simulator PASS, 현재 test/app 소스 해시 및 버전만 바뀐 pbxproj를 대조했다. 단순 합계로 실패를 지우거나 이미 통과한 테스트를 재실행하지 않았다.
- 컷 A/B: 160×96 H264, 8,704프레임, 60000/1001fps에서 4096→8192→8192→4096 네 번 모두 2048/4096/6144/8192 컷과 정확히 일치했다. 전체 시간은 173.4/171.9/179.8/228.7초, 첫 컷은 77.9/157.6/163.9/94.6초, sampled peak RSS는 706.6/686.6/673.6/661.5MiB다. 종료 열 상태는 모두 serious였다. 기본 4096을 유지하며 실행 순서·발열·메모리 변화의 영향을 분리하지 못해 인과적 속도 개선율·에너지 절감을 주장하지 않는다. 요청한 50ms 표본 주기는 순간 최대값을 보장하지 않는다.
- 설치·보존: 테스트 플러그인이 없는 정상 303 서명 번들을 별도로 보존한 뒤 UI r2 종료 후 다시 설치했다. 앱 목록의 00.02.99/303, 프로세스 실행, 한국어 Home 화면을 확인했다. UI에서 직접 읽은 전체 SHA와 정상 설치 번들의 provenance 모두 후보와 같다. 최초 설치 전 문서 11개는 최종 바이트가 동일하고 기존 editor_interface_settings 값도 같다. 이번 UI 재시도 직전 설정·접근 기록 4개 값은 전부 동일하며 새 키도 없다. 기존 설정·외부 미디어를 삭제하지 않았다.
- UI 완료: r1은 `Timed out while enabling automation mode`로 요청 selector 실행 0/러너 초기화 실패였다. 대표님이 UI 자동화 활성·잠금 해제를 확인한 뒤 같은 후보의 기존 번들로 r2를 실행했다. 정확한 `TaptionUITests/RemoteControlUITests/testRemoteControlSession()` 1개 실행/1 PASS·실패/스킵/누락 0을 같은 xcresult에서 확인했다. 도움말→버전 상세의 00.02.99/303/전체 SHA, 완료→Home, 프로젝트 목록 열기/빈 상태/닫기→Home, 종료·재실행 후 splash가 사라진 Home을 화면과 UI 트리로 확인했다. 사용자 프로젝트·설정은 변경하지 않았다.
- UI 근거 구분: 37204는 탭 수신만 성공하고 Help가 남아 있어 메뉴 이동 성공으로 세지 않았다. 37205의 element tap·화면 사라짐 대기와 Home 관측으로 닫기를 확인했다. 37207 재실행은 host helper의 45초 응답 제한을 넘겼으나 동일 ID의 늦은 완료 응답을 회수했고 37208에서 안정된 Home을 확인했다. 명령·테스트를 재실행하지 않았다. 잘못된 selector·0실행·러너 가상 실패 케이스를 거부하는 음성 대조도 PASS다.
- 종료/제한: 요청한 설치·직접 readback·native 판정·UI 확인을 완료해 DEV010P372를 temp.md에서 제거하고 handoff/.last_tested_sha를 정확한 후보로 갱신했다. 이미 통과한 native 43개는 재실행하지 않았다. 실제 STT 추론·청취, iPad 44분 원본·대표 편집·저장/재열기·백그라운드·에너지는 OPT010C370/CUT010L369에 남긴다. 이 표시는 모든 제품 검증 또는 TestFlight 전달 완료를 뜻하지 않는다.
- 근거: Reports/DEV010P372/result.md, verdict.json, delivery-verdict.json, native-r1.xcresult, summary-r1.json, tests-r1.json, ui-r1.xcresult, ui-verdict.json, source-readback-delivery.json, preservation-verdict.json, normal-settled-screen.png 및 handoff/00.02.99-303-20261010T050933Z/. 한 프레임 오차·잘못된 구간 크기·반복 누락·시뮬레이터 오분류·0실행 대조군은 모두 거부했다.
- UI 후속 근거: Reports/DEV010P372/ui-r2.xcresult, ui-summary-r2.json, ui-tests-r2.json, ui-verdict-r2.json, result-ui-r2.md, commands/r2-version.txt·jpg와 메뉴/재실행 화면, apps-normal-ui-r2.json, normal-settled-ui-r2.png, preservation-ui-r2-verdict.json. r1 실패와 native aggregate Failed는 원시 근거에 그대로 보존했다.

## DEV010P372 · iPhone 11 Pro 연결·현재 설치 앱 및 후보 준비 (2026-10-10 KST)

- 동적 연결 확인: iPhone12,3/iOS27.0.1은 connected/paired/booted, Developer Mode Enabled, passcodeRequired=false다. 앱 목록에서00.02.98/302를 읽었고 devicectl 실행 성공과 Taption 프로세스를 확인했다. 실제 캡처는 TestFlight302 최초 실행 안내의 계속 버튼이다. 편집 화면·컷/자막 동작·설치 SHA는 미확인이다.
- 보존: 실행 전 Preferences 사본/해시를 저장했다. Documents 최상위는Avatars, Application Support는0항목, Caches는schema/dyld다. 확인한 앱 컨테이너 위치에 영상/Whisper 모델이 없으며 외부·app-group 저장소까지 없다고 일반화하지 않는다. 원본/프로젝트 삭제·변경은 하지 않았다.
- 후보 준비:00.02.99/303 버전4소유자와 실기기 구분 테스트 메타데이터를 준비했고 버전/문서/diff/allowlist 검사PASS다. 제품 소스8개는 이전 시뮬레이터 검증 해시와 동일하다. native 정확selector48개와Swift/project14개freeze를 기록했다. 당시native실행0·303설치0이었다. 후속 ㄱㄱ로 준비한후보 로컬main커밋·기기설치·검증을 승인받았으며 이번범위에 원격push/업로드는 포함하지 않는다.
- 근거: Reports/DEV010P372/preflight.md, preflight-verdict.json, candidate-review.md, candidate-source-freeze.json, selectors.txt, 기존302실행·앱목록·화면·Preferences receipts. 기존process predicate 타입 오류는 조회도구 실패이며 --search 재조회 성공과 구분했다.

## OPT010B371 · 실제 컷 구간 크기 A/B 비교 (2026-10-10 KST)

- 결과: 시뮬레이터 160×96 H.264 NTSC/8704프레임 원본을4096→8192→8192→4096 순서로 분석했다. 독립 정답 컷2048/4096/6144/8192 및 publication 프레임이 네 번 모두 일치했다. 실제 크기 A/B와 기본 fixture 회귀의 exact2/2 PASS, 실패/누락/건너뜀0이다.
- 재측정: 전체 89.84→85.07초(5.31% 단축), 첫 컷 40.33→77.93초(1.93배 지연). 후반 표본 최대 RSS 약461MiB, 첫 실행은1287MiB로 서로 달라 전체 평균을 물리 개선율로 쓰지 않았다. 기본4096은 유지한다.
- 근거: Reports/OPT010B371/result.md, metrics.json, verdict.json, focused-r1.xcresult 및 정확 selector readback. 한 프레임 오차/잘못된 effective 크기/iteration 누락/zero-execution 거부가 모두 PASS다. 11개 Swift freeze 일치, 이전 단계 이후 앱 소스 변경0이며 테스트 소유자 하나만 확장했다.
- 제한/후속: iPad unavailable. 합성 hard cut·시뮬레이터 표본은44분 원본/점진 전환/실기기 메모리·발열·에너지/STT·취소·백그라운드 검증을 닫지 않는다. 첫4096·후속8192 혼합 정책은 관측된 첫 결과 지연을 줄일 다음 후보이며 아직 미구현이다. 설치/버전/커밋/푸시/배포 미실행.

## OPT010C370 · 비용 최적화 1차 구현·검증 (2026-10-10 KST)

- 결과: 동일 모델 준비 coalescing, prewarm 중복 해시 제거(실제 인식 전 전체 검증 유지), 실제 작업별 누적 비용 계측, 컷 4096/8192 A/B 및 구간별 시간/RSS 표본 로그를 구현했다. 모델/인식 구간/컷 정밀도 기본값, sealed 엔진과 사용자 프로젝트는 보존했다.
- 취소/수명: 동일 경로의 로딩을 공유하되 경로·전체 캐시 무효화 세대를 적용했다. 한 요청 취소는 다른 요청을 유지하고 마지막 대기자 취소는 내부 준비 Task에 전파한다. 삭제/메모리 해제 뒤 늦은 완료로 캐시가 부활하지 않음을 검증했다.
- 빌드/테스트: owner-aware Xcode lock 및 Xcode 27 호환 설정으로 simulator build PASS. r1 exact 45/45, 새 테스트 MainActor 경고 정리 r2 exact 1/1, 마지막 대기자 취소 보강 r3 cache exact 7/7 PASS. 고유 46개·총 53회 실행, 실패/건너뜀/누락/예상 외 selector 0이다. 영향 없는 통과 검증은 재사용했다.
- 검증 근거: Reports/OPT010C370/final-verdict.json에 selector별 최신 xcresult를 연결했다. source-readback-final.json의 Swift 11개는 최종 freeze와 동일하며 허용 목록 밖 변경 0, 미수정 조사 소유자 9개 해시 동일이다. 문서 validator 및 git diff --check PASS. 구현/한계는 implementation.md, 실기기 비교 조건은 ab-validation.md에 기록했다.
- 남은 제한: 실제 Core ML 모델을 적재한 iPad cold/warm 비용, 44분 원본의 컷 정확도/최대 메모리·발열·백그라운드 검증은 OPEN. 5.44%는 후보 구간의 산술 작업 프레임 감소이며 속도 개선율이 아니다. 버전/설치/TestFlight/커밋/푸시는 이번 범위에서 수행하지 않았다.

## OPT010C370 · 컷 경계 분석·자막 생성 비용 사전 점검 (2026-10-10 KST)

- 범위: 대표님의 최적화 지점 확인 요청에 따라 현 컷/Whisper/오디오/발열·동시 실행 소유자와 최신302 iPad 로그를 점검했다. 앱 코드는 변경하지 않았고 CUT010L369 수정과 기존 JEV 기록을 보존했다. 보고서는 Reports/OPT010C370/review.md, 조사 입력15개 해시는 source-receipt.json이다.
- 실측: 자막 단계546.475초, 모델 준비 지표243.962초(cache miss), 기본8초/300구간·845자막. 보존된118~300의183개 고유 구간은 내부 작업246.625초 중 인식 호출241.376초(97.87%), 오디오 추출0.486초, 조립1.318초다. snapshot184회 중300번 재발행을 인식 비용에서 제외했다. 화면 반영184회 합계0.923초/p95 5.91ms이며,117/183구간에서thermal_throttle이 기록됐다.
- 해석 제한: 모델 준비 지표는 prewarm 경유면 체감 대기와 다르며 원래 준비 이벤트는 보존 구간 밖이다. 완료 로그의 RTF0.17715와 인식1.073초는 마지막 구간이지 전체가 아니다. 내부 encoding/decoding 시간은 서로 겹치므로 합산하지 않았다. 컷은302에서 사전 프레임 제한에 걸렸고 현재 수정 어댑터의 실제44분 비용은 미측정이다. peak RSS/에너지 절감률과 발열 원인은 확정하지 않았다.
- 후보/순서: 누적 비용 계측을 먼저 보완하고 모델 준비 Task 공유·같은 검증 세대의 반복 해시 축소, 긴 컷 owned4096→8192 비교부터 착수한다. 이번 원본의 문맥 포함178747→169019프레임(계산상5.44% 감소)은 속도 실측이 아니다. 자막 인식 구간 확대, 수동 컷 완료 결과 재사용/전체 특징 준비, 공동 자원 예산은 각 품질/메모리 gate를 갖춘 후속 후보로 기록했다. 기존 집계 STT 경로를 기본 활성화하지 않았다.
- 증거 검증: analyze_costs.py가 원시 로그에서183개를 재집계하고 중복 구간 추가/별도 구간 추가 대조를 통과했다. audit-metrics.json, deduplicated-window-metrics.json, stage-completion-metrics.json, cut-window-work-estimate.json을 분리 보존했다. 앱 빌드·실기기 설치·성능 A/B는 이번 조사에서 실행하지 않았다. 후속 구현·실기기 비교는 temp.md에 유지한다.

## CUT010L369 · 긴 영상 iPad 컷 분석 실패 진단 및 수정 (2026-10-10 KST)

- 현재 근거: 최신 iCloud TaptionLogs-20261010-085404.txt.gz(566521bytes/SHA07896a87696bd64bee2d6401ceabc73f24cdc3b828b0ad3732258f931ca8ae11), app00.02.98/build302/source43c3fbe638769c901fd53e93c0845af92a9302f8/iPadOS27.0.1. 동적으로 조회한 iPad14,6의 installed-apps도302다. Reports/CUT010L369에 원시 사본·출처·failure-context·fps·산술 근거·diagnosis.md를 보존했다.
- 제품 FAIL: 10/10 03:30:07 KST auto_caption_menu_stage_failed(detail=clip_analysis_resource_limited), failed_components=video_cut_analysis, combined run completed_with_failures. 같은 세션 자막845개·원본 자막 승격/저장은ok다. 영상2657.50485초/59.94005994fps/159291frames와 기본 resourcePolicy120000frames의 decoder 전 guard·오류 매핑이 일치한다. 이 fps에서 지원 상한33분22초이며 정밀도만 낮춰 해결되지 않는다.
- 진단 당시 경계: 초기 scan_failed 상세는 현재 로그 보존 구간 밖이므로 required/maximum 원문을 직접 읽었다고 주장하지 않는다. 후기 memory stage normal/thermal serious 및 제한된 MetricKit의 종료0은 별도 근거다. 진단 시점에는 새 재현·수정·빌드·설치·배포를 하지 않았고, 대응 cut 소유자/package는 로그 소스 SHA와 HEAD 사이 diff0이었다. 기존 JEV 기록은 보존했다.
- 수정: 120000프레임 초과 원본만 앱 소유 VideoCutAnalysisWindowedRunner로 전달한다. 4096프레임과 좌우256프레임 문맥을 순차 분석해 한 캐시는 최대4608프레임이며, 계획도 지연 컬렉션으로 유지한다. 64프레임 정렬·반개구간 소유권·첫 PTS 및 rational FPS 기준으로 원본 프레임을 복원하고, NTSC 저정밀 시간축의 끝 샘플 중복을 반 프레임 경계로 차단한다. 재인코딩·프로젝트 미디어 변경 없이 기존 recovery, progressive Undo/cancel/save 경로를 연결했다. 기존 짧은 원본 경로와 봉인 v1.3.3은 변경하지 않아 별도 엔진 후보가 필요하지 않다.
- 앱 검증 PASS: owner-aware lock으로 동일 Simulator/DD를 재사용한 build-for-testing 및 test-without-building 모두 exit0. focused-r5.xcresult에서 기존 runtime boundary13개와 신규9개, 정확한22 selectors/22 cases 모두 PASS·실패0/스킵0/누락0. 생성한 실제 H.264/NTSC 영상의 세 정밀도(-10/0/+10) 원본 컷 일치, 이음새·샘플 누락·시작 오프셋·분석 전/첫 결과 후 취소, 159291프레임 및 초대형 원본의 제한된 계획을 검증했다. 요청한 selector의 괄호까지 대조했고 실행0·없는 selector 음성 대조도 PASS다.
- 재현 중 발견/수정: 초기 빌드의 internal 취소 API 접근과 컬렉션 min/max 이름 충돌을 수정했다. 실제 인코딩 fixture에서 NTSC 구간 끝의 추가 프레임 디코드를 재현·수정했다. 저정밀도에서 의도적으로 생략되는 컷 및 시작 공백이 포함된 영상의 테스트 메타데이터를 원본 native 결과/실제 프레임 시간축에 맞춰 바로잡았다. 이전 실패 로그를 덮어쓰지 않고 r1~r5로 보존했다.
- 근거: Reports/CUT010L369/implementation.md, selector-verdict-r5.json, summary-r5.json, tests-r5.json, source-freeze-r5.json/source-readback-r5.json, compile-flags-r5.json 및 두 r5 xcresult. 동결 Swift 입력4개 해시가 검증 전후 동일하고 확장 driver의 Swift5/Lifetimes/disable-sandbox/bare-slash-regex 및 index store 비활성화를 확인했다.
- 문서/범위 검증 PASS: documentation 검사61 Markdown/18 links/9 skills/3 wrappers, git diff --check 및 최종 변경 경로 대조. 앱2개·신규 테스트1개·소유권 문서2개·temp.md/test.md만 변경했다. 기존 JEV 기록과 봉인 package는 보존했다.
- 남은 제한: 이번 변경은 로컬 소스와 시뮬레이터에서 검증했다. 수정 후44분 원본의 iPad 메모리·발열·백그라운드·동시 편집·저장/재열기 및 화면상 컷 품질은 OPEN이다. 새 버전·실기기 설치·TestFlight 전달·main 커밋/푸시는 이번 수정에서 하지 않았다. 해당 실기기 검증만 temp.md에 유지한다.

## JEV009R368 · TypeSafe JEV의 iPad 컷 경계 검토 (2026-10-09 KST)

- 기준/범위: main 9f8f4c3716df4081d8dd080d7893a6e8a8f936d9에서 공식 typesafe.ai/docs.typesafe.ai 문서·공식 SDK와 현재 컷 분석 소유자를 정적으로 대조했다. 앱/패키지/봉인 바이너리는 변경하지 않았다. Reports/JEV009R368/review.md 및 합성 요청 synthetic-request.json이 근거다.
- 결론: 현재 jev-1.13.0은 텍스트 전용 API 모델이며 Python SDK는 API 클라이언트다. 영상/이미지/오디오 직접 판정 및 공개 iPad 로컬 실행 경로는 확인되지 않았다. iPad→중계 서버→JEV 연결로 자막 문맥의 의미 관계를 보조 검토할 수 있으나 시각 컷의 진위·정확 프레임과 구분해야 한다. 기존 후보 보존, 별도 의미 태그, 버전 고정, stale 결과 폐기, 선택적 최소 전송과 비교 평가안을 기록했다.
- 검증 경계: 공식 입력/출력/수치 한계/confidence 정의·실행 방식과 현재 native 정밀화/exact callback 소유권 확인 완료. JEV API 호출·키 사용·SDK 설치·사용자 콘텐츠 전송·iPad 성능/정확도 테스트는 실행하지 않았다. 미검증 도입 효과를 PASS로 표시하지 않는다.
- 문서 검증: validate_documentation.py exit0(61 Markdown/18 links/9 skills/3 wrappers), git diff --check 및 합성 JSON 구문/필수 필드 점검 PASS. Xcode 빌드 대상 변경 없음. 검토 요청을 완료해 temp.md 항목을 제거했고 구현 요청은 새로 만들지 않았다.

## REL008T367 · 302 TestFlight 후보 준비 (2026-10-08 KST)

- 대표님 main 커밋/푸시·워크트리 클린·TestFlight 빌드업 승인. fresh upstream fetch에서 시작 main02dc78f30와 원격 일치를 확인했고 리팩토링10개 경로를 da15be2f9로 커밋·푸시했다. 검증 당시 Swift 입력7개 해시는 동일하므로 REF008Q366의61 selectors/87 cases 통과 근거를 재사용한다.
- ASC fresh 조회에서302 사용 이력0개 및 지정 Internal 그룹을 확인했다. 버전4소유자를00.02.98/302로 갱신하고 이전301 활성 노트를 교체했다. clean 후보 SHA, checkpoint, archive/export/upload 및 Internal 전달 증거는 이후 같은 후보 기준으로 기록한다. 실기기 설치는 이번 배포와 별도다.
- 전달 완료: clean candidate43c3fbe638769c901fd53e93c0845af92a9302f8 main 커밋·푸시, 정적 버전/문서 검사 및 exact versionMatchesCurrentReleaseCheckpoint()1/1 PASS·실패/스킵/누락0·zero gate PASS. canonical archive/export/upload exit0, archive/IPA 버전·빌드·SHA 일치, deep signature·GPU entitlement·Internal-only 검사 PASS. 동결 앱/테스트10개 입력 해시는 전후 동일하다.
- ASC buildf147f6d0-a593-4d26-87b8-11454e136181 VALID/INTERNAL_ONLY, 지정 Internal 그룹 포함·테스터1명·IN_BETA_TESTING 및 한국어/영어 안내 readback PASS. Reports/REL008T367/delivery-verdict-302.json, artifact-admission-302.json, checkpoint-verdict.json, asc-internal-readback.json이 근거다.302 실기기 설치/동작·TestFlight client 설치·ASC 브라우저 관측은 실행하지 않았다.
- 종료: 전달 요청을 완료해 temp.md에서 제거했다. 완료 문서 커밋은 binary source43c3fbe63과 별도이며 최종 main/upstream 일치 및 clean 상태는 Reports/REL008T367/final-git.json에 기록한다.

## REF008Q366 · 저장 계층 리팩토링 5개 (2026-10-08 KST)

- 요청/범위: main 02dc78f309 clean에서 대표님의 우선순위 5개 선정·실행 요청에 따라 최근 삭제/복원 회귀와 직접 연결된 저장 계층만 정리했다. 전체 저장소 리팩토링이나 신규 기능으로 표현하지 않는다.
- 구현: 삭제 대기/완료·편집 세대는 BatchCaptionProjectDeletionState, Documents 이력/외부 bookmark 경로 복원은 BatchCaptionQueueDocumentLocations, 동일 스냅샷 검증과 명시적 Resume 복원은 BatchCaptionQueueSnapshotPolicy, 스트리밍 해시/조정된 파일 교체는 BatchCaptionQueueArtifactFiles로 분리했다. BatchCaptionQueueStore actor의 IO 직렬화·preflight→pending→remove→completion 순서와 기존 Codable 키/오류를 유지했다. collection의 더 좁은 삭제 문서 검사는 확장하지 않았다. actor 파일593→446줄이다.
- 검증: owner-aware lock으로 동일 Simulator/DD 설정을 재사용했다. build-for-testing/test-without-building 모두 exit0. focused.xcresult에서 요청한 정확한61 selectors 모두 실행·통과, 실패0/스킵0/누락0이며 매개변수 포함87 cases를 확인했다. 기존 권한/원본 보호/외부 경로/부분 삭제 후 재시도/구형 JSON/출력 충돌 회귀와 신규 스냅샷 거부·전체 큐 phase 복원·pending 편집 세대 대조가 포함된다. 없는 selector 및 실행0 음성 대조도 PASS다.
- 근거: ios/Reports/REF008Q366/selector-verdict.json, summary.json, tests.json, focused.xcresult, build.xcresult, source-freeze.json, compile-flags.json. Swift5/Lifetimes/disable-sandbox/bare-slash-regex 확장 driver 명령12개를 확인했다. 빌드 중 Swift 입력7개 해시는 불변이다. 문서 검사 및 diff/허용 경로 검사 PASS.
- 완료/제한: 요청한 코드 분리·집중 검증을 완료해 temp.md에서 제거했다. 수정은 로컬 작업 트리에 있으며 commit/push/버전 변경/실기기 설치/TestFlight 업로드는 이번 요청에서 하지 않았다. 기존301 배포/실기기 증거와 구분한다.

## BIM8F4K2Q6 · 영어 기능 패널 2장 (2026-10-08 KST)

- 홈페이지 담당 채팅의 사용자 요청에 따라 실제 영어 데모 프레임020/080을 변경 없이 HTML 레이아웃에 넣었다. 흰색/딥그린/민트 구성으로 자막 생성·수정과 프레임 편집·SRT/영상/투명 오버레이/FCPXML을 소개한다. 앱 코드 변경과 독립적인 자산 작업이다.
- 산출물: ios/Reports/BIM8F4K2Q6/bokki-studio-captions-2064x2752.png 및 bokki-studio-timeline-2064x2752.png. 각각2064×2752·알파 없음; 두 *-web.jpg는768×1024. features.html과 두 demo.jpg가 편집 원본이며 render.cjs로 재생성한다. 첫 렌더는 번들 Chromium 미설치로 실패했고, 이미 설치된 Chrome의 임시 headless 세션으로 성공했다.
- 검증/출처: image-validation.json의 크기·알파 검사 및 두 완성본 시각 검사 PASS. 기존 HelpNatureBlue.bundle/provenance.json의 sourceBase608312196488e703b0bcb44882fcbe22d37d4c93/dirty Simulator 캡처와 Pexels waterfall 출처를 provenance.json에 기록했다. 영어 앱 UI와 원래 한국어 시스템 날짜를 그대로 유지했다. 원본 화면 파일은 변하지 않았다.
- 분류/제한: 실제 이전 Simulator 화면을 사용한 마케팅 합성 시안이며 현재 실기기 또는 최신301 캡처가 아니다. Pre-release interface/Planned release in 2026/Centered on iPad 표기를 포함했다. 정식 스토어 제출 시 대상 기기의 현재 후보 캡처로 교체·검토가 필요하다. 가격·속도·사용자 수·iPad 전용·공개 다운로드를 주장하지 않는다. 요청한 파일 제작은 완료해 temp.md에서 제거했다.

## REL007T365 · 301 TestFlight 후보 준비 (2026-10-07 KST)

- 대표님 main 커밋/푸시·워크트리 클린·TestFlight 빌드업 승인. 시작 main/upstream a3ba1d3db clean을 fresh fetch로 확인했고 ASC build301 조회 결과0개였다. 리뷰된 앱/테스트4개 해시는 REV007M364의6/6 통과 시점과 동일하므로 행동 테스트는 재사용한다.
- 버전4소유자를00.02.97/301로 함께 cut하고 기존300 활성 노트를301로 교체했다. 정적 version8쌍/checkpoint4literals·dependency48·engine01.26.00 및 documentation61/18links/9skills/3wrappers PASS. exact version test, archive/IPA 및 ASC 전달은 이후 같은 clean candidate 근거로 확정한다.
- 전달 완료: clean candidate4796d36adf4ae8e0206af0d5cd1dca8201907380 main commit/push 후 exact TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()1/1 PASS·실패/스킵/누락0 및 zero gate PASS. canonical archive/export/upload exit0, archive/IPA의301/version/SHA·deep signature·GPU entitlement·Internal-only PASS. IPA137740642bytes/SHA7090b18a84841ada17144809abc8a9fb384f99c582284642f58f4bab53ba4965. 동결7개 입력 해시는 전후 동일하다.
- ASC build0ede55b3-c025-4a66-9601-08080479b972 VALID/INTERNAL_ONLY, Internal 그룹 build 포함·테스터1·IN_BETA_TESTING 및 ko/en-US 안내 readback PASS. Reports/REL007T365/delivery-verdict-301.json·artifact-admission-301.json·checkpoint-verdict.json·asc-internal-readback.json이 근거다. 빌드 목록 반영 전 PROCESSING 기록도 보존했다.301 실기기 설치/실제 삭제 UI/TestFlight client 설치와 ASC 브라우저 화면은 미관측이며300 기기 근거와 구분한다.
- 종료: REL007T365 전달 기준을 충족해 temp.md에서 제거한다. 최종 문서 commit은 binary source4796d36ad와 별도이며 최종main/upstream/clean은 Reports/REL007T365/final-git.json에 남긴다.

## REV007M364 · 삭제·경로·자막 설정 다방면 리뷰 (2026-10-07 KST)

- 기준: main 1d4f7bb88 clean에서 최근 삭제·경로·자막 설정 소유자와 직접 호출부를 세 독립 읽기 전용 리뷰 및 통합 리뷰로 점검했다. 전체 저장소 감사로 표현하지 않는다. 리뷰 범위와 미확정 후보는 Reports/REV007M364/review.json에 기록했다.
- 신규 P2: 일반 로컬 프로젝트의 상위 폴더가 탐색을 거부하면 fileExists=false가 되어 파일이 남아 있어도 Home의 최근 항목을 지웠다. 실제 chmod 및 현재/수정 코드에서 추출한 저장소 삭제 함수로 before는 delete=false/purge=true, after는 Cocoa257/purge=false를 확인했다. 둘 다 권한 복구 후 원본 bytes가 남아 있고 retry 삭제가 성공했다. actual-owner-before/after.swift 및 .log가 근거다. 사용자 기기에서 이 권한 상태가 발생했다고 주장하지 않는다.
- 수정: LocalAISSProjectStore의 throwing attributes 기반 부재 판정을 삭제와 ContentViewModel의 성공/실패 후 목록 정리에 함께 적용했다. 명시적인 Cocoa no-such-file 오류만 부재로 인정한다. 실제 권한 거부/원본·SRT 보존/재시도 집중 테스트와 UI의 최근 목록 유지·복구 후 삭제 테스트를 추가했고 기존 두 UI 테스트는 비동기 삭제 완료를 기다린다.
- 검증 완료: 첫 build는 테스트의 private 작업 핸들 접근4곳 때문에 exit65/테스트0이었다. 기존 AutomationEventRecorder로 완료를 기다리도록 테스트만 수정하고 오류 객체 전체 비교 대신 타입 및 UI 로그의 도메인/코드를 확인했다. 앱 소스는 그대로 유지했다. r2 build/test exit0, 같은 xcresult의 정확한6 selectors 실행6/통과6·실패0/스킵0/누락0. 없는 selector와 실행0 음성 대조 및 zero-execution gate PASS. source-freeze-r2의4개 해시는 종료 시 동일하며 expanded Swift5/Lifetimes/disable-sandbox/bare-slash-regex 옵션을 확인했다. Reports/REV007M364/selector-verdict.json·retry-cause.json·focused-r2.xcresult 참조.
- 종료/제한: 문서 검사·허용 경로·diff 검사 PASS. 새 소스의 실기기 설치/버전 cut/TestFlight 배포는 하지 않았고 기존300 설치·배포 근거로 이번 수정을 검증했다고 표현하지 않는다. 완료된 REV007M364는 temp.md에서 제거했다. 앱2개·테스트2개 및 이 기록만 기존 main commit/push 승인으로 전달한다.

## LOG006A352 · 2026-10-06 업로드 로그 확인 완료

- 요청/범위: 대표님이 올린 최신 iCloud TaptionLogs 패키지를 읽고 버전·세션·삭제/저장·인식·background 관련 구간을 가까운 소유자와 대조했다. 앱/버전/기기/큐/Git index는 바꾸거나 재실행하지 않았다. 기록은 temp.md/test.md와 ios/Reports/LOG006A352/에만 추가했다.
- 파일/보존: iCloud~com~taption~studio/Documents/TaptionLogs/TaptionLogs-20261006-123349.txt.gz, generated_at03:33:49.836Z=12:33:49 KST, modified12:33:50이다. gzip452039바이트/SHA542428fbfd4b5dfe86819d6cb894b77a1165c6a2eb26f3d4a3342a3c9ed4e16d, decode6650177바이트/SHA28654b56110d5a49760b7a1435338af2f18802333ad25b75070c33be949407f2,8297줄이다. 원본 gzip과 이번 읽기 사본이 같으며 전체를 외부 전송하지 않았다.
- 버전/시각: header는00.02.91(295)/8e28bb0e18b9a49986949631a89d7d72f68209d4-dirty, iPadOS27.0.1/iPad/ko_KR/여유36897210402바이트다. automation7242행은 이전494C2ADD 세션7163행과 새0069A0EE 세션79행을 함께 담는다. interaction992행도 다른 과거 세션을 담는다. 새 session의12:33:39.478 app_launched에서295를 직접 확인했다. 이전 처리의 speech provenance는316b766a7c701aea8f1ad4d4f3d7b2efb36c8630(291 소스)이지만 app_launched가 잘려 이전 runtime 버전을 직접 확정할 수 없다. header295를 앞선 오류의 버전으로 확대하지 않는다.
- 관측1/정상 완료: 이전 세션의 retained automation 구간12:04:18~12:23:49에서 서로 다른 main 큐7항목(DJI0051~0057)의 SRT/MOV 저장 완료와 VideoToolbox.hardware 렌더 SHA가 기록됐다.12:17:04 continued_analysis_completed statusok/failed_components빈값이다. 파일 실물/전체57개 성공·품질/청취·실제 background 전체 성공을 대신하지 않는다.
- 관측2/추가 인식 오류:12:06:12.125/12:12:10.345/12:13:49.598/12:16:45.669에 서로 다른4개 source digest의 auto_caption_remainder가 audio_track_load에서 AVFoundationErrorDomain -11828/NSOSStatusErrorDomain -12847, source_abandoned였다. 바로 앞 본 인식은 완료했고 timeline_not_source_aligned로 직접 source 승격을 건너뛴 뒤 추가 인식이 실행됐다. 각 summary는 failed1/completed0/recognized0인데 statusok다. 현재 Scheduler395~412의 최종 상태는 cancellation만 구별해 이 불일치와 맞는다. sourceKey/실제 입력 URL·오디오 형식/제공자 접근 원인은 미측정이므로 STT006F353에 남겼다.
- 관측3/만료:12:12:55.101 inactive,12:12:57.599 expiration/application_state raw1·preserve_foreground_runtime,12:12:58.615 active였다. 이후0056/0057 저장·continuation 완료가 이어져 이 expiration을 전체 처리 중단으로 해석하지 않는다. background 진입·GPU 상세 raw가 없으므로 QUE005B337의 이전0/2 gate는 OPEN이다.
- 근거 없음의 범위: 보존된 전체 패키지의 project_browser_project_delete 이벤트0, continued_analysis_gpu_state0이며 새295 세션의 caption_queue 이벤트0이다. 새295 실행 뒤 UI 초기화·로그 패키지 요청만 있어 원래 삭제 실패3개나 새295의 실제 GPU/저장·취소·기본값 결과를 이 파일로 판정할 수 없다. 삭제/현재 로컬 FIX006C351 기기 게이트를 닫지 않았다.
- MetricKit 구분: appBuild291의10:48:05~10:51:01 CPU exception1/crash0 요약,294의10월5일~6일 metric이 포함돼 있다. stack/raw 없이 CPU root cause나295 crash/무crash를 확정하지 않는다.
- 실행 전제/정리: Mac에서 here-document 생성이 ENOSPC로 실패했다. df 여유101MiB, 공용 build lock 없음·관련 build/compiler 실행 없음과 소유 폴더를 확인한 뒤 FIX006C351의 종료된 재생성 가능 /tmp/taption-fix006c351-sim만 정리해3.5GiB를 확보했다. Reports/xcresult·소스·다른 DerivedData/캐시/Simulator/사용자 자료는 보존했다. 이는 iPad의 약36.9GB 여유 기록과 별개다. 이전 FIX006C351의 임시 DD 보존 기록은 그 시점의 상태이며 이번에 종료 정리됐다.
- 완료/근거: LOG006A352의 읽기·판독을 완료해 temp.md에서 제거하고 추가 원본 인식 오류만 STT006F353, 원래 삭제/GPU 남은 기준은 PRJ006F339/QUE005B337에 유지한다. ingestion.json, parse-index.json, event-counts.json, anomalies.json, selected-events.json, session-summary.json, analysis-verdict.json, analysis.md와 원본/해제 사본이 이번 근거다. 문서·변경 범위와 소스 보존을 최종 검사하며 새 Xcode 테스트/설치/배포는 없다.

## FIX006C351 · 리뷰 코멘트 4건 수정·Simulator 집중 검증 완료

- 요청/원인: DEL006F347은 원본 보호·권한 검사 전 삭제 완료 표시, PTH006F348은 다른 앱 Documents까지 치환, SUB006F349는 내 기본값 저장의 현재 프로젝트 변경, SUB006F350은 표시된 형식과 기본값 flag의 불일치다. 대표님의 네 Diff comments를 수정 요청으로 받아 기존 295 로컬 변경 위에 반영했다.
- 해결1/삭제: 전체 native-tree를 먼저 검사하고 optional pending intent와 완료 group/child 표시를 구분했다. preflight 거부는 표시를 남기지 않는다. 실제 remove 실패·부분 삭제에서는 saved edit/restore 필드를 보존하면서 publication·편집 사본/재분석 입력 생성을 막고 재시도 후에만 완료를 기록한다. pending group의 native import도 차단한다. 기존 두 키 삭제 JSON은 읽을 수 있으며 child 저장은 삭제에 사용한 검증된 폴더로 게시한다.
- 해결2/경로: QueueStore가 실제 현재 Documents만 private app-document-roots.json에 캡처한다. helper는 현재/기록된 own root만 복원하며 external/unknown legacy URL을 유지한다. 소유자는 기존 QueueStore이고 portable project schema는 바꾸지 않았다. 새 record가 없던 이전 설치의 UUID 소유권을 추정할 수 없다는 제한은 PTH006F348에 남겼다.
- 해결3/기본값: saveSubtitleStyleUserSettings는 기본값 파일만 저장하고 현재 subtitleStyleSettings·avatar analyze·dirty/history를 변경하지 않는다. popup footer는 현재 draftSubtitleSaveFormat을 usesSpeakerColorTags에 반영한 별도 값을 직렬화하며 draft/현재 프로젝트를 바꾸지 않는다. 명시적 Apply와 기존 직접/확인창 Save 연결은 유지했다.
- 범위/보존: 소스는 BatchCaptionQueueStore.swift, BatchCaptionCollectionStore.swift, ContentViewModel.swift의 helper 호출, ContentViewModel+Settings.swift, SubtitleStylePanelView.swift 및 대응 CollectionStoreTests/SubtitleStylePopupViewTests/ContentViewModelTests+SaveExport.swift다. FEATURE_BOUNDARIES의 기존 private 상태 소유자를 기록했다. 허용한 추가 3경로를 포함한 기존 변경 29경로·25 동결 입력을 검사했다. 이전 295의 21파일 중 이번 허용 소유자 6파일만 변경, 나머지 15파일 SHA 동일이다. 버전·번역·배포·Git index 및 사용자 기기는 변경하지 않았다.
- 검증 기준/실행: canonical Swift5/sandbox/Lifetimes/regex/indexNO와 공용 소유 lock으로 별도 iPad Pro13-inch(M5)/iOS27 Simulator에서 build-for-testing r2 exit0, test-without-building r2 exit0. xcresult에서 **정확한 logical selector 26개 실행/26통과, 매개변수 포함 34사례 통과/실패0/스킵0/누락0/예상 밖0**이다. Collection 25사례·Popup 8사례·ContentViewModel 1사례이며 parameter 4함수/12조합을 하나씩 대조했다. zero-execution gate와 존재하지 않는 selector를 추가한 negative control도 통과했다. 전체 UI event·실기기 실행을 의미하지 않는다.
- 새 회귀 근거: 그룹·자식 원본 보호 거부의 모든 관찰 파일/편집 flag 보존, 실제 POSIX0 폴더 권한 거부 뒤 표시 없음·접근 복구 후 재시도, remove 실패 전/부분 삭제의 그룹·자식 4조합·cold restore·늦은 save/receipt/project path 차단·재시도, old marker 호환, 앱 캡처 루트의 그룹/자식 경로 이동, foreign URL의 동명 로컬 사본 보존을 검증했다. 기본값 파일 저장 뒤 현재 스타일·dirty/Undo/Redo·recent 미변경과 명시적 Apply 대조, legacy 불일치 양방향/일치 값 4조합 기본값 파일 왕복을 실제 앱 소유자에서 검증했다. 기존 source-string Save 연결 검사 1개는 callback 실행 증거로 확대하지 않는다.
- 실패/측정 이력: r1은 test-only FileManager enumerator override가 iOS SDK의 non-open extension이라 테스트 빌드 exit65·실행0이었다. 테스트 임시 폴더의 실제 POSIX 권한 거부로 변경하고 해당 subclass만 제거한 뒤 r2를 실행했다. r1 앱 소스 컴파일과 r2 앱 입력은 동일하다. runner selector 읽기 구문은 r1 빌드 중 테스트 시작 전에 26개 명시 목록/개수 guard로 고쳤다. 최초 compiler 로그 추출이 swift-frontend/인접 Lifetimes를 가정한 측정 실패였고 실제 expanded SwiftDriver/swiftc의 Taption 모듈 인자로 재대조해 모든 flag/indexNO를 확인했다. 두 오류를 제품 실패나 Xcode 호환 문제로 계산하지 않는다.
- 관측/남은 범위: 기존 AVAudioSession main-thread activation runtime warning 2건을 raw summary에 보존했다. 무경고/실기기 UI PASS를 주장하지 않는다. 원래 사용자 삭제 실패 3개와 실제 권한/부분 삭제·편집 자식 재등록은 PRJ006F339, iPad My Defaults 메뉴·Save/Cancel/재실행은 SUB006M341, 실제 Files/기록 없는 이전 root는 PTH006F348에서 OPEN이다. iPad background0/2도 그대로다. 이번 수정은 새 archive/upload/install 없이 소스와 Simulator 검증만 완료했으며 이미 배포된 TestFlight 00.02.91(295)에는 포함되지 않는다.
- 근거/종료: ios/Reports/FIX006C351/의 source-freeze-r1/r2.json, preservation-audit.json, expanded-compiler-arguments.json, requested-selectors.json/txt, test-build-r1/r2.log·xcresult, focused-r2.log·xcresult·summary/tests.json·selector-audit.json을 보존했다. 완료한 FIX006C351/DEL006F347/SUB006F349/SUB006F350의 소스 항목은 temp.md에서 제거하고 위 실제/legacy 기준만 남겼다. 새 Simulator는 이미 Shutdown이었음을 readback했고 Travel Validation의 기존 Booted 상태를 보존했다. 공용 lock 해제·stage0·HEAD 동일·25 입력 SHA 일치·예상 밖 변경0을 확인했다. 이 실행의 /tmp/taption-fix006c351-sim은 재사용 가능하게 보존했다. git diff --check와 validate_documentation.py exit0(61 Markdown·18링크·9스킬·3wrapper)이며 final-verdict.json에 최종 검사 결과를 기록했다.

## REV006A346 · 295 후보 다방면 코드 리뷰 완료

- 범위/보존: main8e28bb0e18b9a49986949631a89d7d72f68209d4-dirty/00.02.91(295)의 변경21개 앱·테스트·번역 파일과 가까운 삭제/설정/진단 소유자를 검토했다. 편집은 temp.md/test.md와 이번 Reports만이다. 기존26개 변경 경로·앱 소스 해시·사용자 자료/기기·배포·Git index를 유지했다.
- 발견: DEL006F347(P1) 삭제 실패 전 완료 표시로 그룹 복원 nil/자식 편집 flag false, PTH006F348(P2) 외부 다른 앱 Application/Documents 경로도 내부로 치환, SUB006F349(P2) 내 기본값 저장→취소 뒤 현재 스타일 변경, SUB006F350(P2) 초기 editor/style 값 불일치 시 기본값 형식 양방향 뒤집힘. 4개는 temp.md의 미완료 수정 항목으로 남긴다.
- 새 근거1: 실제 삭제/복원 메서드를 원본 그대로 발췌하고 최소 DTO로 컴파일한 host harness 6사례/exit0. protected-source 그룹·자식 거부에서 관찰5파일 바이트 동일인데 복원 상태가 변했다. 실제 POSIX 읽기 권한 거부(NSCocoa257)도 파일 보존/restore nil이며 권한 복구 후 삭제 재시도는 완료했다. 정상 그룹/자식 대조는 native 제거/원본 보존, missing-manifest child는 manifest 미재생성. 외부 Application/Documents와 AppGroup 입력을 구별했다. publisher는 실패 sentinel이고 호출0이다.
- 새 근거2: 실제 설정 소유자·기본값 파일 저장소·초기 SwiftUI State·Save/Cancel callback 발췌와 값/encoder/logger scaffold를 실행했다. 표시 tags/style false→불러오기 plain 및 역방향, 기본값 저장 후 취소에서 흰색→빨간색 현재 스타일 유지, 단순 취소/일치한 형식 대조 보존을 확인했다. host compile/run 각각exit0이며 소유 lock은 해제했다. UI event/앱 target/실기기 실행이 아니다.
- 검토 판정: 추가된 GPU 진단의 MainActor/availability·기존 실행/만료 guard·새 필드의 media/text 비포함, Upload/Email 기존 callback/동의, 영어/한국어 새 키·토큰·버전4소유자·295 dirty provenance를 확인했다. 현재 큐 stop/finishExecution의 publishing 저장과 실제 iPad0/2는 추가 app/실기기 조건으로 남기며 확정 결함에 더하지 않았다.
- 검증 탐지력 보완: 기존15개 삭제 실기기와295 style selector4/4/Simulator·배포 근거를 재사용했다. 권한 단위 테스트는 ancestor 단계 거부여서 native-tree 오류 후 완료 표시를 놓친다. iPhone My Defaults Simulator verdict는 user_style flag/editorInterface 보존이며 현재 subtitleStyle Cancel과 legacy 불일치를 입증하지 않는다. dirty 판정 selector는 순수 값 검사, Save callback selector는 문자열 검사다. 기존 성공을 전체 트랜잭션 PASS로 확대하지 않는다.
- 완료/근거: 리뷰 항목은 temp.md에서 제거하고4개 수정 ID와 원래 실기기 게이트를 OPEN으로 남겼다. ios/Reports/REV006A346/review.md, host-repro-verdict.json, settings-repro-verdict.json, source-slices.json/settings-source-slices.json, 두 compile/run 로그, source-audit-before.json. 이번 리뷰는 원래 사용자3개 프로젝트와 iPad background 원인을 확정하거나 수정한 근거가 아니다.
- 최종 검사: git diff --check/validate_documentation.py exit0(61 Markdown·18링크·9스킬·3wrapper). final-review-verdict.json에서295 동결21개와 모든 발췌 원본 SHA 일치, 기존 변경26경로·예상 밖0·stage0·HEAD 동일을 확인했다. 새로운 앱 target/실기기 실행0이며 리뷰 보고서를 앱 패널에 열도록 요청했다.

## RFC005P325 · 큐 패키지화·비용과 교정 초안 리뷰

- 시작: clean main744946009/upstream 대비9 ahead. 범위는 큐 진행 집계/이름 예약·교정 초안 전달과 관련 API·검사·현재 문서다. 타 세션·.kiro·원본/기존 출력은 수정하지 않는다.
- 리팩토링: CoreEngine의 순수 진행 요약을 앱 래퍼로 캐시하고 FileSupportKit의 쌍 이름 정책에 기존 SRT/MOV 어댑터를 연결했다. 큐/프로젝트 형식·원본 FPS/프레임·proof 해시는 그대로다. 공개 소스 계약은01.26.00/01.01.00이며 기존 동결 SDK를 새로 배포한 것은 아니다.
- 리뷰 수정: 교정노트의 재적용은 저장 전 draft를 값으로 캡처해 기존 revision-gated applier에 전달한다. 미저장 규칙 파일은 그대로이며 단일 Undo·부모 취소/저장·비활성/삭제 규칙을 검사한다. 스페셜 단축키는 override nil로 기존 저장 규칙을 사용한다.
- 정확한 실제 iPad 검사: `focused-r3.xcresult` total49/pass49/fail0/skip0. 요청한49 logical selector가 모두 있고 completedCleanupDuringSuspendedRunnerKeepsIDsProgressAndResults(fails:)의 false/true가 둘 다 통과했다. 최초 목록 생성이 cleanup/wait/release helper를 포함한52개였음을 측정 오류로 보존하고 테스트 선언49개와 대조했다. zero gate·동결20개 소스 해시 일치. 이 값은 제품 큐/손/청취 완료가 아니다.
- 빌드 이력: r1은 패키지 typealias의 Swift member-import visibility 오류8개, r2는 기존 스페셜 단축키의 두 번째 인수 누락으로 테스트 실행0. UI에 import를 추가하지 않고 앱 래퍼와 optional override로 수정한 r3 build/test 성공. 실패 xcresult를 보존한다. 실제 콘솔의 AVAudioSession main-thread hang-risk 경고는 남으며 summary runtimeWarnings[]를 경고 부재 증거로 쓰지 않는다.
- Mac: 새 진행7/7·쌍 이름4/4·공개 API1/1. 독립된 이전 계산 checksum과 변경 입력 negative control을 대조했다. Release 최적화/축약 DTO의 한 번 집계+8/9회 progress/ETA 읽기, 입력20/43/1000개 각각24표본×3회에서 p95 계산 비용은 약98~99% 감소했다. 매 반복 인수를 바꿔 호출 hoisting을 막은 r2를 채택한다. 실제 앱 전체 속도·메모리·240/120Hz PASS로 확대하지 않는다.
- 문서/정적:18개 docs 재고·현재 계약/참조를 감사하고 소유자3개·API 계약·temp/test를 갱신했다. 오래된275의 ‘현재’ 문구와282에서 이미 입증한 교정 적용/Undo OPEN을 정리했다. 문서61/링크18/스킬9/래퍼3 PASS, TEMP trace0, diff check PASS. 비용 범위는 앱/빌드/검사이며 전역 Codex 설정·캐시를 변경하지 않았다.
- 당시 전달 준비: App Store Connect 최신275 VALID/Internal1개를 fresh API로 확인하고284 후보를 동결 직후 지정했다. main API protected=false, effective rules403, checks0/status contexts0(aggregate pending)다. CI PASS로 주장하지 않는다. 이후 커밋/푸시·후보 checkpoint·archive/export 근거는 아래에 기록했다.
- 근거: `ios/Reports/RFC005P325/`의 review-verdict, focused-r3-verdict/zero-gate, package 로그, queue-summary-benchmark-r2, document-audit와 source-freeze-r4. 기존 실기기·자료·청취 OPEN은 보존한다.
- 후보/푸시 완료: clean 앱 소스 `87d8c2492da2cd13423ccd6a6f9574a1343b0c46`, **00.02.80 (284)**. main 정상 푸시·원격 exact SHA 일치·워크트리 clean이며 기존 로컬9커밋도 함께 반영했다. protected=false/effective rules403·새 SHA checks0/status contexts0을 확인했다. 정확한 `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` **1실행/1통과/0실패/0스킵**은 checkpoint.xcresult의 selector와 대조했다. 이 테스트 호스트 설치는 별도 개발 전달·TestFlight 설치를 뜻하지 않는다.
- 아카이브/IPA 완료: canonical script·공용 소유 lock에서 archive608초/exit0, export exit0. 실제 archive/IPA의 com.taption.studio·00.02.80/284·내장 전체SHA87d8c2492da2cd13423ccd6a6f9574a1343b0c46·deep strict 서명을 검증했다. IPA137517637 bytes/SHA256 b901cbef4d6375ae86a0393c6b061e4153ecda65b311ab09be5bcf1b03dfd78f. 새 scratch는 archive-paths.json에 있으며 사전 삭제하지 않았다. manifest의 Swift5/sandbox/Lifetimes/regex 설정은 대조했고, 라이브 compiler probe는 락 해제 뒤라 미실행 전제로 기록했다. quiet SwiftCompile ‘exit0/no further output’ 진단은 실제 빌드 실패와 구분한다.
- Internal 전달 승인/재확인: 대표님이 ‘ㄱㄱ 인터닐먼저’로284의 Internal 검증용 업로드를 승인했다. 기존 IPA의 strict 서명·버전·전체 SHA·해시가 일치하고 fresh ASC 중복0건을 확인했다. upload-preflight.json/internal-authorization.json에 근거를 보존한다. 원본/손/청취 OPEN과 App Store 제출 범위는 그대로다.
- 실제 업로드/처리: canonical upload_testflight.sh exit0,137517637 bytes 전송 성공. ASC build ID`0b7c74c3-fec8-4320-ae3d-7385415455e7`의00.02.80/284·VALID·INTERNAL_ONLY·미만료를 fresh API로 확인했다. Internal에는 이미 자동 포함되어 수동 중복 추가를 하지 않았다. 그룹 포함/테스터1명·영어와 직접 작성한 한국어 안내의 저장 후 readback PASS다. 근거 upload-284.log/upload-exit.json/asc-284-valid.json/asc-group-attachment.json/asc-internal-readback.json/asc-beta-notes-readback.json.
- 당시 별도 게이트: Chrome 로그인 만료로284의 그룹·테스터 실제 화면과 iPad TestFlight 설치/실행/출처/전체 SHA를 확인하지 못했다. 최신 승인 후보291에서 실제 화면·클라이언트 설치·전체 SHA를 확인해 이 전달 목표를 대체 완료했다(아래 REL006D338). Internal 그룹 화면에는284도 포함돼 있으나 실제284 설치는 NOT_RUN으로 보존하며291 설치를284 실행 근거로 계산하지 않는다. 촬영 원본·손/청취·기타 제품 OPEN은 유지한다.

## QUE005C324 · 취소 즉시 대기열 메뉴 숨김

- 원인/수정: 기존 stop은 실행 상태만 변경하고 패널/자동자막 모드는 hasItems를 사용해 메뉴가 남고 모두 시작이 큐로 다시 라우팅됐다. 큐 코디네이터가 일시적인 패널 닫힘을 소유하고 stop 콜백 안에서 숨김·실행 무효화를 게시한다. iPad/iPhone 표시 및 메인 자동자막 어댑터는 같은 isPanelVisible을 사용한다. 취소 후 도착하는 그룹 열기 결과는 메뉴를 다시 표시하지 않는다.
- 실행: r1 빌드 성공, 정확한 집중6개 중5통과/1실패/0스킵. 재열기 테스트의 폴더 경로를 collection.json으로 고친 전제 오류이며 원본 xcresult 보존. r2 빌드 성공, 정확한7개 selector 모두 실행/통과·실패0/스킵0·zero gate 통과. 대기/일시정지/중지/완료·반복 취소의 동기 숨김, 실제 Task 취소·늦은 체크포인트/완료 거절, 완료 결과 보존·수동 재개·그룹 재열기·열기 도중 취소를 검사했다.
- 근거: `ios/Reports/QUE005C324/r2/selector-verdict.json`와 focused.xcresult. 이는 실제 iPad에서 실행한 단위 검사이며 제품 화면 조작과 구분한다. 새 개발 후보 설치/실제 화면·버전/SHA readback은 별도 게이트다.
- 전달: 깨끗한 main 후보42bb1f9126f191c58b1b5afc24a6be12f8b182e0/00.02.79(283)의 canonical Xcode27 빌드·strict 서명·설치/실행·registry 및 실제 Help 전체SHA readback PASS. 두 별도 UI 명령 호스트는 정확한 RemoteControlUITests/testRemoteControlSession() 각각1실행/1통과/0실패/0스킵이다. 명령 호스트 성공과 제품 관찰을 구분한다.
- 실제 화면: 기존 중지23개 큐에서 활성 취소→panel 부재, QA 완료1/1 그룹 재열기→panel 복귀→활성 취소→panel 부재를 관찰했다. 원래 편집 영상/파형/자막은 남는다. 마지막에는 원래0074 화면과 취소된 패널 상태로 마무리했다. screenshots/AX 명령은 physical/에 보존한다. 실인식 중 엔진 정리/자원 만료·iPhone18 변경 UI는 미입증이며 부모 QUE004C309/ALL005E320에 OPEN이다.
- 보존: 기존 큐23/보관20은 첫 취소 후 및 복원/재실행/마지막 취소 후 모두 SHA9ad9167e0aef3fb083e7e71f1890af19a1540b73c4ed2d62e6faaa17e25afd69로 바이트가 같다. 검증 그룹 열기로 바뀐 current marker와 prefs는 종료 후 원래 값으로 복원했다. 최종 marker는 바이트 동일이고 prefs의 기존 레코드/내용/북마크는 같으며 첫 recent/group id·lastOpenedAt와 source-access lastGrantedAt만 실행 시 갱신돼 전체 prefs 바이트 동일로 주장하지 않는다. after/preference-delta.json에 정확한5개 필드가 있다.
- 결론: 요청한 즉시 메뉴 닫기 항목만 temp에서 제거했다. 전체 취소/저장/복구·휴대폰·배포 게이트는 닫지 않는다. `ios/Reports/QUE005C324/delivery-verdict.json`, `handoff/00.02.79-283-20261004T191336Z/summary.md`. TestFlight/푸시는 미실행이다.

## PRJ004U318 · 프로젝트 열기·가져오기 통합

- 280 전달:클린 main `f9586171a277d717c547b6b089b49b9ffc464c09`을00.02.76(280)으로 정상 커밋·푸시하고 canonical Xcode27 Debug 빌드/서명·패키징 버전/전체 SHA를 대조했다. Swift5·disable-sandbox·Lifetimes·bare-slash-regex·indexNO를 실제 확장 swiftc 인자에서 확인했다. Lifetimes는 -Xfrontend 사이에 있으므로 첫 단순 문자열 측정 실패는 인자 판독을 바로잡았으며 빌드 실패/재빌드는 없었다.
- 실행:정확한 `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 실행1/통과1/실패0/스킵0, `TaptionUITests/RemoteControlUITests/testRemoteControlSession()` r1/r2 각각1/1/0/0·zero gate·selector 일치다. r1의 UI 호스트 PASS를 전달 파일 성공으로 해석하지 않는다. 재사용 러너 메타데이터 CFBundleVersion1과 실제280 앱 source SHA를 구분한다. 실제 명령27개 묶음/106개 operation은 전부 응답이 있으며 없는 메뉴/닫힌 창 조회는 의도한 부재 검사다.
- 실화면:iPad Pro12.9(6th)/iPadOS27.0.1의 실제00.02.76/280/전체 SHA를 확인했다. 별도 가져오기 행이 없고 프로젝트 열기1개, 그룹/개별 목록·한국어 Taption/Final Cut Pro(FCPXML)/LumaFusion 안내·공통 파일/폴더 명령이 보인다. 기존 QA 프로젝트 선택 후 영상/저장된 한국어 자막이 열리고, Files picker 취소 후 편집 화면으로 돌아온다. 시스템 picker의 접근성 자식이 부족한 구간은 실제 스크린샷에서 읽은 좌표로 XCUITest를 실행했다. 폴더/전달 파일 선택도 화면으로 기록했다.
- 가져오기:실제278 QA0075 native snapshot으로 검증 폴더와 독립 인코딩 전달 파일을 준비했다. 폴더는 인식 원문6개와 영상을 열었다. 최초 전달 파일은 Python gzip의 XFL02 헤더가 앱 전용 deterministic XFL00과 달라 실제 오류를 냈다. 기기의 실패 파일도 같은 해시였다. 실패 파일/화면/xcresult를 보존하고 앱 소스 변경 없이 같은 decoded payload·정상 헤더의 별도 runtime 파일로 r2를 실행해 성공했다. 실제 가져온 managed project/project_1 각각 manifest7/7 크기·SHA, SRT와 recognition-original 자산 바이트가 fixture와 일치한다. 이 결과는 일반 gzip/외부 편집기 전체 호환성 검증이 아니다.
- 보존:기존23/보관20 stopped 큐는 시작하지 않았다. QA 저장 프로젝트 열기로 current marker가 기존 QA job D3DA1CB4로 바뀐 것을 먼저 보존하고 앱 정지/호스트 종료 뒤 원래9575DD42 marker만 복원했다. 큐·교정 파일·QA0075 입력은 전후 SHA/바이트 일치이며 재실행 뒤 marker/큐/교정도 같다. 기존 프로젝트 폴더35개는 유지했고 전환 보호 저장0074_D_10과 가져온project/project_1만 추가돼 모두 보존했다. 전체 원본20/21개 해시를 소급 주장하지 않는다.
- 별도 제품 문제:폴더/전달 파일 가져오기 뒤 실제 클립/자막/원본 참조는0075인데 헤더 제목은 이전0074다. persisted native FCPXML/state에는0074가 없고 화면은 model.savedProjectDisplayName→primaryMediaDisplayName을 우선한다. 이름 갱신/화면 publication/늦은 load 구분은 PRJ005F319로 OPEN이다. 이 문제와 최초 압축 헤더 전제 오류를 구분한다.
- 상태/근거:PRJ004U318의 iPad 메뉴 통합 기준은 통과해 temp.md에서 제거했다. `ios/Reports/PRJ004U318/candidate-280/delivery-verdict.json`, `handoff/00.02.76-280-20261004T145831Z/`의 exact checkpoint·physical/r2 xcresult, 실제 명령/화면, native-import-readback와 preservation-after/after-relaunch가 근거다. main protected=false·effective rules403·checks0/status contexts0/pending을 그대로 기록하며 CI PASS나 규칙 부재로 추정하지 않는다. 도움말/iPhone/없는21 MP4 보류·기존 실편집/청취/성능 OPEN, 280 TestFlight 미실행은 유지한다.

- 아래는 설치 전 초기 소스 검증 이력이며280의 완료 판정과 구분한다.
- 후보 재개:다음 실행 요청에 따라 sourcefc4f0f074의 통합 UI를00.02.76(280)으로 구분한다. 저장 버전4개 소유자만 갱신하고 직렬 checkpoint/build/install/UI 순서로 진행한다. list_test_devices 및 paired iPad 동적 발견은 iPad Pro12.9(6th)/iPadOS27.0.1이며 실제 서비스/화면 증거는 후속 기록까지 미입증이다.
- 소스 판독:기존 가져오기는 프로젝트 폴더의 Taption-native FCPXML/Final Cut FCPXML/LumaFusion(lfarchive·lfpackage)과 Taption 전달 파일을 처리하고, 열기는 앱의 그룹/개별 프로젝트 목록을 보여 준다. 두 메뉴를 파일 형식별 전용 메뉴로 설명하면 부정확하다.
- 구현:프로젝트 메뉴의 별도 가져오기 행과 더보기의 중복 행을 숨겼다. 프로젝트 열기 창 안에 공통 명령 행 스타일의 파일·폴더에서 열기와 영어/한국어 지원 형식·폴더 안내를 추가했다. 빈 목록에서도 접근 가능하며 Root ContentView가 기존 편집 잠금 확인 후 presentProjectFilePicker로 전달한다. 이 기존 메서드가 목록을 닫고 picker 모드를 project로 바꾼다. 그룹/개별 목록과 import 엔진·파일 허용 형식·security scope·프로젝트 저장 형식은 변경하지 않았다.
- 현지화:Language/screens/projects.json을 수정하고 기존 생성기로 리소스를 갱신했다. build_localization.py check가 AppUIStrings/SwiftUI/Help 카탈로그 일치와 생성 리소스 일치를 통과했다. 현재 변경은 설치된279/소스3aa807c175보다 새롭다. 소스 동결 기준은 Reports/PRJ004U318/source-freeze.json이다.
- 컴파일:canonical build_xcode27_device.sh가 owner-aware lock을 잡은 Xcode27 Debug 빌드1회/exit0·서명검증0이다. Swift5/sandbox/Lifetimes/regex/indexNO 실제 확장 인자와 동결한 앱 입력8개 해시를 대조했다. 빌드의 provenance는 `e85caf87713bb9dcdc8da1a4a3d68f90bf806029-dirty`이며279 버전 라벨을 유지한 컴파일 산출물일 뿐 신규 설치 후보가 아니다. 패키징 LanguageCatalog는 바이트 동일, en4860/ko4556 문자열 값은 원본과 일치한다. Xcode가 .strings를 변환하므로 첫 바이트 비교 실패는 측정 전제로 보존하고 plutil 의미 값 비교로 바로잡았다. 빌드 실패/재빌드는 없었다. `build-verdict.json`·`resource-readback-measurement-correction.json`.
- 정적:현지화 생성/호출 일치, 문서61개/링크18개/스킬9개/래퍼3개, 버전/빌드/단일 활성 노트/엔진/체크포인트 리터럴 일치와 diff 검사를 확인했다. 정확한 Swift/XCUITest 실행은0/미실행이며 저장 프로젝트 선택·외부 폴더/전달 파일 선택·취소의 실제 화면과 iPhone 화면은 OPEN이다. 기존279의 테스트나 화면 증거로 이 새 메뉴를 PASS 처리하지 않는다. iPad 설치본279/source3aa807c175와 현재 변경 소스를 구분한다.

## COR004V314 / QUE004S315 · 실제 원문 생성과 모음 체크포인트 충돌

- 범위: 설치된00.02.72(276)/앱SHA `d1719147402b6171cd39c01e467c79c1373b924d`, iPad Pro12.9(6th)/iOS27.0.1. 기존 대기열23개/보관20개를 실행하지 않고 Files의 실제0075 LRF를 앱 Documents/COR004V314에 복사·이름 변경한 한 개만 별도 job으로 가져왔다. 원본 이동·삭제는 하지 않았다.
- 실제 실행: 메인 설정 Large Multilingual/STT1·VAD·컷 분석, 음성필터 적용OFF·번역OFF·교정 자동적용OFF를 유지했다. 모음 폴더를 검증 폴더 아래로 지정하고 실제 Resume 탭 뒤 Pause 버튼/분석 중29% 전환을 화면에서 확인했다. 첫 ready/started 문구나 오래된 JSON은 실행 증거로 삼지 않았다.
- 제품 실패: 실제 VAD/auto_caption 체크포인트·한국어 원문8개·baseline 자산은 생성됐지만 다음 저장에서 화면 ‘이 영상을 사용할 수 없습니다’/실패1개가 발생했다. 앱 이벤트 `caption_queue_item_failed`는2026-10-04T11:36:07.051Z다. 화면100%는 성공이 아니며 저장 JSON은 직전 running/analyzing·completedStages vad/auto_caption 상태였다.
- 원인 구분: 외부 불변 체크포인트의 전체16개 proof가 직전 JSON과 일치한다. 내부 다음 저장은 FCPXML/SRT/원문이 동일하고 timeline/cache/waveform 저장 세대만 바뀌었다. 기존 경로는 FCPXML 해시만 사용하여 동일 경로의 부속 proof 불일치로 outputCollision을 일으켰다. 원본 접근 실패나 Whisper 모델 비호환으로 단정하지 않는다. `failure-verdict.json`, `failure-relevant-events.json`, `analysis-after-failure/`, `published-before-failure/`에 대조 근거를 보존한다.
- 원문 자산: schema taption.recognition_original_subtitles.v1·language kor·8 cue·FPS30000/1001, SHA256 `a61bf0d0e059a82b315c3b2d70a23232d92ae6656a7a58cfc5bfa9371a0676cb`가 native manifest/proof와 일치한다. 실제 원문 생성만 입증하며 편집 학습·AI 분류·저장/재열기는 OPEN이다.
- 러너: physical-r1/r2 각각 RemoteControlUITests/testRemoteControlSession() 실행1/통과1/실패0/스킵0. 이는 수동 명령 호스트 실행 증거이며 제품 큐는 실패다. r1 파일 이름변경의 포커스/타이밍, r2 Start→Resume 전환 뒤 오래된 ID 조회 및 종료 후 Pause 조회 미존재는 미실행 후속 명령으로 기록했다. r2 xcresult의 AVAudioSession main-thread 경고2개는 별도 성능 조사 전제이며 앱 JSONL로 경고 부재를 주장하지 않는다.
- 보존: 두 UI 호스트 종료/락 해제 후 실제 앱 프로세스를 정지하고 원래 current marker를 복원했다. marker·원래 queue·실제 교정738관찰/10기존무시 파일은 전후 바이트가 같고 stopped/23개/보관20개/resumeOnForeground false다. `original-preservation-after-failure.json`과 실제 copy/종료 로그를 보존한다. 독립적인 원본 Downloads 파일 해시 및 외부 출력 전체는 미입증이다.
- 수정/검증: QUE004S315는 전체 native/output proof 기반 새 불변 경로, 기존 경로의 완전 proof 검증 복구와 유효한 기존 MOV 무중복 재사용을 구현했다. r1 total39/passed38/failed1/skipped0(모음9/9 통과), r2 total16/passed15/failed1/skipped0이며 각각 누락 manifest 오류 정보·기존 외부 symlink 오류 형식 계약을 드러냈다. 기대를 완화하지 않고 누락 파일 진단과 기존 invalidSnapshot 거부를 함께 보존했다. 최종 r3 total16/passed16/failed0/skipped0, 모음9개와 해당 경로/변조7개 selector가 모두 xcresult에 있으며 소스 해시·zero gate가 일치한다. source-freeze-r3와 focused-r3-verdict에 근거를 보존한다. r1의 동적 매개변수2회는 같은 logical selector의 실행이며 집계39와 분리한다. 새277 후보의 버전 검사·설치·실제 재실행은 아직 OPEN이다.
- 전체 근거: `ios/Reports/COR004V314/`. 도움말·iPhone·없는 원본21 MP4·기존 실기기/청취 OPEN은 닫지 않는다.

## QUE004R316 · 277 재개 원본 지문의 별칭 진단

- 277 전달: main `f0747bb4288db2f9b9ed132938b19dcedacdcb54` 일반 푸시·upstream 동기화와 클린 워크트리에서 빌드했다. version static/doc checks, 정확한 `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 실행1/통과1/실패0/스킵0·zero gate, 서명·설치·실행·앱목록 및 실제 화면00.02.73/277/전체SHA readback을 확인했다. main protected=false, effective rules 조회403·CI checks/status0을 그대로 기록하며 CI PASS나 규칙 부재를 추정하지 않는다.
- 실제 실패: 별도 큐가 paused로 복구됐고 실제 Resume 탭 이후 즉시 failed/sourceChanged로 끝났다. 활성 Pause가 없었으며 ASR 재실행은 미입증이다. `314-277-running-proof/after25/failure-detail` raw 응답·tree·화면과 `queue-277-failed.json`, `277-failure-events.json`에2026-10-04T12:19:58.639Z 실패를 보존한다. UI 호스트 physical-r3는 종료했다.
- 구분 측정: 저장 지문은 file:/var/.../COR004V314_0075.LRF:32392801:1781846660.0이며 참조 URL은 file:///private/var/...다. 실제 파일 서비스의 size32392801·lastModDate2026-06-19T05:24:20.000Z가 저장 당시와 같다. 현 복사본SHA256 `a0e53fecb5c93ca38be764d41157101ba92c3effa471d533d148807ac10aabe4`를 기록했으며 이전에 원본 전체 바이트 해시를 받지 않았으므로 전후 바이트 불변을 소급 주장하지 않는다.
- 수정 중: 재개/컷 출력에서 file:/private/var/ 접두어만 file:/var/로 비교하며 메타데이터·다른 원본 차이는 유지한다. raw current/previous 지문·alias-only 여부를 실제 앱 로그에 추가해 다음 후보에서 검증한다. 원본 수집/중복 판별과 프로젝트 형식은 변경하지 않는다. source-r1 실제 iPad total7/passed7/failed0/skipped0이다. 모든 원본 수집5개·새 지문2개 selector가 xcresult에 있고 동결 소스·zero gate가 일치한다. 기대를 완화하지 않았다. 다음278 소스는 별도 후보로만 설치한다.
- OPEN: 기존315 체크포인트 수정의 실제 같은 입력 완료·SRT/MOV 저장, 실제 교정/재열기/Undo/AI 품질, 원래 자료 복원 후 새 후보 readback. 실제277 전달은278 또는 TestFlight 상태를 뜻하지 않는다.

## COR004L313 · 동적 교정규칙 제목 현지화

- 생산 `AppLanguageCatalog`의 템플릿이 전체 원문 길이로 정렬돼 범용 `{value1} {value2}`가 `Rules ({value1})`를 가리는 것을 확인했다. 한국어 카탈로그/생성 리소스는 이미 `규칙 ({value1})`이며 번역 누락이 아니다.
- 수정: 사전 컴파일된 matcher의 고정 문구 길이를 먼저 비교하고 동률은 원문 길이·변수 이름으로 결정한다. UI call site와 교정 데이터/인식 엔진은 그대로다. 범위는 catalog owner, AppUILocalizationTests의 회귀 2개, temp/test/활성 릴리스 노트다.
- Mac 구분 측정: 실제 생산 catalog 선언을 바이트 그대로 분리하고 실제 생성 카탈로그·무동작 Help DTO를 사용했다. 처음 전체 파일 probe는 독립 빌드의 gzip/cache 전제가 없어 컴파일되지 않았으며 제품 오류가 아니다. 관련 catalog 선언만 분리한 수정 전/후 probe는 같은 카탈로그 signature9a9693b756740e55dcbf5e64로 0·1·42·1234개를 비교한다. 수정 전 한국어4건 모두영어/기대불일치, 수정 후4건 모두규칙/기대일치·영어 불변이다. 이는 xcresult named-test/실제 화면 PASS가 아니다. 근거 `ios/Reports/COR004L313/probe-scope.json`, `probe-before.json`, `probe-after.json`.
- 앱 집중 검사: 실제 iPad Pro12.9(6세대)/iOS27.0.1에서 AppUILocalizationTests13개를 실행해13 PASS/0 FAIL/0 SKIP를 확인했다. 두 새 회귀를 포함한 모든 정확한 selector가 xcresult와 일치하고 zero-execution gate 및 동결 파일 해시도 PASS다. `focused-r1.xcresult`, summary/tests/verdict/zero-gate와 source-freeze-r1.json에 근거를 보존한다. 현지화 카탈로그·문서·diff 검사 PASS다.
- 후보/설치: **00.02.72(276)**, 앱 소스 `d1719147402b6171cd39c01e467c79c1373b924d`. clean exact SHA에서 canonical Xcode27 Debug build/서명/설치/실행 exit0, 실제 앱의 버전·빌드·전체SHA 화면 readback PASS다. 확장 Swift driver의 Swift5·sandbox·Lifetimes·regex·indexNO를 대조했다. 버전 검사의 정확한 `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` **1 실행/1 PASS/0 FAIL/0 SKIP**, selector·zero gate PASS다. 정상 main 푸시, 실제 GitHub protected=false·check/status 목록0이며 우회하지 않았다. 기존275 TestFlight와 별개이고276 archive/upload/ASC/TestFlight는 NOT_RUN이다.
- 실제 화면: 원래 추천 자료에서 `규칙 (0)` AX 라벨을 확인했으나 수백 건 아래의 offscreen 제목이었다. 별도 작은 UI 목록으로 화면의 **규칙 (0)→규칙 (1)**, 수동 `teh→the` draft·저장 확인 취소·재열기0을 관찰했다. 정확한 `RemoteControlUITests/testRemoteControlSession()`은 r1/r2 각각 **1/1 PASS·FAIL0/SKIP0**, 두 xcresult와 zero gate에 selector가 있다. UI 호스트 통과와 제목 관찰을 구분하며 이를 실제 인식 학습·Apple 품질·규칙 저장/적용/Undo 통과로 사용하지 않는다. 두 필드의 포커스/안정 후 입력 값도 별도로 확인했다.
- 보존/완료: UI 호스트 종료와 공용 락 해제 후 원래 추천738관찰/10기존무시를 바이트 그대로 복원했다. 새 규칙 파일은 없고, 앱 재실행 후에도 추천SHA256 `b162ad5b262fc6fbdb7ca85d98bdb16adc2533e036e5f3d0f42b87a4ddac1828`·큐SHA256 `9ad9167e0aef3fb083e7e71f1890af19a1540b73c4ed2d62e6faaa17e25afd69`가 직전275와 같다. stopped/ready23/archived20을 보존했다. 제목 항목만 temp에서 제거하고 기존 실기기/학습/출력/성능 OPEN을 유지했다. 근거 `physical-observation.json`, `fixture-restoration-verdict.json`, `installed-identity-verdict.json`, named-test 결과·raw UI 명령/응답/화면, canonical build/서명/설치 로그는 `ios/Reports/COR004L313/`에 보존한다.
- 실제 입력의 학습 전제: 기기에서 읽은0085 보관 프로젝트 manifest는 queue proof 해시와 일치하며 최초 인식 baseline 항목이 없다. 기존 프로젝트에 최초 원문을 소급하거나 현재 편집본을 원문으로 꾸며 학습 검증하지 않는다. 자료 보존 바이트는275와 같다. `legacy-project-route.json`, `legacy-0085-manifest.json`, `data-before-verdict.json`에 근거를 보존하며 COR004F310의 새 인식 후 사용자 편집/원문 저장·재열기·AI 학습·Undo·손 판정은 별도 OPEN이다.

## QUE004W312 · 세로 대기열 가로폭 축소

- 원인/수정: 세로 패널이 빈 영역 전체 폭을 사용하던 최대폭을 740pt로 제한했다. 더 좁은 영역은 해당 폭으로 제한한다. 기존 하단/좌우 정렬·320pt 펼침 높이·측정한 접힘 높이·세 카드·독립 스크롤·공통 스타일과 큐 처리/저장 소유자는 그대로다.
- 범위: `PackagedBatchCaptionQueuePanelLayout.resolve` 최대폭과 기존 배치 검사 2개의 폭/좌우 anchor 기대값을 수정했다. 최초 소스 단계에는 새 검사 추가/실행 0이며 이후 승인된 후보 전달 단계에서 기존 집중 검사를 실행했다. 버전/빌드·체크포인트·활성 릴리스 노트·temp/test도 후보275로 갱신했다.
- 컴파일: 공용 owner-aware lock으로 Xcode27 generic iOS Debug build를 직렬 실행해 exit0을 확인했다. Swift5·disable-sandbox·Lifetimes·bare-slash-regex·indexNO를 유지했으며 동결 소스 2개 해시와 최종 변경 경로가 허용 목록과 일치한다. 문서/버전/diff 검사는 PASS다. `ios/Reports/QUE004W312/{source-freeze,build-verdict}.json`, source.patch/build.sh/build.log에 근거를 보존한다.
- 후보/집중 검사: **00.02.71 (275)**, 앱/IPA 소스 `ee5ce22d7c4f675a5a75a3d0dd0e58342b7a415b`. 실제 iPad의 `BatchCaptionQueuePanelLayoutTests` 정확한 7개와 `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 1개가 xcresult에 모두 있으며 **8 실행/8 PASS/0 FAIL/0 SKIP**, zero-execution gate PASS·동결 파일 해시 일치다. 근거 `ios/Reports/QUE004W312/candidate-275/focused-r1-verdict.json` 및 xcresult/summary/tests/zero-gate.
- 개발 실화면: canonical Debug build·서명·설치·실행·전체 SHA readback PASS. 세로 펼침 AX `-0,994,741,321`은 논리740pt+외곽1pt다. 목록 `19,1125,702,170` 안에서 세 카드(48pt 높이,52pt 간격)가 온전히 보이며 파일명·상태·정보·44pt 이동/삭제 버튼이 한 줄이다. 접힘 AX `-0,1260,741,54`·하단 위치·재생/Special 비겹침을 확인했다. landscapeRight 후 portrait 복귀는 같은 펼침 프레임이다. 화면의 PiP를 닫아 가림 없는 실제 캡처로 판독했다. `physical-r1.xcresult`의 정확한 `RemoteControlUITests/testRemoteControlSession()` **1/1 PASS/0 FAIL/0 SKIP**와 제품 배치 관찰을 구분한다. 근거 `physical-observation.json`, `physical/275-portrait-clean.jpg`, 접힘/가로/복귀/전체SHA 화면.
- 배포: 정상 main 소스 커밋·푸시, 실제 GitHub `protected=false`·CI 목록0이며 우회 없음. archive/export/upload exit0, archive/IPA 서명·00.02.71/275/전체 SHA 일치. ASC build `09b29415-a1dd-41f5-9127-4aad505546cd` **VALID**, Internal 포함·테스터1명 API readback과 실제 그룹 화면73개/275/테스트 중을 확인했다. 영어·한국어 TestFlight 노트도 저장했다. Release 빌드의 SwiftCompile exit0/no output 진단과 기존 경고는 보존하며 무경고로 보고하지 않는다.
- TestFlight iPad: 최신275 설치→열기·앱 실행, 전체SHA·같은 대기열 프레임 readback PASS. ASC 테스터도 해당 iPad Pro12.9(6세대)/iOS27.0.1에 **설치됨00.02.71(275)**로 갱신됐다. `testflight-ui-r1.xcresult` 정확한 같은 UI selector는 별도 **1/1 PASS/0 FAIL/0 SKIP**다. 첫 cold launch 도움말 탭은 전환을 완료하지 못해 후속 버전 ID 조회가 실패/나머지 명령 미실행이었다. 실제 editor 캡처 후 안정된 도움말 탭에서 버전/전체 SHA를 확인했으며 부분 명령 실패를 보존한다. 이를 앱 크래시나 모든 시작/키보드 검증 PASS로 해석하지 않는다.
- 자료 보존/완료: UI·개발 설치·TestFlight 설치 전후 큐 및 교정 추천 파일 바이트가 동일하다. job9575DD42는 stopped/ready23/archived20/resumeOnForeground=false, 실제 추천738·기존무시10을 보존했다. 큐 처리/편집/fixture는 실행하지 않았다. 이번 폭 조정의 요청 기준만 완료해 temp에서 제거한다. 큰 글꼴/테마/다중 창/독립 스크롤 조합·실제 학습/편집/출력/성능/손·청취는 기존 OPEN이다. 최종 근거 `ios/Reports/QUE004W312/candidate-275/delivery-verdict.json`, `asc-browser-readback.json`, archive/ipa verdict 및 데이터 보존 readback. 이후 증거 문서 HEAD는 설치 앱 SHA와 구분한다.

## ALL004E311 · 274 후보 실행·전달

- 이전274 교정 후보 소스: `6589023866c0b4d854666717e09680763be21fff`, **00.02.70 (274)**. 정상 main 푸시와 원격 SHA 일치, 실제 branch API `protected=false`·CI 목록 0을 확인했다. 보호 우회를 사용하지 않았다. 현재275 폭/전달은 위 QUE004W312를 따르며 이 기록을275 새 실행으로 세지 않는다.
- 개발 검증: canonical device build/서명/설치/실행과 실제 전체 SHA readback PASS. 정확한 `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 1/1 PASS·실패/스킵 0. 273의 변경 없는 교정 core/view-model 26개는 파일 동일성으로 재사용하며 새 실행 수에 합산하지 않는다.
- 교정 화면: `physical-r2.xcresult`의 정확한 `RemoteControlUITests/testRemoteControlSession()` 1/1 PASS·실패/스킵 0. 부모/루트 자식 ID, 비활성 AI 서비스·자막 학습/활성 교정노트, 모두 닫기, 문장 입력의 Add 비활성, 공백 있는 단어 입력의 활성·추가 후 trim을 관찰했다. 테스트 draft를 취소해 실제 규칙 파일 생성 0, 원래 추천 자료를 복원했다. 실제 사용자 학습/AI 적용/Undo·저장/재열기를 수동 Add로 입증하지 않는다.
- 실패 보존: 274 UI r1은 필드 탭 없이 type을 보낸 키보드 포커스 누락으로 호스트 1건 실패했다. r2도 키보드 전환 중 초기 입력의 안정된 재입력이 필요했다. 포커스/안정 상태 전제를 보완한 같은 후보 r2와 구분하며 앱 크래시나 모든 키보드 게이트 PASS로 보고하지 않는다. `Rules(개수)`가 영어인 현지화 게이트는 OPEN이다.
- 배포: archive/export/upload exit0, 아카이브·IPA 서명/버전/전체 SHA 일치. IPA 137,490,927바이트, SHA256 `2340f2b25f5614ba28bc87ed7793acacf726f0842be6812a446bb7289fd72e60`. SpeechRuntime SwiftCompile의 exit0/no output 진단은 최종 archive 성공과 함께 보존하며 진단 0이라고 주장하지 않는다.
- ASC: build `0ee72e70-35fb-4069-a360-419050c72370` VALID/expired=false, Internal 그룹 포함·테스터 1명 API readback, 한국어/영어 beta notes 저장 완료. Chrome 그룹 화면에 274/테스트 중/90일 후 만료, 테스터 화면에 **설치됨 00.02.70 (274), iPad Pro 12.9(6세대), iOS27.0.1**을 실제 확인했다.
- iPad TestFlight: 최신 274 메인 설치 버튼→기존 앱 대체 확인→열기→Taption 실제 앱 버전/전체 SHA readback을 관찰했다. 이전 빌드 경로의 자동 업데이트 경고는 취소하고 client를 갱신해 최신 메인 경로로 설치했으며 자동 업데이트 ON은 유지했다. 설치 bundle 위치가 변경됐다. devicectl `builtByDeveloper=true`는 그대로 기록하며 이 필드만으로 배포 출처를 판단하지 않는다. 최초 false 가정 assertion은 측정 도구의 가정 실패이며 제품 실패가 아니다.
- 정확한 TestFlight UI 호스트: `testflight-ui-r1.xcresult`의 `RemoteControlUITests/testRemoteControlSession()` 1/1 PASS·실패/스킵 0·exit0, zero-execution gate min1 PASS. 재사용한 UI 러너 버전 1과 실제 앱 274를 구분하고 UI 호스트 PASS를 제품 전체 통과로 올리지 않는다. 정상 quit 후 공용 락이 해제됐다.
- 보존: 설치 후 큐 JSON은 직전 바이트와 동일(SHA256 `9ad9167e0aef3fb083e7e71f1890af19a1540b73c4ed2d62e6faaa17e25afd69`), stopped/대기 23/보관 20을 유지한다. 추천 JSON도 복원본과 바이트 동일(SHA256 `b162ad5b262fc6fbdb7ca85d98bdb16adc2533e036e5f3d0f42b87a4ddac1828`), 관찰 738건·기존 무시 10건·hidden0/revision0, 새 규칙 파일 없음이다. 원본21개 재분석·독립 원본 해시·완료 출력 재생성 증거가 아니다.
- 근거: `ios/Reports/ALL004E311/followup-274/`의 `physical-observation.json`, `fixture-restoration-verdict.json`, `archive-verdict.json`, `ipa-verdict.json`, `delivery-verdict.json`, `asc-browser-readback.json`, 두 physical/테스트 결과와 원시 화면·명령·API 응답. 실제 편집·학습·저장/재열기·손/청취·출력·성능/자원 OPEN 및 도움말/iPhone/없는 원본 MP4 21개 보류를 유지한다.

### 이전 272·273 실행 근거

- 재개272 UI r2:정확한 RemoteControlUITests/testRemoteControlSession()1/1 PASS·0 FAIL/0 SKIP·exit0. 실화면00.02.68(272)/전체SHA dd14095865b7cb8898bbdbeceb9f2010a6d676ba 일치. 취소enabled=true, 완료삭제false는현재ready23/이미보관20 상태에맞는다. 제품항목전체PASS와구분한다. 근거 physical-272-r2-summary/tests.json·physical-272-observation.json 및 physical/*.txt/jpg.
- ASC Chrome:Internal 그룹 빌드 화면에272/테스트 중/90일 후 만료, 테스터1명 화면에설치됨00.02.68(272)를읽었다. 기기목록은iPhone18 Pro Max 및2대로목표iPad 배포출처를입증하지않는다. asc-browser-272-readback.json이이전로그인전OPEN을대체한다.
- 후속273:272 실화면에서모두닫기후동일오인식단어의다른저장후보재노출과부모Group의자식AX식별자덮어쓰기를확인했다. contentKey는원본단어별하나만표시하지만닫기는선택치환쌍만숨긴것이원인이다. 현재대안을함께숨기고관찰/언어경계를보존한다. 실제iPad 집중27/27 PASS·0 FAIL/0 SKIP, 정확한새회귀2개/버전체크포인트와요청4모음누락0·동결파일불일치0. repo-file2개검사는미실행이다. 근거 followup-273/focused-r1.xcresult/summary/tests/verdict.json.273설치·수정화면·ASC는아직OPEN이다.
- 추천보존:닫기1회생성1246숨김키모두가직전623개화면치환쌍과일치해기존hidden0/revision0을복원했다. counts738·기존dismissed10 및나머지JSON 변경0, 기기readback과복원파일일치. 근거 correction-restoration-verdict.json·plan 및 correction-after-ui/restored-readback.json.

- 소스:00.02.68(272)/dd14095865b7cb8898bbdbeceb9f2010a6d676ba. 7fe2586bf와dd1409586의 기능/보완 커밋을 포함해 승인된 로컬5개 커밋을 정상 main 푸시했다. 원격 head 일치, branch API protected=false, CI 목록0이며 우회를 사용하지 않았다. 근거 candidate-source.json/push-272-verdict.json/git-push-272.log.
- iPad 집중 재검사:19 전체/19 PASS/0 FAIL/0 SKIP, 요청4모음/체크포인트 누락0. BatchCaptionCollectionStoreTests7·AISettingsContractTests8·WordCorrectionAppleReviewRuntimeTests3·현재 버전1이다. r1의 정확한 movedCollectionRebasesVerifiedReanalysisInputAndRejectsAbsoluteOnlyReference() 경로 별칭 실패는 r2에서PASS다. 두 repo 소스 파일 검사는 iPad selector에서 제외하고 Mac 정적76/76·negative control로 별도 판정했으며 Swift named-test 실행으로 세지 않는다. 근거 focused-272-r2.xcresult/summary/tests/verdict 및 mac-ai-static-verdict.json.
- 실제 Apple 모델:physicalAppleAvailabilityAndReviewAreAccounted()에서 available/english_supported=true/teh→the approved=true,4.236초. 합성 영어1건이며 실제 한영 오류 분류 품질이나 자동 등록/Undo 화면 전체 통과가 아니다.
- 개발 전달:canonical build wrapper exit0·codesign verify PASS; devicectl 설치/실행 exit0·설치 registry00.02.68(272),builtByDeveloper=true. 생성 앱 provenance 전체 SHA는후보와 일치하지만 실제 설치 앱 전체 SHA의 화면/log readback은OPEN이다. 최초 launch 옵션 순서의 CLI exit64는 수정 후r2 exit0이며 제품 오류가 아니다. 근거 build-272-device.log/built-272-identity.json/device-272-install/launch-r2/apps.json.
- 화면 전제 실패:physical-272-r1.xcresult의 RemoteControlUITests/testRemoteControlSession() 정확한 실행0, runner automation mode 초기화 실패 기록1·PASS0이다. 오래된 rc response1791041585407은 제외했다. lock 해제 후 iPad 설정/잠금 전제 확인을 요청했다. 앱 크래시나 제품 테스트 실패로 올리지 않는다. 근거 physical-272-r1-verdict/summary/tests.json.
- 큐 보존 관찰:현재 실제 app container의 job9575DD42-1DB0-4DD6-93A0-7A5F75FDBA73는stopped/ready23/archived20(completed·noSpeech)/resumeOnForeground=false다. queue SHA256=9ad9167e0aef3fb083e7e71f1890af19a1540b73c4ed2d62e6faaa17e25afd69. 새 분석 실행이나 원본21개 판정이 아니다. 근거 queue-272-before-ui.json/observation.json.
- 배포 빌드:archive/export exit0·아카이브 앱 서명/272/전체 SHA 일치. IPA137479539바이트/SHA256=38c5ea82874eb2d6e80c6c7a6b83830bc7d77b50c28dd540b883f60877cc3cd4. archive log의 TaptionSpeechRuntimeKit SwiftCompile ‘exit0/no further output’ 진단을 보존했으며 진단0이라고 주장하지 않는다. 업로드·VALID/Internal·테스터 화면·TestFlight 기기 출처는 별도 게이트다. 근거 archive-272-verdict/run-manifest/log·ipa-272-verdict.json 및 upload/ASC 최신 증거.
- ASC:upload exit0·delivery/build8f01695d-31a1-4d62-b094-0f17e9a99af1·00.02.68(272) VALID/expired=false다. Internal bd60bcb3-e583-4915-b605-6b1deb16712b의 contains_build=true·tester_count=1·목록 추가 페이지없음을 API로 확인했다. 그룹 추가POST는422 ‘Cannot add internal group to a build’로 거부됐으나 재조회에서이미 포함된 사실을 확인했다. 한국어/영어 beta notes 저장 완료. Chrome 로그인 만료로 그룹/테스터 화면은OPEN, iPad 개발 설치를 TestFlight 설치로 세지 않는다. 근거 asc-272-identity.json/asc-internal-readback.json/asc-272-attach.log/asc-beta-notes-*-272.json.
- OPEN/보류:UI·실제 프로젝트 원문/제안/저장/재열기·손·청취·출력 외부 바이트·성능/자원/백그라운드는 입증 범위만 유지한다. 도움말/iPhone과 용량 부족으로 없는 촬영원본MP4 21개는대표님 요청으로 보류이며 시뮬레이터를 복구하지 않았다. 현재 iCloud 최신269 로그를272 증거로 사용하지 않았다.
- 재개 preflight:main93e8daed0 clean/272 앱 소스 불변. Mac DevToolsSecurity enabled, automationmodetool disabled/does not require authentication이다. iPad passcodeRequired=false/unlockedSinceBoot=true와 DDI isUsable=true를 실제 조회했다. 이 결과는 현재 iPad UI Automation 스위치 확인을 대신하지 않는다. ASC 패스키 경로에서 Touch ID 인증창을 열었으며 사용자 승인은대기다. 기존 Debug Taption.app/Taption Tests.app의00.02.68(272)/dd1409586 전체 provenance를 대조했다. r2 test-without-building 스크립트는 준비 상태이며 실제 실행0이다. 근거 resume-preflight.json/host-automation-resume.log/device-lock-resume.json/device-ddi-resume.json/existing-debug-products-for-resume.json/physical-272-r2-request.json.

## COR004F310 · 교정노트 구현·검증

- 274: WordCorrectionNoteEditorView 루트의 contain 이후 실제 자식 필드/버튼 ID 조회, 문장 Add 비활성·단어 Add 활성·공백 제거와 draft 취소를 확인했다. 버전 검사 1/1·교정 화면 r2 호스트 1/1 PASS, 273의 동일 교정/core/view-model 26개 재사용. 실제 추천 파일 복원과 TestFlight 설치 후 바이트 불변을 대조했다. 실제 학습/AI/Undo·원문 저장/재열기·동적 Rules 제목 현지화는 OPEN이다. 근거 위 ALL004E311 및 `followup-274/physical-observation.json`.

- 273 실화면: 개발 설치/서명과 00.02.69(273)/전체 SHA1838b677f95282099fef16b55bf8ec7ba501fe84 readback PASS. 정확한 RemoteControl host1/1 PASS와 제품 판정을 분리한다. 작은 추천 fixture에서 모두 닫기 후 두 단어와 동일 원본의 대안이 사라지고 counts는 유지됐다. 다만 AI host 다음의 교정노트 root가 자식 IDs를screen.word_correction_note로 덮어 Add/field ID 조회는 FAIL이다. 루트 contain은274에서 재검증한다. fixture 후 원래738관찰/10기존무시 복원·기기 readback 일치. 273 archive/upload NOT_RUN. 근거 ALL004E311/followup-273/physical-verdict.json 및 physical-r1.xcresult/summary/tests.json, physical/*.txt/jpg.

- 271 실제 iPad(iPad14,6/iOS27.0.1) 집중 실행:130 전체/129 통과/1 실패/0 스킵, 요청16개 selector 누락0. 새 교정 정책7·coordinator3·원문 persistence4·Apple guard/parser2 및 큐 동결 검사는 PASS다. coordinator 승인은 mock이며 실제 Apple AI 품질 통과가 아니다. 근거 ALL004E311/focused-271-r1-verdict.json와 원본 xcresult.
- 실패 분류: 이동한 모음 input의 실제 URL은/var, 예상은/private/var다. 같은 sandbox 파일을 가리키며 원본/해시·absolute-only 차단 검사는 통과했다. 경로 기대값 정규화와 공유 단어 정책/trim을272로 구분했고 실제 재검사19/19 및 Mac 정적76/76 PASS다. 세부 selector/Apple1건은 위 ALL004E311과 해당 xcresult에 연결한다.

- 인터뷰 후 구현: 최초 인식 원문을 선택적 journal/manifest 자산으로 보관하고 사용자 텍스트 확정만 비교한다. 원본 자막 식별값으로 재편집/복사/재인식을 중복 집계하지 않으며 서로 다른 자막3개와 Apple 로컬 판정을 모두 요구한다. 미지원은 추천/수동을 유지하고 모두 무시는 현재 목록만 닫는다.
- 저장/동시성: note 변경을 직렬화하고 설정 draft delta를 최신 note에 병합한다. 큐 note/자동 적용을 fingerprint에 포함하며 worker는 이 사본만 사용한다. 현재 자막은 새 규칙만 적용/한 Undo다. 자동 분석·구조 편집·Undo/Redo를 didSet 학습에서 제외했다.
- UI: AI 서비스/자막 학습 비활성·교정노트 기본, 공통 입력/버튼과 한 줄 추가·match picker 제거·기존 규칙 보존/검토 필요. 영어/한국어 copy와 생성 리소스 일치.
- 컴파일: r1 exit65는 새 segmented control 인수 순서 오류1건이며 수정 후 r2 exit0. 원문 매칭을 이진 탐색으로 보완하고 전경/큐 인식·MOV 출력 중 AI 우선순위 취소를 연결한 최종 r3 exit0, TEST BUILD SUCCEEDED8430행. 새 테스트까지 컴파일됐지만 실제 실행은0/NOT_RUN. source-freeze-r3.json의 소스이며 ios/Reports/COR004F310/에 로그/이전 실패를 보존한다.
- 현재 gates:현지화/문서/diff/272 버전·정확한 집중 단위 검사·Apple 합성 영어1건 PASS. 실제 메뉴·원문 저장/재열기·편집·제안·AI 한영 품질·손/청취·성능은OPEN이다. 후보/설치/배포는 ALL004E311로 별도 기록한다.

- 이하 기록은 인터뷰 전 설계 검토 당시의 관찰이며 위 구현/272 결과와 구분한다.
- 판정: 소스와 Apple 공식 문서를 확인한 설계 검토다. 앱 소스 수정·테스트 추가/실행·빌드·기기 설치는 이번 의견 단계에서 수행하지 않았다. PRJ004G308·QUE004P307·QUE004C309 등 기존 변경을 보존했다.
- 소스 사실: CorrectionSuggestionAccumulator.record/substitutions는 공백 토큰 수가 동일한 위치별 치환을 기록하고 suggestions(minOccurrences:2)로 노출한다. dismissedKeys와 dismiss는 개별 무시를 지속한다. WordCorrectionNoteEditorViewModel에는 acceptSuggestion/dismissSuggestion이 있으나 모두 무시가 없다.
- 소스 사실: ContentViewModel+WordCorrection.recordCorrectionSuggestionsFromLocalEdit는 동일 subtitle ID의 변경 직전/후 텍스트를 수집한다. ContentViewModel의 자막 변경 observer가 이를 호출하고, 교정 적용 경로는 suppressCorrectionSuggestionRecording으로 자기 결과 관찰을 막는다. 최초 인식 원문·수동 편집 확정·원인 분류에 대한 추가 소유자/근거가 필요하다.
- 소스 사실: WordCorrectionRule.Match.exact는 전체 자막 텍스트의 일치, word는 Unicode 문자/숫자로 둘러싸이지 않은 단어 일치, contains는 substring이다. 단어만 교정하려면 새 규칙의 적용을 word 의미로 고정하고 기존 exact/contains 자료와 자동 적용 정책을 함께 검토해야 한다. 한국어 조사가 붙은 단어는 무조건 어근 substring으로 치환하지 않는다.
- UI/사용 가능 상태: WordCorrectionNoteEditorView의 Match 메뉴는 Whole Word/Exact/Contains이며 추가가 다음 행의 footer action이다. Language/screens/settings.json에는 Providers→제공자, AI Provider Availability→AI 제공자 사용 가능 여부가 있다. AIProviderCapabilityRegistry.defaultProviders의 appleFoundationModels proofreading은 unavailable다.
- 외부 근거: Apple의 SystemLanguageModel 및 Generating content and performing tasks with Foundation Models 문서를 검색해 온디바이스 모델 및 사용 가능 상태 확인 요구를 확인했다. https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel / https://developer.apple.com/documentation/foundationmodels/generating-content-and-performing-tasks-with-foundation-models . 문서 HTML은 JS 페이지이고 linked Markdown fetch는 도구의 content-type 제한으로 실패했다. 상세 구현 때는 공식 Markdown/설치 SDK의 API와 기기 availability를 다시 확인한다. AI 판정 품질이나 현재 기기의 실행 가능 여부는 입증하지 않았다.

## QUE004C309 · 취소 상시 활성화·완료 삭제

- 현재 실화면의 stopped 큐에서 취소 enabled=true를 확인했다. 완료 삭제 disabled는 표시 ready23/완료20은 이미 archived 상태와 일치한다. 실행/일시 정지 중 반복 취소·완료 카드 삭제·저장/복구의 전체 기준은 이 관찰로 닫지 않는다. 근거 ALL004E311/physical-272-observation.json 및 변경 없는 소유자, 274 설치 후 큐 바이트 보존.

- 시작: main f27454b57461925d29742070dede34679ce56002, 기존 PRJ004G308·QUE004P307 미커밋 변경을 보존한다. 범위는 QueuePanel의 stop 버튼 조건, QueueCoordinator의 canRemove/stop 및 제품 계약·temp/test이다.
- 소스: 취소의 실행/일시 정지 한정 disabled 조건을 제거했다. stop은 시작 전 대기 항목도 stopped로 전환하며 반복 취소의 중복 저장을 막는다. 빈 대기열/처리 완료에는 결과를 바꾸지 않는다. 완료/음성 없음 카드는 전경 영상 열기·중복 확인 중에도 archivedItems로 보존하며 숨길 수 있다. 현재 runner 항목, 가져오기와 종료 저장 구간은 보호한다.
- 기존 회귀 소스 대조: BatchCaptionQueueCoordinatorTests의 실행 중 완료 제거·현재 성공 checkpoint 제거 금지·전경 편집 보존·stop 후 재개 검사를 읽었다. 새 테스트 추가/실행은 없으며 기존 PASS를 이번 변경의 PASS로 재사용하지 않는다.
- 컴파일/정적 판정: Xcode27 generic iOS Debug build-for-testing exit0/TEST BUILD SUCCEEDED(generic-build-r1.log1688행). 확장 Swift 인수573행은 Swift5·sandbox·Lifetimes·regex를 유지하고 index store를 비활성화했다. 오류0건·동결 소스 불일치0건·허용 범위 밖 변경0건, 종료 후 소유 build lock 해제. 문서 validator PASS(61문서·18링크·9스킬·3wrapper), git diff --check PASS. 기존 PRJ004G308·QUE004P307의 나머지 컴파일 소스 해시는 동일하다.
- 남은 판정: 실제 테스트 실행0건, 새 검사 추가0건, 기기 설치 NOT_RUN. 실제 iPad 버튼 활성 상태·반복 취소·실행/일시 정지/재개·동시 전경 열기와 완료 삭제·저장/재열기는 OPEN이다. 근거 ios/Reports/QUE004C309/source-freeze.json, generic-build-r1.log, build-verdict.json 및 summary.md에 보존한다.

## PRJ004G308 · 그룹/개별 프로젝트 표시와 편집 저장 정책

- 274 실제 프로젝트 열기의 그룹/개별 헤더와 그룹 1행, TestFlight cold launch 최근 목록의 그룹/개별 배지를 관찰했다. 그룹 편집·개별 자동 저장·Undo·재열기·중복 제거 roundtrip은 미실행이며 계속 OPEN이다. 근거 ALL004E311/followup-274/physical/274-project-open-filtered.txt 및 tf-open-taption.txt/jpg.

- 요청/시작: main f27454b57461925d29742070dede34679ce56002,00.02.66(270),로컬 tracking 기준3 ahead. 기존 QUE004P307 미커밋 배치/검사/문서를 보존한다. 최신 요청은 그룹 한 행과 실제 편집한 개별 영상의 등록, 프로젝트 열기 구분이다.
- 구현: RecentProjectStore에 그룹/개별 자식 유형·그룹/자식 UUID 식별·별도 등록 catalog를 연결했다. 최근 window는 기존 제한을 유지하고 그룹은 위치 이동/재열기에도 같은 ID로 중복 제거한다. 홈은 유형 배지, 프로젝트 열기는 그룹/개별 section을 사용한다. 개별 자식 선택도 소유 그룹을 복원해 해당 카드를 열며 숨겼던 완료 카드도 그룹 재열기에서 복원한다.
- 저장: 읽기/재생/탐색만 한 원본·완료 카드의 개별 저장을 건너뛴다. 자동 분석의 내부 native checkpoint는 복구 자료로 유지한다. 실제 자막/컷/문서 변경은 그룹의 개별 native 경로에 저장하고 receipt→부모 manifest→catalog로 공개한다. 늦은 worker checkpoint는 같은 항목/분석 세대의 user-edit 상태를 보존한다. 부모 저장 실패의 live 재시도와 hash-checked receipt 복구를 연결했다.
- 보존/범위: 원본/기존 native/완료 결과를 삭제하지 않는다. 편집 여부가 없는 이전 기록의 기존 작업본도 유지하며 새 개별 등록으로 추정하지 않는다. 공개 ProjectFormatKit manifest/native schema는 변경하지 않고 큐 내부 optional edit 필드만 추가한다. 그룹/그룹 소유 개별 행에는 managed 단독 프로젝트용 rename/delete/duplicate 동작을 연결하지 않는다. 기존 edited fixture 하나에 명시적 user-edit 상태를 보완했으며 새 테스트 추가/실행은 없다.
- 1차 컴파일: generic iOS Debug build-for-testing exit0/TEST BUILD SUCCEEDED, 실제 SwiftDriver573행에서 canonical Swift5/Lifetimes/sandbox/regex 설정과 index store 비활성화를 확인했다. 테스트는 실행하지 않았다. 이후 리뷰에서 인식 설정만의 변경과 미디어 hydration을 실제 편집에서 제외하고 기존 saved timeline baseline으로 비교하도록 보완했다. 최종 소스의 컴파일은 다음 기록으로 구분한다.
- 최종 컴파일: source-freeze-r2.json의 소스로 generic iOS Debug build-for-testing을 직렬 실행했고 generic-build-r2.log3541행의 TEST BUILD SUCCEEDED를 확인했다. SwiftDriver571행/확장 인수573행은 Swift5·sandbox 우회·Lifetimes·bare-slash-regex를 유지한다. 오류0건, 컴파일 소스 해시 불일치0건, 종료 후 소유 build lock 없음. 2차 종료 코드 출력은 보존되지 않아 성공 marker와 로그로 판정한다. 실제 테스트 실행0건·iPad 설치/실행 NOT_RUN이며 컴파일 통과를 UI·저장 동작 PASS로 바꾸지 않는다.
- 현재 판정: 소스 검토 및 영어/한국어 catalog 생성/check 완료. 새 UI/저장 정책의 실제 화면·편집/Undo·재열기·폴더 이동·권한 만료·중단 복구·동시 큐 진행은 OPEN이며 이전 후보의 PASS를 재사용하지 않는다. 근거 ios/Reports/PRJ004G308/에 기록한다.

## QUE004P307 · 세로 대기열 하단 고정

- 실제272 iPad:portrait list viewport19,1125,846,170 안에서세카드가온전히노출됐다. 펼침-0,994,885,321·접힘-0,1260,1025,54이며footer1322 직전8pt간격이다. 재생/스페셜과비겹침, 반복토글·landscapeRight/portrait회전복귀동일위치, 실제터치토글을확인해이항목을temp.md에서제거했다. 단방향큐스크롤에서현재자막1행위치불변이며다행/역방향·큰글꼴/테마/컨트롤이동조합은별도OPEN이다. 근거 ALL004E311/physical-272-observation.json·physical/272-portrait*.txt/jpg·rotation-return-response.json.273의큐배치소스는동일하나후속교정변경의통과증거는아니다.

- 요청:2026-10-04 첨부 세로 화면의 빨간 하단 영역으로 펼친 큐를 이동하고, 접힌 큐는 노란 하단 메뉴바 직전 영역에 표시한다. 시작 상태는 clean main f27454b57461925d29742070dede34679ce56002, upstream/main 대비3 ahead다.
- 원인/수정: 빈 영역의 minY 기준을 세로 모드에서 maxY-패널높이로 바꾸고 터치패드 하단에 공통 actionSpacing 간격을 둔다. 실제 짧은 스페셜 열은 별도 장애물로 전달하며 재생 바의 높이 계산과 구분한다. 펼침은320pt를 확보할 수 있는 영역을 우선하고 접힘은 스페셜 열 아래의 전체 폭을 사용할 수 있다. 가로 모드 배치는 기존 경로를 사용한다.
- 범위: 순수 packaged 큐 배치·VideoTimelinePanels 연결·기존 배치 검사2개 기대값·temp/test만 변경한다. 기본값을 가진 선택 인자로 기존 호출을 유지하며 큐 처리·저장·원본/완료 결과는 변경하지 않는다. 새 테스트를 추가하거나 실행하지 않았다.
- 컴파일/정적 판정: generic iOS Debug build-for-testing exit0/TEST BUILD SUCCEEDED. generic-build.log1790행의 실제 앱 SwiftDriver에서 Swift5·disable-sandbox·Lifetimes·bare-slash-regex와 index store 비활성 설정을 확인했다. 변경 소스3개 해시는 동결 기록과 동일하고 소유 build lock은 해제했다. 문서 validator(61문서·18링크·9스킬·3wrapper)와 git diff --check PASS, 범위 밖 변경0이다. 기대값을 갱신한 기존 검사도 컴파일됐지만 테스트 실행은0/NOT_RUN이다.
- 남은 판정: 새 UI의 기기 설치는 하지 않았으며 설치된270과 구분한다. 실제 iPad의 하단 위치·재생/스페셜 비겹침·세 카드·회전/접힘/큰 글꼴·터치 검증은 OPEN이다. source-freeze.json/source.patch/generic-build.log/build-verdict.json을 ios/Reports/QUE004P307/에 보존한다. 이전 후보의 배치 검사7 PASS를 이번 변경의 PASS로 재사용하지 않는다.

## 이전275 상태와 판정 원칙

- 진행 요청: `REV003R302` — 리뷰·필요한 모듈 정리·main 커밋/푸시·TestFlight·iPad 설치. 최신 승인이 이전 배포 보류를 해제했다. 도움말·iPhone 및 원본/손/청취의 미입증 항목은 별도 OPEN이다.
- 해당 실행 당시 개발/TestFlight 설치 앱은 **00.02.71 (275)**, 내장 소스는 `ee5ce22d7c4f675a5a75a3d0dd0e58342b7a415b`다. 개발·배포 설치/실행/전체 SHA, VALID/Internal 그룹·해당 iPad 테스터 API/실화면과 자료 보존이 확인됐다. 증거 문서 커밋은 앱 소스가 아니다. 아래 과거 후보 기록은 해당 실행 당시 근거이며 현재275 판정은 위 QUE004W312를 따른다.
- 컴파일·이름별 검사·실제 앱 관측·출력/원본 바이트·ASC 처리/그룹·기기 출처를 구분한다. 명령 호스트 PASS 또는 이전 소스의 화면으로 새 후보 동작을 통과 처리하지 않는다.
- 진행할 항목과 수락 기준은 `temp.md`에 남긴다. 동일 소스/입력의 유효한 PASS는 재사용한다.

## COL003I303 · 모음 프로젝트 구현 중간 검증

- 새 개발 후보 전달: source hashes가 직전 cut-integration 동결 기록과 모두 일치하는 것을 확인하고00.02.65(269)의49개 승인 경로만 스테이징해 로컬main1475bb11a59f8345ac05efee3c600d08756af80d에 커밋했다. .kiro 제외, TEMP trace0, 문서/번역/버전/diff PASS. canonical Xcode27 device wrapper build exit0 및 서명/provenance clean SHA 검증 후 무선 install/launch 성공, 실제 앱 레지스트리와 도움말 상세의 버전/빌드/전체 SHA가 일치한다. 이후 문서 커밋을 앱 소스로 재귀속하지 않는다.
- 실기기 source 검사: physical269-unit-r1.xcresult exact4/4,0 failed/skipped,exit0/min4 zero gate PASS. versionMatchesCurrentReleaseCheckpoint() 및 CollectionCutCompositionBuilderTests의 reorderedCutsPreserveExactAudioVideoRangesWithoutScaling(), reencodedCollectionWritesReservedMOVWithRequestedSize(), rejectsGapAndTimeScalingInsteadOfSilentlyChangingSync()가 모두 실제 실행됐다. pull한MOV는H.264320×180/30fps/15프레임/0.5초다. tiny 렌더 입력은오디오가 없으므로 촬영 원본 싱크 증거가 아니며 별도 검사에서 source/target 오디오 범위의 exact CMTime/속도를 확인했다.
- UI r1은automation mode 활성화 시간 초과로 명명된 테스트에 진입하지 못한 infrastructure 실패다. 오래된 rc_out id1791003553028을 새 실행으로 판정하지 않았다. 재시도 요청 후 새로 컴파일한269 UI 러너로 r2를 실행했고 실제 응답 id를 대조했다. physical269-ui-r2.xcresult exact RemoteControlUITests/testRemoteControlSession()1/1,0 failed/skipped,exit0/min1 zero gate PASS와 정상quit/락해제를 확인했다. 실제 도움말 SHA와 파일/큐 열기 메뉴·Downloads 캡처, 빈 편집기의 세로 창1024×1366를 보존했다. 큐3카드/출력 팝업·실제 편집/성능 통과는 아니다.
- 보존/OPEN: 설치와 화면 확인 후 이전 큐152,733bytes/SHA59fbaa2405137556efbeeedd7e104ac30e0744a7c34aa8b2b00e0e00f34e295e가 그대로다. Downloads 화면에서 기존LRF/자막 결과를 확인했지만MP4 21개 전체 목록/바이트/연결을 검증하지 못해 원본 위치 질문을 보냈다. 현재 실제21개 큐·개별/합본/둘다 출력·장시간 싱크/외부 저장·재열기·종료 복구·청취/손/성능·외부 편집기 교환은OPEN이다. 푸시/TestFlight 업로드는 미실행이며 handoff/.last_tested_sha를 갱신하지 않았다. 근거 Reports/COL003I303/device269-verdict.json, device269-summary.md 및 해당 physical269 xcresult/원시캡처.

- 저장 공간 전제 후속: 대표님의 명시적 삭제 요청 SIM003C305로 가상 기기4개, 다운로드 런타임2개(iOS/watchOS26.5), 전용 Simulator DerivedData3개와 혼합 빌드 폴더의 Simulator 산출물9개·CoreSimulator 로그1개를 제거했다. 공식 simctl shutdown/delete/runtime delete 및 dyld_shared_cache remove로 기기/런타임을 정리했고 소유자 build lock 하에서 확인된13경로를 삭제했다. 삭제 오류0, 마지막 기기0/런타임 이미지0, 최종 여유60.67GiB(시작 측정 대비57.30GiB 증가)다. Xcode SDK/프레임워크/기본 기기 유형·실기기 빌드/아카이브·원본·Reports의 실패/검증 증거는 보존했다. 생성 파일 정리이며 Xcode 테스트/새 앱 설치는 실행하지 않았다. 삭제 계획·전후 목록·실제 공간 수치는 ios/Reports/SIM003C305/verdict.json에 보존했으며 완료한SIM 항목만 temp에서 제거했다.

- 실기기 사전 관측 추가: canonical list_test_devices에서 실제 iPad available(paired), lockState passcodeRequired=false/unlockedSinceBoot=true. 다른 Xcode/큐 드라이버 실행이 없는 상태에서 app-container 파일을 직렬로 읽었다. apps-current.json의 실제 설치 레지스트리는00.02.64(268)이며 이번 미커밋 컷 출력 구현이나 현재 embedded SHA를 입증하지 않는다.
- 현재 current.txt는9575DD42-1DB0-4DD6-93A0-7A5F75FDBA73이다. queue-current.json 152,733bytes/SHA59fbaa2405137556efbeeedd7e104ac30e0744a7c34aa8b2b00e0e00f34e295e는stopped/표시0/보관20(완료17·음성 없음3)이며 이전 보존 SHA와 일치한다. 모든 입력은0074~0093의20개LRF 참조이고 originalSource 연결이 없다. Downloads 폴더 bookmark/URL은 존재하지만 현재 원본 파일 바이트·21개MP4 목록·원본 해시 확인이 아니다. 기존 sourceFingerprint를 신규 원본 해시로 재사용하지 않았다.
- Mac 여유 약661MB(관측 freeDiskBytes701153280)로 새 후보 build/install/XCUITest는NOT_RUN: 저장 공간 전제 미충족이다. 원본·완료 결과·로그/실패xcresult·캐시는 삭제하지 않았고 앱 처리·UI 조작·버전 변경·stage/commit/push/upload를 실행하지 않았다. 다음 게이트는 공간 확보→새 동결 후보→설치/readback→실제21개 원본 연결/컷 출력·음성싱크다. 근거 ios/Reports/COL003I303/device-preflight-r1/preflight-verdict.json 및 원시 queue/apps JSON. 기존 OPEN은 유지한다.

- 구현: ProjectFormatKit 모음 manifest, 외부 부모/자식 저장·복구, 완료 카드 열기·선택 재시작, 편집 입력 proof/세대 보존, LRF/MP4 대응과 정확한 프레임 매핑을 추가했다. 원본은 복제하지 않는다.
- 패키지 manifest 검사 9/9 PASS. 앱 focused-r1은 68 실행/66 통과/2 실패였다. 심볼릭 링크 부모 경로 탈출과 선택 실행 시 제외 항목의 설정 변경을 수정했고 실패 증거를 보존했다.
- focused-r2 72/72, r3 74/74 PASS. 이동한 모음의 재인식 입력 경로와 늦은 폴더 연결을 포함한다. 후속 원본 연결 변경은 이 결과에 귀속하지 않는다.
- focused-r4는 console 56 통과 후 runner 결과 마감이 실패했다. 유효한 최종 xcresult PASS가 아니며 runner 종료·샘플 증거를 보존했다.
- focused-r5 최종 xcresult는 51 실행/51 통과/0 실패/0 스킵이다. OriginalMediaResolver10·CollectionStore6·Coordinator35이며 최소 실행 수 gate PASS다. 이후 단일 클립 합성 수정은 별도 r6으로 판정한다.
- focused-r6은 추가 테스트의 clip 생성 API 지정 오류로 컴파일 실패·실행0이었다. 기존 makeNLESaveClip 헬퍼로 수정한 r7은 정확한 `ContentViewModelTests/editedQueueSingleTrimUsesCompositionRecognitionSource()` 1건과 Coordinator35건, 총36 실행/36 통과/0 실패/0 스킵이다. 실제 생성 영상 1초에서 중간0.5초 합성 길이와 nle_player_asset 인식 입력을 확인했다. 실제 STT 실행·청취·원본21개 결과로 확대하지 않는다.
- ui-r1 정확한 `BatchCaptionQueueUITests/testQueueLightThemeLargeTextAndLeftToolsOnSimulator`, `testQueueDarkThemeLargeTextAndRightToolsOnSimulator`은 2 실행/0 통과/2 실패/0 스킵이다. 세로 회전 대기에서 실패하여 스타일 검사 완료로 간주하지 않는다. 실패 캡처는 실제 가로 창이며 원인은 미확정이다. 소유 simctl 진단 수집의 600초 대기를 종료했고 진단 수집 미완료를 기록했다.
- 근거: `ios/Reports/COL003I303/`의 package/r1–r5 verdict, xcresult·log, ui-r1-summary/tests/attachments 및 diagnostic-collector-stop.json. 시뮬레이터 합성 입력은 실제 Downloads21개 결과가 아니다.
- OPEN: 단일 편집 클립 재인식 실제 입력, 화면 회전/스타일, 합본 출력·혼합 규격 싱크, 실제21개 원본 대응·저장/재열기·손/청취·외부 편집 툴 왕복. 후보 변경·커밋/푸시·새 TestFlight/iPad 전달은 아직 수행하지 않았다. 기존 OPEN과 도움말/iPhone 보류를 유지한다.
- 합본 경계 추가: 정확한 자식 CMTime 누적·overflow/반올림 거부, mixed-format fit/padding과 오디오 무배속 합성, 기존 SmartCut/flattened MOV 렌더 및 `_cut_XX` 예약을 분리했다. 큐의 개별/합본 선택·native 자식 로딩·저장 상태 연결은 아직 미구현이다.
- combined-r1은 CoreMedia 인자 label 오류로 실행0이었다. r2는8 실행/6 통과/2 실패였다. 음수 source가 기존 mapper에서 먼저 거부되는 오류 분류 기대와 fixture의 AVURLAsset 수명 누락을 구분해 수정했다. r3은8 실행/7 통과/1 실패, r4도8 실행/7 통과/1 실패이며 r4에서 source 준비·합성 성공 뒤 hardwareEncoderUnavailable이 확인됐다. Simulator의 필수 하드웨어 인코더 미확인으로 렌더 정책을 완화하지 않았다.
- combined-r5 최종 xcresult는9 전체/8 통과/0 실패/1 스킵이다. Planner6·Composition2 통과, `CollectionCutCompositionBuilderTests/reencodedCollectionWritesReservedMOVWithRequestedSize()`는 실기기 하드웨어 인코더 전제로 스킵했다. 실제 PCM 구간 source/target 길이·순서·0.9초 합성 시간을 확인했지만 렌더된 오디오 싱크·30분 입력·21개 원본 출력으로 확대하지 않는다.
- 화면 검사 오염 수정: 강제 검사 설정 뒤 사용자 preset이 덮어쓰던 `initialEditorInterfaceUserSettings` 우선순위를 수정했다. 회전 실패 시 requested/device orientation·app frame을 함께 첨부하도록 보강했다. ui-r2 결과는 별도로 판정한다.
- ui-r2 최종 xcresult는2 실행/0 통과/2 실패/0 스킵이다. 두 검사 모두 requested=1/device=1이지만 appFrame=1366×1024로 유지됐다. XCTest 방향 요청 누락과 앱 창의 방향 반영 문제를 구분했으며 앱/scene/Simulator 창의 실제 원인은 아직 OPEN이다. 수정 뒤 캡처에서 큰 글꼴과 요청된 테마 배치가 달라졌지만 회전 이후 스타일 검사를 통과한 것으로 처리하지 않는다. 근거 ui-r2-summary/tests/xcresult와 ui-r2-attachments의 방향 기록·캡처다.
- 출력 연결: 개별/합본/둘 다 선택과 Files 폴더 저장을 연결했다. 최신 편집의 proof-checked 불변 사본을 읽고 LRF 원본을 검증해 대체한다. MOV와 동일 번호 SRT·byte proofs를 per-run journal에 기록한다. 완료된 표시 카드만 대상으로 하며 미완료·삭제된 카드가 자동 포함되지 않는다. 기존 SRT가 있으면 ordinal을 건너뛰며 외부 파일을 덮지 않는다. 취소/자원 만료/메모리/critical thermal은 출력과 기록을 보존한다.
- cut-integration-r1은 SwiftUI memberwise 인자 순서 오류로 컴파일 실패·실행0. 수정 뒤 r2 exact44 실행/44 통과/0 실패/0 스킵(Coordinator35·Planner6·CutExportCoordinator3)이다. 이후 리뷰 수정은 r2 결과에 귀속하지 않는다.
- 리뷰 수정: 소프트 자막과 SRT가 끝·겹침 정규화를 공유하고, 각 자식 길이 안에서 먼저 자른 뒤 합본 offset을 적용한다. 추가 미연결 LRF는 거부하며 영상 편집용 파일의 후속 저장과 컷 입력을 분리했다. cut-review-r1 exact18/18 PASS(CutExportCoordinator5·CollectionStore7·SmartCut6)이며 실제 SmartCut 프레임/오디오 검사는 해당 합성 fixture 범위다.
- 추가 exact `CollectionCutExportCoordinatorTests/childCaptionIsClampedBeforeMovingIntoCombinedTimeline()` 1/1 PASS, `CollectionCutExportCoordinatorTests/iPadPresentationCarriesLiveProgressAndCancelAction()` 1/1 PASS. iPad 환경 상태를 별도 VideoTimelinePanels 패널에 전달하는 경로를 연결했다. 상태 단위 검사는 실제 팝업 조작·물리 화면·21개 렌더·청취 증거가 아니다.
- 증거: `ios/Reports/COL003I303/cut-integration-verdict.json`과 각 cut-integration-r2/cut-review-r1/cut-boundary-r1/cut-ipad-presentation-r1 xcresult·summary·tests·log. `reencoded=false`는 SmartCut 전략이며 부분 GOP까지 비트 동일하다는 뜻이 아니다. 실제21개·혼합 규격 렌더/싱크·Photos 전달·종료 복구·팝업/회전·후보/배포는 OPEN이다. 새 커밋·푸시·설치·업로드는 아직 없다.

## 이전 기록 보존 및 찾아보기

정리 전 전체 1,437행은 `ios/Reports/REV003R302/test-before-cleanup.md`에 보존했다. SHA-256 및 temp 원본은 `tracker-preservation.json`에 있다. Git의 이전 기록도 유지한다. 아래 최신 근거와 같은 ID의 이전 상세·실패를 삭제한 것으로 해석하지 않는다.

| 이전 범위 | 보존 기록에서 찾을 ID/제목 | 주요 근거 위치 |
|---|---|---|
| 큐 구현·20개 실제 처리·실패와 복구 | QUE930F258, QUE001F273/F276/F282, IPD001V281, QUE002S289 | `ios/Reports/QUE930F258/`, `IPD001V281/`, `QUE002S289/` |
| 카드 편집·중복·독립 스크롤·경고 위치 | QUE001E261/R265/S263, SUB001P264 | 같은 ID의 `ios/Reports/` |
| 메뉴/큐 테마·패딩·접힘·이전 배포 | FOP001U274, QUE001U259/U260/U272/U275, REV001R277 | 같은 ID의 `ios/Reports/` |
| 편집·키보드·클립·무음·240Hz/120Hz | Approved integration verification gates, Editor and runtime physical matrix, OPT927P240–P243, CLP929R254, EDX929B255 | 원래 exact selector·후보별 원시 근거를 보존 기록에서 확인 |
| 출력·음성 필터·청취·자원·배경 복구 | Encoded-video export and performance matrix, Voice-filter physical and listening gates | 기존 후보/입력과 신규 검증을 구분 |
| 오래된 후보·실기기 초기화·실패 | IPD002V284, Candidate 168/172/173, Fixed-build project recovery | 하네스 실패·미입증을 제품 PASS로 전환하지 않음 |

## REV003R302 · 다방면 리뷰·3개 리팩토링·후속 배포

- 초기 상태: main HEAD `0bfb5e84cb80f5c68ef80bdebfdfa7c5c0159175`, freshly fetched upstream/main 대비 12 ahead. 기존 dirty 9경로를 `source-before-review.patch`로 보존하고 원본·큐·.kiro를 변경하지 않았다.
- 리뷰 수정: 큐 실패 재시도를 메인 시작과 같은 전역 실행 가드로 연결했다. 스마트 컷은 timelineFPS와 sourceFPS를 분리하고 정확한 유리수 길이 비교로 retime을 거부한다. 비정상/매우 큰 FPS의 정수 변환을 제한하고 정상 관찰 주기는 유지했다.
- 리팩토링 3개: 순수 큐 배치와 길이/FPS 표시를 기존 TaptionCoreEngine 패키지로 추출하고 앱 어댑터로 연결했다. 공용 Special/큐 셀 시각 modifier는 제스처·키보드 상태를 소유하지 않는다. 새 패키지나 의존성 리비전은 추가하지 않았다.
- 공개 source API 계약은 01.25.00이며 기존 frozen XCFramework 01.18.00은 그대로다. 엔진 tag/바이너리 배포는 이번 요청에 포함하지 않는다.
- 패키지 r1: exact 13 실행/12 통과/1 실패. 소유자 정책은 29.97fps→관찰30Hz인데 기존 public expectation은60이었다. 정책 소유자 검사/화면120Hz 계약과 대조해 기대를 수정했으며 첫 실패를 보존했다.
- 패키지 r2: 3 suites의 exact 18 실행/18 통과/0 실패/0 스킵/0 missing, exit0. `package-verdict-r2.json`과 `package-tests-r2.log`에 이름별 근거를 보존했다. Swift Testing이 XML을 생성하지 않아 console 이름/집계로 판정했으며 없는 XML을 증거로 쓰지 않는다.
- 앱 focused r1: package typealias를 사용하는 ContentView의 defining module import 누락으로 컴파일 실패, exit65, 검사 실행0. 해당 호출 소유자 3개에 명시 import를 추가했고 `focused-r1.xcresult/log`를 보존했다. Xcode 27 의존성 비호환으로 분류하지 않는다.
- 앱 focused r2: xcresult exact50 실행/50 통과/0 실패/0 스킵/0 missing, exit0. Coordinator32·layout7·SmartCut6·Special3·engine import2를 모두 확인했다. `focused-r2-verdict.json`의 source-freeze-r3 22개 해시가 일치하고 최소50 zero gate PASS다.
- 후보 동결: 기능 검증 뒤 버전4소유자를 00.02.64 (268)로 함께 변경했다. checkpoint와 배포 게이트는 후속 실제 결과로 추가한다.
- 버전 체크포인트: exact `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 1 실행/1 통과/0 실패/0 스킵/0 missing, exit0·min1 gate PASS. candidate-freeze 25개 해시는 일치한다. 최종 유효 검사는 패키지18 + 앱50 + checkpoint1 =69/69 PASS이며 최초 실패/미실행은 별도 보존했다.
- main source commit `a75dd9c4305be91ac7e4ad3e7729ec8d6df69496`를 기존12개 로컬 커밋과 함께 origin/main에push했다. freshly fetched upstream과 같고 clean이었다. 실제 main protected=false/checks0/Actions0, Ruleset 조회403은 권한 미충족으로 보존했다. 보호를 우회하지 않았다. 최종 증거 문서도 별도 커밋·푸시한다.
- Archive/export exit0·서명 검증 PASS, IPA136,817,968바이트. archive와IPA의TaptionBuildProvenance.plist가 clean source 전체SHA와 일치한다. Xcode27 Swift5/Lifetimes/sandbox/regex 실제 인자를 보존했다. 성공 archive 중RuntimeKit exit0/no-output 진단은 원시로그에 남겼으며 별도 재시도나 소스 패치를 하지 않았다.
- Upload exit0, build ID`b10a9105-a0b8-4a10-a7a7-a31d838e4413`, processing VALID. Internal GET에268 포함·테스터1명, 실제 그룹 빌드 화면268 ‘테스트 중’·그룹 테스터 화면1명·268상세 Internal1/테스터1을 확인했다. 영어/한국어 테스트 내용을 직접 작성해readback했다. 수동 관계추가API422는 보존했고 실제 그룹/API/UI 포함을 별도 판정했다. 테스터의 마지막 클라이언트 설치는257이며268 클라이언트 설치로 주장하지 않는다.
- Canonical Debug build/sign·devicectl install/launch와 registry268/00.02.64/builtByDeveloper=true PASS. 실제 도움말 세부 버전의268/전체SHA/CoreEngine01.25.00도 일치한다. 이 버전 readback은 도움말28개 기능 검증이 아니다.
- Physical host exact`RemoteControlUITests/testRemoteControlSession()`1 실행/1 통과/0 실패/0 스킵,exit0,min1 gate PASS. 재사용 runner와 실제268 앱을 구분했다. 명령별 launch/메뉴/스크린샷/종료와 raw xcresult를 보존했다. 이는 큐20개/성능 제품 테스트1건으로 확대하지 않는다.
- 실제 가로·빈 편집기에서 일반 파일 열기/프로젝트/영상 출력 메뉴를 캡처했다. 첫 프로젝트 탭은 파일 메뉴 바깥 탭으로 닫기만 수행했고 명시 close→project 탭의r2가 실제 프로젝트 메뉴다. 세 메뉴 명령 행의x32pt/마지막y904pt 및 공통16pt leading/menu clearance를 대조했다. AX 외곽 stroke1pt를 논리 패딩과 구분한다. 큐 하위/회전/키보드·새 큐 카드 조합은OPEN이다.
- 원래 큐9575DD42-1DB0-4DD6-93A0-7A5F75FDBA73의 설치/관측 전후 전체 JSON은152,733바이트·SHA59fbaa2405137556efbeeedd7e104ac30e0744a7c34aa8b2b00e0e00f34e295e로 동일하다. stopped/표시0/보관20이며 이번 후보의 재처리 결과로 사용하지 않는다.
- Temp/test 이전 전체와해시를 보존한 뒤 현재 색인/OPEN으로 정리했다. REV 전달 항목과 proven-complete reference만 제거하고 미입증 항목은 보존했다. COL003F295의21개 모음·편집 유지·개별/합본·프록시/원본·외부 회수 확정 요구를 ACTION_ITEMS에 연결했다. 새 채팅 프롬프트는temp상단에 있다.
- 원시/요약 근거:`ios/Reports/REV003R302/summary.md`, `distribution-verdict.json`, `physical-delivery-verdict.json`, `handoff/00.02.64-268-20261003T050452Z/summary.md`. package scratch의 이번 실행 소유 build만swift package clean으로 정리했다. 원본/완료 결과/.kiro/다른lock·캐시는 보존했다.
- OPEN: COL003F295 구현과21개 실제 원본; 새 portrait/Special/큰OS글꼴·짧은 창의 큐 화면; 원본MP4/AUDI_A6/20분Photos·외부 바이트·청취·120Hz/240Hz·메모리/발열/만료; TestFlight 클라이언트268 설치. 도움말/iPhone 보류는 유지한다.

## 최근 작업의 근거

## UIP002A286 · UI 여백 점검 및 영역 캡처

- 범위: 현재260 시뮬레이터. Help 및 Phone 디렉터리를 제외한 UI330 Swift 파일의 padding400곳은 정적 목록이며 모든 화면 PASS를 뜻하지 않는다. Reports/UIP002A286/padding-inventory.json에 경로/행을 보존했다. 기존 QUE002V285의 큐 화면20장 및 새 settings/analysis/style-text/style-background/video-info/frame-jump 정상 화면을 대조했다.
- 캡처: simctl terminate/launch/io를 직렬 실행했다. 첫7장은 시작 화면/애니메이션으로 판정에서 제외했다. 대기 후 ready PNG를 직접 확인했다. style-export-ready는 실제 텍스트 탭이므로 출력 메뉴 증거가 아니다. 이번 실행은 XCUITest가 아니며 새 named-test PASS를 주장하지 않는다.
- 관찰1: 세로 좁은 큐 패널은 상단 경계부터 제목까지 약185pt 공백이 보인다. 좁은 viewport의 양방향 ScrollView·고정300pt expandedContent 및 내부 높이 제약이 조사 대상이며 정확한 원인은 미확정이다. issue-queue-top-gap.png.
- 관찰2: 프레임 입력 행은 고정168pt 값 영역으로 왼쪽 약16pt/오른쪽 약68pt 여백을 보여 숫자패드 전체 폭과 정렬이 다르다. VideoTimelinePopupViews.swift의 입력 HStack 및 FrameJumpValueDisplayView.frame(width:168,height:44)이 근거다. 기능 실패가 아닌 정렬 검토 사항이다. issue-frame-input.png.
- 관찰3: 설정 본문과 footer 사이 약60pt 이상의 공백이 나타난다. EditorSettingsPopupView.swift의 Spacer(minLength:0)·고정 panelSize 및 footerSupplementalInset으로 의도된 footer 고정 배치다. 패딩 오류로 확정하지 않고 밀도 검토 후보로 기록한다. review-settings-footer.png.
- 제외: 큐 카드 수평10/수직8, 큐 추가3pt, 자막 행 좌10/우1+scrollbar clearance, 분석 카드2pt clipping 여유, 스타일 하단 scroll inset은 근거 있는 차이로 오류 목록에 넣지 않았다. 원본 PNG와 crop-index.json의 픽셀 좌표를 보존했다.
- OPEN: 미관측 메뉴/다른 설정 탭/스크롤 하단/전체 테마 조합. 도움말 및 실기기/iPhone 보류 유지. 앱 소스·버전·큐 처리 결과는 수정하지 않았다.

### UIP002A286 · 수정 및 확대 점검 결과 (2026-10-02)

- 위의 초기 관찰은 수정 전 단계다. 최종 수정 소유자는 BatchCaptionQueuePanelView.swift, EditorSettingsPopupView.swift, VideoTimelinePopupViews.swift의 3개뿐이며 기존 릴리스 노트/UITest 변경을 보존했다.
- 큐: 좁은 양방향 ScrollView의 작은 콘텐츠가 가운데 정렬되는 원인을 상단 정렬 anchor로 수정했다. 좁다는 이유만으로 short viewport를 적용하던 조건을 실제 높이 조건으로 제한하고 긴 세로 패널의 내부 높이를 명시해 목록이 빈 영역을 채우게 했다. 짧은 화면의 스크롤과 144pt 목록은 유지한다.
- 프레임 입력: 고정168pt 대신 최소168pt/가용 폭 확장으로 숫자패드와 좌우 정렬을 맞췄다. 설정: 본문 최대 높이 제한과 중간 Spacer를 제거하고 본문이 고정 footer까지 차지하도록 했다. 하단 버튼 높이/보충 inset은 유지했다.
- 빌드: fix-build는 build에 test 전용 enableCodeCoverage 인수를 준 실행 오류(exit64)로 컴파일 전 실패했다. 해당 인수 제거 후 fix-build-r2는 exit0/BUILD SUCCEEDED다. 최종 큐 높이 수정까지 포함한 final-queue.xcresult의 빌드 및 테스트도 성공했다. 모든 Xcode 실행은 소유자 build lock과 Xcode27 Swift5/Lifetimes 호환 플래그를 사용했다.
- 확대 관측: RemoteControlUITests/testRemoteControlSession()은 ui-audit.xcresult에서 executed1/passed1이다. 이는 명령 러너 완료이며 전체 화면 검증 PASS를 뜻하지 않는다. 메인, 불러오기/큐 불러오기, 프로젝트/출력 메뉴, 설정5탭과 하단, 분석5탭, 스타일3탭/테두리/그림자, 정보/프레임 입력, 자막 분할/병합, 메모와 재생 위치 메뉴를 실제 열고 JPEG58장을 보존했다. 이 감사 실행은 최종 큐 높이 변경 전이며 나머지 두 수정 소유자는 최종과 같다.
- 감사 한계: 초기/전환 중 빈 캡처, 잘못된 autoCaption 탭 요청, 열리지 않은 클립 전환은 통과 증거에서 제외했다. auto_caption 탭은 올바른 식별자로 재관측했다. 폰트 추가는 시스템 Files 선택기이며 앱 스타일 검증과 구분했다. 시뮬레이터 음성 입력은 실기기 요구 화면이라 OPEN이다. 의도된 행/그룹 여백과 scrollbar clearance는 변경하지 않았다. 관측 범위에서 추가 확정 패딩 오류는 없었다.
- 최종 집중 검증: final-queue.xcresult의 BatchCaptionQueueUITests/testQueueDarkThemeLargeTextAndRightToolsOnSimulator() 및 BatchCaptionQueueUITests/testQueueLightThemeLargeTextAndLeftToolsOnSimulator() 정확한 두 selector가 모두 Passed다. executed2/passed2/failed0/skipped0, zero-execution min2 gate PASS. 큰 앱 글꼴/밝은·어두운 테마/좌우 도구/가로·세로/실제 가로 스크롤/버튼 높이·터치/접기·펼치기/컨트롤 비겹침을 확인했고 첨부62개 중 화면20장을 보존했다. 큐 세로 목록이 상단부터 아래까지 채워지는 실제 최종 캡처를 확인했다.
- 보존: 소유한 시뮬레이터 큐55F1EBDB-13DB-44C2-8277-6D37A687C0FC의 전후 전체 JSON 동일과 current.txt 동일을 확인했다. 큐 실행을 시작하지 않았다. 감사의 편집 조작은 전용 fixture이며 모든 편집기 설정 불변을 주장하지 않는다. final-source-hashes.json의 3개 파일 hash가 최종 소스와 일치한다. 버전260의 미커밋 수정이며 실기기 설치/배포 증거가 아니다.
- 수정 영역 크롭: fixed-queue-region.png, fixed-frame-region.png, fixed-settings-region.png. 원본과 픽셀 좌표는 fix-crop-index.json, 결과는 fix-verdict.json, 정확한 테스트 구조는 final-queue-tests.json과 final-queue-summary.json에 보존했다.
- OPEN: 미관측 상태/전체 테마·Dynamic Type 조합, 클립 전환 화면과 실기기 음성 화면. 도움말 제외, iPhone/실기기 보류 및 기존 실제 기기 OPEN을 유지한다.

## IPD002I287 · iPad 설치 후보 준비

- 대표님이 로컬 main 커밋 후 설치를 승인했다. UIP002A286 최종 소스와 관련 테스트/문서를 보존해00.02.57/261 후보를 동결한다. 기존2개 큐 테스트 PASS는 행동 수정 증거이며 새 버전의 named checkpoint 실행은 별도다. 설치·실행·readback 결과는 Reports/IPD002I287/에 기록한다.

### IPD002I287 · 설치 결과

- 로컬 후보 커밋0faf0b018e5fdff1ac76b61e57500d6ded73c936, clean main에서 canonical build_xcode27_device.sh 실행. 공용 owner lock, Swift5/Lifetimes 플래그 유지. BUILD SUCCEEDED/exit0, 서명 완료. 버전/문서 검사 PASS.
- iPad00008112-000964980E45401E에 devicectl 무선 설치 및 실행 성공. 설치 앱 목록 readback00.02.57/261. 산출물 TaptionBuildProvenance.plist의 전체 SHA가 후보와 일치한다. 설치된 SHA의 실제 화면 readback은 미실행이며 산출물 provenance와 구분한다.
- 교체 전후 current.txt와 해당 큐 전체 JSON 동일. 원본/결과 삭제와 큐 실행·UI 테스트는 하지 않았다. 기존 실기기 OPEN 유지. 증거 Reports/IPD002I287/{candidate-source,built-provenance,install,launch,apps-after,verdict}.json 및 device-build.log.
- 푸시/업로드 없음. 설치 기록의 후속 문서 커밋은 설치된 앱 소스 SHA가 아니다.

## UIX002S288 · 파일 열기 메뉴 스타일

- IMG_0836/IMG_0837을 PNG로 변환해 실제 메뉴 비교. ProjectMenuPopupView의 header/Divider/command row/outer chrome 토큰을 BatchCaptionQueueImportMenuView에 적용했다. 내부 section padding/chrome와 하단 취소 행을 제거하고 기존 cancel 식별자를 header X에 유지했다. open/source 두 모드의 실행 콜백은 유지했다. 실제 렌더/빌드/기기 설치는 미실행이며 사진과 동일한 시각 결과 PASS를 주장하지 않는다.

### UIX002S288 · 실제 시뮬레이터 메뉴 검증

- QUE002S289/focused-r2.xcresult의 testFileAndQueueImportMenusStayBottomLeadingAndCancelOnSimulator() 및 testImportMenuOutsideTapOwnsVideoSubtitleAndTimelineOnSimulator() 모두 PASS다. title/icon/X/divider/flat command rows의 실제 캡처를 확인했다. 파일→큐 입력 전환·X/바깥 닫기·실제 플레이어/자막/타임라인 입력 회귀를 검사했다. UI 2/2와 이미지15개를 보존했으며 iPad 실제 화면은 별도다.

## QUE002S289 · 최신 메인 설정과 결과 보존

- 모든 시작/재개/실패 재시도/자동 복귀에 composition의 latestSettings callback을 연결했다. 명시적으로 전달한 설정이 우선하며 한 실행에서는 고정한다. 이전 job 설정의 SHA256 지문을 선택되지 않은 legacy 항목에도 남겨 새 job 설정으로 잘못 귀속하지 않는다.
- 설정이 달라진 선택된 미완료 항목만 단계/proof를 무효화하고 별도 artifactRevisionID 디렉터리에서 재처리한다. schema1 기존 경로/기록을 읽으며 완료 항목은 변경하지 않는다. 이름과 이전 내부 체크포인트/SRT/MOV/Photos receipt를 보존한다. 검증한 이전 전달 proof와 목적지 현재 바이트가 동일할 때만 외부 파일을 원자 교체한다. 사용자 변경/다른 파일 및 손상된 소스는 실패 대조군으로 확인했다.
- focused.xcresult/exit65는 새 테스트 #expect 안의 throwing expression 컴파일 오류로 실행 전 중단됐다. 값을 미리 계산한 뒤 focused-r2.xcresult는65 실행·65 통과·0 실패·0 스킵이다. 정확한 selector readback: Coordinator27, Store29, Worker3, CombinedPipeline4, 메뉴UI2. 새 회귀6개·UI2개 missing0; min65 zero gate PASS. selector-readback.json 및 menu-attachments/manifest.json 보존.
- 새 버전262의 TaptionTests/versionMatchesCurrentReleaseCheckpoint()는 version-262.xcresult에서1 실행/통과,0 실패/스킵이다. 정적 version/docs 검사와 별도 증거다. 합계66 실행/통과이며 실제 음성 엔진/실기기 성능/원본 출력 결과를 뜻하지 않는다.
- 변경 소유자는 ContentView, 큐 Job/Store/Coordinator/ProcessingAdapter/Panel/ImportMenu, 관련 Coordinator/Store tests 및 버전4개/doc owners다. 공개 프로젝트 형식·원본 FPS/미디어를 변경하지 않았다. 후보 commit/build/install 결과는 후속 증거로 기록한다.

## ALL002E290 · temp 전체 실행 범위와 선행 조건

- 도움말/iPhone/TestFlight를 보류하고 iPad·공통 작업을 진행한다. 첫 목록41개 ID와 분류를 QUE002S289/temp-item-inventory.json에 보존했다. 과거 후보/완료 수치는 역사 증거이며 현재 후보 실행으로 사용하지 않는다.
- 원본 LRF20/0085와 AUDI_A6/기준 SRT/Photos 프로젝트는 대표님 선택·위치 답변을 요청했다. Downloads의 깊이2 및 현재 마운트 볼륨에서는 Mac 원본을 찾지 못했다. 없는 자료로 실제 품질/출력/스마트 컷/장시간/성능을 통과 처리하지 않는다.
- 위상 보존 v2 실험의 보존 CSV406건은 수치 판정24 PASS/382 REPORT_ONLY/0 FAIL이다. 이전 미달3건 기록과 구분하며 현재 원본·현재 후보의 청취 판정은 OPEN이다. 기존 비교 음원은 ALL922P002/webrtc-phase-v2-analysis/level5-listening에 보존돼 있다.

### QUE002S289 · 후보262 실제 설치·화면·큐 설정

- 로컬 main 후보는 `3063133ca259d1ad950e0360b95bfaf5f4848b8a`,00.02.58(262)다. canonical Xcode27 device build·서명·무선 설치·실행·앱 목록 버전 readback을 완료했고 실제 버전 상세에서 전체 SHA가 일치했다. administrative 버전 조회는 도움말 기능 검증이 아니다. candidate-source.json, runner-provenance.json, physical-source-identity.txt/jpg 참고. 푸시/업로드 없음.
- 실제 큐는 fresh job9575DD42-1DB0-4DD6-93A0-7A5F75FDBA73,LRF0074~0093 원본20개/총6726.3887초다. 과거258의 실패5개 job을 주입/복원하지 않았다. 실제 Start→활성 Pause 화면과 진행을 확인했다. 처음4개는 filter OFF의 완료3/음성없음1이고, Pause/Stop 후 메인 filter ON으로 재개할 때 완료4개의 전체 JSON/예약 이름/proof는 동일하며 미완료16개만 새 설정 지문·artifactRevisionID를 받았다. 물리 시작·정지·재개는 response/shot/신규 queue JSON을 대조했다. physical-settings-verdict.json 참고.
- 완료0076을 독립 편집본으로 연 뒤에도 큐는 실행 중 ON 스냅샷을 유지했다. Settings 앱 전환에서 시스템 중단/paused+resumeOnForeground=true, 복귀에서 running을 확인했다. 완료 카드 재열기로 메인 필터는 OFF가 되었으므로 복귀 실행은 최신 OFF 설정으로 미완료 항목을 새 세대로 처리했다. 따라서 복귀 전후 동일 설정이라고 주장하지 않는다. 완료6개는 보존됐다. queue-before/during/after-background-262.json 참고. GPU 백그라운드 지속·실제 만료·앱 종료 복구는 OPEN이다.
- 첫 physical-262 러너는 잘못된 array drag 좌표가0,0으로 처리돼 상단 다른 앱 복귀 링크를 눌렀고 이후 snapshot timeout으로 끝났다. 앱 크래시 증거가 아니다. 드라이버를 dictionary 좌표로 바꿨다. SwiftUI isHittable=false 요소의 element-relative 탭이 재개 상태를 바꾸지 않은 관측은 통과로 쓰지 않았고, 관측한 global frame/실제 중심 좌표의 Pause→Resume→Pause 전환을 확인했다. 좁은 portrait의 toggle은 outer horizontal scroll로 노출한 후 조작했다. 드라이버 기대 실패와 제품 실패를 구분한다.
- 실제 LRF0076/51행의 큐·자막 독립 스크롤 PASS: 큐 직접 스크롤 때 subtitle row records/좌표가 동일하고, subtitle 직접 스크롤 때 queue row records/좌표가 동일하다. 양쪽 직접 스크롤은 각자의 행을 바꿨다. actual screen sequence와 physical-independent-scroll-verdict.json 보존. iPhone/다른 레이아웃·손 체감까지 확장하지 않는다.
- 내부 첫4개 출력 SRT4/MOV3의 SHA·크기 일치, 무음 빈 SRT/MOV 생략, MOV 원본 길이 오차1프레임 이내·sparse VFR PTS↔SRT 경계 PASS. Apple 디코더 첫6개 변화 프레임의 실제 transparent/nonzero alpha3/3 PASS, 불투명 대조군은 투명 검사를 실패했고 +5초 길이 대조군도 실패했다. source CFR 프레임 수와 sparse MOV sample count/FPS를 동일하다고 주장하지 않는다. retained-first4-output-verdict.json, retained-first3-decoded-alpha.json 참고. 외부 Files/Photos bytes와 원본 독립 해시는 OPEN이다.
- 0078은 실제745.876초 오디오의 WebRTC→Clear Voice 결합 처리·VAD/STT/컷/SRT/MOV 저장까지 완료했다. 파생ALAC28,588,234bytes의 해시가 manifest와 일치, 입력/출력 sampleCount35,802,048·길이 동일·출력 clipping0이다. 원본 hash는 앱 보고값이며 독립 Mac before/after 해시가 아니다. original-78-filter-verdict.json 참고. Photos20분/0085 언어·청취/원본 비교 음원은 별도 OPEN이다.
- 7.38MB 로그 readback은90초 전송 예산에서 성공했다. 먼저 실패한60초 socket-closed의0bytes는 오류 부재 증거로 쓰지 않는다. 같은 automation session D647680F-5E94-4F75-9B0E-5BF6C16E0E5E의 관측 RSS 최대417,366,016bytes/footprint374,392,608bytes, 기록된 thermal nominal을 보존했다. 이는 기록된 구간의 표본이며 전체 STT peak/CPU/발열·경고 없음·240Hz/120Hz 통과가 아니다. app-progress-262-r2.jsonl, observed-runtime-resource-summary.json 참고.

### UIX002S288 · 실제 iPad 메뉴 스타일 완료

- 후보262에서 파일 메뉴와 프로젝트 메뉴를 직접 캡처해 공통 header icon/title/X/Divider/command rows/chrome·폭300pt·공통 패딩/테마를 확인했다. 파일 행268×44pt와 프로젝트 행269×45pt의 AX stroke 차이를 포함해 동일 토큰 사용을 확인했으며 서로 다른 행 수의 bitmap 동일성을 주장하지 않는다. 실제 파일 X 닫기 뒤 해당 식별자의 부재를 확인했다. physical-file-menu/project-menu/r2, file-style-reopen-response.json 참고. 파일→큐 mode 전환은 집중 simulator의 exact2 selectors에서 PASS이며, 실제 실행 중 queue import 전환은 잠금 때문에 진행하지 않았다. 스타일 요청은 완료하고 temp.md에서 제거한다.


### QUE002S289 · 실제20개 종료·실패만 재시도·중복

- 첫 순회는 완료15/무음3/실패2(0085/0086)였다. 현재 메인 Large Multilingual/자동언어/VAD ON/컷 OFF/filter OFF로 실패2개만 재시도해 완료17/무음3/실패0으로 종료했다. 성공18개 전체 기록/원본20개 ID는 불변이고 실패2개만 새 설정 지문/세대를 받았다. 두 실패는 이전 출력 이름 예약이 없었으므로 재시도 성공 후 처음 예약했다. 재시도 시작의 활성 Pause·화면/JSON과 실제 완료를 대조했다. 기존 컷ON 일반 STT 실패 원인은 로그 회전으로 미확정이며 컷OFF 성공으로 닫지 않는다. physical-failed-only-retry-terminal-verdict.json 참고.
- 최종 내부 SRT20/MOV17의 SHA/크기 일치, 무음3 빈 SRT/MOV 생략, MOV17 길이·프레임·source nominal FPS 정합과 Apple 실제 샘플 decoded alpha17/17을 확인했다. strict cue boundary는14/17 PASS였고 나머지3 MOV의7 경계는 같은 문장이 정확히 이어진 중간 경계였다. renderer의 lastAppendedSignature는 동일 시각 내용을 유지하므로 새 sample이 없어도 정상이며 실제 표시 변화 경계17/17 PASS다. 원 strict 결과와 보완 판정을 모두 보존했다. sparse VFR avg/Apple nominal fps가 source29.97과 같다는 주장은 하지 않는다. retained-all-successful-output-verdict.json/decoded-alpha.json, retained-visible-boundary-verdict.json 참고. 외부 목적지/원본 bytes·청취는 OPEN.
- 실제0085는8.3083초 VAD speech에서 en/raw confidence−0.164462, 시스템 hint ko-KR·요청 언어 없음·detected 적용으로 영어119개를 생성했다.0086은0.9009초/ko·한국어36개다. raw score는 확률로 표시하지 않았다.0085 실제 원본 청취와 감지 구간 대조가 없어 오판 여부/수정은 OPEN이다. app-retry-terminal.events.json과 SRT 보존.
- 실제 Files에서0085를 재선택해 취소/중복 제외에서 기존20개 기록 불변, 포함에서 새ready1개/기존20개 불변을 확인했다. 새1C34DC9E-57A1-4004-BEA4-67F8E9043A88은 종료 복구용 검증 항목이다. 원본/완료 카드 삭제를 수행하지 않았다. physical-duplicate-triad-verdict.json 참고. Photos·가져오기 경쟁은 OPEN.
- r3 physical-262-r3.xcresult: RemoteControlUITests/testRemoteControlSession() exact1 실행/통과,0 실패/스킵. 명령 러너 종료/자체 build lock 해제 확인. r1은 잘못된 드라이버 좌표/다른 앱 snapshot, r2는 작은 diagnostic isHittable 활성점 오류로 실패했다. r3 PASS는 개별 관측된 제품 기준만 지지한다. physical-r3-summary/tests.json 참고.
- 실제 한국어 키 탭 한→Undo→하→ㅎ→원문 복원과 keyboard498pt/editing1 유지 스크럽을 확인했다. marked-range 직접 판정·10회 진입/닫기·합치기/팝업·손/캐럿은 OPEN이다. physical-korean-undo-verdict.json 및 캡처 보존.
- 복구용 추가 항목은 Start/활성 Pause 후 Settings 앱 전환에서도 running이었으므로 paused/true로 기록하지 않았다. 실제 screenshot으로 Settings foreground를 확인했다. 허가된 앱 종료 복구 시험으로PID1437을 종료하고 Taption 프로세스 부재, 저장된 running/unfinished1·원래20개 기록을 보존했다. controlled-termination.json, queue-after-controlled-termination.json 참고. 종료 후 재개는 새 후보에서 판정한다.

## QUE003R291 · 프로세스 복원 정책 최소 수정

- 이전258 job36786413-E6D0-4424-BE3D-C1B95DF4165C의 readback은 성공15개 전체 기록이 당시와 동일했다. 이전 실패5개는 현재 그 manifest에 없으며 삭제 시점/주체는 입증되지 않았다. 이번 새 job20개/원본 참조와 구분하며, 이전20개 manifest가 모두 그대로라는 주장은 하지 않는다. 이번 실행은 이전 job을 수정/삭제/재시도하지 않았다. older-258-job-preservation-verdict.json 참고.

- cold-restore-green.xcresult는57 실행/통과·0 실패/스킵, Coordinator27/Store30 exact selectors missing0이다. 새 coldRestorationDisarmsForegroundResumeWithoutChangingResults(phase:)의 paused/stopped 두 argument도 PASS다. 기존 running 복원·설정만 변경 미실행 selectors도 확인했다. version-263.xcresult의 TaptionTests/versionMatchesCurrentReleaseCheckpoint()는1/1 PASS다. 정적 version/document validator PASS. 앱 후보는00.02.59(263)이며 실제 빌드/설치/전체 SHA/복원은 후속 게이트다.

- Store.restore는 running에만 resumeOnForeground=false를 적용해 paused/true 기록의 cold launch 자동 시작을 허용했다. paused/stopped2개 대조군 모두 기존 코드에서 FAIL(cold-restore-red.xcresult/exit65)로 재현했다. 같은 프로세스 복귀와 cold restore를 구분해 항상 플래그를 해제했다. 설정/단계/세대/완료 기록/예약 이름은 변경하지 않는다. Store·StoreTests·FEATURE_BOUNDARIES만 수정했고 물리 러너 종료/락 해제·실제 앱 종료 후 수정했다. 집중 회귀/새 후보/실기기 종료 복구는 후속 결과로 기록한다.
- temp.md는 남은 기준 중심으로298→206줄 정리했다. 원본 상세와 모든 ID를 보존했고 최신 설정 실행이 완료된 QUE002S289의 작업 헤더만 제거했다. 과거 회사 iPad 제외 문구를 현재 승인으로 사용하지 않는다. ios/Reports/ALL002E290/temp-before-consolidation.md 참고.


### QUE003R291 · 263 실제 설치·종료 복구·카드 검증

- 후보00.02.59(263), 로컬 main 소스1da99c0501816697403efd6a8e5c121ff42dfc23에서 canonical device build/signature verify 및 무선 설치·실행 성공. 앱 목록 builtByDeveloper와 실제 버전 상세 화면의263/00.02.59/전체SHA가 일치한다. candidate-source.json, device-263-install/launch/app-readback.json, physical-263-source-identity.txt/jpg와 빌드 provenance를 보존했다. TestFlight 출처가 아니다.
- 종료된262 running 큐의 cold launch는 실제 ‘일시 정지’/활성 Resume 상태였고20초 추가 대기에도 실행되지 않았다. 직접 Resume를 탭한 뒤 새 검증 항목 analyzing과 활성 Pause 전환을 확인했다. Stop 이후 cleanup을 기다려 stopped로 저장된 것을 확인했다. paused/true 물리 기록과 실제 시스템 만료는 별도 OPEN이며 같은 프로세스 자동 복귀를 cold restore와 혼동하지 않는다.
- 추가했던 검증용0085 카드만 위로 이동→원래 순서 복원→제거했다. 버튼 중심이 목록의 잘린 부분에 놓인 첫 MoveDown/Delete는 드라이버 좌표 no-op이며, 목록과 버튼 frame 교집합을 탭해 성공했다. 원래20개 전체 기록은 동일, 완료17/앱 보고 무음3/실패0이다. 원본 영상/완료 출력 삭제 없음. physical-recovery-and-card-verdict.json 참고. 남은 항목0개인데 Resume가 enabled인 실제 UI 코너케이스를 QUE003C292로 분리했다.
- 실제0085 완료 카드에서 경고5회 반복 위치683,93,332,43 동일, 세로 편집기 범위 안에 있었다. 기존 iPad 정책은 가로로 편집기 바깥1pt에 표시하는 것이다. 재생6초 후 경고 없는 다른 행으로 이동하면 안내창이 사라졌다. physical-263-warning-position-verdict.json은 이 한 경고/정지 반복만 지지하며 긴 경고·스크롤/회전 전체 조합의 PASS가 아니다.
- 실제0085 편집 중 왕복 스크럽10회 모두 keyboard498pt/editing1 및 편집 필드를 유지했다. 진입/닫기10회도 closed keyboard0/editing0→open498/editing1이었다. physical-263-keyboard-scrub-verdict.json, physical-263-keyboard-open-close-verdict.json과 매회 화면/AX 보존. 실제 한글 marked range/병합 뒤 캐럿·손 체감과4.167ms/8.333ms 예산은 별도 OPEN이다.
- 가로→세로→가로 화면을 캡처했다. 기본 어두운 테마의 전환 관측이며 전체 테마/글꼴/컨트롤 이동 조합이 아니다. physical-263-portrait-editor 및 landscape-restored.txt/jpg 참고.
- physical-263.xcresult: 정확한 RemoteControlUITests/testRemoteControlSession() executed1/passed1/failed0/skipped0. 명령 러너 정상 quit/exec94506 exit0/자체 build lock 해제 확인. unchanged260 명령 호스트와 실제263 앱 소스를 구분한다. 이 count는 제품 동작 전체를 한 개 테스트로 통과시킨 의미가 아니다.
- 증거 루트: ios/Reports/QUE003R291/. 독립 원본/외부 저장 바이트·0085 청취·20분 Photos·AUDI_A6·실제 시스템 만료·Debug/Release 성능·전체 peak 메모리/발열은 OPEN.


## QUE003C292 · terminal 큐 실행 버튼 최소 수정

- 실제263에서 remaining0/completed17/noSpeech3인데 ‘이어하기’ enabled=true를 AX/화면으로 재현했다. 기존 canResume는 paused/stopped 단계만 확인했다. 시작 처리도 남은0개 검사 전 settingsFingerprint를 채워 실제 실행하지 않는 실패 카드의 기록을 바꿨다.
- terminal-action-red.xcresult의 terminalOnlyQueuesCannotResumeOrMutateOnStart(phase:) exact1 실패/paused·stopped2 argument8 issues를 기존 코드에서 확인했다. ‘완료/무음/실패만’ 세 상태의 canResume와 실패 카드 metadata 불변 대조군이다. zero execution이 아니다.
- Coordinator의 캐시 remainingCount로 Start/Resume 가능 조건을 판단하고, 시작은 retryFailed에 따라 처리 대상이 없으면 설정/체크포인트 변경 전에 반환한다. Panel은 canStart로 시작을 비활성화한다. 실패만 재시도는 failedCount로 별도 허용한다. 원본·프로젝트 형식·STT/렌더 엔진 변경 없음.
- terminal-action-green.xcresult는29 exact selectors executed/passed,0 failed/skipped,missing0이다. 새 terminalOnlyQueuesCannotResumeOrMutateOnStart(phase:)와 removingLastPendingCardDisablesResumeAndNewImportEnablesStart()를 포함하며 기존 순차/일시정지/설정 세대·실패만 재시도·완료 결과 보존을 확인했다. min29 zero-execution gate PASS.
- 소스 동결 후00.02.60(264) 새 후보를 지정했다. version-264.xcresult의 TaptionTests/versionMatchesCurrentReleaseCheckpoint() exact1/1 PASS,0 failed/skipped,min1 gate PASS. 정적 version/document validator와 임시 TEMP TRACE0건 확인. 실제 설치/전체 SHA/terminal 버튼 상태는 후속 게이트로 기록한다. 증거 ios/Reports/QUE003C292/.


### QUE003C292 · 264 실제 전달·메뉴·화면 조합

- 로컬 main511ee324dcb3d8a27f3b18d8cd58bbc04511f55e의00.02.60(264)를 canonical wrapper/서명 확인 후 무선 설치·실행했다. bundleVersion264/builtByDeveloper 및 실제 버전 상세의 전체 SHA 일치. 남은0개 큐 시작 disabled/Resume 부재, 설치 전후·UI/레이아웃 후 전체queue JSON 불변. 완료17/앱 보고 무음3/실패0은262 엔진 결과를 보존한 것이다. candidate-source.json/delivery-verdict.json/physical-264-source-identity.txt/jpg 참고.
- physical-264.xcresult와 physical-264-layout.xcresult 각각 RemoteControlUITests/testRemoteControlSession() exact1 실행/통과,0 실패/스킵. unchanged260 명령 호스트와264 앱을 구분한다. quit/exit0/lock 해제. 제품 관측을 러너 count와 분리한다.
- 실제 일반 파일→큐 사진/파일/폴더 하단 메뉴 전환·가로/세로·취소 후 부재를 캡처했다. 원본 선택/추가/출력 삭제 없음. native picker/iPhone은 OPEN.
- 기본 가로/세로 접힌 큐chrome54pt와 transportchrome54pt 일치/비겹침. AX64pt는 양쪽5pt 바깥 패딩 포함; negative overlap 대조군 거부. physical-264-collapse-layout-verdict.json 참고.
- 앱 글꼴+5/rose-paper·blue 가로·세로4조합 actions44pt/동일 중심행/비겹침. 좁은 폭은 가로 스크롤로 접기 버튼 노출·동작 확인. OS Dynamic Type/모든 테마/배율은 OPEN. 원래blue/−2 복원과 전체queue JSON 불변. theme-layout/style-restoration-verdict.json 참고.
- Special 좌/우·transport 상/하·회전6관측에서 큐 반대편/비겹침. 전체 맞춤에서 실제 삭제 disabled,8s 직후 Editing enabled. 이후 Settings/회전 뒤 final Fit0%/Read only여서 줌까지 원복됐다는 로컬 assertion 실패. 원인/기대 정책은 OPEN이며 원시 AX/화면 보존. physical-264-move-zoom-verdict.json은 배치 복원과 즉시 줌 복원만 통과한다.

## QUE003C293 · 메인 모두 시작의 공통 실행 조건

- 실제264 남은0개에서 표 시작 disabled인데 button.auto_caption_menu.start enabled=true. 실행하지 않고 main-start-before.txt/jpg/verdict에 음성 대조군 보존. main-start-before.xcresult host exact1/1,0 실패/스킵.
- duplicate-resume-red.xcresult exact duplicateConfirmationDisablesResumeWithoutChangingQueue() 실행1/실패1/issue1을 기존 소스에서 재현했다. Coordinator.canResume가 task/import/foreground-open/duplicate/stop 전제를 확인하고 canStartOrResume를 메인 환경/Popup/ContentView 어댑터에 전달한다. 설정/키보드/클립 변경 이전에 거부하며 엔진 변경 없음.
- main-start-green.xcresult Coordinator30/AutoCaptionCombinedQueuePipeline4 exact34 실행/통과,0 실패/스킵/missing. 최신 설정/실패만 재시도/결과 보존 포함; min34 gate PASS. main-start-selector-readback.json에 정확한 selector 보존.
- 소스 동결 후00.02.61(265) 버전4소유자 지정. checkpoint/설치/전체 SHA/두 시작 disabled·큐 기록 불변은 후속 게이트. 증거 ios/Reports/QUE003C293/.

- version-265.xcresult의 TaptionTests/versionMatchesCurrentReleaseCheckpoint() exact1 실행/통과,0 실패/스킵. min1 gate 및 version/document validator PASS. 소스34건과 합쳐 실행35/통과35이며 설치/화면 게이트는 별도다.


### QUE003C293 · 265 실제 전달·후보 식별 보정·검증 완료

- 로컬 main273276da7d3101a136da1d3e405f5a573bbd5dda의00.02.61(265), clean canonical device build/서명/expanded Swift5·Lifetimes·sandbox bypass·regex 인자 확인. AppBuildProvenance.commit_sha 및 실제 r2 UI 런 시작/끝의 전체 SHA/버전 일치. 최종 apps.bundleVersion265/builtByDeveloper와 launch readback 보존. delivery-verdict.json 참고. 이후 문서 커밋을 설치 앱 SHA로 주장하지 않는다.
- 초기 physical-265.xctestrun은 UITargetAppPath만 새 앱으로 지정했지만 DependentProductPaths에 남은260 Taption.app이 설치265를 덮어썼다. 실제 화면00.02.56(260)/8b7365f21bee18665e9b3ebaf3dfd8dccf345d93으로 확인했다. host는 exact1/1 PASS이나 candidate admission FAIL이며 제품 판정 제외다. wrong-app-finish로 quit/lock 해제 후 의존 앱 경로를 canonical265로 바꾸고 같은 후보를 재설치했다. Source 변경/새 후보 증가 없음; 원래 queue 전체 JSON 불변. physical-265-precondition-error.json과 r1 원시 기록 보존.
- **귀속 보정:** 위에264로 표기했던 layout-only/main-start-before의 런은 같은 이전 의존 경로가 있고 그 런 안의 실제 전체 SHA readback이 없다. 설치했다는 이유만으로264 제품 증거로 사용하지 않는다. 기존 실제264 source-identity/install 증거는 별도로 유효하지만 새 테스트 런을 자동으로 인증하지 않는다. 이전 기하/줌 관측·원 assertion 실패는 원시 사실로 보존하고 현재 후보 판정은 r2의 실제265 증거로 대체한다. 이전264 소스의 canStartCombinedRun에 eligible guard가 없었던 것은 소스 확인 사실이며 실제264 UI 관측과 구분한다.
- physical-265-r2.xcresult: RemoteControlUITests/testRemoteControlSession() exact executed1/passed1/failed0/skipped0,min1 gate PASS. 명령 host260 재사용과 실제 앱265를 구분했다. Python 제품 assertion/readback과 단순 host count를 분리한다. quit/exec79376 exit0/own lock 해제 확인.
- 실제265 remaining0의 표 Start disabled/Resume 부재, Main All Start disabled. 버튼을 눌러 작업을 실행하지 않았다. 전후 queue 전체 JSON 동일·완료17/앱 보고 무음3/실패0·표시6/보관14. 이는262 엔진 결과 보존이며265에서20개 재실행한 결과가 아니다. physical-265-r2-product-verdict.json 참고.
- 완료0085를 다시 열어 실제 영상1280×720/29.97fps/9:20와 waveform53769peaks/8levels를 확인했다. 원본 및 출력 삭제 없음. 직접 영상/SRT의 단일/큐 비교·외부 바이트 판정이 아니다.
- 실제265 한국어·앱 글꼴+5/rose-paper·blue ×가로/세로4조합은 actions44pt/같은 중심행/큐·transport 비겹침. font 값의 실제 '+5'를 숫자로 확인했으며 처음 '5' 문자열 비교 오류는 드라이버 오류였다. 추가 탭 없이 저장했고 종료 전blue/−2로 복원했다. theme-layout-verdict.json/font-value-harness-correction.json 참고. OS Dynamic Type/모든 테마·배율/가독성 손 판정은 OPEN.
- 글꼴+5에서도 가로/세로 collapsed queue54pt=transport chrome54pt(AX64−양쪽5); negative overlap 대조군 거부. 세로 펼치기도 관측. collapsed-layout-verdict.json 참고.
- 실제265에서8s(50%)→설정 열기/닫기/저장→회전6기록, 두 테마/큰 앱 글꼴4기록, transport 상하/Special 좌우·회전6기록 모두 Editing enabled/50% 유지. 큐 반대편/비겹침과 original top/right 복원 확인. settings-rotation-zoom-verdict.json/control-move-verdict.json 참고. 이전 미귀속 런의0% 발생 조작/원인은 미확정이며 현재 후보의 제품 실패로 올리지 않는다.
- 일반 파일→큐 하단 메뉴를 실제 캡처했고 native Files/폴더/Photos를 각각 열고 취소했다. 원본 선택/권한 추가/큐 추가 없음. native 서비스 AX는 wrapper/1pt 취소만 보여 실제 screenshot close X 좌표로 취소했으므로 전체 AX/VoiceOver PASS가 아니다. Photos의 차량 실내20:50 영상이 요청 원본인지 질문했고 선택/전체 인식·필터는 답변 전 OPEN이다.
- 내부 SRT20/MOV17 이전 해시·길이·sparse VFR/실제 sampled alpha 증거는 변경 없는 처리 소유자에서 재사용한다. 이번 후보에서 바이트를 다시 복사한 것으로 주장하지 않는다. Files/Photos 외부 바이트·독립 원본 해시·청취·실제 만료/peak자원·240Hz/120Hz·AUDI_A6/기준SRT·20분Photos·남은 편집 손 판정은 OPEN. C293 완료 항목만 temp.md에서 제거했다.
- 이번 새 소스34 exact 및 checkpoint1은35/35 PASS, 유효 physical command host는1/1 PASS다. r1 host PASS를 여기에 제품 통과로 합산하지 않는다. 도움말/iPhone/푸시/TestFlight는 보류 상태다.

## COL003F295 · 모음 프로젝트·초안 컷 편집의 현재 구조 조사

- 기준: main 0c0eb764f565492d7228ca4ccd740959783eb7a0, 작업 시작 git status clean/ahead8. 새 요청은21개 영상이며 이전 QUE002S289의20개 LRF 실행을 새21개 검증으로 인정하지 않는다. 이번 기록은 소스 확인이며 자동/실기기 테스트를 실행하지 않았다.
- BatchCaptionQueueStore.save/restore는 앱 내부 작업 폴더의 queue.json과 current.txt를 저장·복원한다. editableProjectURL은 항목별 편집 사본을 최초1회 만들고 이후 저장된 편집을 보존한다. 사용자 상위 모음 프로젝트의 저장/열기 manifest 및 자식 목록을 여는 경로는 현재 프로젝트/포맷 소유자에 없다.
- BatchCaptionQueueProcessingAdapter.preview/protectCurrentEditor는 카드 전환 전에 현재 네이티브 프로젝트 저장을 기다린다. run은 유효한 불변 체크포인트 또는 원본에서 처리한다. BatchCaptionQueueCoordinator.start의 성공 항목 제외 조건 때문에 편집한 완료 카드의 선택 재시작은 별도 구현이 필요하다.
- TaptionFCPXMLProjectSaveSnapshot은 subtitles/clips/cutCandidates/speechRanges/speechTimelineAnalysis/settings를 저장한다. 기존 자식 형식을 재사용할 수 있지만 상위 모음의 저장·복원과21개 전체 상태 유지가 입증된 것은 아니다.
- SubtitleBoundarySnapping+ClipTrim에는 자막·컷·플레이헤드·VAD 경계 후보 및 드래그/확정 스냅 정책이 있다. SmartCutVideoExporter는 일반 GOP 복사와 경계 GOP 재인코딩 방식이다. 존재 확인을 실제 오즈모21개의 편집·출력 품질 통과로 처리하지 않는다.
- 조사 당시 대표님께 재시작 범위, 개별/합본 출력, 외부 툴/회수 방식, LRF와촬영 원본MP4 처리 방식4개 선택을 질문했다. 그때 앱 소스 변경은 미실행이었다. 이후 답변은 아래에 기록하며 기능 구현/검증 완료와 구분한다. 당시 후보265·원본/완료 결과·기존 실패 증거는 유지한다.
- 대표님 답변 확정(2026-10-03): 컷 편집 유지/남은 구간 재인식, 개별·합본 출력 선택, LumaFusion/Final Cut의 최종 영상 또는 프로젝트 파일 회수, LRF 편집→촬영 원본MP4에 컷 적용. 질문4개는 해결됐으므로 temp.md의 미답변 질문 목록에서 제거했다. 기능 자체가 구현/검증됐다는 의미는 아니다.
- 설계 반영: 상위 모음은 자식 프로젝트/순서/활성 카드/편집·분석 세대 및 프록시/원본 연결을 보관한다. 선택 재시작은 현재 컷 편집과 최신 메인 자동자막 설정의 스냅샷을 사용한다. 실제 외부 프로젝트 교환 형식과 가져오기 지원 여부, 프록시/원본 시간·프레임 대응은 별도 구현·검증 대상으로 남긴다. 기존 자식 형식/원본과 이전 큐 출력은 보존한다.
- 남은 자료: 실제 촬영 원본MP4 21개와 대응LRF의 기기/폴더 위치를 질문했다. 기존 iPad Downloads의20개LRF 증거를21개 원본 검증으로 재사용하지 않는다. 이번 답변 반영은 temp.md/test.md 문서만 변경하며 추가 앱 소스 변경·빌드·자동 테스트·기기 작업은 수행하지 않았다.
- 답변 기록 검증: validate_documentation.py PASS(61문서·18링크·9스킬·3wrapper), git diff --check PASS. 기존 미커밋 UI 변경과 물리 검증 OPEN을 보존했다.

## QUE003U296 · 큐테이블 카드3개 세로 최적화

- 기준: main0c0eb764f565492d7228ca4ccd740959783eb7a0에서 PanelView 하나의 앱 소스를 변경했다. 이전 COL003F295 temp/test 기록을 보존했다. source-freeze.json/source.patch에 변경 소유자·SHA256·dirty 상태·치수를 보존했다. 앱 후보 버전 변경·커밋·푸시·TestFlight·실기기 설치는 미실행이다.
- 구현: 파일명/상태와 해상도·FPS/길이를 각각 한 줄에 배치했다. 카드의 추가 세로8pt 패딩을 제거하고 공통44pt 터치 높이를 유지한다. 카드3개132pt+행 간격16pt+목록 inset6pt=154pt를 목록 최소 높이로 사용한다. 헤더/버튼 각44pt·19pt 외곽 여백·12pt 섹션 간격을 더한 최소 펼침 높이는304pt다. 작은 viewport의 외부 스크롤에도 이 목록 공간을 적용한다. 버튼 가로 스크롤의 높이는44pt로 고정하고 접힌 패널/위치 소유자는 변경하지 않았다.
- 오류: 카드의 오류 줄은 한 줄로 제한하고 경고 버튼에서 전체 메시지를 여는 popover를 추가했다. 큐 전체 메시지는 헤더 경고 버튼과 목록 하단 전체 텍스트로 남겨 카드 위 공간을 차지하지 않는다. 상세 조작/실패 카드의 실제 화면은 미실행이며 소스·컴파일 확인만 있다.
- 빌드: Xcode27, QUE001E261 Queue iPad(1C966013-1B02-4A53-BAB2-0032BC459AF1/iOS26.5), Debug arm64 시뮬레이터 BUILD SUCCEEDED/exit0. 공유 owner-aware lock·SWIFT_VERSION5·Lifetimes/disable-sandbox/bare-slash-regex·index NO를 사용했다. build.log/build.xcresult/build-exit-code.txt 보존, 종료 후 own lock 해제. named tests/XCUITest는 이번 요청에서 실행하지 않았고 xcresult를 테스트 PASS로 표현하지 않는다.
- 화면: 새 빌드의00.02.61(265) 개발 앱을 시뮬레이터에 설치·fixture 영상8초/SRT3개를 사전 로딩해 기존8개 draft 큐를 표시했다. simulator-after.png에서 A/B/C 카드3개 전체·상단 추가/시작/완료 항목 삭제/취소의 한 줄·transport 비겹침을 직접 확인했다. simulator-before.png는 홈 화면이므로 이전 UI의 A/B 증거가 아니다. sim-queue-before/after.json은 바이트 동일(SHA2560dec2f186dda8e66f320f1060ec5daacdbd535dbe2e9346697fdb2ff000dd371),8개/draft 유지. sim-install/launch 로그와 launch-settings.json에 입력을 기록했다. 실제 오즈모21개 분석 결과가 아니다.
- CUA에서 Simulator 이름/공식 앱 경로 선택 모두 Invalid app이며 UI 조작에 사용 가능한 연결을 얻지 못했다. simctl 설치·launch·스크린샷만 수행했다. 실기기/다른 크기·큰 글꼴·실패 상세·목록 스크롤 조작은 OPEN이다. 기존 큐 처리/저장/원본과 모음 프로젝트 설계에는 변경이 없다.

## LLC003S297 · 스마트 컷 싱크·복사·출력 이름 (2026-10-03)

- 기준: main0c0eb764f565492d7228ca4ccd740959783eb7a0, 원래 엔진의 불변 복사본과 현재 앱 엔진을 같은 Mac에서 실행했다. source-freeze-final.json에 앱4개/테스트 소유자 해시와 selector를 보존했다. Mac 엔진 실행·독립 출력 계측·시뮬레이터·실제 iPad는 서로 다른 게이트다. 증거는 ios/Reports/LLC003S297/summary.md/verdict.json/result-table.csv와 각 원본·출력·JSON·로그에 있다.
- 원인: 원래 H264 B-frame/AAC 입력은 video input 대기 중 준비된 audio input을 공급하지 않아61/157프레임에서 input stalled로 실패했다(59.14초). 압축 트랙 media-time의66.733ms와 표시시간의0을 구분하지 못했고 P-frame 재정렬 지연을 decoder delay로 사용해 유효한 GOP도 전체 인코딩했다. 고친 엔진은 edit mapping·keyframe 지연·이전 GOP reader preroll·준비된 트랙 공급을 사용한다. 경계 encoder는 필요한 경우만 생성한다.
- 오디오: 원래 rate/channel count의 Float32 PCM, 절대 프레임→샘플 경계 반올림, AAC decoder preroll,8192프레임 이하 무음 패딩을 적용했다. 실제 reader 실패를 무음 성공으로 바꾸지 않고 혼합 rate/channel·비선형 edit mapping은 거절한다. 원본 AAC 패킷 복사는 아니며 PCM 파일 용량은 증가한다. 전체 GOP만 바이트 무손실이고 임의 컷 경계 영상은 재인코딩이다.
- 출력76/76: 최대1799.9982초/53946프레임의29.97fps 기준 영상에서48kHz·44.1kHz 각각 매분30개+30컷 연결+순서 변경32개, 짧은 H264/HEVC Main10 B-frame4개, 스테레오/1.25초 지연/3.25초 오디오/무음의 연결 및 전체 복사8개가 통과했다. 모든 유지 프레임 ID/순서·표시 PTS·오디오 샘플 수·신호 지연·누적 드리프트를 독립 FFmpeg/NumPy로 대조했다.68개 펄스 측정의 지연/드리프트0샘플,8개 corner의 오디오 좌우 채널 차이0/무음 트랙 없음이다.
- 복사/속도:48kHz30컷 연결본53406프레임 중51780(96.96%)의 압축 패킷 SHA256이 원본과 같고 timestamp오차<1µs다. 경계1626프레임만 인코딩했다.320×180 Mac 단일 관측은 readiness만 고친 구 엔진24.479초(전체 인코딩/AAC)→현재3.609초(복사/PCM), 양쪽 독립 sync 검사는 통과했다. 이는 무수정 baseline·동일 오디오 압축·iPad/4K 성능 비교가 아니다.
- 계측 음성 대조군: 동일 HEVC 영상에서 오디오만50ms 지연한 negative-control은2205샘플/44.1kHz 오차로 실패했다. 프레임/샘플 수가 같아도 싱크 오류를 검출한다. 반복되는 동일 압축 payload의 원본 PTS 후보를 모두 보관하도록 oracle을 수정한 이전 중간 결과는 최종 판정에서 제외했다.
- 이름/안전: 영상제목_cut_01.mov부터 번호를 영속 예약하고 기존·동시 예약·대소문자 충돌·재시작·금지 문자/UTF8 길이를 검증했다. 기존 출력 경로 거절 시 파일 바이트 보존이 통과했다. 앱 저장 어댑터는 기존 Photos/Files 전달 경로를 사용한다. 실제 외부 저장 충돌/취소 보존은 OPEN이다.
- exact selector5개: exportCopiesWholeGOPsReencodesCutsAndKeepsEveryFrameInOrder(), timelineBuilderMapsHardCutsAndRejectsGaps(), compressedEditMappingPreservesPresentationTimeAndRejectsSpeedChanges(), outputNamesPersistAndNeverOverwriteAnExistingExport(), exportKeepsBFrameOrderAndLosslessAudioAcrossReorderedCuts(). focused-simulator-r5.xcresult/tests.json에서 SmartCutVideoExporterTests의5 executed/passed,0 failed/skipped/missing와 exit0/TEST SUCCEEDED를 확인했다. 마지막 테스트는48/44.1kHz PCM·B-frame 순서/복사·샘플 일치를 포함한다.
- 중간 러너 실패는 보존했다: 최초 fixture 공급 대기 중 중단, r2/diagnostic의24/22샘플 차이는 fixture 영상 timescale600의 반올림, r4의 예외는 테스트 audio input에 금지된 mediaTimeScale 지정이었다. 정밀 영상 timescale+audio 기본 timescale인 r5에서 모두 통과했다. r5의 후속 simctl diagnose 수집 정체만 종료했고 xcodebuild는 정상exit0/유효xcresult로 끝났다. 제품 크래시/통과로 바꾸지 않는다.
- 업스트림: 공식 LosslessCut3.69.0/SmartCut issue와 FFmpeg9.0.2 확인, 참고 문서에 링크·라이선스·선택 이유를 기록했다. 앱에 새 dependency/GPL 코드를 추가하지 않았다.
- 후보 준비: 기존 로컬 main 커밋·iPad 개발 설치 승인으로4개 버전 소유자를00.02.62(266)으로 함께 갱신했다. static version/document/diff 검사는 통과했다. release-checkpoint의 최초 괄호 없는 필터는0실행으로 zero gate FAIL이며 PASS에서 제외했다. 괄호를 유지한 r2 xcresult의 정확한 TaptionTests/versionMatchesCurrentReleaseCheckpoint()는1 executed/passed,0 failed/skipped와 exit0다. focused5/min5와 checkpoint1/min1 zero gate 모두 통과했다. source writer는 동결됐고 공유 lock은 각 실행 후 해제됐다.
- 설치 전 전제 기록: 이전 265는273276da7d3101a136da1d3e405f5a573bbd5dda였다. 외부 FileProvider UUID의 CoreDevice 직접복사는 ContainerLookupErrorDomain7로 실패했고, 이 중간 전제를 원본 없음/제품 오류로 해석하지 않았다. 이후 정상 앱 경로에서 원본을 확보한 아래 결과가 최신 근거다.
- 후보 전달: 깨끗한 로컬 main441cf490c8c84b18656f2a20e7a326b3821cc536을 canonical Xcode27 device wrapper/owner lock으로 빌드(성공·서명), devicectl로 설치했다. 설치 metadata00.02.62/266/com.taption.studio, 실제 도움말 전체 SHA readback을 두 물리 실행에서 확인했다. source.json/candidate-source.json/device-build·install 로그와 final-photo-source-identity.jpg에 근거가 있다. 재사용 260 UI 명령 호스트와 실제 266 AUT를 구분하며 xctestrun의 UITargetAppPath/DependentProductPaths는 266 앱을 가리킨다.
- 실기기 명령 호스트: physical-266.xcresult와 physical-266-photos.xcresult 각각 정확한 RemoteControlUITests/testRemoteControlSession() 1 executed/passed,0 failed/skipped, exit0다. 각 종료 후 own lock 해제, 마지막 quit와 정상 앱 재실행·원래 0085 완료 카드 재열기·원본 16786프레임/135행을 화면 확인했다. 호스트 PASS는 아래 오디오/프레임 계측과 별도다.
- 실제 원본: 앱의 원본 보존 Final Cut media bundle로 Downloads/DJI_20260619150841_0085_D.LRF를 회수했다. 원본497529868 bytes/SHA256 f95999495775f02721aa9b1296e71eadf8b011348934725063b4bbf9b0a7e127, H264 1280×720/30000÷1001fps/16786프레임, AAC48kHz mono다. original-reference.json·zip·probe 보존. LRF 전체 컷 출력 _cut_01.mov(582645270 bytes)과 [15007,16775]→[1805,3585]→[9005,10785]의 _cut_02.mov(196408388 bytes)를 실제 앱에서 만들고 회수했다. 전체 16786/재배열5328프레임, 오디오 샘플 수·지연·드리프트 차이0, 영상 PTS 최대0.334µs/복사 PTS 최대0.667µs다. 압축 패킷 원본 SHA 일치율은100%/97.97%(5220복사·108경계 인코딩). 렌더 시간11.800초/7.532초이며 저장 창·전송·청취 시간은 포함하지 않는다.
- AAC 계측 전제 수정: 처음 raw FFmpeg PCM 비교는 실패했다. 독립 CoreAudio ExtAudioFile의 원본 packet table이 priming2112/valid26883008을 보고했고, Apple 공식 AAC implicit-delay 설명 및 원본 elst/sgpd/sbgp 검사와 일치한다. 이를 출력에 맞춰 추정하지 않고 원본의 재생 기준으로 사용했다. 같은 기준의 CoreAudio/FFmpeg PCM 차이는 최대4.77e-7, 실제 LRF 155개 정규화 상관 기준점의 지연·드리프트0샘플이다. 전체 출력의 끝1450샘플 무음은 실제 음성 끝부터 영상 끝까지의 보존이다. 최초 실패·광범위 lag 진단·독립 디코더·real-lrf-measurements-r2.json을 모두 보존했다. 앱 출력 바이트나 엔진을 이 판정 때문에 변경하지 않았다.
- 실제 LRF oracle 대조군: 10/60/180/300/500초의 원본 기준5곳에서 정상 출력은0샘플, 메모리상50ms 지연을 넣은 대조군은2400샘플로 모두 거부됐다. normalized-lrf-negative-control.json에 기록했으며 제품 입력·출력은 변경하지 않았다. 기존44.1kHz 합성 대조군과 별도인 계측 교정이며 출력 사례 수를 늘리지 않는다.
- 30분 실제 Files→Photos 경로:1799.9982초/53946프레임/320×180/29.97fps/48kHz 생성 입력을 iPad에 제공했다. 정상 FCPXML import로 매분30개의 임의 프레임 컷을 연결(53406프레임/1781.9802초)하고, 실제 Photos 저장·앨범 선택·photos_direct 로드·파일명 LLC003S297-sync30m-48k_cut_01.mov와 PHAsset16A91FA5-2DF5-4F21-9A79-D31CE4D99CC5/L0/001을 확인했다. 첫 출력 렌더31.728초/51780복사·1626경계 인코딩이다. 앨범 선택은 기존 타임라인에 정상 추가돼106812프레임이 되었으며 이 합본을 30분 출력으로 판정하지 않았다. PHAsset 하나만 참조한 별도 검사 프로젝트의 재출력(53406복사·0재인코딩/19.810초)을 controlled Files fallback으로 회수했다. 이 fallback은 XCTestConfigurationFilePath로 유도했으며 실제 사진 권한 실패로 해석하지 않는다.
- 사진 경로 최종 출력: physical/sync30m-from-photos.mov(370581164 bytes/SHA25609e93219b1b4c692205a1db224f192225b3ee5022ecd457c7ba7bef2b89bd945)의 독립 FFmpeg 검사에서 유지 프레임 ID53406개 전체·PTS·85535050 오디오 샘플·888개 펄스 지연/드리프트0, 원래 생성 입력 대비 압축 패킷51780개 SHA 일치(96.96%), Float32 PCM 파형 최대차2.68e-5/RMSE최대2.63e-7을 확인했다. Photos의 저장 전 원본 컨테이너 SHA는 회수하지 못했으므로 원래 생성 입력과 최종 재출력의 대조 범위다. source ID·설정·동작·render/save 이벤트·측정 JSON을 physical/에 보존했다. 외부 Downloads 저장은 화면/완료 callback 성공이며 바이트 readback은 OPEN이다.
- 추가 하네스 전제: UI 러너가 같은 266 앱을 재설치해 Data container UUID가 바뀌었다. 이전 절대 경로 preload가 기존 LRF/번들 fixture를 열었던 시도는 30분 PASS에서 제외하고, copy-to가 보고한 새 실제 경로·파일명·53406프레임을 확인한 r2만 사용했다. 자막0개인 검사 프로젝트의 Final Cut bundle 버튼은 기존 nonempty-caption guard로 반환하므로 Photos 원본 bundle 회수는 미실행이다. 이름 _cut_03.mov의 추가 LRF Photos 저장은 성공했지만 독립 byte/sync 검사 사례 수에 넣지 않는다. 실제 결과/원본/시도 로그를 삭제하지 않았다.
- 보존: stopped 큐20개(visible6/archived14,17 completed/3 app noSpeech/0 failed)의 검사 전후 JSON은 바이트 동일(SHA2569276c70c15cda1e6ad110a296575155d9fb664df8e32852394e88bda0734a602), 모든 ID·설정·artifact proof가 유지됐다. output-names.json에서 LRF1~3, 생성 입력/사진 입력의 번호 예약을 readback했다. 실제 3카드 UI도 확인했으며 QUE003U296의 실패 상세·작은 viewport·큰 글꼴은 OPEN이다.
- 최종 증거: physical/physical-verdict.json·physical-result-table.csv·physical-artifact-manifest.json에 독립 물리 출력3/3, 출력/원본 SHA·오디오 파형 기준2e-4·경로·계측 수·렌더 시간·OPEN을 모았다. 후보의 소스/테스트9개 해시는 동결 기록과 일치한다. 합성76개, 시뮬레이터5개, 버전1개, 실제 명령 호스트 각1개와 물리 출력3개는 합쳐 한 테스트 수로 보고하지 않는다.
- 남은 게이트: 식별되지 않은 촬영 원본 MP4/기존 앨범 원본·외부 Files 바이트/Photos 원본 컨테이너 SHA·실제 취소/실패 보존·청취/손·메모리/발열/백그라운드 만료·4K 및 Debug/Release240Hz/120Hz. 생성 입력의 Photos 성공으로 이전20분50초 원본 필터·AUDI_A6·0085 언어/청취·COL003F295를 닫지 않는다. push/TestFlight는 보류다. app 후보 SHA는441cf490c이며 이후 증거 문서 커밋은 새 앱 후보가 아니다.

## CLP003S298 · 클립 트림과 무음 원본 프레임 동기화 (2026-10-03)

- 입력: 첨부33.762초 녹화와 실제 iPad0075 편집 프로젝트의 읽기 전용 사본. 30000/1001fps·1039프레임, 컷239/410, progressive silence0..<525·1007..<1039. 원본/완료 큐는 변경하지 않는다. ios/Reports/CLP003S298/initial-observation.json·original-0075-editor 참조.
- 로그 범위: automation5176행은2026-10-02T19:52:52Z~10-03T00:28:44Z, input3242행은10-02T17:12:10Z~10-03T00:28:23Z이며 녹화의16:27Z가 없다. iCloud 최신10월1일, device LogPackages 열거도 실패했으므로 해당 과거 오류 로그는 미확보다. 0개 오류/제품 PASS로 계산하지 않는다.
- 원인: NLESubtitleTrimSync.recomputedSubtitles의 isGap 무조건 제외. 소스가 잘려 자막은 이동하지만 무음 길이는 그대로 남아 겹침이 생긴다. registerNLETimelineEdit의 projection-only before도 무음을 제외해 Undo가 소실시켰다.
- 수정: 미디어 안 무음을 원본 프레임으로 재투영/클리핑·삭제하고, 같은 무음의 맞닿은 조각만 합쳐 ID를 보존한다. 실제 타임라인 빈 공간은 연결하지 않는다. Undo before에 명시적 무음을 포함한다. UI 레이아웃·원본 디코드·패키지·프로젝트 형식은 바꾸지 않았다.
- 재현: baseline.xcresult exact5 executed/1 passed/4 failed/0 skipped,exit65. 무음0..<525가0..<115로 줄어야 하는데 유지되는 실패와 소스 구조 Undo 실패를 보존했다. 원본 밖 무음 대조는 통과했다.
- 집중 회귀: focused-r1.xcresult exact11 executed/passed,0 failed/skipped/missing,exit0, min11 zero gate PASS. focused-verdict.json에 모든 selector/기능 소스·테스트 해시가 있다. 앞/뒤 트림·완전 소모·prefix 제거·연속/불연속 무음·원본 밖 무음·자막/VAD·Undo/Redo를 검증했다.
- 후보 사전 검증: release-checkpoint.xcresult의 exact versionMatchesCurrentReleaseCheckpoint()1/1 PASS·0 failed/skipped, 기능 소스4개 해시가 focused 실행과 일치한다. 문서·버전·diff 검사 PASS. 기능 소스 동결 후 기존 로컬 main 커밋·개발 iPad 설치 승인으로00.02.63(267)을 전달했다. 실제 설치/readback/경계 드래그·새 실기기 로그·원본 큐 보존의 신규 증거는 아래에 기록했다. 이전266 증거를 재사용해 닫은 게이트는 없다. 다른 temp 항목/청취/손/성능/상위 모음/TF·푸시는 별도다.

- 실기기 완료 근거 추가: 로컬 main ed21e533fce5aa9f6894122010eff17d935b9b2a의00.02.63(267)을 Xcode27 wrapper로 빌드·서명·설치했고 실제 iPad 상세 버전/빌드/전체 SHA가 일치했다. 첫 앞83프레임 축소에서1039→956, 앞 무음525→442·끝 무음924..<956,8개 행 ID/텍스트/출처가 저장 sidecar와 일치했다. 추가 앞20프레임의956/442↔936/422 Undo/Redo와 뒤40프레임의956/8행↔916/7행 Undo/Redo가 실제 화면에서 통과했다. 모든 관측 overlap0, 실제 영상·파형 표시, 새 nle_clip_adjusted 3건 source_remap/status=ok다.
- 명령 호스트: physical-267.xcresult exact1/0/1/0은 화면 밖 클립 isHittable 판정의 하네스 실패이며 앱 크래시/제품 실패로 분류하지 않는다. 접근 변경 후 physical-267-r2.xcresult exact RemoteControlUITests/testRemoteControlSession()1/1/0/0·exit0·min1 zero gate PASS다. 호스트 PASS와 독립 저장 프레임·화면 판정을 구분한다. 새 프로젝트 Save 뒤 히스토리 정리 이후 Undo와 가상화 클립 준비 wait 실패는 해당 회귀 PASS 근거에서 제외했다.
- 보존: 원래0075 편집 프로젝트34개 파일의 모든 해시와 stopped 큐152,733바이트/SHA59fbaa2405137556efbeeedd7e104ac30e0744a7c34aa8b2b00e0e00f34e295e가 전후 일치한다. 표시0/보관20 현재 상태를 유지했다. 생성 사본·실제 로그·화면·프레임 출력은 ios/Reports/CLP003S298/summary.md와 verdict.json에 보존했다. 원본 LRF는 Files에서 읽었으며 직접 외부 파일 해시는 파일 서비스 lookup 실패로 OPEN이다. 종료 후 일반 환경으로 앱 실행 exit0을 확인했다.
- OPEN 유지: 확장/취소·큐 실행 중 동시 편집·프레임별 화면 지연·손/청취·120Hz/240Hz·메모리/발열, 녹화 시각 과거 로그/검은 프리뷰/헤더 불일치. 기존 temp 게이트와 help/iPhone/push/TestFlight를 닫지 않는다. 뒤따르는 증거 문서 커밋은 새 앱 후보가 아니며 설치 앱 소스 SHA는 ed21e533f다.

## MNU003P299 · 세 하단 메뉴의 패딩 통일 — 소스 수정

- 입력: 대표님이 제공한 IMG_0842/0843/0844.heic를 각각 읽고 PNG 열람본을 ios/Reports/MNU003P299/에 보존했다. 파일 열기·프로젝트·영상 출력 카드의 왼쪽과 하단 메뉴바 위 여백이 요청 범위다.
- 소스 확인: ProjectMenuPopupView와 SubtitleStyleFooterExportPopupView는 container 하단 safe area를 확장한 EditorCanvasView 안에서 같은 ProjectMenuPopupPlacement를 사용한다. 파일 열기 오버레이는 그 확장이 없어 기준 높이가 달랐다. ContentView의 해당 오버레이에만 동일 확장을 적용했다.
- 공통값: 카드 내부/왼쪽16pt, 메뉴바 위 여백16pt(bottomInset=44+16), 명령 행 간격8pt, 헤더/구분선 간격12pt. 영상 출력도 헤더와 명령 목록의 간격을 분리해 이 값을 사용한다. 메뉴 문구·액션·접근성 ID와300pt 폭은 유지한다.
- 정적 확인: git diff --check PASS, validate_documentation.py PASS(61문서·18로컬 링크·9스킬·3wrapper). 최종 변경5경로가 허용 목록과 일치한다.
- 상태: 소스 수정 완료. 이번 요청으로 추가 자동 테스트를 실행하지 않았으며 새 개발 후보 빌드/설치·수정 후 실제 iPad 캡처는 미실행이다. 실제 일반/큐 파일 열기·프로젝트·영상 출력의 여백, 회전/키보드 상태는 OPEN이다. 설치267의 소스 ed21e533f와 이번 미커밋 소스를 구분한다.
- 컴파일 근거 추가: 메뉴 패딩 변경을 포함한 QUE003P300의 Simulator build r2가 exit0/BUILD SUCCEEDED다. MNU 소스2개의 해시도 동결본과 일치한다. 컴파일 통과를 수정 후 실제 패딩 관측으로 해석하지 않는다.

## QUE003P300 · 세로 모드 큐테이블 한 줄 배치

- 입력: 대표님의 세로 화면 첨부1-붙여넣은-이미지-1.jpg를 직접 열람하고 ios/Reports/QUE003P300/user-portrait.jpg로 보존했다. 좁은 왼쪽 영역과 가로 스크롤 뒤로 가려진 버튼·두 줄 카드가 요청 대상이다.
- 구현: 세로 모드는 측정한 재생 컨트롤/특수 버튼 열을 제외한 가장 넓은 영역을 사용하며 펼친 높이는320pt까지다. 헤더의 제목/진행/상태/영상 수, 각 카드의 이름/상태/해상도·FPS/길이/조작은 한 줄이다. 진행 바는 헤더 바로 아래다. 명령과 파일명12pt, 보조 정보9pt이며44pt 터치 높이·19pt 외곽 여백·독립 목록 스크롤을 유지했다. 긴 파일명은 가운데 생략/전체 접근성 텍스트, 오류는 전체 메시지 팝오버로 제공한다.
- 컴파일: simulator-build.log의 r1 exit65는 신규 어댑터의 optional EditorUIMode 접근 오류다. 두 인자를 optional chaining/false 기본값으로 보완한 후 같은 lock/DerivedData/flags의 simulator-build-r2.log는 exit0/BUILD SUCCEEDED다. build-verdict.json의 실제 SwiftDriver 인자에서 Swift5·disable-sandbox·Lifetimes·bare-slash-regex·index store 비활성화를 확인했다. source-freeze-r2.json의 기능 소스5개 해시는 빌드 후에도 일치한다.
- 정적 마무리: 문서 validator PASS(61문서·18링크·9스킬·3wrapper), 버전 validator PASS(00.02.63/267·48의존성·4체크포인트), git diff --check PASS. 기존 MNU 변경을 합친9경로 모두 허용 목록과 일치하며 자체 build lock은 해제됐다.
- 범위: generic build PASS, 테스트 실행0(NOT_RUN). 새 Simulator 화면 조작/캡처와 실기기 설치/화면·회전/좁은 창/접힘·큰 글꼴은 OPEN이다. 설치267 소스 ed21e533f와 미커밋 소스를 구분한다. 기존 큐 처리/저장/원본과 다른 temp 게이트를 변경하거나 완료 처리하지 않았다.

## QUE003S301 · 자막 대기열 사방 여백·스페셜 스타일 축소

- 원인/범위: 대기열의 팝업 배경·목록·카드 테두리 중첩과 큰 조작 박스를 큐 UI 소유자1개에서 줄였다. 기존 미커밋 메뉴/세로 큐 변경과 큐 처리·저장·원본은 보존했다. 이전 QUE003P300 r2 패치를 복원한 해시가 동결 증거와 일치하며 incremental-ui.patch에 이번 UI 변경만 분리했다.
- 구현: 배경/글자색은 Special의 controlIsland palette, 외곽 모서리는 기존 Special cardCornerRadius, 버튼은 같은 얇은 셀 테두리·눌림 accent다. 명령36pt/아이콘28pt·버튼 글꼴12pt, 외부 터치 영역44pt다. 펼친 패널 사방19pt·목록 사방8pt·행 가로8pt/상하2pt·간격4pt를 사용한다. 행48pt×3+간격8pt+목록여백16pt=168pt, 헤더/명령/외곽을 포함한 최소318pt로 세로320pt 안의 공간을 계산했다. 목록/카드의 겹친 테두리와 외곽 팝업 그림자를 제거했으며 실제 세 카드 관측은 별도다.
- 컴파일: generic Simulator build exit0/BUILD SUCCEEDED. ios/Reports/QUE003S301/build-verdict.json의 app SwiftDriver545행에서 Swift5·disable-sandbox·Lifetimes·bare-slash-regex·index store 비활성화를 확인했다. 기능 소스5개 해시 일치와 자체 build lock 해제를 확인했다.
- 정적 문서/버전/diff 검사 PASS(61문서·18링크·9스킬·3wrapper,00.02.63/267·48의존성·4체크포인트). 범위 외 변경 경로0, stage/commit/push/install 없음.
- 제한: 테스트 실행0(NOT_RUN). Simulator/실제 iPad의 테마·회전·접힘·큰 글꼴·터치/독립 스크롤과 설치는 OPEN이다. 현재 설치267 소스 ed21e533f에는 이 미커밋 UI가 포함되지 않는다. 이전 큐/컷/모음 프로젝트 OPEN은 유지한다. 근거 ios/Reports/QUE003S301/summary.md.

## COR004V314 / QUE004R316 / QUE004S315 · 278 실제 재개·원문 roundtrip

- 후보00.02.74(278), source0e299d7233a8d72633e637671209fb0126f302c5. 정상 main push/readback, 원본 지문7/7·버전1/1·canonical Debug/서명/설치/실행·전체SHA UI readback. 실제 Resume 대신 실패만 재시도 후 활성 Pause와 분석35→42%, 완료1/1 및 열기 버튼을 확인했다.
- 기대/현재 지문은 같은 파일명·크기32392801·수정 시각1781846660.0에서 /var와 /private/var 별칭만 다름을 실제 event로 확인했다. 새 비교는 aliases만 허용한다. 동결 설정은277과 같고 fingerprint2dc6d4853dad223b5bdae0f6bbc19fe9f4f8f19eaab7edb610cace875a9a677a이다. 실제 원문6개, 원문SHA b7184638a78b3860ea52bdb57f44ed40d1067f20bc677379fb72bc174e150b1f.
- 내부/모음 native16개 proof와 SRT/MOV, QA 목적지 파일의 바이트 해시가 일치한다. 이전 불변 파일34개를 보존했다. 동일FCPXML 세 체크포인트가 실제 존재하며 출력 단계별 proof는 다르다. 부속 파일 세대가 다른 동일FCPXML의 직접 회귀는 기존 focused-r3 16/16으로 입증했고 실제 최신 설정0075 처리는 완료했다. 두 수정의 기준을 충족해 temp에서 해당 ID만 제거한다.
- 한 단어 유모시입니다→유모씨입니다 수정·확정/추천을 화면 확인. Return/newline 별도 이력 제거 후 단어 텍스트 Undo·Redo가 각각 복원됐다. 원문 자산은 그대로이며 편집 SRT의 해당 단어만 변경되고 타이밍은 같다. 모음의 edits/0 저장·hasUserEdits true/editGeneration2 및 앱 강제 재실행 후 완료 카드 재열기를 확인했다. 새 관찰은 원문 cue1개이며 Undo/Redo/reopen 후 증가하지 않았다. 현재 규칙 적용/단일 Undo·AI/청취 품질은 OPEN.
- 수락 draft를 부모 취소한 뒤 실제 규칙 파일은 없지만 숨김 키2개가 남는 오류를 발견했다(COR004D317). 규칙 (1)은 임시 draft였다. 첫 바깥 탭은 저장 확인을 열어 popup-gone wait가 실패했고, 두 번째 바깥 탭으로 실제 취소했다. 이는 UI host PASS와 구분한다.
- MOV의 실제 AVAssetReader BGRA 디코딩으로 투명 배경/자막 alpha를 확인했다.9 sparse VFR samples, 34.668333s(source34.667967s), native nominalFPS0.259603; ffprobe r_frame_rate는30000/1001이다. 고정 sourceFPS/1039프레임은 통과 처리하지 않는다. 첫 alpha 보고기는 invalid sample duration NaN을 JSON으로 기록하다 실패했고 finite/null 처리한 r2만 유효하다. 앱 크래시가 아니다.
- 목적지는 앱 Documents의 소유 QA 폴더다. 촬영원본 외부 Downloads/Photos·원본20/21·장시간·전환·발열/메모리/240/120Hz는 OPEN. 원래 marker/큐23+보관20/교정738키·기존무시10은 bytes와 SHA를 정확히 복원했고 앱을 안전히 정지했다. 근거 Reports/COR004V314/runtime-278-verdict.json, original-restoration-278-verdict.json, 각 xcresult/원문/출력/화면.

## COR004D317 · 수락 draft의 부모 취소/실패 보존

- 변경은 WordCorrectionNoteEditorViewModel과 AISettingsContractTests/해당 기능 경계다. accepted draft를 로컬 보관하고 성공 저장의 최종 규칙만 숨긴다. 취소/실패/저장 전 삭제는 영속 추천을 숨기지 않는다.
- r1:14전체/8통과/6실패/0스킵. 준비 오류4개는 최초1회 추천을 자동등록 후보API로 조회한 것이고, 나머지2개는 실기기의 Mac 소스파일 접근 전제 실패다. 기존8개의 런타임 통과는 같은 VM 소스로 재사용한다. 올바른 추천API로 준비한 r2는 정확한4개 selector 4/4·실패0/스킵0, source hash/zero gate 일치. 실패 xcresult는 보존했다. 근거 ios/Reports/COR004D317/focused-r2-verdict.json.
- 후보279:00.02.75/앱SHA `3aa807c175eb2b4035348da0e6e5a211de939627`, 클린 main에서 소스 커밋·일반 푸시 후 canonical Xcode27 Debug 빌드/서명·Swift5/sandbox/Lifetimes/regex/indexNO 확장 인자를 확인했다. 정확한 `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 실행1/통과1/실패0/스킵0·zero gate, registry와 실제 도움말 버전/빌드/전체 SHA를 대조했다. 이후 문서 커밋은 설치 앱 소스와 구분한다.
- 실제 취소:278에서 관찰한 원문 자막1건의 유모시입니다→유모씨입니다 추천만 사용하는 작은 가역적 목록으로 실행했다. 화면 규칙0→추천 추가→규칙1/추천 숨김→부모 저장 확인→두 번째 바깥 탭으로 취소/창 닫힘→재열기 규칙0/같은 추천 재표시를 확인했다. 추천 ID의 재생성은 같은 내용 쌍/원문 관찰 ID와 구분한다. 저장 성공·삭제·실패 세부경로는 집중 단위 검사이며 실기기에서 새 규칙을 저장하지 않았다.
- 저장/보존:호스트 종료/락 해제 후 실제 앱을 정지했다. 추천 파일은 투입한 목록과 바이트 동일(SHA256 `235b57da86095d5bc1e0ba002be3bfb9d6405182b20d53cd4fe64aae654968ed`), hiddenCurrentKeys0/원문 관찰1이며 word_correction_note.v1.json은 생성되지 않았다. 원래 marker·stopped23/보관20 큐·교정 집계738개/기존 무시10개를 복원했고279 재실행 뒤에도 세 파일이 원래 바이트와 같다. 원래 큐는 시작하지 않았다. `original-restoration-279-verdict.json`.
- 정확한 UI 호스트:`RemoteControlUITests/testRemoteControlSession()` 실행1/통과1/실패0/스킵0·exit0·zero gate다. 최초 batch의 부모 컨테이너 screen.word_correction_note ID 미노출 조회에서 중단된 후속4개 명령은 통과로 세지 않는다. 이후 실제 자식 컨트롤/규칙 수/추천/확인창/재열기 화면을 별도 대조했다. 호스트1/1과 제품 취소 확인을 구분한다. `physical-279-observation.json` 및 physical/*.txt/*.jpg.
- Mac 파일 계약 대안:17개 소스 조건/54개 현지화 변수와 AI category 키는 호스트 정적 대조가 통과했다. iPad에서 실패한 두 Swift 파일 계약 selector의 PASS로 바꾸지 않는다. 작은 실제 원문 유래 목록의 Cancel은 입증했지만738개 목록 성능·신규279 인식/AI 품질은 이 실험 범위가 아니다.
- GitHub:main의 해당 SHA와 protected=false를 실제 확인했다. effective rules API403은 규칙 부재 증거가 아니며 check-run0/status context0·pending은 CI PASS가 아니다. archive/export/upload/ASC/Internal/TestFlight279는 미실행이다. 이전275 배포 증거와 분리한다.
- 완료/OPEN:COR004D317만 temp.md에서 삭제했다. 부모COR004V314/F310의 현재 규칙 적용/단일 Undo·다중 큐 전환·실제 Apple AI 분류/손·청취·성능과 원래 외부 출력/장시간·전체 원본/음성싱크·자원 게이트는 OPEN이다. 전체 근거 `ios/Reports/COR004D317/delivery-279-verdict.json`.
## ALL005E320 / PRJ005F319 · 전체 잔여 검증 재개·제목 수정

- 기준: main `78ad478a9728ea2267089baea425624d4a1209af`의 깨끗한 상태에서 시작했다. 현재 수정 소스는 아직 후보280 설치본과 다르며 설치·실행·배포 근거가 아니다.
- 범위: temp.md의 요청ID67개를 8개 작업 묶음과 전체 실행/전달로 매핑했다. `ios/Reports/ALL005E320/pending-coverage.json`은 기존 기준과 근거를 보존한 실행 전 OPEN 목록이다. 도움말·두 iPhone을 재개하며 촬영 원본21 MP4 등 없는 자료는 자료 대기로 남긴다. 최종 TestFlight는 필수 원본/손/청취 게이트 후다.
- 원인: FCPXML 적용이 클립과 영상 상태를 교체해도 `primaryMediaDisplayName`은 이전 프로젝트 값이었다. 헤더·최근 목록이 이 값을 우선해 이전 이름을 표시했다. `replaceNLETimeline`은 저장된 선택 클립의 표시 이름도 바꾸므로 현재 `videoState.sourceName`을 프로젝트 제목으로 복사하면 선택 클립에 따라 이름이 달라진다.
- 수정: 타임라인 교체 성공 직후 첫 클립의 이름, 클립이 없으면 열린 프로젝트 파일의 stem을 동기 반영한다. 형식·가져오기 엔진·원본을 변경하지 않았다. 일반 열기·빠른 프레임 사이드카 열기에 이전 제목을 주입하고 첫 클립 이름을 검증하며 오래된 Recent 콜백 검사에도 최종 제목 검증을 추가했다.
- 빌드: 첫 build-for-testing은 위 선택 클립 조건 발견 후 자신의 xcodebuild에 SIGINT를 보내 exit75로 중단했다. 제품 FAIL/PASS가 아니다. 공용 락 해제를 확인하고 보완한 소스로 r2 build-for-testing을 시작했다. 로그/xcresult는 `ios/Reports/PRJ005F319/`에 보존한다. 실제 테스트 실행 수는 아직 0이며 PASS로 처리하지 않는다.
- 문서 검사: validate_documentation.py는61문서·18로컬링크·9repo스킬·3Claude wrapper 통과했다. 소스 빌드·실기기 제목·재열기·최근 목록·취소·새 후보 검증은 OPEN이다.
- 최종281: 앱 소스1057555d402ca0c994bb72a32524bb29116f509c의 clean canonical Debug 빌드·서명·정적 버전 검사, 설치 레지스트리와 실제 도움말00.02.77/281/전체SHA를 확인했다. 집중4개 selector는4 실행/4 통과/0 실패/0 스킵이고 xcresult selector 누락0·zero gate 통과다. RemoteControlUITests/testRemoteControlSession()은 별도로1/1·실패0·스킵0이다.
- 실제 제목: 매번 원래0074를 먼저 열고 저장 목록·네이티브 폴더·정상 전달 파일로 QA0075를 열어 label.video.filename이COR004V314_0075.LRF로 바뀌는 것을 확인했다. 취소는QA제목을 유지하고 최근 목록·재열기도QA이름이 맞았다. 새 managed project_2/project_3의 manifest 각각7/7·원문/SRT 해시가 일치한다.20명령 receipt/92실행op는 화면 판정과 분리하며, 비활성 파일-picker 뒤로가기·비껴간 breadcrumb 탭을 제품 성공으로 세지 않는다.
- 그룹 관찰: 명시적 openCollection은 코드상 archived를 포함한 전체 자식을 펼친다. 큐23개/보관20개가43개/보관0개로 바뀌었지만43개 항목 ID/내용은 모두 동일했다. 자동 앱 복원과 구분하는 기존 설계이며 소스를 수정하지 않았다. 원래 큐를 사전 바이트로 복원하고 앱 설정의 테스트·UI 변경 키를 복원했다. 재실행 후 큐와 앱 설정 readback이 사전과 같다. 가져온 QA project_2/project_3는 보존했다.
- 콘솔: 집중 테스트의AVAudioSession 메인 스레드 경고를 실제 로그에 보존했다. UI host 요약의runtimeWarnings0을 앱 전체 경고 부재로 확대하지 않는다. 성능/자원 게이트는OPEN이다.
- 완료/남음: PRJ005F319만temp.md에서 제거했다. 교정·큐/그룹·편집·Help/iPhone·원본/음질·성능·자원 및 최종배포는OPEN이다. main 로컬 커밋은1057555d4이며 이번 후보의 push/archive/upload/TestFlight는미실행이다. 최종 근거 `ios/Reports/PRJ005F319/delivery-verdict.json`.


## COR005F321 · 교정 다시 적용 접근 경로 복구

- 후보281 실제 화면에서 교정노트만 활성이고 자막학습은 비활성이었다. 기존 다시 적용 버튼은 자막학습 분기에만 있어 접근할 수 없었다. `COR004V314/candidate-281-r1/physical/281-correction-ready.jpg`와 응답에 증거를 보존했다. 첫 명령은 러너 초기화 전 전달돼 삭제되었고 타임아웃했으며 이후 명령은 실제 처리됐다. 러너 실패나 제품 실패로 섞지 않는다. 종료 명령 확인 및 락 해제 후 해당 화면 소유자만 수정했다.
- 기존 카드/문구/콜백을 교정노트에 재사용했다. 공개 API·규칙 저장·비활성 탭 정책은 유지한다.
- Xcode27 build-for-testing PASS. iPad AISettingsContractTests는 정확한14개 실행·12통과·2실패·0스킵, exit65다. 두 실패는 소스와 Language 파일의 Mac 절대경로가 iOS에 없는 NSCocoaErrorDomain260이며 제품 검사 통과로 바꾸지 않는다. Mac 정적 동등 조건72/72는 별도 표면이다. 근거 `ios/Reports/COR005F321/focused-summary.json`, `focused-tests.json`, `mac-static-contracts.json`.
- 후보282를 새로 지정한다. 설치/readback 및 실제 현재 규칙 적용/단일Undo는 OPEN이며 수동 규칙으로 AI 분류 품질을 판정하지 않는다.

- COR005F321 최종: 후보00.02.78(282), 앱 소스84009fbc55ff6cb28b2e1fc6703c80f945529ada의 clean canonical Xcode27 빌드/strict 서명·설치 registry·실제 Help 버전/빌드/전체SHA readback PASS. 실제 저장한 BMW→BMW검증 규칙이0075에 적용되고 한 번의Undo로 원래 문장이 복원됐다. 다른5개 자막과 표시 시간·행ID는 같다. 영속UUID/원본 프레임·실제AI·다중 자식 품질을 이 화면 증거로 닫지 않는다.
- UI r1 호스트1실행/0통과/1실패는 키보드가 닫힌 뒤 Escape 입력의 focus 부재이며 앱 크래시로 해석하지 않는다. 실패 명령의 apply prefix 이후 상태는 r2에서 실제 읽었다. Escape 제거 후 같은 후보 r2의 정확한 RemoteControlUITests/testRemoteControlSession()는1실행/1통과/0실패/0스킵이다. 이전 실패도 보존한다.
- 복원 후 앱 재실행 readback: 원래23 visible/보관20 큐·marker·추천 파일은 바이트 동일. 최근10/그룹3/접근28 기록의 내용·bookmark는 동일하고 첫 항목 ID/lastOpenedAt/lastGrantedAt만 정상 재열기로 갱신됐다. preference 전체 바이트 동일로 주장하지 않는다. 임시 규칙은 UI 삭제/저장으로 제거했고 원래 없었던 규칙 파일은 유효한 빈 rules 파일로 남는다. 원본 파일을 제거하지 않았다. `Reports/COR005F321/restoration-verdict.json`.
- COR005F321만 완료 제거. 상위COR004V314/COR004F310의 영속성·다중자식·AI 품질·손/청취/성능은 OPEN. 촬영원본/대표님판정 전 최종배포 게이트는 유지.


## HRS005F322 · iPhone 대상 판정 전제

- 실제18ProMax OS27.2 Beta, 11Pro OS27.0.1·개발자모드 enabled·paired. 18은 기존275 prefs/추천 파일 보존 후 검증된84009fbc55ff6cb28b2e1fc6703c80f945529ada 바이너리로282 설치/실행 및 registry readback 성공. 11은 기존 앱 없음. 18 current 큐 marker 조회는 파일 없음 오류로 보존하며 큐가 없다고 전체 판정하지 않는다.
- 공용 호스트 iPad 전용 기기군으로 initial test와 CLI-override build 모두 exit70, 실제 테스트0. 앱 크래시/PASS로 해석하지 않는다. 해당 테스트 전용 Debug/Release 기기군을 수정하고 재검증한다. 실제 앱 소스는 변경되지 않아 후보282를 유지한다.

- HRS005F322 후속: 공용 호스트1,2 빌드 성공, 실제18ProMax RemoteControlUITests/testRemoteControlSession()1실행/1통과/0실패/0스킵. 설치 앱84009fbc55ff6cb28b2e1fc6703c80f945529ada/282 실제 Help readback과 세로/가로 홈 파일 메뉴 중앙 탭→Files→취소 확인. prefs 변경0/추천바이트동일. editor footer·큰글꼴·VoiceOver는 OPEN. Reports/ALL005E320/phones/18-verdict.json.
- 11Pro 프로파일 미포함/NoAccounts 실패 후 기존 인증키로 기기 등록/프로파일 갱신 및 canonical-compatible build/strict 서명·설치/실행 성공. 앱 소유자 코드는840과 같고 실제 산출물 provenance는 테스트호스트 수정94338a3197035db510e12bb053c6ae61df30ad4c이며 기존840 산출물로 주장하지 않는다. 별도 scratch에 보관.
- 11Pro XCUITest 초기화가 LocalAuthentication(-4) 인증 취소로 중단. xcresult raw total1/failed1은 runner failure이고 실제 요청 selector 실행0. 대표님 후속‘아이폰11은 패스’로 추가 인증/재시도하지 않고 제외/OPEN이다. 통과한 것으로 처리하지 않는다.

## HLP005F323 · 물리 도움말 신호 경로

- 첫ko welcome physical pilot는 정확한 HelpScreenshotCaptureUITests/testRecordRequestedHelpTutorialClip() 실행1/실패1이나 marker/action 전에 절대 캐시 경로 생성 권한513으로 중단됐다. runner before/after 실제 컨테이너 UUID 변화 확인. 기존 실패/driver/xcresult 보존. Relative cache folder로 해당 테스트 프로세스에서 해석하는 옵션을 추가한다. 앱 소스/버전 변경은 없다. 전체 Help나 실제 MP4 PASS로 처리하지 않는다.
- r2는 수정된 테스트 소스716c2f584로 빌드 성공. 정확한 같은 selector1실행/1통과/0실패/0스킵이며 zero gate도 통과했다. 실제 marker 후 ready/ACK, 한국어 홈→Photos 영상 선택 화면의 before/after 및 영상90/98초 프레임을 직접 확인했다. MP4163.071667초/204프레임 전체 디코드 성공. 원본은 -45도 display matrix/옆으로 된 픽셀과 긴 UI idle 대기가 있어 배포 도움말 영상으로는 OPEN이다. 대상은 com.taption.studio.tests이며 설치된 실제 앱840 소스와 구분한다. Reports/HLP005F323/physical-ko-r2/verdict.json과 원본 xcresult/attachments 보존.
- HRS005F322의 좁은 기기군·iPhone18 호스트/버전 readback 기준은 위 실제1/1 증거로 완료해 temp에서 제거했다. iPhone11은 대표님 보류이며 작은 화면/접근성 품질 통과로 해석하지 않는다.
## QUE005F326 / QUE005F327 · 확장자 선택·전체 삭제·취소 복원

- 소스 상태: 사전 컴파일은 main `2db380cd22ddf7d9ac6b9489c246d2054286a708` 위의 미커밋 변경이었다. 이후 로컬 후보 커밋 `6bc6316ae0c804e4166f5334cf4103f39fae5ae1` / `00.02.81 (285)`으로 고정했다. 기존 배포 `00.02.80 (284)` IPA에는 이번 변경이 없으며 사전 generic 컴파일/후보 실제 실행을 구분한다.
- 원인: 취소 표시가 메모리에만 있고 running 스냅샷은 재실행에서 paused로 복원된다. paused/정리 상태의 공통 전경 잠금이 홈·불러오기·앨범·저장·내보내기·화자·자막 설정·설정을 막는다. 숨긴 대기열의 첫 영상 자동 열기도 별도 잠금 경로다.
- 수정: 내부 per-job `panel-dismissed.json`에 취소를 입력 콜백에서 기록하고 늦은 queue 저장과 분리했다. 명시적 취소는 stopped·자동 재개 해제로 복원한다. 전경 잠금은 숨김과 함께 해제하고 새 실행/큐 변경은 정리가 끝날 때까지 잠근다. 초기 자동 미리보기·늦은 가져오기/그룹 열기/미리보기·재분석의 소유권을 확인하며, 일시 정지는 독립 편집 열기를 취소하지 않는다.
- 큐 변경: 모두 삭제는 원본/완료 결과/프로젝트를 보존하고 실제 작업 종료 후 빈 목록을 저장한다. 외부 그룹 게시 오류도 목록의 빈/숨김 의도를 뒤집지 않는다. 동일 이름의 다른 확장자는 새 입력만 선택하고 기존 카드는 유지한다. LRF/MP4 연결이 자동 제외 근거가 되지 않는다. 선택 완료 뒤 기존 원본 중복 확인을 이어간다.
- 정적 리뷰: 독립 읽기 전용 리뷰가 발견한 queued-only 확장자 선택, clear 중 늦은 입력 롤백, 그룹 목록 게시 후 늦은 자식 열기 경로를 수정했다. 파일/ID와 소유권 검토이며 제품 화면 통과를 뜻하지 않는다.
- 회귀 소스: 기존 취소 테스트에 정리 전 코디네이터 재생성·메뉴 잠금 해제를 추가했다. 새 selector는 `BatchCaptionQueueCoordinatorTests/stopRejectsLateImportAndForegroundOpenWithoutLockingMenus()`, `choosingNewExtensionKeepsExistingCardAndRejectsQueuedOnlyChoice()`, `removeAllWaitsForCancelledWorkerThenPersistsEmptyQueue()`, `BatchCaptionQueueStoreTests/dismissalSurvivesLateRunningSaveAndStoreRecreation()`, `BatchCaptionQueueSourceResolverTests/extensionChoicesGroupCanonicalNamesAndKeepIncomingOrder()`이다. 작성/컴파일과 실제 실행 수를 구분한다.
- 검증: 현지화 재생성/일치·문서61/링크18/스킬9/래퍼3·diff·allowlist 통과, TEMP trace0. Xcode27 generic iOS build-for-testing r2 exit0/TEST BUILD SUCCEEDED, xcresult errors0·warnings436이며 변경 소유자의 경고도 보존한다. 실제 expanded Swift driver의 Swift5·Lifetimes·sandbox 우회·regex·indexNO를 대조했고 동결된 앱/테스트/현지화 해시가 빌드 후 동일하다. r1은 최종 리뷰의 정상 취소 메시지 보완을 위해 패키지 해석 중 자체 중단한 exit75이며 제품 실패나 통과로 세지 않는다. XCTest/Swift Testing **실행0/통과0/실패0/스킵0(NOT_RUN)**이다. 실제 화면·새 후보 설치·재시작·외부 저장·성능은 OPEN이다.
- 근거: `ios/Reports/QUE005F326/scope.json`; 최종 검사는 동일 폴더의 source-freeze·check/build 로그·verdict에 기록한다. 요청 2건의 실제 화면/복구 기준이 남아 temp.md에 유지한다.

## IPD005V328 · 285 설치·집중 회귀와 SD 카드 자동화 전제

- 후보: 깨끗한 main에서 `00.02.81 (285)` / `6bc6316ae0c804e4166f5334cf4103f39fae5ae1`을 로컬 커밋했다. 커밋·소스/설치 구분은 candidate.json에 기록했다. 이번 사이클에서 새 push·TestFlight 업로드는 하지 않았다.
- 실제 집중 회귀: iPad Pro 12.9(6세대)/iPadOS27.0.1의 `focused-r1.xcresult`는 **13실행/13통과/0실패/0스킵**이다. Coordinator10·SourceResolver1·Store1·버전 checkpoint1이며 requested-selectors.json의 정확한 `()` 포함 selector13개가 모두 존재하고 Passed이다. selector-readback과 zero-execution gate(min13)를 별도로 보존했다. 사전 generic 빌드의 NOT_RUN을 실제 실행으로 바꿔 해석하지 않는다.
- 빌드/서명: `build_xcode27_device.sh`의 소유자 lock으로 canonical build exit0. expanded Swift5·Lifetimes·disable-sandbox·bare-slash-regex·index store NO 확인. built-app.json의 버전/빌드/내장 SHA가 후보와 일치하고 codesign deep/strict 검증을 통과했다.
- 설치/실행: devicectl install/launch exit0. 실제 앱 등록은 `com.taption.studio` / `00.02.81` / `285`로 readback했다. 설치에 사용한 서명 번들의 전체 SHA와 앱 목록 버전은 각각 입증했다. 실제 앱 도움말의 전체 SHA와 조작 동작은 아직 OPEN이다.
- UI 자동화: canonical connected runner를 lock·동일 호환 flags·TaptionPhysicalUITests scheme·RemoteControl selector로 실행했다. `physical-r1.xcresult` total1/failed1/passed0/skipped0의 항목은 **러너 초기화 실패**이며 `RemoteControlUITests/testRemoteControlSession()` 자체는 미실행이다. 원인은 `Timed out while enabling automation mode`; 실제 devicectl 캡처에 ‘XCTest 앱을 사용하려면 iPad 암호 입력 / Enable UI Automation’ 인증창을 확인했다. 제품 테스트 실패나 앱 크래시로 계산하지 않는다.
- RC 증거: 최초 명령의 현재 ID가 완료되지 않아 timeout했고, 복사된 rc_out에는 이전283의 다른 ID가 남았다. 이 오래된 response를 이번 화면 실행으로 세지 않았다. actual current selector/응답이 없으므로 SD 카드 선택·2영상 실행·취소·재시작·메뉴8종·모두 삭제·확장자 선택은 미실행/OPEN이다.
- 보존/재개: 기존57개 카드/보관20개 결과의 queue-before/current/preferences를 보관했다. 설치 후 같은 job의 queue.json을 다시 읽어 stopped·카드57/보관20·양쪽 ID와 순서 일치를 확인했다(existing-record-retention.json). 이는 기록 보존이며 원본/출력 바이트 해시 증거는 아니다. 원본·완료 생성물·기존 그룹은 삭제/자동 실행하지 않았다. SD는 Mac의 /Volumes에 마운트되지 않았으므로 iPad Files 화면 선택을 통해 두 영상만 검증한다. 대표님께 기기 직접 암호 인증을 요청했으며 인증 전 동일 UI 실행을 반복하지 않는다. 종료된 자체 러너/드라이버와 해제된 build lock을 확인했다.
- 근거: `ios/Reports/IPD005V328/`의 candidate, focused-r1 summary/tests/selector-readback/zero gate, canonical build/compiler, signing, built-app, install/launch/registry, physical-r1 summary/tests/classification 및 after-ui-initialization-error.png. 기존 장시간 Photos·21개 촬영 원본·청취/손·성능·배포 게이트는 이 결과로 닫지 않는다.

## QUE005V329 · 취소 후 숨김·파일 재추가·상태 복원

- 요청/범위: 대표님의 취소 후 대기열 숨김과 다시 큐에 추가되는지 검증한다. 앱 기능 코드·현지화·버전은 변경하지 않고 코디네이터 테스트3개와 1초/2프레임/무음 MP4 fixture만 추가했다. 동일 바이트를 `.mp4`/`.LRF`로 파일 가져오기에 넣어 실제 메타데이터 읽기와 상태 전환을 확인한다. SD 촬영 원본·인식/출력 품질 증거가 아니다.
- 정확한 실행: `focused-r2.xcresult`는 iPad Pro12.9/iPadOS27.0.1에서 **3실행/3통과/0실패/0스킵**이다. `BatchCaptionQueueCoordinatorTests/cancelledQueueCanImportFilesAgainWithoutStartingAndRetainsExistingItems()`, `cancelledQueueCanImportFilesAgainAfterStoreRecreation()`, `cancelledWorkerRejectsReaddUntilCleanupThenAcceptsSameFile()` 모두 존재/Passed이며 별도 zero gate(min3) 통과했다.
- 결과: 취소 호출 직후 run-loop yield 없이 패널 표시/전경 잠금 해제, 기존 카드/완료 항목·설정 유지, MP4·LRF 두 입력 추가/저장/자동 처리 시작 없음, 두 번째 취소의 숨김·복원 확인. 새 디스크 store/코디네이터에서 취소 숨김을 복원한 뒤 두 입력을 추가하고 다시 재열어 표시/카드가 유지되는 것도 확인했다.
- 대조군: 같은 신규 파일을 취소된 작업의 정리 lease가 남아 있을 때 거부하고, lease 종료 후에는 허용해야 한다. 양쪽 결과가 달라져야 통과하므로 단순 반복 호출 동등성 검사가 아니다. 정리 중에는 새 추가가 잠시 차단되는 계약이며 무조건 즉시 추가 허용으로 설명하지 않는다.
- 빌드 이력: 단위 r1은 새 assertion3개에서 throwing accessor의 try를 누락한 테스트 작성 컴파일 오류로 실행0/NOT_RUN이었다. 함수 결과를 try로 먼저 읽도록 테스트만 수정한 뒤 r2를 실행했다. 실제 앱 오류/제품 회귀로 계산하지 않는다. 소유자 build lock·Swift5/Lifetimes/sandbox/regex/indexNO 유지, 테스트 전용 patch와 최종 source hash 보존.
- 물리 UI: 이전 암호창이 닫힌 실제 preflight-screen을 보고 기존 컴파일된 UI 러너를 test-without-building으로 재사용했다. physical-r2는 자동화 초기화 시간 초과 오류1/통과0/스킵0이며 정확한 RemoteControl selector가 실행되지 않았다. 어떠한 실제 Cancel/파일 선택 명령도 전송하지 않았다. 대표님이 ‘지금은 인증하기 어려움’으로 답해 추가 UI 실행을 하지 않는다. 실제 플로팅 화면/SD 두 영상/콜드 재시작은 OPEN이다.
- 호스트/전달 구분: Taption scheme의 unit xctestrun은 `com.taption.studio` 자체를 host로 쓰고 앱 bundle URL이 교체됐다. 레지스트리는285이며 unit host provenance는 `27505b937541bdaf10d17494283c23980fda254d-dirty`다. 앱 기능 구현/리소스 해시는 기존6bc와 같지만 이 호스트를 원래6bc 클린 설치본으로 설명하지 않는다. 일반 프로세스 launch 후에도 클린 후보 재설치/전체 SHA readback은 다음 물리 전달 게이트로 남긴다.
- 기존 기록: 단위 실행 후 같은 실제 job의57개 카드·보관20개 ID/순서를 다시 읽어 비교한다(existing-record-retention.json). 원본/출력 바이트 해시·외부 저장을 대신 증명하지 않는다. 원본/완료 생성물·기존 큐를 삭제하거나 전체 처리하지 않았다.
- 근거: `ios/Reports/QUE005V329/`의 unit-source-freeze, focused-r1/r2, requested-unit-selectors, selector-readback/zero gate, physical-r2 summary/tests/classification, preflight-screen, unit-host-provenance, installed-registry-after-unit, existing-record-retention. 이전13/13과 이번3/3은 별도 실행으로 기록하고 합쳐 한 xcresult의16통과라고 주장하지 않는다.

### QUE005V329 · 새 요청의 physical-r3

- 대표님의 ‘Xcuitest 실행’ 요청 후 현재 main `057d2a9133448c5852e5d2848413e3b29e9ee7e2`·clean 상태와 다른 Xcode 러너 종료를 확인했다. 동적으로 찾은 iPad Pro12.9/OS27.0.1에 기존 TaptionPhysicalUITests 러너를 소유자 lock·Swift5/Lifetimes/sandbox/regex/indexNO의 test-without-building으로 재사용했다. 앱 기능/버전은 변경하지 않았다.
- 사전 실제 화면은 홈이며 대기열과 인증창이 보이지 않았다. 이를 취소 클릭·재추가·재시작 통과로 계산하지 않는다. XCTest 시작 후 실제 `initialization-screen.png`에 ‘XCTest 앱을 사용하려면 iPad 암호 입력 / Enable UI Automation’이 표시됐다. 63초 후 초기화 시간 초과, xcodebuild exit65다.
- 같은 `physical-r3.xcresult`의 raw counts는 total1/passed0/failed1/skipped0이고 유일한 Test Case는 System Failures의 러너 오류다. 정확한 `TaptionUITests/RemoteControlUITests/testRemoteControlSession()`은 존재하지 않아 **요청 selector 실행0/NOT_RUN**이다. RC 명령0이며 이전 response나 SDK의 ‘Running tests’ 문구를 실행 증거로 사용하지 않는다. 제품 테스트 실패/앱 크래시로 해석하지 않는다.
- 전후 같은 job의57개 카드·보관20개 ID/순서·전체 queue.json SHA256은 동일하고 앱 등록값도 동일하다. 원본/생성물 바이트·외부 저장을 증명하지 않는다. 현재285 단위 호스트의 provenance27505b937541-dirty와 원래 clean6bc 설치본을 계속 구분한다.
- 자체 러너 종료·build lock 해제를 확인했다. 대표님께 기기에서 직접 암호 인증을 다시 요청했으며 인증 완료 전 추가 실행하지 않는다. 실제 취소/두 SD 원본 재추가/콜드 재실행·메뉴/일반 후보 복구/Help 전체 SHA는 OPEN이다.
- 근거: `ios/Reports/QUE005V329/physical-r3/`의 scope, selected-device, preflight-screen, initialization-screen, xcodebuild.log, xcresult-summary/tests, selector-readback, named-selector-summary/zero gate, retention, installed-registry-before/after, verdict.
- 현재 화면 정정: 대표님의 ‘안뜨는데?’ 직후 동적 기기 조회·실제 스크린샷 `after-owner-query.png`를 새로 수집했다. 현재 화면은 iPad 홈이고 인증창이 없다. 기존 러너/lock은 종료됐다. 실패 시점 `initialization-screen.png`를 현재 팝업으로 안내한 시점 오류를 정정하고, 대표님이 기기 앞에서 즉시 인증할 수 있는지 요청했다. 이 읽기 전용 관찰로 새 테스트 실행·인증 완료를 판정하지 않는다.

### QUE005V329 · physical-r4 실제 시작과 첫 취소

- 대표님의 기기 앞 준비 답변 후 같은 러너/앱 구현의 r4를 시작했다. Xcode 로그에 정확한 `RemoteControlUITests/testRemoteControlSession()`의 시작과 실제 Set Up이 존재하고 현재 명령 ID별 응답이 일치한다. 초기화 통과와 최종 테스트 PASS는 구분하며 최종 counts는 종료 후 읽는다.
- 실제 Help의 버전285·전체 source SHA `27505b937541bdaf10d17494283c23980fda254d-dirty`가 단위 호스트 provenance와 일치했다. 원래 clean6bc 일반 설치본으로 설명하지 않는다. `runtime-identity.json`, `commands/r4-version-tree.txt`/jpg 참조.
- 홈의 최근 그룹을 실제 열어 표시된 중지 상태에서 취소를 눌렀다. panel 부재 wait가 성공했고 홈·파일·앨범·저장·영상 출력·음성·자막·설정은 모두 enabled/hittable/normal이었다. 앱 종료/launch 후 panel 부재도 성공했다. 실제 홈/최근 목록·Files 메뉴·대기열로 열기·네이티브 Files picker 전환을 확인했다. 나머지6개 메뉴의 실제 내부 기능이나 처리 중 취소를 이 enabled 증거로 닫지 않는다.
- 그룹 재열기는 기존57 visible+20 archived를77 visible/0 archived로 복원했다. 전체 기존ID는 모두 존재하고 추가ID0, phase stopped/resumeOnForeground false/dismissal marker true다. optional archivedItems 필드가 생략되는 스키마 때문에 첫 기록 스크립트의 직접 키 읽기가 KeyError였고 get(default[])로 증거 집계만 수정했다. 제품 오류로 분류하지 않는다.
- SD 파일 탐색 중 예상 exact DJI_001 폴더를 찾는 RC 명령이4/9단계 뒤 중단됐다. 이 harness/navigation miss 원본 response와 화면을 보존했다. 파일 목록의 트리/화면 식별이 불충분하여 대표님께 실제 SD 영상2개 원본 선택만 요청했다. 자동 UI 조작은 멈춰 있으며 재추가/다시 취소/최종 counts는 OPEN이다. 전체77개 큐 실행 명령을 보내지 않았다.
- 진행 근거: `ios/Reports/QUE005V329/physical-r4/`의 scope, xcodebuild.log, commands의 정확한 ID 응답·단계별 tree/jpg, first-cancel-check, running-proof, native-navigation-miss, retention-after-group-reopen. 런타임 Help SHA readback은 완료했으나 클린 일반 후보 복구는 별도 OPEN이다.

### QUE005V329·QUE005F330 · 두 번째 취소와 SD 입력 구분

- 대표님의 상태 확인 후 기존session54025/소유자PID2852/Xcode 러너 생존을 확인하고 재사용했다. 실제 native picker/확장자/중복 창은 없고 stopped 큐78개가 표시됐다. 기존77개 ID는 모두 남아 있으며 새1개는 SD `System Volume Information/WPSettings.dat`(ready, duration/FPS/width/height0)이다. 유효한 영상2개 재추가가 아니다. 누가 해당 입력을 선택했는지는 입증되지 않았다.
- 실제 취소 버튼을 다시 눌러 panel 부재 wait 성공, 앱 terminate/launch 후 panel 부재도 확인했다. 첫 명령의 expected-absent get은 `ok:false` 때문에 뒤의 관찰을 중단했다. 원본 partial response를 보존하고 별도 gone wait/tree/shot로 미실행 관찰만 보완했다. 이는 제품 오류·최종 XCTest 실패가 아니다.
- `queue-after-second-cancel.json`/dismissal readback: stopped/resumeOnForeground false/panelDismissed true,78 visible/0 archived. 원래77개 ID 전부 존재하며 기존 완료20개의 phase/completedStages/hasProjectSnapshot/movieDelivered/srtDelivered/photosDeliveryAttempted가 동일하고 공통 설정도 동일하다. 원본/출력 바이트 해시·프로젝트 파일 내용 동일까지 증명하지 않는다.
- Files→대기열→Files picker를 실제 다시 열었다. 화면에 `1TB_Card이(가) 비어 있음`이 표시됐으며 SD sidebar 재선택/5초 대기 후에도 해당 문구가 AX에서 존재하고 DCIM은 없었다. SD의 실제 전체 내용이 삭제/소실됐다는 증거는 아니며 파일 제공자/기기 상태와 앱 admission 문제를 구분한다. 대표님께 SD 연결 확인/실제 영상2개 선택을 요청했다.
- 정적 구분: SourceResolver는 PairedFileResolver.isVideoFile로 URL을 필터링하지만 addFiles는 코어 영상 메타데이터가 없더라도 기본0 정보로 ready 참조를 만들 수 있다. Mac의 `.dat` UTType은 dyn/비영상이며 iPad의 등록 타입 판별은 아직 측정하지 않았다. iCloud 미다운로드·접근 실패의 참조 보존 의도를 고려해 원인 확정 없이 메타데이터0 입력을 일괄 삭제하거나 앱 소스를 바꾸지 않았다.
- 기존 러너는 SD 확인 대기로 유지한다. 정확한 RemoteControl selector의 최종 실행/통과/실패/스킵 수는 quit 후 읽는다. 화면 관찰을 최종 xcresult PASS로 바꾸지 않으며 전체 큐를 시작하거나 원본/기존 결과를 삭제하지 않았다.
- 근거: `ios/Reports/QUE005V329/physical-r4/`의 owner-status-observation, queue-after-owner-status, commands/status-second-cancel-cold-response, second-cold-proof-response와 jpg/tree, second-cancel-retention, commands/r4-normal-sd-picker.jpg·r4-sd-root-refresh.jpg·sd-root-refresh-observation-response, interactive-session.json.

### QUE005F331 · SD 선택창 비교·r4 종료

- 대표님의 ‘SD 떴음’ 후 같은 러너를 재사용해 SD root/DCIM/DJI_001과 실제 LRF 이름2개를 확인했다. 이후 현재 chooser가 folder 모드인 관찰도 있었으므로 영상 모드와 구분했다. 올바른 videos 모드로 다시 열어도 앱 DCIM은 IDX/THM/AC006.db, 일반 Files DCIM은 DJI_001이 표시되는 차이가 있었다. 일반 Files/Studio 전환과 실제 picker purpose를 함께 기록했다. 단순 영상 필터 차이로 확정하지 않는다.
- 앱 terminate/launch 후 videos chooser는 DJI_001의 LRF 목록을 다시 표시했다. `DJI_20261003113630_0001_D.LRF`, `DJI_20261003114527_0002_D.LRF`의 실제 AX 이름·두 선택 체크 화면을 보존했다. 검색/확장자 보기 옵션 변경 뒤 나의 iPad로 돌아가 선택이 사라져 ‘열기’가 비활성화됐다. 가져오기 버튼을 강제로 누르지 않았으며 실제 두 영상 admission/분석/출력은 미실행이다. 임시 ‘모든 파일 확장자 보기’는 원래0으로 복원하고 최신 AX readback을 확인했다.
- 안전 종료: chooser 취소·패널 부재·같은 job stopped/resumeOnForeground false·기존78개 ID/설정 동일을 readback한 뒤 quit했다. 같은 physical-r4.xcresult의 정확한 RemoteControlUITests/testRemoteControlSession()은1실행/1통과/0실패/0스킵이다. 실패한 get/부분 명령/선택 초기화 제품 관찰은 별도이며 명령 루프 PASS가 제품 재추가 PASS는 아니다. 소유자PID2852/Xcode 종료·lock 해제를 확인했다.
- 최소 수정: `BatchCaptionQueuePickerView` 초기 폴더/선택 구성의 반복 설정을 제거하고 최신 delegate 콜백만 갱신한다. 탐색 폴더 보존·최신 콜백·목적별 초기 설정3개 집중 테스트를 추가했다. 아직 컴파일/실행되지 않았으므로 소스 수정과 제품 검증을 구분한다. 잘못된 폴더 내용/비영상 URL의 OS 제공자·캐시 원인은 새 소스 실제 비교로 좁힌다.
- 근거: `ios/Reports/QUE005V329/physical-r4/`의 commands/r4-correct-dcim.jpg·r4-native-files-comparison.jpg/txt·r4-cold-video-picker.jpg·r4-two-sd-lrf-selected.jpg·r4-two-selected-before-open.jpg, chosen-sd-inputs, native-view-preference, safe-end-before-picker-fix, xcresult-summary/tests, interactive-session; 수정 범위 `ios/Reports/QUE005F331/scope.json`.

### QUE005F331 · 후보286 집중 검증·정상 설치·선택창 잔여 오류

- 동결/후보: clean main `5b94bdff19b27ab98d07d1d60d703d0c42edabce`, `00.02.82 (286)`. configured upstream fetch 후 HEAD는4ahead/0behind였으며 푸시는 수행하지 않았다. 변경 경로는 scope.json의 승인 목록과 대조했다.
- 집중 실기기: 같은 focused-unit-r1.xcresult에서 `BatchCaptionQueuePickerViewTests/updatesPreserveBrowsedDirectoryAndSelectionMode()`, `updatesUseLatestPickAndCancelCallbacks()`, `fileAndFolderPickersHaveSeparateInitialConfiguration()`, `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 모두 정확히 존재하고4실행/4통과/0실패/0스킵이다. zero-execution gate 최소4도 통과했다. 이전 generic 컴파일의 실행0 및 다른13/3개 회귀와 합산하지 않는다.
- 정상 전달: owner-aware lock의 build_xcode27_device.sh exit0/BUILD SUCCEEDED, expanded Swift5/Lifetimes/disable-sandbox/bare-slash-regex/indexNO 확인. 정상 build에서 테스트 PlugIns가 정리된 서명 번들의 Info.plist와 TaptionBuildProvenance.plist가286/전체SHA5b94와 일치한다. codesign deep/strict, devicectl install/launch/registry exit0 및 실제 Help 버전/빌드/전체SHA readback PASS다. 단위 호스트285와 구분한다.
- 실제 경로 비교: 올바른 videos picker의 첫 DJI_001 목록에서0001_D(74.4MB)·0002_D(690.1MB)의 AX 이름과 화면을 확인했다. SD root에는 DCIM/LOST+FOUND/MISC가 보였다. raw-coordinate/element-coordinate 이동은 나의 iPad로 돌아가거나 기대 파일을 못 찾았고, native element.tap 이동에서도 DCIM 제목 아래 WPSettings/indexerVolumeGuid가 표시됐다. 같은 기기의 일반 Files DCIM은 DJI_001/171개 항목을 표시했다. folder 모드·비어 있는 SD·단순 영상 필터 차이로 확정하지 않는다. RC get 실패로 중단된 부분 명령은 저장했으며 이는 별도의 제품 테스트2실패나 앱 크래시가 아니다.
- 직접 선택 게이트: 대표님이 지금 직접 조작이 어렵다고 답했다. 실제 두 영상의 native Open/유효한 URL·메타데이터·확장자 선택·큐 재추가·분석/출력은 NOT_RUN이다. WPSettings.dat의 기기 UTType 원인과 경로/파일 제공자/자동화 원인 구분은 OPEN이다. 초기 설정 반복 제거의4/4를 이 오류의 전체 해결 증거로 사용하지 않는다.
- 안전 종료/보존: picker 실제 취소→콜드 terminate/launch→패널 부재·Files 버튼 normal/enabled/hittable 확인. 같은 job의 기존78개 ID/순서/전체 항목 기록·공통 설정은 전후 동일하고 신규0개, ready58/noSpeech3/completed17, phase stopped/resumeOnForeground false/panel-dismissed true다. 완료20개 기록 보존이며 원본/출력 바이트 해시나 외부 저장 증거는 아니다. 전체큐는 시작하지 않았다.
- 정확한 UI 결과: quit 후 같은 physical-r1.xcresult의 `TaptionUITests/RemoteControlUITests/testRemoteControlSession()`은1실행/1통과/0실패/0스킵이다. 실제 큐2개 admission PASS와 구분한다. 자체 Xcode PID37834 종료와 build lock 부재를 확인했다. 종료된 session43835를 다시 사용하지 않는다.
- 근거: `ios/Reports/QUE005F331/`의 candidate·focused-selector-readback·zero-execution-gate·normal-build·built-app·installed-registry-readback·runtime-readback; `physical-r1/`의 navigation-observation·commands/sd-source-list.jpg·sd-root.jpg·native-files-now.jpg/txt·native-element-dcim.jpg·safe-after-cold.jpg·queue-before-admission·queue-after-safe-cold·safe-end-retention·xcresult-summary/tests·selector-readback·lock-after·verdict·interactive-session.

### QUE005S332 · SD MISC 출력 기본값 구현·컴파일

- Files SRT 기본값을 앱 Documents/project로 분리하고 MOV는 원본 폴더에 유지했다. Photos MOV는 PhotoKit, 명시적 Photos SRT 폴더는 사용자 override를 유지한다.
- 프로젝트 폴더 부재는 확인 전 작업/폴더 생성을 시작하지 않는다. 취소/Stop과 늦은 확인을 차단하고 선택된 대상만 시작한다. 두 출력 폴더의 이름 충돌을 합쳐 번호를 예약하고 SRT 실제 저장URL을 기록한다.
- generic-r1은 테스트 fixture의 store.rootURL actor 읽기에 await가 없어 컴파일 실패했다. 해당 읽기를 수정한 generic-r2는 build-for-testing 통과, 실행 테스트0이다. 기존 Swift6 경고는 컴파일 오류로 분류하지 않았다.
- 현지화/문서 정적 검사 통과. 실제 iPad Documents/project는 기존 읽기/쓰기 가능 폴더로 확인됐다. 이는 신규 저장이나 실제 MISC 처리 통과 증거가 아니다.
- 후보00.02.83(287) 집중15개/설치/readback/SD 입력 전체 실행·외부 출력 바이트는 OPEN. 기존78개/완료20개 기록과 원본/결과를 보존하고 기존 전체큐는 실행하지 않는다.
- 근거: ios/Reports/QUE005S332/scope.json, project-folder-readback.json, generic-r1/r2.log·exit·xcresult, generic-r2-source-freeze.json.

### QUE005S332 · 후보287 집중15개·실제 SD 경로·입력 대기

- 앱 소스 `402f4b943f98635bb3e2f76025e551fda860c0ce`, 일반 후보00.02.83(287). focused-unit-r1.xcresult의 출력 목적지6개, 프로젝트 폴더 확인4개, 늦은 취소1개, 외부/부분 저장3개, 버전1개가 정확히15실행/15통과/0실패/0스킵이다. 이 결과는 실제 MP4 생성·음질/출력 검증 통과가 아니다.
- canonical 정상 빌드·strict/deep 서명·설치·등록 버전·실제 Help 버전/전체SHA readback를 통과했다. 이후 두 진단 테스트의 임시 호스트와 정상 앱을 구분했고, 진단 종료 후 테스트 플러그인이 없는 동일 클린 일반 후보로 다시 빌드/설치/등록 readback했다.
- 실제 SD root bookmark는 userfsd/FC4AD2D6-3122-372B-BDEB-72661BAA2A06이다. 첫 읽기 진단은 scope start=true에서 root NSCocoa256/POSIX EIO5, MISC NSCocoa256/POSIX EINVAL22였다. Files/앱 선택창의 제목/내용/항목수·SD 표시가 달라지는 화면도 보존했다. 이 관찰만으로 원본 부재나 앱 인식 실패를 확정하지 않았다.
- 두 번째 읽기 진단은 일반 읽기부터 성공했고, NSFileCoordinator 읽기와 같은 목록을 반환했다. MISC 직접/재귀 수집은 AC006.db/IDX/THM·MP40개였다. DCIM/DJI_001에는 MP457개와 LRF57개, MP4 범위 DJI_20261003113630_0001_D.MP4~DJI_20261003163823_0057_D.MP4다. 단독 조정 읽기가 오류를 고쳤다는 인과관계는 입증되지 않았다.
- 정확한 RemoteControlUITests/testRemoteControlSession()는 physical-r1에서1실행/1통과/0실패/0스킵 후 quit/lock 해제됐다. captureGrantedSDDirectoryMetadataForRequestedRun()는 source-probe-r1/r2 각각 별도 xcresult에서1/1이며 진단 기록 수집만 뜻한다. 이3개를 제품 영상 처리 테스트3통과로 합치지 않는다. 임시 테스트 코드는 Reports에 원문/patch/hash를 보존하고 원래 테스트 소스로 복원했다.
- ‘모두 삭제’로 이전 그룹을 보존하고 새 큐로 분리했다. 실제 앱 JSON 대조에서 이전78개 전체 항목·설정·완료/무음20개 기록이 동일했고 새 job8B93826D-8D00-42BF-9E3D-5035FD9F393C는 draft/0개였다. 원본/기존 결과의 실제 바이트 해시는 이 기록 동등성으로 대신하지 않는다.
- 대표님께 실제 DCIM/DJI_001의57개 전체 처리 또는 MISC에 원하는 MP4 준비를 질문했다. 답변 전 generation0/NOT_RUN이며 설정 고정·실제 Start/Pause·모든 결과·원본과 외부 SRT/MOV 해시·FPS/길이/프레임/decoded alpha는 OPEN이다. Photos 저장 및 누락된 실제 project 폴더 UI는 별도 미실행이다.
- 근거: ios/Reports/QUE005S332/candidate.json, focused-selector-readback.json, runtime-readback.json, sd-directory-probe.json, sd-directory-coordinated-probe.json, sd-source-classification.json, safe-final-readback.json, normal-restoration/, source-probe-compiled-test.swift·source-probe-only.patch·freeze, physical-r1/의 commands·queue-retained-old-final·queue-fresh-final·selector readback. 실제 기기 결과로 기존 다른 OPEN을 닫지 않았다.

### PRJ005U333 · 최근 프로젝트 그룹·개별 아이콘 색상 구분

- 원인: 최근 행의 썸네일 기본 아이콘과 종류 배지가 그룹·개별 모두 `accentPrimary`를 사용했다.
- 구현: `HomeRecentProjectRow`에서 그룹은 `palette.infoAccentColor`, 개별은 `palette.mutedText`를 선택해 썸네일 기본 아이콘과 종류 배지에 함께 전달한다. 그룹 기본 아이콘은 `rectangle.stack.fill`, 개별은 `doc.text.fill`이다. 실제 영상 썸네일이 있으면 기존 이미지를 유지하며 종류 배지로 색상 구분이 남는다.
- 범위 대조: `SharedEditorHomeViews.swift`와 `ProjectThumbnailProvider.swift`만 앱 코드가 바뀌었다. 정보 강조색/중립색은 기존 TaptionThemeKit 앱 어댑터로 해석하며 색상 리터럴을 추가하지 않았다. 배지 색상 override와 기본 아이콘 이름은 기본 인자를 가지므로 프로젝트 열기 및 다른 썸네일 호출의 기본 표현을 유지한다. 행 크기·패딩·선택 강조·프로젝트 저장/열기 동작은 바뀌지 않았다.
- 검증 구분: 소스 diff·호출/기본값 대조, `git diff --check`와 문서 검사(61개 Markdown/18개 링크/9개 스킬/3개 래퍼) 통과. 테스트 실행0, Xcode 빌드0, 신규 설치0이며 실제 화면·테마 조합은 미검증이다. 현재 iPad의 일반287/앱SHA402f4b943f98635bb3e2f76025e551fda860c0ce에는 이 미커밋 UI 변경이 포함되지 않는다. 구현 항목은 temp.md에서 제거하고 기존 SD 입력 답변·실기기 OPEN은 유지한다.

### QUE005S332 / QUE005F334 · 57개 승인·287 추가 정체·수정 컴파일

- 대표님이 실제 DCIM/DJI_001의 MP457개 전체 처리를 승인했다. 정상 설치287/전체SHA402f4b943f98635bb3e2f76025e551fda860c0ce를 registry와 실제 Help에서 다시 확인했다. 이전78개 큐와 새draft/0개를 읽고 보존했다.
- 실제 SD 폴더 선택창은 DCIM 제목과 MISC 내용이 어긋나거나 Downloads로 전환되는 화면이 남았다. SD 루트를 펼쳐 DJI_001을 직접 선택하면 실제 DJI 영상 목록을 볼 수 있었다. 이 관측으로 이전 선택창 오류의 원인을 확정하거나 수정 완료로 표시하지 않았다.
- 루트 및 DJI_001 추가 뒤 폴더 접근 참조는 갱신됐지만 항목0개였고 후속 추가는 열리지 않았다. 소스상 addFiles는 모든 항목의 AVAsset 메타데이터/원본 비교가 끝나야 한 번에 추가하며 이 읽기에 시간 제한이 없었다. 정확히 어느 파일/AV 단계가 정체했는지는 구버전 로그로 미입증이다.
- 빈 큐와 이전 기록을 보존한 채 가져오기를 앱 재실행으로 중단하고 실제 runner quit/exit0·자체lock 해제를 확인했다. 같은 physical-r2.xcresult의 정확한 RemoteControlUITests/testRemoteControlSession()은1실행/1통과/0실패/0스킵이며 제품 입력/생성 통과와 구분한다.
- QUE005F334는 전용 admission AVAsset 읽기에5초 제한·cancelLoading과 파일별 시작/완료·소요·취소 기록을 추가한다. 미확인 메타데이터는 실제 processing adapter가 원본을 열고 길이/FPS를 검증하는 기존 경로로 재확인한다. 정상/미확인/시간 초과/외부 취소 집중 검사를 추가했다.
- generic-r1 build-for-testing 컴파일은 exit0, 실행 테스트0이다. 새 후보288 집중 검사·일반 설치·57개 actual Start와 생성/저장 결과는 아직 미실행이다. 원본과 기존 완료 출력은 삭제하지 않았다.
- 근거: `ios/Reports/QUE005S332/physical-r2/`의 identity-details, 폴더 화면, queue-before/after-dji-import·panel-after-dji-import, stop-import-and-runner, xcresult-summary/tests; `ios/Reports/QUE005F334/`의 source-scope·previous-ui-verdict·generic-r1.log/xcresult/exit.

### QUE005F334 / QUE005S332 · 후보288 집중10/10·일반 설치·SD 입력 미입증

- 로컬 main 앱 소스 `bd56f61e6d3790472cde631f2f0f50302ca615dc`, 후보 `00.02.84 (288)`. 새 push/TestFlight 업로드는 수행하지 않았다.
- 같은 focused-unit-r1.xcresult에서 요청한 정확한 selector10개를 모두 찾았다. 메타데이터 정상/미확인/시간 초과/호출자 취소4개, 큐 취소 후 재추가·스토어 재생성·늦은 가져오기 차단·선택 순서·중복 취소5개, 버전 checkpoint1개가10실행/10통과/0실패/0스킵이다. `ios/Reports/QUE005F334/focused-selector-readback.json`에 각각의 전체 selector와 결과가 있다. 취소를 수용하는 테스트 입력의 결과이며 실제 SD AVAsset 응답 시간 검증으로 대신하지 않는다.
- 소유자 lock의 일반 개발 빌드 exit0, 서명·테스트 플러그인 부재·설치·launch·등록00.02.84/288을 확인했다. 실제 Help 전체SHA도 위 앱 소스와 일치한다. 재사용253 UI 명령 러너 버전을 정상288 앱 버전과 구분한다. 근거 `QUE005F334/normal-install/`, `QUE005S332/physical-r3/commands/version-288.txt`.
- 앱 폴더 선택창에서 SD 위치로 전환되지 않는 동안 iCloud 전환은 됐다. 기본 Files 앱을 별도로 활성화하고 실제 SD sidebar cell→DCIM cell을 눌렀다. SD root에는 DCIM/LOST+FOUND/MISC가 보였지만 DCIM 아래 WPSettings·IndexerVolumeGuid가 표시됐다. 이전 직접 디렉터리 읽기의 MP457개와 현재 화면이 다르며, 앱 선택창만의 오류나 SD 하드웨어 결함으로 원인을 확정하지 않는다. SD 재연결을 요청했고 답변 대기 중이다.
- physical-r3.xcresult의 정확한 `TaptionUITests/RemoteControlUITests/testRemoteControlSession()`은1실행/1통과/0실패/0스킵이다. quit 응답·exit0·자체lock 해제 후 전면 일반 앱과 Files enabled/hittable을 확인했다. 홈 get의 미존재 식별자는 홈 동작 실패 증거가 아니다. 러너 PASS를 입력·생성·저장 PASS로 해석하지 않는다.
- 최종 current `8B93826D-8D00-42BF-9E3D-5035FD9F393C`는draft/0항목·생성0/57·실행 전이며 이전 job9575DD42-1DB0-4DD6-93A0-7A5F75FDBA73의78개 항목 기록은 전후 동일하다. 원본/기존 완료 결과를 삭제하지 않았다. 원본 바이트 해시, 새 SRT/MOV 생성·외부 저장·음질·출력 투명도는 미입증이다.
- PRJ005U333의 그룹/개별 glyph·역할이 일반288 화면에 반영됐지만 현 테마에서 색상 차이가 작다. 눈에 띄는 그룹 강조 및 다른 테마 조합은 OPEN으로 복원했다.
- 근거: `QUE005S332/physical-r3/verdict.json`, xcresult-summary/tests, queue-final/prior-final, commands/native-sd-root·native-dcim·safe-final-app 화면/트리와 safe-quit-response.json. 종료된79887 러너를 재사용하지 않는다.

### QUE005F335 / QUE005S332 · SD 재연결 후 실제 읽기 완료·빈 큐 선택 UI 원인

- 대표님이 SD 재연결 완료를 알려주셨다. 일반288/앱SHA bd56f61e6d3790472cde631f2f0f50302ca615dc를 실제 Help에서 다시 확인했다. native Files와 앱 폴더 picker에서 SD root→DCIM→DJI_001이 실제로 표시됐고 재연결 전 내용 불일치를 이번 화면에서 재현하지 않았다. 재연결이 특정 파일 제공자/하드웨어 원인을 증명하지는 않는다.
- 실제 폴더 import 뒤 metadata started171/finished171, 고유 MP457/LRF57, 모두 resolved/영상 트랙 있음, 취소0/미확인0, 최대136ms였다. 입력은0001~0057이며 정확한 이름과 로그는 physical-r4/admission-measurements.json·admission-events.json에 있다. 이번 정체는 AV 읽기 완료 전의 대기가 아니다.
- 큐는draft/0개이고 선택 UI/패널도 없었다. offerImportedItems는57개 확장자 충돌의 선택을 먼저 요구하는 반면 패널의 sheet 호스트는 hasItems만으로 표시됐다. isPanelVisible에 미완료 선택을 포함하는 최소 수정과 빈 큐57쌍의 선택/취소/stop·늦은 선택 회귀를 추가했다. 자동 선택·큐 JSON 쓰기·원본 변경으로 우회하지 않았다.
- 앱 재실행으로 미완료 선택을 중단하고 Files enabled/hittable, 실제 quit/exit0·자체lock 해제 후 수정했다. 같은 physical-r4.xcresult에서 정확한 RemoteControlUITests/testRemoteControlSession()은1실행/1통과/0실패/0스킵이다. 제품 입력/생성 통과로 해석하지 않는다. 생성0/57이며 외부 저장/원본 바이트·음질·alpha는 미입증이다.
- pre-cut generic-r1 컴파일 exit0/실행 테스트0. 마지막 테스트의 dismissal 영수증 assertion은 컴파일 뒤 조정됐으므로 새 후보 집중 검사에서 최종 소스를 검증한다. 새 후보289 설치와 실제57개 선택·Start는 아직 미실행이다.
- 근거: `ios/Reports/QUE005S332/physical-r4/verdict.json`, native/picker DCIM·DJI, candidate-288, import/post-admission/stopped-hidden-admission 화면·명령·로그와 `ios/Reports/QUE005F335/scope.json`, generic-r1.log/exit/xcresult. 종료된21018 핸들을 재사용하지 않는다.

### QUE005F335 / QUE005S332 · 후보289과 실제57개 시작·준비 실패

- clean main 앱 소스 `d3594d337401a4b2b2fe27c9bed3275904534668`, 후보00.02.85(289). focused-unit-r1.xcresult의 요청한 정확한7개가7실행/7통과/0실패/0스킵이다. 서명·일반 빌드/플러그인 부재·설치/등록·실제 Help 전체SHA를 별도 확인했다. 근거 `ios/Reports/QUE005F335/focused-selector-readback.json`, normal-install, physical-r5/commands/candidate-289.txt.
- 실제 첫 MP4/LRF 선택 창에서 MP4 모두 선택→추가로 정확히57개(draft/ready57)를 가져왔으며 자동 시작은 없었다. 메인 Auto Caption의 Large Multilingual/STT1/VAD 등 현재 설정을 확인했다. 앱 Documents/project가 이미 있으므로 생성 확인 없이 기존 폴더를 그룹 저장 위치로 지정했다. 비동기 폴더 반영 뒤 Start 버튼 활성화를 실제 확인했다.
- 실제 Start→enabled/hittable Pause, 모든57개 설정 식별값 a4e8c436df87248dd49e2206d21d6e340020e4c175be6eb788e33666ba2b2ab3을 기록했다. 0001 MP4 정보 미확인·0002 파일 없음 오류는 인식 전 발생했다. 화면 Pause와 enabled Resume를 확인한 최종 상태는 paused/failed2/paused1/ready54다. SRT/MOV 생성0/57이며 파일 손상·삭제·코덱 비호환은 아직 확정하지 않았다.
- 기존78개와 완료/무음20개 기록을 대조해 보존했다. physical-r5.xcresult의 정확한 RemoteControlUITests/testRemoteControlSession()은1실행/1통과/0실패/0스킵이다. quit/exit0·자체lock 해제 뒤 읽기 진단 QUE005V336을 진행한다. 명령 러너 통과를 제품 생성 성공으로 합산하지 않는다.
- 근거 `ios/Reports/QUE005S332/physical-r5/`: verdict, admission-readback, queue-ready/running/paused, frozen-settings, start-events, 실제 Start/Pause/Resume 화면·응답, xcresult-summary/tests. 원본/외부 출력 바이트·청취·alpha·자원 등은 OPEN이다.

### QUE005V336 / QUE005S332 · SD 파일 제공자 변동·진단 종료

- 마지막 실제 readback: current `8B93826D-8D00-42BF-9E3D-5035FD9F393C`는 paused/57개(실패4/일시정지1/대기52), 생성0/57이다. 0001/0003은 MP4 정보 미확인, 0002/0004는 파일 없음으로 인식 전 실패했다. 기존78개 items는 실행 전과 동일하며 성공/무음20개를 보존했다.
- 정확한 `TaptionTests/BatchCaptionQueueSourceResolverTests/capturePausedSDSourceReadVariantsForRequestedRun()`은 probe-r1·r2·r3a의 각각 별도 xcresult에서1실행/1통과/0실패/0스킵이다. probe-r3은 임시 테스트 코드 생성의 교체 구간 오류로 문법 오류/컴파일 실패/실행0이며 r3a에서 수정했다. 앱 소스나 의존성 실패로 분류하지 않는다.
- r1은 raw/bookmark/NSFileCoordinator 내부·LRF 읽기 모두 ENOENT였다. r2는 폴더171개, 두 MP4의64바이트 헤더와1777553129/17156044208bytes를 읽었고 원래 경로 AV metadata106.3896167/1029.2115167초·59.94005966fps·3840×3840이 정상이다. 일부 후속 private 경로 AV 읽기는 트랙0이었다. r3a는 두 경로·프록시 모두 다시 ENOENT, root 열거 EINVAL22, bookmark providerNotFound(-2001)/domainNotFound(-2013), 직접 AV NSError-11800/underlying OSStatus-17913이었다. SDK 헤더에서 -2013의 provider domain 등록 부재 의미를 확인했다. 특정 URL 별칭 문제나 미지원 코덱으로 단정하지 않는다.
- native Files에서 SD가 잠시 사라졌다 다시 나타났다. 새 DCIM/DJI_001의171개 목록·MP4 표시와 프레임 미리보기를 보존했다. physical-r6의 실제 enabled Resume 탭→enabled Pause 전환 뒤 같은 읽기 실패가 재발해 실제 Pause→enabled Resume로 중단했다. 정확한 `TaptionUITests/RemoteControlUITests/testRemoteControlSession()`은 별도 physical-r6.xcresult에서1실행/1통과이며 제품 생성 PASS가 아니다. quit/exit0·자체 lock 해제를 확인했다.
- 재개 설정의 차이는 project.editor_interface_settings.clipAnalysisEnabled true→false 한 곳이다. r5는 a4e8c436df87248dd49e2206d21d6e340020e4c175be6eb788e33666ba2b2ab3으로57개를 고정했고 r6는 최신 메인 snapshot2dc6d4853dad223b5bdae0f6bbc19fe9f4f8f19eaab7edb610cace875a9a677a을 실행 대상55개에 적용했다. 기존 실패2개는 이전 식별값을 보존한다. 다음 실행 전 메인 컷 분석의 실제 선택값과 설정 출처를 확인한다.
- 임시 테스트 변경은 원래 소스로 복원했다. 보관한 동일 서명 일반289(d3594d337401a4b2b2fe27c9bed3275904534668, 테스트 플러그인 없음)을 다시 설치/launch하고 등록00.02.85/289를 readback했다. physical-r6에서는 동일 번들의 실제 Help 전체SHA를 읽었다. 마지막 SDK 뒤 복구는 동일 서명 번들과 등록값으로 구분한다. 앱 기능 추가 수정은 없다.
- 확인된 장애는 SD/provider의 반복적인 사용 불가이며 하드웨어/전원/파일시스템/OS 원인은 미구분이다. 대표님께 SD/리더기 재연결 뒤 안정적인 MP4 열림 확인을 요청했다. 외부 SRT/MOV 바이트·해시·길이/FPS/alpha·원본 전체 해시·음질/자원은 OPEN이다.
- 근거 `ios/Reports/QUE005V336/verdict.json`, source-read-variants/r2/r3a, probe별 summary/tests, queue-final/prior-final, settings-resume-diff, retained-normal-app, normal-restore-r3a-install/launch, apps-after-normal-restore, lock-state-after-r3a; physical-r6의 verdict·native SD/미리보기·Resume/Pause/quit·xcresult. QUE005F335의 빈 큐 선택 UI 수정은 집중7/7과 실제 MP457개 선택/자동 시작 없음·Start로 완료해 temp에서 제거했다. 전체 생성 게이트는 QUE005S332에 남긴다.


### QUE005S332 · 재연결 후 3개 생성·SD 확인·대표님 중지 요청

- 대표님이 SD 재연결·MP4 정상 열림을 확인해 주셨고, 이후 전체 57개 대신 약 3개가 SD에 추가되면 중지하도록 범위를 바꾸셨다. 남은 전체 처리는 대표님이 설정 후 직접 실행하신다.
- 일반 00.02.85(289)의 실제 Help 전체 SHA d3594d337401a4b2b2fe27c9bed3275904534668를 다시 읽었다. 실제 Resume 탭·enabled/hittable Pause 전환과 VAD 완료·자동자막·생성·저장을 확인했다. 최신 메인 설정은 VAD+자동자막, 컷 분석 끔이고 fingerprint 2dc6d4853dad223b5bdae0f6bbc19fe9f4f8f19eaab7edb610cace875a9a677a이다.

| 원본 | 자막 수 | MOV 길이(초) | MOV 바이트 | 실제 alpha | SRT 바이트 |
|---|---:|---:|---:|---|---:|
| DJI_20261003122305_0005_D.MP4 | 19 | 78.611667 | 347792 | 투명·비투명 확인 | 1399 |
| DJI_20261003122536_0006_D.MP4 | 24 | 90.090000 | 395816 | 투명·비투명 확인 | 1688 |
| DJI_20261003122840_0007_D.MP4 | 16 | 56.956667 | 292886 | 투명·비투명 확인 | 1138 |

- native Files에서 SD DCIM/DJI_001의 세 `_자막.mov` 파일명·크기를 별도로 확인했다. 보관 MOV/SRT의 SHA256·바이트 수는 큐 영수증과 같다. 실제 App Documents/project의 SRT 세 개를 따로 복사해 보관 SRT와 SHA256을 대조했다. **SRT는 이 실행으로 SD에 저장되지 않았다.** 기존 요청의 app project 기본값이며 자동 SD 저장 성공으로 보고하지 않는다.
- Apple AVAssetReader BGRA의 실제 alpha를 세 보관 MOV 모든 샘플에서 확인했다. HEVC alpha의 희소 자막 상태 샘플은 24/30/22개이며 source 59.94fps의 고정 전체 프레임 수와 같다고 주장하지 않는다. MOV 길이 차이는 최대 0.234ms이고 SRT 수·시간 범위는 원본 길이 안이다. SD MOV 외부 전체 바이트/해시·원본 전체 해시·청취/인식 정확도는 미검증이다.
- 세 완료 항목 후 실제 Pause→enabled Resume, 취소→플로팅 숨김·stopped/자동 재개 false를 확인했다. 최근 그룹을 명시적으로 다시 열어 설정 변경 가능과 Pause 부재를 확인했다. 최종 57개 상태는 completed3/failed4/paused1/ready49이며, 재연결 후 새 실패 없이 이전 실패 0001~0004와 전체 ID를 보존했다. 이전 78개 항목 내용은 진단 전후 완전히 같고 완료/무음 20개도 보존했다. 남은 항목을 자동 재개하지 않는다.
- physical-r7.xcresult의 정확한 TaptionUITests/RemoteControlUITests/testRemoteControlSession()은 1실행/1통과/0실패/0스킵이다. 재사용 253 UI 명령 러너와 실제 289 앱을 구분하며, 이 1건은 명령 실행 검증이다. quit/exit0과 소유자 lock 해제를 확인했다. Mac alpha 측정은 별도 산출물 검사이며 XCUITest 개수에 더하지 않는다.
- QUE005V336 읽기 진단은 원인 분류·증거 보존·원래 테스트/일반 앱 복구가 끝나 temp에서 제거했다. 재연결 후 3개 성공은 SD 제공자 반복 부재의 영구 수정이나 하드웨어 원인 확정을 의미하지 않는다. 기존 실기기·Photos·청취·자원 OPEN과 전체 57개 생성은 별도다.
- 근거: ios/Reports/QUE005S332/physical-r7/verdict.json, limit-three-verdict, queue-final-stopped/prior-final, outputs, decoded-alpha/alpha-exit, commands의 실제 Resume/Pause·SD 세 MOV·정지/설정·Help SHA, xcresult-summary/tests·quit 응답·exit-code. 일반 앱 소스 변경·새 후보·push/TestFlight는 수행하지 않았다.

### QUE005B337 · 짧은 SD 영상 2개 실제 백그라운드 검증 — 전체 완료 실패

- 일반 개발 앱 `00.02.85 (289)`, Help 전체 SHA `d3594d337401a4b2b2fe27c9bed3275904534668`, iPad Pro 12.9(6세대)/iPadOS27.0.1에서 확인했다. 원본 SD MP4 참조로 새 네이티브2개 그룹을 구성하고 실제 모음 열기·Resume→enabled/hittable Pause로 실행했다. 분석·프로젝트·출력 체크포인트는 미리 넣지 않았다. 이 방법을 Files의 영상2개 가져오기 선택창 검증으로 확대하지 않는다.

| 입력 | 길이 | 실제 백그라운드 결과 | foreground 복귀 후 결과 |
|---|---:|---|---|
| DJI_20261003131551_0025_D.MP4 | 23.890533초 | 준비 중 일시정지, VAD·인식 전 중단 | 완료, 자막4개·SRT·MOV |
| DJI_20261003135022_0034_D.MP4 | 20.320300초 | VAD 완료 후 인식 단계 진입 전 일시정지 | 명시적 Resume 후 완료, 자막7개·SRT·MOV |

- 실제 앱 로그에서 첫 background 진입은 UTC14:57:21.596, continued task failed 완료는14:57:22.365였다. foreground14:59:20.154 복귀 후 첫 항목은15:00:07.680에 완료했다. 두 번째 background15:00:13.428 뒤 VAD 완료15:00:15.593을 확인했고,15:00:17.128에 일시정지 경로의 task failed 완료가 기록됐다. 시작 문구나 오래된 running JSON 대신 실제 scene phase·Files 화면·일시정지 queue JSON·단계 이벤트를 대조했다. **전체 백그라운드 생성 완료는0/2, foreground 완료는2/2**다.
- continued-processing handler 등록·submit·시작은 실제 발생했고 background 만료는 false였다. 현재 `BatchCaptionQueueCoordinator.applicationDidEnterBackground()`와 adapter의 `requireForegroundOrBackgroundGPU()`가 준비·인식·렌더를 제한하는 흐름과 일치한다. signed normal289 GPU entitlement는 true다. `allowsBackgroundGPU=false`는 관측·현 코드로부터의 추론이며 raw `BGTaskScheduler.supportedResources`는 미측정이다. 기기 영구 미지원·OS 오류·권한 누락은 확정하지 않는다.
- 두 번째 복귀에서 UTC15:02:40.489의 새 app_launched와 세션19200C2A…를 확인했다. 이전 F3D512F4…와 다르며, paused 복구 뒤 실제 Resume→활성 Pause가 필요했다. 이후15:05:09.779에 두 번째가 완료했다. 종료 원인은 OPEN이다. filtered/no-recurse systemCrashLogs 목록0개를 크래시·jetsam 부재 증거로 쓰지 않는다. 최종 로그는 UI 명령 종료 뒤 직렬로 다시 복사한 events-final-serialized.jsonl이다.
- 시작·복귀에서 최신 메인 설정을 재수집해 첫 항목은 컷 분석on/식별값a4e8c436…, 두 번째 최종 실행은 off/2dc6d485…다. VAD·Auto Caption은 모두 실행됐다. 동일 설정의 A/B 측정은 아니며, foreground 대조군의 완주 확인으로만 판정한다.
- 보관 MOV/SRT의 바이트 수·SHA256이 큐 영수증과 같고, 실제 App Documents/project의 SRT235/500bytes도 보관본과 같다. SRT4/7개 타이밍은 원본 길이 안이다. Apple 디코더가 두 MOV 모든7/11개 희소 자막 상태 샘플에서 실제 투명·비영 alpha를 확인했다. 길이23.89/20.32초, 원본과 차이는 최대0.534ms다. 원본59.94fps의 전체 고정 프레임 수와 같다고 주장하지 않는다. SD MOV는 앱 저장 영수증이 있으나 이번 native Files의 날짜 정렬·폴더 검색으로 신규 두 파일의 외부 readback을 확정하지 못했다. 검색 결과 없음은 파일 부재 증거가 아니며 외부 전체 바이트·해시는 OPEN이다.
- 테스트 큐 completed2·결과를 보존하고 취소 버튼으로 플로팅을 닫았다. 기존57개 그룹을 실제 최근 목록에서 다시 열어 enabled Resume/자동자막 설정·Pause 부재를 확인했다. current.txt는 원래 job8B93826D…이며 stopped/자동 재개 false·completed3/failed4/paused1/ready49다. 이전78개 stopped/완료17·무음3·대기58도 포함해 전체 항목 기록이 physical-r7 기준과 같다. 기존 남은 전체 큐를 재개·재시도하지 않았다.
- physical-r1.xcresult의 정확한 `TaptionUITests/RemoteControlUITests/testRemoteControlSession()`은1실행/1통과/0실패/0스킵이다. 재사용253 UI 명령 러너 성공과 실제289의 백그라운드 제품 실패를 구분한다. quit/exit0·자체 build lock 해제를 확인했다. xcresulttool summary/tests 최초 동시 추출의 DB 이동 경합은 직렬 추출로 해소됐으며 제품 테스트 재실행은 없었다.
- 남은 게이트: background GPU capability/request/handler·lease/guard의 직접 측정과 전체 인식·렌더·저장 완료, 복귀 새 프로세스 원인, 외부 SD MOV/원본 전체 해시·청취·화면 잠금·만료·메모리/발열·장시간 입력이다. 다른 OPEN을 이2개로 닫지 않는다. 앱 소스·버전·설치·push/TestFlight 변경은 없다.
- 근거: `ios/Reports/QUE005B337/physical-r1/verdict.json`, events-final-selected/serialized·background-event-timeline, queue-background-first/analysis/final-completed, output-hash-readback/output-measurements/decoded-alpha, resource-classification/normal289-entitlements/crash-index, safe-final-preservation, commands의 실제 시작·Files 전환·복귀·완료·기존 큐 복원·Help SHA, xcresult-selector-readback/summary/tests·exit-code/lock-state-after-quit.
- 문서/버전 검사: validate_documentation.py 통과, git diff --check 통과다. validate_version.sh는 기존 활성 릴리스 노트의 필수 Evidence status 제목 누락을 지적했고 기존 Verified evidence 제목만 맞춘 뒤00.02.85/289·의존성/엔진/checkpoint 계약을 통과했다. 최초/수정 후 로그를 보존했다. 변경 경로는 temp.md·test.md·활성 릴리스 노트3개뿐이다.


## PRJ006F339 · 프로젝트 삭제 원인과 소스 수정

- UI가 그룹/하위 프로젝트 삭제를 숨기고 LocalAISSProjectStore는 일반 managed FCPXML만 삭제했다. RecentProjectStore의 최근 삭제는 별도 collection catalog를 지우지 않았으며 원시 entry.path를 사용했다. 이 경로들을 연결하고 bookmark 해석, 안전한 native/assets 삭제, catalog purge, queue actor 삭제 marker와 지연 save generation을 추가했다.
- 일반 프로젝트 폴더에 별도 SRT/MOV가 있어도 문서와 생성 assets만 삭제한다. 그룹 삭제는 검증한 하위 native 문서/자산까지 삭제하며 원본·별도 출력은 보존한다. 개별 자식 삭제는 편집 문서만 제거하고 그룹의 불변 분석 체크포인트는 보존한다. 외부 권한 실패는 성공이나 파일 부재로 오판하지 않는다.
- 첫 pre-cut 기기 Debug compilation PASS 뒤 마지막 catalog callback의 dismissal-generation guard를 추가했다. localization check PASS. 현재 테스트 실행0개이며 빌드 성공을 삭제 UI·재실행 통과로 해석하지 않는다. 새 후보290의 빌드/설치/아카이브/배포는 별도 기록 예정이다. 근거 ios/Reports/PRJ006F339/source-review.json, precut-build.log.


## PRJ006F339 / REL006D338 · 290 전달 완료와 삭제 확인 문구 실패

- 동결 앱 소스 f2b1ede311f4c5a989999969f6b330d87f33eb90/00.02.86(290)의 main push·깨끗한 워크트리, 최종 기기 Debug 빌드/서명, 개발 install/launch/registry와 실제 Help 전체SHA를 확인했다. 초기 연결 불가4016은 재연결 후 해소됐고 실패 기록은 보존했다.
- archive/export exit0, archive/IPA 버전290·전체SHA/서명 일치. IPA137699427bytes/SHA25641c14d7dcc3b3517f3810e130f2cdc7b93e9ac964b1162f982f13487c38a258a. SwiftCompile exit0/no-output 진단은 로그에 남지만 실제 명령과 산출물은 성공이며 원인을 수정했다고 주장하지 않는다.
- 업로드 exit0, ASC ba9ba369-5189-40d2-93c1-38466bea6a07 VALID/INTERNAL_ONLY. Internal 포함·테스터1명·ko/en-US 베타 안내 API readback을 확인했다. 실제 Chrome 그룹은290/테스트 중/75builds이고, 설치 후 테스터 화면은00.02.86(290)·iPad Pro12.9/iOS27.0.1을 표시한다.
- 실제 iPad TestFlight290 설치·대치·열기, 앱 Help 버전/전체SHA를 확인했다. 설치 path는 retained-normal-290.app에서 새 UUID/Taption.app로 바뀌었다. CoreDevice builtByDeveloper=true가 남으므로 이 값 하나로 TestFlight 출처를 추정하지 않고 실제 TestFlight 조작·ASC 테스터 설치 readback과 함께 기록했다. 기존57/78 큐 JSON은 개발 설치 전과 TestFlight 설치 후 정확히 같으며 stopped/자동 재개false다.
- 정확한 재사용253 명령 호스트 RemoteControlUITests/testRemoteControlSession()은1실행/1통과/0실패/0스킵, quit/exit0다. 첫 Help 일괄 명령의 label not-found를 보존하고 실제 화면/활성 frame을 읽어 절대 좌표로 열었으며 SHA 조회에 성공했다. 이 transport PASS를 제품 삭제 PASS로 계산하지 않는다.
- 실제 그룹 행의 Delete는enabled/hittable이며 확인창이 열렸다. 옛 영문 ‘project and its media’가 보여 문구 FAIL로 판정했다. 실제 삭제 버튼은 누르지 않고 확인창을 닫았다. projects.json·생성된ko/en 리소스는 보존 안내였지만 AppUIStrings의 영어source 한 줄이 달라 source-only lookup이 매칭되지 않았다. 상수만 카탈로그와 맞췄고 source equality·옛 literal negative control·localization check PASS다. 새291 runtime 확인은 별도다.
- 실제 삭제/재실행·부분 삭제/권한 상실 retry·편집자식 재등록, 기존 background0/2와 자료/청취 OPEN은 유지한다. 근거 PRJ006F339/physical-r1/{commands,xcresult-selector-readback,testflight-preservation-readback}, warning-source-mismatch.json과 REL006D338/{artifact-admission-290,asc-internal-readback,internal-builds-290,internal-testers-after-install-290}.

## PRJ006F339 / REL006D338 · 291 Internal 전달·설치와 확인창 검증

- 동결 앱 소스 **316b766a7c701aea8f1ad4d4f3d7b2efb36c8630**, **00.02.87 (291)**를 main에 정상 푸시했다. 290에서 발견한 AppUIStrings의 source 상수 한 줄만 카탈로그와 맞췄고 실제 IPA 실행파일에도 새 문구가 들어 있음을 확인했다. 이후 전달 기록 문서 커밋은 이 내장 앱 SHA와 별도다.
- 공용 소유자 lock과 정식 스크립트의 archive/export 모두 exit0, archive/IPA 버전·전체 SHA 일치 및 strict 서명 PASS다. IPA137699218 bytes, SHA256 **dd5cbb1515fd18218ff92bf86e64c0cff5fc0d1b4b057763f828e24877a7a8df**. 기존 SwiftCompile exit0/no-output 진단은 보존하며 성공한 산출물과 구분한다. 새 scratch를 사용했고 이전 산출물은 삭제하지 않았다.
- upload exit0, ASC **5b4e2e57-4d2c-4d89-930e-fa1717f23507**는 **VALID / INTERNAL_ONLY**다. Internal 그룹 포함·테스터1명·ko/en-US 베타 안내의 API readback PASS. 실제 Chrome 캡처에서 Internal76builds의291/테스트 중과 테스터의 **설치됨00.02.87(291), iPad Pro12.9(6세대)/iOS27.0.1**을 확인했다. 저장된 .txt는 AX 변경분이므로 독립된 전체 트리로 해석하지 않고 해당 스크린샷을 실제 화면 근거로 사용한다.
- iPad TestFlight의 이전 빌드에서291을 명시적으로 선택하고 설치 승인했다. 실제 registry291·새 Taption.app URL·앱 Help의00.02.87/291/전체SHA316b766a7…를 대조했다. CoreDevice builtByDeveloper=true는 계속 남으므로 이 속성만으로 설치 출처를 추정하지 않는다. TestFlight 조작·ASC 테스터 설치 화면·실제 앱 readback을 함께 보존했다. 이전 빌드 선택으로 꺼진 자동 업데이트는 기존값1로 복원해 화면에서0→1을 확인했다.
- 실제 그룹 Delete는 enabled/hittable이며 확인창은 **“프로젝트를 영구히 삭제합니다. 그룹을 삭제하면 하위 프로젝트도 삭제됩니다. 원본 영상과 내보낸 SRT·MOV 파일은 보존됩니다.”**라고 표시한다. 삭제 확정 버튼은 누르지 않고 닫았으며 실제 프로젝트 삭제0건이다. 문구/메뉴 PASS와 실제 삭제·재실행 OPEN을 구분한다.
- 설치 전후 기존57개와78개 큐의 원시 바이트·파싱 JSON·SHA256이 모두 같다. 각각113fd2333f66863dd304d2610b72242d908cf7b51492cc3160950610cff8ebc4 / ff4173a3b845ecb0316eaa35151d45f90ecb7b43e96def9ab5f1cf7dbdf8f860, stopped/자동 foreground 재개false다. 남은 큐를 자동 실행하거나 사용자 그룹을 삭제하지 않았다.
- 명령 러너 physical-r2는 **RemoteControlUITests/testRemoteControlSession() 1실행/0통과/1실패/0스킵**, TestFlight 설치 전환 중 snapshot 질의 timeout/exit65다. 제품 삭제·앱 크래시 실패로 계산하지 않는다. 설치가 끝난 뒤 새 physical-r3에서 같은 정확한 selector **1실행/1통과/0실패/0스킵**, quit/exit0·자체 lock 해제를 확인했다. 재사용253 명령 호스트와 실제291 제품 후보를 구분하며 새 삭제 단위 테스트 실행은0개다.
- REL006D338의 전달과 RFC005P325의 오래된 화면·설치 목표는 최신 승인291 근거로 완료해 temp.md에서 제거했다. 실제284 설치를 소급해 통과 처리하지 않는다. PRJ006F339 실제 삭제/재실행·부분 실패 재시도·권한 상실·편집 자식 재등록, QUE005B337 전체 background0/2 및 원본/청취/장시간Photos/성능 등 기존 OPEN은 남긴다.
- 최종 문서 검사는61개 Markdown/18개 링크/9개 스킬/3개 래퍼, 의존성 카탈로그48개·버전291/현재 릴리스 노트·체크포인트4개 및 diff check를 통과했다. 기록 변경 범위는 temp.md·test.md·활성 릴리스 노트3개다. 문서 커밋 직전 GitHub main protected=false/Actions0건을 실제 조회했으며 CI 통과로 해석하지 않는다. 최종 커밋·원격·clean readback은 REL006D338/final-git-readback.json에 보존한다.
- 근거: `ios/Reports/PRJ006F339/physical-r3/`의 physical-verdict-291, xcresult-selector-readback/summary/tests, testflight-preservation-readback와 commands의 Help/삭제 확인/자동 업데이트 화면. `ios/Reports/REL006D338/`의 artifact-admission-291, delivery-verdict-291, asc-291-valid, asc-internal-readback-291, browser-observed-readback-291 및 Internal 그룹·테스터 스크린샷. 기록과 후속 프롬프트는 temp.md 및 활성 RELEASE_v00.02.87.md에 연결했다.

## SET006D340 / SUB006M341 / SET006M342 · 설정 항목 제거·이동·문제 신고 한 줄 배치

- 인수인계 대조: 시작 시 main/HEAD와 로컬 추적 ref는8e28bb0e18b9a49986949631a89d7d72f68209d4, clean이며 AppVersion은00.02.87(291)였다. REL006D338/final-git-readback·delivery-verdict-291 및 PRJ006F339/physical-r3/physical-verdict-291은 인수인계의 전달/설치/보존 기록과 일치한다. 원격 fetch·현재 ASC 또는 실제 iPad 재조회는 이번 범위에서 하지 않았으며 저장된291 증거 대조와 새 소스 검증을 구분한다. 이전 실제 삭제NOT_RUN·백그라운드 전체 완료0/2는 유지한다.
- 구현: 설정 표시의 portraitKeyboardPositionRow와 선택 항목을 제거했다. 설정 시스템의 자막 저장 형식은 새 SubtitleStylePanelView+System.swift로 옮기고 text/background/speaker/system 순서·기존 draftSubtitleSaveFormat/onSetSubtitleSaveFormat·색상 태그 동기화를 사용한다. 기존 프로젝트·설정 모델·FactoryDefaults·저장/내보내기 소유자는 변경하지 않았다. 사용하지 않게 된 설정의 SpeakerSettings 행 파일만 이동 범위에서 제거했다.
- 문제 신고: 별도 로그 보내기 행을 제거하고 기존 업로드 및 이메일 버튼을 문제 신고의 단일 HStack에 배치했다. 업로드의 onPrepareDiagnosticsLogPackage, 이메일의 일시적 동의 세션과 Mail 앵커·onShareBugReport 경로를 유지했다. 기존 업로드/메일 안내를 함께 제공하고 시스템 탭 제목·구분자는 영어/한국어 카탈로그 및 정식 생성 리소스로 반영했다. 실제 로그 업로드나 이메일 전송은 실행하지 않았다.
- 정적 검증: 첫 localization check는 새 구분자 literal 누락으로 실패했다. 구분자 소유 키를 settings.json/AppUIStrings에 등록하고 정식 write 후 current AppUIStrings/SwiftUI/Help coverage 및 생성 리소스 일치 check가 exit0이다. 문서 검사61 Markdown/18링크/9스킬/3래퍼와 diff check PASS. 기존 Python 번역 도구 테스트는10실행/10통과/0실패다. 기대된 stale-resource negative-control 출력과 최초 실제 누락 실패를 구분한다.
- generic 컴파일: 공용 소유 lock·기존 /tmp/sg-dd lane·정식 Xcode27 Swift5/sandbox-disabled/Lifetimes/bare-slash-regex/index-off 조건으로 build-for-testing exit0, TEST BUILD SUCCEEDED다. 새 시스템 소스와 기존 탭 테스트 파일이 컴파일됐다. xcresult build summary는오류0·경고449, 변경한 소유자 경로의 경고0이다. Swift 드라이버의 -Xfrontend forwarding을 정규화해 모든 필수 플래그를 대조했다. 이 성공은 앱/테스트 타깃 컴파일 근거이며 Swift 테스트 실행0개다.
- 실행 제한/남은 게이트: simctl의 설치된 iOS 런타임과 장치는0개다. 시뮬레이터 재설치나 앱 설치/후보 버전 변경 없이 종료했다. 실제 iPad/iPhone 표시 항목 부재·시스템 탭 위치·자막 저장형식 선택/저장/취소/기본값·문제 신고 한 줄 배치 및 이메일 동의는 OPEN이다. 다음 실행 시 ios/Reports/SET006D340/next-test-selectors.json의 전체 target/suite/method() selector8개가 같은 xcresult에서 실제 실행됐는지 확인한다. 실제 화면 게이트를 남겨 세 요청을 temp.md에서 제거하지 않았다.
- 근거: `ios/Reports/SET006D340/`의 source-state.json, generic-build-r1.{sh,log,xcresult}, generic-build-r1-summary.json, compiler-settings-readback.json, warnings-changed-owners.json과 통합 verdict.json. 변경은8e28bb0e1 이후 로컬 소스이며 기존291 설치/전달 후보에 미포함이다. 소스 동결 후 승인된 실제 설치/배포 직전에 새 후보를 구분한다.

## PRJ006F343 · 실제 삭제 실패 원인과 없는 프로젝트의 삭제 복구

- 실기기 시작: 현재 연결된 iPad Pro12.9 6세대/iPadOS27.0.1을 정식 기기 목록에서 선택했다. 일반 com.taption.studio는00.02.87(291)이며 새로 수집한 automation 로그에 collection.json NSCocoa260 반복 실패가 있다. 화면에는 D3DA1CB4 그룹, QUE005B337_Background2, 9575DD42 외부 그룹이 보였고 아래에는8B93826D와 개별 프로젝트가 있다. 기록 경로의 이전0A853478 sandbox와 현재95101102를 구분했다. 현재 Documents/project는 읽기 가능한 빈 폴더이고 Documents에는 COR004V314가 없다. 이 관찰로 파일이 사라진 경위까지 확정하지 않는다.
- 원인/해결: 기존 그룹 삭제는 manifest 읽기를 먼저 요구해 실제 파일이 없어진 항목을 지울 수 없었다. 현재 앱 Documents 경로를 보정하고 matching/schema/unique-ID/archived-success 검증된 로컬 queue.json으로 복구한다. 읽기 가능한 승인 상위 폴더를 구성 요소별로 확인한 경우만 부재로 처리한다. 권한 오류·만료·손상 파일·symlink 이탈은 삭제 근거가 아니다. 삭제 전 stop 체크포인트는 collection을 게시하지 않아 없어진 파일을 만들지 않는다.
- 경로 측정: 292의 실제 회귀는22실행/19통과/3실패/0스킵이었다. 없는 파일 복구2건이 제품 실패였고, 나머지1건은 bothPopupSavePathsCommitTheEditorOwnedSRTFormat()가 기기에서 Mac의 #filePath 소스를 읽으려는 harness 전제 실패다. 7개 설정 관련 실행은 통과했다. diagnostic probe는 존재하는 parent의 canonical 경로가 /var, 없는 manifest는 /private/var인 것을 출력했다. 양쪽 별칭을 존재 여부와 무관하게 정규화한 뒤293에서 collection13개+버전1개가14/14 통과했고 모든 정확한 selector를 xcresult에서 확인했다. Mac source audit의 두 저장 콜백도2개 일치한다.
- 293 실제 UI: 통제된 이전 sandbox/없는 폴더, manifest 없는 native 파일, 외부 Downloads/없는 폴더의 그룹3개와 개별1개를 실제 Delete/한국어 보존 확인으로 삭제했다. 개별 삭제는 edits만 제거하고 analysis는 보존했으며, 그룹 삭제는 native project/assets/receipt를 제거했다. 원본과 별도 SRT/MOV3개 파일의 해시는 같고 네 owner queue/catalog도 기준과 동일하다. 삭제 marker의 group/child 세대를 읽었다. 개별 삭제가 current.txt를 EC2CAD2E에서 통제된22C23D74로 바꾼 추가 오류를 확인하고 원래 포인터를 복원했다. 294에서는 삭제 체크포인트가 selectingAsCurrent:false로 이 포인터를 보존하도록 수정했다.
- 후보/소스: 앱 수정 뒤 기존 라벨 재사용 없이292→293→294를 각각 소스 동결 후 구분했다. 최종 소스는 main8e28bb0e18b9a49986949631a89d7d72f68209d4-dirty의 로컬 변경이다. source manifests/patch, 정식 Xcode27 기기 build와 expanded Swift5/Lifetimes/sandbox-disabled/regex 플래그 근거를 보존한다. 커밋·스테이징·푸시·배포는 요청하지 않아 수행하지 않았다. Source/build·정확한 테스트 실행·설치/registry·실제 UI·ASC 상태를 별개로 기록한다.
- 294 최종 테스트: 실기기 collection 회귀 14개와 versionMatchesCurrentReleaseCheckpoint()를 정확한 selector로 실행해 15/15 통과, 실패·스킵·누락 0개다. 없는 manifest/폴더 복구, 접근 불가·손상 거부, 원본 보존, 지연 저장/재실행 복구 거부와 다른 current 큐 선택 보존을 포함한다. 정식 Xcode27 기기 빌드와 집중 테스트 빌드가 통과했다. 설치 registry와 실제 Help 상세 화면 모두 00.02.90 (294), 전체 8e28bb0e18b9a49986949631a89d7d72f68209d4-dirty를 확인했다.
- 294 실제 삭제: 통제된 이전 sandbox/없는 폴더, manifest 없는 native 파일, 외부 Downloads/없는 폴더의 그룹 3개와 개별 1개를 한국어 Delete 확인창에서 삭제했다. 개별 삭제 뒤 analysis는 남고 edits가 제거됐으며, 그룹 삭제 뒤 native 프로젝트·assets·receipt가 제거됐다. 삭제 marker와 cold relaunch의 목록 비재등장을 확인했다. 원본·별도 SRT/MOV 3개 통제 파일은 바이트와 SHA가 같다. 이 파일은 삭제 경계 검증용이며 영상 디코딩·청취 증거가 아니다.
- 사용자 자료 보존: 기존 사용자 프로젝트는 삭제하지 않았다. 최근 목록/그룹 catalog의 원래 배열, current.txt의 EC2CAD2E-2841-42C6-88AB-03A52D89E51B, 네 owner queue JSON이 삭제 전후 동일하다. 57개 8B93826D 큐는 271624바이트/SHA113fd2333f66863dd304d2610b72242d908cf7b51492cc3160950610cff8ebc4, 78개 9575DD42 큐는 396085바이트/SHAff4173a3b845ecb0316eaa35151d45f90ecb7b43e96def9ab5f1cf7dbdf8f860을 보존했다. 두 큐는 stopped/자동 재개 false이며 자동 실행하지 않았다.
- 현재 한계: 실제 권한 상실·부분 삭제 재시도·편집 자식 재등록의 확대 실기기 검증은 PRJ006F339에 남긴다. 이전 전체 background 완료 0/2는 이번 수정의 통과로 계산하지 않는다. 294는 로컬 Debug 설치이며 마지막 TestFlight VALID/Internal 전달은 여전히 291의 별도 근거다.
- 근거: `ios/Reports/PRJ006F343/`의 baseline-summary.json, physical-r1/before와 commands, candidate-source-state-r294.json/candidate-r294.patch, generic/device/focused 빌드 로그·xcresult, focused-tests-r3-{summary,tests,selector-audit}.json, candidate-install-r294-source.json/installed-app-r294.json, missing-probe-r1.log, subtitle-save-paths-host-audit.json. 최종 실제 삭제는 physical-r3/deletion-verdict-r294.json과 commands/controlled-child-deleted-tree.txt, controlled-group-{1,2,3}-deleted-tree.txt, cold-browser-tree.txt, build-info-tree.txt, file-readback-{before,child,groups}/verdict.json, catalog-preservation.json/current-selection-preservation.json 및 before-ui-r294/r294-after-deletion의 원시 파일을 따른다.

## SET006D340 / SUB006M341 / SET006M342 · 294의 실제 iPad 설정 화면

- 설치 소스: PRJ006F343의 00.02.90 (294) 동결 소스에 세 설정 변경을 함께 포함했다. 설정 관련 Swift 테스트 7개는 292에서 통과했고 해당 UI 구현은 294까지 해시가 동일하다. bothPopupSavePathsCommitTheEditorOwnedSRTFormat()의 기기 Mac 소스 경로 전제는 실행 한계로 구분하며, host source audit에서 기존 두 저장 콜백을 확인했다.
- 표시: 실제 Display 설정의 위·중간·하단을 확인했다. 세로 모드 키보드 위치 선택 행은 없으며 테마·타임 표시·타임라인 관련 설정은 표시된다. 기존 저장값을 삭제하거나 새 값을 선택하지 않았다. 근거 physical-r3/commands/settings-display{,-lower,-bottom}-r294.jpg 및 해당 tree.
- 시스템: 별도 로그 보내기 행과 자막 저장 형식 행이 없고, 문제 신고 제목·업로드·/·이메일을 한 줄에 확인했다. 실제 버튼 frame의 y=488이 같고 이메일의 동의 창은 체크 해제/끔, Mail 열기 비활성으로 열렸다. 취소로 닫았으며 업로드·메일 전송은 실행하지 않았다. 근거 settings-system-tree.txt/settings-system-r294.jpg 및 settings-email-tree.txt/settings-email-consent-r294.jpg.
- 자막 스타일: 텍스트/배경/화자/시스템 순서와 시스템의 일반/화자 색상 선택을 실제 iPad에서 확인했다. 초기 일반에서 화자 색상 draft 선택까지 확인했고 아직 저장하지 않았다. 저장·취소의 실제 왕복 검증 중 기기가 잠겼고 이어 CoreDevice 연결이 끊겼다. Xcode 로그의 Unlock to Continue와 새 기기 목록의 unavailable을 근거로 harness 중단으로 분류한다. 이 중단을 삭제 실패나 앱 크래시로 계산하지 않는다. 근거 style-tabs-r294.jpg/style-system-r294.jpg/style-draft-tags-r294.jpg 및 transport-interruption.json.
- 남은 범위: 실제 자막 형식 저장·취소·사용자 기본값 왕복, 세 화면의 iPhone 검증은 OPEN이다. iPhone11은 사용하지 않고 잠금/연결 복구 전 동일 기기 실행을 재시도하지 않는다. 294의 저장 구현·7개 설정 테스트 통과와 실제 선택 왕복을 구분한다.
- 명령 세션 종료: 기기 상실 후 이 실행의 xcodebuild만 SIGINT, 이어 SIGTERM으로 종료했다. wrapper exit241, 소유 lock 해제와 관련 프로세스 종료를 확인했다. physical-r3.xcresult는 Info.plist가 없어 summary/tests 집계 불가이며 명령 운반 PASS/1을 기록하지 않는다. 실제 삭제·파일·화면 근거는 중단 전에 수집한 별도 자료를 사용한다. 근거 physical-r3/{transport-interruption,final-source-and-session-audit,settings-verdict-r294}.json 및 xcresult-*-query.log다.
- 최종 정적 검사: 버전00.02.90/빌드294와 checkpoint 4개, 번역 source/generated resources 일치, 문서61개/로컬 링크18개/스킬9개/wrapper3개, git diff --check 모두 PASS. 허용된 변경 경로24개 밖의 변경은 없고 앱·테스트·번역 소스의 294 동결 해시가 같다. 미추적 SubtitleStylePanelView+System.swift의 동결 사본을 PRJ006F343/frozen-r294에 보존했다. 완료된 삭제 원인 수정 항목은 temp.md에서 옮기고 세 설정의 미입증 단계와 기존 삭제 확대 검증을 남겼다.


## ALL006E344 · 최신 사용 가능 기기와295 후보

- 대표님은 현재 사용 가능한 기기가 iPhone11뿐이라고 답하셨다. 이 최신 지시에 따라 과거 iPhone11 제외를 대체하고 iPhone11 Pro에서 공통 화면을 검증한다. iPad/iPhone18 전용 게이트와 iPad background0/2는 별개 OPEN이다.
- 실제 iPhone11 Pro/iOS27.0.1은 연결·잠금 해제이며 primary com.taption.studio의 이전 버전은00.02.78(282)다. Documents에는 Avatars만 있고 Application Support에는 프로젝트/큐 폴더가 없다. 기존 editor_interface_settings 원시 plist와 avatar 파일들을 설치 전 보존했다. 초기 BatchCaptionQueue 하위 목록 실패는 해당 폴더 부재에 따른 것으로 기기 접근 불가로 단정하지 않는다. 근거 ALL006E344/phone11/{app-before,lock-before,root-inventory-before,documents-inventory-before,support-inventory-before,baseline-summary,avatars-before-manifest}.json 및 preferences-before.plist다.
- fresh fetch의 upstream/main과 HEAD가 모두8e28bb0e18b9a49986949631a89d7d72f68209d4다. QUE005B337 진단 추가로294 이후 소스가 바뀌어 기기 설치 직전에00.02.91(295)을 구분했다. 버전4소유자·8쌍 project labels·checkpoint4개·한 활성 release note 및 git diff --check PASS다. 동결 변경 경로26개와 정확한 파일 해시/patch/미추적 System.swift 사본은 candidate-source-state-r295.json/candidate-r295.patch/frozen-r295에 보존한다. 커밋·스테이징·푸시·새 worktree·archive/upload는 하지 않았다. 검증용 dirty Debug 소스이며 clean 배포 revision으로 주장하지 않는다.

- 295 추가 입증: 정식 iPhone device build와 test build exit0, 정확한 versionMatchesCurrentReleaseCheckpoint() 실기기 selector1실행/1통과/0실패/0스킵/0누락 PASS다. primary 앱 install exit0와 registry00.02.91(295), 기존 설정 plist 원시 바이트·아바타11개/18,898,910바이트의 개별 해시 보존 PASS를 확인했다. 근거 ALL006E344/phone11/{candidate-install-r295-source,install-preservation-verdict,version-checkpoint-r295-selector-audit}.json 및 같은 checkpoint xcresult다.
- 295 UI 전제: physical-ui-r295는 xcodebuild exit65이며 runner가 Timed out while enabling automation mode로 초기화하지 못했다. xcresult에는 System Failures의 합성 초기화 실패 노드1개가 있고 요청한 testRemoteControlSession()은 없으며 실제 명령 ready/ACK도 없다. 실제 UI selector0실행으로 분류하고 제품 실패/통과를 주장하지 않는다. 이 세션과 빌드 lock은 종료/해제됐다. 대표님께 iPhone 설정 → 개발자 → UI 자동화 활성화를 요청했으며 전제가 바뀌기 전 재시도하지 않는다. 실제 Help·설정 저장/취소·기기 재생은 OPEN이다. 근거 physical-ui-r295-{summary,tests}.json/physical-ui-prerequisite-verdict-r1.json 및 같은 로그/xcresult다.


- 최종 정적/범위 확인: 문서61개/로컬 링크18개/스킬9개/wrapper3개,00.02.91(295)의4소유자/8쌍 label/checkpoint4개/활성 노트 및 git diff --check PASS다. 동결된 앱·테스트·번역 소스 해시와 허용 변경26개가 같고 추가 경로는 없다. 실제 확장 compile command의 Swift5/sandbox/Lifetimes/regex를 확인했다. 최초 audit regex는 -Xfrontend로 분리된 Lifetimes 인수를 인식하지 못해 수정했으며 빌드는 반복하지 않았다. 기존 번역 검사 PASS는 변경 없는 동일 resources에 재사용한다. 근거 ALL006E344/phone11/{current-verdict,final-static-r295}.json이다. UI 자동화 답변 전 기기 테스트를 재시도하지 않고 실제 화면/기기 playback/배포를 OPEN으로 유지한다.

## QUE005B337 · background GPU 진단 컴파일

- 기존 만료·GPU guard·실행 정책을 유지한 채 continued_analysis_gpu_state 읽기 전용 로그를 세 소유자에 추가했다. session 재사용, request 준비/submit, handler 부착, 실제 background 진입과 GPU 필요 단계 차단에 supportedResources raw/request raw/handler·lease·만료·app 상태를 함께 기록한다. 미디어나 자막 내용은 로그에 추가하지 않았다.
- 정식 소유 lock과 Xcode27의 Swift5/sandbox/Lifetimes/regex flags 및 index store off로 generic build-for-testing exit0 PASS다. 이는 컴파일 근거이며 테스트 실행이나 runtime raw 측정으로 계산하지 않는다. 동일 입력에서 한 번 평가하던 guard를 중복 실행하지 않고 단일 결과로 로그/분기를 수행한다. 근거 QUE005B337/resume-r2/{source-prebuild.json,source-diff.patch,generic-build-r1.log,generic-build-r1.exit,generic-build-r1.xcresult}.
- Apple supportedResources 문서와 long-running tasks 공식 Markdown을 필요한 범위만 읽어 API 의미를 대조했다. entitlement true만으로 실제 gpu_supported=true를 주장하지 않는다. iPad의 동시 raw 값과 whole-background0/2 재검증은 OPEN이며295 설치 여부와 분리한다.

## HLP005F323 · 도움말 녹화 방향과 동작 구간 사본

- 원본은2732×2048/204프레임/163.071667초 H264이며 SHA4cc65c853715eb7e28585c1c8c21f3053f155df81ca37eaf7e8bec19dd9ae97f다. noautorotate 원본 픽셀은 정상 가로이고 잘못된 display matrix -45도가 재생 방향을 바꿨다. 최신 관찰로 과거 raw sideways 해석을 바로잡았다.
- 무재인코딩 capture-upright-lossless.mp4는 identity matrix이고 ISO-BMFF tkhd/mdat를 독립 파서로 검증했다. mdat payload SHA,204개 압축 packet SHA/size/flags 및 time base를 반영한 정확한 유리수 PTS/DTS/duration은 원본과 동일하다. negative control은 잘못된 matrix/시각 이동을 거부했다. 별도 source/normalized framehash에서204개 디코드 픽셀 SHA와 정확한 시각이 동일하며 두 decoder 로그는 비어 있다. 최초 null muxer의 시간 단위 반올림 경고는 후속 demux time base 디코드로 구분했다.
- home-to-photos-preview-final.mp4는 동작90.21초 부근부터 만든 파생 UI 도움말 미리보기다.8.000000초/240프레임/start0이며 첫 홈·마지막 Photos 화면의 정상 가로 방향을 직접 확인했다. fps30 파생 미리보기와 원본 압축/시각을 보존한 전체 사본을 구분한다. 초기 stream-copy trim34.936667초 및 input-seek preview6.166667초는 잘못된 trim 시도로 남기고 최종본으로 쓰지 않는다.
- 근거 HLP005F323/normalization-r1/{independent-container-audit,packet-preservation,final-verdict,preview-final-probe}.json, decoded-{source,normalized}.framehash 및 final-preview-{first,last}.jpg다. 실제 기기 playback·28개 전체 도움말은 OPEN이며 shipping assets는 교체하지 않았다.

## REL006D345 · 295 Simulator 검증 및 TestFlight 전달 · 2026-10-06

- 요청/범위: 대표님이 iPad를 가지고 출근하셨으므로 가능한 검증을 Simulator로 마치고 TestFlight에 올려 실제 기기 결과/로그를 받도록 명시적으로 승인했다. 기존 iPhone UI 자동화 답변을 전달 전제로 두지 않는다. Git 커밋·stage·push·branch/worktree 작업은 하지 않았다. 소스21개 파일 해시와 변경26개 경로가 이전295 동결 후보와 같으며 전체 앱 patch/미추적 System.swift를 별도 보존했다. clean commit 후보로 주장하지 않는다.
- Simulator build/정확한 테스트: 설치된 iOS27 runtime와 별도의 이번 실행 전용 DerivedData를 사용했다. 정식 build-for-testing PASS; SubtitleStylePopupViewTests의 speakerTabAppearsWhenSpeakerSettingsAreVisible(), speakerTabStaysHiddenWhenSpeakerSettingsAreHidden(), srtColorTagChoiceParticipatesInPopupSaveTransaction(), bothPopupSavePathsCommitTheEditorOwnedSRTFormat() 정확한 selector4개 실행4/통과4/실패0/스킵0/누락0. 근거 ios/Reports/REL006D345/simulator-focused-r1-selector-audit.json 및 xcresult/summary/tests.
- iPad Simulator 화면/저장: iPad Pro13-inch(M5),1376×1032pt에서 표시 키보드 행 제거/설정 System의 저장형식 중복 제거/화자 옆 System 탭 PASS. 문제 신고 제목·Upload/Email 중심은 y508.5 한 줄이며 이메일 동의 off/Mail 비활성/취소 PASS. 태그 선택 취소 후 디스크·재열기 plain 보존, 직접 저장 후 speakerColorTags, 확인창 저장 후 plain 및 재열기 PASS; editor 설정을 baseline으로 되돌렸다. My Defaults 메뉴는 자동화에서 열리지 않아 iPad 왕복 OPEN이다. 잘못된 좌표 방식 재열기가 내보내기 sheet를 연 초기 명령과 일시적 키보드 전환 명령은 보존했으며 저장 없이 취소한 뒤 native element tap/새 상태로 확인했다. product verdict는 ipad-simulator-settings-verdict.json.
- iPhone Simulator 화면/기본값: iPhone17e,390×844pt의 신규 테스트 전용 SRT로 편집 화면 진입. 표시 행 제거/신고 한 줄/설정 System 저장형식 중복 제거/화자 옆 System과366pt 폭 내 네 탭·형식 선택 표시 PASS. 신고 중심은 y440.5. 내 기본값으로 저장 시 user_style.json usesSpeakerColorTags=true를 읽었고 현재 editor format=plain 유지; 일반 draft에서 내 기본값 불러오기 후 실제 화자 색상 선택 표시 PASS; 취소 후 전체 editor interface 설정 baseline/plain과 일치한다. 실제 Simulator 사진은 iphone-default-before-load.jpg/iphone-default-loaded.jpg, 원시 기본값은 iphone-user-default-saved.json, product verdict는 iphone-simulator-settings-verdict.json. 이는 실제 iPhone18/11의 물리 관찰로 확대하지 않는다.
- 실행/제한: 각 Simulator의 RemoteControlUITests/testRemoteControlSession() 정확한 selector 실행1/통과1/실패0/스킵0/누락0, quit/exit0 및 owner lock 해제 PASS. transport PASS와 product assert를 분리했다. Simulator Translation 미지원 시스템 팝업은 닫고 진행했으며 SDK/source를 바꾸지 않았다. iPad/iPhone 두 Simulator만 본래 Shutdown으로 복귀했고 이번 실행의 inactive 재생성 가능 /tmp/taption-rel006d345-sim만 정리해 공간14.57GiB를 확보했다. 다른 Simulator/DerivedData/캐시·사용자 실기기 자료는 보존했다.
- 배포 진행: 동일295 소스의 canonical Release archive/export를 owner lock 아래 시작했다. archive/export/IPA·서명/ASC VALID/Internal/client 설치는 아직 각각 별도 판정한다. 미관찰 실제 자막 저장·취소/기본값, 삭제 확대, iPad background0/2·raw GPU, 도움말28개 실제 재생, 원본/청취/손/codec/자원 검증은 해당 기존 ID에서 OPEN으로 유지한다.

- REL006D345 배포 산출물: canonical archive721초/exit0 및 export28초/exit0, owner lock 해제 PASS. 최종 primary archive/IPA Info.plist와 TaptionBuildProvenance를 각각 읽어00.02.91(295)/8e28bb0e18b9a49986949631a89d7d72f68209d4-dirty 일치, 양쪽 codesign --verify --deep --strict PASS, GPU entitlement true, testFlightInternalTestingOnly true를 확인했다. IPA137692060바이트/SHA969a1562f9649b1d4a715b715cd7b572207dea53339a3564eb0a084966ed10e0. archive/export source 파일21개 동결 해시 그대로이며 실패를 우회해 소스·패키지/Package.resolved를 변경하지 않았다. 로그의 SwiftCompile exit0/no-output 진단과 기존 Sendable/C++17 경고는 final command/artifact PASS와 따로 archive-diagnostic-notes.json에 보존했다. live 실제 Swift frontend의 canonical Lifetimes/disable-sandbox/bare-slash-regex/Swift5는 expanded-release-compile-r4.json에서 확인했다. 앞선 r2/r3 ps 측정의 shell text 오검출/comm 잘림을 corrected argv0 기준으로 분리했다. Static git diff --check의 temp EOF 여백은 이번 수정 영역에서 바로 제거하고 재검사PASS다. 산출물 근거 REL006D345/artifact-admission-295.json/archive/export manifest 및 서명 로그.

- REL006D345 최종 전달 완료: 승인한 upload CLI는 오류 없이 전송/Apple 업로드 검증 대기를 마치고 exit0.02:00:55UTC API에서 build b4916602-fb18-449c-b2e8-9aa5add57963/295/VALID/INTERNAL_ONLY를 확인했다. 기존 Internal 그룹 bd60bcb3-e583-4915-b605-6b1deb16712b 관계에295가 있고 내부 true/테스터1명, ko/en-US 검증 안내 내용의 실제 API readback이 제안본과 정확히 같다. 웹 iOS 빌드00.02.91/295 및 Internal 그룹77개 빌드의 첫295가 테스트 중이며1명의 테스터로 노출된다. 테스터 화면에는 설치됨00.02.91(295)이 표시되지만 이는 ASC 서버 표시이며 직접 기기의 Help/registry/version/launch/behavior 관찰은 대표님에게 넘겨 OPEN으로 유지한다. 테스터 설치 표시는 실제 CUA 응답의 관찰 사실로 browser-observed-readback-295.json에 개인정보 없이 기록했고, 최종 증거 사진은 앱/Internal/295 테스트 중 표만 담았다. 최초 emit:false AX 저장본은 변경 없음/delta만 담았으므로 전체 Internal 그룹 AX를 명시적으로 다시 저장하고 그 본문과 사진으로 전달 판정을 검증했다. 불완전한 초기 저장본은 별도 흔적으로 보존했으며 product 또는 배포 실패로 계산하지 않는다.
- 최종 근거: ios/Reports/REL006D345/delivery-verdict-295.json, artifact-admission-295.json, upload-295.log/upload-295-exit.txt, asc-295-valid.json, asc-internal-readback.json, asc-beta-notes-readback.json, asc-build-295-ax.txt/asc-internal-builds-295-ax.txt, asc-internal-295.jpg. Chrome의 Internal 빌드 탭을 결과로 남겼다. REL006D345 완료 전달 항목만 temp.md에서 제거하고 새 채팅 프롬프트를 현재295 전달·대표님 실제 검증/로그 기준으로 갱신했다. SET/SUB/삭제 확대/GPU·원본·청취·손·도움말 등의 미관찰 실제 기준은 남겼다. Git stage/commit/push·브랜치·새 worktree와 .last_tested_sha 변경은 하지 않았다.

## STT006F353 · 추가 원본 인식 진단 후보 구현 (2026-10-06)

- 근거: LOG006A352의 이전 세션 audio_track_load -11828/-12847 4건과 failed1/completed0/statusok. 새295 세션 큐 처리0이므로295 회귀 판정은 하지 않는다.
- 변경 범위: NLESourceSubtitleRecognitionScheduler.swift, ContentViewModel+SourceSubtitleDomain.swift, ContentViewModel+WhisperRecognitionExecution.swift(본 인식 입력 로그만), 두 owner 테스트, AppUIStrings.swift/Language video_analysis 및 generated en/ko/catalog, temp.md/test.md. 기존 리뷰4건/기타 dirty 작업 보존.
- 정적 확인: Swift frontend parse5파일 exit0, build_localization.py check exit0, git diff --check exit0. 정적 확인은 typecheck/집중 테스트/runtime/배포 증거가 아니다. Reports/STT006F353/pre-edit-inputs.json·existing-input-preservation.json.
- 자원 제한: Mac ENOSPC로 초기 mkdir/patch 실패; 원본 스케줄러18283bytes/추가 Git diff0을 확인했다. 대표님이 공간 확보 중이며 소스 저장 후 Xcode build/test/archive는 아직 실행하지 않았다. 다른 작업/공용DD/295 archive/증거를 정리하지 않았다.
- 남은 gate: 정확한 focused selectors 실행/xcresult audit, 소스 동결, 다음 candidate version/빌드·TestFlight processing/Internal 노출, 대표님 iPad 실제 입력 재현·새 로그. 원래3개 삭제/외부경로/GPU background 검증 유지.

- STT006F353 후속: 정확한18개 selector를 requested-selectors.txt에 고정했고 run-focused-r1.sh의 zsh 구문 검사 PASS. 재사용 대상은 자체 FIX006C351 Simulator9A9B8A89(available/Shutdown); 다른 booted Simulator는 변경하지 않았다. 실행 스크립트의12GiB free-space preflight가 exit75로 차단했고 Xcode build/test는 시작하지 않았다. 약1.6GiB 남아 대표님 공간 확보 대기. 추가 source dispatch/live-input scope를 구분하고 structured extraction stage/domain/code를 기록했다. 마지막 Swift frontend parse exit0.

- STT006F353 실행 재개: Mac free9.9GiB와 동일 소스 hash 확인 후 과거 own Simulator DD 약3.4GiB 근거로 fresh lane8GiB admission을 적용했다. source freeze 후 build-for-testing exit0, exact18 requested/executed/passed18 failed0/skipped0/missing0/unexpected0; selector missing negative control/zero gate PASS. xcresult runtime AVAudioSession main-thread warnings6건 별도. Reports/STT006F353/focused-r1-selector-audit.json·focused-r1.xcresult.
- 후보 cut: fresh HEAD/upstream8e28bb0e18b9a49986949631a89d7d72f68209d4, ASC296 미사용 확인 후 AppVersion/pbxproj/4 checkpoint literals/active release note를00.02.92(296)로 함께 갱신. 이전295 note를Reports에 보존. 버전-only delta의 Simulator build/test checkpoint exact1/1 failed0/skipped0/missing0, warnings0. checkpoint-r1-selector-audit.json.
- 자원/동결: 두 실행 종료·own DD compiler0·공용 lock없음 확인 뒤 /tmp/taption-stt006f353-sim만 정리해 free6073126912→10652790784bytes. Reports/xcresults/다른DD/295archive 보존. appInputs30 SHA와 candidate source.patch·untracked System.swift 사본 고정. archive/export exit0 및 서명·actual bundle version92/build296/provenance/Internal-only/GPU entitlement 확인. artifact-admission-296.json. 초기 exit0/no-output compiler diagnostic은 이전295와 같은 비최종 진단으로 source/package patch 없이 archive PASS. codesign human-readable entitlement 출력의 harness plist parse는 :- XML 방식으로 수정 후 재검증; 앱 재빌드하지 않음.
- 업로드: 서버가137718968bytes IPA를 오류 없이 접수했고 wrapper --wait는 Apple PROCESSING 대기 중. ASC VALID/Internal group/tester/notes proof 전에는 배포 완료로 닫지 않음. 실제 iPad 입력 원인, 원래3개 삭제, Files/legacy root, Save/Cancel/My Defaults 및 iPad whole-background0/2는 OPEN.

- STT006F353 전달 완료: upload296 exit0; ASC build1839f0db-14f3-46d1-9e91-6ecc282260eb,00.02.92(296),VALID/INTERNAL_ONLY, Internal build 포함·tester1·IN_BETA_TESTING, beta notes ko/en-US 저장/readback PASS. source appInputs30 모두 freeze SHA 유지. Reports/STT006F353/delivery-verdict-296.json·asc-internal-readback.json·asc-beta-build-details-296.json·artifact-admission-296.json. beta detail의 초기 잘못된 endpoint404는 server response의 buildBetaDetail related link로 바로잡아 GET 확인; 앱 결함/재빌드 아님.
- 브라우저: agent-created Chrome tab이 ASC login/authResult=FAILED로 이동해 실제 화면 readback은 UNPROVED_LOGIN_SESSION. 로그인·비밀번호·권한 변경을 요구하지 않고 해당 임시 탭만 닫았다. API의 그룹/테스터/IN_BETA_TESTING 사실과 실제 iPad 설치/실행/동작을 구분한다. Owner iPad 최신296 재현·로그 대기; audio-read rootcause/원래3개 삭제/legacy Files/자막 My Defaults/whole-background0/2는 유지. Git stage/commit/push와57·78큐 접근·재개 없음.

## GIT006C355 · main commit/push 및 clean worktree (2026-10-06)

- 원인/승인: 대표님이 current approved changes의 main commit/push 및 clean worktree를 명시적으로 요청.35 path scope와 STT006F353 frozen appInputs30 SHA 동일 확인; 기존18 recognition/UI selectors+version checkpoint1/1 및 FIX006C35126 logical/34case evidence 재사용. app code를 바꾸거나 빌드를 반복하지 않는다.
- 해결/완료 기준: 명시적 stage allowlist35개를 main code/docs commit으로 일반 push, 완료 entry 제거·handoff current authorization 정리의 docs commit을 추가 push. local/remote main SHA 일치와 porcelain clean을 최종 확인한다. Reports/GIT006C355/git-delivery-verdict.json이 실제 source/closeout commit SHA와 final remote/clean receipt를 보존한다. build296은 commit 전8e28bb0e1-dirty source provenance+STT source freeze/patch이며 이후 Git commit SHA를 installed/distributed provenance로 대체하지 않는다.
- 사전 원격 확인: fresh HEAD/upstream/API main8e28bb0e18b9a49986949631a89d7d72f68209d4. GitHub branch metadata protected=false, registered Actions workflow0. protection/rules detail endpoints private plan403으로 unavailable이며 상세 보호/CI PASS를 주장하지 않는다. Force/bypass/branch/worktree 생성 없음.

- 실행 결과: source/docs commit `66b9eec617cdcdbd3b8af82d1b876bb4f3d65738`를 upstream/main에 일반 push 성공. 첫 push 후 remote main=HEAD·porcelain empty를 실제 확인했다. 승인 staged35경로·frozen appInputs30개(삭제 상태 포함) 일치, version/localization/documentation/diff 검사는 모두 PASS. Git 완료 entry만 temp.md에서 제거하고 현재 handoff의 이전 승인/소스 상태 문구를 갱신한다. 후속 문서 closeout commit과 최종 원격·clean은 위 ignored receipt에 남긴다. 실기기 OPEN과296 내장 소스 provenance는 그대로 보존한다.

## LOG006D356 · 새 프로젝트 삭제 실패 로그 확인 중 (2026-10-06)

- 시작 상태: main...upstream/main, porcelain clean, ba1dc1a42. 기존296 동결 소스/리뷰 수정이 커밋된 상태이며 이번 읽기로 앱 소스·Git index·기기·큐는 변경하지 않았다.
- 가장 최신 전체 iCloud 로그는 Plan 앱의 TaptionLogs-20261006-153239.txt(첫 줄 Taption Plan diagnostics)다. Studio 삭제와 관련 없는 로그이므로 그 오류를 원인으로 사용하지 않는다. Studio 컨테이너의 최신은12:33:49의295 gzip이며 이전 LOG006A352와 같은 파일이다. Studio 폴더에 placeholder .icloud 파일도 없었다. 새 업로드 파일/시각 확인을 요청했으며 삭제 원인은 아직 미확정이다.

- 재확인: 대표님이 방금 업로드했다고 알려주신 뒤60초간 기다려 Studio 폴더를 다시 확인했으나 최신 파일은 여전히12:33의295 gzip이다. 전체 iCloud의 오늘 TaptionLogs 파일명 검색에서도 새 Studio 패키지/placeholder는 보이지 않았다. 새 삭제 실패 이벤트 확보 전에는 원인을 단정하거나 소스를 변경하지 않았다.

- 재업로드/대표님 화면과 Mac 불일치: Studio 직접 목록·숨김 항목·Spotlight와 대상 container metadata query를 확인했다. query23개(폴더2/파일21) 중 최신은12:33 파일이다. brctl status의 Studio last-sync는2026-10-06 12:39:09.234, background 상태였다. Finder로 해당 폴더를 열어foreground로 전환 후20초 기다려도last-sync/최신 파일은 동일하다. Mac 동기화 관측의 한계이며 iPad의 업로드 실패로 단정하지 않는다. 다른 앱 컨테이너의 로그는 제외했고 계정 변경·동기화 서비스 종료/초기화·자료 삭제는 하지 않았다.

- 첨부 확보/판독: TaptionLogs-20261006-162742.txt.gz gzip471938bytes/SHA8cc4e0b49f23eb271c95ce08b44deea5e26833e942e566518467391f5665a7cd, decoded6952017bytes. header와07:27:24.615Z app_launched는296/00.02.92, iPadOS27.0.1이고 내장 소스8e28bb0e1-dirty는296 출처와 일치한다. 새9E2062EA session의16:27:39.212KST project_browser_project_deleted는collection.json·removedtrue·recent_purgedtrue·statusok다. 패키지 전체 삭제 이벤트1/실패0이며 사용자 관찰의 대상3개와 매칭할 ID/종류·삭제 후 카드 목록은 기록되지 않았다. 삭제 handler가 성공했다고 보고한 사실과 실제 파일/화면/재등장을 구분한다. 원인 미확정, PRJ006F339는OPEN. 카드를 바로 유지/재등장 또는 다른 대상 실패 중 어느 상황인지 대표님께 문의했다. 증거 analysis-verdict-162742.json과 보존 gzip/decoded 사본이며 앱 소스·기기·큐 변경 없음.

- 대표님 실제 관찰: 삭제 후 카드가 그대로 남는다. 첨부 화면은16:57:31의삭제 실패/최근 프로젝트 사용 불가를 표시하며16:27 첨부 패키지보다30분 뒤의 별도 실패다. 최근 모음 열기는manifest 존재/handler 검사에서사용 불가를 표시하고, 삭제는missing manifest라도저장queue ID/schema/collection경로·접근 가능한 ancestor 검증을 요구한다. 미존재/이전sandbox/권한/provider/문서invalid 중 어느 실패인지는새오류 reason을 확보해야 구분된다. 사용자 데이터 보존을 위해관측 없이카탈로그 강제제거/원본삭제/임의sandbox치환은 하지 않았다.16:57 실패직후로그를 요청했다.

## LOG006D356 · 17:10 첨부 로그 삭제 실패 판독 완료

- 파일: TaptionLogs-20261006-171049.txt.gz, gzip 511326bytes/SHA e08b1721a9b4a668a68f8195a3012a3302ead91d33106236198e2d0cb4dd3ef1, decoded 7503443bytes. header와 16:57·17:10 launch 모두 00.02.92(296)/8e28bb0e1-dirty/iPadOS27.0.1이다.
- 실제 실패: 16:57:31.487 및 17:10:18.961/20.795/26.591/29.745/32.450/35.080의 7건은 모두 collection.json을 찾지 못함·recent_purged=false다. 16:27:39와 17:10:23의 별도 2건은 handler 성공으로 보고됐다. 실패 대상의 ID/종류/path/error domain·code는 기존 로그에 없어 같은 프로젝트의 재등장·이전 sandbox·provider 권한 중 무엇인지 확정하지 않는다. 삭제 완료로 넘어가지 못해 카드가 유지되는 상황은 대표님 화면·관찰과 일치한다.
- 원인 구분/후속: missing fallback은 queue binding/ID와 읽을 수 있는 승인 ancestor를 요구한다. ancestor bookmark를 해석하기 전에 persisted raw URL prefix로 제한하는 결함을 확인해 FIX006D357에서 실제 resolve 대상으로 검사하도록 고쳤다. 이 결함이 대표님 7건 모두의 물리 원인인지는 미측정이다. 실제 프로젝트·미디어·큐에는 접근하거나 변경하지 않았다. LOG 판독 완료 항목만 temp.md에서 제거하며 FIX와 PRJ의 미검증 gate는 유지한다. Reports/LOG006D356/analysis-verdict-171049.json과 gzip/decoded 사본을 보존했다.

## FIX006D357 · bookmark ancestor 검사 수정·검증 대기

- 수정: BatchCaptionQueueStore missing-manifest fallback에서 reference.resolve() 후 실제 root prefix를 검사한다. 저장 raw URL이 옛 경로여도 유효한 bookmark가 실제 ancestor이면 missing 증명이 가능하며, raw prefix만 맞고 resolved target이 다른 폴더이면 거부한다. queue ID/binding·권한·native/original 보호·pending/complete 기준은 유지한다.
- 진단: ContentViewModel 삭제 요청/성공/실패에 collection ID·child ID·source kind·bookmark/stale/scope flags·존재 여부·목록 matching count와 NSError domain/code/underlying을 남긴다. 일반 entry의 raw path는 entry_id에 추가하지 않는다. fileExists=false를 새로운 삭제 승인 근거로 사용하지 않는다.
- 테스트 구현: core missingManifestDeletionUsesResolvedAncestorBookmark(child:)는 실제 Foundation bookmark와 불일치 저장 URL의 group/child 2사례에서 native 삭제·retained MOV 보존·cold restore/late-save 차단을 검사한다. missingManifestDeletionRejectsUnrelatedOrDeniedResolvedAncestor(denied:) 2사례는 허위 raw prefix/다른 bookmark 대상과 권한 거부에서 queue/native bytes·marker 미변경을 검사한다. UI projectBrowserMissingCollectionDeletionPublishesOrPreservesCatalog(failed:) 2사례는 실제 queue missing 삭제 후 브라우저/최근/catalog와 cold reload 제거, 실패 시 행 보존·정확한 오류 진단을 검사한다. 새 3 logical/6 parameter cases는 아직 실행하지 않았다. 전체 변경 범위의 정확한 12 selectors/20 cases를 requested-selectors.txt에 지정했다.
- 실행/제한: Swift5/bare-slash-regex frontend parse 4파일 exit0와 git diff --check PASS다. host 여유 약 350MiB→229MiB이고 다른 Plan/Encoder Xcode 작업이 진행 중이므로 자체 빌드/락/DD/Simulator를 시작하지 않았다. Xcode build/test는 NOT_RUN, 실기기/새 archive/upload도 NOT_RUN이다. 타 작업 산출물·사용자 자료·기존 296 archive는 보존하고 대표님께 공간 확보를 요청했다. 새 후보 버전은 소스 검증 뒤 기기·배포 직전에 지정한다. 현재 TestFlight 296에는 이번 수정이 포함되지 않는다.

- 마지막 자원 확인: host 여유가 1.9GiB로 증가했지만 신규 검증 lane의 8GiB 전제에는 미달한다. Reports/FIX006D357/run-focused-r1.sh에 동일한 canonical flags·owner lock·12 exact selectors·별도 own DD의 재개 명령을 보존했으며 실행하지 않았다. 문서 검사 61 Markdown/18 links/9 skills/3 wrappers와 diff check는 통과했다.

- 수정 우선 후속 보완: 동일한 queue ID/schema/child 목록·folder binding으로만 모음 bookmark 실제 대상을 복원한다. bookmark가 없으면 저장된 부모 grant의 실제 root와 recorded suffix로 하나의 contained 후보만 허용한다. 복수 후보·symlink 이탈은 거부하고 초기 manifest 읽기 전에도 해당 parent scope를 유지한다. 옮겨진 project.assets 안의 original source URL은 보호 목록에 더해 원본 삭제를 막는다. 복원 경로를 UI 내보내기 잠금보다 먼저 계산하고 child subtree 잠금과 editor closure도 그 경로로 판정한다. 다른 child는 독립적으로 처리한다. 허용 4개 소스·테스트 파일 외의 앱 소유자는 변경하지 않았다.
- 추가 테스트 구현: bound collection bookmark의 group/child×manifest 있음/없음 4사례, ID/경로/schema 거부 1사례, parent grant만 있는 legacy collection 4사례, grant 충돌/symlink 이탈 2사례, 옮겨진 assets의 원본 보호 group/child 2사례, UI 복원된 그룹/자식의 active export 잠금과 sibling negative control 2사례를 추가했다. 기존 12 logical/20cases에서 총 18 logical/35cases를 지정했고 실행 결과는 아직 대기 중이다.
- macOS 독립 관측: BookmarkAuthorityProbe.swift를 canonical Swift5/sandbox-disabled/Lifetimes/regex flags와 owner lock으로 빌드했다. 최초 JSON redirection은 일시 ENOSPC로 실패해 실행되지 않았고, 이후 동일 binary를 직접 실행해 6 checks/6 PASS·exit0을 확인했다. 실제 Foundation bookmark는 불일치 저장 URL과 달리 원래 grant root를 해석했으며, 없는 collection.json 읽기는 NSCocoaErrorDomain260이고 다른 bookmark target은 ancestor가 아니었다. 잘못된 raw guard와 actual target을 구별하는 negative control이다. 앱 Core/UI 실행이나 iPad 권한 증거로 확대하지 않는다. 이후 bookmark-authority-probe.json 저장을 완료했다.
- 검증 재개: host 여유가 14GiB로 늘어 source-freeze-r1.json의 4입력을 동결하고 App Simulator build-for-testing r1을 시작했다. /tmp/taption-fix006d357-sim만 새로 생성하고 기존 FIX006C351 own Simulator를 사용한다. 공용 owner lock·Swift5/Lifetimes/sandbox-disabled/regex/indexNO를 유지한다. 타 작업 산출물·Simulator·실제 프로젝트/57·78 큐는 변경하지 않는다.

- r1 실제 결과: build-for-testing exit0와 expanded Taption compiler의 Swift5/Lifetimes/sandbox-disabled/regex/indexNO를 확인했다. focused exit65, xcresult18 logical 실행/16 PASS/2 FAIL·매개변수 포함35 실행/31 PASS/4 FAIL·스킵0·누락0이다. 5 issues는 기존 folder가 남은 parent-only 복원에서 거부되지 않은 사례와 XML fixture 비교 오류다. 원본 보호 거부 자체는 발생했지만 전체 XML을 내부 텍스트와 비교해 두 parameter cases가 실패했다. 초기 임시 case 출력0은 잘못된 집계였으며 raw Arguments 노드에서31/4로 재집계해 focused-r1-result.json에 저장했다. 테스트 PASS로 취급하지 않는다. exact selector/argument audit와 zero-execution gate는 각각 실패 원인/실행 여부를 구분한다.
- xcresult 추출: 동일 bundle의 summary/tests 첫 병렬 읽기는 초기 database.sqlite3 생성 충돌로 summary만 exit64였다. tests가 완료된 뒤 summary를 순차 재시도해 exit0이며 원본 xcresult는 보존했다. 이후 같은 bundle의 추출은 순차 수행한다.
- r2 원인 수정/동결: parent-only 복원은 recorded collection folder가 남아 있으면 다른 grant로 redirect하지 않는다. 이는 fileExists를 삭제 승인으로 사용하지 않고 위험한 경로 변경을 거부하는 guard다. 두 보호 fixture는 삭제 전 전체 Data와 비교하며 unrelated/denied 사례는 resolver가 원래 manifest를 유지함도 확인한다. 같은4파일 중 Core owner/테스트2개만 수정하고 parse/diff PASS 후 source-freeze-r2.json의4입력을 동결했다. 전체 resolver와 UI lock에 영향이 있어 동일18 selectors/35cases를 검증한다. r1 성공 build의 own DD와 최소2GiB incremental 전제·같은 공용 owner lock을 사용해 r2를 시작했다. 새 버전/배포/실기기 PASS는 아직 없다.

- r2 최종 소스 검증: build/test exit0, xcresult exact18 logical/35cases PASS·실패0·스킵0·누락0이다. 모든 boolean argument 조합을 실제 Arguments 노드와 대조했고 missing selector/argument admission negative controls와 zero-execution min18 gate도 PASS다. 동일 artifact의 summary/tests를 순차 추출했다.4 frozen hashes가 그대로이며 source-validation-r2.json/selector-verdict/xcresult를 보존한다. AVAudioSession main-thread warning은 r1/r2 각각8개로 별도 기록한다. 이 수치는 audio/physical PASS가 아니다.
- 후보 준비: 이전 TestFlight 요청의 승인 범위로00.02.93(297)을 AppVersion.swift/pbxproj8pairs/TaptionTests4literals/활성 release note에 함께 지정했다. 이전296 note 사본은 Reports/FIX006D357에 보존하고 active note는1개다. 정적 version48 dependency entries/engine01.26.00·documentation61 Markdown/18links/9skills/3wrappers·diff/shell syntax PASS다. 정확한 TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()1개를 같은 own incremental DD와 lock으로 실행 중이다. 앱 동작은 r2에서 동결한 삭제 수정과 같고 version만 바꿨다. 실제297 install/launch/삭제·TestFlight upload/Internal visibility는 아직 입증하지 않았다.

- 297 checkpoint/동결 완료: build/test exit0, exact version selector1실행/1PASS·실패0·스킵0·누락0, missing-selector negative control/zero-execution PASS다. 소스 freeze·allowlist11변경경로 일치·staged0을 확인했다.4 app inputs와 r2 behavior4입력, base ba1dc1a42436b53ad132447662d8b695f3af259a-dirty 및 소스/테스트 patch를 source-freeze-before-archive.json과 candidate-297-*.patch에 보존한다. 이미 배포된296의8e28-dirty 출처를 바꿔 부르지 않는다.
- 공간/배포 전제: 자체 /tmp/taption-fix006d357-sim은 완료된3 xcresults·로그·audit와 소스를 보존하고 사용 중 xcodebuild/swift-frontend/clang 없음·완료 exit0을 확인한 뒤 정리했다.4.17GiB 회수 후 여유6.16GiB였으나 동시 작업으로 다시4.53GiB로 줄었다. 다른 작업·공유 /tmp/sg-dd/SourcePackages·296 archive·사용자 프로젝트/57·78큐는 보존했다. archive-export-297.sh 실제 사전 검사 exit75(최소8GiB 미충족), lock/Xcode/archive/export/upload를 시작하지 않았다. 정식 빌드 실패나 product 실패가 아니라 unmet resource prerequisite다. 공간 확보 async 문의 중이며 전제가 충족되면 같은297으로 재개한다. 기존 DD의 완료/삭제된 실행 핸들을 반복하지 않는다.
- 전제 변경/아카이브 재개: 실제 host 여유8.72GiB를 확인해 source-freeze-before-archive.json의4 app inputs가 그대로인 같은297으로 canonical archive/export를 시작했다. 공용 owner lock을 사용하고 /tmp/sg-dd의 기존 Release lane을 재사용한다. 자원 전제가 바뀌어 재시도했으며 앱 소스를 변경하거나 후보 번호를 다시 늘리지 않았다. 공간 문의는 실제 측정으로 해결됐고 추가 답변을 배포 승인으로 간주하지 않았다. archive-precondition-r2.json에 관측을 보존했다. archive/IPA 서명·내장 metadata·upload/VALID/Internal/tester 노출은 각 완료 후 별도로 판정한다.
- 정식297 산출물: canonical archive/export exit0, duration1877s archive manifest와 두 서명 검증 PASS다. archive/IPA 모두 com.taption.studio/00.02.93/297/ba1dc1a42436b53ad132447662d8b695f3af259a-dirty와 frozen4 app inputs를 확인했다. Internal-only export·continued-processing GPU entitlement도 유지된다. IPA137728511bytes, SHA256792ebffa1f07feafb5e23ac7e1edaa21d98bfad868658dbf6d9c726496d8a956, artifact-admission-297.json에 identity/signature를 보존했다. executable의 resolved_checkpoint_bookmark/matching_browser_count_after/project_browser_project_delete_requested3개 신규 진단 문자열을 확인했다. 검사용 own IPA 추출 디렉터리만 완료 후 제거했고 원본 IPA/archive는 유지한다.
- Xcode 로그 분리: quiet archive에서 SwiftCompile의 "exit code0 but produced no further output" 메시지2개가 출력됐으나 최종 archive/export 명령은 각각0으로 끝났다. 해당 SpeechRuntimeKit의 fresh objects12개·module/diagnostics와 실제 App Release frontend의 Swift5/Lifetimes/sandbox-disabled/regex flags를 관측했다. 메시지만으로 source/dependency 결함을 판정하지 않고 archive-diagnostic-verdict.json에 보존한다. 실제 서명/metadata/new-code admission은 별도 PASS다. 다른 프로젝트의 로그/캐시를 검색하거나 SourcePackages/Package.resolved를 변경하지 않았다.
- 업로드 시작: 검증된 IPA 해시를 확인한 upload-297.py로 canonical upload_testflight.sh를 실행했다. 아직 upload exit/processing/VALID/Internal/tester visibility는 대기 중이고 실제 iPad install/launch/삭제/재실행은 OPEN이다.
- 297 전달 완료: upload exit0와 Apple UPLOAD SUCCEEDED를 확인했다. ASC build bba0f265-5c4c-4d50-81b4-933304cbdf15는 VALID/INTERNAL_ONLY/미만료이며00.02.93(297)이다. 지정 Internal 그룹에 build 포함·tester1·IN_BETA_TESTING, en-US/ko 안내 정확한 text readback PASS다. 내부 상태 조회를 betaBuildDetails로 잘못 지정해 PATH_ERROR404가 발생했던 실행은 보존한다. 서버 response의 buildBetaDetail.related 경로로 고쳐 순차 재실행했고 기존 group 연결은 중복하지 않았다. 앱 소스/IPA는 변경하지 않았다. API 조회 경로 오류는 product 실패나 업로드 실패가 아니다.
- 최종 경계/근거: delivery-verdict-297.json에 source18 logical/35cases, version1/1, archive/export/signature/upload/VALID/Internal/tester/notes를 분리했다. 바뀐11경로는 allowlist와 일치하고 stage/commit/push는 없다. 실제 사용자 프로젝트·원본·57/78큐에 접근하지 않았으므로 보존을 새 실기기 해시 검사 PASS로 부르지 않는다. browser UI·297 device install/launch/원래3개 삭제·즉시 Home 목록·재실행·새로그는 OPEN이며 temp.md의 FIX006D357/PRJ006F339를 유지한다. 이전296의8e28-dirty 바이너리와 새297의ba1dc-dirty를 구분한다. 자체 완료/삭제된 Simulator DD 핸들·성공한 빌드/업로드를 반복하지 않는다.

## GIT006D358 · main 커밋·푸시 후 추가 TestFlight 후보 (2026-10-06)

- 원인/승인: 대표님 명시 요청으로 현재 삭제 수정11경로의 main commit/push/clean과 추가 TestFlight/Internal 전달을 수행한다. 사용자 프로젝트·원본·57/78큐에는 접근하거나 변경하지 않는다.
- 시작 근거: git status main...upstream/main의 승인된11경로 미커밋/unstaged, upstream fetch 후 divergence0/0, HEAD ba1dc1a42436b53ad132447662d8b695f3af259a다. GitHub branch 직접 조회 protected=false, workflows total_count0; 보호/CI가 있다는 주장을 하지 않는다.
- 검증 재사용: FIX006D357/source-freeze-r2.json의 CoreStore/ContentViewModel/두 집중 테스트 SHA256가 모두 현재 파일과 일치한다. 기존18 logical/35cases passed·failed0/skipped0/missing0을 재사용하며 unchanged behavior 테스트는 반복하지 않는다. 실제 iPad3개 삭제·재실행은 이 근거로 닫지 않는다.
- 후보 사전 조회: ASC297 VALID/00.02.93, build298 검색0건이다. 추가 업로드는 VERSIONING.md의 owner-requested additional upload 계약에 따라 unique298을 사용하고 patch/build를 함께 올린다. 기존297의 ba1dc-dirty source/IPA/API 근거는 불변이다.
- 자원 전제: host free 약2.2GiB, 다른 프로젝트 Xcode 실행 중. 새 Simulator lane/정식 archive의 공간 전제를 만족하기 전 Xcode를 시작하지 않는다. 기존 자체 DD는 삭제됐으므로 incremental lane으로 오인하지 않는다. 다른 세션 DD/캐시/산출물은 정리하지 않는다. Generated receipts는 ios/Reports/GIT006D358/에 저장한다.
- Git source 완료: 승인11경로만 stage 후 main9c63c93528aee78c17138cb4e02d427c342d504d에 commit·일반 push exit0. git ls-remote와 local SHA 일치, divergence0/0, porcelain clean, git show HEAD:ios/taption.xcodeproj/project.pbxproj의297/00.02.93 각각8값 일치를 확인했다. git-source-fix-push-verdict.json에 기록한다. 이전 배포297의 내장 ba1dc-dirty SHA는 바뀌지 않았다.
- 추가 전달의 미충족 전제: 2026-10-06T11:11:21Z host2.527GiB, active Xcode0이며 필요8GiB 미달이다. 새298을 아직 cut/build/archive/upload하지 않았다. own 새 Simulator DD도 존재하지 않는다. 준비한8 bounded helper/context/selectors와 한/영 beta notes2locales의 Python/zsh syntax만 PASS이며 이는 새 앱 build/test/upload PASS가 아니다. 공간 요청을 전달했고 resource-observations.jsonl/prepared-workflow.json에 재개 범위를 남겼다.
- 문서 종료/재개: Git source 완료와 TestFlight298 미완료를 temp.md/handoff에 반영하고 temp/test2경로만 docs closeout commit/push한다. 최종SHA/원격/porcelain 및 shared lock 상태는 git-delivery-verdict.json에 기록한다. GIT006D358 전체 항목과 FIX006D357/PRJ의 실제 삭제 검증은 OPEN으로 유지한다. 완료한35cases/297 API 전달은 재실행하지 않으며 공간이 확보되면 unique298의 버전 checkpoint와 정식 배포만 이어서 수행한다.

## DEV006I359 · 연결 iPad 실기기 검증 (2026-10-06)

- 승인/시작: 대표님 iPad 사용 가능·테스트 진행 요청. git status main clean/HEAD1c3240cfe, upstream fetch 완료. list_test_devices와 devicectl JSON에서 연결 물리 iPad14,6/27.0.1을 동적으로 선택했고 passcodeRequired=false/unlockedSinceBoot=true다. 기기·설치앱 raw JSON은 Reports/DEV006I359/에 저장한다.
- 첫 gate: 실제 registry는00.02.92(296), accessible container/installed developer runner·TestFlight 앱을 확인했다. 삭제 수정297은 아직 이 기기에 설치/readback되지 않았으므로296으로 수정 검증 PASS를 만들지 않는다.297 archive/IPA/내장ba1dc-dirty와 기존18logical/35cases는 별도 immutable 근거다.
- 보존/범위: 대표님 실제3개 프로젝트는 보존하며 통제 fixture의 확인 취소·삭제·Home 즉시 갱신·cold relaunch·파일/카탈로그를 측정한다. 기존57/78큐 raw JSON과 최근/collection catalog를 설치 전에 복사하고 종료 후 byte/hash를 대조한다. UI 명령 transport는 기기 동작 검증 건수와 분리한다.
- runner 사전 근거: 로컬 man xcodebuild.xctestrun은 UseDestinationArtifacts=true에서 target/test runner를 설치하지 않으며 TestHostBundleIdentifier/TestBundleDestinationRelativePath/UITargetAppBundleIdentifier를 요구한다. 기존 installed remote runner를 이 모드로 사용해 구형 target 앱 자동 재설치를 피한다. 해당 man 구간·runner manifest·exact selector·현재 앱/runner 설치 registry를 보존하고 먼저 transport readiness를 확인한다.
- 자원: host free23.837GiB로 이전2.434GiB 부족 전제가 바뀌었다. GIT006D358의 추가298은 이번 물리297 검증 후 같은 승인으로 이어서 수행한다. 다른 프로젝트 빌드/lock/캐시를 정리하거나 중단하지 않는다.
- 보존 baseline: queue57 271624bytes/SHA113fd2333f66863dd304d2610b72242d908cf7b51492cc3160950610cff8ebc4, queue78 396085bytes/SHAff4173a3b845ecb0316eaa35151d45f90ecb7b43e96def9ab5f1cf7dbdf8f860. 모두 stopped/resumeOnForeground=false. current.txt36bytes와 preferences382446bytes도 복사했다. 최근/collection catalog는 각각4entries/13201bytes/SHA271b3ac4d30af929c6b370695a4403a2b9620273a39590b17669323e2a7b30a6. 이전 관측이 아닌 현재 설치 전 readback이며 종료 after 대조는 아직 없다.
- 기기 runner r1/r2: r1 exit70은 profile output path 누락, own 절대 ClangProfileDataDirectoryPath로 고친 r2는 exit65·Timed out while enabling automation mode다. r2 summary total1/passed0/failed1/skipped0은 Runner (2535) encountered an error synthetic case이며 요청 RemoteControlUITests/testRemoteControlSession()은 tests tree에 없고 실제 UI 명령0다. aggregate를 요청 테스트 실행1로 부르지 않는다. UseDestinationArtifacts로 target은00.02.92(296)/같은 번들URL 유지다. host automation mode disabled_auth_bypass_on_demand는 iPad 설정 상태가 아니다. 대표님께 iPad UI 자동화 사용·TestFlight297 업데이트 상태를 요청했고 동일 전제 재실행은 하지 않는다. raw r1/r2·classification·before 사본을 보존했다.
- 독립 배포 재개: iPad automation 답변을 기다리는 동안 GIT006D358의 기존 추가 upload 승인을 진행한다. ASC298미사용 재조회·삭제4inputs 해시 일치 후00.02.94(298)의 version4owners를 함께 cut했고 static version48entries/engine01.26.00/checkpoint4literals·documentation61/18links/9skills/3wrappers·diff PASS. 허용7paths가 정확히 일치한다. 변경 없는35cases는 재사용하며 fresh own Simulator의 exact version selector1개를 실행하고 실제 xcresult로 확인할 예정이다. 후보 commit/source freeze 전후와 API/device는 별도 근거다.
- 298 Simulator checkpoint 완료: fresh own DD의 build/test 모두exit0, exact versionMatchesCurrentReleaseCheckpoint()1executed/1passed/0failed/0skipped/missing0. xcresult summary/tests를 같은 bundle에서 순차 추출했고 audit negative missing-selector·zero-execution min1도PASS다.7 frozen inputs는 실행 전후 동일하며 expanded Swift driver5/Lifetimes/disable-sandbox/regex/indexNO 모두true다. r2 삭제18/35는 source해시와 함께 재사용한다. own DD는 후속 source 결함 재현 가능성 때문에 아직 보존하며 다른 DD는 정리하지 않는다.
- 물리 focused 계획: UI automation 전제와 독립적인 앱 target XCTest/Swift Testing lane에서 동일 삭제18selectors+version1, 합계19 logical/36cases를 실제 iPad에서 실행한다. 신규 플랫폼 Foundation/bookmark/sandbox가 검증 이유이며 Simulator 반복이 아니다. 두 ContentViewModel selector의 임시 project/defaults suite·unique private queue ID/선택 current 미변경을 직접 확인했다. 사용자3개와 queue57/78은 쓰거나 삭제하지 않는다. test-host(Debug) install/readback/실행과 normal restore/Release TestFlight 및 실제 Home gesture를 분리한다.
- 298 물리 r1 FAIL: build-for-testing exit0·test exit65. 설치 registry00.02.94(298)와 built testhost내장ce906a46c50193cc5ed859ed6b8a81642f103f9d·test plugin을 분리해 기록했다. 실제 exact19logical/36cases 모두 matched,17logical/32cases PASS·2logical/4cases FAIL·8assertion issues다. protectedSourceRejectionPreservesEditsAndAllNativeTrees(child:)와 relocatedCollectionOriginalInsideAssetsBlocksDeletion(child:)의 group/child 모두 원본 보호 거부가 없었고 원본/native bytes를 읽지 못했다. user media가 아닌 owned tmp originals의 삭제이며 source 후보298의 실제 제품 결함이다. argument/missing selector negative controls는 동작했다. signed archive/upload는 진행하지 않는다.
- 설치/테스트 보존 after r1: queue57/78/current.txt raw byte/SHA 동일. preferences42bytes/empty dictionary와 두 catalog 소실을 관측했다. ContentViewModelTests.init()가 Bundle.main domain을 무조건 지우는 공통 초기화까지 확인하지 못했다. 앱 process가 없는 상태에서 before preferences382446bytes/SHA399cdaa55b850190acbea0bee34e29a7afb4f12585c7e081f0192adabbf96968을 원래 Library/Preferences/com.taption.studio.plist로 복사했고 즉시 readback raw identical/catalog4다. preferences-restoration/restoration-receipt.json을 보존한다. daemon cache/재실행 후 meaning·catalog 검증은 OPEN이며 UI suite를 다시 무조건 초기화하지 않는다.

## FIX006P360 · iPad 원본 보호·물리 테스트 환경 복구 (2026-10-06)

- 원인/구별: actual test data/throw records에서 minimal bookmark가 /var URL을 반환하고 native enumerator의 /private/var assets raw path 비교가 보호를 누락한다. nativeProjectDeletionURLs는 source를 resolvingSymlinksInPath만 처리하고 enum url.path와 비교한다. 기존 canonicalFilePath의 /private alias 정규화를 양쪽에 적용한다. relocated original 및 ordinary protected original 둘 다 같은 보호 소유자다. actual35 deletion logic/parameters+version1이 실행돼 단순 UI automation harness 실패와 구별됐다.
- 추가 owner/기준: BatchCaptionCollectionStore.swift(nativeProjectDeletionURLs)와 ContentViewModelTests.swift(init)를 위 정확한 이유로 allowlist에 추가한다. Shared UI suite의 physical destructive domain reset을 차단하고 명시적인 own backup path의 domain을 API로 복원한다. 기존 regression의 기대를 약화하지 않는다. before/after physical and Simulator evidence·frozen hashes·전체 original domain/cat/queues readback은 Reports/FIX006P360와DEV006I359에 저장한다. 실제3개 삭제/Rendered Home gesture는 계속 별도 gate다.
- 후보 경계: 이미 cut/installed test-host298의 sourcece906과Simulator1/1·physicalFAIL은 불변으로 보존한다. 이후 app source가 달라지므로298로 재설치/배포하지 않는다. source Simulator regression 통과 후00.02.95(299) patch/build를 함께 cut하고 clean main candidate commit/push·299 physical/정식 archive/내장SHA/ASC Internal을 진행한다. 추가 upload/main authorization은 이전 사용자 지시에서 유지된다.

- 수정 Simulator r2: build/test exit0, exact18 logical/35 parameter cases PASS·failed0/skipped0/missing0, zero-execution 및 missing selector/argument 음성 대조 PASS. 6개 frozen source/test 입력은 before/after SHA 동일하다. preflight는 기존 Simulator admission exit 파일 경로를 잘못 참조해 Xcode 실행 전 exit1이었고 실제 통과 파일로 전제만 수정한 뒤 실행했다. Reports/FIX006P360/focused-r2-selector-verdict.json, zero-execution-r2.json, source-freeze-after-simulator.json, simulator-preflight-repair.json에 기록했다.
- 299 cut: ASC filter version299 matching0을 새로 확인한 후 00.02.95/299를 AppVersion·소문자 pbxproj 8쌍·checkpoint4literals·활성95note에 함께 반영했다. 94note 사본은 Reports/FIX006P360/RELEASE_v00.02.94-before-299.md에 보존한다. 변경 행동은 source Simulator 통과 후 처음 cut했고, 같은 label298로 물리 재설치/업로드하지 않는다. source 검증과 후보 physical/distribution gates는 분리한다.


## DEV006I359 / FIX006P360 / GIT006D358 · 299 iPad 및 전달 (2026-10-07 KST)

- Binary source5f299ea823e5e3aac218e9250b73adbb032b4479 clean main에서 동결·commit/push 후 검증. Simulator18logical/35cases와 iPad native19logical/36cases 모두 PASS·failed/skipped/missing0, 기존 원본 보호 실패4조건 PASS. physical-unit-r2-selector-verdict.json 및 xcresult가 정확한 selector/Boolean 조건 실행 근거다.
- 물리 테스트 공통 preferences reset으로298에서 설정이 비워진 오류는 인정·수정했다. Simulator에만 reset하고299 물리 테스트는 명시적 baseline을 UserDefaults API로 복원했다. after-unit-r2는 원래382446bytes/해시/12keys/catalog4와 동일하다. 정상299 앱 설치/normal/cold relaunch 및 UI 후 전체 설정·catalog JSON 의미 동일,57/78큐/current 원시바이트 동일. collections Data는 JSON key 순서만 바뀌므로 raw receipts의 false와 catalog-semantic-verdict의 true를 구분한다.
- UI 자동화 사용자 활성화 후 r3는 실제 메뉴 전 홈 카드 열기 실패를 재현했으나 세션 중단으로 정상종료 결과가 없다. r4 exact TaptionUITests/RemoteControlUITests/testRemoteControlSession()1/1 PASS·실패/skip0, 그룹 목록3개·삭제 context menu·한국어 원본/SRT/MOV 보존 안내·확인창 바깥 닫기·목록 유지 화면을 확인했다. cold 직후 사진은 splash라 최종Home 근거로 쓰지 않았다. r5 exact동일selector1/1 PASS로 activate·카드존재 wait 후 rendered Home4개 사진을 추가 확인했다. commands/ui-r4-confirm, ui-r4-cancel, ui-r5-home 및 각 tree/results가 원시 근거다. 실제3개/통제fixture 긍정 UI삭제는 미실행 OPEN이며 사용자 프로젝트를 삭제하지 않았다.
- 정상 앱 runtime299 및 installed registry299는 확인했으나 installed sourceSHA 직접 readback은 OPEN. LLDB attach host crash를 앱 crash로 분류하지 않는다. archive/IPA generated embedded source5f299는 별도 PASS다.
- canonical299 archive/export/signature/GPU/internal-only/source/version/build/upload 모두 PASS/exit0. ASC build53c734f9-c2fa-47a6-b15f-2bb5ed8ae2ad VALID/INTERNAL_ONLY, Internal groupbd60bcb3-e583-4915-b605-6b1deb16712b build포함, tester1/IN_BETA_TESTING, ko/en-US authored notes readback PASS. Reports/FIX006P360/delivery-verdict-299.json. TestFlight client299 설치와 ASC website 화면은 미관측이다. archive log의 exit0/no-output diagnostic2개는 canonical exit0·fresh signed artifact와 함께 보존했다.
- 남은 실제 삭제 및 runtimeSHA gate는 DEV006I359/FIX006D357에 유지한다. .last_tested_sha는 미입증 gate 때문에 갱신하지 않는다. 후속 문서commit은 binarysource5f299와 구분한다.

- GIT006D358 종료: 승인3개 문서만 eb242b9b7에 commit/push했고 main/upstream 동일·porcelain clean 확인. 완료 tracker 제거 종료도 같은 승인으로 commit/push한다. binary source5f299 및 실제 삭제 OPEN은 불변이다.


## FIX007D361 · 남은3개 실제 삭제 완료 (2026-10-07 01:00 KST)

- 사용자 명시적 실제삭제 승인 후299 iPad에서 D3 모음 삭제 재현: NSCocoa260/POSIX2, project_existsfalse/recent_purgedfalse. 3개 모음의 local checkpoint/catalog는 같은 이전 Taption Documents root0A853478...에 바인딩돼 있으나 app-document-roots에는 새설치 root1개만 있었다. Documents/COR004V314 및 project 내부모음은 현재sandbox inventory에 없고 Documents/project에는 내보낸 SRT57개만 존재했다. 알 수 없는 모든 다른 앱Documents를 rebase하지 않고 이번 데이터의 이전root1개만 roots-before backup 후 root 이력에 복구했다. source 변경이나 다른label 설치는 없다.
- 기존299 UI에서 D3DA1CB4-737C-4113-8693-ACCD3C11EF7A,17B5366E-0E4C-4D9B-B195-ED7C9531A7ED,8B93826D-8D00-42BF-9E3D-5035FD9F393C 순서로 메뉴→삭제→확인을 실제 실행했다. 각 project_browser_project_deleted statusok/removedtrue/recent_purgedtrue/matching_browser_count_after0. 연결개별카드까지 제거되고3→2→1→0 화면기록을 보존했다. cold launch8초후 Home0 사진 및 tree로 비재등장 확인. RemoteControl exact testRemoteControlSession()1/1 PASS, failed/skipped0.
- 두 최근catalog 모두0; 나머지10개 preference value 동일. queue57/78/current rawbytes 동일. exportedSRT57 inventory/name/size/modtime 동일(개별content해시 비교로 표현하지 않음). 실제모음파일은 이미없었으므로 삭제는 legacy missing-project 완료marker와 catalog 정리를 기존안전경로가 수행했다. 사용자원본/exports에 삭제작업 없음.
- 원시근거 ios/Reports/FIX007D361/roots-before.json,roots-repaired.json,documents.json,projects.json,projects-after.json,deletion-success.jsonl,ui-summary.json,ui-tests.json,verdict.json; 화면 DEV006I359/commands/ui-r6-repaired-delete1/2/3 및 ui-r6-cold-final. 큰원시로그에 bookmarkaccess자료가 있어 외부전송하지 않는다.
- FIX007D361/FIX006D357 실제삭제gate 완료. installedruntimeSHA/별도TestFlightclient readback은 이전미입증상태이며 이번삭제성공과 구분한다.


## REV007D362 · scoped 다방면 코드리뷰 및300 cut

- 최근 변경8e28bb0e1..d5c180d0b를 삭제/권한/retry·외부URL소유권·원본/exports·mainactor/catalog/cancel·기본값/format·STT/GPU진단·물리test prefs·릴리스provenance 관점으로 검토했다. P1 한 건: nativeProjectDeletionURLs의 fileExists false가 denied child traversal도 missing으로 처리했다. 실제chmod와 extracted owner로 old emptyplan0→fixedCocoa257 차이를 확인했다. attributes preflight 및 기존permission test child/group양조건으로 수정했다. 추가 새blocker는 범위 내 미발견이며 전체repo/실제STT/background 검증으로 표현하지 않는다.
- ASC300 unused를 조회하고 sourcefreeze 뒤 네version소유자를00.02.96/300으로cut. 물리baseline은 이미삭제된catalog0인 현재prefs이며 이전catalog4를 복원하지 않는다. Reports/REV007D362/review.json 및 actual-owner-permission-before/after logs.


## REV007D362 · 300 검증·Internal 전달 완료 (2026-10-07 KST)

- Clean binarysource7bbd701c4550843d5fbf6dbd039bc58a69c50eb9 main commit/push 후 실행. Static version8pairs/checkpoint4/documentation61/18links/9skills/3wrappers 및48dependency/engine01.26.00 PASS. 범위9paths(source/test2+version/checkpoint/project/old-newrelease note+temp/test)만commit했다.
- shared /tmp/sg-dd의FluidAudio/SnapshotTesting Package.swift 누락으로physical build-r2 exit74·compile/test0. 원본실패로그보존·공유산출물손대지 않고전용DD freshresolve로전제변경 후r3만 재시도했다. expanded WhisperKit compile 명령의Swift5/Lifetimes/disable-sandbox/bare-slash-regex 모두확인.
- physical build/test-r3 exit0; exact19 selectors/37argumentcases 전부PASS·failed/skipped/missing0. nativeTreePermissionRejectionDoesNotRecordDeletionIntent(child:)false/true가 실제chmod 권한거부/edits bytes·hasUserEdits·marker없음/permission복구후retry까지PASS. missing-selector/argument 음성대조 및zero gatePASS. physical-unit-r3-summary/tests/selector-verdict와 xcresult 근거.
- 최신catalog0인preferences baseline을Documents/REV007D362에명시 stage하고nativeAPI복원해 userdata보존. after-unit은12keys/catalog0 rawbytes·의미 동일. canonical normal300 build exit0·generatedsource7bbd/noTestPlugins·install/launch success 및runtimeapp_launched00.02.96/300. r7 exactRemoteControl1/1 PASS 후8초cold Home0 실제사진/tree, after-normal preferences의미·catalog0 및queue57/78/current rawbytes 동일. 설치앱직접SHA/TestFlightclient 설치는미관측으로구분한다.
- archive/export/signatures/GPU/internal-only/source/version/build admission/upload 모두PASS/exit0. ASC buildcd77bc80-0f2f-47ac-b1eb-55ad8028c483 VALID/INTERNAL_ONLY, Internal groupbd60bcb3-e583-4915-b605-6b1deb16712b containsbuild, tester1/IN_BETA_TESTING 및authoredko/en-US notes readbackPASS. delivery-verdict-300.json·artifact-admission-300.json·asc-internal-readback.json·upload-300.log 참조. TestFlightclient/ASCwebsite화면은별도미관측이다.9frozeninputs hash불변.
- REV007D362 scopedreview/수정/검증/배포 완료로tracker제거. 기존외부Files/iPhone실물/STT입력실패/whole-background0/2/listening gate는미완료 유지. 문서종료commit은binarysource7bbd와별도이며최종main/upstream/clean은Reports/REV007D362/final-git.json에기록한다.


## UI007S363 · 300 iPad 자막 설정 왕복·설치 SHA (2026-10-07 KST)

- 대표님 다음 작업 ㄱㄱ 승인으로 기존 정상300 앱에서 진행했다. 앱 소스/버전/설치/업로드 변경 없이 도움말 버전 상세의00.02.96/300 및 전체 소스SHA7bbd701c4550843d5fbf6dbd039bc58a69c50eb9를 직접 읽었다. commands/ui-r8-version-tree.txt와 화면이 설치 앱 readback 근거이며 archive provenance와 구분한다.
- 실제 시스템 탭 일반→화자 색상 선택 후 바깥 저장 확인창 취소/재열기에서 일반 유지. 내 기본값 저장은 user_style.json에 현재 draft의usesSpeakerColorTags=true를 기록했으나 prefs 전체와recent_style 원시 bytes는 변경하지 않았다. 불러오기에서 화자 색상 표시, 취소/재열기에서 일반 유지. 불러온 draft의 명시적 Save 후prefs subtitleSaveFormat=speakerColorTags 및recent flag=true를 확인했다.
- 일반 선택/Save로 복원 후editor settings JSON 의미가 원래와 동일하고 나머지11개 prefs 값은 raw 동일. editor Data의 key 순서만 달라 raw 비교와 의미 비교를 분리했다. 원래recent_style raw4730bytes를 복원했고 원래 없던user_style는 trial bytes 일치 확인 후 그 파일만 AFC로 제거했다. 최종 디렉터리에는recent_style만 있고 cold relaunch 뒤 시스템 탭 일반 표시 PASS.57/78큐/current는 원래 bytes/해시 동일. Reports/UI007S363/verdict.json·queues-verdict.json 및baseline/final 사본 참조.
- Exact TaptionUITests/RemoteControlUITests/testRemoteControlSession()1/1 PASS, failed/skipped0, xcresult의 test node명 확인. UI wrapper가 즉시 재열기 후 system tab not found로 실패한 명령은 보존했고 현재 editor 화면을 다시 측정한 뒤 wait 추가 명령에서 복원 PASS. UI test 총괄 PASS만으로 모든 명령이 통과했다고 표현하지 않는다.
- ui-r8-final-home/ui-r8-home0 파일명에도 실제 화면은 빈 editor다. Home 버튼 뒤 Home 전환은 관측하지 못했으며 새 Home0 증거로 사용하지 않는다. Catalog0 데이터는prefs로 보존 확인했고 기존r7 Home0 근거와 별개다. 실제 프로젝트 export/iPhone/external Files/STT입력/whole-background0/2/listening 및TestFlight client 설치는 미입증 유지.

## SNP010L373 · iPad 컷 완료 후 자막 자동 스냅 로그 진단 (2026-10-10 KST)

- 현재 iPad 앱 목록은00.02.98(302), 현재 세션의 speech generated-by SHA는43c3fbe638769c901fd53e93c0845af92a9302f8다.08:54 iCloud 로그보다 최신인 앱 컨테이너 latest.jsonl/input.jsonl을 직접 읽었다. automation4968행은 세션A0D46300의15:10:24~15:17:07, input은 여러 세션을 포함해 현재 세션만 구분했다. ingestion.json에 크기·해시, device-log-files.json에 기기 파일 시각을 보존했다.
- 15:10:47.262 컷 분석 status=ok, 107669프레임/59.94fps(약 29분 56초), 230컷 확정/230분할/231클립이다. 이전 44분/159291프레임 문제와 구분한다. 유지된 209개 경계에서 자막 스냅 설정 true/실행 허용 false/스냅 게시 0건이며 동시 완료 보류·concurrent subtitle revision 보호가 켜져 있다. 최종 batch 변경 0, 15:10:47.503 both_complete의 alignment_enabled=false, 15:10:47.660 최종 자막 게시의 magnet=false/snapped edge 0, 15:10:47.940 자막 인식 status=ok다.
- 코드 진단: 자막 자동 스냅의 Popup→ContentView→updateSubtitleAutoSnapToCutEnabled는 설정 저장과 미저장 상태만 변경하며 확정 컷/현재 자막 재적용 호출이 없다. 별도 컷·공백 정렬 스위치도 다음 인식 시작용 설정만 바꾼다. 컷 적용·정렬·설정·팝업·루트 바인딩5개 파일은302 runtime SHA와 현재303에서 해시가 동일하다. 따라서 완료 후 토글만 켜서 스냅되지 않는 직접적인 경로 누락은 현재303에도 남아 있다.
- 제한/보존: 초반 로그가 롤링되어 실행별 arm이 처음부터 꺼져 있었는지 전경 편집 보호로 해제됐는지 미확정이다. 보호 flag만으로 사용자 수동 편집이나 STT 자동 게시 오인을 단정하지 않는다. 해당 토글의 정확한 시각 이벤트도 없다. 저장된 별도 컷·공백 설정true와 실시간 실행 arm=false를 구분했고, 없는 auto-snap preference 키를false로 해석하지 않았다. iPad 화면·설정은 읽기만 했으며 앱/프로젝트/미디어/실행 상태를 변경하지 않았다.
- 근거/후속: Reports/SNP010L373/diagnosis.md, diagnosis-verdict.json, selected-events.json, source-owner-comparison.json, current-setting-readback.json, ipad-current-screen.png 및 원시 로그. 진단은 완료했고 사후 토글 적용 수정과 실기기 검증은temp.md에 남겼다. 소스 수정·테스트/빌드·설치·Git 커밋/푸시는 실행하지 않았다.


## SNP010L373 · 분석 완료 후 자동 스냅 수정 / DEV010I374 새 후보

- 대표님이 자동 스냅 수정·새 후보 main 커밋/푸시·iPad 설치/검증을 명시 승인했다.
- OFF→ON 콜백에서 현재 완료 문서의 내부 정확 컷만 정책에 전달한다. 비컷 간격은 유지하며 원본 overlay를 먼저 갱신하고 화면1회·Undo1회를 게시한다. 진행 중 분석/인식/편집은 현재 소유자에게 맡기고 적용/생략 사유를 기록한다.
- 변경 소유자4개는 Reports/SNP010L373/implementation-allowlist.json과 source-freeze.json에 고정했다. 시뮬레이터 exact12/12 PASS(신규5·회귀7), 실패/스킵/누락0. focused-fix-r1.xcresult 및 focused-fix-r1-verdict.json. 신규 테스트는 OFF→ON·반복ON·OFF·비컷 간격·입력 없음·24/59.94fps·진행 중 상태·즉시 게시1회·Undo/Redo·overlay 직렬화 복원을 확인한다.
- 이전303 iPad native exact7/7 PASS는 비교 기준이다(Reports/DEV010I374/native-r1-verdict.json). 실프로젝트 전체611122635bytes/2248파일 사본과 해시를 보존했다. 새304의 설치/직접readback/실화면은 아직 진행 중이며 시뮬레이터 결과와 구분한다.

- 후보304: main e066425b9f4318abf19a416ced4119d0320e4b87 일반 push·원격SHA/clean PASS. canonical build/서명/기기 provisioning/내장SHA 일치 PASS. 실행파일 SHA256 7fc325bfc11002c5cb2ddd0fdd4d4d0ad21bef2a00a8ba5b5070ca1a73081af4. 정상 앱은 handoff/00.03.00-304-20261010T065215Z/Taption.app에 봉인했다.
- iPad exact13/13 PASS: native-304-r1.xcresult, native-304-verdict.json. 새5개·기존7개·버전 checkpoint1개 모두 실행, 실패/스킵/누락0. 앞선 잠금 획득 실패는 다른 기기 테스트의 전제이며 Xcode를 실행하지 않았고, 해당 작업 종료 뒤 같은 후보로 실행했다.
- UI는 harness 전제 미충족: ui-r1.xcresult aggregate Failed/runner failure1은 초기화 실패이며 테스트 본문/조작 실행0이다. iPad OS의 Enable UI Automation 암호 창을 ui-start-state.png로 확인했다. ui-r1-verdict.json. 대표님께 기기에서 직접 인증을 요청했고 미실행 명령은 재시도하지 않았다.
- UI 실패 후 봉인 정상304를 재설치했다. normal-restore-304.json, normal-final-launch-304-r2.json, normal-final-apps-304.json은 설치/실행 명령/설치 목록 성공을 각각 증명한다. Help 전체SHA와 실제 스냅/저장 화면은 아직 인증 대기다. 최초 최종launch 명령은 옵션 순서 오류64이며 올바른 옵션 위치로 재호출0; 앱 소스 변경은 없다.
- 보존 최종 PASS: 설치 전후2248파일/611122635bytes 모두 동일, 누락/변경/추가0. Preferences147·Taption3·project137·BatchCaptionQueue1961이며57/78큐의 queue.json도 동일하다. Reports/DEV010I374/preservation-304-verdict.json 및 전후 manifest에 바이트/SHA256을 보존했다.
- 최종 정상 앱 실행의 기기 app_launched 로그는00.03.00/304다(runtime-launch-304.json). 전체SHA 직접 도움말은 인증 전제로 남겨뒀다. delivery-verdict-304.json에 각 gate를 분리했다. 실화면이 미검증이므로 handoff/.last_tested_sha는 이번304로 승격하지 않는다.


## DEV010I374 / SNP010L373 · 304 iPad 자동 스냅 화면·저장 검증 완료 (2026-10-10 KST)

- 대표님이 iPad 인증을 완료한 후 동일 동결 후보 e066425b9f4318abf19a416ced4119d0320e4b87 / 00.03.00 (304)를 검증했다. 앱 소스·버전은 변경하지 않았다. 도움말 화면에서 버전·빌드·전체 SHA를 직접 읽었다(commands/37403-version.txt/jpg). 앞선 인증 대기 기록은 이 후속 결과로 해소한다.
- 기존 저장 프로젝트의 별도 사본(29분 56초, 107669프레임, 60000/1001fps, 231클립·정확 컷230개)을 열어 실제 영상·자막·타임라인을 확인했다. 화면에서 자동 스냅 OFF→ON 후 로그의 changed_edge_count=270, cut_count=230, status=applied를 확인했다. “후면인 것 같고요” 종료는3328→3325프레임(55.52→55.47초)으로 컷에 정렬됐다. 화면 ON과 변경 결과는 ui-r2-interruption.png, 적용 로그는 ui-r2-snap-log.jsonl이다.
- 실제 Undo 한 번으로 원래 시간값과587행이 복원됐고, Redo 한 번으로 정렬된582행이 돌아왔다. 저장 버튼은 원본을 덮어쓰지 않고 Documents/project의 포르쉐바이브_취합_2 프로젝트를 생성했다. 앱 종료·재실행 후 최근 목록에서 이 프로젝트를 다시 열어 영상과 정렬된 시간값/582행의 유지를 확인했다. commands/37421-aligned/undo, 37422-redo/save-menu, 37423-cold-home, 37424-reopened의 텍스트·스크린샷과37421~37425 완료 영수증을 보존했다.
- 저장 파일 검증 PASS: 실제 자막490개의 ID·문구·화자 등 시간 외 필드가 모두 같고, 바뀐 실제 자막 경계270개가 적용 로그와 일치한다. 원본FPS·전체107669프레임·클립231개 레코드·정확 컷230개 근거가 동일하다. FCPXML/SRT/프레임 sidecar의 크기·SHA256이 manifest와 일치한다. 저장 sidecar572레코드와 공백을 포함한 화면582행은 구분했다. Reports/DEV010I374/physical-snap-verdict-304.json 및 verify-physical-snap.py.
- 자동화 결과는 분리했다. ui-r2.xcresult는 “Test crashed with signal kill”로 Failed이며 원인은 확정하지 않는다. 명령37420은 완료 영수증이 없어 성공으로 세지 않고, 이미 끝난 스냅을 다시 적용하지 않았다. 같은 앱 상태에서 재개한 ui-r3.xcresult는 정확한 TaptionUITests/RemoteControlUITests/testRemoteControlSession() 1/1 PASS(실패·스킵·누락0), 후속5개 명령의 모든 op 성공이다. ui-r3-verdict.json / ui-r3-command-verdict.json. 이미 통과한 Simulator12/12·iPad native13/13은 재사용했다.
- 첫 사본 입력은 준비 과정의 FCPXML 변경과 frame manifest 해시가 불일치해 열기 거부됐다. fixture-invalid-input에 보존한 뒤9개 변경 파일을 원본과 바이트 동일하게 복원했고 정상 열림을 확인했다. 제품 소스 수정이나 실제 원본 손상으로 분류하지 않는다. fixture-pristine-restoration.json.
- UI 후 전체 재대조 PASS: 기존 project137파일·353588035bytes와 BatchCaptionQueue1961파일·257147372bytes가 모두 바이트/해시 동일하며57/78큐도 그대로다. 기존 Taption 설정3파일 및 나머지 Preferences146파일이 동일하다. com.taption.studio.plist만 최근 프로젝트·사본 폴더 접근·자동 스냅ON 키3개가 변경됐고 기존 최근/접근 항목은 모두 동일하게 보존됐다. 기존2248파일 누락0, 검증용 _2 프로젝트20파일 추가만 허용했다. preservation-ui-304-verdict.json 및 전후 manifest.
- 테스트 종료 후 봉인된 일반304 앱(실행파일 SHA256 7fc325bfc11002c5cb2ddd0fdd4d4d0ad21bef2a00a8ba5b5070ca1a73081af4, XCTest plugin 없음)을 다시 검증·설치했다. 설치/실행 명령/설치목록 모두 성공이고, 새 세션273F7BBB-88DF-4755-975E-15566F8ACEF6의16:33:26 KST app_launched가00.03.00/304다. 최근 프로젝트를 표시한 일반 앱의 Home 화면도 관찰했다. normal-ui-final-restore/launch/apps-304.json, normal-ui-final-runtime-launch.json, normal-ui-final-screen.png.
- 완료/제한: DEV010I374와SNP010L373의 요청 기준을 완료해 temp.md에서 제거하고 handoff/.last_tested_sha를 정확한 후보 e066425b9f4318abf19a416ced4119d0320e4b87로 갱신했다. 소스4개 동결 해시 동일. 44분159291프레임 원본·실제 Whisper cold/warm·발열/에너지·청취는 OPT010C370/CUT010L369에 남으며 이번 화면 검증으로 닫지 않는다. 이번 TestFlight 업로드는 요청·실행되지 않았다. 후속 기록 커밋은 설치 후보와 구분한다.


## CUT010L369 / OPT010C370 · iPad304 원본 접근 점검과 구간 비용 비교 (2026-10-10 KST)

- 대표님의 다음 진행 지시로 현재 main657de6a4f/clean 및 freshly fetched upstream 일치, iPad14,6 연결·304 설치를 확인했다. 같은 e066425b9f4318abf19a416ced4119d0320e4b87 후보의 컴파일 산출물과 봉인 일반 앱을 재사용했으며 새 앱 소스/버전/모델을 만들지 않았다. 허용 기록은 temp.md/test.md·활성304 릴리스 노트, Reports/CUT010L369/physical-304/와 기존304 handoff다.
- 44분17.5초 프로젝트는 기존 사본40파일/193375569bytes 그대로 Documents/CUT010L369에 준비했다. UI로845자막·1클립·159291프레임·60000/1001fps와 manifest 유효를 확인했으나, 사진 영상은 asset_not_found였다. 현재 session76344A04-5278-4D31-8987-94D94742F4F9의 photo_access_status=granted·reattached0 및 “Selected Photos video was not found.”를 보존했다. 참조 ID는FC95BEA7-7F1B-4032-ADD6-DE08C49E3596C/L0/001이며 대표님에게 현재 Photos/Files 원본 위치를 요청했다. 컷 분석을 시작하지 않았고 삭제/손상·수정 실패로 단정하지 않는다. long-original-precondition.json / media-access-events.json / commands/36909-opened.jpg.
- UI harness exact1/1 PASS는 세션 완료 근거다.36901의 메뉴 탐색 tap1개는 not found여서 해당 전체 명령을 성공 처리하지 않았다. 실제 화면 재조회 후36903~36909의 중심 터치로 사본을 열었다. ui-long-r1.xcresult / ui-long-r1-verdict.json 및 명령별 영수증에 별도 기록했다. 외부 Activity Monitor는 PID/이름을 찾지 못해 측정 전제 미충족이며 연속 최대RSS나 에너지 PASS가 아니다.
- 독립 진행: iPad에서8704프레임·160×96 H.264·60000/1001fps·정밀도+10의4096→8192→8192→4096 비교를 실행했다. exact productionWindowSizesKeepAuthoredCutsAcrossBothSeams()와 encodedCutsCrossWindowSeamsAtTheirOriginalFrames() 2/2 PASS, 실패/스킵/누락0(396.619초). 최초 lock 대기는 다른 owner65024 때문에 Xcode 미실행이었고, owner 종료·동일 후보를 확인한 후 실행했다. 앱 및 봉인 엔진은 수정하지 않았다.
- 네 번 모두 독립 정답2048/4096/6144/8192프레임과 순차 게시가 정확히 일치했다.4096의 전체92.90/93.08초·첫 컷42.41/42.43초·50ms 표본 최대RSS456.9/471.9MiB,8192의 전체88.09/88.37초·첫 컷80.79/81.08초·RSS476.8/476.4MiB였다. 모든 종료 발열 raw0(nominal). 후반 쌍은 전체5.06% 단축에 첫 컷1.91배 지연이며 기본4096을 유지한다. 초기 발열·에너지·실제4K·긴 원본·STT 비용으로 일반화하지 않는다. interaction/heat pacing은 이 native 비교에서 비활성이다.
- 감사 PASS: 요청/실효 크기·순서·FPS·정답·문맥 프레임·캐시 크기·표본 수와 정확 selector를 대조했다. 한 프레임 변조/실효 크기 불일치/누락 iteration/Simulator 혼입/zero execution 음성 대조 모두 거부했다. source3개가 후보 Git blob과 바이트 동일하다. ipad-ab-verdict.json, ipad-ab-selector-verdict.json, ipad-ab-metrics.json, audit-ipad-ab.py, result.md. 콘솔에는 Fig -19431 2건 및 VTPixelTransferSession -536870206 39620건이 있으며 원인 미확정이다. 테스트 통과를 warning 부재로 표현하지 않는다.
- 정상 앱 복원 PASS: 검증한 봉인 일반304 재설치·실행·설치목록 성공,17:07:08 KST 새 session98BFC9E3-F4C1-48E4-9316-448B6F5EDE35의 app_launched00.03.00/304 및 Home 화면을 확인했다. normal-restore-admission.json / normal-restore.json / normal-launch.json / normal-apps.json / normal-final-launch-readback.json / normal-final-screen.png.
- 보존 PASS: 직전 DEV010I374 snapshot2268파일과 비교해 기존 project157파일/375332647bytes·BatchCaptionQueue1961파일/257147372bytes 및57/78큐가 바이트/해시 동일하다. Taption3·Preferences146파일도 동일하며 main plist만 최근 사본·사본 폴더 접근 키2개가 변경됐다. 기존 최근5개·접근4개 entry는 의미가 그대로고 각각1개씩 추가됐다. 기준 영역 누락/추가0. preservation-verdict.json 및 전후 manifest.
- 남음: 실제159291프레임 원본 접근/전체 분석, 점진 전환·정답 검수·실제 모델 cold/warm·에너지/연속 메모리·취소/백그라운드·동시 편집·저장/재열기는 temp.md에 유지한다. 기본 설정과 앱 소스는 변경하지 않았고 이번 TestFlight 작업은 없다. .last_tested_sha는 기존 자동 스냅 검증이 완료된 e066425b9를 유지하며 이 추가 미관찰 기준을 PASS로 확대하지 않는다.


## CUT010A375 · 앨범 30분 영상 iPad 전체 분석·저장·재열기 검증 (2026-10-10 KST)

- 대표님이 앨범의 30분 영상을 지정했다. main4bc7a7b31/clean·upstream fetch 일치와 같은 봉인304/e066425b9f4318abf19a416ced4119d0320e4b87을 확인했다. 앱 소스·버전·봉인 엔진은 바꾸지 않았다. Reports/CUT010L369/photos-30m-304/에 명령·원시 로그·화면·판정을 보존했다.
- 앨범에서29:56.278·3840×2160·60000/1001fps·107669프레임의 포르쉐바이브_취합.mp4를 직접 선택해 새1클립 문서로 열었다. Photos AAFD2B58-194F-4671-8F28-DFBEDF1CB414/L0/001, cache_hit=false, photos_direct 성공. 정밀도+10·standalone_manual·동시 자동 자막 없음,17:24:05.112 KST run1251378D-7455-4E81-AFA5-7A9ED1428DDA 시작.
- 전체 분석 기능 완료:18:53:35.241 KST status=ok,89분30.129초. 최종231개 고유 컷·232클립이다. 기존230개 경계는 프레임이 모두 같고79733프레임(22:10.212)1개가 추가 복구 경로에서 들어왔다. 최초 컷 게시까지78분43.954초였다. 준비75분10.533초 안에 특징 계산74분08.061초가 포함된다. 후보 계산213.465초, 추가 후보17곳 검사629.234초다.323005 decoded/sample 합계를 별도 디코딩 횟수나 속도 개선으로 해석하지 않는다. analysis-verdict.json / merged-analysis-run.jsonl / final-cut-frames.json.
- 품질 발견은 OPEN:79729/79732/79733/79736 실화면은 같은 인물·배경의 움직임이 이어지며 밝기가 급변한다.79733 컷은 밝기 변화 오탐이 의심된다. CUT010F376에 원본 구간 검수와 앱 소유 복구 판정 후속을 남겼으며 전체 컷 정확도 PASS로 닫지 않았다. commands/37581-added-cut-before/at.jpg 및37582-added-cut-minus4/plus3.jpg.
- 장시간 상태:65%/107601프레임 표시는 수 분 유지된 뒤90%로 진행됐다. 봉인 엔진1.3.4의 기록된 소스fb860658에서 프레임 루프 후 특징 비교 완료까지 진행 콜백이 없는 구간을 확인했다. 라이브 스택은 확보하지 못했다. 자원 변경 로그653건의 최대 관측RSS862.016MiB, 관측 발열nominal·메모리 압력normal이다. 연속 최대값·에너지·속도 개선의 증거는 아니다. Time Profiler20초 요청은 확인한PID3146을 찾지 못해 실제 기록이 없었다. stalled-progress-observation.json.
- 저장·재열기 PASS:Documents/project의 별도 포르쉐바이브_취합_3에 저장했다. 원본FPS·크기·Photos 참조·107669프레임 연속 범위,231컷/232클립과 FCPXML/SRT/프레임 sidecar의 크기·해시가 일치한다. 앱 종료·cold 실행 후 manifest 유효,232클립 전부 사진 영상 재연결·실패0, 실제 영상 및79736프레임 복원을 확인했다. 이전 컷 버튼은 저장한79733프레임으로 이동했다. saved-project-verdict.json / reopen-verdict.json / commands/37584~37586 화면·영수증.
- exact TaptionUITests/RemoteControlUITests/testRemoteControlSession()1/1 PASS(실패·스킵·누락0).87개 명령 완료 영수증과150개 op를 분리했다.37577 get은 완료 후 진행 세부뷰가 사라져 exists=false였으며 성공 op로 세지 않았다. 나머지149op는 성공이다. 최초 실행은 다른 owner67811의 lock 대기로 Xcode 미실행이며 해제 후 시작했다. 로그 복사2건은CoreDevice socket60 오류 후 정상 통신에서 새 파일로 수집했다. latest 로그 보존 범위가 바뀌어 원시 스냅샷을 보존하고 동일run 이벤트를 중복 제거해 합쳤다. ui-selector-verdict.json / ui-command-verdict.json.
- 보존 PASS:기존 project157파일/375332647bytes·BatchCaptionQueue1961파일/257147372bytes 및57/78큐가 바이트·해시 동일하다. Taption3파일·나머지Preferences146파일도 같다. 최근 프로젝트 키1개만6→8로 바뀌었고 기존6개·폴더 접근5개 항목이 그대로다. 누락0·새_3 프로젝트20파일만 추가됐다. 새 프로젝트의 프로젝트·편집 데이터를 포함한 나머지16파일은 재열기 후 그대로이며 파형 캐시2개가 재생성되고 소스 파형 캐시2파일이 추가됐다. 파형의 크기/SHA/gzipCRC/헤더/유한 표본 수를 검증했으며172442→172443 표본 차이와 첫 소스 길이 지문1796272→1796278ms를 별도 기록했다. 기존 사용자 파일 변경으로 분류하지 않는다. 초기 감사의 접근 키 변경·새 캐시 바이트 동일 가정을 바로잡은 근거도 보존했다. preservation-verdict.json / waveform-cache-readback.json / new-source-waveform-cache-verdict.json.
- 일반304 복원 PASS:봉인 실행파일SHA2567fc325bfc11002c5cb2ddd0fdd4d4d0ad21bef2a00a8ba5b5070ca1a73081af4·서명·XCTest plugin 없음을 확인하고 설치·실행·registry 읽기에 성공했다.19:03:17 KST 새session1446A3FB-DC18-411C-8FBE-D821C9D26619의 app_launched00.03.00/304와 Home 화면을 확인했다. normal-restore-admission.json / normal-final-verdict.json / normal-final-screen.png.
- 검증 실행·저장 기준 완료로 CUT010A375는 temp.md에서 제거했다. 느린 특징 계산·복구·진행 표시는 OPT010C370, 오탐 의심은 CUT010F376에 남는다. 이번107669프레임은120000이하인 전체 캐시 경로라159291프레임 분할 경로 실기기 gate를 닫지 않는다. Whisper 모델 cold/warm·에너지·취소/백그라운드·모든 컷 정답 검수와TestFlight는 이번 결과에서 완료로 표현하지 않는다. .last_tested_sha는 앞선 자동 스냅 검증의e066425b9를 유지한다.
## FCK012A413 · CP949/EUC-KR SRT 공통 읽기 (2026-10-12 KST)

- 결과: 미리보기와 실제 `loadSrt`가 SRT 전용 decoder와 16 MiB 제한·조정 스트리밍 읽기를 공유한다. UTF BOM/UTF-8 우선, CP949/EUC-KR 왕복·한글 검사, Windows-1252 왕복 및 손상 한국어 끝 바이트 거부를 적용했다. 파싱·타이밍·sidecar 준비 뒤에만 autosave/선택 URL/자막·스타일을 변경한다. 일반 text-seed는 기존 경로를 유지한다.
- 독립 리뷰: 첫 수정에서 실제 읽기 상한 후검사(P1), 잘린 한국어의 CP1252 오인(P2)을 발견해 수정했다. `0xFF`는 CP1252 유효 문자이므로 기존 ‘인코딩 불가’ fixture를 정의되지 않은 `0x81`로 바로잡았다. 서유럽 `café`·`été`·`30°` 회귀와 CP949 전용 `똠`, 잘린 한국어, >16 MiB 거부·현재 문서/Undo 보존을 검사했다.
- 빌드/실행: 첫 iPad Simulator 빌드 exit0, 8개 중7 PASS·1 fixture 실패 (`ios/Reports/FCK012A413/test.xcresult`). 수정 후 같은 iPad Pro M5 시뮬레이터 build exit0 및 exact9/9 PASS·failed0/skipped0 (`build-r2.xcresult`, `test-r2.xcresult`). iPhone17e 시뮬레이터는 SRT 미리보기/파서/내보내기와 가져오기 검사 exact31/31 PASS·failed0/skipped0 (`iphone-test.xcresult`). 결과는 두 xcresult의 test-results summary와 로그에서 확인했다.
- 한계: 이 단계의 실기기 Files/provider 입력은 TestFlight 이후 기기 사용 시 확인한다. 정적·시뮬레이터 결과를 실제 외부 저장소 동작으로 확대하지 않는다. 변경 경로는 SRTDocumentPreview.swift, ContentViewModel+Import.swift 및 해당 두 직접 검사, temp.md/test.md로 제한했다.

## FCK012B414 · 앱 전체 단축키 재매핑 (2026-10-12 KST)

- 결과: 21개 방향별 안정 명령 ID를 `KeyboardShortcutCatalog`에 정의하고 Help의 변경·개별/전체 초기화, 버전 1 `keyboard_shortcuts.json` 앱 설정 저장, 실제 global/자막 텍스트 응답자 경로를 연결했다. 고정 편집·시스템 키와 프로젝트 특수 버튼 충돌은 저장 전에 거부한다. 원래 Shift 합치기/분할 키는 해당 명령이 재매핑되면 중복 실행되지 않도록 억제했다. 사용자 지정 `UIKeyCommand`는 자동 키보드 배열 현지화를 끈다.
- 정적 검사: Swift parse·localization catalog check·카탈로그↔제품 JSON action/route 및 EN/KO 제목 일치·`git diff --check` PASS. 빌드 초기에는 Help 생성자 순서, UIKit의 없는 `setNeedsUpdateOfKeyCommands`, 키 입력 타입·Swift closure `return`, 뷰 인자 순서 컴파일 오류가 있었고 수정 후 최종 build-for-testing exit0 (`ios/Reports/FCK012B414/build-r10.xcresult`).
- 시뮬레이터: iPad Pro M5 iOS 27.0에서 9개 관련 suite exact249/249 PASS·failed0/skipped0 (`test-r4.xcresult`). iPhone17e iOS 27.0에서 신규 7 selector exact7/7 PASS·failed0/skipped0 (`iphone-test.xcresult`). xcresult summary와 실행 로그를 확인했다. 기존 고정 개수 검사 기대 23은 HEAD 카탈로그 실제 24와 달라 24로 수정했다. 도움말의 Shift+←/→ 합치기·덮어쓰기 별칭 한 쌍만 중복 허용하는 고정 검사로 바꾸고 다른 중복은 거부한다.
- 근거/제한: [Apple iPad 단축키](https://support.apple.com/en-us/102393), [UIKeyCommand 자동 현지화](https://developer.apple.com/documentation/uikit/uikeycommand/allowsautomaticlocalization). 시뮬레이터 검사는 코드·응답자 실행을 증명하며 실제 iPad 외부 키보드·IME·키 캡처 포커스와 장시간 편집은 TestFlight 이후 별도다.

## FCK012B414 · 독립 리뷰 보완 (2026-10-12 KST)

- 저장된 앱 재매핑이 나중에 연 프로젝트 전용 조합을 가리는 문제와 재생 명령이 자막 입력 중 노출되는 문제를 Luna 읽기 전용 리뷰에서 확인했다. 현재 프로젝트와 충돌하는 재매핑만 실행 시 임시 비활성화하고 저장 값은 보존한다. Help에는 충돌 이유를 표시한다. 텍스트 편집 중에는 원래 허용된 명령만 노출하고 위/아래 재매핑도 텍스트 커서에 적용한다.
- 현재 프로젝트 충돌/복귀, 다른 재매핑의 유지·초기화, 편집/팝업/재생 명령 분리와 커서 이동 직접 검사를 추가했다. 최종 통합 iPad/iPhone xcresult는 아래 FCK012R417의 236/236이며 `projectShortcutTemporarilyOwnsItsChordWithoutErasingTheAppPreference()`를 실제 실행해 PASS했다. 외부 물리 키보드/IME는 별도다.

## FCK012C415 · 영상 음량 표준화 (2026-10-12 KST)

- 자막 입히기 일반·백그라운드 출력에 기본 끔, 목표 −16 LUFS(−24…−14 선택), −1 dBTP 상한을 추가했다. Smart Cut 원본 복사는 그대로다. 최종 편집 PCM을 스트리밍 측정한 뒤 하나의 gain을 AAC/Opus 출력에 적용하고, 인코딩 후 디코드해 피크를 다시 측정한다. 초과 시 작업 manifest에 보정 의도를 먼저 저장한 다음 오디오를 한 번 재출력하며 재초과는 실패 처리한다. 원본·프레임 수는 변경하지 않는다. 목표가 피크 상한에 막히거나 측정 가능한 오디오가 없으면 완료 상세 화면에 이유를 표시한다.
- 공식 ITU-R BS.1770-5 48 kHz K-weighting·Annex 2 true-peak FIR 계수를 사용한다. FFmpeg `ebur128=peak=true` 독립 PCM oracle 대비 1 kHz mono −27.086/−27.1 LUFS·−24.076/−24.1 dBTP, stereo −24.076/−24.1 LUFS다. 8/15/19 kHz의 100ms fade 신호는 −7.939/−7.962/−7.791 dBTP와 oracle −8.0 dBTP로 0.3 dB 이내다. 급격한 시작/끝은 meter 간 최대 약 0.8 dB 차이를 보여 상한 계산에 1.0 dB 여유를 둔다. 시작 샘플과 마지막 100ms 미만 피크도 직접 검사한다. 근거: `ios/Reports/FCK012C415/check-oracle.swift`, `check-fade.swift`, PCM/FFmpeg 로그와 직접 검사.
- 3초 48 kHz 합성 오디오의 실제 AVAssetReader 측정→균일 gain→AAC 출력→디코드 재측정과 길이 확인이 iPad/iPhone Simulator 각각 1/1 PASS (`test-aac-integration-*.xcresult`). 최종 통합 검사 236/236에도 포함된다. 무음·mono/stereo·chunk 경계·설정 기본값/복원·job v2 복원/보정 회수 검사가 통과했다. 전체 하드웨어 영상 출력, WebM/Opus 완성 파일 재측정, 취소·백그라운드 복원, 실제 청취·발열·배터리는 실기기 검증으로 남긴다. 방송 규격 준수 표시는 하지 않는다.

## FCK012D416 · WebVTT 내보내기 (2026-10-12 KST)

- SRT와 동일한 FPS 보정 자막 snapshot을 읽어 `WEBVTT` 헤더, 밀리초 시각, UTF-8 텍스트 escape, 알려진 화자별 voice annotation을 출력한다. 무음/빈 cue는 제외하고 겹침·입력 순서를 유지한다. 자막 스타일의 SRT 형식과 프로젝트 저장 상태를 바꾸지 않는 별도 `.vtt` fileExporter 및 EN/KO 메뉴를 연결했다.
- formatter/모델/footer 검사는 최종 통합 iPad/iPhone 각각 236/236에 포함된다. Safari 시뮬레이터에서 통제 H.264+WebVTT 자막 트랙을 재생/seek해 iPhone 1.81초 첫 한국어·화자 자막, 2.77초 빈 구간, 3.71초 다음 자막, iPad 1.73초 첫 자막의 실제 화면과 `activeCues`를 확인했다. 화면 증거는 `ios/Reports/FCK012D416/safari/iphone-t1_5-autoplay.png`, `iphone-gap.png`, `iphone-t3_5.png`, `ipad-t1_5.png`다. 물리 Files export/provider 동작은 별도다.

## FCK012R417 · 네 기능 통합 소스·시뮬레이터 (2026-10-12 KST)

- 소스 동결 빌드 `ios/Reports/FCK012R417/build-integration-r5.xcresult` TEST BUILD SUCCEEDED. 최종 피크 여유·결과 안내까지 반영한 iPad Pro M5/iPhone 17e iOS 27.0 집중 검사 각 236/236 PASS·failed0/skipped0 (`test-integration-ipad-final.xcresult`, `test-integration-iphone-final.xcresult`). 이전 iPad r2는 오래된 footer 소스 문자열 기대 1건으로 234/235였고 검사를 현재 동작에 맞게 고친 뒤 단일 1/1과 최종 236/236을 확인했다. 정확 selector는 각 xcresult의 test-results tree와 실행 로그에 존재한다.
- `swiftc -parse`, localization catalog check, `git diff --check`, plist 파싱과 Safari 통제 재생을 별도 확인했다. 버전·main SHA/원격 SHA·TestFlight 처리/Internal 그룹 가시성은 아래 전달 단계에서 읽어 기록한다. 실기기 설치, 외부 키보드, Files/provider, 실제 영상 청취·열·배터리는 이 시뮬레이터 결과로 닫지 않는다.
- 독립 읽기 전용 리뷰에서 음량 표준화 OFF인 WebM 출력이 오디오 분석 콜백을 등록해 Opus를 전량 재디코드하는 성능 회귀를 발견했다. `AV1WebMExportCoordinator.assemble`에 측정 의도를 전달해 ON에서만 콜백을 등록한다. C bridge의 `decode_opus_frame`은 콜백이 없으면 즉시 반환한다. 변경 후 `build-integration-r6.xcresult` 성공, AV1/WebM·음량·job 관련 exact iPad/iPhone 각33/33 PASS·failed0/skipped0 (`test-webm-loudness-ipad.xcresult`, `test-webm-loudness-iphone.xcresult`). 기존 전체 통합 236/236은 이 보완 직전의 별도 빌드 근거로 구분한다.
- 최종 소스 동결 뒤 00.03.13 (317)의 네 버전 소유자를 맞췄다. `ios/Scripts/validate_version.sh` PASS, iPad 시뮬레이터 `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` exact1/1 PASS·failed0/skipped0 (`build-317-checkpoint.xcresult`, `test-317-checkpoint.xcresult`). `git diff --check`와 localization catalog check도 PASS. 배포 결과는 별도 기록한다.

## FCK012R417 · main 및 Internal TestFlight 전달 (2026-10-12 KST)

- 앱 소스 후보를 clean main 커밋 `1abef49cd446df71bb4fa1671334a7490358666f`로 정상 푸시하고 `git ls-remote upstream refs/heads/main`에서 같은 SHA를 읽었다. 커밋된 lower-case pbxproj의 버전/빌드 값 16개는 모두 00.03.13/317이다.
- 같은 clean SHA에서 owner-aware lock으로 Release archive, IPA export, altool upload를 각각 exit0으로 실행했다. Archive/IPA의 번들 ID `com.taption.studio`, 버전 00.03.13·빌드317·`TaptionBuildProvenance.plist` 전체 SHA 일치, IPA 138623208 bytes·SHA256 `6bae498293d777f9f55da25127ebedf5b2ff2a26b8557b6707e937126769a715`, Apple Distribution 깊은 서명 PASS. 근거 `ios/Reports/FCK012R417/candidate.json`, `archive-readback.json`, `archive-317.log`, `export-317.log`, `ipa-signature.log`, `upload-317.log`.
- ASC API에서 빌드 ID `43eca130-c907-4765-a348-0a5768142d48`의 처리 상태 `VALID`, 내부 테스트 상태 `IN_BETA_TESTING`을 읽었다. 기존 Internal 그룹 ID `bd60bcb3-e583-4915-b605-6b1deb16712b`의 빌드 목록에 317이 이미 연결되어 있었고 테스터 1명을 확인했다. `asc-preflight.json`, `asc-build317.json`, `asc-group317.json`을 보존했다.
- 이 증거로 네 기능 소스·시뮬레이터와 TestFlight Internal 전달은 완료했다. 물리 iPad TestFlight client 설치/실행·외부 키보드·Files/provider·실제 출력 청취/열/배터리는 수행하지 않았으며 `temp.md`의 FCK012A413/B414/C415/D416에 남겼다. 결과 기록의 문서 후속 커밋은 배포된 앱 소스 SHA와 구분한다.
