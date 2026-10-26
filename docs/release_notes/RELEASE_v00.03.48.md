# Taption 00.03.48 (354)

- Release app version: `00.03.48`
- Document version: `00.03.48-ios`
- App build number: `354`
- Request: 대표님 지시 "워크트리 클린 및 메인 커밋 푸쉬, 테스트플라이트 빌드업" (2026-10-27). 353 은 이미 배달되어 있어 Apple 이 같은 빌드 번호를 거부하고, 353 이후 앱 소스가 바뀌었으므로(아래 Changes) 새 후보를 컷한다.
- Candidate source: 커밋된 `main` HEAD(이 버전 컷 커밋). 이후 소스 변경은 다음 컷에서만 새 라벨을 얻는다.

## Changes

- 353 대비 — **클립을 지우지 않고 숨긴다(FEAT-027)**: 엔진 클립 레코드에 `is_deleted` 플래그를 넣고(`148381926`), 삭제된 클립을 "구멍"으로 읽고(`ea9f05b63`), 엔진이 클립을 제거하지 않고 숨길 수 있게 했다(`fd238d57e`). 엔진 경계를 드나들 때 플래그가 유실되던 경로를 막고(`6a0a90b91`), 삭제된 클립이 어디로 가는지 그리기 전에 계산한다(`0906f56ea`).
- 353 대비 — **저장 타임라인 vs 그려진 타임라인 분리**: 좌표를 매 프레임 매핑하는 대신 클립을 그려진 타임라인으로 투영하고(`afce3d7e4`), 자막·음성 범위도 같은 투영을 쓴다(`4a955b231`). 편집은 다시 저장 타임라인으로 재구성하며(`82a6e9c3c`), 아무것도 지우지 않았을 때 그려진 길이가 저장 길이와 같음을 테스트로 고정했다(`16c104615`). 뷰 모델(`87c7579c7`), 엔벨로프·컴포지션·캔버스(`3c7607bb7`), 파형(`e37f03458`)이 모두 그려진 클립을 본다.
- 353 대비 — **숨긴 클립 복원 진입점**: 영상 패널의 ✕ 가 이제 클립을 제거하지 않고 숨기며, 숨김이 일어난 이음매에 칩(`NLETimelineHiddenMarker`)을 그려 탭으로 복원한다(`2ac1ce978`). 칩은 스트립 소유이므로 세로/가로 두 편집 경로가 모두 마커를 넘겨야 하고, 기본값 있는 파라미터라 컴파일러가 잡지 못하는 누락을 소스 가드로 고정했다(가로 경로에서 칩이 사라졌던 실제 버그).
- 353 대비 — **컷 분석 탭 「무음 컷 삭제 시작」 버튼**: 무음 컷 분할 토글 바로 아래에서 지금 즉시 무음 컷을 삭제한다. 누름 자체가 요청이므로 분할 설정이 꺼져 있어도 거부하지 않고 켠 뒤 삭제한다. VAD 결과가 없으면 VAD를 먼저 돌리고 그 요청의 종료를 기다린 뒤 삭제한다(자동자막 통합 런의 VAD 스테이지와 동일한 request-qualified 핸드오프). 적용 결과를 `Bool` 대신 `SilenceCutApplyOutcome`으로 돌려주어 "삭제됨"과 "지울 무음 없음"을 구분한다.
- 353 대비 — **포맷 킷**: `FinalierProjectFormatKit` 로 이름을 바꾸고 `finalier-kit` 에서 소비하며(`bc45cfced`), 01.03.00 → 01.04.00 으로 올렸다(`3eb958d43`). 타임라인 클립 레코드를 로컬 사본 대신 킷에서 가져오고(`51cb7eeca`), 킷이 덮지 못하는 S3 seam 을 고정했다(`0895c65cd`). `DependencyVersions.json` 이 01.28.00 에 멈춰 있던 것을 01.31.00 으로 맞췄다 — 이 정합이 `validate_version.sh` 를 막고 있었다.
- 353 대비 — **스마트 컷**: 소스 트랙의 언어 태그를 스마트 컷 너머로 전달하고(`87788e5de`), 검증기가 "무엇을 거부하는지"까지 증명하도록 바꿨다(`7dd6e0e91`).
- 353 대비 — **내보내기**: 시작조차 못 한 writer 뒤처리를 한 경로로 모으고(`f22ac4ee9`), 프레임 수 계산을 로그 시간으로 바꿨다(`687f05ca4`).
- 353 대비 — **TestFlight 검증기**: 업로드 로그에서 "첫 번째 UUID"를 배달 ID 로 읽던 결함을 고쳐 `DELIVERY-UUID` 를 이름으로 읽고 `--verify-only` 를 추가했다(`8385be061`). 353 노트의 그 수정이 이 후보에 처음 포함된다.
- 353 대비 — 문서: 형제 앱 경계와 의도된 컷 차이(`260babce1`), FEAT-027 의 어느 절반이 실제인지(`bc1ee511a`), 핸드오프 상태표(`50e316182`, `59afc3735`, `f86e177d4`, `7a596854c`), 중첩 샌드박스 빌드 실패를 증거 경계로 기록(`40c3b56f6`).

### 353까지의 변경(유지)

- TestFlight 파이프라인 한 명령화, 자격 증명 단일 출처(`ios/Config/AppStoreConnect.json`), 간격 토큰 램프, 프레임 예산 재정의, 크롬 팔레트 값 비교, 대기열 행 분리, 코덱 라우트, 영상 정보 레일 히트 테스트, 실기기 하네스 스테이징 readback, 테스트 플랜 고정, pre-commit 테스트 경로 매처 단일화.
- 아이폰 세로 편집기 재구성(IPHN019A1), 리뷰 수정 16건(RVW021A1), 설정 팝업 Save/Apply 저장(45ddd535b), 접근성 힌트(16448a7c4).
- 공개 이름 FINALiER, `.finalier` 원자 프로젝트 패키지 단일 정본(PKG015F504), 자막 작업 대기열(QUE018/SUB018, THM018), 찾기·바꾸기·용어집(CMP015C), 전환 효과 13종(TRN015D), 컷 검출 6단계(CUT015E), 자동 언어 감지(LANG019), 도움말 가이드 공개 빌드 숨김(HLP015G503).

## Evidence status

- 353 배달(2026-10-24, 소스 `0bcc3c9fa` 추적 변경 0): 아카이브 exit 0 → IPA export exit 0 → readback `com.taption.studio` 00.03.47 (353) → `altool` 업로드 수락. Apple 응답 `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`, `DELIVERY-UUID 91638b18-b96e-44e6-ae3e-cc92c8129259`, `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, `IS-ON-APP-STORE-CONNECT: true`, `APPLE-ID 6797375445`. 증적 `ios/Reports/TestFlight/00.03.47-353.json`.
- 354 소스 `1c40c59c3` 전체 스위트(시뮬레이터, `BOKKI-verify`): **8056 통과 / 고유 실패 17**. 17건은 전부 기존 실패로, HEAD 격리 실행에서도 실패하는 9건과 부하 민감 8건이다. 이번 후보가 만든 실패는 0건이며, 신규 테스트 5건은 모두 통과했다.
- 354 소스 `1c40c59c3` 아이패드 실기(video_analysis 플랜) 2회: (1) 분할 스위치 꺼짐 → 누름 → 켜짐, `applied(removedFrameCount: 1277)`, `total_frames 11280→10003`, undo 1건. (2) VAD 를 먼저 지운 상태(`idle`) → 누름 → VAD 실행(`loaded 88 ranges`) → `applied(removedFrameCount: 1263)`, `total_frames 11280→10017`, undo 1건. 두 어서션 모두 `status=ok`.
- `validate_version.sh`, `build_localization.py check`, `seed_language_catalog.py --check` 통과. `seed_language_catalog.py --check` 는 353 이후 `NLEClipStripView` 의 "Restore hidden clip" 리터럴이 미등재로 빨간불이었고, 이 후보에서 닫았다.
- 354 배달(2026-10-26, 소스 `2c82af89e` 추적 변경 0): `build_testflight.sh --authorized` 1회 실행 29분 36초. pre-flight 9/9 → 아카이브 exit 0 → IPA export exit 0 → readback `com.taption.studio` 00.03.48 (354) → `altool` 업로드 수락 → `--from-upload-log` 검증 `valid`. Apple 응답 `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`, `DELIVERY-UUID f26920e4-210c-407b-9e07-e03104662668`, `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, `IS-ON-APP-STORE-CONNECT: true`, `APPLE-ID 6797375445`. 증적 `ios/Reports/TestFlight/00.03.48-354.json`.

## Candidate-specific unproved gates

- 354 실기기: 「무음 컷 삭제 시작」 버튼의 **시각** 확인. 실기 테스트 호스트는 편집기 화면을 스냅샷할 수 없다(DEX-177, `betaDeviceTestEditorIsFrontSurface()` 가 `TAPTION_TESTS_APP` 에서 항상 false). 배치는 소스 테스트로만 고정했다.
- 354 실기기: 숨긴 클립 칩의 시각 확인과 가로 편집 모드 경로. 4c 는 가로 경로에서 칩이 보이지 않던 버그를 고쳤으나 화면으로 확인하지 못했다.
- 354 실기기: 클립 숨김/복원 후 재생·내보내기 길이가 그려진 타임라인과 일치하는지(컴포지션 길이·burned export 길이).
- 알려진 기기 플랜 정지: `video_analysis` 플랜이 `video_analysis_progress_plus10` 이후 cut analysis 단계에서 돌아오지 않는다(2/2, 앱은 생존). 이 후보와 무관한 기존 문제이며, 새 어서션은 그 단계 **앞**에 두어 실행되게 했다.
- 353 이월: 간격 토큰 치환부 시각 회귀, 정보 레일 44 pt 터치, 대기열 행 스크롤·재정렬, H.264 코덱 라우트 표시, 대기열 seam 행 수·순서.
- 352 이월: 아이폰 세로 레이아웃 터치 관찰, 설정 팝업 Cancel/Save 부수 효과, 과열 에스컬레이션·Whisper 모델 복원·Consolidate Media 재시도, VoiceOver·Switch Control, 하드웨어 키보드·Pencil, iCloud 플레이스홀더, XCUITest 스모크.
- 352 이월: 도움말 가이드 캡처 64단계 미완(공개 빌드 숨김).
