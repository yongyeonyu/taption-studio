# Taption 00.03.47 (353)

- Release app version: `00.03.47`
- Document version: `00.03.47-ios`
- App build number: `353`
- Request: 대표님 지시 "테스트플라이트 연결해서 빌드업해" (2026-10-24). 352 는 이미 업로드되어 있어 Apple 이 같은 빌드 번호를 409 로 거부했고, 352 이후 앱 소스가 바뀌었으므로(아래 Changes) 새 후보를 컷한다.
- Candidate source: 커밋된 `main` HEAD(버전 컷 커밋). 이후 소스 변경은 다음 컷에서만 새 라벨을 얻는다.

## Changes

- 352 대비 — TestFlight 파이프라인: `ios/Scripts/build_testflight.sh` 한 명령으로 pre-flight → archive → export → upload → verify → 증적. `testflight_preflight.sh` 가 자격 증명과 후보를 아카이브 **전에** 9개 게이트로 검사하고 실패마다 고유 exit code(10–19)를 낸다. `altool` 은 401 에도 exit 0 을 돌려주므로 판정은 종료 상태가 아니라 로그 내용으로 한다. `verify_testflight_upload.sh` 는 `BUILD-STATUS`·`IMPORT-STATUS` 둘 다 VALID 일 때만 성공으로 본다. 증적은 `ios/Reports/TestFlight/<ver>-<build>.json`.
- 352 대비 — 자격 증명 단일 출처: `ios/Config/AppStoreConnect.json`(Issuer ID·Key ID·bundle ID·team ID, 비밀 아님)과 `appstoreconnect_config.py`. 커밋된 Issuer ID 가 이 기계의 `~/.appstoreconnect/issuer-id.txt` 와 다르면 `issuer_drift` 로 실패한다. Issuer ID 는 불투명한 값이라 한 글자 다른 값도 정상 UUID 로 파싱되고 401 만 돌아온다.
- 352 대비 — 간격 토큰(Q13 = A): 스케일이 4/8/12/16 에서 멈춰 있어 2/6/10/14/18/24 가 ~84개 호출부에 직접 적혀 있었다. 2 pt 램프 전체를 역할 이름으로 채웠다(`hairline`→`micro`→`tight`→`compact`→`snug`→`standard`→`relaxed`→`contentPadding`→`roomy`→`large`). 3·5·9 는 램프에서 1 pt 벗어난 문서화된 예외라 토큰을 주지 않았다. 39개 파일 리터럴 치환, 동작 변화 없음.
- 352 대비 — 프레임 예산(Q3 = A): "240 Hz" 를 초당 프레임 주장이 아니라 **프레임당 시간 예산**으로 재정의. `budgetMilliseconds()` = 4.167 ms(동기 작업), `visiblePresentationMilliseconds` = 8.333 ms(120 Hz 실기기에서 지각 가능한 상한). 기기 게이트는 값을 유지하되 이름을 하드웨어 컨텍스트로 바꿨다 — 어떤 기기 실행도 240 Hz 도달을 주장할 수 없다.
- 352 대비 — 크롬 팔레트(Q5 = A): `EditorChromePalette: Equatable`. 색 접근자가 실제로 읽는 4개 입력만 비교하고(36개 테마·약 4,700개 hex 는 비교하지 않음) 값 비교로 행 재평가를 건너뛴다.
- 352 대비 — 대기열 행(QUEL-001): `Array(items.enumerated())` 가 body 평가마다 튜플 배열을 새로 만들던 것을 직접 순회로 바꾸고, 행을 값 비교 가능한 `BatchCaptionQueueRow` 로 분리.
- 352 대비 — 코덱 라우트(Q2 = A): H.264 → HEVC 하드웨어 경로 등록. H.264 프로젝트가 더 이상 `codec_route_support = unsupported` 로 보고되지 않는다(H.264 디코드는 플랫폼 보장).
- 352 대비 — 영상 정보 레일(Q1 = B, Q14 = A): 레일이 `maxWidth: .infinity` 인데 텍스트가 우측에 붙어 히트 테스트가 글리프에만 걸렸다. 524 pt 레일 가운데 탭이 죽어 있던 원인이며, 버튼 라벨 **안쪽** `contentShape` 로 해결. 정보 레일은 44 pt 터치 타깃, 닫기/스피커 레일은 시각 정렬 계약대로 28 pt 크롬 높이 유지. `tapRightEdge` 우회는 제거.
- 352 대비 — 실기기 하네스(Q10/Q12 = A): 스테이징을 러너 라이브러리가 소유하고 readback 으로 검증(exit 7). 대기열 seam 은 `Taption Tests` 호스트에만 컴파일되고, 러너가 `UI_TEST_HOST_BUNDLE_ID` 를 내보내 seam 이 없는 앱을 조용히 구동하는 일을 막는다. 스테이징 픽스처 기반 실기기 대기열 테스트 신설.
- 352 대비 — 테스트 플랜: 두 스킴이 `Config/TestPlans/` 의 커밋된 플랜을 참조하고 `testRepetitionMode: none`, `maximumTestRepetitions: 1` 을 명시한다.
- 352 대비 — pre-commit 훅(Q15 = A): 테스트 파일 삭제 차단 매처를 `scripts/hooks/lib/is_test_path.sh` 단일 정의로 두고 훅과 커버리지 감사가 함께 source 한다. 이전 매처는 `*Tests+Extension.swift`(34개)와 `TaptionTests/`·`TaptionUITests/` 전체를 놓쳐 67개 테스트 파일이 무방비였다. 수정 후 972개 후보 / 964개 보호 / 조용한 구멍 0.

### 352까지의 변경(유지)

- 아이폰 세로 편집기 재구성(IPHN019A1), 리뷰 수정 16건(RVW021A1), 설정 팝업 Save/Apply 저장(45ddd535b), 접근성 힌트(16448a7c4).
- 공개 이름 FINALiER, `.finalier` 원자 프로젝트 패키지 단일 정본(PKG015F504), 자막 작업 대기열(QUE018/SUB018, THM018), 찾기·바꾸기·용어집(CMP015C), 전환 효과 13종(TRN015D), 컷 검출 6단계(CUT015E), 자동 언어 감지(LANG019), 도움말 가이드 공개 빌드 숨김(HLP015G503).

## Evidence status

- 352 배달 확인(2026-10-24): `altool` 업로드가 409 `ENTITY_ERROR.ATTRIBUTE.INVALID.DUPLICATE` / "bundle version must be higher than the previously uploaded version: '352'" 로 거부됐다. 이는 자격 증명이 **유효함**을 Apple 이 확인해 준 것이다(401 이 아니다). 352 는 대표님 확인(2026-10-22)대로 이미 배달된 빌드다.
- 2026-10-24 아카이브(소스 `9dd9a7403`, 추적 변경 0): exit 0, IPA readback `com.taption.studio` 00.03.46 (352). 26분. 이 아카이브는 352 라벨이라 업로드되지 않았다.
- 353 배달(2026-10-24, 소스 `0bcc3c9fa` 추적 변경 0): 아카이브 exit 0(36분) → IPA export exit 0 → IPA readback `com.taption.studio` 00.03.47 (353) → `altool` 업로드 수락. Apple 응답 `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`, `DELIVERY-UUID 91638b18-b96e-44e6-ae3e-cc92c8129259`, `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, `IS-ON-APP-STORE-CONNECT: true`, `APPLE-ID 6797375445`. 증적 `ios/Reports/TestFlight/00.03.47-353.json`.
- 검증기 결함 1건을 같은 날 수정: 업로드 로그에서 "첫 번째 UUID"를 배달 ID 로 읽어 `CDUploads` 부기 ID 를 잡았고, `--build-status` 가 404 를 돌려주어 **배달된 빌드를 미검증으로 보고**했다. 이제 `DELIVERY-UUID` 를 이름으로 읽고 로그 자체의 상태 블록을 먼저 판정한다. `--verify-only` 로 재검증해 증적을 다시 썼다.
- 실기기 설치·readback 없음. ASC 처리 완료·Internal 그룹 노출은 위 `IS-ON-APP-STORE-CONNECT: true` / `INTERNAL_ONLY` 까지만 확인했고, 테스터 화면 노출은 미확인.

## Candidate-specific unproved gates

- 353 실기기: 간격 토큰 치환 39개 파일의 시각 회귀 없음(패딩 2/6/10/14/18/24 치환부), 정보 레일 44 pt 터치와 상단 정렬 유지, 대기열 행 값 비교 후 스크롤·재정렬 동작.
- 353 실기기: H.264 소스 프로젝트의 코덱 라우트 표시가 `unsupported` 에서 하드웨어 경로로 바뀌는지.
- 353 실기기: 대기열 seam(`TAPTION_QUEUE_SEED_STAGED_FILES`)으로 뜬 대기열 행 수·순서가 스테이징과 일치하는지.
- 352 이월: 아이폰 세로 레이아웃 터치 관찰, 설정 팝업 Cancel/Save 부수 효과, 과열 에스컬레이션·Whisper 모델 복원·Consolidate Media 재시도, VoiceOver·Switch Control, 하드웨어 키보드·Pencil, iCloud 플레이스홀더, XCUITest 스모크.
- 352 이월: BUG-005 기준선(`16448a7c4`, 전체 8729건 중 13 실패 — 모두 직렬 레인) 이후 전체 회귀 없음.
- 352 이월: 도움말 가이드 캡처 64단계 미완(공개 빌드 숨김).
