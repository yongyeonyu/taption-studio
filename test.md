# 미완료 검증 근거

`temp.md`에 남은 요청별 수용 기준을 둔다. 이 파일은 아직 판정하지 못한 조건과 근거 위치만 기록한다. 완료된 구현·배포·검사 상세는 각 `ios/Reports/` 산출물과 Git 기록에 있다. 시뮬레이터 통과를 실기기 동작으로 간주하지 않는다.

## 화면·입력

- `QEP013B448`: 6개 소스 구현과 대기열/메뉴/출력 집중 검사 132/132, 최종 전원 분류·미리보기·실패 기록 iPhone 8/8을 통과했다. iPad·iPhone 각각 하단·두 슬라이더 조작/재열기·출력 위 팝업/폴더 피커의 정확한 3개 selector별 PASS. 후속 `REL013C449`의 00.03.19 (323)은 버전 체크포인트 1/1, archive/IPA 버전·dirty 소스·서명 확인을 거쳐 TestFlight `VALID`·`IN_BETA_TESTING`, Internal 그룹 연결·테스터 1명 가시성을 확인했다. 동일 앱 소스를 후속 main 커밋 `9839486d1`로 정상 푸시하고 원격 SHA 일치·깨끗한 작업 트리를 확인했다. IPQ013H454의 324 물리 설치/readback·VAD/자막 20개 완료 후에도 실제 충전 미연결 VAD→STT→컷·영상/자막 화면 전환·실시간 표시·청취·싱크·앨범/폴더 출력은 남긴다. 게시/자원 로그를 motion·청취 관측으로 바꾸지 않는다. 근거: `ios/Reports/QEP013B448/result.md`, `ios/Reports/REL013C449/result.md`, `ios/Reports/GIT013D450/result.md`, `ios/Reports/IPQ013H454/result.md`.

- `SIL013X444`: iPad 한국어 화면과 사용자 영상의 VAD·무음 삭제 후 자막/음성 싱크가 남았다. iPhone 작은 팝업의 두 슬라이더 조작·재열기는 `QEP013B448`의 해당 selector에서 PASS다. 근거: `ios/Reports/SIL013X444/result.md`, `ios/Reports/QEP013B448/result.md`.
- `VPC013W443`: iPhone 시뮬레이터의 번역 안내창이 가린 세로 미리보기 실제 화면과 물리 기기 배치를 확인해야 한다. 근거: `ios/Reports/VPC013W443/result.md`.
- `TRN013V442`·`HDR013T435`: iPhone 전환창 실제 진입, 모든 효과 카드 중간 프레임과 출력의 일치, 사용자 iPad의 전환 방향·재편집·색감이 남았다. `IMG_2153` 원본의 HDR 종류·동적 메타데이터와 전환 전/중/후 색 비교는 원본 접근이 필요하다. 근거: `ios/Reports/TRN013V442/result.md`, `ios/Reports/HDR013T435/result.md`.
- `QUE013P434`: 사용자 iPad에서 대기열 박스의 좌우 여백과 실제 터치 영역을 확인해야 한다. 근거: `ios/Reports/QUE013P434/result.md`.
- `VAD013D433`: 사용자 프로젝트의 VAD 표시 ON/OFF, 결과 없는 영상의 분석·취소·발열, 저장·재실행·재열기와 기존 자막/컷 불변을 확인해야 한다. 근거: `ios/Reports/VAD013D433/result.md`.
- `FCK012B414`·`KEY012P405`·`KEY011G403`: 실제 외부 키보드의 F2·방향키·Shift+Enter·Esc, 한글 조합, 편집 포커스와 합치기 팝업 취소/확정이 남았다. 개별 조건은 `temp.md`의 KEY 항목을 따른다. 근거: 해당 ID의 `ios/Reports/`.
- `RUN012T409`: iPhone 세로 더보기와 iPad 최근 카드의 실제 탭/저장, 작은 화면·큰 글꼴·VoiceOver·실제 키 입력이 미관측이다. 근거: `ios/Reports/RUN012T409/result.md`.
- `HLP005F323` 및 이전 UI 요청: 도움말 28개 실제 재생과 단축키 도움말의 조합키·제목 줄맞춤, iPad/iPhone 손 입력·청취·접근성은 해당 `temp.md` 조건대로 남긴다. 근거: `ios/Reports/HLP013K436/result.md` 및 각 요청의 `ios/Reports/`.

## 컷·자막

- `SIL013C430`·`REV013M438`·`RCV013A447`: 실제 iPad의 VAD→무음 컷→STT→영상 컷 분석 전체 흐름, 자막·음성 싱크·발열과 장시간 출력/취소가 남았다. 기존 컷과 최종 정확 프레임 복구를 함께 보존하는 소스 경로는 `RCV013A447`에서 구현했고, iPad 시뮬레이터 27/27·iPhone 6/6 집중 검사와 정확한 selector·실행 수 확인을 통과했다. 수동·무음 출처, 삭제/재배열 원본 구간의 저장·재열기, 자막 편집·취소·Undo 근거는 `ios/Reports/RCV013A447/result.md`에 있다. 이는 사용자 긴 영상의 물리 동작 완료가 아니다. 이전 근거: `ios/Reports/SIL013C430/result.md`, `ios/Reports/REV013M438/result.md`.
- `CUT013P432`: +1…+3의 엄격한 정확도·시간 순서는 입증되지 않았다. 동일 29:56 영상의 iPad 첫 화면 컷·전체 시간·오탐/누락·자막 스냅·저장/재열기·메모리·발열·취소 A/B가 남았다. 근거: `ios/Reports/CUT013P432/result.md`.
- `CUT012B408`·`CUT011P388`: NAS 입력과 기존 iPad 결과의 바이트/경로 동등성이 미입증이다. 256격자 정확도, 실제 iPad의 첫 결과·조건부 추가 검사·자동 스냅·저장/재열기와 기본 빠른 경로 승격은 보류한다. 근거: `ios/Reports/SIM012V418/result.md`, `ios/Reports/CUT012B408/result.md`.
- `CUT010F378`·`CUT010S379`: 2177프레임 거부의 앱 최종 게시 결과와 5456프레임 LED 화면 변화/실제 점프컷 구별은 원본으로 다시 확인해야 한다. 근거: `ios/Reports/CUT010F378/`.
- `STT011Q387`·`STT011G385`·`STT010M382`: 전체 음성·자막 대조, 빈 무음 구간 STT2 실제 추론, 34~37초 인사말, 재생성·저장 후 개선률과 청취가 남았다. 312 물리 실행의 STT2는 thermal gate로 0행이었다. 근거: `ios/Reports/SIM012V418/result.md`, `ios/Reports/STT011Q387/result.md`, `ios/Reports/STT011G385/result.md`.

## 대기열·출력·파일

- `REV014K455`: 다방면 source review Top10(선택 retry 범위·실행 시간 persistence·checkpoint/retry authority·취소/cleanup ownership·독립 STT2 선택·설정 evidence·통합 cue identity·출력 index·WebVTT numbering·nested failure path)을 반영했다. 6개 집중 suite의 서로 다른 정확 selector100개 최종 PASS: r1은99 PASS/1 FAIL/skip0, 기존 두 모델 slot 조건에 맞춘 fixture로 실패한 STT2 selector1개만 r2 PASS했다. `focused-selector-proof.json`에 전체 exact ID/xcresult별 출처와 새 회귀8개·zero-execution gate가 있다. source 동결 뒤325 버전 checkpoint1/1·정적 문서/버전/공백 검사도 통과했다. main push·물리 install/전체SHA·TestFlight VALID/Internal 가시성은 별도 다음 gate이며 기존 IPQ의 청취/싱크/연속 성능·recent shortcut 원인을 이 리뷰로 닫지 않는다. 근거: `ios/Reports/REV014K455/review.md`, `focused-selector-proof.json`, `checkpoint-r1-summary.json`, `documentation-candidate.log`, `version-candidate.log`(해당 Reports 안).
- `IPQ013H454` 소스/설정: 첫 원본 preview의 기능 스위치 초기화를 수정 전 두 assertion 실패로 재현했다. 수정 후 `readySourcePreviewPreservesSelectedAutoCaptionGatesBeforeQueueStart()`·`captionOnlySelectedStagesReachWorkerWithoutFactoryCutOrSpeakerGates()`를 포함한 정확 source selector 8/8, 버전 `versionMatchesCurrentReleaseCheckpoint()` 1/1, 실제 iPad `BatchCaptionQueueUITests/testI7ImportedQueuePreservesCurrentSettingsBeforeBenchmark()` 1/1 PASS(실패·스킵·누락 0, 각각 zero-execution gate). 실제 native I7에서 원본 20개를 가져왔으며 preview·20 worker·20 saved project settings에 VAD/자동 자막 켬·컷 끔이 유지됐다. import r2의 한국어 값 assertion FAIL과 lazy/AX helper 실패는 숨기지 않고 별도 분류했다. 근거: `ios/Reports/IPQ013H454/result.md`, `settings-focused-r2-selector-proof.json`, `checkpoint-r1-selector-proof.json`, `physical-settings-r2-selector-proof.json`, `native-i7-import-proof.json`, `native-saved-settings-proof.json`(모두 해당 Reports 안).
- `IPQ013H454` 물리/저장: M2 iPad에 00.03.20 (324) 무선 build·서명·install·launch·버전과 전체 `23151db79d689142bae237b10fa2ef7e6cd2f11d-dirty` provenance readback을 확인했다. 20개는 17 captioned·3 NoSpeech·생성 실패 0·2,119 cue, native 프로젝트/SRT/설정/프레임 80/80 byte/hash 일치·자동 movie 0이다. 같은 job을 두 차례 중단/재개했고 첫 6개 완료 결과와 기존 다른 queue 21개 metadata가 불변이다. 다른 dirty 33개 baseline의 허용 밖 변경은 없고 커밋/푸시/업로드는 수행하지 않았다. 근거: `native-artifact-readback-proof.json`, `first-six-preserved-after-resume.json`, `final-other-queue-preservation.json`, `source-manifest-final.json`, `handoff/00.03.20-324-20261013T144917Z/summary.md`.
- `IPQ013H454` 시간/제한: 원본 6,726.370초에 항목 processing 합 2,752.982초(45분 53초), 달력 4,284.266초는 관측 helper 수정/scene pause/재개 대기를 포함한다. persisted queue clock 2,176.966초는 첫 종료 세션을 제외해 전체 시간으로 쓰지 않는다. sampled main RSS 829.23 MiB·thermal serious·한 sampled memory warning을 기록했다. 0074 NoSpeech의 94.178초 중 모델 준비는 89.209초여서 빠른 스킵 증거가 아니다. 기존 323은 CUT ON이고 ASR runtime 0085/0086 159.552/33.278초 대비 이번 CUT OFF 196.230/41.924초라 인식 개선은 미입증이다. 실제 recognition-start 로그는 19/20만 확보해 0090의 공백/중단 latency는 판정에서 제외했다. 근거: `benchmark-measured.json`, `runtime-conditions-proof.json`.
- `IPQ013H454` 남은 gate: runner SIGKILL 뒤 automation mode timeout으로 완료 프로젝트 실제 UI 재열기는 PASS 없음이며 최종 재시도는 테스트 초기화 전에 실패했다. native hash로 재열기·청취/싱크·무음 정답을 닫지 않는다. 동일 조건 중단 없는 A/B·CUT ON 최적화·실패 유도 재시도·명시적 두 형식/Files/Photos 출력도 OPEN이다. 설치 전후 최근 프로젝트 바로가기 기록 1→0의 원인은 미확인이고 preinstall 기록을 보존했다. 근거: `physical-resume-r1-summary.json`, `physical-resume-r2-summary.json`, `recent-projects-preservation.json`.
- `QOP013G453`: 새 10월 13일 20:23/20:48의 323 iPad 로그를 21:58 확보했다. 완료 2개·관측 항목 실패 0·다음 항목은 사용자 pause였고, STT runtime 159.552/33.278초와 동시 컷 799.177/358.889초를 분리했다. 저우선순위의 컷 처리 단위를 최대 2,048프레임으로 제한해 자원 회복 반영을 앞당기는 소스를 구현했다. 정확 selector 24/24 PASS(실패·스킵·누락 0), zero-execution gate, NTSC 작성 컷/one-frame 부정 대조·우선순위 복구/재하향·VAD·취소·원본 PTS를 통과했다. 통제 영상 문맥 디코드 4,864→5,376프레임(+512)의 비용을 확인했으며 강제 priority fixture의 122.071초를 실제 개선율로 외삽하지 않는다. 기존 dirty 25개 경로와 검사 소스 해시를 보존했다. 실제 iPad 전후 시간·열/메모리·컷/자막 품질·저장/재개/재열기는 남았고 기존 TestFlight 323 미반영이다. 근거: `ios/Reports/QOP013G453/result.md`, `queue-timing-analysis.json`, `focused-r1-selector-proof.json`, `fixture-metrics.json`.
- `QRT013F452`: 항목 첫 실패 시 자동 재시도 1회·재실패 후 다음 항목 진행을 구현했다. 시도별 늦은 콜백 차단, 첫/최종 사유·체크포인트·사용자 편집 보존, 취소/중단 제외, 중단/콜드 복원 예산 유지와 명시적 수동 재시도 새 예산을 포함한 Coordinator/Store 정확 selector 101/101 PASS(실패·스킵 0). 예전 JSON 호환·실제 Store 왕복도 통과했다. 실제 사용자 기기에서 인식/저장 실패를 유도한 자동 재시도·재실패 후 다음 미리보기·중단/재개 관측은 남았다. 새 소스는 미커밋·기존 TestFlight 323 미반영이다. 근거: `ios/Reports/QRT013F452/result.md`.
- `QCP013E451`: 자막 전용 처리·확정 무음 스킵·검증된 빈 VAD 재개·SRT/WebVTT 선택을 구현했다. 소스의 서로 다른 정확한 selector 67개 PASS(변경 없는 store 근거 재사용, 최종 처리 15/15·형식 17/17), 최종 iPhone/iPad 메뉴·두 형식·네이티브 폴더 진입/취소/재선택 각각 1/1 PASS다. 캐시 재사용 약 0.034초는 새 음성 추론 속도 근거가 아니다. IPQ013H454의 실제 20개 저장·중단/재개 보존·자동 영상 0과 sampled 시간/자원을 확인했다. 청취/품질·무음 정답·확정 무음 조기 스킵·싱크·실제 UI 재열기·명시적 두 형식/Files/Photos 출력과 같은 설정의 중단 없는 성능 A/B는 남긴다. 새 소스는 324 개발 후보로 설치했으며 미커밋·기존 TestFlight 323 미반영이다. 근거: `ios/Reports/QCP013E451/result.md`, `ios/Reports/IPQ013H454/result.md`.
- `QUE013U441`·`QEX013P429`: 물리 iPad에서 단일 폴더 피커 뒤 개별/통합 SRT·MOV·사진 출력, 컷 편집 프레임/음성 싱크와 취소·재열기를 확인해야 한다. iPhone 시뮬레이터의 접기 탭 후 목록 잔류도 원인·실기기 판정이 남았다. 근거: `ios/Reports/QUE013U441/result.md`, `ios/Reports/QEX013P429/result.md`.
- `QSV013M428`: 실제 대기열 완료 항목의 저장 버튼, 개별/그룹 게시와 사용자 항목 재열기를 물리 iPad에서 확인해야 한다. 근거: `ios/Reports/QSV013M428/result.md`.
- `QOP013L426`: 같은 iPad 항목의 개선 전후 열기 시간·화면 표시·저장/재열기를 계측해야 한다. 기존 프로젝트 적용 기준은 11.102초와 2.300초다. 근거: `ios/Reports/QOP013L426/result.md`.
- `QUE012P421`: 실제 12분 큐 영상의 첫 컷·전체 처리 시간, SRT/MOV 출력·재열기와 열/메모리를 검증해야 한다. 통제 영상의 시간 단축을 사용자 영상에 외삽하지 않는다. 근거: `ios/Reports/QUE012P421/result.md`.
- `QUE012S420`: 폴더 전체 추가 후 실제 iPad에서 시작을 눌렀을 때 재선택 창 없이 처리·저장·재열기되는지 확인해야 한다. 근거: `ios/Reports/QUE012S420/result.md`.
- `LLC003S297`·`LLC929F253`: 실제 iPad 촬영 원본과 장시간 HEVC의 스마트 컷 경계·AAC 싱크·품질·청취·발열을 검증해야 한다. 근거: `ios/Reports/SCT013S431/result.md`.
- `FCK012A413`·`FCK012D416`·`FIL012S407`: iPad Files/provider의 CP949/EUC-KR SRT 미리보기·가져오기, WebVTT 저장, 기존 공개 폴더 복구와 다른 앱 파일 연결을 확인해야 한다. 근거: 각 ID의 `ios/Reports/`.
- `FCK012C415`: 선택형 음량 표준화의 실제 iPad 전체 영상·Opus 출력, 중단/백그라운드, 청취·발열·배터리가 남았다. 근거: `ios/Reports/FCK012C415/`.
- `PRJ012S406`·`PRJ006F339`: 사용자 iPad의 실제 문서 용량 회수, 외부 참조·권한 거부, 삭제 뒤 재실행·재열기가 남았다. 근거: `ios/Reports/PRJ012S406/result.md`, `ios/Reports/PRJ006F339/`.

## 장시간·기기

- `IPD012R423`: i7의 STT2 ON MP4 20건 중 마지막 관측에서 남은 15건의 완료, 결과물 재열기·청취와 장시간 열·배터리를 확인해야 한다. 근거: `ios/Reports/IPD012R423/result.md`.
- `QUE005B337` 및 기존 큐 요청: 짧은 SD 두 영상의 백그라운드 전체 완료는 0/2다. 실제 원본·권한·만료·GPU/lease 원인을 분리하고 큐 저장·재개·출력·보존을 확인해야 한다. 근거: `ios/Reports/QUE005B337/` 및 관련 큐 ID의 `ios/Reports/`.
- `BGR920A001`·`AVS920D001`: 장시간 영상 출력과 120,000프레임 초과 원본은 `temp.md`의 미완료 기준대로 유지한다. 근거: 각 ID의 `ios/Reports/`.
