# 검증 기록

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
