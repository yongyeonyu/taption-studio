# ACTION_ITEMS.md

## Operating Rules

- This file is the single source of truth for remaining Taption work.
- Keep only work that still needs product implementation, behavior proof, release
  action, or owner/account decision here.
- Completed source slices and proof summaries move to
  `docs/planning_queue/complete_action_item.md`.
- Rejected experiments and false proof methods move to
  `docs/planning_queue/waste_action_item.md`.
- `docs/nle_engine/*`, `docs/speech_stt/*`, release notes, validation evidence,
  and handoff files are reference/proof ledgers only. If a future task still
  needs action, copy the action here and keep the other document non-live.
- UI / UX changes are allowed only when the owner explicitly requested them.
- Broad simulator/full regression runs are owner-requested only. Default
  validation is focused test/build/log proof for the touched owner path.
- Connected iPad proof is preferred when the owner reports an iPad-only runtime,
  touch, playback, keyboard, or STT symptom.

### Ownership & sync protocol (2026-07-09)

- **Editing/curation of this file** (add / edit / delete / archive action items)
  is done by the owner's dedicated ACTION_ITEMS session. That session is the
  only writer that commits and pushes this file (plus its archive files
  `complete_action_item.md` / `waste_action_item.md`). It does not write code.
- **The KPD main development chat** is a separate session that implements from
  this file. Its sync rule (pull model): at the start of each work cycle,
  `git pull` and read the `## Change History` tail at the bottom of this file to
  pick up new/changed items, then continue development. It does not need to poll
  any other file or wait for a message.
- Completed items are archived, not deleted (see Operating Rules above). Every
  owner-directed change is appended to `## Change History` so the KPD dev chat
  has one place to diff what moved.

## Current Context

- canonical branch: `main`
- project: `ios/taption.xcodeproj`
- scheme: `Taption`
- bundle id: `com.taption.app`
- current source version: `01.00.72 (129)`
- latest TestFlight delivery proof: build `128`, `VALID` / `INTERNAL_ONLY`,
  delivery UUID `86bbc99c-7a85-4630-8220-7cde3ddc5aab`
- latest release note: `docs/release_notes/RELEASE_v01.00.72.md`
- release/behavior boundary: archive/export/upload and TestFlight `VALID` prove
  delivery only. Runtime UX closure still requires the item-specific iPad/log
  proof listed below.
- connected iPad used for current proof lanes:
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- current product direction: paid-upfront first public release, no ads in the
  public paid product, on-device Recognition included as a paid value pillar.

## Live Development Queue

> **크PD 메인 개발 채팅에게:** 이번 사이클 시작 시 먼저
> `docs/planning_queue/MAIN_CHAT_SYNC.md`를 읽으세요. 현재 제품 목표(FCPXML
> 저장/출력), 최우선 순서 1~4, 클립 트림+자막 확정사항이 거기 정리돼 있습니다.

- remaining development item count: `16`
- current active order: `1 / 16`
- current active item: `nle-project-compatibility-and-multiclip-editing`
- reprioritized 2026-07-09 (owner): current product goal is FCPXML save/export
  with the app scoped to clip trim + cut editing + subtitles, so the
  FCPXML/editing track is promoted to the top. The performance-spine device
  proof (`nle-render-engine-restructure-retained-surfaces`) remains a parallel
  open lane owned by Dex/device; it is not blocked by and does not block the
  FCPXML work.
- Items removed from this development count because source is done or the work
  is now proof/account-only:
  - `photos-album-project-reopen-video-restore-regression` is closed by owner
    device confirmation and archived.
  - `manual-vad-menu-and-explicit-speech-region-detection` is source-complete;
    remaining connected-iPad visual proof is listed in Validation-Only Queue.
  - `commercial-nle-editing-ux-adoption` candidates 1-7 and marker persistence
    are source-complete; remaining physical UX proof is folded into the NLE
    multiclip/staged-trim validation rows.
  - `app-store-closeout` is release/account work, not product development.

### Development Order

FCPXML / editing track (current product goal) — top priority:

1. `nle-project-compatibility-and-multiclip-editing` (FCPXML Phase 1/2
   export/import foundation the next two build on)
2. `native-project-format-migrate-to-fcpxml` (FCPXML as the native project
   format; cuts in spine, edit status in environment file)
3. `clip-trim-editing-and-subtitle-clip-relative-sync` (clip length
   adjustment/trim + subtitle re-sync as per-clip relative coordinate)
4. `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment` (cut
   boundary detection/snap that feeds cut editing)
5. `commercial-editor-verified-architecture-adoption` (deep-research-verified
   structures: edit-mode anti-jank recipe, +10 max-recall cut detection,
   commercial trim mechanics — architecture spec feeding items 4/6/7 and the
   clip-trim item)

Performance / touch / project-open (parallel Dex/device lane):

6. `nle-render-engine-restructure-retained-surfaces`
7. `touch-latency-procreate-class-input-pipeline`
8. `project-open-time-to-interactive-and-browser-tap-feedback`

Keyboard / focus:

9. `ipad-keyboard-spurious-popup-stuck-dismissal`
10. `restore-external-keyboard-input-regression`
11. `hardware-keyboard-inline-subtitle-edit-mode`

Recognition / product expansion:

12. `recognition-model-lifecycle-hardening`
13. `txt-script-import-to-provisional-timed-subtitles`
14. `ipad-portrait-refinement-and-iphone-support`
15. `high-tier-stt1-stt2-vad-ensemble`
16. `rnnoise-audio-noise-reduction`

Bug batch (run as a batch, not in the single-item order):

- `editor-mode-bug-batch-20260708`

Backlog (gated, not in the single-item order):

- `storage-cleanup-backlog` (promoted from handoff KPD-070, 2026-07-10): DEX-092
  measured remainder = (a) unused-Whisper-model cleanup **UI** in settings
  (usage display + delete-unused; deletion path already removes HF staging —
  only the UI entry point is missing; **owner UI approval required**), (b)
  Apple E5RT CoreML compile cache (~135MB) lifecycle **investigation only** (OS
  managed — no blind deletion). tmp-transcode sweep and log-size caps are
  already DONE (KPD-074/076/077).

## Execution Grouping

### Group A — Performance Spine / Touch / Project Open

- `nle-render-engine-restructure-retained-surfaces`
- `touch-latency-procreate-class-input-pipeline`
- `project-open-time-to-interactive-and-browser-tap-feedback`
- 성능 개선 항목 실행 상태(2026-07-08, KPD): **device-free/source 실행분 3개 항목 모두 ✅ 완료**
  (A1 cache-signature hoist 랜딩 + 하드닝 + freeze 게이트 재-baseline; touch input fast-path/
  mailbox source; project-open instrumentation/progressive slices; 시뮬레이터 perceived-delay
  게이트 green). **공통 잔여 = connected-iPad device proof 100%** (CPU p95 flag-off/on, physical
  UITouch, project_open_trace_id 실기기 체인) — 시뮬레이터 무효, 실기기 필수. iPad live 접근이
  error 1011로 차단돼 KPD가 실행 불가, Dex/오너 device 레인 소유. 어떤 항목도 device proof 없이
  '완전 완료' 미표기(거짓 완료 방지). 상세: handoff `20260708T-kpd-perf-item-a1-device-free-closeout.md`.
- Current focus: stop reactive SwiftUI hot-path re-evaluation, prove the
  retained spine/input mailbox on device, then use that proof to close touch
  latency and project-open perceived speed.
- KPD note: KPD may work only in isolated worktrees, behind dark flags, with
  exact `KPD_LANE_CLAIM` file lists. KPD retained-tile CALayer experiment is
  falsified and preserved only as negative evidence on its lane branch; do not
  merge or repeat it.

### Group B — Keyboard / Focus

- `ipad-keyboard-spurious-popup-stuck-dismissal`
- `restore-external-keyboard-input-regression`
- `hardware-keyboard-inline-subtitle-edit-mode`
- Current focus: use current-session logs and real external-keyboard proof to
  separate stuck software keyboard, restored shortcut/text routes, and the new
  no-software-lift hardware keyboard edit mode.

### Group C — VAD / Cut Boundaries / Recognition

- `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`
- `recognition-model-lifecycle-hardening`
- Current focus: finish editable cut-boundary ruler/snap/STT behavior on top of
  the landed follower detector wiring, and fix Medium/Recognition lifecycle
  proof before release.

### Group E — NLE Multiclip / Product Expansion

- `txt-script-import-to-provisional-timed-subtitles`
- `nle-project-compatibility-and-multiclip-editing`
- `native-project-format-migrate-to-fcpxml` (owner-requested 2026-07-09;
  FCPXML becomes the native project format with cuts in the spine, edit status
  in a separate environment file, no `.aissproj` back-compat)
- `clip-trim-editing-and-subtitle-clip-relative-sync` (owner-requested
  2026-07-09; add clip length adjustment/trim + subtitle re-sync as per-clip
  relative coordinate = FCPXML anchored-clip model, source-frame anchored)
- `ipad-portrait-refinement-and-iphone-support`
- `high-tier-stt1-stt2-vad-ensemble`
- `rnnoise-audio-noise-reduction`
- Current focus: device-proof the multiclip/staged trim routes, attempt native
  compatibility only with real schema/sample evidence, expand iPhone support
  with low-end proof, and keep high-tier audio/STT hidden until internal proof
  passes.

## Agent Distribution

- Dex is final integration owner for all live items.
- 보조1/보조2/보조3 may work in parallel on bounded, non-overlapping branches.
- 크PD may execute owner-approved performance-overhaul lanes in isolated
  worktrees, but main merge/default-on/cutover remains Dex-owned.
- Jammini/Antigravity is out of scope while tokens are unavailable.
- Agent output is advisory until Dex classifies it as adopted,
  adopted-with-modifications, deferred, or rejected.
- Group completion requires Dex final review, focused tests, generic iOS build,
  connected-iPad proof when device-gated, main commit/push, and iPad install
  before the item moves to `complete_action_item.md`.

## Development Items

### `nle-render-engine-restructure-retained-surfaces`

- Goal: restructure timeline rendering around `TimelineSnapshot`, a single
  `TimelineRenderClock`, `FrameInput`, and retained/hot-path-owned visual
  updates instead of per-tick SwiftUI body fan-out.
- Latest decision: KPD retained-tile slices for waveform/ruler/subtitle static
  chrome are abandoned after device evidence showed CPU p95 worse
  (`93.9 -> 97.8`) and structural CJK/large-segment parity failures. The real
  CPU target is reactive body re-evaluation and signature/fan-out cost, not
  retaining already-cached rasterization.
- **자막 렌더링 지연 근본 해결 — 3 slice (2026-07-08 진단 → 오너 승인 추가).**
  진단: `SubtitleFrameTrackView.body`(~2000줄)가 재생 틱/스크롤/제스처마다 통째로 재평가됨.
  `context`가 값-struct라 부모(`EditorCanvasView`)가 `ContentViewModel` `@Published`(playhead
  frame / activeSubtitleID / videoState) 변경마다 새 context를 내려 body 전체를 재평가. 캐시(A1
  hoist)는 무거운 재계산은 막지만 **재평가 빈도·뷰 리빌드는 못 막음**. 근거: perf 리서치 A1–A7
  "reactive body 재평가 감소" 클러스터(`docs/nle_engine/PERF_TECHNIQUE_RESEARCH_20260708.md`).
  - **S1 (A2, @Observable 세분화 관찰):** `context`를 값-struct 대신 `@Observable`(iOS17) 기반
    세분화 관찰로 전환해, playhead 틱이 자막 `body`를 재평가시키지 않게 격리. 재생 시각/활성 자막만
    바뀔 때 자막 트랙 전체 body가 안 도는 것이 목표.
  - **S2 (A1 다음 단계, body 밖 hoist):** `displaySubtitles`(`SubtitleSegmentSplitPreview.rows`)
    /preview frame-range 계산을 `body` 밖 모델로 hoist → 매 재평가 배열 할당·전처리 제거(캐시 히트
    시에도 지금은 무조건 도는 비용).
  - **S3 (A3/A6, leaf 서브뷰 분리):** playhead/재생 시각만 바뀌는 부분(플레이헤드 라인·활성 하이라이트)을
    leaf 서브뷰로 추출 + `onReceive` leaf 격리해 Combine fan-out 차단 → 재생 중 상위 body 재평가 억제.
  - Acceptance: connected-iPad 재생/스크럽에서 `nle_reactive_body_eval` 카운트 flag-on ≤ flag-off,
    CPU p95 개선, 시각 parity drift 없음(`analyze_reactive_body_reeval_cost.py` paired proof).
  - Ownership: **Dex 렌더-코어 + device proof**(hot-path 변경). KPD는 device-free 선행분 가능
    (순수 모델 hoist 헬퍼/서명, S2 추출용 pure seam + 테스트) — Dex coordination window에서 배선.
  - Owner files(추가): `ios/Taption/UI/Release/TimelineContexts.swift`,
    `ios/Taption/UI/Release/EditorCanvasView.swift`, `ios/Taption/UI/Release/ContentViewModel.swift`.
  - **편집모드 렉·키보드 지연 리서치 확정 (2026-07-08 deep-research, 101에이전트·25클레임 중 20확인/5기각).**
    위 3 slice 방향 검증됨 + 실행 세부 2건 + 설계 금지선. 이미 랜딩된 편집모드 dense reducer 확장 +
    reset-log 폭주 수정이 최대 레버였음을 재확인.
    - (1) **근본 원인 동일**: 편집모드 진입 렉과 키보드(`becomeFirstResponder`) 지연은 **둘 다** 메인스레드가
      300+ 세그먼트 body 재평가로 점유돼 first-responder/키보드 이벤트가 그 뒤에서 대기하는 것 → S1~S3로
      body 재평가를 줄이면 키보드 지연도 함께 완화(Apple: hang은 "거의 항상" 메인스레드, 단위작업 <100ms 예산).
    - (2) **선택/편집 컬렉션 의존성 함정 = S1의 정확한 타깃 (Apple WWDC25 306, Instruments 검증)**:
      세그먼트 뷰가 공유 `selectedIDs` Set 멤버십/`firstIndex`로 상태를 읽으면 `@Observable`이 전 세그먼트에
      "컬렉션 전체" 의존성을 만들어 **선택 1건 변경이 300+ body 전체를 무효화**. 해법 = 아이템별 tightly-coupled
      per-item `@Observable`(`isSelected`/`isEditing`)로 변경된 세그먼트 body만 재실행. Ownership: Dex 배선 +
      device proof; KPD device-free 선행 = per-item view-model seam + 테스트.
    - (3) **키보드 프리워밍 (독립 완화책, medium 신뢰)**: 기동/한가한 시점에 throwaway `UITextField`
      `becomeFirstResponder`→`resignFirstResponder`로 첫 키보드 사전 캐시(첫 becomeFirstResponder 비용을
      편집진입 밖으로 이동). 단 scene 기반 key window 필요(구 `windows.lastObject` deprecated), iOS17
      out-of-process 키보드(iPhone) 이득 미입증, iPad in-process 잔존 가능(미확인). Ownership: 키보드 owner
      파일(`EditorCanvasView+Keyboard.swift`) Dex + device 첫-키보드 지연 측정.
    - **경계 (기각된 것 — 설계 근거로 쓰지 말 것)**: per-view '노드 수'는 1차 비용 동인 **아님**(0-3 기각;
      진짜는 업데이트 **양** + body 비용) → dense reducer는 '재평가 수' 축소라 유효하나 순수 노드수 감소에
      과투자 금지; fit-zoom 전세그 가시 시나리오에선 lazy 컨테이너 무효(0-3, 오프스크린 없음);
      `drawingGroup()`/`Canvas` 래스터화는 렌더만 개선하고 CA-backed 뷰(UITextField)는 내부에서 placeholder로
      대체 → 인라인 편집필드·핸들은 래스터 서브트리 **밖 오버레이** 필수(미검증 추론); 프로 NLE
      (FCP/CapCut/LumaFusion) 밀집 타임라인 처리 방식은 검증 통과 소스 0(미답). 전체: 워크플로 `wf_ec2babce-bcd`.
    - **구현 작업 상세 (다음 착수분)**:
      i. (device-free, KPD 가능) per-item seam — `@Observable final class SegmentInteractionModel {
         var isSelected: Bool; var isEditing: Bool }` + `selectedIDs`(Set)/편집 상태를 per-id 모델로 매핑하는
         body 밖 순수 store + 테스트(선택 1건 변경 시 해당 id 모델만 변경·나머지 불변 검증). 계약: 컬렉션
         멤버십/`firstIndex` 조회를 세그먼트 뷰에서 완전 제거.
         ✅ **코어 랜딩(device-free)**: `SegmentInteractionInvalidation.changedSegmentIDs(from:to:)` —
         old/new 선택·편집 상태의 최소 무효화 집합(선택 symmetric diff ∪ 편집 이전/이후) 산출 +
         `isIsolated(within:)`. 테스트 8(선택 1건→1개만, 300개 중 1개 추가→1개, 편집 이동→2개 등).
         **잔여(Dex)**: per-item `@Observable` 모델에 이 집합만 반영하도록 세그먼트 뷰 배선 + device 측정.
      ii. (Dex 배선) 세그먼트 뷰가 `selectedIDs.contains(id)` 대신 주입된 per-item 모델의 `isSelected`/
          `isEditing`만 읽도록 전환 → 편집모드 진입/선택 시 재평가 세그먼트 수 ~1 확인
          (`AISS_NLE_REACTIVE_BODY_TRACE`로 `nle_reactive_body_eval` flag-off/on device 측정). 무회귀 =
          시각 선택/하이라이트 parity drift 0.
      iii. (Dex, 키보드) 프리워밍 — scene key window에 throwaway `UITextField` 1개로 기동 후 idle 시점에
           `becomeFirstResponder`→`resignFirstResponder` 1회 후 제거 → 첫 키보드 지연 device 측정(iPad
           in-process 여부 실측). 구 `windows.lastObject`(iOS15+ deprecated) 금지, scene 기반 key window 사용.
      - Ownership: (i) device-free KPD 선행 가능, (ii)(iii) Dex hot-path/키보드 owner 파일 배선 + connected-iPad
        proof. 시뮬레이터 무효, device proof 전 '완료' 미표기.
- **자막 트랙을 "비디오처럼" — single-surface + transform 근본안 (오너 아이디어 + KPD 종합 + OSS, 2026-07-08).**
  - 관찰(오너): 0% 줌에서 화면 가득 세그먼트가 올라간 상태로 드래그/이동하면 심하게 버벅임. 반문:
    "비디오는 훨씬 데이터가 많은데도 스크럽이 빠른데, 왜 자막 탐색이 이렇게 느린가?" + 제안: 전체를 다
    탐색하지 말고 현재 프레임 기준으로 필요한 것만 불러오면 되지 않나.
  - 진단(KPD): **데이터 양이 아니라 렌더 모델 불일치**다. 비디오는 어느 순간 **현재 프레임 1장**만 GPU
    텍스처로 실체화(VideoToolbox 하드웨어 디코드 → 텍스처 교체 = O(1), off-main); 나머지 프레임은 그 순간
    존재하지 않음. 자막 트랙은 0% 줌에서 **수천 세그먼트가 전부 살아있는 SwiftUI/UIKit 뷰 노드**로 존재해
    매 드래그 스텝 메인 스레드가 diff/레이아웃/합성(= O(N)/frame, CPU). "현재 프레임만 불러오기"는 0% 줌엔
    그대로 못 씀(전체 오버뷰가 그 화면의 목적이라 나머지를 숨길 수 없음). 활성 자막 조회는 이미 프레임 인덱스
    O(log n), 영상은 이미 1프레임만 디코드 → **병목은 자막 트랙 N천 블록의 재계산·재합성**.
  - 북극성: **자막 트랙을 비디오와 동일한 "현재 상태 1장 + transform" 모델로 붕괴**. N천 뷰 노드 → 캐시된
    단일 표면(텍스처) 1장으로 굽고, 이동은 표면 transform(GPU)로 O(1). 이미 랜딩된 B(frame-X O(1)) ·
    A(transform-decoupled surface) · D(이동 중 재raster 금지) · C/E(저줌 LOD)가 이 축의 부분해이며, 본
    항목은 그 종착점(트랙 전체를 즉시모드/rasterized 단일 표면으로 완전 붕괴)의 프레이밍이다.
  - OSS 근거 기법(`docs/nle_engine/PERF_TECHNIQUE_RESEARCH_20260708.md`, 이미 후보 등록): 즉시모드 단일
    패스 드로우로 per-segment 뷰 노드 제거 = `Canvas`+`TimelineView`(C1); 이동 = `UIViewRepresentable`+CALayer
    transform(C3, = A의 실체); 평탄화 = `drawingGroup()`(C2)/`shouldRasterize`(C4); 텍스트 = 정적 라벨
    rasterize(H5)/CTLine·framesetter 캐시(H1)/CATextLayer 오버레이(H4); 상한 CATiledLayer(C5)·SDF/MSDF
    글리프 아틀라스(H3). PART2의 H(자막-텍스트) 클러스터와 정합.
  - GPU 렌더-표면 선택 (오너: "3D도 아닌 단순 2D인데 왜 이렇게 무겁나, GPU로 가볍게 그려라"): 진단은
    정확 — **GPU가 느린 게 아니라 GPU가 거의 안 쓰이고 있다.** 수천 개 2D 사각형은 GPU엔 사실상 공짜인데,
    병목은 그걸 **N천 개 SwiftUI/UIKit 뷰 노드**로 만들어 CPU(메인 스레드)가 diff/레이아웃/합성하는 것.
    → 해법은 "GPU 파워 추가"가 아니라 **per-segment 뷰 노드를 없애고 1회 GPU 패스로 그리기**.
    - **OpenGL은 iOS deprecated(iOS 12, 2018)** → 신규 채택 금지(미래 OS/기기 리스크). Apple GPU 경로는
      **Metal**, 또는 그 위의 **SwiftUI `Canvas`(즉시모드 `GraphicsContext`, GPU 백드)** / `drawingGroup()`
      (서브트리를 Metal 텍스처 1장으로 flatten) / `CAShapeLayer`·`CATextLayer`.
    - 권장 1순위 = **SwiftUI `Canvas` 즉시모드**: 뷰 노드 0, 블록 fill/stroke를 단일 패스로 드로우 — Metal
      셰이더 복잡도 없이 "1 패스" 효과를 얻음. 상한 부족 시 Metal(C6/C7)로 승급.
    - **가드레일(증거 우선)**: 과거 KPD retained-tile CALayer 실험은 device에서 CPU p95 악화(93.9→97.8) +
      CJK/대형 세그먼트 parity 실패로 **falsified**(위 Latest decision). "GPU/레이어로 옮기면 빨라진다"는
      순진한 스왑은 이미 회귀함 → 반드시 dark-flag + connected-iPad 측정으로만 채택, blind rewrite 금지.
    - KPD device-free 선행분: 렌더 블록 → **단일 패스 2D draw-command plan**(fill/stroke/텍스트 run;
      가시 윈도우 + E coalescing + focus-LOD 반영, 기존 `SegmentTimelineStaticFillPrimitive` 재사용) 순수
      코어 + 테스트. `Canvas`/Metal 뷰 배선·프로파일·land는 Dex device 레인.
      - ✅(코어) fill 레이어 착수 (KPD, PR #3): `SegmentTimelineCanvasDrawPlan.fillCommands` —
        `FillBlock`(id/rect/isGap/fillColorSignature) → 가시 윈도우 컬링 + 같은 kind·color sub-pixel run을
        true-union fill로 병합 → `FillCommand[]`(단일 Canvas/Metal 패스, sourceIDs 보존). 뷰 노드 0, pure,
        테스트 5. **잔여(Dex 레인)**: dark-flag `Canvas` 뷰 배선 + coalesce 임계 튜닝 + iPad 측정(vs SwiftUI
        트랙, reason=geometry/뷰 리빌드 감소·시각 parity). 텍스트는 focus-LOD로 별도.
        근거: handoff `20260708T-kpd-bug6-canvas-single-pass-draw-plan-core.md`.
      - ✅(코어) 텍스트 focus-LOD (KPD, PR #3): `SegmentTimelineTextFocusLODPolicy` — 저줌(밀도 임계 초과)에서
        **현재 프레임 창 + focused(선택/활성/편집)** 이면서 legible(`>= minTextWidth`)인 블록만 텍스트, 나머지 fill-only.
        `isActive`/`isWithinFocusWindow`/`rendersText`/`textRenderingIDs(...) -> Set<UUID>`. 뷰 배선 0, pure, 테스트 5.
        Canvas fill 코어와 상보(fill=1패스, 텍스트=focus만). **잔여(Dex 레인)**: 텍스트 레이어 배선 +
        activation/window/minWidth device 튜닝 + iPad 측정. 근거: handoff `20260708T-kpd-bug6-text-focus-lod-core.md`.
        - 다크플래그 배선 랜딩(20260708, 오너 직접 지시): `AISS_NLE_TEXT_FOCUS_LOD`(기본 off) —
          `SegmentTimelineTextFocusLODWiring`(activation 96, half-span 12s, half-span 버킷 양자화로
          재생 틱 캐시 churn 차단) → text layout pass 필터 + `SegmentTimelineBlockView.suppressesTextForFocusLOD`
          (fallback 우회 차단, 편집 세그먼트 항상 보존). generation 토큰에 focus ID 포함. 잔여 = device 튜닝/측정만.
  - frame-focused LOD (오너 "현재 프레임 중심" 아이디어의 정식화): 현재 프레임 + 선택/활성 주변 좁은 윈도우만
    풀 fidelity(텍스트·하이라이트)로, 나머지는 오버뷰 1장으로 붕괴(E coalescing의 강화판). "rich vs overview"
    영역 결정은 device-free 순수 코어로 KPD 선행 가능(현재 프레임·선택·윈도우 폭 입력 → 영역 분류 + 테스트);
    실제 표면 배선·측정은 device.
  - 검증/순서(추측 배선 금지): (1) 먼저 A/D를 device 배선·proof로 닫아 "1장 transform" 실효를 실측
    (`analyze_reactive_body_reeval_cost.py` flag-off/on + 저줌 zoom/pan frame-time + `reason=geometry`
    실 raster 감소). (2) 그 실측으로 C1/C3 즉시모드 전면 전환의 필요/ROI를 판정. (3) 남는 저줌 비용이
    유의미할 때만 frame-focused LOD·C/E 추가 배선. 시뮬레이터 무효, connected-iPad 필수.
  - 슬라이스-2 다크플래그 배선 랜딩(20260708, 오너 직접 지시, 기본 off): `AISS_NLE_SEGMENT_SURFACE_LAYER`
    (스파인 `AISS_NLE_RENDER_SPINE` AND 게이트) — `TimelineSegmentSurfaceRasterPlan` 순수 코어(fillRects
    선형 매핑 + rasterDecision: 문서버전 변경/drift>2/degenerate→reraster, 그 외 x-scale reuse; 저줌
    활성창 contentWidth<=8192) + `TimelineSegmentSurfaceHostView`(콘텐츠 아래 마운트, per-vsync transform-only,
    re-raster는 async 1회 스케줄) + `TimelineRenderClock` 2번째 consumer 슬롯 + idle scroll/zoom/문서변경 시
    `syncSpineIdleState`(paused 1-tick) + flag-on 시 레거시 SwiftUI fill canvas 스탠드다운. 스냅샷은
    `TimelineViewportCanvas.spineSegments/spineDocumentVersion`으로 실데이터 주입(재생 onReceive 경로 포함).
    알려진 parity 갭(flag-on 한정): merge-preview fill 색, 세그먼트 fill의 화이트모드 trait 즉시 반영은
    config 변경 재raster에 의존. 유닛테스트 4(plan core) + 스위트 회귀 121 green. **connected-iPad 페어드
    proof 전 default-on 금지(과거 retained-tile falsified 가드레일 유지).**
  - Ownership: Dex 렌더-코어 + connected-iPad proof(hot-path/표면 변경). KPD device-free 선행분 =
    frame-focused LOD rich-vs-overview 순수 코어/서명 + 테스트(Dex coordination window에서 배선).
- Next implementation:
  1. Continue Dex-owned retained-spine health and paired flag-off/flag-on
     connected-iPad proof.
  2. Let KPD/worker lanes address only non-overlapping dark-flag reductions:
     AnyView widget-host fence, diagnostic-off pre-gates, and proof harnesses.
  3. Keep `ContentViewModel+MediaOpen`, `+Waveform`,
     `+WhisperProgressiveRecognition`, and `+NLEMulticlip` out of KPD Lane B
     until Dex opens a coordination window.
- Acceptance:
  - connected-iPad paired proof at zoom > 1 with flag-on CPU p95 <= flag-off,
    no frame-drop regression, no visual parity drift, and no stale log proof.
  - legacy deletion/default-on only after two consecutive device passes.
- Owner files:
  - `ios/Taption/UX/Release/TimelineSnapshot.swift`
  - `ios/Taption/UX/Release/TimelineRenderClock.swift`
  - `ios/Taption/UI/Release/TimelineTrackHostView.swift`
  - `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
  - `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
  - `ios/Taption/UI/Release/TimelineRulerView.swift`
  - `ios/Taption/UI/Release/WaveformPanelView.swift`
  - `ios/Taption/UI/Release/EditorCanvasView.swift`
  - `ios/Scripts/*` retained-engine proof gates
- Performance technique backlog (OSS + 상용 리서치 유래, 후보):
  - ✅ 랜딩된 순수 KPD seam (Dex가 배선): `TimelineIntervalIndex`(L1/L3, O(log n) 컬링/히트테스트, 9e37221b4);
    `SingleSlotMailbox`(B1/J5, per-tick Task 할당 제거 mailbox, 3b1dc265e);
    `TimelineRenderChunkPlanner`(F3/F4/N7, 청크 사전렌더+샤딩 export, 83a205f4f);
    `PerfSignpost`(M4, 계측 어휘 잠금 — 게이트↔emit drift 차단, 673a9748b). 4 seam 29 focused 테스트 green.
    코드리뷰 완료(전부 CLEAN, chunkCount 오버플로만 수정). Dex 배선 진행: 룰러 cut-boundary 편집 + Priority-2
    per-tick Task 제거 + reactive-body trace 랜딩(49e189541), KPD advisory ADOPT 판정.
  - ✅ A1 cache-signature hoist 랜딩(147b10129, Dex): `SubtitleFrameTrackCacheGeneration` generation-token으로
    blockCollection/visibleLayout/textLayoutPass 캐시 앞단 gate. KPD device-free 하드닝 완료(branch
    `kpd/a1-freeze-gate-rebaseline`, Dex 판정/land 대기): (a) `PerfSignpost.Cache`↔`analyze_reactive_body`
    게이트 cross-language parity 테스트, (b) `frameGeometry.xPosition` scroll-invariance 테스트(visibleLayout
    토큰 contentWidth-only 추출 정당화), (c) A1이 남긴 `audit_nle_cache_lane_freeze` red 재-baseline
    (owner 88→89, test 8→9). 검증(device-free): analyzer suite 해당 게이트 green + TimelineViewportLayoutTests 34 green.
  - ✅ frame-X 좌표 캐시 O(1) 해석적화 (#6-B, KPD, PR #1 `6b51a84`): `TimelineFrameXCoordinateCache`의
    O(totalFrames) `coordinates[]` 테이블 제거 → `contentWidth * frame / totalFrames` O(1) 직접 산출,
    `contentFrame`은 동일 uniform-grid 이진탐색을 배열 없이 수행. **bit-identical 출력 + store
    rebuild-count 계약 불변** → 기존 `TimelineViewportLayoutTests` 전부 유지 + 신규 2(analytic-at-scale,
    contentFrame round-trip). 0% 줌(전체 프레임 가시)에서 매 zoom/pan마다 돌던 전체 테이블 재-alloc/fill
    비용을 O(1)로 제거. **device 잔여(Dex 레인)**: 저줌 프레임타임 + `timeline_frame_x_cache_rebuild`
    실비용 개선 connected-iPad proof. 근거: handoff `20260708T-kpd-review-editor-batch-and-bug6-lowzoom-advisory.md`.
  - ✅(코어) static rebuild coalescing 정책 (#6-D, KPD, device-free 순수 코어): `SegmentTimelineStaticRenderCoalescingPolicy`
    추가 — `geometryChangeClass`(transformOnly=pan/zoom/scroll rect 이동 / structural=block set·gap flip)
    + `decision`(이동 중 transform-only만 retain+viewport transform, 나머지·settle은 rebuild). 뷰 배선 0
    (순수 additive, 기존 경로 미변경) + 테스트 3. **잔여(Dex 레인)**: movement/settle 신호·retain transform
    배선 + `reason=geometry` 실 rebuild 감소 flag-off/on connected-iPad proof.
    근거: handoff `20260708T-kpd-bug6-D-static-rebuild-coalescing-policy.md`.
  - ✅(코어) transform-decoupled static surface 정책 (#6-A, KPD, device-free 순수 코어, PR #2):
    `SegmentTimelineStaticSurfaceTransformPolicy` — block rect가 contentWidth에 순수 선형이므로 base
    배율 raster를 content 원점 기준 scale(k=current/base, drift 0)로 정확 재배치. `viewportTransform`
    (scaleX=current/base, translateX=0) + `projection`(structural→reraster / crispness LOD drift
    bound 초과→reraster / else reuse(transform)). #6-D geometryChangeClass를 base 서명 대비로 재사용.
    뷰 배선 0 + 테스트 3. **잔여(Dex 레인)**: base raster 캡처 + layer transform 배선 + crispness bound
    device 튜닝 + `reason=geometry` 실 raster 감소·시각 parity connected-iPad proof.
    근거: handoff `20260708T-kpd-bug6-A-transform-decoupled-static-surface-policy.md`.
  - ✅(코어) 저줌 LOD C/E 정책 (#6-C/E, KPD, device-free 순수 코어, PR #2): C=`SegmentTimelineStaticRenderQuantizationPolicy`
    (줌-aware bucket으로 rect x-edge 스냅 → 비가시 sub-pixel 이동 collapse), E=`SegmentTimelineLowZoomBlockCoalescingPolicy`
    (인접 same-kind sub-pixel 블록 run을 union aggregate로 병합, kind 경계 분리, 소스 id 보존). 뷰 배선 0 + 테스트 4.
    **주의**: advisory 기준 가장 작은 레버 → A/D 이후 남는 비중을 device 측정으로 확인 후 배선 권장. bucket/threshold=device 튜닝값.
    **잔여(Dex 레인)**: 서명/렌더 배선 + 튜닝 + 시각 비가시성 proof. 근거: handoff `20260708T-kpd-bug6-CE-lod-quantization-and-coalescing-policy.md`.
    → #6 device-free 순수 레버(B/D/A/C/E) 상한 도달; 이후는 Dex 배선·device 결과 기반.
  - A/D·C/E 다크플래그 배선 랜딩(20260708, 오너 직접 지시, 기본 전부 off):
    - **A/D** `AISS_NLE_STATIC_SURFACE_TRANSFORM`: `TimelineZoomState.isPinchInteractionActive`
      (beginPinch=true, end/discrete zoom=false, stale-true는 crispness 지연만) →
      `SubtitleTimelineStaticFillSurfaceCache.resolveSurfaces(movementRetention:)` — in-flight +
      transformOnly + drift<=2 이면 base raster rect x-scale 재배치(재raster 0), settle/structural/경계
      초과는 rebuild 후 base 재캡처. fill 서페이스 우선(텍스트 서페이스는 후속).
    - **C/E** `AISS_NLE_LOW_ZOOM_LOD`: `SegmentTimelineLowZoomLODWiring.staticRenderBlocks` —
      half-device-pixel 버킷 양자화 + sub-device-pixel same-kind run 병합을 static 서명/fill/canvas
      입력에만 적용(인터랙션·텍스트 경로 원본 유지, merge-preview 활성 시 병합 pause).
    - 잔여 = connected-iPad flag-off/on proof + 임계 튜닝만. 유닛테스트: fill 캐시 transform-reuse 4단계
      + zoom pinch flag lifecycle + C/E 양자화/병합 3건 green.
  - TimelineIntervalIndex 배선 재평가(KPD advisory 20260708T): 자막 트랙 후보 3곳(`visibleBlockIndexRange`
    /`segmentIDForFrame`/`overlappingSegmentIDs`) 전부 이미 log-n + 계약/의미론 불일치라 배선 redundant/risky.
    실제 용처는 NLE multiclip window-culling(item 9, device-gated). 오너/Dex: 인덱스 보존 vs 제거 결정 대기.
  - Dex/오너 잔여(전부 device-gated, 현재 iPad unavailable로 KPD closeable 아님): 벤치 게이트 flag-off/on
    device paired proof + `SingleSlotMailbox`/`TimelineRenderChunkPlanner` 배선 device proof +
    fixed-center/키보드/manual-VAD device proof + default-on/cutover + 릴리즈/iPad.
  근거 문서 `docs/nle_engine/PERF_TECHNIQUE_RESEARCH_20260708.md` (상용/Apple·WWDC/Zed +
  SwiftUI·Metal + Blender/Kdenlive/Shotcut/Olive/MLT/Remotion/OpenCut 종합). 전부 후보 —
  적용은 Dex 렌더-코어 + connected-iPad device proof, 벤치는
  `ios/Scripts/analyze_reactive_body_reeval_cost.py`로 flag-off/on 검증. ROI 순:
  1. 계측 baseline: Instruments SwiftUI(cause-and-effect / Long View Body Updates) + `Self._printChanges()`.
  2. reeval 감소(저위험·최고 직접타): 서명/캐시키 계산을 `body` 밖 모델로 hoist(A1);
     `ObservableObject`→`@Observable`(A2); 서브뷰 struct 추출(A3); `Equatable`+커스텀 `==`로 무거운 서명 skip(A4);
     뷰당 최소 입력·메서드참조(A5); `onReceive` leaf 격리로 Combine fan-out 축소(A6); `AnyView` 회피·안정 ID(A7).
  3. 클록 통합: per-tick `Task{@MainActor}`→단일 `CADisplayLink`+사전할당 mailbox(B1);
     플레이헤드를 vsync `targetTimestamp` 보간·periodic observer는 coarse+background(B2);
     단일 vsync 클록 `preferredFrameRateRange(120)`(B3); off-main 계산 1-hop(B5); 런루프 배칭(B6).
  4. retained 핫패스: `Canvas`+`TimelineView`(C1) 또는 `UIViewRepresentable`+CALayer transform 이동(C3);
     `drawingGroup()`(C2)/`shouldRasterize`(C4)/`CATiledLayer`(C5) 선택.
  5. 미디어 캐시: 파형 mipmap peak 피라미드(D2) + 백그라운드 영속 썸네일/파형(D3); decoder 세션 풀링(D6);
     decoded↔composited 다층 프레임 캐시(D5); proxy 미디어(D1, 고비트레이트 최대 레버).
  6. 터치: predicted touches(E1) + coalesced touches(E2).
  7. 구조: 순수 타임라인 데이터모델(F1) → 결정론적 frame-number 클록(F2/F4) → 플레이헤드 앞 prefetch/청크 캐시(F3).
  8. Metal(C6/C7/D7 = VideoToolbox→CVMetalTextureCache→Metal 합성): 비디오 프리뷰 표면 한정, CALayer/Canvas가
     120Hz 못 낼 때만.
  - 반복 원칙(전 에디터 공통): 프레임 드롭하는 렌더-스레드 분리 / decoded·composited 캐시 분리 / time-range 무효화.
- Performance technique backlog Part 2 (심화·보완, 후보):
  근거 문서 `docs/nle_engine/PERF_TECHNIQUE_RESEARCH_PART2_20260708.md` (자막-텍스트 + AVFoundation/VideoToolbox +
  동시성/backpressure + 메모리/써멀 + 타임라인 자료구조 + perf CI 게이트 + 엔진 teardown 종합, Part 1과 무중복).
  KPD 소유 가능(고정 실기기 필요) = perf CI 게이트(M1–M7); 나머지는 Dex 렌더-코어 + device proof:
  - **자막/텍스트(H)**: CTLine/framesetter 캐시(H1), 정적 라벨 rasterize(H5), CATextLayer 오버레이(H4), TextKit2 뷰포트 레이아웃(H2), SwiftUI 트랙 List 재활용+Equatable(H6); 상한 SDF/MSDF 글리프 아틀라스(H3).
  - **비디오 프리뷰/디코드(I)**: seek coalescing zero-tolerance(I6, 즉시 win) → AVPlayerItemVideoOutput+CADisplayLink(I1)+zero-copy CVPixelBuffer→MTLTexture(I2) → AVAssetReader 튜닝(I3); 상한 VTDecompressionSession/AVSampleBufferDisplayLayer/AVSampleBufferGenerator(I4/I5/I7/I8, 프레임정확 step/reverse).
  - **동시성(J)**: `OSAllocatedUnfairLock` mailbox(J5), actor-work 배칭(J1), `assumeIsolated` 동기 콜백(J2), watermark backpressure(J3)/MPSC 채널(J4), 구조적 prefetch 취소(J7); 상한 atomic 더블버퍼(J6).
  - **메모리/써멀(K)**: 메모리압박 dispatch source(K1), ImageIO 다운샘플(K5), `NSCache`+purgeable(K3), CVPixelBufferPool 재활용(K4), 써멀 down-clock(K6), `os_proc_available_memory` 예산(K2)/jetsam 회피(K7).
  - **타임라인 자료구조(L)**: 정렬배열+이진탐색(L3, 우선) → interval/segment tree(L1/L2) → `TreeDictionary` persistent undo(L4).
  - **perf CI 게이트(M, KPD 소유 가능)**: `OSSignposter` 4-hot 계측(M4) → `XCTOSSignpostMetric` 히치 게이트(M2, 임계 5/10ms/s M3) + `XCTCPUMetric` 스크럽 틱(M1), 고정 실기기·median/p95 tolerance(M7); MetricKit 필드(M5); CADisplayLink 드롭카운터(M6, GPU 맹점 주의).
  - **엔진 teardown(N, Dex 근거)**: Procreate Metal-native(N1)·TBDR memoryless 1패스 합성(N2)·MTLHeap+decode-ahead(N3)·전용 GPU 스레드 zero-copy(N5)·MPSGraph ML 오프로드(N6)·F4 결정론 클록 샤딩 export(N7).

### `touch-latency-procreate-class-input-pipeline`

- Goal: make timeline touch response feel immediate on real iPad, especially
  same-direction two-finger slice and playhead/viewport drag.
- 성능 실행 상태(2026-07-08, KPD): **device-free/source 구현 ✅ 완료** (input fast-path,
  retained/input mailbox preview 경로, replay+fixture readiness는 2026-07-07 pass에 랜딩).
  **잔여 = physical UITouch device proof 100%** — touch-to-photon p95는 시뮬레이터 무효,
  connected-iPad 필수. iPad live 접근 error 1011로 현재 실행 불가 → Dex/오너 device 레인.
  KPD가 device 없이 추가로 실행할 부분 없음(거짓 완료 미표기).
- Current blocker: internal replay and fixture readiness exist, but physical
  UITouch evidence is still missing. Simulator/internal replay cannot close it.
- Next implementation:
  1. Coordinate with render-engine slice 6a input fast-path.
  2. Route preview visual feedback through retained/input mailbox state while
     keeping undo/model commits debounced behind final gesture commit.
  3. Capture physical `touch_event_source=ui_touch` evidence for same-direction
     two-finger slice and touch-to-photon p95.
- Acceptance:
  - connected-iPad logs show physical mode/visual/request/drag-summary/model
    commit rows, lower touch-to-photon p95, no visual drift, and no increased
    SwiftUI publish/fan-out counters.
- Owner files:
  - `ios/Taption/UI/Release/TimelineTrackpadView.swift`
  - `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadCompletionPolicy.swift`
  - `ios/Taption/UX/Release/TimelineViewportState.swift`
  - `ios/Taption/UX/Release/TimelineRenderClock.swift`
  - `ios/Taption/UX/Release/TimelineSnapshot.swift`
  - `ios/Taption/UI/Release/TimelineTrackHostView.swift`

### `project-open-time-to-interactive-and-browser-tap-feedback`

- Goal: project rows show immediate tactile feedback and project open reaches
  an interactive shell quickly.
- 성능 실행 상태(2026-07-08, KPD): **device-free/source 구현 ✅ 완료** (pressed-row feedback,
  timing instrumentation, project-open log wrapper, background/progressive open slices
  랜딩됨). 시뮬레이터 feasible perceived-delay 게이트(`analyze_nle_perceived_delay.py`)도
  green. **잔여 = connected-iPad timing gate proof** (`project_open_trace_id` 실기기 체인) —
  device 필수, iPad live 1011로 실행 불가 → Dex/오너 device 레인. KPD device-free 추가 실행분 없음.
- Source state: pressed-row feedback, timing instrumentation, project-open log
  wrapper, and initial background/progressive open slices have landed.
- Next implementation:
  1. Run connected-iPad timing gate on one large subtitle/reference project and
     one Photos-backed project with explicit thresholds.
  2. If tap-to-shell or first-paint misses, move sidecar metadata, autosave
     restore, or bookmark/security-scope work out of the critical path.
  3. Keep Photos album reopen correctness separate; it is closed and archived.
- Acceptance:
  - current app logs carry one `project_open_trace_id` chain from row touch to
    shell/first-paint/media/waveform/open-complete, within owner-approved
    thresholds, plus visual row pressed-state proof.
- Owner files:
  - `ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift`
  - `ios/Taption/Core/Common/Project/AISSProjectEditableTrackLoader.swift`
  - `ios/Taption/Core/Common/Project/AISSProjectReader.swift`
  - `ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift`
  - `ios/Taption/Core/Common/Project/RecentProjectStore.swift`
  - `ios/Taption/UI/Common/SharedEditorHomeViews.swift`
  - `ios/Taption/ContentView.swift`

### `ipad-keyboard-spurious-popup-stuck-dismissal`

- Goal: stop unwanted software-keyboard popup/stuck-dismissal behavior without
  regressing intentional text edit, LOCK/continuous editing, or retention flows.
- Current blocker: source fixes and diagnostics exist, but the affected
  owner-session workflow still needs fresh current-session logs.
- Next implementation:
  1. Capture the affected workflow on connected iPad.
  2. Classify `keyboard_visible`, `keyboard_height`, pending explicit hide,
     retention state, first responder, and `text_focus` phases.
  3. Patch only the remaining dismissal/focus route proven by those logs.
- Acceptance:
  - connected-iPad proof shows the keyboard does not appear or remain stuck
    after the reported workflow, while intentional edit paths still work.
- Owner files:
  - `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`
  - `ios/Taption/UX/Release/EditorTextInputNavigationController.swift`
  - `ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift`
  - `ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift`
  - `ios/Taption/UI/Release/VideoTimelinePanels.swift`

### `restore-external-keyboard-input-regression`

- Goal: restore previously shipped real external-keyboard shortcuts and text
  routes before layering new hardware-keyboard inline behavior.
- Source state: responder lifecycle/probe instrumentation, route-dispatch test
  seam, route matrix classifier, and proof wrapper are in place.
- Next implementation:
  1. Reproduce on connected iPad with a real external keyboard.
  2. Restore/prove Space, F2, Ctrl+Delete, Tab, plain arrow repeat,
     modifier-arrow boundary adjustment, Up/Down row movement, Escape edit
     exit, Enter/Shift+Enter, and text cursor/transfer routes.
  3. Add host/integration guard only if logs show overlay/window responder-chain
     loss.
- Acceptance:
  - `external_keyboard_route_restore` matrix passes on current-session real
    keyboard logs. One generic key event is not enough.
- Owner files:
  - `ios/Taption/UI/Release/GlobalKeyboardShortcutView.swift`
  - `ios/Taption/UI/Release/KeyboardRetentionResponderView.swift`
  - `ios/Taption/UX/Release/EditorTextInputNavigationController.swift`
  - `ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift`
  - `ios/Taption/UI/Release/EditorCanvasView.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`

### `hardware-keyboard-inline-subtitle-edit-mode`

- Goal: with an external hardware keyboard connected, edit entry enters yellow
  subtitle text edit/cursor state without software keyboard layout lift.
- Source state: zero/low-height hardware-keyboard policy preservation and
  diagnostic fields are in place.
- Next implementation:
  1. Prove real external-keyboard edit entry keeps focused text ownership and
     suppresses software lift.
  2. Prove no-hardware control still shows the normal software keyboard/lift.
  3. Handle connect/disconnect state changes; consider `inputAssistantItem`
     cleanup only if the proof shows shortcut-bar residue.
- Acceptance:
  - current-session connected-iPad logs show `hardware_keyboard_present=true`,
    text edit owner/focused text commit, no synthetic keyboard lift, and
    no-hardware control pass.
- Owner files:
  - `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`
  - `ios/Taption/UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift`
  - `ios/Taption/UX/Release/EditorTextInputNavigationController.swift`
  - `ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift`
  - `ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift`
  - `ios/Taption/UX/Release/SubtitleEditModeCoordinator.swift`

### `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`

- Goal: after explicit `VAD`, detect visual cut boundaries precisely, persist
  editable cut boundaries, show ruler triangle handles, use them as magnetic
  snap targets, and align generated Whisper subtitle edges.
- Source state: follower verification policy, runtime manual VAD wiring,
  no-overwrite guards, exact-cut STT snap for progressive generated rows, and
  proof analyzer scaffolding have landed.
- Next implementation:
  1. Add editable ruler UI: triangle handles, drag-to-adjust, long-press add,
     and long-press delete.
  2. Feed exact/detected cut boundaries into ruler/playhead/NLE operation
     snapping without overwriting user/exact boundaries.
  3. Expand device proof fixtures so real manual VAD logs include candidate,
     confirmed, rejected, refine-pending, source-fps, and no-overwrite rows.
- Acceptance:
  - connected-iPad manual VAD proof plus ruler visual proof; frame semantics
    must use source fps, including non-30-fps clips.
- Owner files:
  - `ios/Taption/Core/Release/Media/VideoCutBoundaryBackgroundDetector.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Waveform.swift`
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`
  - `ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift`
  - `ios/Taption/Core/Common/Project/SubtitleAutosaveBackupStore.swift`
  - `ios/Taption/UI/Release/TimelineRulerView.swift`
  - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`

#### Deep-research design detail (2026-07-09): fast + accurate VAD boundary cuts on iPad

Owner request: while VAD runs, find clip boundary cuts fast and accurately on
iPad. Findings below are from a multi-source web deep-research pass. Adversarial
verification partially ran out of session budget: claims marked `[verified]`
survived 2-3 independent refutation votes; everything else is fetched-and-quoted
but not yet cross-verified, so treat load-bearing numbers as
`needs-verification` before hard-coding them into gates.

##### R1. Detector backend landscape for iPad (keep current stack, add a refine tier)

- Current Taption stack is already the right fast tier: WebRTC VAD stream
  (`VoiceInputWebRTCVADBackend` / `VoiceInputWebRTCVADStream` in
  `AudioSpeechRegionExtractor.swift`) plus energy-frame amplitude pass with
  padding/hold knobs (`WaveformVADSensitivitySettings.swift`). WebRTC VAD is
  GMM-based, ~158 KB, 10/20/30 ms frames at 8/16/32/48 kHz — exceptionally fast
  but the least accurate of the modern options (github.com/baochuquan/ios-vad).
- Best accuracy upgrade candidate: **Silero VAD on Core ML**. `[verified]`
  Silero-based on-device VAD is a proven iOS path
  (github.com/helloooideeeeea/RealTimeCutVADLibrary runs Silero v4/v5 via ONNX
  Runtime C++; FluidAudio ships Silero as a native CoreML backend for
  iOS 17+, Apache-2.0, cocoapods.org/pods/FluidAudio,
  github.com/FluidInference/FluidAudio). Model is tiny (~309K params, ~1.2 MB,
  single LSTM h=128), so download/disk cost is negligible.
- Reported (unverified) Silero-CoreML numbers to re-benchmark ourselves:
  32 ms chunk granularity at 16 kHz (512 samples + 64-sample carry context);
  ~0.06 ms/chunk on ANE+CPU vs ~0.50 ms/chunk on Metal/MLX; ~412x real-time in
  32 ms mode, ~1442x in 256 ms batched mode; self-reported span F1 87.47%
  (precision 99.98%, recall 77.74%) vs Silero v6 PyTorch baseline
  (huggingface.co/FluidInference/silero-vad-coreml, soniqo.audio/guides/vad).
  Quantization reportedly gives no speedup (model already tiny).
- Silero licensing/route caveat: the Silero maintainer recommends ONNX Runtime
  on iOS; official CoreML conversion is paid commercial work, so any CoreML
  route goes through third-party MIT/Apache ports (FluidInference) — license
  and provenance must pass our commercial-use gate before adoption
  (github.com/snakers4/silero-vad/discussions/556).
- Apple-native APIs are NOT suitable as the boundary engine:
  - `SNClassifySoundRequest` (SoundAnalysis) window duration is bounded to
    0.5–15 s, so boundary resolution is far too coarse for frame-level cuts;
    usable only as a coarse speech-presence prior (WWDC21 10036).
  - `SpeechDetector` (Speech framework) is iPadOS 26+, cannot run standalone
    (must attach to a SpeechAnalyzer pipeline), and does not expose per-segment
    timestamps — power-gating only, not a boundary source
    (developer.apple.com/documentation/speech/speechdetector).
- Offline batch cost reference points (unverified, re-measure on our device
  matrix): energy-based RMS scan ≈ 60 ms per minute of 48 kHz audio on
  iPhone 13-class hardware; Silero CoreML ≈ 3x slower (~180 ms/min). Both are
  orders of magnitude faster than clip duration, so a full-clip two-pass scan
  is affordable inside the existing manual-VAD background flow.

##### R2. Two-pass boundary architecture (coarse VAD -> local refine -> snap)

Do not try to make one detector emit final cuts. The consistent pattern across
production pipelines (WhisperX, Adobe's editor-segmentation patent
US 12,014,548, RealTimeCutVAD) is: coarse speech regions first, then refine
each candidate boundary locally, then snap.

1. **Coarse pass (existing)**: WebRTC/energy stream produces candidate speech
   ranges at 10-30 ms granularity, as today.
2. **Local refine pass (new)**: for each candidate boundary, re-score only a
   small neighborhood (e.g. ±250-500 ms) instead of re-scanning the clip:
   - Snap the cut to the **local minimum of the VAD probability / energy
     curve** within radius r around the candidate boundary (Adobe patent's
     min-cost snap; WhisperX "min-cut" cuts long regions at the lowest VAD
     probability point).
   - Smooth the score curve before snapping — smoothing acts as an implicit
     padding buffer so cuts land slightly away from speech onset/offset.
   - Optional accuracy tier: run Silero-CoreML only on these refine windows;
     cost is a few ms per boundary even on older A-series iPads.
3. **Hysteresis + duration gating (tune existing knobs to these shapes)**:
   - Separate onset/offset thresholds, not one threshold: Silero-style
     defaults onset p≥0.5 / offset p<0.35; pyannote's tuned split is onset
     0.767 / offset 0.377 with min-speech 0.136 s and min-silence 0.067 s
     (arxiv.org/pdf/2303.00747). A 4-state machine
     (silence / pendingSpeech / speech / pendingSilence) with min-speech
     ~0.25 s and min-silence ~0.1 s debounces flicker (soniqo VAD guide).
   - `[verified]` Production asymmetric hangover exists and is large:
     RealTimeCutVAD confirms voice-start with a 10-frame (0.32 s) vote window
     (80% of frames p>0.7 for Silero v4; 50% for v5) but requires 57 frames
     (~1.824 s) to confirm voice-end. Start fast, end slow.
   - Onset needs the opposite protection: classical hangover schemes protect
     trailing offsets but clip weak consonant onsets (FEC errors). Fixes:
     pre-buffer / "hangbefore" leading padding
     (ieeexplore.ieee.org/document/6967305, sciencedirect S0045790612001693),
     and a high-frequency-band posterior-SNR check that retroactively
     reclassifies masked consonant onsets (consonants concentrate energy in
     high bands). Our `energyLeadingPadding` clamp (currently ≤0.05 s) may be
     too tight for consonant onsets; revisit with fixtures.
4. **Feature caveats for the refine scorer**:
   - Zero-crossing rate alone is unreliable in noise (voiced-speech ZCR
     overlaps noise ZCR) — never use raw ZCR as the sole refine feature
     (springer 10.1186/s13634-015-0277-z).
   - Spectral-flux / spectro-temporal-modulation features are the most
     noise-robust but cost the most CPU/memory; long-term spectral flatness
     (LSFM) gives 10 ms resolution but needs ~0.39 s lookahead — fine for our
     offline manual-VAD pass, wrong for any live path.
   - Boundary-error taxonomy to adopt in the proof analyzer: FEC (front-end
     clipping), MSC (mid-speech clipping), OVER (trailing hangover), NDS
     (noise-as-speech) — measure onset and offset errors separately.

##### R3. Cross-modal snap: fuse audio silence with the existing visual cut detector

- Adobe's patent formalizes exactly the fusion we already have parts for: when
  a silence-gap boundary lies within ~500 ms of a visual scene-cut boundary
  inside the same gap, snap the cut to the **visual scene boundary** (scene
  cut wins over raw VAD minimum). Silence gaps shorter than ~1 s get merged
  rather than emitting two boundaries (US 12,014,548).
- Taption mapping: `VideoCutBoundaryBackgroundDetector` confirmed hard-cuts
  become the highest-priority snap target inside silence gaps; audio-refined
  minima are the fallback when no visual cut is nearby. This composes with the
  existing no-overwrite guard ordering (user/exact > visual hard-cut >
  audio-refined > coarse VAD).
- Emit final boundaries in source-fps frame semantics (existing acceptance
  rule), and mask audible cut artifacts with 20-50 ms volume fade ramps
  (`AVMutableAudioMix.setVolumeRamp`) wherever we actually split audio.

##### R4. STT alignment consequences (Whisper lane)

- Whisper's native utterance timestamps can deviate from true speech
  boundaries by multiple seconds — never use raw Whisper edges as cut/snap
  truth (github.com/m-bain/whisperX).
- WhisperX's VAD cut-and-merge is the reference recipe: pre-segment with VAD,
  cut long regions at min-probability points bounded to [15 s, 30 s], merge
  neighbors up to τ=30 s (Whisper's input length), then batch — reported
  ~11.8x speedup WITH better WER and less hallucination. Our
  progressive-recognition exact-cut snap should feed these refined VAD
  boundaries to Whisper rather than aligning Whisper output afterward.
- Word-level boundary truth, if we ever need it for per-word snap, comes from
  forced phoneme alignment (wav2vec2-class model), not from Whisper timestamp
  tokens — treat as post-v1 scope.

##### R5. Accuracy / latency targets and proof gates

- Published evaluations show every algorithm is poor at 10-50 ms tolerance and
  F-measure gains flatten beyond ~150 ms tolerance — so define our gate at the
  frame/tens-of-ms level, not zero-error: proposed gate is **boundary shift
  ≤40 ms (or ≤1 source frame, whichever is larger) vs manually annotated
  ground truth**, matching a production regression gate found in the field
  (forasoft iOS silence-trimming case study: -38 dBFS threshold, 350 ms min
  silence, 30 ms fades, build fails if a boundary moves >40 ms).
- Energy-scan reference config that matched our architecture: 10-50 ms RMS
  windows in dBFS, silence below -40 to -30 dBFS held ≥300-500 ms, 20 ms
  window at 48 kHz as the resolution/stability sweet spot, 50-100 ms
  (default 80 ms) boundary padding.
- Implementation order proposal (fold into `Next implementation` when active):
  1. Add local-minimum boundary refine (energy first, ±r window, smoothed
     curve, asymmetric hangbefore/hangover) behind the existing manual-VAD
     flow; log candidate vs refined delta per boundary.
  2. Wire visual hard-cut fusion (500 ms snap radius, <1 s gap merge) into
     the same refine step, honoring no-overwrite priority.
  3. Build small ground-truth fixture set (hand-annotated boundaries incl.
     consonant-onset and non-30-fps clips); add FEC/MSC/OVER/NDS columns and
     the ≤40 ms / ≤1 frame gate to the proof analyzer.
  4. Only if energy-refine misses the gate on noisy fixtures: add
     Silero-CoreML refine tier scoped to refine windows, after
     license/provenance review (FluidInference port, Apache-2.0/MIT claims).
  5. Re-benchmark all third-party performance numbers on our device matrix
     (`DeviceResourceManager` tiers) before promoting any number into a gate.
- Primary sources for this block: github.com/helloooideeeeea/RealTimeCutVADLibrary,
  github.com/FluidInference/FluidAudio, huggingface.co/FluidInference/silero-vad-coreml,
  github.com/baochuquan/ios-vad, github.com/soniqo/speech-swift + soniqo.audio/guides/vad,
  github.com/m-bain/whisperX + arxiv.org/pdf/2303.00747, USPTO patent 12,014,548 (Adobe),
  ieeexplore.ieee.org/document/6967305, springer 10.1186/s13634-015-0277-z,
  sciencedirect S0045790612001693 + S0003682X19309521, mdpi 2076-3417/12/15/7391,
  developer.apple.com (SpeechDetector docs, WWDC21 10036),
  createwithswift.com SoundAnalysis tutorial, forasoft iOS silence-trimming article.

##### R6. Device-log evidence (iCloud log `TaptionLogs-20260709-074238.txt`, iPad iPadOS 26.5, build 128)

This real device log confirms the R2/R3 gap above is a live production
failure, not a hypothetical — so it moves from "design idea" to "fix this."

- **Symptom: 100% of detected cut candidates are discarded.** On a
  ~12.4-minute single-shot clip (`내 프로젝트 (5).mp4`, HEVC, source 59.94 fps,
  44712 frames) the low-resolution prescan detected 7 candidate cut frames in
  ~1.83 s, but the precise verification pass rejected **all 7** with
  `rejection_reason = same_scene_veto`, ending in
  `cut_boundary_manual_vad_scan_completed → rejected_no_confirmed_cuts`. This
  repeated identically on both triggers (`recognitionPreflight` and
  `settingsChange`). Net result: `cut_exact_candidate_count = 0` — the manual
  VAD cut-boundary feature produced zero usable boundaries.
- **Root cause (code-confirmed):** the confirmation gate in
  `VideoCutBoundaryVerificationPolicy.verify(...)` is **purely visual**. It
  scores each provisional boundary only on histogram/luma/edge deltas and
  vetoes anything with `histogramDelta < 0.10 && lumaDelta < 0.10`
  (`sameSceneVeto`). For single-shot creator content — talking head, screen
  recording, vlog, narration — there are no visual scene cuts, so every
  audio-driven boundary correctly falls below the visual threshold and is
  thrown away. The audio signal that *should* confirm these boundaries is
  computed in the same session (`waveform_speech_region_loaded → ok`,
  `whisper_menu_vad_preflight_requested`) but is **never fed into boundary
  confirmation** — it only feeds STT. This is exactly the "audio path missing"
  gap R2/R3 predicted.
- **Fix direction (make the veto non-terminal; add an audio-confirmed path):**
  1. When `sameSceneVeto`/`insufficientVisualDelta` would fire, do **not**
     reject outright. Hand the provisional frame to an audio-boundary
     confirmation step that checks whether a speech-region edge / silence-gap
     (from the already-loaded `AudioSpeechRegionExtractor` output) lies within
     a small radius, and confirm the cut from the local VAD/energy minimum
     (R2 local-refine). Emit a new status like `audio_confirmed` distinct from
     visual `confirmed`.
  2. Keep visual scene-cut confirmation as the highest-priority source (R3),
     but treat audio-confirmed silence boundaries as first-class results so
     single-shot clips get boundaries at all.
  3. Add device-proof fixtures for the single-shot / no-visual-cut case
     (talking head + non-30-fps like this 59.94 fps clip) and assert
     `confirmed_or_audio_confirmed_count > 0` where speech gaps exist — the
     current fixture set clearly does not cover this, since a 100%-veto outcome
     shipped in build 128.
  4. Instrument the reject path: log how many rejects were `same_scene_veto`
     vs true noise, so we can tell "correctly no cuts" from "silently dropped
     every real boundary."
- **Naming debt:** events call this "manual VAD" but the confirmation is 100%
  visual; the `source: manual_vad_precise_detection` label with a
  `same_scene_veto` reason is misleading. Rename/clarify so audio vs visual
  confirmation sources are distinguishable in logs.

Secondary observations from the same log (lower priority, separate lanes):

- Recognition (large-v3, 626 MB) ran with `resource_governor_throttled = true`
  (`memory_pressure_throttle`) on a 7.88 GB iPad, `worker_count = 1`. Full
  12.4-min transcription took ~170 s wall, but ~84 s elapsed from
  `whisper_menu_recognition_started` to the first progressive row snapshot —
  a long time-to-first-subtitle dominated by model load/prewarm. Candidate for
  the recognition lane: surface progress during load, or prewarm earlier.
  (Belongs under `recognition-model-lifecycle-hardening`, not this item.)
- `subtitle_video_export_failed → cancelled` occurred twice (user-cancelled
  after ~110 s and ~17 s). Not a crash; only note if repeated cancels indicate
  a slow/opaque export progress UX.

### `recognition-model-lifecycle-hardening`

- Goal: make model lifecycle/download/relaunch behavior release-safe and
  accuracy-first.
- Current blocker: Medium has no manifest-accepted connected-iPad
  install/relaunch proof. Small and Large no-redownload proof is not enough.
- Next implementation:
  1. Pick/fix an acceptable Medium model route with checksum, byte count,
     license/commercial-use fit, and device resource constraints.
  2. Capture connected-iPad manifest-accepted install and post-relaunch
     no-redownload proof for Small/Medium/Large.
  3. Finish accurate progressive publishing and VAD-assisted Whisper accuracy
     benchmark before enabling release gates.
- Acceptance:
  - `audit_medium_model_enablement_gate.py` can move from `--require-blocked`
    to `--require-accepted` only after exact Medium proof exists.
- Owner files:
  - `ios/Taption/Core/Release/Speech/Whisper/*`
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`
  - `ios/Scripts/*whisper*`
  - `docs/speech_stt/STT_RELEASE_QUALITY_MATRIX.json`

### `txt-script-import-to-provisional-timed-subtitles`

- Goal: let creators open a plain `.txt` script without a video and immediately
  get a timed subtitle draft that can be used as a narration-recording guide.
- Owner intent (2026-07-09): support **TXT only** for this lane. When a TXT file
  is opened, each non-empty newline becomes one subtitle line. Taption estimates
  each segment duration from the line's character count using the desktop app's
  learned/observed average characters-per-second or characters-per-hour timing
  profile, then lays the lines out sequentially as provisional subtitles.
- Resolved owner decisions (2026-07-09):
  - This is a **video-free script/narration draft** flow; generated subtitles
    always start at `00:00:00.000`.
  - Blank lines are ignored in the first slice; they do not create subtitle
    pauses or gap segments.
  - The v1 timing profile is language-specific, starting with Korean and
    English. Desktop-learned language averages are the source of truth when
    available.
  - Initial fallback seed values when no learned profile is available:
    Korean = `6.0 chars/sec`, min `1.2s`, max `6.5s`; English =
    `13.0 chars/sec`, min `1.2s`, max `7.0s`. Treat these as provisional
    defaults to tune after desktop-profile evidence.
- Scope guard: this is a queue item only; do not implement until explicitly
  selected. Do not expand to PDF, DOCX, Markdown, screenplay formats, OCR, or
  AI rewriting in the first slice.
- Next implementation:
  1. Define a `ScriptTextImport` policy that reads UTF-8/plain-text `.txt`,
     preserves line order, ignores blank lines, and normalizes text with existing
     subtitle text policy.
  2. Add a timing estimator that converts normalized line length into duration
     using the desktop AI Subtitle Studio learned Korean/English
     reading/narration speed averages; if no learned profile is available, use
     the explicit language fallback profile and mark the generated timing as
     provisional.
  3. Generate `SubtitleSegment` rows from the TXT lines, starting from the chosen
     `00:00:00.000` anchor, with language-specific minimum/maximum duration
     clamps and frame-accurate rounding.
  4. Load the result through the existing subtitle import/editor pipeline so it
     behaves like editable subtitles and can later feed a narration-recording
     workflow.
- Acceptance:
  - Opening a TXT file with N non-empty lines creates N editable subtitle
    segments in the same order.
  - Segment durations scale with character count and are deterministic under a
    fixed timing profile.
  - Generated subtitles are clearly treated as provisional timing, not as
    speech-recognition proof.
  - Existing SRT/video/project import behavior is unchanged.
- Owner files:
  - `ios/Taption/Core/Common/Files/PairedFileResolver.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Import.swift`
  - `ios/Taption/UI/Release/ContentViewModel+ImportBatch.swift`
  - `ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift`
  - `ios/Taption/Core/Common/Models/SubtitleSegment.swift`
  - `ios/Taption/Core/Release/Subtitles/SubtitleTextPolicy.swift`

### `nle-project-compatibility-and-multiclip-editing`

- Goal: keep Taption moving toward a video-editing program with multiclip,
  package/export compatibility, and commercial edit affordances.
- Source state: local Taption package/FCPXML gates, staged trim policy,
  `VideoTimelinePanels` preview-only drag/commit-only trim wiring, and
  tap-to-arm iPad proof have landed.
- **NLE 호환 저장/열기 근본 계획 — FCPXML 허브 전략 (2026-07-08, deep-research + 리포지토리 코드맵 종합).**
  오너 목표: 클립 상태(클립 개수 / 각 클립 시작·끝 / 컷·분할 지점 / 순서)와 자막을 저장해
  VLLO·파이널컷(FCPXML)·루마퓨전에서 바로 열리게. 리서치 결론: **공식 문서화된 교환 포맷은
  FCPXML 하나뿐**이므로 이를 상호운용 허브로 삼는다(FCP 네이티브·편집가능 자막, 루마퓨전은 FCPXML
  import로 클립상태 전달). 이미 있는 코드: `FinalCutProjectExport`(FCPXML v1.10 손수 빌드) +
  `LumaProjectExport`(`.lfarchive`/`.lfpackage` 역공학) + `.aissproj`(멀티클립 진실:
  `AISSProjectMappedClip` timeline/source in-out + `AISSProjectCutBoundary`).
  - **핵심 갭(주 작업)**: 현 `FinalCutProjectExport`/`LumaProjectExport`는 **자막 + 단일 비디오
    참조만** 직렬화하고 **멀티클립 컷/트림 타임라인을 안 내보냄**. 클립 진실
    (`[AISSProjectMappedClip]` + `AISSProjectCutBoundary`)은 메모리·`.aissproj`엔 있으나 FCPXML/Luma
    출력에 미매핑 → 이 매핑이 신규 작업의 본체.
  - **타깃 실현성(리서치 검증)**:
    - **파이널컷(FCPXML)** = 완전 가능. `asset-clip`의 `offset`(부모 타임라인 위치)/`start`(소스 in)/
      `duration`(길이)/`lane`, 그리고 `gap`으로 클립 개수·in/out·순서·컷 표현. 시간은 rational `N/Ds`
      (`fcpxml>resources>format>frameDuration` 기준, 예 `1001/30000s`). 자막은 편집가능
      `title`+`text`+`text-style`(현재 이미 그렇게 출력).
    - **루마퓨전** = FCPXML import로 클립상태(트랙/순서/in-out/컷/속도/오디오레벨) 전달됨. 단 루마의
      FCPXML **export**는 타이틀을 래스터화(편집불가) — import 방향은 별개지만 자막은 래스터될 수
      있음. 네이티브 `.lfpackage`는 **비문서 독점 포맷**(zip 내부에 편집+미디어 전체) → 역공학
      유지(이미 있음)하되 버전 취약·법적 회색 → user-owned 샘플 게이트 유지.
    - **VLLO** = **프로젝트 교환 경로 없음**(비문서 독점, import 미지원) → 리서치상 네이티브 호환
      불가. 대체: 렌더 완료 비디오 + SRT 사이드카. 오너 기대치 조정 필요(네이티브 "바로 열기"는
      VLLO에서 불가).
  - **Phase 1 (본체) — FCPXML 멀티클립 spine**: `FinalCutProjectExport.makeXML`을 확장해
    `[AISSProjectMappedClip]`을 다중 `asset-clip`(+`gap`)으로 매핑. `timelineStartFrame`→`offset`,
    `sourceStartFrame`→`start`, `(sourceEnd-sourceStart)`→`duration`, `order`→spine 순서,
    트랙→`lane`. 소스별 `asset` 리소스 declare. `AISSProjectCutBoundary`/split lineage(동일 소스
    연속 구간 인접 클립)=컷 포인트로 자연 표현. 자막 `title` 유지. **가드**: FCPX는 ≤3프레임 전환
    거부(4프레임 미만 드롭); 비-30fps 소스는 소스 fps로 frameDuration 산출. 버전 핀 1.10 유지(호환
    넓힘 필요시 1.9, 최신 기능시 1.11 검토).
  - **Phase 2 — FCPXML import(왕복)**: FCPXML `spine` 파싱 →
    `[AISSProjectMappedClip]`+`[SubtitleSegment]` 복원해 FCP/루마 export한 FCPXML을 Taption에서 열기.
    참조: OpenFCPXMLKit(parse/DTD 1.5–1.14) 단 **실험적·AI개발·비활성** caveat → 참조로만, 기존
    손수-파싱 스타일 확장 권장. 왕복 손실 리포트 필드는 기존 설계문서 준수.
  - **Phase 3 — 자막 교환 폭**: SRT + `.taption.json` 사이드카(스타일/화자, FCPXML이 못 담는 것)
    유지 = 범용 대체. 갭: WebVTT/TTML 없음 → 필요시 VTT export 추가(SubtitleKit 참조: SRT full/VTT
    partial).
  - **Phase 4 — 루마퓨전**: 기존 `LumaProjectExport`(SpryTrack/SpryClip)에 멀티클립 클립(클립당
    SpryClip) 확장 + 자막 injection 유지. 독점·버전취약 → user-owned 샘플 게이트 + 손실 리포트
    필수. 클립상태 우선 경로는 FCPXML import 권장.
  - **Phase 5 — VLLO**: 네이티브 교환 불가 확정 → 렌더 비디오 + SRT 전달로 대체, 오너 기대치 문서화.
  - **OSS 참조(라이선스/주의)**: fcpxml-subtitle-generator(MIT, FCPXML 1.11, title 자막) ·
    srt_fcpxml_converter(SRT↔FCPXML, FCP-authored 템플릿 title 프로토타입 방식) · OpenFCPXMLKit(Swift,
    DTD 1.5–1.14 검증, 실험적·비활성 caveat) · OpenTimelineIO(컷 순서/길이 교환, C++/Python adapter —
    장기 옵션) · SubtitleKit(SRT full/VTT partial). FCPXML DTD는 Apple 공식(안전), `.lfpackage`/VLLO는
    독점(법적 회색 — 역공학은 user-owned 샘플/오너 승인 하에만).
  - **검증(기존 자산 재사용)**: `ios/Scripts/write_nle_project_compatibility_report.py` + fixture +
    round-trip loss-report(`clip_order_status`/`clip_boundary_status`/`caption_timing_status`/
    `round_trip_loss_count`) 확장, Apple DTD 검증, 프레임정확 왕복, 실제 FCP/루마 열기(오너/device 레인).
  - **리서치 확정(2026-07-08 deep-research 완료, 102에이전트·25클레임 중 24확인·1반증)**: 위 계획 전부
    검증됨. 델타 2건: (a) **합법성**(오너 질문) — 파일 포맷 역공학은 그 자체로는 대체로 합법(미국 DTSA
    18 U.S.C. §1839(6)(B)이 역공학을 "improper means"에서 제외). 실제 제약은 계약(EULA/NDA)·DMCA §1201·
    저작권/특허이며 협상된 NDA가 mass-market EULA 조항보다 집행력 강함 → 기존 `LumaProjectExport` 역공학
    경로는 "법적 회색"보다는 대체로 허용 범위(단 LumaFusion EULA 확인 + user-owned 샘플 관행 유지, 법률
    자문 아님·US 기준). (b) **VLLO** — 공식 FAQ상 프로젝트 파일 import/export 기능 자체가 없고 렌더 영상만
    export(1차출처 정황, 검증 클레임 0) → 네이티브 상호운용 사실상 불가 재확인, 대체=영상+SRT. 참고:
    FCPXML은 편집가능 `<title>` 외 폐쇄자막용 `<caption>`(CEA-608/ITT)도 별도 존재; FCPXML은 활발히
    버전됨(현행 ~1.11–1.14)이라 생성기는 검증 대상 버전에 핀 고정 필수. 반증 1건: fcpxml-subtitle-generator가
    "1.11 타깃·자막트랙 직접 import"라는 주장은 0-3 반증(참조 시 검증 필요). 전체 리포트: 워크플로 결과
    `wf_c3abe2aa-6e1`(FCPXML DTD·`asset-clip`/`title` 구조, OpenFCPXMLKit/srt_fcpxml_converter, LumaFusion
    `.lfpackage` zip·FCPXML export 래스터화, VLLO 부재, 합법성 출처 포함).
  - **Phase 1 구현 작업 상세 (다음 착수분, device-free 선행 → Dex 배선/열기검증)**:
    a. `FinalCutProjectExport.makeXML`에 멀티클립 입력 추가 — 현재 `[SubtitleSegment]`+단일 video만 받는
       시그니처에 `clips: [AISSProjectMappedClip]` 파라미터 추가. **빈 배열이면 기존 단일 `asset-clip`/`gap`
       spine로 폴백**(무회귀 보장, 기존 골든 유지).
    b. 소스 asset dedup — 동일 `sourceURL`당 `asset` 리소스 1개(+공유 `format`), 안정적 resource id 발급.
    c. spine 빌드 — `order` 정렬 clips → 각 `asset-clip`: `offset`=`timelineStartFrame`→rational,
       `start`=`sourceStartFrame`→rational, `duration`=`(sourceEndFrame-sourceStartFrame)`→rational,
       `ref`=asset id, `name`=`displayName`. 클립 사이 공백은 `gap`(required duration). 트랙 index>0은 `lane`.
    d. 시간 변환 — frame→rational `N/Ds`는 기존 `FinalCutProjectTimebase` 재사용, **소스 fps 기준**(비-30fps
       안전). 컷/분할 지점은 인접 `asset-clip` 경계로 자연 표현(별도 element 불필요).
    e. 자막 — 기존 `title` 생성 유지하되 멀티클립 spine 위 lane에 안착(자막 lane vs 클립 lane 분리).
    f. **가드** — FCPX ≤3프레임 전환 드롭(전환 최소 4프레임), 루트 `version="1.10"` 핀 유지.
    g. 검증 — 순수 XML 함수 + `FinalCutProjectExportTests` 멀티클립 케이스(클립수/offset/start/duration/gap/
       순서/lane 골든) + `xmllint` DTD 검증(`write_nle_project_compatibility_report.py` 확장). Dex: 실제
       FCP/루마 import 열기 육안. import(왕복)은 Phase 2 별도.
    ✅ **코어 랜딩(device-free)**: `FinalCutProjectExport.makeXML(clips:)` — `FinalCutProjectExportClip`
       입력 → 다중 `asset-clip`(offset/start/duration) 프라이머리 스토리라인 + 홀 구간 `gap` + 자막을
       포함 spine 요소에 parent-relative offset으로 앵커. 소스 asset dedup(a1/a2..). 빈 clips=기존 단일
       경로 byte-identical(무회귀). 테스트 3(멀티클립 앵커·gap 홀·빈clips 회귀) + 산출 XML well-formed
       `xmllint` 검증. **잔여(Dex)**: `ContentViewModel+ExportThirdParty`에서 프로젝트 `[AISSProjectMappedClip]`
       → `[FinalCutProjectExportClip]` 매핑 배선 + 실제 FCP/루마 열기 육안(단, **export 검증 빌드 확정 후** 배선).
  - Owner files(기존): `ios/Taption/Core/Beta/Export/FinalCutProjectExport.swift`(본체 확장),
    `ios/Taption/Core/Beta/Export/LumaProjectExport.swift`,
    `ios/Taption/Core/Common/Project/AISSProjectFieldMapping.swift`(`AISSProjectMappedClip`),
    `ios/Taption/Core/Common/Project/NLEMulticlipTimelinePlanner.swift`(split lineage),
    `ios/Taption/Core/Common/Project/AISSProjectReader.swift`(`AISSProjectCutBoundary`),
    `ios/Taption/UI/Beta/ContentViewModel+ExportThirdParty.swift`,
    `docs/nle_engine/NLE_PROJECT_COMPATIBILITY_GATE_DESIGN_20260704.md`,
    `ios/Scripts/*nle_project_compatibility*`.
- Next implementation:
  1. Attempt LumaFusion `.lfpackage` and VLLO native compatibility only from
     official docs, vendor permission, or accepted user-owned samples.
  2. Capture batched connected-iPad proof for visible multiclip controls,
     unified waveform/clip movement, subtitle slice after clip gestures,
     video-player top-right `X`, and clip-delete route.
  3. Finish staged trim device proof: gray inactive, armed, yellow preview,
     drag-end commit, accessibility, touch-to-photon, and no extra publish
     fan-out. Keep this aligned with retained/input proof.
- Acceptance:
  - physical iPad route proof for each visible multiclip/staged edit route;
    simulator/local compatibility reports alone cannot close the item.
- Owner files:
  - `ios/Taption/UI/Release/VideoTimelinePanels.swift`
  - `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
  - `ios/Taption/UX/Release/NLEClipTrimStagedInteractionPolicy.swift`
  - `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift`
  - `ios/Taption/Core/Common/Project/*`
  - `ios/Scripts/*nle*`

### `native-project-format-migrate-to-fcpxml`

- Owner decision (2026-07-09): make **FCPXML the app's native project file
  format**, replacing the current `.aissproj` JSON project document as the
  on-disk source of truth. **No backward compatibility with existing project
  files is required** — this is a clean hard-cut, so no `.aissproj` reader,
  migrator, or dual-format fallback needs to be kept.
- Relationship to `nle-project-compatibility-and-multiclip-editing`: that item
  treats FCPXML as an **export/interop** target beside the native `.aissproj`.
  This item is the stronger move — FCPXML *becomes* the native format, so its
  Phase 1 (multiclip spine mapping) and Phase 2 (FCPXML parse/import) become
  the primary **save** and **open** paths, not interop niceties. Reuse that
  work; do not duplicate the mapping design. If this item is adopted, the other
  item's `.aissproj`-centric framing should be folded into it.
- Why FCPXML is the right native format: it is the only officially documented
  NLE interchange format (Apple DTD), so a Taption project opens directly in
  Final Cut and imports into LumaFusion with clip state intact, while still
  round-tripping back into Taption. Choosing it as native removes the
  "two sources of truth" (`.aissproj` vs exported FCPXML) drift risk entirely.
- **Cut boundaries live in FCPXML natively — no separate cut storage**
  (owner clarification 2026-07-09). FCPXML already expresses cuts through the
  `spine`: a confirmed/exact cut is a real `asset-clip` boundary (adjacency of
  two clips of the same source, or a clip/`gap` edge). So on **save** the
  confirmed cut points become spine clip boundaries, and on **open** cuts are
  read straight back from the spine. This **replaces** the `.aissproj`
  `cutBoundaries` array — we do not persist cut positions anywhere else.
  - Detected-but-unconfirmed cuts (`provisionalCutBoundaries`) and detector
    provenance (`AISSProjectCutBoundary.kind`/`source`/`detector`/`status`)
    are analysis hints the VAD/visual detector re-derives on demand, not
    project truth. Recompute them on open (or optionally cache in the edit
    environment file to skip a rescan); do not treat them as saved state.
- **Everything else FCPXML can't hold = "edit status" → a separate environment
  file** (owner wording: `edit status는 별도 환경 파일`). FCPXML natively
  expresses assets/formats, the clip spine (count / in-out / order / cuts),
  `lane`s, rational source-fps frame time, editable `title`+`text` subtitles,
  and `marker`/`chapter-marker`. It does NOT carry Taption-only editor state,
  and a DTD-valid FCPXML rejects unknown elements, so this cannot be smuggled
  into arbitrary tags. From `AISSProjectDocument`, the app-only fields that go
  to the environment file are: `editorState` (last playhead, selected NLE clip
  id, `VideoCanvasDisplaySettings`, subtitle storage mode), subtitle segment
  signatures / STT track provenance (`sttExternalTracks`), photo-library media
  identity (`ph://` identifiers, `mediaSource=photos_direct`), and VAD/waveform
  settings. (Note: cut boundaries are NOT here — they are in the FCPXML spine.)
- **Resolved storage strategy: FCPXML (project truth) + paired edit-environment
  file.**
  1. The `.fcpxml` (or `.fcpxmld` bundle) is the project truth and holds
     everything an NLE understands: clip spine **with cuts**,
     subtitles-as-`title`, markers, source-fps frame timing.
  2. A paired edit-environment file (e.g. `.taption.json`, same basename /
     bundle) holds only app-only edit status: editor state, STT/subtitle
     signatures, photo-library identity, VAD settings. No cut positions.
  3. On **open**: parse the FCPXML for clip + **cut** + subtitle + marker
     truth; if the environment file is present, restore full Taption edit
     status; if absent (project came from Final Cut / LumaFusion), open with
     best-effort defaults and mark edit status as reset. On **save**: always
     write both.
  4. Media resolution: FCPXML `asset src` gets a best-effort file URL for
     third-party apps; the environment file carries the `ph://` photo-library
     identifier and security-scoped bookmark so Taption's own reopen restores
     the exact source (the device log shows real projects load via
     `photos_direct` with a photo-library identifier, so file-URL-only refs
     would fail our own restore).
- Hard constraints to carry over (already established in the interop item):
  frame-accurate rational time from **source fps** (log sample was 59.94 fps,
  not 30), FCPX rejects `<3`-frame transitions (drop sub-4-frame), pin the
  FCPXML version (start at the existing `1.10`; revisit 1.9 for wider
  compatibility or 1.11+ for newer features only with validation), and never
  emit invalid/unknown DTD elements.
- Next implementation:
  1. Promote FCPXML build (`FinalCutProjectExport.makeXML`, extended per the
     interop item's Phase 1 multiclip spine) into the project **save** path;
     confirmed cut points are emitted as spine clip boundaries. Make `.fcpxml`
     + edit-environment file the written project artifact and register the
     document type. Retire `.aissproj` writing (no dual-write).
  2. Promote FCPXML parse (interop Phase 2) into the project **open** path;
     reconstruct `[AISSProjectMappedClip]` + cut points + `[SubtitleSegment]` +
     markers from the spine, then layer edit-environment state on top.
     Delete/retire the `.aissproj` reader path once open works (no migration
     required per owner).
  3. Define and version the edit-environment file schema for the app-only
     fields enumerated above (editor state, STT/subtitle signatures,
     photo-library identity, VAD settings — no cut positions); make
     missing-environment-file open graceful.
  4. Round-trip proof: Taption save → reopen in Taption (lossless for cuts +
     edit status) and open-in-Final-Cut / import-in-LumaFusion (clip + cut +
     subtitle state intact), including a non-30-fps clip.
- Acceptance:
  - A newly saved project is a DTD-valid FCPXML that opens in Final Cut with
    correct clip count/order/in-out, cut points, and editable subtitle titles,
    and reopens in Taption with full edit status via the environment file — all
    frame-accurate at source fps. `.aissproj` is no longer written or required
    to open a project.
- Validation (reuse existing assets): extend
  `ios/Scripts/write_nle_project_compatibility_report.py` + fixtures +
  round-trip loss report (`clip_order_status` / `clip_boundary_status` /
  `caption_timing_status` / `round_trip_loss_count`) to cover the
  native-save/native-open round trip and Apple DTD validation; connected-iPad
  open/save proof owned by Dex/owner device lane.
- Owner files:
  - `ios/Taption/Core/Beta/Export/FinalCutProjectExport.swift` (save path)
  - `ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift` (write/open
    routing hard-cut to FCPXML + sidecar)
  - `ios/Taption/Core/Common/Project/AISSProjectReader.swift` (replace JSON
    read with FCPXML parse → mapped-clip/subtitle reconstruction)
  - `ios/Taption/Core/Common/Project/AISSProjectFieldMapping.swift`
    (`AISSProjectMappedClip` ↔ `asset-clip`)
  - `ios/Taption/Core/Common/Project/NLEMulticlipTimelinePlanner.swift`
    (split lineage → cut points)
  - `ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift`,
    `ios/Taption/UI/Beta/ContentViewModel+ExportThirdParty.swift`
  - new edit-environment file schema (app-only edit status; co-located with
    the above)
  - `docs/nle_engine/NLE_PROJECT_COMPATIBILITY_GATE_DESIGN_20260704.md`
    (record the native-format decision + edit-environment schema)
  - `ios/Scripts/*nle_project_compatibility*`

### `clip-trim-editing-and-subtitle-clip-relative-sync`

- Owner scope decision (2026-07-09): for now the app is limited to **clip length
  adjustment (trim) + cut editing + subtitles**, and the storage/output target
  is **FCPXML save & export**. Add/delete clips already work; the missing NLE
  piece is **clip length adjustment (trim)**. When a clip grows/shrinks, we must
  define how the subtitles attached to that clip re-sync. Owner intuition: store
  each subtitle as a **per-clip relative coordinate** so it moves with the clip
  — this item verifies that against FCPXML structure and specifies the exact
  behavior.
- **Research conclusion — owner's per-clip relative model MATCHES FCPXML's
  connected/anchored-clip model, with one trim caveat.**
  - FCPXML attribute semantics (verified): `offset` = an element's position in
    its **parent/containing timeline** (default `0s`); `start` = the source
    in-point **relative to the resource**; `duration` = clip length; `lane` =
    the anchor lane relative to the parent (`0` = contained inside the parent,
    non-zero = a connected/anchored clip above/below it).
  - So nesting a `<title>` (subtitle) **inside** its owning `<asset-clip>` on a
    non-zero `lane` makes the title's `offset` measured in **that clip's local
    timeline** — i.e., a per-clip relative coordinate exactly as the owner
    described. On **move / reorder / ripple**, the anchored subtitle travels
    with its clip automatically. ✅
  - **Trim caveat (the important part):** FCPXML anchors a connected clip by its
    **parent-local offset**, NOT by the underlying **source frame**. If you trim
    a clip's head (increase its `start`), the anchored title keeps the same
    offset-in-clip and therefore ends up over a **different source frame** —
    the subtitle would drift off the words it belongs to. Our product semantic
    is "subtitle stays glued to the spoken content (source frame)", so trim
    cannot be a pure FCPXML pass-through; the app must **recompute** the
    subtitle's clip-local offset on every trim.
- **Design (source-frame-anchored, clip-relative on export):**
  1. Internally store each subtitle by **(a) its source frame** (which spoken
     words) **+ (b) the owning clip id**, not by an absolute timeline position.
     The owning clip is the one whose source in/out range contains the
     subtitle's source frame.
  2. Timeline position is always **derived**:
     `timelineFrame = clip.offset + (subtitle.sourceFrame − clip.start)`.
     On move/trim/split, positions recompute from this formula — the subtitle
     never stores a stale absolute position.
  3. On **trim** (ripple, v1): clip `start`/`duration` change; each owned
     subtitle's source-frame stays fixed, its clip-local offset is recomputed as
     `subtitle.sourceFrame − clip.start`. A subtitle that now **straddles** the
     new in/out boundary is **clipped to the boundary** (its overhanging end is
     shortened to the clip edge); a subtitle fully outside the new range has zero
     remaining length and is not emitted (resolved decision 1 below).
  4. **FCPXML export shape**: emit each subtitle `<title>` **nested inside its
     owning `<asset-clip>`** with `offset = subtitle.sourceFrame − clip.start`
     (parent-local), `duration = subtitle length`, on a fixed subtitle `lane`.
     This is the per-clip relative coordinate on disk, so FCP/round-trip keep
     the subtitle attached to its clip. (Current `FinalCutProjectExport` nests
     titles in the clip but computes `offset` from the sequence-absolute frame,
     which is only correct when the clip sits at `offset 0s`; this must change
     to clip-local offset for the multiclip/trim case.)
  5. Frame-accurate at **source fps** (rational `N/Ds`), consistent with the
     `native-project-format-migrate-to-fcpxml` item. This item is the editing +
     subtitle-sync behavior; that item is the file format. Keep them aligned.
- **Resolved owner decisions (2026-07-09):**
  1. **Out-of-range on trim = clip to the boundary.** A subtitle straddling the
     new in/out edge is shortened to the clip edge; one fully outside the range
     is not emitted. (Not drop-whole, not hide-preserve.)
  2. **One-clip ownership + split at cut.** Each subtitle belongs to exactly one
     clip (the clip whose source in/out range contains the subtitle's start
     frame). A subtitle spanning a cut boundary is **split at the cut** into two
     subtitles, each owned by its side's clip. This matches the FCPXML
     anchored-clip model 1:1 (each `<title>` nested in exactly one `<asset-clip>`).
  3. **v1 trim mode = ripple trim only.** Change a clip's in/out; downstream
     clips shift to close the gap. Roll / slip / slide are out of v1 scope
     (revisit later; they add multi-clip re-sync complexity).
- Acceptance:
  - Trimming a clip re-syncs its subtitles to the correct source frames
    (subtitle stays on the same words), FCPXML export nests each subtitle in its
    owning clip with clip-local `offset`, and a Taption→FCP→Taption round trip
    keeps every subtitle attached to the right clip at the right source frame,
    frame-accurate at source fps including non-30-fps clips.
- Owner files:
  - `ios/Taption/UX/Release/NLEClipTrimStagedInteractionPolicy.swift` (trim
    interaction)
  - `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift` (apply trim +
    re-sync subtitles)
  - `ios/Taption/Core/Common/Project/NLEMulticlipTimelinePlanner.swift`
    (clip/source-frame math, split lineage)
  - `ios/Taption/Core/Common/Project/AISSProjectFieldMapping.swift`
    (`AISSProjectMappedClip` source in/out)
  - `ios/Taption/Core/Common/Models/SubtitleSegment.swift` (source-frame +
    owning-clip anchoring)
  - `ios/Taption/Core/Beta/Export/FinalCutProjectExport.swift` (title nested in
    owning clip with clip-local offset)
  - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift` (snap to cut points)
- Research sources: Apple FCPXML Reference / DTD (offset/start/duration/lane
  semantics), fcp.cafe "Demystifying Final Cut Pro XMLs" (connected clips
  anchored to primary storyline), allenday fcpxml-structure gist
  (offset = relative to containing spine, start = relative to the resource).

### `commercial-editor-verified-architecture-adoption`

- Owner directive (2026-07-10): find the structures commercial tools and open
  source actually use for (A) edit-mode stutter/responsiveness, (B) cut-boundary
  detection that misses nothing at precision `+10`, and (C) commercial-grade
  clip trim — and **adopt those structures**. This item is the verified
  adoption plan; each track lists what is proven, from where, and how it maps
  onto our lanes.
- Research provenance: deep-research run `wf_9b46c6af-47e` (2026-07-10, 105
  agents; 23 claims confirmed 3-0/2-1, 2 refuted 0-3; primary sources = Apple
  docs/WWDC, Zed/GPUI shipping code, Shotcut master source, TransNetV2/AutoShot/
  OmniShotCut papers + official repos, Kdenlive GitLab).
- **Honesty note on "상용 100%"**: no claims about LumaFusion / CapCut / DaVinci
  iPad / Procreate *internals* survived verification (closed source — their
  internals are not public). What IS verified and adoptable 100% is (a) Apple's
  own prescribed input/render architecture (the one those apps build on), (b)
  shipped open-source NLE mechanics (Shotcut), and (c) MIT-licensed SOTA
  detection models. The plan below adopts those verbatim.

#### Track A — 편집모드 버벅임 제거: verified anti-jank recipe

All six structures are verified from primary sources and compose into one
pipeline. Slices 1-4 execute inside the existing
`nle-render-engine-restructure-retained-surfaces` /
`touch-latency-procreate-class-input-pipeline` lanes (do NOT open a duplicate
lane; this item is their architecture spec). Slices 5-6 are new.

1. **Input mailbox (Apple-prescribed, WWDC16 220)**: never draw in touch
   handlers — copy touch data out of `UITouch` into our own model, mark dirty
   (`setNeedsDisplay` / `MTKView.enableSetNeedsDisplay` + `isPaused=true`), let
   the render callback draw once per refresh. This is the accumulate-then-render
   structure that bypasses per-touch SwiftUI observation churn. (Our existing
   input-mailbox source work matches this — keep, and finish device proof.)
2. **Coalesced touches (`UIEvent.coalescedTouches(for:)`)**: digitizer scans at
   2x display refresh on 60Hz-display iPads (Pencil 240Hz); reading only the
   main touch in `touchesMoved` silently drops up to half the samples → choppy
   drag/trim. Consume coalesced samples in the timeline drag/trim/scrub paths.
3. **Predicted touches (`UIEvent.predictedTouches(for:)`)**: render predictions
   speculatively, treat as temporary, discard on each new real event, never
   commit to the model — requires the drag model to separate committed vs
   provisional samples. Cuts perceived latency on drag/trim handles.
4. **GPU-resident timeline surfaces (Kdenlive lesson, medium confidence 2-1)**:
   Kdenlive's profiled QML-timeline jank was CPU-image→GPU-texture upload, not
   drawing. Keep waveform/thumbnail/static-text surfaces resident as textures;
   never re-upload CPU images during scroll/zoom. (Our C116/C119/C122 surface
   caches already point this way — this is the external confirmation.)
5. **NEW — CAMetalDisplayLink frame pacing (iPadOS 17+, Apple)**: Apple's
   purpose-built pacing API for ProMotion — init against the timeline's
   `CAMetalLayer`, use `preferredFrameRateRange`/`preferredFrameLatency`.
   Applies when/if the retained spine lands on a Metal layer; non-Metal paths
   keep `CADisplayLink` (Apple's own guidance).
6. **NEW — VRR keep-warm render policy (Zed/GPUI, shipped)**: on
   variable-refresh displays, present a drawable every frame **and keep
   rendering ~1s after the last input event** so the panel never downclocks
   mid-interaction (Zed engages it at ≥60 input events/sec over 100ms).
   Caveat: verified on macOS; iPadOS behavior unproven → implement behind a
   flag + measure on device before default-on.
- Acceptance (Track A): edit-mode drag/trim/scrub on a 300+ segment project
  holds target frame pacing on device with flag-off/on paired proof (existing
  `analyze_reactive_body_reeval_cost.py` + frame-time lanes); coalesced/
  predicted-touch consumption visible in input traces.

#### Track B — 컷 경계 최대 재현율 (+10 = "놓치지 않는" 모드)

Local code gaps (verified in `VideoCutBoundaryBackgroundDetector.swift`) that
cap recall today, and the verified fix pipeline:

- Gap 1 — **`maximumCoarseSampleCount = 1200` defeats the +10 slider on long
  videos**: a 12.4-min clip gets ~0.62s effective sampling even at +10 (slider
  target 0.245s). Cuts between samples are structurally missed.
- Gap 2 — **AVAssetImageGenerator per-seek sampling** makes dense scanning
  expensive (why the cap exists). Replace the coarse pass with **AVAssetReader
  sequential decode at tiny resolution** — the verified SOTA detector operates
  at 48×27, proving frame-exhaustive scanning at trivial per-frame cost is the
  correct structure.
- Gap 3 — **global histogram/luma/edge features miss same-scene jump cuts**
  (talking-head/vlog — our main content). This is exactly where learned
  detectors win.
- Gap 4 — **NMS `minimumDistanceFrames = max(12, fps×0.45)` merges fast cuts**
  closer than ~0.45s even at +10.
- Verified pipeline to adopt:
  1. **Two-pass over-detect-then-verify** (research-confirmed necessity: recall
     failures concentrate in gradual transitions — 54% of misses vs 30%
     prevalence; even 2026 SOTA recall is 0.859 on hard content, TransNetV2
     0.735). At +10: frame-exhaustive AVAssetReader pass with lowered accept
     thresholds (over-detect), then our existing exact-frame verifier
     (histogram/luma/edge + audio `audio_confirmed` path from R6) prunes false
     positives. A veto must stay non-terminal (R6 rule).
  2. **Dedicated gradual-transition (fade/dissolve) handling**: current
     `isGradualFade` *rejects* fades; at +10 a fade/dissolve should emit a cut
     at the transition midpoint instead of being dropped (over-detect pass
     flags a candidate range; verifier picks the center frame).
  3. **Scale NMS with precision**: at +10 drop `minimumDistanceFrames` to
     ~0.1s-equivalent so fast cuts survive; keep 0.45s at default.
  4. **TransNet V2 CoreML spike (gated)**: MIT-licensed, near-SOTA (F1 77.9
     ClipShots / 96.2 BBC; within 0.004 Range-F1 of May-2026 SOTA on BBC),
     input 48×27 × 100-frame windows, single `threshold=0.5` decode dial =
     direct recall knob (lower it → over-detect, then verify; very low θ can
     merge adjacent transitions into one run → verifier must split runs).
     **Refuted claim guard (0-3): a ready PyTorch→CoreML conversion path does
     NOT exist** — 3D dilated convs on ANE are unproven. This is a spike with a
     go/no-go gate (convert → parity test → device latency/energy per minute),
     not a committed dependency. Energy/heat budget per
     `DeviceResourceManager` tiers.
  5. AutoShot (MIT) only matters if we target short-form vertical UGC (+4.2 F1
     there, ~1pt elsewhere) — note for later, not v1.
- Acceptance (Track B): on a fixture set including talking-head jump cuts,
  fast cuts (<0.45s apart), and fades: `+10` finds 100% of human-labeled cut
  boundaries (recall 1.0, precision may drop — that is the contract), default
  level keeps current precision; scan time for a 12-min clip stays within the
  current progress-UI budget on device.

#### Track C — 상용 트림 구조: verified pieces + honest gap

- Verified and adoptable now (Shotcut master, GPL → **pattern only,
  clean-room**, no code port):
  1. **Edge scrub / drag auto-scroll**: 25ms repeating timer gated on pointer
     <50px from viewport edge, stepping playhead/contentX a fixed unit per tick;
     pointer-to-time seek = `(contentX + x) / scaleFactor`. Simple, shipped,
     fits our trackpad drag.
  2. **Broadcast per-track snapping**: dragged clip's edges checked per-track
     (own clips + origin + markers + playhead), no precomputed global snap
     index — shipped-adequate at NLE scale. Maps onto
     `SubtitleBoundarySnapping`/ruler cut-boundary snap targets.
- **Evidence gap (verification collapsed)**: ripple/roll/slip/slide command
  models, OTIO editAlgorithm semantics, trim-preview and undo architecture
  produced no surviving claims this run. Do NOT invent "commercial structure"
  here. Our own `clip-trim-editing-and-subtitle-clip-relative-sync` item already
  fixes the time model from Apple primary docs (FCPXML spine, ripple-only v1);
  proceed on that. If deeper command-model grounding is wanted before
  implementation, run a dedicated follow-up research pass (OTIO
  `editAlgorithm.h` Apache-2.0 is the candidate reference).
- License guardrails (verified): TransNetV2 / AutoShot / OmniShotCut = MIT
  (adoptable; TransNetV2 *weights* trained on research datasets = separate
  diligence before shipping). Shotcut / Kdenlive = GPL (study patterns,
  clean-room reimplement, never port code — AGENTS boundary). Apple docs/WWDC
  and Zed blog patterns = freely implementable.
- Owner files:
  - Track A: `ios/Taption/UX/Release/*` input mailbox/touch policy owners,
    `ios/Taption/UI/Release/TimelineViewportCanvas.swift`,
    `ios/Taption/UI/Release/VideoTimelinePanels.swift` (+ retained-spine lane
    files in `nle-render-engine-restructure-retained-surfaces`)
  - Track B: `ios/Taption/Core/Release/Media/VideoCutBoundaryBackgroundDetector.swift`
    (reader-based coarse pass, gradual handling, NMS scaling),
    `ios/Taption/Core/Release/Media/AudioSpeechRegionExtractor.swift` (audio
    ensemble), new CoreML spike target under `ios/Taption/Core/Release/Media/`,
    `ios/Taption/Core/Common/Utilities/DeviceResourceManager.swift` (tier gates)
  - Track C: `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`,
    `ios/Taption/UX/Release/NLEClipTrimStagedInteractionPolicy.swift`,
    `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift`
- Cross-references (no duplicate lanes): Track A ⊂ items
  `nle-render-engine-restructure-retained-surfaces` +
  `touch-latency-procreate-class-input-pipeline`; Track B extends
  `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment` and the
  클립 분석 precise detector; Track C feeds
  `clip-trim-editing-and-subtitle-clip-relative-sync`.

### `ipad-portrait-refinement-and-iphone-support`

- Goal: include iPhone in the Release target while preserving iPad landscape and
  portrait edit modes.
- Next implementation:
  1. Change the Release target path to include iPhone.
  2. Prove compact-width layout, safe-area/keyboard flow, touch targets,
     low-memory Recognition/AVPlayer behavior, and low-end phone performance.
- Acceptance:
  - connected low-end iPhone proof before public release confidence.
- Owner files:
  - `ios/Taption/Core/Common/Utilities/TaptionOrientationPolicy.swift`
  - `ios/Taption/Core/Common/Utilities/DeviceResourceManager.swift`
  - `ios/Taption/UI/Release/Pad/*`
  - `ios/Taption/UI/Release/Phone/*`
  - `docs/project_reference/COMPATIBLE_DEVICES.md`

### `high-tier-stt1-stt2-vad-ensemble`

- Goal: add hidden/internal high-tier STT2 regional models and STT/VAD/RNNoise
  ensemble behavior without regressing the single-model default path.
- Source state: STT2 regional model catalog and fail-closed audits exist.
- Next implementation:
  1. Build separate STT2 model list/download surface.
  2. Add app-language-aware STT2 selection planning for Korean/German and
     fallback locales.
  3. Keep all catalog entries fail-closed until license, checksum, byte size,
     runtime compatibility, privacy wording, quality, and connected-device
     performance proof pass.
- Acceptance:
  - update `docs/validation_evidence/whisper_ensemble_mode_proof.json` only
    after internal proof and owner enablement are recorded.
- Owner files:
  - `docs/speech_stt/STT2_REGIONAL_MODEL_CATALOG.json`
  - `ios/Taption/Core/Release/Speech/Whisper/*`
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`
  - `ios/Scripts/*stt*`

### `rnnoise-audio-noise-reduction`

- Goal: add reviewed RNNoise source/model processing as a hidden/internal
  enhancement path, later feeding high-tier ensemble behavior.
- Next implementation:
  1. Replace test-target prototype with reviewed source/model wrapper.
  2. Preserve shared-cache manifest contract with duration/sample drift bounds.
  3. Add low-end iPad/iPhone CPU, memory, thermal, battery, Recognition latency,
     and playback/edit responsiveness proof before any user-visible UI.
  4. Resolve model artifact license/provenance or replace the model artifact.
- Acceptance:
  - hidden/internal proof first; no user-visible route until provenance,
    performance, privacy/App Review, and artifact evidence pass.
- Owner files:
  - `ios/Taption/Core/Release/Audio/*`
  - `ios/Taption/Core/Release/Speech/Whisper/*`
  - `ios/Scripts/*rnnoise*`
  - `docs/validation_evidence/*rnnoise*`

### `editor-mode-bug-batch-20260708`

- 출처: 오너 iPad 육안 + 로그 `TaptionLogs-20260708-154125.txt` → 01.00.71(128) 로그
  `TaptionLogs20260708222802.txt`까지 반영. 실행은 아래 **배치 단위(한 번에 수행)**로 묶는다.
- ✅ 이관 완료(`complete_action_item.md` 2026-07-08): #4 경계 이중 하이라이트, 플레이헤드 알약 진단
  rail→gap band, **#3+#8**(자막위젯 폭·경계이동 키보드 hide, Dex `8362d04b`), **편집모드 reset 로그
  폭주 수정 + exit 라우팅 계측**(`69dbc3d`+`593a3d7`), `timeline-movement-fanout-reduction-perf`
  전 슬라이스(S1/A4·S2·S3). 각 항목의 잔여 device 확인은 아래 배치 B로 흡수.
- ✅ 이관 완료(`complete_action_item.md` 2026-07-09, source): **#1**(landscape 재생메뉴 중앙 기본 +
  좌측만 이동, `min(landscapeEditingMainPlaybackHalfWidth, controlMinX)` + `EditorFrameLayoutTests`
  전용 회귀), **#2**(편집모드 터치위젯/트랙패드 드래그 키보드 유지 = KPD-053 `isKeyboardRetentionActive`
  보존판정 가드; 글로벌 캔버스 스크럽·트랙패드 드래그 동일 stale-release 경로 커버). 잔여 device 시각
  proof는 아래 배치 B로 흡수.

- **배치 A — Dex device-visual 구현 (남은 소스 수정 1건, 배치 B와 같이)**:
  1. **#5 편집모드 플레이헤드 알약 핸들 안 나옴**:
     `TimelineViewportCanvas` `showsPlayheadMarker`/`PlayheadVisualState` 편집모드 분기 활성.
     (01.00.71 로그에 placement sample 발행 = 렌더 정황 → 실기기 화면으로 확정.)
     ※ blind 수치 변경은 레이아웃 파손 위험(UI 관찰 원칙) → 실기기 화면 관찰 후 착수.
  → 완료 후 검증은 배치 B 세션에 합류.

- **배치 B — connected-iPad 단일 세션 proof (기기 1회 세션으로 전부, Dex/오너)**:
  같은 프로젝트(세그먼트 300+)로 한 세션에서 순서대로:
  1. **#6 저줌 perf paired proof**: `AISS_NLE_REACTIVE_BODY_TRACE=1`로 flag-off/on 4종
     (`AISS_NLE_TEXT_FOCUS_LOD`/`_STATIC_SURFACE_TRANSFORM`/`_LOW_ZOOM_LOD`/`_SEGMENT_SURFACE_LAYER`)
     0% 줌 드래그 측정(`analyze_reactive_body_reeval_cost.py`) + 시각 parity. 상세 측정포인트는
     `nle-render-engine-restructure-retained-surfaces` seam 목록. ledger 가드레일: 시뮬레이터 무효,
     proof 전 default-on 금지.
  2. **S1/A4 stale-render 확인**: 선택/드래그/스크럽/화이트모드 전환 시 자막 트랙 시각 상태 정상.
  3. **편집모드 렉 체감**: reset 로그폭주 수정 후 터치패드 왕복 드래그 —
     `input_subtitle_boundary_handle` reset이 실제 인터랙션 후에만 소수 발생 + 렉 개선.
  4. **#3/#8 시각 확인**: 키보드 표시 시 자막위젯 미덮임 + `<<`/`>>` 후 키보드 hide 1회 동작.
  5. **"튕김" 재현 분류**: 재현 시 `exit_request_routed`의 `source`/`seconds_since_last_explicit_seek`로
     오터치(작은 값 + editor_bottom_menu_exit) vs 라우팅 버그(예상 밖 source) 확정.
  6. 배치 A 항목(#1/#2/#5) 시각 확인.

- **배치 C — 측정 후 후속 (배치 B 결과로 게이트, 순서 미정)**:
  - **#7 편집모드 비디오 위젯 `ㄴ` 리사이즈 입력 지연** [perf/debug, KPD]: `editor_layout_l_handle_drag`,
    `keyboardEditingFrames`/landscape frame 재계산, resize fan-out, SwiftUI publish 수 분리 계측 →
    값 게이트/leaf 격리/drag coalescing 중 최소 조치. proof 전 완료 표기 금지.
  - #6 임계 튜닝(coalesceBelowWidth/activation/half-span/minWidth) + parity 갭(merge-preview fill 색·
    화이트모드 즉시반영 config 재raster 의존) — 배치 B 측정이 유의미할 때만.
  - "튕김"이 오터치로 확정되면: 드래그 직후 Exit grace/히트타깃 조정 — **오너 UX 결정 필요**.

## Validation-Only / Release Queue

These are not counted as development items unless a proof run fails and opens a
new source fix.

- `manual-vad-menu-and-explicit-speech-region-detection`: source is complete.
  Remaining proof: connected-iPad visual proof that media open does not auto-run
  VAD, the bottom `VAD` popup starts detection only after confirmation, and VAD
  overlays stay synchronized after physical multiclip edits.
- `commercial-nle-editing-ux-adoption`: candidates 1-7, marker persistence,
  context menu, F7/split-frame policy, and related source slices are landed.
  Remaining proof: candidate-specific connected-iPad drag/trim/ripple behavior,
  now tracked under `nle-project-compatibility-and-multiclip-editing`.
- `app-store-closeout`: account-side App Store text, metadata, privacy,
  screenshots, review notes, support URL, paid pricing, and future version
  validation. This is owner/account release work.
- `connected-ipad-taption-uitests-validation-harness`: harness exists; use it
  whenever it can exercise a device-gated path. Do not substitute simulator
  proof for physical touch, real external keyboard, or owner feel checks.
- `photos-album-project-reopen-video-restore-regression`: closed by owner
  device confirmation. Optional hygiene proof may run
  `Scripts/run_photos_project_reopen_log_gate.sh` if the exact project is
  reopened again, but lack of that optional log does not reopen the item.

## Owner Decision / Deferred Intake

- Clean-room SRT sidecar + original-video passthrough export remains deferred.
  Promotion requires owner request, AVAssetExportSession passthrough feasibility,
  codec/container fallback policy, and UX proof.
- **자막영상 export 성능 (오너 지시 fix 2건 + 추가 레버, 로그 근거)**:
  - 랜딩(PR #7, device 검증 대기): fix #1 자막전용 `SubtitleVideoExportRenderer` CVPixelBuffer
    재사용(per-frame memset+full-frame blit → 콘텐츠 런당 1회, 비트 동일); fix #2 번인
    `BurnedSubtitleVideoExportRenderer` CoreImage 프레임별 활성-cue 합성(CALayer 폭탄 제거).
    빌드 수정: CIFilter factory 라벨 `withAsset:`→`with:`(구 빌드 컴파일 에러로 fix 미탑재였음).
  - 로그 `TaptionLogs20260709074238`(01.00.71 = **fix 미포함 구빌드**): 3840×368 자막전용,
    **45,644 프레임**, 2회 모두 취소(110s/17s 후 = 느려서 포기, 크래시 아님). → **다음 단계 = PR #7
    빌드로 재측정**(fix #1 실효 확인).
  - **VFR sparse-append 구현됨 (PR #7, 오너 승인 후 랜딩, device 검증 대기)**: 자막전용은 내용이 컷
    경계에서만 바뀌므로 `renderSync`가 프레임마다 append하던 것을 **콘텐츠 변경 시에만 append**하도록
    게이트(`lastAppendedSignature`) + 루프 후 마지막 프레임 1회 강제 append로 총 길이 고정. 45,644 →
    ~콘텐츠 런 수(수백)로 인코더/append 작업 수십 배 감소. 출력은 **가변 프레임레이트(VFR)** — 오너가
    사용자 파일 VFR 허용 결정함. **device 검증 필요**: (a) 출력 총 길이 = 소스 길이(±1프레임), (b) 컷
    타이밍 정확, (c) 재생/외부앱 열기 정상, (d) 실측 속도 개선. 문제 시 대안=CFR 유지 + overlay
    fps/해상도 하향.
- AV1 current-path 정책(고정): 현재 AV1 release path는 direct original-AV1 editor playback이 아니라 AV1 detection → HEVC compatibility transcode → native AVPlayer editing이다.
  Direct original-AV1 editor playback은 별도 future gate이며, 활성 문서에 direct-AV1 계약으로
  기술하지 않는다(`audit_av1_current_path.py` 가드).
- Proprietary/undocumented native project formats remain unproven until official
  docs, vendor permission, or owner-provided samples exist.
- Default-on/cutover for any retained-engine path remains closed until current
  device proof passes and Dex opens a coordination window.

## Change History

- 2026-07-09 (KPD): Moved `editor-mode-bug-batch-20260708` 배치 A #1 (landscape
  playback menu center-default / left-only shift) and #2 (edit-mode drag keyboard
  retention) to `complete_action_item.md` as source-complete. #1 was already
  landed with `min(landscapeEditingMainPlaybackHalfWidth, controlMinX)` +
  `EditorFrameLayoutTests` regression; #2 is closed by the KPD-053
  `isKeyboardRetentionActive` preservation-predicate guard (same stale-release
  seam as the owner-reported canvas-scrub keyboard loss). Batch A now has one
  source item left (#5 playhead pill handle, device-visual). Device-visual proof
  for #1/#2 stays in Batch B.
- 2026-07-09: Added `R6. Device-log evidence` to
  `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment` — real iPad
  log `TaptionLogs-20260709-074238.txt` shows all 7 detected cut candidates
  rejected by `same_scene_veto` (visual-only confirmation), so audio-confirmed
  boundary path is now a fix, not just a design idea.
- 2026-07-09: Added new item
  `native-project-format-migrate-to-fcpxml` (Group E) — owner decision to make
  FCPXML the native project format (cuts stored natively in the FCPXML spine,
  edit status in a separate environment file, no `.aissproj` back-compat).
  Refined per owner: cut positions live in the spine (not a sidecar); only
  app-only edit status goes to the environment file.
- 2026-07-09: Synced ACTION_ITEMS-only changes to GitHub (this file committed
  and pushed alone; unrelated dirty worktree files left untouched).
- 2026-07-09: Established ownership & sync protocol (see Operating Rules →
  "Ownership & sync protocol"). Owner's ACTION_ITEMS session is the sole writer
  of this file; KPD main dev chat uses a pull model (git pull + read this
  Change History tail each cycle). No cross-session messaging or handoff-file
  hop required for ACTION_ITEMS sync.
- 2026-07-09: Added new item `clip-trim-editing-and-subtitle-clip-relative-sync`
  (Group E). Scoped app to clip trim + cut edit + subtitles with FCPXML
  save/export. Research verified owner's per-clip relative-coordinate idea maps
  to FCPXML connected/anchored-clip nesting (title inside asset-clip,
  offset=parent-local), with the trim caveat that FCPXML anchors by parent-local
  offset not source frame → app must recompute subtitle clip-local offset from
  its source frame on every trim. Item lists 3 open owner decisions (out-of-range
  subtitle handling, one-clip ownership / boundary split, trim modes in scope).
- 2026-07-09: Resolved the 3 open decisions on
  `clip-trim-editing-and-subtitle-clip-relative-sync`: (1) subtitle straddling a
  trimmed edge is clipped to the boundary (fully-outside = not emitted); (2)
  one-clip ownership with split-at-cut for boundary-spanning subtitles; (3) v1
  trim mode = ripple trim only (roll/slip/slide deferred).
- 2026-07-09: Reprioritized Development Order (owner). Promoted the FCPXML/editing
  track to the top (1. nle-project-compatibility-and-multiclip-editing, 2.
  native-project-format-migrate-to-fcpxml, 3.
  clip-trim-editing-and-subtitle-clip-relative-sync, 4. manual-vad cut boundary),
  reflecting the current product goal (FCPXML save/export; app scoped to clip
  trim + cut editing + subtitles). Count 12→15 (two new FCPXML items now slotted;
  performance-spine device proof demoted to a parallel lane). Bug batch listed
  separately.
- 2026-07-09: Added `docs/planning_queue/MAIN_CHAT_SYNC.md` (owner ACTION_ITEMS
  session is sole writer) as the KPD main dev chat's start prompt — current goal,
  priority 1-4, and clip-trim/subtitle decisions. Added a pointer memo at the top
  of Live Development Queue so the main chat reads that file first each cycle.
- 2026-07-10: Added new item `commercial-editor-verified-architecture-adoption`
  as Development Order #5 (count 15→16) from deep-research run `wf_9b46c6af-47e`
  (105 agents, 23 confirmed / 2 refuted). Track A: six verified anti-jank
  structures (Apple input mailbox / coalesced+predicted touches /
  CAMetalDisplayLink pacing / VRR keep-warm / GPU-resident surfaces) mapped onto
  existing perf lanes. Track B: max-recall +10 cut-detection plan — local code
  gaps confirmed (1200-sample cap defeats slider on long videos, seek-based
  sampling, same-scene jump-cut blindness, 0.45s NMS) + two-pass
  over-detect-then-verify, gradual-transition midpoint emission, NMS scaling,
  gated TransNet V2 CoreML spike (MIT; ready CoreML path REFUTED 0-3 → spike
  gate). Track C: Shotcut scrub/snapping patterns verified (GPL → clean-room);
  ripple/roll command-model evidence collapsed in verification → proceed on our
  own clip-trim item, optional follow-up pass. Also promoted `storage-cleanup-
  backlog` from handoff KPD-070 (model-cleanup UI [owner approval] + E5RT cache
  investigation) as a gated backlog line.
