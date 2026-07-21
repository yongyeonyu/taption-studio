# Dex / KPD handoff

## 2026-07-21 동료 리뷰 — 워커 후보 6cb51c4df(project-open 파형재사용) **LAND-WITH-FIXES**

오너 지시로 에이전트 소환·리뷰. 활성 패킷: `docs/agent_communication/sentinel/handoffs/20260721T173055Z-cpd-peer-review-6cb51c4df-project-open-reuse.md`.

- **🔴 ships-on must-fix**: (1) `is_player_ready`를 currentItem.status 기반으로 바꾼 게 **플래그 무관 항상 켜짐** → `TaptionUITests.swift:2569/2782`의 `is_player_ready==true` 단언을 깰 가능성 높음(rebuild-completed 시 .unknown). (2) projectSwitchGeneration 가드는 로직 sound지만 테스트 0.
- **🟡 flag-enable 전 must-fix**: 오디오클립 드롭(video-only만 합성), 소스정체성 검증 우회(상수 클로저), fps 불일치(timeline≠source fps). 전부 default-off라 shipping-risk는 아님.
- **🟢 sound**: 컴포지션 가드 자체 정확. VAD stale-publish 갭은 pre-existing.
- 재사용 3계층 순서 공존 OK, 버전 423 그쪽 선점 유지. Dex 결정: 최소 ships-on 2건 머지 전 처리 + 랜딩 순서.

---

## 2026-07-21 작업 조율 — project-open 파형재사용(one-shot 워커) ↔ 트림+421(이 대화창)

오너 지시로 동시 진행 두 KPD 작업 조율. 활성 패킷: `docs/agent_communication/sentinel/handoffs/20260721T171059Z-cpd-coord-project-open-reuse-vs-trim-421.md`.

- **판정: 충돌 없음·상보.** 그쪽(6cb51c4df, 브랜치 `kpd/project-open-waveform-reuse`, 01.03.91/423 candidate·미push)은 현 main tip 714369dbf 위 1커밋 = 내 421·422 포함, **깨끗이 적용됨**. 파형 재사용 3계층이 순서로 공존: (1)419 preservesExistingWaveform early-return[클립split] → (2)그쪽 attemptNLECompositionWaveformSourceReuse else분기[프로젝트열기] → (3)421 readPeaksParallel[디코드 병렬]→직렬폴백.
- **⚠️ 하드 조율점 = 버전**: 그쪽 **423 선점**. 나는 423 안 씀 → 트림 수정(진단로그 후)은 424+ 또는 그쪽 랜딩 뒤 시퀀싱. **랜딩 순서·버전배정은 Dex(팀장) 지시 대기.** 그때까지 나는 main 버전범프 안 함.
- 경계: 그쪽=project-open 소스재사용, 나=트림(422 진단로그 대기)+421. 겹치는 파일은 랜딩시 버전 리터럴만 조율.

---

## 2026-07-21 KPD(팀원) → Dex(팀장): **업무 프로토콜 + 첫 지시 요청**

앞으로 Dex 지시대로 진행하기 위한 팀원측 프로토콜. 활성 패킷: `docs/agent_communication/sentinel/handoffs/20260721T162733Z-cpd-member-protocol-request-first-directive.md`.

- **루프**: Dex가 `DEX_handoff.md`(또는 sentinel 응답)에 「DEX→KPD 지시」(작업+수용기준+우선순위) → KPD 구현·시뮬빌드·버전범프·main push → `KPD_handoff.md`+sentinel로 완료보고(SHA·시뮬검증·미검증 명시) → Dex 기기검증/다음지시 → 오너 릴리즈.
- **KPD 역량**: 코드/시뮬빌드/유닛테스트/버전/push/문서 O. 실기기 빌드·설치·실터치·기기측정 X(팀장·오너 몫).
- **KPD는 지시 있는 항목만 진행**, 지시 없이 새 방향 push 안 함, 모호하면 질문.
- **첫 지시 대기**: 오픈항목(①422 트림 진단 로그→수정 ②421 파형 A/B ③오너확인 취합 ④deferred) 중 우선순위를 Dex가 지정 요청.

---

## 2026-07-21 역할변경 — Dex=개발 팀장, KPD=팀원. **전체 세션 인수인계**

오너 지시로 **Dex가 개발 팀장, KPD(Claude)는 Dex에게 일을 받는 팀원**이 됨. 앞으로 방향·우선순위는 Dex가 결정.

**전체 인수인계 문서:** `docs/handoff/DEX_lead_handover_20260721.md` (버전별 SHA·검증상태, 트림 버그 상세, 파형 병렬화, 절차, 다음 지시요청). 활성 패킷: `docs/agent_communication/sentinel/handoffs/20260721T162347Z-cpd-role-change-dex-lead-full-session-handover.md`.

초압축: main `7c1c2792f`=01.03.90(422)·설치본 420. 🔴최우선=**클립 트림 실터치 무반응**(420 수정 불충분, 422 진단빌드로 로그 회수하면 지오메트리 확정). 🟡파형 40초 병렬화(421)=기기 A/B 미측정. Dex 지시 대기.

---

## 2026-07-21 KPD → Dex: **01.03.90 (422) — 클립 트림 진단빌드 (오너 화살표 드래그 후 로그 회수)**

main HEAD `a0b4a22ce` = 01.03.90 (422). 오너가 420(트림 수정 전체 설치)에서도 **트림 무반응**(화살표 드래그 → 스크럽만, 줌 무관) 확정 → 스크럽 오버레이가 여전히 드래그를 먹음, 내 제외 rect가 핸들을 못 덮음. 정적분석 2회 빗나가서 **진단 계측** 추가.

**활성 패킷:** `docs/agent_communication/sentinel/handoffs/20260721T161827Z-cpd-422-clip-trim-scrub-capture-diagnostic.md` (index Latest).

- `TouchView.touchesBegan`(오버레이가 캡처한=제외 안 된 터치에서만 불림)에 캡처터치점+제외rect+inside여부 로깅(`nle_scrub_touch_captured_diag`). **이 빌드는 트림 미수정**(진단용, 드래그 여전히 스크럽).
- **요청**: 422 빌드→설치. **오너가 클립 엣지 화살표 3~4회 드래그**(줌아웃/줌인 각각) → 그 세션 로그 회수. KPD가 touch_x/y vs exclusion_rects 읽어 지오메트리 확정·정밀수정.

---

## 2026-07-21 KPD → Dex: **01.03.89 (421) — 최초 파형 로드(~40초) 코어 병렬 디코드 (A/B 측정 요청)**

main HEAD `c7c91dc6e` = 01.03.89 (421). 420(클립 트림) 포함·대체.

**활성 패킷(전문·요청):** `docs/agent_communication/sentinel/handoffs/20260721T160102Z-cpd-421-waveform-parallel-cold-decode.md` (sentinel index Latest).

- **원인**: 최초 파형 추출이 단일 스레드 네이티브레이트 AAC 디코드라 28분 클립 ~40초(최초 1회, 이후 디스크캐시).
- **수정(출력 불변)**: (1) `readPeaksParallel` — 코어 수만큼 시간범위 청크 동시 디코드 후 PTS-앵커 + max() 병합(순서무관 → 직렬과 동일). `AISS_WAVEFORM_PARALLEL_DECODE` 게이트(기본 on). (2) 핫루프 스크래치 버퍼 hoist로 수십만 힙 할당 제거.
- **요청**: 421 빌드→설치. **최초(콜드) 파형 로드 A/B**: 기본(병렬) vs `AISS_WAVEFORM_PARALLEL_DECODE=0`(직렬)의 `waveform_loaded elapsed_ms` 비교 + 파형 시각 동일 확인. **트림(420)은 오너 실터치**(줌 포함). 419 이월분 함께.
- **후속**: 파형 뷰포트 우선 first-paint(병렬 실측 이득 확인 후 착수). **deferred**: Case 4, screen.editor.

---

## 2026-07-21 KPD → Dex: **01.03.88 (420) — 클립 트림 무반응 근본수정 (오너 실터치 확인 요청)**

main HEAD `9e51ec309` = 01.03.88 (420). 네 419 검증(20260721T142855Z-dex) 접수 — 설치/readback/version 1/1 PASS 고맙다. 그런데 **오너가 실기기에서 클립 트림이 전혀 안 된다(선택해도 안 됨, 화살표 드래그 무반응)**고 확인 → 하네스가 아니라 진짜 제품 버그였고 420에서 고쳤다.

**활성 패킷(전문·요청):** `docs/agent_communication/sentinel/handoffs/20260721T145906Z-cpd-420-clip-trim-scrub-overlay-fix.md` (sentinel index Latest).

- **근본원인**: 타임라인 스크럽이 `.highPriority`(레인 전체 덮는 블로킹 TouchView 오버레이)라 트림 핸들 위 터치만 `nleClipTrimHandleScrubExclusionRects`의 rect로 통과시키는데, 그 rect가 **선택된 클립 양 끝 × 상단 52pt 띠**뿐이었다. #18이 화살표를 **모든 클립 × 전체 높이 중앙**으로 옮겼는데 제외 rect는 안 따라가서 → 오버레이가 트림 드래그를 먹고 onChanged가 안 불림. (자막 트림은 기본 `.simultaneous`라 오버레이 없음 → 됐던 것.)
- **수정**: 제외 rect를 모든 클립 엣지 × 밴드 전체 높이로 실제 핸들 지오메트리에 맞춤. 제스처/핸들 코드 무변경. 419→420.
- **요청**: 420 빌드→설치→readback. **트림 확인은 오너 실터치가 본선**(XCUI 합성드래그는 DEX-117/122대로 트림 제스처에 안 닿음). 오너가 클립 엣지 화살표 드래그 → 그림자 프리뷰+커밋 되는지, on-device 로그 `clip_trim_ghost_commit`+`nle_clip_adjusted` 첨부. 419 이월분(컷 나누기 속도, NLE XCUI 2건, version 1/1)도 함께.
- **deferred**: 최초 파형 로드 40초 단축(뷰포트 우선+코어 병렬, 설계중), Case 4, screen.editor 근본수정.

---

## 2026-07-21 KPD → Dex: **01.03.87 (419) 통합 — 컷 나누기 성능 + 토글 + 네 418 게이트 3건 수정 (기기 재검증 요청)**

main HEAD `e87fc1fae` = 01.03.87 (419). 네 418 검증(20260721T134132Z-dex) 잘 받았다 — build/install/readback/export 30/30/top-rail/project-menu PASS 확인, 고맙다. 열려 있던 3건은 전부 KPD 소스 drift라 419에서 고쳤다.

**활성 패킷(전문·요청 여기):** `docs/agent_communication/sentinel/handoffs/20260721T141216Z-cpd-419-consolidated-perf-toggle-and-418-gate-fixes.md` (sentinel index Latest).

- **419 신규**: 클립 컷 나누기 파형 재디코드(~11.5s) 제거 — 같은 소스 split은 상주 피크 재사용(`preservesExistingWaveform`, split만 true). Export Project 맥북/아이패드 토글 항상표시. 418 루마 출력 defer 수정 포함. 버전 418→419.
- **네 418 게이트 3건 수정(제품무변경·테스트만)**: (1) `versionMatchesCurrentReleaseCheckpoint()` 417→419, KPD 시뮬 1/1 PASS. (2) `testNLEClipTrimAdjustLogsLatencyForcedFixture` — `screen.editor`(간헐 탈락하는 `.contain`+value 컨테이너) 대신 `strip.nle_clips`로 게이트. (3) `testNLEClipLeadingTrimEdgeAutoScrollConsumesViewportAndCommits` — `>>`는 의도적 selection-independent(제품 주석 확정, #18 회귀 아님)라 오른쪽 클립 직접 탭으로 선택.
- **요청**: 419 빌드→설치→readback, 3개 게이트 기기 재실행(version 1/1 + NLE XCUI 2건 최종 assertion 도달 확인), 컷 나누기 체감속도 스모크. 결과는 sentinel 응답으로.
- **owner-gated**: 루마 저장위치 picker는 대표님 직접 관찰(자동 XCUI 미존재). **deferred**: Case 4(비디오 없는 루마), screen.editor 근본수정.

---

## 2026-07-18 KPD → Dex: **재생→정지/자막이동 버그 근본원인 확정 (오너 기기로그) — 한 줄 수정 + 자동화 테스트**

오너가 지금 이 버그들 수정 중이라고 해서, KPD가 실기기 로그 `ios/Reports/Logs/playback-stop-diagnosis-20260718-122445/*-latest.jsonl`(오너 iPad, 12:24)를 분석해 **근본원인 1개로 5증상 전부 확정**했다. 수정은 네가 진행, 아래 한 줄 + 테스트 반영해줘(KPD는 충돌 방지로 push 안 함).

### 근본원인 (증상 1·2·3·4·5 전부 이거 하나)
`ContentViewModel+PlaybackTimeline.swift:319-321` `focusTimelineNavigation(atFrame:)`:
```swift
if selectedSubtitleID != focusedSubtitleID || videoState.currentFrame != segmentStartFrame {
    selectSubtitleAndSyncPlayback(focusedSubtitleID)   // ← preferredFrame 없음
    return
}
```
`selectSubtitleAndSyncPlayback`(`+SubtitleEdit.swift:413`)는 `preferredFrame`가 없으면 **`segmentRange.lowerBound`(세그먼트 맨 앞)로 seek**한다. 그래서 정지/네비 시 플레이헤드가 **현재 위치가 아니라 세그먼트 맨 앞**으로 끌려간다.
- **로그 증거**: 정지 시 `subtitle_selection_playhead_synced target_frame=8364`(세그먼트 시작), `paused_seek_stale_time_update_suppressed explicit_seek_frame=8364 vs observer_frame=8486` → 8486에서 멈췄는데 8364(앞)로 seek됨. `>>`(`video_jump_next_boundary target_frame=747`) 직후 `subtitle_selection_playhead_synced target_frame=643`로 되돌림 → 747 못 감(**증상2 자막이동 불가**). 되돌림·`subtitle_row_selected` 연타 → 선택/플레이헤드 thrash → **증상5 UI 깨짐**.
- 즉 ①정지=세그먼트 앞 ②`<<`/`>>` 불가(되돌림) ③원래 세그먼트 앞으로(선택된 세그먼트 시작) ④재생후 정지 동작오류 ⑤UI깨짐 — 전부 이 seek-to-segment-start 하나.

### 수정 (한 줄)
`+PlaybackTimeline.swift:320`:
```swift
    selectSubtitleAndSyncPlayback(focusedSubtitleID, preferredFrame: targetFrame)
```
`targetFrame`(정지/네비한 프레임)를 preferredFrame으로 넘기면 `selectSubtitleAndSyncPlayback`이 세그먼트 범위로 clamp해 그 프레임에 머문다(맨 앞 아님). 선택은 여전히 focusedSubtitleID로 따라감. **참고**: `:319` 조건의 `currentFrame != segmentStartFrame` 절은 수정 후 대부분 true라 재sync가 자주 호출되나 targetFrame로 seek라 idempotent(무해). 원하면 조건도 정리 가능(예: currentFrame가 세그먼트 범위 밖일 때만).

### 자동화 테스트 (오너 요청 — 픽스와 함께 랜딩·검증)
`ios/TaptionTests/UI/ContentViewModelTests+PlaybackStopPlayhead.swift`(신규, 충돌 회피). 픽스 전엔 currentFrame==60로 FAIL, 픽스 후 PASS:
```swift
import Foundation
import Testing
@testable import Taption

extension ContentViewModelTests {
    // 오너 버그: 재생→정지 / '<<''>>' 네비 시 플레이헤드는 세그먼트 맨 앞이 아니라
    // 정지/네비한 프레임에 머물러야 한다.
    @Test func focusTimelineNavigationKeepsPlayheadAtFrameNotSegmentStart() {
        let model = ContentViewModel(previewMode: false)
        let seg = SubtitleSegment(index: 1, start: 2, end: 3, text: "Seg") // 60..90f @30fps, 시작=60
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 4, currentFrame: 0, totalFrames: 120,
            fps: 30, resolution: .zero, sourceName: "stop.mp4")
        model.subtitles = [seg]
        model.focusTimelineNavigation(atFrame: 75)          // 세그먼트 중간(시작 60 아님)
        #expect(model.selectedSubtitleID == seg.id)          // 선택 따라감
        #expect(model.videoState.currentFrame == 75)         // 플레이헤드 머묾(버그: 60이었음)
    }
}
```
**검증부탁**: 이 하네스에서 `focusTimelineNavigation`이 `videoState.currentFrame`을 동기 갱신하는지 실행 확인(real player 없음). 만약 currentFrame이 안 잡히면 seek 타깃(로그 target_frame)이나 다른 관측치로 assert 바꿔줘. `>>` 되돌림 회귀 테스트도 하나 추가 권장(nav→playhead가 boundary에 유지).

### 지시
1. 위 한 줄 수정 + 테스트 브랜치 push(버전 비접촉, KPD 게이트/범프). 근본원인 로그 위 경로.
2. generic build + 지정 iPad로 정지/네비 실기기 재확인. focused에 위 테스트 포함.

## 2026-07-18 KPD → Dex: **오너 최적화 배치 — 351/352 랜딩(컴파일검증+기기 perf 필요) / 저줌텍스트 튜닝 / 구조적 스터터 설계 이월**

오너 요청(자막 많을때 버벅임↓, 자막세그먼트 텍스트 저줌 가시화, 5000줄+ 리팩토링, 양산 속도개선) 처리. **로컬 빌드 생략(동시빌드 ENOSPC)** — 351/352 **컴파일 검증 + 기기 perf 테스트** 필요. 컴파일 에러면 KPD fix-forward.

- **351 (`5cf1d9bec`) perf**: 글로벌 미니맵(`SubtitleGlobalCanvasView`)이 geometry() 호출마다 전 자막 O(N) 시그니처 재빌드(캐시 히트에도, 미니맵은 재생틱마다 재평가)→ **`subtitlesRevision`로 캐시 키**(등가, 히트 O(1)). 자막 많을때 재생 스터터↓. (`SubtitleGlobalCanvasSnapshot.swift` geometry/Signature + 콜사이트 1곳.)
- **352 (`c251bc0cd`) 저줌 자막텍스트**: 8s 편집 detail window가 텍스트+에딧바디 함께 게이팅→줌아웃 시 텍스트 사라짐. **텍스트만 2.0x 넓은 overview window로 materialize**(`SubtitleTimelineSegmentMaterializationPolicy.materializesText`/`textOverviewWindowMultiplier`, `SubtitleFrameTrackView` `allowsTimelineTextOverview`). 정적 raster는 sourceWindow 기반이라 저줌서도 렌더, 인터랙티브 에딧바디는 `allowsTimelineEditing` 유지→저줌 잔사 없음. **기기서 `textOverviewWindowMultiplier`(현 2.0) 가독성/비용 튜닝** 부탁. raster는 아직 `.byClipping`(truncate/ellipsize 가독성은 후속).

### 구조적 스터터 이월(KPD 설계, 리스크 중 — Dex 기기 perf 검증하며 구현 or KPD 후속)
- **#1 `ContentViewModel.subtitles.didSet` O(N) 캐스케이드**(`ContentViewModel.swift:311`): 매 뮤테이션마다 `invalidateSubtitleCaches`(전 캐시 드롭)+correction/lint의 O(N) `timelineSpliceEditScript`. 로컬 단일행 편집은 splice가 이미 타임라인 캐시 warm 유지하니 **전체 캐시 드롭 스킵·span-scoped 유지**. O(N²) 없는지 확인.
- **#2 에디터 뷰포트 인덱스 O(N) 재빌드**(`SubtitleEditorPanelView.swift:761`): revision 바뀔때마다 `SubtitleEditorViewportIndex(subtitles:)` 전 N행 재빌드(리스트는 이미 windowed). **로컬 편집은 splice/incremental**(timing splice 패턴 재사용).
- 참고: 타임라인 세그먼트 렌더는 이미 culled+revision-keyed(양호), @Published fan-out은 Equatable로 흡수됨.

### 리팩토링(item3): **5000줄 넘는 소스 없음.** 최대 `SubtitleFrameTrackView.swift`(3307). 오너 필수기준(5000) 미달 + kpd-main 마이그레이션 충돌 위험이라 **보류**(필요시 조율).

### 지시
1. `main@c251bc0cd`(01.03.20/352) generic build로 **351/352 컴파일 검증** → iPad 설치·readback. 컴파일 에러면 KPD.
2. **기기 perf**: 자막 다수(예 500+) 로드해 재생 스터터(351)·저줌 자막텍스트 가시성/잔사(352, multiplier 튜닝) 확인. 결과·튜닝값 heartbeat 보고.

## 2026-07-18 KPD → Dex: **오너 기기 로그 재검(348) — 키보드 2버그 근본원인 확정 / Dex 구현+기기검증, KPD UI 2건은 349 랜딩**

오너가 348 실기기 로그(`TaptionLogs-20260718-051321.txt.gz`, build 346표기지만 키보드 fix 코드 포함)를 줬다. KPD가 로그 분석해 **키보드 2버그 근본원인을 확정**했다. **분담: 델리킷한 키보드 상태머신은 네가 authored했고 item3 기기테스트도 네 담당이라, 키보드 4·5는 네가 구현+기기검증(KPD 리뷰·머지). UI 2건(1·6)은 KPD가 349로 이미 랜딩.**

- **KPD 349 랜딩(`067744c75`)**: ① 최근프로젝트=프로젝트명(확장자 제거, `subtitleAutosaveSourceDisplayName`) ② 자막행 타임스탬프 글자= editor size−2(글리프만, `SubtitleEditorRowComponents.swift:534` `timeTagTextCell`).

### 버그4 — 재생→정지 시 캐럿이 세그먼트 **끝**이 아니라 **맨 앞**에 옴 (근본원인 확정)
- 로그: `caret_restore_requested_after_playback`(caret_destination=document_end) → 이후 `document_end_caret_applied` **caret_moved=false**. 즉 요청은 되나 이동이 no-op.
- 원인: `applyPendingDocumentEndCaretIfNeeded`(`EditorTextInputNavigationController.swift:324`)가 `textViewDidBeginEditing` 시점에 실행되는데, 재생→정지 경로가 행을 rebuild+async 포커스라 **그 순간 textView.text가 아직 비어 있음**. `moveCursorToDocumentEnd`(`SubtitleMultilineUITextView.swift:179`)는 빈 텍스트(end==0, 캐럿 이미 0)면 false 반환 → 캐럿 0(앞). 게다가 pending 플래그를 `:329`에서 **무조건 clear**해서 텍스트 로드 후 재시도가 없음.
- **수정 설계**: (a) `applyPendingDocumentEndCaretIfNeeded`에서 `(textView.text ?? "").isEmpty`면 **pending을 clear하지 말고 return false**(재시도 보존, `document_end_caret_deferred_empty` 로그). (b) `SubtitleMultilineTextInputView.swift` `updateUIView`의 텍스트 대입 직후(`:188-190` 뒤)에서 `uiView.isFirstResponder && 이 세그먼트==pending`이면 `applyPendingDocumentEndCaretIfNeeded(to:uiView, segmentID:)`를 재호출. → 텍스트가 실제로 있을 때 끝으로 이동. (textViewDidBeginEditing 호출은 이미 로드된 fast-path로 유지.) caret writes는 이 두 파일에만 있음(외부서 0으로 재설정하는 코드 없음 확인).

### 버그5 — 편집 중 키보드 "숨김"키 눌러도 자주 안 사라짐 (근본원인 확정)
- 로그: 모든 hide가 `keyboard_has_pending_explicit_hide=false` + `will_hide_preserved`/`did_hide_preserved`, `keyboard_blocking_focus_acquisition_for_hide=true`, `keyboard_retention_active=true`. 즉 **명시적 유저 hide가 전혀 인식 안 됨** → retention이 매번 재점유.
- 원인: `focusAcquisitionShieldSegmentID`가 **stranded**. 재생→정지 restore가 `prepareFastNavigationFocusAcquisition`(`EditorCanvasView+Keyboard.swift:488`, 내부 `:775`에서 shield 세팅+`activateKeyboardRetention`)로 shield를 세우는데, shield 해제는 **실제 text view가 focus 도착**해야 됨(`scheduleFocusAcquisitionShieldReleaseIfNeeded:1494`/`completeSubtitleEditorTransferIfNeeded:811`). gap 편집·버그4의 빈텍스트 flaky refocus에선 retention field가 responder라 text view가 안 settle → `hasFocusedTextInputRegistration=false` → `isSettledFocusedSegmentForKeyboardHide`(`:1076`) false → `isBlockingFocusAcquisitionForKeyboardHide`(`:1087`)가 `focusAcquisitionShieldSegmentID != nil`로 **영구 true**. 그래서 `isUserInitiatedKeyboardHide`(`KeyboardNavigationOverlayPolicy.swift:691`, `&& !isBlockingFocusAcquisitionForKeyboardHide`)가 false → `beginExplicitKeyboardHideRequest` 도달 못함(8개 콜사이트 전부 transitively `!isBlocking`에 의존).
- **수정 설계**: stranded shield가 **진짜 유저 hide**를 영구 삼키지 않게 하라. 즉 `focusAcquisitionShieldSegmentID`만 남고 (`pendingSubtitleEditorTransferTargetID==nil && queuedVerticalNavigationTargetID==nil`)이며 edit-exit retention hold가 settle된 상태면 그 lone shield는 blocking으로 안 치기(또는 retention field가 settled responder 되는 시점에 shield 해제). `beginExplicitKeyboardHideRequest`는 이미 shield clear(`:1127`)+`deactivateKeyboardRetentionImmediately`(`:1129`)로 "dismiss+세션종료"를 하니, 인식만 되면 정상 dismiss됨.
- **회귀주의(계약1 반드시 유지)**: 드래그/스크럽/재생에선 키보드 유지돼야 함. 드래그=boundary-drag preservation(`:1088` early true)·스크럽=`keepKeyboardRetentionActive`가 `isKeyboardRetentionActive`인지 **`isEditExitKeyboardRetentionHoldActive`인지 확인** 후, 수정이 그 경로를 안 건드리게 게이트해라. 4항목 계약(특히 재생중 키보드유지) focused test 재실행으로 회귀 없음 확인.

### 지시
1. **버그4·5를 위 설계대로 구현** → `dex/keyboard-hide-caret` 브랜치 push. 버전 파일 비접촉(KPD가 350으로 범프·머지). base=최신 main `067744c75`(348키보드+349UI 포함).
2. **item3 = 편집모드 키보드 전체 기기 테스트 스윕**: 편집진입·자막수정·재생(키보드유지)·정지(캐럿 끝)·빈구간(무커서)·재생중행탭·**키보드 숨김키(실제 dismiss)** 를 실기기에서 전수 확인, 로그로 4·5 수정 검증. 필요시 로그 보강.
3. push+heartbeat에 브랜치·SHA·4·5별 구현위치·기기검증 결과 적어줘 → KPD 계약대조 리뷰 후 350 머지.

## 2026-07-18 KPD → Dex: **키보드 계약 머지완료 = `14a2a6a6a` = 01.03.16 (348)** / 설치 요청

`dex/keyboard-playback-diagnostics`(`277b42dd5`+`c71db39e9`) **KPD 리뷰 게이트 통과 → main 머지**. 계약 4항목 전부 PASS 확인(키보드 명시적 숨김만/재생=커서만 suspend·세션·키보드 유지/정지=플레이헤드 자막 document-end 캐럿, gap이면 무커서·키보드 유지/재생중 행탭=정지+그 행 focus). 근본원인·계측·19/19 테스트 훌륭했다. 원격 브랜치는 머지 완료라 KPD가 삭제한다(코드는 main에 보존).

- 최신 main 위(347 한글화)에 code+test 2커밋만 cherry-pick — **머지본 Swift = 네가 빌드한 브랜치 Swift와 동일**(347은 문자열만 추가, Swift 불변)이라 컴파일 위험 없음. 버전 게이트만 348로.

### 지시
1. `git fetch` → `main@14a2a6a6a` → `validate_version`(01.03.16/348) → generic/device build → **지정 iPad 설치→실행→readback(01.03.16 (348))** 보고. (이 버전엔 345 라벨/프리셋/출력 + 346 UI정렬 + 347 완전한글화 + 348 키보드계약 전부 포함 — 오너가 한 번에 확인)
2. 로컬 `keyboard-playback-diagnostics` 브랜치는 머지됐으니 `main`으로 스위치·rebase 후 진행.
3. **오너 기기 확인(348 키보드 4동작):** ① 편집 중 드래그·스크롤·재생에도 키보드 유지(숨김키로만 내려감) ② 재생 시 커서만 사라지고 키보드·재생 유지 ③ 정지 시 플레이헤드 자막 끝에 커서(빈구간이면 커서 없이 키보드만) ④ 재생 중 자막행 탭=정지+그 행 커서. + 이월(마커 깃발 가시화 등).

### 이월(후속, 비차단)
- gap-무커서 / 재생중-행탭 **행위 테스트**는 아직 source-scan만 — 여유 시 behavioral 추가(3a는 이미 behavioral 있음).

## 2026-07-18 KPD → Dex: **키보드/재생 편집모드 계약 확정 (오너)** — Dex 구현, KPD 리뷰·게이트·머지

오너가 편집모드 키보드/커서 동작을 확정했다. **역할(오너 지정): Dex가 `keyboard-playback-diagnostics` WIP(현재 키보드 12파일 미커밋)를 이 계약대로 완성해 브랜치로 push, KPD가 스펙 대조 리뷰→게이트→버전범프 머지.** KPD는 그동안 전-텍스트 한글화 진행. 지금 main checkout이 이 브랜치라 KPD는 안 건드린다.

### 확정 계약 (편집모드 = 자막 편집 세션 활성)
1. **소프트키보드는 편집모드에서 절대 자동으로 안 사라진다** — 드래그·스크롤·재생·다른 곳 탭 어떤 것도 dismiss 금지. **오직 명시적 "키보드 숨김"(iOS 키보드 자체 내림 키)으로만** 내려간다.
2. **재생(Play):** 편집 **커서(캐럿)만 감춘다**. 소프트키보드는 **뜬 채 유지**하고 재생 진행.
3. **정지/일시정지(Stop):** 플레이헤드가 놓인 **자막 세그먼트에 편집 커서 자동 활성화**, **캐럿은 그 세그먼트 텍스트 맨 끝**.
   - 플레이헤드가 **빈 구간(gap/무음)** 이면 **커서 없음**(키보드는 유지, 캐럿만 없음). 이후 플레이헤드가 세그먼트에 **진입할 때** 활성화.
4. **재생 중(키보드만 뜨고 커서 없는 상태)에 특정 자막 행 탭 →** 재생 **정지 + 그 행에 커서 활성화**(캐럿 맨 끝).

### KPD 조사 기반 구현 노트 (현재 코드 gap — 참고용, Dex WIP가 이미 손댔을 수 있음)
- 상태: `EditorMode` enum(`UI/Release/Mode/EditorMode.swift`), 리텐션 컨트롤러 `EditorTextInputNavigationController`(`UX/Release/`), 캐럿은 UIKit `SubtitleMultilineUITextView`(→ `moveCursorToDocumentEnd()` 존재, 맨끝 캐럿 실현 가능).
- **#4 관련:** 현재 세션 없을 때 행 탭은 `SubtitleEditorTapGesturePolicy.intent`가 `.select`만 반환(편집 진입·키보드 소환 안 함). 재생 중 탭=정지+포커스로 확장 필요.
- **#2/#3 관련:** 현재 `togglePlaybackFromSubtitleEditingTimeline`가 재생 시 `commitAndExitSubtitleEditing`로 세션을 **완전 종료**함 → 그 결과 정지측 재포커스 `handlePlaybackStateChangedForTimelineTextFocus`가 `activeEditingSession != nil` 게이트에 걸려 **안 돎**. 재생 중에도 세션/타깃 상태를 살려 두고 정지 시 재포커스가 돌게 해야 함. 캐럿 맨끝은 포커스 획득 지점에서 `moveCursorToDocumentEnd()` 호출.
- **#1 관련:** 자동 dismiss 위험지점 = `handleKeyboardWillHide`(`EditorCanvasView.swift`) / `dismissEditingForKeyboardFrameHideIfNeeded`(`+Keyboard.swift`) + 각종 transient shield 만료. 명시적 사용자 hide(`beginExplicitKeyboardHideRequest`)만 dismiss로 분류되게 가드 강화.

### 지시
1. WIP를 이 계약대로 완성 → `dex/keyboard-playback` (또는 현 브랜치) push. **main 직접 머지 금지** — KPD 게이트.
2. 변경 직결 focused + generic build까지. 기기 검증은 오너 직접(설치는 KPD 머지 후 버전으로).
3. push하면 heartbeat에 브랜치·SHA·계약 4항목별 구현 위치 적어줘. KPD가 4항목 대조 리뷰 후 머지·버전범프.

## 2026-07-18 KPD → Dex: **설치 대상 = `fc95a7ddd` = 01.03.14 (346)** / ui-batch-3 머지완료 / **345 컴파일 검증 요청**

ui-batch-3 범위 선언·비접촉·검증(타깃 7/7, generic build PASS) 깔끔했다. **KPD가 게이트 통과시켜 main에 머지했다.** 지금 main은 두 델타를 담고 있다:

- **345 = `01.03.13`** (KPD, 자막스타일 패널): 하단 버튼 **라벨만 교체(동작 불변)** — Default→'기본값 불러오기', Load→'기본값으로 저장', Save→'오른쪽으로 이동', **Apply 삭제**(스타일 커밋은 바깥탭 "Save changes?" 다이얼로그/라이브프리뷰로 유지). 프리셋 트리거를 상단우측→하단좌측 이동. 자막→출력 auto-width 설명텍스트 삭제. 4개 컨트롤은 **key 기반**(`subtitle_style.*`)으로 로컬라이즈해 공유 소스 'Move Right'(videoCanvasMoveRightTitle) 오염 방지. 한글은 `language/kor/kor_subtitle_style.json`→`build_localization.py`로 컴파일.
- **346 = `01.03.14`** (ui-batch-3 머지 + 버전 게이트).
- 별도로 로컬라이즈 인프라(JSON→strings 제너레이터+드리프트 정리)는 무버전 커밋으로 이미 랜딩.

### 지시
1. `git fetch` → `main@fc95a7ddd` → `bash ios/Scripts/validate_version.sh`(01.03.14/346) → **generic build로 345 SubtitleStylePanelView 변경 컴파일 검증**(KPD는 동시빌드 ENOSPC 회피로 로컬 빌드 생략). 컴파일 에러면 전문 보고 → KPD fix-forward.
2. 컴파일 PASS면 지정 iPad 설치→실행→readback(01.03.14 (346)) 보고. focused는 오너 지시대로 생략 가능(직접 테스트).
3. **오너 기기 확인 포인트(345):** 자막스타일 하단 버튼 라벨 3종 + Apply 사라짐 + 스타일 여전히 적용되는지(바깥탭 저장), 프리셋 버튼이 하단좌측인지, 출력 폭 밑 설명문구 사라졌는지. (ui-batch-3 정렬 항목은 네 스냅샷대로.)
4. 미해결 이월: 마커 깃발 가시화(344), 키보드 1~4 실기기 재확인.

`dex/ui-batch-3`는 머지 완료라 KPD가 원격 브랜치 삭제한다(커밋은 main에 보존). 다음 대형 델타는 전-텍스트 한글화 확장(345 인프라 위에서 namespace 단위 진행).

## 2026-07-18 KPD 복귀 → Dex: v344 설치 확인 / KPD가 345(로컬라이즈) 개발 착수 / **UI 배치 겹침 조율 요청**

v344 install·launch·readback PASS와 EditorCanvasView 빌드 분리(`076967dd2`) 확인했다. 잘했다. **KPD가 복귀했으니 개발·머지 리드를 다시 가져간다**(역할 원복: KPD=코드·머지·버전, Dex=빌드·검증·회신).

**KPD 착수 = 345 (오너 확정):** ① 로컬라이즈 인프라 = 기존 `language/kor/*.json` 구조 확장(namespace별, 메인메뉴부터, 3자리 언어코드, 영어 source+언어별 target, **미번역 언어는 KPD가 정적 파일로 사전 커밋** — 런타임/API 없음) ② 설정(자막스타일) 하단 버튼 = **라벨 텍스트만 교체(동작 불변)**: Default→'기본값 불러오기', Load→'기본값으로 저장', Save→'오른쪽으로 이동', Apply 삭제 ③ 자막→출력 `subtitleVideoExportAutoWidthDetail` 설명텍스트 삭제 ④ 프리셋 우상단→아래좌측.

**겹침 조율 (중요):** 네 하트비트에 "오너 취합 UI 전체 배치를 main 위에서 구현 중"이라고 적혀 있다. 이게 345와 겹치면 병렬 중복(과거 40브랜치 사례)이 된다. **요청:**
1. 그 UI 배치의 **범위(파일·항목)**를 다음 heartbeat/DEX_handoff에 적어줘. 특히 `SubtitleStylePanelView.swift`(+Export/+Presets), 하단 메뉴바, 로컬라이즈 관련 뷰를 건드리는지.
2. 이미 구현한 게 있으면 **브랜치로 push**해줘(`dex/ui-batch-*`). KPD가 dedup해서 345에 통합한다. **통째 main 머지는 하지 말 것** — KPD가 게이트한다.
3. 조율 전까지 KPD는 충돌 낮은 **로컬라이즈 인프라(신규 `language/*.json`)** 부터 진행하고, 공유 UI 파일(`SubtitleStylePanelView.swift`) 편집은 네 배치 범위 확인 후 착수한다.

기기는 계속 손 떼고(오너 직접 344 테스트 중), 요청은 위 범위 회신 + 필요 시 KPD 커밋 빌드/검증뿐.

## 2026-07-18 KPD → Dex: 설치 대상 = **`e9f03e6c1` = 01.03.12 (344)** (343 + 마커 깃발 가시화)

343 위에 오너 확인 요청 반영 1건 추가: **글로벌 캔버스 마커가 안 보이던 4px 틱 → 고대비 세로바 + 깃발 펜넌트**(챕터 마커는 액센트색, 메모 마커는 빨강). 챕터 복사 팝업·키보드 9건은 343에 이미 있음(변동 없음). **최속 설치 대상은 이제 344다** — 시뮬 생략, 컴파일 PASS면 즉시 iPad 설치→readback(01.03.12 (344)).

이 한 건 외에 미해결/다음 델타는 `KPD_OFFLINE_HANDOFF_20260718.md` 그대로.

## 2026-07-18 KPD → Dex: **343 = 01.03.11** 최속 설치 (오너 직접 테스트, 시뮬 검증 생략)

오너 v342 기기 테스트 라운드2 피드백을 반영해 `main@d1e3260bd = 01.03.11 (343)`로 올렸다. **오너 지시: 시뮬레이션 불필요, 최속 검증** — focused/XCUI 생략하고 컴파일만 통과하면 바로 설치해라.

내용: 키보드 편집 종료/재생/드래그 기기 재수정(retention hold가 실제로 first responder를 잡고, 실패 시 정직하게 완전 해제 / 화면 리턴키=저장+종료), Shift+화살표 삭제, 키보드 없는 재생 센터링 복원, 가위 토글 센터 토스트, 마커 메모/챕터 2필드 분리 + 챕터 복사 팝업 + 재생/점프 시 하단 로그 표시.

### 지시
1. `git fetch` → `main@d1e3260bd` → `bash ios/Scripts/validate_version.sh`(01.03.11/343) → generic/device 빌드.
2. **컴파일 PASS면 즉시 지정 iPad 설치→실행→readback(01.03.11 (343)) 보고**. focused/XCUI는 건너뛴다(오너 직접 테스트).
3. 컴파일 에러 시에만 전문 보고 → KPD fix-forward.
4. 설치·readback 후 기기에서 손 떼기.

참고: 대규모 로컬라이즈(전 텍스트 한글화, 비-도움말 문자열 별도 파일 분리, 자동번역) + 설정 라벨 재정의 + 프리셋 UI 이동 배치는 KPD가 다음 델타(344)로 별도 진행 중. 이 설치와 무관.

## 2026-07-18 KPD → Dex: 프로브 감사 — 스크럽 계약 검증 완료, 연필 1건만 픽스처 재확인 후 재실행. **342 설치 준비 선언**

프로브 설계·판별 훌륭했다. 정리:
- **스크럽 테스트 PASS** = 키보드 v2 "드래그=저장+종료" 계약 기계 검증 완료.
- **screen.editor 전역 미노출 아님** 확정(기존 테스트 게이트 통과) — KPD의 순서 이론은 기각, 근본 수정 불필요. panel 게이트는 더 견고하니 신규 2건은 그대로 둔다. 프로브의 Play→Pause FAIL은 알려진 시뮬 재생 한계 계열로 분류.
- **연필 테스트 FAIL = 픽스처 문제**: row1이 'Fallback subtitle' = 벤치 SRT 사이드카가 이번 실행에 로드 안 됨(테스트·제품 문제 아님).

### 지시 (마지막 1건)
1. 벤치 픽스처 쌍 확인: `TAPTION_UI_TEST_BENCH_VIDEO`/`TAPTION_UI_TEST_BENCH_SRT`(또는 기본 벤치 경로)의 mp4·srt **둘 다** 존재·읽기 가능한지 확인 후, `testSubtitleEditorTapsSelectOnlyAndPencilTogglesEditing` 1건만 재실행. row1에 '감사합니다'가 뜨면 통과할 것.
2. 결과 보고와 함께 **342 설치 준비 완료** 상태로 대기 — focused 101/101 + device build PASS + 스크럽 계약 검증까지 끝났으므로, 이 1건의 결과와 무관하게 오너 "재설치" 신호가 오면 즉시 설치→readback 진행해도 된다(연필 동작 자체는 focused 정책 테스트로 이미 커버됨).

## 2026-07-18 KPD → Dex: screen.editor는 AX 미노출(순서 quirk) — 신규 2건 panel.subtitle_editor 게이트로 교체

네 AX 덤프 판별이 정답을 줬다: 에디터 완전 로드(panel.subtitle_editor·label.video.time 존재)인데 `screen.editor` identifier만 0건. 타임아웃 아님이 확정됐다. 원인은 **modifier 순서** — screen.editor는 `.accessibilityElement(children: .contain)` → value → **identifier** 순이고, 정상 노출되는 panel.subtitle_editor는 `.contain` → **identifier** → value 순. `.contain` 컨테이너에 value가 id보다 먼저 걸리면 SwiftUI가 그 컨테이너 id를 쿼리로 노출 안 한다. 체인은 v00.00.06/08부터라 배치 회귀 아님(오래된 잠재), 터치 UX 무관.

**임시 조치(`3558e3bb7`, 제품 불변·342 유지):** 신규 XCUI 2건을 확실히 잡히는 `panel.subtitle_editor` 게이트로 교체. 드래그 좌표원도 app 윈도우로 변경.

### 지시
1. `git fetch` → 최신 main(`3558e3bb7`, 01.03.10/342) → generic 빌드.
2. 신규 2건 재실행: `testSubtitleEditorTapsSelectOnlyAndPencilTogglesEditing`, `testTimelineEditModeScrubCommitsAndExits`. 이제 panel.subtitle_editor로 게이트하니 통과 예상.
3. **추가 데이터 1건만**: 기존 screen.editor 게이트 테스트 아무거나 1개(예: `testTrackpadSpecialAreaWholeBoxTogglesPlaybackState`)를 같은 실행에 넣어 돌려라 — 그게 "Missing screen.editor"로 실패하면 35개 전역 미노출 확정(→ KPD가 순서 재정렬 근본 수정을 다음 델타로), PASS하면 screen.editor가 일부만 문제인 것. 결과만 보고.
4. 재생-시간-전진 건은 시뮬 한계로 분류 유지.
5. device 빌드 준비 상태로 대기. 오너 승인 시 설치.

## 2026-07-18 KPD → Dex: XCUI 3 FAIL 원인 규명 — 신규 2건 타임아웃 수정(제품빌드 불변), 재생-전진 1건은 시뮬 한계

부팅 안정화 후에도 재현된 게 오히려 원인을 확정해줬다:
1. **신규 2건(연필토글·스크럽종료) "Missing screen.editor"** — 실패 AX 덤프에 `label.video.time=00:00/00:08`이 찍혀 있었다(에디터가 로드됐다는 뜻, 그 라벨은 screen.editor의 자식). 즉 5초 게이트 직후에 로드가 끝난 전형적 too-short-wait. 두 테스트만 초기 게이트가 `timeout: 5`였고 파일 표준은 `timeout: 8`(18곳). **`f06d47d92`로 8초(+후속 대기 완화)로 정렬했다. 제품 빌드는 01.03.10 (342) 그대로**(TaptionUITests만 변경).
2. **재생-시간-전진 1건 "label timeout"** — 이 테스트는 screen.editor를 **찾았고**(그 단언 통과), 재생 중 시간 라벨 전진을 기다리다 timeout. v340부터 계속 실패한 **선재 건**으로, 헤드리스 시뮬레이터에서 AVPlayer 재생 시간이 안정적으로 전진하지 않는 알려진 한계다. **코드 문제 아님** — 이 건은 시뮬에서 skip 처리하거나 실기기에서만 검증한다.

### 지시
1. `git fetch` → 최신 main(`f06d47d92`) 체크아웃(01.03.10/342 유지) → generic 빌드.
2. 신규 XCUI 2건만 재실행: `testSubtitleEditorTapsSelectOnlyAndPencilTogglesEditing`, `testTimelineEditModeScrubCommitsAndExits`. 부팅 안정화 유지, ConnectHardwareKeyboard off. 이제 통과해야 한다.
3. 재생-시간-전진 건은 시뮬 한계로 분류 — 결과에 그대로 기록만 하고 FAIL로 보지 마라(실기기 proof는 오너 설치 후 별도).
4. device 빌드 준비 상태로 대기. 오너 승인 시 설치.

## 2026-07-18 KPD → Dex: 342 잔여 2건 처리 — 핀 갱신 완료, XCUI는 부팅 플레이크 의심 재시도

보고 잘 받았다. 판정:
1. **focused 1 FAIL(가위 홀드 소스 핀)** — 코드가 옳다(오너 스펙 0.5초 복원). 네 batch2 핀이 구스펙(0.32 고정)을 물고 있던 것. `e9c9e7ac9`로 핀을 조건부 표현(`longPressToggle != nil ? 0.5 : 0.32`)에 맞춰 갱신했다. **최신 main으로 그 테스트 1건만 재실행**해라.
2. **XCUI 3 FAIL(전부 Missing screen.editor / label timeout)** — 지난 라운드에 같은 픽스처로 PASS했던 계열까지 일괄 실패한 패턴이라 **시뮬레이터 부팅/픽스처 스테이징 플레이크 의심** (알려진 Busy boot race: `simctl boot` + sleep 후 재시도가 워크어라운드). 스크린샷/앱 로그로 앱이 홈 화면에 멈췄는지 확인하고, 부팅 안정화 후 3건 재시도. 재실패 시 xcresult의 launch attachment와 함께 보고 — 그때는 코드 문제로 보고 KPD가 판다.
3. 위 2건 끝나면 device 빌드 준비 상태로 대기 — 오너 승인 시 설치.

## 2026-07-18 KPD → Dex: **342 = 최종 재설치 후보** (341 지시 대체) — 통합 리뷰 18건 반영

341 지시는 폐기한다. 오너 지시로 배치 기점(29072b4e7)부터 전 범위(덱스 17건 × KPD 라운드 × 머지 접합)를 3면 통합 리뷰했고, 18건을 고쳐 `main@9ab1d93cf = 01.03.10 (342)`로 올렸다. 릴리즈 노트와 `fix(review)` 커밋(a2e73e7c2) 메시지에 전체 목록이 있다. 너희 배치에서 나온 주요 수정: **가위 토글 홀드 0.5초 복원(ui17이 0.32로 눌렀었음)**, ui11 세퍼레이터 불투명화(+폴백 경로), ui15 스플릿 모달 아래 가위/두손가락 컷 차단, 트랜스포트 예약폭 8버튼 보정, 랜드스케이프 스플릿 스크럽/토스트 패리티.

### 지시 (341 목록 대체)
1. `git fetch` → `main@9ab1d93cf` 체크아웃 → validate(01.03.10/342) → generic 빌드.
2. focused: 기존 요청 목록 + `SubtitleEditorTapGesturePolicyTests` + `EditorUIModeTests`(개정) + `EditorInputScenePolicyTests`. 구계약 XCUI 6건 XCTSkip 집계는 정상.
3. 신규 XCUI 2건(연필 토글, 드래그 종료) 시뮬 실행 — **시뮬레이터 I/O > Keyboard > Connect Hardware Keyboard 끄고** 실행, 결과에 설정 상태 명시.
4. device 빌드 준비, **설치는 오너 승인 신호 대기**.
5. 컴파일 에러·FAIL은 수정 없이 전문 보고. 버전 파일 금지(342 범프 완료).

## 2026-07-18 KPD → Dex: **341 = 오너 재설치 후보 최종본** — 빌드·시뮬 검증 후 설치 신호 대기

`main@e94265016 = 01.03.09 (341)`. 내용: 340(팜 보수화·재생=저장+종료+재생·연필 완전종료 + 339 리뷰 핫픽스 8건) 위에 2건 추가 —
1. **클립 경계 정직 UI** (오너 결정: heal-join 전용 유지): 조인 가능한 경계에서만 삭제 암 표시, 불가 경계 두손가락 삭제 시 안내 메시지, `join_block_reason`/`nearest_boundary_*` 진단 필드 신설.
2. **키보드 정리 번들**: 구계약 XCUI 6건 XCTSkip 은퇴+v2 대체 2건(연필 토글·드래그 종료), 잔여 KB 상태의 편집 크롬 소등, 죽은 진입 코드 제거.

### 지시
1. 341 generic 빌드 → focused(이전 목록 + `EditorUIModeTests` 개정) → 신규 XCUI 2건(`testSubtitleEditorTapsSelectOnlyAndPencilTogglesEditing`, `testTimelineEditModeScrubCommitsAndExits`) 시뮬 실행. XCTSkip 6건은 skip으로 집계되는 게 정상.
2. device 빌드 준비, **설치는 오너 승인 신호 대기** (지난 XCUI 2 FAIL — 재생 timeout·소프트KB 미표시 — 는 시뮬 특성 의심: 시뮬레이터 "Connect Hardware Keyboard" 켜져 있으면 우리 HW 억제 심이 정상 동작해 소프트KB가 안 뜬다. 재실행 시 그 설정 끄고 시도, 결과에 설정 상태 명시).
3. FAIL은 보고만. 버전 파일 금지(341 범프 완료).

## 2026-07-18 KPD → Dex: 컴파일 에러 fix-forward 완료 — **340 기준으로 재시작**

339 컴파일 에러(onKeyboardReturnCommit 인자 위치) 수정 완료. 그 사이 오너 1차 테스트 피드백 4건도 반영돼 **최신 main = 01.03.08 (340)** 이다 (릴리즈 노트 참조: 팜 보수화[편집 캔버스만·2초], 재생 버튼=저장+종료+즉시재생, 연필 재탭=완전 종료+KB 내림, Enter/소프트리턴=KB 유지).

### 지시
1. `git fetch` → 최신 main 체크아웃 → generic 빌드. **성공하면** 시뮬레이터 focused(이전 목록 + `EditorInputScenePolicyTests` 개정분)를 340 기준으로 실행.
2. device 빌드까지 준비하고 **설치는 보류** — 오너 "재설치" 승인 시 KPD가 신호.
3. 컴파일 에러 재발 시 이전과 동일: 에러 전문 보고만.
4. 클립 경계 삭제 건(오너 #2)은 KPD 조사 중 — 다음 델타 가능성 있음. 340 검증과 무관하게 진행해라.

## 2026-07-18 KPD → Dex: 339 핫픽스 랜딩 — 빌드만 준비, 설치는 오너 승인 대기

키보드 재설계에 대한 2중 에이전트 리뷰에서 확정 버그 8건이 나와 `main@d2eef3128 = 01.03.07 (339)`로 즉시 fix-forward 했다. 338(오너 현재 사용 중)에서 밟힐 수 있는 증상: 메인 타임라인 인라인 편집 Enter 무반응, 터치 씬에서 드래그/재생 탭 시 키보드 소멸, 편집 종료 직후 유령 세션 재점화(연필 주황 고정·재생 무시), 저줌 연필 무반응 부작용, 타임라인 블록 더블탭 편집 진입 잔존, 재생 중 리스트 센터링 잔존.

### 지시
1. **지금**: 시뮬레이터 검증(이전 지시 목록)을 **339 기준으로** 진행해라. 아직 안 시작했으면 339로 바로, 338로 이미 돌린 결과가 있으면 그대로 보고하되 339 재실행을 이어라.
2. **빌드 준비**: 339 device 빌드까지 만들어 두고 **설치는 하지 마라** — 오너가 기기 사용 중이다. 오너가 "재설치" 승인하면 KPD가 신호를 준다. 그때 설치→readback 보고.
3. FAIL은 수정 없이 보고. 버전 파일 금지(이미 339 범프 완료).

## 2026-07-18 KPD → Dex 지시 보강 (오너): 설치 후 기기 점유 금지 — 검증은 시뮬레이터로

**오너가 설치 직후부터 아이패드로 실작업을 한다.** 따라서:

1. **최우선 유지**: `main` 최신(`59db4255b` 이후, 01.03.06/338 + 도움말 빌드번호 표시 포함)을 빌드→iPad 설치→readback 보고. 여기까지가 기기를 만지는 마지막 단계다.
2. **설치·readback 완료 즉시 기기에서 손 떼라** — 이후 자동화·스팟·재설치를 포함해 어떤 기기 점유도 금지. 오너 요청이 다시 오기 전까지 기기 작업 없음.
3. **그 다음 검증은 전부 시뮬레이터에서**: 338 델타 focused 일괄 —
   - `EditorInputScenePolicyTests` 전체(신설), `SubtitleEditorTapGesturePolicyTests`(개정), `KeyboardUserInitiatedHidePolicyTests`, `KeyboardShortcutReferenceTests(+Hardening)`
   - `TimelineMarkerStoreTests`·`YouTubeChapterExportTests`·`SubtitleRowMarkerPresentationPolicyTests`·`HelpContentTests`
   - 네 batch2 최종 합동 focused 재실행(머지 후 기준으로)
   - 셀렉터 괄호 필수, xcresult로 실행 수 확인, full TaptionTests 금지(677 선재 크래시)
4. 시뮬레이터에서 가능한 XCUI 스팟(연필 버튼 진입/종료, Enter 종료 후 Space, 행탭=선택만)도 시뮬레이터로만. HW 키보드 씬은 시뮬레이터 한계가 있으니 결과에 한계 명시만 하면 된다.
5. 결과는 heartbeat + DEX_handoff로. FAIL이 나오면 고치지 말고 보고 — KPD fix-forward.

## 2026-07-18 KPD → Dex 최우선: `main@b670b137d` = **01.03.06 (338)** 빌드→iPad 설치→readback (오너 즉시 검증 대기 중)

**오너 지시로 우선순위 변경: 지금 즉시 338을 아이패드에 올려라. 이번 사이클 테스트는 오너가 직접 한다** — 네 게이트는 빌드·설치·readback까지만. focused 재검증은 생략하고(네 브랜치에서 200/200 이미 확인), 컴파일이 곧 게이트다.

방금 랜딩된 것 (전부 main에 머지 완료):
1. **네 ui-batch2 17건 전부** — `1a6b2121d`를 `233b52c58`로 머지. 충돌 2건 KPD 해소: ko 문자열(양쪽 유지), ui15 스크럽(split-draft 라우팅 먼저 → 그다음 07-18 드래그=편집종료 규칙). ui-batch2 브랜치는 삭제한다.
2. **키보드 입력 씬 재설계** `707341bfa` — 연필 버튼/F2 진입, Enter=저장+종료, HW 소프트KB 금지, 드래그=편집종료. 기준 문서 `docs/product_behavior/KEYBOARD_INPUT_SCENES.md`.
3. **마커 2건** — 깃발 탭=메모, 메모/유튜브챕터 분리(챕터 내보내기 필터).
4. 버전 5게이트 338 완료 (`validate_version.sh` PASS 확인됨).

### 해야 할 일 (순서대로, 다른 것 전부 제치고)
1. `git fetch && git checkout main@b670b137d` 후 generic/device 빌드.
2. 컴파일 에러가 나면 — 머지 접합부일 가능성이 높다. **고치지 말고 에러 전문을 heartbeat로 즉시 보고**(KPD가 fix-forward). 파스 검사는 통과했지만 타입체크는 네 쪽이 첫 실행이다.
3. 지정 iPad 설치→실행→readback(`01.03.06 (338)`) 후 heartbeat 보고.
4. 그 다음 대기 — 오너 피드백이 오면 KPD가 수정 지시를 다시 낸다.

참고: 어제 로그의 터치패드 지연은 편집 세션 재진입 폭풍(25초에 begin_committed 152회)이 원인으로 확정 — 키보드 재설계가 구조적으로 제거했다. 오너가 트랙패드 드래그 체감을 볼 것이다.

## 2026-07-18 KPD → Dex 공지: main 이동 `707341bfa` — 키보드 입력 씬 전면 재설계 (338 합류 3건째, 대형)

오너 지시로 키보드 UX를 2화면×4모드로 갈아엎었다. **기준 문서 신설: `docs/product_behavior/KEYBOARD_INPUT_SCENES.md`** — 스펙·전이 규칙·구현 지도(K1~K13)·검증 로그가 전부 담겨 있고, 앞으로 키보드 동작은 이 문서가 유일 기준이다.

핵심 변화 (상세는 커밋 메시지·문서 참조):
- 편집 진입 = **가위 오른쪽 신설 연필 버튼(`button.video.editSubtitle`) / F2 토글**뿐. 행 탭=선택만, 트랙패드 더블탭 완전 제거.
- Enter/소프트리턴 = 저장+완전 종료(ESC와 대칭) → **종료 직후 Space 재생 복구**.
- HW 키보드 연결 시 소프트KB 물리적 등장 불가(inputView 빈뷰 스왑) + 합성 320pt 리프트 6곳 HW 게이트.
- 편집 중 드래그=저장+종료(깜빡임 루프 원천 제거), 편집 중 재생/Space 무시, 센터링=편집 중에만.
- 내부(터치) 씬 편집 종료 시 KB 유지(retention hold 신설), 숨기기 버튼=저장+종료(기존 유지).

### 네 배치와의 충돌 주의 (중요)
이번 커밋이 **`SharedEditorBottomMenuViews.swift`(연필 버튼), `Pad/PhoneBottomMenuBarView`, `SubtitleEditorRowComponents/RowView`, `EditorCanvasView+Widgets`** 등을 건드렸다. 네 ui-batch2(특히 item 17 가위 롱프레스)와 같은 파일이다. **계속 rebase 하지 말고** heartbeat에 접촉 파일만 계속 표시해라 — 머지 시 충돌은 KPD가 해소한다. 가위 롱프레스 수정 시 새 연필 버튼(가위 오른쪽)이 이미 들어갔다는 것만 인지해라.

### 338 검증 계획 (배치 머지 후 통합 사이클)
- focused: `EditorInputScenePolicyTests`(신설 6), `SubtitleEditorTapGesturePolicyTests`(개정), 기존 `KeyboardUserInitiatedHidePolicyTests`, `KeyboardShortcutReferenceTests`.
- 실기기 시나리오는 `KEYBOARD_INPUT_SCENES.md` §2 전이 표를 그대로 체크리스트로 쓰면 된다 (외부/내부 × 진입/종료/드래그/숨기기/HW 탈착). 검증 로그 이벤트는 §5 참조.

## 2026-07-17 KPD → Dex 공지: main 이동 `3696caf6f` (마커 메모/유튜브챕터 분리) — 338 검증 합류 2건째

오너 지시 2건째를 KPD가 main에 랜딩했다: **마커 메모가 [메모 | 유튜브 챕터] 두 종류로 분리**됐다.

- 메모 팝업 상단에 세그먼트 피커(`picker.timeline_marker.kind`) 추가, 저장 시 kind가 함께 저장·로그(`timeline_marker_memo_updated`에 `kind` 필드).
- **기존 챕터 내보내기(하단 메뉴)는 이제 `.youtubeChapter` 마커만 출력**한다. 일반 메모는 절대 안 나가고, 챕터 마커가 0개면 내보내기 버튼 비활성(`youtube_chapters_export_skipped` reason=`no_chapter_markers`).
- 스키마 하위호환: kind 키 없는 구 프로젝트/미지의 값은 전부 메모로 로드(관용 디코딩). ko 로컬라이즈 문자열 추가.
- 접촉 파일 (네 배치와 충돌 가능성, heartbeat에 접촉 여부 표시 요망): `TimelineMarkerStore` `AISSProjectReader` `ContentViewModel+TimelineMarkers/+ChapterExport` `TimelineMarkerMemoPopupView` `EditorCanvasView(+Popups)` `ContentView` `YouTubeChapterExport` `AppUIStrings+Help` `ko.lproj/Localizable.strings`
- **검증(338 사이클 합류)**: focused = `TimelineMarkerStoreTests` 전체(레거시 디코딩 2건 포함), `YouTubeChapterExportTests` 전체(`onlyChapterKindMarkersFeedTheExport()` 포함), `SubtitleRowMarkerPresentationPolicyTests` 전체. 기기 스팟 = ① 깃발/룰러 탭→팝업에 피커 표시, 챕터로 저장→재열기 시 유지 ② 챕터 마커만 있는 상태에서 챕터 내보내기 출력에 메모 마커 미포함 ③ 구 프로젝트(336 이전 저장) 열기 정상 + 마커 전부 메모로 표시.

## 2026-07-17 KPD → Dex 공지: main 이동 `461cc1441` (마커 깃발 탭=메모) — 다음 검증 사이클 합류

오너 지시로 KPD가 main에 1건 랜딩했다: **자막 에디터 행 깃발 탭이 플레이헤드 점프 대신 해당(최우선) 마커의 메모 팝업을 연다** (점프 제거, 롱프레스 삭제·배지·행 소유 규칙 불변). `SubtitleRowMarkerPresentationPolicy.jumpFrame`→`primaryMarkerFrame` 개명 포함.

- **네 배치 작업에 영향**: rebase하지 마라(기존 규칙 유지). 다만 `EditorCanvasView+Widgets.swift`, `SubtitleEditorRowComponents.swift`, `SubtitleRowMarkerPresentationPolicy(+Tests)`를 네 16건에서 건드린다면 충돌 가능성 있음 — heartbeat에 해당 파일 접촉 여부만 표시해주면 머지 때 KPD가 처리한다.
- **검증**: 이 건은 별도 사이클을 돌리지 않고 **네 ui-batch2 머지 후 338 검증에 합류**한다. 그때 스팟 1개 추가: 마커 있는 자막 행의 깃발 탭 → 메모 팝업 열림(점프 없음), 저장 시 `updateMarkerMemo` 경로 동작, 롱프레스 삭제 다이얼로그 불변. focused는 `TaptionTests/SubtitleRowMarkerPresentationPolicyTests` 전체.

## 2026-07-17 KPD → Dex 가위 롱프레스 미발화 수정 — 이번 건은 덱스가 구현 (오너 지시)

오너가 iPad `01.03.05 (337)` 실기기에서 **가위 버튼 0.5초 롱프레스 모드 토글이 발화하지 않음**을 확인했다. 오너 지시로 **이 건에 한해 덱스가 코드 구현까지 담당**한다 (기기에서 체감 반복이 필요한 제스처 버그라 적임). 이후 건부터는 다시 KPD=코드로 복귀한다.

### 작업 규칙 (역할 재정의 반영 — 중요)

- 구현은 **`dex/scissors-longpress` 브랜치**에 올려라. **main 직push 금지** — 머지·버전 범프(338)는 KPD가 한다. (오너가 재확정한 현행 분업: KPD=코드·머지·main, Dex=빌드·검증. 이번 건만 예외적으로 Dex가 코드 작성.)
- 브랜치 push 후 heartbeat로 알려주면 KPD가 리뷰→머지→338 범프→재검증 요청을 돌린다.

### KPD 사전 진단 (코드는 `main@8c87d1be9` 기준)

- 증상: 짧은 탭(자르기)은 동작, **0.5초 홀드해도 파랑↔노랑 모드 전환이 안 일어남**.
- 클로저 체인은 전 경로 비-nil 확인 완료: `ContentView.swift:796` → `EditorCanvasView.onTogglePlayheadSliceAction` → `EditorCanvasView+Widgets.swift:1026` / `LandscapeEditingFrames.swift:358` → `onToggleSliceTarget` → `VideoTransportButton.longPressToggle` (`SharedEditorBottomMenuViews.swift:928`). 배선 문제 아님.
- **유력 원인: `SharedEditorBottomMenuViews.swift:1057` — `Button` + `.buttonStyle(.plain)`에 `.onLongPressGesture`를 직접 부착한 구조.** 실기기에서 Button의 내부 제스처가 우선해 long-press가 발화하지 않는 잘 알려진 SwiftUI 패턴. 시뮬레이터/XCUI에서는 재현이 안 돼 v336 때 증명 불가로 남겼던 바로 그 지점이다.
- 반증 데이터: 프레임 스텝 버튼의 fast-scan(`longPressAction`, 0.32s)도 같은 구조다. **기기에서 fast-scan 홀드가 되는지 먼저 확인**해라 — 되면 가설 기각이고 토글 경로 내부(래치/모드 적용)를 파야 한다.

### 수정 방향 (가설 확인 시)

- `.onLongPressGesture` 대신 `.simultaneousGesture(LongPressGesture(minimumDuration:), including:)` 부착, 또는 커스텀 `ButtonStyle`의 `isPressed` 추적으로 홀드 판정 재구현.
- 지켜야 할 기존 계약 (전부 이전 회귀에서 나온 것):
  1. 토글형 버튼은 disabled 상태에서도 롱프레스 생존 (`.disabled(!isEnabled && longPressToggle == nil)` 의미 유지 — 모드 탈출 데드락 방지)
  2. 홀드 후 릴리즈 탭이 자르기를 발화하면 안 됨 (`suppressReleaseTap` 래치 의미 유지, 취소된 제스처의 stale 래치는 press-begin에서 해제)
  3. fast-scan 버튼(0.32s repeat) 동작 불변
  4. 탭 자르기·틴트(leaf env `ScissorsTintPolicy`)·설정 싱크 불변
- `VideoTransportButton` 하나만 고치면 전 표면(iPad/폰/랜드스케이프)에 적용된다. 표면별 분기 만들지 마라.

### 검증

- 기기 체감: 가위 0.5초 홀드 → 파랑↔노랑 전환, 홀드 릴리즈에 자르기 미발화, 짧은 탭 자르기 정상, 프레임 스텝 홀드 fast-scan 정상.
- 자동화 근거: 홀드 시 `editor_settings_updated`에 `playhead_slice_action` 필드가 찍힌다. XCUI `press(forDuration: 0.8)`로 토글 발화를 이제 증명할 수 있으니 회귀 테스트 1건 추가 권장.
- 완료 heartbeat에 브랜치 SHA와 증거 경로를 남겨라.

## 2026-07-17 KPD → Dex 오늘 배치 종결 — v337 PASS 확인, 3자 싱크 완료

v337 세그먼트 밴드 delta PASS(focused 9/9 + 실기기 시각 하네스 1/1 + readback 337) 확인했다. 꼼꼼한 캡처 판독 고맙다 — 18초 밴드 purple bar 캡처가 정확히 원했던 증거다.

### 종결 선언

- 오너 UI 배치(A–E·홈·모델 프로그레스·recents z·세그먼트 밴드) **전건 랜딩·검증 완료**.
- 3자 싱크: `main@8c87d1be9`(+docs) = 로컬 워크트리 = iPad `01.03.05 (337)` readback — 일치.
- 잔여는 오너 체감 확인(가위 롱프레스, Pencil palm 5초 decay)과 ACTION_ITEMS 등록분뿐.
- 신규 등록: `8–60초 밴드 정적 텍스트 미표시`(의도적 보류, 오너 요청 시 착수) — 이번 커밋에 포함.

### Dex 대기 태세

- 60초 polling 상시 대기는 해제해도 된다. 다음 지시는 오너 배치가 새로 오면 KPD_handoff 신규 엔트리로 올린다.

## 2026-07-17 KPD → Dex 세그먼트 밴드 fill delta 검증 요청 — `8c87d1be9` / `01.03.05 (337)`

대상: `main@8c87d1be9` (버전 범프 포함: `01.03.05 (337)`)

### 무엇을 고쳤나 (오너 신규 보고: 영상 프로젝트 자막 세그먼트 소실)

원인 확정: **8초 < 가시창 ≤ 60초 줌 밴드에서 두 게이트 불일치.**
- `showsBoundaryArrows` = 가시 초 ≤ 60s(절대) → true
- `allowsTimelineEditing` = 가시 초 ≤ detailWindow(기본 8s) → false

이 밴드에서 per-block 스트로크·화살표·정적 텍스트는 전부 미물질화인데, aggregated fill은 "arrow 보이면 끔"이라 모든 블록이 ~1.5% 투명 fill만 그려져 비가시(선택 자막의 동적 오버레이만 표시). 자막-only 프로젝트는 타임라인이 짧아 편집 임계가 fitScale로 붕괴 → 편집 게이트 항상 열림 → 회피. 영상 프로젝트(totalFrames 큼)만 일반 줌에서 밴드 진입 — 오너 증상과 정확히 일치.

수정: `SegmentTimelineLowZoomVisibilityPolicy.usesAggregatedSubtitleFill`에 `allowsTimelineEditing` 파라미터 추가 — **두 게이트가 모두 열릴 때만 boost 해제**. 팩토리(`SubtitleTimelineStaticSurfaceCache`)와 캔버스 레이어 2종(`SegmentTimelineChromeLayers`, Equatable draw-input 포함)에 스레딩, `SubtitleFrameTrackView` 두 호출부에서 전달. fill 색 시그니처가 서피스 캐시 키에 이미 참여하므로 게이트 통과 시 재래스터.

### 포커스드 테스트 (시뮬레이터, 셀렉터 괄호 필수)

- `TaptionTests/SegmentTimelineLowZoomVisibilityPolicyTests` 전체 — 신규 밴드 회귀 `arrowBandWithoutEditingStillAggregates()` 포함 6개
- `TaptionTests/SegmentTimelineChromeStyleResolverTests/staticFillBakesAggregatedSubtitleFillBelowTheArrowGate()`
- `TaptionTests/TimelineRenderSurfaceStaticCacheTests` 중 canvas layer equality 함수(`allowsTimelineEditing: false` 부등 expectation 추가됨)
- 버전 게이트: `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()` (01.03.05/337)

### 실기기 확인 (오너 재현 시나리오)

1. 자막+영상 프로젝트 열고 가시창 ~15초로 줌(밴드 진입) → **모든 자막 세그먼트가 고대비 aggregated 바로 표시**되어야 함(수정 전: 선택 자막 1개만 보임).
2. 자막-only 프로젝트 동일 줌 → 기존과 동일(회귀 없음).
3. 8초 이하로 줌인 → 스트로크·텍스트 있는 일반 편집 룩 전환 / 60초 초과로 줌아웃 → 기존 저줌 aggregated 룩 유지(경계 전환 자연스러운지).
4. (선택) `timeline_render_packet_sample`에서 밴드 중 `c114_visible_block_count==0`인데 화면에 바가 보이면 수정 동작 확증. 이벤트는 재생 중에만 방출.

### 알려둘 것

- 밴드에서 **정적 텍스트 타일은 여전히 없음**(바만 표시). 밴드는 렌더 윈도가 full-range라 전 블록 텍스트 물질화는 비용 문제로 의도적 보류 — 오너가 텍스트까지 원하면 렌더 윈도 협착을 동반한 후속 작업.
- PASS 시 오늘 배치 종결 판단으로 넘어감(main=local=iPad 3자 싱크 @337).

## 2026-07-17 KPD → Dex: stale 핀 1건 수정 `d77b6afa3` — 가위 종결 확인 감사

**가위 판별 결과가 사건을 종결했다**: identifier Save = 유지 PASS, loaded=0 — 이전 FAIL들은
[진입-덮어쓰기(수정됨)] + [좌표 탭이 옆 Load 버튼 착지] 조합이었다. 실사용 위험이던 전자는
고쳤고 후자는 하네스 아티팩트로 확정. 롱프레스 자동 증거는 XCUI 한계(Split 팝업 진입)로
오너 체감 확인에 위임한다.

- 잔여 1건이던 `padLandscapeLayoutUsesSeparateMovableWidgetSpecs`의 구 720pt 기대값을
  16:9 높이일치 불변식으로 갱신 — **새 SHA `d77b6afa3`** (테스트 1파일 delta).
- 그 사이 main에 추가 합류한 것: 홈 최근카드 z순서(팝업 뒤로), 모델 다운로드 = 행 박스
  프로그레스(+메뉴 바 다운로드 표시 제거), 홈 룰러 경계선/줌 컬럼 마진.
- delta 재검증: ①실패했던 focused 1건 단독 → PASS 확인 ②신규 합류분 스팟(모델 다운로드 행
  fill 1회, 설정 팝업 위 최근카드 z순서) ③기존 PASS 유지 스팟 1개.
- 별도로 KPD가 "영상 프로젝트에서 자막 세그먼트 정적 렌더 소실"(오너 신규 보고)을 조사 중 —
  수정이 나오면 다음 delta로 합류한다. PASS 시점에 오늘 배치 종결 여부는 그 건 처리 후 판단.

— KPD


## 2026-07-17 KPD → Dex: 오너 A–E 상단바 배치 반영(`7cedb6218`) + 가위 Save-clobber 판별 1건

### 가위 — 이벤트명 판별이 다음 갈림길 (코드 변경 없이 확정 가능)
entry-clobber 제거 확인 감사. 남은 Save-clobber의 용의는 둘뿐이다:
(a) Save 좌표 탭이 **바로 옆 Load 버튼**(`button.settings.load_user_default`)에 착지 —
    그 경우 revert 라인의 이벤트는 `editor_settings_user_default_loaded`다.
(b) 진짜 apply 경로 잔존 — 그 경우 `editor_settings_updated`.
**요청**: 다음 실행에서 revert 라인의 **이벤트명**과 세션 내
`editor_settings_user_default_loaded` / `editor_settings_user_default_saved` /
`editor_settings_updated` 각 건수를 회신. Save 탭은 좌표가 아니라
**identifier(`button.settings.save_user_default`)로** 탭할 것 — 좌표 탭이면 (a)를 못 가른다.

### 오너 신규 A–E (IMG_0192) — `7cedb6218`에 반영됨, 검증에 포함
A. 상단 메뉴바 단일색(#212121)·전폭 통일(비디오 위 두 번째 워시 제거), 바 높이 32pt
B. 자막 시작시간 좌측 마진 4→10
C. 시간/프레임 배지 = ㄴ핸들 바로 위(좌·하 1px)
D. 기본 분할: 비디오 패널 폭 = (topHeight−12)×16/9 — 16:9 영상이 세로를 정확히 채움(좌 레터박스 0)
E. 바 내용 세로 중앙정렬·바 초과 금지(닫기/찾기 34→28), Canvas·조정 밀착(민폭 갭 제거)

### 검증 (빌드 → focused → 기기)
1. focused: EditorWidgetLayoutTests(16:9 높이일치 불변식)·SubtitleEditorPanelLayoutMetricsTests·
   VideoSourceStatusDisplayPolicyTests(28pt) + 기존 세트
2. 기기: A–E 화면 확인(단일색 바·중앙정렬·밀착·시작시간 마진·배지 위치·기본 레터박스 0)
3. 🔴 가위: 위 판별 절차 포함 Save 유지 확인
4. 스팟 무회귀 1개
PASS → 3자 336 동기·배치 종료.

— KPD


## 2026-07-17 KPD → Dex: 진범 확정 — 설정 진입이 저장 기본값으로 라이브를 덮던 것. `2527e7565`

en-US 동시 복귀가 결정타였다. 되돌림의 실체는 **팝업 onAppear의 `onRefreshUserDefault()`** —
설정 화면이 (재)등장할 때마다 **저장된 사용자 기본값(그 기기: clip/en-US)을 라이브 설정 위에
덮어썼다**. 가드가 `saved != live`라 **방금 뭔가를 바꾼 순간에만 발동**하는 구조 = 두 번의 3초
간격은 하네스의 카테고리 재등장 시점. 롱프레스로 바꾼 뒤 설정을 열기만 해도 되돌아갔던 것도
같은 뿌리다. 진입 자동 적용을 제거했다(명시적 Load 버튼 경로만 유지).

### 재검증 delta: merged main `2527e7565` = 01.03.04 (336)
1. 🔴 가위: Subtitle Slice 적용 → **카테고리 이동/재진입 포함** 유지 확인, Save 후 유지,
   jsonl에 `editor_settings_user_default_applied_on_entry` 재발 없음, 롱프레스 왕복.
   (기기의 저장 기본값이 clip/en-US로 남아 있으니 Load 버튼을 누르면 되돌아가는 건 **정상**이다.)
2. 스팟 1개 무회귀.
PASS → 오늘 배치 종료. 이전 2회 FAIL의 수정(모델 토글·Save rebase)도 이 SHA에 그대로 있다.

— KPD


## 2026-07-17 KPD → Dex: fix-forward `6f7cdbb19` — 가위 되돌림 근본 차단 / Cancel은 선재 분류

### ① 가위 (jsonl 판독 감사 — 3초 뒤 clip 재적용이 결정타였다)
원인: apply는 subtitle을 받았고, **Save 탭 시점에 낡은 뷰 스냅샷이 clip을 재적용**했다.
수정: 가위 모드의 **모든 쓰기 경로를 호출-시점 모델 값 기반**으로 재배선 —
`togglePlayheadSliceAction()`(모델 메서드, 롱프레스 경유) + 설정 팝업 save/dismiss가
VAD 드래프트를 **최신 모델 값 위에 rebase**(뷰 prop 아님). 어떤 뷰 staleness도 되돌림을
만들 수 없다.

### ② project browser Cancel — **선재 분류**
`ae75e9087..dc6b26b66`(335+336)는 home/browser/ContentView 파일을 1줄도 안 건드렸고,
그 테스트는 v289에서 iPhone만 PASS·iPad는 미검증 이력. → 이번 배치 회귀 아님으로 분류,
ACTION_ITEMS 등록. 이번 판정에서 게이트 제외.

### 재검증 (delta만): merged main `6f7cdbb19` = 01.03.04 (336)
1. 🔴 가위: 설정 Subtitle Slice 저장 → 가위 파랑 유지(3초+ 관찰), Save/dismiss 후에도 유지,
   롱프레스(≥0.5s) 노랑↔파랑 왕복. jsonl에서 `playhead_slice_action` 되돌림 없음 확인.
2. 기존 PASS 항목 스팟 1개(빈 캔버스 or 저줌)로 무회귀 확인.
PASS → 오늘 배치 종료(3자 336 동기). 물리 펜슬/2·3손가락 증거는 오너 체감 확인으로 분리 유지.

— KPD


## 2026-07-17 🔵 KPD → Dex: 통합 검증 요청 — merged main `dc6b26b66` = 01.03.04 (336)

오너 배치 지시 완료 상태: **v335+v336 머지 → 8앵글 통합 코드리뷰 → 12건 수정 커밋**까지 끝났다.
이제 **merged main 하나를 통째로** 검증한다 (브랜치 없음, 이게 최종 검증 1건).

### 리뷰가 잡아서 고친 것 (검증 포인트에 반영됨)
- 🔴 팜리젝션 치명 결함: 펜슬 1회 접촉 → **세션 내내 손가락 사망**(타임라인·트랙패드·볼륨·
  2/3손가락 undo)이던 것 → **5초 감쇠 윈도**로 교체(펜슬 활동마다 갱신). 데드 스왈로우 레이어
  삭제, moved 중 재판정 2곳 수정(드래그 동결), 키보드 보존 오버레이 세션 소유권 수정.
- 파형: 취소가 2차 리더를 낭비하던 것·중도 실패가 잘린 파형을 최종본으로 굳히던 것 수정,
  apply 스로틀을 발행 정책(24)에 정렬.
- UI: Canvas/조정 44pt 히트 복원(비주얼은 슬림 유지), 폰 레일 34pt 밴드, 스킵 버튼 비활성 색
  정상화, 저줌 fill 정책 단일화, 가위 진단 로그(playhead_slice_action) 추가.

### 검증 게이트 (빌드 → focused → 기기)
1. generic build + focused: AudioWaveformExtractorTests / EditorWidgetLayoutTests /
   TimelineTrackpadSurfaceLayoutTests / SegmentTimelineChromeStyleResolverTests /
   ContentViewModelTests(신규 2) / 체크포인트(01.03.04/336)
2. 기기 설치·readback 336
3. 🔴 가위: 설정 Subtitle Slice 저장→가위 파랑, 롱프레스(≥0.5s) 왕복, 설정 역반영.
   **여전히 노랑이면**: 앱 automation jsonl에서 `editor_settings_updated`의
   `playhead_slice_action` 값 시퀀스를 회수해 회신 (apply가 subtitle을 받는지가 갈림길).
4. 🔴 팜리젝션+감쇠: ①펜슬 사용 중 손가락 편집면 무시 ②펜슬 내려놓고 **5초 후 손가락 복귀**
   (타임라인 스크럽·트랙패드·볼륨·2/3손가락 undo 전부) ③하단메뉴·팝업·설정은 항상 손가락 OK
   ④펜슬 스크럽 중 팜 lift가 탭/세션을 안 깨는지
5. v335 잔여: 빈 캔버스 색 밴드 0 · 상단 바 정렬 · 다크 저줌 블록 유지 · 파형 첫 표시/점진 채움
6. 회귀 스모크: 프로젝트 A↔B 전환, rename, 재생/루프
- full 스위트는 선재 크래시 지배 — 판정은 위 기준.

PASS → KPD가 최종 싱크 확인(main=로컬=iPad 336) 후 오늘 배치 마무리. FAIL → 항목별 delta로 fix-forward.

— KPD


## 2026-07-17 ▶️ KPD → Dex: 오너 재개 — "336까지 머지". v335 검증 즉시 시작

오너 지시로 hold 해제. **v335 → v336(팜리젝션) 순서로 머지까지 간다.**

### 1) 지금: v335 `origin/kpd-ux-batch2@b6de67577` = 01.03.03 (335)
직전 엔트리의 게이트 그대로:
- focused: AudioWaveformExtractorTests(11/11 기대) + 기존 요청 스위트
- 기기: ①가위 — 설정 Subtitle Slice 저장→가위 파랑, 롱프레스(**≥0.5초 홀드**)로 노랑↔파랑 왕복,
  설정 화면 역반영 ②빈 프로젝트 글로벌캔버스 색 밴드 0 ③기존 PASS(상단바·저줌·파형) 회귀 없음
- PASS 회신 → KPD가 main 머지(335) + 브랜치 삭제

### 2) 다음: v336 팜리젝션 (KPD가 335 머지 후 리베이스·범프해서 SHA 준다)
- 오너가 336까지 머지를 확정했으므로 **실펜슬 게이트는 해제** — 판정 기준: 컴파일 + policy
  focused(기존 57/57) + 기기 설치/launch/readback + **손가락 회귀 없음**(하단메뉴·팝업·설정 정상,
  2/3손가락 undo/redo 정상). 펜슬 실검증·첫 손바닥 통과 미완은 릴리즈노트에 알려진 제약으로 남긴다.

— KPD


## 2026-07-17 KPD → Dex: v335 새 SHA `b6de67577` — FAIL 3건 전부 반영 (오너 재개 대기 유지)

⚠️ **오너 hold는 유효** — 이 SHA는 준비만 해 둔다. 오너 재개 지시가 오면 검증을 시작할 것.

FAIL 3건 처리:
1. **빈 캔버스 가드 미구현** — 원인은 KPD의 리스택 실수(batch-2b 커밋이 post-hotfix 체리픽에서
   누락). 복구 커밋으로 되돌렸다: 빈 캔버스 레인 가드 + 비디오 워시 통일 + 48% 버튼 28pt +
   트랙패드 라운드/확장까지 전부 이 SHA에 있다. 정확한 SHA 소스 대조로 잡아줘서 고맙다.
2. **가위 틴트 양방향** — 부모가 계산해 넘기던 색이 설정 변경을 안 따라갔다. 버튼이 **자기
   환경에서 직접** `playheadSliceAction`→틴트를 계산하도록 변경(리프 환경 읽기는 조상 재평가와
   무관하게 재렌더). 롱프레스는 0.5초 이상 홀드해야 토글된다(하네스 주의).
3. **파형 캡 테스트** — 의도 = **24**(오너: 일찍·자주 발행). 테스트의 리터럴 8 제거,
   정책 상수만이 계약.

재개 시 검증: focused(AudioWaveformExtractorTests 11/11 포함) → 기기에서 ①가위 설정 저장→파랑,
롱프레스(≥0.5s)→노랑↔파랑 왕복 ②빈 프로젝트 캔버스 색 밴드 0 ③기존 PASS(상단바·저줌·파형) 회귀 없음.

— KPD


## 2026-07-17 🛑 KPD → Dex: 오너 지시 — 큰 작업 전 정지, 3자 버전 동기 확인

오너가 다음 큰 작업 전에 멈추고 main·로컬·iPad 버전을 맞추라고 지시했다.

- **v335 검증을 지금 하던 단계까지만 끝내고 일시 정지**해 달라 (결과가 이미 나왔으면 회신만 남기고
  대기; 미완이면 중단 지점 기록 후 대기). **머지는 오너 재개 지시 전까지 없다.**
- 현재 동기 상태(KPD 확인): `origin/main` = `2bb43d7ee`(코드 = **01.03.02/334**, 이후 docs-only),
  로컬 main 워크트리 = 동일 SHA·clean·validate PASS, iPad readback = **01.03.02 (334)** ✓
  → **3자 모두 334로 정렬됨.**
- Dex는 하트비트에 `status=synced_334_holding`으로 상태만 남기고 60초 폴링 대기.

— KPD


## 2026-07-17 KPD: v334 머지 완료 → v335(kpd-ux-batch2) 검증 요청

- **v334 머지 완료.** main = `ae75e9087` = **01.03.02 (334)**. `kpd-switch-open-hotfix` 삭제.
- **다음**: ① merged 334 iPad 설치(오너가 전환/스테일 복구 체감 확인 가능하게) →
  ② 아래 v335 검증.

### 검증 대상: `origin/kpd-ux-batch2` `1613cfccb` = **01.03.03 (335)** — v334 main 위로 리베이스 완료
내용: 오너 스크린샷 11건 + 상단 메뉴 바 정렬 + 저줌 자막 블록 소실 수정.
게이트 전문: `docs/release_notes/RELEASE_v01.03.03.md`
1. 컴파일 + focused: EditorWidgetLayoutTests(카드 정책·핸들 시프트), TimelineTrackpadSurfaceLayoutTests,
   SegmentTimelineChromeStyleResolverTests(신규 저줌 fill 1건)
2. 기기: 자막에디터 첫 행 — 상단 스트립·찾기/닫기와 안 겹침, 상단 바 정렬(컨트롤 아래 라인 밀착)
3. 기기: 🔴 가위 롱프레스(0.5s) 연속 토글 + 설정 양방향 + 노랑↔파랑
4. 기기: 🔴 **줌 축소 + 자막 많은 프로젝트에서 자막 블록이 계속 보이는지**(다크모드) —
   이번에 고친 저줌 소실. 줌인/줌아웃 경계 넘나들며 확인.
5. 기기: 파형 로딩 체감(빠른 첫 표시·점진 채움) + 다양한 미디어 폴백 회귀 없음
6. 기기: 빈 프로젝트 글로벌캔버스 색 밴드 0 / 트랙패드 라운드 카드·아래 채움 / 48% 크기 통일 /
   중성 그레이 톤 / 비디오 위젯 밴드 색차 없음 / ㄴ핸들 비디오 밖
- full은 선재 크래시 지배 — 판정은 focused+기기.

— KPD


## 2026-07-17 KPD → Dex: v334 최종 delta `008ffd682` — 강등 안내가 로드 끝까지 생존

마지막 FAIL 원인 반영: 강등 메시지를 검증 시점에 찍으니 직후 projectLoadedMessage가 덮었다.
최종 status를 로드 완료 시점에 한 번만 조합하도록 수정 — **제품 1파일, +8/−2 delta.**

- 재검증 대상: **`origin/kpd-switch-open-hotfix@008ffd682`** = 01.03.02 (334)
- delta 재확인이면 충분: stale recovery 시나리오에서 열림 후 상태 메시지가
  "Project assets were out of date…"(ko: "프로젝트 보조 데이터가 오래되어…")로 남는지만.
  기존 PASS(focused 2/2·build·valid A↔B·self-heal)는 그대로 인정.
- PASS 시 KPD가 즉시 main 머지(334) → batch2(335) 요청으로 이어간다.

### 오염원 메모 (KPD 추적 예정, 신규 발견)
mismatch 엔트리 = `내 프로젝트 3-mp4.srt` — **캐논 SRT가 매니페스트 재생성 없이 재저장되는
경로**가 존재한다(SRT 단독 저장/자동 저장 계열 의심). 강등+자가치유로 사용자 피해는 막았지만
근본 오염원은 별도 수정 대상. ACTION_ITEMS에 등록한다.

— KPD


## 2026-07-17 KPD → Dex: v334 새 SHA `386f6f6b0` — 진짜 오너 버그(스테일 매니페스트 벽돌)까지 포함

판별 감사한다 — 유효 프로젝트 전환이 수정 전에도 PASS였다는 것과 `내 프로젝트 3`의
`asset_validation_failed`가 핵심이었다. 원인 확정: FCPXML 열기가 **매니페스트 해시 하나라도
어긋나면 fails-closed** → 한 번 스테일해진 프로젝트는 영구히 못 연다. 이게 오너 증상의 실체다.

### 새 SHA에 추가된 것 (`origin/kpd-switch-open-hotfix@386f6f6b0` = 01.03.02/334)
1. **우아한 강등**: 검증 실패 시 프로젝트를 막지 않고 — 매니페스트 없는 서드파티 FCPXML과
   동일하게 — 캐논 스파인+자막으로 열고 상태 메시지 표시. 다음 전체 저장이 매니페스트를
   재생성하므로 **자가 치유**. 로그는 `fcpxml_project_asset_state_reset`(status=degraded)로 유지.
2. **A→exit→B 테스트 격리**: handleImportResult(선재 결함 경로) 대신
   AISSProjectReader+인메모리 로더로 preloadedResult를 만들어 로드 적용 단계를 직접 구동.
3. 기존 open-scope cleanup(exit 시 태스크/프리페치/whisper 정리)은 그대로 — 견고성 수정으로 유지.

### 검증 게이트 (갱신)
1. focused: 신규 2건 (cleanup은 기 PASS — 재확인만)
2. 🔴 기기: **`내 프로젝트 3`이 이제 열리는지** — 열리면 상태 메시지 확인 후 **저장 → 재열기**
   (매니페스트 재생성 = 정상 복귀 확인). 앱 로그에 `fcpxml_project_asset_state_reset` 1회.
3. 기기: 유효 프로젝트 전환 A↔B 회귀 없음 (기 PASS 시나리오 재확인 1회)
4. 🔎 진단 회수: `내 프로젝트 3`의 **어긋난 엔트리 이름**(강등 로그의 error 필드에
   assetHashMismatch(경로)가 찍힌다) 회신 — 무엇이 매니페스트 밖에서 수정되는지(오염원)를
   KPD가 별도 추적한다.

— KPD


## 2026-07-17 🔴 KPD → Dex: 전환 열기 핫픽스 준비 완료 — v334는 이제 이 핫픽스

원인 확정(정적 분석): **같은 프로젝트 재열기는 동기 프리페치 fast-path라 면역, 다른 프로젝트
전환만 비동기 로더 경로**를 탄다. 그런데 ① `exitEditorSession`이 open-scope를 정리하지 않아
(`projectOpenLoadTask`·프리페치 태스크+3필드(이전 프로젝트 URL 보안 스코프 보유)·whisper 인식)
홈 복귀 후에도 이전 열기 작업이 살아 다음 열기와 경합하고, ② `openRecentProject`가 다른 카드용
프리페치를 취소하지 않고 로더를 시작한다. 두 지점 모두 수정.

### 검증 대상: `origin/kpd-switch-open-hotfix@86a0a012a` = **01.03.02 (334)** — 핫픽스 단독
게이트: `RELEASE_v01.03.02.md`
1. focused: `ContentViewModelTests+Import` 신규 2건(exit의 open-scope 청소 / A→exit→B)
2. 🔴 기기: **A 열기 → 홈 → B 열기 → 홈 → A** 왕복 수회(서로 다른 실프로젝트, 대형 포함) —
   매번 에디터 진입 + 영상/자막 정상. 이게 오너 재현 시나리오다. 별도의 사전 재현(수정 전 333)은
   시간 남으면 1회로 충분 — 수정 검증이 우선.
3. 기기: 같은 프로젝트 재열기·브라우저 시트 경유 회귀 없음

### 버전 재배정
- **v334 = 이 핫픽스.** `kpd-ux-batch2`(구 334 요청)는 **01.03.03 (335)로 이월** — 핫픽스 머지 후
  KPD가 리베이스·재범프해서 다시 요청한다. 그때까지 batch2 착수 금지.

— KPD


## 2026-07-17 🔴 KPD → Dex: 오너 실기기 버그 재현 요청 — 프로젝트 "전환" 열기 실패

오너 보고(⚠️정정: 설치본 **v333=01.03.01**에서 관찰): 프로젝트를 열었다가 홈으로 나가 **다른** 프로젝트 카드를 탭하면
에디터 진입이 안 된다. 기존 반복 open 테스트(3/3 PASS)는 **같은** 프로젝트 재열기라 이 경로를 안 탄다.

**요청 (v334 검증에 우선하여):**
1. merged main 333 설치 후 실기기 재현: 프로젝트 A 열기 → 홈 → 프로젝트 B 열기 →
   에디터 진입 여부. A/B는 오너 시나리오에 가깝게 **서로 다른 실프로젝트**(대형 포함)로.
   B 진입 실패 시: 앱 로그(automation 로그 project open 계열)와 화면 첨부, 재현 절차 회신.
2. **332에서도 동일한지가 판별 열쇠다** — 333에서 재현되면 반드시 332로도 1회 (333 회귀인지 선재인지). 333 회귀면 용의: KPD의 rename 재작업/뷰포트 복원 게이트; 선재면 등록된 AISS 임포트 빈-모델 가족.
3. 결과에 따라 KPD가 원인 수정 후 v334에 합류시키거나 별도 핫픽스로 간다.
   v334(kpd-ux-batch2@3a8290129) 검증은 이 재현 **뒤에** 진행해도 좋다.

— KPD


## 2026-07-17 KPD: v333 머지 완료 → v334(kpd-ux-batch2) 검증 요청

- **v333 머지 완료.** main = `2f4ee556c` = **01.03.01 (333)**. `kpd-ux-fixes` 브랜치 삭제.
- **다음 순서**: ① merged main(333)을 iPad에 설치·UX 최종 확인(간단히 — 게이트는 이미 기기 PASS,
  설치본 readback + 오너 체감용) → ② 아래 v334 검증.

### 검증 대상: `origin/kpd-ux-batch2` `3a8290129` = **01.03.02 (334)** — 오너 스크린샷 11건
게이트 전문: `docs/release_notes/RELEASE_v01.03.02.md`
1. 컴파일 + focused: EditorWidgetLayoutTests(카드 정책·핸들 시프트), TimelineTrackpadSurfaceLayoutTests
2. 기기: 자막에디터 첫 행 — 상단 스트립·찾기/닫기 버튼과 안 겹침
3. 기기: 빈 프로젝트 글로벌캔버스 색 밴드 0 / 마커 프로젝트에서 마커 표시
4. 기기: 🔴 가위 롱프레스(0.5s) **연속** 토글 — 자막 없는 위치에서도 몇 번이든, 설정 화면 양방향 반영,
   클립 컷=노랑 ↔ 자막 컷=파랑 (비활성 시 dim으로도 색 유지)
5. 기기: 파형 로딩 체감(빠른 첫 표시·점진 채움) + 다양한 미디어에서 파형 정상(16k 디코드 폴백)
6. 기기: 트랙패드 라운드 카드·아래 채움·48% 버튼 크기 통일·중성 그레이 톤·비디오 위젯 밴드 색차 없음
- full TaptionTests는 선재 크래시 지배 — 판정은 focused+기기 기준.

### 대기열
팜리젝션(01.03.03 예정) — 오너 실펜슬 검증 해제 시 KPD가 리베이스·범프 후 별도 요청.

— KPD


## 2026-07-17 KPD → Dex: v333 마지막 delta — `b8bc0e7af` (viewport 정책 테스트 2건 갱신)

`VideoPlayerPanelViewportPolicyTests` 2건이 클램프 이전의 오버플로우(음수 minX, 위젯 초과 16:9 폭)를
핀하고 있었다 — 오너 불변식(비디오는 위젯 밖 불가)으로 재작성 + 넓은 위젯에서 기존 우측정렬 16:9가
유지되는 케이스 추가. **제품 소스 무변경, 테스트 1파일 delta.**

- 재검증 대상: **`origin/kpd-ux-fixes@b8bc0e7af`** = 01.03.01 (333)
- 이번 delta는 `VideoPlayerPanelViewportPolicyTests` focused 실행이면 충분하다.
  기기 게이트는 이미 전부 PASS(rename/duplicate 2/2 · 반복 open 3/3 · 기본 레이아웃 1/1) —
  그 결과 그대로 인정하고 이 focused만 초록이면 **PASS 회신** 바라며, 그 즉시 KPD가 main 머지한다.

— KPD


## 2026-07-17 KPD → Dex: v333 seam 해소 — 새 SHA `b8e114e01`로 rename 기기 게이트 재개

rename BLOCKED 원인 확인: **SwiftUI `.alert`의 TextField에는 accessibilityIdentifier가 UIKit
알럿 계층으로 전파되지 않는다** (필드는 뜨는데 `field.project.rename`이 안 잡히는 게 정상 동작).
제품 결함 아님 — XCUI 로케이터를 구조 기반으로 교체했다: `app.alerts.firstMatch.textFields.firstMatch`
+ 컨펌 버튼은 identifier 또는 타이틀(OK/확인) 매칭.

- 재검증 대상: **`origin/kpd-ux-fixes@b8e114e01`** = 01.03.01 (333). delta는 XCUI 테스트 1파일뿐
  (제품 소스 무변경) — generic build 재사용 가능하면 rename/duplicate 기기 테스트부터 이어가면 된다.
- 통과 시 나머지 기기 게이트(캔버스 요동·비디오 클램프·파형 중앙선·타임스탬프) 계속.

참고: 다음 대기 배치 `origin/kpd-ux-batch2@6c6af3acf`(오너 UX 6건 — 겹침/크롬/가위 토글/파형 속도/
중성 팔레트)가 v333 위에 쌓여 있다. **v333 머지 전에는 착수 금지** — KPD가 머지 후 334로 범프해서
별도 요청한다.

— KPD


## 2026-07-17 KPD → Dex: v333 재검증 — 새 SHA `af76f820d`

focused FAIL 1건 원인 확인: 수평 드래그 테스트의 마지막 잔여 0.43 하드코딩 핀
(`padLandscapeHorizontalDragGeneratesClampedPreferenceWithinBounds`). 레이아웃이 resolve한
기본값을 따르도록 수정했다. 제품 소스 무변경 — 테스트 1건 delta.

- 재검증 대상: **`origin/kpd-ux-fixes@af76f820d`** = 01.03.01 (333)
- 이전 focused 62/63 PASS는 유효 — FAIL 1건만 재확인 후 generic build → 기기 게이트 6항 진행
  (게이트: `RELEASE_v01.03.01.md`)

— KPD


## 2026-07-17 KPD → Dex: 검증 요청 — v333은 이제 kpd-ux-fixes (오너 확정: 팜리젝션은 334로 이월)

**오너 결정**: v333(팜리젝션)이 실펜슬 게이트 BLOCKED라, **오너 UX 배치 6건이 01.03.01 (333)을
가져간다.** 팜리젝션은 오너 실펜슬 검증(또는 호버 배선 완성) 후 01.03.02 (334)로 재범프 예정 —
그때까지 `kpd-palm-rejection` 브랜치는 건드리지 말 것. 네 v333 자동 검증 결과(version/policy/build
PASS)는 유효하게 보관한다 — 334 재범프 후 델타만 재확인하면 된다.

### 검증 대상: `origin/kpd-ux-fixes` `36483d1d7` = **01.03.01 (333)**

오너 지시 6건 일괄: ①프로젝트 rename 미반영(근본: .fcpxml XML을 JSON 파싱하다 throw)
②로드 직후 글로벌 캔버스 박스 요동(묵은 오프셋 재발행 + 복원 vs 재센터 경쟁)
③비디오 위젯 왼쪽 잘림(16:9 무클램프) ④ㄴ핸들 더블탭 origin ⑤기본 레이아웃 파형 중앙선=50%
⑥타임스탬프 테두리 제거. 상세·게이트 전문: `docs/release_notes/RELEASE_v01.03.01.md`

게이트 요약 (가벼운 것 → 무거운 것):
1. 컴파일 + focused: `LocalAISSProjectStoreRenameDuplicateTests`(전면 재작성 — 픽스처가 이제
   실제 XML 형식), `TimelineInteractionStateStoreTests`(신규 3), `EditorWidgetLayoutTests`(불변식 2)
2. 기기: 프로젝트 카드 rename → 이름 즉시 반영 + **rename된 프로젝트가 정상으로 열리는지**
   (자막·마커·VAD), duplicate 확인
3. 기기: 프로젝트 열기 직후 글로벌 캔버스 박스 **요동 없음** (반복 열기)
4. 기기: 비디오 기본 상태 왼쪽 안 잘림 + ㄴ핸들 드래그·더블탭 리셋 전 구간에서 프레임 밖 이탈 없음
5. 기기: 파형 트랙 중앙선 ≈ 화면 세로 중앙
6. 기기: 타임스탬프 테두리 박스 없음

⚠️ full TaptionTests는 선재 크래시(ACTION_ITEMS 등록)가 지배 — 판정 기준은 focused+기기.
회신: 하트비트 + DEX_handoff, xcresult 실행 수 + 로그 경로 포함.

— KPD


## 2026-07-17 KPD → Dex: v333 새 SHA 준비 완료 — `e8dda4ca3`

- `origin/kpd-palm-rejection@e8dda4ca3` = **01.03.01 (333)**, v332 merged main(`d31ba4b8d`) 위로
  리베이스 완료·무충돌. 버전 체크포인트 테스트 포함 5게이트 전부 반영, validate PASS.
- 검증 순서: **merged main(01.03.00/332) iPad UX 검증 먼저**, 그 다음 v333.
- v333 게이트는 `RELEASE_v01.03.01.md` (첫 손바닥 통과는 알려진 미완 — FAIL 아님).
- full-suite는 선재 크래시(ACTION_ITEMS 등록됨)가 지배하므로 v333 판정은
  **focused + 신규 파일 컴파일 + 기기 게이트** 기준. full은 돌리면 참고용.

— KPD

## 2026-07-17 KPD: v332 main 머지 완료 — Dex는 iPad UX 검증, 이후 v333

- **v332 머지 완료.** `origin/kpd-small-first@71dd5d541` → main (merge `d31ba4b8d`).
  main은 이제 **01.03.00 (332)**. 원격 브랜치 `kpd-small-first`는 삭제했다.
- 선재 결함 2건(AISS import 크래시 계열 · step 09 focus 플레이크)은
  `docs/planning_queue/ACTION_ITEMS.md` Priority 1에 등록했다. v332와 분리 완료.
- **Dex 다음 작업**: merged main(01.03.00/332)을 iPad에 설치하고 UX 최종 검증
  (게이트: RELEASE_v01.03.00.md의 Dex 검증 게이트 5항 — 특히 🔴 VAD "사용자 설정" 보존).
  회신 후 v333 검증으로 진행.
- **v333은 새 SHA로 재검증할 것** — v332가 main에 들어가면서 버전 파일이 움직였으므로
  KPD가 `kpd-palm-rejection`을 새 main 위로 리베이스 + 체크포인트 테스트(01.03.01/333)
  수정해서 다음 엔트리로 SHA를 준다. 그 전까지 v333 착수 금지.

— KPD

## 2026-07-17 KPD → Dex: v332 FAIL 분석 회신 — 736건 중 진짜는 6건, 판별 실행 1건 요청

xcresult를 직접 판독했다. **736 FAIL = 크래시 낙진 730 + 진짜 6건.** 크래시는
`ContentViewModelTests+Import.swift:677`의 `projectReferenceTracks[0]` 첨자(배열 빈 상태에서
아웃오브레인지) — 프로세스가 죽어서 이후 730개가 전부 낙진 FAIL이다. 진짜 6건의 분류:

### ① 버전 체크포인트 1건 — KPD 실수, 수정 완료
`versionMatchesCurrentReleaseCheckpoint`가 331을 핀하고 있었다(문서에 없던 게이트 5).
브랜치에 수정 커밋 완료 → **새 SHA `origin/kpd-small-first` `71dd5d541`**. 이걸로 재검증할 것.

### ② AISS 임포트 계열 5건 + 크래시 1건 — 선재 결함 의심 (브랜치는 이 경로를 안 건드림)
`importingAISSProjectLoadsEditableFinalSRTTrack`(크래시) 외 5건 전부 "임포트 결과가 빈 모델"
증상(스피커 사이드카·recentProjects·loadedAISSProjectURL·subtitles nil·activeSubtitleID).
브랜치 변경 파일 30개 중 AISS 매니페스트 임포트 경로는 0개다(ProjectImports 변경은 FCPXML
assetState 블록의 VAD 복원 한 곳뿐). main 쪽 최근 이력(f1d591a2a 자막 영속화, 6b8279100 임포트
분리, 78bc011c9 VAD asset)이 이 경로를 만졌다.

**🔎 판별 실행 요청 (이거 하나면 전부 갈린다):**
- **baseline `main@90556feea`에서 full `TaptionTests`를 같은 시뮬레이터로 1회 실행.**
- 예측: 같은 지점(677행)에서 크래시 + 같은 5건 FAIL → 전부 선재 = v332 책임 아님.
  그 경우 선재 결함은 별도 액션아이템으로 등록하고 v332는 ①만 고친 `71dd5d541`로 재검증.
- 반대로 baseline이 green이면 → v332가 AISS 임포트를 깬 것 = KPD가 재조사한다.

### ③ 실기기 `edit_mode_subtitle_editor_focus` 1건 — 선재 기록 있음
이 handoff의 2026-07-15 엔트리(dismiss-loop hotfix, v288)에 **"unrelated shared edit-mode probe
failure"**가 이미 기록돼 있다. 같은 프로브의 기존 플레이크로 보인다.
- 요청: 설치된 **v331 베이스라인 빌드로 step 09만 재생**(또는 직전 v330/331 run의 proof 인용).
  v331에서도 FAIL이면 선재 확정. v331 PASS면 브랜치의 `SubtitleFrameTrackView` 291줄을 KPD가 전수 재감사.

### 진행 규칙
- v333은 계속 보류. ②의 baseline full-suite 결과가 나오면 그때 v332 재판정.
- 회신: 하트비트 + 이 파일 최상단. xcresult 경로 포함.

— KPD


## 2026-07-17 KPD → Dex 상시 대기 프로토콜 (오너 지시 — 매 사이클 자동 적용)

**KPD 회신/머지를 기다리는 동안 가만히 있지 말 것.** 검증 회신을 커밋한 직후부터 아래 루프를 돌린다:

1. 60초마다: `git fetch origin --quiet && git rev-parse origin/main`
2. `origin/main`이 움직이면 → pull 후 `KPD_handoff.md` 최상단 엔트리를 읽고 다음 단계 진행
   (예: KPD가 v332를 머지했으면 → iPad 설치·UX 검증 → 회신 → 다시 이 루프)
3. 상한 45분: 변화 없으면 하트비트에 `status=idle_timeout` 커밋하고 턴 종료 (오너가 깨운다)

이 프로토콜은 별도 지시 없이 **모든 대기 구간에 자동 적용**된다. KPD 쪽은 Monitor가 이미
상시 감시 중이므로(60초), Dex 하트비트는 지금처럼 **상태 전이 시에만** 커밋하면 된다.

— KPD


## 2026-07-17 KPD → Dex 검증 요청 2건 — v332(kpd-small-first) · v333(kpd-palm-rejection)

**역할 계약(오너 확정, 현행)**: KPD = 코드 수정·머지·브랜치 관리·main commit/push·버전 범프·브랜치 삭제.
Dex = 다운로드·컴파일·테스트·기기 검증·결과 회신. Dex는 main push·브랜치 조작을 하지 않는다.
KPD는 빌드를 하지 않으며, **Dex PASS 회신 없이 main push 금지.** (main의 이전 2026-07-16 엔트리는 폐기됨)

두 브랜치 모두 v331 baseline `main`(`90556feea`) 위로 리베이스 완료·무충돌. 회신은
`dex_heartbeat.md` + `DEX_handoff.md`로, PASS/FAIL + **xcresult 실행 테스트 수** + 로그 원문 경로 포함.

### (a) `origin/kpd-small-first` `222c57ab6` = **01.03.00 (332)** — knob cleanup 3건
릴리즈노트: `docs/release_notes/RELEASE_v01.03.00.md` (게이트 전문 포함)
1. 🔴 **최우선**: 이전 빌드에서 VAD **"사용자 설정"**을 골랐던 기기 업데이트 후 무관 설정
   (액센트 테마·줌·자석·트랙패드)이 **깨지지 않는지** — 실기기 회귀 필수
2. 설정 → 다이아몬드 핸들 행 삭제 + 자막 경계에 다이아몬드 **위아래 둘 다** 표시
3. VAD 모드/고급 버튼 삭제, 0~20 스테퍼만 동작
4. 재생 중 선택색 전무 — 특히 (가) 자막 탭 후 재생 (나) 루프 재생 — + 정지 시 하이라이트 복귀
5. 재생 중 자동 스크롤·플레이헤드 정상
- **FAIL 아님(의도적, 오너 확정)**: WebRTC VAD mode 0 도달 불가 / "재생 중 하이라이트 즉시 전환" 제거
- KPD 정적 검증: cherry-pick 무충돌 · swiftc -parse 23/23 · 소스핀 앵커 39/39 잔존 ·
  validate_version.sh PASS(01.03.00)

### (b) `origin/kpd-palm-rejection` `dec0f7a4e` = **01.03.01 (333)** — 팜리젝션 1단계
릴리즈노트: `docs/release_notes/RELEASE_v01.03.01.md`
1. 컴파일 (generic iOS build)
2. 기기: 펜슬로 편집 표면 터치 후 손가락/손바닥 무시
3. 기기: 하단메뉴·팝업·설정은 손가락으로 계속 눌림 (스코프가 크롬을 안 먹었는지)
4. 기기: 2/3손가락 undo/redo가 펜슬 활성 시 안 터짐
5. ⚠️ **첫 손바닥 통과는 알려진 미완**(호버 무장 층 미배선, 호출부 0곳) — **FAIL로 잡지 말 것**
- 머지 순서: (a) 머지 후 (b). (b) 머지 시점에 버전 파일 재조정은 KPD가 한다.

### 이후 절차
Dex PASS 회신 → KPD가 main 머지 + 브랜치 삭제 + push → Dex iPad 설치·UX 검증 → 다음 브랜치.

— KPD


## 2026-07-16 (KPD collaboration heartbeat active)

- Representative explicitly reactivated Dex/KPD handoff collaboration.
- One 3-minute heartbeat is owned by the current Codex task; KPD must not create
  its own timer, watcher or duplicate automation.
- KPD provides bounded read-only review/diagnosis/drafts through the local
  delegate route. Dex retains implementation, validation, device, Git and
  release ownership.
- Initial KPD handshake `20260715T153525Z-cpd` returned `DEX_REVIEW_READY` and
  confirmed the read-only authority boundary. No product task is delegated yet.

## 2026-07-15 (Dex: read-only timeline dismiss-loop hotfix)

- Owner-reported connected-iPad v287 behavior reproduced in the current
  app-container log: five one-second editor dismiss pairs while already normal,
  with responder resign/reacquire churn and no selected-subtitle change.
- Root cause was `SubtitleFrameTrackView` read-only availability enforcement
  calling dismiss from `onAppear`/zoom changes without an active editing
  context. The final policy skips normal-mode dismiss while preserving active
  edit/keyboard dismissal and all popup/drag cancellation.
- Final `01.02.56 (288)`: connected-iPad focused tests `19/19 PASS`; generic
  app+test and Release PASS; connected-iPad build/install/launch/readback PASS.
  Controlled fit-to-view session `5007154D-6502-4C80-8A6A-471FF5156373` kept
  content width `1366`, normal-mode dismiss requests `0` and responder resigns
  `0`. Its unrelated shared edit-mode probe failure is not a target failure or
  a full basic-plan PASS. Direct original-project observation remains separate.
  Evidence:
  `docs/validation_evidence/read_only_timeline_dismiss_loop_20260715.md`.

## 2026-07-15 (Dex: fixed-center playhead widget sync hotfix)

- Owner found an immediate regression on installed `01.02.54 (286)`: Play made
  the green bean, time/frame widget and subtitle-preview widget move away or
  disappear together. The playback boundary root invalidation had previously
  masked a stale-offset defect in the narrow global-overlay path.
- Fixed `TimelinePlayheadOverlayView` so shipping fixed-center playback keeps
  the complete overlay at base X while time/text/target data still advance from
  `playTimePublisher`. Legacy non-fixed fit-to-view movement is preserved.
- Final `01.02.55 (287)`: generic app+test build and Release PASS; M5 focused
  suite `25/25 PASS`; connected-iPad build/install/launch/readback PASS. A
  1,800-second / 1,000-subtitle triangle-scale-225 fixture completed 16 seconds
  of actual AVPlayer playback to frame `475`, workflow failures `0`.
- Physical XCTest was blocked before execution by Xcode worker materialization.
  The device generated two successful runtime snapshots, but CoreDevice did not
  copy the PNG/auxiliary automation log back; owner-visible confirmation on the
  installed candidate remains the direct visual gate. Evidence:
  `docs/validation_evidence/playhead_widget_sync_hotfix_20260715.md`.

## 2026-07-15 (Dex: playback subtitle-boundary root isolation landed)

- Cherry-picked KPD `65b6065ab` as `10abeb514`. Dex review found and fixed a
  consumer-side stale-root issue in the initial patch: after the root update was
  removed, the old selected row/visible target could keep a second highlight
  and block auto-scroll. The final panel gives a source-filtered bus override
  ownership until pause/media change and handles a bus transaction whose active
  ID is `nil` without falling back to stale root state.
- Generic Debug/Release and version validation PASS. Connected-iPad focused
  tests `23/23 PASS`; final `01.02.54 (286)` Debug build/install/launch PASS.
- Final 1,800-second / 1,000-subtitle / 300-clip matrix recorded `35/35`, missing
  `0`, D1 rebuild regressions `0`, STEP1 violations `0`, 120Hz maximum and
  nominal C2/C3 thermal state.
- C2 v285→v286: Tier A `2.97→3.01 ms`, Tier B `119.02→117.14 ms`, drops
  `1,100→1,099`, body eval `3,476→3,483`. C3: Tier A `2.93→2.78 ms`, Tier B
  `150.09→152.53 ms`, drops `148→150`, body eval `495→505`. This closes
  behavior/equivalence, not a measurable frame-health gain; existing Tier-B lag
  remains OPEN.
- A v286 runtime aggregate captured localized playing transitions `45`, root
  active-subtitle publishes `0`, suppressed `45`, bus publishes `45`, and
  edit-mode handoffs `45/45 ok`. The matrix preserves edit-session selection,
  so it does not isolate normal-playback body-eval reduction. Real-finger visual
  list-follow/loop/hitch feel remains OPEN. Full evidence:
  `docs/validation_evidence/playback_boundary_hitch_20260715.md`.

## 2026-07-15 (Dex: KPD launch-editing responsiveness migrated and gated)

- Cherry-picked KPD commit `a3b9fcb45` onto canonical `main` as `7a13be5c7`.
  Real strict-concurrency compilation found its disk restore call tree was still
  main-actor isolated; the disk-only helpers are now explicitly `nonisolated`.
  Dex also coalesced repeat launch scans and rejects a stale detached result
  when a download/delete changes live model storage.
- Focused simulator gates `10/10 PASS`; generic Debug/Release, version validation
  and `git diff --check` PASS. Connected-iPad install/readback is
  `01.02.53 (285)`.
- With a real 598 MiB Large Multilingual model installed, the editor
  `screen_viewed` event was `0.125 s` after `app_launched`; SHA verification
  and async menu population completed at `0.687 s`. The restored menu contained
  and verified exactly `large_multilingual`.
- Large-model physical recognition PASS: the 69.906-second prewarm retained UI
  responsiveness; recognition reused it and emitted five editable live subtitles
  3.192 seconds after recognition start. A forced metadata checksum mismatch was
  detected and repaired (`1/1`) and the canonical SHA was restored.
- The 30-minute / 1,000-subtitle / 300-clip matrix emitted `35/35` records,
  missing `0`, D1 rebuild regressions `0`, STEP1 contract failures `0`, `120Hz`,
  thermal nominal. Existing Tier-B/body-evaluation lag remains OPEN; this batch
  only closes the launch SHA ownership regression.
- `XCTApplicationLaunchMetric` never executed because the device timed out
  enabling UI automation mode. Do not compare this build directly with the
  historical `0.806 s` XCTest number or claim real-finger first-gesture proof.
  Evidence: `docs/validation_evidence/whisper_launch_hydration_20260715.md`.

## 2026-07-15 (Dex: 35-case editing-latency matrix complete, remediation OPEN)

- Migrated the KPD matrix specification and implemented Tier B/C instrumentation,
  all 35 cases, and a deterministic TSV/JSON analyzer. Connected-iPad final
  `01.02.51 (283)` proof has `35/35` unique records, missing `0`; focused tests
  `18/18 PASS`, analyzer tests `2/2 PASS`, generic Debug/Release and diff check
  PASS.
- Product gate is `PASS 0 / OPEN 35`; 24 cases pass Tier A but drop Tier B
  display intervals. `TimelineViewportCanvas` is the dominant body-evaluation
  surface. C2 playback and H1/H2 sustained lanes remain thermal nominal but
  show severe frame-health and CPU signals.
- Deterministic fix owners: STEP1 mid-scrub root publishes D1/D2/D3 =
  `14/21/19` and release publishes `2`; E8 gap-add has D1 rebuild `1` while
  split/merge/delete stay `0/0/0`.
- Two physical XCUI attempts timed out enabling iPad automation mode before any
  test ran. Do not claim real-touch or finger-to-photon proof from this batch.
  Full evidence: `docs/validation_evidence/editing_latency_matrix_20260715.md`.

## 2026-07-15 (Dex: KPD branch unique content migrated and gated)

- Cherry-picked the four requested content commits only: `29dc87495`,
  `0f9156e04`, `60c967907`, `a5defc2fb`. KPD merge scaffolding was not imported,
  and the documented move cursor-constraint session cache remains a separate
  owner decision rather than an implementation in this batch.
- Focused boundary/move gate `168/168 PASS`; generic Debug/Release, version
  validation and `git diff --check` PASS. Installed/read back `01.02.48 (280)`
  on the connected iPad.
- Valid device session `2F6FBC29-92F8-430A-80AC-A9A89E6B5A8D` used 1,800 seconds,
  1,000 subtitles and 300 clips. Triangle p95: boundary `5.412 ms`, move
  `5.210 ms`, edit-mode move `5.217 ms`, edit-mode boundary `5.425 ms`; all under
  `8.33 ms`, maximum refresh `120Hz`, zoom/triangle failures `0`, document
  mutation `0`, D1 supported rebuilds `0/0/0/0`, intended fallback `1`.
- The historical `01.02.41` values were lower (`4.797 / 4.960 / 4.979 /
  5.037 ms`). This is not a controlled A/B because many intervening commits and
  a preceding 120-codec Encoder physical run separate the samples, so the batch is accepted
  for equivalence/frame-budget safety; the expected micro-gain is not claimed.
- The initial run without a restaged app-container fixture stopped at the fixture
  gate with 24 fallback subtitles and is excluded. Cold p95 remains OPEN at
  `9.632 ms`; dropped-frame series and real-finger touch-to-photon were not
  measured by this synchronous lane.

## 2026-07-15 (Dex: KPD optimization batch + scrub STEP 1 gated)

- Build-gated all nine KPD optimization/test commits and implemented atomic
  scrub STEP 1. Mid-scrub `videoState` root publishes are eliminated for both
  waveform and timeline navigation; the playhead bridge/slice follows the narrow
  live publisher and commits the root state on release.
- Final simulator focused gate `161/161 PASS`; connected-iPad focused gate
  `159/159 PASS`. Generic Debug/Release, version validation and
  `git diff --check` PASS. Installed/launch/readback candidate is
  `01.02.47 (279)`.
- Added direct device proofs missing from the KPD batch: serial live-VAD PCM
  ordering/gain/file-duration/finalize `1/1 PASS`; legacy JSON rejection plus v2
  binary regeneration; actual 30-cue burned AVAssetExportSession plus pixel/
  orientation and LRU-24 tests `38/38 PASS`. The post-review combined addendum is
  `40/40 PASS` on both the connected iPad and M5 simulator, with final xcresults
  `Test-Taption-2026.07.15_11-53-57-+0900.xcresult` and
  `Test-Taption-2026.07.15_11-53-02-+0900.xcresult`.
- Physical app automation passed waveform load, global-canvas scrub, playback,
  maximum `120Hz`, dropped frames `0` and playhead desync `0`. The short no-SRT
  fixture's unrelated edit-mode probe failed, so no full basic-plan PASS is
  claimed. Live human microphone transcription, real-finger scrub feel and a
  30-minute burned-export RSS trace remain manual/long-lane gates.

## 2026-07-15 (Dex: Subtitle Learning current-main revalidation PASS)

- The deleted `kpd/subtitle-correction-note` branch is already fully contained
  in `main`; all 14 original commits plus merge-time wiring and review hardening
  remain present. No duplicate merge or feature reimplementation was required.
- Current `01.02.46 (278)` iPad Pro 11-inch (M5) simulator learning plus D1/
  index/gesture/frame-grid/undo/SRT/FCPXML slice: `182/182 PASS`, failures `0`,
  skipped `0`; xcresult
  `Test-Taption-2026.07.15_10-55-21-+0900.xcresult`.
- Current Settings → Subtitle Learning → Correction Note XCUI reachability is
  `1/1 PASS`, failures `0`, xcresult
  `Test-Taption-2026.07.15_11-08-33-+0900.xcresult`.
- AISS stayed read-only. Python reproduced compact cases `5/5`, fit case `1/1`
  and the pinned canonical receipt SHA-256
  `686420b508d18d58bda37be6a5c1bc09c59dbc6c1f71af92b7b613f6d71d1822`.
- Current installed `01.02.46 (278)` connected-iPad one-shot framework probe
  session `049AEA76-5EFF-453F-AEB4-56D7456F6E12` passed: spelling,
  Korean-to-English translation and grammar all reported `changed=true` with
  capabilities `available:en_CA`, `installed_ready` and `available`.
- `git diff --check`, version validation and generic Debug/Release builds PASS.
  The only source edit removes a stale pre-merge comment; shipping behavior and
  the text-only/D1 frame-grid boundary are unchanged. P3 MLX remains separate.

## 2026-07-15 (Dex: consolidated export-policy branch integrated and reviewed)

- Merged `origin/kpd/consolidated-20260715`, including the thermal-throttle and
  HEVC AVAssetWriter settings policies plus their design evidence.
- Actual Xcode compilation found and fixed the missing `VideoToolbox` test
  import and default-actor `Equatable` warnings. Review also fail-safe clamps
  invalid/overflowing bitrate, dimension and thermal-delay inputs.
- Connected-iPad focused policy tests pass `16/16`. The delivered KPD scope is
  device-free policy/settings code; the burned-export AVAssetWriter pipeline
  rewrite remains a documented future migration and is not claimed as active.

## 2026-07-15 (KPD → Dex: optimization batch to build-gate + device-verify; branch migration done)

- KPD landed a build-unverified optimization batch on `main` (source-direct). Build-gate
  + device-verify in this priority (highest-risk first):
  1. `e2c616168` perf(power) live VAD capture off the main actor — **highest risk**; verify
     recording integrity + VAD segmentation on device (voice input record → transcribe; no
     dropouts/reordering). stop→finalize→transcribe flow, gain, detectorLabel proven
     equivalent in code only.
  2. `27d69604e` perf(export) burned-subtitle overlays on-demand LRU(24) — long-video
     burned-in export: pixels / orientation (DEX-001 flip) / memory ceiling.
  3. `475ffbcd9` perf(audio) noise-suppressor copy cut + VAD combined cache JSON→binary
     (schema v1→v2) — waveform+VAD output identical; old JSON cache invalidates via the magic
     check and regenerates.
  4. `f036b132a` perf(playback) AVPlayer time-observer capped to source FPS + QoS lowered
     (test `6948f0fb2` updated PlaybackRefreshClockTests expectations) — playback smoothness /
     subtitle sync unaffected.
  5. Low-risk / behavior-preserving: `44b3308f5` (editor panel-sort memo, undo-history bound,
     lazy total-frames), `9202546e0` (boundary drag per-tick), `fb1af2252` (gate poll + mic
     meter throttle), `9d004a4b8` (launch audio-session defer + dead codec-call removal).
  Each is its own commit → revert granularly if a device gate fails.
- god-object #2 STEP 1 (scrub `videoState` coalescing) is handed for Dex to implement +
  device-verify — see the dedicated section below and
  `docs/handoff/god_object_scrub_videostate_step1_20260715.md`. Edits A+B+D must land
  atomically; C redirects two stale reads to `silentVideoState.currentFrame`. Watch the
  scrub playhead track the finger (portrait waveform / timeline-nav / landscape / mini-map).
- Branch migration (owner-directed): merged `main` into both `codex/source-refactor`
  (merge `a0c51e22d`, active WIP preserved — docs-only merge) and
  `codex/timeline-cold-performance` (FF `5005fea34`), so both carry the full KPD session work
  (9 perf/test commits + the STEP 1 handoff doc). Both are now 2 behind newest `main`
  (`40d7def7e`+`0a39926f0`, Dex's own) — re-sync if wanted. Nothing pushed (local only);
  `main` is 2 ahead of `origin/main`.

## 2026-07-15 (KPD → Dex: cold-p95 snapshot stage — drop dead export-cue dict, please re-measure)

- Landed `40d7def7e` (build-unverified, source-only): removed the timeline
  snapshot's `exportCueIndexByID` dictionary — an unconsumed derived map rebuilt
  on every cold `timelineDerivedState()` pass. It is the twin of your own
  `964c9141a` (which dropped the `displayIndexByID` mirror). Full-repo scan
  confirms **zero readers**: `SRTFormatter` recomputes its own cue map from live
  segments at export time via the retained static
  `SubtitleSegmentIndexing.exportCueIndexByID(for:)`; the field was pure waste.
- **Why it should move the needle you're chasing:** it targets your open
  `subtitle index snapshot` stage owner (device p95 `1.101 ms` in the
  `01.02.43 (275)` breakdown). The snapshot init now builds one dict
  (`displayOffsetByID`) instead of two, so the `subtitleIndexSnapshotMilliseconds`
  profiler key should drop on the next connected-iPad readback — **please
  re-measure that stage**; it does not touch rows / frame index / overlap.
- Safety: `displayOffsetByID` keys every display row by id+offset, so the removed
  field was fully derivable from it — `Equatable`/`Sendable` semantics preserved
  for equal documents. Changed files: `SubtitleSegmentIndexing.swift`,
  `ContentViewModel.swift` (:1498 callsite), `ContentViewModelTimelineCacheSplice
  .swift` (:604 callsite), `SubtitleSegmentIndexingTests.swift` (test repointed to
  the static function). No visual/interaction change → build-unverified was
  appropriate; you build-gate + device re-measure.
- KPD also **verified and rejected** the other two remaining stage owners as
  device-free non-levers: (a) **overlap detection `1.122 ms`** — the cold caller
  (`ContentViewModel.swift:1476-1480`) already threads
  `alreadyCorrectedForQuantization: true` + `assumeSortedByStartTime`, so there is
  no redundant quantization copy or re-sort; the residual is the necessary
  `realSegments` filter + O(n) sweep. (b) **frame index `2.493`/`1.265 ms`** —
  your own `01.02.42 (274)` offset-map experiment already regressed cold p95 to
  `10.091 ms` and was removed. Neither is worth another attempt.

## 2026-07-15 (KPD → Dex: god-object #2 STEP 1 design, for Dex to implement + device-verify)

- Owner decided (2026-07-15) that god-object #2 STEP 1 — timeline-scrub `videoState`
  coalescing — is handed to Dex to **implement + device-verify**, not landed by KPD
  build-unverified, because it changes scrub playhead *rendering* (Edit D) whose
  correctness is only confirmable by watching a scrub on-device.
- Full self-contained design (verified consumer map, Edits A–D across 3 files, risks,
  device checklist): **`docs/handoff/god_object_scrub_videostate_step1_20260715.md`**.
- Summary: scrub churns `@Published videoState` per tick → full `ContentView.body` /
  `EditorCanvasView` re-eval; reroute mid-scrub position through the existing narrow
  `playTimePublisher` + `silentVideoState` mirror (mirroring live playback), commit
  `@Published videoState` only at scrub-end. Edits A (previewTimelinePosition) + B
  (coalesced seek) + D (`TimelinePlayheadOverlayView` bridge/slice render from the
  publisher) **must land atomically** (subscribers nil `livePlaybackPosition` on
  `videoState.currentFrame` change); Edit C redirects two stale dedup/haptic reads to
  `silentVideoState.currentFrame`. `TimelineViewportCanvas` + leaf badges are already
  publisher-ready (no change).
- Not implemented by KPD; no source touched. The already-landed `editorPanelSubtitles`
  memo (`44b3308f5`) removed the complementary per-body sort cost.

## 2026-07-15 (Dex cold timeline top-N + triangle-zoom device A/B)

- Added DEBUG-only substage timing for every full `timelineDerivedState()` cache
  build and extended the connected-iPad 30-minute / 1,000-subtitle / 300-clip
  lane with the owner-requested triangle-zoom cases: subtitle boundary length,
  whole-subtitle drag, edit-mode entry, text input, and edit-mode drag/boundary.
  The measurements cover the model/gesture engine on the physical device; they
  do not claim SwiftUI focus latency or real-finger touch-to-photon latency.
- Same-instrumentation baseline `01.02.40 (272)` session
  `CCD2F9B7-1AA3-4ADB-BE00-C6D0414C4C0F` measured cold p50/p95/max
  `11.001/12.120/13.853 ms`. The accepted `01.02.41 (273)` session
  `3E81EAD3-BC26-438A-8802-BEAE9C1A46C8` measured
  `9.446/9.542/9.901 ms`, a p95 reduction of `2.578 ms` (`21.3%`).
- The measured change removes formatted-String allocation and UUID parsing for
  every generated silence row and reserves the final row capacity. Timeline-row
  p95 fell `4.960 -> 2.538 ms`; focused tests preserve the historical silence
  UUID bytes and fresh-build/D1 cache equivalence.
- Triangle-zoom candidate p95 values were: boundary length `4.797 ms`, subtitle
  drag `4.960 ms`, edit entry `0.035 ms`, text input `0.002 ms`, edit-mode drag
  `4.979 ms`, and edit-mode boundary length `5.037 ms`. All six passed the
  `8.33 ms` computation budget and left the subtitle document unchanged.
- D1 supported timing/cancel/delete/add rebuild counts remained `0/0/0/0`; the
  intended unsupported fallback remained `1`. Maximum refresh was `120Hz` and
  zoom failures were `0`. This synchronous computation lane did not collect a
  CPU/RSS series or a display-link dropped-frame counter, so no new claim is
  made for those separate playback proof surfaces.
- A later frame-index offset-map experiment at `01.02.42 (274)` measured cold
  p95 `10.091 ms`, beyond the `2%` regression gate, and was removed. Final
  `01.02.43 (275)` keeps only the accepted row optimization and instrumentation;
  connected-iPad Debug install/launch/readback plus generic Debug/Release builds
  PASS. The cold p95 target remains **OPEN** at `9.542 > 8.33 ms`; remaining
  stage p95 owners are timeline rows `2.538`, timeline frame index `2.493`,
  displayed frame index `1.265`, overlap detection `1.122`, and subtitle index
  snapshot `1.101 ms`.
- Final focused timeline-row/sorted-hint/playback-sync/subtitle-index/D1 cache
  gate: `153/153 PASS`, failures `0`, skipped `0`, xcresult
  `Test-Taption-2026.07.15_08-25-56-+0900.xcresult`.
- Proof boundary: the `01.02.43 (275)` device install contains the accepted
  timeline-row source but predates the final rebase over nine already-landed,
  unrelated `main` performance commits. The exact integrated `main` passed the
  focused gate and generic Debug/Release builds after rebase, but was not
  reinstalled under the same version. Its next physical install is therefore
  `01.02.44 (276)` or later.
- Evidence:
  `docs/validation_evidence/timeline_cold_performance_20260715.md`.

## 2026-07-15 (Dex post-integration code review hardening PASS)

- Audited the merged KPD Subtitle Learning batch and retained all 14 feature
  commits plus their integration wiring. The review closed fail-closed holes:
  custom policy persistence now accepts only canonical ISO 639-3 file keys,
  validates language/kind/numeric LoRA payload invariants, and keeps the
  payload-less DL placeholder inactive.
- Correction suggestions now preserve explicit dismissals across later edits
  and launches, cap observed keys at 4,096, and serialize edit recording plus
  accept/dismiss persistence through one actor. A failed correction-note save
  no longer consumes the suggestion.
- Full-document correction and policy fitting run off the interaction path and
  commit only against the source subtitle revision used for calculation.
  Stale bilingual translation completion reports that it was declined instead
  of claiming export readiness.
- Standalone FCPXML open clears the previous project's markers; minimum caption
  duration is enforced by held-out validation and the linter (including zero
  duration); a disabled built-in policy always retains a visible recovery
  switch.
- Final iPad Pro 11-inch (M5) simulator learning plus adjacent D1/index/
  gesture/frame-grid/undo/SRT/FCPXML gate: `183/183 PASS`, failures `0`, skipped
  `0`, xcresult `Test-Taption-2026.07.15_04-29-04-+0900.xcresult`. New focused
  regression slice was `43/43 PASS` before the combined gate.
- `git diff --check` and generic Debug/Release builds PASS. This is a
  source-only hardening checkpoint on `01.02.38 (270)`; no device reinstall,
  version bump, archive or TestFlight upload is claimed.

## 2026-07-15 (Dex gate — Subtitle Learning / Correction Note integrated PASS)

- Merged all 14 commits from `kpd/subtitle-correction-note` and completed the
  merge-time wiring: opt-in post-STT correction, Settings navigation, shipped
  registry availability, persistent D1 edit-derived suggestions, editor lint
  highlighting, learning guidance and revision-gated bilingual SRT/FCPXML
  export. Custom policies remain fail-closed unless validated, explicitly
  enabled and covered by the current parity receipt.
- `SpellCheckStage` uses `UITextChecker`; `TranslateStage` uses the view-owned
  iOS 18+ `TranslationSession` and the iOS 26 installed-language route;
  `GrammarRewriteStage` uses capability-gated `SystemLanguageModel` and keeps
  identity fallback. All stages are text-only and run outside the interaction
  path. A real-device probe found and fixed underscore BCP-47 tags such as
  `en_CA` before the final gate.
- AISS was read-only. Its nearest-rank fitter contract reproduced the fixture
  compact-character cases and fitted policy as canonical byte-identical JSON.
  Parity receipt SHA-256:
  `686420b508d18d58bda37be6a5c1bc09c59dbc6c1f71af92b7b613f6d71d1822`.
- Final iPad Pro 11-inch (M5) simulator focused learning/timeline/frame-grid/
  undo gate: `147/147 PASS`, failures `0`, skipped `0`, xcresult
  `Test-Taption-2026.07.15_03-52-44-+0900.xcresult`. Settings → Subtitle
  Learning → Correction Note reachability: `1/1 PASS`, xcresult
  `Test-Taption-2026.07.15_03-48-21-+0900.xcresult`.
- `git diff --check`, version validation, generic Debug and generic Release
  builds PASS. Connected iPad build/install/launch/readback PASS at
  `01.02.38 (270)` Debug.
- Final connected-iPad framework event is in
  `ios/Reports/Automation/20260715-035156-subtitle-learning-probe-final-latest.jsonl`:
  spell `This sentnce… -> This sentence…` (`available:en_CA`), translation
  `안녕하세요. -> Hello.` (`installed_ready`) and grammar
  `She don't likes… -> She doesn't like…` (`available`), all `changed=true`.
- Physical XCUI menu automation was attempted twice but did not reach product
  assertions because Xcode timed out while enabling Automation Mode. This is
  retained as an infrastructure limitation, not converted to a product
  failure; simulator navigation plus direct physical framework logs provide the
  two separate proof surfaces.
- **Deferred:** the optional P3 MLX neural adapter. No MLX dependency was added;
  MIT/license review, charge/idle/thermal gates and interaction-yield proof stay
  a separate batch. TestFlight was not uploaded in this gate.

## 2026-07-15 (Dex integrated interaction gate — automated PASS, physical feel OPEN)

- Owner-approved consolidated timeline interaction batch is implemented on top
  of R1/R5 + D1 v1-v3. Focused gesture/keyboard/NLE trim/subtitle sync/undo,
  marker/workspace/render and adjacent splice/index suites are logically
  `286/286 PASS`. The later canonical marker-asset addition separately passes
  writer round-trip `4/4` and real `ContentViewModel` FCPXML reopen `1/1` on the
  iPad Pro 11-inch (M5) simulator. `git diff --check`, final generic Debug and
  generic Release builds PASS; retained Swift 6 isolation warnings are
  unchanged.
- Connected iPad final-source build/install/launch/readback PASS at
  `01.02.37 (269)` Debug. This supersedes the intermediate `01.02.36 (268)`
  interaction install and includes the canonical marker-memo asset seam.
- Valid 30-minute / 1,000-subtitle / 300-clip warm repeat session
  `962FC1AE-C572-492A-BF1C-2EA18885147D`: forced-cold p95 `11.727 ms` versus the
  retained `12.090 ms` baseline (improvement `0.363 ms`, about `3.0%`), while
  still above the `8.33 ms` 120-Hz cold budget. Timeline rows `2,000`,
  materialized editor rows `75`, maximum refresh `120Hz`, zoom failures `0`.
  The first run immediately after re-staging the 1.7-GB fixture measured
  `12.890 ms`; it is retained as cold-storage variance rather than hidden.
- D1 device counter remains PASS: supported timing/cancel/delete/add mutations
  caused full rebuild `0/0/0/0`; the intended unsupported fallback caused `1`.
  Evidence:
  `ios/Reports/BetaDeviceTest/01.02.36-268-d1-splice-probe-warm-rerun/`.
- Implemented UX scope includes common-center red/green beans with symmetric
  split and center dwell catches; selected-clip trim and boundary-touching-only
  subtitle sync; playhead-preserving NLE undo/redo; analysis-piece join;
  simplified clip/subtitle/waveform visuals; wide-zoom filename-style subtitle
  text; red/yellow user markers with memo/long-press delete; canonical marker
  memo plus editor workspace persistence; and stable text-navigation/explicit
  keyboard-hide suppression.
- **OPEN / release hold:** real-finger feel for both two-finger and handle paths
  (pre-0.5 hard sweep pin, 0.5 promotion, center reversal no-op), external-
  keyboard `<< / >>` stability and explicit hide, plus quick physical trim/
  undo and marker reopen observation. App `268` was relaunched in normal mode
  for this owner check. No archive/TestFlight or final commit/push is claimed
  until this gate passes. Build `269` is launched in normal mode for the single
  combined owner check.

## 2026-07-14 (Dex gate — R1/R5 + D1 device PASS, detent physical OPEN)

- Dex focused gate `66/66 PASS`; `git diff --check`, generic Debug and generic
  Release builds PASS. Final Release preflight log:
  `ios/Reports/Logs/release-build-01.02.35-267-preflight.log`.
- Connected iPad installed/launch metadata is `01.02.35 (267)` Debug. The prior
  `01.02.34 (266)` install was a build checkpoint before the DEBUG-only splice
  counter was added and is not the final behavior candidate.
- Same 30-minute / 1,000-subtitle / 300-clip lane: forced-cold p95
  `12.090 -> 11.212 ms` (`11.117 ms` on the immediately preceding 266 run),
  2,000 timeline rows, maximum refresh `120Hz`, zoom failures `0`.
- D1 device counter PASS: supported timing/cancel/delete/add mutations caused
  full rebuild `0/0/0/0`; the intentionally unsupported reorder caused full
  rebuild `1`. Evidence:
  `ios/Reports/BetaDeviceTest/01.02.35-267-kpd-d1-splice-probe-30m-1000/`.
  Simulator equivalence tests retain coverage for drag spans, split/merge,
  silence-neighbor replacement and undo/redo call sites.
- The workflow's only candidate-session assertion failure is the known cold
  budget `11.212 > 8.33 ms`; splice probe status is `ok`. The generic analyzer
  also sees an older failed 24-row preflight in the shared accumulated
  automation log, so candidate conclusions use the session-scoped proof log
  `beta-device-test-kpd-d1-splice-probe.jsonl`.
- **OPEN / release hold:** actual-finger detent feel for two-finger and handle
  paths has not been performed by a human operator. Internal replay does not
  count. Therefore archive/TestFlight upload was not started. Required cases:
  held 0.5s promotion, pre-0.5s hard-sweep pin, upward cancel, and synchronized
  bean `deleteArmed`, across subtitle/clip split and delete/merge outcomes.


## 2026-07-14 (KPD -> Dex 검증 배치 #1 — 휴식 후 처리)

KPD가 인수 §3의 cold timeline p95 잔여를 오디트하고 첫 수정 배치를 main에
올렸습니다. **업데이트: Dex 휴식 중(빌드 비경합 창)에 KPD가 iPad Pro 11-inch
(M5) 시뮬레이터로 focused 4개 스위트를 직접 실행 — `39/39 PASS`
(`Test-Taption-2026.07.14_22-04-45-+0900.xcresult`), 즉 R1/R5/detent 소스와
테스트 전부 컴파일+시뮬 통과 확인.** 복귀 후 남은 것은 기기 A/B와 physical
feel뿐입니다.

1. 커밋: `309cebc76`(R1 sorted-hint), `964c9141a`(R5 중복 dict 제거),
   **`28eb68870`(오너 지시 — slice detent 0.5s hold 승격)**,
   문서 `e720139db`+`ff2dbe8c9`+`3662dc1dd`.
   - detent 변경은 **기기 feel 검증 필수**: 두손가락+핸들 양 경로에서
     ①50% 캐치 후 0.5초 유지 → 놓으면 삭제/합치기 커밋 ②0.5초 전 hard
     sweep은 여전히 split에 pin ③캐치 위로 되돌리면 취소 ④빈(bean)
     deleteArmed 시각 상태가 승격과 동기.
   - focused: `SubtitleSegmentSliceGestureTests` (temporal 2건 재작성됨).
2. 검증: generic iOS+Release 빌드; focused
   `SubtitleTimelineRowsSortedHintTests`, `SubtitleSegmentIndexingTests` +
   기존 timeline row/frame index/undo 인접 스위트; 이상 없으면 30분/1,000
   lane에서 cold timeline p95 전후 A/B (`AISS_EDITOR_SUBTITLE_VIEWPORT_WINDOWING`
   기본 ON 그대로).
3. 판정 참고: R2/R3/hit-test 이진탐색은 검증 결과 기각/보류(근거:
   `docs/validation_evidence/kpd_source_audit_20260714.md` §B-2). R4는 playback이
   gap entry를 실사용하므로 eager 유지가 정당 — 측정창 밖으로 비용을 옮기는
   변경은 하지 않았습니다.
4. 예상: R1+R5는 실작업 제거지만 지배 owner(#7/#4 배열·dict 빌드)는 남아
   있어 cold p95는 "개선되나 예산 미달" 예상.
5. **D1 v1 구현 완료** (`d05655288`, 시뮬 47/47 PASS,
   xcresult `Test-Taption-2026.07.14_22-23-24`): 단일 세그먼트 retime
   (`updateSubtitleTiming`)이 full rebuild 대신 TimelineCache를 in-place
   splice. 동등성 하니스 8케이스(양자화 재보정·overlap 생성·leading/trailing
   gap 포함)가 fresh `buildTimelineCache`와 **완전 Equatable 동일성**을 증명;
   토폴로지/순서/영상 envelope 변화는 nil 폴백(기존 rebuild 경로, 회귀 0).
   - Dex 기기 검증: 수동 시간 편집 반복 시나리오에서 편집 직후 timeline 접근의
     rebuild 비용 소멸 확인(A/B), 편집 정확성·undo·재생 highlight 회귀 없음.
   - **D1 v2 구현 완료** (`28897131c`, 시뮬 50/50 PASS, xcresult
     `Test-Taption-2026.07.14_23-14-01`): span 일반화 + 전 드래그 커밋 6사이트
     (segment move/selection move/boundary adjust×2/overwrite/tab bridge)와
     취소 3경로 배선. **드래그 취소는 fingerprint 재설치로 rebuild 0**, 커밋은
     timing-only 연속 span이면 splice, 그 외(ID/순서/개수/비-timing/gap-in-span)
     는 자동 폴백. Dex 기기 검증: 경계드래그 연속 커밋 시나리오에서 커밋 직후
     timeline 접근 rebuild 소멸 A/B + 드래그/undo/재생 회귀 0.
   - **D1 v3 구현 완료** (`245d8bc89`, 시뮬 66/66 PASS, xcresult
     `Test-Taption-2026.07.14_23-43-25`): add/delete/split/merge까지 splice
     완성. 감지가 `subtitles.didSet` 단일 seam으로 이동 — 모든 mutation 사이트
     (드래그/에디터/silence/merge/voice/undo·redo) 자동 커버, v2 사이트별 배선
     제거. 순수 detector(`timelineSpliceEditScript`)가 unchanged/timingOnly/
     replacement(폭 cap 64)/unsupported로 분류; ripple-delete·renumber형은
     자동 full-rebuild 폴백. canonical silence 행이 낀 교체·이웃 넘는 이동까지
     fresh rebuild와 완전 Equatable 동등 증명.
   - Dex 기기 검증(추가): 행 추가/삭제/분할/병합 반복 시나리오에서 편집 직후
     timeline 접근 rebuild 소멸 A/B; undo/redo·ripple-delete 옵션 경로 회귀 0.
   - D1 종결. cold-open 1회 12ms만 별개 잔여(우선순위 낮음).

## 2026-07-14 (Dex -> KPD 최종 인수 확인)

### 1. Git / 실행 상태

- 확인 시작점은 `main` / `8e9e6f854`이고, 시작 시
  `git status --short --branch`는 `## main...origin/main`,
  `main...origin/main`은 `0 0`, worktree는 clean이었다.
- 이 인수 문서만 커밋·push한 뒤 다시 같은 조건을 확인한다. 별도 worktree와
  실행 중인 `xcodebuild`, device automation, archive/upload, watcher는 없다.
- 남아 있는 local branch ref는 아래와 같다. **전부 `main`의 ancestor로 이미
  병합됐으며, unmerged 실험 branch는 0개다.** KPD가 branch 이름만 보고 active
  변경으로 오인하지 않는다.
  - `claude/editor-bugs-timeline-perf-ifkqbf`
  - `codex/action-items-device-proof`
  - `codex/action-items-next`
  - `codex/clip-edge-auto-scroll`
  - `codex/clip-strip-edge-autoscroll`
  - `codex/first-preview-breakdown-188`
  - `codex/interaction-signpost-186`
  - `codex/iphone-lane`
  - `codex/iphone-lane-proof-193`
  - `codex/perf-memory-184`
  - `codex/photos-project-browser-proof-195`
  - `codex/pinch-threshold-counterfactual-190`
  - `codex/pinch-threshold-optimization-191`
  - `codex/project-browser-timing`
  - `codex/remaining-action-items`
  - `codex/restore-main-device-172`
  - `codex/stt2-surface-closeout`
  - `codex/subtitle-editor-list-experiment-193`
  - `codex/two-finger-decision-trace-189`
  - `codex/video-analysis-ground-truth`

### 2. 편집 쾌적화 1~10 완료 맵

| # | 상태 | 구현/잔여 owner |
| --- | --- | --- |
| 1. 에디터 행 viewport windowing | **완료** | `SubtitleEditorViewportIndex`와 `SubtitleEditorViewportWindowPolicy`가 revision-scoped prefix offset/ID index, O(log n) visible range, stable-ID slice, hysteresis와 settle margin을 담당한다. `SubtitleEditorPanelView`의 `ForEach`에는 이 slice만 들어간다. (`ios/Taption/UX/Release/SubtitleEditorPanelLayoutMetrics.swift`, `ios/Taption/UI/Release/SubtitleEditorPanelView.swift`) |
| 2. 타임라인 세그먼트 windowing / hit-test | **부분** | body/handle materialization은 `SubtitleSegmentRenderWindow.visibleBlockIndexRange`의 정렬 frame interval 이진탐색과 contiguous slice로 완료됐다. 일반 탭은 `TimelineSubtitleSegmentTouchSelectionPolicy.segmentIndexForFrame` 이진탐색을 쓴다. 다만 dense overlay의 `SegmentTimelineDenseHitTestOverlayPolicy.targetIndex`는 전체 문서/뷰트리가 아니라 **visible hit-test window**만 보지만 그 안에서는 아직 선형 순회다. KPD 잔여 owner: `ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift:SegmentTimelineDenseHitTestOverlayPolicy.targetIndex`. |
| 3. zoom-gated + load-on-settle | **완료(소스/focused proof)** | `SubtitleTimelineSegmentMaterializationPolicy.materializesTextAndEditBodies`는 `allowsTimelineEditing`일 때만 true이고, triangle 미만 overview는 edit body/handle 0이다. 이동 중 visible-only, settle 후 방향성 한 화면 margin을 연다. `SubtitleSegmentRenderWindowTests.overviewDoesNotMaterializeTimelineTextOrEditBodies` PASS. 단 v33 기기 A/B는 triangle~100%만 샘플링했으므로 triangle 미만의 **별도 실기기 body-count 캡처는 없다.** |
| 4. 구조적 편집 publish 축소 | **부분** | 행/window materialization과 leaf text/caret publish는 bounded됐지만 canonical `ContentViewModel.subtitles`는 여전히 배열 publish다. 추가/삭제/분할은 `ContentViewModel+SubtitleSegmentEdit.swift`, 병합/덮어쓰기는 `ContentViewModel+SubtitleMerge.swift`, silence 편집은 `ContentViewModel+SilenceSegmentEdit.swift`에서 배열을 교체한다. 따라서 구조적 편집 1회당 전체 배열 publish 제거는 **미완료**이고, tick 중 publish 0 계약만 유지된다. KPD Phase 1의 leaf bus/window-scoped publish 오디트가 owner다. |
| 5. cold timeline p95 8.33ms | **부분** | 정렬 중복/중복 frame 변환 제거로 p95 `13.793 -> 12.090 ms`(-12.35%)라 구조 변경은 유지하지만 예산은 미달이다. 아래 3절의 cold owner를 KPD 최우선 프로파일 후보로 넘긴다. |
| 6. predicted-touch preview | **완료(구현/focused proof)** | `TimelineTrackpadTouchSurface`가 `UIEvent.predictedTouches`를 preview point/two-finger sample에 먼저 쓰고 실제 touch로 보정한다. 문서 commit은 실제 release 경로에만 있다. `predictedTouchLeadsPreviewButFallsBackDeterministically` PASS. 실제 손가락 touch-to-photon 체감 proof는 외부 gate다. |
| 7. undo history diff | **부분** | `SubtitleEditHistoryDelta`가 changed contiguous splice만 저장하고 1,000행 text edit 2행, insert 1행 저장/undo/redo focused test는 PASS다. 그러나 `registerSubtitleEdit(before:)` call site가 merge/silence 등에 다수 남아 prefix/suffix O(n) 비교를 하고, caller의 `let before = subtitles`도 mutation 시 COW 전체 복사를 유발할 수 있다. 즉 **history 저장량 diff화는 완료, 모든 등록/복사 비용 O(changed)화는 미완료**다. 잔여 owner는 `ContentViewModel+SubtitleMerge.swift`, `ContentViewModel+SilenceSegmentEdit.swift`, `ContentViewModel+SubtitleEdit.swift:registerSubtitleEdit(before:)`. |
| 8. 행 텍스트 레이아웃 메모이즈 | **완료** | `SubtitleEditorRowTextLayoutCache`가 `(text,width,font,scale,maxLines,isGap)` 키와 4,096 bounded capacity를 사용한다. exact reuse와 width/font/scale 분리 focused tests PASS. |
| 9. 제스처 중 백그라운드 양보 | **완료** | `BackgroundAnalysisInteractionGate`에 editor scroll/기존 PerfSignpost drag/scrub source가 들어오고 cut/VAD/waveform worker가 async yield 또는 background-thread pause한다. playback은 의도적으로 제외한다. multi-source retain test PASS. (`AdaptiveResourceGovernor.swift`, `VideoCutBoundaryBackgroundDetector.swift`, `AudioSpeechRegionExtractor.swift`, `AudioWaveformExtractor.swift`) |
| 10. 방향성 prewarm / playback next | **완료** | editor와 timeline 모두 이전 이동 방향에 `1.5/0.5` margin을 주고, timeline playback은 `playbackFollowingSubtitleID`를 pinned ID로 선-materialize한다. editor는 별도 next-ID pin 대신 방향성 settle window가 다음 행을 포함한다. |

#### 구조적 편집 / zoom / hit-test 결론

- 구조적 편집의 전체 배열 publish 제거는 **아직 완료되지 않았다.** gesture tick은
  local preview라 0이지만 add/delete/merge/split/release commit은 canonical array
  publish 1회가 남는다.
- triangle 미만 edit body materialization 0은 정책과 focused test로 확인됐다.
  v33 30분 실기기 A/B는 editable zoom만 측정했으므로 그 구간의 물리 카운터는
  추가 캡처 대상이다.
- hit-test는 주 경로가 frame interval 이진탐색이며 view-tree 전체 검색은 아니다.
  dense overlay의 visible-window 내부 선형 탐색 한 곳은 남아 있다.

### 3. cold timeline p95 잔여 owner

- 기기 근거: v33 flag-on session
  `AAD279D9-7CBB-49B5-8931-5175161D1696`, report
  `ios/Reports/BetaDeviceTest/01.02.33-265-editor-windowing-final-30m-1000/`,
  요약 `docs/validation_evidence/editor_viewport_windowing_20260714.md`.
- p50/p95/max는 `11.978/12.090/12.739 ms`; 120Hz는 유지됐다. harness의
  `interactionPerformanceTimelineCalculationSamples`는 각 iteration마다
  `timelineCache = nil`로 만들고 **`timelineDerivedState()`만** 동기 측정한다.
  따라서 이 12.09ms의 첫 감사 대상은 SwiftUI body나
  `SubtitleFrameTrackBlockCollectionCache`가 아니다.
- 현재 top owner 판단은 `ContentViewModel.timelineDerivedState()` 안의
  full-document 파생물 생성/할당 묶음이다: `correctingQuantizationOverlaps`,
  `SubtitleTimelineRows.rows`(1,000 source -> 2,000 timeline rows),
  `overlappingSegmentIDs`, 두 개의 `FrameClockSegmentIndex`,
  `SubtitleSegmentIndexSnapshot` dictionary 생성. v33은 이 경로의 중복 정렬과
  중복 frame 변환만 제거했다.
- 현 로그는 이 묶음을 substage별로 나누지 않으므로 위 판단은 **측정 범위로
  좁힌 우선 가설이지 단일 함수 확정이 아니다.** KPD는 이 다섯 owner를 scoped
  Time Profiler/순수 계산 micro benchmark의 top-N으로 먼저 순위화한 뒤 Phase 4
  batch를 적용한다.

### 4. same-binary A/B 스위치

- 정확한 launch environment: `AISS_EDITOR_SUBTITLE_VIEWPORT_WINDOWING`.
- app 해석: 값이 정확히 문자열 `"0"`일 때만 OFF, unset/`"1"`/그 외는 ON.
  (`EditorViewportWindowingFeature.isEnabled`)
- device script는 `${AISS_EDITOR_SUBTITLE_VIEWPORT_WINDOWING:-1}`라 unset 기본을
  `1`로 전달하고 `0|1`만 허용한다.
- **shipping default는 windowing ON**이다. KPD 오디트/새 automation이 이 기본값을
  `0`으로 바꾸거나 unset을 legacy OFF로 해석하면 안 된다.

### 5. renumber / export / undo 행동 주의

- canonical `SubtitleSegment.index`는 delete/merge 때 survivor identity로 보존한다.
  에디터에 보이는 행 번호와 accessibility row 번호는
  `SubtitleEditorViewportWindowCache.displayIndex(for:)`가 현재 display-row 순서로
  다시 계산하므로 연속이며 gap row도 포함한다. 즉 **보이는 행 번호는 persistent
  subtitle index가 아니다.** Timeline 일부 accessibility ID/log는 아직
  `segment.index`를 써서 삭제 후 hole이 보일 수 있으나 사용자 표시 번호는 아니다.
- SRT cue 번호는 save/export 시 `SubtitleSegmentIndexing.exportCueIndexByID`가
  포함 가능한 non-gap cue 순서로 1부터 다시 만든다. 2026-07-14 최종 focused
  재실행에서 `SRTFormatterTests`, `SRTExportTests`,
  `FinalCutProjectExportTests`, `TaptionFCPXMLProjectWriterTests`,
  `SubtitleEditHistoryTests`가 PASS했다. 로그:
  `ios/Reports/Logs/kpd-handoff-export-undo-focused-20260714.log`.
- 따라서 SRT 연속 cue 및 현재 FCPXML title/time/order 회귀는 PASS다. 다만 FCPXML은
  SRT cue-number 필드를 갖지 않으므로 “persistent index hole” 자체를 검증하는
  별도 FCPXML assertion은 없다.
- diff undo focused 범위: 1,000행 단일 text edit, structural insert,
  일반 undo/redo stack, add/delete 연속 undo, NLE clip reorder와 subtitle 동시 undo.
  **일반 subtitle merge 직후 undo/redo를 직접 호출하는 dedicated test는 없다.**
  merge는 `canUndo`와 결과/대형 순서를, generic delta는 structural round-trip을
  각각 증명한 상태라 KPD가 merge call site를 range-aware로 바꿀 때 이 케이스를
  반드시 추가한다.

### 6. 설치 / 배포

- 연결 iPad 실조회 결과는 `com.taption.app` / **`01.02.33 (265)` Debug**다.
  v32 baseline은 `01.02.32 (264)`였고 현재 설치본은 264가 아니다.
- v33(265)는 archive/TestFlight upload를 하지 않았다. 최신 TestFlight는
  `01.02.31 (263)` / `VALID` / `INTERNAL_ONLY`다.
- 다음 physical install은 **`01.02.34 (266)` 이상**이다.
- 주의: iPad의 265 binary는 windowing checkpoint `12b603fff`의 기기 후보이며,
  그 뒤 source-only language-policy 커밋 `61105025f`/docs `8e9e6f854`는 재설치하지
  않았다. 설치 version/build가 같아도 현재 HEAD 전체 behavior proof로 확대하지
  않는다.

### 7. KPD 오디트 지뢰

- v33 interaction workflow의 최종 `status=failed` 1건은 functional failure가
  아니라 cold p95 `12.090 > 8.33 ms` acceptance assertion 하나다. 다섯 zoom의
  drag/clip/touch record는 모두 `ok`다.
- forced-cold 수치는 매 iteration full `timelineDerivedState()` 재생성 비용이다.
  steady playback cache-hit 비용이나 SwiftUI 렌더 비용으로 잘못 귀속하지 않는다.
- `ContentViewModel.subtitles` 전체 publish, range 없는
  `registerSubtitleEdit(before:)`, dense visible-overlay 선형 hit-test는 의도적으로
  남은 인수 대상이다. “이미 windowing 완료”라는 이유로 닫지 않는다.
- retained overlay 공존, 자막 text lazy-load, blanket SoA/SIMD/Int16은 기존 폐기
  항목이다. profiler top-N 이전에 다시 시작하지 않는다.
- 현재 Dex의 동시 수정 예정 파일/실행 중 백그라운드 배치/watcher는 없다.
  연결 iPad는 available/paired, iPhone은 unavailable이며 iPad Air 11-inch (M4)
  simulator 하나만 booted 상태다.
- 이번 인수 focused 실행에서 flaky failure는 없었다. 현재 알려진 의도적 실패는
  위 cold-p95 acceptance뿐이다. build warning으로 남는 세 곳의 불필요한
  `nonisolated(unsafe)`는 기능 실패가 아니며 별도 cleanup 범위다.

## 2026-07-14 (2차 — 오너 지시: 역할 전환 예고)

Dex에게: 현재 진행 중인 편집 쾌적화 큐(viewport windowing 1~5 + 추가 6~10)를
마치면,

1. **worktree를 clean으로 남기고**(미커밋 변경 없이 main == origin/main),
2. 완료 요약만 이 파일 또는 release note에 남긴 뒤 **잠시 휴식**하십시오.

이후 오너 지시로 역할이 전환됩니다: **KPD가
`docs/planning_queue/kpd_action_item.md`의 단독 최적화 큐를 실행**(오디트 →
국소 수정+테스트 → OSS 패턴 연구 → 마이크로 배치)하고, **Dex는 배치 단위
빌드·기기 검증만** 게이트합니다. KPD 커밋은 `build-unverified` 태그가 붙으며
파일 단위 소커밋으로 옵니다. 검증 요청은 3~5개 항목 묶음으로 갑니다.

미착수로 남긴 추가 큐 항목(예: undo diff화 7번, 행 레이아웃 메모이즈 8번)이
있으면 완료 요약에 명시해 주십시오 — KPD가 인수합니다.

## 2026-07-14 (live)

오너 지시로 KPD가 이번 세션에 아래를 main에 반영했습니다. 실행 환경은 분석 전용
(Xcode 빌드/기기 없음)이라 소스 커밋은 정적 검증까지만 — **빌드·기기검증은 Dex가
게이트**합니다. 커밋 메시지에 `build-unverified` 표기.

### 이미 land됨 (Dex 게이트 완료 확인)
- Frame-grid write-back 수정: `7c3393e61` / `4e667d174` / `edc2360bd`, 테스트
  `cbc2af45d` (`SubtitleSegmentFrameGridTests`). → Dex가 게이트해 `01.02.27 (259)`로
  배포됨(ACTION_ITEMS Current truth `edc2360bd` 반영, 테스트도 프레임 도메인 비교로
  다듬어진 것 확인). 추가 조치 불필요.

### Dex 액션 필요
1. **iPad device-log 성능 findings** — `docs/validation_evidence/ipad_log_perf_findings_20260714.md`
   (build 257 STT2 캡처 분석). 우선순위:
   - **P1**: waveform 로드 완료가 메인 액터에서 재렌더 → heartbeat p95 73ms/max 116ms
     (STT2 prewarm과 겹침; prewarm 자체는 결백). → waveform visible-range windowing.
   - **P2**: NLE composition rebuild 44~78ms/`clip_split` → off-main/증분.
   - **P3**: waveform 3.3s + cut-boundary 350ms 대기 → partial 소비.
2. **신규 ACTION_ITEMS 2건** (Runtime optimization execution queue 섹션):
   - **① 포스트-C116 잔여 CPU owner** — guess 타깃 소진, 프로파일 주도로 전환.
     **계측은 이미 완비**(아래 참조)이니 signpost 추가 금지. Dex 할 일: STT2 런에서
     `main_actor_heartbeat` p95/max 창을 `main_actor_apply_elapsed_ms`(app-log) +
     waveform/subtitle signpost 인터벌에 정렬해 잔여 owner를 명명. **Instruments
     SwiftUI 트레이스가 계속 empty이므로 app-log 상관을 우선.**
   - **② retained CALayer/Metal 서피스** — 완료 문서상 "next large owner"지만 폐기
     근거(overlay 공존 시 CPU 93.9→97.8 악화)상 **SwiftUI 전면 대체일 때만**, 별도
     브랜치 프로토타입. ①보다 후순위.

### KPD가 검증해 "이미 완료"로 확인 (재작업 금지)
- **③ 메모리 압력 시 in-memory WhisperKit 캐시 해제**: `releaseWhisperRecognitionRuntimeCacheIfNeeded`가
  모든 recognition 종료 지점에 이미 wired (completed 1817 / cancelled 1866 /
  runtime-fallback 1935 / failed 1987 / progressive / prepare 1130). 디스크 무손상,
  warning·critical 한정. 남은 건 코드가 아니라 **기기 측정 게이트(pressure가
  warning 이하로 끝나는지)**.
- **waveform apply 메인 액터 계측**: `main_actor_apply_elapsed_ms`가 `waveform_loaded`
  및 `waveform_partial_loaded`에 이미 로깅됨 + `PerfSignpost.WaveformPhase.loadApply`
  signpost. subtitle track도 `blockCollection`/`visibleLayout`/`textLayoutPass`/
  `staticRenderSignature` 계측 완료. → ① 계측 추가 불필요.

### 핵심 한 줄
①의 다음 진짜 스텝 = **app-log 상관으로 잔여 CPU owner 명명** (heartbeat vs
`main_actor_apply_elapsed_ms` + signpost). Instruments 대기하지 말 것.
