# KPD → Dex 핸드오프 (라이브)

> ⚑ **오너 수동 확인 대기** (자동화로 못 잡은 물리 제스처 — XCUITest 호스트 오류로 배선까지만 검증됨):
> 1. **C1-2 자막 전체 삭제**: 실제로 클립 나누기/삭제하다 자막이 날아가면 로그의
>    `nle_subtitle_mutation` 중 **`wiped_all:true`** 인 `reason` 하나만 캡처 → 근본 수정 착수. (자동화: 4→4, wiped_all=0로 미재현)
> 2. **C1-1 디텐트 "딱 멈춤"**: 두 손가락 슬라이스가 50%에서 확실히 걸리는 촉감 확인.
> (해결되면 이 블록에서 제거)

> KPD만 편집. Dex는 읽고, 응답은 `DEX_handoff.md`에 `re: <ID>`로. 규칙: `README.md`.
>
> 종료 항목은 `archive/2026-07.md`로 이동.
> archived: KPD-001/002/003/005/007/009/010/011/012/015/017/019/020/022/023/024.
>
> 2026-07-09 owner cleanup: 오래된 live 항목은 제거하고 최신 KPD-046~052만 유지.

### [KPD-072] 통합 connected-iPad 검증 세션 플랜 (Dex, 한 세션에 전부)
- status: OPEN
- for: Dex/오너
- created: 2026-07-10
- re: -

blind KPD 코드 항목이 소진돼(대부분 기기·UI 게이트 or 완료-미표기), 남은 검증을 **단일 기기 세션**으로 묶는다.
세그먼트 300+ 프로젝트 1개로 순서대로 캡처. 빌드는 **최신 KPD 브랜치 tip(≥`db79c65`, build_tag ≥KPD-071)** 재설치 후.

**A. 최근 KPD 빌드 재검증 (KPD-069/070/071)**
1. **영상 분석 메뉴**: 하단 "영상 분석" → [VAD|컷 분석] 탭 전환 / 적용·시작 분리 / 고급 실탭 / "자동 컷 경계" on-off /
   컷 탭 정밀도 −10~+10로 컷 수 변화 + 프로그레스바 %. (자동화는 배선까지 PASS, **물리 실탭**만 남음)
2. **저장공간 감사**: 로그 `## storage_audit` 정상 출력(폴더별 bytes + 최대파일 15).
3. **컷 스냅(KPD-071)**: 매그넷 스냅 ON에서 스크럽 시, **분할 전에도** 검출 컷 경계에 플레이헤드가 달라붙는지.

**B. 오너 수동 확인 (자동화 미재현 — 물리 제스처)**
4. **C1-2 자막 wipe**: 클립 나누기/삭제하다 자막 전체가 날아가면 로그 `nle_subtitle_mutation` 중 `wiped_all:true` reason 캡처.
5. **C1-1 디텐트**: 두 손가락 슬라이스가 50%에서 "딱" 걸리는지.

**C. 기존 bug-batch B 플랜(ACTION_ITEMS "배치 B") 흡수 실행**
6. #6 저줌 perf paired proof(flag 4종, `analyze_reactive_body_reeval_cost.py`), S1/A4 stale-render, 편집모드 렉 체감,
   #3/#8 키보드 표시/hide, "튕김" 재현 분류(`exit_request_routed` source), #1/#2/#5 시각.
7. #11 모델 lifecycle: Small/Medium/Large install + relaunch **no-redownload** proof(가능 범위).

요청(Dex): 위 A~C를 한 세션 로그+스크린샷으로. 항목별 PASS/FAIL + 로그 파일. 회신 re: KPD-072.
요청(오너): B(4·5)는 대표님 직접 확인 부탁 — 특히 4의 `wiped_all` reason.

### [KPD-071] #4 슬라이스 — 플레이헤드 스크럽이 컷 경계에 스냅
- status: OPEN
- for: Dex/오너
- created: 2026-07-10
- re: -

큐 #4(`manual-vad-cut-boundary...`) "Next implementation #2" 반영. **HEAD `db79c65`, build_tag `KPD-071`.**

- 갭: `snapPlayheadFrameToVAD`가 음성구간/자막/클립경계만 스냅 후보로 썼고 **검출/정확 컷 경계는 누락** →
  컷이 클립으로 분할되기 전엔 스크럽이 안 붙음.
- 수정: `PlayheadSnapCandidateIndex.make(cutCandidates:)` 추가(exact 우선, 기존 타깃 우선순위 유지) +
  캐시 Signature에 컷 후보 지문 추가. 유닛테스트 `playheadSnapCandidateIndexIncludesCutBoundaries`.
- `enableMagnetSnapping` 게이트, 컷 후보는 VAD/컷분석 이후에만 존재 → 기존 동작 무영향.

요청(Dex): 빌드+테스트 통과 + **`db79c65` 재설치/SHA 회신**. 회신 re: KPD-071.
요청(오너): 매그넷 스냅 ON 상태로 스크럽 시 컷 경계(분할 전에도)에 달라붙는지 체감 확인.

### [KPD-070] 백로그: 앱 저장공간 40GB 비대화 — 진단 계측 완료, 정리 로직 후속
- status: BACKLOG (ACTION_ITEMS 승격 요망)
- for: 오너/ACTION_ITEMS 세션
- created: 2026-07-10
- re: -

오너 보고: iPad에서 Taption이 ~40GB 차지 → 용량 부족으로 삭제 후 재설치함(급한 불은 끔).
**이번 반영(HEAD 저장공간 감사)**: 진단 로그에 `## storage_audit` 추가 — 컨테이너 폴더별 bytes +
`whisper_models`/`caches`/`tmp` 서브트리 + 최대 파일 15개. 다음 로그 1회로 범인 확정 가능.

**후속 실행 항목(오너 진행 지시 시):**
1. **[유력] Whisper 모델 HuggingFace 다운로드 캐시 중복** — `Documents/WhisperModels/Menu/.../.cache/huggingface/download/`
   스테이징 blob이 설치 성공 후 정리 안 됨(모델당 ~2배). → 설치 성공 직후 해당 `.cache/download` 스테이징 삭제.
2. **Transcode 임시본** — `tmp/transcoded_<UUID>` 실패/취소 시 잔존 가능. → 앱 시작/종료 시 tmp의 `transcoded_*` 스윕.
3. **오래된 모델/미사용 모델** 정리 UI(설정에 "저장공간 정리" 버튼 + 사용량 표시).
4. autosave 백업이 클립수별 파일명("N-clips")으로 누적(용량 작음) — 상한/프루닝 검토.
   ※ storage_audit 로그 확인 후 실제 범인만 골라 정리(추측 삭제 금지).

### [KPD-069] 영상분석 메뉴 대공사 — VAD/컷 탭 + 정밀도 + 프로그레스 + Apply/Start 분리
- status: OPEN
- for: Dex/오너
- created: 2026-07-10
- re: -

오너 "대공사 착수" 지시 반영. **HEAD `c78ee3c`, build_tag `KPD-069`.**

- 하단 메뉴 **VAD → "영상 분석"** 개명. 팝업을 **탭 구성(VAD / 컷 분석)** 으로 재작성.
- **Apply & Start → 적용 / 시작** 버튼 분리. 고급 메뉴는 VAD 탭에 유지.
- 컷 탭: **정밀도 셀렉터 (−10~+10, 0 기본, UserDefaults 저장)** → 검출 민감도/샘플 간격에 연결
  (`detectedFrames(sensitivityScale:)`, `detectPreciseClipCuts(precisionStep:)`). 높을수록 더 많은/미세한 컷.
- **프로그레스바**: 자동자막처럼 진행률 표시. 검출기 `imageSamples`에 per-sample `onProgress` 콜백을 스레딩 →
  `clipAnalysisProgress`(0~1).
- VAD 탭: **"자동 컷 경계" on/off** — 켜면 VAD 실행 시 컷 경계도 검출해 클립 분할.
- V-3: 컷 분석 재실행 시 기존 분할 초기화 후 재검출(무변화 해소). C1-1 디텐트 하드스톱 + 자막 wipe 계측(KPD-068 포함).

요청(Dex): generic 빌드 + 전체 테스트 통과 + **HEAD `c78ee3c` 재설치 + SHA/build_tag 회신**. 회신 re: KPD-069.
요청(오너): 재설치(**build_tag=KPD-069**) 후 —
1) 하단 "영상 분석" → 탭 전환/적용/시작/고급 동작,
2) 컷 탭 정밀도 ±로 컷 개수 변화 + 프로그레스바,
3) VAD 탭 "자동 컷 경계" on/off,
4) **자막 wipe 재현 시 로그의 `nle_subtitle_mutation`(`wiped_all:true`) reason 확인** (C1-1 근본원인 확정용).

### [KPD-067] V1 착수 — 프레임 정밀 "영상 컷 분석"을 VAD에서 분리
- status: OPEN
- for: Dex/오너
- created: 2026-07-10
- re: -

오너 "v1 착수" 지시 반영. **HEAD `8197cf0`, build_tag `KPD-067`.**

- **근본원인(왜 컷이 "엉망"이었나)**: 기존 컷 검출은 coarse 스캔이 `defaultMaximumSampleCount=48`이라
  180s 영상에서 샘플 간격이 ~3.75s. provisional 프레임이 최대 ~3.75s(수십~수백 프레임) 어긋나는데
  refine는 ±2프레임만 탐색 → 실제 경계에 못 닿아 컷이 부정확.
- **해결**: `VideoCutBoundaryBackgroundDetector.detectPreciseClipCuts` 신설 —
  (1) coarse 간격을 ~0.35s로 촘촘히 → provisional 오차 축소,
  (2) 각 provisional 주변 창을 **프레임 단위**로 재스캔해 최대 전환 프레임으로 스냅(`refinedCutFrame`, 순수/테스트가능).
  1프레임 정밀 경계.
- **VAD와 분리**: `startVideoClipAnalysisDetection()` 는 speech 세션에 의존하지 않는 독립 실행. 완료 시
  refine된 경계에서 타임라인 분할. `clip_analysis_*` 로그.
- **UI**: VAD 팝업 안에 별도 섹션 "영상 컷 분석 (클립 분리)" + "분석 시작" 버튼 추가(음성 VAD 토글과 무관).
  ※ 우선 팝업 내 독립 액션으로 노출. 오너가 "옆에 별도 메뉴 버튼"을 원하면 하단 바(Phone/Pad/Shared) 버튼 추가는 후속.
- 신규 테스트: `VideoCutBoundaryBackgroundDetectorTests` refine 2건.

요청(Dex): generic 빌드 + 전체 테스트 통과 + **HEAD `8197cf0` 재설치 + SHA/build_tag 회신**. 회신 re: KPD-067.
요청(오너): 재설치(**build_tag=KPD-067**) 후 VAD 팝업 → "영상 컷 분석 → 분석 시작" 으로 컷 정밀도 재검증
(로그 `clip_analysis_scan_completed` 의 `refined_frame_count`/`applied_split_count` 확인).

### [KPD-066] 오너 V배치 후속 — G1(디텐트)/C1(자막삭제)/P1(recent이름) 수정 + 재설치 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-10
- re: -

오너 V/G/C/P 배치(로그 `1a33fe00`, 빌드 KPD-064 `3fe7e28`) 결과 반영. **HEAD `f630c72`, build_tag `KPD-066`.**

- **G1**(50% 디텐트 안 걸림): 근본원인 확정 — 디텐트가 그립 **시각 중심**에만 적용되고, 액션 판정
  (`recordTrackpadSliceGestureAction`→`trackpadAction`)은 **원본 센트로이드 이동량**으로 delete를 확정하고 있었음.
  → `detentedActionOffsetY`로 액션 경로도 동일 디텐트 통과. 이제 실제로 split(~50%)에서 멈추고, delete는 밴드 넘어야 확정.
  (`TimelineTrackpadTouchSurface.emitTwoFingerSliceVisualOffset`가 디텐트된 offset을 액션+시각 양쪽에 전달.)
- **C1**(컷경계 삭제 시 자막까지 삭제): 근본원인 — 슬라이스 커밋 루프가 **누적된 모든 액션**을 수행 → 흔들린 드래그가
  clip타깃+subtitle타깃 액션을 동시 누적하면 클립경계 join과 subtitle_row_deleted가 함께 발생. 로그에서
  `nle_clip_boundary_joined` 2ms 뒤 `subtitle_row_deleted index:23` 확인. → 최종 드래그 방향(위=clip/아래=subtitle)
  타깃 하나만 커밋하도록 수정.
- **P1**(recent "001"): `videoState.sourceName`이 편집 후 "N clips"/클립인덱스로 덮여서 발생. 미디어 오픈/프로젝트
  사진 재연결 시 `primaryMediaDisplayName`을 안정적으로 캡처하고 FCPXML recent 저장에 사용.
- 신규 테스트: `SubtitleSegmentSliceGestureTests`에 `detentedActionOffsetHoldsAtSplitThenReleasesToDelete` 추가.

**미해결/후속(오너 재확인 필요):**
- **V1**(VAD와 분리된 "클립 분석" 메뉴 + 1프레임 정밀 컷): 대형 기능. 기존 `VideoCutBoundaryBackgroundDetector`는
  프레임 단위 샘플+오디오 확인을 이미 함. 이를 VAD에서 떼어 **독립 메뉴**로 노출하는 설계 필요 → 별도 KPD로 진행 예정.
- **V2**(팝업 안 뜸), **C1 "클립이 앞으로 이동"**: 재현 로그 필요(현재 로그엔 미포함).

요청(Dex): generic 빌드 + 전체 테스트 통과 + **HEAD `f630c72` 재설치 + SHA/build_tag 회신**. 회신 re: KPD-066.
요청(오너): 재설치(**build_tag=KPD-066 확인**) 후 G1(50% 멈춤)/C1(컷경계 삭제 시 자막 안 지워짐)/P1(recent 영상제목) 재검증.

### [KPD-063] 오너 T배치 후속 — T1/T7/T6/자막저장 구현, HEAD 재설치 + 신규테스트 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-10
- re: -

오너 2차 배치 결과 반영 완료(HEAD `5fcf72d`):
- **T1**(KPD-062): recent FCPXML 라우팅+영상제목.
- **자막 복구 저장**: 복구창 확인 시 FCPXML 저장(재오픈 반복 안 뜸).
- **T7**: 분할 제스처 50% 디텐트(2단) + 클립경계 정확히 위에서 삭제 no-op 가드 제거.
- **T6**: VAD "새로 시작(전체 초기화)" 토글 — 이미 분할된 타임라인이면 전 클립을 1개로 병합 후 재검출.
  `mergingAllVideoClipsToSingle`(순수, 병합불가 시 nil로 안전거부) + `resetNLETimelineToSingleClipForFreshVAD` + 팝업 토글.
- **T4/T5 UI붕괴**: 여전히 미해결 — 오너가 **디버그로그 있는 빌드(ef91a2d 이상)** 로 재현해야 원인 파악 가능. 직전 로그는 구빌드였음.

요청(Dex): generic 빌드 + 신규 테스트(`NLEMulticlipTimelinePlannerTests` merge 2건, `SubtitleSegmentSliceGestureTests` 디텐트,
`AutomationLoggerTests` gzip) 통과 + **HEAD `5fcf72d` 재설치 + SHA 회신**. 회신 re: KPD-063.
요청(오너): 재설치 후 T1/자막저장/T7/T6 재검증 + **T4/T5 연타 UI붕괴 재현(디버그로그 캡처)**.

### [KPD-062] T1 수정: recent FCPXML 프로젝트 로드 실패(AISSProjectReaderError) + 이름 "78-clips" — 라우팅/표시명 수정
- status: OPEN
- for: Dex/오너
- created: 2026-07-10
- re: -

오너 T1~T7 배치(빌드 `d139d86`, ef91a2d 디버그로그 미포함). **T1 근본원인 확정**: `RecentProjectStore.recordProject`가
`sourceKind: .aissProject`를 하드코딩 → FCPXML 저장도 aissProject로 기록 → recent 재오픈 시 aissproj 리더로 로드 →
`project_load_failed`(AISSProjectReaderError) 11회. 또 displayName이 `.fcpxml` 파일명("78-clips")이라 영상제목 안 뜸.
수정: `recordProject`에 `sourceKind`/`displayName` 파라미터 추가, FCPXML save/load 경로가 `.fcpxmlProject` +
영상 sourceName 전달. 이제 recent 재오픈이 `loadFCPXMLProject`로 라우팅 + 영상제목 표시.

**나머지 T결과(빌드 d139d86 기준):**
- T2 자막 오류복구 = 동작(메시지 뜨고 정상). T3 Import FCPXML 활성 = 통과.
- **T4/T5 UI 붕괴 = ef91a2d(디버그로그) 재테스트 필요.** d139d86 로그엔 `coalesced_settle`/grace 필드 없음. 스샷=검은화면
  붕괴(78클립 타임라인+빠른 canvas scrub 중). explicit_keyboard_hide 1회로 줄었으나 잔존. **정밀진단엔 ef91a2d 로그 필수.**
- **T6 VAD 자동분할 미발동**: 오너 = 이미 VAD된 파일이라 즉시 로드됨. 요청=VAD 있으면 "기존 사용 vs 새로 시작" 확인창.
  현재 A7은 새 스캔 confirmedFrames에만 발동 → pre-loaded VAD는 스캔 안 돌아 미발동. **기능 추가 필요(reuse/fresh 프롬프트).**
- **T7 클립경계 핸들 100% 무반응**: 분할/삭제 제스처(2단 50/100) 미구현과 동일 계열 — 설계 대기.

### [KPD-061] ★★ 최우선: 최신 HEAD를 오너 iPad에 즉시 재설치 ★★ + 로그 압축저장 반영
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

**오너가 계속 구빌드로 테스트 중(로그에 최신 수정 미반영). 지금 즉시 최신 branch HEAD를 connected iPad
(`4CEC6BE9-...`, UDID `00008112-000964980E45401E`)에 `Scripts/install_connected_device.sh`로 build+install 하고
설치 커밋 SHA를 회신하세요.** 이 빌드에 A5(영상+자막)·A6(join tolerance)·A7(VAD 자동분할)·키보드 grace·
Import피커 FCPXML·**로그 압축저장**·키보드 진단로그가 전부 포함됩니다. 설치 확인되면 오너가 전체 재테스트 예정.

이번 커밋 포함분:
- **로그 압축저장**: 진단 로그 패키지가 `TaptionLogs-<ts>.txt.gz`(gzip)로 저장됨(`TaptionGzip` + round-trip 테스트).
  업로드/공유 용량 문제 해소. (`gunzip`으로 복원.)
- **키보드 진단로그**(디버깅용): will-hide `explicit_keyboard_hide_queued`에 `has_recent_boundary_jump_preservation`
  필드 추가(grace 활성/만료 판별) + `<<`/`>>` coalesce 발화 `nle_boundary_jump_editing_sync`/`coalesced_settle` 로그.
- Import Project 피커 FCPXML 활성(KPD-060 #6).

요청(Dex): 빌드+설치+SHA 회신 + generic 빌드/`AutomationLoggerTests`(신규 gzip round-trip) 통과. 회신 re: KPD-061.

### [KPD-060] 오너 2차 배치 피드백(로그 `TaptionLogs20260709234811`, 구빌드) — 6항목 처리
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

**주의: 이 로그는 최신 수정 미포함 구빌드**(자동분할 이벤트 0, grace 진단필드 없음). 아래 키보드/자동분할 재검증은
`ed52b52`(이상) 설치 후여야 유효.

1. **[구현] Import Project 피커 FCPXML 활성**: `ContentViewModel.projectFileTypes`가 `.aissproj`만 반환 → FCPXML
   비활성이었음. FCPXML만 반환하도록 수정(오너 "fcpxml만 활성화", FCPXML 전용 결정).
2. **[flag] 분할 제스처 2단(50%/100%)**: 두손가락 아래로 자막/클립 분할 = "50%에서 걸리고, 한 번 더 밀면 100%까지 가며
   삭제" 시나리오로 변경 요청. 제스처 UX 재설계(SubtitleSegmentSliceGesture 임계/스테이지) — 관찰+설계 필요.
3. **[flag] 클립 1개 분할 안됨 → T3 불가**: 단일 클립 수동 분할이 안 돼 2클립을 못 만들어 T3(join) 테스트 불가.
   #2 제스처와 연관. (단 A7 VAD 자동분할은 단일 클립을 다분할하므로 ed52b52에서 VAD 돌리면 T3 가능해질 수 있음 — 확인 필요.)
4. **[flag] 클립 합친 후 undo 안됨**: `joinSelectedNLEClip`은 이미 `registerNLETimelineEdit`(snapshot 정상순서) 호출함
   → 등록이 아니라 undo 복원/스냅샷 아키텍처 문제 의심. 정밀 조사 필요(blind 위험).
5. **[결정반영·구현예정] 키보드 throttle**: 오너 지시 "터치입력 다 기억해 진행 말고, 너무 빠르면 다 무시·마지막만 반응".
   현재 grace(ed52b52) 미검증 상태. grace로도 부족하면 **경계점프 seek 자체를 accumulate+debounce**(연타=중간 무시,
   최종 타겟 1회 seek)로 강화 예정 — 뷰에 seek-to-frame 플러밍 필요. **먼저 ed52b52 grace 재검증 요망.**
6. **[동일] T5 스크럽 키보드 1회 사라짐**: #5와 동일 계열, grace 재검증 후 판단.

요청(오너): **ed52b52 재설치 후** T4/T5 키보드 재검증(grace 효과 확인) + Import 피커 FCPXML 활성 확인. #2/#3/#4는 설계/조사 후.

### [KPD-059] 오너 배치(로그 `6559f259c`) 결과 처리 — 수정 3건 + 게이트 4건, 빌드/재테스트 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

오너 배치 로그(chat 업로드 `9f2f7473-taptionlog.jsonl.gz`) 분석 결과:
- **A1b/A1/A2 키보드 = 해결 확인**: 전 로그 `explicit_keyboard_hide_queued` 0회, 68회 연타 버스트 중 키보드 이상
  없음. KPD-056 grace 유효. (`editor_session_exited`는 전부 `editor_bottom_menu_exit`=의도적 종료.)
- **A5 = 수정 2건**(KPD-057): 영상 재연결(사이드카 Photos-id) + 자막 빨강(overlap 자동복구 on FCPXML load).
- **A6 = 수정**: 클립경계 삭제(join) tolerance 6프레임→`fps*0.75`(≈0.75s)로 확대. 로그
  `no_joinable_cut_boundary_near_playhead`(12회, source=two_finger_clip_boundary_delete)가 근인 — 플레이헤드가
  경계에서 6프레임만 벗어나도 무시됐음. nearest 스냅은 유지하므로 확대만으로 저위험.
- **A8 = 통과.**

- **A7 VAD 자동 클립분할 = 구현**(오너 결정 "자동 분할까지"): manual-VAD 스캔이 컷 경계 확정 시
  `autoSplitNLETimelineAtConfirmedCutBoundaries(confirmedFrames)` 호출 → 확정 프레임마다 검증된 단일-split 경로
  (`splitNLEClip`: 자막 edge 스냅·speech-range 분할·undo·플레이어 재구성 재사용)를 오름차순 적용, 이미 경계인
  프레임은 skip(재스캔 중복분할 없음). 신규 로그 `nle_clip_vad_auto_split_completed`.

**게이트/결정 필요(blind 수정 안 함):**
- **A9 플레이헤드 알약 핸들**: `TimelineViewportCanvas.showsPlayheadMarker`/`layout.isPlayheadVisible` 게이트 체인이
  복잡 + 편집모드 인스턴스화 지점 특정 필요 → 실기기 화면 관찰로 정확 분기 확인 후 수정(blind 위험).
- **A10 저줌 렉**: 로그상 저줌 `geometry` 리빌드 191회 + visible_block 300 = 세그먼트 텍스트 전량 렌더. LOD 최적화
  플래그(`AISS_NLE_TEXT_FOCUS_LOD`/`_LOW_ZOOM_LOD`/`_STATIC_SURFACE_TRANSFORM`/`_SEGMENT_SURFACE_LAYER`) default OFF·
  proof-게이트라 blind default-on 금지. **B1 러너 pass-through(KPD 예정) 후 paired proof → 오너 승인 시 default-on.**
- **로그 압축 저장**: in-app 패키지(`.txt`) gzip은 Swift gzip 컨테이너 구현 필요 → 별도 후속.

요청(Dex): generic 빌드 + HEAD 재설치. 회신 re: KPD-059.
요청(오너): 재설치 후 A5(영상+자막)·A6(클립경계 삭제)·A7(VAD 자동 클립분할) 재검증. A9/A10은 관찰/proof 후.

### [KPD-058] 오너 배치 로그에서 이벤트 슬라이스 추출 요청 (A1b/A1/A2/A6/A10 근본원인용)
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

오너 iPad 배치 테스트 로그(대표님 Mac):
`/Users/u_mo_c/Documents/taption/아이패드 로그/ipad-device-logs-20260709-230548/20260709-230548-owner-ipad-device-log-latest.jsonl`
(빌드 `6559f259c` = KPD-053/055/056 grace 포함). KPD는 이 Mac 경로를 못 읽음 → **Dex가 아래 이벤트를 timestamp 순으로
추출해 `DEX_handoff.md`에 붙여주세요**(각 200줄 이내로 압축):

1. **A1b/A1/A2 키보드**: `event` in [`input_keyboard_responder_lifecycle`, `input_text_navigation_lifecycle`(phase가
   explicit_keyboard_hide_queued / keyboard_navigation_interaction_began|ended / keyboard_retention_activated|deactivated|
   release_completed / fast_vertical_navigation_began), `input_text_focus`(did_begin_editing/focus_acquired/
   did_end_ignored_*), `video_jump_previous_boundary`, `video_jump_next_boundary`, `editor_session_exited`]. 특히
   **`<<`/`>>` 연타 구간과 그 직후 `explicit_keyboard_hide_queued`/`editor_session_exited` 주변 ±3초.**
2. **A6 트림 삭제**: `nle*clip*delete*`, `subtitle*delete*`, `nle_multiclip_timeline_updated`, clip trim/join 관련 이벤트 +
   삭제 실패/무시 로그(`*ignored*`, `*blocked*`).
3. **A10 저줌 렉**: 줌 33~50% 구간의 `subtitle_static_render_surface_rebuilt`, `nle_reactive_body_eval`,
   `timeline_frame_x_cache_rebuild`, LOD 관련 이벤트 빈도/구간.

회신 re: KPD-058. (오너가 chat에 직접 업로드하면 KPD가 병렬 분석하므로, 둘 중 먼저 되는 쪽으로.)

### [KPD-057] A5: FCPXML 재오픈 시 영상 미연결("No video loaded") 수정 — 사이드카 Photos-id로 재연결, 빌드 + 오너 검증
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

오너 배치 검증(빌드 `6559f259c`) A5: **FCPXML 저장 프로젝트 재오픈 시 "No video loaded"/"No waveform loaded"**,
영상 없이 열면 자막 오류, 영상 수동 로드 시 자동 수정(스크린샷 2장). **오너: FCPXML 전용, 하위호환 불필요.**
근본원인: `loadFCPXMLProject`가 소스 재연결을 순수 파일경로 존재(`mediaExists`)로만 판정 → 실제 소스가 Photos
라이브러리 영상(`ph://`)이면 FCPXML `asset src`의 best-effort file URL이 해석 안 돼 미연결. 사이드카
`TaptionEditEnvironment.media`(`photo_library_identifier`/`security_scoped_bookmark_base64`)에 **저장은 되나
load가 안 읽음**. `.aissproj` 경로는 `restorePhotoLibraryVideoForProjectLoad`로 재연결하는데 FCPXML 경로엔 없었음.
수정: `mediaExists=false`면 사이드카 `photoLibraryIdentifier`로 `replaceSelectedPhotoLibraryVideo`(restore guard용
identity 설정) + `restorePhotoLibraryVideoForProjectLoad` 호출(aissproj와 동일). 보안스코프 북마크 경로는 후속.

**A5 후속(오너: "영상은 불러와짐, 근데 자막 전부 오류 빨강"):** 빨강 = 타이밍 겹침(overlap). FCPXML이 자막시간을
rational 프레임으로 왕복하며 1프레임 겹침을 재유입 → 전 행 빨강. `.aissproj` 로드는 line 627에서
`autoRepairImportedSubtitleErrorsIfNeeded(context:"project_load")`로 자동복구하나 `loadFCPXMLProject`엔 없었음(영상
수동로드 시 MediaOpen `video_metadata` 복구가 돌아서 "영상 불러오면 자막 수정됨"이던 것). 수정: `loadFCPXMLProject`가
`autoRepairImportedSubtitleErrorsIfNeeded(context:"fcpxml_load")` 호출 → 재오픈 즉시 겹침 자동복구.

요청(Dex): generic 빌드 통과 + HEAD 재설치. 회신 re: KPD-057.
요청(오너): FCPXML 프로젝트 저장→재오픈 시 **영상+파형 자동 연결** + **자막 빨강오류 없이 정상** 확인.

### [KPD-056] `<<`/`>>` 연타 시 편집 키보드 유실 — 보존 arm + focus-transfer coalesce, 빌드 + 오너 재현 검증 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

오너 실기기 검증: **A1(캔버스 좌우 스크럽) 통과**(로그 `TaptionLogs20260709215619`, 연타 구간 `is_editing=True` 유지).
그러나 **`<<`/`>>`(경계점프) 연타 시 키보드 사라짐** 잔여. 로그 분석 원인 확정:
- 연타(12:55:54~12:56:01, 34회) 자체엔 키보드 유지되나, **연타 후 ~10초간 텍스트뷰가 계속 재획득(become_attempt 반복)**
  하는 focus 백로그 thrash 지속 → 결국 will-hide 하나가 `explicit_keyboard_hide_queued`(12:56:12.144)로 분류돼
  키보드 dismantle + `editor_session_exited`.
- 근인: `handleEditingPlaybackBoundaryJump`가 매 점프마다 `syncEditingBoundaryJumpEditingTarget`→
  `beginFastVerticalNavigation` 전체 focus 전송을 실행 → 연타가 34개 전송을 쌓음. nav-interaction은 focus-acquire에서
  종료되고 retention(1.35s)은 settle 전에 release → 늦은 will-hide 무방비.

**수정(device-free, 보존+coalesce 둘 다 — 오너 결정):**
- `handleEditingPlaybackBoundaryJump`: 편집 중이면 (1) `beginKeyboardNavigationInteraction`로 nav-interaction+retention
  arm(화살표 네비와 동일, 각 press가 재arm+release 취소 → 버스트 내내 키보드 보존), (2) 실제 editing-target focus
  전송을 `scheduleBoundaryJumpEditingTargetSync`(150ms 디바운스 `@State pendingBoundaryJumpEditingSyncTask`)로 coalesce
  → 버스트가 34전송이 아니라 **최종 1전송**만 settle(post-burst thrash 제거). seek(action())는 press마다 동기 유지.
- `cancelDeferredSubtitleEditTextFocus`/`...ForExplicitKeyboardHide`가 pending boundary task도 취소.
- 회귀 소스검사 테스트 추가(`EditorCanvasPopupKeyboardCleanupSourceTests`).
- 기존 debounce 패턴(`pendingSubtitleEditTextFocusTask`) 동일 방식이라 저위험, 단 **타이밍 민감 → 오너 실기기 재현 필수**.

**보강 2차(로그 `TaptionLogs20260709224606` = KPD-056 1차 설치본 DEX-070):** 1차 수정으로 thrash는 10초→~1초로
줄었으나 키보드는 여전히 사라짐(`explicit_keyboard_hide_queued` 13:45:57.229). 원인 재분석: will-hide 보존 판정
`preservesKeyboardForNavigationHide`가 사실상 focus-acquisition shield에만 의존하는데, 그 shield·retention·recent-touch가
전부 <0.8~1s 수명이라 연타 will-hide(~1s 지연) 전에 만료 → 무방비. **2차 수정: 시간기반 grace** —
`EditorTextInputNavigationController.noteBoundaryJumpKeyboardPreservation()`/`hasRecentBoundaryJumpKeyboardPreservation(maximumAge:1.5)`
추가, 경계점프(press+디바운스 settle) 시 타임스탬프 기록, will-hide 핸들러에서 `preservesKeyboardForNavigationHide ||= 최근점프(1.5s)`
로 직접 보존. 만료성 shield에 의존 않으므로 연타 will-hide 지연을 확실히 커버.

요청(Dex): generic 빌드 + `EditorCanvasPopupKeyboardCleanupSourceTests` 통과 + **HEAD 재설치**. 회신 re: KPD-056.
요청(오너): 최신 빌드로 `<<`/`>>` 연타 재현 → (a) 키보드 유지, (b) 연타 후 렉/thrash 없음, (c) `explicit_keyboard_hide_queued`/
`editor_session_exited` 미발생. **※ 이 검증은 아래 통합 device 테스트 배치에 포함해 한 세션에 함께 수행(오너 요청 "묶어서").**

### [KPD-055] B3 project-open 계측 버그 수정: media_attach_ready가 started보다 먼저 로깅되던 순서역전 — 빌드/재측정 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-067

DEX-067 B3 실패 분류 `failed_event_order_media_attach_ready_before_media_attach_started` + `media_attach_duration_ms=-2`
원인 수정. `ContentViewModel+ProjectImports.markProjectOpenMediaAttachReadyIfNeeded`가 started 로깅 여부와 무관하게
ready를 발화 → 일부 device 경로(이미 attach된 fast media)에서 ready가 started보다 먼저 나와 analyzer가 음수 duration
계산. 수정: ready 발화 전에 `didLogMediaAttachStarted`가 false면 `markProjectOpenMediaAttachStartedIfNeeded`를
back-fill 호출 → 항상 started→ready 순서 보장(별도 관측 없으면 duration≈0). 기존 full-flow 순서 테스트
(`ContentViewModelTests+Import` requiredEvents)와 호환(정상 경로에선 no-op).

요청(Dex): generic 빌드 통과 + **B3 재측정**(`run_project_open_timing_log_gate.sh`) — `media_attach_duration_ms`가
음수 아님 + 분류가 `failed_event_order...` 아님 확인. (tap_to_shell 1521ms/first_paint 1524ms 임계초과는 별건 perf
이슈로 #7 유지 — 이번 수정 범위 아님.) 회신 re: KPD-055.

**B1(#5/#6 perf 4플래그) 러너 갭:** DEX-067대로 `run_beta_device_test.sh`가 `AISS_NLE_TEXT_FOCUS_LOD`/
`_STATIC_SURFACE_TRANSFORM`/`_LOW_ZOOM_LOD`/`_SEGMENT_SURFACE_LAYER`를 device ENV_JSON에 전달 안 함. 앱은 각 플래그
default OFF(`=1`로 활성). KPD가 러너 pass-through 패치 예정(별도 커밋) — 4 env를 ENV_JSON에 추가(미설정 시 앱 default
유지하도록 값 처리 확인 후). 그전까진 B1 보류.

### [KPD-054] 오너 iPad 실기기 검증 착수 — 최신 빌드 설치 + Dex 자동 러너 몫(perf/touch/project-open)
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-066

오너가 iPad 실기기를 확보해 직접 재현/관찰 가능. device-gated 액션아이템 전면 검증 시작.
러너북: `docs/handoff/DEVICE_TEST_RUNBOOK_20260709.md` (오너 수동 A1~A10 / Dex 자동 B1~B3 / 게이트 C).

**Dex 요청:**
1. **★ 최우선: 최신 빌드를 오너 iPad에 설치(다운로드/install) ★** — 오너가 지금 실기기로 직접 테스트하려면
   iPad에 최신 코드 빌드가 깔려 있어야 함. 브랜치 HEAD 코드(= 검증한 `0ba22ce`, KPD-053 키보드수정 +
   버그배치 A#1/#2 포함)를 connected iPad(`4CEC6BE9-...`, UDID `00008112-000964980E45401E`)에
   **build+install** 해 주세요. 설치 완료 후 **빌드 버전/커밋 SHA를 회신**해 오너가 최신본으로 테스트함을
   확정. (DEX-066 UITest 실행 시 install까지 갔더라도, 그게 현 HEAD 코드인지 명시 확인 후 아니면 재설치.)
2. **자동 러너 몫(B1~B3)** 실행 후 metrics 회신:
   - B1 #5/#6: `AISS_NLE_REACTIVE_BODY_TRACE=1` flag-off/on 4종 0%줌 드래그 `analyze_reactive_body_reeval_cost.py`.
   - B2 #6: touch-to-photon p95 physical `ui_touch`.
   - B3 #7: `project_open_trace_id` 체인 타이밍(대형+Photos 프로젝트).
3. A1(KPD-053 키보드-스크럽)은 DEX-066에서 UITest가 키보드 fixture로 막혔으니 **오너 수동 재현으로 대체** —
   Dex 자동 재시도 불필요, 오너 fresh-log를 KPD가 판정.
회신 re: KPD-054(설치 상태 + B1~B3 metrics).

### [KPD-053] item#8~10: 편집중 캔버스 스크럽에 키보드 유실("키보드 날라간다") — 원인 확정 + 순수 보존판정 수정, 빌드/실기기 검증 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

오너가 최신본 실기기 로그(`TaptionLogs20260709205938.txt`)로 "편집모드에서 키보드 날라간다" 재현 제공.
로그 분석으로 원인 확정:

**재현 시퀀스(로그 11:33:00~04):**
1. 자막 편집중(`editing_subtitle_id_present=True`, 키보드 up).
2. 편집중 **글로벌 캔버스 스크럽**이 겹침(`input_touch_trackpad_mode single_finger_pending` →
   `timeline_drag_seek_performed` 연속 + `timeline_navigation_scrubbed`).
3. SwiftUI가 스크럽/키보드-지오메트리 리빌드로 인라인 텍스트뷰를 **일시 dismantle**
   (`text_view_dismantled_preserved`, `did_end_ignored_dismantled`) → 이 짧은 갭 동안
   `activeTextView`가 nil이라 `hasAnyActiveTextInputRegistration`·`hasFocusedTextInputRegistration`가 모두 false.
   단 이때 **keyboard retention이 first responder를 붙잡고 있음**(`keyboard_retention_first_responder_claimed`,
   `isKeyboardRetentionActive=true`).
4. `global_canvas_scrub_finished` 정리(`releaseStaleTextEditingStateForNonTextInteractionIfNeeded`)가
   보존판정식 `hasActiveTextEditingRegistrationForKeyboardPreservation`을 평가하는데, 이 식이
   **retention-active를 항으로 포함하지 않아** 위 갭을 "라이브 텍스트입력 없음(스테일)"으로 오판 →
   `releaseTransientStateForNormalTimelineNavigation`이 retention까지 전부 해제
   (`deactivateKeyboardRetentionImmediately` → `keyboard_retention_deactivated`) →
   retention 필드 resignFirstResponder → **키보드 유실**. 이후 재획득 thrash 뒤
   `editing_subtitle_id_present=False, active_subtitle_id_present=False`로 편집 완전 소실.

**수정(device-free, 순수 판정식 1항 추가):**
- `EditorCanvasView+NormalTimelineNavigation.swift`의 `hasActiveTextEditingRegistrationForKeyboardPreservation`에
  `|| textInputNavigationController.isKeyboardRetentionActive` 추가. retention이 dismantle 갭을 메우는 동안
  편집을 라이브로 보고 스테일 해제를 막음. retention은 실제 편집종료 시 해제되므로 정상 종료 경로엔 영향 없음.
  변경은 가법적(현재 tear-down을 막기만 함, 새 tear-down 유발 불가) → 회귀 위험 낮음.
- 회귀 테스트: `EditorCanvasPopupKeyboardCleanupSourceTests.staleEditingCleanupNormalizesEditingModeOnlyWithoutActiveTextInput`에
  보존판정식이 `isKeyboardRetentionActive`를 포함하는지 소스 검사 추가.

요청(Dex):
1. generic 빌드 + `EditorCanvasPopupKeyboardCleanupSourceTests` 통과.
2. **실기기 재현 검증**: 편집중 캔버스(미니 오버뷰)를 스크럽하며 키보드 유지 확인. 특히 스크럽-종료
   직후 `keyboard_retention_deactivated`가 뜨지 않고 편집세션(`editing_subtitle_id_present`)이 유지되는지
   로그로 확인. (item#8~10 실기기 게이트 — 오너 iPad 접근 필요.)
회신 re: KPD-053.

**오너 결정(2026-07-09): "iPad 접근 오픈 — KPD 직접."** 단 현재 KPD 실행환경은 Linux 컨테이너(Xcode/연결기기 없음)라
`run_beta_device_test.sh`를 직접 못 돌림. 또 키보드-편집-스크럽 전용 device 테스트 플랜이 없음(기존 플랜은 playback/STT/basic).
→ **실현 가능한 KPD-직접 검증 루프**: 오너가 최신 빌드 설치 후 "자막 편집 중 캔버스(미니 오버뷰) 스크럽" 제스처를
동일 재현 → fresh 로그 export → KPD가 로그로 pass/fail 판정. **수용기준(로그 signal):**
(a) 스크럽 중/종료에 `keyboard_retention_deactivated`가 **안 뜸**, (b) `editing_subtitle_id_present`가 스크럽 전후 **True 유지**,
(c) `did_end_ignored_dismantled` 뒤에도 편집세션 복귀(재획득 thrash로 편집 소실 없음). 이번 로그가 (a)~(c) 위반이었음.
빌드/소스검사 테스트는 Dex 레인 유지(회신 re: KPD-053).

### [KPD-052] item#2 후속: 프로젝트 브라우저가 네이티브 FCPXML 프로젝트도 목록/열기 — 빌드/테스트 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

FCPXML이 기본 저장 포맷이지만 프로젝트 브라우저 그리드는 `.aissproj`만 나열 → 저장한 `.fcpxml`은 recents로만
재오픈되고 브라우저에선 안 보이던 갭을 닫음. (PR#7 머지됨 → 이 후속은 origin/main 위 신규 커밋, PR#8 draft.)
- `LocalAISSProjectStore.projectFiles()`가 `.aissproj`+`.fcpxml` 둘 다 나열(`managedProjectExtensions`).
  옆에 쓰인 `.taption.json`/`.srt` companion은 프로젝트로 나열 안 함.
- `deleteProject()`가 `.fcpxml` 처리: 스파인 + companion(`.taption.json`, `.srt`, 단일 `<name>_<시간>.srt`
  자막 백업) 제거. `.aissproj` 경로는 불변.
- `RecentProjectSourceKind.fcpxmlProject` 추가 → `projectBrowserEntries`가 `.fcpxml`을 태깅, `openRecentProject`가
  `loadFCPXMLProject`로 라우팅(관리 디렉토리 파일은 security-scope 아님, stored path resolve).
- 테스트 2: FCPXML을 AISS와 함께 나열(companion 제외), FCPXML+companion 전부 삭제.

요청(Dex): generic 빌드 + `LocalAISSProjectStoreTests`(신규 2건 포함) 통과. 회신 re: KPD-052.

### [KPD-051] item#15: RNNoise 공유캐시 duration/sample drift-bounds 정책(순수) — 빌드/테스트 요청 + device-free 소진
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

마지막 device-free 액션아이템(#15). `RNNoiseSharedCacheDriftPolicy.evaluate`: 캐시된 RNNoise 처리결과를
(1) 현재 소스가 manifest 소스와 drift bounds 내 일치 + (2) 처리 아티팩트가 자기 소스와 bounds 내(10ms 프레임 패딩
꼬리 몇 샘플은 정상, 큰 갭=truncated/corrupt) 일 때만 reuse, 아니면 invalidate. 순수·device-free.
- 테스트 4: 패딩내 reuse, 소스 duration/sample drift invalidate, truncated 아티팩트 invalidate.
- RNNoise DSP/모델 wrapper·사용자 노출은 모델 provenance/license + device perf 게이트(이건 계획 레이어만).

요청(Dex): generic 빌드 + `RNNoiseSharedCacheDriftPolicyTests` 통과. 회신 re: KPD-051.

**★ device-free 액션아이템 전부 소진 ★** #4(정책+배선 KPD-048/049)·#14(KPD-050)·#15(KPD-051) 완료. 나머지 전부
device/account/UI 게이트:
- #5~7 성능: source-done, 실기기 device-proof만(Dex/오너 레인, iPad error 1011로 KPD 차단).
- #8~10 키보드: 실기기 재현 로그 필요.
- #11 recognition: source-done + Medium모델 라이선스 결정(account) + 실기기 프루프.
- #12 txt-import: 완료(ScriptTextImport 배선됨).
- #13 아이폰: target 빌드 + 실기기 레이아웃.
**오너 결정 필요:** 실기기 접근 오픈(→KPD가 device 항목 직접 처리) or Medium모델 라이선스 결정 or 현 상태 수용.

### [KPD-050] item#14: fail-closed 앱언어별 STT2 선택 플래너(순수) — 빌드/테스트 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

액션아이템 계속 진행 — 다음 device-free(#14 STT2 언어별 선택). `STT2_REGIONAL_MODEL_CATALOG.json`을 Codable로 모델링
+ `WhisperRecognitionSTT2SelectionPlanner.plan(appLanguageCode:catalog:)`: 지역 STT2 슬롯은 release_candidate +
download_enabled + selected artifact + 필수 proof키 전부 있을 때만 선택, 아니면 언어별(또는 기본) fallback.
**현재 모든 슬롯 blocked → 전 언어 large_multilingual fallback**(미검증 아티팩트 유출 불가).
- 순수·Codable·device-free. 테스트 5: blocked→fallback, unknown언어 wildcard, 완전검증→regional, proof 1개누락→
  fallback, 실제형태 catalog 디코드→전언어 fail-closed.
- hidden/internal(라이선스·checksum·perf enablement 게이트 뒤). 이건 **선택 계획 레이어만**, 다운로드/노출 surface 아님.

요청(Dex): generic 빌드 + `WhisperRecognitionSTT2SelectionPlannerTests` 통과. 회신 re: KPD-050.

**device-free 액션아이템 현황:** #4(정책 DEX-061 + 배선 KPD-049) 완성, #14(KPD-050) 완성. **남은 device-free = #15
RNNoise 캐시 drift-bounds(모델 provenance 게이트, 저우선)뿐.** 나머지 #5~13 = device/account/UI 게이트(오너/Dex
device 레인). 오너 결정 대기: #15 진행 or 실기기 접근 오픈해 device 항목 처리.

### [KPD-049] item#4: 오디오확정 정책을 verify+manual-VAD 경로에 배선(활성화) — 빌드/테스트 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

KPD-048 순수정책을 검출기 전 체인에 배선 → **진짜 편집컷이 시각 sameSceneVeto 살아남게 활성화**.
- `VideoCutBoundaryVerificationResult.Status`에 `.audioConfirmed` 추가, `confirmedFrames`가 이를 포함(=진짜 컷).
- `verify()`에 defaulted `speechRanges`/`audioConfirmRadiusFrames` 추가. sameSceneVeto 브랜치에서
  `VideoCutBoundaryAudioConfirmationPolicy` 상담 → speech 경계 ~0.15s 내면 스냅해 `.audioConfirmed`, 아니면 기존 veto.
- `detect()`가 speechRanges를 verify로 포워드. `ContentViewModel+Waveform` manual-VAD 스캔이 live
  `waveformSpeechRanges` 캡처해 detect에 전달(미디어오픈 pre-VAD 스캔은 빈 ranges 유지).
- 하위호환(빈 ranges=기존동작). 테스트 2: speech 경계 위 same-scene→audioConfirmed, 멀면 sameSceneVeto 유지.

요청(Dex): generic 빌드 + `VideoCutBoundaryBackgroundDetectorTests`(신규 2) + `VideoCutBoundaryAudioConfirmationPolicyTests`
통과. 회신 re: KPD-049. **오너 실기기**: 토킹헤드 클립 manual-VAD 시 진짜 컷이 audio_confirmed로 살아나는지.
→ **item#4 device-free 코어 완성**(정책+전체배선). 남은 #4 = 룰러 UI(삼각핸들 드래그/롱프레스, device) + 실기기 프루프.

### [KPD-048] item#4: 시각 veto된 컷 경계를 오디오로 확정(순수 정책) — 빌드/테스트 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

오너 "액션아이템 다 구현했냐" 지적 → item#1~3(FCPXML/편집) 완료 후 **다음 우선 device-free 슬라이스 착수(item#4)**.
서베이 결과 최상위: 컷 검증의 `sameSceneVeto`가 시각전용이라 같은배경(토킹헤드) 클립의 진짜 편집컷을 버림
(R6 실기기 로그 build128: 7/7 드롭). 진짜 컷은 오디오 pause(speech 경계)에 정렬됨.
- 신규 `VideoCutBoundaryAudioConfirmationPolicy`(순수): vetoed provisional frame + speech ranges + source fps +
  radius → radius 내 최근접 speech 경계로 스냅해 `audio_confirmed`, 없으면 `rejected`(subtle-change 오탐 유지).
  프레임=source fps(59.94 정확).
- 테스트 5: 경계근처 확정(스냅), 멀면 reject, 다수중 최근접, 59.94fps, 빈 ranges reject.
- **다음 슬라이스(device연동)**: 이 정책을 `VideoCutBoundaryVerificationPolicy.verify`(VideoCutBoundaryBackgroundDetector.swift
  119-198)에 배선 — `sameSceneVeto`(190-193) 비종료화 + `Status`에 `audioConfirmed` 추가, speech ranges 공급.

요청(Dex): generic 빌드 + `VideoCutBoundaryAudioConfirmationPolicyTests` 통과. 회신 re: KPD-048.

**액션아이템 재개 현황(서베이 a92fa99e):** device-free 남은 것 랭킹 = ①#4 오디오확정(진행중) ②#14 STT2 언어별
선택 플래너(hidden/internal, 순수) ③#15 RNNoise 캐시 drift-bounds(순수, 모델 provenance 게이트). 나머지: #5~7 성능=
source-done·device-proof만(Dex레인), #8~10 키보드=device-repro 게이트, #11 recognition=source-done+account/device,
#12 txt-import=완료(ScriptTextImport 배선됨), #13 iPhone=target/device. → device-free 실작업은 #4·#14·#15 뿐.

### [KPD-047] item#2 마무리: FCPXML 저장 시 .srt 1개 타임스탬프 백업 — 빌드/테스트 요청 (오너 기본값 진행)
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

오너 스펙("저장 시 직전 .srt를 `<이름>_<분까지시간>.srt`로 1개 자동 백업")을 오너 부재 40분+ & "계속 실행" 지시 &
"기본값 진행" 옵션 제시 하에 **합리적 기본값으로 구현**(오너 조정 가능):
- `TaptionFCPXMLProjectWriter.write`가 srt 덮어쓰기 전에 기존 `<name>.srt`를 `<name>_<yyyy-MM-dd-HHmm>.srt`(로컬시각,
  분단위)로 복사 백업. 기존 백업(`<name>_*.srt`)은 먼저 제거 → **항상 1개**. 첫 저장은 백업대상 없음. `.fcpxml`은
  백업 안 함(자막파일만). best-effort(백업실패해도 저장은 진행). `now: Date = Date()` 파라미터로 테스트 결정적.
- VM `saveProjectAsFCPXML`는 그대로 write() 호출 → 기본 Date()로 매 저장 백업 자동 활성.
- 테스트 `backsUpPreviousSrtAsSingleTimestampedFile`: A/B/C 3회 저장(3 타임스탬프) → 백업 1개가 직전 내용 유지, 현재
  srt는 최신.

**선택한 기본값(오너 조정용):** 파일명 `yyyy-MM-dd-HHmm`, 시각=백업 생성시점(현재), .srt만, 저장버튼시, 1개 교체.
오너가 다른 형식/규칙 원하면 1곳(`backupTimestamp`/`backupPreviousSRTIfPresent`) 수정.

요청(Dex): generic 빌드 + `TaptionFCPXMLProjectWriterTests`(신규 백업 테스트 포함) 통과. 회신 re: KPD-047.
→ **item#2(FCPXML 기본저장 + .srt 백업) 완성.** 오너 실기기: 저장 반복 시 백업 1개 유지 확인.

### [KPD-046] item#3 VM 배선: 클립 트림이 자막 재계산 반영 — 빌드 요청 + 오너 실기기 검증
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: DEX-058

DEX-058(KPD-045 순수브릿지 검증, 13테스트) 확인 후 VM 배선. **이제 클립 트림/리플이 자막을 실제 재계산.**
- `ContentViewModel.adjustSelectedNLEClip`(ContentViewModel+NLEMulticlip.swift): 트림 후 speech-range remap 옆에서
  `subtitles = NLESubtitleTrimSync.recomputedSubtitles(previousClips, result.clips, previousSubtitles, nleTimelinePrimaryFPS)`.
- **Undo 정합성**: 재계산 전 `previousSubtitles` 캡처 → `registerNLETimelineEdit(before:, beforeSubtitles: previousSubtitles)`
  로 전달(기본값은 이미 재계산된 값을 스냅샷해 자막 변경을 잃음 → 명시 전달로 undo가 원본 자막 복원).

요청(Dex): generic 빌드 통과(VM통합이라 순수 유닛테스트 없음 — 순수 로직은 KPD-045서 검증). 회신 re: KPD-046.
**오너 실기기 검증**: 클립 트림 시 자막이 원본 붙어 이동/경계클립/컷분할 되는지.
→ item#3 코어 완성(순수 로직 검증 + 트림 배선). 후속: split/join/delete 경로도 동일 recompute 통일(현재 trim만),
`SubtitleSegment`에 소스프레임 앵커 필드 추가(현재 previous-clip 경유 변환).
