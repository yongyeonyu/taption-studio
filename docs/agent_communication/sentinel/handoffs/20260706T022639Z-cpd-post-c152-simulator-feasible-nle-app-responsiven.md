DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T022639Z-cpd
TIMESTAMP=2026-07-06T02:29:23Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T022639Z-cpd.json

역할: 크피디 (KPD)
범위: post-C152 simulator-feasible NLE/app responsiveness next slice (추천 1개, 구현 없음)

읽은 파일:
- `AGENTS.md`
- `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md`
- `docs/workflow_operations/HANDOFF.md`
- `ios/Taption/UI/Release/WaveformPanelView.swift`
- `ios/Taption/Core/Common/Project/NLEMulticlipTimelinePlanner.swift`
- (참고만) `docs/planning_queue/complete_action_item.md`, `docs/quality_validation/test_result.md`는 이번 slice 판정에 필요한 최신 rows만 교차확인. 물리 handoff 파일은 덱스 wrapper가 저장하므로 직접 수정 안 함.

---

## 결론 (추천 1개)

**C153 — NLE clip adjustment/move availability 메모이제이션 (waveform/timeline 표면)**

우선순위 4개 중 **앱 반응속도(NLE editing responsiveness)** 버킷이 위험 대비 효과가 가장 크다. NLE100 전환(retained CALayer/Metal)은 고위험이고 do-not-touch 타임라인 파일과 device proof를 요구하므로 이번 simulator-only slice에는 부적합, 앱 실행속도/자막 생성속도는 이번 두 대상 파일 밖이다.

근거 (WaveformPanelView.swift):
- `nleClipOverlay(...)` (라인 337–350)가 `blocks.count > 1`일 때 **매 body 재평가마다** `NLEMulticlipTimelinePlanner.adjustmentAvailability(...)`와 `moveAvailability(...)`를 무조건 재계산한다.
- 이 두 호출은 내부적으로 `orderedClips(...)` 정렬을 여러 번(각 edge의 `clipMergeProposal` 포함) 수행하는 O(n log n) 경로다. `clipStripBlocks`는 이미 `NLEClipStripBlockCacheOwner`로 캐시되지만 **availability는 캐시가 없다** (grep 확인: 캐시 owner는 blocks 하나뿐).
- WaveformPanelView body는 scroll(`viewportState` 바인딩 변경), zoom, layout, waveform load-state, playback refresh revision에서 재평가된다. 즉 다중클립 + 선택 상태에서 스크롤/줌 제스처 한 프레임마다 planner 재정렬이 중복 발생한다.
- C151(synced clip lookup/leaf isolation), C152(retained render window)와 **중복 아님**: 그것들은 clip-highlight 조회/waveform 렌더 윈도우를 다뤘고, availability 재계산 경로는 남아 있다.

성격상 **simulator/source-only로 완결 가능**하고 물리 UITouch나 connected-device cache-hit proof가 **필요 없다**(순수 함수 메모이제이션 + 렌더패킷/유닛 검증). live touch gate(물리 two-finger UITouch)는 이 slice로 닫히지 않으며 그대로 open 유지 → closure로 추천하지 않음.

---

## findings (코드 리뷰 근거)

1. `WaveformPanelView.nleClipOverlay` 라인 337–350: `selectedAvailability` / `moveAvailability`가 조건부 캐시 없이 매 패스 재계산. → C153 메모이제이션 타깃.
2. 중복 `resolvedTotalFrames` 계산: `nleClipOverlay`(336), `nleClipWidgetSegmentBoxes`(396), `nleClipTrimHandleScrubExclusionRects`(453)에서 각각 `map(\.timelineEndFrame).max()` 반복. → 2차 micro finding(아래 defer).
3. `NLEClipStripBlockCacheSignature`(558–596)는 timeline frame/track/order/displayName만 포함하고 **source frame 필드 미포함**. availability는 source 필드에도 의존하므로 이 시그니처를 그대로 재사용하면 안 됨(아래 false-confidence #2).
4. Planner 쪽은 순수 `nonisolated static`이라 캐시는 뷰 계층에서만 얹으면 됨. Planner 파일 수정 불필요(리스크 축소).

## owner map

- 구현 대상 (수정): `ios/Taption/UI/Release/WaveformPanelView.swift` — 기존 `NLEClipStripBlockCacheOwner` 옆에 `NLEClipAvailabilityCacheOwner`(@StateObject) 신설, `nleClipOverlay`가 캐시 경유.
- 참조/불변 (읽기만): `ios/Taption/Core/Common/Project/NLEMulticlipTimelinePlanner.swift` — `adjustmentAvailability` / `moveAvailability` / `clipMergeProposal` / `canHealJoin` / `overwriteSourceRange` 의존 필드 확인용.
- do-not-touch 확인: WaveformPanelView / NLEMulticlipTimelinePlanner 둘 다 AGENTS.md do-not-touch 목록에 **없음**(TimelineTrackpad/Viewport/SegmentVisuals만 금지). 편집 허용.
- 무관 dirty 없음(main clean) → 보존 대상 없음.

## false-confidence risks (서린 관점)

1. **fps 누락**: `canLengthenLeading/Trailing`은 `videoState.normalizedFPS` 기반 source→timeline 변환에 의존. 시그니처에 fps(정규화값) 미포함 시 fps 변경 후 stale 결과. → 시그니처에 fps 필수.
2. **가장 큰 함정 — 이웃/소스 의존성**: `adjustmentAvailability`는 선택 클립만이 아니라 **동일 트랙 전체 클립의 gap + 양 edge merge proposal**에 의존한다. `clipMergeProposal`은 `canHealJoin`(sourceURL, displayName, sourceEndFrame==sourceStartFrame, sourceMediaFrameCount, fps, id prefix)과 `overwriteSourceRange`(sourceStartFrame/EndFrame/MediaFrameCount)를 본다. 따라서 시그니처는 **모든 클립의 timelineStart/End + track 3필드 + order + sourceStartFrame + sourceEndFrame + sourceMediaFrameCount + fps + displayName + sourceURL + kind + selectedClipID**를 포함해야 정확. 기존 block 시그니처 재사용은 오답(source 필드 없음).
3. **출력 동일성 미검증 테스트**: hit/miss 카운트만 assert하면 false confidence. 캐시 반환값 == 즉석 planner 결과 동일성(Equatable)까지 assert 필수.
4. **캐시 수명**: `sourceName`/`timelineTotalFrames` 변경 시 명시 reset 권장(시그니처 변경으로 기능적 안전하나 메모리 stale 방지). 기존 `livePlaybackFrame` reset 지점에 맞춰 대칭 추가.
5. **효과 과대주장 금지**: playback tick 경로는 C151 leaf isolation으로 이미 상당 부분 완화됨. 이 slice의 실효 경로는 주로 **scroll/zoom/layout/selection 재평가**임. HANDOFF/complete 문서에 "playback tick 대폭 절감"이라고 쓰면 false confidence — "다중클립+선택 시 body 재평가당 중복 planner 재정렬 제거"로 한정 표기.
6. **device proof 미청구**: iPad 미연결. 어떤 문서에도 connected-iPad runtime/cache-hit/physical-slice proof를 이 slice로 청구하지 말 것.

## focused tests (제안, 구현 시)

- 신규 유닛(타깃 `TaptionTests`, `iPad (A16)` 시뮬레이터로 targeted 실행 — C151/C152 패턴 답습):
  1. 동일 시그니처 2회 호출 → miss 1 / hit 1, 반환 배열 동일.
  2. `selectedClipID` 변경 → rebuild, 반환값이 fresh `adjustmentAvailability`+`moveAvailability`와 동일.
  3. 선택 클립 timelineStart/End 변경 → rebuild.
  4. **이웃 클립** gap/source 변경(선택 클립 불변) → rebuild (false-confidence #2 회귀 방지).
  5. fps 변경 → rebuild.
  6. reset 후 → miss.
- 회귀 재사용: 기존 `NLEClipStripTimelineLayoutTests` / planner availability 테스트가 그대로 통과(동작 불변 증명).
- 검증 순서 cheapest-first: `git diff --check` → 위 targeted 시뮬레이터 테스트 → generic build.

## generic build gate

```bash
cd ios && xcodebuild -project taption.xcodeproj -scheme Taption \
  -destination 'generic/platform=iOS' build -quiet
```
(broad simulator full regression은 owner-request only → 기본 미실행. 필요 시 targeted test만 `-destination 'platform=iOS Simulator,name=iPad (A16)'`로 build-for-testing/test.)

## ACTION_ITEMS 갱신 기준

- `touch-latency-procreate-class-input-pipeline`의 Remaining actions 6번(acceleration ideas)에 **landed 목록**으로 "C153 NLE clip availability memoization" 한 줄 추가. C149–C152 나열 뒤에 이어 붙이고, "remaining acceleration ideas should start from fresh post-C153 proof"로 갱신.
- **live queue order/count/blocker 불변**: current active item과 blocker 1(물리 two-finger UITouch)은 그대로. 이 slice가 touch item을 닫지 않음을 명시.
- 새 P0 항목 신설 금지(기존 acceleration ledger 안에 편입).

## 완료문서 정리 기준

- `docs/planning_queue/complete_action_item.md`: 결론 우선 1블록 — (1)무엇을(availability 메모이제이션) (2)owner file(WaveformPanelView.swift) (3)검증 명령+결과(git diff --check / targeted iPad(A16) test / generic build) (4)evidence(있으면 렌더패킷/유닛 로그 경로, 없으면 "no device proof claimed") (5)skipped(connected-iPad runtime·physical UITouch·cache-hit proof 미청구, 사유: iPad 미연결) (6)next(물리 two-finger UITouch slice 여전히 open) (7)무관 dirty 없음(main clean 기준).
- `docs/workflow_operations/HANDOFF.md` Latest Repository Note에 동일 요지 1줄, "source/test/build proof only, device runtime separate" 경계 유지.
- 앱 노출 문구 변경 없음(English 불변) — 이 slice는 순수 내부 캐시.

## defer (이번 slice 제외)

- finding #2의 `resolvedTotalFrames` 중복 계산 통합: 효과 미미, 별도 micro-slice로 defer(같은 배치 혼입 시 리뷰 표면 확대).
- retained CALayer/Metal 타임라인 표면(NLE100): 고위험 + do-not-touch 타임라인 파일 + device proof 필요 → 이번 범위 제외.
- 렌더패킷 진단 필드(availability cache hit/miss) 추가: 원하면 후속. 이번엔 유닛 동일성 검증으로 충분, analyzer gate 신설은 defer.

---

덱스 확인 포인트:
1. 추천 채택 여부: **C153 availability 메모이제이션** 단일 slice로 진행할지(판정: 채택/수정채택/보류/폐기).
2. false-confidence #2 승인: 신규 시그니처가 block 시그니처 재사용이 아니라 **source frame + fps + 전체 클립 + selectedClipID**를 포함해야 함 — 이 확장에 이견 없는지.
3. 효과 표기 경계: 문서에 "playback tick 절감"이 아니라 "scroll/zoom/layout/selection 재평가당 중복 planner 재정렬 제거"로 한정 표기하는 것에 동의하는지.
4. 검증 범위: iPad 미연결 전제로 device/physical proof 미청구가 이번 slice closeout으로 충분한지(live touch gate는 open 유지).
5. 실제 구현/패치 적용·최종 검증·커밋은 덱스 owner 영역(크피디는 stdout review만 반환, 파일 미수정).

덱스 판정:
- 채택. C153은 `WaveformPanelView`의 selected NLE clip adjustment/move
  availability memoization으로 구현했다. Signature는 크피디 지적대로 visual
  block signature를 재사용하지 않고 전체 clip timeline/source/fps/track/kind
  fields와 selected clip ID를 포함했다. Focused simulator tests, source guard,
  `git diff --check`, and generic iOS build로만 닫고, physical UITouch/device
  runtime proof는 청구하지 않는다.
