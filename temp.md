# 남은 작업

## ALL015R481 · 기존 142개 미완료 항목 전체 실행 및 Internal 후보 전달

- 요청/원인: 대표님이 142개 항목과 test.md의 남은 조건을 모두 대조하고 구현·검증·main 커밋/푸시·iPad/iPhone·TestFlight Internal 설치까지 실행하는 계획을 승인했다. 기존 통과 근거와 오래된 미설치 기록이 섞여 있다.
- 해결/범위: 최초 142개 항목에 직접 연결된 기존 소유자만 수정한다. 큐 전체 파일별 출력·영상 3종 다중 선택·SRT 기본 저장을 유지하고, FilmCraft FCK05–08 제한 실험/감사만 포함한다. 원본·프로젝트·큐·설정은 해시로 보존하고 독립 사본으로 시험한다. 정확 변경 경로는 `ios/Reports/ALL015R481/scope.json`에 추가하기 전에 알린다. OTIO/Mac 신기능·기본 컷 엔진 교체·공개 심사 제출은 제외한다.
- 검증 기준: 항목별 수정/검증/대체/환경 부족을 실제 근거와 연결한다. 재현된 데이터 손상·저장/복구 실패·크래시는 배포 전 해결한다. 정확 selector 실행·원본 보존·Device Hub 동작·독립 출력 분석·같은 조건의 성능을 각각 판정한다. 외부 키보드·실제 SD·직접 청취/손가락/트랙패드는 미완료로 유지한다. 소스 동결 후 새 후보의 clean main/SHA·설치·푸시·archive/서명·업로드/처리·Internal 가시성·TestFlight 클라이언트 다운로드/실행을 따로 입증한다.
- 시작 기준선: main `299ef1cf17d4966cfab110ea4f306915ca962a2a`, 00.03.26 (330), 작업트리/index clean, upstream/main보다 4개 커밋 앞섬. 기존 330 실기기/보존 근거는 `ios/Reports/DEV014R480/`. 이번 결과는 `ios/Reports/ALL015R481/`와 test.md에 기록한다.

## DEV015F494 · 사용 가능 기기 변경에 따른 검증 계속

- 요청/원인: 대표님이 처음에는 출근 후 iPhone 11만 가능하다고 했으나, 이어 iPad를 두고 가니 해당 기기로 검증하라고 확정했다. 시뮬레이터 대체 승인도 유지한다.
- 해결/범위: iPad를 Device Hub 실기기 검증의 우선 기기로 복귀한다. 현재 iPad Pro 12.9 6세대/iPadOS 27.0.1의 실시간 화면 연결과 충전 상태를 확인했다. 기존 보존 자료를 유지하고 테스트 사본으로 진행한다. iPhone 18 입력은 중단하며 iPhone 11 화면 공유는 카메라/마이크 사용으로 차단된 상태다.
- 현재337: main e936b885f7eb0d79ad0217b9891de69c7662fc4c 푸시/빌드/서명/iPad 설치·실행 fullSHA 확인, TestFlight VALID/Internal 그룹·테스터1명 가시성 확인. 세로 큐3행과 기존21개 복원 화면을 관측했다. 대표님이 TestFlight337을 직접 설치하고 열었으며 Device Hub 버전 화면과04:09:04Z 실행 로그 fullSHA 일치를 확인했다. 추가 실제 동작 검증은 미완료다.
- 검증 기준: 기기 식별/자료 보존·소스/빌드·설치/버전/SHA·화면 동작·시뮬레이터 결과를 구분한다. iPad 연결 성공을 새 후보 설치나 동작 통과로 확대하지 않는다. 같은 조건의 iPad333/334 성능 비교를 유지하고 iPhone 전용 조건은 별도로 남긴다.

## QUE015I495 · 실기기 원격 입력 중 큐 항목 보관 전환 감사

- 원인/현상: 337 Device Hub 조작 중 큐가21→20개로 표시됐다. 0074 기록은 삭제되지 않고 archivedItems로 이동했으며 다른20개 기록·북마크·그룹21자식은 동일했다. 전환을 일으킨 입력은 아직 확정하지 않았다.
- 해결: 앱 정상 종료 후 현재 파일을 다시 읽어 감사본과 일치 확인했다. queue.json 및 collection.json의 embedded queue/child 순서만 정확한 파일 대상으로 복원하고 기기 readback 바이트 해시와 설치 전 의미 일치를 확인했다. 재실행 화면은21/21·0074 실제 미리보기로 복원됐다. 원본 영상/프로젝트 파일은 삭제하지 않았다.
- 남은 검증: 현재 원격 제어가 간헐적으로 noWindowsAvailable로 실패한다. 사용자 자료가 아닌 독립 큐에서 입력·보관 이벤트와 전후 항목 순서를 대조해 원인을 구분한다. 복원 성공을 전체 큐 동작 통과로 집계하지 않는다. 근거 ios/Reports/ALL015R481/ipad337-queue-input-audit/.

## PRJ015R493 · 최근 프로젝트의 이전 앱 컨테이너 경로 잔류

- 원인/현상: 복구 후335 로그에서 홈 최근 IMG_1348 항목들이 이전5AF7/CEF77 컨테이너의 Documents/project 경로를 참조해 recent_project_unavailable로 제거됐다. 현재08E2 컨테이너의 원래 프로젝트 파일127개는 복원 해시가 일치하고 프로젝트 브라우저의 직접 열기는 앞서 성공했다. 최근 URL 해석과 실제 파일 소실을 구분한다.
- 해결/조사 소유자: RecentProjectStore.swift 및 ContentViewModel+RecentProjectOpen.swift의 기존 managed URL/북마크 해석, RecentProjectStoreTests와 실제 열기 집중 검사만 우선 확인한다. 내부 프로젝트의 현재 경로 검증과 외부 보안 범위 URL을 구분하며 같은 파일명만으로 다른 프로젝트를 대체하지 않는다. 정확 수정 경로는 진단 후 scope에 등록한다. 수정 경로를 scope에 등록했으며 resolver 동작 변경 전 회귀 재현 검사를 준비했다. Help는 동결된 빌드 산출물로 시뮬레이터 검사를 진행한다.
- 검증 기준: 이전 컨테이너 안의 동일 관리 상대경로를 현재 원본으로 안전하게 연결하고 실제 열기 성공·최근 식별/그룹 의미·기존 자료를 보존한다. 외부/없는 경로·경로 이탈·다른 파일은 잘못 치환하지 않는다. 이전 실패 재현→집중 검사→실기기 홈 최근 재열기를 각각 확인한다. 대표님은 직접 조작하지 않았다고 확인했다. 해당 로그의 나머지 입력 주체는 확인되지 않아 통제된 UI PASS로 집계하지 않는다.
- 수정 전 R20: 요청16개 실제 실행,9PASS/7FAIL/15issues, selector누락0·동결소스 변경0. 북마크 디코드 실패 fallback과 관리 경로/메타데이터/삭제 연결 실패를 확인해 PhaseB 최소 복구를 적용했다. 후속R21에서 외부 북마크 재기록·일반 alias 회귀를 추가 재현하고 최소 보완했다. R22 전체Recent32개 실제 실행PASS·누락0·동결소스 변경0. 실기기 최근 열기·삭제는 아직 미완료다.

## VAD015S492 · 직접 원본 재생 프로젝트의 이전 VAD 완료 상태 잔류

- 원인: FCPXML 열기는 저장 범위와 provenance를 교체하지만 직접 원본 재생 경로는 파형 피크만 재로딩한다. 이전 프로젝트의 VAD `.loaded`/`.empty` 상태가 남으면 저장 결과가 없는 새 프로젝트에서 표시용 분석 시작을 거부할 수 있다.
- 해결/허용 경로: `ios/Taption/UI/Release/ContentViewModel+FCPXMLProjectApply.swift`에서 새 프로젝트 범위와 분석 상태를 함께 복원한다. `ios/TaptionTests/UI/ContentViewModelTests+FCPXMLOpen.swift`에서 실제 파일 저장·직접 재생 재열기를 검사한다. 다른 미디어 경로나 저장 형식은 바꾸지 않는다.
- 검증 기준: 이전 loaded/empty 각각에서 새 프로젝트의 결과 없음·저장된 빈 결과·저장된 발화 범위를 구분하며, 직접 재생 준비 완료 후에도 새 상태가 유지된다. 결과가 없을 때만 VAD 표시 분석 시작 정책이 허용되고 저장된 결과는 재분석하지 않는다. 실기기 확인은 RCV015D491 복구 상태에 대한 사용자 수용 후 별도 진행한다.
- 소스 검증 완료: 수정 전 R18의 정확 selector 6개 조합 모두 실패(8 issues)를 재현했다. 최소 상태 복원 후 R19 동일6개 및 composition2개·Help registry2개, 총4selector/10case PASS·실패/누락/스킵0. 소스7개 해시 변화0. 실기기 프로젝트 전환·표시 토글은 미완료로 유지한다. 근거 `ios/Reports/ALL015R481/focused-r19-verdict.json`.

## PRJ015C490 · 그룹 자식 자동 저장의 자기 취소

- 원인: 335 iPhone의 검증용 그룹 자식2에서 편집 모드 종료 자동 저장이2회 native파일 기록후 CancellationError로 실패했다. 저장 기준선 초기화가 실행 중인 subtitleAutosaveTask 자체를 취소해 뒤따르는 그룹 영수증 proof의 취소 검사에서 멈췄다. 수동 저장은 다른 task여서 성공했다.
- 해결/허용 경로: ContentViewModel+SubtitleEdit.swift의 resetSubtitleSaveBaseline에서 instantAutosaveCoalescing.isInFlight 동안 scheduler 재호출만 생략. ContentViewModelTests+SaveExport.swift에 실제 편집모드 종료→native write→receipt→queue/collection 게시 두 번의 집중 회귀를 추가. 일반 취소·파일 해시·작업 직렬화는 유지한다.
- 검증: 첫/두번째 자동저장 완료 saved=true, receipt proof와실제프로젝트일치, queue/collection 동일 editGeneration, pendingPublication=false, 실제 task 미취소. 새후보 실기기에서 동일편집과 cold reopen으로 확인. 근거 ios/Reports/ALL015R481/group335-physical/autosave-repeat-1/reproduction.md.

## VAD015P489 · 프로젝트 열기 뒤 저장된 VAD 구간 소실

- 원인: 334 iPad의 이번 i7 검증용 0092 revision에는 발화 구간24개와 완료 provenance가 저장됐지만, 프로젝트 열기 후 비동기 composition 파형 갱신이 복원된 구간을 비웠다. 기존 provenance로 재분석도 생략돼 표시를 켜도 밴드가 나타나지 않았다.
- 해결/허용 경로: ContentViewModel+FCPXMLProjectApply.swift에서 프로젝트 VAD를 명시 복원/비우고, ContentViewModel+NLEMulticlip.swift의 프로젝트 열기 파형 재구성에 보존 의도를 전달한다. ContentViewModelTests+FCPXMLOpen.swift에서 비동기 완료와 무자료 후속 프로젝트를 검사한다.
- 검증: 저장된 범위가 player/waveform 완료 후에도 일치하며 이전 프로젝트 범위가 넘어오지 않음. 새 후보 실기기에서 동일 프로젝트24구간과 표시 토글을 확인. 근거 ios/Reports/ALL015R481/ipad334-vad-checkpoint/ 및 ipad334-vad-display-audit.md.

## PRJ015A488 · 대기열 완료 미리보기의 홈 종료 시 불필요한 개별 프로젝트 생성

- 원인: 335 iPhone 독립 무오디오2개 큐의 두 번째 파일을 편집하지 않고 Home으로 나가도 개별 프로젝트가 생성됐다. livePreview는 현재 파일로 바뀌지만 adapter.previewSource는 최초파일에 남아 자동저장 제외 판정이 어긋났다. 같은 세션 exit_request_routed→exit_session→home_exit_project_auto_created 로그로 확인했다.
- 해결/허용 경로: BatchCaptionQueueProcessingAdapter.swift의 현재 실행 미리보기 source 식별 동기화, BatchCaptionQueueProcessingTests.swift의 실제 연속파일/편집/취소 회귀 검사. 새 상태 소유자·저장 형식은 추가하지 않는다.
- 검증: 두 파일 처리 후 편집하지 않은 preview의 자동 저장이 개별 파일/최근 항목을 만들지 않음. 실제 편집·명시 저장은 보존, 취소/교체된 미리보기는 식별 정보를 덮어쓰지 않음. 새 후보 실기기에서 동일경로 재검증. 근거 ios/Reports/ALL015R481/group335-physical/save-events.json.

## PRJ015G487 · 자동 생성 대기열 그룹의 같은 세션 목록 등록 누락

- 원인: 334 iPhone에서 독립 무오디오2개 큐가0.98초에 완료되고 collection.json/2children/SRT가 저장됐지만 Home에 새그룹이 보이지 않았다. 자동 managed collection 생성 뒤 store.save 경로는 최근/프로젝트 catalog의 publishCollectionProjects callback을 호출하지 않는다. 명시 열기·복원 경로와 구분한다.
- 해결: BatchCaptionQueueCoordinator의 저장 완료 뒤 현재 실행 소유권을 확인하고 기존 catalog 등록 경로를 호출한다. 취소·교체된 큐의 늦은 결과는 게시하지 않으며 기존 최근 항목·원본·출력 의미를 보존한다.
- 검증: 정확 집중 selector에서 자동 생성 그룹이 첫 실행 같은 세션에 등록되고 저장 실패/취소 후 잘못 등록되지 않음. 새 후보 iPhone에서 독립 새그룹 생성→Home/프로젝트 목록→재열기→삭제 취소→삭제→재시작 후 부재와 원본 해시 보존을 각각 확인한다. 근거 ios/Reports/ALL015R481/group334-physical/.

## TST015B483 · 테스트 앱 편집기 팝업 구성 중 충돌

- 원인/재현: 331 테스트 앱의 metadata/stack guard 실패에 이어332 수동editor 진입과334 도움말01/03 진입이 popupOverlays→TimelineInteractionReader 경로에서SIGSEGV로실패했다. UUID일치 바이너리에서 팝업Group의동적반환버퍼와copy/retain경로를확인했다. 큰반환타입/값복사가경쟁원인이며 AttributeGraph반복만으로cycle을확정하지않는다.
- 해결/허용 경로: 기존 `ios/Taption/ContentView.swift`의 테스트 NavigationStack 경계 실험은332에서도실패했다. 후속최소실험은 `ios/Taption/UI/Release/EditorCanvasView+Popups.swift`의 popupOverlays 반환만AnyView로제한한다. 내부Group·자식순서·동작·interaction reader의동기갱신은유지한다.
- 검증: 334 수정전 도움말정확selector4회각1실행0통과1실패,캡처0개다. 반환경계변경후동일Step03진입과팝업/편집상태를검증하고성공할때만다른도움말/실기기Beta계획으로확대한다. 컴파일/설치나0개실행은통과가아니다. 근거 `ios/Reports/ALL015R481/help-independent334/validation.md`, `postinstall332/beta-nle/manual-files-import-20261014T1949Z/TST015B483-beta332-stack-diagnosis.md`.

## STT014R479 · STT2 전체 비교와 빈 구간 인식의 모델 재준비 감소

- 요청/원인: STT2 전체 비교와 빈 구간 재인식 비용 최적화 승인. 현재 STT1→STT2 전체→빈 구간 STT1→후보 확인 STT2 순서가 모델 캐시를 두 번 더 해제·준비한다. 기존 iCloud 근거는 QUE014A475이며 실제 감소량은 별도 검증한다.
- 해결/허용 경로: WhisperRecognitionEmptyGapRecovery.swift의 유한한 후보 준비/확인, ContentViewModel+WhisperEmptyGapRecovery.swift·+WhisperRecognitionExecution.swift의 전체 비교 순서/캐시 수명/계측, EmptyGapRecoveryRunnerTests, CODEMAP/FEATURE_BOUNDARIES·temp/test·ios/Reports/STT014R479/. 정확 allowlist와 기존 dirty 해시는 scope.json. 선택형 STT2·전체 비교 입력/설정·원본·프로젝트·기존 규칙 변경을 보존한다.
- 검증 기준: 전체 비교에서 STT1 빈 구간 후보를 같은 모델 수명 안에서 준비하고 STT2 전체 비교 후 독립 확인한다. 두 모델 동시 상주 금지, 자막/word/provenance·한 번의 최종 게시·보호 편집·취소/실패·resource gate 유지. 집중 검사에서 순서/모델 준비 횟수와 결과 보존 및 부정 대조를 확인한다. 실제 iPad 동일 입력/설정 전후 시간·품질은 Device Hub와 세션 로그로 구분 검증한다.

- 구현/집중 검사 완료: 전체 비교 모델 수명 재사용 및 단계별 계측. 정확32/32 PASS·누락/실패/스킵0. `ios/Reports/STT014R479/result.md`.
- 실기기 일부 완료: DEV014R480에서 main 후보 `1c69eac68e4dbc3251d0e805a7738fb58744c4b6`/330 직접 설치·전체 SHA 확인. Device Hub 같은 0092/설정의 반복 실행 전체 21.708·22.435초(329 22.610초), gap 4.628·4.656초(329 6.007초). prepared reuse·STT2 캐시 유지/독립 확인/해제와 원래 STT1 12행 유지, 자동자막 단계 중지·늦은 출력 차단을 관측했다. 큐/원래 native 39파일 동일·STT2 OFF 복원. `ios/Reports/DEV014R480/result.md`.
- 남은 기준: 전후 표본 확대/실제 양성 gap 추가의 품질·청취, STT2/확인 단계 중 취소, 연속 peak memory/장시간 발열. 첫330 전체392.668초 중 STT1 사전 준비 대기197.422초 후 cancelled/fallback, STT2 준비175.348초로 최초 모델 준비 지연은 해결되지 않았다. 초기 준비 세부 원인과 STT2 진행 중100%표시는 후속 미완료다. 반복 수치의 관측 차이를 보편적 개선율로 확대하지 않는다.

## QUE014R476 · 영상 출력 전 기존 자막 사용·새 생성 선택

- 요청/원인: 자막 영상·자막+컷 영상 출력에서 기존 자막이 자동 재사용돼 새 생성 여부를 고를 수 없다. 대기열과 기존 자막을 연 편집기의 해당 출력 전에 공통 확인창을 제공한다.
- 해결/허용 경로: 대기열 RunCoordinator/Coordinator/PanelView·Store 및 새 재생성 입력 정책, 공통 자막 선택 메뉴·새 편집기 출력 선택 coordinator/모델 브리지·ContentView 연결, BatchCaptionQueueStrings와 import_export/help 지역화 원본·생성물, 해당 집중 검사·대기열 UI 검사, CODEMAP/FEATURE_BOUNDARIES·temp/test·`ios/Reports/QUE014R476/`. 정확 경로는 scope.json. 기존 오디오/영상 최적화와 원본·프로젝트를 보존한다.
- 검증 기준: 기존 자막이 있을 때 두 영상 종류에만 확인하고 재사용은 인식 없이 저장, 새 생성은 현재 설정의 자막 생성을 한 번 완료한 후 선택 출력으로 진행한다. 대기열의 자막 없는 항목은 정상 생성하며 편집된 컷과 이전 사본을 보존한다. 취소·실패·문서/큐 교체·늦은 콜백은 잘못된 출력/변경을 차단한다. 공통 팝업·영/한 문구와 집중 검사/앱 빌드/가능한 UI 동작을 확인하고 실기기/배포는 구분한다.

- 소스/시뮬레이터 완료: 고유 정확 selector 19개 최신 PASS·실패/스킵/누락 0. 연속 선택 결함을 수정했고 큐 팝업/목적지 취소 UI 2개와 edited trim 인식 입력을 확인했다. `ios/Reports/QUE014R476/result.md` 및 test.md에 실패/수정 근거를 보존했다.
- 실기기 확인: DEV014R477의 329/`2b9eaa4f441c7b7307ae387351f9e540970a5986`에서 실제 20개 큐의 선택창·취소·기존/새 선택 후 SRT 목적지 진입을 확인했다. 독립 프로젝트 사본의 기존 자막 재사용→투명 영상 저장, 실제 Whisper 새 생성→합성 영상/투명 영상 저장도 완료했다. 원래 큐와 프로젝트 39개 파일은 바이트 동일, 단일 클립의 0~2573 소스/타임라인 프레임 경계 유지. `test.md`·`ios/Reports/DEV014R477/device-verdict.json`.
- 남은 기준: 완료/미완료 혼합 큐 전체의 실제 재생성·복수 영상 종류 저장, 폴더 목적지 전달, 실기기에서 편집한 trim/cut 조합의 재생성·출력. 이번 단일 사본/앨범 검증으로 해당 조건을 닫지 않는다.

## QUE014A475 · 최신 iCloud 자막 생성 지연 원인 및 개선 검증

- 요청/원인: 새 iCloud 실기기 로그로 느린 구간을 특정하고 앞선 오디오·자막 영상 최적화가 해당 구간을 개선하는지 확인한다. 배포본과 미설치 소스의 성능을 혼동하지 않는다.
- 해결/허용 경로: `temp.md`, `test.md`, `ios/Reports/QUE014A475/`. 최신 로그의 세션·빌드·입력·설정·단계 시간을 대조하고 필요한 코드 소유자와 기존 QUE014A472/QEP014A474 근거만 읽는다. 기존 소스 변경·사용자 프로젝트·원본은 보존한다.
- 검증 기준: 관측된 병목과 추정을 분리하고 같은 입력/설정/기기 비교 여부를 명시한다. 수정한 코드와 측정 구간의 연결을 확인하고 실제 iPad 개선은 새 후보 실행 증거가 있을 때만 확정한다. 부족한 단계 계측/실기기 검증은 미완료로 남긴다.
- 진단/기존 검증 감사 완료: 20:24 iCloud/328의 마지막 3개 인식에서 STT2 전체 비교+빈 구간 복구가 자동 자막 단계의 47.4~59.4%다. 626.9초 파일은 큐 332.9초 중 오디오 준비 10.3초, STT1 152.8초, STT2 71.4초, 빈 구간 76.4초. SRT 20개 저장 3.261초는 영상 인코딩이 아니다. 기존 수정 소스와 검증 해시 일치, 해당 구성요소의 감소 근거는 유효하지만 주된 인식 후처리 횟수는 줄이지 않는다. `ios/Reports/QUE014A475/result.md`.
- 추가 실기기 근거: DEV014R477의 329에서 0092 사본 새 생성은 첫 실행 95.066초(Whisper 모델 준비 86.067초), 같은 세션 재실행 9.208초(준비 대기 0.000230초)였다. 오디오 준비 0.851/0.794초, 변환 중 측정 재사용 true. 두 실행 모두 STT2 OFF·빈 구간 복구 user_disabled이므로 앞선 328 큐 로그와 설정/실행 경로가 다르다.
- 남은 기준: 동일 입력/설정/빌드 모드의 전후 전체 개선율과 STT2/빈 구간 후처리 비용 감소는 미확정. 모델 준비의 첫 실행 비용을 오디오 변환 또는 코드 개선율로 계산하지 않는다. QUE014A472/QEP014A474의 남은 실기기 품질 조건을 유지한다.

## QEP014A474 · 자막 영상 인코딩·복사·대기열 준비 비용 개선

- 요청/원인: QEP014A473의 개선 1·2·3 전체 승인. 투명 영상은 프레임별 인코딩을 기다리고 중간 CGImage를 전체 픽셀 버퍼로 복사한다. 큐 출력 종류마다 준비 사본을 다시 만들고 개별 출력도 모든 파일을 먼저 준비한다.
- 해결/허용 경로: `Core/Release/Export/SubtitleVideoExportRenderer.swift`, `Packages/TaptionVideoOutputKit`의 새 제한된 샘플 파이프라인·`VideoOutputPolicy.swift`와 집중 검사, `Features/BatchCaptionQueue`의 새 실행별 출력 준비 세션·`BatchCaptionQueueRunCoordinator.swift`·`BatchCaptionQueueProcessingAdapter.swift`·`CollectionQueueOutputCoordinator.swift`, `ContentView.swift`의 출력 연결 및 관련 집중 검사, CODEMAP/FEATURE_BOUNDARIES·temp/test·`ios/Reports/QEP014A474/`. 정확 경로는 scope.json에 기록한다. 기존 오디오 변경·사용자 프로젝트·원본을 보존한다.
- 수용 기준: 희소 프레임 순서/종료 시각·alpha/색/글꼴 픽셀, 취소/실패/메모리·열 제한을 유지한다. 큐 준비 재사용은 실행/프로젝트·원본 동일성에 한하고 변경·취소 시 무효화한다. 개별 출력은 현재 파일부터 준비/저장을 진행한다. 집중 검사와 앱 컴파일, 가능한 동일 입력 비용 비교를 남기고 실제 iPad 성능/품질 및 설치·배포는 구분한다.
- 소스/집중 검증 완료: 세 범위 구현, 패키지 5/5·고유 앱 selector 17개 최신 PASS. Mac 하드웨어 HEVC-alpha의 작은 4K fixture 중앙값 8.41% 감소·decoded 해시/PTS/길이/alpha 동일, 시뮬레이터 그리기 구간 95.13% 감소·픽셀 동일. 원본 stat 캐시 오류는 발견 후 수정·재검증했다. `test.md`·`ios/Reports/QEP014A474/result.md`.
- 실기기 일부 완료: DEV014R477의 329에서 42.926초·4K 사용자 영상 사본의 투명 자막 렌더 1.064초/앨범 저장, 새 자막 생성 후 합성 영상 요청→최종 파일 확정 47.065초/앨범 저장. 합성 출력 파일 SHA/크기 readback·2573프레임 전체 decode·60000/1001 기준 PTS·5.5초 자막 프레임을 확인했다. 이 수치는 같은 후보의 실측이며 전후 개선율이 아니다.
- 남은 기준: 같은 조건의 전체 출력 전후 비교, peak memory/장시간 발열·아바타/투명도·청취/싱크·폴더 전달·복수 종류 큐 준비 재사용의 실기기 완주. main 커밋/329 직접 설치는 완료, 푸시·TestFlight 배포 없음.

## QUE014A472 · 인식용 오디오 중복 읽기 감소 및 준비 상태 분리

- 요청/원인: QUE014A471 진단 후 개선 승인. 전체 오디오 변환 뒤 재측정 읽기가 있고 준비 진행률이 없으며 병렬 모델/오디오의 마지막 시작 상태가 남을 수 있다.
- 해결/허용 경로: 오디오 추출기·준비 progress/metrics 값과 해당 검사, Whisper 준비 상태 조정자·실행/모델 브리지·대기열 상태 어댑터, 지역화 원본/생성물, CODEMAP/FEATURE_BOUNDARIES·temp/test·ios/Reports/QUE014A472/. 정확 경로는 scope.json에 고정한다. 기존 test.md 진단과 원본·설정·음성 처리 옵션을 보존한다.
- 검증 기준: 변환 중 측정값 재사용이 원본 PCM과 일치하고 조건 불일치 시 기존 측정으로 fallback. 출력 샘플/길이/형식과 보정 결과를 독립 기준으로 대조하며 취소/진행률/병렬 완료 순서를 검증한다. 같은 입력의 전후 처리 시간과 실제 읽기 감소를 기록하고 focused 검사·앱 컴파일을 수행한다. 실제 iPad 품질/성능·설치/배포는 별도다.


- 소스/집중 검증 완료: 오디오 7 tests(취소 2 parameter cases), 앱 정확 selector 11/11 PASS·실패/스킵/누락 0. PCM 전후 출력 동일, AAC 기존 반복 오차와 구분한 수치 검증 PASS. Mac 627초 입력 중앙값 PCM 28.86%·AAC 1.86% 감소. `test.md`·`ios/Reports/QUE014A472/result.md`.
- 실기기 일부 완료: DEV014R477의 329에서 42.926초 입력 두 실행 모두 reused_decoded_measurements=true, 별도 measurement_sec=0, 오디오 준비 0.851/0.794초다. 첫 모델 준비 86.067초와 구분했고 자막이 실시간으로 채워져 출력으로 이어지는 화면을 관측했다. main 커밋/329 직접 설치 완료.
- 남은 기준: 같은 조건의 전후 초기 준비/전체 시간, 대기열 준비 단계/%·취소 실기기 관측, 청취/인식 품질·장시간 발열. 첫/재실행 로그의 nominal/normal은 지속 부하·peak 측정이 아니다. 푸시·TestFlight 배포 없음.

## PRJ014Y466 · 그룹 프로젝트 삭제 실패와 생성 과정 추적 로그

- 요청/원인: 최신 iCloud 로그를 확인하고 그룹 프로젝트 삭제 실패를 수정하며 그룹 프로젝트·자막 대기열 생성 흐름을 추적 가능하게 한다. 2026-10-14 15:17:25 KST의 327/c65d661a7 로그에는 삭제 이벤트가 없고 popup_menu_anchor_unavailable 4건이 있다. 공통 메뉴가 닫힘 바인딩을 먼저 변경해 삭제 대상이 실행 전에 비워지는 코드 경로도 확인했으며 재현으로 원인을 구분한다.
- 해결/허용 경로: `UI/Common/TaptionPopupMenu.swift`의 표시·선택 수명, `SharedEditorHomeViews.swift`의 삭제 확인/입력 기록, `UI/Release/ContentViewModel.swift`의 프로젝트 삭제 함수, `ios/Taption/ContentView.swift`의 삭제 콜백 ID 전달과 `ContentViewModelTests+Import.swift`의 해당 콜백 검사, `Features/BatchCaptionQueue/BatchCaptionQueueCoordinator.swift`의 가져오기·그룹 생성, `Core/Release/BatchCaptionQueue/BatchCaptionQueueStore.swift`와 `BatchCaptionCollectionStore.swift`의 생성·삭제 저장 경계, 필요 시 `Core/Common/Diagnostics/ProjectOperationTrace.swift`의 순수 로그 값, 해당 집중 Core/UI/UX 검사와 프로젝트 삭제 UI 검사, CODEMAP/FEATURE_BOUNDARIES·temp/test·`ios/Reports/PRJ014Y466/`만 범위로 둔다. 기존 원본·사용자 프로젝트·자막 시각·저장/삭제 보호 규칙은 유지한다.
- 수용 기준: 최신 로그의 실제 앱/세션/입력 증거를 보존하고 삭제 확인이 대상을 잃지 않는 회귀 검사와 표시/취소·연속 메뉴 전환 검사를 통과한다. 생성/삭제는 요청·단계·성공·거부·취소·실패를 작업 ID와 그룹/큐 ID로 연결하며 실패 도메인/코드/하위 오류와 소요 시간을 남긴다. 원본·내보낸 파일 보호와 늦은 완료 거부를 검증하고, 신규 실기기 설치·동작·배포 증거는 별도로 유지한다.
- 소스/시뮬레이터 완료: 그룹 확인창 전환 및 삭제 대상 보존을 수정했고 생성·삭제에 상관 ID/단계/오류 로그를 추가했다. 집중 23/23과 그룹 삭제/출력 폴더 UI 2/2 PASS, 해당 실패·스킵·누락 0. 실제 화면에서 닫기·취소·확정과 원본/SRT 파일 해시 보존을 확인했다. 근거: `test.md`·`ios/Reports/PRJ014Y466/result.md`.
- 남은 조건: 새 후보의 실제 iPad/iCloud 폴더 생성·삭제·새 로그 업로드. 별도 기존 MNU 대기열 완료 항목 삭제 UI는 확인창 진입 전 FAIL 1개로 유지한다. 현재 버전 327/HEAD는 그대로이며 커밋·푸시·설치·업로드는 하지 않았다.

통합 소스는 REL014C470에서 00.03.24 (328) TestFlight Internal로 전달했다. 아래 항목의 이전 미배포 기록은 각 작업 당시의 상태이며, 실제 기기 설치·동작과 남은 수용 기준은 계속 미완료다. 최신 배포 근거는 `test.md`의 REL014C470를 따른다.

## VAD014V463 · VAD 표시를 켜도 파형에 나타나지 않음

- 요청/원인: 표시 설정에서 VAD를 켜도 기본 파형의 보존 화면이 갱신되지 않는다. `WaveformPanelRenderIdentity`에 표시할 음성 구간이 없어, 설정 터치로 interaction gate가 켜진 동안 토글/분석 결과 변경이 retained host의 갱신 조건을 통과하지 못한다. 이전 VAD013D433의 GPU 검사는 기본 Canvas 경로의 증거가 아니다.
- 해결/허용 경로: `UI/Release/WaveformPanelView.swift`의 렌더 식별값, `Core/Engine/Waveform/WaveformSpeechOverlayMergeCache.swift`의 기존 구간 서명 Hashable 채택, `TaptionTests/UX/WaveformVADDisplayTests.swift` 및 필요 시 같은 owner의 기존 집중 검사, temp/test와 `ios/Reports/VAD014V463/`만 수정한다. 음성 구간/스냅/자막/원본/FPS와 기존 dirty 변경은 보존한다.
- 검증 기준: 화면을 움직이지 않아도 OFF→ON→OFF 및 분석 결과 도착/동일 개수 구간 변경이 기본 retained 파형에 반영되고, 같은 결과/숨긴 결과와 프레임 이동은 불필요한 파형 재준비를 유발하지 않아야 한다. 회귀 검사의 수정 전 실패와 수정 후 통과, 시뮬레이터 실제 화면을 확인한다. 실제 iPad 설치·사용자 영상 관측은 별도 gate이며 이번 요청은 배포 요청으로 확대하지 않는다.
- 소스/시뮬레이터 완료: 기본 파형의 표시 누락을 수정 전 실제 화면 검사로 재현했고, 수정 후 정확 selector 5개 최종 PASS·실패/스킵/누락 0이다. ON/OFF와 늦은 결과·구간 이동이 화면 움직임 없이 반영되며 원본 파형 재게시 0을 확인했다. 초기 검사 컴파일 오류와 화면 밖 fixture 오류를 고친 기록도 보존했다. `ios/Reports/VAD014V463/result.md`·`selector-proof.json`·`images/`.
- 남은 조건: 기존 VAD013D433과 함께 실제 iPad의 사용자 영상 ON/OFF·저장/재열기, 분석·취소·발열을 확인한다. 이번 소스는 설치·버전 상승·커밋/푸시·TestFlight 배포하지 않았다.

## SGF014U462 · 무음 세그먼트 생성 최소 길이 1프레임

- 요청/원인: 대표님이 1초 이하 자막/무음 세그먼트 생성 제한을 보고하고 무음은 1프레임까지 허용하도록 요청했다. 타임라인 표시/무음 자체 분할은 이미 1프레임이지만 progressive 초기 무음/전체 길이는 `max(1, duration)`으로 늘어나고 자막의 빈 쪽 분할은 0.1초로 제한된다. 자동 생성/수동 편집 중 관측 경로를 질문했으며 확인 가능한 두 제한부터 수정한다.
- 해결/허용 경로: `UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`의 인식 길이/placeholder, `ContentViewModel+SubtitleSegmentEdit.swift`의 빈 쪽 분할, `UX/Release/SubtitleSegmentSplitPreview.swift`, `Core/Engine/Policy/SubtitleSegmentInteractionEngineAdapter.swift`, `Packages/TaptionCoreEngine/Sources/TaptionCoreEngine/SubtitleEditing/SubtitleSegmentInteractionPolicy.swift`의 분할 최소 프레임 전달, 관련 progressive/boundary/timeline/engine 검사 및 `SUBTITLE_SEGMENT_UX_SCENARIO.md`·temp/test·`ios/Reports/SGF014U462/`를 범위로 둔다. 원본/FPS/기존 편집·Undo·저장·다른 dirty와 QFL 질문 대기를 보존한다.
- 수용 기준: 30 및 29.97/59.94 등 FPS에서 1프레임/1초 미만 무음의 정확 생성·미리보기/확정 일치·실제 자막 최소 길이 보존·잘못된 0프레임 분할 거부·기존 일반 분할/무음 분할·원본 길이 보존을 집중 검사로 확인한다. 입력 조건/수정 전 실패·수정 후 결과를 test.md에 남기며 기기 관측은 별도로 구분한다.
- 범위 축소: 공통 엔진의 기존 1프레임 split 계약을 재사용하므로 패키지 소스/API·버전은 수정하지 않는다. 앱 어댑터에서 실자막/무음의 최소 프레임만 변환한다. 이미 저장된 자막 시각과 자동 컷/VAD 경계 정렬 규칙은 이 최소 길이 수정으로 일괄 재작성하지 않는다.
- 완료 근거: 수정 전 새 검사 5개 모두 FAIL로 제한을 재현했고, 수정 후 관련 정확 selector 16/16 PASS(실패·스킵·누락 0)와 zero-execution을 확인했다. 24/30/29.97/59.94fps의 1프레임 무음·미리보기/확정·sidecar JSON 왕복·Undo·범위 부족 거부, 짧은 영상의 정확 길이·일반 길이 회귀를 포함한다. 최종 입력 3,446개 및 현재 소스/검사 6개 해시가 일치한다. 근거: `test.md`·`ios/Reports/SGF014U462/result.md`.
- 남은 조건: 원래 관측한 자동 생성/수동 편집 경로 답변과 새 후보의 실제 iPad/iPhone 생성·분할·저장/재열기 관측. VAD 최종 간격 정렬로 무음이 사라지는 현상을 이번 초기화/분할 수정의 통과로 닫지 않는다. 커밋·푸시·버전/기기/배포는 변경하지 않았다.

## QFL014T461 · 대기열 전체 출력 선택과 시작·저장 흐름 단순화

- 요청/원인: 하단 개별/전체 전환과 SRT 형식 메뉴를 없애고 큐 전체를 대상으로 한다. 자막 영상·자막+컷 영상·컷 영상의 3개 선택 버튼은 선택 시 배경색을 바꾼다. SRT는 기본으로 폴더에 저장하고, 선택 영상의 저장 위치를 시작 전에 확인한 뒤 시작으로 처리·저장을 연결한다.
- 해결/허용 경로: `UI/Release/Features/BatchCaptionQueue/BatchCaptionQueuePanelView.swift`의 하단 선택/시작 표시, `BatchCaptionQueueCoordinator.swift`의 시작 연결, 같은 feature의 출력 선택·실행 상태 소유자, `CollectionQueueOutputCoordinator.swift`·`CollectionCutExportCoordinator.swift`의 전체 큐 출력 연계, `ContentView.swift`의 시작/목적지 브리지, `BatchCaptionQueueStrings.swift`·`Language/screens/import_export.json` 및 생성 지역화, 해당 집중 검사·CODEMAP/FEATURE_BOUNDARIES·temp/test를 범위로 둔다. 새 persistence 변경은 필요성이 확인되면 정확한 소유자를 먼저 알린다. 기존 QLG/QEX/QEP 및 동시 MNU 변경·원본·프로젝트·FPS/자막 시각을 보존한다.
- 확정: 영상 3종 다중 선택, 모두 해제 시 SRT만 저장. 큐 전체를 원본별 개별 파일로 저장하고 컷 영상도 시작 전에 폴더/앨범을 선택한다. `BatchCaptionQueueRunCoordinator.swift`가 일시적 선택·목적지·직렬 실행을 소유하며 저장 스키마는 바꾸지 않는다. 안내 정합성을 위해 `Language/screens/help.json`의 대기열 사용법도 포함한다.
- 수용 기준: 큐 전체를 확정된 방식으로 처리하고 선택 버튼이 상태를 정확히 표시한다. 시작 전 SRT 폴더와 영상 목적지가 준비되며 취소 시 처리가 시작되지 않는다. SRT 기본 저장과 선택 영상 저장, 완료 항목의 불필요한 자막 재생성 방지, 실패·취소·재개, 기존 가운데 진행 로그를 집중 검사로 확인한다. 실기기 설치·출력 결과는 별도 근거로 판정한다.

- 소스/시뮬레이터 완료: 다중 선택·SRT 기본·원본별 출력·시작 전 목적지·취소·완료 자막 재사용·재개를 구현했다. 고유 집중 검사 10개 및 iPad UI 1개 최종 PASS, selector 누락/최종 실패·스킵 0이다. 초기 컴파일 및 fixture/자동화 실패의 원인과 수정도 보존했다. 근거: `test.md`·`ios/Reports/QFL014T461/result.md`.
- 남은 조건: 새 후보의 실제 iPad/iPhone 설치·readback과 3종 MOV 완주·자막 싱크/FPS·앨범/외부 폴더 전달 관측. 미검증이므로 이 항목은 유지한다. 버전은 326이며 이번 변경의 배포는 없다.

## MNU014S460 · 기본 팝업 메뉴를 프로젝트 카드 스타일로 통일

- 요청/원인: 대표님이 첨부한 출력 목적지 메뉴는 기본 iOS 팝오버 외형이며 프로젝트 메뉴의 제목·닫기·아이콘 행 카드와 다르다. 앱이 소유한 선택/확인 메뉴의 표시만 통일한다.
- 해결/허용 경로: 새 `UI/Common/TaptionPopupMenu.swift`에서 공통 카드/선택 행/표시 상태를 소유한다. 호출부는 `SharedEditorHomeViews.swift`, `BatchCaptionQueuePanelView.swift`, `EditorSettingsPopupView.swift`·`+Release.swift`, `SubtitleStylePanelView.swift`, `AISettingsProviderModelActionsView.swift`, `SubtitleTranslationTabView.swift`, `SubtitleLearningHostView.swift`, `SubtitleEditorRowView.swift`·`SubtitleEditorRowComponents.swift`, `TimelineMarkerMemoPopupView.swift`, `ChapterNavigationListPanelView.swift`, `TrackpadSpecialTouchAreaView.swift`, `RasterizedVideoSubtitleOverlayView.swift` 및 필요한 `SpeakerAvatarQuickPickerView.swift`의 메뉴 표시 심볼만 수정한다. 추가 전역 점검으로 발견한 `ContentView.swift`의 Luma 트랙 선택 표시와 기존 허용 소유자의 길게 누르기 메뉴 3곳도 같은 공통 카드로 전환한다. 관련 UI/UX 검사, CODEMAP/FEATURE_BOUNDARIES, temp/test, `ios/Reports/MNU014S460/`를 근거 범위로 둔다. 기존 더티 작업·선택/삭제/출력 콜백·원본/프로젝트/FPS와 저장 의미를 보존한다.
- 수용 기준: 앱 소유 기본 메뉴의 꼬리/시스템 외형 대신 두 번째 사진의 테마 카드·제목·닫기·아이콘 행을 표시한다. 바깥 탭/닫기/취소는 실행 없이 닫히며 실제 선택은 원래 동작을 한 번 수행한다. 작은 화면/회전에서 모든 항목을 선택할 수 있고 출력 목적지→시스템 폴더 선택기 전환을 유지한다. 소스/집중 검사·시뮬레이터 화면 근거를 기록하고 실기기 설치/배포는 별도다.

- 완료 근거: 공통 카드 구현과 25개 호출부 전환, 최종 앱·검사 컴파일, 집중 검사 16 PASS/기존 소음 필터 검사 1 FAIL(17개 실제 실행·누락/skip 0), iPad/iPhone 출력 selector 각각 1 PASS, 지역화/문서/공백 PASS. `test.md`·`ios/Reports/MNU014S460/result.md`·`selector-proof.json`·`images/`에 근거를 남겼다.
- 남은 조건: 삭제 확인은 메뉴 진입 전 입력 실패로 취소/완료 항목만 제거를 확인하지 못했다. 기존 시스템 확인창 대조도 동일했다. 길게 누르기 검사는 홈 입력이 editor에 남아 메뉴 단계 미실행이다. 이 입력 원인과 화자/아바타 등의 개별 메뉴·실기기 관측을 닫지 않는다. QFL의 새 정본 출력 흐름은 별도이며 이번 이전 계약의 출력 UI PASS를 그 전체 검증으로 쓰지 않는다. 이번 커밋·푸시·버전 상승·실기기 설치·배포는 없다.

## QEP014R459 · 자막 영상 출력 비용·진행률·가운데 로그

- 요청/원인: 자막 영상 출력이 느리고 진행 막대가 멈춰 보인다. 최신 iPad 로그에서 준비·프레임 생성·인코딩·저장 중 지연을 구분한다. 현재 HEAD `aaf1b063044b937d45dd85126696d91e4d741c9e`, 소스 00.03.22 (326), 앞선 두 요청의 미커밋 27개 경로를 보존한다.
- 해결/허용 경로: `CollectionQueueOutputCoordinator.swift`·`BatchCaptionQueueProcessingAdapter.swift`·`SubtitleVideoExportRenderer.swift`의 출력 준비/진행 게시와 관련 집중 검사, `BatchCaptionQueuePanelView.swift`·`ContentView.swift` 및 대기열 feature의 새 출력 상태/가운데 로그 뷰, `BatchCaptionQueueStrings.swift`·`Language/screens/import_export.json` 및 생성 지역화 3종, CODEMAP/FEATURE_BOUNDARIES, `temp.md`·`test.md`·`ios/Reports/QEP014R459/`를 범위로 둔다. 기존 수정·프로젝트·원본·정확한 FPS/자막 타이밍과 투명 출력 품질을 보존한다.
- 수용 기준: 기기 버전/세션과 실제 지연 근거를 기록하고 불필요한 준비·반복 계산을 줄인다. 실제 완료량에 따른 진행률 및 파일·단계·시간/프레임을 가운데 표시한다. 집중 검사와 가능한 동일 입력 비교로 개선을 확인하고, 설치되지 않은 소스와 실제 iPad 처리 속도/완료 검증은 구분한다.
- 완료 근거: 검증된 자막 sidecar의 재생/파형 준비 생략, 정지 자막 경계 평가, 실제 준비/렌더/저장 완료량 진행률과 가운데 파일·단계 로그를 구현했다. 정확 selector 10개 최종 PASS(r4 8/10, 실패 원인 수정 후 r5 2/2·누락 0), 320/600pt 호스팅 화면, 전체 3,446개 고정 입력/현재 관련 소스 15개 해시 일치를 확인했다. 3,600프레임 정지 자막 계산은 서명 동등성을 유지하며 평가 60회·CPU 중앙값 299.612→2.563ms였다. 전체 출력 시간의 개선율은 아니다. 근거: `test.md`·`ios/Reports/QEP014R459/result.md`.
- 남은 조건: 최신 iPad 로그/설치 readback은 이전 326·전체 SHA `8ba9ea974a98d8e53921c8f4007d0c0d7ff5b56f`이며 이번 소스가 설치되지 않았다. 새 후보로 i7 통합 MOV 완료·같은 입력의 전체 시간/메모리/발열·자막/아바타/투명도/싱크·저장·가운데 로그를 실제 관측해야 한다. 이번 실행은 커밋·푸시·버전 상승·기기 설치·업로드를 하지 않았으며 이 실기기 조건은 미완료로 유지한다.

## QEX014P458 · iPad 대기열 통합 자막 영상 출력 정지

- 요청/원인: 대표님이 자막 작업 대기열의 통합 출력→자막 영상 생성 후 진행되지 않는 현상을 보고했다. 현재 iPad 로그로 메뉴 전달·완료 항목 준비·렌더 진입/자원 대기·결과 전달 중 멈춘 지점을 구분한다. 시작 HEAD `aaf1b063044b937d45dd85126696d91e4d741c9e`, 소스 버전 00.03.22 (326), 기존 미커밋 20개 경로는 보존한다.
- 해결/초기 허용 경로: `BatchCaptionQueuePanelView.swift`·`CollectionQueueOutputCoordinator.swift`·`CollectionQueueOutputPlan.swift`와 해당 집중 검사, `temp.md`·`test.md`·`ios/Reports/QEX014P458/`를 조사·수정 범위로 둔다. 로그가 다른 소유자를 가리키면 경로와 이유를 먼저 알린다. 원본·프로젝트·설정·이전 대기열 로그 수정은 보존한다.
- 수용 기준: 실제 기기 로그의 버전·세션·실패 근거를 확보하고 원인을 재현해 수정한다. 통합 자막 영상이 준비에서 렌더/결과 전달로 진행하거나 구체적인 실패를 표시하는지 집중 검사로 확인한다. 소스/빌드·설치·실제 출력 동작·배포 결과를 구분하며 미실행 기기 조건은 남긴다.
- 현재 근거/소유자 확장: iPad 326·SHA `8ba9ea974a98d8e53921c8f4007d0c0d7ff5b56f`의 2026-10-14 07:48:23 로그에서 컷 입력 복사/첫 항목 로드 직후 구성 실패와 공용 미리보기 캐시 435,285바이트 삭제가 겹쳤다. 작업자 exit가 공용 정리를 시작하고 실패한 구성의 파형 placeholder가 loading으로 남는 경로를 확인했다. `ContentViewModel.swift`의 cleanup guard, `ContentViewModel+NLECompositionRebuild.swift`, `WaveformAsyncLoader.swift`·`WaveformPanelView.swift`, 기존 dirty `BatchCaptionQueueProcessingAdapter.swift`, `BatchCaptionQueueMediaPreparationTests.swift`·`CollectionQueueOutputCoordinatorTests.swift`까지 허용 범위를 확장한다. 새 feature 상태를 ContentViewModel에 추가하지 않는다.
- 완료 근거: 작업자의 공용 캐시 정리 차단, 현재 generation/request에만 실패/취소 종료 게시, 대기열 오류 반환·파일명 표시·단계/오류 진단 로그를 구현했다. iPad 시뮬레이터 r1 13/13·r2 2/2 PASS(서로 다른 selector 14개, 실패·스킵·누락 0), 양쪽 zero-execution gate PASS, 두 소스 고정 파일 3,890개 해시 일치를 확인했다. r2는 취소 분류 변경에 영향받는 실패/취소 두 경로만 확인했다. 이전 dirty 소스 18개도 보존됐다. 근거: `test.md`·`ios/Reports/QEX014P458/result.md`.
- 남은 조건: 수정 후보를 실제 iPad에 설치한 뒤 사용자 20항목 대기열의 통합 자막 MOV 생성 완료·길이/자막 싱크·선택 목적지 저장을 관측한다. 시뮬레이터에서는 무음 첫 항목을 포함한 준비→실제 인코더 진입 및 하드웨어 미지원 오류 반환까지만 증명했다. 이번 기기 작업은 로그/작은 진단 사본의 읽기뿐이며 앱·프로젝트·원본은 변경하지 않았다. 버전 326·HEAD `aaf1b0630`과 기존 변경을 유지하고 커밋·푸시·설치·업로드는 수행하지 않았다.

## QLG014N457 · 대기열 하단 로그의 현재 파일·단계·구간 표시

- 요청/원인: 대기열 처리 중 하단에 같은 일반 로그가 반복되고 현재 파일·단계·인식 구간이 전달되지 않는다. 시작 HEAD `aaf1b063044b937d45dd85126696d91e4d741c9e`, 버전 00.03.22 (326), 기존 temp/test 정리 기록 변경은 보존한다.
- 해결/허용 경로: `BatchCaptionQueueCoordinator.swift`·`BatchCaptionQueueProcessingAdapter.swift`와 새 `BatchCaptionQueueActivity.swift`·`BatchCaptionQueueStatusLogView.swift`에서 시도별 현재 작업 상태를 소유하고, `SharedEditorBottomMenuViews.swift`에서 해당 상태를 하단에 표시한다. `WhisperKitRecognitionRuntime.swift`와 새 `WhisperRecognitionRuntimeActivity.swift`는 실제 모델 준비·오디오 준비·언어 판단·인식 범위의 관측 콜백만 추가한다. `BatchCaptionQueueStrings.swift`·`Language/screens/import_export.json` 및 생성 지역화 3종, `BatchCaptionQueueCoordinatorTests.swift`·새 activity/runtime 관측 검사, CODEMAP/FEATURE_BOUNDARIES·temp/test·`ios/Reports/QLG014N457/`에서 근거를 관리한다. 인식 품질·설정·원본·FPS·체크포인트·재시도 정책은 변경하지 않는다.
- 수용 기준: 하단에서 파일 순번/이름, 준비·VAD·자막·컷·화자·번역·저장 단계와 실제 진입한 인식 구간을 구분한다. 같은 상태는 중복 게시하지 않고 파일/단계/구간 변화는 즉시 보인다. 재시도·다음 파일·일시 정지/종료 후 과거 콜백을 거부한다. 영어/한국어 지역화·집중 소스 검사·가능한 시뮬레이터 표시를 검증하고 실제 기기 관측은 별도로 남긴다.
- 소유자 확장: 구간 스트림 이전의 실제 공유 오디오 캐시 준비를 표시하려고 `ContentViewModel+WhisperRecognitionExecution.swift`의 기존 detached 캐시 생성 콜백에 관측만 연결한다. 상태/알고리즘/옵션은 이동하지 않는다. 모델 워밍은 기존 runtime의 `prepareSmallModel` 진입 관측이다.
- 완료 근거: 범위 20개 경로의 구현·지역화 일치/공백 검사, 소스 고정·Swift5/Lifetimes 전체 플래그의 iPad 시뮬레이터 빌드 및 정확 테스트 11개 PASS(실패·스킵·누락 0). 파일/시도별 콜백 거부·일시 정지/종료·기존 자동 재시도/복원, 영어/한국어 문자열, 긴 DJI 파일명의 가로/세로 SwiftUI 하단 이미지를 확인했다. r1 10/10, 실제 모델 준비 진입/실패 추가 검사는 r2 1/1이며 통과 검사는 이유 없이 반복하지 않았다. 근거는 `test.md`·`ios/Reports/QLG014N457/result.md`·`selector-proof.json`이다.
- 남은 검증: 새 후보의 실제 iPad 설치 후 사용자 대기열에서 파일 전환·모델/오디오 준비·VAD·실제 인식 구간·저장·재시도/일시 정지의 하단 표시를 관측한다. mock runner/SwiftUI 렌더·없는 모델의 진입 검사로 실제 Whisper 처리 구간 관측을 닫지 않는다. 이번 요청에서는 커밋·푸시·버전 상승·실기기 설치·TestFlight 업로드를 하지 않았다.

완료된 구현·배포·검사 기록은 Git과 `ios/Reports/`에서 찾는다. 아래에는 미완료 조건이 있는 요청을 남기고, 관측 근거는 `test.md`와 해당 보고서에 연결한다.

## IPQ013H454 · 무선 iPad 설치·i7 대기열 설정과 속도 벤치마크

- 요청/원인: 무선 iPad의 대기열 열기→폴더 추가→i7에서 첫 원본 미리보기가 자동 자막 기능 스위치를 기본값으로 초기화해 요청한 영상 컷 끔이 켬으로 바뀌었다. 시작 HEAD/upstream은 `23151db79d689142bae237b10fa2ef7e6cd2f11d`, 설치 앱은 00.03.19 (323), 기존 dirty 33개 경로였다.
- 해결/허용 경로: 원본 preview에서 선택한 실행 스위치를 기존 merge policy로 보존하고 worker가 frozen 설정을 실제로 적용한 뒤 일치를 기록했다. 소유자는 ProcessingAdapter/WorkerConfiguration, 집중 source/UI 검사, CODEMAP/FEATURE_BOUNDARIES, 버전 4종, 이 기록과 `ios/Reports/IPQ013H454/`·물리 주기다. 정확한 허용 경로·최종 해시는 해당 `scope.json`·`source-manifest-final.json`에 둔다. 원본/다른 dirty를 보존하며 커밋·푸시·업로드는 수행하지 않았다.
- 완료 근거: 설정 source 정확 8/8·버전 체크포인트 1/1·실제 iPad 설정 selector 1/1 PASS(실패·스킵·누락 0, zero-execution 확인), 00.03.20 (324) 무선 빌드·서명·설치·launch·버전/전체 SHA readback. native I7 원본 MP4 20개를 가져와 대표님이 선택한 VAD/자막 켬·컷 끔을 20 worker와 저장 설정에서 확인했다. 17개 자막·3개 NoSpeech·생성 실패 0, 2,119 cue, native 프로젝트/SRT/설정/프레임 hash 80/80 일치·자동 영상 0개. 원본 112분 6초 대비 항목 처리 합 45분 53초는 두 중단/재개를 포함한 측정이며 연속 전체 시간/개선율로 판정하지 않는다. 기존 다른 큐 21개 metadata와 완료된 첫 6개 출력은 불변이다. 근거: `test.md`, `ios/Reports/IPQ013H454/result.md`, `handoff/00.03.20-324-20261013T144917Z/summary.md`.
- 남은 수용 기준: 완료 프로젝트 실제 UI 재열기·청취/음성 싱크·무음 정답, 동일 설정의 중단 없는 전후 benchmark와 CUT ON의 첫 컷/전체 시간·품질. 323은 컷 켬이라 324 컷 끔과 개선율을 직접 비교하지 않는다. UI runner SIGKILL 후 automation mode timeout으로 최종 재열기 검사는 미실행이다. 설치 전후 최근 프로젝트 바로가기 기록 1→0의 원인은 미확인이고 baseline을 보존했다. 저장 hash·설치·numeric 시간으로 위 조건이나 재시도/명시적 출력/배포 조건을 닫지 않는다.

## QOP013G453 · 대기열 컷 처리 최적화의 실기기 검증

- 원인/해결: 새 323 iPad 로그의 STT runtime 159.552/33.278초와 동시 컷 799.177/358.889초를 구분했다. 저우선순위의 긴 컷 작업이 발열 회복 뒤에도 끝날 때까지 고정되므로 소유 프레임을 최대 2,048개로 나눠 자원 상태를 다시 판단한다. 기존 문맥·원본 FPS/PTS·VAD 범위·발열 히스테리시스와 취소를 보존했다.
- 완료 근거: 새 로그 버전/세션·실행 분석, 구현과 정확 selector 24/24 PASS(실패·스킵·누락 0), zero-execution gate를 통과했다. 실제 인코딩 NTSC 영상에서 우선순위 복구/재하향·작성 컷 정답·one-frame 부정 대조와 VAD/취소를 확인했다. 기존 별도 dirty 25개 경로와 검사 중 Swift 소스 해시를 보존했다. 허용 8개 경로·해시는 `ios/Reports/QOP013G453/source-manifest-final.json`, 상세는 `test.md`·`ios/Reports/QOP013G453/result.md`에 있다.
- 남은 수용 기준: 실제 같은 iPad/영상/설정의 전후 첫 컷·전체 시간, 열/peak 메모리, 컷 정답·자막 청취/싱크, 취소/재개·저장/재열기를 확인한다. 분할에 따른 추가 문맥 디코딩 비용을 함께 측정하며 통제 우선순위 fixture 시간을 사용자 영상의 개선율로 바꾸지 않는다. 이 소스와 앞선 QCP/QRT는 REV014K455의 main 커밋·326 iPad 개발 설치·TestFlight VALID/Internal 배포에 포함됐다. IPQ013H454는 대표님이 선택한 컷 끔 실행이라 CUT ON 최적화는 계속 미검증이다.

## QRT013F452 · 자동 1회 재시도·다음 항목의 실기기 관측

- 원인/해결: 첫 생성 실패 뒤 바로 다음 항목으로 가던 실행에 자동 재시도 1회를 추가했다. 체크포인트·사용자 편집·첫/최종 사유를 보존하고, 중단/콜드 복원에서 예산을 유지하며 과거 시도의 늦은 콜백을 거부한다. 취소/자원 중단은 재시도하지 않는다.
- 완료 근거: Coordinator/Store 정확 selector 101/101 PASS, 예전 JSON·저장 왕복·두 실패/다음 항목·수동 재시도·취소/재개를 통과했다. 변경 범위와 소스 해시는 `ios/Reports/QRT013F452/source-manifest-final.json`, 상세 근거는 `test.md`·`ios/Reports/QRT013F452/result.md`에 있다. IPQ013H454에서 324 물리 설치·전체 20개 처리/중단 재개를 관측했지만 생성 실패가 0개여서 자동 실패 재시도 예산은 사용하지 않았다. 기존 dirty 작업·원본을 보존했고 추가 배포는 하지 않았다.
- 남은 수용 기준: 실제 사용자 기기에서 인식/저장 실패→자동 재시도→재실패 후 다음 영상·자막 미리보기와 중단/재개를 관측한다. 통제 runner의 시뮬레이터 결과를 실제 Whisper 오류·물리 인식/청취/성능 결과로 바꾸지 않는다.

## QCP013E451 · 대기열 자막 전용 처리·무음 스킵의 실기기 검증

- 원인/해결: 자동 MOV 렌더와 MOV 필수 재개를 제거하고, 확정된 무음의 후속 분석·중복 저장을 생략했다. 검증된 빈 VAD 체크포인트 재개와 하단 자막 출력의 SRT/WebVTT 팝업·폴더 선택을 구현했다. 출력 팝업/폴더 창 동안 편집 입력을 차단해 iPhone 재선택 시 키보드 간섭을 해결했다. 원본·기존 영화 결과·사용자 자막·인식 품질 설정은 보존했다.
- 완료 근거: 변경 없는 통과 근거를 재사용한 소스 정확 selector 67개와 최종 iPhone/iPad 메뉴 각 1/1 PASS다. 허용/변경 경로 27개와 최종 해시는 `ios/Reports/QCP013E451/source-manifest-final.json`에 있다. IPQ013H454의 324 iPad 실제 20개 처리에서 17개 자막·3개 NoSpeech, 생성 실패 0·자동 영상 0, native 프로젝트/SRT/설정/프레임 80개 저장 hash와 중단/재개 후 보존을 확인했다. 첫 게시·인식 시간·sampled 열/메모리는 조건을 구분해 측정했다. 소스는 REV014K455에서 main에 커밋/푸시되고326 iPad 개발 설치·TestFlight VALID/Internal 배포에 포함됐다. 근거: `test.md`, 각 ID와 REV014K455의 `result.md`.
- 남은 수용 기준: 사용자 영상의 청취 품질·무음 정답/경계·음성 싱크, 완료 프로젝트 실제 UI 재열기와 하단 명시적 두 자막 형식/영상 Files·Photos 출력. IPQ의 NoSpeech 3개는 STT 뒤 판정이므로 무오디오 트랙/확정 빈 VAD의 조기 스킵 물리 관측은 남긴다. 같은 설정의 중단 없는 전후 benchmark·열/peak 전체 메모리 비교 없이 STT 개선율을 확정하지 않는다. 소스 빌드·배포·설치·물리 동작을 각각 판정한다.

## QEP013B448 · 대기열 전원 경고·실시간 미리보기·실패 사유와 메뉴 개선

- 원인: 배터리 상태에서 대기열 컷 분석이 외부 전원 필수 조건에 막히고 독립 작업 모델의 영상·진행 중 자막은 메인 화면에 전달되지 않는다. 실패 기록은 요약에 그치며 컷 설정과 하단 출력 위치 선택도 요청 구조와 다르다.
- 해결/허용 경로: `ContentViewModel+ManualMediaAnalysis.swift`의 대기열 전원 예외, `UI/Release/Features/BatchCaptionQueue/`의 `BatchCaptionQueueProcessingAdapter.swift`, `BatchCaptionQueueCoordinator.swift`, `BatchCaptionQueuePanelView.swift`, `CollectionCutExportCoordinator.swift`, 새 `BatchCaptionQueueLivePreview.swift`, `Core/Release/BatchCaptionQueue/BatchCaptionQueueFailureDetail.swift`, `ContentView.swift`, `WaveformVADRunPopupView.swift`, `BatchCaptionQueueStrings.swift`를 수정한다. 집중 검사는 대기열 coordinator/live-preview/failure/picker/UI 구조와 컷 메뉴·전원 소유자로 한정한다. `Language/screens/import_export.json`, `video_analysis.json`, `help.json`과 생성 지역화 리소스, `CODEMAP.md`·`FEATURE_BOUNDARIES.md`, `temp.md`·`test.md`·`ios/Reports/QEP013B448/`에 근거를 남긴다. 기존 정밀 복구 변경과 사용자 프로젝트는 보존한다.
- 검증 기준: 대기열은 배터리/전원 미확인 상태에서도 경고 후 컷 분석까지 시작하고 발열·메모리·취소 제한은 유지한다. 현재 처리 항목의 영상과 생성 자막을 메인 화면에 게시하며 이전 항목/취소된 작업의 늦은 결과가 덮어쓰지 않는다. 사용자 편집을 저장·보존한 뒤 전환하고 작업 모델은 영속 결과를 계속 소유한다. 실패 카드·저장 기록·진단에 단계와 도메인/코드/하위 원인을 남긴다. 컷 탭은 영상 컷 분석(정밀도→자동 스냅), 무음 컷 분할(자동 삭제→무음 기준→발화 여백) 두 섹션으로 표시한다. 하단 폴더 버튼을 제거하고 각 출력 버튼 위에서 앨범/폴더를 선택한다. 폴더는 매 요청 피커를 열며 SRT의 앨범은 저장 불가를 안내한다. 개별/통합 범위 버튼은 테마 색을 채운다. 소스·시뮬레이터·실기기 증거를 구분한다. 후속 승인된 버전·배포 근거는 `REL013C449`, 소스 커밋·푸시 근거는 `GIT013D450`을 따른다.
- 현재 근거: 6개 소스 구현, iPad 집중 검사 132/132와 최종 전원/미리보기/실패 기록 iPhone 검사 8/8 통과. iPad·iPhone 각각 하단·두 슬라이더·4종 출력 팝업/폴더 피커의 정확한 3개 selector별 PASS. 전원 실패 분류의 추가 소유자는 `ContentViewModel+AutoCaptionMenuRun.swift`다. 후속 TestFlight `VALID`·Internal 배포도 확인했다. 근거: `ios/Reports/QEP013B448/result.md`, `ios/Reports/REL013C449/result.md`.
- 남은 검증: IPQ013H454의 324 물리 설치/readback·VAD/자막 20개 완료 후에도 배터리 상태의 VAD→STT→컷, 실제 영상/자막 화면 전환·실시간 표시와 청취·싱크·앨범/폴더 출력은 남는다. sampled 자원/게시 로그를 실제 motion·청취나 CUT ON 장시간 성능으로 바꾸지 않는다. 시뮬레이터 모델·메뉴 fixture를 실제 추론/출력 완료로 간주하지 않는다.

## SIL013X444 · 무음 컷 기준·발화 여백 조절과 설명 수정

- 원인: 무음 컷의 최소 길이 0.5초와 발화 여백 0.2초가 정책에 고정돼 있어 영상별 조절이 불가능하다. 분할·자동 삭제·정밀도 설명에도 고정 시간이 노출되거나 편집 결과와 혼동되는 문장이 있다.
- 해결/허용 경로: `SilenceCutFramePolicy.swift`에 범위·0.1초 단위 정규화와 실행 입력을 두고 `ClipAnalysisSettingsStore.swift`, `TaptionFCPXMLProjectWriter.swift`, `ContentViewModel.swift`, `ContentViewModel+Settings.swift`, `ContentViewModel+SubtitleEdit.swift`, `ContentViewModel+FCPXMLProjectApply.swift`, `ContentViewModel+SilenceCutEditing.swift`, `BatchCaptionQueueWorkerConfiguration.swift`에서 설정값의 기본값·저장·재열기·대기열·실제 적용을 연결한다. `ContentView.swift`, `EditorCanvasView.swift`, `EditorCanvasView+Popups.swift`, `WaveformVADRunPopupView.swift`에서 슬라이더와 콜백을 연결한다. `AppUIStrings.swift`, `Language/screens/video_analysis.json`, `Language/screens/help.json` 및 생성된 지역화 리소스에서 화면 문구를 수정한다. `CODEMAP.md`와 `FEATURE_BOUNDARIES.md`의 기존 무음 컷 소유자를 갱신한다. 집중 검사는 `SilenceCutFramePolicyTests.swift`, `ClipAnalysisSettingsStoreTests.swift`, `ContentViewModelTests+NLERuntimeRestore.swift`, `ContentViewModelTests+FCPXMLOpen.swift`, `BatchCaptionQueueWorkerConfigurationTests.swift`, `AutoCaptionMergedMenuTests.swift`, `ProjectOpenVideoLoadUITests.swift`에 한정하고 `test.md`, `ios/Reports/SIL013X444/`에 근거를 남긴다. 다른 더티 작업은 보존한다.
- 검증 기준: 무음 판단 0.1~3.0초·기본 0.5초, 발화 여백 0.1~1.0초·기본 0.2초를 0.1초 단위로 조절한다. 화면 값이 실제 프레임 컷 결과에 적용되고 프로젝트·앱 기본값·대기열·기존 프로젝트에서 일관되게 복원된다. 분할 설명에서 고정 시간을 제거하고 자동 삭제 설명에서 원본 영상 문장을 제거하며, 정밀도 설명을 요청 문구로 바꾼다. 기존 컷/자막 경계·미디어 원본은 보존한다.
- 남은 검증: iPad 한국어 화면·사용자 영상의 VAD, 자동 삭제 후 자막/음성 싱크. iPhone 작은 팝업의 두 슬라이더 조작·재열기는 `QEP013B448`에서 통과했다. 근거: `test.md`, `ios/Reports/SIL013X444/result.md`, `ios/Reports/QEP013B448/result.md`.

## VPC013W443 · 세로 영상 미리보기 가운데 배치

- 원인: 일반 편집 화면은 원본 영상의 세로 비율에 맞춰 미리보기 폭을 줄이면서도 수평 위치를 `.leading`으로 유지해 좁은 화면이 영상 위젯 왼쪽에 붙는다.
- 해결/허용 경로: `ios/Taption/UI/Release/VideoPlayerPanelView.swift`의 미리보기 배치 정책에서 실제 세로 원본(폭 < 높이)의 기본 정렬만 가운데로 바꾼다. `ios/TaptionTests/UX/VideoPlayerPanelViewportPolicyTests.swift`에서 세로/가로/기존 명시적 정렬 회귀를 확인한다. 근거는 `test.md`와 `ios/Reports/VPC013W443/`에 남긴다. 관련 없는 대기열·전환 작업은 보존한다.
- 검증 기준: 세로 영상의 미리보기 중심이 위젯 중심과 일치하고 화면 밖으로 넘지 않으며, 가로 원본의 선행 정렬과 명시적 중앙/후행 정렬, 영상 비율·프레임·자막 위치를 유지한다. iPad/iPhone 시뮬레이터의 세로 원본 화면을 확인한다.
- 남은 검증: 번역 안내창에 가렸던 iPhone 세로 미리보기 화면과 물리 기기 배치. 근거: `test.md`, `ios/Reports/VPC013W443/result.md`.

## TRN013V442 · 전환 영상 방향·보타이 재편집·A/B 미리보기

- 원인: 전환 적용 후 합성 영상이 상하 반전될 수 있고, 적용된 보타이는 선택만 하므로 아이콘에서 편집창이 재개되지 않는다. 선택 시 보타이 문양과 배경이 유사한 색으로 바뀌며, 효과 카드는 실제 A→B 동작 대신 고정 색상만 표시한다.
- 해결/허용 경로: `ios/Taption/Core/Release/Media/NLETransitionVideoCompositor.swift`의 방향 변환을 실제 비대칭 프레임으로 검증·수정한다. `ios/Taption/UI/Release/NLEClipStripView.swift`에서 적용 보타이를 각 테마에서 식별 가능한 문양으로 유지하고 탭하면 기존 효과를 편집한다. 터치를 선점하는 타임라인 스크럽 예외 소유자인 `ios/Taption/UI/Release/WaveformPanelView.swift`에서 화면에 나타난 보타이 위치만 입력을 통과시킨다. `ios/Taption/UI/Release/Features/ClipTransition/ClipTransitionEditor.swift`에서 큰 미리보기 화면을 제거하고, 앱 팝업 토큰 안에 스레드 예시의 번호·이름·짧은 설명이 붙은 A→B 애니메이션 버튼을 현재 지원 효과별로 제공한다. 추가 설명 문구는 `Language/screens/timeline.json`, `ios/Taption/Core/Common/Utilities/AppUIStrings.swift`와 생성된 `ios/Taption/Resources/LanguageCatalog.json`, `ios/Taption/Resources/{en,ko}.lproj/Localizable.strings`에서 관리한다. `ios/TaptionTests/Core/NLEMultisourceCompositionBuilderTests.swift`, `ios/TaptionTests/UX/NLEClipStripTimelineLayoutTests.swift`, `ios/TaptionTests/UX/ClipTransitionEditorTests.swift`, `ios/TaptionUITests/TaptionUITests.swift`, `ios/TaptionUITests/QESurfaceMatrixUITests.swift`의 집중 검사와 `temp.md`·`test.md`·`ios/Reports/TRN013V442/`만 수정한다. 기존 대기열 더티 변경은 보존한다.
- 검증 기준: 상하 비대칭 SDR 영상의 전환 전/중/후 방향 일치, 적용 보타이의 테마별 가시성과 탭→기존 설정 재열기→다른 효과 적용, 전환 카드 A/B의 시작·중간·끝 동작 및 실제 렌더 효과 대응, iPad/iPhone 시뮬레이터 화면과 현지화·집중 검사를 확인한다. 실기기 사용자 영상은 별도 판정한다.
- 남은 검증: iPhone 가로 화면에서 실제 전환창 진입, 모든 효과 카드 중간 프레임과 출력 일치, 사용자 영상의 물리 기기 방향·색감·재편집. 근거: `test.md`, `ios/Reports/TRN013V442/result.md`.

## QUE013U441 · 자막 작업 대기열 하단 출력 메뉴 통합

- 원인: 모음 저장·사진 출력·접근 권한 폴더 선택이 각각 노출되고, 출력 범위·종류가 중첩 메뉴 안에 있어 하단에서 원하는 출력을 바로 찾기 어렵다.
- 해결/허용 경로: `BatchCaptionQueuePanelView.swift`에서 폴더 선택 하나, 개별/통합 전환(기본 개별), 자막 영상·자막+컷 영상·스피드 컷 출력·SRT 출력을 순서대로 고정 표시한다. `BatchCaptionQueuePickerView.swift`, `BatchCaptionQueueCoordinator.swift`, `ContentView.swift`는 단일 선택 폴더를 기존 모음·사진 SRT·원본 접근·명시적 폴더 출력 경로에 연결한다. 문구는 `BatchCaptionQueueStrings.swift`, `Language/screens/import_export.json`, `Language/screens/help.json`과 생성 리소스에서 관리한다. 직접 UI/피커 검사 및 이 기록만 수정한다. 기존 프로젝트 저장 형식·출력 엔진·사용자 데이터는 유지한다.
- 검증 기준: 하단 순서와 개별 기본값·왕복 전환, 네 출력의 개별/통합 범위 및 사진/폴더 목적지 선택, 폴더 한 번 선택 후 권한·저장·출력 재사용, 취소/실패 시 대기열 불변, iPad/iPhone 시뮬레이터 레이아웃과 현지화 검사를 확인한다. 실기기 출력은 별도 판정한다.
- 남은 검증: 실제 iPad 폴더 선택 뒤 사진·폴더 영상/SRT 출력과 사용자 영상의 파일·오디오 싱크. 근거: `test.md`, `ios/Reports/QUE013U441/result.md`.

## HDR013T435 · IMG_2153 전환 효과의 iPhone HDR 색감 변형

- 원인 조사: iPad 00.03.15(319)의 `IMG_2153`은 사진 보관함 `IMG_2153.MOV` 한 개를 두 클립으로 편집한 프로젝트다. 전환 편집 시 540×960 H.264 캐시가 재사용됐지만, 시험 HLG 캐시에는 HDR 태그가 남고 평균 RGB도 근접해 이를 직접 원인으로 볼 수 없다. 반면 단색 HLG의 사용자 화면 전환 합성에서는 픽셀 버퍼의 입력·출력 색 공간이 모두 nil이어서 선형 BT.2020 대체값으로 렌더링되고, 결과에 HLG 태그가 붙어 주황색이 빨강으로 바뀌는 현상을 재현했다. 대표님은 색 변화가 편집 미리보기에서 발생한다고 확인했다. 실제 원본의 HDR/Dolby Vision 형식과 출력에도 같은 현상이 있는지는 미확인이다.
- 해결/허용 경로: `Core/Release/Media/NLEMultisourceCompositionBuilder.swift`가 각 입력 클립과 합성 출력의 전송 함수·색역에 맞는 색 공간을 `NLETransitionVideoCompositor.swift`에 전달해 Core Image 입력·출력에 명시한다. 잘못된 가설로 추가했던 HDR 프리뷰 캐시 우회는 성능 변화가 불필요하므로 되돌렸다. 합성 회귀 검사는 `TaptionTests/Core/NLEMultisourceCompositionBuilderTests.swift`와 작은 SDR/HDR fixture에 둔다. 프로젝트 원본, 다른 더티 작업, FPS·컷·전환 타이밍은 보존한다. 근거는 `ios/Reports/HDR013T435/`, 결과는 `test.md`에 남긴다.
- 검증 기준: 동일 SDR·HDR 원본의 전환 전/중/후에서 원본 패스스루와 합성 결과의 색·휘도 연속성 및 색상 메타데이터를 비교한다. iPad `IMG_2153` 실원본의 미리보기·실제 출력 확인은 별도 명시하고, 원본 파일이나 프로젝트를 변경하지 않는다. 320 설치 후 USB 기기 연결은 확인했지만 Mac 이미지 캡처에는 사진 장치가 표시되지 않고 Mac 사진 앱의 `IMG_2153` 검색 결과도 없어 원본 메타데이터·실영상 전환 비교는 OPEN이다.

## SIL013C430 · VAD 무음 컷 분할·자동 삭제와 컷 출처 분리

- 원인: 영상 컷 분석/수동 컷/무음 컷이 같은 경계로 취급되면 VAD 무음 경계가 자막 자동 스냅에 섞이고, 자동 자막 전에 무음을 제거할 수 없다.
- 해결/허용 경로: 무음 구간은 VAD 결과의 여집합을 프레임으로 계산하고 `무음 컷 분할`·`무음 컷 자동 삭제` 메뉴를 연동한다. 자동 삭제는 분할을 선행한다. 컷 출처(분석/수동/무음)를 경계·저장·복원·스냅 경로에서 보존하고 무음 삭제 후 자막 인식·영상 컷 분석 순서를 적용한다. 소유 경로는 자동 자막 메뉴/실행, VAD→NLE 편집 정책, 컷 경계 모델/저장, 해당 UI 문구·집중 검사 및 이 기록으로 제한한다. 기존 더티 작업은 보존한다.
- 검증 기준: VAD 무음의 시작·중간·끝 구간과 짧은 간격의 프레임 판정, 연결된 두 스위치, 분할만/자동 삭제/취소·Undo, STT가 삭제 후의 영상 시간축을 사용하고 이후 영상 컷 분석이 실행됨을 확인한다. 세 출처 모두 컷 나누기·합치기가 작동하고 자막 자동 스냅은 영상 분석 컷과 수동 컷만 사용한다. 저장·재열기에서 출처와 편집이 유지되며 원본은 불변이다. 대표님이 승인한 기준은 VAD 바깥 0.5초 이상, 발화 양쪽 0.2초 보존, 시작·끝 무음 포함이다. 실기기 품질·오디오 싱크는 물리 실행 전까지 OPEN이다.
- 남은 검증: 실제 iPad에서 VAD 추론→무음 컷→STT→영상 컷 분석 전체 실행, 음성 싱크·발열/성능과 메뉴 조작. 근거: `test.md`, `ios/Reports/SIL013C430/result.md`.

## QEX013P429 · 대기열 출력 메뉴와 개별·통합 자막/SRT/영상

- 원인: 대기열의 목적지·컷 출력 메뉴가 목록 스크롤 안에 있어 사라지며, 현재 처리 출력은 항목별 SRT/영상과 별도 컷 영상 내보내기로 분리돼 있다. 이름순 통합 자막·SRT·영상 출력과 목적지 선택이 한 메뉴로 연결되지 않았다.
- 해결/허용 경로: `BatchCaptionQueuePanelView.swift`의 목적지 메뉴를 고정 영역으로 옮긴다. 개별/통합→자막 영상·자막+영상·SRT의 출력 선택과 목적지는 큐 UI/환경, 별도 출력 조정자, 기존 자막 렌더러·컷/오디오 소유자에서 연결한다. 문구는 `Language/screens/*.json`과 `BatchCaptionQueueStrings.swift`에서 관리하고 `temp.md`·`test.md`·`ios/Reports/QEX013P429/`에 근거를 남긴다. 다른 더티 파일은 보존한다.
- 확정 의미: 자막 영상은 현재 자막 스타일의 투명 MOV 출력이다. 자막+영상은 편집된 컷과 자막을 한 화면에 합성하여 전체 영상 재인코딩한다. 기존 스마트 컷 보존 방식은 별도의 컷 영상 출력에 유지한다. SRT는 파일 폴더에만 저장한다.
- 검증 기준: 각 3종×개별/통합의 파일 수·이름순 순서·시간 오프셋·컷 반영·SRT 문구와 목적지, 취소/실패 후 재요청의 기존 파일 보존을 확인한다. 명시적 출력은 새 요청으로 다시 실행하며 영속 재개 기록은 만들지 않는다. 자막+영상은 프레임·오디오 샘플/싱크와 코덱을 실제 파일에서 읽어 판정한다. iPad/iPhone 시뮬레이터와 실기기 출력을 분리한다.
- 남은 검증: 물리 iPad의 자막 영상·자막+영상 MOV/사진 출력과 프레임·음성 싱크. iPhone 접기 탭 뒤 목록 잔류의 원인과 실기기 재현도 열려 있다. 근거: `ios/Reports/QEX013P429/result.md`.

## QSV013M428 · 대기열 편집본의 개별·그룹 저장과 저장 아이콘 무반응

- 원인: 연결 iPad의 대기열 22개 항목 모두 사용자 편집 표시가 없고, 완료 항목 편집 세션의 명시적 저장도 변경 감지가 0이면 `saveProjectAsFCPXML`이 확인 메시지 없이 성공으로 조기 반환한다. 수집된 로그의 일반 프로젝트 저장 탭은 전달됐지만, 현재 대기열 항목을 연 뒤의 저장 탭은 수집 시점까지 확인되지 않았다.
- 해결/허용 경로: `UI/Release/ContentViewModel+FCPXMLSave.swift`의 대기열 명시적 저장 분기를 고쳐 개별 FCPXML/SRT와 그룹 게시를 실행하고 성공·실패를 표시한다. 대응 `TaptionTests/UI/ContentViewModelTests+SaveExport.swift`, `temp.md`·`test.md`·`ios/Reports/QSV013M428/`에서 회귀와 결과를 기록한다. 이미 변경 중인 다른 소유자는 보존한다.
- 검증 기준: 완료 항목에서 편집 후 저장과 내용이 같아진 뒤 명시적 저장 모두 개별 파일·그룹 manifest·재열기 문구를 유지한다. 자동 저장·탐색만으로 신규 개별 프로젝트가 생기지 않으며, 실패는 성공으로 보이지 않는다. 설치된 새 빌드의 실제 저장 동작은 OPEN이다.
- 남은 검증: 실제 iPad 대기열 완료 항목에서 저장 아이콘을 눌러 개별·그룹 게시와 재열기를 확인한다. 근거: `ios/Reports/QSV013M428/result.md`.

## QOP013L426 · 큐 화살표의 완료 영상 열기 지연

- 원인: iPad 현재 로그의 완료 항목 두 건은 FCPXML 적용에 각각 11.102초·2.300초가 걸렸다. `AudioEnhancementAssetStore.restoreMatchingSource`가 음성 보정 manifest 존재를 확인하기 전에 원본 영상 전체 SHA-256을 읽고, 프로젝트 열기에서 이 경로가 반복된다. 파형은 해당 두 건에서 각각 7ms·2ms였으므로 주된 지연으로 볼 수 없다.
- 해결/허용 경로: `Core/Common/Project/AudioEnhancementAssetStore.swift`에서 원본 경로 존재와 관리 manifest 후보를 먼저 확인해 저장된 보정 결과가 전혀 없을 때 원본 전체 해시를 생략한다. manifest가 있으면 기존 전체 해시·payload 검증을 유지한다. `TaptionTests/Core/Project/AudioEnhancementAssetStoreTests.swift`, `temp.md`·`test.md`·`ios/Reports/QOP013L426/`만 수정한다. 큐 항목·원본 미디어·프로젝트 저장 형식은 유지한다.
- 검증 기준: manifest 없음·빈 관리 폴더에서 해시 미호출, 유효한 보정 결과의 복원과 원본 변경의 거부, 기존 검사·시뮬레이터 빌드, 현재 로그 기준과 변경 후 근거를 분리한다. 실제 iPad 개선 시간은 새 앱 설치 후 같은 영상에서만 확정하며 기존 실행 중 큐는 건드리지 않는다.
- 남은 검증: 같은 iPad 완료 항목의 열기 시간·편집 화면 표시·저장/재열기를 이전 11.102초·2.300초와 비교한다. 근거: `ios/Reports/QOP013L426/result.md`.

## IPD012R423 · iPad 저장 공간·최근 프로젝트·i7 STT2 대기열 실기기 검증

- 요청/원인: 대표님은 현재 변경의 clean main 커밋·푸시와 iPad 설치 후, 앱 약40GB 점유·열리지 않고 삭제되지 않는 최근 프로젝트2건을 해결하고 `LumaFusion/UserMedia/i7`의 MP4 전체를 STT2 ON 대기열로 검증하도록 요청했다. 기존 기록상 35,235,119,400B 작업용 앨범 복사본이 주원인이지만 현재 참조·Photos 원본 접근·실제 할당 회수는 재확인이 필요하다. 최근 두 항목의 실제 저장/목록 원인은 아직 미확정이다.
- 해결/허용 경로: 설치 전 iPad의 작은 목록·설정·소유 기록·57/78 대기열과 원본 경로를 읽기 전용으로 보존한다. 기존 `QUE012P421` 변경을 검토·검증해 새 버전과 활성 릴리스 노트를 확정하고 main 커밋·정상 푸시·clean readback 후 동결 SHA를 빌드·설치한다. 사용 중인 프로젝트/큐/원본을 보존하면서 앱의 소유권·참조 검사를 통과한 생성 파일만 회수한다. 최근2건은 실제 파일·bookmark·catalog·삭제 로그를 대조해 원인 소유자만 수정하거나 안전하게 복구/제거한다. i7의 실제 MP4 수와 접근권한을 확인한 뒤 원본을 복사/삭제하지 않고 폴더 전체 추가, STT2 실행/출력/재열기를 추적한다.
- 최초 편집 허용 경로: 현재 dirty `QUE012P421`의 12개 앱/검사 파일과 `temp.md`·`test.md`, 후보 버전 소유자 `AppVersion.swift`·소문자 `project.pbxproj`·`TaptionTests.swift`·활성 릴리스 노트, `ios/Reports/IPD012R423/`와 새 `handoff/` 주기. 저장/삭제 결함의 추가 소유자는 증거와 정확한 경로를 먼저 기록한 뒤 수정한다. 사용자 데이터는 근거 없는 일괄 정리 대상으로 삼지 않는다.
- 검증 기준: 원격 main SHA와 clean, 새 후보 버전/전체SHA의 설치 readback; 저장 공간 전후 논리 크기와 가능하면 iPadOS 실제 할당, 보호 파일·원본·57/78큐 해시/의미 보존; 최근2건 각각 열기 실패·삭제 원인 및 재실행 후 해결; i7 MP4 전체 개수/입력 경로와 STT2 요청·실행·SRT/MOV·큐 재개/재열기·시간/자원 증거를 분리한다. 미완료 STT2 또는 사용자 기기 개입이 필요한 단계는 OPEN으로 남긴다.
- 설치 전 읽기 근거: 317 iPad Documents는260개 파일/36,354,919,674B이며 그중 35,235,119,400B가 `STT011Q387`의 앨범 작업 복사본이다. 소유 registry는 Photos 원본 ID와 이 파일 크기/mtime을 기록한다. 최근 목록3개 중2개는 `KEY011E397-keyboard`·`DEV011P396-keyboard` mediaSession으로 이전 앱 UUID의 절대 SRT/MOV 경로를 저장하지만 같은 이름의 파일은 현 앱 Documents에 존재한다. 현재 삭제 코드는 mediaSession도 native FCPXML 삭제 소유자에게 보내므로 실패 가능성이 있다. 설정·registry·57/78큐·SRT/두 편집 세션을 `ios/Reports/IPD012R423/baseline/`에 보존했다. 실제 앱 열기/삭제 오류 코드는 아직 관측 전이다.
- 318 실기기 판별: `295c7b736832f5f3de3ae6878500a1f17e07dcde`를 clean main에 푸시하고 같은 SHA의 00.03.14(318)를 설치·화면 readback했다. 앱의 캐시 비우기는 `NSFileProviderErrorDomain -2001`의 이전 provider 북마크에서 참조 검사가 보류돼 생성물 회수0B, 관리 캐시694,615,429B만 회수했다. 현재 논리35,235,258,229B·할당35,235,799,040B가 남는다. `KEY011E397-keyboard`는 SRT가 열리지만 과거 앱 UUID 영상 경로가 복원되지 않아 `recent_media_session_video_unavailable`가 기록된다. 홈 최근 카드에는 제거 메뉴가 없고 프로젝트 브라우저에는 mediaSession이 표시되지 않는다. `LumaFusion/UserMedia/I7`을 Files에서 직접 확인했고 MP4 20개가 현재 큐에 이미 있지만 전부 과거 Taption Documents URL로 저장돼 있으며 기존 실패2·일시정지1이 있다. STT2 설정 저장값은 true다. 중복 재추가는 취소하여 기존 큐를 유지했다.
- 후속 편집 소유자/사유: `Core/Common/Diagnostics/TaptionGeneratedDocumentStore.swift`와 기존 `TaptionGeneratedDocumentStoreTests.swift`는 provider 북마크 불능 시 등록 복사본의 안전한 참조 판별·명시적 회수 진단 소유자다. `UI/Release/ContentViewModel+RecentProjectOpen.swift`는 같은 mediaSession 폴더의 영상 경로 복원, `UI/Common/SharedEditorHomeViews.swift`·`ContentView.swift`·`UI/Release/ContentViewModel.swift`는 홈 최근 항목 제거 연결, `Core/Common/Project/RecentProjectStore.swift`와 기존 최근 항목 검사 파일은 저장/재실행 증거 소유자다. 추가 사용자 문구는 `Language/screens/projects.json`, 생성 카탈로그 및 `AppUIStrings.swift`에 한정한다. 큐의 i7 재연결이 필요하면 `BatchCaptionQueueCoordinator.swift`·`BatchCaptionQueueSourceResolver.swift`와 그 집중 검사 소유자만 증거 확인 뒤 추가한다. 모든 변경은 현재 저장 원본·기존 큐/프로젝트를 보존한다.
- 319 실기기 중간 근거: clean main `2ec7f9c133505793fcbba98bc075edcc95acbc54`의 00.03.15(319)를 iPad에 설치했다. 최근2건은 영상·SRT 열기와 오래된 최근 기록 제거·재실행을 확인했고 원래 SRT/MOV 해시는 유지됐다. 캐시 비우기는 provider 실패 없이 완료됐지만 35,235,119,400B 분석 복사본은 보호돼 iPadOS 앱 용량40.7GB였다. 대표님이 별도 보존 불필요·완성본 NAS 보유·삭제 가능을 명시한 뒤, Mac의 미완성 복사를 중단·제거하고 Files에서 해당 MP4 한 개만 최근 삭제 항목까지 영구 삭제했다. 동일 폴더 SRT는 유지됐고 iPadOS Taption Studio 사용량은 40.7→5.47GB로 감소했다. I7 큐는 STT2 ON 실제 MP4 2건의 SRT/MOV 생성 PASS, 생성 결과 `captions.mov` 항목만 목록에서 제외해 20/20 MP4가 됐다. 23:10 KST에 남은 18건을 재개해 당시 세 번째 MP4 분석에 진입했고 전체 큐 완료·재열기는 OPEN이었다. 근거 `ios/Reports/IPD012R423/result.md`.
- 319 실기기 후속 근거: 23:29 KST 기준 I7 활성 MP4 20건 중 5건 완료·1건 분석·14건 준비다. 완료5건 모두 STT2 전체 비교 완료 로그와 SRT/MOV 저장을 확인했고, iPad에서 다시 읽은 출력 10개의 크기·SHA-256·SRT cue 수·영상 길이 검사는 PASS다. XCUITest 화면 조작 세션은 정확한 selector 1/1 PASS로 종료했으며 정상 앱의 큐는 계속 실행 중이다. 나머지15건 완료, 저장된 영상/자막 실제 재열기·청취, 장시간 배터리·열 상태는 OPEN이다. 근거 `ios/Reports/IPD012R423/result.md`.

## QUE012P421 · 큐 자막 생성 시간 진단·개선

- 요청/원인: 대표님은 파일을 대기열에 추가하는 시간보다 ‘시작’ 후 각 영상의 자막 생성이 너무 느리다고 보고했다. 2026-10-12 18:25 iCloud 로그에서 현재 실행의 설정은 컷 ON·정밀도 0·STT2 전체 비교 ON이다. 12분 26초 영상의 자막 단계 873.123초 중 동시 컷 검사가 872.921초를 차지했고 STT1·STT2 실행은 합계 약 227.65초였다. 첫 항목은 컷 완료 직후 앱이 일시중지되어 192.735초 컷 검사를 다시 했고, 이후 자막 자산 임시 파일을 검사하다 저장 증거 캡처가 실패했다. 첫 항목과 둘째 항목 재개의 공유 CAF VAD는 실패했다. 둘째 항목의 첫 실행은 429개 VAD 구간을 완료·저장했으나 재개 시 미디어 재연결로 구간이 지워져 컷 검사 44,708프레임을 모두 다시 대상으로 삼았다. 시뮬레이터에서 CAF를 AVURLAsset으로 읽을 때 duration 단계가 AVFoundation -11800/OSStatus -17770으로 실패함을 재현했다.
- 해결/허용 경로: `BatchCaptionQueueProcessingAdapter.swift`에서 SRT를 MOV 렌더링 전에 전달하고 항목 시작·SRT 전달 로그를 남긴다. 동시 컷 결과가 성공으로 종료되었으면 자동 자막과 같은 네이티브 저장 증거로 컷 단계를 함께 체크포인트한다. `BatchCaptionQueueProjectProofs.swift`/`BatchCaptionQueueStore.swift`에서 소유된 source-subtitle 임시 파일만 캡처·복사 검증 대상에서 제외한다. `AudioSpeechRegionExtractor.swift`는 공유 CAF를 AVAudioFile로 제한 메모리 스트리밍 처리한다. `ContentViewModel+WhisperRecognitionExecution.swift`는 같은 CAF 파일을 실제 읽는 방식으로 재사용 확인한다. `ContentViewModel+WaveformSpeechRegionResultApplication.swift`와 큐 어댑터는 검증된 기존 VAD 체크포인트의 구간·출처·FPS를 재개 후 복원한다. 해당 `BatchCaptionQueueStoreTests.swift`, `WhisperRecognitionSkeletonTests.swift`, `ContentViewModelTests+AutoCaptionCombinedRunArm.swift`, `ContentViewModelTests+VoiceInput.swift`, 기존 컷 검사와 `test.md`, `ios/Reports/QUE012P421/`에 근거를 남긴다. 사용자가 선택한 인식 품질·STT2·컷·출력 설정은 유지한다.
- 검증 기준: 동일 입력·동일 모델·설정에서 변경 전후 항목별/전체 시간과 자막 문구·원본 FPS/프레임·SRT/MOV·저장/재열기·취소/재개·자원 상태를 분리 비교한다. 로그가 없는 단계는 추정으로 표시하고, 기존 사용자 큐·프로젝트·원본은 건드리지 않는다. 시뮬레이터 수치로 실제 iPad 속도 개선을 단정하지 않는다.
- 후속 범위/근거: `VideoCutAnalysisWindowedRunner.swift`와 `ContentViewModel+ManualMediaAnalysis.swift`에서 VAD가 실제 제외한 프레임이 있을 때의 문맥만 256→64로 줄이고, `VideoCutAnalysisWindowedRunnerTests.swift`에서 실제 영상·2,048/8,704프레임 통제 구간의 경계·시간·디코딩량을 확인한다. 4,798프레임 실제 영상은 VAD 60구간·263프레임 제외에서 기존 256문맥이 전체 검사보다 느렸고 64문맥은 컷 10개를 유지하면서 중복 디코딩을 줄였다. 최종 집중 검사 3/3 PASS. 전체 12분 사용자 큐·실제 iPad 성능 및 자막/SRT/MOV 완료는 아직 OPEN이다. 근거 `ios/Reports/QUE012P421/result.md`.
- 남은 검증: 실제 12분 큐 영상의 첫 컷·전체 처리 시간과 SRT/MOV 출력·저장·재열기, 열/메모리를 확인한다. 통제 영상의 속도 향상을 실제 원본으로 외삽하지 않는다. 근거: `test.md`, `ios/Reports/QUE012P421/result.md`.

## QUE012S420 · 추가한 자막 대기열 시작 시 폴더 탐색기 재등장

- 원인: 317 iPad의 최신 iCloud 로그에는 영상 메타데이터 읽기와 자동 자막 설정 변경이 기록됐지만 대기열 실행 이벤트는 없다. 현재 `ContentView.startBatchCaptionQueue`는 항목이 있어도 모음 폴더가 비어 있으면 시작 대신 폴더 탐색기를 연다.
- 해결/허용 경로: `ios/Taption/ContentView.swift`의 시작 분기를 제거하고 `ios/Taption/UI/Release/Features/BatchCaptionQueue/BatchCaptionQueueCoordinator.swift`에서 사용자가 모음 폴더를 고르지 않았을 때만 앱 관리 `project/TaptionCollection-<job ID>` 경로를 확인·생성한 뒤 지정한다. 같은 이름의 파일과 충돌하면 대기열을 변경하지 않고 오류를 표시한다. `BatchCaptionQueueCoordinatorTests.swift`, `temp.md`, `test.md`, `ios/Reports/QUE012S420/`에 직접 검증을 남긴다. 사용자가 명시적으로 선택한 외부 모음 폴더와 미존재 프로젝트 폴더 확인창은 유지한다.
- 검증 기준: 기존 항목과 변경된 설정으로 ‘시작’을 누르면 영상/폴더 탐색기 없이 한 번만 실행되고 설정 스냅샷·모음 프로젝트가 저장/재열기에서 유지된다. 명시적 모음 폴더·쓰기 실패·프로젝트 폴더 확인 취소 시 항목과 원본이 보존된다. 시뮬레이터 증거와 317 iPad 현상은 구분한다.
- 현재 검증: 대표님은 폴더 전체를 추가했고 재등장 창은 폴더만 선택·영상 파일 비활성이라고 확인했다. 최종 수정 소스는 iPad 시뮬레이터 집중 검사에서 서로 다른 8개 selector 8/8 PASS, 실패·스킵·누락0이다. 경로 충돌의 항목 보존·충돌 제거 후 재시도도 포함한다. 실제 iPad에 새 후보를 설치해 같은 대기열에서 폴더 재등장 없음·정상 처리·저장/재열기·출력 보존을 확인하는 gate는 OPEN이다. 근거 `test.md` 및 `ios/Reports/QUE012S420/result.md`.

## FCK012A413 · SRT 레거시 인코딩 실기기 Files/provider 검증

- 요청/원인: CP949/EUC-KR SRT의 공통 읽기·시뮬레이터 검사는 완료했으나 실제 iPad Files/provider에서 미리보기와 가져오기 결과가 일치하는지는 아직 확인하지 않았다.
- 해결/허용 소유자: 배포된 00.03.13 (317)의 독립 검증 프로젝트에서 UTF-8·CP949·EUC-KR·손상 SRT를 Files로 열어 읽기와 거부 결과를 확인한다. 기존 사용자 프로젝트·원본은 보존하고 결과만 `temp.md`·`test.md`·이 요청 Reports에 기록한다.
- 검증 기준: 물리 iPad의 미리보기/가져오기 문구 또는 오류가 동일하고, 실패 입력에서 현재 자막·Undo가 유지된다. 시뮬레이터 PASS로 이 gate를 닫지 않는다.

## FCK012B414 · 단축키 재매핑 독립 리뷰 보완

- 요청/원인: FilmCraft 참고 2단계의 집중 검사 후 독립 리뷰에서 저장된 앱 단축키가 나중에 연 프로젝트 전용 키를 가릴 수 있고, 재생 재매핑이 자막 입력 중에도 노출되는 두 입력 장면 결함을 확인했다.
- 해결/허용 소유자: 기존 단축키 카탈로그·설정 저장소·Help·전역/텍스트 responder·`ContentViewModel` 연결과 직접 검사, `temp.md`·`test.md`에 한정한다. 앱 재매핑은 프로젝트 충돌 시 현재 프로젝트에서만 비활성화하고 저장 값은 보존한다. 텍스트 편집 중에는 해당 장면에서 지원하던 명령만 제공하며 위/아래 이동은 플레이헤드 대신 입력 커서에 적용한다.
- 검증 기준: 프로젝트 A 저장→충돌하는 B 열기→프로젝트 키 실행→A 복귀 시 앱 키 복원, 충돌 중 다른 단축키 변경·초기화, 편집/팝업/재생 장면별 명령 목록, 커서·한글 입력·줄바꿈·Undo 회귀와 iPad/iPhone 시뮬레이터 검사.
- 소스·시뮬레이터 완료: 최종 통합 iPad/iPhone 각236/236 PASS. 실제 외부 키보드·IME·포커스 캡처는 TestFlight 이후 실기기 gate로 유지한다.

## FCK012C415 · 선택형 음량 표준화와 영상 출력

- 요청/원인: FilmCraft 참고 실행 3단계. 기존 영상 출력에 최종 편집 오디오 LUFS·true-peak 계측 및 전체 gain 조정 선택이 없다.
- 해결/허용 소유자: 일반 자막 영상 내보내기는 `ContentViewModel+ExportVideo.swift`에서 백그라운드 `BackgroundBurnedExportRuntime.swift`로 연결된다. 신규 `StreamingLoudnessNormalizer.swift`와 직접 검사, `ios/Taption/Core/Release/Export/BurnedSubtitleVideoExportRenderer.swift`의 최종 편집 PCM, `BackgroundBurnedExportJobStore.swift` job snapshot, `ContentViewModel+BackgroundBurnedExport.swift`, WebM Opus 출력 확인용 `AV1WebMExportCoordinator.swift`, 설정 소유자 `ios/Taption/UX/Common/EditorInterfaceSettings.swift`·`ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+VideoExportSettings.swift`·`ios/Taption/Core/Common/Utilities/AppUIStrings.swift`, `Language/screens/settings.json` 및 생성 localization 리소스와 직접 검사에 한정한다. 대표님이 ‘자막 입히기 영상 전체’를 선택했으며 Smart Cut 원본 구간 복사 경로는 제외한다. 기존 FCK03 연구의 ‘측정만’ 초기 단위보다 승인된 출력 적용 계획을 우선한다. 기본 끔, 목표 -16 LUFS(선택 -24…-14), 상한 -1 dBTP, uniform gain, 무음·무오디오 제외, 인코딩 후 초과 시 한 번 보정 재출력한다. 피크 제한·오디오 없음의 결과 이유를 출력하려고 `BackgroundBurnedExportStatusView.swift`와 해당 문구·검사를 직접 소유자로 추가했다.
- 검증 기준: 독립 PCM oracle LUFS 0.2 LU/true-peak 0.3 dB 이내, mono/stereo/무음/피크/컷 연결, 취소·재개·입력 식별자, 샘플-영상 동기 및 옵션 끔 회귀. 실기기 청취·열·배터리 gate는 배포 이후 별도다.
- 소스·시뮬레이터 완료: 공식 48k 계수와 독립 FFmpeg PCM oracle, AAC 측정→gain→출력→재측정, iPad/iPhone 각236/236 PASS. 독립 리뷰의 옵션 끔 WebM Opus 불필요 디코딩을 막고 관련 회귀 각33/33 PASS. 실제 전체 영상/Opus 완성 출력과 취소·백그라운드, 청취·열·배터리는 물리 기기 gate로 남긴다.

## FCK012D416 · WebVTT 자막 내보내기

- 요청/원인: FilmCraft 참고 실행 4단계. 현재 자막 교환 출력은 SRT 중심이다.
- 해결/허용 소유자: `ios/Taption/Core/Common/SRT/SRTExport.swift`의 기존 자막 스냅샷·시간 규칙을 공유하는 새 WebVTT 직렬화기, 내보내기 UI/전달 및 해당 localization/검사로 한정한다. 프로젝트 schema와 SRT 스타일 설정은 변경하지 않는다.
- 검증 기준: 한글/여러 줄/escaping/화자 voice annotation/겹침/끝 경계/무음 제외/결정적 순서, 기존 SRT 회귀와 Safari 시뮬레이터 표시·동기.
- 소스·시뮬레이터 완료: iPad/iPhone 각236/236 PASS 및 Safari 통제 영상 자막 표시·빈 구간·다음 cue 시각 확인. 실제 Files/provider 저장은 실기기 gate로 남긴다.

## FCK012P412 · FilmCraft 적용 후보를 이후 한 기능씩 구현

- 요청/원인: 대표님이 FilmCraft KO를 분석하고 적용 가능한 기능은 나중에 하나씩 구현하도록 요청했다. 소스 다운로드·Luna 전체 모듈 구조 분석 EXT012F411은 완료했으며 근거는 test.md와 `ios/Reports/EXT012F411/result.md`에 있다.
- 단일 후보 목록: `/Users/u_mo_c/Downloads/filmcraft-ko-analysis/feature-backlog.json`(Reports의 동일 스냅샷). 9개 후보의 우선순위·정적 근거·현재 Taption 소유자·초기 단위·수용 기준을 저장했다. FCK01~FCK04는 대표님이 승인한 순서로 소스·시뮬레이터 구현을 마쳤고, 배포 및 실기기 gate는 각 요청에 남겨 두었다. 나머지 후보는 별도 실행 지시 전까지 미구현이다.
- 허용 범위/해결: 다음 실제 구현 전 기존 owner/중복·제품 계약·localization·순수 정책/앱 adapter/test allowlist를 좁힌다. 다운로드 소스는 참조용으로 보존하고 개념을 독립 구현한다. 컷 후보 FCK05는 별도 비교 실험이며 현재 봉인 엔진·기본 경로 교체를 포함하지 않는다. 첫 프레임/원본 FPS·자막/프로젝트/Undo/save·큐·원본 및 foreground edit 보호를 유지한다.
- 검증 기준/제한: 후보별 `acceptance`와 현재 CUT/실기기 gate를 함께 사용한다. 전체 구조 색인과 핵심 본문 검토는 전 라인 감사·실행 테스트·iPad 속도/정확도·전체 dependency 권리 인증이 아니다. FilmCraft flash 진입컷/밝기+12 오탐, width256·sequence-frame sampling, macOS-only backend·영어 TTS·브랜드 조건을 고려한다. 이번 연구 요청에서는 Taption 제품 소스·버전·기기·배포·main 커밋/푸시를 변경하지 않았다.

## RUN012T409 · temp/test 실행 후 남은 입력·실기기/원본 검증

- 요청/원인: temp.md/test.md의 남은 실행과 실기기 불가 시 시뮬레이터 검증.106개 기존 요청에는 이미 끝난 소스 검사, 중복 실행 router와 손·청취·provider·원본/장시간 gate가 혼재한다. `ios/Reports/RUN012T409/execution-map.json`으로 연결했으며 모두 완료한 것으로 처리하지 않는다.
- 완료 근거 위치: iPhone transport 잘림 수정, 집중68개·+10 통제4종, iPad/iPhone 가로·세로9버튼과 자막 편집/undo·redo, iPad 여러 줄 저장·앱 재실행·제목 탭 재열기, 기존 simulator572파일 보존 결과를 `test.md`와 `ios/Reports/RUN012T409/result.md`/`final-verdict.json`에 남겼다. 분할 첫 backend 콜백은 빨라졌으나 전체 시간은 늘었고 실제 앱 첫 화면 시간은 미측정이다.
- 남은 입력: iPhone 세로 더보기의 중앙/글자 탭 뒤 저장·팝업 닫힘을 실제 입력/로그/파일로 확인한다. 가로 저장은 toast/파일이 확인되어 AX hittable=false만으로 저장 기능 실패라 단정하지 않는다. iPad 최근 카드 중앙 탭은 미관측, 제목 탭 재열기는 PASS다. 합성 Esc 미수신/미동작과 XCTest F2→F1 매핑은 물리 키보드 gate를 대체하지 않는다.320pt fallback, 전체 iPhone 세로 safe-area/VoiceOver·큰 글꼴도 미입증이다.
- 남은 실기기/원본: REL012I410에서 정상 iPad의 TestFlight00.03.12(316) 설치·전체 소스 SHA `bbac6b2078ff3c8d169cb806f526e595f4a1c939`·정상 실행과 프로젝트/57·78큐 바이트 보존을 확인했다. 현재 편집키/팝업, 동일29:56 정상 앱 첫 컷/전체 시간/정답·스냅/저장·재열기와 peak/열/취소/백그라운드/동시 편집은 아직 확인해야 한다. STT2/빈 구간·누락 음성 청취, Files/provider/모델 사용·아바타 등록/전체 migration 의미,35.24GB 실제 회수,>120,000프레임 및 각 기존 입력별 gate는 해당 요청에 유지한다.
- 허용 경로/검증 기준: temp.md/test.md, 이 요청 Reports, `allowlist.json`의 PhoneBottomMenuBarView.swift·PhonePortraitTimelinePresentation.swift·SharedEditorBottomMenuViews.swift·PhoneTransportPillLayoutTests.swift. 다른 소유자 수정 전 정확한 경로/이유를 고지한다. 실제 callback·화면·저장 문구/UUID/프레임/FPS와 exact selector를 각각 판정하며 러너 PASS로 입력 실패를 닫지 않는다. 기본 봉인 엔진·사용자 프로젝트/57·78큐·원본과 다른 dirty 변경을 보존한다. 이번 실행에서 새 버전/main commit/push/clean/TestFlight/정상 실기기 앱 종료·설치·프로젝트 전환은 추가하지 않았다.

## CUT012B408 · 컷 단계 축소/집중·iPad pilot 완료 · 기본 엔진 승격/전체 영상 gate 대기

- 요청/원인:21개 정밀도(−10…+10)의 속도·검출력이 비슷한 단계를 줄이고 +10의 과도한 시간 병목을 개선·벤치마크한다. all-level 특징 준비 비용이 주요 병목이며, 높은 정밀도의 추가 검증은 후보마다 전체 sample array를 재탐색했다.
- 허용 경로/소유자: `Core/Release/Media/VideoCutBoundaryBackgroundDetector.swift`, `VideoCutAnalysisWindowedRunner.swift`와 대응 검사, `UI/Release/ContentViewModel+ManualMediaAnalysis.swift`/runtime boundary 검사, `Core/Common/Utilities/ClipAnalysisSettingsStore.swift`와 새 정책 검사, `UI/Release/WaveformVADRunPopupView.swift`, `Language/screens/video_analysis.json`·AppUIStrings/생성 리소스, FEATURE_BOUNDARIES.md, temp.md/test.md, `ios/Reports/CUT012B408/`의 독립 Bench와 점수화 산출물. 구체적 목록은 allowlist.json. 기존 Help의 컷 설명 한 항목은8단계/+5·+6 VAD 구분을 위해 `Language/screens/help.json` 소유자에 추가했다. 현재 봉인1.3.4 source/profile/binary/API는 변경하지 않는다.
- 완료 근거: 대표8단계(−10,−5,−1,0,+1,+5,+6,+10), 레거시 raw 값 읽기 보존, 검증 구간 이진 탐색을 반영했다. exact33+4의 합집합37검사·zero-execution PASS, 최종 UI build/selector1/1·왕복20이동/legacy+9→+10/한국어 설명 PASS. iPad 독립 Release bench에서21raw×2=42행을 비교했다. cold feature-cache ABBA320→256→256→320은28.648→21.077초(26.43% 단축),29→33작성 경계/기존 누락0·프레임 이동0. 전체63경계 미검출34→30으로 기본 승격 NO_GO다. iPad107,669샘플/231후보의 탐색 함수 median20.527→0.083ms·동일 결과. 전체 디코드/앱 시간이 아닌 함수 결과다. 상세 근거는 `test.md`/`ios/Reports/CUT012B408/result.md`로 이동했다.
- 남은 검증/기준:256격자는 전체 정답/밝기 급변·실제 hard cut·점진 전환·미세 컷·4096 seam 누락/추가/프레임 이동과 reseal을 통과해야 기본 엔진 후보가 된다. 동일 전체29:56 입력/원본 FPS로 정상 앱 첫 컷 화면 표시·조건부 추가 검사 포함 총 시간/자막 스냅/저장·재실행·재열기, full peak memory/thermal/취소/백그라운드/동시 편집을 별도로 확인한다.96초 또는4.02초 pilot/backend 콜백·자원 point표본으로 이 gate를 닫지 않는다.
- 실험/보존 제한:4K 원본 구간은 원본 clock60000/1001/241프레임으로 유효 재실행했다. clone3.611초/후보120·123,256격자2.701초/후보123이며 연속 카메라 회전의 최종 motion review parity는 남긴다. 최초 nominal FPS59.690308과 잘못된 embedded-tag consumer는 비교에서 제외했다. 기존 dirty58경로 중 독립50파일 해시 동일, 예상 밖 경로0·main/index 보존, source8/profile1/binary25 봉인 manifest PASS. 정상 앱315 설치/원본/검수본/57·78큐에 직접 쓰기·삭제·재설치하지 않았다. 별도 Bench PID1119 종료 후 정상 앱00.03.11(315)을 종료 없이 활성화/readback했다. 새 버전/커밋/푸시/TestFlight는 이번 범위에서 추가하지 않는다.

## FIL012S407 · Files 공개 폴더 분리와 SRT 열기 미리보기 · 소스/시뮬레이터 완료 · iPad/기존 복구 폴더 대기

- 요청/원인: Files에 앱 내부 모델·기본 아바타 사본이 노출되어 삭제할 수 있고, SRT를 Taption으로 여는 형식 등록/입력 연결부가 없다.
- 해결/소유자: 공개 Documents는 project와 사용자 Avatars/Talking·Expression·Templates로 운영한다. 모델 및 기본 아바타/마이그레이션 기록은 Application Support로 분리한다. 알려진 앱 소유 폴더만 비덮어쓰기 이동하며 충돌/실패는 원본 보존/재시도한다. 기존 사용자 프로젝트·원본·미등록 산출물을 폴더 이름만으로 숨기거나 삭제하지 않는다. SRT 파일 형식을 등록하고 외부 열기를 독립 읽기 전용 미리보기로 연결한다.
- 허용 경로: 저장 위치 신규 TaptionFileStorageLayout.swift, SpeakerAvatarPackStore.swift, 모델 경로 CVM+WhisperMenuModelStorage.swift/WhisperKitRecognitionRuntime.swift/SpeakerDiarizationEngineModelInstaller.swift, 진단 inventory TaptionDiagnosticsLogPackage.swift, TaptionApp.swift/ContentView.swift/Info.plist, 신규 SRTDocumentPreview.swift 및 UI/Release/Features/SRTDocumentPreview/, 대응 저장 위치·SRT·avatar·FileSupport 검사, Language/screens/import_export.json·help.json과 AppUIStrings/생성 리소스, FEATURE_BOUNDARIES.md, temp.md/test.md, ios/Reports/FIL012S407/. 정확한 목록은 allowlist.json. 모델 위치 진단 기대값 갱신을 위해 기존 ContentViewModelTests+WhisperMenu.swift도 포함한다. 로컬라이제이션 생성기는 en/ko와 함께 ja/es/fr/de/pt/hi/zh-Hans 리소스도 갱신하므로 같은 생성 산출물 소유자로 포함한다.
- 검증 기준: 내부 파일의 Documents 노출 해소, 이전 내용/충돌/권한 실패/재실행 보존, 기본 아바타 삭제 불가와 사용자 PNG 등록 유지, 기존 모델 발견/다운로드/삭제 경로 일치, UTF-8/UTF-16/한글·여러 줄 SRT 미리보기 및 실패/취소·현재 프로젝트 미변경, 실제 외부 파일 URL/파일 형식 등록과 시뮬레이터 UI. iPad Files/연결 기본 앱 실증은 별도 gate.
- 완료 근거: 최종 R5 build exit0, R2 31/31·R3 10/10·R4 5/5의 exact selector/zero-execution PASS(합집합35개, 단일35개 실행 아님). 최종 시뮬레이터8명령/53조작 및 UI selector1/1 PASS. Files에서 모델/BuiltIn 비노출·사용자 Avatars3폴더, UTF-8/UTF-16 한글 여러 줄, 실제 Files의 Taption Studio Open In 버튼을 통한 cold launch와 Close·현재 편집 문구 보존을 확인했다. 기존 프로젝트410파일 바이트 동일·독립 dirty32파일 해시 동일. 근거 `ios/Reports/FIL012S407/result.md`, `runtime-verdict.json`, `focused-coverage-verdict.json`, `sim-project-preservation-verdict.json`.
- 남은 gate: REL012I410의 iPad316 설치 후 내부 모델/기본 아바타93파일을 Application Support에서 확인했다.91파일은 이전 크기/mtime 동일,2개 모델 설치 JSON은 새 category로 갱신됐다. 큰 모델/아바타의 독립 바이트 비교·모델 실제 사용, 실제 Files·외부 provider·아바타 등록과 SRT 연결은 남는다. 기존 CUT/DEV/STT 복구 메타데이터69파일은 바이트 보존됐으며 유효 프로젝트/원본 참조가 있는 폴더를 이름만으로 이동하지 않았다. 공개 루트가 두 폴더만 남았다는 판정은 보류한다. Files 첫 탭은 Quick Look일 수 있고 사용자의 LumaFusion 기본 연결은 자동 변경하지 않는다. 필요 시 SRT 길게 누르기→정보 가져오기→항상 다음으로 열기→Taption Studio로 파일 유형 기본 연결을 설정한다. 경로 숨김은 용량 회수가 아니며35.24GB 회수는 PRJ012S406의 별도 실기기 gate다.
- 보존/전달: 시작 main 0d0572a5의41 dirty 경로를 보존한다. 이번은 소스·시뮬레이터 검증이며 현재 iPad 편집을 종료하거나 재설치하지 않는다. 57/78큐·검수본·35.24GB 복사본/검수 SRT와 기존 PRJ/키보드 변경 유지. 새 버전/커밋/푸시/TestFlight를 추가하지 않는다.

## PRJ012S406 · 프로젝트 다중 삭제와 미참조 생성 파일 용량 회수 · 소스/시뮬레이터 완료 · 실기기 전달/회수량 대기

- 요청/원인: 프로젝트 여러 개를 한 번에 삭제할 수 없고 삭제 후 iPad 문서 용량 약40GB가 남으며 시스템 캐시 비우기로 줄지 않는다고 보고됐다. 현재 삭제 소유자와 생성 파일·참조 소유권, 실제 기기 파일 목록/크기를 대조해 원인을 구분한다.
- 해결/허용 경로: `ios/Taption/UI/Common/SharedEditorHomeViews.swift`, `ios/Taption/ContentView.swift`, `ios/Taption/UI/Release/ContentViewModel.swift`의 기존 프로젝트 삭제·캐시 연결부, `ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift`, 기존 `Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift` 및 필요한 단일 프로젝트 정리/선택 정책 소유자, 대응 프로젝트·캐시·UI 검사, `Language/screens/projects.json`·`settings.json`·`help.json`의 해당 문구와 생성 리소스/`AppUIStrings.swift`, `docs/project_reference/FEATURE_BOUNDARIES.md`, temp.md/test.md 및 `ios/Reports/PRJ012S406/`. 실제 파일 책임 확인 후 구체적인 추가 경로를 편집 전에 기록한다.
- 소유자 확정: 다중 선택/중복 정규화는 신규 `ios/Taption/Core/Common/Project/ProjectBrowserSelectionPolicy.swift`; Documents 생성 파일의 등록·파일 정체성/참조 검사·회수는 신규 `ios/Taption/Core/Common/Diagnostics/TaptionGeneratedDocumentStore.swift`와 기존 CVM 캐시 연결부가 담당한다. 신규 `ios/TaptionTests/Core/ProjectBrowserSelectionPolicyTests.swift`, `TaptionGeneratedDocumentStoreTests.swift`, 기존 `ContentViewModelTests+Import.swift`·`HomeRecentProjectRowCompositionTests.swift`에 집중 검사를 둔다. 프로젝트·소스 저장 형식과 큐 삭제 상태 머신은 변경하지 않는다.
- 실기기 원인: 읽기 전용 inventory의 Documents37,689,060,004B + Library2,594,534,069B + tmp33,969,455B =40,317,563,528B. `Documents/STT011Q387/포르쉐바이브_취합.MP4` 작업용 앨범 복사본35,235,119,400B가 대부분이며 현재 정리 루트에 포함되지 않는다. Documents/project에는 FCPXML 없이242,379B의 보존 SRT만 남았다. 모델 약3.55GB·대기열257MB·Documents 다른 위치의 유효 프로젝트는 별도 보존한다. 대형 영상은 내려받지 않고 목록/크기만 확인했다.
- 검증 기준: 개별/그룹/자식 중복 선택을 정규화한 다중 삭제, 취소·부분 실패·잠긴 프로젝트 재시도, 삭제 후 목록 갱신을 확인한다. 프로젝트에 소속된 생성물과 고아 생성물만 지우고 남은 프로젝트/공유 원본·외부 영상·57/78큐·다운로드 모델·미완료 저장/활성 작업을 보존한다. 실제 파일 존재/해시와 삭제 전후 크기, 집중 검사·시뮬레이터 UI, 물리 기기 증거를 구분한다.
- 보존/전달: 시작29개 dirty 변경과 기존 KEY402/403·UIF404·KEY405 완료 증거를 유지한다. iPad 파일 목록/참조 회수는 읽기 전용이며 사용자 편집 중 앱 설치·종료·문서 전환 없이 조사한다. 새 버전·커밋·푸시·TestFlight는 현재 구현 검증에서 추가하지 않는다.

- 소스/시뮬레이터 완료: R3 exact36/36 PASS, 최종 캐시 보완 R4 관련6/6 PASS·build/test exit0·누락/실패/스킵0·zero-execution PASS. 최종 참조 보강 R6은15/15 PASS·build/test exit0, 큐/원본의 bookmark 해석 실패와 비 FCPXML 루트 정리 보류. unique selector 합집합37/37이며 각 실행 근거를 구분한다. UI R3/R4 각1/1·9명령/60조작 PASS.2개 선택 삭제/취소·목록/재실행 유지·전체 선택/해제, 미사용4MiB 자동 회수·실제 캐시2MiB 회수/완료/반복0B 및 보호6파일 해시 동일. 새 저장 형식/FPS/엔진 변경 없음. `ios/Reports/PRJ012S406/result.md`, `runtime-verdict.json`, test.md.
- 작은 기기 소유 기록: 기존 검증 복사본에 확인된 원본 Photos ID를 연결한 새 `Library/Application Support/TaptionGeneratedDocuments/registry.json`327B 한 파일만 추가하고 회수 바이트 동일을 확인했다. 원본·프로젝트·queue payload 삭제는 없음. 큰 복사본/검수 SRT 크기·mtime와57/78큐 바이트·해시 유지. 미등록 추출물·다른 위치 native·모델은 보존한다.
- 남은 gate: 새 후보 버전/전체SHA와 iPad 설치 후 다중 삭제·잠금/부분 실패 재시도, 새 캐시 표시/비우기를 확인한다.35.24GB 복사본은 앱에서 Photos 원본 접근과 현재 프로젝트/큐/활성 참조 부재를 최종 검사한 경우만 회수하며, 실제 할당 회수 및 iPadOS 저장 공간 갱신은 아직 미검증이다. 소스/시뮬레이터로 물리 gate를 닫지 않는다.

## KEY012P405 · 외부 키보드의 연필 버튼 자막 세그먼트 편집 진입 · 실기기 전달 대기

- 요청/원인: 외부 키보드 연결 상태의 연필 버튼도 F2처럼 자막 세그먼트 편집으로 진입해야 한다. 수정 전 실제 버튼의 세로40504는 external_playback에서 subtitle_editor에 진입했고 F2의40505는 timeline에 진입했다. 가로 연필은 이미 timeline이었다. 화면 방향이 키보드 입력 씬보다 우선하는 표면 결정 불일치를 재현했다.
- 해결/허용 경로: `ios/Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift`, 기존 입력 씬/진입 정책 `ios/Taption/Core/Engine/Policy/EditorInputScenePolicy.swift`, 대응 `ios/TaptionTests/UX/EditorInputScenePolicyTests.swift`·`EditorInputCallbackVisibilityContractTests.swift`, `docs/product_behavior/KEYBOARD_INPUT_SCENES.md`, temp.md/test.md 및 `ios/Reports/KEY012P405/`. 외부 키보드의 편집 표면 결정을 기존 공통 진입 소유자로 모으고 기존 키보드/responder 획득을 사용한다. 패키지 공개 API·저장/FPS·테마 소유자는 변경하지 않는다.
- 검증 기준: 가로/세로에서 현재 플레이헤드 자막으로 연필 진입→문자 입력·↑/↓ 처음/끝·Shift+Enter 줄바꿈·Enter 종료, 연필 재탭 종료와 다시 진입을 확인한다. F2와 내부 소프트키보드의 기존 표면/종료 규칙, 문서 잠금·현재 프레임/자막 정체성·초안 저장을 보존한다. 소스/집중 검사와 시뮬레이터의 실제 버튼/로그 증거를 분리한다.
- 보존/전달: 시작25개 dirty 경로와 UIF012C404·KEY011B402·KEY011G403를 보존한다. 대표님 편집 중인 물리 iPad에 설치·종료·화면 조작/프로젝트·57/78큐 쓰기를 하지 않는다. 새 버전·커밋·푸시·TestFlight는 이번 구현 검증 범위에 추가하지 않는다.
- 소스/시뮬레이터 완료: 최종 build/test exit0·exact28/28 PASS·누락/실패/스킵0. 가로/세로 실제 영상의 연필→세그먼트 입력·↑/↓ 처음/끝·문자 입력·Shift+Enter 줄바꿈·Enter 종료·연필 재진입/재탭과 F2 재진입을 확인했다. 최종11명령/75조작·문구6상태/화면6상태/외부 씬2개 PASS, UI exact1/1·quit40529/exit0. 실제 first responder와 편집 대상UUID, 자막2개/첫 자막[0,44)/F0/87·원본25.202429fps 유지. `ios/Reports/KEY012P405/result.md`, `baseline-verdict.json`, `runtime-verdict.json`, test.md.
- 남은 gate: 마지막 확인한 물리 iPad315에는 이번 수정이 미설치다. 다음 후보 전달에서 버전/전체SHA 확인 후 실제 연결 키보드로 연필 진입·문자/줄바꿈·Enter·연필 재탭을 확인한다. 이번 키 활동은 XCTest 합성이며 현재 기기의 재현/새 save-reopen/프로젝트·큐 바이트 동일 검사는 수행하지 않았다. 초기40510/40511은 로그 경로가 상대 경로여서 전체 trace 판정에서 제외하고 절대 경로로 재실행했다. 최종 소스와 기존 독립 변경 해시를 유지했다.

## UIF012C404 · 팝업 선택 테두리의 테마별 보색 대비 · 실기기 전달 대기

- 요청/원인: 첨부 합치기 팝업에서 선택된 Overwrite의 흰 테두리가 노란 버튼 배경과 구분되지 않는다. 공통 `SubtitleActionGridButton`의 키보드 선택과 눌림 테두리가 버튼 배경과 무관한 `chromeOutline`을 사용한다.
- 해결/허용 경로: `ios/Taption/UI/Release/TouchWidgetPopupViews.swift`, `ios/Taption/UX/Common/EditorChromePalette.swift`, `ios/Packages/TaptionThemeKit/Sources/TaptionThemeKit/EditorThemeColorMath.swift`와 기존 `Tests/TaptionThemeKitTests/TaptionThemeKitTests.swift`, `ios/TaptionTests/UX/EditorChromePaletteWhiteModeContrastTests.swift`, temp.md/test.md 및 `ios/Reports/UIF012C404/`. 공통 팝업 버튼은 테마 어댑터의 의미 색상을 사용하며 패키지가 현재 팔레트의 보색 근접 색·대비/알파 합성·부족한 밝기 보정을 소유한다. 색이 없는 테마는 밝기 대비, 저블루 테마는 기존 색역 제한을 유지한다.
- 검증 기준: 36개 내장 테마·밝은/어두운/split 및 사용자 테마에서 Primary/Overwrite/Delete 버튼에 대한 선택 테두리 대비3:1 이상, 채도가 있는 버튼의 보색 근접 및 팔레트 우선/대비 보정·무채색·알파 처리/재계산을 확인한다. 실제 팝업의 선택 이동 화면과 색상 readback을 대조한다. 폭·모서리·버튼 위치·키보드/확정 동작·문서/FPS/Undo/저장 형식은 유지한다.
- 보존/전달: KEY011B402와 KEY011G403의 기존 dirty 변경을 유지한다. 대표님이 사용 중인 iPad는 조작/설치/종료하지 않는다. 이번 변경은 소스·검사·시뮬레이터에서 검증하며 후보 버전/커밋/푸시/설치는 추가하지 않는다.
- 소스/시뮬레이터 완료: 패키지 exact7/7, 최종 앱 집중 검사 exact15/15·누락/실패/스킵0, UI selector1/1·runner exit0. 36개 테마×Primary/Overwrite/Delete의108조합과 사용자·무채색·알파·저블루 색역을 통과했다. 실제 첨부 영상의 팝업9명령/40조작·선택5상태와 원본 PNG 픽셀 대비3.1331–5.6563:1을 확인했다. Overwrite→Delete→Merge N 선택 이동, 자막2행/F0/87과160×44버튼 유지 및 시뮬레이터 설정 복원 PASS. `ios/Reports/UIF012C404/result.md`, `runtime-verdict.json`, `pixel-verdict.json`, test.md.
- 남은 gate: 현재 iPad315에 이번 색상 수정은 미설치다. 다음 후보 전달에서 버전/전체SHA 확인 후 실제 외부 키보드로 팝업 선택 이동과 대표님 사용 테마의 테두리를 확인한다. 이번 UI 입력은 XCTest 합성이고 숫자 대비는 선택 상태에 대한 검증이다. 사용자 프로젝트/57·78큐의 새 바이트 검사는 수행하지 않았으며 해당 기기에 쓰지 않았다. 기존18개 독립 dirty 파일은 시작 해시와 동일하다.

## KEY011G403 · 무음 세그먼트 Shift 좌우 합치기 · 실기기 전달 대기

- 요청/원인: 대표님이 무음에서 Shift+←·→를 눌렀지만 합치기가 실행되지 않았다. 기존 키보드가 호출하는 `resolveForSegmentLongPress`는 무음 행을 제외하며 확정 소유자도 실제 자막 두 개만 허용한다. 첫 후보 화면 검증에서 F25→F51로 이동해도 이전 자막 선택이 남아 Shift+←가 그 자막의 이웃을 찾는 추가 원인을 재현했다. 편집 대상은 우선하고 일반 모드의 플레이헤드 무음을 이전 선택보다 우선한다. 최신 실기기 입력을 읽기 전용으로 회수해 선택/입력 경로를 대조한다.
- 해결/허용 경로: `ios/Taption/UI/Release/EditorCanvasView+Popups.swift`, `ios/Taption/UX/Release/SubtitleSegmentMergeProposal.swift`, `ios/Taption/UI/Release/ContentViewModel+SubtitleMerge.swift`, 대응 기존 `TaptionTests/UX/SubtitleTimelineRowsTests.swift`·`SubtitleMergeProposalActionMenuStateTests.swift`·`EditorCanvasPopupKeyboardCleanupSourceTests.swift`와 `TaptionTests/UI/ContentViewModelTests+Edit.swift`·`ContentViewModelTests+SourceSubtitleStructure.swift`, `docs/product_behavior/KEYBOARD_INPUT_SCENES.md`·`EXTERNAL_KEYBOARD_SHORTCUTS.json`, temp.md/test.md 및 `ios/Reports/KEY011G403/`. `Language/screens/help.json`과 생성 `ios/Taption/Resources/LanguageCatalog.json`·`en.lproj/Localizable.strings`·`ko.lproj/Localizable.strings`에 무음 설명을 반영한다. 무음 전용 키보드 제안과 기존 자막 타이밍/undo 커밋을 연결한다. 이전 KEY011B402의 dirty 변경은 보존한다.
- 검증 기준: Shift+←는 이전 자막, Shift+→는 다음 자막으로 무음을 붙이는 기존 합치기 팝업을 연다. 팝업 제시/취소는 문구·프레임을 변경하지 않으며 확정은 인접 자막의 문구·정체성을 보존하고 정확한 무음 프레임만 흡수한다. 첫/끝 무음과 이웃 없음, 분할 무음·noninteger FPS·반복 입력·Undo/Redo를 검사한다. 일반 자막 합치기는 유지한다.
- 보존/전달: 대표님 편집 중 iPad 앱/화면/문서에 쓰거나 설치·종료하지 않는다. 이번 구현은 소스·집중 검사·시뮬레이터에서 검증한다. 현재 설치315는 이전 후보이고 KEY011B402도 아직 미설치다. 이번 새 후보 확정·커밋/푸시·설치는 별도 전달 단계다.
- 소스/시뮬레이터 완료: 최종 build/test exit0·exact59/59 PASS·누락/실패/스킵0, 실제 첨부 영상 decoder ON·상태29항목 및 UI selector1/1 PASS. 앞 무음 Shift+→는 자막[25,50)→[0,50), 뒤 무음 F51의 Shift+←는[25,87), 분할 무음[0,12)/[12,25)는[0,25) 무음으로 합친다. 문구/UUID·canonical revision1회·취소/재시도·Undo/Redo 및 포커스 보존을 확인했다. 초기 뒤 무음 선택 실패와 검사 컴파일/조회 실패는 PASS에서 제외·보존했다. `ios/Reports/KEY011G403/result.md`, `focused-r3-verdict.json`, `runtime-verdict.json`, test.md.
- 남은 gate: 현재 iPad315에 두 수정은 미설치다. 다음 후보 전달에서 버전/전체SHA 확인 및 실제 외부 키보드로 앞·뒤/분할 무음 Shift+←·→→Enter/Esc·Undo/Redo를 검증한다. 이번 Shift는 합성 UIKeyCommand+팝업 관측이며 Enter는 HID40 수신이고 새 물리 Esc 확인이 아니다. 사용 중인 iPad와 사용자 프로젝트·57/78큐에 쓰지 않았다.

## KEY011B402 · 현재 자막 첫·마지막 프레임 이동 · 실기기 확인 대기

- 요청/원인: 편집 종료 뒤 플레이헤드가 선택 자막에 있을 때 ↑는 현재 자막 시작, ↓는 현재 자막 끝으로 이동해야 한다. 현재 일반 경로가 `selectAdjacentSubtitle`을 호출해 이웃 자막으로 이동한다. 최신 요청이 이전의 일반 모드 이전/다음 이동 계약을 대체한다.
- 해결/허용 경로: `ios/Taption/UI/Release/EditorCanvasView+KeyboardShortcuts.swift`, `ios/Taption/Core/Engine/Policy/KeyboardNavigationOverlayPolicy.swift`, 대응 `TaptionTests/UX/EditorCanvasPopupKeyboardCleanupSourceTests.swift`·`KeyboardNavigationOverlayPolicyTests.swift`·필요한 기존 탐색/단축키 검사, `ios/Taption/UX/Release/KeyboardShortcutCatalog.swift`, `Language/screens/help.json` 및 생성 `ios/Taption/Resources/*/Localizable.strings`·`LanguageCatalog.json`, `docs/product_behavior/KEYBOARD_INPUT_SCENES.md`·`EXTERNAL_KEYBOARD_SHORTCUTS.json`, temp.md/test.md와 `ios/Reports/KEY011B402/`. 기존 탐색 소유자로 선택/플레이헤드를 동기 게시한다.
- 검증 기준: ↑는 선택 자막의 첫 프레임, ↓는 배타적 종료 경계 직전의 마지막 유효 프레임이다. 반복해도 같은 선택을 유지한다. 붙은 자막·무음·첫/끝·편집 종료 직후와 noninteger FPS를 검사한다. 편집 중 글자 처음/끝과 화면 이전/다음 위젯은 유지한다. 집중 검사와 실제 영상 시뮬레이터 증거를 구분한다.
- 보존/전달: 시작 dirty는 직전 LOG011U401의 test.md 기록뿐이다. iPad 로그는 읽기 전용으로 회수하고 대표님 편집 중 기기 설치·재시작·화면 조작을 하지 않는다. 앱 후보 버전·커밋·푸시·설치는 이번 수정 검증 뒤 별도 전달 시점에 다룬다.
- 소스/검증 완료: 빌드 exit0, exact39/39 PASS·누락/실패/스킵0, 실제 첨부 영상 시뮬레이터의 선택·프레임·편집 커서·Enter 종료 후 이동21항목 PASS. 일반 모드 F0↔75, F76↔86 및 반복 입력에서 같은 자막 선택을 확인했다. 최종 UI40220의 정상 화면과 HID40 수신을 확인했다. 자막 시간 팝업을 열었던 초기 조작과 Return 합성 미수신은 제외했다. 영어/한국어 도움말·JSON·문서 검사 PASS. `ios/Reports/KEY011B402/result.md`, test.md.
- 남은 gate: 수정 코드는 현재 iPad315에 설치하지 않았다. 다음 승인된 전달에서 새 후보 확정·설치/SHA 확인 후 실제 외부 키보드의 편집 종료→↑·↓·반복 입력을 확인한다. 대표님이 편집 중인 프로젝트와57/78큐에는 쓰지 않았다.

## KEY011E397 · 편집 팝업 Enter/Esc 물리 입력 후속 검증

- 요청: 대표님이 남아 있는 편집 팝업 Enter/Esc 검증 항목을 선택해 `진행`을 지시했다. 기존314의 일반 모드 물리 Esc PASS와 구분해 편집에서 연 합치기 팝업의 취소/확정, 편집 유지와 같은 자막 재입력을 검증한다.
- 원인 후보/해결: 기존 합성 Esc는 앱 callback0이었다. 실제 키 수신 누락, 팝업 소비 후 key-up 재처리, 취소/확정 뒤 텍스트 포커스 소실을 구분한다. 검증용 실제 영상/별도 자막을 사용하며 사용자 프로젝트를 먼저 저장·보존하고 마지막에 원래 위치로 복귀한다.
- 허용 경로: temp.md/test.md, `docs/release_notes/RELEASE_v00.03.10.md`, `ios/Reports/KEY011E397/`, 기존314 handoff의 후속 검증 기록. 새 앱 코드·버전·후보·TestFlight는 추가하지 않는다. 동일 동결314 하네스의 XCTest 대상 재설치는 별도 기록한다. 수정 필요가 확인되면 정확한 입력 소유자와 근거부터 기록한다. main 커밋·푸시 승인은 유지한다.
- 검증 기준: 실제 F2→Shift+좌우→Esc 뒤 popup만 닫히고 행/문구/프레임 및 편집 대상 유지, 같은 자막 입력. 실제 Enter는 팝업만 한 번 확정하고 해당 key-up에서 편집을 종료하지 않으며, 다음 Enter가 초안 저장 후 편집을 종료한다. 기존58개 소스 검사와314 자동화24개는 해시 일치 시 재사용하고 새 물리 입력/xcresult로 이번 결과를 구분한다.
- 시작: main/upstream `ace1c535ecde8d1aebc3b782150b29c639529a7f` clean, 설치 후보314의157c3beb5. iPad14,6 연결을 새로 조회했다. 남은 물리 조합 확인 후 temp/test와 활성 릴리스에 실제 결과를 반영한다.
- 물리 확인 갱신: 대표님이 F2→Shift+→→Esc 뒤 같은 자막 입력을 ‘정상동작하네’로 확인했다. 실제 HID59/F2, 편집 중 next 팝업 취소2회(12:24:44.771Z/12:25:01.002Z), 같은 대상·26글자·F6 유지와 편집 재진입 로그를 확인했다. Enter 확정2회와 같은 key-up의 편집 유지, 별도 Enter의 종료(12:25:20.250Z)도 실제 로그로 확인했다. 합성 키 결과가 아니다.
- 남은 세부 gate: 물리 Shift+← 방향의 동일 흐름과 Enter 확정 직후 실제 문자 재입력은 해당 새 로그로 입증하지 않았다. Esc 이후 재입력은 대표님 직접 확인이며 문자 내용 자체의 로그 검증과 구분한다. `Reports/KEY011E397/physical-escape-confirmed-events.json`과 result.md 참조.
- 복귀 완료: 자동화 종료 후 정상 ‘포르쉐 바이브 최종’505행·최신 저장F42663을 유지한다. 원래 프로젝트의 대기 중 문구/타이밍 수정은 되돌리지 않았다. 큐91파일과223클립·222컷·FPS 보존, 최신 자막489개를 회수했다. 기기 자동화는 실행 중이 아니며 남은 물리 조합만 별도 검증한다.

## KEY011M395 · Shift 좌우 자막 합치기 · 실기기/Esc 남은 검증

- 확정 요청: 대표님 답변대로 **Shift+←는 이전, Shift+→는 다음 자막 합치기 팝업**이다. 일반/F2 편집 모드에서 같고, 확정 전에는 문구·행·시간을 변경하지 않는다. 초기 Shift+상하 해석은 폐기했으며 당시 증거를 현재 방향 계약의 PASS로 재사용하지 않는다.
- 원인/해결: 편집 중 Shift+좌우는 UITextView의 글자 선택으로 처리됐다. `SubtitleHardwareTextSelection.swift`, `SubtitleMultilineUITextView.swift`, `GlobalKeyboardShortcutView.swift`, `KeyboardShortcutCatalog.swift`에서 native/raw·명령 카탈로그를 같은 이웃 합치기 정책으로 연결했다. Shift+상하는 자막 처음/끝까지 글자 선택으로 복원했고, 기존 팝업의 초안·포커스 보존을 사용한다.
- 허용 경로: 위 네 입력 소유자, `EditorCanvasView+KeyboardShortcuts.swift`, `EditorCanvasView+Popups.swift`, `EditorTextInputNavigationController.swift`, 관련 `SubtitleMultilineTextInputViewTests.swift`·`GlobalKeyboardShortcutResponderTests.swift`·`EditorCanvasPopupKeyboardCleanupSourceTests.swift`·`KeyboardShortcutCatalogTests.swift`, `Language/screens/help.json` 및 생성 리소스, `docs/product_behavior/KEYBOARD_INPUT_SCENES.md`, temp.md/test.md와 `ios/Reports/KEY011M395/`. FPS·원본·저장 형식·merge 엔진 유지. 실기기 조작/설치·버전 변경은 하지 않는다.
- 완료 근거: `source-freeze-resume-r2.json`, build/test exit0·exact58/58 PASS·누락/실패/스킵0. iPad 가로/iPhone 세로에서 첨부 실제 녹화 파일과 통제 자막/decoder ON으로 좌우 방향·편집/일반·첫/끝·Enter 확정·Undo·터치 취소 후 입력을 대조한32항목 PASS. 최종 UI runner 각1/1. `horizontal-runtime-verdict.json`, `result.md`, test.md.
- 남은 원인 구분/검증: Esc 합성 receipt 뒤 팝업이 남고, instrumented began/command/ended/cancelled 이벤트는0이었다. 같은 상태의 Enter/HID40은 정상 수신됐다. 실제 Esc 입력이 처리부에 도달하지 않은 경계를 좁혔으며 물리 키보드 원인까지 단정하지 않는다. raw UIPress/명령 중복 방지·취소 후 재시도·기존 Esc+좌우 탐색 집중 검사는 PASS이나 전체 Esc 취소 PASS가 아니다.
- 다음 gate: 대표님 편집이 끝나고 실기기 검증이 가능한 후보에서 F2→Shift+←/→→Enter/Esc, 취소 후 동일 자막 입력과 실제 물리 키 수신을 확인한다. 물리 iPad/iPhone·사용자 프로젝트·57/78 큐에 접근/쓰지 않았다. 기존 main 커밋·푸시 승인은 유지한다.
- 314 실기기 갱신(DEV011P396): 설치/전체 SHA 확인, 실제 영상+합성 좌우의 일반/편집 팝업·Enter 확정·Undo·터치 취소 후 입력 PASS. 대표님 실제 Esc 수신과 팝업 취소도 확인했다. 실제 외부 키보드의 편집 모드 전체 F2→Shift 좌우→Enter/Esc 연속 흐름은 별도로 남긴다. 앞선 설치 금지는 이번 승인으로 해제됐으며 근거는 test.md와 `Reports/DEV011P396/result.md`다.
- KEY011E397 후속: 실제 F2→Shift+→→Esc의 편집 대상 복귀·사용자 재입력, Enter 팝업 확정과 다음 Enter 종료를 추가 확인했다. 물리 왼쪽 조합 및 Enter 확정 직후 문자 재입력은 남긴다. 오른쪽 흐름을 미확인으로 중복 취급하지 않는다.


## KEY011A394 · 외부 키보드 편집 중 위·아래 커서 이동

- 요청: F2로 들어간 자막 편집에서 ↑는 현재 자막 텍스트 처음, ↓는 끝으로 이동한다. Enter는 편집을 종료하고, 편집 밖의 ↑·↓ 이전/다음 자막 이동은 유지한다. 대표님 편집 중인 실기기는 조작·설치하지 않는다.
- 원인: UITextView의 bare arrow는 자막 전환 콜백을 부르고, 전역 fallback도 편집 대상 자막을 전환한다. 우선순위 key command에는 Shift 화살표만 있어 일반 화살표가 UIKit 행 이동으로 흐를 수 있다. Enter는 현재 종료 계약을 재검증한다.
- 해결/허용 경로: `ios/Taption/UI/Release/SubtitleMultilineUITextView.swift`, `ios/Taption/UX/Release/EditorTextInputNavigationController.swift`, `UI/Release/EditorCanvasView+KeyboardShortcuts.swift`, `UX/Release/KeyboardShortcutCatalog.swift`, `TaptionTests/UI/SubtitleMultilineTextInputViewTests.swift`, `TaptionTests/UX/EditorTextInputNavigationControllerTests.swift`, `KeyboardShortcutCatalogTests.swift`, `EditorCanvasPopupKeyboardCleanupSourceTests.swift`, `Language/screens/help.json` 및 생성 리소스, `docs/product_behavior/KEYBOARD_INPUT_SCENES.md`, temp.md/test.md, `ios/Reports/KEY011A394/`. 텍스트 소유자에서 현재 자막의 처음/끝 이동을 소비하고 전역 fallback도 같은 경로를 사용한다. 터치 이전/다음 위젯·FPS·시간·저장 형식은 유지한다.
- 검증 기준: 여러 줄·한글/이모지·선택 범위·조합 글자에서 처음/끝 커서와 동기화 상태를 콜백 안에 게시한다. 경계에서 반복해도 다른 자막으로 넘어가지 않는다. Shift 선택/Shift+Enter는 유지, Enter는 분할 없이 초안 저장 후 종료, 일반 모드 ↑·↓ 탐색은 기존 동작을 유지한다. exact selector 검사 및 시뮬레이터 하드웨어 입력을 검증하고 물리 키보드 gate와 구분한다.
- 구현/검증 완료: 수정 전 iPad 시뮬레이터의 F2→↓에서 편집 자막1→2 전환을 재현했다. 일반 화살표를 자막 텍스트 처음/끝으로 소비하며 선택/조합·동기화를 유지한다. build r2 exit0·exact41/41 PASS·누락/실패/스킵0, iPad/iPhone UI runner 각1/1 및 actual text/state 검증 PASS. Enter 종료 뒤 ↓·↑의 인접 자막 탐색도 유지. `ios/Reports/KEY011A394/result.md`, `runtime-verdict.json`.
- 남은 gate: 대표님이 사용 중인 iPad는 설치·조작하지 않았다. 다음 후보의 실제 외부 키보드에서 F2·↑·↓·Enter를 확인한다. 시뮬레이터 통제 영상/decoder 비활성 입력 증거로 실기기 gate를 닫지 않는다.
- 314 실기기 갱신(DEV011P396): 설치 후 실제 영상에서 수신 HID59 진입·합성 상하 처음/끝·Enter 종료·일반 상하 자막 탐색 PASS. XCTest 요청 F2→HID58, F3→HID59 차이를 기록했다. 대표님 실제 외부 키보드 전체 조합 확인은 남으며 당시 설치/조작 보류와 구분한다.


## KEY011W393 · 소프트 키보드 편집 아이콘 위젯

- 요청: 첨부 화면의 재생 위젯 위에 백스페이스·커서 왼쪽·줄바꿈(Shift+Enter)·커서 오른쪽·스페이스 순서의 아이콘 행을 추가한다. 소프트 키보드 편집 중에만 표시한다.
- 원인/해결: 기존 오른쪽 특수 버튼의 키보드 유지 및 텍스트 입력 소유자를 재사용하고, 같은 soft-break 경로로 줄바꿈을 실행한다. 재생 위젯의 실제 프레임 위에 배치해 기존 컨트롤 위치를 유지한다. 좌우는 UTF-16 중간이 아닌 한 글자 경계로 이동한다.
- 허용 경로: `UI/Release/EditorCanvasView.swift`, 신규 `EditorCanvasView+SoftwareKeyboardToolbar.swift`, `TrackpadSpecialTouchAreaView.swift`의 재사용 버튼 접근 범위, `SubtitleMultilineUITextView.swift`, `UX/Release/EditorTextInputNavigationController.swift`, `TaptionTests/UX/EditorTextInputNavigationControllerTests.swift`, 신규 `SubtitleSoftwareKeyboardToolbarTests.swift`, `Language/screens/common.json`·`help_tutorial.json` 및 생성 `ios/Taption/Resources/*/Localizable.strings`·`LanguageCatalog.json`, `docs/product_behavior/KEYBOARD_INPUT_SCENES.md`, `docs/project_reference/FEATURE_BOUNDARIES.md`, temp.md/test.md, `ios/Reports/KEY011W393/`.
- 검증 기준: 요청 순서·최소44pt 터치·한국어/영어 접근성, 소프트 키보드 편집 조건 및 정상/외부 키보드에서는 미표시, 키보드/편집 유지, 첫/중간/끝·선택/한글/이모지의 입력, 개행 한 번 및 분할/종료0, 20줄/잠금/다른 자막 오입력 방지, iPad/iPhone 배치와 시뮬레이터 실제 탭을 검증한다. iPad 설치/조작은 하지 않는다.
- 필요한 연결 범위 추가: iPhone 세로의 입력창 가림을 피하려고 위젯을 영상 내부에 배치하자, `VideoPlayerPanelView.swift`의 window gesture가 버튼 터치를 재생으로 가져갔다(39323). 이 파일의 터치 소유권 판정과 위젯 생명주기 기반 영역 제외만 추가한다. 영상의 다른 지점·기존 pan/tap 규칙은 유지하고 실제 버튼으로 재검증한다.

- 소스/검증 완료: 최종 build/test exit0·exact19/19 PASS, iPad/iPhone UI runner 각1/1과 실제5버튼 동작을 확인했다. 중간 개행·공백·삭제/좌우 이동에도 동일한 자막3개/F0–330와 편집/커서/키보드 유지. iPhone의 영상 터치 가로채기도 위젯 영역만 제외해 수정했다. 영어·한국어/Help 및 localization check PASS. 근거 `ios/Reports/KEY011W393/result.md`, `runtime-verdict.json`, `selector-verdict-r4.json`.
- 남은 gate: 대표님 사용 중인 iPad에 설치·조작하지 않았다. 실기기 후보 설치/물리 검증과, iPad 회전 중 키보드가 보이는데 end-frame height0/settle로 layoutKeyboardHeight0이 되어 위젯이 숨는 현상은 미완료다(39304–39306). 새 세로 진입 성공으로 회전 gate를 닫지 않는다. 다른 키보드 소유자를 임의로 수정하지 않았으며 `rotation-keyboard-evidence.json`에 보존했다.
- 314 실기기 갱신(DEV011P396): 실제 소프트 키보드와5버튼의 중간 개행/삭제/공백/커서 이동·포커스 유지 PASS. 기기 설치 gate는 완료했고 회전 중 height0/위젯 숨김은 미검증으로 남긴다. 기존 simulator 최초 진입으로 회전 gate를 닫지 않는다.


## SPL011I392 · 자막 분할 끝 커서의 3분할과 시간 경계 오류

- 요청: 편집 모드의 분할 동작과 끝 글자 커서에서 세 구간이 생기는 현상을 녹화/업로드 로그로 확인하고, 현재 지정한 위치에서 정확히 분할되도록 수정한다. 사용 중인 iPad 조작·설치 없이 시뮬레이터에서 검증한다.
- 원인: `splitSubtitleSegment`의 오른쪽 빈 문자열 분기가 요청 프레임을 무시하고 전체 길이의 60/20/20%로 원문·무음·`New subtitle`을 생성한다. 녹화 510→512행 및 16:25 업로드 로그의 `subtitle_segment_split_with_silence`가 같은 경로를 뒷받침한다(서로 다른 시각의 재현).
- 해결/허용 경로: `ios/Taption/UI/Release/ContentViewModel+SubtitleSegmentEdit.swift`, `ios/Taption/UX/Release/SubtitleSegmentSplitPreview.swift`, `ios/TaptionTests/UI/ContentViewModelTests+Boundary.swift`, `ios/TaptionTests/UX/SubtitleSplitDraftStateTests.swift`, `docs/product_behavior/SUBTITLE_SEGMENT_UX_SCENARIO.md`, temp.md/test.md, `ios/Reports/SPL011I392/`. 지정 시간에서 두 구간만 만들고 빈 텍스트 쪽은 무음으로 보존한다. 기존 최소 길이 0.1초 제한, FPS·원본·저장 형식을 유지한다.
- 검증 기준: 글자 처음/중간/끝, 시간 중간/양끝 최소 제한, 60000/1001fps에서 미리보기·확정의 동일한 프레임과 두 구간, 새 문구 자동 생성 0, 한 번 Undo/Redo, 인접 자막 보존, callback 내 게시를 검사한다. 실제 분할창 확인/취소와 반복 분할을 시뮬레이터로 확인하고 물리 키 입력·현재 iPad 설치와 구분한다.

- 소스/시뮬레이터 완료: 기존 60/20/20% 세 구간과 짧은 자막의 placeholder 생성 경로를 제거했다. 빈쪽은 무음, 미리보기와 확정은 같은 프레임이다. 수정 전 exact5 중4 FAIL, 수정 후42/42 PASS·실패/누락/스킵0. 실제 popup의 처음/중간/끝 확정 및 취소·Undo/Redo를 검증했다. UI runner1/1 PASS·quit/종료0. 근거 `Reports/SPL011I392/result.md`, `selector-verdict-r1.json`, `runtime-verdict.json`.
- 남은 gate: 대표님 사용 중인 iPad에는 설치·조작하지 않았다. 기존 debug entry로 production popup을 열어 실제 UI를 검사했고, 현재 메인 I는 경계 정렬로 관측돼 그 입력 자체의 3분할 재현과 수정 후 물리 키보드/편집 흐름은 다음 후보에서 확인한다. 이번 수정이 iPad에 설치됐다고 보고하지 않는다.
- 314 실기기 갱신(DEV011P396): decoder ON 실제 영상에서 기존 debug entry의 F18 고정, 실제`>` 버튼으로 끝 커서→원문0–18/무음18–30 두 구간·placeholder0·Undo/Redo를 확인했다. 물리 I 진입은 남는다. 추가 관측: 텍스트 오른쪽 끝 탭(x951,y513)이 컨트롤 경계로 반올림돼 영상 window gesture에서 재생으로 처리됐다. 안쪽 터치도 같은지와 가장자리 좌표 오차를 구분해야 한다. 후보 소스는 변경하지 않았고 `split-touch-observation314.json`에 보존했다. 후속 검증 기준은 popup 내부 좌/중/우·drag에서 재생0·커서/프레임 유지이며, 필요 owner는 `SubtitleTextSliceControlView.swift`, `TouchWidgetPopupViews.swift`, `VideoPlayerPanelView.swift`의 터치 소유권이다.


## NAV011C391 · 메인 재생 이전·다음의 자막·컷 통합 경계 이동

- 요청: 메인 재생 위젯 `<<` / `>>`가 자막 세그먼트와 클립/컷 경계 중 현재 프레임에서 가장 가까운 이전·다음 경계에 모두 멈추도록 수정한다. 대표님 iPad 편집을 유지하고 시뮬레이터에서 먼저 검증한다.
- 원인: 편집 모드 연결부는 인접 자막 시작만 탐색하는 별도 정책으로 전환한다. 일반 탐색은 NLE clip edge를 포함하지만 분석된 컷 후보를 넣지 않는다. 컷 후보 변경도 탐색 cache key에 없다.
- 허용 경로: `ios/Taption/Core/Engine/Policy/PlaybackBoundaryNavigationPolicy.swift`, `ios/Taption/UI/Release/ContentViewModel+Playback.swift`, `ios/Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift`, `ios/TaptionTests/UX/PlaybackBoundaryNavigationPolicyTests.swift`, `EditorCanvasPopupKeyboardCleanupSourceTests.swift`, `ios/TaptionTests/UI/ContentViewModelTests+PlaybackSelection.swift`, 관련 입력 콜백 기존 검사, `docs/product_behavior/KEYBOARD_INPUT_SCENES.md`, `temp.md`, `test.md`, `ios/Reports/NAV011C391/`. 기존 프레임 탐색·키보드 보존 소유자를 재사용하며 저장 형식·FPS·컷 판정 자체를 변경하지 않는다.
- 검증 기준: 일반/편집 모두 자막 시작·끝/NLE clip edge/검출 컷을 시간순으로 방문한다. 같은 프레임은 중복 방문하지 않고 경계 위에서는 다음 경계로 이동한다. 기존 marker·시작/끝 이동은 유지한다. 컷 추가·이동·삭제 후 캐시가 갱신되며 컷이 자막 내부/무음에 있어도 건너뛰지 않는다. caret 재취득이 컷 프레임을 자막 시작으로 되돌리지 않고 무음 이동으로 자막을 생성하지 않는다.
- 소스/시뮬레이터 완료: 공통 경계 정책에 검출/수동 컷을 포함하고 편집 모드도 같은 순서로 이동한다. 컷 revision으로 cache를 갱신하며 컷 내부 caret 복원은 해당 프레임을 보존한다. exact29/29·UI runner1/1 PASS, 누락/실패/스킵0. 실제 메인 버튼의 일반 모드330→450→660, 편집 모드450→330→450 및 무음/끝660→900→660→450을 확인했다. 편집/caret 유지, 자막 행3개 유지. `Reports/NAV011C391/result.md`, `selector-verdict-r1.json`, `runtime-verdict.json`.
- 남은 gate: 대표님이 편집 중인 iPad는 조작/설치하지 않았다. 다음 후보 설치 뒤 실제 프로젝트의 이전·다음 버튼, 영상/플레이헤드와 키보드 보존을 확인한다. 시뮬레이터는 통제 영상이며 실제 decoder/외부 키보드 증거로 확대하지 않는다.
- 314 실기기 갱신(DEV011P396): 실제 녹화 decoder ON·별도 통제 프로젝트의 첫 자막 안 NLE clip F15를 만들고 일반 F0→15→30→15, 편집 F30→15, 무음/끝 F60↔87을 실제 버튼으로 확인했다. 키보드/포커스·3행 유지. 장시간 원본의 분석 컷 후보 전체 탐색과 실제 외부 키보드 병용은 별도 gate다.


## KEY011N390 · 자막 중간 Shift+Enter 줄바꿈 재발

- 요청: 편집 중인 자막 중간에서 외부 키보드 Shift+Enter로 두 줄이 만들어지지 않는 문제를 확인·수정한다. KEY010F381의 구현 이후 실제 사용 재발로 분리하며 기존 물리 키보드 검증 미완료를 유지한다. iPad 편집·프로젝트를 건드리지 않고 시뮬레이터로 검증한다.
- 원인 후보: 하드웨어 Return 전달/조합키 판정, 한글 조합 중 개행, 상·하단 편집 표면의 draft·caret 동기화에 의한 덮어쓰기를 구분한다.
- 허용 경로: `ios/Taption/UI/Release/SubtitleMultilineUITextView.swift`, `SubtitleMultilineTextInputView.swift`, `ios/TaptionTests/UI/SubtitleMultilineTextInputViewTests.swift`, `SubtitleMultilineTextPolicyTests.swift`, `temp.md`, `test.md`, `ios/Reports/KEY011N390/`. 다른 소유자가 원인이면 근거와 경로를 먼저 기록한다.
- 검증 기준: 처음·중간·끝 caret 및 선택 영역에서 Shift+Enter가 개행 하나를 삽입하고 UTF-16 caret·편집·동기 표시를 유지한다. 한글 조합·이모지·20줄 제한, 일반 Enter 종료, software Return 분할을 보존한다. 실제 수신 경로와 helper 호출을 구분하고 설치/재실행 없이 실기기 로그는 필요한 범위만 읽는다.
- 소스/시뮬레이터 완료: 텍스트 시스템으로 들어온 Return이 Shift 조합으로 기록되지 않아 Shift release의 분할창을 열 수 있고, delegate의 software Return 분할 또는 일반 Return 종료로 흘러가는 세 경로를 수정 전 재현했다(r0 1 PASS/3 FAIL). 두 공통 입력 파일에서 Shift 유지 상태를 개행 처리에 연결했다. UIKit Shift press/release·개행·한글 조합·UTF-16 caret 동기화와 기존 계약을 포함한 exact50/50 PASS, 실패/스킵/누락0. 근거 `Reports/KEY011N390/result.md`, `selector-verdict-r0.json`, `selector-verdict-r1.json`.
- 남은 gate: 대표님 편집 중인 iPad에는 설치·재실행·UI 자동화를 하지 않았다. 최근 입력 로그만 읽기 전용 회수했으며 해당 Shift+Enter의 물리 이벤트는 tail에 없어 실제 입력 경로를 확정하지 않는다. 다음 설치 후보에서 실물 외부 키보드·현재 프로젝트의 중간 줄바꿈/Shift release를 검증한다. 버전 변경·TestFlight는 이번 범위 밖이다.
- 314 실기기 갱신(DEV011P396): 설치된 앱의 실제 영상/별도 자막에서 합성 Shift+Enter가 중간 개행1개만 삽입하고3행/편집/포커스를 유지했다. 실제 외부 키보드의 한글 조합·Shift release 전체 흐름은 남긴다. Help314/전체SHA와 정상 프로젝트 복귀를 확인했다.


## CUT011P388 · 전체 컷 분석 성능 개선

- 요청/우선순위 변경: 대표님이 312의 과도한 컷 분석 시간 개선을 지시했고, 이어 현재 변경의 clean main 커밋·푸시와 iPad 설치를 우선 요청했다. 기존 분석은 정상 중지·현재 문서 저장 후 교체한다. 설치 뒤 대표님 편집을 위해 iPad 조작/자동 검증을 중단하고 이후 컷 최적화는 시뮬레이터에서만 진행한다. 사용자 프로젝트·57/78 대기열은 보존한다.
- 원인: 전체 캐시 준비가 끝나야 첫 경계를 게시한다. 312 실행 직전 자원 예산은 열 회복 유예 중 background였고, 실행부는 그 우선순위를 작업 전체에 고정한다. 이후 예산이 utility로 회복돼도 기존 작업에는 반영되지 않는다. 입력 경로별 디코딩 비용은 별도 측정하며 캐시 API 이름만으로 원인을 단정하지 않는다.
- 해결/허용 경로: `Core/Release/Media/VideoCutAnalysisWindowedRunner.swift`, 같은 폴더의 컷 전용 실행 정책, `UI/Release/ContentViewModel+ManualMediaAnalysis.swift`, `TaptionTests/Core/Media/VideoCutAnalysisWindowedRunnerTests.swift`, 컷 실행 정책 테스트와 `TaptionCutAnalysisRuntimeBoundaryTests.swift`, 해당 계약 `FEATURE_BOUNDARIES.md`, temp.md/test.md와 `Reports/CUT011P388/`. 구간별 현재 자원 예산을 적용하고 첫 결과 대기 시간을 줄인다. 봉인 엔진·FPS·프레임·자막 문구·프로젝트 저장 형식은 변경하지 않는다.
- 검증 기준: 시작 시 열 제한→회복 및 정상→제한의 우선순위 전환, 취소 전파, 4096 경계의 누락/중복/프레임 이동 0, 기존 컷 판정·자막 자동 스냅 유지, 같은 실제 입력에서 첫 컷·전체 시간·메모리/발열 비교. 물리 실행 전 소스 집중 검사를 완료한다. 기존/새 후보 및 시뮬레이터/실기기 수치를 구분한다. 실제 원본 iPad 성능 측정은 편집 복귀 요청에 따라 미검증으로 남긴다.

- 설치 추가 허용 경로: 소스 동결 후 `ios/Taption/Core/Common/AppVersion.swift`, `ios/taption.xcodeproj/project.pbxproj`, `ios/TaptionTests/TaptionTests.swift`, 활성 `docs/release_notes/RELEASE_v00.03.08.md`→`RELEASE_v00.03.09.md`, 해당 handoff 증거. 컷/실행 정책 집중 검사를 재사용하고 새 버전 checkpoint·빌드·설치/출처 readback·보존만 확인한다.

- 설치 완료: main 후보 `e57a8c13d`를 푸시하고313 설치/실행/전체SHA를 확인했다. 설치 전후 프로젝트430·큐91파일이 동일하다. UI/자동 후속은 종료·PAUSED이며 iPad는 대표님 편집용이다. 남은 성능 작업은 시뮬레이터만 사용한다. 전체 시간/실영상 정확도 완료로 닫지 않는다.
- 시뮬레이터 후속: CUT011V389의 +5 이하 VAD 내부 생략을 구현하고 exact19/19를 통과했다. 통제영상 주 분석/진단은40.33%·첫 게시는71.56% 감소했으나 전체 iPad 실행시간은 미검증이다. 해당 완료 항목은 test.md와Reports/CUT011V389에 보존하고 여기서는 실제 원본의 전체 성능 미완료를 유지한다.

## STT011Q387 · 전체 자막 음성 대조·개선 및 iPad 재생성 비교

- 요청/승인: 연결된 iPad의 자동 생성 자막 전체를 각 세그먼트 음성과 대조하여 오타·누락 및 원인을 조사·수정한다. 검수본을 ‘포르쉐 바이브 최종’으로 별도 저장한다. 개선 코드를 검증하는 동안 설치하지 않고, 검수본 보존과 소스 검증이 끝나면 main 커밋·푸시 → 새 iPad 후보 설치 → 동일 원본의 자동 자막·컷 구분 → 검수본과 개선 전후 비교까지 수행한다. 원본 외부 업로드·TestFlight는 요청 범위가 아니다.
- 보존/원인 분리: 현재 설치본·실제 선택/실행 모델·현재 프로젝트·raw STT·원본 음성과 프레임 매핑을 먼저 고정한다. 기존 57/78 큐·사용자 프로젝트를 유지하고 검수본과 재생성본은 별도 프로젝트로 만든다. decoder 오인식, VAD/planner 제외, 병합·소유 구간, 최종 게시/스냅을 구분하며 STT010M382·STT011G385 근거를 재사용한다.
- 검수 기준: 모든 비어 있지 않은 자막과 빈 구간에 대해 로컬 음성 인식 결과·기존 문구·문자 차이·누락 후보·판정 및 수정 근거를 표로 남긴다. 서로 독립적인 인식 결과와 문맥/원음 확인을 구분하며 불명확한 발화를 정답으로 꾸미지 않는다. 불일치가 있는 비교 대조군으로 검증기가 오류를 실제로 잡는지 확인한다. 원본 FPS/타이밍/컷/화자 및 수동 수정은 의도된 변경만 적용한다.
- 초기 조사 소유자: CODEMAP의 Auto Caption/Whisper runtime planner·aggregation·VAD·STT2 empty-gap/final publication 및 관련 테스트, 기존 FCPXML/원본 자막 저장·가져오기 소유자. 정확한 앱 소스 변경 경로는 재현 후 별도로 고정한다. 현재 쓰기 범위는 temp.md/test.md, Reports/STT011Q387/의 로컬 검수·비교 산출물 및 명시적으로 요청한 별도 iPad 프로젝트다. 기능 소스·버전/활성 release note 변경은 원인/검증 후 확정한다.
- 1차 확정 소스 범위: `ios/Packages/TaptionSpeechRuntimeKit/Sources/TaptionSpeechRuntimeKit/Planning/SpeechRuntimeProgressivePlanner.swift`, 같은 패키지의 `Tests/TaptionSpeechRuntimeKitTests/SpeechRuntimeProgressivePlannerTests.swift`, `ios/TaptionTests/Core/Speech/WhisperRecognitionAggregatedDecodeTests.swift`. 이미 인식한 overlap 문맥이 VAD 게시 공백에서 어느 창에도 배정되지 않거나 stable 상태로 전환되지 않는 재현을 수정한다. 실제 decode 입력·호출 수·기본 전략·raw VAD 정책은 유지하고, 겹침 영역의 단일 소유와 stable 게시 범위만 함께 맞춘다. 원본 전체 대조에서 추가 원인이 확인되면 다른 소유자 변경 전에 기록한다.
- 같은 planner 내 추가 입력 보완: 원본 인사말을 재인식했고, 기존 VAD 903범위의 35.4675~37.5888초가 기본 경로에서도 입력에서 빠지는 재현을 재확인했다. overlap-merge의 짧은 공백 병합을 이미 쓰는 3초 문맥 길이에 맞춘다. 단순 정규화 범위 계산상 2→3초 변경의 추가 입력은 전체 29:56에서 약 12.29초이며 실제 planner 합계는 별도 기록한다. 긴 무음·raw 정책·모델·8초 기본 창·FPS는 유지한다. 앞 항목의 ‘decode 입력 불변’은 소유권 수정 자체에만 해당한다. 같은 테스트 두 경로에 실제 누락 기하/다른 길이/진짜 무음 대조를 추가한다.
- STT2 검증 추가 범위: `ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionEmptyGapRecovery.swift`와 `ios/TaptionTests/Core/Speech/WhisperRecognitionEmptyGapRecoveryTests.swift`, `WhisperRecognitionEmptyGapRecoveryRunnerTests.swift`. 전체 원음 대조에서 동일 구간의 두 모델이 앞뒤 문장 일부를 다르게 포함한다. 기존 정책은 해당 문구가 같아도 추가 단어가 있으면 항상 거절한다. 신뢰할 수 있는 STT2 단어 시간/문구가 해당 secondary row 전체와 일치할 때만 후보 시간 안의 단어를 정확 비교한다. 시간 근거 없음·낮은 단어 신뢰도·다른 단어는 기존 거절을 유지한다. 퍼지 문구 일치, 새 모델 호출, 기존 자막 덮기는 추가하지 않는다.
- 저장 복원 회귀 추가 범위: `ios/Taption/UI/Release/ContentViewModel+Import.swift`, `ios/TaptionTests/UI/ContentViewModelTests+SourceSubtitleStructure.swift`. 309 실기기에서 컷 223개인 기존 프로젝트에 검수 SRT 498개를 가져와 새 파일로 저장한 뒤 재열면, 남아 있던 이전 source domain/overlay가 490개 옛 자막을 다시 덮는다. 새 자막 문서 교체 경로에서 이전 source session을 먼저 해제한다. 원래 프로젝트 파일·컷·FPS는 보존하고, 단일 원본 및 잘린 타임라인 저장·재수화 회귀를 검사한다. 기존 앱에서는 자막 닫기→가져오기로 같은 전환을 수행하여 설치 전에 검수본을 만든다.
- 이름 변경 회귀 추가 범위: `ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift`, `ios/TaptionTests/Core/LocalAISSProjectStoreRenameDuplicateTests.swift`와 위 source subtitle 저장 테스트. 309에서 검수본 498개/223클립 재열기는 통과했으나 최종 이름 변경 후 frame sidecar의 project_identity가 이전 이름에 남아 Photos 프로젝트가 열리지 않는다. 원본과 frame sidecar를 먼저 검증하고 이름 변경/복제의 새 identity로 기존 canonical 저장 API를 통해 다시 묶는다. 실패 시 원래 파일명을 복구하고 hash/identity 검사를 약화하지 않는다. 검수본은 기존 앱 설치를 유지한 채 백업 복사본에서 같은 canonical API로 복구하고 실제 재열기를 확인한다.
- 후보 전달 허용 경로: source freeze 뒤 `ios/Taption/Core/Common/AppVersion.swift`, `ios/taption.xcodeproj/project.pbxproj`, `ios/TaptionTests/TaptionTests.swift`와 활성 `docs/release_notes/RELEASE_v00.03.05.md`→`RELEASE_v00.03.07.md`를 함께 바꿔 311 후보를 만든다. 310은 설치 전 이름 변경 회귀 발견으로 전달하지 않았고 수정 동결 후 311로 확정한다. 새 버전 검사/집중 checkpoint 뒤 승인된 main commit/push 및 동일 revision iPad 설치를 진행한다.
- 전달/1차 실영상: 311 소스 `a15b0907e5b23c822516d763f420d8956eb20bd0`를 clean main에서 커밋·푸시·빌드·설치하고 도움말 SHA를 읽었다. 설치 전후 기존 프로젝트 312개 파일 및 57/78 큐 91개 파일의 바이트/해시가 동일하다. 같은 Photos 원본의 새 자막·컷은 33분 13.909초에 완료됐다. 새 컷 222개는 기존과 프레임 단위로 모두 같다. 507개 자막은 검수본과 문자 차이가 14.022%로 기존 8.585%보다 크므로 품질 개선 PASS가 아니다. STT2는 thermal_gate로 실행되지 않았고 ‘포르쉐 바이브 STT1 311’로 별도 보존했다.
- 재검증/조건 분리: 기기 로그가 nominal로 돌아온 후 1차 결과를 앱에서 복제하여 컷 분석을 끈 자막 단독 실행을 시작했다. 기존 Start 계약이 223클립을 1클립으로 초기화했으므로 컷 유지 비교가 아니다. 저장 프로젝트의 NLE asset 경로에서 VAD가 speech_region_extraction_failed로 실패해 전체 음성 225창으로 전환됐다. 동일 모델이어도 1차 Photos/VAD 215창과 입력 계획이 다르므로 동시 컷 유무만의 A/B로 주장하지 않는다. 회수한 실제 처리 CAF는 Mac AVFoundation duration/track/첫 샘플 읽기 PASS이며 iPad 순간 실패의 근본 원인은 미확정이다.
- 2차 확정 추가 수정: `ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionLanguageResolver.swift`, `WhisperKitRecognitionRuntime.swift`, `ios/TaptionTests/Core/Speech/WhisperRecognitionLanguagePinPolicyTests.swift`. 311 두 번째 실행은 VAD 실패 뒤 음악이 있는 0~30초에서 영어를 선택해 한국어 영상 전체를 영어로 고정했다. 유효한 음성 범위가 없으면 전역 언어 감지를 생략하고 기존 decoder의 창별 자동 감지를 유지한다. 명시적 사용자 언어와 실제 VAD 음성 기반 감지는 보존한다. 없는 음성 근거를 시스템 언어로 대신하지 않는다. 집중 검사와 새 후보 설치 후 같은 실패 조건에서 한국어 발화를 확인한다.
- 312 후보/물리 제한: 위 언어 수정 exact 14/14 PASS 뒤 source freeze·00.03.08(312) 확정, 버전 checkpoint exact 1/1 PASS. 버전 소유자 3곳과 활성 release note를 312로 이동한다. 두 번째 311 결과는 289개 자막/1클립으로 저장·회수됐고 raw STT1도 보존했다. 이 결과는 영어 오감지로 검수본 문자 차이 96.870%이며 개선으로 취급하지 않는다. 현재 iPad가 XCTest의 ‘Enable UI Automation’ 암호 재인증을 요구하므로 312의 화면 실행·새 자동 생성·재열기는 대표님 인증 뒤 이어간다. 사용자에게 인증을 요청했고, 가능한 빌드·설치·보존 검증은 계속 진행한다.
- 312 전달 완료/다음 시작점: 소스 `77961812d88e582f7986e90289230b855e33c701`의 main 커밋·푸시·clean·기기 빌드/서명·설치/실행, CoreDevice 00.03.08(312) readback을 확인했다. 설치 전후 프로젝트385·큐91파일 바이트/해시 동일. 대표님 UI Automation 재인증 후 앱 내 SHA와 ‘포르쉐 바이브 최종’ 재열기를 확인하고 별도 자동 생성본에서 언어 자동 감지/새 전체 자막 비교를 끝낸다. 원래 프로젝트와 57/78큐를 유지한다. 311에서 만든222컷과 검수498개·실패507/289개 결과는 이미 모두 회수했다. 실제 STT2는 thermal gate 미검증, NLE 음성의 약0.1% 누적 시간 차이·VAD 실패 원인은 별도 확인이 필요하다. 근거/재개 정보는 `Reports/STT011Q387/result.md`와 `test.md`다.
- 2026-10-11 재개: 대표님 `temp.md 실행` 요청으로 312 설치본의 남은 물리 검증을 이어간다. main/upstream `28036b3ca` 일치·clean, iPad 연결·설치 버전312·정상 Home 화면을 다시 확인했다. 기존 집중 검사/빌드/설치를 반복하지 않고 UI 인증 상태→도움말 SHA→검수본 재열기→별도 재생성·전수 비교 순서로 진행한다. 허용 경로는 기존 temp.md/test.md/Reports/STT011Q387/ 및312 handoff·활성 릴리스 결과 기록, 별도 검증 프로젝트다.
- 재개 결과: 06:06 KST UI runner는 iPadOS 암호 인증 대기 후 초기화 시간 초과로 끝났다(앱 검증 실패와 구분). 대표님께 직접 인증을 요청했고 동일 전제로 재시도하지 않는다. 로컬 CAF 전체 3,594버퍼/28,747,696샘플에서 읽기 오류·잘못된 블록0, 원본 MP4의 AVFoundation track mapping은 영상/음성 모두 시간 배율1이다. 기기 NLE/current asset의 메타데이터·VAD 실패 오류는 여전히 미확정이다. 두 번째311의 223클립 유지 기록은 실제 저장1클립과 reset 로그로 정정했다. 312 재생성 시 언어 자동 감지와 컷 재분석·저장/재열기를 별도로 입증한다. `resume-312-evidence.json` 참조.
- test.md 실행 재개: main/upstream `871a3f9ce` 및 clean,312 동결15파일 해시 일치·버전 검사를 확인했다. 기존 정확 selector27개는 각 xcresult 근거를 재사용했다. Home 확인 후06:12 UI 연결을 실행했으나 XCTest 암호 인증 요구로 초기화 시간 초과(exit65), 요청 본문 실행0이었다. 소스/버전/설치·프로젝트/큐 변경 없음. 대표님께 직접 인증을 요청했으며 이후 전체 재생성·저장/재열기·전수 비교는 계속OPEN이다. `testmd312-execution.json`.
- 인증 후 재개: 대표님이 iPad XCTest 암호 인증 완료를 알려주셨다. 기존312 바이너리에서 UI 세션을 다시 연결해 설치본 SHA와 검수본 재열기를 먼저 확인한 뒤 별도 프로젝트의 언어 자동 감지·전체 자막/컷 재생성과 저장/재열기·전수 비교를 진행한다. 기존 소스·허용 기록 경로·보존 범위를 유지한다.
- 312 실영상 조건: 검수본498자막/223클립 재열기와 도움말 전체SHA 일치를 확인했다. 이전 자동 생성 복사본을 native 복제·이름 변경해 ‘포르쉐 바이브 자동 312’에서 실행한다. 같은Large STT1/Turbo STT2 전체 비교를 선택했다. 별도 VAD 단계 토글은 껐지만 STT 내부 VAD는 실제 실행되어 speech_region_extraction_failed로 실패했고, 225창과 missing_speech_evidence 언어 감지 보류를 확인했다. VAD를 생략했다고 해석하지 않는다. 자막 완료·저장 뒤 컷+10을 별도 실행하여 결과를 함께 저장/재열기한다. `generation-312-request.json`.
- 312 진행 관측: 13:50 KST 전체 자막 생성을 시작했다. 13:51 UI runner는 signal kill로 종료됐으나 정상 앱의 생성은 유지됐으며, 13:56 실제 화면에서 한국어 자막과34.93~37.04초 인사말 복구를 확인했다. 이름 오인식은 남아 있고 전체 완료/품질 PASS는 아직 아니다. 생성 중 앱은 중단하지 않으며 완료 후 필요한 UI 세션만 재연결한다. `generation-312-progress-readback.json`, `ui-authenticated-312-summary.json`.
- 312 자막 완료/컷 진행: 14:00 KST까지596.162초에460문구/447gap이 생성됐고 별도 프로젝트 Save·현재SRT·프레임/raw 결과를 회수했다. 검수본 문자 차이16.676%로 영어 오고정96.870%는 개선됐지만 기존8.585%보다 나빠 전체 품질PASS가 아니다. STT2·빈 구간 복구는 thermal_gate로 미실행이다. 14:03:51 KST 같은 프로젝트에서컷+10/자동스냅ON을 별도 시작했으며 완료·저장/재열기·최종 보존을 이어간다. `generation-312-timing.json`, `generation-comparison-precut312.json`, `generation-312-cut-events.json`.
- 자동 후속 실행: 이 채팅의 `ipad-312` 후속 실행을 10분 간격으로 등록했다. 진행 중 앱을 유지하고 변화가 없으면 알리지 않는다. 컷 완료 후 저장·재열기·프레임/자막 비교·원본과 57/78 큐 보존·결과 문서 커밋/푸시를 마친 뒤 자동 후속 실행을 중지한다. 완료되지 않은 품질/실기기 항목은 그대로 남긴다.
- 컷 지연 조사(15:15 KST): 대표님 시간 확인 요청으로 실행 조건을 대조했다. 70분 54초 경과·표시 22.2%이며 첫 경계 이벤트가 없다. 현재 진행률은 소스 매핑상 디코딩·특징 준비 단계이고 whole_cache는 전체 준비 후 첫 경계를 게시한다. thermal 0/메모리 normal이다. 이전 311의 33분 5.759초 컷은 Photos/automatic_concurrent/single_level, 현재는 NLE/standalone_manual/all_levels·adaptive_safe라 통제 A/B가 아니다. +10에서 all_levels 기본 특징 설정도 +10이므로 API 이름만으로 지연 원인을 확정하지 않는다. 디코딩·특징 추출·스케줄링 비용 분리는 미완료이며 분석을 유지한다. 앱 수정 없이 `cut-delay-312-investigation.json`과 실제 화면을 보존했다. 완료 기준에 첫 결과·전체 시간과 입력 경로별 원인 구분을 유지한다.
- 완료 기준: 전체 구간 검수표, 오타/누락 원인 및 일반화 가능한 코드 수정·집중 검사, ‘포르쉐 바이브 최종’ 저장/재열기, 동결 후보 main/원격 일치·clean·iPad 설치본 SHA, 동일 입력/모델 조건의 새 자막·컷 완료/저장/재열기와 검수본 기준 오류·누락·타이밍·비용의 전후 수치. 확인 불가/불명확 발화와 하네스 문제는 분리한다.

## STT011G385 · STT2 선택 시 빈 무음 구간 추가 인식·재검증

- 전달 갱신(REL011I386): 00.03.05 (309), 소스 `6f7955d1fe55492b5e55d336d21f3fcbfdfabfe8`의 main 커밋·푸시 및 iPad 정상 설치·도움말 SHA 확인·기존 프로젝트 재열기를 완료했다. 해당 기능의 실제 외부 키보드/모델 품질 검증은 아래 미완료 기준을 유지한다. 설치·재실행 보류였던 이전 기록은 당시 상태다.

- 요청: 자막 생성이 완료되면 비어 있는 무음 세그먼트만 자동으로 추가 인식하고, 추가 결과를 STT2로 다시 검증한다. STT2를 선택한 실행에만 적용한다.
- 원인/연계: 기존 selective STT2는 저신뢰 자막과 VAD가 음성으로 판정한 누락 구간을 중심으로 제한된 재검사만 수행한다. STT010M382처럼 VAD가 음성을 무음으로 잘못 분류한 빈 구간은 재검사에서도 제외될 수 있다. 기존 인사말 조사 결과를 재사용하되 새 기능의 실제 인식 성공으로 간주하지 않는다.
- 해결/실행 범위: 1차 완료 결과의 비어 있는 구간을 원본 프레임 기준으로 산출하고, 선택된 1차 모델의 추가 인식 → 선택한 STT2의 해당 결과 검증을 한 번만 수행한다. STT2 미선택·사용 불가이면 기존 경로를 보존한다. 기존 자막/수동 편집/동시 수정 영역은 덮지 않고, 실제 무음에 자막을 강제 생성하지 않는다. 무제한 반복과 원본 외부 전송은 하지 않는다.
- 조사 소유자: `ContentViewModel+WhisperRecognitionExecution.swift`의 완료/STT2 연결, `WhisperKitRecognitionRuntime.swift`의 bounded range 인식, `WhisperRecognitionSelectiveSTT2Policy.swift`, 관련 Apple Speech STT2 연결과 집중 테스트. 순수 gap 계획·검증 정책을 별도 소유자로 두며 정확한 변경 경로는 코드 조사 후 고정한다. 기록은 temp.md/test.md와 Reports/STT011G385/, 계약 변화는 FEATURE_BOUNDARIES/CODEMAP의 해당 부분이다.
- 확정 변경 경로: 기존 runtime/선택 정책은 재사용하며 수정하지 않는다. 새 `Core/Release/Speech/Whisper/WhisperRecognitionEmptyGapRecovery.swift`가 프레임 계획·확인·단일 추가 실행 상태를 소유하고, 새 `UI/Release/ContentViewModel+WhisperEmptyGapRecovery.swift`가 모델/요청/자원/진행 표시를 연결한다. `ContentViewModel+WhisperRecognitionExecution.swift`에는 완료 연결 및 기존 packet/Apple STT2 helper 공유만 변경한다. 새 `WhisperRecognitionEmptyGapRecoveryTests.swift`와 `WhisperRecognitionEmptyGapRecoveryRunnerTests.swift`, `AppUIStrings.swift`의 진행 문구 2개, `Language/screens/video_analysis.json` 및 생성된 LanguageCatalog/Localizable.strings, FEATURE_BOUNDARIES/CODEMAP/temp/test/Reports를 허용한다. 기존 CUR/UND dirty 변경은 해시로 보존한다. 기존 STT2 완료 뒤 아직 빈 구간에 대해 추가 STT1 → 해당 결과 STT2 순서로 한 번만 실행하며 최종 언어/타이밍 게시 경로는 한 번만 통과한다.
- 검증 기준: STT2 off 추가 호출 0, on에서 빈 구간만 대상·기존/사용자 편집 불변, VAD false negative 구간 포함, 재시도/검증 1회 제한, 중복·경계/FPS·취소/실패/발열/메모리·오래된 요청 결과 차단, 원시 결과·최종 결과 provenance 구분. 집중 실행과 실제 iPad 모델/원음 검증을 구분하고 진행 중 iPad 분석을 중지하거나 설치·재실행하지 않는다.
- 회귀 검사 연결: `ContentViewModelTests+WhisperProgressive.swift`의 `stt2FinalPacketIsPublishedExactlyOnceByMenuOwner`는 공유 helper의 기존 `private` 선언 문자열을 범위 구분자로 사용한다. 내부 공유로 변경된 두 선언의 탐색 문자열만 실제 소스에 맞추고 기존 1회 게시·deferred final 조건은 유지한다. 이 테스트 경로만 허용 목록에 추가한다.
- 구현/집중 검사 완료: STT2 완료 경로 뒤 남은 빈 프레임 구간만 최대 30초씩 순차 재인식하며, 1차 모델 해제 후 STT2가 같은 문구를 확인한 후보만 추가한다. VAD는 빈 구간 제외 조건으로 사용하지 않는다. 단어가 다르거나 두 결과 중 신뢰도가 부족하면 무음을 유지하고 반복 재시도하지 않는다. 기존 언어/최종 타이밍/게시 경로는 한 번만 실행한다. build r1/r2 PASS, exact 34/34 PASS·실패/스킵/누락 0(30개 r1 + suite 보정한 4개 r2), 한·영 진행 문구·문서 검사 PASS. 이전 CUR/UND dirty Swift 16개 해시 동일, 허용 범위 밖 0. `Reports/STT011G385/final-verdict.json`, `result.md`.
- 남은 실제 검증: 테스트는 독립적인 가짜 decoder 출력과 기존 게시/편집 회귀를 사용했다. 실제 Whisper/Apple 모델 추론·원음 청취·무음 오탐·34~37초 인사말 복구·iPad 시간/메모리/발열·저장/재열기는 미검증이다. 진행 중 iPad 분석을 유지해 설치/재실행하지 않았으며 버전 변경·stage/commit/push·TestFlight도 미실행이다. STT010M382의 최초 VAD/planner 원인 자체는 별도 미완료 항목으로 남긴다. 소스 기반 검사에서 이미 바뀐 자동 교정 getter 구분자 1곳도 실제 함수 표현에 맞췄으며 게시 조건을 약화하지 않았다.

## UND011F384 · 실행 취소/다시 실행 시 변경 위치로 이동

- 전달 갱신(REL011I386): 00.03.05 (309), 소스 `6f7955d1fe55492b5e55d336d21f3fcbfdfabfe8`의 main 커밋·푸시 및 iPad 정상 설치·도움말 SHA 확인·기존 프로젝트 재열기를 완료했다. 해당 기능의 실제 외부 키보드/모델 품질 검증은 아래 미완료 기준을 유지한다. 설치·재실행 보류였던 이전 기록은 당시 상태다.

- 요청: 모든 편집 스냅샷의 Undo/Redo에서 바뀐 자막 세그먼트 또는 해당 위치로 플레이헤드를 이동하고 편집 창도 함께 포커싱한다. 단순 데이터 복원만으로 변경 위치가 보이지 않는 문제를 수정한다. ‘다시 시작’은 같은 요청에서 명시한 ‘다시 실행(Redo)’으로 해석한다.
- 원인 후보: 스냅샷의 대상 UUID/프레임 미보존, Undo/Redo 복원 후 seek 호출 누락, UI에서 현재 플레이헤드로 다시 덮는 경로를 구분한다.
- 조사/허용 소유자: `UX/Release/SubtitleEditHistory.swift`, `SubtitleEditHistoryFocusResolver.swift`, `UI/Release/ContentViewModel+SubtitleEdit.swift`, Undo/Redo UI 연결부 및 해당 집중 테스트. 정확한 변경 경로를 조사 후 고정한다. 기록은 temp.md/test.md/Reports/UND011F384/. 기존 CUR011S383 변경은 보존하며 진행 중 iPad 분석·편집을 중지하거나 설치/재실행하지 않는다.
- 검증 기준: 자막 텍스트·이동/경계·추가/삭제·분할/병합 및 clip/source snapshot의 Undo/Redo에서 대상 UUID가 살아 있으면 해당 구간, 삭제된 경우 변경 위치로 이동한다. video/playhead/editor selection이 같은 프레임을 가리키고 복원 자체는 추가 Undo를 만들지 않는다. 프레임/FPS·원본·문서/저장 의미 및 빈 history 동작을 보존한다. 스냅샷을 여러 번 왕복해도 이동 대상이 현재 탐색 위치로 바뀌지 않아야 한다.
- 확정 원인/경로: Undo/Redo는 focusTarget만 게시하고 seek하지 않으며, resolver는 gap과 subtitle 비변경 스냅샷을 제외한다. `SubtitleEditHistory.swift`에 이전 기록과 호환되는 optional navigation anchor를 추가하고 `SubtitleEditHistoryFocusResolver.swift`가 복원 방향의 실제 변경 위치를 결정한다. `ContentViewModel+SubtitleEdit.swift`에서 모든 복원·재투영 후 공통 seek와 NLE player 재구축을 같은 목표로 게시한다. `ContentViewModel+SpeakerAvatarPerformance.swift`는 직접 history 등록의 anchor 전달만 추가한다. `SubtitleEditHistoryTests.swift`, `SubtitleEditHistoryFocusResolverTests.swift`, `ContentViewModelTests+Edit.swift`, `ContentViewModelTests+NLEClipEditing.swift`와 새 `ContentViewModelTests+HistoryNavigation.swift`를 집중 검증 범위로 고정하며 FEATURE_BOUNDARIES.md에 history의 위치 소유자를 기록한다. 기존 ‘NLE Undo가 탐색 위치를 보존’ 테스트 기대는 대표님의 새 위치 이동 요구로 대체한다.
- 소스/시뮬레이터 완료: 편집 위치를 스냅샷에 보존하고 최종 복원된 자막·마커·클립 또는 삭제 위치로 동기 seek한다. build r2 성공, exact 집중 39/39 PASS·실패/스킵/누락 0(34개 r2 + 그룹명 보정한 원본 자막 5개 r3), UI runner 1/1. 두 자막의 실제 버튼 Undo/Redo 4회에서 330→0 및 0→330프레임 이동, 텍스트 복원·위 편집 창 선택·아래 타임라인 일치를 관측했다. `Reports/UND011F384/result.md`, `focused-final-verdict.json`, `runtime-verdict.json`.
- 남은 gate/호환성: iPad 분석을 중단하지 않기 위해 설치·재실행·실물 외부 키보드 검증을 하지 않았다. 버전 확정·commit/push·배포도 이번 요청에서는 미실행이다. 이전 자막/마커/클립 기록은 차이로 위치를 계산한다. 위치를 저장하지 않았던 과거 화면 설정 전용 기록은 당시 위치를 복구할 수 없어 현재 프레임을 유지하며, 새 기록부터 위치를 보존한다. 이전 CUR 소스 7개 해시 동일·이번 허용 범위 밖 변경 0.

## CUR011S383 · 자막 세그먼트와 편집 창의 커서 동기화

- 전달 갱신(REL011I386): 00.03.05 (309), 소스 `6f7955d1fe55492b5e55d336d21f3fcbfdfabfe8`의 main 커밋·푸시 및 iPad 정상 설치·도움말 SHA 확인·기존 프로젝트 재열기를 완료했다. 해당 기능의 실제 외부 키보드/모델 품질 검증은 아래 미완료 기준을 유지한다. 설치·재실행 보류였던 이전 기록은 당시 상태다.

- 요청: 아래 자막 세그먼트에서 커서를 지정하면 자막 편집 창에도 같은 자막·문자 위치의 커서를 표시하도록 수정하고, 연결된 iPad로 실시간 원인을 확인한다. 진행 중인 분석·사용자 편집을 유지한다.
- 원인 후보: 두 입력 표면의 selection/caret 전달 누락, 실제 responder와 표시 커서의 소유권 충돌, 같은 자막 재선택 때 갱신 누락을 구분한다.
- 조사/허용 경로: `UI/Release/EditorCanvasView+Keyboard*.swift`, `SubtitleMultilineTextInputView.swift`, `SubtitleMultilineUITextView.swift`, `SubtitleEditorRowComponents.swift`, `SegmentTimelineBlockView.swift`, `EditMode/EditModeSubtitleOverlayView.swift`, `UX/Release/EditorTextInputNavigationController.swift`와 해당 집중 테스트 및 호출 연결부. 기기 읽기 전용 연결/입력 로그와 커서 관측을 먼저 확보하고 변경할 정확한 소유자를 고정한다. temp.md/test.md/Reports/CUR011S383/에 기록한다.
- 검증 기준: 동일 자막에서 커서를 옮길 때 두 표면의 UTF-16 위치/선택이 즉시 일치하며 responder는 하나다. 한글 조합·이모지·줄바꿈·다른 자막 이동·F2/Enter·스크럽을 보존하고, 커서 이동만으로 문서/Undo/자막/프레임을 변경하지 않는다. 소스/시뮬레이터와 실기기 관측을 구분한다.
- 실시간 근거: 01:53:53 KST 대표님 재현 직후 기기 input.jsonl을 회수했다. timelineBlock의 같은 자막 ID가 first responder이며 편집 창은 activeEditingSubtitleEditorID가 비어 일반/전체 문장 표시로 간다. 이 표시부에는 문자 커서 consumer가 없다. CoreDevice 연결은 localNetwork로 보고하지만 이번 로그 회수는 성공했다.
- 확정 수정 경로: `SubtitleEditorRowComponents.swift` 전체 문장 표시, 새 `SubtitleEditorSynchronizedTextView.swift` 읽기 전용 표시 consumer, `SubtitleMultilineTextInputView.swift`의 UIKit 직접 구독/비활성 selection 역전파 차단 및 해당 UI 테스트. 기존 EditorTextSynchronizationStore가 상태를 소유하고 새 뷰는 표시만 담당한다. 자막 저장·FPS·컷/STT·retained transcript 소유자는 변경하지 않는다.
- 화면 검증에 따른 추가 소유자: 외부 키보드는 `landscape_normal` 배치를 유지하므로 위 전체 문장 overlay가 표시되지 않는다. `SubtitleEditorScrubTranscriptSurface.swift`의 상시 표시 행, `SubtitleEditorPanelView.swift`의 store 연결, `SubtitleEditorScrubSurfacePromotionTests.swift`를 허용 경로에 추가한다. 기존 행 높이·스크롤·문서와 promotion 정책을 유지하면서 실제 편집 중인 행에만 같은 읽기 전용 consumer를 연결한다. 문자 이동으로 행 packet을 재구축하거나 스크롤을 변경하지 않는 native 검사를 추가한다. 이전 retained transcript 미변경 범위는 이 실화면 근거로 대체한다.

- 완료 근거: build r4 성공, exact 74/74 PASS(실패·스킵·누락 0), UI runner r2 1/1. 외부 키보드 normal 배치에서 실제 상하 같은 글자 caret·둘째 줄·선택 범위·다른 자막·draft 입력·Enter 종료를 확인했다. `Reports/CUR011S383/result.md`, `focused-final-verdict.json`, `runtime-verdict.json`.
- 남은 gate: 진행 중 iPad 분석을 유지하여 이번 후보 설치/재실행은 하지 않았다. 분석 종료 후 실제 기기·외부 키보드·한글 조합 관측이 남는다. source commit/push와 버전 변경은 미실행이다.

## STT010M382 · 34~37초 깨끗한 음성의 자막 누락 확인

- 요청: 현재 iPad 영상 00:34~00:37의 “안녕하세요, 소설가 유모 씨입니다”가 인식되지 않은 이유를 확인한다. 진행 중인 컷 분석과 편집을 유지한다.
- 원인 후보: 실제 인식 입력·VAD 제외, 원시 STT 누락, 병합/구간 경계 처리, 2177프레임 컷 주변의 자막 연결·표시를 구분한다. 예상 문장을 인식 결과로 주입하지 않는다.
- 조사 허용 범위: 최신 iCloud/기기 진단 로그와 현재 프로젝트·raw STT SRT의 읽기 전용 복사, 같은 원본의 25~45초 음성·자막 대조, CODEMAP의 WhisperRecognitionRuntime/Skeleton·SubtitleTimingRefinementPipeline·progressive recognition/원본 자막 소유자 읽기. 기록은 temp.md/test.md와 ios/Reports/STT010M382/로 제한하며 앱 설치·재실행·분석 중단·외부 음성 전송은 하지 않는다. 수정이 필요하면 확인된 소유자와 검증 기준을 먼저 고정한다.
- 검증 기준: 현재 프로젝트/소스 시각과 실행 모델·인식 경로를 확인하고 34~37초가 원시 결과부터 빠졌는지 이후 변환에서 사라졌는지 근거로 판정한다. 원본 청취·현재 기기 관측을 소스 추정과 구분한다.
- 확인 완료: 동일 원본 raw STT1 첫 자막이 37.604초이며 인사말은 이미 빠져 있다. 실제 run 77245C1F/job A8E2AF75는 cached VAD 903개·8초 adaptive/overlap_merge·208창이고 STT2는 당시 thermal_gate로 미실행이다. 저장 VAD는 34.218~38.839초를 무음으로 판정한다. 실제 Swift planner에 프레임 복원 범위를 넣으면 35.468~37.589초의 약 2.12초가 인식 입력에서 제외되며 208창도 일치한다. 현재 aggregated 경로에서도 36.2초를 두 창이 읽지만 수용 owner는 0이다. 원음 4초의 오프라인 MLX 비교는 인사말을 인식했으나 고유명은 틀렸다. Reports/STT010M382/result.md 참조.
- 남은 수정/검증: VAD 입력 판정과 planner/WhisperRecognitionAggregatedDecodePolicy의 무소유 결과 구간을 수정 대상으로 좁혔다. 이번 요청은 조사·재현까지이며 앱 소스 변경·배포는 미실행이다. 최신 기기 로그/SRT는 무선 socket timeout으로 회수하지 못했다. 진행 중 iPad 분석과 사용자 편집을 유지하고, 후속 수정에서 실제 같은 모델 인식·무음 대조군·중복/프레임·저장/재열기를 검증한다.

## KEY010F381 · 외부 키보드 편집 진입·종료·줄바꿈

- 전달 갱신(REL011I386): 00.03.05 (309), 소스 `6f7955d1fe55492b5e55d336d21f3fcbfdfabfe8`의 main 커밋·푸시 및 iPad 정상 설치·도움말 SHA 확인·기존 프로젝트 재열기를 완료했다. 해당 기능의 실제 외부 키보드/모델 품질 검증은 아래 미완료 기준을 유지한다. 설치·재실행 보류였던 이전 기록은 당시 상태다.

- 요청: 외부 키보드 F2는 연필 편집 진입, Enter는 저장 후 편집 종료, Shift+Enter는 현재 자막 줄바꿈. 진행 중인 iPad 분석은 유지한다.
- 원인: iPad 로그의 Enter 5회가 `draft_committed_editing_preserved`로 끝났다. 연필 overlay는 하드웨어 Enter를 software Return의 커서 분할로 먼저 소비하며 종료 콜백도 없었다. 무음 retention 필드는 Return 조합을 구분하지 않았다. F2는 기존 진입 전용 계약이며 세션이 남아 있으면 반복 F2를 무시한다.
- 해결/허용 경로: `UI/Release/SubtitleMultilineUITextView.swift`, `SubtitleMultilineTextInputView.swift`, `Mode/EditorMode.swift`, `EditMode/EditModeSubtitleOverlayView.swift`, `Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift`, `EditorCanvasView+PrimaryPanelWidgets.swift`, `EditorCanvasView+TimelineContextFactory.swift`, `SubtitleEditorRowComponents.swift`, `SegmentTimelineBlockView.swift`, `EditorCanvasView+KeyboardShortcuts.swift`, `KeyboardRetentionResponderView.swift`, `UX/Release/EditorTextInputNavigationController.swift`, 필요 시 `GlobalKeyboardShortcutView.swift`, `UX/Release/KeyboardShortcutCatalog.swift`; 해당 키보드 UI/UX 집중 테스트, 키보드 제품 계약·help 원문/생성 리소스, temp.md/test.md/Reports/KEY010F381/. 저장 형식·자막 프레임·컷 분석 소유자는 변경하지 않는다.
- 검증 기준: F2로 편집 진입하고 반복 F2는 유지, 일반/키패드 Enter는 draft 저장과 편집·포커스 종료, Shift+Enter는 자막을 분할하지 않고 개행 1개·caret 이동·편집 유지. software Return·20줄 제한·무음 탐색·IME·Undo 기존 동작을 보존한다. exact selector 및 빌드, 가능한 시뮬레이터 연결 검사를 기록하며 실제 외부 키보드는 별도 판정한다.
- 추가 허용 경로: `ios/TaptionUITests/RemoteControlUITests.swift`의 `hardwareKey` 검증 명령. Xcode의 `typeKey:modifierFlags:`를 사용해 문자 입력과 실제 키 조합을 구분한다.
- 완료: typed hardware Return 종료, overlay draft 선반영, software Return 분리, 중복 시스템 키 명령 제거, 키패드 Enter 및 retention 경로, 한·영 안내를 수정했다. 집중 r1 63/64와 보정 후 r3 4/4로 현재 64개 selector를 확인했다. 시뮬레이터에서 수신 F2 코드 59로 진입·재진입·반복 유지, Shift+Enter 개행, Enter 저장·포커스 해제, 15106프레임 무음 유지 후 종료를 확인했다. `Reports/KEY010F381/result.md`, `runtime-verdict.json` 참조.
- 남은 검증: iPad 308의 진행 중 분석·편집을 보존하기 위해 설치·재실행하지 않았다. 새 후보 버전 확정과 실제 외부 키보드·실영상 검증은 분석/사용 종료 뒤 진행한다. 마지막 읽기 전용 로그 복사는 socket timeout으로 실패했으므로 최신 분석 진행률은 확정하지 않는다. TestFlight는 범위 밖이다.

## SUB010A380 · 무음 구간 + 자막 생성 불가

- 전달 갱신(REL011I386): 00.03.05 (309), 소스 `6f7955d1fe55492b5e55d336d21f3fcbfdfabfe8`의 main 커밋·푸시 및 iPad 정상 설치·도움말 SHA 확인·기존 프로젝트 재열기를 완료했다. 해당 기능의 실제 외부 키보드/모델 품질 검증은 아래 미완료 기준을 유지한다. 설치·재실행 보류였던 이전 기록은 당시 상태다.

- 요청/관측: USB 연결된 308 iPad에서 자막 편집기와 세그먼트 캔버스의 무음 `+`를 눌러도 생성되지 않는다. 외부 무선 키보드가 연결돼 있으며 연필 버튼은 `New subtitle`을 생성한다. 진행 중인 컷 분석과 사용자 편집은 유지한다.
- 원인 후보: 확대율에 따른 편집 제한, 실제 표시 표면의 터치 소유권, 외부 키보드의 편집 진입을 구분한다. 00:26~00:27 로그에는 캔버스 무음 overlay의 `is_enabled=false`, 00:28:12 연필 경로에는 정상 생성이 기록됐다. 생성 모델 자체의 실패로 단정하지 않는다.
- 추가 재현: 대표님은 연필 진입 뒤 `+` 없이 재생헤드를 무음 구간으로 이동하기만 해도 `New subtitle`이 생성된다고 확인했다. `EditorCanvasView+KeyboardNavigation.swift`의 공통 진입부가 `.retarget(.sessionContinuation)`에도 무음 생성 콜백을 호출한다. 이 파일과 모드/포커스 회귀 검사를 허용 범위에 추가한다. 명시적인 연필/F2 진입과 실제 텍스트 입력에 의한 생성은 유지하며 탐색만으로는 생성하지 않는다.
- 허용 경로: `SubtitleEditorPanelView.swift`, `SubtitleEditorRowView.swift`, `SubtitleEditorRowComponents.swift`, `SubtitleEditorScrubTranscriptSurface.swift`, `SubtitleFrameTrackView.swift`, `TimelineSilenceAddTouchOverlay.swift`, `UX/Release/SubtitleEditorSilenceAddEnablement.swift`와 해당 UI/UX 집중 테스트, temp.md/test.md/Reports/SUB010A380/. 다른 생성·문서 소유자가 필요하면 경로와 이유를 먼저 기록한다.
- 구현/재현: 편집기 +의 실제 터치가 상위 제스처에 의해 취소되는 호출 스택을 시뮬레이터에서 확인했다. 단일 탭 인식기로 변경하고, 캔버스 +의 확대율 제한 및 무음 retarget 자동 생성을 분리했다. 세 소스와 해당 두 테스트만 수정했다. 집중 exact 32/32 통과, 화면에서 두 +가 각각 자막 1개를 만들고 1회 Undo로 복원됐다. 플레이헤드 이동만 한 경우에는 생성 0회, 실제 문자 입력/연필에는 생성하며 키보드와 정확한 프레임 범위를 유지했다. 물리 외부 키보드 검증은 308 실행을 유지하므로 미완료다. Reports/SUB010A380/runtime-verdict.json 참조.
- 검증 기준: 정상/낮은 확대율, 편집 전/중, 외부 키보드 연결 상황에서 두 `+`의 한 번 입력이 정확한 무음 프레임에 자막 하나만 동기 생성해야 한다. 문서 잠금·제스처 충돌 차단, 1회 Undo/저장, 기존 자막·원본·57/78큐를 유지한다. 진행 중인 실제 분석을 중단하거나 앱을 교체하지 않고 소스/시뮬레이터 검증과 설치 이후 물리 검증을 분리한다.

## CUT010F378 · 2177프레임 컷 오탐 재검증

- 원인/요청: 대표님이 같은 29:56 원본의 2177프레임을 오탐으로 지적했다. 306 관측에는 36.3196167초의 sealed runtime `motion_jump`(score 0.3395934)가 기록돼 있다. 이전 230개 기준에 포함된 경계이므로 CUT010E377의 기준 일치를 실제 컷 정답 일치로 해석하지 않는다.
- 해결/허용 경로: 원본의 해당 구간을 먼저 확인하고 수동 분석 연결부 `ContentViewModel+ManualMediaAnalysis.swift`, `Core/Release/Media/VideoCutAnalysisWindowedRunner.swift`, `VideoCutBoundaryBackgroundDetector.swift`와 해당 집중 테스트 안에서 원인을 좁힌다. temp.md/test.md와 Reports/CUT010F378/에 근거를 남긴다. 봉인 엔진·공개 API·원본 FPS·저장 형식은 유지하며 다른 소유자 변경이 필요하면 경로와 이유를 먼저 보고한다.
- 검증 기준: 2177 전후 연속 원본/프레임을 검수하고 움직임·실제 hard cut 대조군으로 일반 판정을 검증한다. 진행 중 표시와 최종 확정에 같은 판정을 적용하며, 프레임 이동·누락·첫 결과 지연 및 취소 회귀를 확인한다. 기존 사용자 프로젝트와 57/78큐를 보존한다. 설치가 필요하면 소스 동결 후 새 후보로 main 커밋·푸시→iPad 설치·검증하며 TestFlight는 제외한다.
- 원본 확인/구현: 2177·43081·55927·55930·71879·77283·84255·84258은 장면이 이어지는 움직임이고 2030은 실제 컷이다. 엔진 움직임 후보에만 원본 5프레임 검사를 적용하며 고립된 작은 편집과 불완전한 증거는 유지한다. 요청별 판정을 진행 중·최종 단계에서 공유한다. 308/d16256dec752e2dfcc27c5072c24ced358c028c6 main 커밋·푸시, 정상 앱 설치와 Help 전체 SHA 확인을 완료했다. 고유 집중 검사 11개 및 iPad 원본 검사 exact 3/3 통과. 실제 재분석에서도 2177 거부, 2030·2533 표시와 첫 결과 198.125초를 기록했다. 원본 프로젝트 177파일과 57/78큐 91파일은 바이트/해시 동일하다.
- 남은 검증: 대표님이 분석을 그대로 유지하도록 지시했다. UI runner 두 회의 signal kill은 정상 앱 종료와 구분하며 추가 화면 자동화·설치·재실행을 멈췄다. 308 전체 결과·총 시간·최종 저장/재열기 및 취소 재검증은 아직 미완료다. 현재 입력은 `nle_multisource_composition`이므로 과거 raw 원본과 동일 입력 성능 비교로 해석하지 않는다. test.md와 Reports/CUT010F378/ 참조.

## CUT010S379 · 촬영 장면 속 LED 화면 변화의 컷 오탐

- 원인/관측: CUT010F378의 원본 프레임 검수에서 5456은 전체 촬영 장면이 이어지면서 무대 LED 화면만 바뀐다. 엔진 `motion_jump` score 1.0881553이며 시간적으로 고립된 실제 국소 변화다. 연속 카메라 움직임과 구분해야 한다.
- 해결 방향: 고립된 작은 실제 점프컷을 보존하는 조건 아래 화면 내부 변화를 구분할 근거를 검토한다. 전역 민감도 하향이나 5456 하드코딩은 적용하지 않는다. 이 항목은 2177 연속 움직임 수정 완료로 닫지 않는다.
- 검증 기준/근거: 화면 내부 전환·실제 같은 장면 점프컷의 대조 원본을 검수하고 프레임 누락과 과도한 거부를 확인한다. 현재 근거는 Reports/CUT010F378/region-5456.mov, frames-5456.jpg와 motion-reference-measurements.json이다. 추가 소유자/구현 범위는 재현 근거에 따라 확정한다.

## OPT010C370 · 컷 경계 분석·자막 비용 최적화의 실기기 비교와 후속 실험

- 첫 결과 분할 실험 완료: CUT010E377의 306에서 같은 29:56 원본·정밀도 +10·4096프레임 경로를 전체 실행했다. 첫 컷 181.399초로 기존 4723.954초보다 96.16% 단축됐지만 전체는 5771.218초로 7.47% 증가했다. 최종 230개 경계는 기준과 같고 79733 밝기 펄스 오탐은 제거됐다. 같은 후보 ABBA는 첫 결과 49.51% 단축·전체 11.34% 증가다. 분할 경로는 실험 상태로 유지하며 기본값을 바꾸지 않는다. 307에서 490개 자막 연결·자동 스냅·저장/cold 재열기와 원본/57·78큐 보존을 확인했다. test.md와 Reports/CUT010E377/result.md 참조.

- 30분 실영상 관측: CUT010A375에서4K/59.94fps/107669프레임을304로 전체 분석·저장·cold 재열기했다. 전체89분30초, 첫 컷78분44초, 준비75분11초(그 안의 특징 계산74분08초), 후보 계산3분33초, 추가 검사10분29초다. 자원 로그653건은 발열nominal·메모리 압력normal이며 최댓값862.0MiB는 표본 관측이다. 65% 진행 표시가 수 분 유지돼 후속 개선은 전체 특징 계산·복구 검사 비용과 단계 표시를 우선 검토한다. 기본4096·모델·봉인 엔진은 변경하지 않는다. Reports/CUT010L369/photos-30m-304/analysis-verdict.json.

- iPad 통제 비교 완료: 동일304/e066425b9에서8704프레임 합성 영상4096→8192→8192→4096 및 작은 NTSC 이음새 exact2/2 PASS다.4096 전체92.90/93.08초·첫 컷42.41/42.43초,8192 전체88.09/88.37초·첫 컷80.79/81.08초였다. 네 번 모두 정답 컷 일치·종료발열 nominal이며50ms 표본 최대RSS456.9~476.8MiB다.8192의 약5% 전체 단축보다 첫 결과1.9배 지연을 고려해 기본4096을 유지한다. 실제4K/44분 원본·모델 비용/에너지로 확대하지 않는다. Reports/CUT010L369/physical-304/result.md 및 ipad-ab-verdict.json.

- 원인/승인: 대표님이 최적화 지점 확인 후 시작을 지시했다. 최신 302 로그에서 시간 대부분은 음성 인식 호출이며 준비 시간과 사용자 대기가 혼재했다. 1차 구현·검증 완료 근거는 test.md 및 Reports/OPT010C370/implementation.md, final-verdict.json에 있다(고유 46개 PASS).
- 남은 실기기 검증: 동일 후보·원본·모델·정밀도로 cold/warm 준비/해시/누적 인식 비용을 비교한다. 컷 기본 4096과 명시적 AISS_CUT_WINDOW_FRAMES=8192 비교군에서 정확 컷 프레임·전체 완료 시간·연속 계측 peak RSS·발열/에너지·취소/백그라운드·동시 편집·저장/재열기를 확인한다. 비교 절차/로그 계약은 Reports/OPT010C370/ab-validation.md다. 순간 RSS와 peak, 산술 5.44% 프레임 감소와 실기기 속도 개선을 구분한다.
- 시뮬레이터 A/B 완료: OPT010B371의8704프레임 실제 구간 비교4회 모두 정답 컷 일치, exact2/2 PASS. 재측정 전체 89.8→85.1초(5.3% 감소)이나 첫 컷 40.3→77.9초(1.93배 지연)다. 기본4096 유지. Reports/OPT010B371/result.md/verdict.json을 재사용하고 iPad 결과와 구분한다. 후속 검토는 첫 구간4096 유지·이후8192 확장이며 아직 미구현이다.
- iPhone 실측 완료: DEV010P372의 303 후보에서 통제 영상 8,704프레임 비교 4회 모두 정답과 일치했다. 4096의 전체 시간은 173.4/228.7초, 첫 컷은 77.9/94.6초이며, 8192의 전체 시간은 171.9/179.8초, 첫 컷은 157.6/163.9초다. 모두 종료 열 상태가 serious였고 실행 순서·메모리 변화의 영향을 분리하지 못해 속도 개선율을 확정하지 않는다. 기본 4096을 유지하며 실제 모델 추론·원본 비교·iPad 검증과 구분한다.
- 후속 구현 후보: 실측으로 병목을 좁혀 수동 컷 전체 특징/복구 및 같은 입력 결과 재사용, 공동 자원 예산을 검토한다. 자막 16/24초 실험은 기존 aggregation 품질 회귀와 actor 경계를 먼저 검증하며 기본 인식 모델·구간을 임의 변경하지 않는다.
- 범위/보존: 이번 Swift 변경 11개 및 문서 4개 허용 목록은 Reports/OPT010C370/implementation-allowlist.json에 있다. 봉인 컷 엔진·원본 FPS·사용자 프로젝트와 기존 CUT010L369 수정은 보존했다. DEV010P372에서 303의 iPhone 정상 설치와 native 검증을 진행했고, 배포는 미실행이다. 비용 절감 수치는 아직 확정하지 않았다.

## CUT010L369 · 긴 영상 컷 분석 수정 후 iPad 검증

- 대체 입력 검증 완료: 대표님이 지정한 앨범의29:56·107669프레임 영상은304에서 전체 분석231컷/232클립·별도 저장·cold 재열기·기존 데이터 보존을 확인했다(CUT010A375, test.md).120000프레임 이하라 전체 캐시 경로이며 아래159291프레임의 분할 경로 gate는 유지한다. 기존 230컷은 같고 추가 79733프레임은 CUT010E377에서 밝기 펄스 오탐으로 확정·수정했다. 후속 306의 강제 분할 실험도 같은 107669프레임에서 최종 230컷으로 완료했으나, 아래 159291프레임 원본의 미접근 검증은 계속 남는다.

- 현재 전제: 동일304/e066425b9에서159291프레임 프로젝트 사본은845자막·1클립으로 정상 열렸으나 영상 복원은 photo_access_status=granted / asset_not_found / reattached0이다. 참조 Photos ID FC95BEA7-7F1B-4032-ADD6-DE08C49E3596C/L0/001을 찾지 못했고 대표님에게 현재 원본 위치를 요청했다. 컷 분석은 시작하지 않았으며 삭제/손상을 단정하지 않는다. long-original-precondition.json과36909-opened.jpg 참조. 앱 소스 수정 없이 temp.md/test.md·활성304 릴리스 노트와 Reports/CUT010L369/physical-304/, 기존304 handoff만 기록한다.

- 원인/승인: 대표님이 긴 영상의 컷 분석 실패를 보고하고 수정을 승인했다. 302 로그의 44분 17.5초·59.94fps·159291프레임 영상은 봉인 엔진의 120000프레임 캐시 상한에 걸렸다. 원시 근거는 Reports/CUT010L369/diagnosis.md에 보존했다.
- 소스 수정/집중 검증은 완료했다. 기존 공개 AVAsset API로 최대 4608프레임씩 순차 분석하며, 봉인 엔진·원본 FPS·프로젝트 미디어를 보존한다. 시뮬레이터 빌드 및 정확한 22개 테스트 모두 PASS다. 완료 근거는 test.md와 Reports/CUT010L369/implementation.md, selector-verdict-r5.json에 있다.
- 남은 검증: 수정 후보를 설치한 iPad에서 이번 159291프레임 원본의 컷 분석 완료, 구간 경계의 실제 hard cut/점진 전환, 메모리·발열, 취소·백그라운드·동시 편집 및 저장/재열기를 확인한다. 작은 인코딩 fixture와 구간 계획 테스트를 긴 원본 실기기 통과로 표현하지 않는다. 후속304 정상 앱은 설치됐지만 이 원본의 전체 분석은 원본 접근 전제로 남는다.
- 수정 허용 경로: ContentViewModel+ManualMediaAnalysis.swift, Core/Release/Media/VideoCutAnalysisWindowedRunner.swift, Core/Media/VideoCutAnalysisWindowedRunnerTests.swift, 기존 컷 runtime boundary 테스트, docs/project_reference/FEATURE_BOUNDARIES.md/CODEMAP.md, temp.md/test.md와 Reports/CUT010L369/. 사용자 프로젝트·설정과 기존 JEV 기록을 보존한다.

## STT006F353 · 추가 원본 자막 인식의 오디오 읽기 실패·완료 표시

- 원인/관측: LOG006A352의 최신 iPad 업로드에서 이전 처리 세션의 auto_caption_remainder 4개 source digest가 audio_track_load에서 AVFoundation -11828/underlying NSOSStatus -12847로 실패했다. main 인식 후 timeline_not_source_aligned로 직접 승격을 건너뛴 경로다. 각각 failed_chunk_count1·completed_chunk_count0·recognized_frame_count0인데 최종 status는 ok다. 같은 세션에 main 큐 7개 SRT/MOV 저장 완료가 있으므로 전체 자막 생성 실패로 해석하지 않는다.
- 해결 방향/소유자: Core/Common/Project/NLESourceSubtitleRecognitionScheduler.swift의 source abandonment/summary status와 UI/Release/ContentViewModel+SourceSubtitleDomain.swift의 직접 원본 입증·range recognizer 입력을 먼저 구분한다. 같은 원본의 main 인식 입력과 추가 sourceKey/URL·접근 scope·오디오 track load를 대조해 가장 싼 재현으로 경로/접근/컨테이너 원인을 나눈다. 형식 불지원·원본 손상이나 GPU 문제를 코드 번호만으로 확정하지 않는다. 수정 전 정확한 경로·검증 기준을 다시 고정한다.
- 검증 기준: 성공·실패·부분 성공·취소의 summary가 실제 frame/entry/failed count와 일치하고, 실패한 원본은 coverage를 성공 처리하지 않는다. 기존 main 자막과 원본 FPS/프레임·파일 우선 병합을 보존한다. 동일 원본에서 본 인식과 추가 원본 영역 생성·재열기를 current candidate의 집중 테스트/실기기로 구분한다.
- 실행/확정: 대표님 인터뷰·실행 승인에 따라 정상 main SRT/MOV를 보존하고 다음 큐 항목을 계속 처리한다. 실패는 기존 상태 메시지·로그로 안내하며 큐 카드/저장 형식은 확장하지 않는다. 진단 TestFlight 후 대표님 iPad 재현 로그로 실제 입력 원인을 구분한다. Git stage/commit/push와 사용자 프로젝트 삭제는 하지 않는다.
- 수정/검증: 완료 status를 실패/부분 성공/취소/처리 없음으로 구분하고 현재 request ID에서만 기존 상태 안내를 반영했다. 추가 URL 해석 경로·파일 상태·dispatch/live-input scope·structured extraction stage/domain/code와 본 인식 AVAsset/파일 입력을 비공개 digest로 대조한다. exact18 selectors 실행18/통과18/실패0/스킵0/누락0이며 negative control/zero-execution gate PASS. AVAudioSession main-thread runtime warnings6건은 별도 기록했다.
- 후보/전달: 버전4소유자를00.02.92(296)로 함께 갱신했다. 정확한 versionMatchesCurrentReleaseCheckpoint()1/1 및 정적 version/localization/docs/diff checks PASS. 동결 app 입력30개·소스 patch와 System.swift 사본은 Reports/STT006F353에 보존했다. canonical archive/export exit0, 아카이브·IPA 서명과296/version/source provenance/Internal-only/GPU entitlement를 확인했다. IPA137718968bytes와 전체 SHA256은 artifact-admission-296.json에 보존했다. upload exit0, ASC VALID/INTERNAL_ONLY·Internal build 포함·테스터1명·IN_BETA_TESTING·영어/한국어 안내 readback PASS로296 전달 완료. 브라우저 로그인 세션은 없어 화면 증거는 미관찰이고 실제 iPad 설치/재현/로그는 OPEN이다.
- 현재/제한: 초기 Mac ENOSPC는 대표님 공간 확보 후 진행했고, 종료된 이번 own Simulator DD만 정리했다. 빌드 우회를 위한 source/dependency 변경과 Git stage/commit/push는 하지 않았고 기기/사용자 프로젝트/57·78 큐는 접근·재개하지 않았다. 실제 오디오 읽기 원인은 미확정이고 최신296 iPad 재현·로그가 필요하다. 이전 처리 provenance는291 source316b766a7이고 새295 세션 큐/삭제0이므로295 회귀 판정을 하지 않는다. test.md와 Reports/STT006F353 및 LOG006A352가 근거다.

## PTH006F348 · 외부 URL·기록 없는 이전 sandbox의 실기기 검증

- 원인/남은 범위: 다른 앱 Application/Documents도 치환하던 소스 결함은 FIX006C351에서 수정했다. 새 private 루트 기록은 앱이 실제 캡처한 현재 Documents만 저장하므로 수정 전 설치의 기록 없는 이전 UUID는 Taption 소유라고 입증할 수 없다.
- 해결/소유자: BatchCaptionQueueStore의 app-document-roots.json과 BatchCaptionCollectionStore의 경로 복원 helper가 확인된 own root만 치환한다. 외부/unknown URL은 보존한다. 기록 없는 이전 경로를 추정하거나 사용자 프로젝트를 검증용으로 삭제하지 않는다.
- 남은 검증 기준: 실제 Files 외부 앱 bookmark 대상과 Taption Documents의 동명 대조가 구분되는지 확인한다. 기존 설치·이전 UUID의 유효 접근/복원 가능 여부는 현재 기기 URL·bookmark·파일 근거로 판단한다. 원래 삭제 실패3개와 실제 권한·부분 삭제 재시도는 PRJ006F339에서 계속 추적한다.
- 완료 근거/제한: 앱 target Simulator의 확인된 old root→현재 경로 그룹·자식, unknown/foreign Application Documents·AppGroup·/private alias, 외부 URL이 동명 로컬 사본을 삭제하지 못하는 대조 PASS. 실제 Files/legacy 복원은 OPEN. test.md의 FIX006C351과 ios/Reports/FIX006C351/focused-r2-selector-audit.json. 이번 소스는 기존 TestFlight295에 포함되지 않았다.

## SET006D340 · 표시 설정의 세로 모드 키보드 위치 제거

- 요청/원인: 대표님이 설정 → 표시의 세로 모드 키보드 위치 기능을 제거하도록 요청하셨다.
- 해결: 표시 화면의 선택 행과 사용하지 않는 행 구현을 제거한다. 기존 프로젝트·설정 데이터와 키보드 편집 동작은 보존한다.
- 허용 경로/심볼: ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift의 portraitKeyboardPositionRow/displayAppearanceSection, temp.md, test.md, ios/Reports/SET006D340/.
- 검증 기준: 표시 화면에 해당 선택 항목이 없고 다른 표시 설정·프로젝트 데이터가 보존된다. 소스 검사·컴파일과 실제 화면 검증을 구분한다.
- 남은 검증: iPhone 실기기 표시 화면에서 항목 제거와 다른 설정의 배치를 확인한다. iPad 및 시뮬레이터 완료 근거는 `ios/Reports/PRJ006F343/physical-r3/commands/settings-display*`와 Git 기록에 있다.

## SUB006M341 · 자막 저장 형식을 자막스타일의 시스템 탭으로 이동

- 요청/원인: 설정 → 시스템의 자막 저장 형식을 자막스타일의 화자 옆에 새 시스템 탭을 만들어 옮긴다.
- 해결: text/background/speaker/system 순서로 탭을 배치하고 기존 draftSubtitleSaveFormat·onSetSubtitleSaveFormat 저장 경로를 사용한다. 기존 선택값, 화자 색상 태그와 프리미엄 조건을 보존한다.
- 허용 경로/심볼: ios/Taption/UI/Release/SubtitleStylePanelView.swift의 StyleTab/tabContent/setSpeakerColorTagsEnabled, SubtitleStylePanelView+System.swift의 systemControls, SubtitleStylePanelView+Speaker.swift의 premiumFeature(for:), SettingsRelease/EditorSettingsPopupView+Release.swift의 systemCategoryContent, 이동 후 불필요한 SettingsRelease/EditorSettingsPopupView+SpeakerSettings.swift 제거, Core/Common/Utilities/AppUIStrings.swift의 시스템 탭 문구, Language/screens/subtitle_style.json과 정식 생성 ios/Taption/Resources/LanguageCatalog.json 및 *.lproj/Localizable.strings, ios/TaptionTests/UI/SubtitleStylePopupViewTests.swift의 기존 탭 기대값, temp.md, test.md, ios/Reports/SET006D340/.
- 검증 기준: 화자 옆 시스템 탭에서 기존 자막 저장 형식의 선택·저장·취소·기본값 의미가 유지되고 설정 시스템에는 중복 표시되지 않는다. 영어/한국어 문구, 기존 저장 트랜잭션 검사, 컴파일과 실제 iPad/iPhone 화면 검증을 구분한다.
- 남은 검증: iPhone 실기기의 시스템 탭·형식 저장/취소와 실제 프로젝트 자막 내보내기의 형식을 확인한다. iPad 저장·기본값·재실행 완료 근거는 `ios/Reports/UI007S363/verdict.json`과 이전 Git 기록에 있다.

## SET006M342 · 문제 신고의 업로드·이메일 한 줄 배치

- 요청/원인: 설정 → 시스템의 로그 보내기 업로드를 아래 문제 신고에 합쳐 문제 신고 — 업로드 / 이메일 한 줄로 표시한다.
- 해결: 기존 업로드 콜백과 이메일 동의·앵커 경로를 유지하면서 두 버튼을 같은 문제 신고 행에 배치한다. 안내에는 각 동작의 기존 설명을 함께 제공한다.
- 허용 경로/심볼: ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift의 diagnosticsLogExportRow/bugReportRow/systemCategoryContent, Core/Common/Utilities/AppUIStrings.swift의 settingsBugReportActionSeparator, Language/screens/settings.json과 정식 생성 ios/Taption/Resources/LanguageCatalog.json 및 *.lproj/Localizable.strings, temp.md, test.md, ios/Reports/SET006D340/.
- 검증 기준: 별도 로그 보내기 행은 사라지고 문제 신고 제목·업로드·이메일이 한 줄에 표시된다. 업로드는 기존 iCloud 로그 저장, 이메일은 기존 동의 후 Mail 흐름을 유지한다. 실행 검증을 위해 실제 전송하지 않으며 컴파일과 화면·동의 검증을 분리한다.
- 남은 검증: iPhone 실기기 문제 신고 행의 한 줄 배치와 업로드·이메일 버튼을 확인한다. 외부 업로드·메일 전송은 실행하지 않는다. 근거: `ios/Reports/PRJ006F343/physical-r3/commands/settings-{system,email}*`, `ios/Reports/REL006D345/`.

## PRJ006F339 · 개별·그룹 프로젝트 삭제와 재등장 차단

- 요청/원인: 남아 있는 프로젝트가 삭제되지 않으며 그룹도 삭제해야 한다. 대표님은 그룹 모음과 하위 프로젝트를 함께 삭제하도록 선택하셨다. UI가 collection entry의 삭제를 숨기고, 저장소 삭제는 일반 managed FCPXML만 받으며, 최근 목록 삭제가 별도 collection catalog를 갱신하지 않는 경로를 확인했다. 일반 프로젝트의 bookmark 경로와 폴더/파일명 불일치도 구분한다.
- 해결: 모든 프로젝트에 확인 후 삭제를 제공한다. 그룹 저장소가 manifest identity·자식 경로를 검증한 뒤 네이티브 프로젝트와 생성 assets만 삭제하고 원본 영상·SRT/MOV는 보존한다. 삭제된 그룹/편집 자식의 늦은 큐 저장과 복구를 차단하고 열린 문서의 자동 저장을 종료한다. 최근 목록·그룹 카탈로그를 함께 갱신한다.
- 허용 경로/심볼: SharedEditorHomeViews.swift(projectEntryButton/confirmation), ContentViewModel.swift(deleteProjectBrowserEntry/purgeDeletedProjectFromHome 및 삭제 closure), ContentView.swift(그룹 삭제 연결), LocalAISSProjectStore.swift(deleteProject), RecentProjectStore.swift(삭제된 프로젝트 catalog purge), BatchCaptionCollectionStore.swift(검증된 native project 삭제), BatchCaptionQueueStore.swift(직렬 삭제/삭제 marker/복구), BatchCaptionQueueCoordinator.swift(실행 중단과 삭제 전환), ContentViewModel+FCPXMLSave.swift(삭제 도중 지연 save 차단), Language/screens/projects.json과 정식 생성 localization resources, temp.md/test.md/FEATURE_BOUNDARIES.md 및 활성 릴리스 노트, ios/Reports/PRJ006F339/. 새 후보 직전 AppVersion.swift/project.pbxproj/TaptionTests.swift도 버전 스킬 범위에 포함한다.
- 현재 입증: 삭제 구현은 f2b1ede311f4c5a989999969f6b330d87f33eb90에서 반영했다. 290 실기기에서 발견한 AppUIStrings.projectCardDeleteConfirmMessage의 카탈로그 source 불일치는 한 줄 수정하고 316b766a7c701aea8f1ad4d4f3d7b2efb36c8630/00.02.87(291)로 전달했다. 실제 iPad의 그룹 Delete 활성·확인창 한국어 보존 안내·확인 취소와 Help 전체 SHA, Internal 그룹/테스터 및 TestFlight 설치를 확인했다. 57/78개 큐 원시 JSON은 설치 전후 동일하고 stopped/자동 재개 false다. 정확한 RemoteControl 호스트1실행/1통과/0실패/0스킵은 화면 명령 운반 근거이며 삭제 실행 테스트가 아니다. 근거 test.md와 ios/Reports/PRJ006F339/physical-r3/physical-verdict-291.json.
- 추가 입증: PRJ006F343에서 실제291의 collection.json 부재/이전 sandbox 경로를 확인해 삭제 경로를 수정하고 00.02.90 (294)로 설치했다. 정확한 실기기 회귀 15/15, 통제된 개별 1개·그룹 3개 실제 삭제와 재실행 후 비재등장, 원본/별도 SRT/MOV·네 owner 큐·원래 catalog·current 선택 보존 PASS다. 294 설치 소스는 8e28bb0e18b9a49986949631a89d7d72f68209d4-dirty이며 291 TestFlight와 구분한다. 완료된 PRJ006F343 항목은 test.md와 physical-r3/deletion-verdict-r294.json으로 옮겼다.
- 남은 검증 기준: 이름 불일치·bookmark 경로의 확대 사례, 실제 권한 상실·부분 삭제 재시도·편집 자식 재등록을 검증한다. 집중 테스트의 권한/손상 거부 및 늦은 저장/복구 PASS를 이 확대 실기기 검증으로 대신하지 않는다. 사용자57/78개 그룹·원본·완료 결과는 검증용으로 자동 삭제하지 않는다.
- 최신 업로드: LOG006A352의 2026-10-06 12:33:49 패키지는295 launch와 이전 처리 세션을 함께 담고 있지만 project_browser_project_delete 이벤트는0이다. 이 보존 구간으로 원래3개 프로젝트의 삭제 실패 원인을 확정하거나 FIX006C351 실제 적용 PASS로 닫지 않는다.
- 최신 삭제 근거/전달: LOG006D356의17:10 직접 첨부296 로그에서 collection.json 미존재 삭제 실패7건/recent_purgedfalse를 확인했다. old raw ancestor guard 결함과 경로 복원/원본/내보내기 잠금을 FIX006D357에서 수정해 Simulator18 logical/35cases PASS 후297 TestFlight VALID/Internal/tester1/IN_BETA_TESTING으로 전달했다. 이전 로그에는 대상ID가 없으므로7건 모두의 물리 원인은 미확정이다. FIX007D361에서299 실제3개 삭제/즉시목록제거/재실행 비재등장 및 새 성공로그 확인을 완료했다. 원인은 기존legacy root 이력누락이며 해당앱데이터를 복구했다. 이전291/294/296 관측과297 source/API 근거를 섞지 않는다.

## QUE005B337 · 짧은 SD 영상 두 개의 실제 백그라운드 큐 검증

- 원인/요청: foreground 생성 성공만으로 앱 전환 중 큐의 VAD·인식·렌더·저장 진행을 입증하지 못한다. 대표님이 짧은 영상 두 개로 실제 백그라운드 실행을 요청하셨다.
- 범위: 일반 289/d359 앱과 실제 SD 원본 약 20초·24초 두 개를 별도 네이티브 검증 그룹으로 연다. 기존 57개/78개 그룹·원본·결과를 보존한다. 메인 설정으로 실제 Start 후 Files 앱을 foreground로 유지하고 queue JSON·진행 로그·출력을 직렬 대조한다.
- 기준: Start→활성 Pause, 앱 background 진입 시각, 그 이후 두 항목의 VAD/인식/렌더/저장 완료와 결과를 확인한다. 단순 시작 문구·runner PASS를 실제 백그라운드 PASS로 쓰지 않는다. GPU/lease 미허용·만료·기기/파일 제공자 실패는 별도 분류하며, 화면 잠금·강제 종료는 이번 두 개 앱 전환 검증과 구분한다.
- 수정 허용 경로: temp.md, test.md, 활성 릴리스 노트, ios/Reports/QUE005B337/의 검증 데이터·스크립트·증거. 앱 구현 수정이 필요하면 실패 근거와 경로를 먼저 정한다.
- 검증 종료/실패: 일반 `00.02.85 (289)`/전체 SHA `d3594d337401a4b2b2fe27c9bed3275904534668`에서 실제 SD 0025(23.891초)·0034(20.320초)를 실행했다. 0025는 Files 전환 후 준비 단계에서 일시정지했다. 0034는 실제 background 진입 뒤 VAD를 완료했지만 자동자막 인식으로 넘어가기 전에 일시정지했다. **전체 백그라운드 완료 0/2**이며 continued-processing 등록·submit·handler 시작은 확인했고 만료는 false였다.
- 복귀 대조/보존: foreground에서는 2/2 완료, 자막4/7개·SRT/MOV 생성과 보관본/실제 App Documents/project SRT 해시를 확인했다. 두 MOV 실제 decoded alpha·길이도 확인했다. 두 번째 복귀는 새 앱 세션으로 시작해 명시적 Resume가 필요했다. 최신 메인 설정 재수집으로 첫 항목 컷 분석 on/a4e8…, 두 번째 off/2dc6…이며 동일 설정 A/B로 해석하지 않는다. 테스트 큐는 completed2를 보존하고 닫았으며, 기존57개는 stopped/자동 재개 false·completed3/failed4/paused1/ready49로 다시 열었다. 이전78개까지 모든 항목 기록이 기준과 같다. 정확한 RemoteControl selector1실행/1통과/0실패/0스킵, quit/exit0·자체 lock 해제를 확인했다.
- 남은 원인/재검증: 앱의 foreground/background GPU guard에서 멈추는 흐름과 일치하지만 `BGTaskScheduler.supportedResources` 원시값은 미측정이다. 서명 GPU entitlement는 true이므로 권한 누락·영구 하드웨어 미지원·OS 오류를 확정하지 않는다. 실제 supportedResources/request GPU/handler·lease/guard 값을 같은 시점에 측정하고 해당 소유자에서 수정 방향을 정한 뒤 전체 background 완료를 재검증한다. 복귀 시 새 프로세스 원인, 신규 SD MOV 외부 전체 바이트·원본 전체 해시·청취·잠금/만료/자원은 OPEN이다. native Files 검색의 결과 없음은 출력 부재 증거가 아니다.
- 재개 진단 범위: 현재 소스의 Core/Common/Utilities/ContinuedAnalysisTaskCoordinator.swift에 supportedResources 원시값/지원·GPU 요청·session/handler·lease 수·만료·실제 app 상태의 읽기 전용 로그를 추가한다. UI/Release/Features/BatchCaptionQueue/BatchCaptionQueueCoordinator.swift의 background 진입과 BatchCaptionQueueProcessingAdapter.swift의 GPU 필요 단계 guard에서 같은 snapshot을 기록한다. 승인된 기존 설정/삭제 변경과 자료는 보존하며 이 진단은 실행 guard·자원·만료 정책을 바꾸지 않는다. 소스/컴파일과 실제 raw 측정 및 전체 완료 0/2 재검증을 별개로 판정한다. 기기 설치 직전 새 후보를 구분하고, 진단 산출물은 ios/Reports/QUE005B337/resume-r2/에 보존한다.
- 최신 업로드: LOG006A352에서 이전 처리 세션의12:12:57 continued expiration은 inactive/preserve_foreground_runtime이며12:12:58 active 복귀 후12:17:04 완료했다. 해당 보존 구간의 main 큐7항목 저장 완료를 이전289의 실제 background0/2 해결 근거로 계산하지 않는다. 전체 패키지의 continued_analysis_gpu_state는0이고 새295 세션은 실행/로그 패키지 요청만 있어 실제 supportedResources/request/handler/lease 동시 raw 측정은 계속 OPEN이다.
- 근거: `ios/Reports/QUE005B337/physical-r1/verdict.json`, events-final-selected/serialized, queue-background-first/analysis, output-hash-readback/output-measurements/decoded-alpha, safe-final-preservation, 실제 Resume/Pause·Files·복귀·기존 큐 복원 화면과 xcresult-selector-readback. 앱 소스·후보는 변경하지 않았다.


## QUE005F334 · SD 큐 추가의 메타데이터 무기한 대기

- 원인/관측: 일반287에서 SD root와 실제 DJI_001 폴더 추가 뒤 접근 참조는 갱신됐으나 항목0개와 가져오기 잠금이 계속됐다. 폴더 수집 뒤 addFiles의 메타데이터/원본 검증 읽기가 완료 전 모든 항목 추가를 막는 구조이며 AVAsset 읽기에는 시간 제한이 없다. 아직 정확한 정체 파일/AV 내부 원인은 미입증이다.
- 해결 범위: Coordinator의 가져오기 메타데이터 읽기 두 곳을 전용 시간 제한/cancelLoading 소유자로 연결한다. 읽기 지연 시 미확인 메타데이터로만 추가하며 처리 adapter가 실제 원본의 길이/FPS를 재확인하도록 유지한다. 실제 읽기 시작/완료/지연을 기록해 다음 런에서 정체 파일을 식별한다. 전용 helper·집중 테스트와 필요 버전/릴리스/문서만 수정한다. 최근 아이콘 미커밋 변경은 이미 승인된 별도 UI 요청으로 새 후보에 포함한다.
- 안전/검증 기준: 가져오기를 중단하고 실제 runner quit/exit0·자체 lock 해제 뒤 수정한다. 정상 메타데이터 보존, 시간 초과와 취소에서 작업 종료, 이후 입력 계속 추가·기존 중복/확장자/취소/완료 보존을 검사한다. 새 후보 실제57개 MP4 추가·Start/Pause·외부 저장을 확인하기 전 이 구현만으로 전체 생성 완료로 표시하지 않는다.
- 근거: `ios/Reports/QUE005S332/physical-r2/`의 실제 폴더 탐색 화면, queue-before/after-dji-import, panel-after-dji-import, stop-import-and-runner 명령. 이전78개/완료20개와 원본/결과를 보존한다.
- 완료된 단계: 로컬 main 앱 소스 `bd56f61e6d3790472cde631f2f0f50302ca615dc`, 후보 `00.02.84 (288)`의 집중 selector10개가 같은 focused-unit-r1.xcresult에서10실행/10통과/0실패/0스킵이다. 일반 개발 빌드·서명·설치·등록값과 실제 Help 전체SHA를 확인했다. `ios/Reports/QUE005F334/focused-selector-readback.json`, `normal-install/`, `QUE005S332/physical-r3/commands/version-288.txt`.
- 실제 진행/남은 단계: 재연결 뒤 physical-r4의 admission 171/171이 끝났고 max 136ms였으며, 289에서 실제 MP4 57개 추가·Start/Pause를 확인했다. 재연결 확인 뒤 physical-r7의 0005~0007은 정상 생성·저장됐다. SD AVAsset가 실제 지연되는 경우의 시간 초과/취소 응답은 아직 미입증이며 협조적인 집중 검사로 이를 닫지 않는다. 근거 physical-r4/admission-measurements, QUE005F335/focused-selector-readback, physical-r7/verdict 및 QUE005V336/verdict.

## QUE005S332 · SD 자막 영상·저장 기본값의 남은 검증

- 최신 범위: 대표님이 전체 57개 대신 **약 3개 생성·SD 저장 확인 뒤 중지**로 줄이셨다. 남은 전체 처리는 대표님이 설정을 바꿔 직접 실행하신다. 새 지시 없이 큐·실패 재시도를 자동 재개하지 않는다.
- 구현 근거: SRT는 앱 Documents/project, Files/폴더 MOV는 원본 폴더, Photos MOV는 앨범 기본값이다. 공통 이름 예약·프로젝트 폴더 생성 확인·취소/늦은 승인 차단은 287 집중 15/15, 메타데이터 admission은 288 집중 10/10, 빈 큐 확장자 선택은 289 집중 7/7 및 실제 57개 추가로 확인했다.
- 이번 완료: 일반 `00.02.85 (289)`/앱 소스 `d3594d337401a4b2b2fe27c9bed3275904534668`의 실제 Help 전체 SHA를 다시 확인했다. SD 재연결과 MP4 정상 열림 답변 뒤 실제 Resume→활성 Pause로 재개했다. 0005·0006·0007은 VAD+자동자막을 완료했고 SRT 19·24·16개와 MOV가 생성됐다. native Files의 SD `DCIM/DJI_001`에서 세 `_자막.mov` 이름·348/396/293KB를 확인했다. 실제 App Documents/project의 SRT 세 개는 보관본과 바이트 수·SHA256이 같다. 이번 설정은 SRT를 SD에 저장하지 않는다.
- 출력 근거: 보관 MOV/SRT 세 개 해시가 큐 영수증과 같다. MOV 길이는 78.611667/90.09/56.956667초이며 원본 길이와 차이는 최대 0.234ms다. 세 MOV를 Apple 디코더로 읽어 실제 투명/비투명 alpha를 확인했다. HEVC alpha는 24/30/22개 자막 상태 샘플을 유지하는 희소 인코딩이며, 원본 59.94fps 전체 프레임 수와 동일하다고 판정하지 않는다. SRT 시간 범위·개수도 대조했다. SD MOV 외부 파일 전체 해시와 원본 전체 해시는 미입증이다.
- 설정: 메인 컷 분석은 화면에서 **끔**으로 확인했다. 이번 대상은 최신 메인 식별값 `2dc6d4853dad223b5bdae0f6bbc19fe9f4f8f19eaab7edb610cace875a9a677a`이며, 이전 실패 0001·0002의 최초 식별값과 실패 기록을 보존했다. VAD+자동자막과 컷 분석을 혼동하지 않는다.
- 안전 종료: 실제 Pause→enabled Resume 후 취소로 stopped/자동 재개 false를 확인했다. 최근 그룹을 명시적으로 다시 열어 설정 변경 가능·활성 Pause 부재를 확인했다. job `8B93826D-8D00-42BF-9E3D-5035FD9F393C`는 completed 3/failed 4/paused 1/ready 49다. 새 실패는 없으며 기존 0001~0004 실패와 전체 57개 ID, 이전 78개 항목·완료/무음 20개를 보존했다. 정확한 `TaptionUITests/RemoteControlUITests/testRemoteControlSession()`은 1실행/1통과/0실패/0스킵, quit/exit 0·자체 lock 해제다. 명령 러너 통과를 생성 테스트 수로 합산하지 않는다.
- 남은 기준: SD MOV 외부 바이트·원본 전체 해시·청취/인식 정확도·전체 입력·Photos/자원 등 미입증 조건만 OPEN으로 유지한다. 3개 통과를 전체 57개나 다른 실기기 OPEN의 통과로 확대하지 않는다. SD 제공자의 반복 부재 원인은 하드웨어/전원/파일시스템/OS 중 미구분이다. 읽기 진단 QUE005V336은 기록·원래 테스트/일반 앱 복구를 마쳐 test.md에 보존했다.
- 최신 근거: `ios/Reports/QUE005S332/physical-r7/verdict.json`, limit-three-verdict, queue-final-stopped/prior-final, outputs의 SRT/MOV/ffprobe, decoded-alpha, native SD 화면·설정/정지/Help readback, xcresult-summary/tests. 원본·이전 결과 삭제와 새 push/TestFlight는 이 범위가 아니다.

## PRJ005U333 · 최근 그룹 아이콘의 실제 테마 시인성

- 구현은288에 포함됐으며 그룹 infoAccentColor/쌓인 문서, 개별 mutedText/문서 역할을 구분했다. 실제288 화면에서는 두 색상의 차이가 작아 대표님이 요청한 눈에 띄는 강조색의 테마별 판정은 OPEN이다.
- 다음 기준: SD 처리가 안전하게 끝난 뒤 현재 테마 토큰의 실제 색상을 비교하고 필요한 최소 수정·새 후보에서 그룹/개별 아이콘과 배지의 시인성을 확인한다. 57개 실행 중 UI 소스를 변경하지 않는다. 근거 `ios/Reports/QUE005S332/physical-r3/commands/safe-final-app.jpg`.

## QUE005F331 · 파일 선택창 갱신으로 탐색·선택 초기화

- 요청: 일반 Files와 앱 선택창의 SD 내용 차이를 확인하고 실제 영상2개 재추가 검증을 이어간다.
- 원인/범위: 285 physical-r4에서 영상 선택창의 DCIM 제목 아래 IDX/THM/AC006.db가 보이는 반면 일반 Files의 DCIM에는 DJI_001이 있었다. 앱 재실행 후 LRF2개 선택은 가능했지만 검색·보기 옵션 변경 뒤 나의 iPad로 돌아가 선택이 해제됐다. 기존 representable은 매 SwiftUI 갱신마다 초기 directoryURL과 allowsMultipleSelection을 다시 지정한다. 잘못된 폴더 표시와 비영상 URL의 최종 원인은 별도이며 모두 이 코드로 확정하지 않는다.
- 해결: 시작 폴더·선택 모드·picker 식별자는 생성 시에만 설정하고, 갱신은 delegate와 최신 완료/취소 콜백만 연결한다. 저장·원본·프로젝트 형식은 변경하지 않는다. `BatchCaptionQueuePickerView.swift`, `ios/TaptionTests/UI/BatchCaptionQueuePickerViewTests.swift`와 기존 추적 문서만 수정한다.
- 기준: 반복 갱신 후 사용자가 탐색한 폴더/선택 모드 유지, 최신 콜백1회, 영상/폴더 목적별 초기 설정의 정확한 selector3개를 확인한다. 새 후보에서 실제 SD LRF/MP42개 선택·설정/검색 변경 후 선택 유지·실제 파일명/URL/유효 메타데이터·확장자 선택·재추가/자동 실행 없음·취소/콜드 복원을 다시 확인한다.
- 완료 근거: 로컬 main `5b94bdff19b27ab98d07d1d60d703d0c42edabce`, 후보 `00.02.82 (286)`. 같은 focused-unit-r1.xcresult에서 요청한 picker3개와 버전 checkpoint1개를 정확히4실행/4통과/0실패/0스킵으로 확인했다. 소유자 lock의 일반 개발 빌드·서명·설치·등록 버전과 실제 Help 전체SHA readback도 통과했다. 근거 `ios/Reports/QUE005F331/`의 candidate, focused-selector-readback, built-app, installed-registry-readback, runtime-readback.
- 남은 실기기: physical-r1의 videos chooser에서 초기 DJI_001/실제 영상0001·0002 목록은 보였지만 SD root부터 이동하면 나의 iPad로 돌아가거나 DCIM 제목 아래 WPSettings/indexerVolumeGuid가 표시됐다. 일반 Files의 DCIM에는 DJI_001/171개 항목이 보였다. 경로 내용 불일치·유효 영상2개 재추가·선택/검색/보기 안정성은 OPEN이다. lifecycle 집중 테스트를 이 문제의 전체 해결로 해석하지 않는다.
- 안전 종료: 대표님이 현재 직접 선택하기 어려움으로 답해 native chooser를 취소하고 실제 콜드 재실행→패널 부재/Files 활성·job stopped/resumeOnForeground false를 확인했다. 기존78개 순서/전체 항목 기록·완료20개/설정은 동일하며 새 입력0개다. 정확한 RemoteControl selector1실행/1통과/0실패/0스킵 뒤 quit/자체lock 해제를 확인했다. 원본/출력 바이트 보존은 별도 OPEN이다. `physical-r1/verdict.json`과 `safe-end-retention.json`; 종료된 session43835를 재사용하지 않는다.

## QUE005F330 · SD 비영상 입력과 파일 제공자 상태 구분

- 원인/관찰: physical-r4에서 새 카드1개 `WPSettings.dat`가 ready로 저장됐으나 길이/FPS/크기가 모두0이다. 원본 URL은 SD의 `System Volume Information/WPSettings.dat`다. 이후 native Files는 `1TB_Card이(가) 비어 있음`을 실제 표시했고, SD 위치를 다시 선택해5초 기다려도 DCIM이 없었다. 유효한 LRF/MP4 재추가 통과로 계산하지 않는다.
- 해결: 해당 카드·원본 참조·기존77개 ID/완료20개 기록과 화면/명령 응답을 보존한다. 기기 UTType 판별·미디어 읽기·Files 제공자/선택 상태를 구분해 원인을 확인한다. Mac의 `.dat` UTType은 비영상이지만 이를 iPad의 타입 판별로 대체하지 않는다. 최신286/QUE005F331 physical-r1도 DCIM 제목과 시스템 파일 내용의 불일치를 보존했다. 기존78개를 유지한 채 러너와 자체lock은 종료됐으며, 실제 기기 타입/선택URL 원인은 아직 미확정이다.
- 기준: 실제 영상2개의 이름·원본 위치·유효한 영상 메타데이터를 확인한 뒤 재추가/자동 실행 없음/취소/콜드 복원을 검증한다. 비영상 및 접근 불가 입력을 유효한 처리 대기 영상으로 오판하지 않는다. iCloud 미다운로드·권한 상실을 비영상으로 일괄 폐기하지 않으며 기존 결과/원본은 삭제하지 않는다.
- 근거: `ios/Reports/QUE005V329/physical-r4/owner-status-observation.json`, `queue-after-owner-status.json`, `commands/r4-sd-root-refresh.jpg`, `commands/sd-root-refresh-observation-response.json`. 수정 소유자와 방법은 아직 미확정/OPEN이다.

## QUE005V329 · 취소 숨김 후 대기열 다시 추가

- 요청: 취소하면 플로팅 대기열이 즉시 사라지고, 다시 영상을 큐리스트에 넣을 수 있는지 테스트한다.
- 원인/범위: 285의 집중 회귀13/13·설치는 완료했지만 실제 취소/추가/콜드 재시작은 XCTest 기기 암호 인증에서 미실행이었다. 이번 검증은 동일 후보의 이 전환에 집중하며 기존 큐·완료 결과·원본을 보존한다.
- 해결: 현재 기기 화면·인증 상태와 기존 러너/lock 종료를 먼저 확인한다. 기존 UI 러너를 재사용해 실제 취소→패널 부재→Files/큐 가져오기→두 입력의 카드 추가→다시 취소→콜드 재실행을 순서대로 관찰한다. 설정이나 JSON 결과를 주입하지 않고 실제 조작·현재 명령 ID·최신 큐 기록을 대조한다. 인증 대기 중에는 동일 앱 구현의 코디네이터에 재추가/디스크 복원/작업 정리 전후 대조군을 추가해 집중 단위 검증한다.
- 기준: 취소 직후 패널과 메뉴 잠금 해제, 재시작에서 재출현/자동 실행 없음, 명시적 다시 추가에서 입력 카드/패널 복원 및 추가만으로 처리 시작 없음, 두 번째 취소도 정상. 기존 카드·보관 결과 ID/저장 프로젝트는 보존하고 확인하지 않은 원본 바이트/외부 저장·음질·성능은 통과 처리하지 않는다.
- 근거/수정 범위: `ios/Reports/QUE005V329/`, `ios/TaptionTests/Core/BatchCaptionQueueCoordinatorTests.swift`, `temp.md`, `test.md`, 활성285 릴리스 노트. 앱 기능 코드·버전은 변경하지 않는다.
- 완료된 기반: 코디네이터의 취소 즉시 숨김/기존 카드 유지→MP4·LRF 두 파일 재추가/자동 실행 없음, 새 store/코디네이터에서 숨김 복원→재추가/재열기, 취소된 작업 정리 중 동일 파일 거부→정리 후 허용의 정확한 selector3개가 실제 iPad 단위 테스트 r2에서 3실행/3통과/0실패/0스킵이다. 검증된 상태 전환이며 실제 화면/SD 원본 판정은 아니다.
- physical-r4 완료 관찰: 준비 답변 후 정확한 RemoteControl selector가 실제 시작됐고, Help에서 단위 호스트285/전체SHA27505b937541bdaf10d17494283c23980fda254d-dirty를 확인했다. 그룹 열기→취소→패널 부재·메뉴8개 활성, 콜드 재실행→패널 부재, 실제 홈·Files 메뉴 전환을 확인했다. 이후 새 `.dat` 카드가 추가된78개 상태에서도 실제 두 번째 취소→패널 부재→콜드 재실행 후 패널 부재가 확인됐다. 중지 상태의 취소 관찰이며 인식/내보내기 중 취소는 아니다.
- 보존: 그룹 재열기는 기존57 visible+보관20개를77 visible로 표시했다. 두 번째 취소 후 기존77개 ID·완료20개 단계/프로젝트/저장 플래그와 공통 설정은 보존되고 phase stopped/resumeOnForeground false/panelDismissed true다. 기존57/20 분할이나 원본/출력 바이트 동일을 주장하지 않는다.
- 남은 기준: 유효한 SD LRF/MP42개 재추가·중복/확장자 선택, 처리 중 취소, 메뉴 나머지6종 내부 동작이 OPEN이다. 일반 개발 후보286의 설치/Help 전체SHA와 취소 chooser 뒤 콜드 숨김은 QUE005F331에서 확인했다. 새 physical-r1도 폴더 내용 불일치로 실제 두 영상 가져오기는 미실행이며 대표님 직접 선택은 현재 어려움이다. r4와 physical-r1은 각각 selector1/1 뒤 quit/자체lock 해제다. 명령 러너 PASS로 제품 재추가를 통과 처리하지 않고 현재 미입증 단계부터 재개한다.

## IPD005V328 · SD 카드 두 영상의 실제 대기열 검증

- 원인: 이전 후보의 설치·집중 회귀는 끝났지만, 지정된 LRF/MP4 두 영상의 실제 처리·출력과 동일 이름의 확장자 선택은 검증되지 않았다.
- 남은 실행/기준: 현재 후보의 버전·전체 SHA를 먼저 확인하고 두 영상의 선택·처리·취소·재시작·프로젝트 저장·출력을 실제 화면과 결과 파일로 대조한다. 원본·기존 카드와 설정의 바이트를 보존하고, 메뉴 내부 동작과 청취·발열을 설치 성공과 구분한다.
- 근거: `ios/Reports/IPD005V328/`, `ios/Reports/QUE005V329/`. 285 후보의 완료/인증 시간 초과 이력은 해당 보고서와 Git에 남긴다.

## QUE005F327 · 취소 대기열 재출현·메인 메뉴 잠금

- 원인: 숨김 상태가 메모리에만 있고 실행 중 취소는 종료 정리를 기다린 뒤 저장한다. 재시작은 남아 있는 running 기록을 paused로 복구하고, 복원된 paused 또는 취소 정리 상태가 홈·불러오기·앨범·저장·내보내기·화자·자막 설정·설정의 공통 잠금을 유지한다.
- 해결: 큐 스냅샷과 분리된 앱 내부 표시 기록에 명시적 취소를 즉시 보존한다. 늦은 스냅샷 저장으로 숨김을 덮어쓰지 않으며, 취소된 큐는 stopped·자동 재개 해제 상태로 복구한다. 숨긴 큐의 전경 편집 잠금은 해제하되 새 실행/큐 변경은 실제 작업 정리가 끝날 때까지 막는다. 원본·완료 결과·그룹 프로젝트는 보존하고 명시적 가져오기·그룹 열기·시작만 다시 표시한다.
- 기준: 처리 중/일시 정지/완료에서 취소 직후 패널과 메뉴 잠금 해제, 늦은 가져오기/결과 차단, 종료 정리 전 앱 재시작에서 패널 재출현·자동 재개 없음. 실제 전경 영상 열기의 잠금과 중단 복구는 유지한다. 메뉴 8종과 모두 삭제 후 복원은 새 소스 실기기에서 별도 확인한다.
- 근거/범위: `ios/Reports/QUE005F326/scope.json`에 큐 저장/미리보기 소유자, ContentView의 좁은 시작 연결·초기 미리보기 조건, 관련 테스트 3개를 추가했다. 원인 소유자를 넘는 메뉴별 변경은 하지 않는다. 기존 배포284·다른 OPEN의 검증과 구분한다.
- 남은 검증: 실제 인식·출력 중 취소, 나머지 메뉴 내부 동작과 현재 정상 앱의 복구·재실행을 확인한다. 근거: `ios/Reports/IPD005V328/`, `ios/Reports/QUE005V329/`.

## QUE005F326 · 대기열 모두 삭제·동일 이름 확장자 선택

- 원인: 대기열에는 완료 항목 삭제만 노출되며, 가져오기 중복은 원본 참조만 비교한다. 폴더에서 같은 이름의 프록시/MP4가 연결되면 MP4를 자동 제외해 가져올 확장자를 선택할 수 없다.
- 해결: 기존 버튼 스타일의 모두 삭제를 추가한다. 실행 중에는 취소와 늦은 결과 차단 후 안전한 정리를 마치고 목록을 비우며, 원본/저장 프로젝트/출력은 보존한다. 동일 이름의 서로 다른 확장자는 가져오기 전에 선택하고, 그 뒤 기존 동일 원본 중복 확인을 수행한다.
- 확정: 대표님은 기존 카드를 유지하고 이번에 추가할 확장자만 선택하도록 답변했다. LRF/MP4도 자동 제외하지 않고 사용자에게 묻는다. 여러 이름에 공통인 확장자는 명시적인 전체 선택 버튼으로 한 번에 선택할 수 있다.
- 기준: 실행/일시 정지/완료 상태의 전체 삭제·복구에서 빈 목록, 이전 결과 보존, 진행률 초기화와 오래된 가져오기/콜백 차단. Files/Photos/폴더에서 여러 이름·확장자·대소문자/Unicode·선택 취소·기존 중복 확인을 처리하고 선택한 입력만 한 번에 추가한다.
- 근거/범위: `ios/Reports/QUE005F326/scope.json`. 구현·소스/현지화·빌드와 실제 화면/복구를 별도로 판정하며, 배포된284나 기존 OPEN의 완료로 확대하지 않는다.
- 남은 검증: 실제 동일 이름·다른 확장자 선택창, 모두 삭제, 처리 전후 재시작과 외부 결과 바이트 보존을 SD 원본으로 확인한다. 근거: `ios/Reports/IPD005V328/`.

## HLP005F323 · 실기기 도움말 녹화 신호 경로

- 원인: 한국어1단계 physical pilot의 XCUITest selector는 실행됐으나, 러너 재설치로 컨테이너 UUID가 실제 바뀌어 기존 절대 신호 경로 생성에서 sandbox 권한513으로 실패했다. ready/영상 동작은 미입증이다.
- 해결: HelpScreenshotCaptureUITests에 단일 안전한 상대 캐시 폴더 옵션을 추가해 테스트 프로세스가 현재 sandbox URL을 해석한다. 기존 절대 경로 프로토콜은 유지하고 앱 코드/버전은 변경하지 않는다.
- 입증: 테스트 소스716c2f584의 한국어 pilot r2에서 정확한 HelpScreenshotCaptureUITests/testRecordRequestedHelpTutorialClip()1실행/1통과/0실패/0스킵, 현재 sandbox ready/ACK와 홈→Photos 선택 화면 전환을 확인했다. 실제 MP4163.071667초/204프레임 전체 디코드 성공. 근거 Reports/HLP005F323/physical-ko-r2/verdict.json.
- 현재 진단/허용 산출물: 기존 MP4의 회전정보를 적용하지 않은 원본 프레임0/70/90/120초는 글자가 정상인 가로 화면이다. 저장된 -45도 display matrix가 재생 방향을 바꾸는 원인으로 관측됐다. 이전 raw sideways 기록은 최신 원본 픽셀 관찰로 구분한다. 원본 attachments MP4는 보존하고 ios/Reports/HLP005F323/normalization-r1/에 회전 matrix0의 재인코딩 없는 사본과 실제 홈→Photos 동작 구간 검수용 사본만 생성한다. 원본 압축 packet SHA/PTS/DTS/duration과 디코드 프레임·회전정보를 대조하고 기기 재생/28개 전체는 별도 OPEN으로 유지한다.
- 추가 입증: normalization-r1의 무재인코딩 사본은 회전 matrix0이며 원본과 mdat 바이트/204개 압축 packet SHA·정확한 유리수 PTS/DTS/duration/204개 디코드 픽셀 SHA·시각이 동일하다. 최종 홈→Photos 미리보기는8초/240프레임/start0이고 실제 첫 홈/마지막 Photos 화면의 정상 가로 방향을 관찰했다. 원본은 보존한다. 초기 stream-copy trim34.94초와 input-seek 파생본6.17초는 실패한 검수 시도로 구분해 보존한다. 근거 final-verdict.json/packet-preservation.json/independent-container-audit.json 및 home-to-photos-preview-final.mp4다.
- 남은 기준: 기술적 방향/동작 구간 사본은 검수했으나 실제 기기 재생과28개 전체 도움말 동작·설명은 OPEN이다. 원본 -45도 metadata 오류를 픽셀 회전 오류로 다시 기록하지 않는다. 교정 사본의 정적 프레임이나 디코드 통과로 기기 재생을 대신하지 않는다.

## COR004V314 · 교정 원문·편집·저장/재열기 실기기 검증

- 후속282 입증: 활성 교정노트의 기존 다시 적용 카드 접근, 실제0075 검증용 프로젝트의 저장된 수동BMW 규칙 적용·한 번의Undo와 다른5개 자막/표시 시간/행ID 유지. COR005F321은 완료해 제거한다. 영속UUID·원본 프레임·다중 자식·실제AI·손/청취는 OPEN이다. 원래 큐/marker/추천 바이트 복원, 최근/접근 기록의 내용·개수 보존 및 재열기 ID/시각 갱신을 구분한다. `Reports/COR005F321/delivery-verdict.json`.

- 입증278/279: 실제0075 복사본 인식·저장 완료, 원문6개/해시 보존, 단어 수정·분리된 텍스트 Undo/Redo·추천, 네이티브 저장/앱 재실행·카드 재열기 및 원문 관찰1건 유지. QA 결과만 처리했고 원래 큐/교정/marker는 바이트 복원했다. `ios/Reports/COR004V314/runtime-278-verdict.json`. 수락 후 부모 취소의 숨김 오류는279에서 수정·실제 취소/재열기·바이트 readback까지 완료해 COR004D317을 제거했다. 저장 규칙 적용/단일 Undo의 실제 화면은282/COR005F321에서 입증했다. 영속 프레임·원문 대조, 다중 큐 전환·실제 AI 분류/손/청취·성능은 OPEN이다.

- 남은 원인: 기존0085에는 최초 인식 원문이 없다. 새0075 검증용 프로젝트의 원문 roundtrip·확정 편집/추천은 입증했지만 현재 규칙 적용/단일 Undo와 다중 큐 전환은 아직 미입증이다.
- 다음: 후보282의 화면 적용/한 번의Undo 증거를 기반으로 영속ID/원본 프레임/해시와 다중 자식 전환을 추가 확인한다. 기존0085에 원문을 소급 생성하지 않으며 사용자 원본/큐 완료 결과·교정 데이터를 보존한다.
- 허용 범위: 검증 산출물은 `ios/Reports/COR004V314/`, 추적 파일은 temp/test/활성 릴리스 노트다. 제품 오류가 재현되면 소유자 경로·원인을 보고한 뒤 해당 경로만 최소 수정한다.
- 기준: 현재 버전/전체SHA, 실제 인식 완료/원문 자산, 편집·확정/추천·단일 Undo, 저장/재열기에서 원문 보존과 수정 자막 유지, 중복 학습 차단과 검증 전후 원본/기존 결과 보존. 합성 교정·수동 추가로 Apple 분류 품질이나 손/청취를 통과시키지 않는다.

## COR004F310 · 단어 전용 교정노트 확장

- 요청/상태: 인터뷰 확정 후 구현한다. 최초 자동자막 원문과 사용자 확정 수정의 단어 비교, 현재 추천 모두 무시, 단어 전용 공통 UI, AI 서비스/자막 학습 탭 비활성화가 범위다.
- 원인: 기존 추천은 동일 공백 단어 수의 위치별 치환을 두 번 관찰해야 노출하며, 변경 직전 텍스트를 비교한다. 새 규칙은 문장 exact·단어 word·substring contains 모드를 함께 제공한다. Apple Foundation Models proofreading descriptor는 현재 unavailable다.
- 해결: 프로젝트/원본/인식 세대별 최초 원문을 자동 교정 전 보관하고 편집 확정 이후 단어를 정렬한다. 한 번 수정부터 추천하며 동일 언어·교정 쌍을 서로 다른 원본 자막 3개에서 확인한 뒤 Apple AI가 오인식/맞춤법/타이핑 오류로 판정하면 자동 등록한다. 재편집·Undo/Redo·자동 적용·분할/병합·삽입/삭제·번역은 중복 집계하지 않는다.
- UI/적용: 모두 무시는 현재 목록만 닫고 새로운 사용자 편집에서 다시 평가한다. 새 규칙은 한 단어→한 단어/전체 단어 일치로 고정하고 Match 메뉴를 제거한다. AI 서비스/자막 학습 탭은 비활성, 교정노트가 기본이다. 자동 등록된 새 규칙만 현재 자막에 적용하며 텍스트 변경은 한 번의 Undo로 복원한다. legacy 자료는 보존하고 출처 없는 과거 횟수로 자동 등록하지 않는다.
- Apple AI: OS·기기·Apple Intelligence·모델/언어 사용 가능 상태를 확인해 후보의 오류 유형만 검토하는 선택 보조로 연결한다. 실패/미지원 때도 로컬 단어 비교와 수동 규칙은 유지한다. 긴 프로젝트는 변경 문맥만 묶어 처리하며 적용 시 프로젝트/문서 revision을 대조한다.
- 확정 보완: Apple AI 미지원/꺼짐/실패는 추천·수동 추가만 유지한다. 큐 실행의 교정노트와 자동 적용 설정도 fingerprint로 고정해 새 학습이 실행 중 배치를 변경하지 않게 한다.
- 진행: 원문/journal·hash, 확정 단어 편집·독립 자막3개/중복 배제, 현재 목록 무시, 동시 저장 병합, 취소/오래된 결과 차단, 현재 적용/Undo 및 큐 설정 동결의 집중 단위 검사가 실제 iPad에서 통과했다. 실제 Apple 모델은 available/영어 지원이며 합성 teh→the1건을 승인했다. mock coordinator 검사와 실제 AI 예시를 구분한다. 현지화/문서·Mac 정적76개 PASS다.
- 남은 기준 OPEN: 영속 프레임·원문 대조·다중 큐 전환의 실제 화면, 한국어/영어 실제 오인식·맞춤법·타이핑/의미 변경의 AI 분류 품질·손 판정·성능. 실제0075 원문 보존/저장·재열기/확정 편집·추천은278에서, 추천 수락 후 취소 보존은279에서 입증했다. 정확한 단위 검사/Apple 예시를 전체 실사용 품질로 올리지 않는다. 근거 test.md COR004F310/COR004V314/COR004D317 및 해당 Reports verdict.
- 수정 검증 완료: 274 실화면에서 자식 입력/버튼 ID 분리, 문장 입력의 추가 비활성, 단어 입력의 활성·공백 제거, 모두 닫기와 저장 대안 숨김·관찰 보존을 확인했다. 임시 규칙 draft는 취소했고 실제 추천 파일을 원래 바이트로 복원했다. 근거 `Reports/ALL004E311/followup-274/physical-observation.json` 및 `fixture-restoration-verdict.json`.
- 제목 검증 완료: COR004L313에서 템플릿 우선순위를 수정했다. iPad 집중13/13·276 버전1/1, 개발 설치본 전체SHA와 한국어 규칙0/1·draft 취소/재열기를 실제 확인했다. 작은 UI 검증 목록은 종료 후 원래738관찰/10기존무시로 복원했고 실제 큐/추천 파일은 재실행 후에도 바이트가 같다. 완료된 제목 항목만 삭제했다. 근거 test.md COR004L313과 Reports/COR004L313/physical-observation.json. 과거 키보드 안정 전제와 실제 학습·AI 적용·Undo·저장/재열기는 위 OPEN을 유지한다.
- 재개 전제: 기존0085의 실제 manifest/proof에는 최초 인식 baseline 자산이 없다. 새0075의 원문·편집·저장/재열기 증거는 COR004V314에 보존했다. 저장 규칙 적용/Undo는282에서 그 검증용 프로젝트로 입증했다. 후속 영속성·다중 자식 검증에도 같은 입력을 쓰며 이전0085에 원문을 소급 생성해 학습 PASS로 삼지 않는다. 원본·기존 완료 결과는 보존한다.

## QUE004C309 · 대기열 취소 상시 활성화와 완료 삭제 조건

- 원인: 취소 버튼은 실행/일시 정지 상태만 허용하고, 완료 항목 삭제는 전경 영상 열기·중복 확인의 편집 잠금까지 공유한다. 시작 전 취소도 중지 상태로 반영되지 않는다.
- 해결: 취소는 항상 활성화하고 시작 전 대기 항목도 결과를 보존한 중지 상태로 전환한다. 완료 항목은 전경 열기/중복 확인과 독립적으로 목록에서 제거할 수 있게 하되 현재 runner 항목과 가져오기/종료 저장 구간은 보호한다. 숨긴 완료 항목의 프로젝트·출력·진행 집계는 보존한다.
- 기준: 대기/실행/일시 정지/중지/완료에서 취소 버튼 접근 가능, 반복 취소 안전, 완료/음성 없음 카드가 있으면 삭제 가능, 전경 열기 및 다른 항목 처리 중 완료 삭제 가능, 현재 처리 항목/완료 자료 보존. 실제 화면·취소/재개·저장/복구는 OPEN이며 컴파일 근거를 test.md와 ios/Reports/QUE004C309/에 기록한다.
- 후속 QUE005C324: 취소 즉시 메뉴 숨김과 메인 자동자막 큐 모드 해제는283/42bb1f9126f191c58b1b5afc24a6be12f8b182e0에서 집중7/7 및 실제 iPad 중지/완료 상태 취소·검증 그룹 재열기·원래 큐23/보관20 바이트 보존으로 입증했다. 실제 인식/출력 중 엔진 정리·재개/종료 복구와 iPhone18 변경 화면은 이 부모 게이트에 OPEN으로 남긴다. Reports/QUE005C324/delivery-verdict.json.
- 남은 판정: 실인식/출력 중 엔진 정리·완료 카드 삭제·재개/종료 복구·iPhone18 화면은 OPEN이다. 초기 컴파일 근거와283의 실제 취소 증거를 각각 보존한다.

## PRJ004G308 · 그룹/개별 프로젝트 구분과 편집한 자식만 저장

- 원인: 최근/프로젝트 목록에 그룹 유형이 없고, 큐 카드 열기와 전환이 무조건 편집용 프로젝트 복사·개별 저장을 수행한다.
- 해결: 모음은 그룹 프로젝트로 한 번 등록하고 실제 편집한 자식만 개별 프로젝트로 공개·등록한다. 읽기·재생만 한 영상은 그룹의 내부 분석 체크포인트로 보관한다. 최근 목록에 유형을 표시하고 프로젝트 열기는 그룹/개별 구분으로 제공한다.
- 기준: 그룹 재열기/재저장 후 최근 중복 없음, 자동 분석/카드 열기/재생/탐색만으로 개별 프로젝트 생성 없음, 자막/컷 실제 편집 후 개별 저장·최근 등록 및 그룹 재열기에서 편집 보존, 부분 실패/재시도·기존 자료 보존. 소스/컴파일 근거와 실제 화면·저장/재열기 OPEN을 test.md 및 ios/Reports/PRJ004G308/에 기록한다.
- 남은 검증: 실제 화면에서 그룹/개별 편집·Undo·저장/재열기, 권한 만료·중단 복구와 동시 대기열 진행을 확인한다. 근거: `ios/Reports/PRJ004G308/build-verdict.json`, `summary.md`.

## CUT004R306 · 컷 출력 중단 복구와 완료 결과 재사용

- 원인: 컷 출력은 실패/취소 journal과 생성 파일을 보관하지만 다음 시작에서 재사용하지 않아 이미 만든 MOV를 다시 렌더한다.
- 해결: 앱 내부 receipt를 복구 기준으로 보관하고 동일 큐/목적지/출력 모드·편집/자막/원본 바이트/캔버스/후보 식별이 일치하는 미완료 실행만 복구한다. 완료 MOV·SRT의 해시를 다시 확인하고, MOV만 완료됐으면 동일 예약 이름의 SRT만 생성한다. 외부 파일은 덮어쓰지 않는다. 자동 실행은 하지 않는다.
- 기준: 중단 후 완료 결과 재사용·부분 SRT 저장 복구, 편집/원본/캔버스 변경 및 파일 손상·경로 탈출·이미 완료된 실행 재사용 차단, 취소/락 해제의 집중 검사. 실제 종료·권한 만료·원본21개·실기기 출력/싱크는 별도 OPEN이다.

## COL003I303 · 모음 프로젝트 구현·통합 검증 실행

- 원인: 큐의 내부 체크포인트만으로는 상위 모음 저장·재열기와 편집한 완료 항목의 선택 재인식을 수행할 수 없다.
- 확정: 모음 구현 후 통합 검증, main 커밋/푸시·TestFlight·iPad 전달. 원본 위치는 나의 iPad/Downloads. 선택 Files 폴더에 모음/자식을 자동 저장하고 영상은 참조한다. 재인식은 컷을 유지하며 이전 자막을 보관하고 새 자막을 적용한다. 혼합 규격 합본은 메인 출력 설정으로 재인코딩하며 무손실 표시를 하지 않는다. 외부 프로젝트는 지원 컷/자막/미디어부터 검증한다. 도움말/iPhone은 HLP005F323·RUN012T409의 미완료 기준으로 재개하며 자동 검증 후 필요한 대표님 판정을 받는다.
- 해결: 기존 ProjectFormatKit 모음 DTO, 독립 Store, 큐/프로젝트 어댑터를 사용한다. 자식 저장 후 manifest를 갱신하고 설정/편집 세대·원본 연결을 보존한다.
- 기준: 부모/자식 저장·재열기·전환·선택 재시작·이전 결과 불변·경로 안전성, 실제 원본21개 대응과 컷/싱크/출력 검증. 입력 선택/인증/손/청취가 필요한 게이트는 OPEN이다. 근거 test.md COL003I303 및 Reports/COL003I303/.
- 진행: 모음 manifest/부모·자식 저장·복구/선택 재시작/프록시 원본 연결 구현. 패키지9, 앱 r5 51 검사 PASS. 이전 경로 탈출·제외 항목 설정 변경 실패는 수정 후 통과했다. 단일 편집 클립 합성과 Coordinator의 r7은36/36 PASS이며 UI 회전2건은 실패 상태다.
- 진행 추가: 합본의 정확한 CMTime 계획·오디오 속도 유지 합성·기존 MOV 렌더/컷 이름 예약 경계 구현. combined-r5는9 전체/8 통과/0 실패/1 스킵이며 실제 렌더는 Simulator 하드웨어 인코더 미확인으로 실기기 OPEN이다. 화면 검사 설정 우선순위 수정 후 ui-r2는2 실행/2 실패다. 기기는 세로지만 앱 창이 가로에 남는 증거를 확보했으며 앱/scene/Simulator 창 원인은 아직 OPEN이다.
- 진행 추가: 개별/합본/둘 다 출력 UI·큐 연결. 완료된 표시 카드의 불변 편집 사본을 순차로 읽고 촬영 원본 컷 MOV·SRT와 해시 journal을 보존한다. 취소/자원 만료/발열/메모리 경고에 안전하게 멈추며 iPad 별도 패널에도 진행률·취소를 연결했다. 연결44/44·리뷰18/18·합본 자막 경계1/1·iPad 상태 전달1/1 PASS이며 중간 컴파일 실패를 보존했다.
- OPEN: 실제21개 원본/실기기 출력·음성싱크·Photos 저장·종료 복구·새 출력 팝업 화면·회전/스타일·새 후보 전달. 기존 COL003F295 및 미입증 게이트를 구현만으로 닫지 않는다.
- 실기기 사전 확인 추가: iPad available/잠금 해제, 설치 레지스트리00.02.64(268). 현재9575DD42 큐는stopped/표시0/보관20이며 완료17·음성 없음3, 모두 이전LRF 참조다. 실제21개 촬영원본/연결·현재 원본 해시는 미입증이다. Mac 여유 약661MB로 새 후보 빌드/설치를 시작하지 않았으며 저장 공간 확보 후 이어간다. 읽기 전용 근거 Reports/COL003I303/device-preflight-r1/preflight-verdict.json; 새 SHA·실기기 출력 PASS가 아니다.
- 공간 전제 해결: SIM003C305에서 시뮬레이터 기기/런타임·전용 빌드 파일을 삭제해 최종 여유60.67GiB를 확인했다. 모든 가상 기기와 다운로드 런타임은 없어졌으므로 다음 Simulator 실행은 재설치가 필요하다. 실기기 후보 전달/출력 게이트는 아직 미실행이다.
- 전달 추가:269/소스1475bb11a59f8345ac05efee3c600d08756af80d 설치·전체 SHA/합성4/4/UI 호스트1/1 증거는 Reports/COL003I303/device269-verdict.json에 보존한다. 이후272의 전달 근거는 Reports/ALL004E311/에 보존한다. 촬영원본MP4 21개는 대표님이 용량 부족으로 나중에 검증하도록 보류했다. 실제 큐/음성싱크/출력/팝업·재열기는 해당 입력으로 입증할 때까지OPEN이다.

## COL003F295 · 21개 영상의 모음 프로젝트·초안 컷 편집

- 최신 원본 대조(2026-10-15): 대표님이 지정한 iPad `LumaFusion/UserMedia/I7`를 Device Hub로 확인했다. 현재 총40항목은 영상20개(0074…0093)+SRT20개이며 별도21번째 영상은 확인되지 않았다. 기존20개 큐 근거는 재사용하고 정확21개 원본 조건은 미완료로 유지한다. `Reports/ALL015R481/ipad-i7-current-files-inventory-observation.json`.

- 대표님 목표: 오즈모 영상21개의 자막·컷 경계를 큐로 생성하고, 자막을 보며 컷 삭제·분리·길이 조정·자석 스냅으로 초안을 편집한다. 원본 품질의 컷 영상을 다른 편집 툴로 넘긴 뒤 Taption에서 최종 자막을 마무리한다. 상위 모음 프로젝트1개 아래 개별 네이티브 프로젝트21개를 자동 저장하고, 모음을 다시 열면 큐와 각 영상의 편집 상태를 복원한다. 완료 카드도 선택해 재시작할 수 있어야 한다.
- 원인/현재 경계: 현재 큐는 앱 내부 current.txt/queue.json과 항목별 네이티브 체크포인트·편집용 사본을 보관한다. 사용자 파일로 저장·열기 가능한 상위 모음과 편집한 완료 항목의 선택 재분석은 없다. 현 start는 성공 항목을 실행 대상에서 제외하며, 재시도 입력은 편집용 사본이 아닌 체크포인트/원본이다. 기존 실기기 입력은 LRF프록시20개로 새 요청의21개 및 촬영 원본 MP4와 구분한다.
- 확정 요구(대표님 답변): ① 재시작은 컷 편집을 유지하고 남은 구간을 재인식한다. ② 영상별 개별/합본 출력을 선택할 수 있다. ③ 외부 툴은 LumaFusion 또는 Final Cut이며 최종 영상/프로젝트 파일 회수를 모두 목표로 한다. ④ LRF 프록시로 분석·편집하고 연결된 촬영 원본MP4에 컷을 적용해 출력한다.
- 해결 방향: 기존 자식 FCPXML+.assets 형식과 분석/편집/스마트 컷 엔진을 재사용한다. 별도 모음 manifest/store가 안정적인 자식 ID·상대 프로젝트 참조·순서·활성 카드·항목별 편집/분석 세대·프록시/촬영 원본 연결을 소유한다. 카드/모음 전환은 현재 자식 저장 완료 후 진행한다. 선택 재시작은 저장된 컷 편집 스냅샷과 최신 메인 자동자막 설정을 고정해 남은 구간만 처리하며, 다른 자식·이전 완료 결과·원본을 보존한다. 출력은 개별/합본 선택과 기존_cut_번호 파일명 규칙을 따른다. 프록시/원본의 대응과 시간·프레임 기준을 검증하고 원본에 컷을 적용한다. 외부 프로젝트는 실제 교환 형식과 가져오기/내보내기 지원 범위를 확인한 뒤 연결하며 파일 선택만으로 전체 호환을 주장하지 않는다.
- 현재 허용 경로: 설계 기록 temp.md/test.md만 갱신. 앱 구현 전에는 모음 DTO/store, 큐 Coordinator/ProcessingAdapter, 기존 프로젝트 열기·저장 어댑터의 필요한 경로/심볼을 정해 고지한다. 기존 타임라인·인식·출력 엔진은 새 요구의 오류가 입증된 소유자만 수정한다.
- 검증 기준: 정확한21개 원본/프록시 연결 확인; 부모 저장·닫기·재열기 후21개 자식의 자막/컷/VAD/편집 상태·순서 복원; 카드 전환/종료 복구 시 편집 보존; 선택 재시작의 실행 범위·취소·오래된 콜백 차단과 다른 자식 불변; 실제 입력의 삭제·분리·trim·스냅·Undo와 출력 프레임/화질/음성 싱크/원본 보존; 외부 편집 이후 자막 마무리 경로 대조. 기존 실기기 OPEN은 이 기능 결과로 닫지 않는다.
- 진행 순서: 상위 모음/자식 자동 저장·열기 → 카드 전환/편집 보존 → 선택 재시작 → 프록시/원본 연결·개별/합본 출력 → 외부 편집 결과 회수. 구현 전 필요한 소유자 경로/심볼을 고지한다.
- OPEN: 위4개 선택 질문은 답변 완료다. 촬영원본MP4 21개는 현재 없고 용량 부족으로 대표님이 검증을 보류했다. 상위 모음/선택 재시작·개별/합본 출력의 구현·집중 증거는 COL003I303을 재사용하고 실제 입력·저장/재열기·교환 프로젝트·원본 대응/싱크부터 검증한다. 최종 영상 반환과 프로젝트 반환은 각각 검증하며 기존 실기기OPEN을 닫지 않는다. 근거 test.md COL003F295 참조.

## QUE003S301 · 자막 대기열 패딩·작은 스페셜 버튼 스타일

- 남은 기준: 실제 테마·회전·접힘·큰 글꼴에서 사방 여백/작은 버튼/카드3개/터치·독립 스크롤을 확인한다. 268 설치/전체 SHA와 배치 단위7 PASS는 완료했으며 해당 UI 조합은 미입증이다. test.md REV003R302 참조.

## QUE003P300 · 세로 모드 큐테이블 한 줄 배치

- 최소 수정 허용 소유자: `ios/Packages/TaptionCoreEngine/Sources/TaptionCoreEngine/Presentation/BatchCaptionQueuePanelLayout.swift`의 private expanded height, `ios/Taption/UI/Release/Features/BatchCaptionQueue/BatchCaptionQueuePanelView.swift`의 최소 높이 metric, `ios/TaptionTests/Core/BatchCaptionQueuePanelLayoutTests.swift`와 기존 큐 UI 검사. 공개 API·메뉴 구성·저장 의미는 유지하고 충분한 영역에서370pt/카드3개, 부족한 영역에서 clamp/독립 스크롤·장애물 비겹침을 검증한다. R20 종료 뒤 적용했다. 수정 후 R21의 배치 검사 10개가 통과했고, R4의 정확한 회전·접기 UI 검사 1개에서 세로 목록에 완전한 카드 3개가 들어오는 것을 확인했다. 단위 검사와 시뮬레이터 결과는 `test.md` 및 `ios/Reports/ALL015R481/queue-ui-r4/rotation-verdict.json`에 기록했다. 새 후보의 실기기와 큰 글꼴·OS Dynamic Type 조건은 남아 있다.

- 이번334 iPad 관측: 세로 회전·독립 목록 스와이프·접기/펼치기와 재생/특수 컨트롤 비겹침은 확인했다. 충분한 하단 공간이 보여도 전체 카드가2개만 표시돼 카드3개 조건은 미충족이다. 높이 예산 소유자 진단 뒤 private cap을370pt로 수정했다. 현재334 실기기는 수정 전 화면이며 새 후보 관찰은 남긴다. 근거 `ios/Reports/ALL015R481/ipad334-queue-portrait-observation.json`.

- 남은 기준: 실제 세로 화면의 재생/특수 컨트롤 비겹침, 한 줄 헤더·버튼·카드, 카드3개 표시와 독립 스크롤. 좁은 창/회전/접힘의 실제 화면은 OPEN이다. 268 설치/전체 SHA와 portrait를 포함한 배치 단위7 PASS는 완료했다. 이전 후보 화면을 새 UI PASS로 재사용하지 않는다. test.md REV003R302 및 Reports/QUE003P300/ 참조.

## MNU003P299 · 파일 열기·프로젝트·영상 출력 메뉴 패딩 통일

- 검증 기준: 268 실제 가로/빈 편집기의 일반 파일 열기·프로젝트·출력 메뉴 캡처와 공통 행 x32pt/하단 기준은 확인했다. 남은 조합은 큐 하위 메뉴·회전·키보드/큰 글꼴이며 카드 내부16pt·행8pt·헤더12pt·메뉴바 간격을 대조한다. 기본 화면 PASS로 전체 조합을 닫지 않는다. test.md REV003R302 참조.

## CLP003S298 · 클립 경계 축소 시 무음 정합성의 추가 게이트

- 남은 기준: 확장·제스처 취소·실제 큐 실행 중 같은 편집과 프레임별 화면 갱신/손 확인. 120Hz/240Hz·메모리/발열은 이번 정합성 PASS로 닫지 않는다.
- 자료 제한: 녹화16:27Z 과거 로그는 현재 기기/iCloud에 없다. 새 실기기 로그3건과 저장 결과로 수정 효과를 확인했으며 과거 검은 프리뷰/헤더 불일치까지 해결했다고 주장하지 않는다. 외부 LRF 직접 해시는 미확보다.

## LLC003S297 · 스마트 컷 출력의 싱크·무손실·속도 검증

- 대표님 우선순위: 음성 싱크 보존1순위, 원본 품질/무손실 보존2순위, 출력 속도3순위. iPad Files/실제 LRF/Photos 입력을 확인하고 최대30분 기준 영상을1분마다 잘라 원본/출력의 프레임·오디오·구간 경계·누적 드리프트를 측정한다. 이름은 영상제목_cut_01.mov 형식으로 기존 파일명 안전/충돌 규칙을 따른다.
- 남은 기준: 실제 촬영 원본 MP4와 기존 앨범 원본의 같은 검증, 외부 Files 저장 파일의 독립 바이트 readback, Photos 원본 컨테이너 SHA, 실제 재생/저장 취소·실패 보존·메모리/발열·손/청취. 이번 Photos 입력은 생성한 기준 영상이며 기존 20분 50초 촬영 영상의 검증으로 간주하지 않는다. 임의 컷의 경계 영상은 재인코딩이며 전체 컨테이너/DJI 부가 트랙까지 바이트 무손실인 출력은 아니다.
- OPEN:촬영원본MP4는 용량 부족으로 대표님이 나중에 검증하도록 보류했다. 실제 Photos 입력 확보·검증은 별도다. 기존20개LRF를 새21개 또는4K원본으로 간주하지 않는다. 과거 main/TestFlight 전달의 승인·근거는 Reports/ALL004E311/에 보존한다.

## QUE003U296 · 큐테이블 카드3개가 보이는 세로 배치

- 남은 기준: 실패 카드/전체 오류 popover·짧은 화면 스크롤·큰 글꼴 조합의 실제 조작. 연결 Simulator의 네이티브 CUA 제어가 Invalid app으로 거부된 이전 조작은 미실행 기록으로 보존한다. 이 조합을 정적 소스나 명령 호스트 PASS로 닫지 않는다.

## QUE003R291 · 앱 종료 후 큐 복원의 자동 실행 방지

- 남은 기준: 실제 paused/true 기록의 cold restore와 같은 프로세스 시스템 정지/만료 후 복귀. 단위 대조군과 running 종료 복구로 이 두 물리 조합을 닫지 않는다.

## UIP002A286 · UI 패딩 점검의 남은 범위

- 남은 해결: 실제로 열리지 않은 클립 전환 화면과 실기기 전용 음성 화면, 미관측 UI 상태 및 전체 테마/글꼴 조합을 전제가 갖춰진 후 관측한다. 새 오류가 확인되면 소유자 경로/이유를 고지하고 최소 수정한다.
- 검증 기준: 실제 화면 캡처와 조작 결과로 판정하고 정적 목록이나 러너 PASS로 전체 UI를 통과 처리하지 않는다. 도움말·iPhone은 HLP005F323·RUN012T409의 미완료 기준으로 재개한다. 연결 iPad 인증은 이미 통과했고 필요한 원본 선택/추가 인증만 해당 단계에서 확인한다.

## IPD002V284 · 실제 iPad XCUITest

- 262/263/265 설치/실제 전체 SHA·메뉴·독립 스크롤·큐 실패만 재시도/복구·카드 이동/제거, 각 완료 러너의 exact RemoteControl selector1/1 PASS를 확인했다. r1/r2 하네스 실패는 보존한다.
- 남은 기준: 새 후보와 미입증 화면·편집·원본·자원 조합. 명령 러너 PASS를 제품 전체 PASS로 올리지 않는다.

## IPD001V281 · 연결된 iPad 개발 후보 설치·실제 큐 재검증

- 258 완료13/무음2/실패5와262 완료17/무음3/실패0은 별도 실행이다. 현재 결과는 여러 설정 세대다.
- 남은 기준: 외부 바이트·독립 원본 해시·청취/재열기·자원/성능. 이전 job 결과 보존 readback을 현재 fresh job과 구분한다.

## QUE001F282 · 실기기 큐 체크포인트에 원자적 저장 임시파일 혼입

- 동일 원본0079/0083/0086/0088/0093의 현재 VAD native proof는 성공했다. 기존 수정 전후 대조군/소유자 테스트는 test.md에 보존한다.
- 남은 기준: 이전 job 완료 결과 보존 readback과 실패5개 직접 재시도 여부를 구분하고 새 필수 자산/권한/취소/엔진 실패를 기록한다.

## UIX001V279 · iPhone 하단 파일 버튼의 접근성·입력 영역

- iPhone 검증 재개. 남은 기준: 큰 글꼴/회전/footer safe area 중앙 탭·AX/VoiceOver·실제 터치 영역. 위쪽 부분 탭 성공으로 닫지 않는다.

## QUE001F276 · LRF 큐 수정 후 실제 입력 재검증

- 현재20개 완료17/무음3/실패0, 실패2개는 최신 Large/자동언어/VAD/컷OFF 재시도 완료.
- 남은 기준: 동일 설정 단일/큐 결과·실제 음성 없음 판정과 기존 일반 STT 실패 원인. 컷OFF 재시도를 컷ON 통과로 올리지 않는다.

## QUE001U275 · 큐 자동 폭·최소화 높이 추가 화면 검증

- 실제265의 가로/세로·컨트롤 상하·Special 좌우·앱 글꼴+5/두 테마 비겹침, 접힌 chrome54pt/펼치기·줌 유지를 확인했다. 남은 기준: 컨트롤 배율·OS Dynamic Type·iPhone·손 터치와 추가 스크롤 조합. 테마·큰 글꼴은 QUE001U272와 함께 검증한다. 배치 단위 5개와 기본 iPad 시뮬레이터 배치/스크롤/최소화 UI는 PASS이며 반복하지 않는다. 실제 터치는 OPEN.

## FOP001U274 · 파일 열기 하단 메뉴 실제 화면 검증

- 실제265 일반 파일→큐 메뉴 하단 위치/전환과 native Files·폴더·Photos 열기/취소(선택 없음)를 확인했다. 서비스 화면의 AX는 wrapper만 보여 screenshot 좌표를 사용했으므로 VoiceOver를 통과 처리하지 않는다. 남은 기준: 실제 원본 선택/권한/작은 화면/접근성. 하단 배치 수정/컴파일/257 배포는 완료됐다.

## QUE001R265 · 중복 확인·가져오기 경쟁의 남은 화면 검증

- 실제 Files0085 취소/제외는20개 기록 불변, 포함은 새1개/기존20개 불변이었다.
- 남은 기준: 안내 중 이동/삭제/시작 잠금·연속 가져오기/복원 경쟁·Photos 세 선택지.

## SUB001P264 · 자막 경고 안내창의 아래쪽 위치 이탈

- 실제263 한 경고의 정지5회 위치 불변/세로 viewport 안 및 재생 후 다른 무경고 행에서 부재를 확인했다. Reports/QUE003R291/physical-263-warning-position-verdict.json 참조.
- 검증 기준: 재생/정지·큐/자막 스크롤·자막 변경·반복 표시·긴 경고에서 안내창이 현재 자막의 세로 편집기 viewport를 벗어나거나 이전 위치를 누적하지 않는다. 가로 편집기 바깥1pt는 기존 iPad 정책과 구분한다. 소스/빌드와 실제 화면 증거를 구분한다. 미입증 화면부터 원인을 구분하고 실제 소유자만 수정한다.

## QUE001S263 · 독립 스크롤 실기기 확인

- 실제0076/51행의 양쪽 독립 스크롤·상대 행/좌표 불변 PASS.
- 남은 기준: 다른 레이아웃·큐 밖 터치패드. iPhone은 RUN012T409의 미완료 기준으로 재개한다.

## QUE001L262 · 0085 자동 언어·영어 자막 원인 확인

- 과거 실행0085는 VAD speech8.3083초에서 en/raw confidence−0.164462·영어119개,0086은 ko/한국어36개였다. 이번334 i7 완주 출력0085는113개 cue/영어 중심,0086은38개 cue/한국어 중심이다. 보존된 이번 로그에는 대상 두 파일의 감지값이 없어 과거 감지값을 현재 값으로 대체하지 않는다. `ios/Reports/ALL015R481/i7-language-current-review.md`.
- 남은 기준: 실제0085 원본/감지 구간 청취·출력 대조. 시스템 UI 언어로 음성 언어를 강제하지 않는다.

## QUE001E261 · 카드 편집 후속 화면 검증

- 남은 검증: 새 후보 설치 후 사진의 같은 원본을 다시 선택해 중복 안내/세 선택지와 카드 편집을 확인하고 iPhone 및 다른 테마의 화면을 대조한다. 원본·완료 결과는 보존하며, 실행 중 큐의 이동/제거·설정 변경 잠금과 QUE001B271의 완료 카드 독립 편집 허용을 구분한다.

## QUE930F258 · 실제 큐 처리·출력의 남은 검증

- 남은 기준: 현재 후보로 오즈모 원본 20개를 재실행해 입력별 완료/실패/무음, 실패 후 계속 진행·실패만 재시도·취소·재개·복구를 기록한다. 단일/큐 출력 비교, SRT 타이밍, MOV 길이/FPS/프레임/투명도/해시, Files·Photos 외부 저장·원본 보존·재열기를 각각 확인한다. LRF 진단은 QUE001F276, 언어는 QUE001L262, 처리 중 편집/백그라운드는 QUE001B271과 공유한다. 이전 244~253 실행과 18개 성공·251 running JSON 오판 근거는 test.md와 ios/Reports/QUE930F258/에 보존돼 있다. 이전 성공·started 문구·과거 unattended 세션을 현재 실행/완료로 사용하지 않는다.

## QUE001U260 · 압축 큐 화면 후속 검증

- 남은 기준: iPhone·다른 테마에서 작은 카드 글꼴, 패널 여백, 목록 스크롤과 버튼 잘림을 확인한다. QUE001U275/QUE001U272와 함께 한 번만 실행한다. 이전 시각 자료는 test.md QUE001U260에 보존한다.

## QUE001U259 · 큐 공통 테마·접근성 화면 검증

- 남은 기준: 한국어/iPhone/다른 테마/큰 글꼴에서 공통 버튼 높이·간격·텍스트 가독성과 카드 잘림을 확인한다. QUE001U272와 화면 증거를 공유한다. 실제265의 한국어·앱 글꼴+5/rose-paper·blue 가로/세로 actions44pt 정렬을 확인했다. OS Dynamic Type·다른 테마는 OPEN이다.

## OPT927P240 · 코덱스 작성 코드 다방면 리뷰·최적화 (240 Hz 동기 입력 예산)

- 남은 기준: 현재 후보·같은 대표 픽스처에서 E5~E8/F2~F4/I1/I3/I4의 240Hz 동기 입력 p95 4.167ms와 120Hz 표시/손 체감을 분리 재측정한다. 기존 전 행 패킷 개선과 후속 P241/P242/BGT929P256 구현을 재작성하지 않는다. 남은 전체 행/타임라인 순회 비용은 최신 경로에서 소유자를 특정한다.

## HLP927R001 · 도움말 누락 동작·설명 검증

- 이번 범위 완료 근거: 실제 메뉴 진입·프레임 이동, 이미지 방향/crop, 출력 대상 접근성/테마, 실제 클립 경계 탐색은 R6~R10 및 R23으로 확인했다. 세부 결과와 실패 원인 구분은 `test.md`에 남긴다. 캡처 자산은 배포 리소스로 승격하지 않았다.
- 남은 기준: 28개 실제 동작·녹화 클립·시간/손가락/방향 설명, 한국어/영어·테마·큰 글꼴·접근성·iPad/iPhone 재생. 정지 화면이나 selector 성공만으로 전체 도움말을 완료 처리하지 않는다.
- 07 정밀 탐색은 현재 공통 플레이헤드 색상으로 강제 상태를 시각 구분할 수 없다. 실제 제스처·프레임 결과를 검증한다. 17은 편집 키 탐색 버튼만 확인됐으므로 전체 단축키 표시·외부 키보드 검증을 남긴다. 두 단계는 즉시 자동 캡처 가능 목록에서 제외했다.
- 02 실제 Files 영상/SRT 가져오기·결과, 11 실제 인식 진행, 12/13 분석 결과/컷 정렬, 편집·키보드·트랙패드·마커 동작, 20 전체 특수 버튼, 27 저장·재열기의 남은 조건을 실제 동작으로 증명한다. 가짜 완료 상태로 채우지 않는다.
- 허용 소유자: `HelpScreenshotScenarioContracts.swift`, `Scripts/lib/help_tutorial_registry.py`, `test/HelpScreenshotScenarioRunner.swift`, `HelpScreenshotScenarioRegistryTests.swift`, `HelpScreenshotCaptureUITests.swift`, `UI/Release/ProjectExportPopupView.swift`. 제품 저장 형식·기본 타임라인 색상·출력 동작은 이번 표시 보정에서 변경하지 않았다.

## OPT927P241 · 행 삽입·삭제 시 자막 에디터 목록 부분 반영 (약 −3.7 ms)

- 기존 부분 행 반영 구현을 재사용한다. 남은 기준: 현재 E6~E8 비용·스크롤 오프셋·포커스 행·iPad 화면, OPT927P240/BGT929P256과 공유.

## OPT927P242 · 구조 편집·Undo/Redo의 문서 전체 비교 생략 (약 −2~3 ms)

- 기존 pendingSubtitleTimelineEditScript 구현을 재사용한다. 남은 기준: E5~E8/F3/F4 비용·타임라인 캐시·Undo 동일성.

## OPT927P243 · Release(-O) 빌드 실기기 측정

- 남은 기준: 동일 실제 입력의 Debug/Release(-O) 표본·온도·동기 입력4.167ms/표시8.333ms. 옛 n=1/12 수치를 현재 판정으로 쓰지 않는다.

## CUT927P244 · 컷 편집 모드: 컷 이동·조정·자막 갱신 시간 최적화

- 남은 기준: 현재 후보에서 J1 컷 모드 진입과 J3 취소/확정 경로의 잔여 비용을 재측정한다. 이전 픽스처는 클립 경계를 넘는 자막 때문에 취소 폴백을 탔으므로 실제 성공 확정 경로도 따로 검증한다. 입력마다 도는 J2와 진입/취소 일회성 비용을 구분하고 Undo·프레임/문서 의미를 보존한다.

## SUB927P245 · 자막 편집 모드 최적화

- 남은 기준: 병합 E6/추가 E8의 최신 p95와 목록 행 구성/레이아웃 비용을 현재 후보로 측정한다. 이전 Release n=12에서 E6 p95 5.33ms/E8 p95 4.25ms였으나 이후 BGT929P256 변경이 있으므로 옛 수치를 현재 실패로 사용하지 않는다. 캐시·선택·Undo·120Hz 표시도 분리 확인한다.

## SIL928V247 · 무음 세그먼트 삭제·추가 동작 검증

- 남은 기준: 실제 무음 삭제의 50:50 경계·간격 행 제거·다른 자막 불변·Undo, 무음 추가의 프레임/Undo를 현재 후보에서 확인한다. 성능 재측정은 BGT929P256과 공유한다. 이전 정합성 통과를 현재 화면 손 확인으로 올리지 않는다.

## KBD928V248 · 키보드 올라오는 동작·소프트 키보드 실제 편집 검증

- 실제 한국어 키 탭/Undo3회 원문 복원과 스크럽 중 keyboard498pt/editing1 확인.
- 263 실제0085에서 편집 진입/닫기10회와 왕복 스크럽10회 keyboard/editing 유지 PASS. 남은 기준: 실제 한글 조합·병합 뒤 캐럿/재생·대표님 손 판정. 작은 diagnostic isHittable r2 실패는 제품 크래시가 아니다.

## PLB928R249 · 재생 중 클립 경계·자막 경계 멈칫 근본 원인 수정

- 남은 기준: 같은 원본/인식 자막으로 재생 중 클립·자막 경계의 멈칫, 화면과 재생 시계 동기, 편집 중 키보드/캐럿을 확인한다. 패널 leaf·중앙 재생 버스·안정 식별값·편집 선택 갱신의 구현은 완료된 변경이며 재구현하지 않는다. 예전 시작 26ms 표본과 현재 경계 재생을 구분한다.

## RVD928V250 · 앨범 20분 실제 영상으로 자막 인식·전체 편집·240 Hz 예산 검증

- 사용자 지정 NAS 폴더에서 원본 후보 `AUDI_A6.mov`(20:50.315, 60000/1001fps, 74,944프레임)와 기준 `아우디 취합_한글.srt`(420개)를 확인했다. 로컬 보존·실제 자막 정렬·대표님 선택 Photos 프로젝트 및 실기기 완주는 별도다. 근거 `ios/Reports/ALL015R481/nas-audi-input-inventory.json`.
- 남은 기준: 전체20분 인식/필터/저장/재열기·편집·취소/재적용/재생·크래시/메모리·손/청취. 앞3분·합성1250초로 닫지 않는다.

## CLP928R251 · 클립 이동 모드: 썸네일 아래 자막 영역 드래그로 클립 이동

- 남은 기준: 클립 이동 모드에서 썸네일 아래 자막 영역 드래그의 선택·이동·놓기·취소·Undo/문서 보존을 손 확인한다. 구현/관련 시뮬레이터 증거는 보존하며 실기기 OPEN만 남긴다.

## CLP929R254 · 클립 편집 모드 이동 확정 후 자막 쪼개짐(493→609)·실행 취소 불가

- 수용 기준: 같은 원본에서 잘린 연속 클립 + 경계를 넘는 자막 + 무음 행 픽스처에서 클립 이동 확정 시 자막 수 불변·텍스트 중복 없음, 실행 취소로 클립·자막 원상 복구, 다시 실행으로 재적용. 관련 테스트 통과. 실기기 확인은 별도 OPEN.

## KBD928R252 · 편집 중 트랙패드 스크럽 시 소프트 키보드가 간헐적으로 내려갔다 올라옴

- 수용 기준: 재마운트 순서를 재현한 단위 테스트 통과(수정 전 실패 조건), 관련 키보드 테스트 통과, 실기기 편집 중 스크럽 반복 시 키보드 유지(대표님 손 확인 OPEN).

## LLC929F253 · 잘라낸 클립 내보내기에 무손실 컷(LosslessCut 방식) 적용

- 남은 기준: 원본 4K HEVC 10비트 AUDI_A6와 B-frame 입력으로 스마트 컷 프레임 경계·복사 구간 바이트·길이/A/V·소요 시간을 확인한다. 사진/QuickTime/Final Cut 재생과 소프트 자막 트랙 켜기/끄기도 각각 확인한다. `SCT013S431`의 시뮬레이터 B-frame 44.1/48kHz 6컷 샘플 전수 일치, 중간 무음 클립 보존 및 AAC 30초 3컷의 독립 FFmpeg 대비 0샘플 차이는 통과했지만 실기기 입력을 대신하지 않는다.

## BGT929P256 · 남은 240 Hz 예산 초과분 축소 (무음 삭제·자막 병합·컷 편집 진입)

- 남은 기준: r9 소스의 분할·무음 삭제를 현재 후보/Release에서 재측정하고 교대 배경·겹침/경고색을 손 확인한다. r8의 80~160ms 목록 재설치를 줄인 행별 재사용 구현 및 임시 TRACE 제거는 완료됐다. 최신 구조 편집의 240Hz 동기 입력과 120Hz 다음 화면까지 비용을 분리 기록한다.

## ALL928P246 · 앱 전체 동작(모든 메뉴) 점검·최적화

- 남은 기준: 도움말 슬라이드 디코드·Whisper 프리웜 본문·페이월/번역/오디오 향상 시트·AI 설정 하위 패널의 미측정 열기를 확인한다. 이전 SRT/도움말/설정 용량 최적화는 완료 변경이다. 현재 후보로 메인 스레드/표시/메모리 영향을 판정한다.

## EDX929B255 · 실제 영상 편집에서 찾은 편집 UX 버그 묶음 (RVD928V250 #6·#7·#8·#9)

- 남은 기준: 실제 한글 조합 중 Undo, 자막 합치기 뒤 키보드/캐럿, 시간 팝업의 포맷/입력, 읽기 전용 삭제 X의 비활성 표시를 손 확인한다. 항목별 구현·시뮬레이터 검증/배포는 완료됐으며 이 목록은 손 확인 OPEN이다. RVD928V250의 전체 편집 검증과 공유한다.

## QUE001B271 · 큐 처리 중 완료 영상 열기·편집

- 검증 기준: 직렬 빌드, 완료 카드 편집·저장·다른 카드 열기 중 남은 큐 순차 진행/원본과 체크포인트 보존, 일시 정지·재개, 앱 전환/만료/복구. 런타임·실기기는 실제 입증한 항목만 완료 처리한다.

## QUE001U272 · 큐 버튼 공통 스타일/높이/간격

- 실제265 설치/전체 SHA와 두 테마·앱 글꼴+5 가로/세로 actions44pt 동일 높이/중심행을 확인했다. 좁은 폭은 가로 스크롤이다. 남은 기준: OS Dynamic Type·모든 테마/컨트롤 배율·손/가독성/추가 잘림 조합.

## QUE001F273 · 오즈모 자동 언어·실제 출력의 남은 검증

- 남은 해결: 제공받은 원본으로 자동 감지 입력 구간·언어/확률·출력 자막을 대조하고, 보존한 체크포인트·실패 항목만 재현해 누락 파일/취소/권한 원인을 구분한다. 실제 20개 결과와 SRT/MOV 길이·FPS·투명도·외부 저장/원본 보존, 실제 인식 중 완료 카드 편집·재열기, 백그라운드 만료/종료 복구·메모리/발열을 해당 환경이 확보되면 측정한다.
- 검증 기준: 원본 0085의 실제 감지/자막 비교, 마지막 두 실패의 구체 경로/원인, 항목별 완료/실패/미실행 구분과 출력 해시 readback. 기존 18개 성공과 다른 OPEN·.kiro를 보존한다.

## NSF922V001 / VAD921D001 · 원본 Photos 필터

- 전체20분 On만으로 미실행→VAD/모두 시작→완료→Off/재적용→저장/재열기/재생, Photos/Files12개 화면·취소·프로젝트 전환·peak메모리/크래시. LRF0078은 Photos 원본 통과가 아니다.

## NSF922L002 · 같은 음량 청취

- WebRTC/Clear Voice/결합의 말끝 손실·먹먹함·금속성 잡음을 대표님이 판정한다. 기존 비교 음원·수치를 청취 PASS로 올리지 않는다.

## VAD922P240 / TMP908P001 · 실제 파형/복구

- 편집 중 재생·retained waveform/playhead 동기·Mac 복구본 재열기. 240Hz 입력/120Hz 화면은 OPT927P240과 공유한다.

## BGR920A001 / AVS920D001 · 장시간 출력

- 실제 번인/WebM/AV1 백그라운드 복구·44.1kHz A/V 동기·만료/메모리/발열. 큐 foreground 복귀로 닫지 않는다.

## HLP908G003 / PAD927A007 · 도움말 재개·TestFlight 기기 게이트

- 도움말 실제 화면/언어/테마/접근성·기기 재생은 HLP005F323의 미완료 기준으로 재개한다. 268 업로드/VALID/Internal 그룹·테스터 화면 readback은 PASS다. TestFlight 클라이언트의268 설치/출처/버전/실행만 별도 OPEN이며 개발자 설치를 그 증거로 사용하지 않는다.

## UIX003Z294 · 설정·회전 후 타임라인 줌 전환 관측

- 현재 검증: 실제265 전체 SHA를 런 시작/끝에서 확인했고8s→설정 열기/닫기/저장→회전, 앱 글꼴+5/두 테마, 컨트롤 상하·Special 좌우의 모든 기록에서50%/편집 가능을 유지했다. 이전 미귀속 런의 Fit0% 발생 조작/원인은 OPEN이며 현재 제품 실패로 보지 않는다. 실제 오류가 입증되면 타임라인 소유자만 최소 수정한다. 큐 기록·원본·문서를 보존한다.

## CUT013P432 · 컷 정밀도 7단계·VAD 검사 범위·성능 벤치마크

- 요청/원인: 현재 화면의 8단계(-10,-5,-1,0,+1,+5,+6,+10)는 음수·0·양수의 VAD 검사 범위가 요구한 속도/정확도 계층과 다르고 공장 기본값이 -5다. 특히 +1~+5가 발화 내부를 건너뛴다. 이전 iPad 탐색 벤치에서는 단계별 공통 특징 준비 시간이 지배적이므로 시간 순서가 실제로 보장되는지도 검증해야 한다.
- 해결/허용 경로: `ClipAnalysisSettingsStore.swift`에서 화면 7단계(-3…3)를 기존 봉인 엔진 대표 raw(-10,-5,-1,0,+5,+6,+10)에 연결하고 옛 프로젝트 raw 저장값은 그대로 보존한다. `VideoCutAnalysisInspectionPolicy.swift`에서 음수는 단계별 VAD 경계 여백, 0은 VAD 시작·중간·끝 경계 여백, 양수는 전 프레임 검사를 적용한다. `WaveformVADRunPopupView.swift`는 표시 단계만 사용하며 기본값은 `FactoryDefaults.json`의 0으로 바꾼다. `ContentViewModel+ManualMediaAnalysis.swift`의 진단과 `Language/screens/help.json`·`video_analysis.json` 및 생성 리소스를 실제 의미에 맞게 수정한다. `VideoCutAnalysisInspectionPolicyTests.swift`, `VideoCutAnalysisWindowedRunnerTests.swift`, `ClipAnalysisSettingsStoreTests.swift`, `FactoryDefaultsTests.swift`와 필요 시 해당 UI 검사를 수행한다. 봉인 엔진, 원본 FPS/프레임, 프로젝트 저장 형식, 다른 더티 변경은 보존한다.
- 검증 기준: 7단계 왕복·기본 0·옛 raw 저장값 무손실, 각 단계의 검사 범위 포함관계, VAD 미완료 시 전 구간, 6초 발화 가운데 경계, 분할 창 원본 프레임·컷·취소를 확인한다. 동일 통제 영상으로 7단계 첫 컷/전체 시간·검사/디코드 프레임·정답/오탐을 기록하고 속도·정확도 단조성이 깨지면 명시한다. 시뮬레이터 수치를 실제 iPad 성능으로 단정하지 않는다. 근거는 `test.md`와 `ios/Reports/CUT013P432/`에 남긴다.
- 남은 gate: 실제 29:56 영상의 정상 앱 첫 화면 컷/전체 완료, 단계별 사람 정답·오탐, 실제 VAD와 자막 스냅/저장·재열기, peak 메모리·발열·취소 및 동일 iPad A/B. VAD가 없거나 발화가 짧은 영상에서는 음수의 시간 이득이 없을 수 있고, 정확도·시간의 엄격한 7단계 순서는 보장하지 않는다. `RCV013A447`에서 비초기화 분석의 시작 스냅샷을 복원한 뒤 확정 컷을 다시 적용해 기존 수동·무음 컷과 삭제/재배열 원본 구간을 보존하는 경로를 구현했다. iPad 27/27·iPhone 6/6 집중 검사는 통과했으나 사용자 긴 영상의 물리 관측은 남긴다. 근거: `ios/Reports/RCV013A447/result.md`. 이번 소스는 새 버전·실기기 설치·main 커밋/푸시를 하지 않는다.

## VAD013D433 · 표시 설정에서 VAD 구간 켜기·끄기

- 요청/원인: VAD 분석 결과가 파형에 항상 그려져 표시만 독립적으로 끌 수 없고, 결과가 없는 프로젝트에서 표시를 켜도 기존의 명시적 VAD 실행과 이어지지 않는다.
- 해결/허용 경로: `EditorInterfaceSettings.swift`와 `FactoryDefaults.json`에 분석 설정과 분리된 표시 상태를 두고, `EditorSettingsPopupView+Release.swift`의 자막 미리보기 위젯 바로 위에 토글을 배치한다. `WaveformPanelView.swift`는 그 상태로 VAD 음성 구간 밴드만 숨기고 원본 결과·스냅 데이터는 보존한다. 실제 GPU 파형이 표시값 변경에 맞춰 음성 버퍼를 갱신하도록 `TimelineWaveformGPUScene.swift`의 기존 구성 갱신 조건도 수정한다. `ContentViewModel+Settings.swift`, 기존 VAD 시작 연결부, 미디어/프로젝트 열기 연결부는 표시 ON이며 저장된 결과가 없을 때만 현재 VAD 민감도·노이즈 설정으로 한 번 분석한다. `Language/screens/settings.json` 및 생성 리소스, 해당 설정·정책 검사를 수정한다. 새 설정 상태의 소유권은 `FEATURE_BOUNDARIES.md`에 기록한다. 나머지 더티 변경은 보존한다.
- 검증 기준: 토글 순서·국/영 문구, 결과 재사용/빈 결과 재실행 방지/중복 요청 방지, ON 후 결과 없는 영상의 VAD 실행과 파형 표시, OFF에서 시각 밴드만 숨김, 설정·프로젝트 저장/재열기 및 자막·컷 스냅 불변을 확인한다. 기존 프로젝트의 자동 분석을 피하도록 기본 표시는 끔으로 두었다. 실제 iPad 화면·장시간 발열은 별도 gate로 둔다.
- 남은 gate: 사용자 프로젝트의 실제 저장·재실행·재열기, iPad에서 ON/OFF 표시와 기존 자막·컷 스냅의 동작, 장시간 분석의 취소·발열·배터리. 이 확인 전에는 실기기 완료로 닫지 않는다. 이번 범위에서 설치·새 버전·main 커밋/푸시는 하지 않는다.

## QUE013P434 · 자막 작업 대기열 박스 좌우 여백 대칭

- 요청/원인: 대기열 박스의 내용 패딩은 좌우가 같지만 배치 계산은 박스를 선택된 빈 영역의 왼쪽 또는 오른쪽 끝에 붙인다. 그래서 실제 박스의 왼쪽 바깥 여백이 0이 되는 화면이 있다.
- 해결/허용 경로: `ios/Packages/TaptionCoreEngine/Sources/TaptionCoreEngine/Presentation/BatchCaptionQueuePanelLayout.swift`에서 선택 영역 내부의 좌우 여백을 동일하게 확보하고 박스를 가운데 배치한다. 정확한 기하 검사는 `ios/TaptionTests/Core/BatchCaptionQueuePanelLayoutTests.swift`와 `ios/Packages/TaptionCoreEngine/Tests/TaptionCoreEngineTests/TaptionCoreEnginePublicAPIContractTests.swift`에 반영한다. 시뮬레이터의 무관한 시스템 번역 팝업이 화면 검증을 막아 `ios/TaptionUITests/BatchCaptionQueueUITests.swift`의 해당 화면 검사에서만 팝업을 닫는다. 다른 대기열 동작·진행 중 변경은 보존한다.
- 검증 기준: 세로/가로·접힘/펼침·좌우 컨트롤 배치에서 박스 양옆 여백이 같고 최소 여백이 확보되며, 재생 위젯·컨트롤 열과 겹치지 않는다. 좁은 영역에서는 최소 터치 폭을 지키고 안전하게 축소한다. 집중 검사와 시뮬레이터 배치 확인 근거를 `test.md`와 `ios/Reports/QUE013P434/`에 남긴다.
- 남은 gate: 사용자 iPad 정상 앱의 물리 화면·터치. 이번 수정은 설치·릴리스 버전·main 커밋/푸시 범위에 넣지 않았다.

## RCV015D491 · iPhone 검증 파일 복사 중 앱 데이터 소실 복구

- 원인/현상: 335 혼합 큐 검증 자료 복사에서 디렉터리 경로를 파일 대상으로 잘못 사용한 뒤 `devicectl copy to --remove-existing-content true`를 실행했다. 직후 같은 앱 컨테이너의 기존 Documents/project, Avatars, Library 지원 데이터와 설정이 없어졌음을 읽기 전용 재확인했다. 특정 옵션의 삭제 범위는 아직 재현하지 않았으며 사용자 기기에서 재현하지 않는다.
- 해결/허용 경로: 새 설치·출력·기기 쓰기를 중단하고 `ios/Reports/ALL015R481/mixed335-output/`에 현상과 복구 기록을 보존한다. 검증 전 보관한 원본 프로젝트 13개/127개 파일 및 설정을 원래 경로에 비삭제 복사로 복원하고 모든 파일을 다시 읽어 SHA-256을 대조한다. 원래 아바타 및 지원 데이터는 별도 보관·동기화 자료와 소유자 코드를 확인하고 미복구 범위를 숨기지 않는다.
- 검증 기준: 127개/792286바이트 원본의 경로·해시 완전 일치, 설정 readback, 앱에서 프로젝트 목록·열기, 영향을 받은 나머지 데이터의 복구 상태를 각각 판정한다. 해결 전 배포를 재개하지 않는다.
- 현재: 원본127파일/설정 plist의 기기 readback 해시와 IMG_1348 실제 재열기 확인 완료. iCloud 백업 상세는 저장된 기기0개/0B로 복구원을 찾지 못했다. 사용자가 ChatGPT.app 전체 디스크 접근을 켠 뒤 기본 Mac 백업 경로 접근에 성공했으나 전체 직접 항목0개였다. 사용자는 iPhone에 직접 추가한 아바타·폰트·테마·학습 자료가 없었다고 확인했다. 기본 템플릿3개·아바타 참조8개, 총11파일18898910바이트의 재생성 및 기본 참조 SHA 일치도 확인했다. 과거 지원 폴더의 역사적 바이트 복원 완료로 확대하지 않는다. 대표님은 iPhone을 직접 조작하지 않았다고 확인했다. 미확인 입력 세션은 통제된 검증에서 제외하고 PRJ015R493 최근 경로 복구를 확인한다. 수동 추가가 없었다는 답변으로 과거 자동 자막 교정 학습 기록의 존재·복원을 단정하지 않는다.

- RCV015D491 승인 갱신(2026-10-15): 대표님이 현재 복구 상태 수용 및 iPad 검증·다음 후보 배포 계속 질문에 “ㄱㄱ”로 명시 승인했다. 설치·배포 보류를 해제한다. 과거 자동 학습/지원 데이터의 역사적 복원 불명확성은 알려진 제한으로 유지하며, 새 작업 전 iPad 자료 보존 검사를 수행한다.
