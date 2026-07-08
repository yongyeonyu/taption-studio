DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T141855Z-cpd
TIMESTAMP=2026-07-06T14:21:18Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T141855Z-cpd.json

역할: 크피디
범위: commercial-grade touch latency architecture action item
읽은 파일:
- `AGENTS.md`, `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md` (`nle-render-engine-restructure-retained-surfaces`, `touch-latency-procreate-class-input-pipeline`)
- `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift` (1672줄 중 핵심 경로)
- `ios/Taption/UX/Release/TimelineInteractionState.swift`
- `ios/Taption/UX/Release/TimelineViewportState.swift` (offset 모델 확인)
- `ios/Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift` (offset 확인)

결론:
대표님 체감 터치 지연의 본질은 제스처 인식기 문제가 아니라 **touch-to-photon(터치→화면) 지연**이고, 그 원인은 이미 `nle-render-engine-restructure-retained-surfaces`가 진단한 것과 동일합니다(immediate-mode SwiftUI/Canvas 재평가 + 다중 CADisplayLink + `@Published` fan-out). 즉 두 action item은 이미 슬라이스 6에서 명시적으로 연결되어 있어서(슬라이스 6 산출물 = 터치 item의 물리 UITouch 증거) **새 병렬 아키텍처 item을 만드는 건 중복**입니다. 다만 현재 계획대로면 터치 반응성은 슬라이스 1~5(특히 subtitle-track rewrite)가 끝나야 개선되는데, 이게 대표님 즉시 통증이므로 **입력→시각 경로만 먼저 떼어내는 fast-path 서브슬라이스를 슬라이스 6 안에서 조기 착수 항목으로 승격**하는 것을 권고합니다. Radical rewrite 자체는 이미 승인/스코프되어 있고, 여기서 추가할 건 "순서 조정 + 코얼레스드/예측 터치를 실제 시각 업데이트에 소비" 두 가지입니다.

findings:
1. (overlap) 터치 item의 owner file `TimelineTrackpadTouchSurface.swift`가 이미 렌더엔진 슬라이스 6 스코프 안에 있고, 슬라이스 6 텍스트가 "coalesced/predicted touches 확장 + vsync 정렬 + FrameInput mailbox + `TimelineDragPreviewClock` 삭제 + os_signpost touch-to-photon 캡처 → 이게 터치 item을 막는 물리 two-finger UITouch 증거를 생성"이라고 명시. **두 item은 이미 한 축이며 별도 재작성 item 불필요.**
2. (구조적 근원) 현재 raw UITouch는 잘 받고 있으나, `refreshTouchPoints`→`onTouchPointsChanged`(`@Binding touchPoints`)와 `onPanChanged`/`onPlayheadDragChanged` 콜백이 모두 **SwiftUI body 재평가 + Canvas 재래스터**로 흘러가고, 제스처 틱이 `TimelineInteractionStateStore`의 `@Published`로 fan-out됩니다(`.offset` 기반 뷰포트, `TimelineViewportState`가 `requestedContentOffsetX`로 재레이아웃). 그래서 UITouch를 아무리 빨리 받아도 반응 단위가 "layer transform"이 아니라 "tree diff + 재래스터"라 상용 NLE 수준 반응이 원천적으로 안 됩니다 → 렌더엔진 item 근원과 동일.
3. (독립적 저비용 win) `event.coalescedTouches`/`predictedTouches`는 **오직 진단 카운트와 two-finger `projectedTwoFingerSample`에만 사용**되고(라인 1306-1326, 1605-1611), single-finger pan/playhead drag 시각 업데이트는 raw `touch.location(in:)`(activeTouches)만 사용합니다. 즉 vsync 사이에 들어온 코얼레스드 중간샘플을 버리고, 예측 터치로 드래그 끝점을 앞당기지도 않습니다. 다운스트림 시각이 layer transform이 되면(슬라이스 6) pan/playhead 경로에 코얼레스드 catch-up + predicted lead 적용은 체감 지연을 크게 줄이는 값싼 독립 개선입니다.
4. (순서 리스크) `TimelineDragPreviewClock` 삭제와 FrameInput mailbox는 슬라이스 6인데, 슬라이스 6은 "may land earlier"라고만 되어 있어 실제로는 subtitle-track(슬라이스 5, 최고 parity 리스크)에 밀릴 수 있음. 터치 반응이 대표님 immediate pain이라면 이 순서가 통증 해소를 지연시킴.
5. (측정 게이트 부재) 현재 진단은 `touch_move_to_visual_p50/p95`, `touch_down_to_first_preview`까지는 잡지만, **터치 하드웨어 타임스탬프 → CADisplayLink 프레젠트(photon)** 구간의 os_signpost interval은 아직 코드에 없음. go/no-go 게이트를 걸려면 이 계측이 선행되어야 하며, 이는 슬라이스 6 텍스트가 요구하는 항목과 일치.

defer:
- Metal/`CAMetalLayer` 백엔드(렌더엔진 phase-3): 측정된 병목이 CPU라 지금 불필요, 그대로 보류 유지.
- subtitle-track pooled CALayer(슬라이스 5) 자체 재작성: parity 리스크 최고이므로 fast-path와 분리 유지. fast-path는 playhead/뷰포트/드래그프리뷰 레이어만 먼저.
- 실제 물리 two-finger UITouch closure 증거: 여전히 connected-iPad 실측 필요, 이번 read-only review 범위 밖.

제안 ACTION_ITEMS 문구(덱스 검토용, 신규 서브슬라이스로 슬라이스 6을 승격/재배치):
> Slice 6a (input fast-path, 슬라이스 5보다 먼저 착수 가능): 터치 지연은 gesture-only 패치가 아니라 touch-to-photon 경로 문제로 취급한다. (a) 착수 전 go/no-go 게이트로 UITouch 하드웨어 타임스탬프→CADisplayLink present os_signpost interval 계측을 먼저 추가하고 dense/detail 드로잉이 실제 기여자임을 증명한다. (b) playhead·뷰포트 offset·drag preview 시각 업데이트를 SwiftUI `@Published`/`.offset` 재레이아웃에서 분리해 단일 `TimelineRenderClock`/`FrameInput` mailbox → 리테인드 CALayer transform으로 라우팅한다(`TimelineDragPreviewClock` 삭제는 두 번 device pass 후). (c) pan/playhead 경로에서 `coalescedTouches`를 중간 catch-up 샘플로, `predictedTouches`를 드래그 리드로 실제 소비한다(현재 진단 카운트/two-finger projection에만 사용). (d) hit-test를 정렬된 `TimelineSnapshot` 배열 이진탐색으로 이동. (e) pixel parity 필수, visible UI/UX 변경 없음.

게이트/오너 분배(초안):
- Dex 확인: (i) 착수 전 touch-to-photon os_signpost 계측이 go/no-go 게이트로 먼저 통과, (ii) slice-6a device proof(동일 clip·gesture·cache·tier로 fast-path on/off, playhead drag + two-finger slice의 touch-to-photon p95 개선 + 시각 parity), (iii) `TimelineDragPreviewClock` 삭제는 연속 2회 device pass 후.
- Dex owner: slice-6a 구현/삭제/device proof 전체.
- Jammini(보조1): coalesced/predicted 적용 지점과 desktop 소스앱(`ai_subtitle_studio` timeline paint) 대비 file-scoped 감사.
- Jammini(보조2): FrameInput mailbox + snapshot 이진탐색 hit-test 테스트 계획(순수 policy struct verbatim 포팅 검증).
- 크피디: touch surface publish 경로(`refreshTouchPoints`/`onTouchPointsChanged`)와 hit-test snapshot 경계, coalesced/predicted 소비 지점의 file-scoped review(모델 mutation 없음·parity 경계 확인).
- device proof: connected iPad — playhead drag + same-direction two-finger slice의 touch-to-photon p95 및 physical UITouch(`touch_event_source=ui_touch`) 증거(터치 item 물리 blocker와 동시 충족).
- release proof: slice-6a가 연속 2회 device pass 하기 전엔 none.

덱스 확인 포인트:
1. 신규 별도 item을 만들지 말고 위 문구를 `nle-render-engine-restructure-retained-surfaces`의 슬라이스 6을 "6a input fast-path(슬라이스 5보다 선행 가능)"로 승격/재배치하는 형태로 반영할지 판정 필요(채택/수정채택/보류/폐기).
2. finding #3(coalesced/predicted를 pan/playhead 시각 업데이트에 실제 소비)은 다운스트림이 layer transform이 될 때만 의미 있음 — SwiftUI publish 경로가 남아 있는 동안 단독 적용 시 오히려 재평가 부하만 늘 수 있으니 6a와 반드시 묶어서 진행할지 확인.
3. wrapper-minimization 지침상 `FrameInput`/mailbox 신규 타입은 deletion-manifest 필요 — slice-6a에서 삭제 대상은 `TimelineDragPreviewClock`(+ 관련 테스트/게이트)로 명시하면 지침 충족.
4. 이 리뷰는 read-only이며 dirty worktree/파일 미수정, 물리 two-finger UITouch closure 증거는 여전히 미확보(별도 device 세션 필요).
