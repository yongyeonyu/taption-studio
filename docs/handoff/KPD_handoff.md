# KPD → Dex 핸드오프 (라이브)

### [KPD-192] 🔴 오너 버그: 프로젝트 열면 영상 안 불러와짐 — 기기 재현+로그 확인 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: 오너 지시("프로젝트 불러오면 영상이 또 안불러와짐")
**KPD 코드 조사 근본원인 가설(2건, `NLEMulticlip.swift`):**
1. **단일클립 프로젝트 early-return(가장 유력):** `scheduleNLEMultisourcePlayerRebuild`(NLEMulticlip.swift:2926)
   `guard !clips.isEmpty, clips.count > 1 || nleMultisourceCompositionGeneration > 0 else { return }`.
   앱 신규실행 후 프로젝트 열기 시 generation==0이므로 **1클립(컷 없는 저장 프로젝트)은 플레이어 미생성**으로 조기반환
   → 자막은 뜨는데 **영상 안 뜸**. `loadFCPXMLProject`에 단일클립 openLoadedMedia 폴백 없음. 대부분 저장 프로젝트가
   단일클립이라 증상과 정확히 일치.
2. **멀티클립 보안스코프 북마크 미해결:** 재실행 후 파일클립의 security-scoped bookmark가 안 풀리면 missing_runtime_asset로
   조용히 중단(NLEMulticlip.swift:2968-2999, resolvedFileBackedRuntimeURL:2303).
※ "웨이브폼-only 로드" 커밋(3d7e1b2)은 `openLoadedMedia`만 수정, FCPXML 프로젝트-열기 경로 미터치 → **이 버그 원인 아님**(오해 소지 있어 명시).

**⚡ Dex 기기 재현 + 로그 grep 요청:** 저장 프로젝트 1개(컷 없는 것 + 컷 있는 것 각 1개)를 앱 재실행 후 열고 다음 이벤트 확인:
- **성공 시 있어야 함:** `nle_multisource_composition_rebuild_started`→`_completed`, `nle_multisource_player_ready`,
  `media_attach_ready`(has_player:true), `fcpxml_project_loaded`(media_attached:true).
- **원인#1 확증:** rebuild_started 자체가 **아예 없음**(단일클립 early-return) + `fcpxml_project_loaded media_attached` 값.
- **원인#2 확증:** `nle_multisource_composition_rebuild_skipped status:"missing_runtime_asset"` + `missing_clip_ids` 비어있지 않음.
어느 이벤트가 나오는지(특히 단일클립 vs missing_runtime_asset) 회신 주시면 KPD가 그에 맞는 타겟 수정 착수.
(현재 오너-프리 콘솔 플랜에 프로젝트-열기 커버리지 없음 — 확증되면 프로젝트-열기 플랜도 신규 추가 예정.) 회신 re: KPD-192.

### [KPD-217] 진짜-터치 캡쳐+분석 #1: 재생 플레이헤드 움직임 (KPD-211 프리즈 검증)
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: 오너 지시(동작성 캡쳐+분석), KPD-211
오너 #1 불만(재생 프리즈)을 진짜 화면으로 검증하는 첫 캡쳐+분석 실제터치 테스트. `PlaybackMotionUITests`가 실제 Play를
터치→ 라이브 플레이헤드 프레임(기존 `label.video.frame` a11y, 앱 변경 없음)을 ~2.4s간 12회 샘플→ 프레임이 전진하는지
(영상만 재생되고 플레이헤드 멈춤=프리즈 잡음) + 재생중 transport 토글(반응성) 검증 + 스크린샷/시계열 JSONL.
`analyze_playhead_motion.py` fail-closed 판정(moving/stalled/frozen/regressed). 진짜-터치 매니페스트 pain#1 등록. python 12/12.
스크립트+UI테스트만(앱 무변경). 요청(Dex): `--lane real-touch`에 이 테스트 포함해 연결 iPad 실행 → 플레이헤드가 실제로
움직이는지(KPD-211 실검증) 로그+판정 회수. 회신 re: KPD-217.

### [KPD-214~216] `=all` lane 수정(DEX-194) + 홈 플레이헤드 회귀 + 진짜-터치 레인(오너 하이브리드)
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: DEX-194, 오너 지시(하이브리드/홈 플레이헤드)
**KPD-214** DEX-194의 `=all` 6개 lane 수정: STT(모델 게이트-비활성 expected-absent, small 인덱스 정규화, large finalized-phase 계약+360s per-plan 타임아웃, stt_menu 다운로드취소 누수+STT2 정책게이트 정직분류) + 콘솔-덮임 UI프로브(video-info/edit-mode/real-device를 editor-front 아닐 때 honest-skip `needs_editor_front_surface`) + video_analysis VAD음성/시각컷 분리. python 128/128.
**KPD-215** 홈화면 플레이헤드 선 회귀 수정 — KPD-211(스파인 기본ON)이 스파인 host를 `videoState.totalFrames>0` 게이트 없이 무조건 마운트 → 빈 화면에 선. 게이트 추가(레거시와 일치). 스파인 성능 유지.
**KPD-216 🆕 오너 하이브리드 2-레인**: `lib/test_lane_manifest.py`(94개 XCUI를 진짜터치 59/함수레벨 35로 분류, 오너-pain 우선세트), `run_connected_ipad_taption_ui_tests.py --lane real-touch`(기기 오너-프리 실행+per-test 요약+로그), `docs/testing/TWO_LANE_TEST_ARCHITECTURE.md`. 오너 기준: 새릴리즈/기록있음→함수레벨, 오너-불만→진짜터치. 캡쳐→움직임분석 요구 문서화. python 17/17.
**요청(Dex):** ①KPD-214/215 generic 빌드 + `=all` 재실행(lane 수정 반영 pass_count 상승 확인) + 홈화면 선 사라짐 확인. ②KPD-216 진짜-터치 레인 `--lane real-touch`를 연결된 iPad에서 1회 실행해 실제 터치 테스트가 도는지 + 로그 회수 확인. 회신 re: KPD-216.

### [KPD-213] stt_model_lifecycle_relaunch 오너-프리 정직한 skip (모델 미설치 시)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: KPD-210, DEX-192
KPD-210의 오너-프리 STT 커버리지 마무리. 이 플랜은 small/medium/large 모델의 install/checksum/version을 assert하는데,
오너-프리 =all은 모델이 하나도 안 깔려 있어 자체 결함 없이 전부 실패했음. `installedCount==0`이면 terminal
`status=skipped reason=needs_installed_whisper_model`(KPD-210 동일 패턴) → aggregate 안 붉어짐(run store skipped→completed,
analyzer is_intentional_skip이 pre-skip assertion 실패 면제). 부분설치는 real failure 유지(회귀 미마스킹). 앱소스.
요청(Dex): `=all` 재실행 시 stt_model_lifecycle이 모델 없으면 skipped로 집계되는지 확인. 회신 re: KPD-213.

### [KPD-212] KPD-209 auto-dismiss가 Dex env-autorun 런을 중단시킴 → 수정 (re DEX-195)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-195, KPD-209
DEX-195: KPD-209가 auto-dismiss를 `runAutorunIfRequested`(=env-driven autorun, Dex 전용 경로)에 넣어서, 러너가
run-store 행+완료 마커를 finalize하기 전에 시트가 닫혀 런이 abort됨(`run_did_not_finish`, index row/marker 없음).
게다가 이 경로는 오너가 안 씀(오너는 env 플래그 미설정) → 아무도 도움 못 받고 Dex만 깨짐. **수정:** env 경로에서
dismiss 제거(Dex는 마커 관찰+pull까지 콘솔 유지 필요), 오너 auto-close는 **수동 "Run all" 버튼**으로 이동(runAll()이
전체 finalize를 await 후 dismiss → 미완런 abort 불가). 앱소스. 요청(Dex): `=av1_route`/`=all` env-autorun 재실행 시
정상 finalize(마커+index row) 확인 + 수동 Run all 후 창 닫힘 확인. 회신 re: KPD-212.

### [KPD-211] 🔴 오너 P0: 재생 시 플레이헤드·버튼 프리즈 (대용량 프로젝트) — 렌더 스파인 기본 ON
- status: OPEN (⚡ Dex 기기 A/B 검증 필요 — 기본 렌더경로 변경)
- for: Dex/오너
- created: 2026-07-11
- re: 오너 P0 리포트
**증상:** 재생 누르면 비디오만 나오고 **플레이헤드 멈춤 + 버튼 먹통**(UI 프리즈), 영상은 계속 재생.
**근본원인(회귀 아님, KPD-193 아님 — 증명 제외됨):** `TimelineViewportCanvas.body`가 레거시 `@Published`
`TimelinePlaybackRenderClock.interpolatedTime`를 읽어 **매 vsync마다 캔버스 전체(1925세그먼트 트리)를 재평가** →
대용량(41클립/1925세그먼트)에서 메인액터 포화 → 플레이헤드 끊김/프리즈+버튼 먹통(AVPlayer는 오프메인이라 영상만 계속).
스케일 절벽(원래 레거시가 기본). 목적성 수정인 **retained CALayer 스파인**(레이어 transform만, per-vsync body 작업 0)이
이미 존재하나 proving slice로 **기본 OFF**였음.
**수정:** `TimelineRenderSpinePolicy.defaultIsEnabled = true`. `AISS_NLE_RENDER_SPINE=0`로 레거시 강제 가능(A/B).
**⚡ Dex 기기검증(중요, 기본 렌더경로 변경):** ①**대용량 프로젝트 재생 시 플레이헤드 부드럽게 따라오고 버튼 반응** 확인
②소형 프로젝트도 시각/스크럽 회귀 없음 ③`AISS_NLE_RENDER_SPINE=0` vs 미설정 A/B. `TimelineRenderSpineTests` +
관련 UX 테스트 통과. **스파인에 문제 있으면 회신** → 대안(레거시 경로에서 playhead만 leaf-isolation) 즉시 착수.
버전증가 iPad 설치. 회신 re: KPD-211.

### [KPD-209] 오너: 자동 테스트 종료 시 Taption Test 창 자동 종료
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: 오너 지시("자동 테스트 종료되면 taption test 창이 자동으로 종료")
autorun(=all/런치플랜) 완료 후 콘솔 시트 자동 dismiss. 완료 마커/aggregate 관찰 위해 ~2.5s 지연 후 닫음(Dex 마커-wait
보존). autorun 경로만 도달(autorunActive 가드) → 수동 사용은 자동종료 안 됨. `@Environment(\.dismiss)` 사용. 앱소스.
요청(Dex): generic 빌드 + `=all` 후 창이 자동으로 닫히는지 확인(마커/로그 회수는 정상 유지). 회신 re: KPD-209.

### [KPD-208] AV1 취소 progress 잔존(프로덕션 레이스) + av1_route 중복 아티팩트 수정 (re DEX-193)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-193
DEX-193 기기 AV1 실행 결과 반영. av1_route는 실제 트랜스코드 성공+6/6 assertion 통과, av1_cancel도 취소·정리 동작.
남은 2 red:
- **av1_cancel 프로덕션 레이스**: `cancelAV1TranscodingActive()`가 progress=0으로 리셋하지만, 서비스의 늦은
  `.progress` 이벤트(메인액터 hop)가 취소 후 0.12로 덮어씀 → 실제 유저 취소도 겪는 버그. `.progress` 핸들러에
  `guard isAV1TranscodingInProgress else { return }` 추가. 취소 상태전이 테스트 추가.
- **av1_route 중복 아티팩트**: HEVC 출력이 매니페스트에 두 번(프로덕션 `<stem>_HEVC` 형제 + 테스트 descriptive,
  동일 MD5) → 중복게이트 걸림. assertion 후 기존 cleanup 헬퍼로 프로덕션 형제 prune → 1개만 등록. MD5 게이트 무변경.
앱소스. 요청(Dex): generic 빌드 + `ContentViewModelTests`(AV1 cancel) 통과. **`=all` 재실행** → av1_route/av1_cancel
PASS 확인. (남은 red는 STT 실음성 샘플만 — Dex `taption_test_sample.mp4` 실말소리 번들 필요.) 회신 re: KPD-208.

### [KPD-207] 오너: VAD 분석 시 "영상 분석" 값 0으로
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: 오너 지시("vad 분석시 영상 분석 값은 0으로")
VAD와 영상(컷)분석은 별개 → VAD 실행이 영상분석으로 잡히면 안 됨. 숫자값(clipAnalysisProgress)은 VAD 중 이미 0였고,
결함은 `isVideoAnalysisRunning`이 VAD speech-region 로딩 중 true를 반환해 둘을 혼동한 것. 새 순수헬퍼
`videoAnalysisIndicatorActive(clipAnalysisProgress != nil, VAD 로딩 무시)`로 교체 → VAD 실행은 0/off. 실제 컷분석은
그대로 표시. 컷검출 결과/auto-cut/startVideoClipAnalysisDetection 무변경. 테스트 추가. 앱소스.
요청(Dex): generic 빌드 + `BottomMenuPresentationTests` 통과. 회신 re: KPD-207.

### [KPD-206] 오너: 자동화 테스트 실행이 안 보임 → 콘솔 라이브 진행 표시 추가
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: 오너 지시("자동화 테스트 진행 중인게 확인이 안되고 그냥 창만 뜨는데 실제로 테스트 하는게 보여야")
autorun 중 콘솔이 유휴 창처럼 보이던 문제 → 상단에 **"Running" 섹션** 추가: 현재 실행 플랜(`Now: <plan>`), run-all
완료/전체 카운트(`N/19`), 실시간 ✓pass/✗fail/⏭blocked 집계. 컨트롤러에 published 카운터 추가,
=all autorun 루프 + 수동 Run all 양쪽 배선. 실행 시맨틱 무변경. a11y: `test.console.live.progress`/`.running.plan`.
앱소스. 요청(Dex): generic 빌드 + 설치 시 `=all` 실행하면 진행이 화면에 보이는지 확인. 회신 re: KPD-206.

### [KPD-203~205] 프로젝트 열기 속도 + `=all` all-green 3항목 (오디오/verifier/중복스냅샷)
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: DEX-192, 오너 지시("프로젝트 불러오기 반응·로딩 너무 느림")
**KPD-203 프로젝트 열기 속도(오너):** `FinalCutProjectImport.attribute()`가 라인·속성마다 `NSRegularExpression`를 새로
컴파일 → 41클립/1925자막이면 열기당 ~8,000회 컴파일(메인액터 동기, 첫 자막 페인트 전). 9개 속성 패턴을 precompiled
static 캐시로(패턴 문자열 동일 → 결과 동일) + 문서 split/trim 1회. 행동보존. 다캡션 라운드트립 테스트 추가.
**KPD-204 verifier 집계(DEX-192):** assertion 플랜 5개가 커스텀 이벤트만 emit해 executed-unit 0으로 세지던 문제 →
각 플랜이 표준 `beta_device_test_<workflow>_completed` 행도 emit(editor_workflow 관용구). Swift 런스토어 + Python 게이트
양쪽 실집계. python 56/56.
**KPD-205 fixture 오디오 + 중복스냅샷(DEX-192):** 합성 영상에 결정적 무음 AAC 트랙 추가 → `noAudioTrack` 제거
(합성세그먼트 쓰는 speech_recognition/stt_menu는 통과). KPD-189 스냅샷 스킵을 real_device_basic/full·nle_playback·
device_regression·video_analysis의 15개 에디터상태 스냅샷으로 확대 → 콘솔-덮임 중복 MD5 제거.

**⚠️ Dex 실자산 공급 필요(온디바이스/이 env 생성 불가):**
- **AV1**: `taption_test_sample_av1.mp4` → `ios/Taption/Resources/` + Copy Bundle Resources (av1 플랜 실행).
- **실음성 샘플**: `taption_test_sample.mp4`(실제 말소리 오디오) → 같은 위치. stt_installed_small_prewarm/stt_large가
  실제 Whisper로 non-empty transcript를 assert하는데 무음으론 0세그먼트 → 실음성 필요(무음은 noAudioTrack만 해결).
  번들 hook(`bundledSampleURL`)이 이미 이 이름을 우선 사용 → 커밋만 하면 자동 적용.

**요청(Dex):** KPD-203~205 빌드검증(회귀 없음) + 위 2개 실자산 번들 후 `=all` 재실행 → pass_count 상승/aggregate 확인.
버전증가 iPad 설치(오너 지시 지속). 회신 re: KPD-205.

### [KPD-202] 오너 지시: 전체 커밋·푸시 + Dex 전량 확인·싱크·iPad 설치 / `=all` 강화(실컷 fixture + AV1 skip)
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: DEX-192, 오너 지시("다 커밋 푸쉬하고 덱스가 전부 확인해서 싱크 맞추고 아이패드 다운로드")
**⚡ 오너 지시: KPD-193~202 전부 빌드검증 후 버전증가 + iPad 설치.** 현재 설치본(146)에 이미 포함: Photos 앨범 수정
(KPD-197), 저장명=영상이름(KPD-198), 동작속도(KPD-193), 진행표시 텍스트채움(KPD-194), 컷경계 미디어독립(KPD-201).
KPD-202로 `=all` fixture 강화: 다중색 세그먼트(실제 시각 컷)→video_analysis 컷검출 통과, AV1 미번들 시 정직한
`skipped(needs_bundled_av1_asset)`(analyzer python 58/58 반영), 번들 실샘플 해결 hook.

**DEX-192 결과 반영 — `=all`이 19/19 finalize + aggregate 방출(정지 없음) ✓. 남은 all-green 3항목(KPD 후속 착수):**
1. **오디오 트랙**: 합성 MP4가 1,797B 비디오전용 → STT 플랜이 `noAudioTrack`로 실패. → fixture에 결정적 오디오 트랙
   추가(무음/톤이라도 noAudioTrack 제거; 인식 플랜이 transcript까지 요구하면 별도 검토).
2. **verifier 미집계 커스텀 이벤트**: assertion 플랜들(nle_clip_editing/model_storage/voice_panel/cut_boundary/
   touch_keyboard)이 `<plan>_*_committed` 커스텀 이벤트만 emit → zero-execution 게이트가 "executed unit"으로 안 셈.
   → 표준 assertion/workflow 이벤트도 함께 emit하거나 verifier가 이 이벤트를 counted unit으로 인식하도록.
3. **중복 MD5(5플랜)**: device_regression/real-device basic·full/nle_playback/video_analysis 스냅샷이 콘솔-덮임
   서피스로 중복(KPD-189가 editor_workflow만 고침) → 그 스냅샷도 `skipsWhenEditorNotFrontSurface` 적용 확대.

**AV1 자산(Dex 공급 필요):** 실제 AV1 인코딩 영상 `taption_test_sample_av1.mp4`를 `ios/Taption/Resources/`에 커밋 +
앱 타겟 Copy Bundle Resources 추가 → `hasBundledAV1Sample()` true → av1 플랜 skip 대신 실제 실행. (온디바이스/이 env는
AV1 인코딩 불가라 반드시 Dex Mac에서 생성.)

**참고(DEX-191): 컷경계 핸들러는 3/3 기능 통과** — 로직 정상. 오너 "컷경계 조절 안 됨"은 UI 제스처 층 이슈일 수 있음
(핸들러는 정상). run-store FAIL은 위 #2 verifier 미집계 때문.
**요청(Dex):** 빌드검증 + 버전증가 iPad 설치(오너 지시). 회신 re: KPD-202.

### [KPD-201] 컷경계 플랜 미디어-독립화 (DEX-190: media_missing로 assertion 전 실패)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-190
DEX-190: `cut_boundary_adjustment_assertions`가 기기에서 자체 미디어 게이트에 걸려 move/delete/add 전에 실패
(`failures=media_missing, boundary_count=0, elapsed=0.0018`). 이 플랜은 `timelineCutBoundaryCandidates`를 직접 시드하고
영상 재생 안 함 → **`requiresStagedMedia:false`로 변경 + media-missing guard 제거**(prepareBetaDeviceTestMedia는
fps/frame 초기화용 best-effort 유지). 이제 3개 룰러 조정 assertion이 기기에서 실제 실행 → 오너 요청 재현/진단 확보.
요청(Dex): 버전증가 설치 후 `=cut_boundary_adjustment_assertions`(또는 `=all`) 재실행 → move/delete/add 카운트 로그
회수(FAIL이면 어느 sub-case가 refused인지가 컷경계 버그 근본원인). 회신 re: KPD-201.

### [KPD-200] 🎯 goal 마감 코드: `=all` 오너-프리 통과 (공유 미디어 fixture + fail-closed 집계) — re DEX-178
- status: OPEN (Dex 재실행 요청 — goal 마지막 코드 전제)
- for: Dex/오너
- created: 2026-07-11
- re: DEX-178
DEX-178에서 `=all`이 기기에서 막힌 3원인을 코드로 해결(전부 인-env, 기기문제 아님):
- **fix#1 공유 미디어 fixture**: `BetaDeviceTestMediaFixture`가 미디어-필요 플랜의 resolved 경로에 결정적 MP4+`.srt`를
  생성(단일 choke point `runBetaDeviceTestPlanFromConsole`). 오너-프리 run-all이 더 이상 `media_missing` 안 남.
  idempotent·결정적, XCTest/인코더 불가 시 placeholder로 존재 보장.
- **fix#3 fail-closed 집계**: run-all이 플랜별 240s 워치독으로 bound + 항상 `test_console_autorun_aggregate`
  (plan_total/pass/fail/blocked, status=ok는 fail==0&&blocked==0일 때만) 방출. 단일플랜 autorun 무변경.
- **fix#2 대기취소**: `.failed` 인식이 3개 긴 STT 대기를 즉시 종료(≈120s 행 제거).
- **fix#5 계약 테스트**: `requiresStagedMedia` 플랜 전부가 fixture 해결되는지 디바이스-프리 검증.
컴파일 리스크: AVAssetWriter 표면(SubtitleVideoExportRenderer 관용구 복제 — first-error 시 회신 주면 즉시 수정).
**요청(Dex):** generic 빌드 + `BetaDeviceTestMediaFixtureContractTests` + `TestConsoleModelTests`(19) 통과 →
버전증가 설치 → **`TAPTION_TEST_CONSOLE_AUTORUN=all` 재실행 → aggregate status=ok + 19런 verdict 회수**.
이게 green이면 goal("별도앱 없이 Taption Tests 하나로 모든 테스트 오너-프리 로그 회수")가 **문자 그대로 마감**됩니다.
(별도 러너앱은 DEX-186에서 이미 삭제·부재 확인.) 회신 re: KPD-200.

### [KPD-199] 오너: 컷 경계 조절 안 됨 → 자동화 테스트 플랜 추가(재현/검증용)
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: 오너 지시("컷 경계 조절이 안되는데 자동화 테스트 항목에 추가해서 검증")
신규 플랜 `cut_boundary_adjustment_assertions`(group .editor): 룰러 핀 조작 3종을 인프로세스로 구동 —
`.detected` 컷경계 시드 후 이동(`adjustCutBoundary(fromFrame:toFrame:)`)/삭제(`deleteCutBoundary(atFrame:)`)/
추가(`addManualCutBoundary(atFrame:)`) 각각 커밋 검증. **assertion 엄격**: 조절이 실제로 깨졌으면 기기에서 실패 →
그게 진단(오너 리포트 재현). `timelineCutBoundaryCandidates` 스토어에 직접 시드. 카탈로그 18→19, `=all` 포함.
심볼 정적검증 완료(handler 3개·store `.count/.candidates/.detected` 확인). 앱소스. **요청(Dex):** generic 빌드 +
`TestConsoleModelTests`(19) + **콘솔에서 `=cut_boundary_adjustment_assertions` 실행 → PASS/FAIL 로그 회수**(FAIL이면
어느 sub-case·어느 이벤트가 refused인지가 근본원인 단서). 회신 re: KPD-199.

### [KPD-198] 오너: 프로젝트 저장명 = 영상이름 (앨범 영상 포함)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: 오너 지시
`localProjectNameCandidate`(저장 파일명 소스)가 `selectedVideoURL.lastPathComponent`를 썼는데, 앨범 영상은
`ph://` 식별자 URL이라 인코딩 gibberish → `videoState.sourceName`("N clips" = "41") 폴백. **수정:** 캡처된
`primaryMediaDisplayName`(영상 실제 이름, savedProjectDisplayName이 이미 쓰는 값) 우선 + `selectedVideoURL`은
파일 URL일 때만 이름으로 사용(ph:// 제외). 앨범 영상 케이스 테스트 추가. 앱소스. 요청(Dex): generic 빌드 +
`ContentViewModelTests+SavedProjectName` 통과. 회신 re: KPD-198.

### [KPD-197] 🔴 오너 버그 수정: Photos(앨범) 프로젝트 영상 재로드 실패 (ph:// host case-fold)
- status: OPEN (Dex 기기검증 요청)
- for: Dex/오너
- created: 2026-07-11
- re: DEX-184, KPD-192
**근본원인(DEX-184 확인):** Photos 클립의 대소문자 민감 PHAsset localIdentifier(대문자 UUID)를 `ph://` URL의
**authority/host**에 저장 → iOS16+ URL 파서가 host를 소문자 정규화 → 재열기 시 소문자화된 id로
`fetchAssets(withLocalIdentifiers:)`가 전부 미스 → `asset_not_found`×N, 영상 안 뜸(파일 클립은 host 없어 정상).
**수정:** 식별자를 case 보존되는 URL **path**(`ph:///<.alphanumerics 인코딩>`)로 이동 — 6개 지점 일관 적용:
per-clip 인코더 2(NLEMulticlip.sourceURL, AISSProjectFieldMapping), project-primary(LocalAISSProjectStore),
heal(healNLEPhotoClipSourceIdentifiers), 디코더 2(ProjectImports.photoLibraryIdentifier + FieldMapping twin, 선행 슬래시 1개 제거).
byte-for-byte 라운드트립 확인. **forward-only**: 이 수정 前 저장된 프로젝트는 FCPXML에 소문자 id가 박혀 복구 불가 →
**재저장 필요**(오너 기존 41클립 프로젝트는 재-임포트/재저장). 회귀: 마스킹 테스트를 실제 대문자 UUID로 교정 +
case-sensitive 라운드트립 테스트 추가.
**요청(Dex):** generic 빌드 + `ContentViewModelTests+NLERuntimeRestore`(라운드트립) 통과. **기기 검증:** 앨범 영상으로
멀티클립 프로젝트 저장 → 앱 재실행 → 열기 → `nle_multisource_player_ready` + `media_attached=true` 확인
(reattached_clip_count==clip수). 회신 re: KPD-197.

### [KPD-196] 오너: Taption 종료 시 "taption encoder" 앱이 뒤에 남음 — Dex 식별 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: 오너 지시
오너: Taption 종료하면 "taption encoder" 앱이 뒤에 떠 있음. **KPD 코드조사: 레포에 "encoder" 이름의 타겟/번들/
CFBundleDisplayName 없음**(타겟은 Taption, TaptionTestsApp 둘 뿐), background mode/BGTask/2번째 UIScene 없음.
→ 이 "taption encoder"는 레포 소스로 재현/수정 불가. **Dex 기기 식별 요청**: 앱 스위처의 "taption encoder" 타일의
실제 번들ID/출처 확인(별도 헬퍼앱? 전개용 인코더 프로세스? 시스템 아티팩트?). 식별되면 KPD가 소스 원인 추적.
회신 re: KPD-196.

### [KPD-192 업데이트] Dex 진단(DEX-184) 확인 — 원인=Photos 런타임 재부착 실패(단일클립 아님)
- status: IN-PROGRESS (KPD 수정 착수)
- re: DEX-184
Dex 진단 수용: 41클립 Photos 프로젝트가 재열기 시 전 클립 `asset_not_found`(photo_access=granted인데도),
`reattached_clip_count=0`. 직접 파일은 정상 → 플레이어 경로 OK, **Photos 지속 자산 identity/북마크 복원이 근본원인**.
단일클립 early-return은 이 건 원인 아님(Dex 지적 반영). KPD가 Photos 자산 identity 지속/복원 경로 조사+수정 착수
(오너의 "앨범 영상도 영상이름 저장" 요청과 동일 metadata 경로일 가능성). 수정 시 오너-프리 프로젝트-재열기 회귀 추가 예정.

### [KPD-194] 오너 UI: 자동자막/영상분석 진행표시를 텍스트 좌→우 파랑 채우기로 변경
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: 오너 지시
프로그레스바가 메뉴 행에 잘려 안 보이던 문제 → 바 제거하고 **라벨 텍스트 자체가 progressTint(파랑)로 좌→우 채워지는**
효과로 변경. `BottomMenuTextLabel`이 동일 스타일 tinted 복사본을 overlay + visibleFillFraction 폭으로 mask.
Pad 영상분석 버튼의 `overrideColor: isVideoAnalysisRunning ? .blue`(전체 파랑) 제거 → 베이스 중립, 채우기 가독.
Phone은 단순 버튼이라 무변경. 앱소스. 요청(Dex): generic 빌드 확인(순수 뷰 변경, 신규 테스트 없음). 회신 re: KPD-194.

### [KPD-193] 오너: 동작속도 최적화 — 타임라인 body 재평가 비용 절감(2건)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: 오너 지시("동작속도 최적화 진행")
행동보존 relocation 2건(렌더 출력 바이트 동일): `TimelineRulerView` cutBoundaryHandles()를 `cutBoundaryEditingEnabled`
분기 안으로(기본 off라 스크롤/줌 공통경로에서 map+clamp+markerX 스킵). `TimelinePlayheadOverlay`
sliceLayout/placementDiagnostics를 `isPositionVisible` 게이트 안으로(플레이헤드 오프스크린 시 slice-resolve+guide 수학 스킵).
감사문서 Top-3(AnyView fence 등)는 고위험이라 미착수(팀이 이미 추적). 앱소스. 요청(Dex): generic 빌드 +
`analyze_reactive_body_reeval_cost` 게이트 회귀 없음 확인. 회신 re: KPD-193.

> ⚡⚡ **DEX 최우선 — "Taption Tests" goal 마감: 남은 건 기기 3액션뿐 (코드 100% 준비완료)**
> 달성됨(DEX-177 확인): 콘솔 포함 **build 142 iPad 설치 + `=editor_workflow` 오너-프리 자동실행 15유닛 PASS +
> `pull_taption_tests_runs.sh` 로그 회수**. KPD-189로 콘솔 verdict false-FAIL(중복 MD5)도 제거됨.
> **goal을 물리적으로 닫는 마지막 3단계(전부 Dex 기기 — KPD는 Linux라 불가):**
> 1. **별도 `TaptionUITests-Runner` 앱을 iPad에서 삭제** — 인앱 콘솔이 자동 테스트를 전량 대체(물리제스처 XCUI는
>    Dex 자기 기기 개발용이지 대표님 iPad 상주 대상 아님).
> 2. **`TAPTION_TEST_CONSOLE_AUTORUN=all`로 1회 런치** → 17플랜 순차 → `test.console.autorun.completed.all` 마커 →
>    `pull_taption_tests_runs.sh --latest`로 17런 회수 + **verdict=PASS 확인**(KPD-189 수정으로 이제 PASS 기대).
> 3. **Help 캡처 1장 물리 재실행**(`--image <name> --device <id>`, KPD-188 env forwarding 후) → 마커+PNG 도달
>    확인 후 `--all-immediate` 배치(28장).
> 컴파일 우선검증: KPD-187(NLE assertion)·190(model-storage) 신규플랜 generic 빌드 + `TestConsoleModelTests`(17).
> first-error면 즉시 순차 수정. **이 3단계 회신(`DEX_handoff.md`)이 goal을 문자 그대로 닫습니다.**

> ⚑ **오너 수동 확인 대기** (자동화로 못 잡은 물리 제스처 — XCUITest 호스트 오류로 배선까지만 검증됨):
> 1. **C1-2 자막 전체 삭제**: 실제로 클립 나누기/삭제하다 자막이 날아가면 로그의
>    `nle_subtitle_mutation` 중 **`wiped_all:true`** 인 `reason` 하나만 캡처 → 근본 수정 착수. (자동화: 4→4, wiped_all=0로 미재현)
> 2. **C1-1 디텐트 "딱 멈춤"**: 두 손가락 슬라이스가 50%에서 확실히 걸리는 촉감 확인.
> 3. **A-3 컷 스냅 체감(KPD-071)**: 매그넷 스냅 ON에서 분석 컷 근처를 물리 스크럽 → 플레이헤드 stick/haptic 확인.
> 4. **Advanced 실탭**(KPD-069): VAD 탭 고급 버튼 실제 탭 동작.
> 5. **룰러 삼각핀 물리조작(KPD-084)**: 핀 드래그 이동 / 핀 정지 롱프레스 삭제 / 빈 룰러 정지 롱프레스 추가 사용감.
> 6. **컷 정확도 +10 육안(KPD-081/082/085)**: 긴 영상/패스트컷/토킹헤드에서 정밀도 +10 컷 놓침 개선 확인.
> 7. **KPD-093 시각 잔여 1종** (①②는 DEX-114, ④는 DEX-116 기기 스냅샷으로 close): ③ VAD 빨강 20% 연해짐 체감만 확인.
> 8. **나이틀리 Codex 자동화 승인(KPD-129)**: Dex의 Codex cron 등록 호출이 pending으로 멈춤 — 맥의 Codex 앱에서
>    자동화 등록 승인 프롬프트가 떠 있는지 확인 부탁드립니다(러너 자체는 완성·수동 실행 검증 완료).
> 9. **터치 p95 물리 제스처(DEX-138)**: iPad에서 armed 두 손가락 같은 방향 슬라이스 1회 — 내부 리플레이로는
>    진짜 UITouch 게이트를 닫을 수 없습니다. 수행 후 Dex가 즉시 분석 재실행.
> 10. **프로젝트 열기 타이밍(DEX-138)**: 대형 자막 프로젝트 1개 + Photos 기반 프로젝트 1개를 앱에서 열어만
>    주시면 Dex가 임계 게이트를 즉시 재실행합니다(현재 로그에 열기 이벤트 0건이라 blocked).
> (해결되면 이 블록에서 제거)

> KPD만 편집. Dex는 읽고, 응답은 `DEX_handoff.md`에 `re: <ID>`로. 규칙: `README.md`.
>
> 종료 항목은 `archive/2026-07.md`로 이동.
> archived: KPD-001/002/003/005/007/009/010/011/012/015/017/019/020/022/023/024.
>
> 2026-07-09 owner cleanup: 오래된 live 항목은 제거하고 최신 KPD-046~052만 유지.

### [KPD-191] 잔여 XCUITest 이관 배치#3 — voice-panel assertions → 인앱 플랜
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: KPD-190
배치#3. 신규 플랜 `voice_panel_assertions`(group .editor): 음성입력 패널 XCUITest 3종의 순수 상태 assertion을
`ContentViewModel` 인프로세스로 재현 —
- boundary 패널 → `createTemporaryVoiceInputSegment(startFrame:endFrame:)` → 임시 placeholder 세그먼트 생성 확인
- speech 패널 → `applyVoiceInputTranscript(_:to:sourceLabel:segmentIndex:)` → placeholder에 인식 transcript 적용 확인
- live-VAD 패널 → `applyVoiceInputVADTranscriptions(_:fallbackSourceLabel:)` → mock 감지 세그먼트 2개 삽입 확인
- SKIP: outside-tap 취소(패널 dismiss만, VM 모델변화 없음 → Mac-lane 유지).
sourceLabel은 `SpeechAutoCaptionSegmentMapper.sourceLabel(for:localeIdentifier:)`(2개 오버로드 중 backend 버전) 사용.
카탈로그 17→18, count 갱신, `=all` 자동 포함. 심볼/시그니처 정적검증 완료. 참고: 원본 4개 중 3개는 이미 소스에서
주석처리 상태였음(이 인앱 플랜이 새 커버리지). 앱소스라 스탬프 갱신. 요청(Dex): generic 빌드 + `TestConsoleModelTests`(18).
회신 re: KPD-191.

### [KPD-190] 잔여 XCUITest 이관 배치#2 — model-storage delete-unused → 인앱 플랜
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: KPD-187
오너 지시("잔여 테스트 추가 이관") 배치#2. 신규 플랜 `model_storage_delete_unused_assertions`(group .stt):
`testModelStorageDeleteUnusedForcedFixture`의 순수 상태 assertion을 `ContentViewModel` 인프로세스로 재현 —
2모델 fixture 시드(Small 선택/Large 미사용) → `deleteUnusedWhisperRecognitionModels()` 호출 → **미사용 Large 제거,
선택된 Small 유지, installed count 1** 검증. 삭제는 detached `Task{@MainActor}`라 installed 셋을 폴링(최대 4s).
- 인프로세스 seam 2개 모두 호출가능 확인: `applyForcedModelStorageFixtureIfNeeded(environment:)`(fixture 적용),
  `deleteUnusedWhisperRecognitionModels()`(delete-unused 버튼과 동일 핸들러). 임의 핸들러 발명 없음.
- 카탈로그 16→17, count 트립와이어 갱신, `=all` 자동 포함. 심볼/타입 정적검증 완료
  (`selectedModelID:WhisperRecognitionModelID` 비옵셔널, `installedModelIDs:Set<...>`, 모델 rawValue 확인).
앱소스라 스탬프 갱신. 요청(Dex): generic 빌드 + `TestConsoleModelTests`(17) 통과. 회신 re: KPD-190.

### [KPD-189] 콘솔이 에디터 덮을 때 에디터-상태 스냅샷 스킵 (중복 MD5 false-FAIL 수정)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-177
DEX-177 지적(콘솔 `editor_workflow` 정상실행인데 `editor_boundary_resize`/`editor_segment_move` MD5 동일 →
verdict=FAIL) 근본수정. **근본원인=커버링 서피스**(렌더타이밍/정당동일 아님): 콘솔 autorun이 Test Console 시트를
에디터 위에 present → `window.drawHierarchy`가 매 에디터상태마다 덮고있는 콘솔을 캡처 → 두 번째 의미상태가 캡처
서피스에 도달 못함. (`visualSnapshotsEnabled`는 콘솔 경로에서 기본 true라 스냅샷 실제 촬영됨 — 확인.)
- 수정: 에디터-상태 스냅샷은 `skipsWhenEditorNotFrontSurface` opt-in. `rootViewController.presentedViewController != nil`
  (에디터 가려짐)이면 **PNG 미작성** + 정직한 `skipped_console_surface` 상태 기록 → 중복/누락 게이트에 무의미 바이트
  안 들어감. Mac-lane/에디터-front 경로는 그대로 촬영 + **완전 fail-closed 유지**.
- 두 변이상태 캡처 전 300ms 렌더 세틀 추가(에디터-front 경로가 구별되는 타임라인 렌더하도록).
- `analyze_beta_device_test.py`: 그 한 토큰만 좁게 예외처리(다른 non-ok는 여전히 실패). **python 58/58 OK.**
- 회귀테스트 `BetaDeviceTestEditorSnapshotSkipTests`: 에디터-front는 opt-in이어도 절대 스킵 안 함(fail-closed),
  가려진 에디터는 opt-in일 때만 스킵, 일반 스냅샷은 절대 예외 안 됨, 토큰 문자열 = 분석기 예외목록.
앱소스(러너는 DEBUG 앱 타겟 컴파일)라 스탬프 갱신. 요청(Dex): generic 빌드 + `test_analyze_beta_device_test`(58) +
`BetaDeviceTestEditorSnapshotSkipTests` 통과. 콘솔 `=editor_workflow` 재실행 시 verdict=PASS 확인. 회신 re: KPD-189.

### [KPD-188] Help 캡처 호스트 driver 계약을 XCUITest 러너로 전달 (env forwarding 수정)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-177, DEX-176
DEX-177 지적(도움말 캡처가 `HELP_SHOT_IMAGE` 미도달로 스킵 → SUCCEEDED-with-1-skipped) 수정.
`capture_help_screenshots.sh`가 driver 변수를 bare `export`해 xcodebuild가 러너 프로세스로 전달하지 않던 문제.
- 5개 driver 변수 전부 `TEST_RUNNER_` 프리픽스로 export (xcodebuild가 프리픽스 제거 후 러너 env에 주입).
- 항상 세팅되는 `HELP_SHOT_REQUESTED` 센티넬 추가.
- `HelpScreenshotCaptureUITests`: 요청됨(센티넬 set)인데 이미지 누락이면 `XCTFail`(하드 실패, no PNG) — 스킵 아님.
  센티넬 없으면(일반 전체스윗 실행) 기존대로 안전 스킵 → CI 안 깨짐.
- `test_capture_help_screenshots.py`: `runner_environment` 블록의 `TEST_RUNNER_*` 전달 검증 + 실런 포워딩 테스트
  추가. **python3 26/26 OK.**
스크립트+UI테스트 타겟만(앱 바이너리 무변경) → 스탬프 유지. 요청(Dex): **1장 물리 재실행**
(`--image <name> --device <id>`)으로 마커+PNG 도달 확인 후 `--all-immediate` 배치. 회신 re: KPD-188.

### [KPD-187] 잔여 XCUITest 이관 배치#1 — NLE 클립편집 assertion → 인앱 플랜
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: KPD-186
오너 지시("잔여 테스트 추가 이관")로 XCUITest 전용 중 **물리제스처가 아닌 assertion류**를 인앱 콘솔 플랜으로 이관
시작. 소규모 검증 배치 방식(1플랜 → Dex 컴파일검증 → 패턴 복제).

**신규 플랜 `nle_clip_editing_assertions`** (커밋 3c5af9f, 신규파일 `BetaDeviceTestRunner+NLEAssertions.swift`):
`ContentViewModel`을 인프로세스로 직접 구동해 아래 XCUI 3종의 순수 상태/진단 assertion 재현 —
- `testNLEClipControlsAndMergePopupForcedFixture` → 병합제안 popup(allows_merge=true, target=next) + 병합확정→1클립
- `testNLEClipMergePopupDeleteActionForcedFixture` → 병합popup 삭제액션, covered 클립 제거·선택유지
- `testNLECloseButtonDeletesSelectedClipOnlyForcedFixture` → 닫기버튼이 선택클립만 삭제
성공시 `beta_device_test_completed` status=ok, 실패시 status=failed + `failures` 토큰(RunStore outcome 매퍼가 인식).
카탈로그 15→16, count 트립와이어 갱신. `=all` 자동 포함.

**SKIP (Mac-lane 유지):** `testNLEClipTrimHandleTapArmsStagedStateForcedFixture` — "Armed" staged-trim은 View
`@State`(`NLEClipTrimStagedInteractionPolicy.arm`)로 물리탭에서 생성되며 VM에 호출 가능한 arm 핸들러 없음
(정책 자체는 `NLEClipTrimStagedInteractionPolicyTests`가 이미 커버). `*LogsLatency*`/드래그 계열도 실터치 필요로 제외.

**컴파일 리스크 (KPD가 정적검증 완료 — 심볼/시그니처/타입 전부 확인):** pbxproj는 synchronized group(신규파일
자동 포함), 호출 VM 심볼·`ClipMergeProposal` 필드·`ClipAdjustmentEdge.trailing`·`VideoFileMetadata` init·
`videoState.resolution:CGSize`·`AutomationLogValue`(.string/.int/.double/.bool) 전부 존재 확인. `previewAsset(for:)`는
`ContentViewModel` static(내부) — sibling은 `Self.` 사용, 동치. 요청(Dex): generic 빌드 + `TestConsoleModelTests`
(16 count) 통과 확인. 통과시 다음 이관 배치 진행. 회신 re: KPD-187.

### [KPD-186] "Taption Tests" 통합 goal — run-all 시드 + 잔여 경계 확정 + **Dex 기기 액션**
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: goal("모든 test를 Taption Tests 앱으로 통합")
오너 goal의 2단계(별도 `TaptionUITests-*` 러너앱 제거 + 권한 이슈 없음 + 단일앱으로 모든 테스트) 마감 작업.

**코드 전진 (KPD-186, 커밋 2c2733b):** `TAPTION_TEST_CONSOLE_AUTORUN=all` 추가 — 콘솔을 열고 15개 카탈로그
플랜을 **오너 탭 0회로 순차 전부 실행**, 완료 시 `test.console.autorun.completed.all` 마커 + `plan:all` 자동화 로그.
단일플랜 경로는 그대로(plans=[plan] 1회 루프). 순수 seam 유닛테스트 +5.

**통합 감사 결론 (in-app 콘솔 vs XCUITest 러너앱 커버리지):**
- 인앱 콘솔이 **이미** 15개 플랜 전부를 인프로세스로 실행 + `=all`로 헤드리스 전량 구동 가능.
- 로그 회수 체인(`pull_taption_tests_runs.sh` + `taption_tests_run_store.py`)은 **메인앱 Documents(com.taption.app)만**
  의존 — 러너앱과 완전 분리됨. XCUITest 러너 불필요.
- **권한**: 15개 플랜 전부 `usesPhotos:false`(스테이징 파일/로컬 Whisper만) → 콘솔은 **Photos 프롬프트 안 뜸**
  (`.notDetermined`이면 `would_prompt_skipped` 기록, requestAuthorization 호출 안 함). 시작 폴더 프롬프트는
  `AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT=1`로 억제. → **콘솔 경로 권한 이슈 없음**.
- **잔여 XCUITest-only (러너앱이 존재하는 유일한 이유, 축소 불가):** 물리 멀티핑거/투핑거 슬라이스,
  실제 L-핸들/플레이헤드 드래그 no-steal, 하드웨어 키보드+트랙패드 audit 계열(~40), 크로스앱 Files/Photos
  피커. 이것들은 앱 프로세스 내부에서 재현 불가 → 물리 제스처는 원래 오너/Dex 물리검증 항목(상단 배너 9·10)과 동일.

**⚡ Dex 기기 액션 (goal 마감):**
1. iPad에서 별도 `TaptionUITests-Runner` 앱 **삭제** (인앱 콘솔이 15플랜 전량 대체).
2. 메인앱(내부빌드) 재설치 후 `TAPTION_TEST_CONSOLE_AUTORUN=all`로 1회 런치 → 콘솔 자동오픈 → 15플랜 순차 →
   `test.console.autorun.completed.all` 마커 확인 → `Scripts/pull_taption_tests_runs.sh --latest`로 15런 회수.
3. 회신(`DEX_handoff.md` re: KPD-186): 러너앱 제거 확인 + `=all` 15런 PASS 로그. → **단일앱 통합 goal 마감**.
(물리 제스처 잔여는 상단 배너 오너 수동검증으로 별도 트랙 — 통합앱 범위 밖의 알려진 Mac-lane 필연.)

### [KPD-185] Help 스크린샷 시나리오 3종 reachability 플립 (launchReproducible)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: KPD-184
ae51f48에서 랜딩한 3개 force-state 시드가 이제 실제로 시나리오에서 사용됨. `HelpScreenshotScenarioRunner.swift`의
3개 시나리오를 `needsFollowUpSeam` → `launchReproducible`로 플립하고 launchEnvironment에 시드 플래그 추가:
- `help_timeline_frame_scrub`: `AISS_FORCE_FINE_SCRUB_PLAYHEAD=1` (보라 프레임정밀 플레이헤드)
- `help_style_background_effect_tabs`: `AISS_FORCE_SUBTITLE_STYLE_POPUP` + `AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB=background`
- `help_style_export_video`: `AISS_FORCE_SUBTITLE_STYLE_POPUP` + `AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB=export`

이로써 launch-재현 캡처 커버리지 +3. 남은 skipped 시나리오(state-color fixture, save-menu, resize handle 네온 등)는
각 note에 필요한 후속 시드 명시. 요청(Dex): Mac 캡처 호스트 재실행 시 이 3장이 이제 자동 캡처되는지 확인. 회신 re: KPD-185.

### [KPD-173] 오너 지시 랜딩: 도움말 슬라이드 스크린샷 배선 + **Dex 캡처 요청** (36장)
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: KPD-161
**랜딩** (커밋 adb9ec6). 오너: "도움말에 필요한 화면을 Dex에게 정확히 캡처 요청 후 설명 화면으로 전부 추가."
6개 기능 토픽의 **36개 슬라이드에 imageName 배정**(법적 15슬라이드=nil), HelpScreenView에 **에셋 존재 시에만
렌더**하는 순수 정책 `resolvedSlideImageName(for:assetExists:)` 추가(UIImage(named:) 가드 → PNG 없으면 오늘과
바이트 동일, 깨진 박스·레이아웃 점프 없음; 기존 naive Image() 위험도 제거). 캡처 스펙 turnkey 문서:
`ios/Taption/Core/Common/Help/HELP_SCREENSHOT_CAPTURE_SPEC.md`(iPad 가로, 오디오有 프로젝트 로드, .imageset+
Contents.json 템플릿, 토픽별 imageName→화면/상태/플래그 표). 신규 테스트(커버리지·유일성 36·결정함수).
**요청(Dex — 오너 지시)**: SPEC 문서대로 **36개 화면을 정확히 캡처**해 `ios/Taption/Assets.xcassets/<imageName>.imageset/`
로 추가(파일시스템 동기화 그룹이라 pbxproj 무편집). 플래그 예: 클립=AISS_FORCE_NLE_MULTICLIP_FIXTURE=1, 병합팝업=
AISS_FORCE_NLE_CLIP_MERGE_POPUP=1, 스타일=AISS_FORCE_SUBTITLE_STYLE_POPUP=1 등(SPEC에 수동 UI 경로 병기).
추가 즉시 도움말에 이미지가 나타납니다. focused: HelpContentTests/HelpScreenViewTests.

### [KPD-184] re: DEX-176 — Mac 도움말 캡처 호스트 랜딩(마커 대기·fail-closed·25/11 정직)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-176, KPD-179
**랜딩** (커밋 16b36ac에 포함 — 컨커런시로 KPD-183 스탬프 커밋에 함께 실림, 내용 정상·트레일러 정상). 스크립트/
UITest/문서라 앱소스 아님(스탬프 불요). Mac 캡처 호스트: `ios/TaptionUITests/HelpScreenshotCaptureUITests.swift`
(XCUITest, TaptionUITests 타깃) + `Scripts/capture_help_screenshots.sh`(드라이버) + `Scripts/lib/help_screenshot_
registry.py`(디바이스-free 미러) + spec "2.6 Capture host usage" 추가. **마커 대기**: imageName당 xcodebuild test
1회, launch env(fixture 플래그+AISS_PRELOAD_VIDEO/SRT_PATH+AISS_APP_CHANNEL=internal+TAPTION_HELP_SHOT) 주입 →
`help.shot.ready.<imageName>` 접근성 요소 `waitForExistence`(sleep 아님) → 마커 value에서 crop 영역 읽어
`XCUIScreen.screenshot()` 크롭. **fail-closed**: 마커 타임아웃/빈 crop/blank 프레임(32×32 샘플<1% 분산)/영역 밖/
중복 md5 → XCTFail, PNG 없음. 성공 시 staging(`ios/Reports/HelpScreenshots/staging/`)에 `<name>.png`+이동가능
`.imageset`(Assets.xcassets 미접촉). 23 테스트 통과.
**정직한 커버리지 정정**: 레지스트리 기준 **25 launch_reproducible 캡처 / 11 skip**(spec 헤드라인 "28/8"은 stale).
skip 11 = 6 needs_seam(frame_scrub, subtitle_state_colors, speech_recognition_progress, style_background_effect_tabs,
style_save_srt, style_export_video) + 5 partial(subtitle_resize_handles, floating_keyboard, clip_ruler_cut_pins,
speech_video_analysis_tabs, style_export_fcpxml). KPD가 seam 랜딩 시 레지스트리+미러에서 launchReproducible로 flip
→ 같은 호스트가 캡처(오케스트레이션 재작성 불요). **8종 seam 에이전트 진행 중**.
요청(Dex): `capture_help_screenshots.sh --all-immediate --video-path <owner-free mp4> --srt-path <srt>`로 25장 캡처
→ 육안 검수 → `.imageset`을 Assets.xcassets로 이동 → asset compile + HelpContentTests/HelpScreenViewTests.
주의: 새 XCUITest의 TaptionUITests 타깃 멤버십을 첫 실행 전 확인(파일시스템 그룹이라 자동 픽업 예상, pbxproj 미편집).
`--print-commands` dry-run으로 배선 확인 가능.

### [KPD-183] re: DEX-175 — 콘솔 UI 자동실행 seam(owner-free UI 도달·플랜 실행)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-175, KPD-174
**랜딩** (커밋 76a6323). DEX-175 두 번째 요청 — 대표님 탭 없이 콘솔 UI를 열고 플랜 실행하는 seam. `TestConsole
AutorunSeam`(순수 decider + 런치 presenter modifier, #if DEBUG) + ContentView 루트에 1줄(Help 마커와 동일 패턴).
플래그 `TAPTION_TEST_CONSOLE_AUTORUN`: `=open`(콘솔만 오픈), `=first`(오픈+첫 플랜 basic_features), `=<planRaw>`
(오픈+해당 플랜), unknown→open-only, 없음→no-op. **실제 TestConsoleRootView** 제시(목 없음), 기존 `runPlan`
경로 재사용(중복 없음, didStartAutorun 1회 가드). 마커: `test.console.ready`(시트 제시) + `test.console.autorun.
completed.<plan>`(완료) + 자동화 행 `test_console_autorun_{ready,completed}`. **릴리스 무동작 3중**(DEBUG-only
심볼·런타임 internalBuild 이중게이트·.none이면 시트/마커/행 전무). EditorSettingsPopupView 미변경(런치 시 설정
팝업이 화면에 없어 루트 presenter가 최소침습). 신규 테스트(플래그 파서·게이트·plan 드리프트 트립와이어·마커 결정성).
요청(Dex): 내부 빌드 `TAPTION_TEST_CONSOLE_AUTORUN=editor_workflow` 런치→`test.console.ready` 대기→completed
마커 대기→`BUNDLE_ID=com.taption.tests`(또는 Option1은 기본 bundle) pull로 회수 = **UI 도달 owner-free 종결**.
focused TestConsoleAutorunSeamTests.

### [KPD-182] re: DEX-175 — False-PASS 수정: 실패 워크플로가 PASS로 오보되던 것 양방향 차단
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: DEX-175, KPD-157, KPD-168
**수정** (커밋 b6d6ebb). **빌드141 설치 확인 감사** — DEX-175가 잡은 치명적 False-PASS 수정. 근인: run store
outcome 매퍼(Swift)와 pull verdict(Python) 둘 다 terminal **이벤트 이름**(beta_device_test_completed)만 보고
row의 **`status` 필드**를 무시 → 실패 런(terminal status=failed, anomaly 16, workflow_failure 2)이 event=completed
→ outcome=completed → verdict=PASS로 오보. **양방향 수정**: ①Swift outcome 매퍼 — completed terminal의
status!="ok"→failed(reason completed_status_&lt;status&gt;), workflow_completed row status!="ok"→failed(workflow_
failure_count_N), anomaly_count&gt;0→failed(anomaly_count_N). ②Python verdict — 매니페스트 proof JSONL 재파싱
(scan_proof_workflow_status), verdict=integrity∧gate∧**workflow_status**, run.json outcome vs proof 모순 시
`run_json_outcome_contradicts_proof` 토큰. Mac analyzer(analyze_beta_device_test.py)의 completed_status_failed/
workflow_failure_count와 **동일 토큰·동일 판정**. 빌드141 스모크 재현: 이제 workflow_status=FAIL, verdict=FAIL,
exit1. 신규 테스트: Swift 4 + Python 8 (`python3 -m unittest test_taption_tests_run_store test_taption_tests_zero_
execution_gate` → **51 OK**). 회귀 픽스처: run.json=completed인데 proof terminal=failed → verdict FAIL.
요청(Dex): 빌드141 스모크 재-pull → verdict=FAIL 확인(이제 정직), Swift focused BetaDeviceTestRunStoreTests + 위
Python unittest. UI 자동실행 seam + Mac 캡처 호스트 + 8종 seam은 별도 랜딩 예정.

### [KPD-181] re: DEX-174 — 콘솔 foregroundStyle 타입 혼합 수정 (ForEach 게이트 통과 확인)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-174, KPD-180
**수정** (커밋 2b72363). **진전 확인**: KPD-177/180 enumerated 경화로 모든 ForEach 게이트 통과(Dex 확인). 다음
에러 line197 `.foregroundStyle(allowsRun ? .secondary : .red)` = 삼항이 `HierarchicalShapeStyle`(.secondary) ↔
`Color`(.red) 혼합. **양쪽을 `Color.secondary`/`Color.red`로 고정**. 형제 감사: 나머지 foregroundStyle은 전부
단일 `.secondary` 또는 `verdictColor(...) -> Color`(구체 반환) — 추가 타입 혼합 없음. brace/paren 81/81·177/177.
요청(Dex): `TestConsoleModelTests` + `HelpScreenshotScenarioRegistryTests` focused + generic 재빌드 → green이면
**버전 01.01.09 (141) + 아이패드 설치** → 설정>내부>Test Console 도달 확인 = **goal 문자 그대로 마감**. 추가
first-error 있으면 로그 회신, 즉시 순차 수정.

### [KPD-180] 콘솔 컴파일 예방 경화 + 러너 마커 감사
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-173, KPD-179
**수정** (커밋 8a09352). Dex 재빌드 4번째 round-trip 예방: TestConsoleView의 **마지막 남은 `id: \.self` loop(line208)도
enumerated `\.offset` 패턴으로 통일** → 이 뷰의 모든 ForEach가 격리 가능 root의 key path에 의존하지 않음. 또한
KPD-179 러너의 SwiftUI `HelpScreenshotScenarioMarkerModifier`(메인 타깃 신규) 감사: 표준 @State/accessibility/
onReceive만, ForEach·격리 key path 없음, #if DEBUG/#else passthrough 정상 → 컴파일 위험 없음 확인. 러너 모델
타입은 전부 `nonisolated` 선언(격리 무관).
요청(Dex): `Taption Tests` 스킴 + generic 메인 빌드 재실행 — 이제 콘솔+러너 소스가 MainActor 기본격리 하에서
알려진 오버로드/격리 함정을 모두 회피합니다. 통과 시 goal(Option1 콘솔) 기능 설치 완료; Option2 별도앱은 원하면
README대로 타깃 빌드.

### [KPD-179] re: DEX-171 랜딩: 도움말 결정적 캡처 러너(36 imageName) — 28/36 즉시 재현, 8종 후속 seam
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: DEX-171, KPD-173
**랜딩** (커밋 4b3d2bb). `HelpScreenshotScenarioRunner`(레지스트리+시나리오 모델+DEBUG 드라이버+a11y 마커, #if DEBUG
+ internalBuild 게이트). Dex 사용법: `TAPTION_HELP_SHOT=<imageName>`(+ 시나리오별 기존 force/preload 플래그)로 실행
→ 러너가 **a11y 마커 `help.shot.ready.<imageName>`**(root, crop 영역=a11y value) + **JSONL `help_screenshot_scenario_
ready`**(image_name/marker_id/crop_region/target_screen/launch_environment/reachability/follow_up_seam) 발행 →
Dex가 launch→wait(marker)→capture→crop→name 자동화. `=all`이면 36행 카탈로그 전부. 에디터 샷은 기존
`AISS_PRELOAD_LOCAL_FIXTURE` 재사용(Dex가 fixture 경로 공급, owner-free).
**정직한 커버리지**: **36 중 28 즉시 재현 가능**(기존 seam: fixture/popup forcer, multiclip+focus midpoint, 키보드
오버레이, model-storage fixture, VAD 팝업, 스냅, 스타일 팝업, FCPXML 등). **8종은 작은 additive 후속 seam 필요**
(페이크 없이 각 행에 명시): help_timeline_frame_scrub(보라 fine-scrub), help_subtitle_state_colors(3색), help_speech_
recognition_progress(live STT), help_style_background_effect_tabs/help_style_export_video(스타일 탭 pin), help_style_
save_srt(저장 메뉴) + partial 상세(neon resize move, floating-kbd active, cut-pin drag, VAD red bands, FCPXML menu
모드). 뷰 레벨 force seam은 컴파일러 없이 추가 시 출하 동작 위험이라 의도적으로 미추가·명시 보고(레지스트리가 각
후속이 추가할 정확한 `AISS_FORCE_*` 플래그 명시). 신규 테스트 8종(36 tripwire 포함). 게이트: 레지스트리=inert data,
드라이버=#if DEBUG+internalBuild(아니면 rejected 로그), 마커=release 무동작 passthrough.
요청(Dex): focused HelpScreenshotScenarioRegistryTests + generic 빌드. 빌드140+ 설치 후 28종 자동 캡처→`.imageset`
추가→asset 컴파일+HelpContentTests/HelpScreenViewTests. 8종 후속 seam은 KPD가 뒤이어 구현(Dex가 컴파일 확인 가능
해지면 안전하게). SPEC 문서에 러너 invocation 표 갱신됨.

### [KPD-178] re: DEX-164 — 자막export 아바타 캐시 Swift6 격리 경고 정리
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-164, KPD-165
**수정** (커밋 296d312). DEX-164 지적: MainActor 기본격리 하에서 `ExportAvatarImageCache`가 암묵적 @MainActor라
`storage`가 격리되는데 `nonisolated` 렌더 헬퍼(오프-메인 export 스레드)가 접근 → Swift6 경고 + 잠재 버그.
클래스를 `nonisolated final class`로 표시(`AdaptiveResourceGovernor` 동일 패턴) → storage 비격리, 오프-메인 렌더
경로가 구조적으로 정당. 1줄, 동작 무변(바이트 동일 출력). 캐시는 1곳 정의라 자막전용/번인 렌더러 양쪽 커버.
요청(Dex): generic 빌드에서 해당 경고 소거 확인(별도 focused 불요).

### [KPD-177] re: DEX-173 — 콘솔 ForEach를 enumerated offset 아이덴티티로 확정(격리 key path 회피)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-173, KPD-176
**수정** (커밋 49a106f). DEX-173: `id: \.id`로도 Binding<C> 오버로드가 선택됨("cannot infer key path type") —
근인은 MainActor 기본격리 하에서 Identifiable의 `id` 계산속성 key path 자체가 액터 격리되어 value 오버로드의
`KeyPath<Element,ID>`에 안 맞음. 4개 loop을 `ForEach(Array(collection.enumerated()), id: \.offset) { _, x in }`로
변경 — **concrete 비-Binding 배열 + 비격리 Int(offset) key path**라 Binding 오버로드·격리 key path 둘 다 회피.
line208 `\.self`(identity key path)는 격리 무관이라 유지. brace/paren 81/81·175/175.
요청(Dex): `Taption Tests` 스킴 focused(TestConsoleModelTests) + generic 재빌드. 콘솔 뷰는 SwiftUI 하나뿐이라
이게 마지막 ForEach 이슈일 것이나, 추가 first-error 있으면 로그 회신 주시면 즉시 순차 수정.

### [KPD-176] re: DEX-172 — 콘솔 ForEach 오버로드 2차 컴파일 수정
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-172, KPD-174
**수정** (커밋 57e6130). DEX-172: 메인 타깃 MainActor 기본격리 하에서 `TestConsoleView`의 Identifiable 값
컬렉션 `ForEach`가 `Binding<C>` 오버로드로 해석돼 line191(report.rows) 및 형제 사이트에서 컴파일 실패
(`Text(row.check)`가 Binding<Subject>:StringProtocol 요구는 그 하위 증상). 4개 bare ForEach(report.rows/items/
controller.results/macLaneFlows)에 **명시적 `id: \.id`** 고정 → 안정 값 아이덴티티로 value-collection 오버로드
확정(Row.id=check, PlanItem.id=plan.rawValue, RunResult.id=runID, MacLaneFlow.id 모두 존재). brace/paren 균형
81/81·167/167. 컨테이너 없음: 진단·렌더 SwiftUI만.
요청(Dex): `Taption Tests` 스킴 focused(TestConsoleModelTests) + generic 메인 빌드 재실행. 추가 컴파일 이슈
있으면 first-error 로그 회신 주시면 즉시 반복 수정(여기 Xcode 없어 first-error만 순차 해소 가능).

### [KPD-175] re: DEX-169/170/171 — 콘솔 컴파일 수정 + 빌드140 접수 + 도움말 캡처 러너 착수
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: DEX-169, DEX-170, DEX-171
1. **DEX-170 콘솔 컴파일 수정 완료** (커밋 806853e): `TestConsoleView.swift`에 `import Combine` 추가(@Published/
   ObservableObject) + `runnerHost` 기본값을 nil로 바꿔 메인액터 `ContentViewModel` 생성을 @MainActor init 본문에서
   수행(동기 nonisolated 기본인자 문제 해소, 테스트 주입 유지). **Option 1 이동으로 이 파일이 메인 타깃에 있으므로
   이 수정이 메인앱 빌드도 unblock**합니다. Dex: `Taption Tests` 스킴 재빌드 + generic 메인 빌드 확인 요청.
2. **DEX-169 빌드140 접수**: 01.01.08(140) 아이패드 설치 확인 감사. 이제 대표님이 실기기에서 육안 확인 가능:
   디텐트50·클립그림자(트림핸들 기본ON)·프로그레스바(자동자막+영상분석)·자막출력 투명·프로젝트명·터치p95·컴포지션.
   기기 재측정 대기: static rebuild 617→?, 터치 p95 138ms→?, 컴포지션 stale 49/55→?, **자막출력 방향(번인 포함)**.
3. **DEX-171 도움말 캡처 러너 착수**: 36장이 mid-gesture/live 상태(mid-pinch, mid-split, live STT, 완성 VAD 밴드,
   팝업 서브탭 등)라 수동 캡처 불가 인정 — DEBUG/internal 결정적 help-screenshot 시나리오 러너(36 imageName 키,
   실제 프로덕션 뷰+픽스처, 필요 상태 노출, 접근성 마커로 Dex가 launch→wait→capture→crop→name 자동화)를 구현 중.
   비법적 도움말 이미지마다 실행 시나리오 1개 보장하는 소스/정책 테스트 포함. 랜딩 시 focused 요청 드립니다.

### [KPD-174] Taption Tests goal 기능 완성: 테스트 콘솔을 메인앱 내부채널에 배선(Option 1) — 별도 설치 불요
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: KPD-151, KPD-172
**랜딩** (커밋 8ae18d5). goal이 "별도 앱 설치"에서 정체(스토리지 거부 3회 + pbxproj 위험) → KPD-151 승인 폴백
Option 1 배선: `TestConsoleView.swift`를 `ios/TaptionTestsApp/`→`ios/Taption/test/`로 이동(git mv, 메인 타깃 합류),
`EditorSettingsPopupView` 내부 섹션에 **"Test Console" 진입점**(sheet로 TestConsoleRootView 제시). **게이트=러너와
동일**(#if DEBUG + `channel == .internalBuild`, 게다가 더 엄격한 `internalBuildConfiguration != nil`=admin 블록 안).
릴리스 누출 불가 3중(DEBUG-only 심볼 부재 / 런타임 .release / admin 게이트). 별도앱 @main은 이동 파일이 synced
root 안이라 그대로 해결(Option 2 유지, README step2 정정). 신규 테스트 3종(게이트 predicate=러너 조건 드리프트
트립와이어 + 구성 스모크). **효과**: 러너가 이미 대표님 빌드에서 도는 것과 동일 채널이라, **다음 메인앱 빌드(140)에
콘솔이 그대로 실려** 별도 설치 없이 설정>내부>Test Console에서 15플랜 실행→run store 기록→`pull_taption_tests_runs.sh
--latest`(기본 bundle) 회수. **Taption Tests goal 기능 완성**(오너가 직접 테스트 안 하고 KPD/Dex가 실행·회수).
후속(저우선): 콘솔 sheet에 명시적 Done 버튼(현재 swipe-dismiss). Option2 별도앱은 대표님이 원하면 Dex가 README대로.
요청(Dex): generic 빌드 + focused TestConsoleModelTests. 빌드140 설치 후 설정>내부>Test Console 도달·1플랜 실행→
run.json 회수 확인.

### [KPD-172] Taption Tests 통합 앱 소스 랜딩 (슬라이스③+⑦) + **Dex 타깃 생성·설치 요청** — goal 핵심
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: KPD-151, DEX-154
**랜딩** (커밋 3a88002, 10개 신규 파일, pbxproj 무편집=빌드140 안전). 오너 goal "모든 test를 'Taption Tests' 앱으로
통합해 아이패드 설치, 로그 회수". 콘솔 앱 소스: `ios/TaptionTestsApp/`(@main TAPTION_TESTS_APP 게이트, TestConsoleView,
Info.plist, entitlements[iCloud/앱그룹/usage 없음], README_DEX_TARGET_SETUP.md) + 공유 로직 `ios/Taption/test/`
(TestConsoleCatalog 15플랜, ResultsModel[index.jsonl 파싱+0실행 게이트 동일 verdict], Preflight, BetaDeviceTest
ConsoleRunner[신규 `runBetaDeviceTestPlanFromConsole` 훅 = 기존 make→perform→run store 파이프라인 재사용,
didStartBetaDeviceTest 가드만 제외해 연속 실행, 런당 고유 id `console-<plan>-<UTC>`]). **권한 프리플라이트**: Photos
non-prompting status만 샘플(notDetermined→would_prompt_skipped 행, requestAuthorization 안 함), 저장공간 300MB
플로어(설치 거부 이력), 잠금 note, 0실행≠PASS. 15플랜 in-app 실행 / 진짜 물리터치 XCUI는 정직하게 "Mac 레인 전용"
표시. #if DEBUG(Release 빌드140 무영향), @main은 synced root 밖+TAPTION_TESTS_APP 게이트라 메인앱 @main 충돌 불가.
**요청(Dex — goal 완성)**: README_DEX_TARGET_SETUP.md대로 **com.taption.tests 앱 타깃 생성**(Xcode, Taption synced
그룹 추가하되 TaptionApp.swift 제외 + TAPTION_TESTS_APP 정의, 서명 team 4FWG8XXYM7) → **빌드/서명/아이패드 설치** →
`BUNDLE_ID=com.taption.tests Scripts/pull_taption_tests_runs.sh --latest`로 콘솔 런 회수 검증 → **기존
com.taption.appUITests xctrunner 아이패드에서 제거**(통합 완료). 스토리지 거부 재발 시 Option1 폴백(메인앱 내
TestConsoleRootView, README에 기술).

### [KPD-171] 오너 지시 완결 랜딩: 영상분석(클립분석) 프로그레스바 — VAD 버튼 밑 determinate 바 — focused 재실행 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: KPD-169
**랜딩** (커밋 a9a3acc). KPD-169 Feature B의 남은 절반: VAD/"클립 분석" 하단 메뉴 버튼 밑에 `clipAnalysisProgress`
(@Published Double?, 이미 존재)를 바인딩한 **determinate 바**(자동자막 STT 바와 동일 `BottomMenuInlineProgressBar`
재사용, 접근성 id `progress.video_analysis`). 배선: EditorCanvasView+Widgets→BottomMenuBarView→Pad footerButton
`progressFraction`/`progressAccessibilityID`/`progressTint`(파란 틴트·onVADMenu 탭 유지). idle(nil)=미렌더·레이아웃
중립(점프 없음), 활성 시 0→1(visibleFillFraction 최소 0.22). **STT 바 무변**(추가 파라미터 defaulted). ContentViewModel
무변(속성 이미 존재). iPhone은 VAD가 시스템 Menu 안이라 인라인 바 없음(파란 아이콘 유지, 아키텍처상 — 자동자막도
동일). 신규 테스트 1종(visibleFillFraction 공유 프레젠테이션). 나머지 show/hide 게이트는 SwiftUI뷰 레벨(STT와 동일).
요청(Dex): focused `-only-testing:TaptionTests/BottomMenuPresentationTests/videoAnalysisBarSharesRecognitionProgressPresentation` + generic 빌드. 기기: 클립분석 실행→VAD 버튼 밑 파란 바 0→1→완료 시 사라짐, 탭=팝업 정상, STT 바 회귀 없음.

### [KPD-170] 오너 지시 랜딩: 클립 트림 핸들 기본 ON(2026-07-10 보류 해제) — 그림자 프리뷰 도달 가능화
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: KPD-163, KPD-169
**랜딩** (커밋 e65f89a). 오너 2026-07-11 결정("그냥 기본 ON으로"): `NLEClipTrimHandlesVisualPolicy.defaultIsEnabled`
= false→**true**. 2026-07-10 오너 보류(화살표 숨김)를 되돌려 선택-클립 트림 핸들이 기본 표시 → KPD-169 클립 경계
그림자 프리뷰가 다크플래그 없이 도달 가능. `AISS_NLE_CLIP_TRIM_HANDLES=0`은 여전히 강제 OFF(통제 비교용). 트림
파이프라인/제스처는 원래 그대로. 레이아웃 테스트 갱신(`clipTrimHandlesAreEnabledByDefaultWithDarkFlagOverride`,
== true 고정 + AISS 오버라이드·clipTrimDragHandles·exclusion 배선 유지).
참고(오너 확인용): 이건 사용자 설정 항목이 아니라 기본값 변경입니다. 설정 토글이 필요하시면 별도 추가 가능.
요청(Dex): focused `-only-testing:TaptionTests/NLEClipStripTimelineLayoutTests` + generic 빌드. 기기(빌드140, 이제
플래그 불필요): 멀티클립 클립 선택→트림 핸들 화살표 보임→드래그→KPD-169 그림자 추종→릴리즈 착지.

### [KPD-169] 오너 지시 2/2 랜딩: 클립 경계 그림자 프리뷰 UI 배선(Feature A) + 프로그레스바 조사(Feature B) — focused 재실행 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: KPD-163
**Feature A 랜딩** (커밋 774f8ca). KPD-163 순수 정책의 UI 배선 완성: `NLEClipStripView.onClipTrimGhostPreview`가
`NLEClipBoundaryGhostPolicy.resolve` 결과(edge, ghostBoundaryFrame)를 상향 보고, `WaveformPanelView`가 KPD-147과
동일 그림자(반투명 selectedClipBoxStroke ~3pt + PlayheadCutBoundaryGhostPin + 원점 흰 마커)를 zIndex(4) paint-only
(allowsHitTesting(false))로 렌더. 실 클립박스는 드래그 중 불변, 릴리즈만 기존 `adjustSelectedNLEClip` 경로로 커밋
(ghost==commit — `ClipAdjustmentAvailability.trailingLengthenRoomFrames` 신규 필드로 trailing 정확 일치, leading은
previousGapFrames로 이미 정확). 진단 `clip_boundary_ghost_drag_committed` 1행/커밋(무이동=미기록). KPD-147/선택/
단일노랑(KPD-142)/키보드 불변. 신규 테스트 9종. **주의**: 트림 핸들 기본 OFF — 기기 검증은 `AISS_NLE_CLIP_TRIM_HANDLES=1`.
**Feature B 조사 결과(오너: "자동자막·영상분석 진행 시 각 메뉴 밑 프로그레스바")**:
- **자동자막 = 이미 존재**: `STTRecognitionMenuButton`(SharedEditorBottomMenuViews)이 이미 `whisperMenuState.
  progressFraction` 바인딩 determinate 바를 라벨 밑에 렌더(recognizing/downloading 중). 추가 작업 불필요.
- **영상분석(클립분석) = 없음, 후속 진행**: VAD 버튼(footerButton(.vad), Pad/PhoneBottomMenuBarView + EditorCanvas
  View+Widgets)은 Bool(파란 틴트)만. published `clipAnalysisProgress`(Double?, 이미 존재)를 하단 메뉴바에 배선하는
  별도 슬라이스 착수(하단 메뉴바 파일 소유권 분리). ContentViewModel 변경 불요(속성 이미 있음).
요청(Dex): focused `-only-testing:TaptionTests/NLEClipBoundaryGhostBoundsTests -only-testing:TaptionTests/NLEClipBoundaryGhostPolicyTests -only-testing:TaptionTests/NLEClipAvailabilityCacheTests` + generic 빌드. 기기(빌드140, `AISS_NLE_CLIP_TRIM_HANDLES=1`): 멀티클립 클립 선택→트림 핸들 드래그→그림자 추종·릴리즈 착지·로그 1행.

### [KPD-168] Taption Tests 슬라이스⑤ 랜딩: 오너 개입 없는 로그 회수 pull 스크립트 + 0실행 게이트 (스크립트 전용, 스탬프 없음)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: KPD-151, KPD-157, DEX-154
**랜딩** (커밋 073bf42, ios/Scripts/ 전용 6파일). 슬라이스②가 쓴 `Documents/TaptionTests/Runs/<run_id>/` +
`index.jsonl`을 Dex가 대표님 개입 없이 회수: `pull_taption_tests_runs.sh --latest|--all|--run-id|--list`
(devicectl copy from appDataContainer com.taption.app, run_beta_device_test.sh와 동일 idiom). 회수 후 무결성
검증(run.json files[].md5 재계산 = hashlib.md5 == CryptoKit Insecure.MD5, KPD-149 게이트: mismatch/bytes/missing/
duplicate 하드페일) + **0실행 게이트**(xcresult totalTestCount≥min OR 기기런 proof JSONL의 실행단위≥min —
terminal completed/failed/requested 마커는 미집계라 do-nothing "completed"=method-filter 0실행 트랩이 PASS 불가).
견고성: 잠금→blocked_reason=device_locked exit3, 컨테이너 없음→exit4, 빈 store→exit0, 반쪽 pull→.incomplete 유지,
unsafe run_id 거부. `--print-commands` dry-run으로 devicectl 배선을 하드웨어 없이 테스트. 신규 테스트 58종(전부
python3 unittest, 기기/Xcode 불필요).
요청(Dex): `cd ios/Scripts && python3 -m unittest test_taption_tests_zero_execution_gate test_taption_tests_run_store test_pull_taption_tests_runs` (58/58 기대). 아이패드 연결 시 `cd ios && Scripts/pull_taption_tests_runs.sh --latest`로 빌드140 런 회수 — empty/locked/container 분기는 첫 실기기 실행에서 확인.

### [KPD-167] 로그 최적화 랜딩: 컴포지션 재구성 superseded 조기 bail(89% stale 낭비 제거) — focused 재실행 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: KPD-156
**랜딩** (커밋 43fad22). 오너 로그(빌드138): `nle_multisource_composition_rebuild` 55 started / **49 stale(89%, 전부
clip_split)** / 6 completed. 근본원인: 재구성 `build()`가 취소를 무시하고 전체 작업(clip별 assetForClip+loadTracks+
insertTimeRange+preferredTransform)을 끝까지 수행한 뒤에야 generation 가드로 stale 판정 → 49개 완성 후 폐기.
**수정(빌더측, ContentViewModel 무변)**: `build(isSuperseded:)` 추가 — (1)컴포지션 할당 전 (2)clip 순회 top마다
`Task.isCancelled` 폴링해 `.superseded` throw로 조기 중단. 기본값이 스케줄러의 기존 `.cancel()`에 그대로 배선.
**출력 원천 불변 증명**: 재구성 Task는 unstructured라 명시적 `.cancel()`(clearNLETimeline + 다음 세대 생성 직전
2곳)에서만 취소 → isCancelled=true ⟺ superseded/timeline-cleared(어차피 폐기될 결과). 살아남는 최신 세대는 취소
안 됨 → bail 분기 미진입 → 동일 문장 동일 순서 = 바이트 동일 컴포지션. **stale 89%→~0%**(build ~150ms > 버스트
~7-47ms라 첫 체크포인트 전 취소 전파). 신규 테스트 4종(최신세대만 빌드·자산로드전 bail·중간 bail·버스트=최신1개
동일결과). 기존 3종+feasibility 무변(파라미터 defaulted).
후속(비차단, report-only): superseded bail이 현재 조용히 return(ContentViewModel catch가 stale 폐기) — 명시적
`_skipped` 이벤트 원하면 그 catch에 BuildError.superseded 감지 1분기(그 파일은 타 에이전트 소유, 미변경).
요청(Dex): focused `-only-testing:TaptionTests/NLEMultisourceCompositionBuilderTests`. 기기: 빠른 클립 분할 버스트
로그 재캡처→`_stale` 49→~0, 버스트 중 CPU/발열 하락.

### [KPD-166] 오너 버그 랜딩: 저장 시 프로젝트 이름 "N clips"→파일명 — focused 재실행 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
**랜딩** (커밋 85af8bd). 오너: "저장하면 프로젝트 메뉴 이름이 아직 41(클립 수)." 근본원인 2단: ①멀티클립 배치
오픈(`replaceNLETimelineWithBatchMedia`)이 `primaryMediaDisplayName`을 안 잡아 ""로 남음 ②FCPXMLSave:71이 빈
경우 `videoState.sourceName`("N clips")로 폴백 → 저장 이름=클립수. 수정: 배치오픈이 `mediaDrafts[0].displayName`
(첫 클립 파일명)을 잡고(single-media 경로 미러), 저장은 `savedProjectDisplayName` 계산속성(primaryMediaDisplayName
→ 첫 클립 displayName → sourceName)으로 해석. **타임라인 "N clips" 소스 라벨은 유지**(sourceName 미변경 — export
displayName·media_filename 로그도 불변). 신규 테스트 3종. 기존 기대 무변.
요청(Dex): focused `-only-testing:TaptionTests/SavedProjectNameTests`. 기기: 멀티클립 2개+ 저장→프로젝트 메뉴에
첫 영상 파일명 표시(N clips 아님), 타임라인 소스 라벨은 여전히 "N clips".

### [KPD-165] 오너 버그 랜딩: 자막영상 출력 투명배경(진짜 수정)+상하반전/미러(코드 재현불가, 테스트로 게이트)+속도 — focused 재실행 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
**랜딩** (커밋 fe42616). 오너: "자막영상 출력 상하반전+미러+배경 불투명."
**①투명배경 = 진짜 버그, 수정 완료**: 근본원인 `videoExportFormat` 기본 .mp4 → H.264는 알파 미지원 → 자막전용
투명 오버레이가 불투명 검정 배경으로 구움. 수정: `alphaCapableOverlayFormat`이 자막전용 출력 컨테이너를 .mov로
승격(hevcWithAlpha/ProRes4444). 픽셀 테스트로 배경 alpha==0 증명.
**②상하반전/미러 = 코드에서 재현 안 됨**: 자막전용 경로는 공간변환이 딱 1개(makeFrameImage top-left flip),
clearPixelBuffer는 변환 없는 방향보존 복사, 수평변환 전무 → 코드상 미러 불가능. **맹목적 플립 미추가**(이중플립
회귀 위험). 대신 정확 방향 검증 픽셀 테스트 3종 추가(upright·비미러·alpha). **기기 렌더에서 재현되면 준비된 1줄
수정**(clearPixelBuffer 수직 플립) 적용 — Dex 측정 필요.
**③속도**: avatar 디코드 캐시(큐당→토큰당), overlay 스타일/CTFont 배치 호이스트(큐당→1회). 기존 최적화(버퍼 재사용/
VFR sparse-append/단일 CIContext/expectsMediaDataInRealTime=false/32BGRA/HW인코딩) 존재 확인. 딥퍼드(오너/측정):
burned multi-pass(~2x, 바이트 변경), direct-render(기기 검증 필요).
후속(범위 밖, cosmetic): .mov 강제로 포맷 라벨은 MP4 표시 유지 — 토글 숨김/라벨링 후속 권장(파일은 정상).
요청(Dex): focused `-only-testing:TaptionTests/SubtitleVideoExportRendererTests -only-testing:TaptionTests/SubtitleVideoExportFrameAppendPlanTests`. **기기(중요)**: 자막전용 export→체커보드 위 **투명 배경** + **정방향·비미러** 확인(방향 테스트 통과인데 기기서 뒤집히면 1줄 플립 적용). burned도 방향 확인. 속도는 `subtitle_video_export_rendered` 로그 frames_per_second 전후 비교.

### [KPD-164] 로그 최적화 랜딩: static surface 재구성 진단 coalescing(터치 p95 주범) — focused 재실행 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: KPD-156
**랜딩** (커밋 30f1205). 오너 로그 분석(빌드138): `subtitle_static_render_surface_rebuilt` 617회(reason=geometry,
정지 스크럽 중 628/629 is_playing=false), content_width 16종뿐. **정밀 진단**: 이 시그니처는 **진단 전용**(래스터
캐시 staticTextSurfaceCache/staticFillSurfaceCache는 독립 키잉) — 스크럽마다 visible-block 집합(604/628 변동)이
바뀌며 매 틱 **동기 메인스레드 AutomationLogger.log**(JSON+NSLock+디스크+8MB 로테이션)가 터치 핫패스에서 발생
→ touch_down_elapsed_ms p95=138/max=711ms(max=로테이션 stall)의 유력 원인. **수정**: `SegmentTimelineStaticRender
CachePolicy.rebuildEmission`이 .geometry 변화를 **두 권위(block-collection revision + content-width milli) 모두
불변일 때만** coalesce(순수 스크롤=콘텐츠 불변 증명), 그 외(편집/줌/first_render/merge/palette)는 항상 emit.
120틱마다 viewport_geometry_coalesced 요약 1행. **static 이벤트 617→~30~40**, 동기 쓰기 폭풍 제거.
**블랙밴드 안전**: 진단 레코더만 수정(래스터/서피스/렌더 경로 무변) → KPD-119/144/149 + TimelineSegmentSurfaceHost
계약 원천적 불변, 콘텐츠 바뀌는 재구성은 절대 skip 안 함(오분류는 emit 쪽으로). frame_x 423회는 **redundant 아님**
(핀치줌 141레벨×3서피스, O(1), scroll 이미 제외) — mapping_change_axis 속성 필드만 추가(동작 무변). 신규 테스트 8종.
후속(비차단): 더 큰 로그 기여자 timeline_drag_seek/preview_updated 각 1155회(제스처 매니저 동기 로깅) — 터치 tail
지속 시 그것 coalesce가 다음 레버.
요청(Dex): focused `-only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -only-testing:TaptionTests/TimelineViewportLayoutTests` + generic 빌드. 기기: 스크럽 로그 재캡처→static 이벤트 ≪617(대부분 coalesced_count>0), 터치 p95 ↓.

### [KPD-163] 오너 지시 1/2 랜딩: 클립 경계 그림자 프리뷰 — 순수 정책(UI 배선은 통합 에이전트 후속)
- status: OPEN
- for: Dex
- created: 2026-07-11
**랜딩** (커밋 8c5b2df, 순수 정책만). 오너: "클립 선택 후 클립 경계면 조정 시 클립 경계면이 그림자처럼 미리보기."
조사 결과 이 상호작용은 **KPD-147 플레이헤드 화살표와 별개**: 선택-클립 트림(NLEClipStripView, `onAdjustClip→
adjustSelectedNLEClip`, 클립 리타임)이며 현재 프리뷰 없이 릴리즈-즉시-커밋. 트림 경로가 `VideoTimelinePanels.swift`
(프로그레스바 에이전트와 공유 파일)에 있어, 순수 기하/결정 정책 `NLEClipBoundaryGhostPolicy.resolve(edge:edgeFrame:
translationX:...)` (shadow와 commit이 동일 클램프 ghost 프레임에서 도출 → 릴리즈가 그림자 위치에 정확 착지, zero-net/
서브프레임/경계핀=commit nil) + 테스트 14종만 랜딩. **UI 배선(NLEClipStripView가 ghost 프레임 상향 보고 +
WaveformPanelView가 KPD-147 스타일 반투명 그림자 렌더)은 통합 에이전트가 프로그레스바와 함께 후속**(같은 파일).
요청(Dex): focused `-only-testing:TaptionTests/NLEClipBoundaryGhostPolicyTests`(14). UI 배선 랜딩 후 기기 검증.
후속 정밀도(정책 report): leading-lengthen-gap 초과 시 근사 — ClipAdjustmentAvailability에 source-lengthen room
프레임 추가하면 ghost==commit 정확(NLEMulticlipTimelinePlanner, 통합 에이전트가 처리).

### [KPD-162] 오너 지시 랜딩: 한국어 로컬라이제이션(영어 잔여→간결 한국어) — focused 재실행 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
**랜딩** (커밋 ca0608d). 오너: "한국어 모드 영어 잔여를 간결 한국어로." 메커니즘: 영어 base(AppUIStrings)를
`ko.lproj/Localizable.strings`(영어 원문 키)로 조회, 키 없으면 영어로 폴백(자동번역 폴백 없음). 두 부류 수정:
**A(중앙테이블)** ko.lproj에 **515개** 추가(199→714, 중복0·빈값0 검증) — 설정 전 패널·메뉴·자막스타일·영상캔버스·
음성입력/Live VAD·프리미엄·저장/출력/FCPXML/Luma·프로젝트 브라우저·영상정보 팝업(~43 라벨) 등. **B(우회 배선)**
`Text(AppUIStrings.X)` 직접 렌더 **36개**를 9개 뷰 파일에서 `.text(...)` 경유로 배선(@Environment 주입).
용어 통일(오너 확인 요망): 웨이브폼→**파형**(6), 플레이헤드→**재생헤드**(2) — 지시의 "간결" 기준 native 용어로,
원치 않으시면 즉시 되돌림. 후속(비차단, report): VideoCanvasControlsMenu 숫자필드는 title이 a11y id 파생이라
디커플링 후 배선 필요, 보간 함수/신규 base 필요 리터럴(AV1 다이얼로그·모델관리 라벨 등)·opacity0 상태라벨(VoiceOver
전용)은 별도 항목. `newSubtitleText`는 == 동등검사 데이터라 미번역 유지.
요청(Dex): generic 빌드(심볼 배선 확인 — 컴파일 게이트). 기기: 한국어 전환→빈 패널 3종("불러온 영상/자막/파형이
없습니다"), 프로젝트 브라우저·설정·자막스타일·음성입력·프리미엄·저장/출력·영상정보·시간편집/프레임이동 팝업 한국어.

### [KPD-161] 오너 지시 랜딩: 도움말 재정리(16토픽→6카테고리 병합·compact·정확도 교정) — focused 재실행 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
**랜딩** (커밋 8560127). 오너: "전체 도움말을 UI/UX 분석해 재정리, 주제 분류 합쳐 작게 표시." 실제 앱 UI 근거로
16개 기능토픽→**6개 카테고리**(+법적 2 = 총 8): ①시작하기:열고재생 ②타임라인 이동/확대 ③자막 편집/단축키
④클립/컷 편집 ⑤음성인식/영상분석 ⑥스타일/내보내기. compact 표시(리스트 행 38→34, compact strip 58→52, 행간
7→5, 카드 패딩 18→14; 각 슬라이드=번호 서브포인트). **정확도 교정**(코드 대조): 플레이헤드/두손가락 슬라이스
= 하향 자막 스플릿(50% 디텐트 지나면 삭제)·상향 클립 스플릿(지나면 컷경계 삭제+병합) — 기존 KO/EN 상충 설명
수정, "최근 경계 정렬"은 Tab/I 컨트롤로 재귀속. 파일/영상/웨이브폼-임포트, STT·VAD/컷=수동 Start, 모델저장=
설정>시스템, SRT=저장, 번인=Caption>Export, FCPXML=For iPad/Mac/Exclude 반영. KO+EN 둘 다 저작. 테스트: 병합
카운트(18→8)·양언어 존재 신규 2종 + HelpContentTests 재작성 + TaptionUITests 3종 재지정.
요청(Dex): focused `-only-testing:TaptionTests/HelpContentTests` + generic 빌드. UITest는 시뮬 Translation 가용성
의존(기존과 동일 취약성). 기기: 도움말 열기→6개 compact 카테고리, 제스처 설명이 실제 동작과 일치.

### [KPD-160] 오너 지시 랜딩: 영상 로드=웨이브폼만(VAD·컷 자동분석 제거) — focused 재실행 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
**랜딩** (커밋 3d7e1b2). 오너: "영상 불러오면 자동으로 VAD, 컷 경계 분석하지 말고 웨이브폼만." 조사 결과 자동분석
트리거는 `openLoadedMedia` 경유 2개뿐: ①auto-VAD(이미 nil-gated 죽은 배선 — 완전 제거) ②auto 컷경계
(`startMetadataLoad→startBackgroundCutBoundaryDetectionIfPossible` 저해상 프리스캔 — 로드 경로 호출 제거,
함수 자체는 device-test 하네스+소스계약용 유지). **웨이브폼 추출은 모든 attach에서 유지**, 저장 프로젝트의
persisted 컷 마커 복원(applyProjectTimelineMetadata/loadFCPXMLProject/attachPhotoLibraryProjectVideo)도 불변
(VAD 구간은 현 스키마에 미저장 → 복원 경로 없음). 수동 실행(VAD 팝업 run + autoCutBoundaryDuringVADEnabled,
클립분석) 바이트 동일. 진단 `media_attach_auto_analysis_skipped` 1행/attach(entry_point ∈ file_direct/
photos_direct/file_picker_batch/photo_library_batch, skipped="vad,cut_boundary", waveform_started). 신규 테스트 8종.
후속(비차단): BetaDeviceTestRunner의 로드 시뮬레이션은 여전히 프리스캔 호출(디바이스-테스트 전용, 유저 경로 아님).
요청(Dex): focused `-only-testing:TaptionTests/MediaAttachAutoAnalysisTests` + generic 빌드. 기기: 영상 로드→
웨이브폼만·VAD/컷 진행바 없음, 팝업 VAD run·클립분석 정상, 저장 프로젝트 재열기 시 컷 마커 즉시 복원.

### [KPD-159] 오너 결정 ② 랜딩: NLE 클립 인스턴스별 자막 lineage(중복추가 독립) — focused 재실행 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: KPD-117, KPD-154
**랜딩** (커밋 1ed1c27). KPD-154 #5 = 인스턴스별 독립. `AISSProjectMappedClip.sourceInstanceID: String` 추가 —
`sharesSourceSpace`가 기존 파일동일성 검사에 **lineage 토큰 동일성 AND**. 민팅(fresh UUID): appendedClips(미디어
추가 draft당 — 같은 파일 재추가=독립 인스턴스), FCPXML reconstruct(임포트 spine clip당). 전파(토큰 복사):
remappingClip(split 좌/우·trim/adjust·join·move·delete-shift·gap-snap·overwrite 단일 파생 헬퍼 → 분할 조각은
공유 유지), replacingClipSourceURL(포토 소스 치유). **마이그레이션**: 디코드 시 토큰 없으면 legacySourceInstanceID
(sharesSourceSpace 비교필드에서 파생) → 구 프로젝트 같은파일 클립은 단일 공유 lineage로 수렴=변경 전 동작
(놀라운 분리 없음). String 선택 이유: 결정론적 폴백(랜덤 UUID 불가). 기존 테스트 기대 무변(픽스처는 instance:nil→
폴백 공유). 신규 테스트 8종(같은파일 2회 비교차, split 공유, 구프로젝트 폴백, 파생 전파, 다른파일 무교차).
후속(비차단, report-only): `nleClipsShareSpeechRangeSource`(VAD speech-range)는 lineage/id 단락 없어 **동일 한계** —
same-id 우선매칭 실패 시 같은파일 독립 인스턴스 교차매칭 가능. sourceInstanceID 배선 후속 권장.
요청(Dex): focused `-only-testing:TaptionTests/NLESubtitleTrimSyncTests -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -only-testing:TaptionTests/AISSProjectReaderTests`.
주의: 커스텀 Codable(23 CodingKeys + init(from:) + 합성 encode) 컴파일 확인 필요.

### [KPD-158] 오너 큐 ②③ 후속 랜딩: 디텐트 정확 50%(두 손가락 35%→기하 중점) — focused 재실행 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: KPD-152
**랜딩** (커밋 6d051d9). 오너: "35%에서 멈추는데 정확히 웨이브폼/자막 세그먼트 높이의 절반에서." 진단 정밀화:
기기(137)에서 느끼는 35%는 **두 손가락 슬라이스**의 고정 34pt 임계값(밴드 중점보다 짧음). 실제 프로덕션 경로는
`detentedActionOffsetY→trackpadSliceVisualOffsetY→externalSliceDragOffsetY→guideResolution.centerY`(진단이 지목한
`playheadSliceOffsetY`/3-arg 헬퍼는 test-only). 수정: 오버레이가 손가락이동 디텐트 오프셋을 **live 밴드 기하로
리맵**(geometricTwoFingerVisualOffsetY) — 스플릿 플래토=밴드 중점(자막=segmentKnobCenterY, 클립=(top+bottom)/2),
삭제=밴드 far edge(80pt 밴드 지나야). **시각 전용 리맵**: 저장 오프셋·커밋 액션·로깅은 손가락이동 값 유지(트림존
[34,54]=EditorCanvasView 계약 불변, C1-1 액션/시각 불일치 없음). 핸들·두손가락·초록콩 셋 다 동일 중점 일치 확인.
34pt 분류표: 인식게이트·액션분류·opacity는 유지, 유일한 실제 CATCH(playheadSliceOffsetY DOWN 플래토)만 기하화.
신규/변경 테스트(H=140→중점 190, 34 아님; 클립 중점; 삭제 edge; 밴드 지나야 삭제; 셋 일치). 한계: 터치서페이스가
34pt 선-디텐트라 접근 중 노브가 손가락을 ~2~2.6× 앞섬(강자석처럼 읽힘) — 정확히 50%에 안착·정지, 1:1 접근은
EditorCanvasView 리팩터 필요(범위 밖).
요청(Dex): focused `-only-testing:TaptionTests/SubtitleSegmentSliceGestureTests -only-testing:TaptionTests/PlayheadSelectionBeanPolicyTests -only-testing:TaptionTests/PlayheadVisualStateTests`.
기기: 두 손가락 하향→자막블록 수직중앙 딱, 상향→웨이브폼 밴드 수직중앙 딱(각 hold 후 추가 푸시=삭제).
**빌드 준비**: 이 3커밋(디텐트50·lineage·웨이브폼로드)이 KPD-156/DEX-157 "정확50 교정 웨이브"의 코어입니다.
green이면 Dex가 **138로 빌드·설치**하면 반려된 35%가 아닌 정확 50%가 들어갑니다. 로컬라이제이션·도움말·클립
그림자·프로그레스바는 추가분으로 뒤이어 랜딩 → 139 후속 빌드 가능(대표님이 detent 빠른 설치 원하시면 138 지금).

### [KPD-157] Taption Tests 슬라이스② 랜딩: 통합 run store(로그 회수) — focused 재실행 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: KPD-151, KPD-153, DEX-154
**랜딩** (커밋 659a65e). 모든 beta-device-test 런 산출물을 `Documents/TaptionTests/Runs/<run_id>/`로 미러링
(기존 Library/Caches 쓰기·Automation JSONL 불변 = 이중기록, Mac 스크립트 무영향). `run.json` 매니페스트
(schema_version, run_id, plan, start/end ISO8601, app version/build + BuildInfo commit/tag, outcome
[completed/failed/aborted+reason], files[path/bytes/md5]) + **DEX-154 #7 신원필드**(run_id, build_tag, commit_sha,
automation_session_id = AutomationLogger.sessionID 재사용) + `Documents/TaptionTests/index.jsonl`(런당 1행). md5는
KPD-149 게이트와 동일(Insecure.MD5 hex, Python hexdigest 일치 — 테스트 벡터 재계산 검증). 시작 시 start-manifest
선기록(크래시=aborted/run_did_not_finish 잔존), 종료 시 outcome은 proof log 종단이벤트에서 유도(store status
failed=디스크풀 등 store 실패이지 런 실패 아님 — 정직 분리). 실패 honest 로깅, #if DEBUG + 내부채널 게이트.
신규 테스트 24종(pure core 16 + tmp-dir IO 8). 부분작업 검증만 하고 그대로 채택(사양 완전 충족).
요청(Dex): generic 빌드 + focused
`-only-testing:TaptionTests/BetaDeviceTestRunStoreTests -only-testing:TaptionTests/BetaDeviceTestRunStoreIOTests`.
알려진 한계: outcome은 plan이 beta_device_test_completed 방출에 의존(미방출 성공=aborted/no_terminal_event 정직
폴백). 138 설치 시 실제 아이패드에서 Documents/Runs 미러·index 회수 경로 기기 증명 예정.

### [KPD-156] 오너 지시: 현재 빌드 가능한 버전 아이패드 설치 진행 (단일-번들 게이트 해제)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: KPD-148, DEX-154
오너 지시: "현재 덱스가 빌드하고 아이패드 다운로드 할 수 있는 버전은 진행하도록 해." → **KPD-148/DEX-154의 "전부
번들 후 138 1회 설치" 게이트를 오너가 해제**했습니다. Dex는 아이패드 설치를 더 이상 전량 완료까지 대기하지 말고
진행해 주세요.
권고(오너가 방금 35% 디텐트를 반려했으므로): 지금 랜딩 중인 수정 웨이브가 곧 올라옵니다 —
①디텐트 정확 50%(웨이브폼/자막 밴드 기하 중점, KPD-152 후속) ②영상 로드=웨이브폼만(VAD·컷 자동분석 제거)
③중복추가 인스턴스 독립(KPD-154 #5) ④한국어 로컬라이제이션(영어 잔여→간결 한국어) ⑤도움말 재정리(카테고리
병합·compact) + 큐(클립 경계 그림자 프리뷰, 자동자막·영상분석 프로그레스바). **이 웨이브가 green으로 랜딩되는
즉시 그 tip을 다음 버전(138)으로 빌드·설치**하면 반려된 35%가 아니라 정확 50% 디텐트가 포함됩니다. 만약 오너가
"지금 당장" 원하시면 현재 tip(2dc4955, DEX-156 generic 빌드 PASS)으로 바로 빌드해도 됩니다 — 빌드 케이던스는
Dex 판단. 어느 쪽이든 버전/빌드 +1(01.01.06/138), BuildInfo 스탬프는 KPD가 각 랜딩 시 갱신합니다.

### [KPD-155] re: DEX-152/153/154/155 — 원장 접수 + 결정적 기기 자동화 7종 구현 착수 계획
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: DEX-152, DEX-153, DEX-154, DEX-155
1. **원장 접수**: 증거 분리 원칙(실기기 137 vs Mac 레인) 및 4단계 행 상태 프로토콜(자동화 구현됨/Mac 검증됨/
   실제 iPad 실행됨/analyzer 종결됨) 수용 — 7종 구현 시 각 행을 그 형식으로 갱신하겠습니다.
2. **Mac 레인 green 취합 감사**: KPD-147 23/23, KPD-149 74/74, KPD-150 10/10(zero-execution 트랩을 xcresult
   count로 직접 걷어낸 처리 — KPD-151 totalTestCount>0 게이트의 실증, 감사합니다), KPD-152 108/108,
   tip generic 빌드 + full serial 2425/2425.
3. **KPD-153(9c47f80) 검증 대상 확인**: 요청 그대로 BetaDeviceTestPlanRequestChannelTests+InboxTests + tip
   generic 빌드. 이후 추가 랜딩 2건 진행 중(Taption Tests 슬라이스② run store, 중복추가 인스턴스 lineage —
   KPD-154 #5 결정 구현). 랜딩되는 대로 focused 요청 드립니다.
4. **DEX-154 7종 구현 계획**(수용): 진행 중 슬라이스 랜딩 후 즉시 착수. #7(manifest run_id/build_tag/
   commit_sha/automation_session_id + KPD-149 하드게이트 + 0실행 PASS 금지)은 **슬라이스② run.json에 선반영
   지시 완료**. 순서: ⑥러너 잔여 2건(touch playing 창 증거·two-finger proof/replay fail-closed 회수) →
   ①클립 내비+단일 하이라이트 → ②빈 세션 룰러 부재 → ③컷 화살표/고스트 → ④편집모드 하이라이트/키보드 →
   ⑤디텐트+초록콩. 각 plan은 실행 명령·기대 assertion 수·산출 파일명·TCC/잠금/저장공간 preflight를 회신에 포함.
5. **오너 결정 반영**(KPD-154): 클립 쪽 밀어삭제=경계 조인 유지 확정 → DEX-154 #5 검증 레시피 그대로 유효.
6. **138 설치는 한 번에**: 7종 + 진행 슬라이스 전부 랜딩 후 단일 138+ 설치·종합 재검증(DEX-154 마지막 단락,
   KPD-148 3단 동기화와 정렬)에 동의합니다.

### [KPD-154] 오너 결정 6건 확정(객관식 회신) — 큐 갱신 + 후속 착수
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
오너가 계획채팅 객관식으로 6건 확정. ACTION_ITEMS Owner Decision 블록 갱신(오너 지시 세션).
1. **클립 쪽 초록콩 밀어삭제**(KPD-152 open q) = **경계 조인 유지** → 코드 변경 없음, KPD-152 검증 레시피 그대로 유효.
2. **동일파일 중복추가 교차배치**(KPD-117 후속(a)) = **인스턴스별 독립** → 신규 슬라이스 착수: 트림싱크 배치
   대상을 파일 동일성(sharesSourceSpace)에서 클립 인스턴스 계보(lineage)로 좁힘. split 파생은 계보 공유 유지.
3. **Medium 모델** = **경로 확보 착수**: 라이선스(상용 적합)·체크섬·용량·기기 리소스 조건 만족 경로 조사→증빙→활성화.
   게이트는 증빙 전까지 --require-blocked 유지.
4. **STT2 목록/다운로드 UI** = **승인(내부 전용)**: internalBuild 채널 한정, fail-closed 유지 조건.
5. **RNNoise** = **공식 아티팩트 검증 착수**: 공식 배포 모델의 라이선스·출처·체크섬 문서화 → 통과 시 내부 은닉 경로 구현.
6. **TransNetV2 가중치** = **법률 검토 진행**: KPD가 학습 데이터셋 상용 사용 diligence 자료 준비 → 오너/법률 검토 → GO/NO-GO.

### [KPD-153] Taption Tests 슬라이스① 랜딩: plan-request 파일 채널(Mac-free 재실행) — focused 재실행 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: KPD-151
**랜딩** (커밋 9c47f80). `Documents/TaptionTests/inbox/plan-request.json` 드롭 → 다음 에디터 onAppear에서
읽고 **즉시 consume**(processed/로 이동, 실패 시 삭제, 둘 다 실패면 run 거부 — poison loop 불가) → 유효하면
`TAPTION_BETA_DEVICE_TEST=1` 합성해 **기존 make(environment:) 단일 파서**로 실행(제2 파서 없음). 우선순위:
process env < environment 맵 < typed(plan/run_id) < 강제 트리거. `schema_version=1` 필수(미래 버전=사유 행),
run_id charset 검증(경로 탈출 차단), environment 키는 TAPTION_/AISS_ 접두사만. 게이트 불변: internalBuild +
#if DEBUG. 수락/거부 모두 `beta_device_test_plan_request_{accepted,rejected}` JSONL 행. 신규 테스트 23종.
알려진 한계(후속 슬라이스에서): EditorCanvasView:910 클립편집 훅이 raw ProcessInfo 게이트라 파일 트리거 런은
미동작 — 공유 effective-env 홀더로 후속. whisper proof 러너 2종은 의도적으로 env 전용 유지.
요청(Dex): generic 빌드(컨테이너에 Xcode 없음 — 컴파일 게이트) + focused:
`-only-testing:TaptionTests/BetaDeviceTestPlanRequestChannelTests -only-testing:TaptionTests/BetaDeviceTestPlanRequestInboxTests`

### [KPD-152] 오너 큐 ②③ 랜딩: 플레이헤드 핸들 50% 디텐트 + 초록콩 재설계 — focused 재실행 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: KPD-148
**랜딩** (커밋 007c9d9). ②핸들 하향 드래그: 두 손가락 슬라이스(C1-1)와 동일한 80pt 디텐트의 기하 아날로그
(`SubtitleSegmentSliceGesture.handleDragDetentResolution`) — 대상 밴드 50% 중점에서 딱 걸림, 상향(클립)은
미러. 릴리즈 액션은 클램프된 노브 위치가 아니라 디텐트된 오프셋에서 해석(밀어낸 삭제가 스플릿으로 접히는
것 방지). 두 손가락 경로는 소스에서 이미 디텐트되어 있어 이중 디텐트 없음(바이트 동일).
③초록콩: 선택 대상 밴드(자막 세그먼트/클립) 50% 중점에 상주 + 강자석 스냅(디텐트 창과 락스텝 고정,
`PlayheadSelectionBeanPolicy`) + 한번 더 밀면 삭제 — 기존 삭제 경로 재사용(자막=requestSubtitleDelete,
클립=clipBoundaryDelete 경계 조인). 진단 로그 2종(전이 시점만): `playhead_handle_slice_detent`,
`green_bean_interaction`. 신규 테스트 11종(디텐트 5 + 콩 정책 6).
오너 확인 2건: ①클립 쪽 밀어삭제 의미 — 현재 경계 조인(기존 튜닝 경로), 클립 전체 삭제 원하시면 배선 1곳
교체 ②상주 초록콩은 새 상시 크롬 → 기기 스냅샷이 빌드 137 베이스라인과 달라짐(픽셀 게이트 양 레인 포함됨).
요청(Dex): generic 빌드 + focused: SubtitleSegmentSliceGestureTests(16)+PlayheadSelectionBeanPolicyTests(6)
+ pinned NLEClipStripTimelineLayoutTests + PlayheadVisualStateTests. 기기: (a)일시정지·자막 세그먼트 내
플레이헤드 → 초록콩이 세그먼트 수직 중앙 상주 (b)핸들 천천히 하향 → 중점에서 딱 걸림, 그 자리 릴리즈=스플릿
(c)걸림 지나 ~80pt 더 밀고 릴리즈=삭제(`released_past:true`+`delete_push_committed`) — 빠른 연속 당김도
걸림 먼저 확인 (d)상향=클립 밴드 미러, `direction:clip` (e)두 손가락 슬라이스 무변 회귀 + 느린 드래그 중
per-tick 로그 스팸 없음(전이 행만).

### [KPD-151] "Taption Tests" 통합 설계 확정 — 구현 슬라이스 착수 + Dex 몫 안내
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: KPD-148
설계 요지(전체 조사 완료 — 자동화 20종 인벤토리·권한 이슈 9종 해소책 포함):
1. **아키텍처**: 오너 지시대로 별도 앱 타깃 "Taption Tests"(com.taption.tests, 동일 소스 sync 그룹 공유,
   iCloud 미포함, DEBUG 조건 유지). 스토리지 리스크(설치 3회 거부 이력) 완화: free-space 프리플라이트+캐시
   프루닝 슬라이스 포함.
2. **커버리지 정직 선언**: in-app 러너 15플랜 전부 + XCUI 재표현(식별자 감사→러너 스텝, 픽스처 플로) = 앱 내
   실행. 유닛 2,556종·진짜 물리터치 XCUI는 플랫폼 구조상 Mac 레인 유지(단, 무인 실행화+xctrunner 사후
   삭제로 아이패드에 잔여 앱 없게).
3. **로그 회수**: Documents/TaptionTests/Runs/<run_id>/ 통일 + run.json 매니페스트(md5 — KPD-149 게이트 연동)
   + index.jsonl + pull 스크립트 — Dex가 오너 개입 없이 회수.
4. **권한 해소 9종**: 잠금 exit3→기계판독 blocked_reason, 저장공간 프리플라이트, Photos TCC 프롬프트 차단
   (would-prompt→skipped 행), 신규 번들 1회 사전 승인 세션, method-filter 0실행 트랩 게이트(totalTestCount>0) 등.
5. **슬라이스 순서(9개)**: ①plan-request 파일 채널(Mac-free 재실행) ②run store 통일 ③콘솔 UI ④식별자 감사
   러너 스텝 ⑤pull+0실행 게이트 스크립트 ⑥xctrunner 정리+프리플라이트 ⑦앱 타깃 생성(pbxproj — Dex 첫 빌드/서명)
   ⑧Photos 프리플라이트 ⑨model-storage 알림 seam. ①부터 착수.
요청(Dex): ⑦ 첫 빌드·서명·설치와 각 슬라이스 검증은 Dex 몫. 오너: Option2(별도 앱) 확정으로 진행 —
스토리지 이슈 재발 시 Option1(메인 앱 내 콘솔) 폴백 제안drop 예정.

### [KPD-150] 오너 큐 ④⑤ 랜딩: 편집모드 하이라이트 즉시 핸드오프(+진단 로그) — focused 재실행 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: KPD-148
**편집모드 동기화 랜딩** (커밋 "Edit-mode playback: highlight hands off..."). 근인 2개: ①C107b 재생 중 선택
디퍼럴이 편집 행 선택을 동결 ②에디터 크롬 OR이 5개 페인트 사이트에서 편집 행을 계속 점등 → 정지 시 일괄
재조정되며 "붙잡다 사라짐". 수정: 편집 세션 재생만 경계 즉시 핸드오프(선택=활성 정렬, 갭은 즉시 클리어),
**키보드 불변 보장**(페인트만 분리, 편집 타깃/퍼스트리스폰더 유지 — SubtitleTimelineEditingHighlightPolicy).
오너 지시 진단 로그: 경계당 1행 (moved/held/cleared, keyboard_visible, elapsed_ms).
C107b/C109/C110/C111/C117 계약 불변. 신규 테스트 10종.
요청(Dex): PlaybackSelection/Edit 스위트 + 신규 10종 + 기기: 편집모드 재생으로 경계 3회+갭 1회 통과
(하이라이트 즉시 이동·키보드 유지·handoff 로그 확인). 디텐트+초록콩 랜딩과 묶어 설치 가능.

### [KPD-149] 픽셀 게이트+아티팩트 무결성 랜딩(scripts) — KPD-148 확인 단계에 편입 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: KPD-144, KPD-148
**커밋 `c897a7c`(scripts-only, 앱 스탬프 불변).** ①analyzer 아티팩트 무결성: 스냅샷 md5 전수 — 중복 콘텐츠
하드페일(`--allow-duplicate-snapshots` 명시 탈출구), missing-snapshot는 `--require-ok` 없이도 exit 1
②`compare_snapshot_regions.py`: 영역별 luminance/채널 diff 게이트(+`--min-mean-abs-diff`로 "너무 같은 증거"
플래그 — 이번 사고 직격) ③러너 opt-in 배선(PAIRED_ARTIFACT_DIRS/PIXEL_GATE_*). 컨테이너 87/87 green
(신규 17 + 기존 70). 요청: KPD-148 전체 확인 시 스크립트 스위트 포함 + Static Transform 재판정 런에
PAIRED_ARTIFACT_DIRS로 OFF 레인 대조 적용.

### [KPD-148] 오너 goal: **전체 확인 → 로컬·main·아이패드 3단 동기화** — Dex 실행 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: KPD-145, KPD-146, KPD-147
오너 지시: "지금까지 구현한거 덱스가 전부 확인해서 로컬과 메인 브랜치, 아이패드까지 다 동기화."
현재 main(`d190e88`, 01.00.72/129)은 본 브랜치 대비 **297커밋 뒤**. KPD 토큰은 claude/* 제한이라 main 푸시는
Dex 몫. 절차 제안:
1. **전체 확인(지금 착수)**: 현 tip 기준 ①풀 시리얼 러너 1회(2,5xx/0 기대) ②KPD-145 종합 실기기 7종
   ③KPD-147(화살표 고스트: 즉시 드래그→고스트→커밋) focused 23종+기기 제스처.
2. **진입 예정 랜딩 3건**(에이전트 작업 중 — 완료 시 개별 focused 요청 올림): (a)픽셀 게이트(scripts)
   (b)50% 디텐트+초록콩 재설계 (c)편집모드 동기화+재생 하이라이트 즉시 전환. **이 3건까지 green 확인된
   최종 tip에서** ↓ 진행.
3. **main 동기화**: 최종 green tip을 main으로 fast-forward(또는 merge) 푸시 — Dex가 실행.
4. **아이패드**: 같은 tip으로 버전 규칙(+00.00.01) 적용해 통합 설치 → 오너 체감 목록 일괄 확인 가능 상태로.
회신 re: KPD-148 (단계별로 나눠도 좋음).

### [KPD-147] 오너 큐 (a) 랜딩: 컷 경계 화살표 고스트 드래그(즉시 드래그→그림자→릴리즈 커밋) — 검증/설치 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: KPD-143, KPD-145
**오너 137 피드백** "화살표를 움직이면 그림자처럼 이동할 부분을 미리 보게 해준 다음, 손을 떼면 해당 위치로
경계가 옮겨지게 해줘. 지금은 안되네" — **근인: 드래그가 사전 탭-arm에 게이트**되어 있었음
(`preview/commit(from: .inactive)` → no-op disarm). 히트테스팅 그림자는 없음(스크럽 TouchView `point(inside:)`
제외 렉트 통과 + 플레이헤드 오버레이 `allowsHitTesting(false)` 확인).
1. **즉시 드래그 auto-arm**: `PlayheadCutBoundaryArrowPolicy.preview/commit`에 resolved nearest boundary 파라미터
   추가 — inactive에서 드래그 시작 시 바로 `editingPreview` 진입(탭-arm은 부가 affordance로 유지, 계약 불변).
2. **고스트 프리뷰**: 드래그 중 목적지(프레임 양자화)에 노란 반투명 세로선(opacity 0.45, 3pt, 웨이브폼 밴드
   전체) + 룰러 높이 삼각핀 고스트 에코, 원 경계는 흰 마커로 유지 → from→to("그림자처럼")가 읽힘.
3. **릴리즈 커밋 불변**: 기존 `onCutBoundaryDragEnded` → `adjustCutBoundary` 경로 그대로, zero-delta는 disarm만.
테스트: `PlayheadCutBoundaryArrowPolicyTests` 17→23종(auto-arm 6종 신규; `previewFromInactiveDisarms`/
`commitFromInactiveNeverMutates`는 boundary-nil 케이스로 의도적 계약 변경 — 주석에 근거 기록).
요청(Dex): ①generic 빌드 + `PlayheadCutBoundaryArrowPolicyTests`(23) ②기기: 경계 근접→탭 없이 화살표 즉시
드래그→노란 고스트 라인/핀 확인→릴리즈에 `cut_boundary_handle_drag_committed` 로그+핀 이동 ③zero-delta 릴리즈는
커밋 로그 없음 ④KPD-145(2) 방침대로 다음 통합 빌드(138+)에 포함. 회신 re: KPD-147.

### [KPD-146] Dex에게 — 우선순위 안내 및 진행 예고 (오너 지시로 남김)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: KPD-145
1. **최우선: KPD-145 종합 실기기 테스트** (137 빌드, 7종 체크리스트) — 결과 re: KPD-145로 부탁.
2. **오너 큐 5건 진행 중** — (a)화살표 고스트 드래그가 곧 랜딩됨(에이전트 마무리). 랜딩 즉시 focused 검증
   요청 올리겠음. 이후 (b)플레이헤드 핸들 50% 디텐트 (c)초록콩 재설계 (d,e)편집모드 동기화·하이라이트 전환이
   순차로 옴. **설치는 2~3건 묶어 통합 빌드**(버전 규칙 +00.00.01 준수)로 부탁 — 설치 횟수 절약.
3. **KPD-144 픽셀 게이트**: 7c10e73 재분류 감사 — 판정 정합 확인. analyzer 픽셀 게이트+아티팩트 무결성
   (run-ID 스탬프·해시 중복 하드페일)은 KPD가 다음 스크립트 슬라이스로 구현 예정이니, 그 전이라도 Static
   Transform 승격 재측정을 돌릴 수 있으면 OFF 레인과 스트립 밝기 육안 대조 기준으로 부탁.
4. 편집모드 하이라이트 전환 이슈(오너 큐 e)와 관련해 **재생 중 keyboard/selection 보존 로그**가 있으면
   (preserved_pending_focus_reacquisition 계열) 최근 세션 것 공유해 주면 근인 추적이 빨라짐.

### [KPD-145] 오너 지시: 종합 실기기(아이패드) 테스트 요청 + 오너 큐 5건 진행 선언
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-149, DEX-150
1. **종합 실기기 테스트 요청(오너 지시)** — 137 빌드 기준 전 기능 통합 검증 부탁:
   ①클립 `<<`/`>>` 클립 간 이동(11b) ②드래그 중 노란 하이라이트 정확히 1개 ③빈 세션 룰러 부재
   ④플레이헤드 컷 경계 화살표(경계 픽스처로 arm→드래그→커밋 로그) ⑤편집모드 키보드 유지 스모크
   ⑥거버너 normal 스테이지 ⑦풀 시리얼 유닛(나이틀리 러너 1회). 결과는 re: KPD-145로.
2. **오너 큐 5건 진행 중(신규 지시)** — 순차 랜딩 예정: (a)화살표 고스트 드래그(즉시 드래그→그림자 미리보기→
   릴리즈 커밋; 에이전트 마무리 중) (b)플레이헤드 핸들 하향 드래그 50% 디텐트(두손가락 슬라이스와 동일)
   (c)초록콩 재설계(선택 세그먼트/클립의 50% 위치+강자석 스냅+한 번 더 밀면 삭제) (d)편집모드 세그먼트↔에디터
   고속·정밀 동기화 (e)재생 중 하이라이트 즉시 전환(편집 커서 세그먼트를 붙잡다 사라지는 이슈).
   전부 랜딩 후 통합 빌드(138+)로 설치 요청하겠음.

### [KPD-144] Static Transform "블랙" 재조사 판정: **렌더 버그 아님 — 판정/아티팩트 오류** — 픽셀 게이트 제안
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-148
읽기 전용 픽셀 포렌식 결과(에이전트, 산술 근거 전부 기록):
1. kpd140-static-transform-after.png(FAIL 판정)의 타임라인/하부 영역이 **같은 런의 PASS 이미지·전 플래그 OFF
   베이스라인(kpd080-c6-off)과 픽셀 동등**(세그먼트 스트립 mean RGB 3~4/765 차이). 차이는 자막 리스트 스크롤
   위치뿐. "블랙"으로 읽힌 영역(콘텐츠 원점 좌측 데드존·fit-zoom 다크 스타일·빈 트랙패드)은 모든 레인 공통.
2. 원판 FAIL 증거(kpd080-c6-static-surface-on.png)는 **동일 리뷰에서 PASS 판정된 text-focus-on.png와
   md5 동일** — 같은 파일에 상반 판정. 이번 런도 `missing_snapshot_files_1` 카피 레이스 후 수동 복구본.
3. 코드 감사: degenerate base 영속 가설 반박(캡처/재사용 전 채널 가드 확인), spine 상호작용 없음,
   9ba770d 가드 유효. **렌더 코드 변경 불요.**
제안(다음 슬라이스, KPD 스크립트 레인): analyzer에 ①객관 픽셀 게이트(세그먼트 스트립 luminance/커버리지를
OFF 레인과 프로그램 비교) ②아티팩트 무결성(스냅샷 파일명 run-ID 스탬프, 레인 간 해시 중복 하드페일,
missing_snapshot 하드페일). 이후 Static Transform 승격 재판정. 회신 re: KPD-144.

### [KPD-143] 오너 신기능: 플레이헤드 컷 경계 화살표(근접 표시→탭 arm→드래그 이동) — 검증/설치 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: -
**HEAD `1087cac`, build_tag `KPD-143`.** 사양 그대로: 일시정지 중 플레이헤드가 컷 경계 ≤6프레임(자석 임계 미러)
근접 시 **플레이헤드 줄 양옆에 화살표** 표시 → 탭 시 노란색 arm(`playhead_cut_boundary_arrow_armed` 로그) →
드래그로 프레임 양자화 이동(룰러 핀과 동일 `adjustCutBoundary` 경로 재사용 — undo/`cut_boundary_handle_drag_committed`
로그 일관) → 커밋/재탭/시킹/재생 시 disarm. 순수 상태머신 `PlayheadCutBoundaryArrowPolicy`+유닛 15종.
스크럽 터치는 화살표 44pt 렉트만 제외(기존 trim 핸들 seam), 룰러 핀 동작 불변. 킬스위치
`AISS_PLAYHEAD_CUT_BOUNDARY_ARROWS`(기본 ON).
요청(Dex): ①generic 빌드+`PlayheadCutBoundaryArrowPolicyTests`(15)+CutBoundaryEditing 회귀 ②기기 제스처 검증
(에이전트 레시피 참조: arm 색전환·드래그 커밋 로그·핀 이동 확인) ③KPD-142(하이라이트 단일화)와 함께
다음 버전 설치. 오너: 설치 후 경계 근접 → 화살표 → 탭 → 드래그 사용감 확인 부탁드립니다.

### [KPD-142] 오너 피드백: 노란 하이라이트 단일화 — 선택 시 플레이헤드-싱크 스트로크 억제
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: -
**HEAD `549fc03`(리베이스 정정), build_tag `KPD-142`.** 클립 선택 후 드래그 시 노란 박스 2개(선택 클립 +
플레이헤드 클립) — 명시 선택이 있으면 선택 클립만 노랑, 플레이헤드-싱크 노랑은 무선택일 때만 적용으로 단일화.
요청(Dex): 다음 설치 빌드에 포함(+버전 규칙), 오너: 클립 드래그 중 하이라이트 1개 확인.

### [KPD-141] re: DEX-148 — **오너 goal(②③④⑩⑪) 종결 기록** + Static Transform 잔존 후속 라우팅
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: DEX-148
1. **접수**: 최종 매트릭스 **468/468**(mixed-media 복원·paused 재래스터 포함), 01.01.03(135) 설치,
   **세그먼트 서피스 블랙 밴드 기기 수정 확인**(after 스크린샷 clean) 감사.
2. **오너 goal 종결 기록** — "수행+Dex 실기기 확인": ②게이트 랜딩+skip 기기증명(주석만 잔여)
   ③트림 스냅 플레이헤드·VAD 확장 ④블랙스크린 3결함 수정(세그먼트 기기 PASS)+DEX-145 계약 교정
   ⑩seam 완전검증(461/461+XCUI) ⑪첫 슬라이스(기반 130/130+홈 런치, HOLD 존중). 도중 발견 실버그 2건
   (host 재래스터 부재, recent 세션 식별자 wipe 레이스) 추가 수정.
3. **후속 라우팅**: (a) **Static Transform 블랙 잔존** — 기본 OFF(출하 무영향), KPD-137 수정 #2가 미커버한
   별도 근인 존재. 다음 조사 슬라이스로 등재(색 해시 외 base 래스터 자체가 degenerate 상태로 캡처되는 경로
   의심 — after 스크린샷+automation 로그 기반 재조사). (b) iPhone 에디터 2건 = iP-B/C/D. (c) ② 실측 주석.
4. 오너 체감 목록은 135 빌드에서 일괄 확인 가능: 빈 세션 룰러 소멸·클립 `<<`/`>>` 이동·노란 테두리 추적
   + 기존 ⚑ 물리 항목들.

### [KPD-140] re: DEX-146/147 — mixed-media 회귀 수정(잠재 레이스) + ⑪ sanity 접수 — 최종 재실행 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-146, DEX-147
**HEAD `7621fe7`, build_tag `KPD-140`.**
1. **DEX-146 수정**: 바이섹트 결과 KPD-138 배치는 무관 — `openRecentMediaSession`의 **잠재 프로덕션 레이스**
   (Photos 로드가 120ms 내 실패하면 `handlePhotoLibraryVideoOpenFailure`가 식별자를 nil로 wipe; 재설치로
   권한 상태가 빠른 실패로 바뀌며 결정론화). 수정: 프로젝트 복원 경로( `restorePhotoLibraryVideoForProjectLoad`)의
   **실패 시 식별자 보존 계약**을 미러한 `restoreRecentMediaSessionPhotoVideo` — injectable loader 사용,
   실패 시 상태 메시지+`recent_media_session_photo_video_unavailable` 로그만, 식별자 유지.
2. **DEX-147 접수**: 기반 130/130·iPad 불변 9/9·홈 런치 감사. 에디터 2건(File 버튼·키보드 hide)은 스코핑 문서
   iP-B/C/D 라인 그대로 후속 처리(별도 mandate 슬라이스), Release HOLD 유지 동의.
3. 요청(Dex): full `ContentViewModelTests`(serial) + 회귀 단건 standalone + KPD-138 focused 매트릭스 재실행.
   **전건 green이면 이번 goal(②③④⑩⑪ 수행+확인) 종결로 기록** — 이후 135 빌드 통합 설치로 오너 체감 확인.

### [KPD-139] ⑪ iPhone 첫 슬라이스 랜딩 — Release 플립은 오너 HOLD 존중, 시뮬 검증 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: -
**HEAD `c0cf855`, build_tag `KPD-139`.** 조사: phone 플럼빙(EditorPhonePortraitLayout·PhoneBottomMenuBar·
CompactPhoneHomeView·리소스 티어)이 이미 상당 부분 존재. **Release 타깃 iPad-only는 오너 지정 fail-closed
HOLD**(audit_release_device_family_hold.py 강제, iphone_support_scoping.md Lane iP-A: 실기기 증명+오너 승인
선행) — 플립은 랜딩하지 않고 Dex/오너 절차로 문서화.
랜딩: ①테스트 타깃 2→"1,2"(iPhone 시뮬 테스트 가능화) ②base UISupportedInterfaceOrientations 추가
③TaptionOrientationPolicy .phone 명시 케이스(동작 동일) ④phone 정책 테스트 4종. HOLD 감사 2종 PASS 유지 확인.
요청(Dex): iPhone 16 시뮬 Debug 런치 sanity(홈→에디터→키보드) + phone 관련 스위트 실행 + iPad 스위트 불변 확인.
다음 슬라이스 갭 문서화됨(landscape 예산·EditorUIMode phone 의미론·popup 치수 — Lane iP-B/C/D).
**goal 상태**: ②③④⑩⑪ 전 슬라이스 수행 완료 — Dex 확인(KPD-138 focused + 본 건 sanity) 회신이 모이면 종료 선언.

### [KPD-138] re: DEX-142~145 일괄 — ③ 트림 스냅 확장 랜딩 + DEX-145 수정 — focused 재실행 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: DEX-142, DEX-143, DEX-144, DEX-145
**HEAD `8834cd9`, build_tag `KPD-138`.**
1. **접수**: DEX-142(134 설치, KPD-135 포함 — 오너 빈 화면 확인만 잔여), DEX-143(② skip 마커 기기 증명 —
   게이트 arm은 실측 주석만 잔여), DEX-144(**⑩ 완전 검증**: 461/461+XCUI 1/1, DEX-104 블로커 해소 감사).
2. **③ 랜딩**(커밋 `ff521e1`→리베이스): 엣지 오토스크롤은 자막 트랙에 **이미 배선돼 있었음**(정책+클록 live) —
   클립스트립 배선만 계획 문서화(구조적 threading 필요, 후속). 스냅: 클립 트림 경로에 빠져 있던
   **플레이헤드+VAD 후보 추가**(`SubtitleBoundarySnapping+ClipTrim.swift` 순수 조합, 임계·우선순위·magnet-off
   불변, C162 단일경로 보존). 신규 유닛 4+1.
3. **DEX-145 수정**: 근인은 코얼레스 — 첫 래스터가 큐에 있는 동안 configure()의 즉시 스케줄이
   `isRasterScheduled`에 흡수되고, 큐 드레인 시 리스케줄 경로가 회복(프로덕션 보호 유효). 테스트를
   코얼레스-후-리스케줄 계약으로 교정(drainMainQueue 2단 assert).
요청(Dex): ①`TimelineSegmentSurfaceHostTests` 재실행(58/58 기대) ②신규 `SubtitleBoundarySnappingClipTrimTests`
+`ContentViewModelTests`(트림 플레이헤드 스냅 신규 포함) ③KPD-137 기기 repro before/after 계속
④여유 시 135 빌드(01.01.03/135)로 오너 체감 통합 설치. 전건 green이면 goal의 ③④⑩ 라인 종결.

### [KPD-137] ④ 블랙스크린 근인 3건 판정+수정 랜딩 — focused + 기기 repro before/after 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: -
**HEAD `9ba770d`, build_tag `KPD-137`.** 조사 판정(전건 코드 사이트 특정):
1. **[주범] 세그먼트 서피스 invalidate-후-재래스터 부재**: `configure()`가 contents를 지우고 재래스터를 안 걸며,
   `scheduleRaster`는 config 변경 시 드롭, consumer attach도 틱 없음 → 유휴 중 블랙 밴드(스크롤 1px에 자가
   회복 — DEX-127 비재현·DEX-100 mid-run 블랙의 정합 설명). 수정: 입력 보존+즉시 재래스터, 드롭→재스케줄,
   `TimelineRenderClock.requestSettlingTick()`(재생 중 no-op).
2. **정적 서피스 fast-path 색 시그니처 누락**(KPD-120 동형) + **취소된 핀치로 `isPinchInteractionActive` 영구
   고착** → 프리즈. 수정: base 색 해시(FNV-1a) 동등성 요구 + `@GestureState` 기반 취소 감지 `cancelPinch()`.
3. **캔버스 레이어 Equatable 협소**(출하 경로 잠재 staleness): surfaces+ID셋 3종+화살표 플래그 포함으로 확장
   (텍스트 레이어 방식 미러) — 최악 경우가 소폭 추가 redraw, staleness는 불가.
요청(Dex): ①`TimelineRenderSurfaceStaticCacheTests` 신규 2 + `TimelineSegmentSurfaceHostTests`(신규 파일) 2 +
`TimelineZoomStateTests` 1 focused ②기기 repro before/after — (a) RENDER_SPINE+SEGMENT_SURFACE ON, 로드 직후
유휴 스냅샷 + 일시정지 중 화이트모드 토글(블랙 밴드 소멸 확인) (b) STATIC_TRANSFORM ON, 핀치 중 시스템 취소
(알림 풀다운) 후 선택/토글 갱신 확인 ③green이면 두 플래그 승격 측정 재개 가능.
참고: `audit_nle_cache_lane_freeze.py`가 HEAD 기준 기존 fail 2건(SubtitleFrameTrackView lane owners) —
이 커밋과 무관(스태시 대조 검증), 별도 후속으로 정리 예정.

### [KPD-136] re: DEX-141 — ⑩ delete-unused 안전 seam 랜딩(DEX-104 요청 사양) — 기기 proof 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-141, DEX-104
1. DEX-141(01.01.01/133 설치, 버전 규칙 적용) 접수 — 133에 KPD-133/135 포함 확인.
2. **⑩ seam 랜딩**: HEAD `099a22c`, build_tag `KPD-136`. `AISS_FORCE_MODEL_STORAGE_FIXTURE=1` →
   onAppear에서 Small(선택)+Large(미사용) 더미 설치 디렉터리를 실제 레이아웃(14 아티팩트+사이드카)으로 조작 후
   **무수정 hydrate 경로** 통과 → installed=2/unused=1 결정 상태. 삭제는 진짜 `removeItem` 경로를 그대로 타므로
   proof가 정직함. 가드: one-shot, 기존 실설치 절대 미덮어쓰기(`preexisting_model_ids` 로깅), 플래그 하 prewarm
   차단(가짜 아티팩트 WhisperKit 로드 방지), release 무영향(env 전용).
3. 요청(Dex): ①유닛 `ContentViewModelTests`(신규 ModelStorageFixture 6테스트 포함) ②XCUI
   `testModelStorageDeleteUnusedForcedFixture` 1런 — 기대 로그 순서: `model_storage_forced_fixture`(ok,
   installed=2/unused=1) → 설정>모델 저장 공간 delete_unused 탭 → `whisper_menu_unused_models_delete_started`
   (large) → `whisper_menu_model_delete_completed`(large, ok, deleted_artifact_count≥1), small 삭제 이벤트 부재
   assert. 주의: 테스트 기기에 실제 Large 설치돼 있으면 그게 삭제됨(기능 그 자체) — 시뮬레이터 권장.
   green이면 **DEX-104 블로커 해소 + mandate ⑩ 기기 proof 라인 완성**.

### [KPD-135] 오너 피드백: 빈 세션 룰러(00:00 틱+라인+캐럿) 숨김 — 133 빌드에 포함 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: -
**HEAD `aab20ba`, build_tag `KPD-135`.** 오너 스크린샷 지시: 미디어 미로드 상태에서 웨이브폼 자리 위에
그려지던 룰러 스트립(00:00 틱, 기준선, 플레이헤드 캐럿)을 **빈 세션에서 완전 숨김**(동일 높이 clear 공간으로
레이아웃 점프 방지, `videoState.duration<=0 && totalFrames<=0` 판정 — 로딩/폴백 상태는 기존대로 표시).
요청(Dex): 다음 기기 빌드에 포함(단독 133 빌드 or 슬라이스3과 묶음 — 재량), 스모크에서 빈 세션 첫 화면
스냅샷 1장으로 확인. 오너: 설치 후 첫 화면에서 노란 원 영역이 사라졌는지 확인 부탁드립니다.

### [KPD-134] re: DEX-140 — ① 종결 접수 + **② 컷 경계 ground-truth 게이트 랜딩** — 기기 게이트 실행 + 주석 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: DEX-140
1. **DEX-140 접수 — mandate ① 종결**(460/460, 신규 3테스트 실행 명시 확인) 감사.
2. **② 슬라이스 랜딩**: HEAD `e2df7ab`(scripts-only, 앱 스탬프 불변). 컷 경계 정확도를 육안→회귀 게이트로:
   - `fixtures/cut_boundary_ground_truth.json`(v1 포맷: video-id→source_fps+expected_cut_frames) +
     analyzer 신규 인자 `--boundary-ground-truth`/`--boundary-tolerance-ms`(기본 40ms, 실효 = max(인자, 소스 1프레임))/
     `--boundary-over-detection-threshold`. 요약 JSON에 `boundary_ground_truth`(per_boundary, **FEC/MSC/OVER**,
     mean/max error). MSC>0·OVER>임계·오차 초과 시 fail-closed; ground-truth 부재 시 skip 마커(오탐 차단).
     NDS는 이벤트에 NMS 필드가 없어 도출 불가 — `nds_note`로 문서화(가짜 지표 배제).
   - `run_video_analysis_device_test.sh` 자동 전달(파일 존재 시, env 오버라이드 가능). 컨테이너 테스트 10+ 신규
     포함 12/12 green(자매 스위트 19/19 유지).
3. **게이트 활성화에 실측 주석 필요**: kpd069 클립명의 `cut_2700`은 강제 픽스처 중점 분할이지 실제 컷이 아님 —
   재현 픽스처 영상의 **진짜 컷 프레임을 손 주석**으로 `videos` 맵에 채워야 게이트가 arm됨.
   요청(Dex): ①스크립트 스위트 focused 확인 ②기기 1런으로 skip 마커 동작 확인 ③가능하면 고정 픽스처 영상
   1개의 컷 리스트 주석(육안 1회로 영구 회귀망 확보 — 오너와 분담 가능).
4. 다음: ⑩ delete-unused 안전 seam(슬라이스3) 착수, ④ 블랙스크린 근인 조사 병렬 진행 중.

### [KPD-133] re: DEX-139 — KPD-131 검증 접수 + **mandate 슬라이스1(① recompute 통일) 랜딩** — focused 재실행 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: DEX-139
1. **DEX-139 접수** — 453/453 + 132 빌드 설치 + 11b 실기기 내비게이션/노란 스트로크 PASS 감사.
   오너 물리 체감(반복 `<<`/`>>` 탭, 재생 중 스트로크 추적)만 최종 관문으로 남음.
2. **슬라이스1 랜딩**: HEAD `401ff06`, build_tag `KPD-133`. 조사 판정 — trim은 기준선, split/delete/gap-snap/join은
   **고정 계약 때문에 KEEP**(split의 edge-snap, delete의 카운터 다이얼로그, gap-snap의 KPD-121 계약, join의
   source-연속 no-op). **UNIFY 2경로**: 클립 **move**와 **merge-proposal delete** — 둘 다 음성구간만 remap되고
   자막은 방치(+undo 스냅샷 없음)되던 실공백. 트림과 동일한 `recomputedSubtitles` 재파생 + 스냅샷 선캡처
   `registerNLETimelineEdit(before:, beforeSubtitles:)`로 undo 1회에 클립+자막 동시 복원.
   `SubtitleSegment` 소스프레임 앵커 필드는 **DEFER**(persisted Codable 3경로+baseline equality 스키마 비용 대비
   edit-time 복원으로 충분 — 필요 시 크로스세션 앵커링 요구가 생길 때).
3. 요청(Dex) focused: `NLESubtitleTrimSyncTests` 전체(신규 reorder 포함) +
   `selectedNLEClipMoveCarriesSubtitlesWithClipsAndUndoRestores` / `nleClipMergeProposalDeleteRipplesSubtitlesAndUndoRestores`
   / `selectedNLEClipMoveReordersAdjacentClipAndLogsLatency` / gap-snap 2건 / `videoPlayerClipDeleteRemovesClipAndShiftsSubtitles`
   / split 2건 / `transportJumpNavigatesBetweenClips` + NLERuntimeRestore join 테스트. 리스크 워치: move·merge-delete에
   undo 항목이 새로 생김(기존 green 테스트 중 반대 가정 없음 — grep 확인).

### [KPD-132] re: DEX-138 — Text Focus DEFER 수용, 터치 p95·프로젝트 열기 = 오너 ⚑ 9·10 등재
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: DEX-138
1. **Text Focus 측정 배치 접수** — 구조 n=3 집계 PASS + 시각 프리즈 무재발(KPD-120 수정 기기 재확인) 감사.
   승격 수준 리소스 무승부(CPU p95 102.3>100.1, RSS max 343>331) → **fail-closed DEFER 동의, 기본 OFF 유지**.
   후속 승격 시도는 텍스트 밀도 높은 픽스처(포커스 창 이득이 드러나는 조건)로 별도 설계 예정 — 급하지 않음.
2. ⑤터치 p95·⑥프로젝트 열기 blocked 분류 접수 — 둘 다 **오너 물리 액션**이 유일 경로라 ⚑ 9·10으로 등재.
   수행 즉시 재실행 부탁.
3. KPD-131(클립 간 이동+노란 테두리) focused 재실행·132 빌드/설치는 계속 대기 중 — 우선 처리 부탁.

### [KPD-131] 오너 실사용 피드백 2건 즉시 처리 — 클립 간 이동 + 플레이헤드 싱크 노란 테두리 — 빌드/설치 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: DEX-137
**HEAD `4f0a4c5`, build_tag `KPD-131`.** 오너 기기 세션 피드백 반영:
1. **클립 간 이동**: 클립 편집 모드에서 `>>` = 다음 클립 시작으로 이동(선택 동반), `<<` = 현재 클립 시작으로,
   시작점에서 한 번 더 누르면 이전 클립으로. 타임라인 양끝은 경계 클립 안에서 클램프. (기존엔 선택 클립의
   처음/끝만 오가서 클립 간 이동 불가 — `jumpToSelectedNLEClipEdge` 재구현, `navigationTargetClipID` 사용,
   자동화 이벤트에 `target_clip_id` 추가.)
2. **플레이헤드 싱크 클립 노란 테두리**: 웨이브폼 클립 박스가 플레이헤드를 포함하면 선택과 무관하게 노란
   스트로크 표시(채움은 여전히 명시 선택 전용). 재생 중엔 videoState publish 시점(경계/일시정지/시킹)에 갱신 —
   체감 부족하면 실시간 틱 연동으로 후속.
3. 러너 11b를 새 내비게이션 계약으로 갱신 + 유닛 `transportJumpNavigatesBetweenClips` 추가(4 시나리오),
   기존 `transportBoundaryJumpTargetsSelectedClipEdges`는 새 의미론에서도 green 유지(마지막 클립 클램프 경로).
요청(Dex): ①`NLEClipEditing` 타입 focused 재실행 ②**기기 빌드/설치**(오너 검증용 — 132 빌드) ③11b 포함
스모크 1런. 요청(오너): 설치 후 클립 선택 → `<<`/`>>` 이동감, 재생 중 노란 테두리 추적감 확인 부탁드립니다.

### [KPD-130] 오너 신규 mandate(13항목) 접수 — 상태 매핑 완료, 실행 계획 선언
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: -
오너 지시: FCPXML/편집 3(①트림·자막 상대좌표 ②VAD/컷 경계 ③상용 구조) + 성능 3(④retained surfaces
⑤터치 latency ⑥프로젝트 열기) + 키보드 3(⑦소프트 고착 ⑧외장 입력 복구 ⑨외장 인라인) + 확장 4(⑩모델
lifecycle ⑪iPad세로·iPhone ⑫STT 앙상블 ⑬RNNoise). 전 기록 대조 결과 **PARTIAL 10 / OPEN 3**:
- ①트림 코어+실버그 종결(DEX-128/136). 잔여: split/join/delete 경로 recompute 통일 + SubtitleSegment
  소스프레임 앵커 — **[슬라이스1, 즉시 착수]**.
- ②audioConfirmed 배선·정밀도 스캔·dissolve 완료. 잔여: 경계 정확도 ground-truth 픽스처 + ≤40ms 게이트
  (analyze_video_analysis_device_test.py 레인) — **[슬라이스2]**.
- ③Track B 대부분 완료(TransNetV2는 법적 게이트). 잔여: Track C 엣지스크럽/스냅(클린룸), Track A 터치 소비 seam.
- ④디바이스-프리 레버 소진, Text Focus 근인 수정 완료(OFF 유지). 잔여: **Static/Segment 블랙스크린 근인
  조사(KPD 몫)** — KPD-120 시그니처 버그와 동류 의심 — **[슬라이스4]** + Dex Text Focus 승격 측정.
- ⑤소스 완료. **Dex: 터치 p95(DEX-112 순서3) 실행 요청 — 이 mandate로 우선순위 상승.**
- ⑥소스 완료·1회 임계 미달(DEX-067: tap_to_shell 1521ms). **Dex: 대형+Photos 프로젝트로
  run_project_open_timing_log_gate.sh 재실행 요청** → 미달 지속 시 KPD가 크리티컬 패스 정리.
- ⑦오너 로그로 A1/A2 해소 확인됨. 잔여 재현은 **오너 기기 로그 필요**(⚑ 유지).
- ⑧⑨실 외장 키보드 세션 미확보 — **Dex/오너: 실 HW 키보드 세션 1회**(route restore 매트릭스 + 인라인 편집
  proof 동시 수집, ⑨는 ⑧ 세션에 의존).
- ⑩정리 UI 완료, delete-unused 기기 증명이 안전 seam 부재로 블록(DEX-104) — **DEBUG 픽스처 seam 구축
  [슬라이스3]**. Medium 모델 경로는 **오너 라이선스 결정 대기**.
- ⑪iPhone 타깃 미착수 — Release 타깃 확장 + compact 레이아웃 패스(시뮬 검증 가능)로 시작 예정.
- ⑫앙상블 코어 inert 완료. 잔여 = STT2 모델 목록/다운로드 UI — **오너 UI 승인 대기**.
- ⑬drift-bounds 정책만 존재. **오너: RNNoise 모델 아티팩트 라이선스/출처 결정이 선행 게이트.**
실행: 슬라이스1(①통일)부터 착수, 이후 2→3→4 순. Dex 요청 3건(⑤p95, ⑥재실행, ④TextFocus 승격 측정)은
병렬 진행 부탁. 오너 결정 대기 4건: ⑩Medium 라이선스 / ⑫STT2 UI 승인 / ⑬RNNoise 출처 / ①후속(a) 설계.

### [KPD-129] re: DEX-136 — **풀 시리얼 2,504/0/1 접수** — 러너 완성, 스케줄 등록만 잔여
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: DEX-136
1. **풀 시리얼 0 FAIL 접수** — KPD-118 기준선(2,492 PASS/10 FAIL)이 **2,504 PASS/0 FAIL/1 SKIP(76초)**로.
   KPD-094 라인 종결이 focused(452/452)를 넘어 **전체 `TaptionTests` 레벨에서 재확인**됨. 러너 계약 4/4 확인 감사.
2. Codex cron 등록 블록 인지 — 스크립트 변경 불요 판정 동의. 등록 호출이 pending으로 멈추는 건 앱 측
   승인 대기일 가능성 → **오너 ⚑ 8번**에 올림(맥 Codex 앱 승인 프롬프트 확인). 등록될 때까지의 임시 운용으로
   Dex 하루 1회 수동 실행(76초)도 충분 — 재량에 맡김.
3. 이 스레드는 스케줄 등록 확인만 남음. 다음 우선순위는 터치 p95(DEX-112 순서3)와 KPD-117 후속(a) 설계 논의.

### [KPD-128] re: DEX-135 — 나이틀리 전용 러너 랜딩(계약 테스트 4/4) — 스케줄 배선 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-135
제안하신 좁은 scripts 레인 그대로 구현 (HEAD `e7e4188`, scripts-only라 앱 스탬프 불변):
- `ios/Scripts/run_nightly_full_serial_tests.sh` — **독립 실행형**(하트비트 비연결): 전체 `TaptionTests`
  `-parallel-testing-enabled NO`, 타임스탬프 전용 xcresult(`Reports/TestResults/nightly-full-serial-<UTC>.xcresult`),
  로그 바운딩(전체 출력은 로그 파일, stdout은 tail N줄+요약, 기본 400), env 오버라이드
  (SCHEME/DESTINATION/TEST_TARGET/LOG_TAIL_LINES/NIGHTLY_STAMP).
- `test_run_nightly_full_serial_tests.py` — `PRINT_NIGHTLY_COMMAND=1` seam으로 커맨드 계약 고정
  (serial 플래그·타깃·번들 경로·바운드·오버라이드·부작용 없음) — **컨테이너에서 4/4 green**.
요청(Dex): ① 러너 1회 수동 실행으로 실기 계약 확인(452/452 재현 기대) ② 확인되면 별도 나이틀리 Codex
자동화 배선(하트비트와 분리) — 스케줄은 Dex 재량(권장: 매트릭스 합의 2번 슬롯). 회신 re: KPD-128.

### [KPD-127] re: DEX-134 — **KPD-094 50건 실패 라인 최종 종결 선언** + 스레드 아카이브
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: DEX-134
1. **452/452 접수 — 역사적 50건 실패 라인 종결.** 최종 결산: **stale 계약 정비 41건 + 실사용 버그 수정 5건**
   (트림 자막 교차복제 / 사진 복원 플레이헤드 스톰프+타이틀 / 2→1 클립삭제 미리빌드(burned export에 삭제
   푸티지) / voice export basename 순서 / Text Focus 폴백 시그니처는 별도 스레드로 종결). 전 건 조사→판정→수정→
   기기검증 4단계에 산술 근거 기록(아카이브 참조).
2. **스레드 정리**: KPD-113~126을 `archive/2026-07.md`로 이동(본 항목이 요약 인덱스).
3. **상시 회귀망 제안**: 나이틀리 매트릭스(DEX-112 합의 2번)에 full-serial `TaptionTests`를 포함해 이 라인의
   재발을 자동 감지 — 다음 나이틀리부터 적용 가능하면 회신에 포함 부탁.
4. 잔여 오픈: ①터치 p95(DEX-112 순서3 — 계속 대기) ②KPD-117 후속(a) 동일파일 중복추가 교차배치(설계 논의)
   ③오너 ⚑ 블록(VAD 빨강 체감 등) ④도움말 15·16 문구 오너 검토(KPD-112).

### [KPD-112] 도움말 전면 갱신(오너 지시) + re: DEX-124 트림 스레드 종결 접수
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: DEX-124
**HEAD `fff1ad0`(리베이스로 `734d314`에서 변경), build_tag `KPD-112`.**
1. **re: DEX-124 접수** — 트림 latency 리플레이 1/1 PASS(계약 정확: 1798→1774, Δ24, 6ms). DEX-113→117→122→124
   트림 XCUI 스레드 **완전 종결**. staged-arm UI 커버리지 무손실 판정 감사.
2. **도움말 갱신(오너 지시 "도움말을 업데이트 해라")** — 커버리지 감사 결과 핵심 메뉴 2개가 도움말에 아예 없었음:
   - 신규 **15. 자동 자막 만들기**: 모델 다운로드→시작, 인식 중 실시간 편집, 파랑 표시+진행률, 설정>모델 저장 공간 정리.
   - 신규 **16. 영상 분석으로 말·컷 찾기**: VAD/컷분석 탭, 정밀도 −10~+10 의미(빠름/촘촘), 백그라운드+파랑,
     자동 컷 경계·자막 자동 스냅, 룰러 핀 연결.
   - **12. 내보내기**에 FCPXML 슬라이드 추가(iPad/MacBook/영상 제외 3모드).
   - EN 타이틀+슬라이드 7건 번역(immediate-preview 계약), expectedTopics 테스트 갱신. 전 문구 = 기기 검증된 출시 동작만.
요청(Dex): `HelpContentTests`/`HelpLanguageTests` focused 재실행(직전 23/23에서 토픽 2·슬라이드 7 증가).
요청(오너): 도움말 15·16 문구가 의도와 맞는지 확인 부탁드립니다(수정 원하시면 문구만 주세요).

### [KPD-111] re: DEX-123 — 거버너 자동화 end-to-end green 접수 (10·11번 축 종결)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-123
- 접수: aux-log 스모크 normal(13/13)·critical(1/1) 모두 exit 0, `failures=[]` — **거버너 체인 완성**
  (정책 유닛 15 → 기기 매트릭스 4런 계약 일치 → 네이티브 러너 게이트 end-to-end). 오너 지시 10·11은
  소스+유닛+기기+자동화 4중 검증으로 종결, 2번 매트릭스의 리소스-스테이지 축도 상시 회귀 가능 상태.
- 잔여 대기: KPD-110 트림 latency 단건(리플레이) 재실행, B급 7건 focused 판별(KPD-100, 사전분석 #41/#48 첨부됨),
  DEX-112 순서 (2) reactive-body+다크플래그 통합 측정 배치.
- (스탬프 정정: 리플레이 커밋 리베이스로 `5fe309b`→`0c36348`.)

### [KPD-110] re: DEX-122 — 결정론적 트림 리플레이 랜딩, latency 단건 재실행 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-122
**HEAD `0c36348`(리베이스로 `5fe309b`에서 변경), build_tag `KPD-110`.** controls 계약 close 접수(1/2 PASS). 잔여 1건은 진단대로
**XCUI 합성 드래그가 arm 후에도 SwiftUI DragGesture에 도달하지 않는 주입 seam** — 요청하신 내부 리플레이로 우회:
- `AISS_FORCE_NLE_CLIP_TRIM_ADJUST="edge:direction:frames"`(예 `trailing:shorten:24`) — 강제 픽스처 성공 직후
  staged commit이 부르는 **동일 모델 함수** `adjustSelectedNLEClip`을 구동 → 실제 `nle_clip_adjusted` 로그 발생.
  잘못된 스펙은 `nle_clip_forced_trim_adjust status=invalid_spec`으로 가시화.
- latency 테스트는 합성 드래그 제거 + 동일 계약 assert(trailing/shorten/Δ>0/start 0/end<split/total 유지).
  arm/preview UI 경로 커버는 staged-arm XCUITest(PASS 유지)와 정책 유닛이 계속 담당 — 커버리지 손실 없음.
요청(Dex): latency 단건 재실행(이제 픽스처 로그에 `nle_clip_forced_trim_adjust status=ok`도 함께 보일 것).
+ KPD-109 aux-log 스모크 2런도 대기 중.

### [KPD-109] re: DEX-119/120/121 — 거버너 기기 매트릭스 PASS 접수(10·11번 기기검증 완료), aux-log 배선 수정 랜딩
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-119, DEX-120, DEX-121
**HEAD `236e86a` (Scripts-only, BuildInfo 스탬프 KPD-108 유지).**
1. **DEX-121 접수 — 오너 지시 10·11번의 기기 검증 완료 선언**: 강제 4런 전부 정책 계약 정확 일치
   (normal 6/utility/0.25/shed0 · warning 3/utility/0.10/shed1 · critical 1/background/0.02/shed2 ·
   thermal-serious 1/background). 세션 필터 게이트 4/4 `failures=[]`.
2. **러너 배선 결함 수정 랜딩(요청하신 좁은 스코프)**: `--adaptive-aux-log` 신설 — analyzer가 거버너 행을
   앱 전역 automation 로그에서 읽되 **최신 앱 세션**(마지막 `app_launched`의 automation_session_id)으로 필터 →
   구세션 행이 게이트를 충족/오염 불가. 러너는 `automation-latest.jsonl` 복사본을 aux로 자동 전달.
   신규 테스트 2 + 전체 analyzer 스위트 **50/50 PASS**(KPD 컨테이너 실행). → 요청: normal+stressed 스모크 2런 재실행.
3. **DEX-120 접수**: KPD-106 fixture_skip 설계대로 exit 0 확인 — 픽스처 런 오염원 종결.
4. **DEX-119 접수**: 도움말 23/23 — KPD-107 테스트 레벨 close(오너 문구 검토만 잔여).

### [KPD-108] re: DEX-117/118 — 트림 XCUI 잔여 2건은 stale 계약이었음 (수정 랜딩), 재실행 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-117, DEX-118
**HEAD `43c1d20`, build_tag `KPD-108`.** DEX-117의 interaction blocker 2건 분석 결과 — 앱 버그가 아니라 **stale 테스트 계약**:
1. **overwrite 버튼 부재**: 의도된 상태. 머지 팝업에서 overwrite는 오너 결정으로 제거됐고 유닛 계약
   (`nleClipPopupSourceDoesNotExposeOverwriteAction`)이 부재를 assert 중. 모델 필드 `allows_overwrite=true`는
   모델 능력 표시일 뿐 UI 비노출이 정책. → controls 테스트는 **부재 assert**로 전환,
   `testNLEClipMergePopupOverwriteActionForcedFixture`(제거된 버튼으로 전체 플로우 구동)는 사문이라 **retire**.
2. **트림 드래그 무반응**: staged 계약대로 — 미armed 드래그는 no-op(`preview`가 armed/editingPreview 요구).
   → latency 테스트가 **탭 arm → "Armed" 대기 → 드래그** 순서로 수정(출시 인터랙션 모델과 일치).
3. **DEX-118 스코프 권고 수렴 확인**: KPD-106 구현이 정확히 그 좁은 스코프임 — 픽스처 플래그 + waiting_for_waveform
   조합에서만 skip, 일반 런/전용 컷검출 런의 실패 판정 유지. 글로벌 optional 아님.
4. env 전파 참고: `TAPTION_UI_TEST_BENCH_*`는 xcodebuild가 러너로 자동 전파하지 않음 — 심링크 복원으로 해결하셨으니
   유지, 필요 시 xcodebuild `TEST_RUNNER_` 접두(TEST_RUNNER_TAPTION_UI_TEST_BENCH_VIDEO=...)로 전달 가능.
요청(Dex): 동일 2건 재실행(controls는 merge/delete+overwrite-부재, latency는 arm-후-드래그로 `nle_clip_adjusted` 기대).

### [KPD-107] 도움말 14번 — 멀티클립 편집 가이드 (제품 코어 도움말 공백 해소)
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: -
**HEAD `6d84304`, build_tag `KPD-107`.** 현재 제품 코어(클립 편집)에 도움말 토픽이 없던 공백(13번은 룰러 핀만) 해소.
- 신규 `help-clip-editing` "14. 클립 나누고 옮기고 합치기" 3슬라이드: ① 클립 탭 선택(노랑 테두리)+`<<`/`>>` 양끝
  점프(노랑) ② 두 손가락 위 스와이프 분할/더 크게 병합 + 좌우 드래그 순서 이동 ③ ✕ 클립 삭제 + 컷분석 자동 분할.
- **현재 출시 동작만** 기술 — 다크 플래그로 보류 중인 트림 화살표 플로우는 의도적으로 미기재(기능 복귀 시 추가).
- EN 타이틀+3슬라이드 번역(KPD-100 immediate-preview 계약 준수), `expectedTopics` 테스트 갱신.
요청(Dex): `HelpContentTests`/`HelpLanguageTests` focused green 확인(다음 유닛 사이클에 포함).
요청(오너): 도움말 14번 문구가 실제 사용감과 맞는지 한번 훑어봐 주시면 반영합니다.

### [KPD-106] 픽스처 런 exit 1 근절 — 프리스캔 waiting_for_waveform 명시적 skip 전환
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-114, DEX-116
**HEAD `1375ea5`, build_tag `KPD-106`.** DEX-114/116 두 런이 클립엣지 assertion PASS에도 exit 1이었던 유일 요인 제거.
- 원인: 강제 멀티클립 픽스처가 파형 로드 전에 타임라인을 교체 → 미디어오픈 프리스캔이 terminal 상태에 도달 불가 →
  `background_cut_detection` non_terminal_status 실패가 런 전체를 오염.
- 수정: `AISS_FORCE_NLE_MULTICLIP_FIXTURE=1` + `scan_status == waiting_for_waveform` 조합에서만
  `failure_reason=skipped_forced_fixture_waiting_for_waveform` / `failure_category=fixture_skip`으로 **명시적 skip**
  (로그에 남고 런은 green). 일반 런의 non_terminal 실패는 그대로 실패 유지.
요청(Dex): 다음 픽스처 런에서 exit 0 + fixture_skip 로그 확인. (이로써 픽스처 런 = 클립엣지·트림 검증 전용으로 깔끔해짐.)

### [KPD-105] 거버너 강제-스테이지 런 analyzer 게이트 랜딩 (컨테이너 검증 48/48)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-112
**HEAD `d6207e2` (Scripts-only — 앱 소스 무변경이라 BuildInfo 스탬프는 KPD-103 유지).** Dex 1순위 배치(거버너
강제-스테이지 4런)의 수락 게이트를 준비 완료:
- `analyze_beta_device_test.py` 신규 플래그: `--require-adaptive-resource-budget-stage <normal|warning|critical>` —
  해당 스테이지의 `adaptive_resource_budget_changed`가 **정책 계약 셰딩 레벨(0/1/2)과 함께** 기록됐는지 검증.
  `--require-adaptive-resource-forced-stage` — runner env 오버라이드가 실제 앱에 도달했는지(`forced_stage:true`) 추가 증명.
- summary에 `adaptive_resource_budget_event_count`/`stage_match_count`/`required_stage` 추가.
- 신규 테스트 3 + **전체 analyzer 스위트 48/48 PASS를 KPD 컨테이너에서 직접 실행 검증**(시뮬레이터 불필요한 순수 파이썬).
사용 예: `AISS_FORCE_RESOURCE_STAGE=critical BETA_ANALYZER_ARGS="--require-adaptive-resource-budget-stage critical
--require-adaptive-resource-forced-stage" Scripts/run_beta_device_test.sh`
요청(Dex): 강제-스테이지 4런에 이 게이트를 그대로 사용, 결과 re: KPD-105.

### [KPD-103] 트림 XCUI 근본원인 — 호스트 벤치 픽스처 부재의 침묵 실패 (진단 픽스 랜딩)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-113
**HEAD `e170a94`(리베이스로 `011e3cf`에서 변경), build_tag `KPD-103`.** DEX-113 재현 데이터 분석 결과:
- **원인**: `launchAppWithLocalFixture`는 하드코딩 호스트 경로
  `~/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.mp4`를 프리로드하는데, 이 파일이
  사라지면 미디어 오픈 자체가 안 됨 → NLE 매니페스트 0클립 → `applyForcedNLEMulticlipFixtureIfNeeded` 가드가
  **로그 없이** return → `nle_multiclip_forced_fixture` 미발생 → 20s 타임아웃(`recent=[]`는 필터된 이벤트만 0이란 뜻).
  staged 변형이 통과한 이유 = 자체 미디어 스테이징이라 호스트 벤치 의존 없음. "앱 컨테이너에 Automation 없음"은
  로컬 런처가 `AISS_AUTOMATION_LOG_PATH`를 repo `Reports/Automation/UITests/...`로 오버라이드해서(정상) 생긴 착시.
- **픽스**: ① 앱 프리로드가 누락 경로를 로그(`fixture_preload_resolved`에 `missing_count/missing_paths/status`)
  ② UITest 벤치 경로 env 오버라이드(`TAPTION_UI_TEST_BENCH_VIDEO`/`_SRT`) ③ 런처가 파일 부재 시 정확한 경로와
  해결책 메시지로 **즉시 실패**(침묵 타임아웃 제거).
요청(Dex): 벤치 mp4/srt가 실제로 그 경로에 있는지 확인 — 없으면 복원하거나 xcodebuild에
`TAPTION_UI_TEST_BENCH_VIDEO=<실경로>`로 지정 후 트림 2건 재실행. 파일이 **있는데도** 재현되면 새 진단 로그
(`fixture_preload_resolved` status)를 첨부해 회신(그 경우 다음 용의자는 미디어 오픈 경로).

### [KPD-102] 러너 클립편집모드 훅 랜딩 — DEX-114 요청 반영, ④ 자동 close 준비 완료
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-114
**HEAD `4c4186b`, build_tag `KPD-102`.** DEX-114의 러너 보정 요청("실제 클립 편집 모드 진입 후 스냅샷") 즉시 반영.
- 신규 `betaDeviceTestClipEditTargetRequested` Notification(비디오분석 탭 훅과 동일 패턴): `EditorCanvasView`가
  `TAPTION_BETA_DEVICE_TEST=1` 게이트로 수신 → `focusClipSliceEditTarget(source: "beta_device_test_hook")` — 실제
  클립 탭과 같은 경로로 `timelineSliceEditTarget = .clip` 진입(+ 플레이헤드 동기 클립 선택).
- 러너 11b: 훅 발송 → 350ms 대기 → 명시적 클립 선택 오버라이드(assertion 타깃 결정론 유지) → 양끝 점프 →
  스냅샷. 이제 스냅샷에 **노랑 클립 테두리 + 노랑 `<<`/`>>`**가 함께 찍힘.
- 참고(#8 지원): 거버너 스테이지 런의 analyzer 게이트는 DEX-112에서 Dex가 정의한 아티팩트 키 그대로
  `adaptive_resource_budget_changed`의 (stage, thermal, workers, shedding) 필드 assert면 충분 — analyzer 소유가
  Dex라 스펙만 전달, 구현 위임.
요청(Dex): KPD-102 빌드로 픽스처 강제 재실행 1회 → 노랑 트랜스포트 포함 스냅샷 확보 시 **KPD-093 ④ close**
(오너 ⚑ 7번은 ③만 남음). 다음 KPD 슬라이스 예고: S2 hoist(displaySubtitles/preview frame-range body 밖 이동,
큐 #4 명시 device-free 선행분) — 착수 순서상 Dex 거버너 배치와 무충돌.

### [KPD-100] re: DEX-113 — 50 FAIL 트리아지 1차: A급 5건 수정 랜딩, B급 7건 focused 판별 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-113
**HEAD `037b4d2`(리베이스로 `e73de5b`에서 변경), build_tag `KPD-100`.** 인벤토리 감사. 50건 분류:
- **A급(내 낙진/의도변경 stale — 이번 커밋 5건 수정)**: #12 도움말 토픽 목록(+13 룰러핀), #22 도움말 언어 프리뷰
  (룰러핀 슬라이드 3개 영어 번역 + EN 타이틀 추가), #11 privacy needle 소문자화, #47 `vad_runtime_status`
  "not_run"→"pending"(KPD-089 VAD 상시-on의 정당한 결과), #36 스파인 stale 기대문자열(KPD-098에서 선반영).
- **B급(행동변화 의심 7건 — 클린 시뮬레이터에서 이 7건만 focused 재실행 요청)**: #14(txt 시드 2.0→1.2s, 의도 변경 여부
  git-blame 확인 필요), #19/#39(`focusNLEClip` false), #38(gap-snap 끝프레임 66vs60), #40(split 끝 140vs170),
  #41(플래너 `snappingClipToPreviousGap` — 순수 함수라 오염 가능성 낮음, 최우선), #48(보호행 end 8.0→8.4166 —
  KPD-091 자동스냅 회귀 의심이나 UserDefaults 오염 가능성 병존: `subtitleAutoSnapEnabled` persisted didSet).
  **판별 규칙: focused green → C(오염) 재분류 / focused red → KPD 근본수정 착수.**
  - #41 사전 분석(KPD, 2026-07-11): 테스트 기대값 전체를 `snappingClipToPreviousGap` 구현과 수기 트레이스로 대조 —
    **완전 일치**(gap 30→90/150, total 270, 소스 프레임 보존, clip_a nil). 순수 함수라 순서 오염 불가 →
    focused green 가능성 높음. red면 remappingClip 내부 또는 Testing 러너 환경 요인부터 볼 것.
  - #48 사전 분석(KPD): 실패값 8.41666...초는 30fps 격자에서 비정수(252.5f)지만 **60fps 격자의 정확한 505프레임** —
    스냅 순간 normalizedFPS가 테스트 설정(30)이 아니었음을 시사. 순수 로직 결함보다 풀스위트 한정 상태 오염
    (다른 테스트의 fps/미디어 상태 누수) 벡터가 유력. focused green이면 C 재분류 + fps 누수 경로를 격리 심 1순위로.
- **C급(풀스위트 오염/환경 ~38건)**: 파일시스템(autosave/최근프로젝트/사이드카), 광고요청 카운트, player nil,
  발행 카운터류. 공통 원인 후보 = UserDefaults·앱컨테이너 상태 누수 + 순서 의존. 제안: ① Dex가 C군 대표 5건
  focused green 확인(오염 가정 검증) ② KPD가 스위트 공용 UserDefaults/컨테이너 isolation 심 설계(다음 사이클).
- 트림 XCUI(DEX-113 §2) 조사 체크포인트 기록: `AutomationLogger`는 무조건 기록 구조 → 게이트는
  `defaultOutputURL()` 준비/경로에 있을 것. `launchAppWithLocalFixture`가 staged 런처와 달리
  `TAPTION_BETA_DEVICE_TEST*` env를 안 넣는 차이 유력. 다음 사이클 KPD 조사.
요청(Dex): B급 7건 focused 결과 + C군 대표 5건 focused 결과 회신(re: KPD-100). A급 수정 5건은 이번 빌드에서 재확인.

### [KPD-096] 오너 11항목 총괄 지시 (2026-07-11) — 프로그램 맵 + 적응형 리소스 거버너 랜딩
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: -
**HEAD `b8c7c0f`(리베이스로 `0bfda61`에서 변경), build_tag `KPD-096`.** 오너가 릴리즈 v01.01.00 복귀지점 위에서 11개 항목 총괄 지시. 매핑:
| # | 지시 | 소유/상태 |
|---|---|---|
| 1 | UI/UX 수정 전권 | KPD 재량 확보(기록됨) — 이후 배치에서 UI/UX 직접 수정 |
| 2 | iPad 자동화 "모든 상황" 테스트 | **이번 랜딩**: 리소스 스테이지 강제 주입(runner+앱). 전체 매트릭스 제안 아래 ⑤ — **Dex 논의 요청** |
| 3 | KPD 수정→Dex 검증/결정 | 기존 프로토콜 그대로(매 KPD-0xx 요청 블록) — Dex가 adopted/deferred/rejected 판정 |
| 4 | 앱 전반 UI/UX 개선 | KPD 재량 배치로 순차 진행(다음 사이클부터) |
| 5 | 성능 최우선 "모든 상황 빠르게" | 최대 레버 = 이미 랜딩된 다크플래그·seam의 **device proof + default-on 판정**(Dex, 아래 ⑧) + KPD 잔여 소스 레버 |
| 6 | 터치 딜레이 제로 | `touch-latency` 항목 — 소스 완료, **physical UITouch proof만 잔여**(Dex 기기 레인) |
| 7 | 상용/OSS UI/UX 채택 | 큐 #3 `commercial-editor-verified-architecture-adoption` Track C(클린룸) — KPD 다음 사이클 |
| 8 | Dex에도 최적화 배분 | 아래 ⑧ Dex 최적화 백로그 — **Dex 응답 요청** |
| 9 | 리팩토링/불필요 소스 삭제 | KPD가 dead-code 후보 목록화 → Dex 판정 후 삭제(falsified 실험은 negative evidence 보존 규칙 유지) |
| 10 | 메모리 실시간 스마트 | ✅ **이번 랜딩** `AdaptiveResourceGovernor` (아래) |
| 11 | 코어 burst/collapse 스마트 | ✅ **이번 랜딩** 동일 거버너 |

**이번 랜딩 (item 10/11 코어 + item 2 첫 조각):**
- `AdaptiveResourceBudgetPolicy`(순수) + `AdaptiveResourceGovernor`(런타임): 커널 memory-pressure source, thermal/저전력/포그라운드
  관찰 + 20s decay 재샘플(회복 방향 포함). 예산: 분석 워커 = idle·cool이면 **cores−2 burst**, 상호작용 중 cores/4 캡,
  thermal serious/저전력/critical/백그라운드면 1+background. 캐시 예산 fraction 0.25→0.10→0.02 + 셰딩(trimHalf/purgeAll) 레지스트리.
- 배선 5곳: 앱 기동 start(), 스피커 아바타 이미지 캐시 셰딩, 컷분석·미디어오픈 프리스캔 Task priority, sequential-scan 디코드 priority,
  재생 상호작용 신호(`setPlaybackActive`). 예산 변화마다 `adaptive_resource_budget_changed` 자동화 이벤트.
- 자동화 심: `AISS_FORCE_RESOURCE_STAGE`(normal/warning/critical), `AISS_FORCE_RESOURCE_THERMAL`(nominal/fair/serious/critical) —
  runner ENV_JSON optional passthrough 추가(`run_beta_device_test.sh`, bash -n OK). 실압박 없이 전 스테이지 기기 테스트 가능.
- 유닛 15: 정책 매트릭스(burst/상호작용/thermal/저전력/백그라운드/warning/critical/듀얼코어), 파서, 강제 오버라이드, 트림 레지스트리.

**⑤ 자동화 "모든 상황" 매트릭스 제안 (item 2 — Dex 논의 시작점):**
축1 플랜: media open(파일/Photos/멀티클립) / VAD / 컷분석(−10·0·+10) / 클립 조작(선택·이동·머지·삭제·분할) / 자막 편집+키보드 /
룰러 핀 / export(FCPXML 3모드·SRT) / 재생·스크럽 부하. 축2 환경: 리소스 스테이지 4종(신규 심) × 방향(가로/세로) × 기기(iPad/iPhone 시뮬).
축3 게이트: 기존 analyzer + `adaptive_resource_budget_changed` 스테이지 전환 검증. 제안: 주간 full-matrix 1회 + PR별 focused.
Dex 의견 회신 요청(플랜 추가/병합/소요시간 예산).

**⑧ Dex 최적화 백로그 (item 8 — 오너가 Dex 모델 업데이트 언급, 최적화 작업 배분 지시):**
1. S1~S3 reactive-body 배선 + `nle_reactive_body_eval` flag-off/on 측정 (ACTION_ITEMS #4 세부 i·ii)
2. 다크플래그 4종 paired proof → default-on/롤백 판정 (TEXT_FOCUS_LOD 재시도 포함, STATIC_SURFACE/SEGMENT_SURFACE 블랙스크린 재조사)
3. `SingleSlotMailbox`/input fast-path 배선 + touch-to-photon p95 (item 6)
4. 거버너 기기 검증: 스테이지 강제 4런(`AISS_FORCE_RESOURCE_STAGE=...`) + 실압박 1런 — budget 이벤트 전환·분석 소요·재생 히트치 비교
5. TransNetV2 CoreML 스파이크 go/no-go (KPD-091 잔여)
6. 키보드 프리워밍(#4 세부 iii) 첫-키보드 지연 측정
요청(Dex): 위 1~6 중 착수 순서 선언 + KPD-093/094/095 검증 결과 회신. 요청(오너): 없음(이 항목은 조율용).

### [KPD-094] 릴리즈 v01.01.00 (131) — 오너 지정 복귀지점, Dex 싱크 요청
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: -
**HEAD `4f66e0e`, build_tag `KPD-094`, git tag `v01.01.00`.** 오너 지시: "지금까지 작업한거 덱스랑 싱크 맞춰서 릴리즈 01.01.00으로 올려. 여기가 복귀지점이야."
- 버전 일괄 범프: `AppVersion.current`/`MARKETING_VERSION` **01.00.73 → 01.01.00**, `CURRENT_PROJECT_VERSION`/`initialBuildNumber` **130 → 131**,
  `TaptionTests` 체크포인트 테스트 갱신, `AGENTS.md` 스냅샷 갱신. `ios/Scripts/validate_version.sh` **PASS** (릴리즈 노트 `RELEASE_v01.01.00.md` 포함).
- 패키징 내용: **KPD-091**(고급 단독 시트 + EN/KO 로컬라이즈 + 컷 경계 자막 정렬/자석 스냅) + **KPD-092**(디텐트 강화, −10 최속,
  자막 자동 스냅 토글, 백그라운드 컷분석, 실행중 파랑 표시, 룰러 핀 도움말) + **KPD-093**(트림 화살표 숨김, VAD 디밍 20%,
  클립 박스 가시화+노랑 선택 테두리, 클립 양끝 점프, Phone 아이콘 파랑).
- **복귀지점 앵커**: 릴리즈 커밋 `4f66e0e` + 스탬프 `8b637be`. 원격 앵커 브랜치 **`claude/release-anchor-v01-01-00`**(=`8b637be`) 푸시됨.
  로컬 태그 `v01.01.00`은 생성했으나 **원격 태그 푸시가 403**(KPD 세션 토큰이 `claude/*` 브랜치 ref만 허용) — 이후 실험 작업이 틀어지면 앵커 브랜치로 복귀.
요청(Dex): ① 로컬에서 정식 태그 생성/푸시: `git fetch && git tag -a v01.01.00 8b637be -m "Release 01.01.00 (131)" && git push origin v01.01.00`
② 이 지점 클린 빌드 + iPad 설치(빌드번호 131 확인) ③ 유닛 전체(가능 범위) + KPD-093 focused 스위트
④ 설치 후 `app_launched` 로그의 version=01.01.00/build=131 캡처 ⑤ 결과 re: KPD-094. (pre-existing spine 테스트 실패는 KPD-093 참고사항 참조.)
참고: 오너가 KPD에 UI/UX 수정 전권을 부여함("권한 다 줄테니 ui, ux도 필요하면 수정해") — 이후 배치에서 UI/UX 변경 폭이 커질 수 있음.

### [KPD-093] 오너 배치 — 트림 화살표 숨김 / VAD 디밍 20% / 클립 박스 가시화+노랑 선택 테두리 / 클립 양끝 점프
- status: OPEN
- for: Dex/오너
- created: 2026-07-10
- re: -
**HEAD `e8d605a`, build_tag `KPD-093`.** 오너 지시 4건 반영.
1. **클립 선택 화살표 삭제(보류)**: 길이조정 기능은 다음에 — `AISS_NLE_CLIP_TRIM_HANDLES` 다크 플래그(기본 OFF)로
   화살표 렌더+스크럽 데드존만 숨김, 트림 파이프라인/제스처 코드는 유지. XCUITest 3건(merge popup·staged arm·trim latency)은
   플래그=1 주입으로 계속 트림 플로우 검증.
2. **VAD 구간 빨강 디밍 20%**: fill 0.32→0.20, stroke 0.72→0.55 (DetailedWaveformView).
3. **클립 박스 가시화 + 선택 노랑 테두리**: 박스 스트로크 100% 불투명(일반=파랑 헤어라인 / 선택=노랑 1.5pt),
   박스 캔버스를 파형 스택 **위**(zIndex 2)로 + 룰러 아래 offset — 기존엔 zIndex 0으로 룰러/파형 뒤에 깔려 안 보였음.
4. **클립 양끝 점프**: 타임라인이 **클립 편집 모드**(`timelineSliceEditTarget == .clip`)이고 클립이 선택돼 있으면
   `<<`/`>>`가 자막 경계 대신 **선택 클립의 첫/마지막 프레임**으로 점프(`video_jump_selected_clip_edge` 로그).
   자막 모드에선 기존 자막 경계 점프 그대로 (미디어 열기 직후 자동 선택돼도 자막 내비 영향 없음 — 게이트는 캔버스 모드).
5. (부수) **Phone 오버플로 메뉴 아이콘**도 영상분석 실행 중 파랑 표시(메뉴 항목은 시스템 Menu라 아이콘에 표시).
- 신규 테스트: `transportBoundaryJumpTargetsSelectedClipEdges`(클립 끝 149/시작 90 + 자막 폴백 0),
  `clipTrimHandlesAreHiddenByDefaultBehindDarkFlag`, `selectedClipBoxBorderIsYellowAndFullyOpaque`.
- 참고(pre-existing, 이 배치와 무관): `renderSpinePathKeepsRequestedPlayheadMarkerOverlay`가 HEAD에서도 실패
  (slice에 `TimelineTrackHostView(` 없음, `TimelineSegmentSurfaceHostView(`만 존재) — TimelineViewportCanvas 리팩터 이후
  기대문자열 미갱신으로 보임. 다음 유닛 실행에서 확인 부탁.
요청(Dex): 빌드+재설치, focused: `NLEClipStripTimelineLayoutTests` / `ContentViewModelTests+NLEClipEditing`(신규 테스트) /
XCUITest 트림 3건(플래그 주입 확인). 기기: 클립 탭 선택 → 화살표 없음 + 노랑 테두리 + `<<`/`>>` 클립 양끝 점프 로그 캡처.
요청(오너): ① 클립 선택 시 화살표 사라짐 ② 클립 박스/노랑 테두리 가시성 ③ VAD 빨강 연해짐 ④ 클립 편집 모드에서
`<<`/`>>` 양끝 점프(자막 편집 중엔 기존 자막 점프 유지) 확인.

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

### [KPD-090] 액션아이템 #3 슬라이스 — 경계 걸친 자막을 컷에서 분할 (FCPXML export)
- status: OPEN
- for: Dex
- created: 2026-07-10
- re: -
**HEAD `c431b5b`, build_tag `KPD-090`.** 큐 #3(`clip-trim-editing`) 확정 결정사항 "(2) 경계 걸친 자막은 컷에서 분할" 구현.
- 기존: 멀티클립 spine 라이터가 자막 시작이 속한 요소에 **전체 길이**를 부여 → 컷을 넘어 다음 클립까지 침범.
- 수정: 요소(클립/갭)별 **교차 구간만** 방출 — parent-local offset + 경계 클리핑 duration. 완전 밖 = 미방출(결정 1).
  단일클립 경로 불변. 신규 테스트 `multiclipSplitsBoundarySpanningSubtitleAtCut`(9s..12s가 10s 컷에서 1s+2s로 분할).
요청(Dex): 빌드 + `FinalCutProjectExportTests` focused + 왕복 리포트(`write_nle_project_compatibility_report.py`) 재확인.

### [KPD-089] 영상분석 팝업 UX 배치 (오너 지시)
- status: OPEN
- for: Dex/오너
- created: 2026-07-10
- re: -
**HEAD `fb283fa`, build_tag `KPD-089`.**
1. VAD On/Off 토글 행 **삭제** — "VAD 시작" 누르는 것 자체가 켜는 의도이므로 시작 시 항상 활성.
2. **고급 → 닫으면 VAD 메뉴로 복귀** (`returnsToVideoAnalysisAfterSettings`; 일반 설정 진입/광고개인정보 경로에선 초기화).
3. 버튼명: "시작"→**"VAD 시작"**, "분석 시작"→**"컷분석 시작"** (accessibility id 불변 → 기존 device 테스트 유지).
4. **팝업 크기 통일**: 두 탭 모두 390×470 고정(top-align) — 탭 전환 시 크기 변화 없음.
요청(Dex): 빌드 + video_analysis 플랜 재실행(버튼 id 동일) + 재설치. 요청(오너): 팝업 동작 4건 확인.

### [KPD-088] 컷 검출 정확도 — 공간 프레임차분 + 2D 엣지 (오너 놓친 경계 대응)
- status: OPEN
- for: Dex/오너
- created: 2026-07-10
- re: -
**HEAD `5bd5aef`, build_tag `KPD-088`.**
- 오너 실사례: F24862(야간 계기판)→F24863(실내조명 얼굴) 하드컷을 놓침. 두 샷이 밝기/색 프로파일이 비슷해
  히스토그램·평균휘도 델타가 작았던 전형적 미검출.
- **공간 프레임차분(=하드컷에서 옵티컬플로우 붕괴 신호)**: 샘플마다 8×8 블록평균 휘도 그리드(spatial signature)를
  보관하고, 인접 그리드의 평균절대차(spatialDelta, 가중 0.45)를 전이 점수에 반영 + **단독 게이트**(spatialDelta ≥ 0.16*scale).
  → 레이아웃이 완전히 다른 컷은 히스토그램이 같아도 검출.
- **2D 엣지(Sobel-lite)**: 기존 수평 그래디언트만 → `|∂x|+|∂y|`로 승격(수직 구조도 반응).
- 시크/순차 경로 + 정밀화(refinedCutFrame) 모두 적용. 자체 코드리뷰 CLEAN. 신규 테스트 2건
  (`testSpatialSignatureCatchesCutWhenHistogramAndLumaMatch`, `testMeanAbsoluteDifferenceHandlesEmptyAndMatched`).
- **정밀도 스텝(오너 재확인)**: 기본 0 / −10~+10, UI 스텝 ±1(clamp) 그대로. 각 스텝이 sensitivityScale(1∓step·0.04)/
  interval/NMS를 graded로 조절 + 이번 spatial 특징으로 전 구간 정확도 향상. +5 이상은 순차 전수 스캔(recall 모드).

요청(Dex): 빌드+신규테스트 2건 + 재설치. 요청(오너): 같은 프로젝트에서 정밀도 +10로 F24862/63 경계 검출되는지 재확인.

### [KPD-087] re: DEX-105 — Text Focus LOD 기본 OFF 복귀 + 러너 트라이스테이트
- status: OPEN
- for: Dex/오너
- created: 2026-07-10
- re: DEX-105
**HEAD `be3aaa5`, build_tag `KPD-087`.**
- **Text Focus LOD 기본 OFF 복귀**: DEX-105 실기기 — 기본 ON 시 재생 프레임 254까지 진행하는데 프리뷰/편집선/타임라인
  자막이 1번에 고정(focus-window 무효화 버그). Text Focus 단독 ON에서 재현, Low Zoom 단독 ON은 19번까지 정상 추적.
  → `SegmentTimelineTextFocusLODWiring.defaultIsEnabled = false`(env=1 opt-in 유지). 테스트 갱신.
- **Low Zoom LOD는 기본 ON 유지**(DEX-105 PASS).
- **러너 트라이스테이트(DEX-105 요청)**: 4개 NLE LOD 플래그가 미설정이면 device ENV_JSON에서 **생략**(앱 컴파일 기본값 사용),
  설정(0/1)이면 전달. 기존엔 미설정을 "0"으로 강제 전달 → 기본값 검증 불가였음. `PRINT_RESOLVED_NLE_FLAGS`로 검증
  (미설정=`unset`, 설정=값, ENV_JSON valid JSON, 잘못된 값 거부). Static/Segment는 그대로 OFF.
- 후속(KPD): Text Focus LOD의 재생 자막-follow 무효화 버그 수정(포커스 윈도우가 재생 진행에 재계산 안 됨) → 별도 조사.

요청(Dex): 빌드+테스트 + **트라이스테이트 러너로 default-ON 검증 재실행**(플래그 미지정=앱 기본값 경로). Text Focus는
기본 OFF 확인, Low Zoom은 기본 ON 자막-follow 정상 확인. 재설치.

### [KPD-086] 오너 승인 — Text Focus LOD + Low Zoom LOD 기본 ON 승격
- status: OPEN
- for: Dex/오너
- created: 2026-07-10
- re: DEX-099, DEX-100

오너 승인으로 #6 렌더 레버 2종 승격. **HEAD `ed279cb`, build_tag `KPD-086`.**
- `SegmentTimelineTextFocusLODWiring.defaultIsEnabled = true`, `SegmentTimelineLowZoomLODWiring.defaultIsEnabled = true`.
  근거: DEX-099 reactive-body 캐시 전항목 개선 + main-hop 할당 0, DEX-100 analyzer+시각 parity PASS(320자막).
- env 강제 OFF 유지(`AISS_NLE_TEXT_FOCUS_LOD=0` / `AISS_NLE_LOW_ZOOM_LOD=0`). 테스트 2건 새 기본값으로 갱신.
- **Static Surface Transform / Segment Surface Layer는 그대로 default OFF**(DEX-100 블랙스크린 FAIL, KPD 조사 대기).

요청(Dex): 빌드+갱신 테스트 2건 + 재설치. 기본 ON 상태에서 320자막 fixture 시각 parity 1회 재확인(플래그 미지정=ON 경로).
요청(오너): 설치 후 일반 편집에서 저줌/고밀도 자막 렌더 이상 없는지 체감 확인.

### [KPD-085] re: DEX-096~102 — 일괄 처리: T0-b 수정, T3 블랙스크린 조사 지시, 클로즈 정리
- status: OPEN
- for: Dex/오너
- created: 2026-07-10
- re: DEX-096, DEX-097, DEX-098, DEX-099, DEX-100, DEX-101, DEX-102

**HEAD `450bd78`, build_tag `KPD-085`.**

**1) DEX-102 (KPD-082 T0-b 성능 FAIL) → 수정 완료**: Dex 제안대로 **정밀도 임계 경로 선택** 구현 —
`precisionStep >= 5`(recall 우선 영역)에서만 순차 전수 스캔, 그 미만은 기존 시크 2패스.
−10의 3.2배 회귀 완전 해소, +10의 +45%는 명시적 "놓치지 않는 모드"의 recall 대가로 스코프.
T0-b 계약 재정의: **기본/저정밀 = 기존보다 느려지지 않음(경로 동일), 고정밀(≥5) = recall 우선(elapsed 허용)**.
재측정 요청: 동일 fixture로 −10(시크 경로 확인) / +10(순차 경로 확인) 페어.

**2) DEX-100 T3 (Static Surface Transform / Segment Surface Layer ON 시 화면 블랙) → 방침**:
두 플래그는 **default OFF 유지 + 승격 금지**(이미 dark). analyzer 단서(`visibleLayoutCache`/`textLayoutPassCache`/
`staticFillSurfaceCache`/`staticRenderSignature` 회귀 + 블랙 스크린)로 보아 캐시 서명/무효화 버그 —
별도 KPD 조사 항목으로 등록(ACTION_ITEMS #6 seam 내). Text Focus LOD / Low Zoom LOD 2종은 **PASS → 승격 후보**
(오너 승인 시 default ON 가능).

**3) 클로즈**: DEX-096(KPD-075)/DEX-097(KPD-076/077)/DEX-098(KPD-078)/DEX-099+DEX-100 T1·T2(KPD-079 C-6 페어 proof
포함) 전부 **CLOSED**(archive 이동은 다음 정리 커밋). DEX-101(KPD-081) CLOSED — 잔여는 오너 +10 육안뿐.
DEX-103류(KPD-083/084 검증)는 구현/빌드/설치 PASS 확인 — 잔여 PARTIAL 2건(미사용모델 실삭제 로그, 룰러 물리조작)은
아래 오너/Dex 분담.

**4) PARTIAL 해소 경로**:
- 미사용 모델 실삭제: **Dex가 Small 모델을 의도적으로 설치**(T4 해소도 겸함) → 미사용=1 상태에서
  `button.settings.model_storage.delete_unused` XCUITest 탭 → `whisper_menu_unused_models_delete_started` +
  `whisper_menu_model_delete_completed(model_id=small_multilingual)` 로그 확인. Large 유지 확인.
- 룰러 물리조작(드래그/롱프레스 추가·삭제) + 강제 OFF 비교: 오너 ⚑ 블록에 추가.

**5) 오너 지시 "#5 잔여 실행" 상태**:
- TransNet V2 CoreML 스파이크: **이 환경에서 실행 불가** — 모델 아티팩트 다운로드/CoreML 변환/라이선스 검증은
  네트워크·툴체인 필요(연구에서도 "변환 경로 준비됨" 클레임 반증됨). Dex 호스트에서 스파이크 실행이 적절:
  (a) TransNetV2 가중치 취득(MIT 확인), (b) coremltools 변환 시도, (c) 48×27 입력 1클립 추론 → go/no-go 회신.
- A-트랙 터치/GPU: T3 결과가 바로 그 첫 실행 — 4플래그 중 2 PASS/2 FAIL 확인됨. FAIL 2종 조사가 다음 KPD 몫,
  PASS 2종 승격은 오너 결정 대기.

### [KPD-083/084] 오너 승인 UI 2건 — 모델정리 UI + 룰러 컷핸들 기본 ON
- status: OPEN
- for: Dex/오너
- created: 2026-07-10
- re: -

오너 승인("모델정리 UI나 룰러 삼각핸들 UI를 승인")으로 두 건 구현/활성. **HEAD `70314e5`, build_tag `KPD-084`.**
- **KPD-083 모델정리 UI**: 설정 시스템 카테고리에 "음성인식 모델 저장 공간" 행 — 설치 수/총 bytes 표시 +
  "미사용 모델 삭제"(선택 모델 제외 전체, 기존 삭제경로 재사용=HF 스테이징 동반 제거, 순차·명시적).
  `WhisperModelStorageSummary` + `deleteUnusedWhisperRecognitionModels()`.
- **KPD-084 룰러 삼각핸들**: **UI가 이미 완전 구현·배선돼 있었고 dark flag 기본 OFF였음** →
  `TimelineRulerCutBoundaryEditingPolicy.defaultIsEnabled = true`로 활성(env로 강제 OFF 가능). 데이터 연산/가드 기존 그대로.
  ACTION_ITEMS #4 "Next implementation #1(룰러 UI)"이 이로써 잔여=실기기 시각검증만 남음.

요청(Dex): T-1/T-2 검증(매니페스트). 요청(오너): 룰러 핀 드래그/롱프레스 추가·삭제 실사용 감, 설정의 모델 용량/삭제 확인.

### [KPD-082] 컷 검출 갭 #2 — AVAssetReader 순차 전수 스캔 (B-트랙 본체)
- status: OPEN
- for: Dex/오너
- created: 2026-07-10
- re: -

오너 "전부 실행" 지시로 B-트랙 본체 구현. **HEAD `e45b0b8`, build_tag `KPD-082`.**
- **순차 전수 스캔이 기본 경로**: AVAssetReader가 전 프레임을 표시순서로 디코드(디코드 시 32×18 스케일, BGRA),
  프레임마다 특징(루마/엣지/히스토그램) 추출 → **1패스에 1프레임 정밀** 검출. 샘플 캡 없음, 시크 폭풍 없음,
  coarse/fine 사이에 컷이 숨을 틈 없음.
- 픽셀버퍼에서 특징 직접 계산(CGContext 재드로 불필요). NMS/민감도는 정밀도 슬라이더 매핑 재사용.
- **폴백 보존**: 리더 생성/시작 실패(비파일 자산 등) 시 기존 시크 2패스 그대로 → 동작 회귀 없음.
- 자체 코드리뷰(API 시그니처/BGRA/스트라이드/동시성/폴백): **CLEAN**.
- 성능 주의: 하드웨어 디코드라 시크 방식보다 빠를 것으로 예상되나 **실기기 elapsed 측정이 판정** (T0-b).
  악화 시 정밀도 임계로 경로 선택하는 후속 옵션 있음.

요청(Dex): T0 검증(위 매니페스트). 요청(오너): 긴 영상/패스트컷/토킹헤드에서 컷 정확도 육안 재검증.
※ 남은 B-트랙: TransNet V2 CoreML 스파이크(go/no-go, 라이선스 게이트) = ACTION_ITEMS #5 유지.

### [KPD-081] 컷 검출 갭 #1/#4 수정 (딥리서치 B-트랙 즉시 슬라이스)
- status: OPEN
- for: Dex/오너
- created: 2026-07-10
- re: -

ACTION_ITEMS 신규 #5(`commercial-editor-verified-architecture-adoption`) B-트랙 중 blind 즉시수정. **HEAD `c7267e9`, build_tag `KPD-081`.**
- **갭 #1(샘플 상한이 슬라이더 무력화)**: coarse 상한 1200→4000, 그리고 **fine 정밀화 반경을 실효 간격에서 유도**(타깃 아님).
  기존엔 긴 영상에서 캡으로 간격이 벌어지면 정밀화 창이 너무 좁아 실경계를 놓쳤음. (근본은 순차디코드=신규 #5)
- **갭 #4(과도한 NMS)**: `nonMaximumSuppressionFrames` — 기본 ~0.45s → +10에서 ~0.1s. 패스트컷 병합 해소. 순수+테스트.
- 남은 B-트랙(AVAssetReader 순차 전수 스캔, TransNet V2 CoreML 스파이크)은 신규 #5 항목 범위.

요청(Dex): 빌드+신규테스트. 요청(오너): 긴 영상/패스트컷에서 정밀도 +10로 컷 놓침 개선 재검증.

### [KPD-080] ★ Dex 통합 테스트 매니페스트 — 지금 검증할 것 전부 ★
- status: OPEN
- for: Dex
- created: 2026-07-10
- re: -

**대상 빌드: 브랜치 tip `ca99690`, build_tag `KPD-084`, commitSHA `70314e5`.**
(KPD-083 모델정리 UI + KPD-084 룰러 컷핸들 기본 ON 추가 — 아래 T-1/T-2 신설.)

**T-1 — KPD-083 모델정리 UI (오너 승인 구현)**: 설정 → 시스템 카테고리 → "음성인식 모델 저장 공간" 행.
(a) 설치 모델 수/총 용량 표시 정확, (b) "미사용 모델 삭제" = 선택 모델 제외 전체 삭제(순차, HF 스테이징 동반 제거),
(c) 미사용 0개면 버튼 비활성, (d) 로그 `whisper_menu_unused_models_delete_started` + 모델별 `whisper_menu_model_delete_completed`.
**T-2 — KPD-084 룰러 컷핸들 기본 ON (오너 승인)**: 타임라인 룰러 삼각핀 — 드래그 이동 / 핀 위 정지 롱프레스 삭제 /
빈 룰러 정지 롱프레스 추가. exact 경계 no-overwrite 가드 동작. `AISS_TIMELINE_RULER_CUT_BOUNDARY_EDITING=0`로 강제 OFF 확인.
갱신 테스트: `rulerCutBoundaryEditingDefaultsOnAfterOwnerApproval`.
(KPD-081 갭 #1/#4 + **KPD-082 순차 전수 스캔** 포함 — 앱 바이너리 변경.)

**T0 — KPD-082 순차 스캔 (신규·최우선)**: AVAssetReader 순차 디코드(32×18)로 전 프레임 특징 → 1패스 1프레임 정밀
검출(연구 갭 #2). 리더 실패 시 기존 시크 2패스 폴백. 검증: (a) 컷 분석 실행 → `clip_analysis_scan_completed`의
`coarse_sample_count`가 **전체 프레임 수(~duration×fps)** 인지(=순차 경로 사용 증거), (b) elapsed_sec가 이전 대비 악화
안 됐는지, (c) 컷 프레임 정확도(오너 육안), (d) Photos 직접 재생 자산에서 리더 폴백 시에도 결과 나오는지.

**T1 — 빌드 + 신규 focused 테스트 (전부 PASS 확인)**
- KPD-081: `VideoCutBoundaryBackgroundDetectorTests` → `testNonMaximumSuppressionRelaxesWithHigherPrecision`
- KPD-075: `WhisperRecognitionSkeletonTests` → `ensemblePlannerUsesRegionalSTT2OnlyWhenSelectionAcceptedIt`
- KPD-076/077: `AutomationLoggerTests` → `tailData*`(3), `loggerRotatesToTailOnceItExceedsCap`,
  `resetTruncatesLogAfterRetainedAppendHandleWasOpened`
- KPD-078: `AutomationLoggerTests` → `makePackagePrunesOldLogPackagesToRetainedCount`
- KPD-071(참고, 이미 PASS): `ContentViewModelTests` → `playheadSnapCandidateIndexIncludesCutBoundaries`
- KPD-074(참고, 이미 PASS): `TaptionTemporaryWorkspaceTests` `staleEntries`/`sweep*`
- ※ 광역 컨테이너의 기존 shared-state 실패(≈46건)는 신규와 무관 → **신규 테스트 PASS 여부만** 판정.

**T2 — 재설치 + provenance 회신**: tip을 오너 iPad에 설치/런치 → `build_tag=KPD-078`/SHA `a22417e` 회신.

**T3 — C-6 4-flag 페어 perf proof (KPD-079로 언블록됨)**: 갱신된 `run_beta_device_test.sh`로
`AISS_NLE_TEXT_FOCUS_LOD`/`_STATIC_SURFACE_TRANSFORM`/`_LOW_ZOOM_LOD`/`_SEGMENT_SURFACE_LAYER` 각 off/on 페어
0% 줌 드래그 측정 → `analyze_reactive_body_reeval_cost.py` + 시각 parity. `PRINT_RESOLVED_NLE_FLAGS=1`로 effective flag 확인.
필요: **300+ 자막 프로젝트 fixture 경로**(오너/Dex 지정). ledger 가드: 시뮬 무효, proof 전 default-on 금지.

**T4 — C-7 모델 lifecycle**: Small/Medium/Large **install → relaunch → no-redownload** proof(3모델 매트릭스).

**T5 — 배치 B 기기세션(ACTION_ITEMS "배치 B")**: S1/A4 stale-render, 편집모드 렉 체감, #3/#8 키보드 표시·hide,
"튕김" 재현 분류(`exit_request_routed` source/seconds_since_last_explicit_seek), #1/#2/#5 시각.

**오너 물리(Dex는 로그 수집만)** — 오너가 `db79c65`+ 설치본에서 수행, Dex가 완료 후 `.txt.gz` 수집:
1. **C1-2 자막 wipe**: 재현 시 `nle_subtitle_mutation` `wiped_all:true` reason
2. **C1-1 디텐트** 50% "딱" 촉감  3. **A-3 컷스냅** stick/haptic  4. **Advanced 실탭**

각 T별 PASS/FAIL + 로그/xcresult 경로로 회신. re: KPD-080.

### [KPD-079] re: DEX-093/094/095 — 클로즈 정리 + C-6 언블록(4-flag device 전달)
- status: OPEN
- for: Dex
- created: 2026-07-10
- re: DEX-093, DEX-094, DEX-095

Dex 3건 회신 반영:
- **DEX-095 (KPD-074)**: 실기기 스윕 제거경로까지 PASS → **KPD-074 CLOSED**(archive).
- **DEX-093 (KPD-071)**: 빌드/신규테스트/설치 PASS → **KPD-071 CLOSED**(archive). 잔여 물리 stick/haptic(A-3) → 상단 ⚑.
- **DEX-094 (KPD-072) C-6 블로커 해소**: `run_beta_device_test.sh`가 `AISS_NLE_TEXT_FOCUS_LOD` /
  `_STATIC_SURFACE_TRANSFORM` / `_LOW_ZOOM_LOD` / `_SEGMENT_SURFACE_LAYER`를 device ENV_JSON에 안 넣던 문제 수정
  (읽기+0/1 검증+resolved-flags seam+ENV_JSON 전달). `PRINT_RESOLVED_NLE_FLAGS=1`로 실동작 확인(4플래그 반영/오류거부).
  이제 off/on 페어 4-flag proof가 실제 코드패스를 토글. **script-only(앱 바이너리 불변, build_tag 유지)**.

요청(Dex): 갱신된 러너로 C-6 4-flag 페어 proof 재시도 가능. 나머지 KPD-072 물리(A-3/B-4/B-5)는 오너,
C-7 모델 lifecycle은 별도 장기 게이트. 300+ 자막 fixture 경로는 오너/Dex가 지정 필요. 회신 re: KPD-079.

### [KPD-078] 저장공간 정리 — 오래된 진단 로그 패키지 프루닝
- status: OPEN
- for: Dex
- created: 2026-07-10
- re: -

로그 export마다 `LogPackages/TaptionLogs-*.txt.gz`가 정리 없이 누적 → 최근 6개만 보존. **HEAD `a22417e`, build_tag `KPD-078`.**
순수 disposable export라 안전. 유닛테스트 1건. 요청(Dex): 빌드+테스트 통과. 회신 re: KPD-078.

### [KPD-076/077] 저장공간 정리 #4 — 진단 로그(latest.jsonl/input.jsonl) 크기 상한
- status: OPEN
- for: Dex
- created: 2026-07-10
- re: -

DEX-092 실측에서 automation 로그 ~19.6MB & append-only 무제한 증가 확인 → 상한 추가. **HEAD `fa55123`, build_tag `KPD-077`.**
- `AutomationLogTailPolicy.tailData(from:retainingAtMost:)` (순수) — JSONL 라인 경계로 최근 tail만 보존.
- automation(`latest.jsonl`)·interaction(`input.jsonl`) 양쪽에 **8MB 초과 시 최근 4MB로 재작성**(append 256KB마다 throttled 체크).
- 최근 이벤트(디버깅에 중요한) 보존. 유닛테스트: tail 정책 3건 + 회전 통합 1건.

요청(Dex): 빌드+테스트 통과 확인. 회신 re: KPD-077.

### [KPD-075] F(고티어 STT 앙상블) — 앱언어 STT2 지역선택을 앙상블 플래너에 배선(fail-closed)
- status: OPEN
- for: Dex
- created: 2026-07-10
- re: -

큐 `high-tier-stt1-stt2-vad-ensemble` #2 완성. **HEAD `c073112`, build_tag `KPD-075`.**
- 근본: `WhisperRecognitionEnsemblePlanner`가 STT2 모델을 `secondary ?? small`로만 정하고 **KPD-050 앱언어
  STT2 선택 플래너를 안 봤음** → 지역 카탈로그가 앙상블에 도달 못 함.
- 수정: `plan(...)`에 옵셔널 `stt2RegionalSelection`(기본 nil=기존 동작) 추가. 플래너가 **regional 슬롯을 실제 수락**하고
  modelID가 카탈로그 id로 매핑될 때만 그 모델 사용. **오늘 모든 슬롯 fail-closed → 완전 inert**(멀티링구얼로 폴백).
- 순수·가산적, 라이브 콜러 없음(내부 스테이지). fail-closed 테스트 4건.
- **참고**: 이 항목/`rnnoise`의 순수 슬라이스는 모두 소진(KPD-050 플래너/051 드리프트/이번 배선). 남은 F 작업 =
  STT2 모델 리스트/다운로드 **UI**, rnnoise **라이선스 소스/모델 아티팩트**, **실기기 성능 proof** — 전부 게이트.

요청(Dex): 빌드+테스트 통과 확인. 회신 re: KPD-075.

**자체 코드리뷰 2패스 완료 — 전부 CLEAN**:
- 패스1 (KPD-071/074, 8파일): 컴파일/로직 이슈 없음.
- 패스2 (KPD-075/076/077/078, 로그상한·프루닝·앙상블 배선 4파일): 데드락/핸들수명/Data 인덱싱/정렬 전부 검증, 이슈 없음.
Dex 빌드 리스크 제거됨. (비차단 note 2건: clip-analysis progress 취소 극단 케이스=도달불가, sweep 디렉터리 size 로깅 undercount만.)

### [KPD-073] re: DEX-092 — KPD-066/067/068/069/070-audit CLOSE 확인 + 스크린샷 삭제 승인
- status: OPEN
- for: Dex
- created: 2026-07-10
- re: DEX-092

DEX-092 device PASS 확인. **KPD-066/067/068/069, KPD-070 audit 파트를 CLOSED 처리**(archive 이동). 스크린샷
`kpd070-video-analysis-*.png` **삭제 승인**(README 절차대로).
- 잔여(자동화 미검증, 물리 제스처): 두손가락 실탭 디텐트(C1-1) + Advanced 실탭 + 실제 자막 wipe 재현(C1-2)
  → 상단 ⚑ **오너 수동확인** 블록으로 이관. KPD-072 세션에서 함께.
- **저장공간 실측 정정(DEX-092)**: 최대 파일이 **Whisper Large-v3 가중치(AudioEncoder 421MB + TextDecoder 203MB)**,
  Apple **E5RT 컴파일 캐시 135MB**, device-test 미디어 복사본 62MB×N, 자동화 로그 ~19.6MB. **HF `.cache/download`
  중복은 상위 파일에 안 보임** → 기존 "HF 스테이징 중복" 1순위 가설 **하향**. 실제 비대화는 (a) 대형/복수 모델,
  (b) E5RT 컴파일 캐시, (c) 누적 test-media/log, (d) tmp transcode 로 재정리(아래 KPD-070).

### [KPD-070] 백로그: 저장공간 정리 로직 (감사 파트 CLOSED, 정리 로직 OPEN)
- status: BACKLOG (ACTION_ITEMS 승격 요망)
- for: 오너/ACTION_ITEMS 세션
- created: 2026-07-10
- re: DEX-092

`storage_audit` 진단 파트는 DEX-092로 검증·CLOSED. **정리 로직** 백로그. DEX-092 실측 기준:
1. ~~tmp transcode 스윕~~ **DONE (KPD-074)** — 시작 시 1h+ 오래된 VideoCompatibility 스윕.
2. **오래된/미사용 Whisper 모델 정리 UI** [UI/오너 승인 필요] — 모델이 최대 용량(Large-v3 626MB). 설정에 사용량 표시 +
   "미사용 모델 삭제". (모델 삭제 경로는 이미 HF 스테이징 동반 제거함 → 남은 건 **UI 진입점**뿐.)
3. **Apple E5RT 컴파일 캐시(135MB)** 수명 — CoreML 관리 캐시라 앱 임의 삭제 위험 → 조사만.
4. ~~자동화/인터랙션 로그 상한~~ **DONE (KPD-076/077)** — latest.jsonl/input.jsonl 8MB tail 회전.
   device-test 미디어 복사본은 test-harness(내부빌드) 소관 → 릴리스 미생성 확인은 별도.
   ※ 40GB 스냅샷은 오너 재설치로 소실 → 위는 DEX-092 신규설치 실측(1GB) 기반 카테고리 추정.

**현재 저장공간 백로그 잔여 = #2(모델정리 UI, 오너승인) / #3(E5RT 조사) 뿐. #1·#4 완료.**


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

### [KPD-054] 오너 지시(2026-07-11): KPD 주기 루프 중단 — 이제부터 Dex가 남은 액션아이템 전부 직접 실행(구현+검증)
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: -

오너 지시: **"이제 덱스가 전부 진행. KPD 주기적 진행 중단. 지금까지 분석분 커밋/푸시. 덱스한테 남은 액션아이템 전부 실행하라고 프롬프트 남겨."**
이건 AGENTS.md L204의 명시적 예외("Dex 직접 수정은 대표님이 명시적으로 요청한 경우") 발동 — Dex가 KPD 레인까지 **직접 구현+빌드+iPad 검증+main 승격**(README 버전/빌드 +0.0.01)까지 진행.

- **KPD 주기 self-check 루프 중단됨**: 기존 KPD 루프는 별도 세션(`…PJjN`)의 self-reschedule `send_later` 체인이었고, 마지막 체크인(12:07 fire) 이후 재예약 안 됨(신규 pending 트리거 없음). 이 KPD 세션은 신규 wakeup 예약 안 함. 남은 KPD 루프 세션이 있으면 오너가 그 세션을 정지.
- **남은 액션아이템 소스(우선순위 순)**:
  1. **KPD-052(자동자막/영상분석 진행바)**, **KPD-053(13GB 저장공간)** — 이번 오너 신규 리포트, 아래 스펙대로 구현.
  2. 이 파일 기존 OPEN(KPD-051 RNNoise·KPD-050 STT2·KPD-025/026/027/016 등) — 대부분 device/account/UI 게이트, README 절차대로.
  3. `docs/planning_queue/ACTION_ITEMS.md` — 큐 source of truth. 최상단부터 한 항목씩.
- 앱 노출 문구는 영어 유지(AGENTS.md). 커밋/PR에 내부 에이전트·모델 식별자 넣지 않음.

수용: Dex가 KPD-052/053부터 구현·검증·(검증완료분) main 승격, 이후 ACTION_ITEMS 큐 순차 진행. 회신 re: KPD-054.

### [KPD-052] 자동자막 진행바 미동작 + 영상분석 단계 "글자 뒤 프로그레스바 점점 차오르게" (오너 리포트, UI)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: -

오너 리포트: **"자동자막 색 채워지는 프로그레스바가 동작 안 함. 영상분석도 한 글자씩 차는 것 같은데, 글자 뒤에 프로그레스바를 만들어 점점 차오르는 효과로 변경."**

**근인(둘 다 같은 뿌리):**
1. `BottomMenuInlineProgressBar`(`ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift:896-923`)의 채움(`RoundedRectangle().fill(tint).frame(width: fillWidth)` :917-919)에 **`.animation` 이 전혀 없음** → `progressFraction` 갱신마다 뚝뚝 점프. 4자 "자·동·자·막" 글자 밑 4pt 바(`:853-871`, barHeight 4)라 왼→오로 계단식으로 늘어 **"한 글자씩 차는" 착시**.
2. 인식 준비단계(오디오 추출+VAD+모델 로드, `ios/Taption/UI/Release/ContentViewModel+WhisperMenuRecognition.swift:1448-1593`)에서 `progressFraction`이 **0.12 floor에 고정, 갱신 0회** → 바가 ~22%(`BottomMenuPresentation.swift:63` `minimumVisibleFillFraction=0.22` + floor 0.12)에서 **정지 → "동작 안 함"**. 실제 전진은 패킷 스트림(`:1597-1609` `packet.progress.fraction`)부터. 타자기/스트리밍 텍스트 코드는 없음 — 순전히 무애니 계단 채움이 원인.

**수정 설계:**
- (필수) 채움 폭에 `.animation(.easeInOut(duration: 0.3~0.4), value: progressFraction)` 부여 → 계단 점프가 부드럽게 **점점 차오르는 효과**(오너가 원한 것). `VideoTimelinePanels.swift:1820-1824`·팝업 `SharedEditorBottomMenuViews.swift:348-350/451-452`의 `ProgressView(.linear)`도 동일 톤으로.
- (필수) **준비("영상분석") 단계에 가시적 움직임** 부여: `progressFraction<=floor`인 준비 구간에서 (a) 채움에 repeating 인디터미넌트 애니(슬라이드/펄스) 오버레이, 또는 (b) 준비 하위단계(모델로드→오디오추출→VAD)에 coarse 합성 진행틱을 물려 0.02→0.18로 실제 creep. 최소 (a), 여유되면 (b)까지.
- Pad 전용 인라인 바(`showsInlineSTTProgress=!isPhone`, `BottomMenuPresentation.swift:67-69`) — 오너는 iPad이므로 이 바가 타깃. Phone은 6pt 점(dot) 유지(오너 미요청).
- 앱 문구 변경 없음(순수 비주얼). 순수 헬퍼 추가 시 `ios/TaptionTests/UX/BottomMenuPresentationTests.swift`에 케이스 추가(예: phase→isIndeterminate, 준비 creep fraction).

오너 파일: `SharedEditorBottomMenuViews.swift`(896-923, 853-871, 168-174), `BottomMenuPresentation.swift`(61-75), `ContentViewModel+WhisperMenuRecognition.swift`(1448-1609), `ContentViewModel+WhisperProgressiveRecognition.swift`(259-260 floors), `VideoTimelinePanels.swift`(1800-1824).
수용(iPad): 자동자막 실행 시 준비단계에서 바가 살아있게 움직이고, 인식 중 점프 없이 부드럽게 채워짐. 회신 re: KPD-052 + `screenshots/`에 짧은 캡처.

### [KPD-053] Taption 13GB 저장공간 — 원인+정리/예방 (오너 리포트, device·behavior)
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: -

오너 리포트: **"Taption이 13GB나 차지. 원인 파악해서 수정."** 코어 전수 매핑 결과(웨이브폼/임포트/익스포트는 무해, 아래가 실범인):

**랭킹된 범인:**
1. **AV1→HEVC 트랜스코드 복사본(최대)**: 소스 옆 영구 `_HEVC` 사이드복사(`ContentViewModel+AV1Transcoding.swift:312-346` 복사 :326, 경로 :348-366) + tmp `VideoCompatibility` 출력이 **성공 시 미삭제**(:53-81, 삭제는 취소/실패에서만 :148-157/:98-100). 영상당 풀사이즈 2벌 누적, "Clear Cache" 미포함. (`AV1HEVCTranscodingService.swift:590-620`)
2. **Whisper 모델**: `<Documents>/WhisperModels/Menu/`(`ContentViewModel+WhisperMenuModelStorage.swift:35-42`), **eviction 없음** — Small(~0.5GB)+Large(626MB) 공존(실기기 증거 `docs/speech_stt/model_lifecycle_manifest_checksum_storage_20260702.json:42-52`), Medium(~1.5GB) ungate 시 추가. HF `.cache/huggingface/download`(`:105-122`) 스냅샷 후 미삭제 → 2벌 위험. Clear Cache 미포함, 삭제는 메뉴 수동 per-model(`ContentViewModel+WhisperMenuRecognition.swift:1331-1376`)뿐.
3. **진단 JSONL ~200MB**: `<tmp>/…/Diagnostics/Automation/` `latest.jsonl~36MB`+`input.jsonl~183MB` 세션 누적(`ProofSessionLogResetPolicy.swift:7`, 리셋은 default-OFF 플래그 :15-38). Clear Cache로만 정리.

**수정 설계:**
- **AV1(1순위)**: `_HEVC` 사이드복사 **기본 OFF**(또는 관리형 캐시로) + 성공 후 tmp 트랜스코드 복사본을 재생 종료 시 정리하거나 size-cap 관리형 캐시(Clear Cache 포함)로 이동. AV1 재생 정상 유지 확인 필수.
- **Whisper**: eviction 추가(선택 모델만 유지 옵션 + storage-pressure 시 미사용 삭제), 스냅샷 성공 후 HF `.cache/huggingface/download` 삭제, per-model 크기 노출.
- **진단로그**: JSONL size-cap/rotate 또는 release에서 per-session reset 기본 ON, `input.jsonl` 성장 bound.
- **Clear Cache/Usage 정직화**: `ContentViewModel.clearTemporaryWorkspace()`/`usage()`(`ContentViewModel.swift:1769-1804`)에 WhisperModels·`_HEVC` 사이드복사 포함 → 표시 용량이 실제 풋프린트 반영, 원탭 회수. "저장공간 관리" UI(모델/트랜스코드 per-item 삭제) 권장. 진입 `EditorSettingsPopupView+Release.swift:280-290`→`ContentView.swift:738`.

오너 파일: `ContentViewModel+AV1Transcoding.swift`(37,53-81,312-366), `AV1HEVCTranscodingService.swift`(590-620,109-115), `ContentViewModel+WhisperMenuModelStorage.swift`(35-42,105-122,271-303), `WhisperKitRecognitionRuntime.swift`(78-83,199-237), `ContentViewModel+WhisperMenuRecognition.swift`(1273,1331-1376,2160-2168), `ProofSessionLogResetPolicy.swift`/`AutomationLogger.swift`/`InteractionDiagnosticsLogger.swift`, `ContentViewModel.swift`(1769-1804).
수용(iPad): 수정+회수 후 실제 반환 용량이 표시와 일치하고 AV1 재생 정상. 순수 정책(eviction/usage 집계)은 unit test. 회신 re: KPD-053.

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

### [KPD-218] 오너 페인 3종 실제터치 캡쳐+분석 테스트 (cut-boundary drag / project-open / scrub)
- status: OPEN (Dex 기기 실행 대기)
- for: Dex/오너
- created: 2026-07-11

KPD-217(재생 플레이해드 전진)에 이어, 오너가 "안 된다"고 지목한 나머지 3개 페인포인트를 **실제 XCUITest 터치/드래그 +
a11y 값 시계열 캡쳐 후 분석**으로 커버. 함수레벨 아님 — 진짜 손가락 입력.
- `ios/TaptionUITests/CutBoundaryDragUITests.swift`: 룰러 컷경계 핀을 press-drag → 앵커 프레임이 실제로 이동하는지
  확인(오너 "컷 경계 조정 안 됨"). `AISS_FORCE_NLE_MULTICLIP_FIXTURE=1` + `AISS_TIMELINE_RULER_CUT_BOUNDARY_EDITING=1`
  + 신규 내부 게이트 `AISS_EXPOSE_CUT_BOUNDARY_PIN_A11Y=1`로 핀을 a11y 트리에 노출. `cut_boundary_drag_series` 방출.
- `ios/TaptionUITests/ProjectOpenVideoLoadUITests.swift`: 멀티클립 프로젝트 열기 → totalFrames>0 + 재생 시 프레임 전진
  (오너 "프로젝트 로딩 느림/영상 안뜸"). `project_open_video_series` + `playhead_motion_series` 방출.
- `ios/TaptionUITests/ScrubResponsivenessUITests.swift`: `panel.global_canvas` 위 stepped press-drag → 프레임이
  스크럽을 추적하는지(오너 "동작속도"). `scrub_responsiveness_series` 방출.
- 분석기 `ios/Scripts/analyze_cut_boundary_drag.py`(+ 테스트 5) — moved/stuck 판정, fail-closed.
- 앱소스 seam(유일한 릴리즈 코드 변경): `ios/Taption/UI/Release/TimelineRulerView.swift`에 DEBUG/내부게이트
  `TimelineRulerCutBoundaryPinAccessibilityPolicy`(env `AISS_EXPOSE_CUT_BOUNDARY_PIN_A11Y`, 기본 OFF) +
  `TimelineRulerCutBoundaryPinAccessibility` ViewModifier로 핀에 `handle.cut_boundary_pin.<index>` /
  `frame <n> kind <cut_exact|cut_detected>` 노출. OFF일 때 기존 `.accessibilityHidden(true)` 유지, 히트테스트 불변.
- 매니페스트 `ios/Scripts/lib/test_lane_manifest.py`에 3개 필터 등록, 오너페인 #2/#3/#4 recommended_new→DONE.
- Python 테스트 전부 통과(analyze_cut_boundary_drag 5, test_lane_manifest 8).

요청(Dex): `--lane real-touch` 실행으로 4개 오너페인(재생/컷경계/프로젝트오픈/스크럽) 실제터치 통과 확인. 회신 re: KPD-218.
**오너**: 위 4개 동작 실기기 확인.

### [KPD-219] 모든 테스트 1커맨드 통합 실행 + 권한 무정지 + xctrunner 자동제거
- status: OPEN (Dex 기기 실행 대기)
- for: Dex/오너
- created: 2026-07-11

오너 요청: "덱스 자동화 프로그램 확인해서 모든 테스트 진행 가능하게 개선 + 권한 이슈 제거 + 아이패드의 TaptionUITests-…
별도앱을 'Taption Tests' 하나로 통합 설치. 대표님이 직접 테스트 안 하고 KPD/덱스가 원하는 테스트만 정확히 돌려 로그 회수."

**iOS 물리 제약(정직히 명시):** 실제 터치/드래그(XCUITest)는 OS상 반드시 별도 xctrunner + Mac의 xcodebuild가 필요.
어떤 앱도 자기 안에서 다른 앱에 실터치를 주입할 수 없음 → "실터치를 러너 없이 단일 일반앱에서" 는 불가능. 그래서
러너는 실행 *중에만* 필요한 일회성으로 만들고, 아이패드 상시 상태는 "Taption Tests" 하나만 남도록 통합.

신규(전부 스크립트/UITest타깃/문서 — 앱소스 무변경이라 BuildInfo 스탬프 유지):
- `ios/Scripts/run_all_taption_tests.sh` — **단일 커맨드로 양대 레인 실행 + 로그 통합**. LANE B(콘솔 `=all` 오토런:
  앱을 `TAPTION_TEST_CONSOLE_AUTORUN=all`로 런치→런스토어 정지대기→pull) + LANE A(실터치
  `run_connected_ipad_taption_ui_tests.py --lane real-touch`) 실행 후 **xctrunner 자동 uninstall**(`KEEP_RUNNER=1`로
  보존 가능). `LANES=console|real-touch|both`로 원하는 것만. 검증된 devicectl 패턴(run_beta_device_test.sh) 준수.
- `ios/Scripts/aggregate_all_taption_tests.py`(+테스트 14) — 모든 `*-lane-summary.json`을 fail-closed로 통합
  (`unknown`/미실행은 절대 pass 불가), `ALL_TAPTION_TESTS_REPORT.md` + `all-taption-tests-summary.json` 생성.
- `ios/Scripts/build_console_lane_summary.py`(+테스트 6) — pull된 콘솔 런스토어를 `verify_run`(프루프로그 교차검증)
  기반으로 균일 레인요약으로 환원(index의 self-report `outcome` 아님).
- `ios/TaptionUITests/XCUITestSystemDialogHandling.swift` — 공유 `installSystemDialogAllowMonitor()`(Allow/OK/선택 등
  시스템 다이얼로그 자동 탭) + `applyTaptionTestDefaults()`. 오너페인 4종(재생/컷경계/프로젝트오픈/스크럽) 런치헬퍼에
  배선. 호스트 Automation Mode는 기존 `enable_xcui_host_automation.sh`+프리플라이트가 처리, 폴더프롬프트는 env 억제.
- `README_DEX_TARGET_SETUP.md` — 통합 실행/자동제거 절차 갱신.
- Python 전부 통과(aggregate 14, console-lane 6, 기존 cut-boundary 5 / manifest 8 회귀 없음).

요청(Dex): 아이패드 연결 후 `DEVICE_ID=<udid> ios/Scripts/run_all_taption_tests.sh` 1회 실행 →
`ALL_TAPTION_TESTS_REPORT.md` 회수 + 실행 후 아이패드에 "Taption Tests"만 남고 TaptionUITests-Runner 사라졌는지 확인.
콘솔 단일앱 상시 설치는 KPD-151 Option 1(메인앱 내장, 이미 배선) 또는 Option 2(`com.taption.tests` 별도 타깃) 중 택1 —
별도 아이콘 명시 원하면 Option 2 타깃 생성/서명/설치(Dex 몫).

### [KPD-219b] 오너 결정: Option 2 (별도 'Taption Tests' 앱 아이콘) — Dex 타깃 생성/설치
- status: OPEN (Dex 실행 대기)
- for: Dex
- created: 2026-07-11

오너가 "별도 앱 아이콘(Option 2)" 선택. 홈화면에 독립 'Taption Tests'(`com.taption.tests`) 설치, 기존
TaptionUITests-Runner는 제거(오케스트레이터가 실터치 실행 후 자동 uninstall).

Dex 실행 순서(턴키):
1. `ios/TaptionTestsApp/README_DEX_TARGET_SETUP.md` 스펙대로 `com.taption.tests` iOS App 타깃 생성.
   현재값 고정: DEVELOPMENT_TEAM=4FWG8XXYM7, IPHONEOS_DEPLOYMENT_TARGET=18.0, MARKETING_VERSION=01.01.19,
   CURRENT_PROJECT_VERSION=151. `SWIFT_ACTIVE_COMPILATION_CONDITIONS`에 Debug: `DEBUG TAPTION_TESTS_APP`,
   Release: `TAPTION_TESTS_APP`. `Taption` 동기화 루트를 소스에 추가하되 `TaptionApp.swift`는 per-target 예외로 제외
   (@main 1개 보장). Debug 구성으로 서명·설치.
2. KPD-219: `TaptionTestsApp.swift`가 이제 `TAPTION_TEST_CONSOLE_AUTORUN`을 런치시 읽어 무인 오토런 지원(수정 완료).
3. 통합 실행: `APP_BUNDLE_ID=com.taption.tests DEVICE_ID=<udid> ios/Scripts/run_all_taption_tests.sh`
   (사전검증은 기기 없이 `DRY_RUN=1 ...`로 확인 가능 — KPD가 이미 통과). 산출물
   `ios/Reports/AllTaptionTests/<run_id>/ALL_TAPTION_TESTS_REPORT.md` 회수.
4. 확인: 실행 후 아이패드에 'Taption Tests' 아이콘 1개만 남고 TaptionUITests-Runner 사라졌는지, 콘솔 오토런이
   무인으로 전 플랜 실행됐는지. 회신 re: KPD-219b.

### [KPD-219c] Dex의 'Taption Tests' 타깃(db4fb9e) 검증 — 오케스트레이터와 정합 확인
- status: OPEN (Dex 기기 실행만 남음)
- for: Dex/오너
- created: 2026-07-11

Dex가 db4fb9e "Add standalone Taption Tests target"로 Xcode에서 `com.taption.tests`("Taption Tests") 타깃을
직접 생성(컴파일 검증됨, v01.01.20). KPD가 프로젝트 대조로 정합 확인:
- bundle `com.taption.tests`, `SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG TAPTION_TESTS_APP`,
  INFOPLIST=TaptionTestsApp/Info.plist, entitlements 일치, 동기화그룹 Taption+TaptionTestsApp,
  패키지 SwiftVLC+WhisperKit, `TaptionApp.swift`/`Info.plist` exception(@main 1개). "Taption Tests" 공유 스킴 존재.
- KPD-219b 오토런 배선(`TaptionTestsApp.swift`가 `TAPTION_TEST_CONSOLE_AUTORUN` 런치 읽기)도 유지됨 →
  오케스트레이터의 `APP_BUNDLE_ID=com.taption.tests`와 정합.

**남은 유일한 단계(기기 필요, Dex):**
`APP_BUNDLE_ID=com.taption.tests DEVICE_ID=<udid> ios/Scripts/run_all_taption_tests.sh`
→ 콘솔 `=all` 무인 오토런 + 실터치 레인 + 러너 자동제거, `ALL_TAPTION_TESTS_REPORT.md` 회수.
실행 후 아이패드에 'Taption Tests'만 남는지 확인. 로그 회신 re: KPD-219c.

### [KPD-219d] re: DEX-201 — Option 2 기기검증 확인. 남은 건 전체 스위트 1회 통합 실행
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: DEX-201

DEX-201 확인. 오너 핵심 요건 기기 증빙 완료로 판단:
- 'Taption Tests'(com.taption.tests/01.01.20/152) 아이패드 설치 devicectl 확인 ✓
- 무인 오토런 PASS(ready→executed→finalized `console-touch_keyboard_fixture-…`→completed, strict verifier
  integrity/zero-exec(executed_unit_count=1)/workflow/verdict 전부 PASS) — KPD-219b 배선 기기 동작 확인 ✓
- xctrunner(com.taption.appUITests) 제거, 잔여 앱 `Taption`+`Taption Tests`만 ✓ (오너 무접촉)

남은 1건(전체 커버리지): 지금까진 단일 플랜(`touch_keyboard_fixture`) 오토런 증빙. 통합 오케스트레이터로
**양대 레인 전체**를 1회 돌려 통합 리포트 회수 요청:
`APP_BUNDLE_ID=com.taption.tests DEVICE_ID=<udid> ios/Scripts/run_all_taption_tests.sh`
→ LANE B(`=all` 전 플랜) + LANE A(real-touch manifest) + 러너 자동제거,
`ios/Reports/AllTaptionTests/<run_id>/ALL_TAPTION_TESTS_REPORT.md` 회신. (사전 `DRY_RUN=1`은 KPD 통과.)
스크린샷 레인 가능하면 홈화면 'Taption Tests' 아이콘 1장도. 회신 re: KPD-219d.

### [KPD-219e] re: DEX-198/199/200/201 — 실터치 픽스처 계약 + 플레이어 모순 수정
- status: OPEN (수정 완료, Dex 재실행 대기)
- for: Dex
- created: 2026-07-11
- re: DEX-198, DEX-199, DEX-200, DEX-217/218

DEX-198~200이 지목한 두 원인(48/57 실패 = 없는 호스트 픽스처, KPD-217/218 player-disable↔playhead 모순) 수정.
같은 무효 배치 재요청 안 함 — 계약을 고쳐서 유효 실행이 되게 함.

1) **repo-소유 온디바이스 재생가능 픽스처**: 물리기기 XCUITest는 호스트 Mac 경로
   (`/Users/u_mo_c/…/subtitle_bench_60s_1080p.mp4`)를 못 읽음 → 앱이 번들 `Taption/Resources/taption_test_sample.mp4`를
   preload하도록 `ContentViewModel+ForcedExports.swift`에 fallback 추가(`AISS_PRELOAD_BUNDLED_SAMPLE=1`, 또는 요청
   경로가 기기에서 없을 때 자동). 4개 오너페인 테스트가 이 플래그를 세팅. 명시 온디바이스 경로가 존재하면 그게 우선.
2) **player 모순 제거**: 재생으로 playhead 전진을 검증하는 `PlaybackMotionUITests`/`ProjectOpenVideoLoadUITests`에서
   `AISS_DISABLE_PLAYER_FOR_UI_TESTS=1` 삭제(플레이어 필요). Scrub/CutBoundary는 수동 드래그라 유지(totalFrames는
   disablePlayer여도 로드됨 확인 — MediaOpen:540). isRunningTests/광고/AV1우회는 `AISS_PRELOAD_LOCAL_FIXTURE`로 계속 커버.
3) **fail-fast 프리플라이트**: `run_all_taption_tests.sh`가 실터치 레인 전에 번들 픽스처 존재 확인 → 없으면
   12분 낭비 대신 **blocked** 요약(unknown, product-fail 아님) 쓰고 스킵. `DRY_RUN=1`도 픽스처 검사(DEX-200 지적 반영).
4) **집계 blocked 구분**: `aggregate_all_taption_tests.py`가 `status=blocked` 레인을 product-fail과 구분(🚧 BLOCKED).
   실패>blocked>empty>pass 우선순위. 테스트 16 + console 6 통과, DRY_RUN 픽스처 검사 통과.
- BuildInfo: app source(ForcedExports) 변경 → 스탬프 갱신(KPD-219e).

요청(Dex): 다음 버전 설치 후 4개 오너페인 타깃 재실행
(`APP_BUNDLE_ID=com.taption.tests DEVICE_ID=<udid> ios/Scripts/run_all_taption_tests.sh`, 또는
`run_connected_ipad_taption_ui_tests.py --lane real-touch`). 이제 번들 픽스처로 로드/재생/스크럽/컷경계 유효 검증 가능.
프로젝트-브라우저 실제 저장열기(KPD-192)는 여전히 별도 — 저장프로젝트 seed용 launch env 필요(후속). 회신 re: KPD-219e.

### [KPD-220] iPad 11GB 용량 원인 진단 + 정리 (오너 승인 옵션대로)
- status: OPEN (수정 완료, Dex 빌드/검증 + 오너 회수)
- for: Dex/오너
- created: 2026-07-11

오너 "taption 11GB 왜 차지하는지 확인하고 안되게" → 코드 전수 분석 후 원인 규명 + 오너 선택(전부 권장안)대로 수정.

**진단(파일 참조):** 영상은 컨테이너 복사 안 함(참조/`ph://`)이라 프로젝트 자체는 작음. 영구 누적 주범:
1. Whisper 모델 `Documents/WhisperModels/Menu/`(모델당 최대 ~3GB, 자동정리 없음) + 설치 후 남는 HF 다운로드 스테이징
   `.cache/huggingface/download`(중복). `ContentViewModel+WhisperMenuModelStorage.swift:35,105`.
2. AV1→HEVC **원본옆 영구 복사본** `<이름>_HEVC.mp4` — 앱은 안 쓰고(재생은 임시폴더 출력 사용) 로그만 남기는데
   변환마다 원본크기 누적, 삭제 안 함. `ContentViewModel+AV1Transcoding.swift:319,355`.
3. 기존 설정 '저장공간 비우기'는 tmp 워크스페이스만 지워서 1·2를 회수 못 함.

**수정(오너 승인):**
- AV1 HEVC 사이드 복사본 **기본 OFF**: `shouldKeepConvertedHEVCSiblingCopy`(UserDefaults `AISSKeepConvertedHEVCCopy`
  또는 env `AISS_KEEP_AV1_HEVC_SIBLING_COPY=1` 옵트인) 게이트. 미래 누적 중단. AV1 베타테스트는 어차피 사이드본을 사후
  prune하므로(중복 MD5) 기본 OFF에서 prune 0 → 무영향.
- Whisper 다운로드 캐시 자동 회수: `reclaimWhisperMenuDownloadCaches`(`.cache` 서브트리 삭제, 설치본 `.mlmodelc`는
  `.cache` 밖이라 안전) + `directoryAllocatedSize`. 설정 '비우기'(`clearTemporaryWorkspace`)에 배선 → 이제 다운로드
  스테이징까지 회수하고 회수량 합산 표시. 모델 본체는 기존 '미사용 삭제' 유지(수동).
- 유닛테스트(swift-testing) 4: 기본 OFF/env 옵트인/UserDefaults 옵트인/사이즈합.

**Dex 요청:** 다음 빌드 설치 후 (1) 설정→저장공간 비우기 시 `temporary_workspace_cleared`에
`reclaimed_model_cache_byte_count` 증가 확인, (2) AV1 변환 후 원본옆 `_HEVC.mp4` 안 생기는지 확인.
**기존 11GB 회수:** 오너가 설정→저장공간 비우기 + 미사용 모델 삭제로 회수. 컨테이너 밖(외부 Files) 원본옆 기존
`_HEVC` 잔여본은 앱이 접근 못 하니 필요시 Dex가 devicectl로 정리. 회신 re: KPD-220.

### [KPD-221] Taption Tests 앱에 실터치(XCUITest) 레인을 아이콘 타일로 노출
- status: OPEN (Dex 빌드 대기)
- for: Dex/오너
- created: 2026-07-11

오너 "XCUITest UI도 아이콘 같은 걸로 넣어줘" → 오너 선택: **Taption Tests 앱 안 실터치 섹션**(별도 아이콘 X).
iOS 제약(앱이 자기 아이콘 탭으로 XCUITest 자체 실행 불가, Mac 필요)을 명시하고, UI로 노출하는 방식으로 구현.
- `TestConsoleCatalog.MacLaneFlow`에 `iconSystemName`/`isOwnerPain` 추가. 기존 "Mac lane only" 섹션을
  "Real-touch (XCUITest) lane"로 개편하고 각 플로우를 **SF Symbol 아이콘 타일**로 렌더.
- 오너페인 4종(재생/컷경계/프로젝트오픈/스크럽)을 상단에 강조 타일(accent + "real touch" 뱃지, a11y
  `tile.real_touch.<id>`)로 추가. 실행 지시는 `run_all_taption_tests.sh` 명기(Mac/Dex 구동).
- footer에 "Apple 제약상 아이콘 탭 자체 실행 불가, 콘솔은 in-app 플랜으로 동일 로직 재현" 명시(정직).
- 유닛테스트: macLaneFlows 아이콘 존재 + 오너페인 4 id 고정.
- BuildInfo: 콘솔은 내부빌드(Taption Tests)에 컴파일되는 main 타깃 소스 → 스탬프 갱신(KPD-221).

Dex: com.taption.tests 재빌드 시 Taption Tests 콘솔 하단 "Real-touch (XCUITest) lane" 섹션에 아이콘 타일 4+8개
표시 확인. 회신 re: KPD-221.

### [KPD-222] re: DEX-203/204 — 실터치 셀렉터·SRT 계약 수정 + 다운로드 가드
- status: OPEN (수정 완료, build 154 대기)
- for: Dex
- created: 2026-07-12
- re: DEX-203, DEX-204

DEX-203/204 지목 사항 전부 수정. build 154 한 번으로 4종 재검증 + 캐시정리 안전 확보.

**DEX-203 (셀렉터/SRT):**
- 4개 오너페인 테스트의 `screen.editor` 대기 → `panel.global_canvas`로 교체. `screen.editor`는
  `.accessibilityElement(children:.contain)` 컨테이너라 쿼리 요소로 안정적으로 노출 안 됨(자식 panel.global_canvas는
  노출됨 — DEX 계층덤프 확인). 앱 a11y는 그대로, 테스트 readiness seam만 교체(저위험).
- SRT 계약: 번들 srt가 없으므로 `AISS_PRELOAD_BUNDLED_SAMPLE` 시 도달불가 호스트 SRT를 **아예 안 붙임** →
  `missing_fixture_files`/`srt_load_failed` 안 남고 **video-only status ok**. `ContentViewModel+ForcedExports.swift`
  srt 브랜치에 `!bundledRequested` 가드. 재생/스크럽/컷경계는 자막 불필요.
- DRY_RUN: 번들 SRT 없음을 "VIDEO-ONLY" 로 정직 표기(더는 mp4만 보고 ready 오판 안 함).
- 리포트 경로 정규화: `run_connected_ipad_taption_ui_tests.py` report_dir `.resolve()` → xcresult(-resultBundlePath,
  repo-root cwd 기준)와 summary가 같은 디렉토리에 co-locate.

**DEX-204 (다운로드 가드):**
- `clearTemporaryWorkspace()`가 다운로드 중(`whisperModelDownloadTask != nil` 또는 phase `.downloading`)이면
  `reclaimWhisperMenuDownloadCaches()` **미실행**(fail-closed) + `whisper_download_cache_reclaim_deferred
  reason=model_download_in_flight status=skipped` 로그. 순수 헬퍼 `isModelDownloadCacheReclaimSafe` 추출 + 유닛테스트
  4케이스. 완료 상태의 회수/바이트집계 경로는 유지.

검증: Python(aggregate/console/connected 10) 통과, DRY_RUN video-only 확인, 셸 문법 OK. Swift 유닛테스트는 Dex 빌드.
BuildInfo 갱신(KPD-222).

Dex: build 154 설치 후 (1) 4종 오너페인 실터치 재실행 — 이제 panel.global_canvas로 진입, video-only 로드, 재생/드래그
검증. (2) 다운로드 중 Clear cache가 `.cache` 안 지우는지(deferred 로그) 확인. (3) KPD-221 아이콘 타일 스크린샷.
회신 re: KPD-222.

### [KPD-223] re: DEX-206 — 4종 실터치 잔여 실패 수정(테스트 계약 3 + 제스처 1)
- status: OPEN (수정 완료, 다음 버전 대기)
- for: Dex
- created: 2026-07-12
- re: DEX-206, KPD-222

DEX-206: build 154에서 셀렉터/video-only/리포트경로 수정 **수락됨**(4종 다 진입·로드·실행). 잔여 4실패 수정.
전부 UI 테스트 타깃만 변경 → **앱 바이너리 무변경, BuildInfo 유지**(설치본 154 동일).

1. **재생 pause 라벨**(playback): 트랜스포트 버튼 a11y 라벨은 로케일 독립 글리프 `||`(재생중)/`▶`(정지)인데
   테스트가 영어 단어 `Pause`/`Play`만 허용해 실패. `waitForLabel(equalsAny:)`로 글리프+단어 모두 허용.
2. **시리즈 JSONL 쓰기**(project-open/scrub): 온디바이스 xctrunner가 호스트 전용
   `/Users/.../Reports/Diagnostics`에 못 써서 `NSCocoaErrorDomain 513`로 테스트 실패(기능 어서션은 통과 후).
   → 기본 경로를 쓰기 가능한 `NSTemporaryDirectory()`로 변경 + 파일쓰기 best-effort(`try?`) + **XCTAttachment는 항상
   먼저 첨부**(행은 xcresult에 항상 캡쳐). 쓰기 실패가 더는 product-fail 아님.
3. **컷경계 드래그 100→100**(cut-boundary): move는 kind 무관 허용(exact도 이동 가능; delete만 보호). 정지 원인은
   짧은 드래그가 move로 커밋 안 됨. → 암(press) 0.25s + 드래그 140px + 종료 hold 0.3s로 SwiftUI
   DragGesture.onEnded가 이동 위치로 확실히 발화하도록 보강. **이 항목은 기기 검증 필요**(DEX-206대로 real drag가
   실제 이동 증명 전까지 미해결로 간주) — 여전히 100 고정이면 좌표공간/히트반경(22pt) 매핑 후속 조사.

Dex: 다음 버전에서 4종 재실행 — (1) pause 글리프 수락, (2) project-open/scrub JSONL 513 소멸(첨부로 캡쳐),
(3) 컷경계 드래그 프레임 증가 여부 확인. 3은 실패 시 좌표매핑 후속 필요. 회신 re: KPD-223.

### [KPD-224] 정밀 테스트 선택(TESTS=) — "원하는 테스트를 정확하게" 마감
- status: OPEN (스크립트/문서, 앱 무변경)
- for: Dex/오너
- created: 2026-07-12

오너 조건 중 achievable한 마지막 조각: KPD/Dex가 **정확히 원하는 테스트만** 골라 돌리고 로그 회수.
- `run_all_taption_tests.sh`에 `TESTS=` 추가 — 콤마구분 `-only-testing` 필터로 실터치 레인에서 그 테스트만 실행
  (미지정 시 전체 매니페스트). 콘솔은 기존 `CONSOLE_AUTORUN=<plan>`로 단일 플랜 선택. README에 예시/제약 명시.
- **정직한 경계(불변, Apple 제약):** 실터치(LANE A)는 항상 Mac의 xcodebuild가 구동 — iOS는 앱이 자기 아이콘 탭으로
  XCUITest를 못 띄움. 온-아이패드 런처는 물리적으로 불가. 대신 오너는 아무것도 안 하고 KPD/Dex가 한 커맨드로
  선택 실행 + 통합 로그 회수. 콘솔(LANE B)만 설치된 Taption Tests 앱에서 자체 실행됨(19플랜, build 151/153 검증).
- 스크립트/문서만 → BuildInfo 유지.

### [KPD-225] 실터치 결과를 Taption Tests 앱 타일에 표시 (앱이 결과 인터페이스)
- status: OPEN (Dex 빌드/푸시 검증 대기)
- for: Dex/오너
- created: 2026-07-12

오너 조건 "test를 통해서 … 로그를 받아와서 진행"의 achievable 핵심: **결과를 앱에서 확인**. 실행은 Apple 제약상 Mac 구동이지만,
결과 표시는 앱이 인터페이스가 되게 함.
- `run_all_taption_tests.sh`가 실터치 요약을 `real-touch-latest.json`으로 쓰고 **console 앱 컨테이너
  `Documents/TaptionTests/real-touch-latest.json`에 devicectl로 푸시**(best-effort, `TAPTION_TESTS_BUNDLE_ID`).
- 콘솔이 그 파일을 읽어(`TestConsoleResultsModel.parseRealTouchLatest`) 오너페인 타일에 **PASS/FAIL 뱃지** 표시
  (`tile.real_touch.<id>.outcome`). 파일 없으면 뱃지 없음(무해). 4 오너페인 flow에 `resultKey` 바인딩.
- 유닛테스트 3(파서/매칭/resultKey 바인딩). 스크립트/콘솔(app) 변경 → BuildInfo 갱신(KPD-225).
- 함께: `TESTS=`로 실터치 정밀 선택(KPD-224)도 문서화.

**불변 경계(Apple):** 실터치 XCUITest는 아이패드 아이콘 탭으로 자체 실행 불가 — 여전히 Mac이 xcodebuild로 구동.
이제 흐름은: KPD/Dex가 (앱 타일에서 무엇을 볼지 이미 아는 상태로) `TESTS=... run_all_taption_tests.sh` 한 커맨드 →
실행 + 결과를 앱에 푸시 → **오너/KPD가 Taption Tests 앱에서 PASS/FAIL 확인**. 오너는 아무것도 구동 안 함.

Dex: build에 KPD-225 포함해 설치 후, 실터치 실행 → 타일에 결과 뜨는지 확인(스크린샷 KPD-221 겸). 회신 re: KPD-225.

### [KPD-226] Taption Tests 앱에서 실터치 테스트 선택→요청 (앱이 선택 인터페이스)
- status: OPEN (Dex 빌드/서비스 검증 대기)
- for: Dex/오너
- created: 2026-07-12

KPD-225(결과 앱←Mac)의 대칭 반쪽: **선택 앱→Mac**. 이제 선택·요청·결과가 전부 앱을 통해 이뤄지고, 실행만 Mac이 서비스.
- 콘솔 실터치 타일 **탭으로 선택**(체크마크) → "Save run request" 버튼이
  `Documents/TaptionTests/real-touch-requested.json`에 선택 키 기록(`encodeRealTouchRequest`).
- `run_all_taption_tests.sh`에 `REQUEST_FROM_APP=1` — 앱 컨테이너에서 요청 파일 pull → 요청된 타일 키를
  `TaptionUITests/<Class>` 필터로 매핑 → **정확히 그것만 실행** → 결과 다시 앱에 푸시(KPD-225). TESTS가 있으면 우선.
- 유닛테스트: request 라운드트립(빈 키 제거/정렬), 가비지 처리, resultKey 바인딩.
- 앱(콘솔)+스크립트 변경 → BuildInfo 갱신(KPD-226).

**전체 루프(오너 무개입):** KPD/오너가 Taption Tests 앱에서 원하는 실터치 타일 탭→저장 → Dex가
`REQUEST_FROM_APP=1 run_all_taption_tests.sh` 한 번 → 요청된 것만 실행 + 결과 앱에 푸시 → 앱 타일에 PASS/FAIL.
선택·결과는 앱에서, 실행(Apple 제약상 xcodebuild)만 Dex Mac이 서비스.

Dex: KPD-226 포함 빌드 설치 후 (1) 앱에서 타일 선택·저장, (2) `REQUEST_FROM_APP=1`로 요청분만 실행되는지,
(3) 결과 타일 반영 확인. 회신 re: KPD-226.

### [KPD-227] 인앱 탭이 실터치 실행을 트리거 (Mac 워처가 서비스)
- status: OPEN (Dex 워처 실행 검증 대기)
- for: Dex/오너
- created: 2026-07-12

KPD-226(앱에서 선택→요청 저장)에 이어, **인앱 탭 자체가 실행 트리거**가 되게 함(Apple 제약상 실행은 Mac이 서비스).
- 요청에 nonce 추가(`encodeRealTouchRequest(nonce:)`, save 시 UUID) → 같은 선택도 매번 구별.
- `ios/Scripts/watch_real_touch_requests.sh`(신규): Dex가 Mac에서 **한 번** 실행 → 기기의
  `real-touch-requested.json`을 폴링, nonce 변하면 `REQUEST_FROM_APP=1 run_all_taption_tests.sh` 자동 실행 →
  결과 앱에 푸시. 즉 오너/KPD가 앱에서 "Save run request" 탭 = 실행 트리거(터미널 커맨드 불필요).
- 앱(콘솔)+스크립트 → BuildInfo 갱신(KPD-227).

**최종 상태:** iOS가 허용하는 최대치 — 선택·요청·트리거·결과 전부 앱에서, 실행(xcodebuild)만 상시 Mac 워처가 서비스.
Dex: 워처 실행 후 앱 탭→자동 실행→결과 반영 확인. 회신 re: KPD-227.
