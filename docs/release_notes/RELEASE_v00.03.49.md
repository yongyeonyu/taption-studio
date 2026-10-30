# Taption 00.03.49 (355)

- Release app version: `00.03.49`
- Document version: `00.03.49-ios`
- App build number: `355`
- Request: 대표님 지시 "코드 리뷰 및 수정, 워크트리 클린, 메인 커밋 푸쉬 후 테스트 플라이트 빌드업" (2026-10-30). 354 는 이미 배달되어 있어 Apple 이 같은 빌드 번호를 거부하고, 354 이후 앱 소스가 바뀌었으므로(아래 Changes) 새 후보를 컷한다.
- Candidate source: 커밋된 `main` HEAD(이 버전 컷 커밋). 이후 소스 변경은 다음 컷에서만 새 라벨을 얻는다.

## Changes

- 354 대비 — **도움말을 터치 위젯과 세그먼트 편집으로 재구성(HLPTW1029A)**: 공개 도움말이 두 챕터(터치 위젯 29쪽, 세그먼트 편집 20쪽)를 애니메이션으로 가르친다. 제스처 장면 엔진에 세그먼트 장면을 추가하고(`e9f56e500`), 방법 탭(타임라인·터치 위젯·키보드), 숨긴 클립 복원 페이지, 두 손가락 분할과 손잡이 드래그 비교를 넣었다(`c6f2e72e2`). 단축키·법적 문서·버전 기록은 유지하고 나머지 가이드는 숨기기만 했다. 손가락이 손잡이를 가리지 않게 반투명으로 그린다(`3249717dd`).
- 354 대비 — **코드 리뷰 수정(`edcd287c6`)**: 숨긴 클립이 있을 때 `.finalier` 저장, 그 사이드카 메타데이터, 비정상 종료 복구 백업이 그려진(투영된) 자막을 저장 클립 옆에 써서 숨긴 클립의 자막이 디스크에서 사라지던 문제를 저장 자막으로 고쳤다. 디졸브를 추가·되돌릴 때 그려진 전환 스냅샷을 함께 다시 만든다. 숨긴 구간 안쪽에 저장 경계가 있는 행의 드래그가 구멍 너비만큼 튀던 것을 바로잡았다(조인 오른쪽 드래그의 기대값 65→125, 이유는 테스트 주석). 갭 행 조회의 역전 범위 충돌 가능성을 막았다. Help 요약 썸네일은 화면 밖과 비활성 상태에서 멈춘다.
- 354 대비 — **접근성 식별자**: 초점 도움말 화면의 컨테이너 식별자가 안쪽 버튼 식별자를 덮던 것을 고쳤다(`69fa3aafc`).
- 354 대비 — **시작 시간 기록**: `TaptionApp.init` 단계별 시간을 `app_init_step_timing` 로 남긴다(`3249717dd`). iPad 실측 15~51 ms(BUG-006).
- 354 대비 — **타임라인**: 그려진 자막 행·말소리 표시·내보내기 자막 시간(`9b1db80d9`, `70ea30a5f`, `0dcc3c1bd`), 재생 컴포지션 길이(`ff55e02d5`), 저장된 숫자 읽기 중단(`b054dc60b`), 숨긴 클립 칩의 iPad 확인(`e2ec09154`), 한국어 분할 표기(`54664efe6`), 쉬는 타임라인 페이지의 접근성 프레임(`e542b6384`).
- 354 대비 — **테스트 기반**: 시간에 민감한 테스트 17개를 직렬 레인으로 분리하고 기준선과 함께 정리했다(BUG-005 종료). 실기기 빌드를 막던 구형 프로젝트 형식 참조 테스트를 건너뜀 처리했다(`d6134b978`).

### 353까지의 변경(유지)

- TestFlight 파이프라인 한 명령화, 자격 증명 단일 출처(`ios/Config/AppStoreConnect.json`), 간격 토큰 램프, 프레임 예산 재정의, 크롬 팔레트 값 비교, 대기열 행 분리, 코덱 라우트, 영상 정보 레일 히트 테스트, 실기기 하네스 스테이징 readback, 테스트 플랜 고정, pre-commit 테스트 경로 매처 단일화.
- 아이폰 세로 편집기 재구성(IPHN019A1), 리뷰 수정 16건(RVW021A1), 설정 팝업 Save/Apply 저장(45ddd535b), 접근성 힌트(16448a7c4).
- 공개 이름 FINALiER, `.finalier` 원자 프로젝트 패키지 단일 정본(PKG015F504), 자막 작업 대기열(QUE018/SUB018, THM018), 찾기·바꾸기·용어집(CMP015C), 전환 효과 13종(TRN015D), 컷 검출 6단계(CUT015E), 자동 언어 감지(LANG019), 도움말 가이드 공개 빌드 숨김(HLP015G503).

## Evidence status

- 355 소스 `edcd287c6`(리뷰 수정) 전체 스위트(시뮬레이터 `taption-probe`): 8207 테스트 / 628 스위트, 이슈 26건. 기준선 밖 실패 2건(`cancellationStopsAndJoinsAnInFlightWorker`, `exportKeepsTimelineWhenMiddleClipHasNoAudioTrack`)은 단독 실행에서 통과하여 부하 민감으로 직렬 레인에 편입했고 직렬 레인 17/17 통과. 증적 `ios/Reports/BUG005/full4-20261030.*`, `serial2.*`. 컷 커밋 자체의 전체 재실행은 하지 않았다(컷 커밋은 버전 문자열·문서만 바꾼다).
- 355 실기기(iPad Pro 12.9, UI 자동화 켬): `SettingsLearningPopupGeometryUITests` 통과(설정 패널과 AI 탭 패널 프레임 동일, 저장 버튼이 패널 안). `HelpFocusedPagesUITests` 는 한·영 두 챕터 49쪽을 끝까지 넘겼으나 접근성 감사는 **깨끗하지 않다**(대비·라벨, 고정 글꼴). 내용과 건수는 `ios/Reports/HLPTW1029A/result.md`.
- 355 배달(2026-10-30, 소스 `f516dd6be`, 추적 변경 0, 컷 커밋 `34aee0968` 이후 문서만 변경): 첫 시도는 아카이브 중 디스크 부족(`No space left on device`)으로 중단되어 업로드 전에 끝났다. 이번 세션이 만든 재생성 가능한 빌드 폴더만 지운 뒤 같은 `build_testflight.sh --authorized` 로 재실행 → 아카이브 exit 0 → IPA export exit 0 → readback `com.taption.studio` 00.03.49 (355) → `altool` 업로드 수락. Apple 응답 `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`, `DELIVERY-UUID 2f4435e5-511c-4fa6-9290-eee9f39f5ef7`, `IS-ON-APP-STORE-CONNECT: true`. 증적 `ios/Reports/TestFlight/00.03.49-355.json`. Internal 그룹의 빌드·테스터 노출과 기기 설치·실행은 별도 확인이 필요하다(미확인).
- 355 앱 시작: iPad 실측 `app_init_step_timing` 총 15~51 ms (`ios/Reports/BUG006/result.md`).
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
- 도움말: 355 에서 공개 도움말이 두 챕터로 바뀌어 352 의 "64단계 캡처" 이월은 더 이상 해당 없다. 대신 접근성 감사 지적 정리, 아래가 가려지는 페이지의 손 스크롤 확인, 실제 iPhone 확인이 남는다(FEAT-002H).
