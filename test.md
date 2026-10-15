# 미완료 검증 근거

## DEV014R480 · 330 main 커밋·iPad 설치·STT2 비교 (2026-10-15)

- 승인된 16개 경로를 `1c69eac68e4dbc3251d0e805a7738fb58744c4b6`으로 main 커밋했다. clean 후보의 canonical Xcode 27 device Debug·서명 PASS, 설치 앱 00.03.26 (330)/전체 SHA readback 일치. 기능 검사32/32 재사용, 새 버전 checkpoint 정확1/1 PASS·누락/실패/스킵0·zero-execution PASS. 후보 입력3,022개 불변. 푸시·archive·TestFlight 업로드 없음.
- Device Hub의 같은 0092 사본42.926초/Large STT1·Turbo STT2 전체 비교/VAD ON·컷 OFF에서 정상 생성3회·중지1회. 330 반복 전체21.708·22.435초, STT2(준비 포함)6.499·7.019초, gap4.628·4.656초. 329 반복22.610/6.495/6.007초와 비교하면 gap 약22.5~23.0%, 전체 약0.8~4.0% 감소 관측이다. 이전1회/신규2회이고 계산 gain·인식 경계가 달라 확정적 일반 개선율로 보고하지 않는다.
- 세 정상 실행 모두 STT1 gap 준비→STT2 전체 비교→독립 확인→캐시 해제를 실제 로그로 확인했다. STT1 12행 전부 유지, gap10창/후보1개/확인1창/추가0개, 최종 편집기·타임라인15행. STT2 decoder5회는 유지된다. 완료 시 nominal/normal이나 연속 RSS/peak·장시간 발열 또는 청취 품질 증거는 아니다.
- 설치 직후 첫 전체392.668초는 STT1 사전 준비 대기197.422초 후 cancelled/fallback과 STT2 준비175.348초가 지배한다. 오디오 준비0.835초·measurement0·측정 재사용 true. 이미 STT1이 준비된329 첫198.235초와 직접 비교하지 않는다. 최초 준비 내부 원인과 후처리 중100%표시 문제는 미완료로 유지한다.
- 자동자막 단계 중지 후 UI 제어 복귀, 로그 종료15:09:06.595Z까지 늦은 성공/영상 저장0회. 검증 사본에는 부분 인식 자막이 남으므로 전체 rollback 증거가 아니다. 원래 큐 JSON/원래0092 native39파일은 바이트 동일. STT2 선택·전체 비교OFF 저장 및 첫 큐 영상 로드 후 메뉴 재열기로 복원 유지 확인.
- 무선 큰 로그 전송이7000/POSIX60·timeout으로 실패해 대표님 승인 후 본인 iCloud에 업로드했다. `TaptionLogs-20261015-000906.txt.gz` 도착/압축 검증, 헤더330/전체SHA·현재session 일치. 이후 작은 큐/프로젝트 복사는 회복됐다. 수집 도구 실패와 앱 결과를 구분한다.
- 근거: `ios/Reports/DEV014R480/result.md`, `comparison-summary.json`, `comparison-verdict.json`, `settings-comparison.json`, `first-run-preparation-events.json`, `version-checkpoint-proof.json`, `install-readback-proof.json`, `icloud-transfer-proof.json`, `queue-preservation.json`, `native-source-preservation.json`, `handoff/00.03.26-330-20261014T144151Z/summary.md`. DEV014R480 설치/대표 비교 판정만 완료하고 품질·장시간·추가 취소/최초 준비 후속은 STT014R479에 유지한다.

## STT014R479 · STT2 전체 비교·빈 구간 모델 재준비 감소 (2026-10-14)

- 전체 Whisper 비교만 STT1→빈 구간 후보 준비→모델 해제→STT2 전체 비교→후보 독립 확인 순서로 묶었다. 유한한 요청 값과 current request/모델/FPS/기준 자막/현재 gap 계획을 검사하며, 조건 변경 시 캐시 해제 후 기존 순서로 처리한다. 선택형/Apple 순서·VAD 무음 포함/1프레임 gap·원본 자막·raw snapshot·최종 게시를 유지한다.
- 정확 selector 32/32 PASS, 실패/스킵/누락 0·zero-execution PASS. 모의 모델 준비 4→2회와 동시 모델 없음, cue/word 보존, 다른 텍스트 거부, 중간 취소/보호 편집/계획 무효화 검증. r1 소스 3,022개 불변. 이후 모델 준비/캐시 해제 계측을 포함한 r2 앱 빌드 PASS·소스 입력3,022개 불변. r1 통과 검사는 재사용했다.
- 실제 Device Hub의 설치329/`2b9eaa4f441c7b7307ae387351f9e540970a5986`, 0092 독립 사본 42.926초·VAD ON·컷 OFF·Large STT1/Turbo STT2 전체 비교. 첫 실행 전체198.235초/STT2 179.298초/gap8.362초, 동일 빌드 반복22.610초/6.495초/6.007초. STT2 decoder 호출은4.528/4.325초(각5회). 이 차이는 새 코드 개선율이 아니다. 모델 준비 계측과 신규 후보 동일조건 비교가 필요하다.
- STT2 진행 중100%표시를 상세 UI/완료 로그로 구분했다. 원래 큐20개JSON 해시 동일, 검증 뒤STT2 OFF설정 저장/원래 미리보기 복귀. 실기기 출력 품질·청취·peak/발열·새 후보 성능은 미검증이다. 기존 규칙/사용자 자료 보존, main HEAD87921d7·버전329 유지, 이번 커밋/푸시/설치/업로드 없음.
- 근거: `ios/Reports/STT014R479/result.md`, `selector-proof-r1.json`, `source-contract-proof.json`, `baseline-summary.json`, `ipad-baseline-final.jsonl`, `queue-preservation.json`. 실기기/커밋 승인 및100%표시 후속 조건은 temp에 유지한다.
- 후속: 위 내용은 후보 컷 전 단계 기록이다. main 커밋·330 설치/실측은 DEV014R480에서 완료했고 새 후보의 제한된 개선 관측과 남은 기준은 위 항목 및 temp를 우선한다.

## DOC014R478 · Device Hub 기본 테스트 규칙 (2026-10-14)

- 대표님 요청에 따라 `AGENTS.md`에 앱 UI/동작 테스트는 Device Hub 연결 실기기가 기본임을 추가했다. `taption-device-handoff/SKILL.md`가 기기 확인·실제 조작/완료 관측·증거와 사용 불가 시 대체 검증 절차를 소유하고, `taption-validate-change/SKILL.md`는 해당 절차를 참조한다. 같은 기본 경로의 재승인을 요구하지 않는다.
- 단위 검사/빌드와 문서 전용 검사 예외를 유지했다. Device Hub/기기 사용 불가 시 구체적 이유를 기록하고 가능한 보조 검사를 진행하되 실기기 조건은 미검증으로 유지한다. 녹화 미지원 시 화면 연속 상태/동일 세션 로그가 증명하는 범위만 판정한다.
- `PYTHONDONTWRITEBYTECODE=1 python3 ios/Scripts/validate_documentation.py` PASS(문서 75개·로컬 링크 19개·스킬 9개·wrapper 3개), `git diff --check` PASS. 승인 문서 범위 외 변경 0, 앱 소스/버전 변화 0. 문서 전용 작업으로 Xcode/실기기 실행은 하지 않았으며 완료 항목만 temp에서 제거했다.

## DEV014R477 · main 후보 커밋·329 iPad 설치 및 실동작 검증 (2026-10-14)

- 대표님의 명시적 main 커밋→설치·검증 승인 후 정확 49개 경로를 `2b9eaa4f441c7b7307ae387351f9e540970a5986`으로 커밋했다. clean main에서 canonical Xcode 27 device Debug 빌드·codesign PASS, Swift 5/Lifetimes/disable-sandbox/bare-slash-regex/index 비활성화 확인. 빌드 및 실기기 검증 전후 소스 입력 3,813개 불변. 푸시·archive·TestFlight 업로드 없음.
- iPad Pro 12.9-inch (6th generation)/iPadOS 27.0.1에 com.taption.studio **00.03.25 (329)** 직접 설치·실행 PASS. 설치 앱 조회와 실제 app_launched의 전체 SHA가 위 후보와 일치한다. 22:37 KST에는 별도 진단 경로 환경 변수를 해제해 정상 재실행했고 기본 로그에서도 같은 버전/SHA를 읽었다.
- 기존 사용자 큐 20개(17개 자막 완료·3개 음성 없음)와 선택한 원래 native 프로젝트 파일 39개를 설치/검증 전후 SHA로 대조해 바이트 동일을 확인했다. 실제 0092 영상의 독립 native 사본을 사용했고 원래 큐를 전체 재생성하거나 덮어쓰지 않았다.
- 실제 큐에서 영상 2종 선택→기존/새/취소 공통 팝업, 취소 복귀, 기존/새 선택 각각→SRT 폴더 팝업→취소를 확인했다. 편집기 기존 자막 재사용은 Whisper/자동자막 이벤트 0회, canonical 프로젝트 저장 뒤 42.926초·3840×2160 투명 자막 HEVC-alpha 렌더 **1.064초**와 Photos 저장을 완료했다.
- 새 생성 첫 실행은 VAD→자동자막 1회 **95.066초**, 그중 모델 준비 **86.067초**, 오디오 준비 **0.851초**였다. 실제 자막이 채워지는 화면과 생성 완료→합성 출력 자동 전환, 렌더 43%→완료 100%를 관측했다. 현재 설정은 VAD ON·컷 분석 OFF·large multilingual·STT2 OFF·빈 구간 복구 user_disabled였다.
- 같은 사본/설정의 재실행은 새 생성 **9.208초**, 모델 준비 대기 **0.000230초**, 오디오 준비 **0.794초**, 이어 투명 자막 렌더 **1.092초**와 Photos 저장 완료다. 두 실행 모두 측정 재사용 true·별도 measurement_sec=0. 첫 실행의 준비 비용을 반복 오디오 변환으로 오인하지 않으며, 이 비교는 전후 코드 개선율이 아니다. 328 큐 로그의 STT2/빈 구간 설정과도 다르다.
- 합성 영상은 요청→최종 파일 확정 **47.065초**. completed 작업/Photos asset ID와 실제 파일 593,495,468바이트/SHA를 대조했고, ffprobe 전체 decode로 HEVC Main10 4K **2573프레임**, AAC 48kHz mono를 확인했다. 모든 영상 PTS가 60000/1001 FPS 기준과 최대 0.000334ms 차이이며 원래 단일 클립의 소스/타임라인 0~2573프레임 경계를 유지한다. 비디오 track 42.923333초·오디오 42.925000초를 원시값으로 남겼고 5.5초 출력 프레임에 자막 표시를 확인했다.
- 이전 집중 검증 QUE014A472(오디오 7/앱 11), QEP014A474(패키지 5/고유 앱 17), QUE014R476(고유 정확 selector 19) 및 이번 버전 checkpoint 정확 1/1 PASS를 소스 동일성 근거로 재사용했다. 이유 없는 Xcode 재검사는 하지 않았다.
- 제한: 직접 화면 조작/관찰은 Device Hub로 연결한 실기기이며 대표님의 손가락·트랙패드 관측은 아니다. 기기 화면 녹화 capability 미지원으로 스크린샷 연속 상태와 현재 세션 로그를 사용했다. 혼합 큐 전체/폴더 저장·편집된 컷 조합·전후 동일 조건 성능·청취/싱크·아바타/투명도·peak memory/장시간 발열은 관련 temp 항목에 남긴다. 진단 파일 복사 실패/경로 대소문자 실패는 수집 도구 전제이며 제품 실패로 세지 않았다.
- 근거: `ios/Reports/DEV014R477/result.md`, `device-verdict.json`, `candidate-commit.json`, `device-build-proof.json`, `install-readback-proof.json`, `ipad-runtime-final.jsonl`, `ipad-normal-runtime.jsonl`, `ipad-burned-output-ffprobe.json`, `ipad-burned-video-packets.json`, `queue-final-preservation.json`, `native-source-preservation-final.json`, `handoff/00.03.25-329-20261014T130548Z/summary.md`. 설치/대표 경로 검증 항목 DEV014R477만 완료하고 나머지 기능의 미검증 조건은 유지한다.

## QUE014R476 · 자막 영상 출력 전 기존 자막/새 생성 선택 (2026-10-14)

- 대기열 및 자막 있는 편집기의 자막 영상·자막+컷 영상에 기존 자막 사용/새 생성/취소를 연결했다. 재사용은 완료 항목 인식을 반복하지 않고 새 생성은 현재 설정으로 한 번 처리한 뒤 선택 출력을 진행한다. 목적지 준비 후 검증된 사본·새 revision을 사용하며 원본/기존 자막 프로젝트·편집 컷을 보존한다.
- 고유 정확 selector 19개 최신 PASS·실패/스킵/누락 0. r1 18개 중 15 PASS/3 FAIL에서 연속 선택 결함 1개를 수정했고 UI 2개는 fixture 부재였다. r3 영향 검사 6/6 PASS: 편집기 선택 coordinator 3개·실제 edited trim composition 입력 1개·iPad 시뮬레이터 UI 2개. 영향 없는 r1 13개를 재사용했다. r2 중단은 유효 실행으로 세지 않는다.
- UI는 합성 완료 항목이 포함된 전용 3개 큐에서 팝업의 세 선택과 다음 SRT 목적지/취소를 확인했고 화면을 직접 검토했다. 실제 Whisper·영상 출력 완주 대역 검사를 물리 동작 근거로 확대하지 않는다. 기능 입력 2,992개 검사 전후 동일, 호환 플래그·지역화/문서/diff PASS.
- 사용자 지시에 따라 현재 iPad 무선 연결/Developer Mode 및 설치 앱 00.03.24 (328)을 읽었다. 직접 복사한 로그의 마지막 기록 20:29 KST는 기존 실행이며 이 기능 미포함이다. 새 후보 설치/실제 재사용·새 생성·출력·성능 조건은 DEV014R477과 temp에 유지한다.
- 기존 dirty 작업·원본 보존, 인덱스 비움·HEAD/upstream 동일, 예상 밖 경로 0. 근거: `ios/Reports/QUE014R476/result.md`, `selector-proof-final.json`, `source-integrity-r3.json`, `attachments-r3/manifest.json`, `preservation-proof.json`. 이번 기능에서 커밋·푸시·배포 없음.
- 후속 DEV014R477에서 위 소스는 329 후보로 main 커밋·직접 설치됐다. 실제 재사용/새 생성/영상 저장 근거와 남은 혼합 큐·폴더·편집 컷 실기기 조건은 위 항목 및 temp에 기록했다. 앞선 소스/시뮬레이터 단계의 역사적 상태와 구분한다.

## QUE014A475 · 최신 iCloud 지연 원인과 기존 수정 효과 감사 (2026-10-14)

- 20:24:45 iPad 로그/00.03.24 (328), source `2d0463365adaf6a0ebaaef8d03c47871a2f644e1`. 헤더와 동일한 내보내기 요청의 프로세스 session UUID로 최근 완료 3개를 연결했다. 5초 앞선 로그의 인식 이벤트는 동일하므로 반복 실험으로 세지 않았다.
- 0091/0092/0093의 큐 전체 332.897/26.372/32.400초. STT1 152.776/6.800/10.773초, STT2 전체 비교 71.430/7.053/8.252초, 빈 구간 복구 76.398/6.735/6.516초. 후자의 두 단계가 자동 자막 단계 47.4/59.4/52.9%를 차지한다. 오디오 준비 10.273/0.653/0.826초는 일부 비용이며 병렬·내부 계측 중복 합산을 피했다.
- 0091의 빈 구간 189개+후보 확인 22개→추가 자막 3개. 나머지는 10/19개 검사 후 추가 0개. 전체 비교는 정책상 STT1 최종 자막을 유지하고 raw STT2를 보관하므로 교체 0을 저장 실패로 판단하지 않았다. 설정 적용 4건 matches=true, 완료 시 nominal·low-power OFF·governor throttled=false.
- 26분 22.759초의 pause/재개 구간은 연속 인식으로 세지 않는다. pause 호출 주체는 이 로그만으로 확정되지 않는다. 출력 20개는 SRT이며 3.261초, 영상 인코딩 완료 없음.
- 기존 개선의 구성요소 수치/검사는 소스 해시(오디오 3개·최종 앱 검증의 현재 변경 입력 28개) 일치로 재사용했다. 오디오 전체가 0초가 돼도 0091 큐의 감소 상한은 약 3.09%다. 오디오 개선 및 영상 1·2·3은 이 로그의 주된 STT2/빈 구간 반복 횟수를 줄이지 않으며 실제 iPad 개선율은 미확정이다.
- 새 Xcode 빌드/검사·앱 소스/설정 변경·설치·배포·커밋/푸시 없음. temp에는 실제 동일 입력/설정의 새 후보 전후 검증을 유지한다. 분석 assertion PASS, 원본/기존 dirty 변경 보존. 근거: `ios/Reports/QUE014A475/result.md`, `analysis.json`, `analysis-summary.json`, `analyze.py`, `final-integrity.json`.

## QEP014A474 · 자막 영상 인코딩·복사·대기열 준비 최적화 (2026-10-14)

- 제한된 프레임 준비/인코딩 중첩(4K 2프레임), BGRA 직접 그리기, 실행별 proof/원본 동일성 검사와 준비 결과 재사용, 다음 입력 사본 1개 미리 준비, 현재 파일부터 준비/출력/저장을 구현했다. FPS/희소 PTS/마지막 프레임/alpha/품질 옵션을 유지하며 취소된 실행의 늦은 캐시 게시를 차단한다.
- 패키지 집중 5/5 PASS. 앱 r6 16개 중 14 PASS/2 FAIL 후 URL stat 캐시 결함과 픽셀 fixture 색 공간을 수정했다. r7 영향 selector 11/11 PASS·실패/스킵/누락 0. 영향 없는 r6 결과를 재사용한 고유 앱 selector 17개 최신 PASS, zero-execution PASS. 초기 컴파일 실패/실제 실행 0 및 r6 실패 근거는 보존했다.
- Mac 하드웨어 HEVC-alpha 4K·8개 희소 변화 프레임, 모드별 4회 중앙값 343.182→314.317ms(-8.41%). 8회 decoded 픽셀 해시·PTS·길이·투명 alpha 동일. 실제 변경 입력의 부정 대조 해시는 달랐다. 앱 전체/iPad 개선율은 아니다.
- 시뮬레이터 앱 그리기 구간 4K·8자막·4회 중앙값 125.840→6.127ms(-95.13%)와 픽셀 바이트 동일. 같은 실행 두 번 준비는 입력 사본 1개, 70.956/9.286ms. 각각 그리기 구간/캐시 재사용 수치이며 전체 출력 개선율로 쓰지 않는다.
- 최종 앱 컴파일 입력 2,986개 불변, 실제 Xcode 27 호환 플래그/index 비활성화, 문서/diff PASS. 기존 오디오·문서 변경 보존 및 예상 밖 경로 0을 확인했다. 전용 시뮬레이터만 정리했고 공유 캐시·기존 기기/프로젝트는 보존했다.
- 소스 00.03.24 (328)·main HEAD 유지, 미커밋. 현재 TestFlight 328에는 이번 변경과 앞선 오디오 개선이 미포함이다. 실제 iPad 전체 시간·메모리/발열·아바타/투명도/싱크·저장/설치/배포는 미검증으로 temp에 남긴다.
- 근거: `ios/Reports/QEP014A474/result.md`, `selector-proof-final.json`, `hardware-summary.json`, `raster-summary.json`, `source-integrity-r7.json`, `prior-work-preservation.json`, `final-scope.json`.

## QEP014A473 · 자막 영상 생성 속도 개선 여지 진단 (2026-10-14)

- 현재 투명 자막 영상은 `encode → 완료 대기 → 다음 이미지 준비`가 직렬이며, 인코더의 기존 제한된 비동기 제출/회수 API를 활용할 후보가 있다. 별도 bitmap 이미지→전체 CVPixelBuffer 초기화/재그리기 역시 중간 복사 축소 후보다. 큐 종류별 준비와 파일별 검증·저장 대기는 낮은 우선순위로 기록했다.
- 정지 자막 경계 평가·희소 인코딩·버퍼/아바타 캐시 및 합성 영상의 6프레임 비동기 경로는 이미 적용돼 있다. 기존 QEP014R459 CPU 계산 수치를 전체 출력 속도로 외삽하지 않았다.
- 최신 iCloud 15:17 KST/헤더 327 로그에는 출력 완료/단계 시간 기록이 없어 실제 iPad 병목·개선율을 확정하지 않았다. 현재 소스 328과 구분했다. Apple 공식 인코딩/속도 우선 품질 계약을 새로 읽었다.
- 읽기 전용 소스·로그 진단 완료. 앱 코드 수정·새 빌드/검사·실기기 벤치마크/설치·커밋/푸시·업로드는 없다. 기존 오디오 개선 및 미완료 실기기 조건은 유지하고 완료된 진단만 temp에서 제거했다.
- 근거: `ios/Reports/QEP014A473/result.md`, `scope.json`, `log-evidence.json`, `upstream-refresh.json`.

## QUE014A472 · 인식용 오디오 준비 비용·진행 상태 개선 (2026-10-14)

- 변환된 PCM의 RMS/peak를 writer 전달 중 누적해 검증된 입력의 전체 파일 재측정 1회를 제거했다. PCM 형식/연속성/trim/실제 CAF 샘플 수 조건이 다르면 기존 측정으로 돌아간다. 보정 설정·원본·자막 시각·출력 정책은 유지한다.
- 변환·음량 측정/보정과 실제 샘플 %를 하단에 표시하며 병렬 모델/오디오/VAD의 남은 작업으로 상태를 전환한다. 늦은 콜백의 순서/시도 보호와 단계별 초·캐시·측정 재사용 진단을 추가했다.
- 오디오 정확 source 2개와 원본 검사 파일을 복사한 집중 harness 7 tests PASS(취소 2 parameter cases). PCM/보정 결과·원본 보존·fallback·진행률·취소 정리 검증. 전체 패키지/실제 Whisper 인식 결과로 확대하지 않는다.
- 앱 컴파일 및 iPad 시뮬레이터 정확 selector 11/11 PASS, 실패/스킵/누락 0, zero-execution PASS. 준비 완료 순서·오래된 파일/재시도 상태 거부·한국어 단계/% 확인. 소스 2,990개 고정, Xcode 27 실제 컴파일 호환 플래그/index 비활성화 확인. 지역화/문서/diff PASS.
- 같은 627초 합성 입력을 Mac Release에서 전후 각각 4회 측정: PCM 중앙값 0.224700→0.159860초(-28.86%), AAC 0.421938→0.414088초(-1.86%). PCM 출력 해시/길이/측정값 동일. AAC는 기존 반복도 달라 숫자로 대조했으며 전후 최대 1 LSB, 길이 동일, 각 실행 raw CAF readback RMS와 변환 중 누적 RMS 차이 0. 실기기 개선율·청취 품질을 주장하지 않는다.
- 첫 fallback fixture 가정 오류와 AAC 해시 비교 실패는 원본에 남기고 실제 구분 가능한 조건/기존 반복 오차로 재판정했다. 새 iPad 설치/실제 처리·청취·화면·발열·배포는 미검증. 변경은 미커밋 상태이며 현재 328 배포본에 미포함. 전용 시뮬레이터만 정리했고 기존 QUE014A471 진단과 사용자 자료를 보존했다.
- 근거: `ios/Reports/QUE014A472/result.md`, `selector-proof.json`, `audio-harness-source.json`, `benchmark-summary.json`, `aac-numeric-parity.json`, `source-integrity.json`, `final-scope.json`.


## QUE014A471 · 대기열 인식용 오디오 준비 지연 진단 (2026-10-14)

- 원인 설명 완료: 전체 PCM 변환 → 별도 전체 RMS/peak 측정 → denoise+clear voice 보정 파일 기록 후 인식 진입을 현재 소스에서 확인했다. 준비 단계 세부 %는 없고 병렬 모델/오디오 시작 callback이 하나의 상태를 덮어 실제 남은 작업과 문구가 달라질 가능성이 있다. 실제 328 표시 정지로 확정하지 않았다.
- 최신 iCloud 내보내기는 327/15:17 KST지만 완료 성능 3건은 같은 파일에 남은 02:05 KST의 이전 세션이다. 세션 시작 기록이 없어 실행 빌드는 미확정이며 327/328 성능으로 지정하지 않는다.
- 영상 626.910/42.926/56.056초의 전체 오디오 준비는 각각 15.023/0.844/1.085초. 실제 인식 runtime wall은 준비 이후 155.905/8.137/13.567초다. 모델 캐시와 nominal 온도, 짧은 두 파일의 VAD 캐시 재사용을 확인했다. 세부 변환/측정/보정별 비용은 미기록이다.
- source inspection·기존 로그 분석만 수행. 앱 소스/기기/버전 변경, 신규 성능 실행, 커밋·푸시·배포 없음. 개선 후보는 진행률/단계 계측과 중복 전체 읽기 감소이며, 성능 개선 완료를 주장하지 않는다. 완료된 진단 항목만 temp에서 제거한다.
- 근거: `ios/Reports/QUE014A471/result.md`, `diagnosis.json`, `timing-records.json`, `scope.json`.



## REL014C470 · main 통합 커밋·푸시 및 TestFlight 328 (2026-10-14)

- 00.03.24 (328)을 TestFlight Internal로 전달했다. 앱 후보 소스 `2d0463365adaf6a0ebaaef8d03c47871a2f644e1`를 먼저 main 커밋·푸시하고 원격 일치/clean을 확인한 뒤 동일 SHA로 archive/IPA를 생성했다. 후속 배포 기록 문서 커밋과 앱 내장 SHA를 구분한다.
- 기존 미커밋 34개 경로와 버전 소유/활성 노트 교체를 합한 승인 39개 경로를 함께 커밋했다. PRJ014Y466 집중 23개·그룹 삭제 UI, SET014A468 집중 9개·UI 2개, POP014B469 현재 출력 UI의 통과 증거를 재사용했다. 겹치는 실행을 전체 고유 통과 수로 합산하지 않았다. 기존 대기열 완료 삭제 입력 실패와 MNU 미완료 조건은 유지한다.
- 328 버전/활성 노트/문서/지역화/diff PASS. 정확 `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 1 실행·1 PASS, 실패/스킵/누락 0, zero-execution PASS. 검사 전후 입력 3,906개 동일. 실제 앱 컴파일 Swift 5/Xcode 27 호환 플래그/index 비활성화 확인.
- Release archive exit 0 (553초), export exit 0. 버전·번들 ID·전체 소스 SHA·codesign 검증 PASS. IPA Apple Distribution 서명, debugging false/beta reports true, 139,567,668 bytes, SHA256 `516ff6e3a200187a2f4f48b4656a68dac5a167013a1b4aba5f3a368337ac8f68`. archive 전후 입력 3,906개 변화 0.
- 중간 Xcode 종료 코드 0/추가 출력 없음 진단 2건과 경고 824줄을 원본에 남겼다. 최종 build/서명/Apple import 결과와 구분하며 소스·의존성을 바꾸거나 재빌드하지 않았다.
- 업로드 UUID/ASC build ID `c37f77c2-ff57-4cc9-934c-ecdb107b27ef`, altool exit 0/오류 0, BUILD·IMPORT VALID, INTERNAL_ONLY. ASC VALID/IN_BETA_TESTING, Internal 자동 연결·테스터 1명 가시성 PASS.
- GitHub 상세 protection/rules API는 403, 후보 SHA check runs/status contexts는 0이다. 보호/CI 통과를 주장하지 않는다. 전용 체크포인트 시뮬레이터와 비활성 전용 DerivedData/IPA 검증 복제본 3,790,897,152 bytes만 정리했다. 공유 캐시·원본 archive/IPA·사용자 자료 보존.
- **별도 미확인:** 실제 iPad/iPhone 설치·version/SHA readback·TestFlight 클라이언트 다운로드·사용자 설정/그룹 삭제/출력 실제 동작. 완료된 REL 배포 요청만 temp에서 제거하고 기존 실기기/실패 조건은 남긴다.
- 근거: `ios/Reports/REL014C470/result.md`, `candidate-source.json`, `checkpoint-selector-proof.json`, `checkpoint-source-integrity.json`, `archive-identity.json`, `ipa-identity.json`, `archive-diagnostics.json`, `distribution-verdict.json`, `asc-build328.json`, `asc-group328.json`, `final-source-integrity.json`, `final-git.json`, `cleanup.json`.


## POP014B469 · SRT 저장 팝업 메인 메뉴바 바로 위 배치 (2026-10-14)

- 출력 목적지 팝업만 `anchorsToSource: false`로 전환해 공통 화면 하단 배치를 사용한다. 이전 POP014Z467의 대기열 출력 줄 기준 위치를 대체한다. 앱 코드 추가 변경 1개.
- iPad 시뮬레이터의 동일 화면에서 카드가 51pt 더 내려왔고 하단 메뉴바 위 공통 안전 여백 20pt를 유지한다. 화면 내 전체 표시·메뉴바 비가림을 캡처로 확인했다.
- 기존 출력 UI 정확 selector `TaptionUITests/BatchCaptionQueueUITests/testQueueMultiSelectStartsWithSRTFolderAndCancelsBeforeProcessing()` 1/1 PASS, 실패/스킵/누락 0, zero-execution PASS. 다중 선택/해제·SRT만·닫기/재열기·폴더 선택 취소와 draft/ready 항목 3개 보존 확인. 입력 3,009개 고정/변화 0, 문서/diff PASS.
- 실제 iPad 설치·화면 관측은 미검증. 327/HEAD 유지, 커밋·푸시·업로드 없음. 기존 작업 보존, 이 요청 전용 시뮬레이터만 정리했다.
- 근거: `ios/Reports/POP014B469/result.md`, `popup-after.png`, `placement-proof.json`, `selector-proof.json`, `queue-proof.json`, `source-proof.json`, `scope-proof.json`, `cleanup.json`.


## SET014A468 — 음량 표준화 통일·자동자막 저장 복원·변경 로그 (2026-10-14)

- 공통 설정 카드/토글/슬라이더로 음량 표준화 UI를 통일했다. 자동자막 저장 버튼의 사용자 기본값 콜백 누락과 새 영상 열기에서 저장한 기능 스위치를 공장값으로 덮던 두 원인을 수정했다.
- 저장은 메뉴 열기/마지막 성공 저장 기준의 항목별 전후 값과 변경 개수를 표시·기록하며 동일 저장은 `변경사항 없습니다`를 표시한다. 실패는 성공 기록/비교 기준 갱신을 하지 않는다. 번역 기본값은 언어·출력/서비스/모델만 저장하고 프로젝트 결과는 제외한다.
- 정확 selector 집중 9/9·시뮬레이터 UI 2/2 PASS. 저장 실패/실제 파일 재로드·영상 열기/큐 미리보기/번역 기본값 분리, 메뉴 재열기/앱 재실행, 변경·변경 없음 표시, 음량 표준화 토글/목표 음량 화면을 확인했다. 최종 선택 증거의 실패·스킵·누락 0, 모든 재사용 실행의 zero-execution 확인.
- UI 최종 로그: 자동자막 On→Off, VAD 13→14, 컷 분석 On→Off의 3개 변경 → 동일 저장 changed_count=0 → 재실행/영상 로드 후 Off/14/Off 유지. 저장 파일 readback 일치. 한국어 변경 없음 문구도 단위 검사 PASS.
- r1/r4/r5 입력·요소 탐색 실패와 r2/r3 실제 영상 열기 초기화 버그 재현은 원본에 보존했다. 소스 3,009개 고정/변경 0, 지역화·문서·diff 검사 PASS. 기존 사용자 변경과 데이터 보존, 전용 시뮬레이터만 종료/삭제.
- **남은 조건:** 실제 iPad에서 새 후보 설치 후 기존 설정으로 저장/재실행 및 화면 관측. 현재 00.03.23 (327)/HEAD 유지. 커밋·푸시·실기기 설치·TestFlight 업로드는 수행하지 않았다.
- 근거: `ios/Reports/SET014A468/result.md`, `selector-proof.json`, `runtime-settings-proof.json`, `persistence-proof.json`, `final-source-proof.json`, `scope-proof.json`, `settings-*.png`, `system-loudness-common-controls.png`, `cleanup.json`.

`temp.md`에 남은 요청별 수용 기준을 둔다. 이 파일은 아직 판정하지 못한 조건과 근거 위치만 기록한다. 완료된 구현·배포·검사 상세는 각 `ios/Reports/` 산출물과 Git 기록에 있다. 시뮬레이터 통과를 실기기 동작으로 간주하지 않는다.

## POP014Z467 · 대기열 저장 팝업 하단 배치

- `BatchCaptionQueuePanelView.swift`의 저장 팝업을 상단 시작 버튼 줄에서 하단 출력 선택 줄로 옮겼다. 공통 메뉴와 출력 선택·저장 로직은 변경하지 않았다. 기존 그룹 삭제·추적 로그 변경 13개 경로 해시가 일치한다.
- 소스 빌드 및 iPad Pro 13-inch (M5) / iOS 27.0 시뮬레이터의 `TaptionUITests/BatchCaptionQueueUITests/testQueueMultiSelectStartsWithSRTFolderAndCancelsBeforeProcessing()` 정확 1/1 PASS, 실패·스킵·누락 0, zero-execution PASS. 3,007개 빌드 입력 해시 일치, Swift 5/Lifetimes 전체 플래그와 index 비활성화를 확인했다.
- 동일한 큐/출력 버튼 좌표의 이전 캡처와 비교해 폴더 버튼 Y가 673.5→856.0pt로 182.5pt 내려왔다. 팝업 전체가 대기열 하단 출력 버튼 위에 표시되고 타임라인을 가리지 않는 화면을 확인했다. 3종 다중 선택/SRT 전용, 닫기/재열기, 시스템 폴더 취소 및 draft/ready 3개 유지도 통과했다.
- 근거: `ios/Reports/POP014Z467/result.md`, `selector-proof.json`, `placement-proof.json`, `popup-after.png`, `queue-proof.json`, `source-proof.json`, `final-scope.json`. 문서/공백 검사 PASS. 실제 iPad 설치/위치/터치 및 배포는 미검증으로 temp에 유지한다. 버전 00.03.23 (327), HEAD `6ea9af38139f3e691bbae5994e4b1f56e57d8d19` 유지, 커밋·푸시·실기기 설치·업로드는 하지 않았다.

## PRJ014Y466 · iCloud 로그·그룹 삭제·생성 추적

- 최신 Studio iCloud 로그는 2026-10-14 15:17:25 KST의 00.03.23 (327), 소스 `c65d661a7b9f6d4fca7869566a320d5cf3037eb7`이다. 누적 삭제 이벤트 0과 현재 세션의 generic 메뉴 anchor 실패 4건만으로 파일 권한/삭제 시도 결과를 단정하지 않았다. 원본 gzip·해시·세션/행번호를 보존했다.
- 시뮬레이터에서 그룹 삭제 입력 뒤 확인창 미표시를 재현했다. 명령을 실행하기 전에 확인 데이터를 비우던 순서와 UIKit 메뉴 닫힘→다음 확인창 인계를 수정했다. 요청/그룹·큐·파일 ID, 단계, 경과 시간, 성공·거부·대기·취소·실패 및 최대 4개 오류 계층을 기존 마스킹/비동기 로그에 연결했다. 정상 체크포인트의 반복 성공 로그와 프로젝트 저장 형식은 추가하지 않았다.
- 집중 정확 selector 23/23 PASS 및 그룹 삭제 UI·현재 출력→native 폴더 선택 UI 각각 1/1 PASS다. 해당 실패/스킵/누락 0, zero-execution 확인. 그룹 UI는 닫기·취소 2건/확정·완료 1건과 원본 MP4/SRT 해시 보존을 확인했다. 출력 취소 후 draft·ready 3개가 남았다.
- **미완료 유지:** 별도 대기열 ‘완료 항목 삭제’ UI 1개는 메뉴 진입 전에 FAIL이다. 기존 MNU014S460의 입력 실패/시스템 확인창 대조와 같은 단계이며 원인 미확인이다. 실제 iPad/iCloud 생성·삭제 및 새 로그 업로드도 새 후보 설치 후 확인해야 한다. 현재 실기기 로그와 이번 시뮬레이터 소스 검증을 구분한다.
- 초기 컴파일 오류, 재설치된 시뮬레이터 경로/큐 fixture 전제 오류, 취소 버튼 자동화 ID 누락을 각각 수정하고 실패 근거를 남겼다. 고정 입력 3,007개, 최종 소스 변화/허용 범위 대조를 보존했다. 버전/커밋·푸시·기기 설치·TestFlight 배포는 수행하지 않았다.
- 근거: `ios/Reports/PRJ014Y466/result.md`, `log-analysis.json`, `selector-proof.json`, `source-proof.json`, `ui-final-r2-trace-proof.json`, `ui-final-r2-file-proof.json`, `ui-output-r2-queue-proof.json`, `images-final/`. temp에는 실기기 조건이 남아 요청을 유지한다.

## REL014X465 · main 통합 커밋·TestFlight 327 배포

- 대표님이 승인한 통합 변경 66개와 버전/릴리스 파일을 71개 경로의 한 변경 세트로 main `c65d661a7b9f6d4fca7869566a320d5cf3037eb7`에 커밋·푸시했고 실제 원격 SHA·clean 상태를 확인했다. 후보는 **00.03.23 (327)**이다. 소문자 project.pbxproj의 버전/빌드 8개 설정이 커밋에 반영됐다.
- 새 버전 체크포인트 `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 정확 1/1 PASS·실패/스킵/누락 0·zero-execution PASS. 3,901개 입력이 실행 전후 일치하고 실제 Swift 5/전체 Xcode 27 호환 플래그/index 비활성화를 확인했다. 기존 INT의 현재 대기열 UI 1/1과 변경 없는 관련 집중 검사는 재사용했다.
- Release archive/IPA export 최종 exit 0·서명·버전·전체 SHA 일치 PASS. 중간 출력 없음 진단 2건/경고 824줄은 보존하며 최종 성공과 별도로 기록했다. 앱 소스/의존성 변경이나 재빌드로 숨기지 않았다.
- 업로드 오류 0, UUID `57489d9f-7cf6-44d6-8966-859dad4d2a42`, BUILD/IMPORT VALID·INTERNAL_ONLY. ASC 327 VALID/IN_BETA_TESTING, Internal 자동 연결·테스터 1명 가시성 PASS다. IPA 139,433,796 bytes/SHA256 `043d3b7f2c0112bd8970593890ad97e7dd01f09f41367e5f5a9144362006ea04`.
- **미완료 유지:** 기존 MNU 소음 필터 소스 검사 1 FAIL, 삭제 확인/홈 길게 누르기/화자·아바타 메뉴 입력, 실제 iPad/iPhone 설치·readback·VAD/짧은 무음 관측, 세 종류 MOV 완주·저장/싱크/FPS·전체 시간/발열. TestFlight 전달을 이 조건의 완료로 쓰지 않는다.
- GitHub 보호/rules API는 403, 조회한 check runs/status contexts는 0이므로 보호/CI 통과를 주장하지 않는다. 이번 전용 시뮬레이터와 비활성 임시 빌드/IPA 검증 복제본 약 2.63GB만 정리했고 공유 캐시·다른 기기/프로젝트·archive/IPA·근거는 보존했다.
- 근거: `ios/Reports/REL014X465/result.md`, `checkpoint-selector-proof.json`, `checkpoint-zero-execution.json`, `archive-identity.json`, `ipa-identity.json`, `distribution-verdict.json`, `cleanup.json`. 후속 배포 기록 커밋/푸시와 최종 clean 검증은 `final-git.json`에 둔다. 배포 앱의 소스 SHA는 이후 문서 HEAD와 구분한다.

## INT014W464 · 팝업 인계·현재 main 통합 준비

- 현재 main의 변경 66개 경로를 한 변경 세트로 대조했다. 수신 시 MNU 25개 파일 해시가 모두 맞으며 VAD 검증 이후 공유 소유자 등 7개 경로의 추가 차이를 검토했다. 앱 코드는 추가 수정하지 않고 현재 QFL 흐름을 보존했다.
- 현재 정본 앱·검사 컴파일 및 최신 대기열 시작/저장 UI 정확 selector 1/1 PASS·실패/skip/누락 0, zero-execution gate PASS다. 3종 동시 선택·SRT 전용·시작 전 카드·native 폴더 진입/취소, 취소 후 draft/ready 3개를 확인했다. 최초 실패는 stopped fixture에서 Start를 찾은 검사 전제 오류였고 fixture만 수정해 통과했다.
- 고정 3,449개 입력 해시, 실제 Swift 5/Lifetimes 전체 플래그와 고정 의존성이 일치한다. 지역화·문서·공백 검사 PASS. 완료한 통합 준비 항목은 temp.md에서 제거하되 MNU의 기존 검사 1 FAIL 및 삭제/홈/화자 메뉴·물리 검증 조건은 그대로 유지한다.
- 근거: `ios/Reports/INT014W464/result.md`, `integration-scope.json`, `selector-proof.json`, `source-integrity.json`, `images-r2/`. 신규 파일을 포함한 검증 입력 66개 overlay를 보존하고 이번 전용 시뮬레이터만 제거했다. 원본/기존 변경·다른 시뮬레이터·기존 공용 빌드 캐시는 보존했다. 준비만 수행했으며 stage/commit/push·새 버전·설치/배포는 하지 않았다.

## MNU014S460 · 기본 팝업 메뉴의 프로젝트 카드 스타일

- 구현: 선택·확인·길게 누르기 메뉴 호출부 25곳을 공통 제목/닫기/아이콘·테두리 행/바깥 탭 카드로 전환했다. 기본 선택 메뉴 0곳, 선택 항목 없는 경고 설명 팝오버 1곳을 확인했다. 원본·프로젝트·FPS/자막 시간과 기존 작업·콜백을 보존했다.
- 근거: 최종 앱/검사 컴파일과 지역화·문서·공백 검사 PASS. 집중 검사 정확 17개 실제 실행 중 16 PASS/1 FAIL, skip/누락 0이다. 실패는 HEAD와 일치하는 기존 소음 필터 화면/검사의 기대값 불일치다. iPad 출력 selector 1 PASS(동일 묶음의 삭제 확인 1 FAIL은 분리), iPhone 출력 selector 1/1 PASS. 네 출력 메뉴와 SRT/WebVTT·위쪽 배치·바깥 탭·폴더 진입/취소를 확인했다. `ios/Reports/MNU014S460/result.md`, `selector-proof.json`, `menu-inventory-final.json`, `images/`.
- 미완료: 삭제 버튼 입력 뒤 메뉴가 열리지 않아 취소/완료 항목만 제거를 검증하지 못했다. 고정 사본의 기존 시스템 확인창 대조도 같은 진입 실패다. 길게 누르기 검사는 홈 입력이 editor에 남아 메뉴 단계 미실행이다. 이 원인과 개별 화자/아바타 메뉴 입력·실기기 설치/관측은 미완료로 temp.md에 남긴다. 실패 결과/계층/로그를 보존했으며 PASS로 바꾸지 않는다.
- 무결성/범위: 허용 25개 경로와 보고서에만 이 실행의 변경을 기록했다. QFL의 정본 출력 흐름은 보존하며 이 실행의 이전 계약 출력 UI 검사를 QFL 전체 검증으로 사용하지 않는다. 이번 stage/commit/push·버전 상승·실기기 설치·업로드는 없다.
- 메인 인계: 대표님의 직접 요청으로 `10/13 메인 개발` 채팅(`01a13353-a28f-7a62-987b-8da9534e90f0`)에 구현·25개 경로/해시·공유 파일 통합 기준·검증/미완료 조건을 전달했다. 같은 main 정본을 기준으로 승인된 전체 변경 세트를 통합·커밋하도록 준비할 수 있게 인계했으며 전송 도구 성공을 확인했다. 인계 직전 기록과 현재 25개 경로 해시는 일치했고, 이 인계 기록 외 추가 소스 변경은 없다.

## VAD014V463 · VAD 표시와 기본 파형 갱신

- 원인/수정: 기본 파형의 보존 화면 식별값에서 VAD 표시 구간이 빠져 있었다. 실제 표시 구간의 기존 병합 서명을 포함해 ON/OFF·늦은 결과·경계 변경이 재생/스크롤 없이 갱신되게 했다. 숨긴 결과·원본 파형 fingerprint·구간/스냅/자막·FPS는 보존한다.
- 근거: 수정 전 화면 검사 1개 FAIL로 VAD 누락을 재현했다. 수정 후 고유 집중 selector 5개 최종 PASS(r1의 4개+화면 fixture 보정 후 r2의 1개), 실패/스킵/누락 0·zero-execution gate PASS. 실제 기본 파형 캡처에서 켜기/끄기·분석 결과 도착·동일 개수의 구간 이동을 확인했다. 초기 검사 초기화 순서 오류와 화면 밖 fixture 오류는 앱 실패와 구분했다. `ios/Reports/VAD014V463/result.md`, `selector-proof.json`, `images/`.
- 무결성: 고정 입력 3,449개·현재 app/tests 2,562개 해시, 고정 의존성 및 실제 Swift 5/Lifetimes 전체 인자가 일치한다. 기존 더티 변경을 유지했다. 문서/공백 검사 PASS이며 앱·검사 빌드 및 마지막 xcodebuild exit 0이다.
- 정리: 허용 경로 5개 외 변경·stage 0이며 이전 파형 dirty 변경도 SHA로 보존을 확인했다. 검증 소스 overlay/근거를 남기고 이번 비활성 사본/DerivedData 약 4.61GB만 제거했다. `final-scope-audit.json`·`cleanup.json`.
- 남은 조건: 실제 iPad 설치/readback과 사용자 원본의 표시·저장/재열기·장시간 분석/취소/발열. 결정적 표시 fixture의 시뮬레이터 검사를 실제 인식 품질·물리 동작으로 간주하지 않는다. VAD013D433의 기존 조건도 유지한다. 버전 326 유지, commit/push·기기 설치·TestFlight 미실행이다.

## SGF014U462 · 무음 세그먼트 최소 길이 1프레임

- 현재 재현: HEAD `aaf1b063044b937d45dd85126696d91e4d741c9e`·00.03.22 (326)의 일반 타임라인 gap/무음 자체 분할은 1프레임을 지원한다. 알려진 짧은 영상의 인식/placeholder 길이는 최소 1초로 늘어났고, 자막의 빈 쪽 분할은 0.1초로 제한됐다. 관측 경로가 자동 생성/수동 편집 중 어디인지는 질문 대기다.
- 수정 전 근거: 고정 소스에서 정확 selector 5개 실제 실행, 0 PASS/5 FAIL/skip 0·누락 0, zero-execution gate PASS. 1프레임 무음 분할과 1초 미만 인식/무음 길이 assertion으로 제한을 재현했다. 수정 전 입력 3,446개 해시가 일치했다. `ios/Reports/SGF014U462/red-selector-proof.json`, `red-r1-summary.json`, `source-integrity-r1.json`.
- 구현/검증: 알려진 짧은 영상의 1초 하한을 없애고, 분할 어댑터·미리보기·확정에서 무음 1프레임과 실자막 0.1초를 구분했다. 패키지 API·기존 자동 간격 정렬·컷/무음 제거 설정은 보존한다. 수정 후 새 5개와 관련 회귀 11개 모두 PASS(실패·스킵·누락 0), zero-execution gate PASS, xcodebuild exit 0이다. 4가지 FPS의 1프레임 생성·미리보기/확정·sidecar JSON 왕복·Undo, 짧은 범위 거부와 일반 길이 초기화를 확인했다. 최종 고정 입력 3,446개·현재 관련 소스/검사 6개 해시, 고정 의존성 및 실제 Swift 5/Lifetimes 전체 플래그가 일치한다. 근거: `ios/Reports/SGF014U462/result.md`, `green-selector-proof.json`, `green-r2-summary.json`, `source-integrity-final.json`.
- 남은 조건: 정확한 사용자 관측 경로, 실제 iPad/iPhone의 짧은 원본 생성/1프레임 분할·Undo·저장/재열기 관측. 기기 설치·커밋/푸시·버전 상승·업로드는 하지 않았다. 별도 QFL 출력 구조 질문을 이 수정으로 닫지 않는다.

## QFL014T461 · 대기열 전체 출력 선택과 시작·저장 흐름 단순화

- 구현: 3종 영상 다중 선택과 선택 배경, 전부 해제 시 SRT만, SRT 폴더 및 선택 영상별 폴더/앨범을 시작 전에 확인한다. 큐 전체의 성공 원본을 각각 저장하고 완료 자막은 재사용한다. 새 transient run owner가 잠금·취소·재개·보안 접근과 SRT 우선 직렬 출력을 소유하며 저장 스키마는 보존한다.
- 최종 검증: 고유 집중 selector 10개 PASS·누락 0(r3의 영향 없는 3개와 r4의 7/7), iPad 시뮬레이터 UI 1/1 PASS. 최종 실패·스킵 0, 두 zero-execution gate PASS. 실제 개별 SRT 2개와 빈 무음 SRT, 출력 목적지/순서, 완료 재사용, 1회 재시도·다음 항목, 취소/늦은 권한/출력 실패, 일시 정지/재개를 검증했다. 3종 선택 배경·SRT 전용 상태·위쪽 팝업·시스템 폴더 취소를 확인했다. 지역화·문서·공백 검사 PASS.
- 무결성/실패 기록: 고정 3,448개와 현재 app/tests 2,561개 입력, HEAD/정본/사본 Package.resolved가 일치한다. 실제 Swift 5/Lifetimes 전체 인자와 index 비활성화를 확인했다. r1/r2 컴파일 실패는 helper 복구/검사 actor 지정으로 수정했고, r3의 2개 fixture 실패는 체크포인트 검증값을 보완했다. UI r1의 배경 취소 오선택은 native navigation bar selector로 수정했다. 모두 근거를 보존했다.
- 근거: `ios/Reports/QFL014T461/result.md`, `selector-proof.json`, `ui-selector-proof.json`, `source-integrity-final.json`, `images/`. 영상 순서의 모의 출력기 검사를 실제 MOV/Photos 완료로 간주하지 않는다. 실기기 설치·3종 영상 완주·앨범/외부 폴더 전달·싱크는 미검증으로 temp.md에 남긴다. main/upstream 로컬 HEAD는 `aaf1b063044b937d45dd85126696d91e4d741c9e`, 소스 00.03.22 (326)이며 이번 커밋·푸시·버전 상승·실기기 설치·업로드는 없다.
- 정리: 고정 입력 archive 해시 검증 뒤 이 작업의 비활성 빌드/사본 약 4.60GB와 전용 시뮬레이터 fixture만 제거했다. source·기록·xcresult·기존 프로젝트·다른 세션은 보존했다. 허용 경로 18개, 예상 밖 변경 0, index 비어 있음. `cleanup.json`·`final-scope-audit.json`.

## QEP014R459 · 자막 영상 출력 비용·진행률·가운데 로그

- 실기기 근거: 2026-10-14 08:23 KST 무선 iPad 컨테이너 로그/설치 readback은 00.03.22 (326), SHA `8ba9ea974a98d8e53921c8f4007d0c0d7ff5b56f`다. 최신 세션 `2567EF91-5D0C-4921-83DF-B2F4964C112A`의 08:18:57~08:23:00에는 출력 전용 이벤트가 없어 새 하드웨어 대기 시간을 확정할 수 없다. 323 iCloud 로그는 제외했고 이전 07:48 구성 실패 근거는 QEX 기록과 구분했다. `ios/Reports/QEP014R459/device-diagnosis.json`.
- 구현/소스 검증: 검증된 sidecar의 자막 출력 사본으로 재생/파형 준비를 생략하고, 정지 자막은 경계에서만 평가한다. 애니메이션 아바타·번역/불일치 fallback·FPS/타임스탬프/마지막 프레임/alpha 품질 계약은 유지했다. 준비 파일 수·렌더 완료량·검증/저장 단계로 진행률을 갱신하고 저장 완료 전 100%를 금지했다. 가운데 파일/순번·단계·시간·프레임·실패 사유와 JSONL 진단을 추가했다. 지역화 생성/문서/공백 검사 PASS, 새 persistence schema는 없다.
- 실행 근거: r4 10개 실행·8 PASS/2 FAIL/skip 0 이후 빈 번역 sidecar guard와 화면 캡처 검사 원인을 수정해 해당 r5 2개만 PASS했다. 정확 selector 10개 최신 결과가 모두 PASS이며 누락 0, r5 zero-execution gate PASS다. 고정 입력 3,446개·현재 관련 소스 15개 해시 일치, 정본/사본/HEAD의 18개 의존성 동일, Swift 5/Lifetimes 전체 플래그와 index 비활성화를 확인했다. `selector-proof.json`, `focused-r4-summary.json`, `focused-r5-summary.json`, `zero-execution-r5.json`, `source-integrity-final.json`(해당 Reports 안).
- 개선/표시 근거: 60초 정지 자막 fixture의 3,600프레임 서명이 동일하며 평가 횟수 3,600→60(98.33% 감소), 동일 입력 3회 CPU 계산 중앙값 299.612→2.563ms였다. 전체 영상 출력/하드웨어 시간·발열·메모리 개선율로 외삽하지 않는다. UIKit 호스팅 320/600pt 캡처에서 긴 DJI 파일명·준비 단계·10% 부분 막대·단계 시간·취소를 확인했다. `evaluation-benchmark.json`, `images-r5/center-320.png`·`center-600.png`.
- 남은 gate: 수정 후보의 실제 iPad 설치 후 i7 통합 MOV 생성 완료, 같은 입력의 전체 시간/peak memory/발열, 자막·아바타·투명도·길이/싱크, 앨범/폴더 전달과 가운데 로그 관측이 남았다. 이번 소스는 설치/업로드되지 않았으며 Git commit/push·버전 상승도 하지 않았다. 초기 검증 실패/추가 진단 지연과 모든 최종 근거는 `ios/Reports/QEP014R459/result.md`에 보존했다.

## QEX014P458 · iPad 통합 자막 영상 출력 준비 정지

- 실기기 근거: 2026-10-14 동적 조회한 iPad Pro 12.9-inch 6th generation의 앱 readback은 00.03.22 (326)이다. 최신 세션 `286CAF53-7333-4FA0-B567-5D5906D943B2`의 app_launched SHA는 `8ba9ea974a98d8e53921c8f4007d0c0d7ff5b56f`다. 07:48:22 cut-input snapshot 생성으로 메뉴 요청의 준비 진입을 확인했다. 07:48:23 cached preview 1개를 사용한 구성 실패와 home cleanup 2파일·435,285바이트 삭제가 겹쳤다. 첫 항목은 DJI 0074·무음·47프레임/59.94 FPS이며 전체 20항목 중 무음 3개다. 최신 iCloud 자료는 323이라 제외하고 현재 app-container 로그를 수집했다.
- 원인/수정: headless worker의 per-item exit가 공용 캐시 정리를 예약하는 경합을 기존 worker 역할 guard로 막았다. 구성 실패가 waveform placeholder를 loading에 두는 경로에는 현재 generation/request 소유권을 확인한 terminal failed/cancelled 게시를 추가했다. 준비 대기는 이를 실패/취소로 반환하며 출력 잠금을 풀고 실패 파일명을 표시한다. 출력 시작·항목 준비·배치·renderer·전달·종료/실패에 operation ID와 단계·NSError domain/code/하위 오류를 기록한다. 프레임/FPS/자막 시각·원본·프로젝트·인식/재시도 정책은 유지한다. 326의 하위 AVFoundation 오류 코드는 기존 로그에 없어 복원할 수 없다.
- 검증: 소스 고정·owner-aware 빌드 잠금·Swift5/disable-sandbox/Lifetimes/bare-slash-regex 플래그의 iPad 시뮬레이터 빌드 및 r1 13/13·r2 2/2 PASS, 실패·스킵 0이다. 괄호를 포함한 모든 요청 selector를 xcresult와 맞췄고 누락 0, 고유 selector 14개다. 양쪽 zero-execution gate PASS, 소스 3,890개 해시 일치, 이전 dirty 소스 18개의 기존 내용을 보존했다. 일반 Home은 실제 캐시 파일을 지우고 worker는 같은 파일을 유지하는 부정 대조, 실제 detached 미디어 구성 실패·이미 대기 중인 준비의 종료·새 요청 보호·취소, 무음 첫 항목 뒤 통합 자막 영상의 실제 encoder admission, 통합 SRT/WebVTT 저장/원본 카드 보존을 확인했다.
- 제한: 시뮬레이터는 hardware encoder unavailable을 정상 반환한 경로까지 증명하며 실제 MOV 생성 성공이 아니다. 수정 앱의 iPad 설치·통합 출력 완료·길이/청취/싱크·앨범/폴더 저장은 미실행이므로 temp.md에 남긴다. 이번 iPad 작업은 읽기뿐이며 신규 버전·커밋·푸시·설치·배포는 없다. 소스 HEAD는 `aaf1b063044b937d45dd85126696d91e4d741c9e`이고 326을 유지한다. 현재 로그·필요한 작은 프로젝트/설정 사본·xcresult·검증 영수증은 `ios/Reports/QEX014P458/`에 보존한다. 상세: `result.md`·`diagnosis.json`·`selector-proof-r1.json`·`selector-proof-r2.json`.

## QLG014N457 · 대기열 하단 현재 작업 로그

- 구현: 대기열 coordinator의 transient activity가 파일 순번/이름과 준비·VAD·인식·컷·화자·번역·체크포인트·자막 저장 상태를 소유한다. 기존 shared footer 환경의 coordinator를 관찰해 진행 중/일시 정지 상태의 현재 작업을 표시하며 일반 로그가 이를 밀어내지 않는다. 같은 semantic 값/5% bucket은 중복 게시하지 않는다. 파일 정보는 시도 시작 때 캐시하고 progress tick마다 전체 큐를 검색하지 않는다.
- 실제 진입 근거: Whisper runtime의 모델 워밍·구간 오디오 준비·언어 판단·실제 decode range와 자막 결과 처리를 관측한다. 공유 전체 오디오 캐시 생성은 기존 ContentViewModel 실행의 composition 콜백만 연결한다. 준비용 display pulse로 인식 구간/퍼센트를 만들지 않는다. stream은 observer를 한 번 캡처하며 job/item/run/attempt 일치·토큰별 해제로 이전 재시도/다음 파일의 늦은 콜백을 거부한다. 설정·인식 옵션·본문·FPS/타이밍·저장/재시도 정책·원본은 유지한다.
- 검사: `focused-r1.xcresult` 정확 10/10 PASS·fail/skip 0, 실제 모델 준비 진입/없는 모델의 예상 실패 검사는 `focused-r2.xcresult` 정확 1/1 PASS다. `selector-proof.json`에서 괄호를 포함한 서로 다른 11개 selector를 전부 맞췄고 누락/비통과 0, 양쪽 zero-execution gate PASS다. 지원 플래그 Swift5/disable-sandbox/Lifetimes/bare-slash-regex의 expanded compile command를 확인했고 동작 소스를 고정했다. 기존 retry/checkpoint/콜드 복원과 중단/취소를 포함한다.
- 표시: 영어/한국어 실제 template 치환, 긴 `DJI_20260619150746_0075_D.MP4`와 `음성 인식 · 00:30–01:00`의 가로/세로 SwiftUI 렌더를 확인했다. `footer-landscape.png`·`footer-portrait.png`는 iPad 시뮬레이터 hosted unit test의 ImageRenderer 출력이며 실제 사용자 큐/기기 터치 관측이 아니다. 출처/전체 결과: `ios/Reports/QLG014N457/result.md`. 지역화 check·diff check PASS, 예상 범위 밖 변경 0.
- 제한: 새 앱의 실제 iPad 처리·파일 전환·단계/구간 표시·지연/중단/재시도는 미관측이다. 실기기 설치/버전 readback·배포는 이번 범위에서 실행하지 않았다. 기존 temp/test 정리 기록과 원본/프로젝트를 보존했고 main HEAD `aaf1b0630`·버전 00.03.22 (326)을 유지한다. 소스는 미커밋이다. 검사 후 이번 실행의 전용 DerivedData 약 4.1GB만 정리하고 xcresult·로그·이미지·소스 근거는 유지한다.

## CLN014M456 · 2026-10-14 소스 보존 및 산출물 정리

- 시작/범위: `main`과 로컬 `upstream/main`은 `aaf1b063044b937d45dd85126696d91e4d741c9e`, 초기 dirty 0, 추가 워크트리 0, 버전 00.03.22 (326). 삭제 전 VCS·디렉터리 크기·열린 파일·프로세스·빌드 잠금·시뮬레이터 앱/데이터 컨테이너를 확인하고 실제 삭제 경로를 고정했다.
- 삭제: `ios/Reports`·`handoff`의 미추적 빌드/아카이브/IPA/xcresult/로그·생성 출력과 세 패키지(CoreEngine, ThemeKit, FileSupportKit)의 `.build` 등 저장소 타겟 30,093개(디렉터리 포함), Xcode의 전용 `taption-*` DerivedData 61개·`/tmp/taption-qex013p429-derived`를 제거했다. 외부 임시 DerivedData의 WorkspacePath는 이 저장소로 확인했다. `/tmp/sg-dd/{Build,Logs,TestResults}` 3개는 다른 프로젝트의 owner-aware 잠금이 해제된 뒤 제 소유 잠금을 잡고 열린 파일이 없음을 다시 확인해 제거·잠금 반환했다. 외부 타겟은 합계 65개다. 공용 SourcePackages/SDK/Module/Compilation 캐시는 유지했다. 보관된 원시 로그/xcresult/아카이브가 삭제된 과거 보고서는 당시 기록이며 새 실행 증거가 아니다. 추적된 검증 소스·fixture/보존 기록, 보고서 텍스트·일부 간결한 판정/해시 영수증은 유지했다.
- 시뮬레이터: `listapps`와 각 앱의 app/data 컨테이너를 읽어 전용 기기에는 다른 제3자 앱이 없음을 확인했다. `023E6D0E-B678-4239-8E6D-C79FF4BC1DEF`, `40489265-CA76-4F54-A051-A1F54F01741B`, `91500272-D261-40FD-B779-EE1835E670E3`, `9A9B8A89-20D0-4E44-BE25-525DEC18107B`의 Taption 이름 기기 4개를 shutdown/delete했다. 공유 기기 3개(DBF0A437, B533347D, 725880B6 접두사)에서는 `com.taption.studio`·`com.taption.studioUITests.xctrunner`만 uninstall하고 원래 부팅 상태를 복원했다. 전용 CutBench 앱도 기기 삭제에 포함됐다. 재조회에서 삭제 기기·대상 앱 번들 잔여 0, 보존 기기 누락 0을 확인했다. iPad 실기기는 이번 정리의 설치·삭제·실행 대상이 아니다.
- 1차 보존/검증: 쓰기가 필요한 temp/test 두 기록을 제외한 보존 파일 58,082개 SHA256/심볼릭 링크 값이 최종 삭제 후 모두 일치했다(변경·누락 0). 앱/검사 소스·빌드 정의·필수 리소스·Git 이력·사용자 프로젝트/설정/자막 사본을 보존했다. 실제 삭제 타겟 30,158개 잔여 0, 패키지 `.build`·전용 Xcode DerivedData·시뮬레이터 대상 앱과 삭제 전 app/data 컨테이너 잔여 0, HEAD/버전 불변·`git diff --check` PASS다. 변경 경로는 temp/test 기록으로 제한하며, 커밋·푸시·배포·새 빌드는 수행하지 않았다. 이전 소스 검사·설치·실제 동작·App Store 판정을 합치거나 미완료 조건을 닫지 않는다.
- 1차 크기 관측(GiB): 저장소 68.582→7.991, Reports 65.410→7.006, handoff 1.924→0.010, Xcode DerivedData 1.587→0.000(공용 작은 stub은 유지), 전용 QEX 임시 DerivedData 4.419→0, `/tmp/sg-dd` 7.012→1.819(공용 캐시만 유지), 전체 Simulator Devices 39.533→23.115. 고유 확인 범위 사용량 감소 합계는 약 88.207GiB다. 같은 시점 파일시스템 여유 공간은 46.226→132.118GiB(+85.892GiB)였으며, APFS 공유 블록·다른 동시 작업을 포함하는 전후 관측값이다.
- 공용 경로/1차 근거: 다른 프로젝트의 owner-aware 잠금(PID 57474, ShotGuide 물리 benchmark)은 실제 해제까지 보존했으며 탈취·삭제하거나 다른 프로세스를 종료하지 않았다. `/tmp/sg-dd`의 공용 SourcePackages/SDK/Module/Compilation 캐시, 다른 시뮬레이터·공용 runtime, 다른 프로젝트·휴지통은 삭제하지 않았다. 1차 감사용 임시 폴더 약 34MiB도 제거하고, 당시 간결한 판정은 `ios/Reports/CLN014M456/verification.json`(2,977바이트)에 남겼다.
- 추가 승인/완료: 2026-10-14 대표님이 “보존 사본도 삭제”를 선택해 `ios/Reports`의 과거 사용자 프로젝트·자막·설정 사본과 연결된 `.assets` 삭제를 승인했다. 미추적 사본 파일 33,353개(논리 크기 7,144,871,862바이트·6.654GiB)와 빈 디렉터리 9,997개를 제거했고 삭제 대상 잔여 0이다. 고정 allowlist와 열린 파일을 대조해 대상 open handle 0을 확인했다. 검증 소스·추적 fixture·간결한 결과 기록과 QLG014N457 근거는 제외했다.
- 후속 보존/크기: temp/test를 제외한 기존 소스·필수 파일 3,890개와 보존 검증 파일 21,064개의 SHA256/링크 값 일치, 변경·누락 0이다. 최근 QLG014N457 근거 123개도 전부 보존했다. 저장소 사용량 8.003→1.274GiB, Reports 7.017→0.287GiB로 이번 고유 경로 감소는 6.730GiB다. 여유 공간 133.866→140.608GiB는 APFS·다른 작업을 포함한 전후 관측이다. HEAD/버전과 기존 미커밋 대기열 로그 소스는 불변이며 실기기·공용 캐시·다른 기기에 작업하지 않았다. 최종 Git 변경 경로는 정리 전과 같은 20개이고 공백 검사 PASS, 문서 검사 75 Markdown·19 링크·9 skill·3 wrapper PASS다. 새 빌드/설치/업로드/커밋/푸시 없이 CLN014M456을 temp.md에서 제거했고 대기열 실제 기기 검증 조건은 유지한다. 후속 감사용 임시 폴더도 제거했다. 근거: `ios/Reports/CLN014M456/copies-cleanup.json`·`documentation-check.log`.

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
- `REV014K455` 전달 후속:325 source main `a061dd2c54e7caf9e0a103a221ef77a5bf904a61` push/clean·iPad install/launch/version·기존queue22 동일·Release/IPA 서명/provenance·upload/VALID/Internal/tester1 가시성 PASS. Main full SHA는 debugger/source-copy가 실패하고 test-only Beta hook은 실행0이라 물리 PASS로 바꾸지 않았다. 기존 시작 진단에 commit SHA/build tag를 추가하는 최소 보완은 별도326 후보로 cut했으며 100개 기능 source 근거는 코드가 같아 재사용한다. 근거: `source-git-proof.json`, `queue-preservation325.json`, `archive-readback.json`, `ipa-readback.json`, `asc-build325.json`, `asc-group325.json`, `physical-provenance-probe-classification.json`, `candidate326/`(REV Reports 안).
- `REV014K455` 최종 전달: source main `8ba9ea974a98d8e53921c8f4007d0c0d7ff5b56f` commit/push/clean 뒤 00.03.22 (326) checkpoint exact1/1, Debug build/sign/install/launch/installed version·device-generated app_launched fullSHA8ba9… readback PASS. 기존queue22 byte-identical, Release/IPA source/signaturePASS,139,227,081bytes/IPA SHA256185fb8d3…; upload UUID `cfd3803d-933c-4a94-a85a-b17a9e6ad545` errors0·BUILD/IMPORT VALID·INTERNAL_ONLY. Live ASC326 VALID/IN_BETA_TESTING·Internal 같은build 자동 연결·tester1 가시성 PASS. 초기 무선 socket60 실패는 보존했고 serial/fresh CoreDevice-ID 전송으로 확인했다. 설치 앱은 개발 빌드이며 실제 TestFlight 앱 다운로드와 물리 청취/싱크/품질·기존 UI/성능 gate는 별도다. 완료된 REV 요청만 temp.md에서 제거하고 final docs-only commit/push·clean/source equivalence를 검증한다. 근거: `ios/Reports/REV014K455/result.md`, `candidate326/physical-source-readback.json`, `candidate326/queue-preservation.json`, `candidate326/asc-build326.json`, `candidate326/asc-group326.json`, `final-git-proof.json`.
- `IPQ013H454` 소스/설정: 첫 원본 preview의 기능 스위치 초기화를 수정 전 두 assertion 실패로 재현했다. 수정 후 `readySourcePreviewPreservesSelectedAutoCaptionGatesBeforeQueueStart()`·`captionOnlySelectedStagesReachWorkerWithoutFactoryCutOrSpeakerGates()`를 포함한 정확 source selector 8/8, 버전 `versionMatchesCurrentReleaseCheckpoint()` 1/1, 실제 iPad `BatchCaptionQueueUITests/testI7ImportedQueuePreservesCurrentSettingsBeforeBenchmark()` 1/1 PASS(실패·스킵·누락 0, 각각 zero-execution gate). 실제 native I7에서 원본 20개를 가져왔으며 preview·20 worker·20 saved project settings에 VAD/자동 자막 켬·컷 끔이 유지됐다. import r2의 한국어 값 assertion FAIL과 lazy/AX helper 실패는 숨기지 않고 별도 분류했다. 근거: `ios/Reports/IPQ013H454/result.md`, `settings-focused-r2-selector-proof.json`, `checkpoint-r1-selector-proof.json`, `physical-settings-r2-selector-proof.json`, `native-i7-import-proof.json`, `native-saved-settings-proof.json`(모두 해당 Reports 안).
- `IPQ013H454` 물리/저장: M2 iPad에 00.03.20 (324) 무선 build·서명·install·launch·버전과 전체 `23151db79d689142bae237b10fa2ef7e6cd2f11d-dirty` provenance readback을 확인했다. 20개는 17 captioned·3 NoSpeech·생성 실패 0·2,119 cue, native 프로젝트/SRT/설정/프레임 80/80 byte/hash 일치·자동 movie 0이다. 같은 job을 두 차례 중단/재개했고 첫 6개 완료 결과와 기존 다른 queue 21개 metadata가 불변이다. 다른 dirty 33개 baseline의 허용 밖 변경은 없고 커밋/푸시/업로드는 수행하지 않았다. 근거: `native-artifact-readback-proof.json`, `first-six-preserved-after-resume.json`, `final-other-queue-preservation.json`, `source-manifest-final.json`, `handoff/00.03.20-324-20261013T144917Z/summary.md`.
- `IPQ013H454` 시간/제한: 원본 6,726.370초에 항목 processing 합 2,752.982초(45분 53초), 달력 4,284.266초는 관측 helper 수정/scene pause/재개 대기를 포함한다. persisted queue clock 2,176.966초는 첫 종료 세션을 제외해 전체 시간으로 쓰지 않는다. sampled main RSS 829.23 MiB·thermal serious·한 sampled memory warning을 기록했다. 0074 NoSpeech의 94.178초 중 모델 준비는 89.209초여서 빠른 스킵 증거가 아니다. 기존 323은 CUT ON이고 ASR runtime 0085/0086 159.552/33.278초 대비 이번 CUT OFF 196.230/41.924초라 인식 개선은 미입증이다. 실제 recognition-start 로그는 19/20만 확보해 0090의 공백/중단 latency는 판정에서 제외했다. 근거: `benchmark-measured.json`, `runtime-conditions-proof.json`.
- `IPQ013H454` 남은 gate: runner SIGKILL 뒤 automation mode timeout으로 완료 프로젝트 실제 UI 재열기는 PASS 없음이며 최종 재시도는 테스트 초기화 전에 실패했다. native hash로 재열기·청취/싱크·무음 정답을 닫지 않는다. 동일 조건 중단 없는 A/B·CUT ON 최적화·실패 유도 재시도·명시적 두 형식/Files/Photos 출력도 OPEN이다. 설치 전후 최근 프로젝트 바로가기 기록 1→0의 원인은 미확인이고 preinstall 기록을 보존했다. 근거: `physical-resume-r1-summary.json`, `physical-resume-r2-summary.json`, `recent-projects-preservation.json`.
- `QOP013G453`: 새 10월 13일 20:23/20:48의 323 iPad 로그를 21:58 확보했다. 완료 2개·관측 항목 실패 0·다음 항목은 사용자 pause였고, STT runtime 159.552/33.278초와 동시 컷 799.177/358.889초를 분리했다. 저우선순위의 컷 처리 단위를 최대 2,048프레임으로 제한해 자원 회복 반영을 앞당기는 소스를 구현했다. 정확 selector 24/24 PASS(실패·스킵·누락 0), zero-execution gate, NTSC 작성 컷/one-frame 부정 대조·우선순위 복구/재하향·VAD·취소·원본 PTS를 통과했다. 통제 영상 문맥 디코드 4,864→5,376프레임(+512)의 비용을 확인했으며 강제 priority fixture의 122.071초를 실제 개선율로 외삽하지 않는다. 기존 dirty 25개 경로와 검사 소스 해시를 보존했다. 실제 iPad 전후 시간·열/메모리·컷/자막 품질·저장/재개/재열기는 남았고 기존 TestFlight 323 미반영이다. 근거: `ios/Reports/QOP013G453/result.md`, `queue-timing-analysis.json`, `focused-r1-selector-proof.json`, `fixture-metrics.json`.
- `QRT013F452`: 항목 첫 실패 시 자동 재시도 1회·재실패 후 다음 항목 진행을 구현했다. 시도별 늦은 콜백 차단, 첫/최종 사유·체크포인트·사용자 편집 보존, 취소/중단 제외, 중단/콜드 복원 예산 유지와 명시적 수동 재시도 새 예산을 포함한 Coordinator/Store 정확 selector 101/101 PASS(실패·스킵 0). 예전 JSON 호환·실제 Store 왕복도 통과했다. 실제 사용자 기기에서 인식/저장 실패를 유도한 자동 재시도·재실패 후 다음 미리보기·중단/재개 관측은 남았다. 새 소스는 REV014K455의 main commit/push·326 install/TestFlight Internal 배포에 포함됐다. 생성 실패가 없었던 물리 실행으로 실제 실패 재시도 gate를 닫지 않는다. 근거: `ios/Reports/QRT013F452/result.md`, `ios/Reports/REV014K455/result.md`.
- `QCP013E451`: 자막 전용 처리·확정 무음 스킵·검증된 빈 VAD 재개·SRT/WebVTT 선택을 구현했다. 소스의 서로 다른 정확한 selector 67개 PASS(변경 없는 store 근거 재사용, 최종 처리 15/15·형식 17/17), 최종 iPhone/iPad 메뉴·두 형식·네이티브 폴더 진입/취소/재선택 각각 1/1 PASS다. 캐시 재사용 약 0.034초는 새 음성 추론 속도 근거가 아니다. IPQ013H454의 실제 20개 저장·중단/재개 보존·자동 영상 0과 sampled 시간/자원을 확인했다. 청취/품질·무음 정답·확정 무음 조기 스킵·싱크·실제 UI 재열기·명시적 두 형식/Files/Photos 출력과 같은 설정의 중단 없는 성능 A/B는 남긴다. 새 소스는 REV014K455의 main commit/push·326 install/TestFlight Internal 배포에 포함됐다. 근거: `ios/Reports/QCP013E451/result.md`, `ios/Reports/IPQ013H454/result.md`, `ios/Reports/REV014K455/result.md`.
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

## ALL015R481 · 전체 미완료 실행 — 330 기준선과 재현 (진행 중)

- 시작: main `299ef1cf17d4966cfab110ea4f306915ca962a2a`, 00.03.26 (330), clean / upstream보다 4커밋 앞섬. 기존 142섹션을 `ios/Reports/ALL015R481/coverage-inventory.json`의 15개 공통 검증군으로 대조했다. 147 ID 표기/146 고유 ID이며 범위를 신규 로드맵으로 넓히지 않는다.
- Device Hub iPad 330에서 독립 `DEV014R477-0092` 프로젝트 사본으로 Large+Turbo STT2 전체 비교, VAD ON/CUT OFF 실행 5개 완료를 관측했다. 실제 인식 완료 로그 시간은 22.211/21.636/21.472/21.351/20.657초, type-7 선형 P50/P95/최대 21.472/22.096/22.211초. 첫 실행은 사전 예열, 이후 직접 모델 로드이며 오디오 캐시 hit/miss가 섞였다. `baseline330-five-runs.json/.md`의 설정·run ID·조건을 우선하며 이 수치를 전후 개선율이나 품질 통과로 쓰지 않는다.
- POP014B469/POP014Z467: 330 실기기 SRT 팝업 하단 배치, 닫기/재열기, 시스템 폴더 선택기 진입·취소 후 기존20큐 복귀 관측. `ipad330-srt-popup.png`, `ipad330-srt-folder-picker.png`. 최종 후보 소스 동일성/결과 정리는 진행 중이다.
- SET014A468 재현: STT2 OFF→Turbo와 교차검증 ON을 Save하면 변경 로그, 다시 Save하면 변경 없음 표시. 앱 재실행 후 두 값 OFF로 복귀. 저장 코드가 모델 순서·교차검증을 제외하는 원인을 확인했으며 전역 AutoCaptionSettingsStore에 보존하는 수정은 진행 중이다. 기존 UI 저장 검사 PASS가 이 누락을 포함하지 않았음을 정정한다. devicectl 재실행10004 이후 Device Hub 직접 실행은 정상이며, 해당명령실패만으로 앱크래시를 판정하지 않았다.
- 보존: original20큐 `B3674678-831A-4084-B526-5D65F0A6FB2D/queue.json`은 위 실행·재실행·팝업 검증 전후 SHA256 `b0efecc8bcb46a2c09b272ed83b1be7c787b865a0c5ec98e1b0f81807a84c4a2` 동일. `original-queue-baseline-preservation.json`. 사용자 설정 JSON/plist 전후 사본도 보존했다.
- 로그: 원래 latest.jsonl 무선 전송은 socket closed/7000 실패. 앱 문제 신고 업로드로 생성한 `TaptionLogs-20261015-005721.txt.gz`를 작은 압축 패키지 직접 복사 경로로 회수했다. iCloud 도착과 구분한다. 원본 로그·추출 events·복사 결과는 같은 Reports에 있다.
- 새 수정: 삭제 중단 복구 저널, 다중행 병합 메타데이터, STT2 scoped cache invalidation/진행률 상한, FCK08 B-frame+offset reader 검사를 작성했다. 집중 빌드/검사 진행 중이며 아직 PASS로 판정하지 않는다. 커밋/푸시/331 설치/TestFlight는 아직 미실행이다.

### ALL015R481 · 팝업 종료 및 첫 집중 검사/독립 큐 결과

- POP014B469 완료: 설치된 330과 현재 팝업 소유자 SHA-256 일치(`focused-r1-selector-verdict.md`), Device Hub iPad에서 하단 메뉴바 위 카드·닫기/재열기·폴더 선택 취소 후 원래 20항목 큐 복귀 관측. `ipad330-srt-popup.png`·`ipad330-srt-folder-picker.png`. POP014Z467의 이전 출력 줄 기준 위치는 B469 최종 요구로 대체되어 같은 근거로 종료. 이 판정에 iPhone 배치나 파일 출력 정확도는 포함하지 않음. 두 항목을 temp.md에서 제거.
- focused-r1: 요청 selector21개 누락0, 실제 case36개 중34PASS·2FAIL·skip0. parameter false/true를 각각 세면37회. 실패2개는 STT2 소스 검색 범위 오류와 B-frame fixture의 AVFoundation empty-edit 시간축 오해이며 보정 후 재검증 예정. `focused-r1-selector-verdict.json`·xcresult 보존.
- 독립 큐 6F3E176A-7AB5-460F-B09B-35D23CACB998: 330 실기기에서 no_audio_track0.801초, vad_no_speech1.147초, 8.008초 대화 입력 자막 생성4.870초, 완료3/3. 영상 선택 전부OFF, 출력 폴더의 SRT3개 및 영상0개 readback. `controlled-queue330-summary.json`·`ipad330-controlled-complete.png`. 단일 표본이며 원본 품질/성능 비교로 확장하지 않음.
- 이 큐에서 현재 미리보기/타임라인은01_dialogue인데 상단 영상/자막 파일명은02_no_audio에 남고 파형도 숨겨짐을 재현. live-preview owner의 identity 및 waveform load-state 미발행 확인, 같은 owner와 집중 테스트만 수정 예정.

### ALL015R481 · 330 통제 큐 출력 독립 분석·진단 회수·FilmCraft 반복

- 진단 패키지 `ios/Reports/ALL015R481/TaptionLogs-20261015-014112.txt.gz`를 앱 문제 신고 업로드로 대표님 기존 iCloud TaptionLogs에 저장 요청한 뒤 작은 패키지를 직접 회수했다. 메타데이터는 00.03.26 (330), SHA `1c69eac68e4dbc3251d0e805a7738fb58744c4b6`, iPadOS 27.0.1. 새 수정본의 실행 증거로 사용하지 않는다.
- 독립 3항목 큐는 SRT 기본 저장 뒤 기존 자막 사용을 선택하고 영상 3종을 폴더로 출력했다. 18개 파일 중 MOV 7개는 정상이다. 대사 항목은 컷/투명 자막/번인 3개, 자막 없는 두 항목은 투명 자막을 건너뛰어 컷/일반 영상 2개씩이다. 모든 입력/출력 미디어 10개를 FFmpeg로 디코드했고 컷 결과 480/90/90프레임 해시는 입력과 일치했다. 시작 PTS=0, 오디오 지연=0, 무음 오디오는 144,000개의 0 샘플이다. AVFoundation으로 HEVC alpha 및 5개 자막 이벤트 시각을 확인했다. 대사 검증 입력 자체에 번인 자막이 있으므로 번인 결과의 이중 줄은 이 fixture의 한계이며 제품 중복 삽입 판정이 아니다. `output-validation.md`, `output-validation-*.json`, `output-validation-files.sha256`. 직접 청취·긴 원본·실기기 출력 재생은 별도 미완료다.
- 처리 이벤트의 내부 구간은 무오디오 0.721초·무음 1.052초·대사 4.795초다. 앞서 큐 체크포인트의 전체 항목 경과 0.801/1.147/4.870초와 측정 시작/끝이 다르다. 각 완료에는 `video_output=awaiting_explicit_output`이 기록돼 자동 자막 생성과 명시적 영상 출력을 구분한다. SRT 출력 0.526초, 투명 자막 0.845초, 번인 19.991초. 자세한 이벤트와 제한은 `controlled-queue330-log-verdict.md/.json`; 컷 출력의 별도 세션은 추가 대조 중이다.
- 완료 후 시스템 UI의 0% 체크 표시는 실제 관측했지만 초기 가설인 늦은 handler 연결로 확정하지 않는다. 새 로그의 완료 세션은 handler가 이미 연결돼 있었다. 소스 수정은 연결된 작업/늦은 작업에 같은 성공·실패 정책을 적용하며 성공 때만 진행률/기존 완료 문구를 함께 갱신한다. R2 집중 검사가 실행 중이고 새 후보 실기기 재검증은 남아 있다.
- FilmCraft FCK05는 통제 영상 480프레임에서 신규 프로세스 5회, Taption 실제 raw 7단계 각각 최초 분석+웜 5회, FilmCraft 감도 0…100을 수행했다. Taption은 매번 정답 `[90,180,186,420]`, FilmCraft는 플래시 240프레임 오탐을 포함했다. Mac의 서로 다른 decoder/계측 범위이므로 보편적 개선율 또는 iPad 성능으로 계산하지 않는다. 기본 엔진은 유지한다. `filmcraft/FCK05-experiment.md`, `fck05-benchmark-results.json`. FCK06은 waveform 캐시 키/기존 재사용 경로의 정적 감사이며 실기기 hit rate·메모리·Undo 관측은 미완료다.
- Device Hub 330에서 독립 01_dialogue 영상의 0…2.02초 무음 + 한 번으로 New subtitle 1개와 Undo 1개가 생성됐고 한 번 Undo로 원래 무음/자막 경계가 복원됐다. `ipad330-silence-add-one.png`, `ipad330-silence-add-undo.png`. 외부 키보드·한글 조합·1프레임/저장·재열기 조건까지 통과한 것으로 확대하지 않는다.

- Device Hub의 한국어 화면 키보드 실제 키 입력으로 `한글`을 조합했고 목록/세그먼트/미리보기의 같은 텍스트와 커서를 확인했다. 세로 회전 후에도 유지됐고 가로 복귀·연필 종료가 동작했다. `ipad330-korean-keyboard-landscape.png`, `ipad330-korean-keyboard-portrait.png`. 두 번 Undo로 테스트 자막 생성/텍스트를 복원했다. 단, 330의 큐 실시간 미리보기는 이미 파일명이 이전 무오디오 항목인 상태였고 편집 종료 뒤 미리보기 검정 및 Undo 뒤 타이밍 수정 경고가 남았다. 새 후보의 원본 식별 동기화 수정 후 같은 절차를 반드시 재검증한다. 현재 증거로 전체 키보드/Undo 게이트를 닫지 않는다.

### ALL015R481 · R2 집중 검사와 도움말 28개 화면 진입

- `focused-r2.xcresult`의 12개 요청 selector/스위트를 모두 대조했다. 요약 65통과·2실패·0스킵이며 매개변수 실행은 별도로 `focused-r2-selector-verdict.json`에 기록했다. 저장 복구 10개, 자동자막 설정 34개, 큐 미리보기 4개와 B-frame selector가 통과했다. 두 실패는 foreground 작업의 조건부 GPU 자원 구문과 인식 준비의 `max(current, initial)` 단조 진행률을 이전 구문으로 찾던 소스 가드였다. 계약을 유지하여 검사 앵커를 수정했고 R3에서 두 실패와 신규 CUT 검사를 재실행한다.
- 330 iPad Device Hub에서 도움말 28개를 선택하고 제목/시연 화면을 확인했다. 18단계 본문을 터치 드래그하여 설명·단축키 표·재생/일시정지·움직이는 슬라이더를 관찰했으며 19~28단계 및 17단계의 본문도 확인했다. 왼쪽 화면 자산 28개 부재와 2단계 녹화의 실제 Files 가져오기 동작 불일치는 남아 있다. 설명 미표시는 스크롤 전 화면만 본 것으로 정정하며 재생 정지 결함으로 단정하지 않는다. `help28-device330-navigation.md`, `help28-media-preflight.md`, `ipad330-help17-description.png`가 근거다. 모든 동작·언어·테마·접근성·직접 입력 검증을 통과한 것은 아니다.
- CUT 시스템 작업은 시작 전에 이미 attach되어 있었지만 실제 출력 동안 진행률이 0이었다. `CollectionCutExportCoordinator`의 진행률을 기존 lease에 전달하고 취소 후 콜백을 거부하며 최종 journal 저장/취소 확인 이후에만 100%·완료를 발행하도록 수정했다. 소스·실기기 수정 검증은 R3/다음 후보에서 각각 판정한다.

### ALL015R481 · R3/R4 및 1프레임 무음 저장·재열기

- R3 정확3selectors(16+1+1) 18/18 PASS, 실행시23개 입력해시 불변. CUT actual lease progress·cancel/late callback 및 이전2개 guard 통과. `ios/Reports/ALL015R481/focused-r3-selector-verdict.md`. R4 신규 시간팝업 exclusion wiring·기존 visible/attached bounds2selectors 2/2 PASS; 실기기 적용은 새 후보에서 확인한다.
- 설치330/SHA `1c69eac68e4dbc3251d0e805a7738fb58744c4b6` iPad Device Hub: 독립30fps/90frame영상에서 수동끝0.97초·다음자막1.00초로1frame무음 생성→Undo2행→Redo3행→Home자동저장→새 프로젝트 재열기3행 유지. 저장 frames JSON은 앞0–29/뒤30–90으로 gap정확1frame. `ios/Reports/ALL015R481/one-frame-device330-verdict.json`. 자동VAD·직접손가락/drag 전체판정으로 확장하지 않는다.
- 330시간편집팝업의 프레임탭이 뒤영상 window tap에 가로채져 재생만 바뀜을 반복 재현. 하단토글/끝값/적용은 정상 반응. full modal exclusion 최소수정·R4통과,331실기기 재현검증 남음.
- 성능분석기가 현재39case중I1–I4를 누락하여 정상기록을 거부함을 수정. Python2/2 PASS, unknown/duplicate/missing검증 유지. `ios/Reports/ALL015R481/performance331-procedure.md`. 실제 latency 성능통과 근거는 아니다.

### ALL015R481 · 삭제 보관 이름 예외·다운로드 단계 진행률 및 331 후보 컷

- R5 LocalAISSProjectStoreTests10/10 PASS. 손상 이름×intent유무4조합에서도 native자료·최근항목을 유지한다. 기존 staging실패2조합·복구·commit후정리 검증도 통과. `ios/Reports/ALL015R481/focused-r5-selector-verdict.json`.
- R6 정확2selectors2/2 PASS: 다운로드 .985 진행률을 recognition 시작 .12로 분리하고 recognition 준비 .28은 유지하며, STT2 후처리 전100%가 나오지 않도록 한다. standalone다운로드 완료값은 유지. `ios/Reports/ALL015R481/focused-r6.xcresult`.
- 모든 기능 작성자 동결 후 00.03.27(331) 후보 컷. 앱/프로젝트/4checkpoint문자열/활성릴리스노트를 함께 변경했다. 아직 새후보빌드·설치·배포완료가 아니다. 긴프로젝트독립사본40/40파일hash동일, `long-project-clone-integrity.json`; folder선택import의 invalidformat은 별도 전제확인중이다.

- 후보 컷 정정: 커밋 전 긴 프로젝트 열기 실패를 발견해 잠금대기중이던 본 작업의 version checkpoint만 중단하고, 아직 커밋되지 않은331메타데이터를330정본으로 되돌렸다. 신규앱후보/설치/푸시는 발생하지 않았다. `release331-draft.md`는 Reports 초안으로 보존하며 저장·복구 원인 확인 후 후보를 확정한다. 다른 프로젝트 빌드 잠금/작업은 변경하지 않았다.

### ALL015R481 · 330 긴 프로젝트 열기 실패 원인 확정

- 독립사본40파일을 기기→Mac→기기→Mac으로 검증해40/40 SHA동일. 폴더 basename변경은 유효하며 자료복제 손상이 아니다. 330로그17:34:13.249Z는 가져온 `포르쉐바이브_취합_2.fcpxml`의 frame sidecar `project_identity_mismatch`, 이어 invalid_or_unsupported_structure로 실패한다. Photos-backed XML은 asset-clip없이 sidecar에 원본/클립정보를 보존하므로 canonical fallback으로도 복구되지 않는다. `popup-and-long-import330-events.json`, `long-project-import-preflight.md`. 변경전설치330에서 재현된 저장자료 재열기 실패로 후보커밋/배포를 보류하고 최소수정·검증중이다. 원본과사본은보존한다.
- 같은 로그17:22:10.941Z `video_surface_tap_ownership/source=window_tap`은 시간팝업 프레임탭을 누른 때와 일치하여 뒤영상 제스처 가로채기 원인을 확인했다. R4 source/geometry PASS와 새후보물리 재검증은 분리한다.

### ALL015R481 · 프로젝트 충돌 복구 R8 및 iPhone 사전 보존

- `importTaptionProject`가 이름 충돌 때 검증된 프레임 snapshot을 기존 rename/duplicate 원자적 교체 경로로 재발행하도록 수정했다. Photos-backed caption-only FCPXML, 원본 XML/SRT/설정, 기존 폴더, 캐시, 600프레임/클립/자막 및 saveGeneration 보존을 검사한다. 정확 selector `TaptionTests/LocalAISSProjectStoreTests/importingPhotosProjectOnNameCollisionRebindsTimelineFrameIdentity()`를 포함한 저장소 suite 11/11 PASS, skip 0, 실행 소스 해시 불변. `ios/Reports/ALL015R481/focused-r8-selector-verdict.json`. 새 후보 실기기 재열기는 아직 미완료다.
- 앞선 R7은 도움말 XCUITest의 줄바꿈 subscript 컴파일 오류로 실행되지 않았다. 해당 구문만 고친 R8이 통과했으며, R7을 제품 검사 실패나 통과로 계산하지 않는다. 중복 대기하던 본 작업의 Help 빌드만 중단했고 다른 작업 잠금은 보존했다.
- iPhone 18 Pro Max의 현재 앱은 00.03.24 (328), iOS 27.2다. 기존 프로젝트 13폴더/127파일/792,286바이트와 설정 plist를 별도 회수하고 SHA-256을 기록했다. `iphone-original-projects-hashes.json`, `iphone-preferences-before.plist`. Library/Application Support 목록에 BatchCaptionQueue가 없음을 확인했으며 기존 큐 삭제로 해석하지 않는다. 독립 followup fixture만 Documents/ALL015R481-followup-inputs에 추가했다.

### ALL015R481 · 330 실제 큐 실패 1회 재시도·다음 파일

- iPad Device Hub에서 독립 큐 `823C3537-4419-43C0-8449-26B9A4A325C1`에 손상 MP4 사본과 정상 8.008초 대화 영상을 순서대로 추가했다. 로그상 동일 실패 항목 시작 2회, `caption_queue_item_retrying` attempt=1/limit=1, `caption_queue_item_failed` attempt=2 뒤 정상 항목 시작·완료를 확인했다. 큐 저장값 automaticRetryCount=1, 실패/완료 카드와 상세 사유 팝업도 관찰했다. `retry-device330-verdict.json`, `retry-events330.json`, `ipad330-retry-next-complete.png`, `ipad330-retry-failure-detail.png`.
- 원인은 preparing 단계의 지원하지 않는 MP4 형식이며 Taption.BatchCaptionQueueError/code0이 보존됐다. 실제 Whisper 내부 오류·저장 실패 주입과는 구분한다. 전체 큐 5.498초, 정상 항목 처리 5.202초/자막2개. 영상3종 OFF, Documents/ALL015R481-retry에서 SRT1개·영상0개를 회수했다. 완료 이후 `caption_queue_output_completed`도 확인했다. 인식은 Large 단일 모델/VAD ON/CUT OFF라 0092의 두 모델 비교 성능과 섞지 않는다.
- QRT013F452는 이 좁은 실제 재시도 경로를 입증했으며 중단/콜드 복원·인식/저장 실패 및 새 후보 미리보기 검증은 계속 남긴다. 330의 상단 이름/파형 불일치가 같은 경로에서 다시 보였으며 이미 구현한 live-preview 수정의 실기기 검증 대상으로 유지한다.

### ALL015R481 · 64초 중지 관측의 판정 한계

- 설치330의 별도 반복 대화64.064초1항목은 전체17.337초에 완료됐다. Device Hub에서45% 진행 화면을 보고 일시정지를 시도했지만 입력 도착 전에 완료되어 같은 위치의 시작 동작이 SRT 폴더 팝업을 열었다. 체크포인트가 `completed`이므로 **중지/취소 PASS로 세지 않는다**. 원본 장시간 성능 표본으로도 사용하지 않는다. `ios/Reports/ALL015R481/pause-attempt330-verdict.json`.
- 뒤따르는 앱 재실행은 완료 큐 보존/복원 검사이며 진행 중 중단 복원과 구분한다. QRT013F452의 중지·콜드 복원 잔여 조건은 유지한다.

- 완료 큐 콜드 재실행 관측: `0328F6C8-530B-4056-B9B3-886AED463320`의1항목·16개자막·완료상태가 유지되고 Device Hub 화면에서도1/1 완료·파형을 확인했다. 체크포인트 차이는 선택된 `collectionActiveItemID`의 추가뿐이며 항목 내용/결과는 동일했다. `ios/Reports/ALL015R481/cold-completed330-verdict.json`, `ipad330-cold-completed.png`. 이후 짧은 수동 재시도도 중지 입력 전 완료되어 중지 증거로 계산하지 않는다.

### ALL015R481 · 331 소스 동결과 도움말 Files 제한

- 앱·검사 소스를 동결하고00.03.27(331) 버전4소유자를 갱신했다. 버전 정적 검사·문서 검사·diff whitespace PASS. 아직 새 앱 빌드/설치/배포 완료를 뜻하지 않는다. `candidate331-source-freeze.json`에 해시를 기록했다.
- 도움말 R3 build-for-testing PASS. Step02 still은1/1씩 통과했으나 Home 준비 화면만 증명한다. clip의 준비 신호는 정확한 경로에65초·81초 뒤 생겼고 driver의60초 대기가 먼저 끝나는 원인을 확인했다. 상한120초로 최소 수정 후 recorder acknowledgement까지 통과했다. 이후 두 실행은 시뮬레이터 Files 화면 blank spinner로 파일 선택 전에 실패했다. host 파일공유 설정/fixture 존재는 정상, 제품 import 결함은 미확정이며 step02 clip·14개 일괄 캡처·28개 실제 동작은 완료 처리하지 않는다. `ios/Reports/ALL015R481/help28-step02-runtime-diagnostic.md`.

- 중지/콜드 복원 추가: 반복 대화512.512초 독립 큐 `EE13076E-5907-41FF-A329-41E271440A59`가17.162초에 실제 `paused`로 전환됐다. 앱 terminate-existing/launch 후 Device Hub에서도1항목 일시정지 유지, 전후 체크포인트 JSON 완전 동일·`resumeOnForeground=false`로 자동 시작되지 않았다. 이어하기 완주 및 OS 만료·실패 예산 보존은 별도이며 현재 관측은 설치330이다. `ios/Reports/ALL015R481/pause-long-cold330-verdict.json`.

### ALL015R481 · 331 버전 실행 검사와 인식 중 일시정지 복원

- 정확 selector `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()`가331 소스로 실제 실행되어1/1 PASS·skip0이다. xcresult의 nodeIdentifier/결과를 직접 확인했다. `ios/Reports/ALL015R481/version-checkpoint331-verdict.json`. 최초 동일 결과 경로 충돌은 검사 실행 전 종료였으며 새 R2 경로에서 실행했다. 동결 후 앱·검사 입력 해시는 동일하고 변경은 증거 문서뿐이다.
- 설치330의512.512초 독립 큐를 실제 음성 인식 도중 다시 중지했다. 취소 로그 뒤 약1분 동안 checkpoint가 완전히 동일했고 재실행 후 Device Hub에서도 일시정지1항목·자동 재개 없음으로 복원됐다. `pause-long-recognition-paused330.json`, `pause-long-recognition-settled330.json`, `pause-long-recognition-ui-cold330.json`, `pause-long-recognition-events330.json`. devicectl 재실행 한 번은 CoreDevice10004로 실패했지만 Device Hub 앱 아이콘 실행은 정상이다. 시스템 CrashLogs 최상위의 Taption 검색 결과만 비어 있으며 이를 모든 앱 크래시 없음으로 확대하지 않는다. 명시적 이어하기의 최종 SRT 출력은 실행 중이다.


### ALL015R481 · 331 설치·설정·실기기 동작 및 332 결함 수정

- 331 main/upstream/원격 SHA `967b5605ab639d94e7e1001b48816827c6c4dedf` 일치, canonical Debug 빌드·서명·양 기기 설치/실행/full runtime SHA readback PASS. `main-push331-verdict.json`, `ipad331-readback-proof.json`, `iphone331-readback-proof.json`. archive/upload/Internal은 미실행이다.
- SET014A468: iPad Device Hub에서 Large→Turbo STT2/전체 비교 저장 후 콜드 재실행해 동일 모델 순서·full ON 복원. 저장 로그 changed_count2/두 키와 재저장 changed_count0/빈 키를 확인했다. `settings331-persistence-verdict.json`, `settings331-save-events.json`. 음량 표준화 ON→OFF 즉시 토글·슬라이더 숨김·설정 false 확인. `normalization-style331-verdict.json`. 전체 테마/언어 검증으로 확대하지 않는다.
- 330 일시정지 큐 이어하기는 명시적 resume 후91.323초에 완주, 누적188.550초/128개 자막/SRT9,939B/영상0개. `pause-resume330-verdict.json`. OS 만료/실제 원본 성능과는 구분한다.
- PRJ015M482: 331에서 긴 Photos 프로젝트 이름 충돌 가져오기 자체는845자막/159,291프레임 복원 PASS. 원본 Photos asset_not_found 뒤 이전512초 영상이 남는 실패를 native capture 픽셀차이0과 로그로 확정. 원본 없는 프로젝트 적용 시 이전 player·파형·준비 task를 정리하고 새 프로젝트 상태를 보존하도록 수정했다. R9 기존3selector PASS, 신규 fixture의2실패는 split clip/forced composition 준비 조건 누락으로 기록한다. 이를 바로잡은 R10 정확 `TaptionTests/ContentViewModelTests/missingSourceProjectOpenClearsPriorMediaPreview(usesPhotos:)`는 false/true2case PASS·skip0. 물리 재검증 전에는 temp 항목을 지우지 않는다.
- iPhone331 일반 앱에서 독립90프레임 MP4+SRT 열기·2자막 표시·재생 프레임 전진을 Device Hub에서 확인했다. `iphone331-shipping-editor.png`, `iphone331-shipping-editor-events.jsonl`. Beta 전용 앱은 시작 중 Swift metadata 스택 초과로 plan0개 실행, 제품 검사를 통과한 것이 아니다. TST015B483은 테스트 빌드에만 type-erasure 경계를 추가한 최소 실험이며 새 실행으로 판정한다.
- 위 소스를 동결해00.03.28(332) 버전4소유자와 활성 릴리스 노트를 갱신했다. 이전331과 새332의 설치/검증/배포 근거를 분리한다.

- 추가 iPhone331: 시간 팝업 프레임 탭0/30/30 전환, 이후 자막 이동OFF·끝29프레임으로1프레임 무음 생성, Undo2행/Redo3행 확인. `iphone331-one-frame-redo.png`, `iphone331-one-frame-events.jsonl`. 이어 더보기 저장 두 번은19:34:06.039Z·19:34:33.290Z에 window_tap/playback_toggle_forwarded=true로 전달되어 실패했다. `iphone331-more-save-events.jsonl`. POP015I484에 같은 팝업의 기존 exclusion 연결만 추가하고 332 소스 동결을 다시 기록한다.


### ALL015R481 · 332 실기기 재검증과 단일 클립 재열기 R11

- 332 main/upstream/원격 `181ba3526ac5810620aca90e74059bc3fcc0df17` 일치, canonical Debug 빌드·서명·iPad/iPhone 설치·full runtime SHA readback PASS. `main-push332-verdict.json`, `ipad332-readback-proof.json`, `iphone332-readback-proof.json`. archive/upload/Internal은 미실행이다.
- PRJ015M482 완료: 332 iPad Device Hub에서 이전512.512초 영상/파형이 열린 상태로 독립 긴 Photos 프로젝트를 가져왔다. 원본 asset_not_found 뒤 이전 미디어가 제거되고 새845자막·159,291프레임은 유지됐다. `missing-source332-verdict.json`, `ipad332-missing-source-cleared.png`, `ipad332-missing-source-current-events.json`. R10/R11 파일·Photos 집중 검사와 함께 해당 stale-preview 항목을 temp에서 제거한다. 접근 불가 원본의 긴 분석·성능은 여전히 미완료다.
- SET014A468은331 설정 변경 저장→콜드 복원→변경없음 로그와 음량 표준화 실제 토글 근거를 충족하여 temp에서 제거한다. 이 판단은 `settings331-persistence-verdict.json`, `settings331-save-events.json`, `normalization-style331-verdict.json`에 한정한다.
- PRJ015S485 신규 재현: 332 iPhone에서90프레임 독립 프로젝트 콜드 재열기는 자막0–29/30–90과3행은 복원하지만 player가 만들어지지 않았다. 파일 존재·composition route 선택 뒤 단일클립 guard가 준비를 거부한 원인을 확인하고 해당 명시적 프로젝트 경로만 강제 준비하도록 수정했다. `iphone332-project-open-current-events.json`, `iphone332-project-reopen-black.png`. R11 exact3selector/4case PASS·skip0·누락0, `focused-r11-selector-verdict.json`. 새 후보 물리 재생/저장 재열기는 아직 미완료다.
- POP015I484: 332 iPhone 더보기 저장은 팝업이 닫히고 저장 완료 안내가 나왔다. 위 player 미준비 조건이므로 뒤영상 재생 불변·닫은 뒤 정상 영상 탭 회복은 아직 미완료다.
- TST015B483: Beta332 build/sign/install/readback은 PASS이나 nle_clip_editing_assertions는 요청/설정2행 후 signal11, 완료0·assertion0이다. 331 IPS는 editorCanvasView 경유 stack guard를 보여주며332 IPS는 확보되지 않아 동일 stack이라고 단정하지 않는다. test env 없는332 launch는 프로세스 생존; 실제 editor 수동 진입을 추가 구별 측정한다. `postinstall332/beta-nle/nle-20261014T194047Z/run-verdict.md`. 제품 검사를 통과한 근거로 사용하지 않는다.

## ALL015R481 · 333 실기기 및 PRJ015P486 집중검사

- 333 main/원격 SHA `ac6e5f232b6c829e0348398170eeeb10285bdb25`, 00.03.29 (333) canonical Debug 빌드/서명, iPad/iPhone 설치·시작·전체 runtime SHA readback PASS. TestFlight archive/upload은 실행하지 않았다.
- PRJ015S485 완료: iPhone18ProMax에서 독립90프레임 프로젝트 콜드 재열기 후 player ready·색상 영상·Before/After 자막 재생, 저장 후 콜드 재열기와29/30프레임 경계를 확인했다. `ios/Reports/ALL015R481/iphone333-prj015s485-pop015i484-readback-proof.json`.
- POP015I484 완료: live player가 멈춘90프레임에서 더보기 저장은 메뉴 닫기/저장 안내로 끝나고 프레임이 유지됐다. 팝업을 닫은 뒤 같은 영상 좌표의 탭과30→40프레임 재생이 정상 동작했다. 위 동일 근거 및 `iphone333-prj015s485-pop015i484-verdict.md`.
- PRJ015P486 재현: 저장90프레임이 apply_runtime_media_and_playhead에서는 복원됐지만 nle_multisource_player_ready 후0으로 덮였다. 비동기 composition 요청 전에 저장 playhead를 초기 presentation에 반영하도록 수정했다. R12 정확3selector/5case PASS·실패/스킵0, savedFrame45/90 및 missingSource false/true와resident waveform. `focused-r12-tests.json`, `focused-r12-selector-verdict.json`; 새334 실기기 위치 유지 검증은 아직 미완료다.
- TST015B483: 332 테스트 앱은 자동계획뿐 아니라 host-only 환경에서 수동 Files 가져오기 후 editor 진입도 프로세스가 종료됐다. 일치하는332 IPS를 확보하지 못해 세부 crash 위치는 확정하지 않았다. `postinstall332/beta-nle/manual-files-import-20261014T1949Z/manual-editor-verdict.md`. 일반 shipping app의 같은90프레임 열기/재생과 구분한다.


## ALL015R481 · 334 프로젝트 위치 복원 및 배포 산출물

- 후보는00.03.30(334), main/원격 전체SHA `51222bbd56696ffba2a5aaa3b20ab47766f91002`이다. 버전 checkpoint 정확1selector/1case와 canonical Debug 빌드·서명, iPhone18ProMax 설치/시작/runtime SHA readback은 PASS다. `version-checkpoint334-verdict.json`, `iphone334-readback-proof.json`.
- PRJ015P486 완료: iPhone Device Hub에서 독립90프레임 프로젝트를90과45에 각각 저장한 뒤 앱 종료/콜드 재열기를 했다. 두 세션 모두 sidecar와 FCPXML 복원, player-ready target90/45, 준비 후 HUD90/45가 일치했다.45에서 실제 재생을 눌러90 도달을 관찰했다. 해당 로그 범위는76까지만 담기므로 마지막 도달은 스크린샷/직접 관찰 근거로 구분한다. `iphone334-prj015p486-proof.json`/`.md`, `iphone334-f90-ready.png`, `iphone334-f45-ready.png`, `iphone334-f45-play-complete.png`. 모든 해당 수용 조건을 확인하여 temp에서 이 신규 항목만 제거한다.
- clean 후보334 Release archive·codesign 검증과 App Store Connect IPA export PASS. archive/IPA 내 version334 및 전체 source SHA가 후보와 일치한다. `archive334-identity.json`, `release334/ipa-identity.json`, `archive334-wrapper.log`, `release334/export-wrapper.log`. 이는 업로드·처리·Internal 그룹·TestFlight 클라이언트 설치 증거가 아니며 그 단계는 별도 판정한다.
- iPad333 첫0092 인식은197.776초, 이 중 STT2 cold runtime 준비175.620초다. persistent 모델 파일 복원/검증과 프로세스 내 runtime handle 준비를 구분한다. 초기화 내부의 Core ML 컴파일/파일 로드/기타 시간은 아직 계측되지 않아 원인으로 확정하지 않는다. `ipad333-0092-bench/first-run-stt2-load-diagnosis.md`. 이후 동일 세션의5회 완료는 별도 로그로 확보했으며 설정/단계별 비교 분석 후 수치를 판정한다.
- Device Hub는 첫 실행 뒤 iPad 클릭/시스템 Home도 전달하지 않는 연결 상태가 발생했다. 화면 공유 재연결만으로 회복되지 않았고, Mac Device Hub를 기기/시뮬레이터 유지 종료 후 재실행하자 정상 입력/인식이 재개됐다. 실패 클릭은 새 analysis run을 만들지 않았으므로 반복 표본에 포함하지 않는다.

### ALL015R481 · 333 동일 조건 0092 반복 5회 / 334 i7 전체 실행 시작 (2026-10-15)

- iPad 333 `ac6e5f232b6c829e0348398170eeeb10285bdb25`, 세션 `4BA370B0-8593-495E-933F-D4F589631367`에서 동일 42.926초 0092 입력·모델·설정·Debug·외부 전원·thermal nominal인 성공 5회만 비교했다. 종합 22.092/21.313/19.612/20.011/19.584초, p50/p95/max 20.011/21.9362/22.092초다. 330 p50 21.472초 대비 6.80% 감소했으나 인식 품질 개선으로 해석하지 않는다. 매회 자막 15개, STT2 12행, 추가/대체 0개다.
- 첫 실행 197.776초 중 STT2 준비 175.6202초는 위 5회에서 제외했다. 뒤 5회의 준비도 모두 decoder cache miss이며 1.965–2.425초였다. 설치 모델 파일 복원은 확인됐지만 모델 초기화 내부의 Core ML/토크나이저 원인은 이 로그만으로 확정하지 않는다. 최초 prewarm 4.611초 wall/4.502초 보고치, 자원 표본 33개는 별도이며 peak RSS/방전 실험이 아니다. 근거: `ios/Reports/ALL015R481/ipad333-0092-bench/20261015-054119-analysis-warm5.json`, `20261015-054119-warm5-verdict.md`, `argmax-currentTimings-diagnostic.md`.
- iPad 334 `51222bbd56696ffba2a5aaa3b20ab47766f91002` 설치·실행·전체 SHA readback PASS (`ipad334-readback-proof.json`, 세션 `CDEF8FBA-493B-4C76-8B11-A3F0D1ACDC20`). Device Hub에서 Files I7 폴더의 20개를 검증용 큐 `EE13076E-5907-41FF-A329-41E271440A59`에 추가하고 기존 검증용 완료 1개만 보관 처리했다. 원본 큐 `B3674678-831A-4084-B526-5D65F0A6FB2D`를 실행/수정하지 않았다. SRT 전용 출력은 새 `Documents/ALL015R481-i7-output334`로 지정했고 영상 3종은 모두 OFF, 20:50:04.995 UTC부터 실행 중이다. 첫 파일명·영상·파형·하단 단계 전환을 실제 화면에서 관찰했다. 아직 완주 판정은 하지 않는다.
- 현재 실행 1/20과 누적 요약 1/21 차이는 `archivedResultsStayInTotalsButNotRunnableCounts()`의 기존 계약이다. 완료 1개를 목록에서 숨겨도 누적 실적에 보존한다. 표시 오류로 추정했던 초기 관찰은 철회하며 원래 계약을 변경하지 않았다.

- 334 진행 중 보존 readback PASS: 원래 B367 큐 165,064B/기준 SHA 일치, 0092 revision 39/39·1,318,264B, iPhone 원래 13프로젝트의 manifest127/127·792,286B 모두 동일. 대량 Documents 복사 대신 정확한 원본 경로만 읽었다. `original-preservation334-summary.json`과 per-file timing에 기기 읽기 I/O를 기록했다.
- 334 최초 준비 내부 원인 계측 제한: Time Profiler가 이름/PID를 찾지 못해 trace 실행 자체가 성립하지 않았다(`ipad334-first-prepare-profile.log`, `ipad334-first-prepare-pid9023.log`). 실제 앱은 Device Hub에서 0077까지 진행 중으로 확인되어 profiler 실패를 앱 정지로 해석하지 않는다. 직접 unified-log 수집도 실행 권한에서 실패했다. 기존 앱의 전체 준비 로그만으로 Core ML 컴파일/토크나이저 시간을 확정하지 않는다.
- 334 archive/IPA 동일 SHA 검증 후 업로드 SUCCESS, Delivery UUID `52cc797f-3244-484e-a3fe-c66e6e5e5603`, 전송139,883,796B·16.405초. `release334/upload.log`의 PROCESSING은 아직 VALID/Internal/설치 증거가 아니다.

### ALL015R481 · 334 Internal 처리와 물리 인코딩 검증 진행

- Archive·서명·IPA SHA 일치 후 App Store Connect 업로드 성공, build ID `52cc797f-3244-484e-a3fe-c66e6e5e5603`는 `VALID`/`IN_BETA_TESTING`이다. Internal 그룹에 buildAttached=true, testerCount=1을 확인하고 한국어/영어 테스트 안내를 저장 후 다시 읽어 일치 확인했다. `release334/upload.log`, `asc-build334.json`, `asc-group334.json`, `asc-localizations-readback.json`. 공개 심사 제출은 하지 않았다.
- iPhone Device Hub의 TestFlight 클라이언트에서 Taption Studio 00.03.30(334), 설치 버튼, 한국어 Internal 검증 안내와 178.4MB 표시를 관찰했다. 이는 클라이언트 가시성 증거이며 다운로드·설치·실행은 후속으로 구분한다.
- iPhone334의 독립 one-frame fixture에 UTF-8 BOM 유/무, UTF-16LE/BE BOM, CP949/EUC-KR SRT 6종을 가져와 active filename과 한글/ASCII 표시를 확인했다. SRT/WebVTT 파일 생성도 확인했으나 byte/cue readback은 진행 중이다. `encoding334-physical/encoding334-physical-verdict.json`.
- iPad334 i7 실행은 21:10 UTC 관찰에서 8번째 파일 0081의 실제 영상·파형·자막과 하단 `8/20 · ...0081_D.MP4`, `자막 결과 정리 · 05:06–05:16`을 표시했다. 상단 system task68%, 큐 누적8/21·41%(기존 완료 보관1개 포함). 현재 작업 파일/구간의 실제 전환을 확인했고 전체 완료와 혼동하지 않는다.

- iPhone TestFlight 클라이언트에서 실제 설치/교체 확인→다운로드 완료→열기→테스트 안내→Home 실행을 완료했다. 새 런타임 세션 `9C9D7731-83A7-43C1-BE03-CEC311D9E89C`의21:12:37.583 UTC app_launched는00.03.30(334), full SHA `51222bbd56696ffba2a5aaa3b20ab47766f91002`이다. `release334/iphone-testflight-client-verdict.json`, `iphone-testflight-installed-app.json`, `iphone-testflight-runtime.jsonl`. iPad 다운로드는 i7 실행 완료 후 진행한다.
- SRT/VTT readback은 UTF-8·문구 일치,116B/125B이며 경계는1.000/1.500→1.233/1.233으로 관측됐다. 이것만으로 export 회귀를 확정하지 않는다. 기존 import 자동정렬의3초 이하 gap midpoint정책(frame30–45→37)에 정확히 일치하여 import 로그/편집snapshot과대조 중이다. `encoding334-physical/device-readback-verdict.json`.
- TST015B483의 최신334 도움말 host도 Step01/03 각각2회, exact still selector 1실행0통과1실패로 editor popup reader에서 SIGSEGV였다. Clip검사0회/캡처자산0개. 기존 Files spinner 실패와별개이며 같은조건재실행은 중지했다. UUID일치한 바이너리에서 타입반환/stack경계를분석중이다. `help-independent334/validation.md`.

- 인코딩 출력 경계 차이의 원인 확정: 같은 실기기세션의 `srt_load/automatic_import`가 changed_edge_count=2,closed_gap_count=1,cut_exact_gap_count=0,vad_gap_count=0,midpoint_gap_count=1을 남겼다. 30fps frame30–45의 기존 정수 midpoint37(1.233333초)이 출력 양쪽에 동일하게 직렬화됐다. raw fixture timestamp그대로 유지한 것은 아니지만 기존 import 자동정렬계약이며 export-only 회귀가 아니다. 원본byte보존·한글/ASCII·UTF8 SRT/VTT·정상화된경계 출력은확인, 다른VTT escaping/voice/overlap/Safari·SD제공자gate는남긴다. `encoding334-physical/timing-origin-runtime-events.json`, `device-readback-verdict.json`.

- iPhone TestFlight업데이트후원본13프로젝트의manifest127경로만다시회수했다.127/127,792286바이트가모두기준SHA256과일치하며67.297초소요였다. `iphone334-testflight-original-preservation/summary.json`, `timing.json`.
- iPhoneTestFlight334 도움말28단계순차진입,28→27뒤로,완료→Home복귀를실제관찰했다. 모든화면슬롯은「화면 캡처 준비 중」상태이며 데모1개재생/진행을28개독립데모로계산하지않는다. DeviceHub원격AX미제공으로접근성라벨미완료. `ios/Reports/help-physical334-iphone/physical-validation.md`.
- TST015B483 후속구별실험R1: popupOverlays반환만AnyView(Group)로변경, 내부자식순서/상태/액션/reader관찰은유지했다. 수정전UUID일치dylib를보존후소스동결하여현재빌드중이다. 완성후같은실패selector로판정한다. `tst-popup-return-r1/source-freeze.json`.

- TST015B483 R1: 빌드 PASS 후 Step03의 정확한 still/clip selector는 각각 1/1 PASS이며 xcresult 노드를 보존했다. 다만 최종 Step03 PNG는 Photos 권한 창에 가려져 있어 도움말 자산으로 인정하지 않는다. clip의 뒤쪽에는 권한 창이 없지만 해제 동작은 입증하지 못했다. Step23은 실제 Subtitle Style 팝업 렌더링과 정확한 still/clip 노드 PASS를 확인했다. Step16은 타임라인/도구 표시와 clip 노드 PASS이며, still은 로그상 PASS지만 xcresult가 보존되지 않아 직접 노드 판정은 미완료다. 분할/병합과 스타일 편집·저장·닫기 동작은 이 캡처로 증명하지 않는다. 실기기 Beta 검증은 별도 미완료다. `tst-popup-return-r1/visual-and-selector-review.md`, `capture03-selector-verdict.json`.


### ALL015R481 · 334 무오디오 큐와 그룹 등록 후속

- iPhone TestFlight 334에서 독립 무오디오 MP4 2개를 SRT 전용으로 실행했다. 전체 0.979527초, 항목별 0.524006/0.383370초, noSpeech 2개·실패 0개·자막 0개로 완료됐다. 각 SRT는 독립 readback에서 0바이트이며 영상 출력은 없었다. 두 원본은 각각 942,901바이트이고 기준 SHA-256과 일치했다. `group334-physical/readback-verdict.json` 및 Device Hub 관찰 기록. 이를 음성 트랙이 있는 무음·모델 최초 준비 성능으로 확대하지 않는다.
- PRJ015G487: 자동 생성된 그룹 `5F8933D8-E7CD-4C2D-865D-BD184E18F516`의 collection.json과 두 자식은 존재하나 같은 세션의 Home 최근 목록에 보이지 않았다. 코드에서 자동 생성·저장 뒤 catalog 게시 호출 누락을 확인했다. 실제 프로젝트 목록/재시작 차이를 추가 확인하고 기존 publisher를 통한 최소 수정을 진행한다. 원본 13개는 삭제 대상이 아니다.

- PRJ015G487 R13: 정확 7개 selector가 모두 실행·통과했고 실패/스킵은 0개다. 초기 저장 뒤 자동 그룹 게시, 취소·저장 실패 시 미게시, 기존 설정·폴더·중지 회귀와 소스 해시 일치를 확인했다. 실기기 334에서 재시작 전 Home/프로젝트 목록 모두 부재, 재시작 후 동일 그룹 출현을 확인했다. 335에서 재시작 없이 등록되는지 별도 검증한다. `focused-r13-selector-verdict.json`, `group334-physical/queue-disposable-group-attempt.md`.
- 소스 동결 후 후보 00.03.31 (335)의 네 버전 소유자와 활성 릴리스 노트를 갱신했다. 팝업 경계 및 그룹 등록 수정이 포함되며 새 빌드·실기기·배포 근거는 이전 334와 분리한다.

## ALL015R481 / PRJ015A488 / VAD015P489 · R15 집중 검증

- 기준: main ff027cad62b173041aa23948fa03c95d821b82dd/335 위 미커밋 소스. `focused-r15-source-freeze.json`의5소스·검사와temp 해시. 336 설치 근거가 아니다.
- R14 신규2무오디오처리 검사는 adapter 기본 출력경로와 queue 주입경로 불일치로 실패했다(Cocoa260). 공유 Documents 폴더를 만들지 않고 두 helper에 기존 model.localProjectStore 경로를 전달해 격리 fixture와 실제 소유자를 일치시켰다. 다른4selector PASS는 재실행하지 않았다.
- R15 정확3selector/5case PASS, 실패·스킵·누락0. `processingSecondNoAudioItemTracksPreviewForAutomaticSaveGuard()`, `projectCompositionWaveformReloadRetainsSavedSpeechRanges(hasSavedRanges:)`2case, `singleClipProjectOpenBuildsPlayerWhenCompositionRouteIsSelected(savedFrame:)`2case. xcresult 실제노드 확인.
- 근거: `ios/Reports/ALL015R481/focused-r15-verdict.json`, `focused-r15-tests.json`, `focused-r15.log`. 편집 없는2번째큐 자동저장 제외, 사용자편집 예외, 비동기파형 갱신 후 저장VAD/빈범위 및45/90프레임 보존만 통과. 물리 VAD표시와 새큐Home 경로는 새후보에서 확인한다.
- 별도335 실기기 그룹 자식 자동저장은2회 파일기록 후 CancellationError로실패했다. 수동저장복구는 최초자동저장 통과가아니다. 현재원인분리와수정진행중이며 배포게이트열림.

## PRJ015C490 · R17 그룹 자식 자동 저장 회귀

- 335 실기기2회 실패는 resetSubtitleSaveBaseline→scheduleAutosaveBackupIfNeeded→subtitleAutosaveTask.cancel→recordUserEdit proof취소 흐름과 일치한다. 기준선에서 in-flight autosave의 scheduler 호출만 막았다.
- R16 신규검사 Bool? assertion의컴파일오류를 `== true`로수정했다. 실행검사0이며 제품 실패/통과로집계하지 않는다. R17 정확3selector/3case PASS·누락/실패/스킵0: `queueChildEditModeAutosavePublishesReceiptWithoutCancellingItself()`, `editModeDefersAutosaveAndSavesExactlyOnceWhenEditingEnds()`, `explicitQueueSavePublishesIndividualAndCollectionEvenWhenSubtitleIsClean()`. 새검사는 실제편집종료2회마다task미취소, receipt현재SHA, queue/collection세대1→2, pendingfalse를확인했다.
- 근거 `ios/Reports/ALL015R481/focused-r17-tests.json`, `focused-r17.log`, `focused-r17-source-freeze.json`. 새336 실기기재검증은별도OPEN.

## RCV015D491 · iPhone 검증 중 앱 데이터 소실 및 부분 복구 (2026-10-15)

- 대상: iPhone 18 Pro Max `00008160-000E195A1140000A`, `com.taption.studio`, 설치 00.03.31 (335), main `ff027cad62b173041aa23948fa03c95d821b82dd`.
- 2026-10-14 22:25:47Z 검증 파일을 디렉터리 경로에 파일로 복사했고, 22:26:09Z 해당 입력 폴더 복구용 `devicectl copy to --remove-existing-content true` 직후 Documents 및 Library의 기존 내용이 사라졌다. 같은 컨테이너 경로의 읽기 전용 목록/Library 스냅샷으로 확인했다. 제품 삭제 동작의 결함으로 분류하지 않으며, 사용자 기기에서 파괴적 재현을 하지 않는다.
- 검증 작업을 중단하고 실행 중 앱을 종료했다. 기존 334 TestFlight 직후 보존본의 프로젝트 13개/127개 파일/792286바이트를 최초 매니페스트와 대조한 뒤, 삭제 옵션 없이 원래 `Documents/project`에 복구했다. 환경설정 19517바이트도 원래 경로에 복구했다. 두 자료를 다시 기기에서 읽어 모든 경로와 SHA-256이 일치함을 확인했다.
- 근거: `ios/Reports/ALL015R481/mixed335-output/recovery/original-restoration-verdict.json`; 현상 목록·스냅샷은 상위 `ios/Reports/ALL015R481/mixed335-output/`의 `root-confirm-documents.json`, `root-confirm-container.json`, `incident-library-snapshot/`, 복사 명령 JSON/로그에 있다.
- 미복구/미확인: 원래 `Documents/Avatars`, `Library/Application Support/SubtitleLearning`, `Taption`, `TaptionAvatarReferences`. 현재 보관본에는 해당 내용의 사본이 없고 초기 목록은 디렉터리 메타데이터뿐이다. Mac `MobileSync/Backup` 읽기는 macOS가 거부했고 사용자에게 권한을 요청했다. 모든 데이터 복구 완료나 앱 동작 통과를 주장하지 않는다. 설치·배포는 보류한다.

## REL015C336 · 336 후보 버전 집중 검사

- 00.03.32 (336) 정적 버전 검사 및 `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 실제 1개 실행 PASS. 정확한 노드는 `ios/Reports/ALL015R481/checkpoint336-tests.json`, 원본은 `checkpoint336.xcresult`에 있다.
- 336 소스는 main `f864924cc4e3614479ff02b611a0d97445f7fee5`에 커밋·푸시했고 원격 main의 전체 SHA 일치를 확인했다(`candidate336-commit.json`). 실기기 빌드·설치·배포 증거는 아니다. RCV015D491 복구 우선으로 다음 전달 단계는 보류한다. 이후 도움말 검증 경로 수정은 별도 작업 변경으로 구분한다.

- RCV015D491 추가 복구 확인: Device Hub에서 복원된 원래 `IMG_1348`을 열어 실제 영상·파형·타임라인과 저장 프레임155/336 표시를 확인했다. 재열기가 파형 캐시 2파일만 재생성했으므로 앱 종료 후 해당 원본 캐시를 복구했다. 프로젝트/자막/설정 본문은 재열기 후에도 일치했다. 최종127파일 및 설정 plist 재검증은 `ios/Reports/ALL015R481/mixed335-output/recovery/final-original-restoration-verdict.json`에 있다.
- RCV015D491 추가 범위 확인: 원본 프로젝트9개 설정은 기본 테마·기본 글꼴을 참조하며 사용자 아바타 에셋을 포함하지 않았다. 이 사실은 지원 디렉터리에 별도 사용자 자료가 없었다는 증거가 아니다. 원래 아바타/학습/지원 데이터의 유무·개수는 여전히 미확인이다.
- 기기 검증 절차 보강: `.agents/skills/taption-device-handoff/SKILL.md`에 사용자 자료 전체 범위의 사전 보존, 파일의 전체 목적 경로 확인, `devicectl copy to --remove-existing-content true` 금지, 원본 이상 시 설치·배포 중단을 명시했다. 문서 validator PASS. iPad의 아바타/지원 자료25파일도 읽기 전용으로 추가 보존했으며 iPhone 데이터로 대신 덮어쓰지 않았다.
- RCV015D491 iCloud 복구원 확인: Device Hub에서 iPhone 설정의 iCloud 백업은 OFF이며, 저장 공간 관리 → 백업 상세에는 `0개의 기기가 iCloud에 백업되었습니다`, `0B`로 표시됐다. 이 계정에서 현재 이용 가능한 iCloud 기기 백업을 찾지 못했다. 백업·동기화 설정을 변경하지 않았다. `mixed335-output/recovery/icloud-backup-empty.png`와 캡처 JSON. Mac 백업의 실제 접근 권한 적용은 아직 확인되지 않았다.
- iPad 추가 보존: `Documents/project` 전체 9431파일/2088201004바이트를 읽기 전용으로 복사했고 기기 목록 대비 누락·추가·크기 불일치0이다. 로컬 사본 SHA-256을 `mixed335-output/recovery/ipad-complete-project-backup-manifest.json`에 기록했다. 이 근거는 경로·크기 대조와 보존본 해시이며 기기측 해시 API 대조로 표현하지 않는다. 대기열·출력 복구 자료는 별도로 보존 중이다.
- 2026-10-15 사용자 추가 응답: 별도21개 모음과 AUDI_A6 원본/기준 SRT는 NAS에 있다. 연결된 `photo`, `action6`의 관련 영상 폴더로 탐색 범위를 좁혔으며 아직 특정 입력 확인/완주로 판정하지 않는다. 사용자는 Mac 백업 접근 권한 허용을 승인했으나 재확인도 `Operation not permitted`; 시스템 설정 조작은 `AXError.cannotComplete`로 실패해 직접 Codex 스위치 활성화를 요청했다. 보호 경로 우회는 하지 않았다.


## VAD015S492 · 직접 원본 재열기 VAD 상태 회귀 (2026-10-15)

- 336 main `f864924cc4e3614479ff02b611a0d97445f7fee5`의 기존 FCPXML apply에 신규 회귀만 추가한 R18에서 정확 `TaptionTests/ContentViewModelTests/projectDirectSourceReopenResetsVADLoadState(previousWasEmpty:savedResult:)` 6조합 모두 실패(8 issues)했다. 이전 loaded/empty가 남아 결과 없는 프로젝트의 분석을 막거나 저장 범위 상태와 불일치했다. 다른 assertion 실패는 없었다.
- FCPXML apply에서 저장된 범위와 함께 새 load state를 복원했다. 빈 범위는 idle이며 저장된 빈 분석 결과의 provenance는 보존해 불필요한 재분석을 막는다. 범위가 있으면 새 request ID의 loaded로 게시한다. 저장 형식·원본·다른 owner는 변경하지 않았다.
- R19 정확4selector/10case PASS·실패/누락/스킵0. direct-source6조합, composition 저장범위 유무2조합, Help registry2개다. xcresult의 실제 노드/인자 결과와 소스7파일 freeze 해시 변화0을 확인했다. 기존 fixture/player의 AVAudioSession 메인 스레드 경고는 별도로 남기며 이번 수정으로 해결됐다고 보지 않는다.
- 근거 `ios/Reports/ALL015R481/focused-r18-verdict.json`, `focused-r19.xcresult`, `focused-r19-tests.json`, `focused-r19-source-freeze.json`, `focused-r19-verdict.json`. 소스는 미커밋이며 iOS Simulator 검사다. 실기기 표시 토글·프로젝트 전환·분석 실행은 RCV015D491 복구 후 별도 OPEN.

## ALL015R481 · NAS 입력 식별 및 복구 권한 경로 정정 (2026-10-15)

- 대표님이 지정한 `photo/22_유튜브영상_개인/[20260628] 아우디 a6`의 한글 SRT는 UTF-8/no BOM, 33,731바이트, 420개 cue이며 00:00:26.843부터 00:20:38.087까지다. 같은 폴더 `AUDI_A6.mov`는 9,070,208,181바이트, 3840×2160 HEVC, 60000/1001fps, 74,944프레임, 20:50.315이고 AAC 길이도 같다. 원본 후보 식별이며 정확 자막 정렬·앱 완주를 입증하지 않는다.
- 폴더에는 영상2개/SRT2개뿐이다. 다른 MP4는 목록 크기만 보이고 OS open/ffprobe ENOENT로 읽지 못했다. 별도21개 모음·29:56 원본·120,000프레임 초과 조건으로 대체하지 않는다. 근거 `ios/Reports/ALL015R481/nas-audi-input-inventory.json` 및 `.md`. 원본은 변경하지 않았다.
- Mac 권한 설정에서 Codex 항목이 없다는 사용자 응답 후 실제 실행 경로를 확인했다. 별도 `/Applications/Codex.app`은 없고 `/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex`에서 실행 중이다. 앞서 Codex.app을 추가하라는 안내를 정정하고 ChatGPT.app을 추가하도록 알렸다. 실제 전체 디스크 접근 허용·MobileSync 읽기는 아직 미확인이다. TCC 우회나 권한 DB 변경은 하지 않았다.


## STT014R479 / RCV015D491 · 독립 진단 후속 (2026-10-15)

- 초기 모델 준비: 333 최초 STT2 175.620초와 같은 세션 후속5회 1.965–2.425초는 모두 앱 prepared-cache miss다. 로컬 모델 복구/checksum 통과와 `download: false` 구성을 확인했으므로 이175초를 모델 다운로드나 앱 cache hit 차이로 설명하지 않는다. 최초 runtime 초기화의 일회성 비용과 맞지만 Core ML·모델/토크나이저 초기화·스케줄링 내부 원인은 미확정이다. 330 STT1 prewarm197.422초 후 취소와 별도 STT2 모델의175.348초를 하나의 인과로 묶지 않는다. 최소 후속은 cache acquire와 initializer 시간 구분 및 한 번의 제한된 correlated trace다. 기존 warm 검사 반복·품질/리소스/소스 변경은 없다. 근거 `ios/Reports/ALL015R481/initial-model-prepare-review.json` 및 `.md`.
- 복구 참조 대조: 보존된 iPhone 설정·프로젝트의 식별자와 iPad 지원 자료25파일을 비교했지만 iPhone 사용자 아바타·사용자 테마·학습 기록의 정확 일치 ID는 찾지 못했다. 공통 기본 폰트 계열명은 개인 폰트 파일 복구 증거가 아니다. iPad 자료를 iPhone에 덮어쓰지 않았고 원래 iPhone 지원 저장소 내용은 여전히 미확인이다. 근거 `ios/Reports/ALL015R481/mixed335-output/recovery/reference-recovery-audit.json` 및 `.md`.
- iPad 추가 설정 읽기는 앞선 대용량 대기열 복사 진행 중13분간 출력/목적 파일이 없어 해당 읽기 프로세스만 종료했다. 원본 쓰기·활성 대기열 복사 중단은 없다. 대용량 복사 종료 뒤 직렬로 재수집한다. 이 시도를 설정 보존 완료로 집계하지 않는다. 근거 `mixed335-output/recovery/ipad-current-preferences-wait.json`.


## RCV015D491 · 권한 적용·사용자 추가 자료 확인 (2026-10-15)

- 대표님이 ChatGPT.app의 전체 디스크 접근을 켠 뒤 `MobileSync/Backup` 목록 읽기에 성공했다. 경로는 symlink가 아니며 숨김 항목 포함 직접 항목0개다. 기존 Mac 기기 백업은 이 기본 위치에 없었다. 근거 `mixed335-output/recovery/mac-backup-inventory.json`.
- 대표님은 iPhone에 직접 추가한 아바타·폰트·테마 또는 학습 자료가 없다고 답했다. 원본13프로젝트127파일·설정의 완전복원 근거와 이 사용자 확인을 구분해서 유지한다. 과거 지원폴더의 전체 바이트 복구는 증명되지 않았으며 기본자료 재생성/런타임을 확인 중이다.
- iPad 대기열 8813파일/1128272674바이트 보존본은 원래 기기 목록과 경로·크기 모두 일치했다(누락/추가/크기불일치0). 턴 중단으로 복사 프로세스의 최종 종료 증거는 사라졌으므로, 별도의 파일 전수 대조와 로컬 SHA-256을 근거로 기록한다. `ipad-BatchCaptionQueue-backup-manifest.json`. 설정 읽기 시도는 JSON outcome cancelled지만535193바이트 유효 plist가 남았다. 이를 덮어쓰지 않았으며 성공한 전체 전송으로 집계하지 않는다.
- 기존335 앱 CLI 실행 성공과 Device Hub 홈의 복원된 최근 항목을 관측했다. 이후 직접 기기 캡처에는 검증용3개 큐/출력이 나타나 Device Hub 관측/원격입력 지연 또는 사용자 동시 입력을 구분 중이다. 이 실행을 통제된 회귀/성능 PASS로 집계하지 않는다. 근거 `recovered-default-launch.json`, `recovered-live-check.png`, `recovered-live-runtime.jsonl`의 session `6D734405-8B00-4461-BE2C-16EFACB0A883`.

- iPad 나머지 보존 완료: BackgroundBurnedExports 14파일/1807299417바이트, 경로·크기 전수 일치 및 전송 exit0. 앞선 대용량 전송 종료 뒤 설정을 별도 경로로 직렬 재수집해 exit0/유효 plist/535193바이트 및 앞선 보존본 SHA 일치를 확인했다. 선택된 프로젝트·큐·지원자료·영수증·설정 합계는 `mixed335-output/recovery/ipad-preservation-summary.json`에 있다. 전체 기기 백업으로 표현하지 않는다.
- Device Hub 추가 원격 입력은 `frontmostApplicationChanged`로 실패했고 실행 채팅 목록 조회도 응답 없이 종료했다. 활성 Help agent는 simulator9432 build-for-testing만 수행했으며 실기기/Device Hub/CUA 조작이 없음을 확인했다. iPhone의 동시 사용자 입력 여부는 질문 응답 대기다. 원인 미확정 상태에서 추가 실기기 조작을 멈추고 독립 검증만 진행한다.


## PRJ015R493 · 최근 항목 경로 재해석 진단 시작 (2026-10-15)

- 복구 후335 session `6D734405-8B00-4461-BE2C-16EFACB0A883`의23:35:07Z 부근 최근 항목 실패는 이전 컨테이너5AF7/CEF77의 관리 프로젝트 URL을 참조한다. 현재08E2 컨테이너 원본127파일의 복원/readback 근거와 별도로, 최근 항목 경로 해석 소유자를 조사한다. 사용자 동시 입력 응답이 없어 이 실행의 조작은 통제하지 못했다. 단순 파일명 치환이나 원래 파일 소실로 결론내리지 않는다. 원본 `mixed335-output/recovery/recovered-live-runtime.jsonl`.
- 기본 자산 재생성: iPhone Documents/Avatars의 템플릿3개와 TaptionAvatarReferences/BuiltIn8개, 총11파일18898910바이트를 읽어 보존된 iPad의 같은 기본 파일 SHA와 전부 일치함을 확인했다. 원래 iPhone 지원 폴더의 역사적 바이트 동일성 증거는 아니며 사용자 추가 자료 없음 확인과 구분한다. 근거 `mixed335-output/recovery/iphone-regenerated-defaults-verdict.json`.

## ALL015R481 · NAS 원본 보존 및 패킷 검사 완료 (2026-10-15)

- NAS `AUDI_A6.mov`와 기존 로컬 사본의 전체9,070,208,181바이트 SHA-256은 `931faf25d30a141eeaff452fd4d15b2f1e20cef1879f3eb6c7c08407a9d51e85`로 일치했다. 한글 SRT33,731바이트도 `5bf213561622e0c260413435c3eb609176f5e307503052ecd82df35abdea377b`로 일치했다. 원본 크기·수정 시각은 해시 전후 동일했다. 중단된 첫 복사 및 불완전 prefix hash는 근거에서 제외한다.
- 독립 전체 패킷 스캔은 영상74,944개·키프레임2,499개·AAC58,611개이며 영상 PTS/DTS 역행0이다. 모든 영상 패킷의 PTS와 DTS가 같아 B-frame 재정렬 조건을 입증하지 않는다. 독립 디코드 프레임 수 검사는120초 제한으로 미완료다. 선언 프레임 수와 패킷 수의 일치만으로 디코드 완료라고 표현하지 않는다.
- 정확 입력 식별·보존 증거이며 앱 완주·성능·자막 정렬·청취 결과는 아직 없다. 별도21개·29:56·120,000프레임 초과 입력을 대체하지 않는다. 근거 `ios/Reports/ALL015R481/nas-audi-source-validation.json` 및 `.md`.
- iPad 선택 범위 보존 합계는18,288파일/5,061,669,224바이트다. 프로젝트·대기열·기본/지원 자료·출력 복구 자료·영수증·설정의 목록/크기와 로컬 보존본 해시를 기록했다. 기기 전체 백업이나 기기측 해시 대조로 확대하지 않는다. 근거 `mixed335-output/recovery/ipad-preservation-summary.json`.

- PRJ015R493 소유자 감사: 관리 프로젝트의 컨테이너 변경을 해석하는 경로가 없고, 북마크 또는 저장된 절대경로의 파일 존재 여부만 확인한다. 기존 로그에는 실제 resolved URL/북마크 선택 분기가 없어 어느 분기를 거쳤는지는 미확정이다. 경로 기반 중복 제거도 함께 확인해 동일 관리 상대경로를 복구한 뒤 최근 항목이 중복되지 않도록 집중 회귀를 준비한다. `ios/Reports/ALL015R481/recent-relocated-path-audit.md`.

## QUE001L262 · 현재334 i7 언어 출력 대조 (2026-10-15)

- 기존 iPad334 전체20개 완료 결과의 외부 SRT를 읽어0085는113개 cue·라틴문자1850개·한글3개,0086은38개 cue·한글382개임을 확인했다. 문자 분포는 출력 언어의 기술 통계이며 인식 정확도나 원음과의 불일치 판정은 아니다.
- 현재 보존된 시작/완료 꼬리 로그에0085/0086의 언어 감지 이벤트는 없다. 꼬리 로그의 ko2건은0092/0093이므로 대상 파일에 적용하지 않는다. 과거 en/confidence−0.164462/VAD8.3083초/119cue와 현재113cue를 분리한다.
- 원음 청취·감지 구간/출력 대조는 OPEN. STT 재실행·기기 조작·언어 강제 변경 없이 기존 결과만 재사용했다. 근거 `ios/Reports/ALL015R481/i7-language-current-review.json` 및 `.md`.

## VAD015S492 · 전환 중 이전 분석 결과의 반영 조건 리뷰

- FCPXML apply가 새 상태 게시 전에 `beginSpeechAnalysisProjectTransition`으로 loader/session 요청 UUID를 무효화하며, 늦은 일반·결합 분석 완료는 현재 UUID 검사에서 차단된다. 검토한 경로에서 새 프로젝트 상태를 덮는 결함은 발견되지 않았다. 정적 리뷰 결과이며 진행 중 전환의 새 실기기 PASS로 확대하지 않는다. 기존 R19는 재실행하지 않았다. `ios/Reports/ALL015R481/vad-transition-review.md`.

## RCV015D491 · 사용자 추가 자료 확인과 자동 기록의 범위

- ‘직접 추가한 자료 없음’ 응답은 수동 추가 자료의 부재 확인이다. `WordCorrectionLearningCoordinator.commit`은 자막 수정 관측을 `CorrectionSuggestionPersistence.record/register`에 자동 저장하며, `ContentViewModel+WordCorrection.swift:71–74`의 저장소는 소실된 `Application Support/SubtitleLearning`이다. 따라서 응답만으로 과거 자동 교정 기록의 부재·복원까지 입증하지 않는다.
- 실제 과거 파일 목록/본문이 없으므로 자동 기록이 있었는지와 손실 개수는 미확인이다. 원본13프로젝트127파일/설정 복원, 기본11자산 재생성, 사용자 수동 추가 없음 확인을 각각 유지한다. 추가로 확인된 복구원은 없으며 전체 역사적 지원 데이터 복원으로 표현하지 않는다.

## DEV015F494 · 사용자 확인 및 사용 가능 기기 변경 (2026-10-15)

- 대표님은 iPhone에서 직접 대기열·출력을 조작하지 않았다고 확인했다. 335 session6D734405의 기록에 없는 작업을 사용자 조작으로 분류하지 않는다. 기존 CLI launch JSON은 arguments[]/terminateExistingInstances=false를 보여주며, 원격 입력 지연·다른 자동화 등의 원인은 미확정이다. 해당 실행은 통제된 회귀/성능 근거에서 제외한다.
- 대표님 출근 후에는 iPhone 11만 사용 가능하며 필요 시 시뮬레이터 검증을 승인했다. Device Hub에서 iPhone 11 Pro/iOS27.0.1을 선택하고 View Screen 연결을 시작했다. iPad/iPhone18 ProMax 추가 조작은 중단한다. 연결 시작을 앱 동작/설치 PASS로 집계하지 않는다.
- 입력 위치 정정: 별도21개 모음은 iPad i7 폴더이고 긴 원본은 NAS 포르쉐바이브 폴더라고 확인했다. 대표님이 제시한 길이는29분59초다. 기존142 조건29:56과 동일 원본인지는 실측 파일 식별 후 판단한다. 이전334 i7 20개 완주를21개 전체로 확대하지 않는다. iPad가 다시 사용 가능해질 때 정확 폴더 목록을 대조한다.

- DEV015F494 Device Hub의 iPhone11 화면 공유 결과는 `Screen Sharing Unavailable`: 카메라 또는 마이크 사용 중으로 차단됐다. 앱/카메라/마이크를 강제 종료하거나 개인정보 설정을 변경하지 않았다. 실제 화면 조작·앱 검증은 unmet precondition이며 승인된 시뮬레이터 대체 검사를 진행한다. 근거 `ios/Reports/ALL015R481/iphone11-screen-sharing-precondition.json` 및 이 세션의 Device Hub AX/스크린샷.

## DEV015F494 · iPad 사용 가능 재확인 (2026-10-15)

- 최신 사용자 지시로 iPad 우선 검증을 재개한다. Device Hub에서 iPad Pro 12.9 6세대/iPadOS 27.0.1을 선택해 Taption 실시간 화면, 배터리100%·충전 상태를 관측했다. 제어 센터가 화면 위에 열려 있다. 원본/설정 조작이나 신규 설치는 아직 하지 않았다.
- 근거: `ios/Reports/ALL015R481/ipad-availability-restored.json`. 직전 iPad unavailable 기록은 이 새 지시로 대체하며 iPhone18 사용 불가와 iPhone11 카메라/마이크 화면 공유 제한은 별도로 유지한다.

## ALL015R481 · 포르쉐바이브 NAS 원본 확보 (2026-10-15)

- 지정 NAS의 `[20261003]포르쉐바이브/포르쉐바이브_취합.MP4`를 새 보존 폴더에 복사했다. 13,179,016,828B 전체 NAS 스트림 SHA-256과 독립 로컬 재독 SHA가 `f8bb1b4bf7fd245ec8ff0ae25a7dfe91a92af188ce495fb9244fd016919d668b`로 일치했고 원본 크기/mtime는 불변이다. 해당 폴더 바로 아래 SRT는 없다.
- ffprobe 메타데이터는 1796.277817초(29:56.278), HEVC Main10 3840×2160 60000/1001fps, 컨테이너 선언107669프레임, AAC48kHz stereo다. 전체 디코드·앱 처리·출력·청취는 미실행이며 120000프레임 초과 입력이 아니다. 과거35,235,119,400B 작업용 앨범 복사본과 바이트 동일성을 입증하지 않았으므로 기존 성능 측정과 동일 입력이라고 단정하지 않는다.
- 근거: `ios/Reports/ALL015R481/nas-porsche-source-validation.json`와 `.md`, 보존 사본 `nas-porsche-preservation/`. 복사 후 여유33,946,980,352B로25GiB 하한을 유지했다.

## ALL015R481 / COL003F295 · iPad i7 실시간 목록 대조 (2026-10-15)

- Device Hub의 파일 앱에서 `나의 iPad/LumaFusion/UserMedia/I7` 경로를 확인했다. 총40개 항목이며 종류별 목록·아이콘 보기에서 `DJI_…_0074_D`부터`0093_D`까지 영상20개와 SubRip 자막20개를 확인했다. 파일 내용/해시의 재독 검사가 아니라 현재 UI 목록 관측이다.
- 별도21번째 영상은 이 폴더에서 확인되지 않았다. 기존334의20개 큐 완료 증거는 재사용하며 ‘정확21개 원본’ 조건을20개로 임의 완료하지 않는다. 현재 폴더의 읽기 전용 목록 대조만 수행했고 원본 가져오기/덮어쓰기/삭제는 하지 않았다. 목록·종류 오름차순 보기를 복원했다.
- 근거: `ios/Reports/ALL015R481/ipad-i7-current-files-inventory-observation.json` 및 본 세션 Device Hub 화면 관측.

### DEV015F494 · 재개 iPad 설치본 화면 판독

- Device Hub로 Taption을 열고 도움말 상단에서 `v00.03.30 (334)`를 직접 확인했다(2026-10-15 09:29 KST). 현재 main336/진행 중 소스와 다른 설치본이며 이번 확인은 전체SHA 재독이나 새 후보 설치 증거가 아니다. 도움말을 닫아 편집 화면으로 복귀했다.
- 재진입 시 완료 큐20영상과0074 원본 미리보기가 보였다. 화면 진행률은21/21로 표시됐으나 별도21개 영상의 증거로 사용하지 않는다. 이 세션은 생성/출력 시작을 누르지 않았다.

### ALL015R481 · i7 진행률 분모와 포르쉐 패킷 감사

- 보존한 `EE13076E-5907-41FF-A329-41E271440A59/queue.json`에는 현재 i7 항목20개와 보관된 검증 항목 `01_pause_long_probe.mp4` 1개가 있다. 진행률 어댑터는 `items`와 `archivedItems`를 함께 집계한다. 따라서 UI의21/21은 처리 이력 포함 수치이며 현재 i7 원본21개를 뜻하지 않는다. 파일 앱의20영상+20SRT 관측과 모순되지 않으며 별도21번째 원본 조건은 미완료다.
- 포르쉐 보존본의 전체 패킷 검사33.46초에서 영상107669패킷·키프레임3839개, 영상 DTS 역행0, 패킷 순서 PTS 역행53370회, PTS/DTS 불일치80985개를 확인했다. 이는 B-frame 재정렬과 일치하는 패킷 순서이며 PTS 역행 수만으로 손상이라고 판정하지 않는다. AAC84203패킷의 PTS/DTS 역행은0이다. 선언프레임/패킷 수 일치와60000/1001fps를 확인했으며 전체 디코드·실제 앱 출력·청취 근거로 확대하지 않는다.
- 근거: `ios/Reports/ALL015R481/nas-porsche-packet-audit.json` 및 `.md`, 기존 iPad 선택 범위 보존본. 과거 앨범35,235,119,400B와 현재 NAS13,179,016,828B의 바이트 차이는 유지한다.

### HLP927R001 · iPad334 도움말 기록 화면 재생·세로 탐색

- Device Hub에서1단계 녹화 프레임이 홈→편집기로 바뀌고, 일시정지 뒤 같은 프레임/슬라이더 위치가 유지되며, 다시 보기 뒤 앞 위치에서 진행하는 것을 관찰했다. 제품은 bundled recorded-frame demo 경로를 사용하므로 HLP005F323의 정규화 MP4 재생 통과로 대체하지 않는다.
- 세로 회전 후 제목·단계 목록·설명·재생 제어·하단 다음 버튼이 보였고 다음을 눌러1/28→2/28과‘영상 열기’선택이 일치함을 확인했다. 아직‘화면 캡처 준비 중’placeholder가 있어 완성된28개 안내 자산으로 판정하지 않는다.
- 프로젝트 가져오기/편집/출력/설정 저장은 하지 않았다. 근거 `ios/Reports/ALL015R481/ipad334-help-playback-portrait-observation.json`과 이 세션 Device Hub 연속 화면. 새 후보/전체SHA·전체28단계·접근성·다른 테마·직접 손가락 입력은 별도다.

### DEV015F494 · iPad334 그룹 표시 및 테마 복원

- Device Hub의 홈 최근 항목에서 그룹은 겹친 문서 아이콘·그룹 배지, 개별은 단일 문서 아이콘·개별 배지로 구분됐다. 밝은 ‘상아빛 나침반’ 테마에서도 표시를 확인한 뒤 원래 ‘황금 일식’을 다시 선택·저장하고 설정을 닫아 어두운 홈 복귀를 확인했다. 큐는 현재20영상/처리 이력21/21 완료 상태였다.
- 홈 이동으로 미리보기는 영상 없음 상태다. 이번 테마 확인에서 프로젝트 열기/편집/삭제·큐 시작/출력은 수행하지 않았다. 전체 설정 바이트 불변·모든 테마·수치 대비율·대표님 직접 입력 판정은 주장하지 않는다. 근거 `ios/Reports/ALL015R481/ipad334-theme-group-observation.json` 및 Device Hub 연속 화면.

### CLN015S495 · 비활성 산출물 정리 및 R20 전제 조건

- 여유 공간 감소 시 R20은 잠금 획득 전 자체 대기 프로세스만 종료했다. `focused-r20.log`·source-freeze·xcresult가 없었으며 Xcode/테스트 미실행이다. 다른 세션의 살아 있는 ShotGuide 잠금/프로세스는 유지했다.
- 이번335 Beta 빌드의 Build/ModuleCache/CompilationCache/SDKStatCaches, 이번334 archive의 Taption 중간 산출물, 이번335 Debug-iphoneos Taption.build 중간 산출물 총6개 정확 경로만 소유권·버전·활성 프로세스를 대조한 뒤 정리했다. 변경 소스 해시 동일, 대상 부재,334 archive/IPA·사용자/NAS 보존본·공유 SourcePackages·현재 시뮬레이터 빌드 존재를 확인했다. 최초 free22,413,078,528B → 추가 정리 후26,633,592,832B; 동시 다른 작업의 디스크 변화가 있어 순수 회수량으로 해석하지 않는다.
- R20/R21 러너에 잠금 대기 전·획득 후 각각25GiB 사전 조건과 JSONL 기록을 추가했다. 미달은 exit75 전제 부족이며 검사 실패로 집계하지 않는다. 이후30.613GiB를 확인해 R20 대기를 재개했다. 추가로 조회한335 Taption.app은 삭제하지 않았다. 근거 `ios/Reports/ALL015R481/CLN015S495-cleanup-manifest.json`, `focused-r20-disk-preflight.jsonl`.

### ALL015R481 · 포르쉐 전체 디코드 실행 가능성 표본

- 기존 ffmpeg의 VideoToolbox 경로1000프레임 null sink 표본은12.683초/78.846fps였다. 단순 외삽 전체1365.6초는 추정일 뿐 실제 완주 시간이 아니다. 별도1프레임 videotoolbox_vld 검사는 하드웨어 표면 사용 성공만 증명한다.
- 당시 다른 영상 작업과 메모리 부하가 있어 전체107669프레임 디코드는 실행하지 않았다. VM free pages73.5MiB는 전체 가용 메모리를 뜻하지 않으며 비정상 단위의 maxrss는 판정에서 제외했다. 숫자·표본을 앱 처리 성능/화질/청취 통과로 확대하지 않는다. 근거 `ios/Reports/ALL015R481/nas-porsche-decode-feasibility.json` 및 `.md`.

### HLP927R001 · R3 실패 원인에 따른 다음 검사 준비

- R3의25는 의도한 영상 출력5행 팝업이 보였다. 자식 AX/hittable assertion 실패를 잘못된 팝업 진입으로 분류하지 않는다.08의 프레임 label과24/25/26의 실제 버튼 label fallback을 좁게 추가했으며 실제 단계 전환/Save picker/출력 선택 assertion은 유지한다.
-20은 여러 도움말 참조 동작을 입증하지 못해 PARTIAL로 복원했다.26 crop은 실제 전체 출력 메뉴를 담는 fullScreen으로 정정했다. 수정 후 소스 검사·새 UITest는 아직 미실행이며 기존 실패를 PASS로 바꾸지 않는다.

### QUE003P300 / QUE003S301 / QUE001S263 · iPad334 세로 큐 실제 조작

- Device Hub 세로 화면에서 헤더·버튼·카드가 한 줄로 표시되고 재생/특수 컨트롤과 겹치지 않았다. 목록 수직 드래그로0074/0075→0078/0079가 바뀌는 동안 홈 최근 목록과 영상 없음 미리보기는 유지됐다. 접기 후 하단 제목/영상20개/펼치기만 남고, 펼친 뒤 첫0074/0075행이 다시 보였다. 가로·펼침·황금 일식 상태로 복귀했다.
- 전체 카드가2개만 보여3개 수용 조건은 미충족이다. 레이아웃 높이 예산을 진단 중이며 새 후보·큰 글꼴·배율·오류 카드·손가락 판정은 미완료다. 근거 `ios/Reports/ALL015R481/ipad334-queue-portrait-observation.json` 및 Device Hub 연속 화면. 읽기/스크롤/레이아웃 조작만 수행하고 생성/출력/삭제를 실행하지 않았다.

### MNU014S460 · iPad334 홈 길게 누르기 입력의 실제 결과

- 앞선 테마/회전 관측과 별도로,10:02:49KST 최근 그룹 카드에800ms 누르기를 시도했으나 팝업이 아닌 그룹 열기/0074 자식 미리보기로 이동했다. Device Hub가 의도한 장기 터치로 전달했는지는 입증되지 않아 앱의 길게 누르기 결함으로 확정하거나 메뉴 PASS로 기록하지 않는다.
- 화면은0074·F0/47·큐21개로 바뀌었다. 로그에는 같은job EE13076E의 `caption_queue_foreground_opened`, `independent_edit_copy=true`, `queue_running=false`와 파일 open 성공이 있다. 앱이 읽기 중 수행한 빈 편집기 백업 및 파형 캐시 저장도 관찰됐다. 수동 편집/삭제/생성/출력을 수행하지 않았으나 전체 데이터 바이트 불변을 주장하지 않는다.21개 표시는 그룹 재열기 이후의 상태이며 i7의 새21번째 촬영 원본을 증명하지 않는다.
- 근거 `ios/Reports/ALL015R481/ipad334-ui-1004-runtime.jsonl`, `ipad334-home-group-open-events.json` 및 Device Hub 전후 화면. 메뉴 확인은 새 후보의 통제된 사본에서 계속한다.

### ALL015R481 · 포르쉐 보존 원본 전체 디코드 완료

- 단순 표본 외삽과 별도로 direct VideoToolbox `videotoolbox_vld` 하드웨어 표면/decoder threads1/`fps_mode=passthrough`/null sink로 전체를 한 번 완주했다. FFmpeg exit0, 최종 `progress=end`,107669프레임·29:56.277817로 선언 프레임 수와 일치하며 error/invalid 로그0이다. 원본13,179,016,828B와mtime_ns1792023596185005548은 유지됐다. 출력 미디어 파일은 생성하지 않았다.
- 실제 경과373.85초는 다른 Xcode/영상 작업과 동시 실행한 독립 디코드 검사다. 이전1000프레임 software-readable표본과 처리 경로가 달라 속도 개선 비교로 쓰지 않는다. 앱의 컷/STT/출력·색상/음질/청취·120000초과 프레임 통과도 아니다.
- 메모리 pressure 여유는 시작41%/실행중 표본최소32%/종료31%, 디스크30.45→31.34GiB였다. 비정상 maxrss단위는 제외했다. 근거 `ios/Reports/ALL015R481/nas-porsche-full-decode.json` 및 `.md`.

### ALL015R481 / PRJ015R493 — 최근 경로 수정 전 재현과 후속 범위 (2026-10-15)
- `focused-r20.xcresult`에 요청한 16 selectors 전부 실제 실행: 9 PASS / 7 FAIL, 15 issues. `focused-r20-verdict.json`, frozen9소스 SHA 일치, expanded Swift5/Lifetimes 구성 확인. 기존 컨테이너 경로→현재 관리 프로젝트 연결과 최근 항목 메타데이터/삭제 alias가 재현됐습니다. 삭제된 외부 북마크 조건부 검사는 이번 환경에서 북마크 디코드 실패 fallback 분기가 실행되어 실패했으며, 누락 파일의 디코드 성공 분기는 증명하지 않습니다.
- 적용: `PRJ015R493-phase-b-relocation-fix.patch`; 관리 디렉터리의 기존 파일·전체 상대 경로·서로 다른 컨테이너 UUID를 확인한 경우만 복구합니다. 외부 북마크와 symlink 경계 보호는 유지합니다. 수정 후 R21에서 Recent31 + Help2 + queue layout10 =43 selectors 예정; 아직 PASS 아님.
- QUE003P300/QUE003S301: `queue-portrait-three-rows-fix.patch` 적용. 실제 세로 화면에서 2줄만 완전히 보인 원인은 320pt 높이가 헤더/작업/출력 메뉴/3줄에 필요한 370pt보다 작았기 때문입니다. 가능한 높이를370pt로 늘리고 짧은 영역은 실제 빈 공간에 제한합니다. 실제 3줄 containment UI 검사 추가; 변경 후 실행/실기기 관찰은 남음.

### ALL015R481 — 아우디 보존 원본 전체 디코드 (2026-10-15)
- `nas-audi-full-decode.json/.md`: VideoToolbox 하드웨어 디코드74944프레임, 컨테이너 선언과 일치, FFmpeg exit0·오류0·progress=end. 360.99초, 출력 시간20:50.315733. 기존 보존 SHA 일치와 실행 전후 크기/mtime 동일. null sink, 미디어 출력 없음.
- 동시 실행 조건에서 memory pressure free 최저22%, 종료27%. 여유 디스크는 시작33251954688B→종료25588736000B;25GiB 빌드 전제 아래이므로 다음 Xcode 작업 전 가용량 재확인. 이 검사는 원본 디코드 무결성만 증명하며 앱 처리 성능·청취·120000프레임 초과 조건은 증명하지 않습니다.

### ALL015R481 — 334 iPad 그룹 재열기 및 검증 자원 (2026-10-15)
- 홈에서 저장 그룹을 연 뒤 큐가20→21로 표시된 현상을 현재 기기의 `current.txt`와 `queue.json` readback으로 확인했습니다. 기존20개I7+archived `01_pause_long_probe.mp4`의 동일21개ID가 모두 active로 복원됐으며 새 입력은 없습니다. 제품 계약 PRODUCT_DEFINITION의 저장 그룹 재열기 규칙과 일치합니다. `collection-open-archived-child-audit.md`, `ipad334-group-reopen-queue-membership-verdict.json`. I7 벤치마크 모수는20개 그대로 유지합니다.
- R21 증분 검사에 쓰는 기존 Products/Intermediates/ModuleCache 합계5.333GiB를 측정했습니다. 전체 빌드/아카이브의25GiB 여유와 구분해 이번 증분 검사는16GiB 시작 전제 및 진행 중8GiB 중단 기준을 적용했습니다. 시작 전/잠금 후19.282GiB. `focused-r21-disk-budget.json`과 실행 중 원본기록에 근거를 남깁니다. 공유 여유가 줄면 본 검사 child process group만 중단하며 다른 작업은 건드리지 않습니다.
- 최근 프로젝트의 유효 외부 북마크 URL 재기록에서 이력 메모/자동저장 metadata가 사라지는 추가 조건을 발견해32번째Recent 검사를 추가했습니다. R21은 기존수정 검증43개+해당조건 수정전 재현1개, 총44개 요청입니다. 정확실행/PASS 판정은 xcresult 완료 후 기록합니다.

### PRJ015R493 / QUE003P300 / HLP927R001 — R21 정확 실행 (2026-10-15)
- `focused-r21.xcresult`: 요청44selector 전부 실제 실행,42PASS/2FAIL/8issues,누락0·source13개 해시변화0. 큐 배치10개와Help registry2개는 전부PASS. 이 근거로 후속 R22에서 해당12개는 반복하지 않습니다.
- 최근 경로32개 중30PASS. 추가한 외부 북마크 재기록 검사에서 metadata/이력7개assert가 실패했고, 기존 alias 삭제 검사에서 일반 북마크 alias를 너무 일찍 합친 회귀1개가 실패했습니다. 검사 기대값을 바꾸지 않고 appowner에서 북마크의 선택 URL을 정확히 매칭하고, 재기록한 FCPXML 행만 교체하며, 경로 복구를 위한 중복 처리 범위를 저장된 관리 프로젝트 경로로 제한했습니다. 수정후32개전체Recent 회귀 예정.
- 빌드 디스크 guard는 중단되지 않았습니다. 자원 수치는 `focused-r21-disk-runtime.json`; UI 표시·실기기 성공을 이 단위PASS로 대신하지 않습니다.

### PRJ015R493 — R22 수정 후 통과 (2026-10-15)
- `focused-r22.xcresult` 및 `focused-r22-verdict.json`: RecentProjectStore32selector 전부 실제 실행32PASS/0FAIL/0skip,누락0,동결13개소스 hash변경0. R20의 관리 경로 복구 실패7개와 R21에서 발견한 외부 북마크 이력 손실·일반 alias 회귀를 같은 계약 아래 해결했습니다.
- 저장된 관리 경로의 입증된 relocation에만 새 중복 identity를 적용합니다. 외부 북마크가 선택한 정확 URL로 재기록하는 경우 기존FCPXML 이력의 metadata/ID를 유지하고 그 행만 교체합니다. 다른 source kind 행은 교체 필터 대상에서 제외합니다.
- 실기기 최근열기/프로젝트 삭제, 새 후보 설치·배포는 아직 별도 미완료입니다. UI 배치10/Helpregistry2는 소스가 변하지 않아 R21PASS 근거를 재사용합니다.

### HLP927R001 / QUE003P300 — R4 빌드 및 독립 대기열 준비 (2026-10-15)
- `help-build-r4.xcresult`의 Debug 내부 호스트 build-for-testing은 exit0/TEST BUILD SUCCEEDED이며 동결13개소스 해시가 유지됐습니다. 이것은 도움말 selector 실행 통과가 아닙니다. R4의08/24/25/26 실제 메뉴 동작 검사는 별도 실행합니다.
- Device Hub의 전용 시뮬레이터에서 새 그룹 `ALL015R481-QueuePortrait`를 앱의 모음 열기로 불러온 뒤 Files picker로 검증용QUE261-A/B/C 세 영상을 추가했습니다. 직접queue.json 주입 없이 세distinct ID·ready상태·그룹queue의순서일치를 readback했습니다. 원래대기열은 이 시뮬레이터에 없었습니다. `queue-ui-r4/queue-readback.json`, `queue-before.json`, `collection-before.json`에 기록했습니다.
- 공용 잠금은 다른 작업 종료 후 정상적으로 획득했습니다. 대표님 답변에 따라 다른 채팅 메시지를 보내거나 해당 작업을 중단하지 않았습니다.

### QUE003P300 / QUE003S301 — 세로 3행 UI 회귀 통과 (2026-10-15)
- `queue-ui-r4/rotation.xcresult`에 `TaptionUITests/BatchCaptionQueueUITests/testQueueLayoutSurvivesRotationAndRepeatedCollapseOnSimulator`가 정확히 1건 실행되어 PASS했습니다. 실패·skip 0건, 218.613초이며 동결한 소스 13개의 해시가 동일합니다. 세로 목록 viewport가 서로 다른 완전한 행 3개를 포함하는지 assert했습니다. 가로→세로→가로에서 각각 2회 접기·펼치기, 파일 팝업 취소, 위치 복귀와 작업 버튼 접근성을 검사했습니다.
- `queue-ui-r4/attachments/18E4DAAC-5FC5-4D2D-9106-C709E93C01D2.png`를 직접 검토해 B/A/C 3행과 각 제어 및 하단 출력 3종이 잘림 없이 보임을 확인했습니다. 검사 후에도 동일한 3개 ID·순서와 ready 상태가 유지됐으며 생성·출력을 시작하지 않았습니다. 근거는 `rotation-verdict.json`입니다. 새 후보의 실기기, 큰 글꼴·OS Dynamic Type 및 직접 손가락 조건은 별도로 남깁니다.

### HLP927R001 — R4 도움말 동작과 이미지 판정 (2026-10-15)
- 08/24/25/26 모두 `HelpScreenshotCaptureUITests/testCaptureRequestedHelpScreenshot`가 실제 1건씩 실행됐습니다. 08은 30.466초 PASS이며 실제 다음 프레임 버튼을 눌러 정확히 +1인지 확인했습니다. 그러나 PNG에는 transport/trackpad만 담겨 타임라인과 프레임 표시가 잘렸으므로 이미지 의미 검수는 FAIL이며 배포 자산으로 채택하지 않았습니다. `remaining-captures-r4/attachments-08/308BA185-FF8E-441D-A974-0093197EA7FC.png`, `help-r4-crop-audit.md`.
- 24/25/26은 각각 SRT 행, transparentMOV 행, 프로젝트 출력 행의 exists+hittable 검사에서 실패했습니다. 메뉴 호출 자체와 실제 버튼 접근성을 구분하여 진단 중이며 이 실패로 제품 출력 기능 자체가 실패했다고 단정하지 않습니다. 해당 `.still.xcresult`, `.still.tests.json`, `.still.log`를 보존했습니다. 같은 조건의 무작정 재시도는 하지 않습니다.
- 내부 호스트의 UIRequiresFullScreen·WebVTT 타입 선언·메인 스레드 AVAudioSession 경고가 기록됐습니다. 경고만으로 사용자 동작 지연이나 배포 앱의 호환성 결함을 확정하지 않습니다. 전체 동결 소스 13개는 R4 실행 종료까지 동일했습니다.

### HLP927R001 — R5 팝업 입력 분리 및 R6 검사 준비 (2026-10-15)
- R5의24는 정확 selector1건이30.956초 FAIL했습니다.5초 대기 후에도 실제 SRT 행은 enabled=true·frame=(31.5,859.5,269,45)·화면 내부였으나 isHittable=false였습니다. 잘못된 행이나 화면 밖 위치로 해석하지 않습니다. 원본 AX·스크린샷을 `remaining-captures-r5/attachments-24/`에 보존했습니다.
- Device Hub의 일반 시뮬레이터 앱에서 같은 보이는 SRT 행의 실제 좌표 입력으로 Files 저장 위치 화면과 QUE261-B 이름을 확인한 뒤 취소했습니다. 파일 저장·내부 호스트 접근성·실기기 통과를 뜻하지 않습니다. `help-r5-visible-popup-diagnosis.json`.
- R6은 이미 사용 중인 큐 메뉴 검사와 같이 화면 안의 활성 행 좌표를 사용하되24는 실제 저장 위치,26은 실제 프로젝트 출력 팝업 도착을 계속 요구합니다.25는 메뉴3행 표시만 검사하며 출력 성공으로 집계하지 않습니다.08은 잘린 타임라인/프레임 표시를 포함하도록 fullScreen으로 수정했습니다. R6 build-for-testing exit0은 검사 실행과 별도입니다. 명시적8초 무음 영상+2개 자막 fixture를 선택해 이미지 내용도 확인하며 입력 SHA를 남겼습니다.

### HLP927R001 — R6 동작·이미지 판정 및 프로젝트 출력 ID 결함 (2026-10-15)
- `remaining-captures-r6/verdict.json`:08/24/25/26의 정확 selector1건씩 실행했습니다.08은18.896초 PASS,24는35.371초 PASS,25는22.881초 PASS,26은26.534초 FAIL입니다. R6의 동결13파일은 동일했습니다.
- 이미지 직접 검수:08은 정상 방향에서 실제+1 프레임(F1/240)과 타임라인/제어가 함께 보이고,24는 실제 Files 저장 위치·Save·파일명이 보이며,25는 실제 영상 출력 메뉴3종이 잘림 없이 보입니다. 저장 실행·영상 파일 내용·실기기·전체28단계·클립 동작은 별도 미완료입니다. 자산으로 승격하지 않았습니다.
-26은 실제 프로젝트 출력 팝업까지 도달한 뒤 `button.project_export.final_cut` 부재로 실패했습니다. AX 원본에는 모든 자식 ID가 부모 `popup.project_export`로 덮였고 Final Cut 행·Include Video·For iPad/MacBook 자체는 존재합니다. 소유자 `ProjectExportPopupView.swift`에 `accessibilityElement(children: .contain)` 경계만 추가하고 R7에서 원래의 정확 자식 ID 검사를 유지해 재검증합니다.

### HLP927R001 / DEV015F494 — iPad334 프로젝트 출력 팝업 관측 (2026-10-15)
- Device Hub 실기기에서 프로젝트→프로젝트 내보내기를 눌러 Taption/LumaFusion/Final Cut 세 행, 영상 포함 끔, iPad용 선택/MacBook용을 확인했습니다. 바깥 영역을 눌러 팝업을 닫고 기존0074·F0/47·큐21/21 화면 복귀를 확인했습니다. 출력 행/선택값은 누르지 않았고 저장·삭제·가져오기·대기열 시작도 하지 않았습니다.
- `ipad334-project-export-popup-observation.json`. 설치본334의 화면 관측이며 새 수정본/자식 AX ID/파일 내용 검증이 아닙니다. 황금 일식 테마에서 비선택 MacBook용 글자가 어둡게 보인 가독성 우려는 현재 소스 화면과 별도 비교합니다.

### HLP927R001 — R7 프로젝트 출력 접근성 경계 수정 후 (2026-10-15)
- R7 build-for-testing exit0 뒤26의 정확 selector1건이33.648초 PASS했습니다. Final Cut 버튼·영상 포함 스위치·대상 선택의 기존 고유 ID가 AX에서 각각 복구된 것을 확인했습니다. 전체 팝업이 정상 방향으로 보이는 PNG도 검수했습니다. 근거 `remaining-captures-r7/step26-verdict.json` 및 `attachments-26/`.
- 비선택 MacBook 대상 글자의 낮은 가독성은 iPad334 한국어와 R7 영어 화면 모두에서 관측됐습니다. 공통 테마 선택 컨트롤을 쓰는 최소 수정안을 검토하되 현재13개 still 검사 동안 소스를 동결합니다. 출력 실행·VoiceOver·새 후보 실기기 검증은 남습니다.

### HLP927R001 · R7 추가 13단계 의미 검증 (2026-10-15)

- 정확 `HelpScreenshotCaptureUITests/testCaptureRequestedHelpScreenshot()` 각 1개, 총 13개 실제 실행: 12 PASS / 1 FAIL(07은 06과 동일 PNG로 차단). 전체 드라이버 exit 0은 개별 통과 근거로 사용하지 않았다.
- 실제 PNG: 01/03/23 표시 범위 PASS; 06/28 부분; 04/05/07/09/10/14/17/21 실패. 잘림, 지원하지 않는 실행 인자, 잘못된 자동 자막 진입 경로를 구분했다. 수정 후 영향 단계만 R8 재검증한다. 실제 STT·편집·물리 입력·28 전체 장면 증거와 배포용 도움말 교체는 완료하지 않았다.
- 근거: `ios/Reports/ALL015R481/tst-popup-return-r1/remaining-captures-r7/affected-stills-verdict.json` 및 단계별 xcresult/PNG.

### HLP927R001 · R8 화면/선택 동작 검증 (2026-10-15)

- 시뮬레이터 build-for-testing PASS. 정확 `HelpScreenshotCaptureUITests/testCaptureRequestedHelpScreenshot()` 10개 각 1회 실제 실행, 10 PASS/0 FAIL. 의미 검증은 04/06/09/10/14/26 6개 PASS, 17/21 부분, 05/07 실패로 분리했다.
- 26은 실제 iPad→MacBook→iPad 선택 trait 전환·복원까지 PASS(35.066초), 두 대상 글자 대비 개선을 PNG에서 확인했다. 10은 실제 Auto Caption 탭의 모델·Download·Start가 표시됐다(26.140초). 출력·다운로드·STT·설정 저장은 실행하지 않았다.
- 05는 강제 겹침 경고가 개요 설명과 맞지 않았고, 07은 오디오 없는 입력에서 파형이 없어 정밀 플레이헤드 표시가 검증되지 않았다. 21은 두 번째 클립이 화면 밖이다. 해당 원인만 R9에서 보정한다. 17 전체 단축키와 실제 물리 키보드는 미완료로 유지한다.
- 근거: `ios/Reports/ALL015R481/help-build-r8.xcresult`, `tst-popup-return-r1/remaining-captures-r8/verdict.json`, 각 단계 PNG/xcresult, 동결14경로 해시. 도움말 배포 자산은 교체하지 않았다.

### HLP927R001 · R9 경쟁 원인 분리와 미완료 분류 (2026-10-15)

- R9 build-for-testing PASS. 정확 Help screenshot selector 각 1회: 05/07 실행 PASS, 21/28 실행 FAIL. 05 PNG는 정상 자막/빈 구간이고 겹침 경고가 사라져 표시 의미 PASS.
- R8의 07 입력 가설을 정정한다. 합성 440Hz 오디오를 추가하자 파형은 표시됐지만 정밀 탐색 상태는 구분되지 않았다. `PlayheadVisualColor.swift:4`가 상태를 무시하고 resting accent를 반환하므로 강제 moving 색상만으로 동작을 입증할 수 없다. 기존 제품 색상 정책은 변경하지 않았으며 실제 제스처를 남긴다. 17도 편집 키 탐색 표면과 전체 단축키를 구분한다. 두 단계는 즉시 캡처 가능 목록에서 제외하고 부분 상태로 명시한다.
- 21/28의 F0→F0 실패는 1×1.5pt 진단 AX 요소를 `firstMatch`로 선택했기 때문이다. 실제 캔버스는 같은 ID의 1376×35pt 요소다. 테스트가 화면 크기의 실제 표면을 선택하도록 수정하고 R10 두 단계만 재실행한다. 제품 탐색 결함으로 판정하지 않는다.
- 근거: `ios/Reports/ALL015R481/tst-popup-return-r1/remaining-captures-r9/verdict.json`, 단계별 xcresult, `attachments21/660E1C05-10F7-4564-B49C-BB0BC18DA216.txt`, 합성 입력 해시 manifest.

### ALL015R481 · 검증 동결과 승인된 main 전달 범위 (2026-10-15)

- R23 정확 Swift Testing selector 2개(`tutorialReachabilityStatusesAreStable()`, `reachableTutorialActionsUseProductUIPaths()`) 실제 실행 2 PASS/0 FAIL/0 missing. Swift/Python 28개 crop·진행 가능 분류 일치; 즉시 캡처 16개이며 07/17은 미완료로 남긴다.
- R10 UI build-for-testing PASS. 정확 `HelpScreenshotCaptureUITests/testCaptureRequestedHelpScreenshot()` 21/28 각 1회, 총2 PASS/0 FAIL/0 missing. 21 실제 전체 캔버스 탐색 F0→120, 28 F120→121을 확인했다. PNG에서 클립 양쪽·경계·자막이 표시됐다(22.810초/25.198초). 컷 생성·저장·출력이나 실기기 동작 통과를 뜻하지 않는다.
- 새 Xcode 실행 없이 재사용한 근거: R22 최근 프로젝트32/32, R19 VAD4selector/10case, R21 대기열 단위10개, R4 실제 세로/가로 회전·접기 UI1개. 해당 소유자/검사 소스 해시가 최종 소스와 같음을 확인했다. R8 출력 대상 iPad→MacBook→iPad 선택/복원과 대비, R9 정상 개요 표시도 재사용했다.
- 승인된 변경은 소스/검사14경로 및 temp.md/test.md, 총16경로다. 원본142개 분류는 완료2·대체1·부분93·미증명21·환경25를 유지하며 새로 전체 수용 기준이 닫힌 항목은 없다. 나머지 조건을 삭제하지 않았다.
- 현재 소스 버전00.03.32(336)를 유지한다. 새 실기기 후보337은 아직 만들지 않았고, 이번 소스를 물리 설치/실행하거나 TestFlight 업로드하지 않았다. iPad334 표시 관측과 새 소스 시뮬레이터 검증은 별도다. RCV015D491 과거 자동 학습 자료 복구 불명확성 때문에 프로비저닝·설치·출력·배포 보류를 유지한다.
- 근거: `ios/Reports/ALL015R481/focused-r23-verdict.json`, `help-final-registry-mirror.json`, `help-build-r10-source-freeze.json`, `tst-popup-return-r1/remaining-captures-r10/verdict.json`. Git 전달 결과는 `main-source-push-r23.json`에서 별도 기록한다.

### ALL015R481 / RCV015D491 · 후보 진행 승인 (2026-10-15)

- 사용자가 현재 복구 상태를 수용하고 iPad 검증·다음 후보 배포를 계속하라는 질문에 “ㄱㄱ”로 승인했다. 기존 main 커밋·푸시와 TestFlight Internal 전달 범위의 실행을 재개한다. 역사적 자동 학습 자료의 복원 완료를 주장하지 않는다.
- 소스 기준 009a007cc2654a0d18797783e768d882088ab282, clean main/upstream 일치. 기존 집중 검사 근거를 재사용하고 버전 00.03.33 (337)을 새 실기기 후보로 준비한다. 빌드·설치·동작·배포는 각 후속 결과로 판정한다.

### ALL015R481 / DEV015F494 · 337 빌드·설치·Internal 전달 (2026-10-15)

- 후보 소스 e936b885f7eb0d79ad0217b9891de69c7662fc4c, 00.03.33(337). clean main에서 버전/문서 검사 후 main 커밋·푸시 및 원격SHA 일치 확인. checkpoint 정확 `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 실제1개 PASS. 이전 동결 소스 집중 검사 결과는 해시 일치로 재사용했다.
- 소스/빌드: canonical 공용 잠금으로 device Debug 및 Release archive PASS, strict/deep 서명 검증 PASS. archive 947.931초, 디스크 guard 중단 없음. exported IPA 139,886,149B, SHA256 7214f72f7af83a1bdd618f47a12b65ee10cbc4fa5df23f71e851a626261b46e5; version/fullSHA 일치. 런타임 성능 수치가 아니다.
- 보존/설치: 기존18,288개 보존 파일 해시 재검사 불일치0. 현재 변경730개/150,147,946B overlay 보관 후 iPad in-place 설치·실행 성공. app_launched 2026-10-15T03:15:53.131Z와 복원 후03:31:21.322Z에서337/fullSHA 일치. Device Hub 세로3행과0074 미리보기를 관측했으나 최근 열기·VAD토글·자동저장·회전/반복접기 전체를 통과 처리하지 않았다.
- 배포: 업로드 exit0, delivery/buildID 1bffc866-2954-44a9-a207-f43bc3f2d6d4. App Store Connect processing VALID, 00.03.33, READY_FOR_BETA_TESTING. 기존 Internal 그룹에 자동 연결되고 테스터1명 확인(03:35:56Z). 공개 심사는 제출하지 않았다. TestFlight 클라이언트337 실제 다운로드/배포본 실행은 별도 미완료다.
- 원격 입력: 사용자에게 창이 앞에 있다는 확인을 받고 재연결하자 Taption 아이콘 실행은 전달됐으나 다음 좌표 입력에서 Computer Use -10005 noWindowsAvailable 재발. AX/화면 조회와 실제 입력을 구분하고 추가 동작을 통과로 기록하지 않았다. TestFlight 업데이트/열기를 사용자에게 요청하고 실행 로그 검증을 남겼다.
- 근거: ios/Reports/ALL015R481/{candidate337-commit.json,checkpoint337-verdict.json,device337-build-provenance.json,ipad337-readback-proof.json,pre337/preservation-verdict.md,release337/ipa-verdict.json,release337/asc-build337.json,release337/asc-group337.json,ipad337-ui-input-limitation.json}.

### QUE015I495 · 337 큐 보관 전환과 정확 파일 복원 (2026-10-15)

- Device Hub 검증 중0074가 items[0]에서 archivedItems[0]으로 이동한 것을 확인했다. 총21개 유지, target payload/북마크 동일, 다른20개 ID/순서 동일. collection21자식은 삭제되지 않았고 allItems=items+archivedItems 계약 때문에0074 순서가 마지막으로 이동했다. 입력 원인은 미확정이다.
- 정상 종료→stopped readback/감사본 일치→queue 정확 파일 복원→byte readback→embedded queue와 child순서를 동기화한 collection 정확 파일 복원→byte readback→재실행으로 처리했다. 디렉터리 삭제 옵션은 사용하지 않았다. 원본 프로젝트/외부 영상 파일을 수정하지 않았다.
- 복원 큐21 active/0 archived, collection21 children. 21 payload·북마크·child기록·projectRelativePath 보존, 설치 전 전체 JSON 의미 일치. queue SHA256 2b3303397d3f86d315060665269c84ca6679be5330685cdf89acab1bd3af7821, collection SHA256 1e9201ab411f077208029b70aa2bdcae1606f579979bb62c7d1c18af439fa4e9. Device Hub 재실행21/21·0074 실제 미리보기 F0/47 확인. 외부 LumaFusion 원본의 독립 전체 재읽기는 하지 않았다.
- 근거: ios/Reports/ALL015R481/ipad337-queue-input-audit/{queue-input-audit.md,minimal-restore-diff.json,restore-verdict.json,restored-queue-readback.json,restored-collection-readback.json}. 원본142개 분류는 완료2·대체1·부분93·미증명21·환경25를 유지하며 미완료 항목을 제거하지 않았다.

### DEV015F494 · iPad TestFlight337 사용자 설치·실행 확인 (2026-10-15)

- 대표님이 TestFlight 설치를 직접 수행하고 설치 완료를 알렸다. Device Hub에서 다운로드 진행 화면의00.03.33(337), 설치 후 Taption 도움말의 세부 버전 화면과 TestFlight 복귀 표시를 관측했다. 설치 수행자를 에이전트로 기록하지 않는다.
- 설치 후 수집한 `app_launched` timestamp2026-10-15T04:09:04.792Z, sessionEEFA8CAA-39C8-4C59-BDCA-92CF7D091557: version00.03.33/build337/fullSHA e936b885f7eb0d79ad0217b9891de69c7662fc4c 일치 PASS. 이전 개발 설치 로그와 구분했다.
- iPad TestFlight 다운로드·설치·실행·버전/SHA 게이트만 완료했다. VAD/최근 프로젝트/자동저장/전체 큐 출력/청취 등 나머지 기준은 유지한다. iPhone337 검증도 미완료다. 근거 `ios/Reports/ALL015R481/ipad337-testflight/readback-verdict.json` 및 같은 폴더의 raw log.
