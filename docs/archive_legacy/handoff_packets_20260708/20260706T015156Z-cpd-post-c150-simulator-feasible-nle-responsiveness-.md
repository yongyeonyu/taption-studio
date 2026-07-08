DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T015156Z-cpd
TIMESTAMP=2026-07-06T01:54:57Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T015156Z-cpd.json

역할: 크피디
범위: post-C150 simulator-feasible NLE responsiveness next slice

읽은 파일:
- `AGENTS.md`
- `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md`
- `ios/Taption/Core/Common/Project/NLEMulticlipTimelinePlanner.swift`
- `ios/Taption/UI/Release/ContentViewModel.swift` (nleTimelineClips didSet)
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift` (publishLivePlaybackPosition / syncSelectedNLEClipWithPlaybackFrame)
- `ios/Taption/UI/Release/EditorCanvasView+Actions.swift` (selectPlayheadSyncedNLEClipIfNeeded)
- `ios/Taption/UI/Release/TimelinePlayheadOverlayComponents.swift` (playheadClipSliceTarget)
- syncedClipID/clipStripBlocks 호출자 grep (WaveformPanelView, SubtitleGlobalCanvasSnapshot 포함)

결론:
- **추천 1건: C151 — `NLEMulticlipTimelinePlanner.syncedClipID` playhead/재생 hot path에 memoized ordered-clip index를 도입.** 후보 4개 중 효과/위험 대비 최선이다.
- 근거: `syncedClipID(at:in:)`(planner 346–361)은 `nleTimelineClips`를 매 호출마다 `.filter{video}.sorted{start/end/id}` 후 선형 스캔한다. 이 함수는 (a) 재생 중 `publishLivePlaybackPosition`→`syncSelectedNLEClipWithPlaybackFrame`에서 프레임 publish마다, (b) 스크럽/렌더 중 playhead overlay `playheadClipSliceTarget`에서 body 평가마다(여기에 더해 `splittableClipID`→`splittingClip` 배열 재생성까지) 호출된다. 그런데 clip 순서는 오직 편집 시에만 바뀐다. 즉 편집 시 1회 만들면 될 정렬/필터를 재생·스크럽 tick마다 재계산하는 순수 낭비다.
- 위험이 낮은 이유: 무효화 훅이 이미 존재한다 — `ContentViewModel.nleTimelineClips` `didSet`(170–176)이 `!= oldValue`일 때만 `invalidateTimelineCache(...)`를 부른다. 여기에 ordered-index 캐시를 얹으면 되고, 정렬 tie-break 규칙만 1:1로 보존하면 관측 가능한 동작 변화가 0이다(순수 성능/allocation churn 감소).
- C149(global-canvas geometry cache)·C150(waveform render-signature dedup)과 데이터/코드 경로가 겹치지 않는다. 이건 clip-selection 계획 경로다.
- 시뮬레이터/소스만으로 완결 검증 가능: planner는 `nonisolated` 순수 static → deterministic unit test로 캐시 결과 == 현재 `syncedClipID` 결과를 boundary/gap/exact-end/멀티트랙/편집후 케이스로 못박을 수 있다. iPad 물리 proof 불필요.

왜 나머지 후보를 버렸는가(비교):
- **TimelineViewportCanvas/render-clock publisher coalescing**: 잠재 효과는 더 클 수 있으나 timing/publish semantics를 건드려 위험이 높고, C107b playback publish coalescing·boundary publish reducer·C148 24Hz render-clock과 개념적 중복 위험이 크다. `TimelineViewportCanvas.swift`는 AGENTS.md "건드리지 말아야 할 영역"이다.
- **dense SwiftUI primitive reduction**: `TimelineViewportCanvas`/`TimelineSubtitleSegmentVisuals`가 do-not-touch이고 UI 가시 변경 위험, C113/C114/C121/C124 primitive 작업과 중복. 저위험 slice로 부적합.
- **앱 실행/자막 생성 구조개선**: 범위가 넓어 "작은 focused slice" 계약과 어긋남.

findings:
- `NLEMulticlipTimelinePlanner.syncedClipID(at:in:)` (346–361): 매 호출 filter+sort. 편집 불변 데이터에 대한 per-tick 재계산.
- `syncedClipID` 정렬식이 `orderedClips`(1061)·`timelineSort`(1082)와 사실상 중복된 인라인 비교식이다 — index 도입 시 하나의 정렬 predicate로 통합 가능(추가 dedup 이득).
- `playheadClipSliceTarget`(overlay, 406–419)는 `syncedClipID` + `splittableClipID`(splittingClip 배열 재생성)를 함께 돌려 스크럽 시 tick당 비용이 재생 경로보다 더 무겁다.
- 무효화 인프라 존재: `nleTimelineClips.didSet`(170–176) → 캐시 홈으로 그대로 사용 가능.

false-confidence risks (필수 확인):
1. **다중 호출자·독립 복제본**: `syncedClipID`는 ContentViewModel/EditorCanvasView뿐 아니라 `WaveformPanelView.swift:380`, 그리고 `SubtitleGlobalCanvasSnapshot.swift:345`의 **별도 private 복제 구현**에서도 쓰인다. ViewModel 한 곳에만 캐시를 넣으면 다른 struct는 여전히 비캐시 경로 → "전역 최적화됐다"는 착각 금지. 첫 slice는 planner-level 결과 불변만 보장하고, 캐시 적용 범위를 명시적으로 좁혀 보고할 것.
2. **tie-break 동치성**: 현재 반환식은 `범위 포함 clip 우선, 없으면 timelineEndFrame == frame인 마지막 clip`(360)이다. 정렬 순서(start→end→id)와 이 fallback을 index로 옮길 때 1프레임/경계에서 다른 clip을 고르면 재생 중 잘못된 clip 하이라이트/선택으로 새 회귀가 된다. 반드시 완전 동치 테스트로 못박기.
3. **무효화 누락**: `didSet` `!= oldValue` 가드에 의존하므로, 동일-값 재대입이나 didSet을 우회하는 경로가 생기면 stale index → 재생 중 오선택. Equatable 비교가 clip 정렬 결정 필드(start/end/track/id)를 모두 포함하는지 확인.
4. **효과 과장 금지**: multiclip clip 수는 보통 2–20개라 절대 시간 이득은 작다. 이건 per-frame allocation/sort churn 감소이지 사용자 체감 "큰 속도 점프"가 아니다. ACTION_ITEMS #6의 retained CALayer/Metal 아이디어가 여전히 "큰 점프"용이다. 측정 게이트 없이 "빨라졌다"로 닫지 말 것.
5. **source-space/timeline-space 불변 무관**: 이 slice는 순수 in-memory 조회 캐시이며 disk cache에 쓰지 않음 — #8 불변식과 무관함을 보고서에 명시(오해 차단).

최소 focused tests + generic build gate:
- 신규 planner 테스트(기존 `ios/TaptionTests/Core/NLEMulticlipTimelinePlannerTests.swift`에 추가): 인접·간격(gap)·정확 end-frame tie-break(frame==timelineEndFrame)·빈/단일 clip·멀티트랙 필터(`kind==.video || timelineTrackType=="video"`)·편집후(delete/split/move) 각각에서 index 조회 == 현행 `syncedClipID` 결과 동치.
- 회귀 가드 유지: `ios/TaptionTests/UX/NLEClipStripTimelineLayoutTests.swift`의 source-contains 어서션(`syncedClipID(`, `clipStripBlocks(`)이 계속 green.
- focused sim test:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet`
- generic build gate:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- 선택적 측정(효과 입증용, device 아님): 재생/스크럽 중 syncedClipID 계산 횟수 또는 sort 횟수 로그 카운터로 pre/post 비교. 없으면 "체감 proof 아님"으로 정직 표기.

ACTION_ITEMS / complete_action_item 정리 기준:
- 이 slice는 `touch-latency-procreate-class-input-pipeline`의 **Remaining actions #6**(post-C150 acceleration ideas; "batched playhead/selection publishers", "precomputed clip/... layout windows") 아래 신규 sub-slice로 등록(C151 표기 제안). **touch-latency item 자체는 닫지 말 것** — 물리 same-direction two-finger UITouch proof가 여전히 유일 blocker다.
- 완료 시: C149/C150 줄과 동일 포맷으로 proof 요약을 `docs/planning_queue/complete_action_item.md`로 이동하고, ACTION_ITEMS #6 본문의 "C149…C150 have landed" 나열에 C151을 추가.
- 검증 기록은 focused planner test 통과 + generic build 통과로만 닫고, "simulator/source gate이며 connected-device behavior proof와 별개"라고 명시(AGENTS.md 검증 분리 규칙).
- build-number bump/release/commit/push는 크피디 범위 밖 → 덱스 결정. bump 발생 시 `Scripts/validate_version.sh`와 AGENTS.md 체크포인트 라인 갱신은 덱스가 처리.

덱스 확인 포인트:
1. 캐시 홈을 ContentViewModel(`nleTimelineClips.didSet`)로 한정할지, 아니면 planner에 `TimelineClipIndex` value를 추가해 각 struct(WaveformPanelView/SubtitleGlobalCanvasSnapshot 복제본 포함)가 1회 build 후 재사용하게 통합할지 — 범위 결정 필요(전자=저위험/부분효과, 후자=효과 넓음/터치 파일 증가).
2. `SubtitleGlobalCanvasSnapshot.swift:345` private `syncedClipID` 복제본을 이번 slice에서 planner 단일 소스로 수렴시킬지, 다음 slice로 미룰지.
3. 효과 측정 카운터를 넣어 정량 proof를 만들지, 아니면 순수 동치 리팩터로만 닫을지(후자면 "no perceived-speed claim" 문구 강제).
4. 파일 미수정 준수함 — 구현/커밋은 덱스가 진행. dirty worktree 없음(main clean) 확인.

덱스 판정:
- 수정채택. C151은 planner `SyncedClipIndex`와 `ContentViewModel` playback
  cache로 구현했고, 같은 source batch에서 playback tick leaf isolation을
  함께 닫았다. `SubtitleGlobalCanvasSnapshot` private syncedClipID 수렴과
  broader render-clock/coalescing은 post-C151 후보로 남긴다. 이 packet은
  live touch-latency item을 닫지 않으며 source/simulator/build proof만
  인정한다. C152 retained waveform render window는 이 packet 밖의 별도
  post-C151 waveform responsiveness slice로 문서화했다.
