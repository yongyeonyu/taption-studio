DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T143007Z-cpd
TIMESTAMP=2026-07-06T14:32:37Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T143007Z-cpd.json

역할: 크피디
범위: commercial cut-edit clip length staged activation action item (read-only review)

읽은 파일:
- `AGENTS.md`
- `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md` (Current Context, Live Order, item 1 `nle-render-engine-restructure-retained-surfaces`, item 5 `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`, item 10 `nle-project-compatibility-and-multiclip-editing`)
- `ios/Taption/UI/Release/SegmentTimelineBlockView+Gestures.swift` (arrow/長press 상태)
- `ios/Taption/UI/Release/TimelineDiamondHandleView.swift` (isSelected/isHovered/isTouchActive/isReleaseGraceActive visualState)
- `ios/Taption/UI/Release/SubtitleFrameTrackView.swift` (SubtitleSegmentMoveInsertionCursorView yellow drag cursor)
- `ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift` (purple silence regions)
- `ios/Taption/UX/Release/SubtitleBoundaryDragging.swift` (SubtitleBoundaryDragSession / TimelineDragSession / DragContext / SelectionActionState)

---

## 결론 (conclusion first)

**신규 top-level live item으로 만들지 말 것을 권고합니다.** 이건 독립 기능이 아니라 이미 라이브 중인 세 항목의 교차점에 놓인 **UX 상호작용 어포던스(3-state affordance)**입니다. 두 갈래로 나눠 붙이는 게 맞습니다:

1. **의미/범위(semantics)** — 어떤 clip이 length/trim 어포던스를 갖고 arm 게이팅이 어떻게 되는지 = **item 10 `nle-project-compatibility-and-multiclip-editing` 아래 UX sub-gate**로 둔다. (item 5의 ruler triangle-handle drag 모델과 상호작용 언어를 통일해야 함.)
2. **구현/시각(visuals)** — gray/purple/yellow 상태 자체 = **item 1 retained-engine의 selection/highlight layer에 대한 구현 종속(dependency)**으로 기록하고, item 1 slice 5(subtitle-track pooled CALayer) / slice 6a(input fast-path)가 착지한 **뒤에** 구현한다.

핵심 근거: item 1 target end-state가 명시적으로 "selection/highlight = single layer mutation (obsoletes the C110/C111 bus)"이고, wrapper/helper minimization directive가 "timeline surface에 새 `@Published`/`@StateObject` cache 금지 (grep CI gate)"를 강제합니다. 지금 SwiftUI `@State` 기반 3-state 컬러 머신을 timeline surface에 새로 얹으면, 그건 엔진 teardown이 곧바로 뜯어내야 할 deletion debt가 되고 directive 위반입니다. 그래서 **지금 착수 금지, 종속 게이트로 예약**이 안전합니다.

## findings

1. **상태 모델은 이미 절반 존재함, 새로 만들 필요 낮음.** `TimelineDiamondHandleView`가 `isSelected/isHovered/isTouchActive/isReleaseGraceActive/isInteractionActive`를 갖고, `SubtitleBoundaryDragging.swift`에 `TimelineDragSession`(enum) + `SubtitleBoundaryDragSession` + `SubtitleSegmentSelectionActionState`가 있습니다. "inactive → armed → editing" 3-state는 별도 새 owner를 만들기보다 **이 interaction-state 계층(gesture policy struct)에 하나의 owner로** 얹는 게 맞습니다. 뷰마다 색 상태를 흩뿌리면 안 됩니다.

2. **컬러 팔레트가 기존 시맨틱과 부분 충돌.**
   - `yellow` — 이미 `SubtitleSegmentMoveInsertionCursorView`가 move/drag 커서에 사용 → "drag turns yellow" 요청과 **일치**, 재사용 자연스러움.
   - `gray` — waveform regular/selected fill에 사용 → "inactive gray"와 **일치**.
   - `purple` — `SubtitleGlobalCanvasView`의 **silence region 배경/스트로크에 이미 사용 중** → "activated = purple"은 fullscreen global canvas에서 silence purple과 **시각적 모호성 충돌** 위험. armed 상태 색은 owner 결정 필요(아래 defer).

3. **arm 단계는 모델 mutation 0이어야 함 (Taption 반복 invariant).** "tap arrow to activate(arm)"는 clip length를 절대 바꾸면 안 되고, 오직 drag만 commit. commit은 visual ack 뒤로 debounce, undo/history도 debounce. 이건 item 3/4/6a 전반에 걸린 "no model mutation before commit, paint-only" 규칙과 동일 선상입니다.

4. **touch-latency/render-engine와의 충돌 지점.** arm→edit 전환의 시각 피드백은 **새 CADisplayLink나 `@Published` publisher를 만들면 안 됩니다.** slice 6a 이후엔 단일 `TimelineRenderClock`/`FrameInput` mailbox + retained CALayer transform으로 흘려야 합니다(item 1 slice 6a acceptance: "no increase in SwiftUI publish/fan-out counters"). slice 6a 이전에 프로토타이핑한다면 반드시 launch-resolved flag 뒤 + deletion-manifest 등재.

5. **item 5(ruler triangle handle)와 상호작용 언어 통일 필요.** item 5가 이미 "triangle handles above the ruler, drag-to-adjust, long-press → delete, magnetic snapping"을 소유합니다. clip length 어포던스가 별개 handle 문법을 새로 만들면 유저는 두 개의 경쟁 handle 언어를 배우게 됩니다. arm-arrow + drag 모델은 item 5의 handle/snap 모델과 **한 어휘로 수렴**시켜야 합니다.

6. **arrow 어포던스도 이미 있음.** `SilencePlayheadInlineArrowView` / `SubtitleBoundaryArrowShape` / `SubtitleBoundaryArrowLayoutPolicy`가 존재. "tap arrow to activate"의 arrow는 **신규 shape가 아니라 이 기존 arrow 자산 재사용/확장**으로 접근 권고.

7. **subtitle-segment length vs NLE-clip length는 owner가 다름.** 자막 세그먼트 길이 편집은 `SubtitleBoundaryDragging`/`SubtitleFrameTrackView` 계열, NLE clip 길이는 `ContentViewModel+NLEMulticlip`/multiclip 계열. 요청의 "clip length"가 둘 중 무엇(또는 둘 다)인지 스코프를 먼저 못박아야 owner 파일이 갈립니다.

## UX/accessibility 우려

- **색 단독 상태 신호는 접근성 실패.** gray/purple/yellow만으로 상태를 전달하면 색각이상·VoiceOver 사용자에게 무의미. 반드시 (a) shape/handle 형태 변화(기존 diamond/arrow 활용) + (b) VoiceOver가 armed/editing 상태를 announce. item 5의 "VoiceOver/accessibility elements preserved" 경계와 동일 기준 적용.
- **사용자 노출 문구는 English 유지** (arm/편집 관련 라벨, VoiceOver 문자열 포함). AGENTS/cooperation hard boundary.
- **armed 상태가 우발적으로 걸리면 안 됨** — arm은 명시적 arrow tap으로만, scrub/pan 중 오탐 arm 금지(item 5 hysteresis/debounce 교훈과 동일).
- **arm→editing 전환이 팝(visible pop) 없이** 이뤄져야(dense aggregate promote-to-detail no-pop 규칙과 같은 선상).

## proof gates (권고)

1. focused planner/state test: `inactive → armed → editing → commit` 전이, **armed 단계가 clip length 모델을 mutate하지 않음** 단언.
2. frame-semantics parity: trim commit이 올바른 프레임에서, `timeline_sec == timeline_frame / source_fps`, non-30fps clip 포함(item 5와 동일 drift 방지).
3. connected-iPad visual proof: 세 상태(gray/purple/yellow) 실제 표시 + arm tap ack와 drag visual ack의 touch-to-photon p95 (SwiftUI publish/fan-out 카운터 증가 없음).
4. accessibility proof: VoiceOver가 armed/editing을 색 독립적으로 announce.
5. release proof: device behavior proof 닫히기 전 없음, TestFlight task 없음.

## defer

- **armed 상태 컬러 최종 결정 = owner UI/UX 결정(보류).** 특히 purple은 silence region과 충돌하므로 사용자 승인 필요. visible UI 변경은 owner 명시 요청 항목만 수행(AGENTS 20행, cooperation hard boundary).
- **스코프 확정 = owner.** subtitle-segment length인지 NLE-clip length인지(또는 둘 다)에 따라 owner 파일·item 귀속(5 vs 10)이 달라짐.
- **구현 착수 시점 = item 1 slice 5/6a 착지 이후.** 그 전엔 종속 게이트로만 기록, 조기 착수는 deletion debt.

## 덱스 확인 포인트

1. 이 어포던스를 **item 10 UX sub-gate + item 1 retained-selection 종속**으로 이중 등재하는 방향에 동의하는지 (신규 top-level 반대).
2. 요청의 "clip length"가 **자막 세그먼트 길이**인지 **NLE 멀티클립 길이**인지 owner에게 스코프 확정 요청할지.
3. armed 색상: purple이 silence region purple과 충돌 — **다른 색으로 갈지 / owner에게 팔레트 결정을 올릴지** (yellow=drag, gray=inactive는 기존과 일치라 유지 권고).
4. arm/handle 어휘를 **item 5 triangle-handle + snapping 모델과 통일**시키는 것을 전제 조건으로 걸지.
5. slice 6a 이전 프로토타이핑을 허용할지, 아니면 slice 5/6a 착지 전까지 문서 게이트로만 둘지.

(파일 미수정, dirty worktree 보존, 새 timer/watcher 없음.)
